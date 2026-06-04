/**
 * Auth Service — business logic for authentication.
 * All DB interactions use parameterized queries.
 * Passwords hashed with argon2id; refresh tokens hashed with SHA-256 before storage.
 */
import { v4 as uuidv4 } from 'uuid';
import { query, transaction } from '../../db/index.js';
import { hashPassword, verifyPassword, generateSecureToken, hashToken } from '../../utils/crypto.js';
import { AuthenticationError, ConflictError, NotFoundError } from '../../utils/errors.js';
import { logger } from '../../utils/logger.js';
import { config } from '../../config.js';

/** Convert JWT expires string (e.g. "30d", "15m") to milliseconds */
function parseDuration(str) {
  const match = str.match(/^(\d+)([smhd])$/);
  if (!match) throw new Error(`Invalid duration: ${str}`);
  const n = Number(match[1]);
  const map = { s: 1000, m: 60_000, h: 3_600_000, d: 86_400_000 };
  return n * map[match[2]];
}

/**
 * Register a new merchant with an admin user.
 * Creates merchant + user + initial device + sync checkpoints atomically.
 */
export async function register(data, jwtSign) {
  const { merchantName, email, password, fullName, deviceName } = data;

  // Check for duplicate email
  const existing = await query('SELECT id FROM users WHERE email = $1', [email]);
  if (existing.rows.length > 0) {
    throw new ConflictError('An account with this email already exists');
  }

  const passwordHash = await hashPassword(password);
  const merchantId   = uuidv4();
  const userId       = uuidv4();
  const deviceId     = uuidv4();
  const slug         = merchantName.toLowerCase().replace(/\s+/g, '-').replace(/[^a-z0-9-]/g, '');

  return transaction(async (client) => {
    // 1. Create merchant
    await client.query(
      `INSERT INTO merchants (id, name, slug) VALUES ($1, $2, $3)`,
      [merchantId, merchantName, slug]
    );

    // 2. Create admin user
    await client.query(
      `INSERT INTO users (id, merchant_id, email, password_hash, role, full_name)
       VALUES ($1, $2, $3, $4, 'admin', $5)`,
      [userId, merchantId, email, passwordHash, fullName ?? null]
    );

    // 3. Create device
    await client.query(
      `INSERT INTO devices (id, merchant_id, user_id, device_name, platform)
       VALUES ($1, $2, $3, $4, 'windows')`,
      [deviceId, merchantId, userId, deviceName]
    );

    // 4. Initialize sync checkpoints for all entity types
    const entities = ['products', 'stock_levels', 'sales', 'sale_items'];
    for (const entity of entities) {
      await client.query(
        `INSERT INTO sync_checkpoints (merchant_id, device_id, entity_type)
         VALUES ($1, $2, $3)`,
        [merchantId, deviceId, entity]
      );
    }

    // 5. Issue tokens
    const tokens = await issueTokens({ userId, merchantId, role: 'admin', deviceId }, client, jwtSign);
    logger.info({ merchantId, userId }, 'New merchant registered');

    return {
      user: { id: userId, email, role: 'admin', fullName: fullName ?? null },
      merchant: { id: merchantId, name: merchantName, slug },
      deviceId,
      ...tokens,
    };
  });
}

/**
 * Authenticate a user with email + password.
 * Returns access + refresh tokens.
 */
export async function login(data, jwtSign) {
  const { email, password, deviceName, deviceId: existingDeviceId } = data;

  const { rows } = await query(
    `SELECT u.id, u.merchant_id, u.email, u.password_hash, u.role, u.full_name, u.is_active
     FROM users u
     WHERE (u.email = $1 OR u.full_name = $1) AND u.deleted_at IS NULL`,
    [email] // This 'email' variable now represents the identifier (email or name)
  );

  const user = rows[0];
  // Use same error for both missing user and wrong password (prevent email enumeration)
  const invalidCredentials = new AuthenticationError('Invalid credentials');

  if (!user) throw invalidCredentials;
  if (!user.is_active) throw new AuthenticationError('This account has been deactivated');

  const valid = await verifyPassword(user.password_hash, password);
  if (!valid) throw invalidCredentials;

  return transaction(async (client) => {
    let deviceId = existingDeviceId;

    if (!deviceId) {
      // Register new device
      deviceId = uuidv4();
      await client.query(
        `INSERT INTO devices (id, merchant_id, user_id, device_name, platform)
         VALUES ($1, $2, $3, $4, 'windows')`,
        [deviceId, user.merchant_id, user.id, deviceName]
      );
      // Initialize sync checkpoints
      const entities = ['products', 'stock_levels', 'sales', 'sale_items'];
      for (const entity of entities) {
        await client.query(
          `INSERT INTO sync_checkpoints (merchant_id, device_id, entity_type)
           VALUES ($1, $2, $3)
           ON CONFLICT (merchant_id, device_id, entity_type) DO NOTHING`,
          [user.merchant_id, deviceId, entity]
        );
      }
    } else {
      // Update last seen
      await client.query(
        `UPDATE devices SET last_seen_at = NOW() WHERE id = $1 AND merchant_id = $2`,
        [deviceId, user.merchant_id]
      );
    }

    // Update last login
    await client.query(
      `UPDATE users SET last_login_at = NOW() WHERE id = $1`,
      [user.id]
    );

    const tokens = await issueTokens(
      { userId: user.id, merchantId: user.merchant_id, role: user.role, deviceId },
      client,
      jwtSign
    );

    logger.info({ userId: user.id, merchantId: user.merchant_id }, 'User logged in');

    return {
      user: { id: user.id, email: user.email, role: user.role, fullName: user.full_name },
      deviceId,
      ...tokens,
    };
  });
}

