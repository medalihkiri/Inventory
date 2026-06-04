/** Sync controller */
import * as syncService from './sync.service.js';
import { validate } from '../../middleware/validate.js';
import { pushSchema, pullSchema, ackSchema } from './sync.schema.js';

export async function pushHandler(request, reply) {
  const data   = validate(pushSchema, request.body);
  const result = await syncService.pushRecords(request.merchantId, data.deviceId, data.entities);
  return reply.send({ success: true, data: result });
}

export async function pullHandler(request, reply) {
  const body   = validate(pullSchema, request.body);
  const result = await syncService.pullRecords(
    request.merchantId,
    body.deviceId,
    body.checkpoints,
    body.limit,
  );
  return reply.send({ success: true, data: result });
}

export async function ackHandler(request, reply) {
  const body = validate(ackSchema, request.body);
  await syncService.acknowledgeSync(request.merchantId, body.deviceId, body.checkpoints);
  return reply.send({ success: true, message: 'Checkpoints updated' });
}

export async function statusHandler(request, reply) {
  const status = await syncService.getSyncStatus(request.merchantId, request.deviceId);
  return reply.send({ success: true, data: status });
}
