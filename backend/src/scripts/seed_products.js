/**
 * Seed script to fill the database with sample products and stock.
 * Usage: node src/scripts/seed_products.js
 */
import { pool } from '../db/index.js';
import { v4 as uuidv4 } from 'uuid';

async function seedProducts() {
  const client = await pool.connect();
  try {
    console.log('📦 Seeding sample products...');

    // 1. Get the Test Shop merchant
    const merchantRes = await client.query('SELECT id FROM merchants WHERE slug = $1', ['test-shop']);
    if (merchantRes.rows.length === 0) {
      console.error('❌ Merchant "test-shop" not found. Run seed.js first.');
      return;
    }
    const merchantId = merchantRes.rows[0].id;

    const products = [
      { name: 'Coca-Cola 1.5L', barcode: '6191234567890', category: 'Beverages', price: 2.850 },
      { name: 'Olive Oil 1L', barcode: '6199876543210', category: 'Groceries', price: 18.500 },
      { name: 'Harissa Cannette 135g', barcode: '6195554443332', category: 'Groceries', price: 1.250 },
      { name: 'Shampoo 400ml', barcode: '6191112223334', category: 'Hygiene', price: 9.800 },
      { name: 'Milk 1L (Delice)', barcode: '6196667778889', category: 'Dairy', price: 1.350 },
      { name: 'Coffee 250g', barcode: '6190001112223', category: 'Groceries', price: 4.200 },
      { name: 'Tunisian Baguette', barcode: null, category: 'Bakery', price: 0.250 },
      { name: 'Tomato Paste 800g', barcode: '6198887776665', category: 'Groceries', price: 4.500 },
      { name: 'Mineral Water 1.5L', barcode: '6194443332221', category: 'Beverages', price: 0.850 },
      { name: 'Yogurt Nature', barcode: '6192223334445', category: 'Dairy', price: 0.550 },
      { name: 'Pasta Spaghetti 500g', barcode: '6197778889990', category: 'Groceries', price: 0.800 },
      { name: 'Smartphone Galaxy S23', barcode: '8806094770000', category: 'Electronics', price: 2450.000 },
      { name: 'Bluetooth Headphones', barcode: '1234567890123', category: 'Electronics', price: 145.000 },
    ];

    for (const p of products) {
      const productId = uuidv4();
      
      // Insert Product
      await client.query(`
        INSERT INTO products (id, merchant_id, name, barcode, category, unit_price, is_active)
        VALUES ($1, $2, $3, $4, $5, $6, $7)
        ON CONFLICT (merchant_id, barcode) WHERE barcode IS NOT NULL AND deleted_at IS NULL DO NOTHING
      `, [productId, merchantId, p.name, p.barcode, p.category, p.price, true]);

      // Insert Initial Stock Level (50 units for each)
      await client.query(`
        INSERT INTO stock_levels (id, merchant_id, product_id, location, quantity, low_stock_threshold)
        VALUES ($1, $2, $3, $4, $5, $6)
        ON CONFLICT DO NOTHING
      `, [uuidv4(), merchantId, productId, 'main', 50, 5]);
    }

    console.log(`✅ Successfully seeded ${products.length} sample products with stock.`);

  } catch (err) {
    console.error('❌ Product seeding failed:', err);
  } finally {
    client.release();
    process.exit();
  }
}

seedProducts();
