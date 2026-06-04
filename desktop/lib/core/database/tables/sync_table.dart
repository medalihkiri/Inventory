/// Sync metadata Drift tables.
/// LocalSyncState: one row per entity type tracking push/pull timestamps.
/// SyncConflicts:  log of resolved conflicts for display and review.
library;

import 'package:drift/drift.dart';

/// One row per entity type — tracks last sync timestamps.
class LocalSyncState extends Table {
  // entityType: 'products' | 'stock_levels' | 'sales' | 'sale_items'
  TextColumn get entityType    => text()();
  TextColumn get lastPushedAt  => text().nullable()();
  TextColumn get lastPulledAt  => text().nullable()();
  TextColumn get lastCheckpoint => text().nullable()();  // ISO datetime of last pulled record

  @override
  Set<Column> get primaryKey => {entityType};
}

/// Log of sync conflicts resolved locally.
/// Archived for the Sync Status page.
class SyncConflicts extends Table {
  TextColumn get id          => text().withLength(min: 36, max: 36)();
  TextColumn get entityType  => text()();
  TextColumn get entityId    => text()();
  TextColumn get localData   => text()();   // JSON-encoded local record at conflict time
  TextColumn get serverData  => text()();   // JSON-encoded server record
  // 'local_wins' | 'server_wins'
  TextColumn get resolution  => text()();
  TextColumn get resolvedAt  => text()();
  TextColumn get reason      => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
