/**
 * Server entry point.
 * Runs migrations, checks DB, then starts the Fastify server.
 */
import 'dotenv/config';
import { buildApp }       from './app.js';
import { config }         from './config.js';
import { logger }         from './utils/logger.js';
import { checkConnection, closePool } from './db/index.js';
import { runMigrations }  from './db/migrate.js';

async function start() {
  // 1. Verify DB is reachable
  try {
    await checkConnection();
    logger.info('✅  Database connection established');
  } catch (err) {
    logger.fatal({ err }, '❌  Cannot reach database — aborting startup');
    process.exit(1);
  }

  // 2. Run pending migrations
  try {
    await runMigrations();
    logger.info('✅  Database migrations complete');
  } catch (err) {
    logger.fatal({ err }, '❌  Migration failed — aborting startup');
    process.exit(1);
  }

  // 3. Build and start Fastify
  const app = await buildApp();
  try {
    await app.listen({ port: config.PORT, host: '0.0.0.0' });
    logger.info({ port: config.PORT, env: config.NODE_ENV }, `🚀  Inventroy API running`);
  } catch (err) {
    logger.fatal({ err }, '❌  Server failed to start');
    process.exit(1);
  }
}

// ── Graceful shutdown ────────────────────────────────────────────────
async function shutdown(signal) {
  logger.info({ signal }, 'Shutdown signal received — closing gracefully');
  await closePool();
  process.exit(0);
}

process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT',  () => shutdown('SIGINT'));
process.on('uncaughtException',  (err) => { logger.fatal({ err }, 'uncaughtException');  process.exit(1); });
process.on('unhandledRejection', (err) => { logger.fatal({ err }, 'unhandledRejection'); process.exit(1); });

start();
