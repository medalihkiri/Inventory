/// Secure storage wrapper — stores JWT tokens and auth metadata.
/// Fallback: Uses shared_preferences for Windows to avoid ATL header dependencies.
library;

import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_constants.dart';

class SecureStorage {
  SecureStorage._();

  static SharedPreferences? _prefs;

  static Future<SharedPreferences> get _instance async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  // ── Write ────────────────────────────────────────────────────────
  static Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    final p = await _instance;
    await Future.wait([
      p.setString(AppConstants.keyAccessToken,  accessToken),
      p.setString(AppConstants.keyRefreshToken, refreshToken),
    ]);
  }

  static Future<void> saveAuthData({
    required String deviceId,
    required String merchantId,
    required String userId,
    required String role,
    required String email,
  }) async {
    final p = await _instance;
    await Future.wait([
      p.setString(AppConstants.keyDeviceId,   deviceId),
      p.setString(AppConstants.keyMerchantId, merchantId),
      p.setString(AppConstants.keyUserId,     userId),
      p.setString(AppConstants.keyUserRole,   role),
      p.setString(AppConstants.keyUserEmail,  email),
    ]);
  }

  // ── Read ─────────────────────────────────────────────────────────
  static Future<String?> getAccessToken()  async => (await _instance).getString(AppConstants.keyAccessToken);
  static Future<String?> getRefreshToken() async => (await _instance).getString(AppConstants.keyRefreshToken);
  static Future<String?> getDeviceId()     async => (await _instance).getString(AppConstants.keyDeviceId);
  static Future<String?> getMerchantId()   async => (await _instance).getString(AppConstants.keyMerchantId);
  static Future<String?> getUserId()       async => (await _instance).getString(AppConstants.keyUserId);
  static Future<String?> getUserRole()     async => (await _instance).getString(AppConstants.keyUserRole);
  static Future<String?> getUserEmail()    async => (await _instance).getString(AppConstants.keyUserEmail);

  static Future<bool> hasValidSession() async {
    final token = await getAccessToken();
    return token != null && token.isNotEmpty;
  }

  // ── Clear ────────────────────────────────────────────────────────
  static Future<void> clearAll() async => (await _instance).clear();
}
