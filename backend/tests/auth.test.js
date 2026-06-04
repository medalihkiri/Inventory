/**
 * Auth integration tests.
 * Tests the full register → login → refresh → logout flow.
 */
import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { getApp, cleanupTestMerchant } from './setup.js';

const TEST_MERCHANT = 'test-auth-merchant';
const TEST_EMAIL    = 'testauth@inventroy.test';
const TEST_PASSWORD = 'SecurePass1';

let app;
let accessToken;
let refreshToken;
let deviceId;

describe('Auth Flow', () => {
  beforeAll(async () => {
    app = await getApp();
    await cleanupTestMerchant(TEST_MERCHANT);
  });

  afterAll(async () => {
    await cleanupTestMerchant(TEST_MERCHANT);
  });

  it('POST /v1/auth/register — creates merchant + admin user', async () => {
    const res = await app.inject({
      method: 'POST',
      url:    '/v1/auth/register',
      payload: {
        merchantName: 'Test Auth Merchant',
        email:        TEST_EMAIL,
        password:     TEST_PASSWORD,
        fullName:     'Test Admin',
        deviceName:   'Test Desktop',
      },
    });

    expect(res.statusCode).toBe(201);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.accessToken).toBeDefined();
    expect(body.data.refreshToken).toBeDefined();
    expect(body.data.merchant.slug).toContain('test-auth');
    expect(body.data.user.role).toBe('admin');

    accessToken  = body.data.accessToken;
    refreshToken = body.data.refreshToken;
    deviceId     = body.data.deviceId;
  });

  it('POST /v1/auth/register — rejects duplicate email', async () => {
    const res = await app.inject({
      method:  'POST',
      url:     '/v1/auth/register',
      payload: { merchantName: 'Another', email: TEST_EMAIL, password: TEST_PASSWORD },
    });
    expect(res.statusCode).toBe(409);
  });

  it('POST /v1/auth/login — authenticates with correct credentials', async () => {
    const res = await app.inject({
      method:  'POST',
      url:     '/v1/auth/login',
      payload: { email: TEST_EMAIL, password: TEST_PASSWORD, deviceId },
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.data.accessToken).toBeDefined();
    accessToken  = body.data.accessToken;
    refreshToken = body.data.refreshToken;
  });

  it('POST /v1/auth/login — rejects wrong password', async () => {
    const res = await app.inject({
      method:  'POST',
      url:     '/v1/auth/login',
      payload: { email: TEST_EMAIL, password: 'wrongpassword' },
    });
    expect(res.statusCode).toBe(401);
  });

  it('GET /v1/auth/me — returns authenticated user profile', async () => {
    const res = await app.inject({
      method:  'GET',
      url:     '/v1/auth/me',
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.email).toBe(TEST_EMAIL);
  });

  it('POST /v1/auth/refresh — rotates refresh token', async () => {
    const res = await app.inject({
      method:  'POST',
      url:     '/v1/auth/refresh',
      payload: { refreshToken },
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.data.accessToken).toBeDefined();
    expect(body.data.refreshToken).not.toBe(refreshToken); // must be new
    accessToken  = body.data.accessToken;
    refreshToken = body.data.refreshToken;
  });

  it('POST /v1/auth/logout — revokes refresh token', async () => {
    const res = await app.inject({
      method:  'POST',
      url:     '/v1/auth/logout',
      headers: { Authorization: `Bearer ${accessToken}` },
      payload: { refreshToken },
    });
    expect(res.statusCode).toBe(200);

    // Attempt to use revoked refresh token — must fail
    const retryRes = await app.inject({
      method:  'POST',
      url:     '/v1/auth/refresh',
      payload: { refreshToken },
    });
    expect(retryRes.statusCode).toBe(401);
  });
});
