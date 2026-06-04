/** Stock controller */
import * as stockService from './stock.service.js';
import { validate } from '../../middleware/validate.js';
import { movementSchema, stockQuerySchema, movementQuerySchema } from './stock.schema.js';

export async function listStockHandler(request, reply) {
  const q      = validate(stockQuerySchema, request.query);
  const result = await stockService.listStock(request.merchantId, q);
  return reply.send({ success: true, data: result });
}

export async function getStockLevelHandler(request, reply) {
  const { productId } = request.params;
  const { location }  = request.query;
  const level = await stockService.getStockLevel(request.merchantId, productId, location ?? 'main');
  return reply.send({ success: true, data: level });
}

export async function applyMovementHandler(request, reply) {
  const data   = validate(movementSchema, request.body);
  const result = await stockService.applyMovement(
    request.merchantId, request.userId, request.deviceId, data
  );
  return reply.code(201).send({ success: true, data: result });
}

export async function listMovementsHandler(request, reply) {
  const q      = validate(movementQuerySchema, request.query);
  const result = await stockService.listMovements(request.merchantId, q);
  return reply.send({ success: true, data: result });
}
