/**
 * Structured logger — wraps Pino with consistent defaults.
 * In production: JSON output for log aggregators (Render, Logtail, etc.)
 * In development: pretty-printed output
 */
import pino from 'pino';
import { config } from '../config.js';

export const logger = pino({
  level: config.LOG_LEVEL,
  // In development output readable logs; in production raw JSON
  transport: config.NODE_ENV === 'development'
    ? { target: 'pino-pretty', options: { colorize: true, translateTime: 'HH:MM:ss' } }
    : undefined,
  base: { service: 'inventroy-backend', env: config.NODE_ENV },
  timestamp: pino.stdTimeFunctions.isoTime,
  serializers: {
    req(req) {
      return {
        method: req.method,
        url: req.url,
        remoteAddress: req.ip,
      };
    },
    res(res) {
      return { statusCode: res.statusCode };
    },
    err: pino.stdSerializers.err,
  },
  redact: {
    paths: ['req.headers.authorization', 'body.password', 'body.passwordHash'],
    censor: '[REDACTED]',
  },
});
