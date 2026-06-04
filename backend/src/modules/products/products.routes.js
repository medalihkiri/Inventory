/** Products routes — /v1/products/* */
import { authenticate } from '../../middleware/authenticate.js';
import { injectTenant } from '../../middleware/tenant.js';
import {
  listProductsHandler, findByBarcodeHandler, getProductHandler,
  createProductHandler, updateProductHandler, deleteProductHandler,
} from './products.controller.js';

const AUTH = { preHandler: [authenticate, injectTenant] };

export default async function productRoutes(fastify) {
  fastify.get('/',              AUTH, listProductsHandler);
  fastify.get('/barcode/:code', AUTH, findByBarcodeHandler);
  fastify.get('/:id',           AUTH, getProductHandler);
  fastify.post('/',             AUTH, createProductHandler);
  fastify.put('/:id',           AUTH, updateProductHandler);
  fastify.delete('/:id',        AUTH, deleteProductHandler);
}