/**
 * Rotate refresh token — revoke old, issue new pair.
 */
export async function refresh(rawRefreshToken, jwtSign) {
  const tokenHash = hashToken(rawRefreshToken);

  const { rows } = await query(
    `SELECT rt.id, rt.user_id, rt.expires_at, rt.revoked_at, rt.device_id,
            u.merchant_id, u.role, u.is_active
     FROM refresh_tokens rt
     JOIN users u ON u.id = rt.user_id
     WHERE rt.token_hash = $1`,
    [tokenHash]
  );

  const token = rows[0];
  if (!token)               throw new AuthenticationError('Refresh token not found');
  if (token.revoked_at)     throw new AuthenticationError('Refresh token has been revoked');
  if (new Date(token.expires_at) < new Date()) {
    throw new AuthenticationError('Refresh token has expired');
  }
  if (!token.is_active)     throw new AuthenticationError('Account deactivated');

  return transaction(async (client) => {
    // Revoke old token
    await client.query(
      `UPDATE refresh_tokens SET revoked_at = NOW() WHERE id = $1`,
      [token.id]
    );

    // Issue fresh pair
    const tokens = await issueTokens(
      { userId: token.user_id, merchantId: token.merchant_id, role: token.role, deviceId: token.device_id },
      client,
      jwtSign
    );

    return tokens;
  });
}

/**
 * Revoke a refresh token (logout).
 */
export async function logout(rawRefreshToken) {
  const tokenHash = hashToken(rawRefreshToken);
  await query(
    `UPDATE refresh_tokens SET revoked_at = NOW() WHERE token_hash = $1 AND revoked_at IS NULL`,
    [tokenHash]
  );
}

/**
 * Create a new user (Staff member) for a merchant.
 */
export async function createUser(merchantId, data) {
  const { email, password, fullName, role } = data;

  const passwordHash = await hashPassword(password);
  const userId = uuidv4();

  const { rows } = await query(
    `INSERT INTO users (id, merchant_id, email, password_hash, role, full_name)
     VALUES ($1, $2, $3, $4, $5, $6)
     RETURNING id, email, role, full_name`,
    [userId, merchantId, email, passwordHash, role || 'user', fullName]
  );

  return rows[0];
}

/**
 * Get authenticated user's profile.
 */
export async function getMe(userId, merchantId) {
  const { rows } = await query(
    `SELECT u.id, u.email, u.role, u.full_name, u.last_login_at, u.created_at,
            m.id AS merchant_id, m.name AS merchant_name, m.slug AS merchant_slug
     FROM users u
     JOIN merchants m ON m.id = u.merchant_id
     WHERE u.id = $1 AND u.merchant_id = $2 AND u.deleted_at IS NULL`,
    [userId, merchantId]
  );
  if (!rows[0]) throw new NotFoundError('User');
  return rows[0];
}

// ─── Internal helpers ───────────────────────────────────────────────

async function issueTokens({ userId, merchantId, role, deviceId }, client, jwtSign) {
  // Access token (short-lived, stateless)
  const accessToken = jwtSign(
    { sub: userId, merchantId, role, deviceId },
    { expiresIn: config.JWT_ACCESS_EXPIRES }
  );

  // Refresh token (long-lived, server-tracked)
  const rawRefreshToken = generateSecureToken();
  const tokenHash       = hashToken(rawRefreshToken);
  const expiresAt       = new Date(Date.now() + parseDuration(config.JWT_REFRESH_EXPIRES));

  await client.query(
    `INSERT INTO refresh_tokens (user_id, token_hash, device_id, expires_at)
     VALUES ($1, $2, $3, $4)`,
    [userId, tokenHash, deviceId ?? null, expiresAt]
  );

  return { accessToken, refreshToken: rawRefreshToken };
}
