/// Stock Drift table definitions.
library;

import 'package:drift/drift.dart';

class StockLevels extends Table {
  TextColumn get id                => text().withLength(min: 36, max: 36)();
  TextColumn get merchantId        => text()();
  TextColumn get productId         => text()();
  TextColumn get location          => text().withDefault(const Constant('main'))();
  IntColumn  get quantity          => integer().withDefault(const Constant(0))();
  IntColumn  get lowStockThreshold => integer().withDefault(const Constant(5))();

  // Sync
  IntColumn  get version   => integer().withDefault(const Constant(1))();
  TextColumn get deviceId  => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  BoolColumn get isDirty    => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

class StockMovements extends Table {
  TextColumn get id             => text().withLength(min: 36, max: 36)();
  TextColumn get merchantId     => text()();
  TextColumn get productId      => text()();
  TextColumn get stockLevelId   => text().nullable()();
  // 'in' | 'out' | 'adjust' | 'sale' | 'return'
  TextColumn get type           => text()();
  IntColumn  get quantity       => integer()();
  IntColumn  get quantityBefore => integer().withDefault(const Constant(0))();
  IntColumn  get quantityAfter  => integer().withDefault(const Constant(0))();
  TextColumn get note           => text().nullable()();
  TextColumn get referenceId    => text().nullable()();
  TextColumn get deviceId       => text().nullable()();
  TextColumn get userId         => text().nullable()();
  TextColumn get createdAt      => text()();

  @override
  Set<Column> get primaryKey => {id};
}
