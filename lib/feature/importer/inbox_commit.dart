import '../../core/services/local_stores.dart' show newId;
import '../../core/services/user_stats_service.dart';
import '../cashflow/cashflow_logic.dart';
import 'import_engine.dart';
import 'import_store.dart';
import 'inbox.dart';

/// Turns waiting Inbox rows into real transactions and removes them from the Inbox.
/// Shared by the Inbox screen and Tutup Hari so both confirm a row exactly the same way.
///
/// Rows already present as transactions (same deterministic id) are not saved twice, and a failure
/// throws before anything leaves the Inbox, so the rows stay safe there. Returns how many rows left the Inbox.
Future<int> commitInboxItems(List<ImportedTx> rows, String userId) async {
  final chosen = rows.where((t) => t.importable).toList();
  if (chosen.isEmpty) return 0;
  final existingIds = (await UserStatsService.getTransactions(
    userId,
  )).map((t) => t.id).toSet();
  final txs = ImportEngine.toTransactions(
    [for (final t in chosen) t.copyWith(include: true)],
    userId,
    WalletStore.encodeNote,
    null,
  ).where((t) => !existingIds.contains(t.id)).toList();
  if (txs.isNotEmpty) {
    await ImportStore.save(
      newId(),
      'Inbox',
      txs,
      ImportMeta('Inbox', chosen.length, 0, const [], {
        for (final t in chosen) t.id: t.raw,
      }),
    );
  }
  await InboxStore.instance.remove(chosen.map((t) => t.id));
  return chosen.length;
}
