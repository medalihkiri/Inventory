/** Auth routes — /v1/auth/* */
import { authenticate } from '../../middleware/authenticate.js';
import { injectTenant } from '../../middleware/tenant.js';
import {
  registerHandler,
  loginHandler,
  refreshHandler,
  logoutHandler,
  getMeHandler,
  createUserHandler,
} from './auth.controller.js';

export default async function authRoutes(fastify) {
  // POST /v1/auth/register
  fastify.post('/register', { config: { rateLimit: { max: fastify.config?.authRateMax ?? 10, timeWindow: '1 minute' } } }, registerHandler);

  // POST /v1/auth/login
  fastify.post('/login', loginHandler);

  // POST /v1/auth/refresh  (no auth header required — uses refresh token in body)
  fastify.post('/refresh', refreshHandler);

  // POST /v1/auth/logout
  fastify.post('/logout', { preHandler: [authenticate, injectTenant] }, logoutHandler);

  // GET /v1/auth/me
  fastify.get('/me', { preHandler: [authenticate, injectTenant] }, getMeHandler);

  // POST /v1/auth/users (Add staff member)
  fastify.post('/users', { preHandler: [authenticate, injectTenant] }, createUserHandler);
}
