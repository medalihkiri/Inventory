/**
 * Stock Service — inventory operations with full audit trail.
 * Every mutation creates an immutable stock_movement record.
 * Quantity changes happen inside a transaction to prevent race conditions.
 */
import { v4 as uuidv4 } from 'uuid';
import { query, transaction } from '../../db/index.js';
import { NotFoundError, ValidationError } from '../../utils/errors.js';

/**
 * List all stock levels for a merchant.
 */
export async function listStock(merchantId, { productId, location, lowStock, page, limit }) {
  const offset = (page - 1) * limit;
  const params  = [merchantId];
  const filters = ['sl.merchant_id = $1', 'sl.deleted_at IS NULL'];

  if (productId) {
    params.push(productId);
    filters.push(`sl.product_id = $${params.length}`);
  }
  if (location) {
    params.push(location);
    filters.push(`sl.location = $${params.length}`);
  }
  if (lowStock) {
    filters.push('sl.quantity <= sl.low_stock_threshold');
  }

  const where = filters.join(' AND ');
  const [data, count] = await Promise.all([
    query(
      `SELECT sl.*, p.name AS product_name, p.barcode, p.category
       FROM stock_levels sl
       JOIN products p ON p.id = sl.product_id
       WHERE ${where}
       ORDER BY p.name ASC
       LIMIT $${params.length + 1} OFFSET $${params.length + 2}`,
      [...params, limit, offset]
    ),
    query(`SELECT COUNT(*) FROM stock_levels sl WHERE ${where}`, params),
  ]);

  return {
    items: data.rows,
    total: parseInt(count.rows[0].count, 10),
    page, limit,
  };
}

/**
 * Get stock level for a specific product+location.
 */
export async function getStockLevel(merchantId, productId, location = 'main') {
  const { rows } = await query(
    `SELECT sl.*, p.name AS product_name, p.barcode
     FROM stock_levels sl
     JOIN products p ON p.id = sl.product_id
     WHERE sl.product_id = $1 AND sl.merchant_id = $2 AND sl.location = $3 AND sl.deleted_at IS NULL`,
    [productId, merchantId, location]
  );
  if (!rows[0]) throw new NotFoundError('Stock level');
  return rows[0];
}

/**
 * Apply a stock movement — atomically updates quantity and creates audit record.
 * Prevents negative stock for 'out' and 'sale' movements.
 */
export async function applyMovement(merchantId, userId, deviceId, data) {
  const { productId, type, quantity, location, note, referenceId } = data;

  return transaction(async (client) => {
    // Lock the stock level row with SELECT FOR UPDATE
    const { rows: stockRows } = await client.query(
      `SELECT sl.*
       FROM stock_levels sl
       WHERE sl.product_id = $1 AND sl.merchant_id = $2 AND sl.location = $3 AND sl.deleted_at IS NULL
       FOR UPDATE`,
      [productId, merchantId, location]
    );

    let stockLevel = stockRows[0];

    // Auto-create stock level if it doesn't exist (for 'in' movements)
    if (!stockLevel) {
      if (type === 'out' || type === 'sale') {
        throw new ValidationError('Stock level does not exist for this product and location');
      }
      const { rows: newRows } = await client.query(
        `INSERT INTO stock_levels (merchant_id, product_id, location, quantity, device_id)
         VALUES ($1, $2, $3, 0, $4)
         RETURNING *`,
        [merchantId, productId, location, deviceId]
      );
      stockLevel = newRows[0];
    }

    const before = stockLevel.quantity;
    let delta    = quantity;

    // Normalize delta sign based on movement type
    if (type === 'out' || type === 'sale') delta = -quantity;

    const after = before + delta;

    if (after < 0) {
      throw new ValidationError(
        `Insufficient stock: current is ${before}, requested ${type} of ${quantity}`
      );
    }

    // Update stock level
    await client.query(
      `UPDATE stock_levels SET quantity = $1 WHERE id = $2`,
      [after, stockLevel.id]
    );

    // Create immutable movement record
    const movementId = uuidv4();
    const { rows: movRows } = await client.query(
      `INSERT INTO stock_movements
         (id, merchant_id, product_id, stock_level_id, type, quantity,
          quantity_before, quantity_after, note, reference_id, device_id, user_id)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)
       RETURNING *`,
      [
        movementId, merchantId, productId, stockLevel.id, type, quantity,
        before, after, note ?? null, referenceId ?? null, deviceId ?? null, userId ?? null,
      ]
    );

    return { stockLevel: { ...stockLevel, quantity: after }, movement: movRows[0] };
  });
}

/**
 * List stock movements (audit log) with pagination.
 */
export async function listMovements(merchantId, { productId, type, from, to, page, limit }) {
  const offset = (page - 1) * limit;
  const params  = [merchantId];
  const filters = ['sm.merchant_id = $1'];

  if (productId) { params.push(productId); filters.push(`sm.product_id = $${params.length}`); }
  if (type)      { params.push(type);      filters.push(`sm.type = $${params.length}`); }
  if (from)      { params.push(from);      filters.push(`sm.created_at >= $${params.length}`); }
  if (to)        { params.push(to);        filters.push(`sm.created_at <= $${params.length}`); }

  const where = filters.join(' AND ');
  const [data, count] = await Promise.all([
    query(
      `SELECT sm.*, p.name AS product_name, p.barcode
       FROM stock_movements sm
       JOIN products p ON p.id = sm.product_id
       WHERE ${where}
       ORDER BY sm.created_at DESC
       LIMIT $${params.length + 1} OFFSET $${params.length + 2}`,
      [...params, limit, offset]
    ),
    query(`SELECT COUNT(*) FROM stock_movements sm WHERE ${where}`, params),
  ]);

  return { items: data.rows, total: parseInt(count.rows[0].count, 10), page, limit };
}
