/** Zod schemas for Auth endpoints */
import { z } from 'zod';

export const registerSchema = z.object({
  merchantName: z.string().min(2).max(100).trim(),
  email:        z.string().email().toLowerCase().trim(),
  password:     z.string()
    .min(8, 'Password must be at least 8 characters')
    .max(128)
    .regex(/[A-Z]/, 'Must contain at least one uppercase letter')
    .regex(/[0-9]/, 'Must contain at least one number'),
  fullName:     z.string().min(2).max(100).trim().optional(),
  deviceName:   z.string().min(1).max(80).trim().default('Desktop'),
});

export const loginSchema = z.object({
  email:      z.string().email().toLowerCase().trim(),
  password:   z.string().min(1),
  deviceName: z.string().min(1).max(80).trim().optional().default('Desktop'),
  deviceId:   z.string().uuid().optional(),  // existing device ID for refresh
});

export const refreshSchema = z.object({
  refreshToken: z.string().min(1),
});

export const logoutSchema = z.object({
  refreshToken: z.string().min(1),
});
