/** Sync routes — /v1/sync/* */
import { authenticate } from '../../middleware/authenticate.js';
import { injectTenant } from '../../middleware/tenant.js';
import { pushHandler, pullHandler, ackHandler, statusHandler } from './sync.controller.js';

const AUTH = { preHandler: [authenticate, injectTenant] };

export default async function syncRoutes(fastify) {
  fastify.post('/push',   AUTH, pushHandler);
  fastify.post('/pull',   AUTH, pullHandler);
  fastify.post('/ack',    AUTH, ackHandler);
  fastify.get('/status',  AUTH, statusHandler);
}
