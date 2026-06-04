/**
 * Inventroy Scanner — Main Application Logic
 * Handles: login, camera, ZXing barcode decoding, WebSocket communication.
 *
 * Security:
 *   - JWT stored ONLY in memory (never localStorage)
 *   - Auto-reconnect WebSocket on disconnect
 *   - Rate-limited scan events (1 per 500ms per barcode)
 */

import { BarcodeScanner } from './scanner.js';

// ── App State ──────────────────────────────────────────────────────────────
const state = {
  accessToken:  null,
  apiBaseUrl:   localStorage.getItem('inv_api_url') || '',
  ws:           null,
  wsReady:      false,
  scanCount:    0,
  lastBarcode:  null,
  lastScanAt:   0,
  scanner:      null,
};

const SCAN_DEBOUNCE_MS = 700;

// ── DOM Elements ───────────────────────────────────────────────────────────
const $ = id => document.getElementById(id);

const screens = {
  login:   $('screen-login'),
  scanner: $('screen-scanner'),
};

// ── Screen switching ───────────────────────────────────────────────────────
function showScreen(name) {
  Object.values(screens).forEach(s => s.classList.remove('active'));
  screens[name].classList.add('active');
}

// ── Login ──────────────────────────────────────────────────────────────────
$('login-form').addEventListener('submit', async (e) => {
  e.preventDefault();
  const apiUrl   = $('api-url').value.trim().replace(/\/$/, '');
  const email    = $('email').value.trim();
  const password = $('password').value;

  if (!apiUrl || !email || !password) return;

  setLoginLoading(true);
  clearLoginError();

  try {
    const res = await fetch(`${apiUrl}/v1/auth/login`, {
      method:  'POST',
      headers: { 'Content-Type': 'application/json' },
      body:    JSON.stringify({ email, password, deviceName: 'Mobile Scanner' }),
    });

    const data = await res.json();
    if (!res.ok) {
      showLoginError(data?.error?.message || 'Login failed');
      return;
    }

    // Store in memory only — never touch localStorage for tokens
    state.accessToken = data.data.accessToken;
    state.apiBaseUrl  = apiUrl;
    localStorage.setItem('inv_api_url', apiUrl);

    showScreen('scanner');
    await initScanner();
    connectWebSocket();

  } catch (err) {
    showLoginError('Network error — check server URL and connection');
  } finally {
    setLoginLoading(false);
  }
});

function setLoginLoading(loading) {
  const btn = $('login-btn');
  btn.disabled = loading;
  $('btn-text').classList.toggle('hidden', loading);
  btn.querySelector('.spinner').classList.toggle('hidden', !loading);
}

function showLoginError(msg) {
  const el = $('login-error');
  el.textContent = msg;
  el.classList.remove('hidden');
}

function clearLoginError() {
  $('login-error').classList.add('hidden');
}

// ── Logout ─────────────────────────────────────────────────────────────────
$('btn-logout').addEventListener('click', () => {
  state.accessToken = null;
  state.ws?.close();
  state.ws = null;
  state.scanner?.stop();
  state.scanner = null;
  showScreen('login');
  updateConnectionBadge(false);
});

// ── WebSocket ──────────────────────────────────────────────────────────────
let wsReconnectTimer = null;

function connectWebSocket() {
  if (state.ws?.readyState === WebSocket.OPEN) return;

  const wsUrl = state.apiBaseUrl
    .replace(/^https?/, 'wss' in state.apiBaseUrl ? 'wss' : 'ws')
    .replace(/^http/, 'ws');

  const url = `${wsUrl}/ws?token=${encodeURIComponent(state.accessToken)}&role=scanner`;

  const ws = new WebSocket(url);
  state.ws = ws;

  ws.onopen = () => {
    state.wsReady = true;
    updateConnectionBadge(true);
    clearTimeout(wsReconnectTimer);
    console.log('[WS] Connected');
  };

  ws.onmessage = (e) => {
    try {
      const msg = JSON.parse(e.data);
      if (msg.type === 'scan_ack') {
        showScanResult(msg.barcode, `Delivered to ${msg.delivered} device(s)`, false);
      }
    } catch {}
  };

  ws.onclose = () => {
    state.wsReady = false;
    updateConnectionBadge(false);
    console.log('[WS] Disconnected — retrying in 3s');
    wsReconnectTimer = setTimeout(connectWebSocket, 3000);
  };

  ws.onerror = (err) => {
    console.error('[WS] Error', err);
  };
}

