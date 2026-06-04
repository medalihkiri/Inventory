/** Zod schemas for Product endpoints */
import { z } from 'zod';

export const createProductSchema = z.object({
  id:          z.string().uuid().optional(),   // client can supply UUID (for offline-created products)
  barcode:     z.string().max(50).optional(),
  name:        z.string().min(1).max(200).trim(),
  description: z.string().max(1000).optional(),
  category:    z.string().max(100).optional(),
  unitPrice:   z.coerce.number().min(0).max(999_999_999),
  imageUrl:    z.string().url().optional(),
  deviceId:    z.string().uuid().optional(),
  createdAt:   z.string().datetime().optional(),  // offline-created timestamp
  updatedAt:   z.string().datetime().optional(),
});

export const updateProductSchema = createProductSchema.partial().omit({ id: true, deviceId: true });

export const productQuerySchema = z.object({
  q:        z.string().optional(),      // name search
  category: z.string().optional(),
  page:     z.coerce.number().int().positive().default(1),
  limit:    z.coerce.number().int().min(1).max(200).default(50),
  deleted:  z.coerce.boolean().default(false), // include soft-deleted
});

export const barcodeParamSchema = z.object({
  code: z.string().min(1).max(100),
});
