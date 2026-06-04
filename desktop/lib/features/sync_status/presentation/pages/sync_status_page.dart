/// Sync Status page — shows sync logs, checkpoint info, conflict history.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;
import '../../../../core/database/app_database.dart';
import '../../../../core/providers/app_providers.dart';

import '../../../../core/sync/sync_state.dart';
import '../../../../shared/theme/app_theme.dart';

class SyncStatusPage extends ConsumerWidget {
  const SyncStatusPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine = ref.watch(syncEngineProvider);
    final db     = ref.watch(databaseProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sync Status', style: TextStyle(color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w700)),
                    Text('Monitor data synchronization', style: TextStyle(color: AppTheme.textSecondary, fontSize: 14)),
                  ],
                ),
                const Spacer(),
                StreamBuilder<SyncState>(
                  stream: engine.stateStream,
                  builder: (_, snap) {
                    final state = snap.data;
                    return ElevatedButton.icon(
                      icon: state?.isSyncing == true
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.sync_rounded),
                      label: Text(state?.isSyncing == true ? 'Syncing…' : 'Sync Now'),
                      onPressed: state?.isSyncing == true ? null : () => engine.sync(),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 32),

            // ── Sync state card ───────────────────────────────
            StreamBuilder<SyncState>(
              stream: engine.stateStream,
              builder: (_, snap) {
                final state = snap.data ?? SyncState.idle();
                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: state.hasError ? AppTheme.error.withOpacity(0.4) : AppTheme.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        state.isSyncing ? Icons.sync_rounded :
                        state.hasError  ? Icons.error_outline_rounded :
                        Icons.check_circle_rounded,
                        color: state.isSyncing ? AppTheme.primary :
                               state.hasError  ? AppTheme.error :
                               AppTheme.success,
                        size: 32,
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            state.isSyncing ? 'Syncing…' :
                            state.hasError  ? 'Sync Error' :
                            'Sync Healthy',
                            style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
                          ),
                          if (state.errorMessage != null)
                            Text(state.errorMessage!, style: const TextStyle(color: AppTheme.error, fontSize: 12)),
                          if (state.lastSync != null)
                            Text('Last sync: ${_formatDate(state.lastSync!)}',
                              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                          if (state.lastResult != null)
                            Text(state.lastResult.toString(),
                              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 24),

            // ── Conflict history ──────────────────────────────
            const Text('Conflict History', style: TextStyle(color: AppTheme.textPrimary, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<SyncConflict>>(
                future: (db.select(db.syncConflicts)..orderBy([(c) => OrderingTerm.desc(c.resolvedAt)])).get(),
                builder: (_, snap) {
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final conflicts = snap.data!;
                  if (conflicts.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppTheme.surface, borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.thumb_up_rounded, color: AppTheme.success),
                          SizedBox(width: 12),
                          Text('No conflicts recorded.', style: TextStyle(color: AppTheme.textSecondary)),
                        ],
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: conflicts.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final c = conflicts[i];
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.surface, borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.merge_type_rounded, color: AppTheme.warning, size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${c.entityType} — ID: ${c.entityId.substring(0, 8)}…',
                                  style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w500, fontSize: 13)),
                                Text('Resolution: ${c.resolution} • ${c.reason ?? ''}',
                                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                              ]),
                            ),
                            Text(_formatDate(DateTime.parse(c.resolvedAt)),
                              style: const TextStyle(color: AppTheme.textDisabled, fontSize: 12)),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime d) {
    return '${d.day.toString().padLeft(2,'0')}/${d.month.toString().padLeft(2,'0')}/${d.year} '
           '${d.hour.toString().padLeft(2,'0')}:${d.minute.toString().padLeft(2,'0')}';
  }
}