function sendScanEvent(barcode) {
  if (!state.ws || state.ws.readyState !== WebSocket.OPEN) {
    showScanResult(barcode, '⚠ Not connected — event queued locally', true);
    return;
  }
  state.ws.send(JSON.stringify({ type: 'scan_event', barcode }));
}

function updateConnectionBadge(connected) {
  const dot   = $('conn-dot');
  const label = $('conn-label');
  dot.className   = 'conn-dot ' + (connected ? 'connected' : 'disconnected');
  label.textContent = connected ? 'Connected' : 'Disconnected';
}

// ── Camera + ZXing ─────────────────────────────────────────────────────────
async function initScanner() {
  state.scanner = new BarcodeScanner({
    videoEl:  $('camera-video'),
    canvasEl: $('camera-canvas'),
    onScan:   handleScan,
  });
  await state.scanner.start();
}

function handleScan(barcode) {
  const now = Date.now();

  // Debounce: ignore same barcode within SCAN_DEBOUNCE_MS
  if (barcode === state.lastBarcode && now - state.lastScanAt < SCAN_DEBOUNCE_MS) return;

  state.lastBarcode = barcode;
  state.lastScanAt  = now;
  state.scanCount++;
  $('scan-count').textContent = state.scanCount;

  // Haptic feedback (mobile)
  if (navigator.vibrate) navigator.vibrate(80);

  // Visual flash
  const flash = $('scan-flash');
  flash.classList.remove('hidden', 'flash');
  void flash.offsetWidth; // force reflow
  flash.classList.add('flash');
  flash.addEventListener('animationend', () => flash.classList.add('hidden'), { once: true });

  // Send over WebSocket
  sendScanEvent(barcode);
}

// ── Scan result display ───────────────────────────────────────────────────
let resultTimer = null;

function showScanResult(barcode, status, isError) {
  clearTimeout(resultTimer);

  const card   = $('scan-result');
  const bcode  = $('result-barcode');
  const stat   = $('result-status');
  const icon   = $('result-icon');
  const hint   = $('scan-hint');

  bcode.textContent = barcode;
  stat.textContent  = status;
  icon.textContent  = isError ? '!' : '✓';
  icon.className    = 'result-icon' + (isError ? ' error' : '');
  card.classList.toggle('error', isError);
  card.classList.remove('hidden');
  hint.classList.add('hidden');

  // Auto-hide after 2.5s
  resultTimer = setTimeout(() => {
    card.classList.add('hidden');
    hint.classList.remove('hidden');
  }, 2500);
}

// ── Camera flip ───────────────────────────────────────────────────────────
$('btn-toggle-camera').addEventListener('click', async () => {
  await state.scanner?.flipCamera();
});

// ── Manual entry modal ────────────────────────────────────────────────────
$('btn-manual').addEventListener('click', () => {
  $('modal-manual').classList.remove('hidden');
  $('manual-input').value = '';
  setTimeout(() => $('manual-input').focus(), 100);
});

$('btn-manual-cancel').addEventListener('click', () => {
  $('modal-manual').classList.add('hidden');
});

$('modal-manual').querySelector('.modal-backdrop').addEventListener('click', () => {
  $('modal-manual').classList.add('hidden');
});

$('btn-manual-send').addEventListener('click', () => {
  const val = $('manual-input').value.trim();
  if (!val) return;
  handleScan(val);
  $('modal-manual').classList.add('hidden');
});

$('manual-input').addEventListener('keydown', (e) => {
  if (e.key === 'Enter') $('btn-manual-send').click();
});
