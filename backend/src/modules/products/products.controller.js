/** Products controller */
import * as productService from './products.service.js';
import { validate } from '../../middleware/validate.js';
import {
  createProductSchema, updateProductSchema, productQuerySchema, barcodeParamSchema,
} from './products.schema.js';

export async function listProductsHandler(request, reply) {
  const query  = validate(productQuerySchema, request.query);
  const result = await productService.listProducts(request.merchantId, query);
  return reply.send({ success: true, data: result });
}

export async function findByBarcodeHandler(request, reply) {
  const { code } = validate(barcodeParamSchema, request.params);
  const product  = await productService.findByBarcode(request.merchantId, code);
  if (!product) return reply.code(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'No product with this barcode' } });
  return reply.send({ success: true, data: product });
}

export async function getProductHandler(request, reply) {
  const product = await productService.getProduct(request.merchantId, request.params.id);
  return reply.send({ success: true, data: product });
}

export async function createProductHandler(request, reply) {
  const data    = validate(createProductSchema, request.body);
  const product = await productService.createProduct(request.merchantId, request.deviceId, data);
  return reply.code(201).send({ success: true, data: product });
}

export async function updateProductHandler(request, reply) {
  const data    = validate(updateProductSchema, request.body);
  const product = await productService.updateProduct(request.merchantId, request.params.id, data);
  return reply.send({ success: true, data: product });
}

export async function deleteProductHandler(request, reply) {
  await productService.deleteProduct(request.merchantId, request.params.id);
  return reply.code(204).send();
}
