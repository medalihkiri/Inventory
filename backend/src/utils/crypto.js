/**
 * Cryptographic helpers — password hashing and token generation.
 * Uses argon2id (memory-hard, recommended by OWASP 2024).
 */
import argon2 from 'argon2';
import crypto from 'node:crypto';

// ─── Argon2 configuration ───────────────────────────────────────
// OWASP recommended minimum for argon2id: m=64MB, t=3, p=4
const ARGON2_OPTIONS = {
  type:        argon2.argon2id,
  memoryCost:  65536,   // 64 MB
  timeCost:    3,
  parallelism: 4,
};

/**
 * Hash a plain-text password using argon2id.
 * @param {string} password
 * @returns {Promise<string>} argon2 hash string (self-describing format)
 */
export async function hashPassword(password) {
  return argon2.hash(password, ARGON2_OPTIONS);
}

/**
 * Verify a plain-text password against an argon2 hash.
 * @param {string} hash
 * @param {string} password
 * @returns {Promise<boolean>}
 */
export async function verifyPassword(hash, password) {
  try {
    return await argon2.verify(hash, password);
  } catch {
    return false; // malformed hash — treat as mismatch
  }
}

/**
 * Generate a cryptographically secure random token (for refresh tokens, etc.)
 * @param {number} byteLength - defaults to 64 bytes → 128 hex chars
 * @returns {string} hex-encoded token
 */
export function generateSecureToken(byteLength = 64) {
  return crypto.randomBytes(byteLength).toString('hex');
}

/**
 * Hash a token with SHA-256 for safe storage in the database.
 * Never store plain refresh tokens — only their hashes.
 * @param {string} token
 * @returns {string} SHA-256 hex digest
 */
export function hashToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

/**
 * Constant-time string comparison to prevent timing attacks.
 * @param {string} a
 * @param {string} b
 * @returns {boolean}
 */
export function safeCompare(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(Buffer.from(a), Buffer.from(b));
}
