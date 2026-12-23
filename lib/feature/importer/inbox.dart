import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/services/prefs.dart';
import '../../core/services/supa.dart';
import '../../core/util/format.dart';
import '../../core/util/json.dart';
import 'amounts_and_dates.dart';
import 'classifier.dart';
import 'import_engine.dart';

enum InboxStatus { pending, postponed, discarded }

/// An extracted row waiting in the Transaction Inbox.
class InboxItem {
  final ImportedTx tx;
  final InboxStatus status;
  const InboxItem(this.tx, this.status);

  InboxItem copyWith({InboxStatus? status}) =>
      InboxItem(tx, status ?? this.status);
}

// ── Codec ───────────────────────────────────────────────────────────────────

class InboxCodec {
  InboxCodec._();

  static Map<String, dynamic> toMap(ImportedTx t) => {
    'id': t.id,
    'line': t.line,
    'raw': t.raw,
    'date': t.date == null ? null : Dates.iso(t.date!),
    'time': t.time?.toString(),
    'description': t.description,
    'merchant': t.merchant,
    'amount': t.amount?.toString(),
    'direction': t.direction,
    'kind': t.kind.name,
    'category': t.category,
    'account': t.account,
    'currency': t.currency,
    'reference': t.reference,
    'sourceFile': t.sourceFile,
    'batchId': t.batchId,
    'confidence': t.confidence,
    'needsReview': t.needsReview,
    'reasons': t.reasons,
    'duplicateOf': t.duplicateOf,
  };

