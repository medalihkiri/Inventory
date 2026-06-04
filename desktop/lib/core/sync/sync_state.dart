/// Sync state model and result types for UI consumption.
library;

enum SyncPhase { idle, syncing, error }

class SyncState {
  final SyncPhase phase;
  final String?   errorMessage;
  final DateTime? lastSync;
  final SyncResult? lastResult;

  const SyncState._({required this.phase, this.errorMessage, this.lastSync, this.lastResult});

  factory SyncState.idle({DateTime? lastSync, SyncResult? lastResult}) =>
      SyncState._(phase: SyncPhase.idle, lastSync: lastSync, lastResult: lastResult);

  factory SyncState.syncing() =>
      SyncState._(phase: SyncPhase.syncing);

  factory SyncState.error(String message) =>
      SyncState._(phase: SyncPhase.error, errorMessage: message);

  bool get isSyncing => phase == SyncPhase.syncing;
  bool get hasError  => phase == SyncPhase.error;
}

class SyncResult {
  final bool   success;
  final bool   skipped;
  final int    pushed;
  final int    pulled;
  final int    conflicts;
  final String? errorMessage;

  const SyncResult._({
    required this.success,
    this.skipped   = false,
    this.pushed    = 0,
    this.pulled    = 0,
    this.conflicts = 0,
    this.errorMessage,
  });

  factory SyncResult.success({int pushed = 0, int pulled = 0, int conflicts = 0}) =>
      SyncResult._(success: true, pushed: pushed, pulled: pulled, conflicts: conflicts);

  factory SyncResult.failed(String message) =>
      SyncResult._(success: false, errorMessage: message);

  factory SyncResult.skipped() =>
      SyncResult._(success: true, skipped: true);

  @override
  String toString() => skipped
      ? 'Sync skipped (in progress)'
      : success
          ? 'Pushed $pushed, pulled $pulled, $conflicts conflicts'
          : 'Sync failed: $errorMessage';
}
