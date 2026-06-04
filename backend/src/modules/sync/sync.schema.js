/** Sync Zod schemas */
import { z } from 'zod';

const syncRecordSchema = z.object({
  id:        z.string().uuid(),
  updatedAt: z.string().datetime(),
  deletedAt: z.string().datetime().nullable().optional(),
}).passthrough(); // allow all other entity fields

export const pushSchema = z.object({
  deviceId: z.string().uuid(),
  entities: z.object({
    products:     z.array(syncRecordSchema).optional().default([]),
    stock_levels: z.array(syncRecordSchema).optional().default([]),
    sales:        z.array(syncRecordSchema).optional().default([]),
    sale_items:   z.array(syncRecordSchema).optional().default([]),
  }),
});

export const pullSchema = z.object({
  deviceId:    z.string().uuid(),
  checkpoints: z.object({
    products:     z.string().datetime().optional().nullable(),
    stock_levels: z.string().datetime().optional().nullable(),
    sales:        z.string().datetime().optional().nullable(),
    sale_items:   z.string().datetime().optional().nullable(),
  }).optional().default({}),
  limit: z.coerce.number().int().min(1).max(1000).default(500),
});

export const ackSchema = z.object({
  deviceId:    z.string().uuid(),
  checkpoints: z.object({
    products:     z.string().datetime().nullable().optional(),
    stock_levels: z.string().datetime().nullable().optional(),
    sales:        z.string().datetime().nullable().optional(),
    sale_items:   z.string().datetime().nullable().optional(),
  }),
});