  static ImportedTx fromJson(Json o) {
    String? s(String k) {
      final v = o.str(k);
      return (v == null || v == 'null') ? null : v;
    }

    return ImportedTx(
      id: s('id')!,
      line: double.tryParse(s('line') ?? '')?.toInt() ?? 0,
      raw: s('raw') ?? '',
      date: Dates.parseDate(s('date')),
      time: ClockTime.tryParse(s('time')),
      description: s('description') ?? '',
      merchant: s('merchant'),
      amount: double.tryParse(s('amount') ?? ''),
      direction: double.tryParse(s('direction') ?? '')?.toInt() ?? 0,
      kind: TxKind.values.firstWhere(
        (e) => e.name == s('kind'),
        orElse: () => TxKind.unknown,
      ),
      category: s('category') ?? 'Lainnya',
      account: s('account'),
      currency: s('currency') ?? 'IDR',
      reference: s('reference'),
      sourceFile: s('sourceFile') ?? '',
      batchId: s('batchId') ?? '',
      confidence: double.tryParse(s('confidence') ?? '') ?? 0.0,
      needsReview: s('needsReview') != 'false',
      reasons: (o['reasons'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      duplicateOf: s('duplicateOf'),
      include: false,
    );
  }
}

/// Plain-language reason a row is waiting, for the inbox list.
String waitingReason(ImportedTx t) {
  if (t.date == null) return 'Tanggal belum diketahui';
  if (t.amount == null || t.amount! <= 0) return 'Nominal belum jelas';
  if (t.kind == TxKind.unknown) return 'Masuk atau keluar?';
  if (t.isDuplicate) return 'Mungkin duplikat';
  if (t.reasons.isNotEmpty) return t.reasons.first;
  return 'Menunggu konfirmasi';
}

// ── Store (device + server) ─────────────────────────────────────────────────

/// Transaction Inbox: every extracted row that was not imported (uncertain, postponed, skipped
/// duplicate) is kept here — never silently dropped — until imported or explicitly discarded.
/// Server table `transaction_inbox` when available, device copy otherwise.
class InboxStore extends ChangeNotifier {
  InboxStore._() {
    AccountScope.beforeSwitch.add(clearAccountCache);
  }
  static final InboxStore instance = InboxStore._();

  List<InboxItem> items = const [];
  String? _loadedFor;

  int get pendingCount =>
      items.where((i) => i.status != InboxStatus.discarded).length;
  int get pendingOnly =>
      items.where((i) => i.status == InboxStatus.pending).length;

  static String _key() =>
      'transaction_inbox_v1:${AccountScope.user ?? 'guest'}';

  void _set(List<InboxItem> v) {
    items = v;
    notifyListeners();
  }

  void _saveLocal() {
    Prefs.setString(
      _key(),
      jsonEncode(
        items
            .where((i) => i.status != InboxStatus.discarded)
            .map((i) => {...InboxCodec.toMap(i.tx), 'status': i.status.name})
            .toList(),
      ),
    );
  }

  List<InboxItem> _loadLocal() {
    try {
      return jsonObjects(jsonDecode(Prefs.getString(_key()) ?? '[]'))
          .map(
            (o) => InboxItem(
              InboxCodec.fromJson(o),
              InboxStatus.values.firstWhere(
                (e) => e.name == o.str('status'),
                orElse: () => InboxStatus.pending,
              ),
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Device copy first (instant), then the server copy replaces it when reachable.
  Future<void> load({bool force = false}) async {
    final owner = AccountScope.user ?? 'guest';
    if (_loadedFor != owner || force) {
      _loadedFor = owner;
      _set(_loadLocal());
    }
    try {
      final rows = jsonObjects(
        await Supa.client
            .from('transaction_inbox')
            .select()
            .neq('status', 'discarded'),
      );
      final server = rows
          .map(
            (r) => InboxItem(
              InboxCodec.fromJson(
                Map<String, dynamic>.from(r['payload'] as Map),
              ),
              InboxStatus.values.firstWhere(
                (e) => e.name == r.str('status'),
                orElse: () => InboxStatus.pending,
              ),
            ),
          )
          .toList();
      // Keep device-only rows that never reached the server.
      final serverIds = server.map((i) => i.tx.id).toSet();
      _set([...server, ...items.where((i) => !serverIds.contains(i.tx.id))]);
      _saveLocal();
    } catch (e) {
      debugPrint('InboxStore: server inbox unavailable: $e');
    }
  }

  /// Adds rows (status pending unless given); existing ids are updated, not duplicated.
  Future<void> put(
    List<ImportedTx> txs, {
    InboxStatus status = InboxStatus.pending,
  }) async {
    if (txs.isEmpty) return;
    final byId = {for (final i in items) i.tx.id: i};
    for (final t in txs) {
      byId[t.id] = InboxItem(t.copyWith(include: false), status);
    }
    _set(byId.values.toList());
    _saveLocal();
    final user = AccountScope.user;
    if (user == null) return;
    try {
      await Supa.client.from('transaction_inbox').upsert([
        for (final t in txs)
          {
            'id': t.id,
            'user_id': user,
            'batch_id': t.batchId.length == 36 ? t.batchId : null,
            'status': status.name,
            'payload': InboxCodec.toMap(t),
            'raw': t.raw.length > 1000 ? t.raw.substring(0, 1000) : t.raw,
            'source_file': t.sourceFile.length > 200
                ? t.sourceFile.substring(0, 200)
                : t.sourceFile,
            'reasons': t.reasons,
          },
      ], onConflict: 'id');
    } catch (e) {
      debugPrint('InboxStore: inbox sync skipped: $e');
    }
  }

  Future<void> setStatus(Iterable<String> ids, InboxStatus status) async {
    final set = ids.toSet();
    if (set.isEmpty) return;
    _set(
      status == InboxStatus.discarded
          ? items.where((i) => !set.contains(i.tx.id)).toList()
          : items
                .map(
                  (i) => set.contains(i.tx.id) ? i.copyWith(status: status) : i,
                )
                .toList(),
    );
    _saveLocal();
    try {
      await Supa.client
          .from('transaction_inbox')
          .update({'status': status.name})
          .inFilter('id', set.toList());
    } catch (e) {
      debugPrint('InboxStore: inbox status sync skipped: $e');
    }
  }

  /// Rows that became transactions leave the inbox (deleted, not just hidden).
  Future<void> remove(Iterable<String> ids) async {
    final set = ids.toSet();
    if (set.isEmpty) return;
    _set(items.where((i) => !set.contains(i.tx.id)).toList());
    _saveLocal();
    try {
      await Supa.client
          .from('transaction_inbox')
          .delete()
          .inFilter('id', set.toList());
    } catch (_) {}
  }

  /// Edits a waiting row in place (date, amount, type, category).
  Future<void> update(ImportedTx tx) async {
    InboxStatus status = InboxStatus.pending;
    for (final i in items) {
      if (i.tx.id == tx.id) status = i.status;
    }
    await put([tx], status: status);
  }

  void clearAccountCache() {
    _loadedFor = null;
    _set(const []);
  }
}
