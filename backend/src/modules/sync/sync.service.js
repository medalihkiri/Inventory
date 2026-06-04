/**
 * Sync Service — Bidirectional sync engine (CRITICAL).
 *
 * Protocol:
 *   1. PUSH: Client → Server   (dirty local records → server, returns conflicts)
 *   2. PULL: Server → Client   (delta since last checkpoint)
 *   3. ACK:  Client → Server   (client confirms apply, updates checkpoint)
 *
 * Idempotency: All operations are safe to retry.
 * Conflict resolution: LWW by updated_at (see conflict-resolver.js).
 * Max records per request: configurable via limit param.
 */
import { query, transaction } from '../../db/index.js';
import { resolveConflict, resolveDeleteConflict, buildConflictRecord } from './conflict-resolver.js';
import { SyncError } from '../../utils/errors.js';
import { logger } from '../../utils/logger.js';

/** Entity configuration — table name and mutable columns for each entity type */
const ENTITY_CONFIG = {
  products: {
    table:   'products',
    columns: ['barcode', 'name', 'description', 'category', 'unit_price', 'image_url', 'is_active', 'deleted_at'],
  },
  stock_levels: {
    table:   'stock_levels',
    columns: ['quantity', 'location', 'low_stock_threshold', 'deleted_at'],
  },
  sales: {
    table:   'sales',
    columns: ['subtotal', 'discount', 'total', 'notes', 'status', 'deleted_at'],
  },
  sale_items: {
    table:   'sale_items',
    columns: ['quantity', 'unit_price', 'total'],
  },
};

// ─── PUSH ────────────────────────────────────────────────────────────────────

/**
 * Process dirty client records.
 * Returns list of resolved conflicts for client to apply.
 *
 * Guarantees:
 *  - Each record is processed independently (partial success is OK)
 *  - Errors on individual records are caught and logged (not fatal)
 *  - merchant_id is injected from JWT (never trusted from client)
 */
export async function pushRecords(merchantId, deviceId, entities) {
  const conflicts = [];
  const applied   = { products: 0, stock_levels: 0, sales: 0, sale_items: 0 };
  const errors    = [];

  for (const [entityType, records] of Object.entries(entities)) {
    if (!records?.length) continue;
    if (!ENTITY_CONFIG[entityType]) continue;

    const cfg = ENTITY_CONFIG[entityType];

    for (const clientRecord of records) {
      try {
        const result = await pushSingleRecord(merchantId, deviceId, entityType, cfg, clientRecord);
        if (result.conflict) conflicts.push(result.conflict);
        else applied[entityType]++;
      } catch (err) {
        logger.error({ err, entityType, id: clientRecord.id }, 'sync:push:record_error');
        errors.push({ entityType, id: clientRecord.id, error: err.message });
      }
    }
  }

  logger.info({ merchantId, deviceId, applied, conflicts: conflicts.length }, 'sync:push:complete');
  return { applied, conflicts, errors };
}

async function pushSingleRecord(merchantId, deviceId, entityType, cfg, clientRecord) {
  const { id, updatedAt, deletedAt, ...fields } = clientRecord;

  // Fetch existing record from server
  const { rows } = await query(
    `SELECT * FROM ${cfg.table} WHERE id = $1 AND merchant_id = $2`,
    [id, merchantId]
  );
  const serverRecord = rows[0] ?? null;

  if (!serverRecord) {
    // New record — INSERT
    await insertRecord(cfg.table, merchantId, deviceId, id, clientRecord);
    return { conflict: null };
  }

  // Resolve conflict
  const hasDeleteInvolved = !!(clientRecord.deletedAt || serverRecord.deleted_at);
  let resolution;
  if (hasDeleteInvolved) {
    const { action, data } = resolveDeleteConflict(serverRecord, clientRecord);
    resolution = { winner: action === 'delete' && !data.deleted_at ? 'server' : (action === 'client_wins' ? 'client' : 'server'), action, data };
  } else {
    const { winner, reason } = resolveConflict(serverRecord, clientRecord);
    resolution = { winner, action: 'update', data: winner === 'client' ? clientRecord : serverRecord, reason };
  }

  if (resolution.winner === 'client' || resolution.action === 'resurrect') {
    // Client wins — apply update
    await updateRecord(cfg, merchantId, id, clientRecord);
    return { conflict: null };
  }

  // Server wins — report conflict so client can adopt server version
  const conflictRecord = buildConflictRecord(entityType, id, 'server', resolution.reason ?? 'server_newer');
  conflictRecord.serverData  = serverRecord;
  return { conflict: conflictRecord };
}

