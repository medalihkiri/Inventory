/** Auth controller — thin layer between routes and service */
import * as authService from './auth.service.js';
import { validate } from '../../middleware/validate.js';
import { registerSchema, loginSchema, refreshSchema, logoutSchema } from './auth.schema.js';

export async function registerHandler(request, reply) {
  const data   = validate(registerSchema, request.body);
  const result = await authService.register(data, request.server.jwt.sign.bind(request.server.jwt));
  return reply.code(201).send({ success: true, data: result });
}

export async function loginHandler(request, reply) {
  const data   = validate(loginSchema, request.body);
  const result = await authService.login(data, request.server.jwt.sign.bind(request.server.jwt));
  return reply.send({ success: true, data: result });
}

export async function refreshHandler(request, reply) {
  const { refreshToken } = validate(refreshSchema, request.body);
  const tokens = await authService.refresh(refreshToken, request.server.jwt.sign.bind(request.server.jwt));
  return reply.send({ success: true, data: tokens });
}

export async function logoutHandler(request, reply) {
  const { refreshToken } = validate(logoutSchema, request.body);
  await authService.logout(refreshToken);
  return reply.send({ success: true, message: 'Logged out successfully' });
}

export async function getMeHandler(request, reply) {
  const user = await authService.getMe(request.user.sub, request.merchantId);
  return reply.send({ success: true, data: user });
}

export async function createUserHandler(request, reply) {
  // Only admins can create users
  if (request.user.role !== 'admin') {
    return reply.code(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Only admins can create users' } });
  }
  
  const result = await authService.createUser(request.merchantId, request.body);
  return reply.code(201).send({ success: true, data: result });
}
