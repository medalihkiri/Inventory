/**
 * Zod request validation helper for Fastify.
 * Validates request body, params, or query against a Zod schema.
 * Throws a ValidationError with field-level details on failure.
 */
import { z } from 'zod';
import { ValidationError } from '../utils/errors.js';

/**
 * Validate data against a Zod schema.
 * @param {z.ZodSchema} schema
 * @param {unknown}     data
 * @returns {object} Parsed and sanitized data
 * @throws {ValidationError}
 */
export function validate(schema, data) {
  const result = schema.safeParse(data);
  if (!result.success) {
    const details = result.error.errors.map(e => ({
      field:   e.path.join('.') || 'root',
      message: e.message,
    }));
    throw new ValidationError('Request validation failed', details);
  }
  return result.data;
}

/**
 * Fastify preHandler factory — validate request body.
 * @param {z.ZodSchema} schema
 */
export function validateBody(schema) {
  return async function (request) {
    request.body = validate(schema, request.body);
  };
}

/**
 * Fastify preHandler factory — validate query params.
 * @param {z.ZodSchema} schema
 */
export function validateQuery(schema) {
  return async function (request) {
    request.query = validate(schema, request.query);
  };
}

/**
 * Fastify preHandler factory — validate route params.
 * @param {z.ZodSchema} schema
 */
export function validateParams(schema) {
  return async function (request) {
    request.params = validate(schema, request.params);
  };
}

// ─── Shared Zod schemas ─────────────────────────────────────────────
export const uuidParam = z.object({
  id: z.string().uuid('Invalid UUID format'),
});

export const paginationQuery = z.object({
  page:  z.coerce.number().int().positive().default(1),
  limit: z.coerce.number().int().min(1).max(200).default(50),
});
