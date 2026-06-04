-- ═══════════════════════════════════════════════════════════════════
-- Inventroy — Initial Database Schema
-- Migration: 001_initial.sql
-- Currency: TND (Tunisian Dinar) — 3 decimal places (milliemes)
-- Barcodes: EAN-13, EAN-8, Code128, QR, UPC-A, UPC-E, ITF
-- ═══════════════════════════════════════════════════════════════════

-- ── Extensions ────────────────────────────────────────────────────
-- pgcrypto provides gen_random_uuid() (Postgres < 13 compatibility)
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ── Custom Enum Types ──────────────────────────────────────────────
CREATE TYPE user_role            AS ENUM ('admin', 'user');
CREATE TYPE device_platform      AS ENUM ('windows', 'mobile', 'web');
CREATE TYPE stock_movement_type  AS ENUM ('in', 'out', 'adjust', 'sale', 'return');
CREATE TYPE sale_status          AS ENUM ('pending', 'completed', 'voided');
CREATE TYPE sync_entity_type     AS ENUM ('products', 'stock_levels', 'sales', 'sale_items');

-- ═══════════════════════════════════════════════════════════════════
-- HELPER FUNCTIONS
-- ═══════════════════════════════════════════════════════════════════

/** Increments version and sets updated_at on any UPDATE. */
CREATE OR REPLACE FUNCTION fn_increment_version()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.version    := OLD.version + 1;
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

/** Sets updated_at on UPDATE (for tables without version). */
CREATE OR REPLACE FUNCTION fn_set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

