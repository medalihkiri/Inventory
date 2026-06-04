-- Migration: 004_username_login.sql
-- Description: Ensure full_name is unique per merchant to allow it as a login identifier.

-- We already have an index on email.
-- Adding a unique index for full_name per merchant.
CREATE UNIQUE INDEX idx_users_full_name_unique ON users(merchant_id, full_name) WHERE deleted_at IS NULL;
