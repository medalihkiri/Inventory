/**
 * Sales Service — POS operations with atomic stock decrement.
 * Sale completion is atomic: either all stock decrements succeed or the whole sale rolls back.
 */
import { v4 as uuidv4 } from 'uuid';
import { query, transaction } from '../../db/index.js';
import { NotFoundError, ValidationError } from '../../utils/errors.js';

export async function listSales(merchantId, { status, from, to, page, limit }) {
  const offset = (page - 1) * limit;
  const params  = [merchantId];
  const filters = ['s.merchant_id = $1', 's.deleted_at IS NULL'];

  if (status) { params.push(status); filters.push(`s.status = $${params.length}`); }
  if (from)   { params.push(from);   filters.push(`s.created_at >= $${params.length}`); }
  if (to)     { params.push(to);     filters.push(`s.created_at <= $${params.length}`); }

  const where = filters.join(' AND ');
  const [data, count] = await Promise.all([
    query(
      `SELECT s.id, s.subtotal, s.discount, s.total, s.notes, s.status,
              s.version, s.created_at, s.updated_at,
              u.full_name AS cashier_name,
              COUNT(si.id)::int AS item_count
       FROM sales s
       LEFT JOIN users u ON u.id = s.user_id
       LEFT JOIN sale_items si ON si.sale_id = s.id
       WHERE ${where}
       GROUP BY s.id, u.full_name
       ORDER BY s.created_at DESC
       LIMIT $${params.length + 1} OFFSET $${params.length + 2}`,
      [...params, limit, offset]
    ),
    query(`SELECT COUNT(*) FROM sales s WHERE ${where}`, params),
  ]);

  return { items: data.rows, total: parseInt(count.rows[0].count, 10), page, limit };
}

export async function getSale(merchantId, id) {
  const [saleRes, itemsRes] = await Promise.all([
    query(
      `SELECT s.*, u.full_name AS cashier_name
       FROM sales s LEFT JOIN users u ON u.id = s.user_id
       WHERE s.id = $1 AND s.merchant_id = $2`,
      [id, merchantId]
    ),
    query(
      `SELECT si.* FROM sale_items si WHERE si.sale_id = $1 AND si.merchant_id = $2`,
      [id, merchantId]
    ),
  ]);
  if (!saleRes.rows[0]) throw new NotFoundError('Sale');
  return { ...saleRes.rows[0], items: itemsRes.rows };
}

/**
 * Create and complete a sale atomically.
 * Decrements stock for each item inside a single transaction.
 */
export async function createSale(merchantId, userId, deviceId, data) {
  const { items, discount, notes, createdAt } = data;
  const saleId = data.id ?? uuidv4();

  return transaction(async (client) => {
    let subtotal = 0;

    const processedItems = [];
    for (const item of items) {
      // Fetch product to get current price + name (trust server price)
      const { rows: pRows } = await client.query(
        `SELECT id, name, barcode, unit_price FROM products
         WHERE id = $1 AND merchant_id = $2 AND deleted_at IS NULL`,
        [item.productId, merchantId]
      );
      const product = pRows[0];
      if (!product) throw new NotFoundError(`Product ${item.productId}`);

      // Use product's server price unless client overrides (for offline-created sales)
      const unitPrice  = item.unitPrice ?? Number(product.unit_price);
      const lineTotal  = unitPrice * item.quantity;
      subtotal        += lineTotal;

      // Decrement stock (SELECT FOR UPDATE prevents race condition)
      const { rows: slRows } = await client.query(
        `SELECT id, quantity FROM stock_levels
         WHERE product_id = $1 AND merchant_id = $2 AND location = 'main' AND deleted_at IS NULL
         FOR UPDATE`,
        [item.productId, merchantId]
      );

      const stockLevel = slRows[0];
      const before     = stockLevel?.quantity ?? 0;
      const after      = before - item.quantity;

      if (after < 0) {
        throw new ValidationError(
          `Insufficient stock for "${product.name}": available ${before}, requested ${item.quantity}`
        );
      }

      if (stockLevel) {
        await client.query(
          `UPDATE stock_levels SET quantity = $1 WHERE id = $2`,
          [after, stockLevel.id]
        );
      }

      processedItems.push({
        id:             uuidv4(),
        productId:      item.productId,
        productName:    product.name,
        productBarcode: product.barcode,
        quantity:       item.quantity,
        unitPrice,
        total:          lineTotal,
        before,
        after,
      });
    }

    const totalAmount = subtotal - (discount ?? 0);

    // Create sale header
    await client.query(
      `INSERT INTO sales (id, merchant_id, device_id, user_id, subtotal, discount, total, notes, status, created_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,'completed', COALESCE($9::timestamptz, NOW()))`,
      [saleId, merchantId, deviceId, userId, subtotal, discount ?? 0, totalAmount, notes ?? null, createdAt ?? null]
    );

    // Create sale items + stock movement records
    for (const item of processedItems) {
      await client.query(
        `INSERT INTO sale_items (id, merchant_id, sale_id, product_id, product_name, product_barcode, quantity, unit_price, total)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)`,
        [item.id, merchantId, saleId, item.productId, item.productName, item.productBarcode, item.quantity, item.unitPrice, item.total]
      );
      await client.query(
        `INSERT INTO stock_movements
           (merchant_id, product_id, type, quantity, quantity_before, quantity_after, reference_id, device_id, user_id)
         VALUES ($1,$2,'sale',$3,$4,$5,$6,$7,$8)`,
        [merchantId, item.productId, item.quantity, item.before, item.after, saleId, deviceId, userId]
      );
    }

    return getSale(merchantId, saleId);
  });
}

/**
 * Void a sale — restores stock for all items atomically.
 */
export async function voidSale(merchantId, id, userId, reason) {
  return transaction(async (client) => {
    const { rows: saleRows } = await client.query(
      `SELECT s.status FROM sales s WHERE s.id = $1 AND s.merchant_id = $2`,
      [id, merchantId]
    );
    const sale = saleRows[0];
    if (!sale) throw new NotFoundError('Sale');
    if (sale.status === 'voided') throw new ValidationError('Sale is already voided');

    const { rows: items } = await client.query(
      `SELECT si.product_id, si.quantity FROM sale_items si WHERE si.sale_id = $1`,
      [id]
    );

    // Restore stock
    for (const item of items) {
      await client.query(
        `UPDATE stock_levels SET quantity = quantity + $1
         WHERE product_id = $2 AND merchant_id = $3 AND location = 'main'`,
        [item.quantity, item.product_id, merchantId]
      );
      await client.query(
        `INSERT INTO stock_movements
           (merchant_id, product_id, type, quantity, quantity_before, quantity_after, note, reference_id, user_id)
         SELECT $1, $2, 'return', $3, sl.quantity - $3, sl.quantity, $4, $5, $6
         FROM stock_levels sl WHERE sl.product_id = $2 AND sl.merchant_id = $1 AND sl.location = 'main'`,
        [merchantId, item.product_id, item.quantity, `Void: ${reason ?? ''}`, id, userId]
      );
    }

    await client.query(
      `UPDATE sales SET status = 'voided', notes = COALESCE(notes || ' | Void: ' || $2, 'Void: ' || $2)
       WHERE id = $1`,
      [id, reason ?? 'No reason given']
    );
  });
}
