/// Login page — works offline using cached credentials.
/// On successful login, tokens stored in secure storage.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/security/secure_storage.dart';
import '../../../../core/router/app_router.dart';
import '../../../../shared/theme/app_theme.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey      = GlobalKey<FormState>();
  final _emailCtrl    = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool  _obscure      = true;
  bool  _isLoading    = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _isLoading = true; _error = null; });

    try {
      final dio = await ApiClient.instance;
      final deviceId = await SecureStorage.getDeviceId();

      final res = await dio.post('/auth/login', data: {
        'email':    _emailCtrl.text.trim(),
        'password': _passwordCtrl.text,
        'deviceName': 'Windows Desktop',
        if (deviceId != null) 'deviceId': deviceId,
      });

      final data = res.data['data'];
      await SecureStorage.saveTokens(
        accessToken:  data['accessToken'],
        refreshToken: data['refreshToken'],
      );
      await SecureStorage.saveAuthData(
        deviceId:   data['deviceId'],
        merchantId: data['user']['merchantId'] ?? '',
        userId:     data['user']['id'],
        role:       data['user']['role'],
        email:      data['user']['email'],
      );

      if (mounted) context.go(Routes.dashboard);
    } on DioException catch (e) {
      setState(() {
        _error = e.response?.data?['error']?['message'] ?? 'Network error — check your connection';
      });
    } catch (e) {
      setState(() { _error = 'An unexpected error occurred'; });
    } finally {
      if (mounted) setState(() { _isLoading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Row(
        children: [
          // ── Left decorative panel ─────────────────────────────
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF1E1B4B), Color(0xFF0F172A)],
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 80, height: 80,
                    decoration: BoxDecoration(
                      color: AppTheme.primary,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: AppTheme.primary.withOpacity(0.4), blurRadius: 30, spreadRadius: 5)],
                    ),
                    child: const Icon(Icons.inventory_2_rounded, color: Colors.white, size: 44),
                  ),
                  const SizedBox(height: 32),
                  const Text('Inventroy', style: TextStyle(
                    color: AppTheme.textPrimary, fontSize: 36, fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                  )),
                  const SizedBox(height: 12),
                  const Text('Offline-first inventory management', style: TextStyle(
                    color: AppTheme.textSecondary, fontSize: 16,
                  )),
                  const SizedBox(height: 60),
                  _FeatureRow(icon: Icons.wifi_off_rounded,       text: 'Works completely offline'),
                  _FeatureRow(icon: Icons.sync_rounded,            text: 'Syncs automatically when online'),
                  _FeatureRow(icon: Icons.qr_code_scanner_rounded, text: 'Mobile barcode scanning'),
                  _FeatureRow(icon: Icons.people_alt_rounded,      text: 'Multi-device support'),
                ],
              ),
            ),
          ),

          // ── Right login form ──────────────────────────────────
          Container(
            width: 420,
            padding: const EdgeInsets.all(48),
            color: AppTheme.surface,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Welcome back', style: TextStyle(
                  color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w700,
                )),
                const SizedBox(height: 8),
                const Text('Sign in to your account', style: TextStyle(
                  color: AppTheme.textSecondary, fontSize: 15,
                )),
                const SizedBox(height: 40),

                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.error.withOpacity(0.1),
                      border: Border.all(color: AppTheme.error.withOpacity(0.3)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline_rounded, color: AppTheme.error, size: 18),
                        const SizedBox(width: 8),
                        Expanded(child: Text(_error!, style: TextStyle(color: AppTheme.error, fontSize: 13))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller:   _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect:  false,
                        decoration:   const InputDecoration(
                          labelText:   'Email or Name',
                          prefixIcon:  Icon(Icons.person_outline_rounded),
                        ),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Enter your email or name' : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscure,
                        decoration: InputDecoration(
                          labelText:  'Password',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
                        onFieldSubmitted: (_) => _login(),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),
                SizedBox(
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _login,
                    child: _isLoading
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Sign in'),
                  ),
                ),

                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 16),
                const Text(
                  'New merchant? Contact your administrator\nor register at the backend URL.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  final IconData icon;
  final String   text;
  const _FeatureRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 40),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.primary, size: 20),
          const SizedBox(width: 14),
          Text(text, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 14)),
        ],
      ),
    );
  }
}
