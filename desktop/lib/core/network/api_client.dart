/// Dio HTTP client with JWT interceptor and token auto-refresh.
library;

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_constants.dart';
import '../security/secure_storage.dart';

class ApiClient {
  ApiClient._();

  static Dio? _dio;

  static Future<Dio> get instance async {
    if (_dio != null) return _dio!;
    _dio = await _build();
    return _dio!;
  }

  static Future<String> _getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(AppConstants.prefApiBaseUrl) ?? AppConstants.defaultApiBaseUrl;
  }

  static Future<Dio> _build() async {
    final baseUrl = await _getBaseUrl();

    final dio = Dio(BaseOptions(
      baseUrl:        '$baseUrl/${AppConstants.apiVersion}',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout:    const Duration(seconds: 30),
      headers:        {'Content-Type': 'application/json', 'Accept': 'application/json'},
    ));

    // ── Logging interceptor (debug only) ─────────────────────────
    // Add in debug builds: dio.interceptors.add(LogInterceptor(...));

    // ── JWT auth interceptor ─────────────────────────────────────
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await SecureStorage.getAccessToken();
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        if (error.response?.statusCode == 401) {
          // Try to refresh token
          final refreshed = await _tryRefresh(dio);
          if (refreshed) {
            // Retry original request with new token
            final opts    = error.requestOptions;
            final token   = await SecureStorage.getAccessToken();
            opts.headers['Authorization'] = 'Bearer $token';
            try {
              final retryRes = await dio.fetch(opts);
              return handler.resolve(retryRes);
            } catch (retryErr) {
              // Refresh worked but retry still failed
            }
          }
          // Refresh failed → clear session (will redirect to login)
          await SecureStorage.clearAll();
        }
        handler.next(error);
      },
    ));

    return dio;
  }

  /// Attempt to refresh the access token using the refresh token.
  static Future<bool> _tryRefresh(Dio dio) async {
    final refreshToken = await SecureStorage.getRefreshToken();
    if (refreshToken == null) return false;

    try {
      final baseUrl = await _getBaseUrl();
      final res = await Dio().post(
        '$baseUrl/${AppConstants.apiVersion}/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      if (res.statusCode == 200 && res.data['success'] == true) {
        final data = res.data['data'];
        await SecureStorage.saveTokens(
          accessToken:  data['accessToken'],
          refreshToken: data['refreshToken'],
        );
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Invalidate the cached client (call when API URL changes in settings).
  static void reset() => _dio = null;
}