-- ═══════════════════════════════════════════════════════════════════
-- MERCHANTS  (tenants)
-- ═══════════════════════════════════════════════════════════════════
CREATE TABLE merchants (
  id         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  name       TEXT        NOT NULL,
  slug       TEXT        NOT NULL UNIQUE,  -- URL-friendly identifier
  is_active  BOOLEAN     NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER trg_merchants_updated
  BEFORE UPDATE ON merchants
  FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

-- ═══════════════════════════════════════════════════════════════════
-- USERS
-- ═══════════════════════════════════════════════════════════════════
CREATE TABLE users (
  id            UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_id   UUID        NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  email         TEXT        NOT NULL UNIQUE,
  password_hash TEXT        NOT NULL,
  role          user_role   NOT NULL DEFAULT 'user',
  full_name     TEXT,
  is_active     BOOLEAN     NOT NULL DEFAULT TRUE,
  last_login_at TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at    TIMESTAMPTZ            -- soft delete
);

CREATE INDEX idx_users_merchant    ON users(merchant_id);
CREATE INDEX idx_users_email       ON users(email);
CREATE INDEX idx_users_active      ON users(merchant_id, is_active) WHERE deleted_at IS NULL;

CREATE TRIGGER trg_users_updated
  BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

-- ═══════════════════════════════════════════════════════════════════
-- REFRESH TOKENS  (JWT rotation with server-side revocation)
-- ═══════════════════════════════════════════════════════════════════
CREATE TABLE refresh_tokens (
  id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash  TEXT        NOT NULL UNIQUE,  -- SHA-256 of the raw token
  device_id   UUID,                         -- nullable (set after device registration)
  expires_at  TIMESTAMPTZ NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  revoked_at  TIMESTAMPTZ                   -- NULL = active
);

CREATE INDEX idx_refresh_user       ON refresh_tokens(user_id);
CREATE INDEX idx_refresh_hash       ON refresh_tokens(token_hash);
CREATE INDEX idx_refresh_expires    ON refresh_tokens(expires_at);

-- Auto-clean expired tokens (run via cron or pg_cron)
-- DELETE FROM refresh_tokens WHERE expires_at < NOW() OR revoked_at IS NOT NULL;

-- ═══════════════════════════════════════════════════════════════════
-- DEVICES
-- ═══════════════════════════════════════════════════════════════════
CREATE TABLE devices (
  id           UUID             PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_id  UUID             NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  user_id      UUID             NOT NULL REFERENCES users(id),
  device_name  TEXT             NOT NULL,
  platform     device_platform  NOT NULL DEFAULT 'windows',
  push_channel TEXT,            -- current WebSocket session ID for routing scan events
  last_seen_at TIMESTAMPTZ,
  created_at   TIMESTAMPTZ      NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_devices_merchant ON devices(merchant_id);
CREATE INDEX idx_devices_user     ON devices(user_id);

-- ═══════════════════════════════════════════════════════════════════
-- PRODUCTS
-- ═══════════════════════════════════════════════════════════════════
CREATE TABLE products (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_id  UUID        NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  barcode      TEXT,                    -- EAN-13/EAN-8/Code128/QR/UPC-A/UPC-E/ITF
  name         TEXT        NOT NULL,
  description  TEXT,
  category     TEXT,
  -- TND uses 3 decimal places (milliemes), NUMERIC(12,3) handles up to 999,999,999.999
  unit_price   NUMERIC(12,3) NOT NULL DEFAULT 0 CHECK (unit_price >= 0),
  image_url    TEXT,
  is_active    BOOLEAN     NOT NULL DEFAULT TRUE,
  -- Sync fields
  version      BIGINT      NOT NULL DEFAULT 1,
  device_id    UUID        REFERENCES devices(id),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at   TIMESTAMPTZ           -- soft delete (synced to clients as tombstone)
);

-- Composite indexes for critical query paths
CREATE INDEX idx_products_merchant         ON products(merchant_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_products_barcode          ON products(merchant_id, barcode) WHERE barcode IS NOT NULL AND deleted_at IS NULL;
CREATE INDEX idx_products_name_search      ON products(merchant_id, lower(name)) WHERE deleted_at IS NULL;
CREATE INDEX idx_products_category        ON products(merchant_id, category) WHERE deleted_at IS NULL;
CREATE INDEX idx_products_updated_sync    ON products(merchant_id, updated_at);  -- includes soft-deleted for sync

CREATE TRIGGER trg_products_version
  BEFORE UPDATE ON products
  FOR EACH ROW EXECUTE FUNCTION fn_increment_version();

-- ═══════════════════════════════════════════════════════════════════
-- STOCK LEVELS  (current quantity per product per location)
-- ═══════════════════════════════════════════════════════════════════
CREATE TABLE stock_levels (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_id  UUID        NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  product_id   UUID        NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  location     TEXT        NOT NULL DEFAULT 'main',  -- warehouse/shelf label
  quantity     INTEGER     NOT NULL DEFAULT 0,
  low_stock_threshold INTEGER DEFAULT 5,             -- alert when below this
  -- Sync fields
  version      BIGINT      NOT NULL DEFAULT 1,
  device_id    UUID        REFERENCES devices(id),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at   TIMESTAMPTZ,
  -- One stock level per product per location per merchant
  UNIQUE (product_id, location)
);

CREATE INDEX idx_stock_merchant     ON stock_levels(merchant_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_stock_product      ON stock_levels(product_id);
CREATE INDEX idx_stock_low          ON stock_levels(merchant_id, quantity) WHERE deleted_at IS NULL;
CREATE INDEX idx_stock_updated_sync ON stock_levels(merchant_id, updated_at);

CREATE TRIGGER trg_stock_version
  BEFORE UPDATE ON stock_levels
  FOR EACH ROW EXECUTE FUNCTION fn_increment_version();

-- ═══════════════════════════════════════════════════════════════════
-- STOCK MOVEMENTS  (append-only audit log — never updated/deleted)
-- ═══════════════════════════════════════════════════════════════════
CREATE TABLE stock_movements (
  id              UUID                 PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_id     UUID                 NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  product_id      UUID                 NOT NULL REFERENCES products(id),
  stock_level_id  UUID                 REFERENCES stock_levels(id),
  type            stock_movement_type  NOT NULL,
  quantity        INTEGER              NOT NULL,   -- positive = add, negative = remove
  quantity_before INTEGER              NOT NULL DEFAULT 0,
  quantity_after  INTEGER              NOT NULL DEFAULT 0,
  note            TEXT,
  reference_id    UUID,               -- sale_id, adjustment_id, etc.
  device_id       UUID                REFERENCES devices(id),
  user_id         UUID                REFERENCES users(id),
  created_at      TIMESTAMPTZ         NOT NULL DEFAULT NOW()
  -- No updated_at — immutable
);

CREATE INDEX idx_movements_merchant ON stock_movements(merchant_id);
CREATE INDEX idx_movements_product  ON stock_movements(merchant_id, product_id);
CREATE INDEX idx_movements_date     ON stock_movements(merchant_id, created_at DESC);
CREATE INDEX idx_movements_type     ON stock_movements(merchant_id, type, created_at DESC);

-- ═══════════════════════════════════════════════════════════════════
-- SALES
-- ═══════════════════════════════════════════════════════════════════
CREATE TABLE sales (
  id           UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_id  UUID         NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  device_id    UUID         REFERENCES devices(id),
  user_id      UUID         REFERENCES users(id),
  -- TND amounts — 3 decimal places
  subtotal     NUMERIC(12,3) NOT NULL DEFAULT 0,
  discount     NUMERIC(12,3) NOT NULL DEFAULT 0,
  total        NUMERIC(12,3) NOT NULL DEFAULT 0,
  notes        TEXT,
  status       sale_status  NOT NULL DEFAULT 'pending',
  -- Sync fields
  version      BIGINT       NOT NULL DEFAULT 1,
  created_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
  deleted_at   TIMESTAMPTZ
);

CREATE INDEX idx_sales_merchant     ON sales(merchant_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_sales_date         ON sales(merchant_id, created_at DESC);
CREATE INDEX idx_sales_status       ON sales(merchant_id, status);
CREATE INDEX idx_sales_updated_sync ON sales(merchant_id, updated_at);

CREATE TRIGGER trg_sales_version
  BEFORE UPDATE ON sales
  FOR EACH ROW EXECUTE FUNCTION fn_increment_version();

-- ═══════════════════════════════════════════════════════════════════
-- SALE ITEMS
-- ═══════════════════════════════════════════════════════════════════
CREATE TABLE sale_items (
  id               UUID          PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_id      UUID          NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  sale_id          UUID          NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
  product_id       UUID          NOT NULL REFERENCES products(id),
  -- Denormalized snapshots (product name/price at time of sale — immutable)
  product_name     TEXT          NOT NULL,
  product_barcode  TEXT,
  quantity         INTEGER       NOT NULL CHECK (quantity > 0),
  unit_price       NUMERIC(12,3) NOT NULL CHECK (unit_price >= 0),
  total            NUMERIC(12,3) NOT NULL CHECK (total >= 0),
  -- Sync fields
  version          BIGINT        NOT NULL DEFAULT 1,
  created_at       TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_sale_items_sale    ON sale_items(sale_id);
CREATE INDEX idx_sale_items_product ON sale_items(product_id);
CREATE INDEX idx_sale_items_merchant ON sale_items(merchant_id);

CREATE TRIGGER trg_sale_items_version
  BEFORE UPDATE ON sale_items
  FOR EACH ROW EXECUTE FUNCTION fn_increment_version();

-- ═══════════════════════════════════════════════════════════════════
-- SYNC CHECKPOINTS  (per device, per entity type)
-- ═══════════════════════════════════════════════════════════════════
CREATE TABLE sync_checkpoints (
  id                   UUID              PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_id          UUID              NOT NULL REFERENCES merchants(id) ON DELETE CASCADE,
  device_id            UUID              NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
  entity_type          sync_entity_type  NOT NULL,
  last_pushed_at       TIMESTAMPTZ,      -- last successful push from this device
  last_pulled_at       TIMESTAMPTZ,      -- last successful pull to this device
  last_pulled_version  BIGINT            NOT NULL DEFAULT 0,
  updated_at           TIMESTAMPTZ       NOT NULL DEFAULT NOW(),
  -- One row per (merchant, device, entity)
  UNIQUE (merchant_id, device_id, entity_type)
);

CREATE INDEX idx_checkpoints_device ON sync_checkpoints(merchant_id, device_id);

CREATE TRIGGER trg_checkpoints_updated
  BEFORE UPDATE ON sync_checkpoints
  FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

-- ═══════════════════════════════════════════════════════════════════
-- SEED: initial data for testing (removed before production)
-- Actual merchants are created via the /auth/register endpoint.
-- ═══════════════════════════════════════════════════════════════════
-- (No seed data in production migration)
