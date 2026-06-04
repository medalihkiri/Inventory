/**
 * Centralised application error classes.
 * Each subclass maps to a specific HTTP status code.
 * fastify's error handler picks these up automatically.
 */

export class AppError extends Error {
  /**
   * @param {string}  message    - Human-readable error message
   * @param {number}  statusCode - HTTP status code
   * @param {string}  code       - Machine-readable error code for clients
   * @param {object}  [meta]     - Optional extra context (never exposed to clients)
   */
  constructor(message, statusCode = 500, code = 'INTERNAL_ERROR', meta = {}) {
    super(message);
    this.name = this.constructor.name;
    this.statusCode = statusCode;
    this.code = code;
    this.meta = meta;
  }
}

export class ValidationError extends AppError {
  constructor(message, details = []) {
    super(message, 400, 'VALIDATION_ERROR');
    this.details = details;
  }
}

export class AuthenticationError extends AppError {
  constructor(message = 'Authentication required') {
    super(message, 401, 'UNAUTHENTICATED');
  }
}

export class ForbiddenError extends AppError {
  constructor(message = 'You do not have permission to perform this action') {
    super(message, 403, 'FORBIDDEN');
  }
}

export class NotFoundError extends AppError {
  constructor(resource = 'Resource') {
    super(`${resource} not found`, 404, 'NOT_FOUND');
  }
}

export class ConflictError extends AppError {
  constructor(message = 'Resource already exists') {
    super(message, 409, 'CONFLICT');
  }
}

export class TenantMismatchError extends AppError {
  constructor() {
    super('Tenant isolation violation', 403, 'TENANT_MISMATCH');
  }
}

export class SyncError extends AppError {
  constructor(message, details = []) {
    super(message, 422, 'SYNC_ERROR');
    this.details = details;
  }
}

/** Format an AppError into the standard API response body */
export function formatError(err) {
  return {
    success: false,
    error: {
      code:    err.code    ?? 'INTERNAL_ERROR',
      message: err.message ?? 'An unexpected error occurred',
      ...(err.details ? { details: err.details } : {}),
    },
  };
}
