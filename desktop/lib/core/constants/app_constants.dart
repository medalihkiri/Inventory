// Application-wide constants.
class AppConstants {
  AppConstants._();

  // ── App Info ──────────────────────────────────────────────────────
  static const String appName    = 'Inventroy';
  static const String appVersion = '1.0.0';

  // ── Default API endpoint (configurable in Settings) ───────────────
  // Change this to your Render backend URL after deployment.
  static const String defaultApiBaseUrl = 'http://localhost:3000';
  static const String apiVersion        = 'v1';

  // ── WebSocket ─────────────────────────────────────────────────────
  static const String wsPath = '/ws';

  // ── Sync ──────────────────────────────────────────────────────────
  static const Duration syncInterval     = Duration(minutes: 5);
  static const Duration syncTimeout      = Duration(seconds: 30);
  static const int      syncMaxBatchSize = 500;
  static const int      syncMaxPullLimit = 500;

  // ── Local DB ──────────────────────────────────────────────────────
  static const String localDbFileName = 'inventroy_local.db';

  // ── Secure Storage keys ───────────────────────────────────────────
  static const String keyAccessToken  = 'access_token';
  static const String keyRefreshToken = 'refresh_token';
  static const String keyDeviceId     = 'device_id';
  static const String keyMerchantId   = 'merchant_id';
  static const String keyUserId       = 'user_id';
  static const String keyUserRole     = 'user_role';
  static const String keyUserEmail    = 'user_email';

  // ── Shared Prefs keys ─────────────────────────────────────────────
  static const String prefApiBaseUrl  = 'pref_api_base_url';
  static const String prefDeviceName  = 'pref_device_name';
  static const String prefThemeMode   = 'pref_theme_mode';

  // ── Pagination ────────────────────────────────────────────────────
  static const int defaultPageSize = 50;

  // ── Barcode formats supported in Tunisia ──────────────────────────
  // Used to configure ZXing in scanner PWA and display in product edit.
  static const List<String> supportedBarcodeFormats = [
    'EAN-13', 'EAN-8', 'CODE-128', 'QR', 'UPC-A', 'UPC-E', 'ITF',
  ];

  // ── Stock ─────────────────────────────────────────────────────────
  static const String defaultLocation    = 'main';
  static const int    lowStockThreshold  = 5;
}
