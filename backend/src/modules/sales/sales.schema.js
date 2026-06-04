/** Sales Zod schemas */
import { z } from 'zod';

const saleItemSchema = z.object({
  productId:   z.string().uuid(),
  quantity:    z.number().int().min(1),
  unitPrice:   z.number().min(0),
  productName: z.string().optional(), // override / snapshot
});

export const createSaleSchema = z.object({
  id:       z.string().uuid().optional(),  // offline-created UUID
  items:    z.array(saleItemSchema).min(1, 'Sale must have at least one item'),
  discount: z.number().min(0).default(0),
  notes:    z.string().max(500).optional(),
  createdAt: z.string().datetime().optional(),
});

export const saleQuerySchema = z.object({
  status: z.enum(['pending','completed','voided']).optional(),
  from:   z.string().datetime().optional(),
  to:     z.string().datetime().optional(),
  page:   z.coerce.number().int().positive().default(1),
  limit:  z.coerce.number().int().min(1).max(200).default(50),
});

export const voidSaleSchema = z.object({
  reason: z.string().max(200).optional(),
});
