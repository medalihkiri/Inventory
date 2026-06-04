import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'core/router/app_router.dart';
import 'shared/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const ProviderScope(
      child: InventroyApp(),
    ),
  );
}

class InventroyApp extends ConsumerWidget {
  const InventroyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title:        'Inventroy',
      debugShowCheckedModeBanner: false,
      theme:        AppTheme.dark,
      routerConfig: router,
    );
  }
}
