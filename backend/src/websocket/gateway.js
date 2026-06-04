/**
 * WebSocket Gateway — routes scan events from mobile PWA to desktop clients.
 *
 * Connection flow:
 *   1. Client connects: ws://server/ws?token=<accessToken>&role=scanner|desktop
 *   2. Server verifies JWT, registers client in connectedClients map
 *   3. Scanner sends scanEvent → server routes to all desktop clients in same merchant
 *   4. Heartbeat keeps connections alive (60s ping/pong)
 *
 * Rooms:
 *   merchantId → Set of WebSocket connections
 */
import { query } from '../db/index.js';
import { logger } from '../utils/logger.js';

/** Map<merchantId, Map<connectionId, {ws, role, deviceId}>> */
const rooms = new Map();

let connectionCounter = 0;

export function setupWebSocket(fastify) {
  fastify.get('/ws', { websocket: true }, async (connection, request) => {
    const ws = connection.socket;

    // ── Auth: verify JWT from query param ──────────────────────────
    let user;
    try {
      const token = request.query.token;
      if (!token) throw new Error('Missing token');
      user = fastify.jwt.verify(token);
    } catch {
      ws.send(JSON.stringify({ type: 'error', message: 'Unauthorized' }));
      ws.close(1008, 'Unauthorized');
      return;
    }

    const { merchantId, sub: userId, role, deviceId } = user;
    const connId   = `conn_${++connectionCounter}`;
    const clientRole = request.query.role ?? (role === 'admin' ? 'desktop' : 'scanner');

    // ── Register in room ────────────────────────────────────────────
    if (!rooms.has(merchantId)) rooms.set(merchantId, new Map());
    rooms.get(merchantId).set(connId, { ws, role: clientRole, deviceId, userId });

    // Update device push_channel in DB
    if (deviceId) {
      await query(
        `UPDATE devices SET push_channel = $1, last_seen_at = NOW() WHERE id = $2 AND merchant_id = $3`,
        [connId, deviceId, merchantId]
      ).catch(err => logger.warn({ err }, 'ws:device_update_failed'));
    }

    logger.info({ merchantId, connId, clientRole, deviceId }, 'ws:client_connected');

    ws.send(JSON.stringify({
      type: 'connected',
      connectionId: connId,
      message: `Connected as ${clientRole}`,
    }));

    // ── Heartbeat ───────────────────────────────────────────────────
    const pingInterval = setInterval(() => {
      if (ws.readyState === ws.OPEN) ws.ping();
    }, 30_000);

    // ── Message handler ─────────────────────────────────────────────
    ws.on('message', async (raw) => {
      let msg;
      try { msg = JSON.parse(raw.toString()); }
      catch { return ws.send(JSON.stringify({ type: 'error', message: 'Invalid JSON' })); }

      switch (msg.type) {
        case 'scan_event':
          await handleScanEvent(merchantId, connId, msg, ws);
          break;
        case 'pong':
          // Heartbeat response — no-op
          break;
        default:
          ws.send(JSON.stringify({ type: 'error', message: `Unknown event type: ${msg.type}` }));
      }
    });

    // ── Cleanup on disconnect ───────────────────────────────────────
    ws.on('close', async () => {
      clearInterval(pingInterval);
      rooms.get(merchantId)?.delete(connId);
      if (rooms.get(merchantId)?.size === 0) rooms.delete(merchantId);

      if (deviceId) {
        await query(
          `UPDATE devices SET push_channel = NULL WHERE id = $1`,
          [deviceId]
        ).catch(() => {});
      }

      logger.info({ merchantId, connId }, 'ws:client_disconnected');
    });

    ws.on('error', (err) => {
      logger.error({ err, merchantId, connId }, 'ws:error');
    });
  });
}

// ── Scan event handler ────────────────────────────────────────────────────────

async function handleScanEvent(merchantId, sourceConnId, msg, senderWs) {
  const { barcode, targetDeviceId } = msg;
  if (!barcode) {
    return senderWs.send(JSON.stringify({ type: 'error', message: 'barcode is required in scan_event' }));
  }

  const room = rooms.get(merchantId);
  if (!room) {
    return senderWs.send(JSON.stringify({ type: 'error', message: 'No active desktop clients in your merchant room' }));
  }

  const payload = JSON.stringify({
    type:      'scan_event',
    barcode,
    source:    sourceConnId,
    timestamp: new Date().toISOString(),
  });

  let delivered    = 0;
  let targetedSend = false;

  for (const [connId, client] of room.entries()) {
    if (connId === sourceConnId) continue;           // don't echo back to sender
    if (client.role !== 'desktop') continue;         // only send to desktop clients
    if (targetDeviceId && client.deviceId !== targetDeviceId) continue; // specific target

    if (client.ws.readyState === client.ws.OPEN) {
      client.ws.send(payload);
      delivered++;
      targetedSend = true;
    }
  }

  senderWs.send(JSON.stringify({
    type:      'scan_ack',
    barcode,
    delivered,
    timestamp: new Date().toISOString(),
  }));

  logger.info({ merchantId, barcode, delivered }, 'ws:scan_event_routed');
}

/**
 * Broadcast a message to all desktop clients in a merchant room.
 * Called externally (e.g. from sync service) to notify clients.
 */
export function broadcastToMerchant(merchantId, payload) {
  const room = rooms.get(merchantId);
  if (!room) return;
  const msg = JSON.stringify(payload);
  for (const [, client] of room.entries()) {
    if (client.ws.readyState === client.ws.OPEN) {
      client.ws.send(msg);
    }
  }
}

/** Get count of active connections for a merchant */
export function getActiveConnections(merchantId) {
  return rooms.get(merchantId)?.size ?? 0;
}
