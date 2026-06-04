/**
 * Seed script to create a default merchant and admin user.
 * Usage: node src/scripts/seed.js
 */
import argon2 from 'argon2';
import { pool } from '../db/index.js';

async function seed() {
  const client = await pool.connect();
  try {
    console.log('🌱 Seeding database...');

    // 1. Create Merchant
    const merchantRes = await client.query(`
      INSERT INTO merchants (name, slug)
      VALUES ($1, $2)
      ON CONFLICT (slug) DO UPDATE SET name = EXCLUDED.name
      RETURNING id
    `, ['Test Shop', 'test-shop']);
    
    const merchantId = merchantRes.rows[0].id;
    console.log(`✅ Merchant created: Test Shop (${merchantId})`);

    // 2. Create Admin User
    const email = 'admin@test.com';
    const password = 'password123';
    const passwordHash = await argon2.hash(password);

    await client.query(`
      INSERT INTO users (merchant_id, email, password_hash, role, full_name)
      VALUES ($1, $2, $3, $4, $5)
      ON CONFLICT (email) DO UPDATE SET 
        password_hash = EXCLUDED.password_hash,
        merchant_id = EXCLUDED.merchant_id
    `, [merchantId, email, passwordHash, 'admin', 'Admin User']);

    console.log(`✅ Admin user created: ${email} / ${password}`);
    console.log('\n🚀 Seed complete! You can now log in.');

  } catch (err) {
    console.error('❌ Seed failed:', err);
  } finally {
    client.release();
    process.exit();
  }
}

seed();
