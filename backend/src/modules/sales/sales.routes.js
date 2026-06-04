/** Sales routes — /v1/sales/* */
import { authenticate } from '../../middleware/authenticate.js';
import { injectTenant } from '../../middleware/tenant.js';
import { listSalesHandler, getSaleHandler, createSaleHandler, voidSaleHandler } from './sales.controller.js';

const AUTH = { preHandler: [authenticate, injectTenant] };

export default async function salesRoutes(fastify) {
  fastify.get('/',                  AUTH, listSalesHandler);
  fastify.get('/:id',               AUTH, getSaleHandler);
  fastify.post('/',                 AUTH, createSaleHandler);
  fastify.patch('/:id/void',        AUTH, voidSaleHandler);
}
