/**
 * Application configuration — loaded from environment variables.
 * Validates all required vars at startup and exits if any are missing/invalid.
 */
import { z } from 'zod';
import 'dotenv/config';

const schema = z.object({
  NODE_ENV:   z.enum(['development', 'production', 'test']).default('development'),
  PORT:       z.coerce.number().int().positive().default(3000),

  // Database
  DATABASE_URL: z.string().url('DATABASE_URL must be a valid postgresql:// URL'),

  // JWT
  JWT_SECRET:          z.string().min(32, 'JWT_SECRET must be at least 32 characters'),
  JWT_ACCESS_EXPIRES:  z.string().default('15m'),
  JWT_REFRESH_EXPIRES: z.string().default('30d'),

  // CORS — comma-separated origins or '*'
  CORS_ORIGIN: z.string().default('*'),

  // Rate limiting
  RATE_LIMIT_MAX:       z.coerce.number().int().positive().default(100),
  RATE_LIMIT_WINDOW:    z.string().default('1 minute'),
  AUTH_RATE_LIMIT_MAX:  z.coerce.number().int().positive().default(10),
  AUTH_RATE_LIMIT_WINDOW: z.string().default('1 minute'),

  // Logging
  LOG_LEVEL: z.enum(['trace','debug','info','warn','error','fatal']).default('info'),
});

const result = schema.safeParse(process.env);

if (!result.success) {
  console.error('\n❌  Invalid environment configuration:');
  const formatted = result.error.format();
  for (const [key, val] of Object.entries(formatted)) {
    if (key === '_errors') continue;
    console.error(`   ${key}: ${val._errors?.join(', ')}`);
  }
  console.error('\nFix your .env file and restart.\n');
  process.exit(1);
}

export const config = Object.freeze(result.data);

// Derived helpers
export const isDev  = config.NODE_ENV === 'development';
export const isProd = config.NODE_ENV === 'production';
export const isTest = config.NODE_ENV === 'test';
