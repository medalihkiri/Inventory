/**
 * Test setup — builds the Fastify app and manages lifecycle.
 * Uses a real test database (ensure TEST_DATABASE_URL is set).
 */
import { buildApp } from '../src/app.js';
import { closePool, query } from '../src/db/index.js';

let app;

/** Build fresh app for each test file */
export async function getApp() {
  if (!app) {
    app = await buildApp();
    await app.ready();
  }
  return app;
}

/** Clean up test data between tests (soft approach: delete by test merchant slug) */
export async function cleanupTestMerchant(slug) {
  await query('DELETE FROM merchants WHERE slug = $1', [slug]);
}

afterAll(async () => {
  await app?.close();
  await closePool();
});
