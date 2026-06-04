import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { getApp, cleanupTestMerchant } from './setup.js';

const TEST_MERCHANT = 'test-products-merchant';

describe('Products API', () => {
  let app;
  let authHeaders;
  let productId;

  beforeAll(async () => {
    app = await getApp();
    await cleanupTestMerchant(TEST_MERCHANT);

    // Register a merchant to get auth token
    const res = await app.inject({
      method: 'POST',
      url: '/v1/auth/register',
      payload: {
        merchantName: TEST_MERCHANT,
        email: 'testproducts@merchant.com',
        password: 'Password123!',
        fullName: 'Test User',
        deviceName: 'Test Desktop'
      }
    });

    const body = res.json();
    authHeaders = {
      Authorization: `Bearer ${body.data.accessToken}`
    };
  });

  afterAll(async () => {
    await cleanupTestMerchant(TEST_MERCHANT);
  });

  it('should create a new product', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/v1/products',
      headers: authHeaders,
      payload: {
        name: 'Test Product',
        barcode: '1234567890123',
        unitPrice: 15.500,
        category: 'Test Category',
        description: 'A product for testing'
      }
    });

    expect(res.statusCode).toBe(201);
    const body = res.json();
    expect(body.data).toHaveProperty('id');
    expect(body.data.name).toBe('Test Product');
    expect(body.data.unit_price).toBe("15.500"); // NUMERIC comes back as string in pg
    
    productId = body.data.id;
  });

  it('should not allow duplicate barcodes for the same merchant', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/v1/products',
      headers: authHeaders,
      payload: {
        name: 'Another Product',
        barcode: '1234567890123', // duplicate
        unitPrice: 10.000
      }
    });

    expect(res.statusCode).toBe(409); // Conflict
  });

  it('should list products', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/v1/products',
      headers: authHeaders
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(Array.isArray(body.data.items)).toBe(true);
    expect(body.data.items.length).toBeGreaterThan(0);
    expect(body.data.items[0].name).toBe('Test Product');
  });

  it('should get a product by barcode', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/v1/products/barcode/1234567890123',
      headers: authHeaders
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.data.id).toBe(productId);
  });

  it('should update a product', async () => {
    const res = await app.inject({
      method: 'PUT',
      url: `/v1/products/${productId}`,
      headers: authHeaders,
      payload: {
        name: 'Updated Product',
        unitPrice: 20.000
      }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.data.name).toBe('Updated Product');
    expect(body.data.unit_price).toBe("20.000");
  });

  it('should soft delete a product', async () => {
    const res = await app.inject({
      method: 'DELETE',
      url: `/v1/products/${productId}`,
      headers: authHeaders
    });

    expect(res.statusCode).toBe(204);

    // Verify it is no longer listed in active products
    const listRes = await app.inject({
      method: 'GET',
      url: '/v1/products',
      headers: authHeaders
    });
    
    const listBody = listRes.json();
    const found = listBody.data.items.find(p => p.id === productId);
    expect(found).toBeUndefined(); // Should not be in the list
  });
});
