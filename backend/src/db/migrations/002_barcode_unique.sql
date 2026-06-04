-- Migration: 002_barcode_unique.sql
-- Description: Enforce unique barcodes per merchant for non-deleted products.

-- Drop the previous non-unique index
DROP INDEX IF EXISTS idx_products_barcode;

-- Create a UNIQUE partial index
-- This ensures a barcode can only exist once per merchant, 
-- but multiple products can have no barcode (NULL).
CREATE UNIQUE INDEX idx_products_barcode_unique 
ON products(merchant_id, barcode) 
WHERE barcode IS NOT NULL AND deleted_at IS NULL;
