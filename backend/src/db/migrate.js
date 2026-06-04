/**
 * Database migration runner.
 * Reads SQL files from ./migrations/ in ascending order and applies
 * each one exactly once, tracking state in a `schema_migrations` table.
 *
 * Usage:
 *   npm run migrate           ← apply pending migrations
 *   node src/db/migrate.js    ← same, called directly
 */
import { readdir, readFile } from 'node:fs/promises';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import 'dotenv/config';
import pg from 'pg';

const __dirname = dirname(fileURLToPath(import.meta.url));
const MIGRATIONS_DIR = join(__dirname, 'migrations');

async function getPool() {
  const { Pool } = pg;
  return new Pool({
    connectionString: process.env.DATABASE_URL,
    ssl: process.env.NODE_ENV === 'production' ? { rejectUnauthorized: false } : false,
  });
}

async function ensureMigrationsTable(client) {
  await client.query(`
    CREATE TABLE IF NOT EXISTS schema_migrations (
      version     TEXT PRIMARY KEY,
      applied_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
  `);
}

async function getAppliedMigrations(client) {
  const { rows } = await client.query(
    'SELECT version FROM schema_migrations ORDER BY version ASC'
  );
  return new Set(rows.map(r => r.version));
}

async function getPendingMigrations(applied) {
  const files = await readdir(MIGRATIONS_DIR);
  return files
    .filter(f => f.endsWith('.sql'))
    .sort()
    .filter(f => !applied.has(f));
}

async function runMigrations() {
  const pool   = await getPool();
  const client = await pool.connect();

  try {
    await ensureMigrationsTable(client);
    const applied  = await getAppliedMigrations(client);
    const pending  = await getPendingMigrations(applied);

    if (pending.length === 0) {
      console.log('✅  No pending migrations.');
      return;
    }

    for (const file of pending) {
      console.log(`⏳  Applying migration: ${file}`);
      const sql = await readFile(join(MIGRATIONS_DIR, file), 'utf8');

      await client.query('BEGIN');
      try {
        await client.query(sql);
        await client.query(
          'INSERT INTO schema_migrations (version) VALUES ($1)',
          [file]
        );
        await client.query('COMMIT');
        console.log(`✅  Applied: ${file}`);
      } catch (err) {
        await client.query('ROLLBACK');
        console.error(`❌  Failed to apply ${file}:`, err.message);
        throw err;
      }
    }

    console.log(`\n🎉  ${pending.length} migration(s) applied successfully.\n`);
  } finally {
    client.release();
    await pool.end();
  }
}

// Allow importing as module (for server startup) or running directly
export { runMigrations };

// Direct execution: node src/db/migrate.js
const isMain = process.argv[1] === fileURLToPath(import.meta.url);
if (isMain) {
  runMigrations().catch((err) => {
    console.error('Migration failed:', err);
    process.exit(1);
  });
}
