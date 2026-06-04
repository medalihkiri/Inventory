/** Sales controller */
import * as salesService from './sales.service.js';
import { validate } from '../../middleware/validate.js';
import { createSaleSchema, saleQuerySchema, voidSaleSchema } from './sales.schema.js';

export async function listSalesHandler(request, reply) {
  const q      = validate(saleQuerySchema, request.query);
  const result = await salesService.listSales(request.merchantId, q);
  return reply.send({ success: true, data: result });
}

export async function getSaleHandler(request, reply) {
  const sale = await salesService.getSale(request.merchantId, request.params.id);
  return reply.send({ success: true, data: sale });
}

export async function createSaleHandler(request, reply) {
  const data = validate(createSaleSchema, request.body);
  const sale = await salesService.createSale(request.merchantId, request.userId, request.deviceId, data);
  return reply.code(201).send({ success: true, data: sale });
}

export async function voidSaleHandler(request, reply) {
  const { reason } = validate(voidSaleSchema, request.body ?? {});
  await salesService.voidSale(request.merchantId, request.params.id, request.userId, reason);
  return reply.send({ success: true, message: 'Sale voided' });
}
