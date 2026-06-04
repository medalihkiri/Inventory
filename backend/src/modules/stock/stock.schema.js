/** Stock Zod schemas */
import { z } from 'zod';

export const movementSchema = z.object({
  productId:   z.string().uuid(),
  type:        z.enum(['in', 'out', 'adjust', 'return']),
  quantity:    z.number().int().min(1),
  location:    z.string().max(100).default('main'),
  note:        z.string().max(500).optional(),
  referenceId: z.string().uuid().optional(),
});

export const stockQuerySchema = z.object({
  productId: z.string().uuid().optional(),
  location:  z.string().optional(),
  lowStock:  z.coerce.boolean().default(false),
  page:      z.coerce.number().int().positive().default(1),
  limit:     z.coerce.number().int().min(1).max(200).default(50),
});

export const movementQuerySchema = z.object({
  productId: z.string().uuid().optional(),
  type:      z.enum(['in','out','adjust','sale','return']).optional(),
  from:      z.string().datetime().optional(),
  to:        z.string().datetime().optional(),
  page:      z.coerce.number().int().positive().default(1),
  limit:     z.coerce.number().int().min(1).max(200).default(50),
});
