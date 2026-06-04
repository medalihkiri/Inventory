/**
 * Conflict Resolver — deterministic Last Write Wins (LWW) by updated_at.
 *
 * Strategy:
 *   - Server clock is authoritative.
 *   - If client record is newer by more than CLOCK_DRIFT_TOLERANCE → client wins.
 *   - Otherwise → server wins (conservative: prevents clock-skew attacks).
 *   - Delete vs Update: whichever has the newer updated_at wins.
 */

/** Maximum allowed clock drift before we trust the client timestamp (ms) */
const CLOCK_DRIFT_TOLERANCE_MS = 5 * 60 * 1000; // 5 minutes

/**
 * Resolve a conflict between a client record and the current server record.
 *
 * @param {object} serverRecord  - Current record from DB (snake_case fields)
 * @param {object} clientRecord  - Record submitted by client (camelCase or snake_case)
 * @returns {{ winner: 'client'|'server', data: object, reason: string }}
 */
export function resolveConflict(serverRecord, clientRecord) {
  const serverTime = new Date(serverRecord.updated_at).getTime();
  const clientTime = parseClientTime(clientRecord.updatedAt ?? clientRecord.updated_at);

  // Handle NaN timestamps (corrupted client data)
  if (isNaN(clientTime)) {
    return { winner: 'server', data: serverRecord, reason: 'invalid_client_timestamp' };
  }

  // Client record is significantly newer → client wins
  if (clientTime > serverTime + CLOCK_DRIFT_TOLERANCE_MS) {
    return { winner: 'client', data: clientRecord, reason: 'client_newer' };
  }

  // Server is newer or within drift tolerance → server wins
  return { winner: 'server', data: serverRecord, reason: 'server_newer_or_drift' };
}

/**
 * Resolve a delete-vs-update conflict.
 * If deletion is newer → delete wins.
 * If update is newer than deletion → resurrect (undelete).
 *
 * @param {object} serverRecord  - Server's current state
 * @param {object} clientRecord  - Client's submitted state
 * @returns {{ action: 'delete'|'update'|'resurrect', data: object }}
 */
export function resolveDeleteConflict(serverRecord, clientRecord) {
  const serverDeletedAt = serverRecord.deleted_at ? new Date(serverRecord.deleted_at).getTime() : null;
  const clientDeletedAt = clientRecord.deletedAt ? new Date(clientRecord.deletedAt).getTime() : null;
  const clientUpdatedAt = parseClientTime(clientRecord.updatedAt ?? clientRecord.updated_at);

  // Client is deleting, server has update — compare timestamps
  if (clientDeletedAt && !serverDeletedAt) {
    const { winner } = resolveConflict(serverRecord, clientRecord);
    return winner === 'client'
      ? { action: 'delete', data: clientRecord }
      : { action: 'update', data: serverRecord };
  }

  // Server deleted, client has update — client wants to resurrect?
  if (serverDeletedAt && !clientDeletedAt) {
    const { winner } = resolveConflict(serverRecord, clientRecord);
    return winner === 'client'
      ? { action: 'resurrect', data: clientRecord }
      : { action: 'delete', data: serverRecord };
  }

  // Both deleted — keep as deleted, use newer timestamp
  if (serverDeletedAt && clientDeletedAt) {
    return { action: 'delete', data: serverRecord };
  }

  // Neither deleted — standard LWW
  const { winner, data } = resolveConflict(serverRecord, clientRecord);
  return { action: 'update', data };
}

/**
 * Build a conflict summary for logging and client response.
 * @param {string} entityType
 * @param {string} entityId
 * @param {'client'|'server'} winner
 * @param {string} reason
 * @returns {object}
 */
export function buildConflictRecord(entityType, entityId, winner, reason) {
  return {
    entityType,
    entityId,
    winner,
    reason,
    resolvedAt: new Date().toISOString(),
  };
}

function parseClientTime(val) {
  if (!val) return NaN;
  const ms = new Date(val).getTime();
  return isNaN(ms) ? NaN : ms;
}
