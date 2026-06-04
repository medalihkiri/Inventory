/// Settings page — API URL, device name, theme preferences.
library;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/security/secure_storage.dart';
import '../../../../shared/theme/app_theme.dart';

import 'package:go_router/go_router.dart';
import '../../../../core/router/app_router.dart';
import 'package:dio/dio.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _apiCtrl    = TextEditingController();
  final _deviceCtrl = TextEditingController();
  bool  _saved      = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _apiCtrl.text    = prefs.getString(AppConstants.prefApiBaseUrl)  ?? AppConstants.defaultApiBaseUrl;
    _deviceCtrl.text = prefs.getString(AppConstants.prefDeviceName)  ?? 'Windows Desktop';
    setState(() {});
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.prefApiBaseUrl, _apiCtrl.text.trim());
    await prefs.setString(AppConstants.prefDeviceName, _deviceCtrl.text.trim());
    ApiClient.reset(); // force rebuild with new URL
    setState(() => _saved = true);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _saved = false);
  }

  Future<void> _logout() async {
    await SecureStorage.clearAll();
    if (mounted) context.go(Routes.login);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Settings', style: TextStyle(color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w700)),
            const SizedBox(height: 32),

            _Section(title: 'Connection', children: [
              TextField(controller: _apiCtrl, decoration: const InputDecoration(
                labelText: 'Backend API URL', hintText: 'http://localhost:3000',
                prefixIcon: Icon(Icons.cloud_rounded),
              )),
              const SizedBox(height: 12),
              TextField(controller: _deviceCtrl, decoration: const InputDecoration(
                labelText: 'This Device Name', prefixIcon: Icon(Icons.computer_rounded),
              )),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                icon: Icon(_saved ? Icons.check_rounded : Icons.save_rounded),
                label: Text(_saved ? 'Saved!' : 'Save Changes'),
                onPressed: _save,
              ),
            ]),

            const SizedBox(height: 24),
            _Section(title: 'Account', children: [
              FutureBuilder<String?>(
                future: SecureStorage.getUserEmail(),
                builder: (_, snap) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_rounded, color: AppTheme.primary),
                  title: Text(snap.data ?? 'Loading…', style: const TextStyle(color: AppTheme.textPrimary)),
                  subtitle: const Text('Logged in user', style: TextStyle(color: AppTheme.textSecondary)),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.logout_rounded, color: AppTheme.error),
                label: const Text('Sign Out', style: TextStyle(color: AppTheme.error)),
                style: OutlinedButton.styleFrom(side: const BorderSide(color: AppTheme.error)),
                onPressed: _logout,
              ),
            ]),

            const SizedBox(height: 24),
            FutureBuilder<String?>(
              future: SecureStorage.getUserRole(),
              builder: (context, snap) {
                if (snap.data != 'admin') return const SizedBox.shrink();
                return _UserSection();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _UserSection extends StatefulWidget {
  @override
  State<_UserSection> createState() => _UserSectionState();
}

class _UserSectionState extends State<_UserSection> {
  final _nameCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;
  String? _msg;

  Future<void> _addUser() async {
    if (_nameCtrl.text.isEmpty || _passCtrl.text.isEmpty) return;
    setState(() { _loading = true; _msg = null; });
    try {
      final dio = await ApiClient.instance;
      await dio.post('/auth/users', data: {
        'fullName': _nameCtrl.text.trim(),
        'email': '${_nameCtrl.text.trim().replaceAll(' ', '.')}@local.com', // dummy email for internal consistency
        'password': _passCtrl.text.trim(),
        'role': 'user',
      });
      setState(() => _msg = 'User added successfully!');
      _nameCtrl.clear();
      _passCtrl.clear();
    } catch (e) {
      setState(() => _msg = 'Error adding user');
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Section(title: 'User Management', children: [
      const Text('Add new staff member:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
      const SizedBox(height: 12),
      TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Full Name', prefixIcon: Icon(Icons.badge_outlined))),
      const SizedBox(height: 8),
      TextField(controller: _passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Password', prefixIcon: Icon(Icons.password_outlined))),
      const SizedBox(height: 16),
      if (_msg != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_msg!, style: TextStyle(color: _msg!.contains('Error') ? AppTheme.error : AppTheme.success, fontSize: 13))),
      ElevatedButton.icon(
        icon: _loading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.person_add_rounded),
        label: const Text('Add User'),
        onPressed: _loading ? null : _addUser,
      ),
    ]);
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 560,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.surface, borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

// Shared placeholder widget used by stub pages
class _PlaceholderPage extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  const _PlaceholderPage({required this.title, required this.subtitle, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 80, color: AppTheme.surfaceAlt),
            const SizedBox(height: 24),
            Text(title, style: const TextStyle(color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(subtitle, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 15)),
            const SizedBox(height: 32),
            const Text('Full implementation coming in next phase', style: TextStyle(color: AppTheme.textDisabled, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
