/**
 * Fastify application factory.
 * Registers all plugins, routes, error handlers and health check.
 *
 * Design:
 *   - All routes are versioned under /v1/
 *   - Global error handler converts AppError subclasses → standard JSON response
 *   - Request logging via pino (already in Fastify core)
 */
import Fastify from 'fastify';
import cors    from '@fastify/cors';
import jwt     from '@fastify/jwt';
import rateLimit from '@fastify/rate-limit';
import wsPlugin  from '@fastify/websocket';

import { config } from './config.js';
import { logger }  from './utils/logger.js';
import { formatError, AppError } from './utils/errors.js';
import { setupWebSocket } from './websocket/gateway.js';

// Routes
import authRoutes    from './modules/auth/auth.routes.js';
import productRoutes from './modules/products/products.routes.js';
import stockRoutes   from './modules/stock/stock.routes.js';
import salesRoutes   from './modules/sales/sales.routes.js';
import syncRoutes    from './modules/sync/sync.routes.js';

export async function buildApp() {
  const app = Fastify({
    logger,
    trustProxy: true,  // required on Render (behind reverse proxy)
    disableRequestLogging: false,
  });

  // ── Plugins ──────────────────────────────────────────────────────
  await app.register(cors, {
    origin: config.CORS_ORIGIN === '*'
      ? true
      : config.CORS_ORIGIN.split(',').map(o => o.trim()),
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization'],
    credentials: true,
  });

  await app.register(jwt, {
    secret: config.JWT_SECRET,
    sign:   { issuer: 'inventroy-api' },
    verify: { issuer: 'inventroy-api' },
  });

  await app.register(rateLimit, {
    global: true,
    max:        config.RATE_LIMIT_MAX,
    timeWindow: config.RATE_LIMIT_WINDOW,
    addHeaders: { 'x-ratelimit-limit': true, 'x-ratelimit-remaining': true },
    errorResponseBuilder: (_request, context) => ({
      success:    false,
      error: {
        code:    'RATE_LIMITED',
        message: `Too many requests. Limit: ${context.max} per ${context.after}`,
      },
    }),
  });

  await app.register(wsPlugin);

  // ── WebSocket ─────────────────────────────────────────────────────
  setupWebSocket(app);

  // ── Health check (no auth) ────────────────────────────────────────
  app.get('/health', async () => ({
    status:  'ok',
    service: 'inventroy-backend',
    version: '1.0.0',
    time:    new Date().toISOString(),
  }));

  // ── Versioned API routes ──────────────────────────────────────────
  app.register(async (v1) => {
    v1.register(authRoutes,    { prefix: '/auth' });
    v1.register(productRoutes, { prefix: '/products' });
    v1.register(stockRoutes,   { prefix: '/stock' });
    v1.register(salesRoutes,   { prefix: '/sales' });
    v1.register(syncRoutes,    { prefix: '/sync' });
  }, { prefix: '/v1' });

  // ── Not found handler ─────────────────────────────────────────────
  app.setNotFoundHandler((_request, reply) => {
    reply.code(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Route not found' },
    });
  });

  // ── Global error handler ──────────────────────────────────────────
  app.setErrorHandler((err, request, reply) => {
    // AppError subclasses have a statusCode
    if (err instanceof AppError) {
      logger.warn({ err: { code: err.code, message: err.message, meta: err.meta } }, 'app:error');
      return reply.code(err.statusCode).send(formatError(err));
    }

    // Zod / Fastify validation errors (schema validation at route level)
    if (err.validation) {
      return reply.code(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'Invalid request data', details: err.validation },
      });
    }

    // Postgres errors
    if (err.code === '23505') {
      return reply.code(409).send({
        success: false,
        error: { code: 'CONFLICT', message: 'A record with this identifier already exists' },
      });
    }

    // Unexpected errors — log full stack, return generic message
    logger.error({ err }, 'app:unhandled_error');
    reply.code(500).send({
      success: false,
      error: { code: 'INTERNAL_ERROR', message: 'An unexpected error occurred' },
    });
  });

  return app;
}
