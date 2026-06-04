/**
 * Products Service — tenant-scoped CRUD with barcode lookups.
 * All queries enforce merchant_id scoping. Barcode index guarantees < 100ms lookup.
 */
import { v4 as uuidv4 } from 'uuid';
import { query, transaction } from '../../db/index.js';
import { NotFoundError } from '../../utils/errors.js';

/**
 * List products with optional search and pagination.
 */
export async function listProducts(merchantId, { q, category, page, limit, deleted }) {
  const offset = (page - 1) * limit;
  const params  = [merchantId];
  const filters = ['p.merchant_id = $1'];

  if (!deleted) filters.push('p.deleted_at IS NULL');
  if (q) {
    params.push(`%${q.toLowerCase()}%`);
    filters.push(`lower(p.name) LIKE $${params.length}`);
  }
  if (category) {
    params.push(category);
    filters.push(`p.category = $${params.length}`);
  }

  const where = filters.join(' AND ');

  const [dataRes, countRes] = await Promise.all([
    query(
      `SELECT p.id, p.barcode, p.name, p.description, p.category,
              p.unit_price, p.image_url, p.is_active, p.version,
              p.device_id, p.created_at, p.updated_at, p.deleted_at,
              COALESCE(SUM(sl.quantity), 0) AS total_stock
       FROM products p
       LEFT JOIN stock_levels sl ON sl.product_id = p.id AND sl.deleted_at IS NULL
       WHERE ${where}
       GROUP BY p.id
       ORDER BY p.name ASC
       LIMIT $${params.length + 1} OFFSET $${params.length + 2}`,
      [...params, limit, offset]
    ),
    query(
      `SELECT COUNT(*) FROM products p WHERE ${where}`,
      params
    ),
  ]);

  return {
    items: dataRes.rows,
    total: parseInt(countRes.rows[0].count, 10),
    page,
    limit,
  };
}

/**
 * Look up a product by barcode — optimized index path (< 100ms target).
 */
export async function findByBarcode(merchantId, code) {
  const { rows } = await query(
    `SELECT p.*, COALESCE(SUM(sl.quantity), 0) AS total_stock
     FROM products p
     LEFT JOIN stock_levels sl ON sl.product_id = p.id AND sl.deleted_at IS NULL
     WHERE p.merchant_id = $1 AND p.barcode = $2 AND p.deleted_at IS NULL
     GROUP BY p.id
     LIMIT 1`,
    [merchantId, code]
  );
  return rows[0] ?? null;
}

/**
 * Get a single product by ID (scoped to merchant).
 */
export async function getProduct(merchantId, id) {
  const { rows } = await query(
    `SELECT p.*, COALESCE(SUM(sl.quantity), 0) AS total_stock
     FROM products p
     LEFT JOIN stock_levels sl ON sl.product_id = p.id AND sl.deleted_at IS NULL
     WHERE p.id = $1 AND p.merchant_id = $2
     GROUP BY p.id`,
    [id, merchantId]
  );
  if (!rows[0]) throw new NotFoundError('Product');
  return rows[0];
}

/**
 * Create a product — supports client-supplied UUID for offline-first sync.
 */
export async function createProduct(merchantId, deviceId, data) {
  const id = data.id ?? uuidv4();
  const { rows } = await query(
    `INSERT INTO products
       (id, merchant_id, barcode, name, description, category, unit_price, image_url, device_id,
        created_at, updated_at)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,
       COALESCE($10::timestamptz, NOW()),
       COALESCE($11::timestamptz, NOW()))
     ON CONFLICT (id) DO UPDATE
       SET barcode      = EXCLUDED.barcode,
           name         = EXCLUDED.name,
           description  = EXCLUDED.description,
           category     = EXCLUDED.category,
           unit_price   = EXCLUDED.unit_price,
           image_url    = EXCLUDED.image_url,
           updated_at   = EXCLUDED.updated_at,
           version      = products.version + 1
     RETURNING *`,
    [
      id, merchantId, data.barcode ?? null, data.name, data.description ?? null,
      data.category ?? null, data.unitPrice, data.imageUrl ?? null, deviceId ?? null,
      data.createdAt ?? null, data.updatedAt ?? null,
    ]
  );

  // Initialize stock level at 0 for main location
  await query(
    `INSERT INTO stock_levels (merchant_id, product_id, location, quantity, device_id)
     VALUES ($1, $2, 'main', 0, $3)
     ON CONFLICT (product_id, location) DO NOTHING`,
    [merchantId, id, deviceId ?? null]
  );

  return rows[0];
}

/**
 * Update a product.
 */
export async function updateProduct(merchantId, id, data) {
  const existing = await getProduct(merchantId, id);

  const { rows } = await query(
    `UPDATE products SET
       barcode     = COALESCE($3, barcode),
       name        = COALESCE($4, name),
       description = COALESCE($5, description),
       category    = COALESCE($6, category),
       unit_price  = COALESCE($7, unit_price),
       image_url   = COALESCE($8, image_url),
       is_active   = COALESCE($9, is_active)
     WHERE id = $1 AND merchant_id = $2
     RETURNING *`,
    [
      id, merchantId,
      data.barcode ?? null, data.name ?? null, data.description ?? null,
      data.category ?? null, data.unitPrice ?? null, data.imageUrl ?? null,
      data.isActive ?? null,
    ]
  );
  return rows[0];
}

/**
 * Soft-delete a product.
 */
export async function deleteProduct(merchantId, id) {
  const { rowCount } = await query(
    `UPDATE products SET deleted_at = NOW() WHERE id = $1 AND merchant_id = $2 AND deleted_at IS NULL`,
    [id, merchantId]
  );
  if (rowCount === 0) throw new NotFoundError('Product');
}
