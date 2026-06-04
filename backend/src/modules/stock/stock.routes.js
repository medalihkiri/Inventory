/** Stock routes — /v1/stock/* */
import { authenticate } from '../../middleware/authenticate.js';
import { injectTenant } from '../../middleware/tenant.js';
import { listStockHandler, getStockLevelHandler, applyMovementHandler, listMovementsHandler } from './stock.controller.js';

const AUTH = { preHandler: [authenticate, injectTenant] };

export default async function stockRoutes(fastify) {
  fastify.get('/',                    AUTH, listStockHandler);
  fastify.get('/:productId',          AUTH, getStockLevelHandler);
  fastify.post('/movement',           AUTH, applyMovementHandler);
  fastify.get('/movements',           AUTH, listMovementsHandler);
}
