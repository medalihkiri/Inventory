/// Sales Drift table definitions.
library;

import 'package:drift/drift.dart';

class Sales extends Table {
  TextColumn get id         => text().withLength(min: 36, max: 36)();
  TextColumn get merchantId => text()();
  TextColumn get deviceId   => text().nullable()();
  TextColumn get userId     => text().nullable()();
  RealColumn get subtotal   => real().withDefault(const Constant(0.0))();
  RealColumn get discount   => real().withDefault(const Constant(0.0))();
  RealColumn get total      => real().withDefault(const Constant(0.0))();
  TextColumn get notes      => text().nullable()();
  // 'pending' | 'completed' | 'voided'
  TextColumn get status     => text().withDefault(const Constant('pending'))();

  // Sync
  IntColumn  get version    => integer().withDefault(const Constant(1))();
  TextColumn get createdAt  => text()();
  TextColumn get updatedAt  => text()();
  TextColumn get deletedAt  => text().nullable()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  BoolColumn get isDirty    => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

class SaleItems extends Table {
  TextColumn get id             => text().withLength(min: 36, max: 36)();
  TextColumn get merchantId     => text()();
  TextColumn get saleId         => text()();
  TextColumn get productId      => text()();
  TextColumn get productName    => text()();
  TextColumn get productBarcode => text().nullable()();
  IntColumn  get quantity       => integer()();
  RealColumn get unitPrice      => real()();
  RealColumn get total          => real()();

  IntColumn  get version    => integer().withDefault(const Constant(1))();
  TextColumn get createdAt  => text()();
  TextColumn get updatedAt  => text()();

  @override
  Set<Column> get primaryKey => {id};
}
