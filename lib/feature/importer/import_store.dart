import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/model/models.dart';
import '../../core/services/prefs.dart';
import '../../core/services/supa.dart';
import '../../core/util/format.dart';
import '../../core/util/json.dart';
import 'classifier.dart';
import 'import_engine.dart';

class ImportBatch {
  final String id;
  final String file;
  final String at;
  final List<String> ids;
  final double expense;
  final int count;
  const ImportBatch(
    this.id,
    this.file,
    this.at,
    this.ids,
    this.expense,
    this.count,
  );
}

class SaveResult {
  final int inserted;
  final bool serverValidated;
  final bool rounded;
  const SaveResult(this.inserted, this.serverValidated, this.rounded);
}

/// Import metadata kept with the batch: status inputs, error details and original source lines.
class ImportMeta {
  final String sourceKind;
  final int rowsFound;
  final int sentToInbox;
  final List<ImportIssue> issues;
  final Map<String, String> sources;
  const ImportMeta(
    this.sourceKind,
    this.rowsFound,
    this.sentToInbox,
    this.issues,
    this.sources,
  );
}

/// Persistence for the importer. Server first (migration 20261009000000_transaction_import.sql):
/// validated, atomic `import_transactions` RPC, `undo_import`, synced history and category corrections.
/// Falls back to chunked upserts + device storage when that migration has not been applied.
class ImportStore {
  ImportStore._();

  static const _local = 'local:';

  static String _key(String base) => '$base:${AccountScope.user ?? 'guest'}';

  static bool _missing(Object e) {
    final m = e.toString();
    return [
      'PGRST202',
      'PGRST205',
      'Could not find the function',
      'does not exist',
      '42P01',
      '42883',
    ].any(m.contains);
  }

  // ── Category corrections ───────────────────────────────────────────────

  static Map<String, String> _localMemory() {
    try {
      final j =
          jsonDecode(Prefs.getString(_key('import_category_memory_v1')) ?? '{}')
              as Map;
      return {for (final e in j.entries) e.key.toString(): e.value.toString()};
    } catch (_) {
      return {};
    }
  }

  /// Device copy merged with the account's server copy (server wins).
  static Future<Map<String, String>> memory() async {
    final local = _localMemory();
    try {
      final rows = jsonObjects(
        await Supa.client.from('import_category_memory').select(),
      );
      return {
        ...local,
        for (final r in rows) r.str('merchant_key')!: r.str('category')!,
      };
    } catch (_) {
      return local;
    }
  }

