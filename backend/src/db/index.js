/**
 * PostgreSQL connection pool.
 * All database access goes through this module — never create ad-hoc pools.
 */
import pg from 'pg';
import { config, isProd } from '../config.js';
import { logger } from '../utils/logger.js';

const { Pool } = pg;

export const pool = new Pool({
  connectionString: config.DATABASE_URL,
  max: 20,                       // max connections in pool
  idleTimeoutMillis: 30_000,     // remove idle connections after 30s
  connectionTimeoutMillis: 5_000, // fail fast if DB unreachable
  ssl: isProd ? { rejectUnauthorized: false } : false,
});

pool.on('error', (err) => {
  logger.error({ err }, 'Unexpected PostgreSQL pool error');
});

/**
 * Execute a parameterized SQL query.
 * @param {string}  sql    - SQL text with $1, $2 placeholders
 * @param {Array}   [params] - Query parameters
 * @param {object}  [client] - Optional pg.PoolClient for transactions
 * @returns {Promise<pg.QueryResult>}
 */
export async function query(sql, params = [], client = null) {
  const executor = client ?? pool;
  const start    = Date.now();
  try {
    const result = await executor.query(sql, params);
    logger.debug(
      { sql: sql.substring(0, 120), duration: Date.now() - start, rows: result.rowCount },
      'db:query',
    );
    return result;
  } catch (err) {
    logger.error({ err, sql: sql.substring(0, 120) }, 'db:query:error');
    throw err;
  }
}

/**
 * Run a function inside a transaction.
 * Automatically commits on success, rolls back on error.
 * @param {(client: pg.PoolClient) => Promise<T>} fn
 * @returns {Promise<T>}
 */
export async function transaction(fn) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await fn(client);
    await client.query('COMMIT');
    return result;
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
}

/**
 * Check database connectivity.
 * @returns {Promise<boolean>}
 */
export async function checkConnection() {
  const client = await pool.connect();
  try {
    await client.query('SELECT 1');
    return true;
  } finally {
    client.release();
  }
}

/**
 * Gracefully close all pool connections.
 * Call during server shutdown.
 */
export async function closePool() {
  await pool.end();
  logger.info('PostgreSQL pool closed');
}
