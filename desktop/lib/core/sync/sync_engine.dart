/// Background sync engine.
/// Runs in a periodic timer (every 5 min) or on manual trigger.
/// All operations are idempotent — safe to retry.
///
/// Sync flow:
///   1. PUSH dirty local records
///   2. Apply server-reported conflicts (adopt server version)
///   3. PULL delta since last checkpoint
///   4. Apply pulled records to local DB
///   5. ACK checkpoints to server
library;

import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../constants/app_constants.dart';
import '../database/app_database.dart';
import '../network/api_client.dart';
import '../security/secure_storage.dart';
import 'sync_state.dart';

class SyncEngine {
  final AppDatabase _db;
  Timer?            _timer;
  bool              _isSyncing = false;

  /// Stream controller for sync state updates (UI listens to this).
  final _stateController = StreamController<SyncState>.broadcast();
  Stream<SyncState> get stateStream => _stateController.stream;

  SyncEngine(this._db);

  // ── Lifecycle ────────────────────────────────────────────────────

  void startPeriodicSync() {
    _timer?.cancel();
    _timer = Timer.periodic(AppConstants.syncInterval, (_) => sync());
    debugPrint('[SyncEngine] Periodic sync started (${AppConstants.syncInterval})');
  }

  void stopPeriodicSync() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    stopPeriodicSync();
    _stateController.close();
  }

  // ── Main sync method ─────────────────────────────────────────────

  Future<SyncResult> sync() async {
    if (_isSyncing) {
      debugPrint('[SyncEngine] Sync already in progress — skipping');
      return SyncResult.skipped();
    }

    _isSyncing = true;
    _emit(SyncState.syncing());

    try {
      final dio        = await ApiClient.instance;
      final deviceId   = await SecureStorage.getDeviceId() ?? '';
      final merchantId = await SecureStorage.getMerchantId() ?? '';

      // ── 1. PUSH dirty records ─────────────────────────────────
      final pushPayload = await _buildPushPayload(deviceId);
      final hasDirty    = pushPayload.values.any((list) => list.isNotEmpty);

      Map<String, dynamic> conflicts = {};
      if (hasDirty) {
        final pushRes = await dio.post('/sync/push', data: {
          'deviceId': deviceId,
          'entities': pushPayload,
        }).timeout(AppConstants.syncTimeout);

        if (pushRes.data['success'] == true) {
          conflicts = pushRes.data['data']['conflicts'] ?? {};
          await _applyConflicts(conflicts);
          await _markClean(pushPayload);
        }
      }

      // ── 2. PULL delta ─────────────────────────────────────────
      final checkpoints = await _loadCheckpoints();
      final pullRes = await dio.post('/sync/pull', data: {
        'deviceId':    deviceId,
        'checkpoints': checkpoints,
        'limit':       AppConstants.syncMaxPullLimit,
      }).timeout(AppConstants.syncTimeout);

      if (pullRes.data['success'] == true) {
        final pulled = pullRes.data['data'] as Map<String, dynamic>;
        await _applyPulled(pulled);

        // ── 3. ACK ───────────────────────────────────────────
        final newCheckpoints = _computeNewCheckpoints(pulled);
        if (newCheckpoints.isNotEmpty) {
          await dio.post('/sync/ack', data: {
            'deviceId':    deviceId,
            'checkpoints': newCheckpoints,
          }).timeout(AppConstants.syncTimeout);
          await _saveCheckpoints(newCheckpoints);
        }
      }

      final result = SyncResult.success(
        pushed:    pushPayload.values.fold(0, (sum, list) => sum + list.length),
        pulled:    _countPulled(pullRes.data['data'] ?? {}),
        conflicts: (conflicts is List) ? conflicts.length : 0,
      );
      _emit(SyncState.idle(lastSync: DateTime.now(), lastResult: result));
      return result;

    } on DioException catch (e) {
      final err = e.type == DioExceptionType.connectionTimeout ||
                  e.type == DioExceptionType.receiveTimeout
          ? 'Network timeout — sync will retry'
          : 'Network error: ${e.message}';
      _emit(SyncState.error(err));
      return SyncResult.failed(err);
    } catch (e) {
      final err = 'Sync error: $e';
      _emit(SyncState.error(err));
      return SyncResult.failed(err);
    } finally {
      _isSyncing = false;
    }
  }

  // ── Push helpers ─────────────────────────────────────────────────

  Future<Map<String, List<Map<String, dynamic>>>> _buildPushPayload(String deviceId) async {
    final products    = await (_db.select(_db.products)
        ..where((t) => t.isDirty.equals(true))).get();
    final stockLevels = await (_db.select(_db.stockLevels)
        ..where((t) => t.isDirty.equals(true))).get();
    final sales       = await (_db.select(_db.sales)
        ..where((t) => t.isDirty.equals(true))).get();

    return {
      'products':     products.map(_productToJson).toList(),
      'stock_levels': stockLevels.map(_stockLevelToJson).toList(),
      'sales':        sales.map(_saleToJson).toList(),
      'sale_items':   [],  // sale items are created atomically with sale — never dirty alone
    };
  }

  Future<void> _markClean(Map<String, List<Map<String, dynamic>>> payload) async {
    for (final id in payload['products']!.map((r) => r['id'] as String)) {
      await (_db.update(_db.products)..where((t) => t.id.equals(id)))
          .write(const ProductsCompanion(isDirty: Value(false), syncStatus: Value('synced')));
    }
    for (final id in payload['stock_levels']!.map((r) => r['id'] as String)) {
      await (_db.update(_db.stockLevels)..where((t) => t.id.equals(id)))
          .write(const StockLevelsCompanion(isDirty: Value(false), syncStatus: Value('synced')));
    }
    for (final id in payload['sales']!.map((r) => r['id'] as String)) {
      await (_db.update(_db.sales)..where((t) => t.id.equals(id)))
          .write(const SalesCompanion(isDirty: Value(false), syncStatus: Value('synced')));
    }
  }

  // ── Conflict application ─────────────────────────────────────────

  Future<void> _applyConflicts(dynamic conflicts) async {
    if (conflicts is! List) return;
    for (final c in conflicts) {
      final entityType = c['entityType'] as String?;
      final serverData = c['serverData'];
      if (serverData == null) continue;

      // Log conflict
      await _db.into(_db.syncConflicts).insertOnConflictUpdate(SyncConflictsCompanion(
        id:          Value(const Uuid().v4()),
        entityType:  Value(entityType ?? 'unknown'),
        entityId:    Value(serverData['id'] ?? ''),
        localData:   const Value('{}'),
        serverData:  Value(jsonEncode(serverData)),
        resolution:  const Value('server_wins'),
        resolvedAt:  Value(DateTime.now().toIso8601String()),
        reason:      Value(c['reason']),
      ));

      // Apply server version locally
      await _applyServerRecord(entityType ?? '', serverData);
    }
  }

  Future<void> _applyServerRecord(String entityType, Map<String, dynamic> data) async {
    switch (entityType) {
      case 'products':
        await _db.into(_db.products).insertOnConflictUpdate(_serverToProduct(data));
        break;
      case 'stock_levels':
        await _db.into(_db.stockLevels).insertOnConflictUpdate(_serverToStockLevel(data));
        break;
      case 'sales':
        await _db.into(_db.sales).insertOnConflictUpdate(_serverToSale(data));
        break;
    }
  }

  // ── Pull helpers ─────────────────────────────────────────────────

  Future<void> _applyPulled(Map<String, dynamic> pulled) async {
    for (final product in (pulled['products'] as List? ?? [])) {
      await _db.into(_db.products).insertOnConflictUpdate(_serverToProduct(product));
    }
    for (final sl in (pulled['stock_levels'] as List? ?? [])) {
      await _db.into(_db.stockLevels).insertOnConflictUpdate(_serverToStockLevel(sl));
    }
    for (final sale in (pulled['sales'] as List? ?? [])) {
      await _db.into(_db.sales).insertOnConflictUpdate(_serverToSale(sale));
    }
  }

  // ── Checkpoint helpers ───────────────────────────────────────────

  Future<Map<String, String?>> _loadCheckpoints() async {
    final rows = await _db.select(_db.localSyncState).get();
    final map  = <String, String?>{};
    for (final r in rows) map[r.entityType] = r.lastCheckpoint;
    return map;
  }

  Map<String, String?> _computeNewCheckpoints(Map<String, dynamic> pulled) {
    final checkpoints = <String, String?>{};
    for (final entry in pulled.entries) {
      final list = entry.value as List?;
      if (list != null && list.isNotEmpty) {
        // Use the latest updatedAt from pulled records as new checkpoint
        final times = list
            .map((r) => (r as Map)['updated_at'] as String?)
            .whereType<String>()
            .toList()
          ..sort();
        checkpoints[entry.key] = times.isNotEmpty ? times.last : null;
      }
    }
    return checkpoints;
  }

  Future<void> _saveCheckpoints(Map<String, String?> checkpoints) async {
    for (final entry in checkpoints.entries) {
      if (entry.value == null) continue;
      await _db.into(_db.localSyncState).insertOnConflictUpdate(LocalSyncStateCompanion(
        entityType:     Value(entry.key),
        lastPulledAt:   Value(DateTime.now().toIso8601String()),
        lastCheckpoint: Value(entry.value),
      ));
    }
  }

  // ── Model converters ─────────────────────────────────────────────

  Map<String, dynamic> _productToJson(Product p) => {
    'id': p.id, 'updatedAt': p.updatedAt, 'deletedAt': p.deletedAt,
    'barcode': p.barcode, 'name': p.name, 'description': p.description,
    'category': p.category, 'unitPrice': p.unitPrice, 'imageUrl': p.imageUrl,
    'isActive': p.isActive, 'version': p.version,
  };

  Map<String, dynamic> _stockLevelToJson(StockLevel sl) => {
    'id': sl.id, 'updatedAt': sl.updatedAt, 'deletedAt': sl.deletedAt,
    'productId': sl.productId, 'location': sl.location, 'quantity': sl.quantity,
    'version': sl.version,
  };

  Map<String, dynamic> _saleToJson(Sale s) => {
    'id': s.id, 'updatedAt': s.updatedAt, 'deletedAt': s.deletedAt,
    'subtotal': s.subtotal, 'discount': s.discount, 'total': s.total,
    'notes': s.notes, 'status': s.status, 'version': s.version,
  };

  ProductsCompanion _serverToProduct(Map<String, dynamic> d) => ProductsCompanion(
    id:          Value(d['id']),
    merchantId:  Value(d['merchant_id'] ?? ''),
    barcode:     Value(d['barcode']),
    name:        Value(d['name'] ?? ''),
    description: Value(d['description']),
    category:    Value(d['category']),
    unitPrice:   Value(double.tryParse(d['unit_price']?.toString() ?? '0') ?? 0.0),
    imageUrl:    Value(d['image_url']),
    isActive:    Value(d['is_active'] ?? true),
    version:     Value(int.tryParse(d['version']?.toString() ?? '1') ?? 1),
    deviceId:    Value(d['device_id']),
    createdAt:   Value(d['created_at'] ?? DateTime.now().toIso8601String()),
    updatedAt:   Value(d['updated_at'] ?? DateTime.now().toIso8601String()),
    deletedAt:   Value(d['deleted_at']),
    syncStatus:  const Value('synced'),
    isDirty:     const Value(false),
  );

  StockLevelsCompanion _serverToStockLevel(Map<String, dynamic> d) => StockLevelsCompanion(
    id:                Value(d['id']),
    merchantId:        Value(d['merchant_id'] ?? ''),
    productId:         Value(d['product_id'] ?? ''),
    location:          Value(d['location'] ?? 'main'),
    quantity:          Value(int.tryParse(d['quantity']?.toString() ?? '0') ?? 0),
    lowStockThreshold: Value(int.tryParse(d['low_stock_threshold']?.toString() ?? '5') ?? 5),
    version:           Value(int.tryParse(d['version']?.toString() ?? '1') ?? 1),
    deviceId:          Value(d['device_id']),
    createdAt:         Value(d['created_at'] ?? DateTime.now().toIso8601String()),
    updatedAt:         Value(d['updated_at'] ?? DateTime.now().toIso8601String()),
    deletedAt:         Value(d['deleted_at']),
    syncStatus:        const Value('synced'),
    isDirty:           const Value(false),
  );

  SalesCompanion _serverToSale(Map<String, dynamic> d) => SalesCompanion(
    id:         Value(d['id']),
    merchantId: Value(d['merchant_id'] ?? ''),
    deviceId:   Value(d['device_id']),
    userId:     Value(d['user_id']),
    subtotal:   Value(double.tryParse(d['subtotal']?.toString() ?? '0') ?? 0.0),
    discount:   Value(double.tryParse(d['discount']?.toString() ?? '0') ?? 0.0),
    total:      Value(double.tryParse(d['total']?.toString() ?? '0') ?? 0.0),
    notes:      Value(d['notes']),
    status:     Value(d['status'] ?? 'completed'),
    version:    Value(int.tryParse(d['version']?.toString() ?? '1') ?? 1),
    createdAt:  Value(d['created_at'] ?? DateTime.now().toIso8601String()),
    updatedAt:  Value(d['updated_at'] ?? DateTime.now().toIso8601String()),
    deletedAt:  Value(d['deleted_at']),
    syncStatus: const Value('synced'),
    isDirty:    const Value(false),
  );

  int _countPulled(dynamic pulled) {
    if (pulled is! Map) return 0;
    return pulled.values
        .whereType<List>()
        .fold(0, (sum, list) => sum + list.length);
  }

  void _emit(SyncState state) {
    if (!_stateController.isClosed) _stateController.add(state);
  }
}
