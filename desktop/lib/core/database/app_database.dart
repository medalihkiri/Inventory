/// Drift SQLite local database.
/// Uses drift_flutter which handles platform-specific path and setup automatically.
library;

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/products_table.dart';
import 'tables/stock_table.dart';
import 'tables/sales_table.dart';
import 'tables/sync_table.dart';

export 'tables/products_table.dart';
export 'tables/stock_table.dart';
export 'tables/sales_table.dart';
export 'tables/sync_table.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  Products,
  StockLevels,
  StockMovements,
  Sales,
  SaleItems,
  LocalSyncState,
  SyncConflicts,
])
class AppDatabase extends _$AppDatabase {
  /// drift_flutter handles the path + SQLite setup for Windows/Android/iOS.
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'inventroy_local'));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate:  (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // Future migrations: case/switch on (from, to) here
    },
  );
}
