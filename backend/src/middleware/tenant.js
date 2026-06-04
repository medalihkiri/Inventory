/**
 * Tenant isolation middleware.
 * Ensures all requests can only access data belonging to the authenticated merchant.
 *
 * Usage:
 *   Every protected route MUST use authenticate first, then this middleware
 *   is available via request.merchantId for service-layer queries.
 *
 * CRITICAL RULE: Never trust a merchantId from the request body/params.
 *   Always use request.user.merchantId injected here.
 */

import { TenantMismatchError } from '../utils/errors.js';

/**
 * Injects request.merchantId from the JWT payload.
 * Call after authenticate().
 */
export async function injectTenant(request) {
  // JWT payload set by @fastify/jwt: { sub, merchantId, role, deviceId }
  request.merchantId = request.user.merchantId;
  request.userId     = request.user.sub;
  request.deviceId   = request.user.deviceId ?? null;
  request.userRole   = request.user.role;
}

/**
 * Validates that a given merchantId parameter/body field matches the JWT merchantId.
 * Use when client explicitly sends a merchantId and you want to double-check.
 * @param {string} clientMerchantId
 * @param {import('fastify').FastifyRequest} request
 */
export function assertSameTenant(clientMerchantId, request) {
  if (clientMerchantId !== request.merchantId) {
    throw new TenantMismatchError();
  }
}
