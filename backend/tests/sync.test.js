/**
 * Sync engine unit tests — conflict resolution logic.
 */
import { describe, it, expect } from 'vitest';
import { resolveConflict, resolveDeleteConflict } from '../src/modules/sync/conflict-resolver.js';

const OLDER  = '2026-01-01T10:00:00.000Z';
const NEWER  = '2026-01-01T10:10:00.000Z';
const FUTURE = '2026-01-01T10:20:00.000Z'; // > 5 min drift

describe('Conflict Resolver — LWW', () => {
  it('server wins when server record is newer', () => {
    const server = { updated_at: NEWER  };
    const client = { updatedAt:  OLDER  };
    const { winner } = resolveConflict(server, client);
    expect(winner).toBe('server');
  });

  it('client wins when client record is significantly newer (> 5 min)', () => {
    const server = { updated_at: OLDER  };
    const client = { updatedAt:  FUTURE };
    const { winner } = resolveConflict(server, client);
    expect(winner).toBe('client');
  });

  it('server wins on clock drift within tolerance', () => {
    // Client is 3 min newer — within drift tolerance → server wins
    const server = { updated_at: '2026-01-01T10:00:00Z' };
    const client = { updatedAt:  '2026-01-01T10:03:00Z' };
    const { winner } = resolveConflict(server, client);
    expect(winner).toBe('server');
  });

  it('server wins on invalid client timestamp', () => {
    const server = { updated_at: NEWER };
    const client = { updatedAt:  'not-a-date' };
    const { winner, reason } = resolveConflict(server, client);
    expect(winner).toBe('server');
    expect(reason).toBe('invalid_client_timestamp');
  });
});

describe('Conflict Resolver — Delete vs Update', () => {
  it('client delete wins when client is newer', () => {
    const server = { updated_at: OLDER,  deleted_at: null };
    const client = { updatedAt:  FUTURE, deletedAt: FUTURE };
    const { action } = resolveDeleteConflict(server, client);
    expect(action).toBe('delete');
  });

  it('server update wins when server is newer than client delete', () => {
    const server = { updated_at: FUTURE, deleted_at: null };
    const client = { updatedAt:  OLDER,  deletedAt: OLDER };
    const { action } = resolveDeleteConflict(server, client);
    expect(action).toBe('update');
  });

  it('client update resurrects server-deleted record when client is newer', () => {
    const server = { updated_at: OLDER, deleted_at: OLDER };
    const client = { updatedAt:  FUTURE, deletedAt: null };
    const { action } = resolveDeleteConflict(server, client);
    expect(action).toBe('resurrect');
  });
});