async function insertRecord(table, merchantId, deviceId, id, record) {
  // Build dynamic INSERT — only include recognized columns to prevent injection
  const safeColumns  = getAllowedColumns(table);
  const insertCols   = ['id', 'merchant_id', 'device_id'];
  const insertVals   = [id, merchantId, deviceId];
  const placeholders = ['$1', '$2', '$3'];
  let   idx          = 4;

  for (const col of safeColumns) {
    const clientKey = snakeToCamel(col);
    const val = record[clientKey] ?? record[col];
    if (val !== undefined) {
      insertCols.push(col);
      insertVals.push(val);
      placeholders.push(`$${idx++}`);
    }
  }

  const sql = `
    INSERT INTO ${table} (${insertCols.join(', ')})
    VALUES (${placeholders.join(', ')})
    ON CONFLICT (id) DO NOTHING
  `;
  await query(sql, insertVals);
}

async function updateRecord(cfg, merchantId, id, clientRecord) {
  const setParts = [];
  const vals     = [id, merchantId];
  let   idx      = 3;

  for (const col of cfg.columns) {
    const clientKey = snakeToCamel(col);
    const val = clientRecord[clientKey] ?? clientRecord[col];
    if (val !== undefined) {
      setParts.push(`${col} = $${idx++}`);
      vals.push(val);
    }
  }

  if (!setParts.length) return;

  await query(
    `UPDATE ${cfg.table} SET ${setParts.join(', ')} WHERE id = $1 AND merchant_id = $2`,
    vals
  );
}

// ─── PULL ────────────────────────────────────────────────────────────────────

/**
 * Fetch all records changed since the device's last checkpoint.
 * Returns at most `limit` records per entity type.
 * Includes soft-deleted records so clients can tombstone them.
 */
export async function pullRecords(merchantId, deviceId, checkpoints, limit) {
  const result = {};

  for (const entityType of Object.keys(ENTITY_CONFIG)) {
    const cfg        = ENTITY_CONFIG[entityType];
    const checkpoint = checkpoints[entityType];

    const params = [merchantId, limit];
    let since    = 'updated_at > $3';
    if (checkpoint) {
      params.push(checkpoint);
    } else {
      // First sync — pull everything
      since = '1=1';
      params.pop(); // remove limit duplicate issue
      params.push(limit);
    }

    const sql = checkpoint
      ? `SELECT * FROM ${cfg.table} WHERE merchant_id = $1 AND updated_at > $3 ORDER BY updated_at ASC LIMIT $2`
      : `SELECT * FROM ${cfg.table} WHERE merchant_id = $1 ORDER BY updated_at ASC LIMIT $2`;

    const { rows } = await query(sql, checkpoint ? [merchantId, limit, checkpoint] : [merchantId, limit]);
    result[entityType] = rows;
  }

  logger.info(
    { merchantId, deviceId, counts: Object.fromEntries(Object.entries(result).map(([k,v]) => [k, v.length])) },
    'sync:pull:complete'
  );

  return result;
}

// ─── ACK ─────────────────────────────────────────────────────────────────────

/**
 * Update sync checkpoints after client has applied the pulled records.
 * Idempotent — safe to call multiple times.
 */
export async function acknowledgeSync(merchantId, deviceId, checkpoints) {
  const now = new Date().toISOString();
  for (const [entityType, timestamp] of Object.entries(checkpoints)) {
    if (!timestamp) continue;
    await query(
      `INSERT INTO sync_checkpoints (merchant_id, device_id, entity_type, last_pulled_at)
       VALUES ($1, $2, $3, $4)
       ON CONFLICT (merchant_id, device_id, entity_type)
       DO UPDATE SET last_pulled_at = EXCLUDED.last_pulled_at, updated_at = NOW()`,
      [merchantId, deviceId, entityType, timestamp]
    );
  }
  logger.info({ merchantId, deviceId }, 'sync:ack:complete');
}

/**
 * Get current sync status for a device.
 */
export async function getSyncStatus(merchantId, deviceId) {
  const { rows } = await query(
    `SELECT entity_type, last_pushed_at, last_pulled_at, updated_at
     FROM sync_checkpoints
     WHERE merchant_id = $1 AND device_id = $2`,
    [merchantId, deviceId]
  );
  return rows;
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

function snakeToCamel(str) {
  return str.replace(/_([a-z])/g, (_, c) => c.toUpperCase());
}

function getAllowedColumns(table) {
  const cfg = Object.values(ENTITY_CONFIG).find(c => c.table === table);
  return cfg ? cfg.columns : [];
}
