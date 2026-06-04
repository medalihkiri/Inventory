/// Central Riverpod providers — imported by all feature pages.
/// Single source of truth for database and sync engine instances.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/app_database.dart';
import '../sync/sync_engine.dart';
import 'cart_state.dart';

export 'cart_state.dart';

/// App-wide SQLite database — one instance per app lifecycle.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Sync engine — starts periodic sync immediately on first access.
final syncEngineProvider = Provider<SyncEngine>((ref) {
  final db     = ref.watch(databaseProvider);
  final engine = SyncEngine(db);
  engine.startPeriodicSync();
  ref.onDispose(engine.dispose);
  return engine;
});