  static Future<void> rememberCategory(
    String description,
    String category,
  ) async {
    final mk = extractMerchant(description);
    final merchant = mk == null ? null : normalizeDescription(mk);
    if (merchant == null || merchant.length < 3) return;
    final merged = {..._localMemory(), merchant: category};
    final entries = merged.entries.toList();
    final next = {
      for (final e
          in entries.length > 500
              ? entries.sublist(entries.length - 500)
              : entries)
        e.key: e.value,
    };
    await Prefs.setString(_key('import_category_memory_v1'), jsonEncode(next));
    final user = AccountScope.user;
    if (user == null) return;
    try {
      await Supa.client.from('import_category_memory').upsert({
        'user_id': user,
        'merchant_key': merchant.length > 120
            ? merchant.substring(0, 120)
            : merchant,
        'category': category.length > 80 ? category.substring(0, 80) : category,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id,merchant_key');
    } catch (e) {
      debugPrint('ImportStore: memory sync skipped: $e');
    }
  }

  // ── History ────────────────────────────────────────────────────────────

  static List<ImportBatch> _localHistory() {
    try {
      return jsonObjects(
            jsonDecode(Prefs.getString(_key('import_history_v1')) ?? '[]'),
          )
          .map(
            (o) => ImportBatch(
              o.str('id')!,
              o.str('file') ?? '',
              o.str('at') ?? '',
              (o['ids'] as List? ?? const []).map((e) => e.toString()).toList(),
              double.tryParse(o.str('expense') ?? '') ?? 0,
              int.tryParse(o.str('count') ?? '') ?? 0,
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  static void _saveLocalHistory(List<ImportBatch> list) {
    final l = list.length > 20 ? list.sublist(list.length - 20) : list;
    Prefs.setString(
      _key('import_history_v1'),
      jsonEncode([
        for (final b in l)
          {
            'id': b.id,
            'file': b.file,
            'at': b.at,
            'ids': b.ids,
            'expense': b.expense,
            'count': b.count,
          },
      ]),
    );
  }

  /// Server history (all devices) when available, otherwise this device's.
  static Future<List<ImportBatch>> history() async {
    try {
      final rows = jsonObjects(
        await Supa.client.from('import_batches').select(),
      );
      final list = rows.map((o) {
        final at = o.str('created_at') ?? '';
        return ImportBatch(
          o.str('id')!,
          o.str('file_name') ?? '',
          at.length > 16 ? at.substring(0, 16) : at,
          (o['tx_ids'] as List? ?? const []).map((e) => e.toString()).toList(),
          double.tryParse(o.str('expense') ?? '') ?? 0,
          int.tryParse(o.str('tx_count') ?? '') ?? 0,
        );
      }).toList()..sort((a, b) => a.at.compareTo(b.at));
      return [
        ...list,
        ..._localHistory().where((b) => b.id.startsWith(_local)),
      ];
    } catch (_) {
      return _localHistory();
    }
  }

  // ── Save / undo ────────────────────────────────────────────────────────

  /// Server path: one RPC call = one database transaction; the server validates every row,
  /// never overwrites an existing id, and returns exactly which rows were created.
  /// Fallback path: chunked insert with ON CONFLICT DO NOTHING (amounts rounded to whole rupiah).
  static Future<SaveResult> save(
    String batchId,
    String file,
    List<TransactionModel> txs, [
    ImportMeta? meta,
  ]) async {
    final rows = [
      for (final t in txs)
        {
          'id': t.id,
          'user_id': t.userId,
          'type': t.type,
          'amount': (t.amount * 100).round() / 100,
          'category': t.category,
          'date': Dates.iso(t.date),
          'income_type': t.incomeType,
          'note': t.note,
        },
    ];
    final fileName = file.length > 200 ? file.substring(0, 200) : file;
    if (meta != null) {
      try {
        final result = await Supa.client.rpc(
          'import_transactions_v2',
          params: {
            'p_batch_id': batchId,
            'p_file_name': fileName,
            'p_rows': rows,
            'p_meta': {
              'source_kind': meta.sourceKind,
              'rows_found': meta.rowsFound,
              'sent_to_inbox': meta.sentToInbox,
              'issues': [
                for (final i in meta.issues.take(200))
                  {
                    'line': i.line,
                    'reason': i.reason,
                    'raw': i.raw.length > 200 ? i.raw.substring(0, 200) : i.raw,
                  },
              ],
              'sources': meta.sources.map(
                (k, v) => MapEntry(k, v.length > 300 ? v.substring(0, 300) : v),
              ),
            },
          },
        );
        return SaveResult((result as List).length, true, false);
      } catch (e) {
        if (!_missing(e)) rethrow;
        debugPrint('ImportStore: import v2 RPC not installed, trying v1: $e');
      }
    }
    try {
      final result = await Supa.client.rpc(
        'import_transactions',
        params: {
          'p_batch_id': batchId,
          'p_file_name': fileName,
          'p_rows': rows,
        },
      );
      return SaveResult((result as List).length, true, false);
    } catch (e) {
      if (!_missing(e)) rethrow;
      debugPrint('ImportStore: import RPC not installed, using fallback: $e');
    }
    // Fallback: the old BIGINT column needs whole rupiah.
    final rounded = txs.any((t) => t.amount != t.amount.roundToDouble());
    for (var i = 0; i < txs.length; i += 500) {
      final chunk = txs.sublist(i, i + 500 > txs.length ? txs.length : i + 500);
      await Supa.client
          .from('transactions')
          .upsert(
            [
              for (final t in chunk)
                {
                  'id': t.id,
                  'user_id': t.userId,
                  'type': t.type,
                  'amount': t.amount.round(),
                  'category': t.category,
                  'date': Dates.iso(t.date),
                  'income_type': t.incomeType,
                  'note': t.note,
                },
            ],
            onConflict: 'id',
            ignoreDuplicates: true,
          );
    }
    final expense = ImportEngine.dailyExpenses(
      txs,
    ).fold(0.0, (a, d) => a + d.expense);
    _saveLocalHistory([
      ..._localHistory(),
      ImportBatch(
        '$_local$batchId',
        file,
        DateTime.now().toIso8601String().substring(0, 16),
        txs.map((t) => t.id).toList(),
        expense,
        txs.length,
      ),
    ]);
    return SaveResult(txs.length, false, rounded);
  }

  /// Deletes exactly the rows this batch created (after the user confirms).
  static Future<int> undo(ImportBatch batch) async {
    if (!batch.id.startsWith(_local)) {
      final r = await Supa.client.rpc(
        'undo_import',
        params: {'p_batch_id': batch.id},
      );
      return (r as num).toInt();
    }
    final user = AccountScope.user;
    if (user == null) return 0;
    for (var i = 0; i < batch.ids.length; i += 200) {
      final ids = batch.ids.sublist(
        i,
        i + 200 > batch.ids.length ? batch.ids.length : i + 200,
      );
      await Supa.client
          .from('transactions')
          .delete()
          .eq('user_id', user)
          .inFilter('id', ids);
    }
    _saveLocalHistory(_localHistory().where((b) => b.id != batch.id).toList());
    return batch.ids.length;
  }
}
