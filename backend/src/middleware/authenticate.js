/**
 * JWT authentication middleware.
 * Adds request.user = { id, merchantId, role, deviceId } on every authenticated route.
 */
import { AuthenticationError } from '../utils/errors.js';

/**
 * Fastify hook — verifies the Authorization: Bearer <token> header.
 * Must be registered as a preHandler on protected routes.
 */
export async function authenticate(request, reply) {
  try {
    await request.jwtVerify();
  } catch {
    throw new AuthenticationError('Invalid or expired access token');
  }
}

/**
 * Role guard factory.
 * Usage: preHandler: [authenticate, requireRole('admin')]
 * @param {...string} roles - Allowed roles
 * @returns {FastifyHookHandler}
 */
export function requireRole(...roles) {
  return async function (request) {
    if (!roles.includes(request.user?.role)) {
      const { ForbiddenError } = await import('../utils/errors.js');
      throw new ForbiddenError(
        `This action requires one of the following roles: ${roles.join(', ')}`
      );
    }
  };
}
