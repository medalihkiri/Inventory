/// Products Drift table definition.
/// unit_price stored as real (double) — TND with 3 decimal places.
library;

import 'package:drift/drift.dart';

class Products extends Table {
  // ── Identity ──────────────────────────────────────────────────────
  TextColumn get id         => text().withLength(min: 36, max: 36)();
  TextColumn get merchantId => text()();

  // ── Data ─────────────────────────────────────────────────────────
  TextColumn get barcode     => text().nullable()();
  TextColumn get name        => text()();
  TextColumn get description => text().nullable()();
  TextColumn get category    => text().nullable()();
  RealColumn get unitPrice   => real().withDefault(const Constant(0.0))();
  TextColumn get imageUrl    => text().nullable()();
  BoolColumn get isActive    => boolean().withDefault(const Constant(true))();

  // ── Sync metadata ────────────────────────────────────────────────
  IntColumn  get version    => integer().withDefault(const Constant(1))();
  TextColumn get deviceId   => text().nullable()();
  TextColumn get createdAt  => text()();  // ISO-8601 string
  TextColumn get updatedAt  => text()();
  TextColumn get deletedAt  => text().nullable()();

  // ── Local sync state ─────────────────────────────────────────────
  // 'pending' | 'synced' | 'conflict'
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  BoolColumn get isDirty    => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}
