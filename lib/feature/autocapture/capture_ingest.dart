import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../core/nav/nav.dart';
import '../../core/services/prefs.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../importer/amounts_and_dates.dart';
import '../importer/classifier.dart' as cls;
import '../importer/import_engine.dart';
import '../importer/inbox.dart';
import '../importer/inbox_commit.dart';
import 'captured_ledger.dart';

/// A captured payment that now exists in the app's own transactions.
class IngestedRecord {
  final CapturedTx tx;

  /// The id of the transaction in the app's books (the one Saldo is computed from).
  final String appTxId;
  const IngestedRecord(this.tx, this.appTxId);

  String get title => tx.merchant ?? 'Notifikasi';
}

/// Brings what the Android listener recorded on its own (also while the app was closed) into the app's transactions,
/// so Saldo and the summaries change. Safe to run any number of times: a captured payment is brought in once, under a
/// deterministic id, and an undone one is never brought in again.
class CaptureIngest extends ChangeNotifier {
  static final CaptureIngest instance = CaptureIngest();

  final CapturedLedger _ledger;
  final String? Function() _userId;
  final Future<int> Function(List<ImportedTx> rows, String userId) _commit;
  final Future<void> Function(String appTxId) _deleteApp;
  final void Function(String text, {String? action, VoidCallback? onAction})
  _announce;
  final Future<void> Function(List<ImportedTx> rows) _toInbox;
  final VoidCallback _openInbox;

  CaptureIngest({
    CapturedLedger? ledger,
    String? Function()? userId,
    Future<int> Function(List<ImportedTx> rows, String userId)? commit,
    Future<void> Function(String appTxId)? deleteApp,
    void Function(String text, {String? action, VoidCallback? onAction})?
    announce,
    Future<void> Function(List<ImportedTx> rows)? toInbox,
    VoidCallback? openInbox,
  }) : _ledger = ledger ?? const ChannelCapturedLedger(),
       _userId = userId ?? (() => AuthStore.current.userId),
       _commit = commit ?? commitInboxItems,
       _deleteApp = deleteApp ?? UserStatsService.deleteTransaction,
       _announce = announce ?? _snack,
       _toInbox = toInbox ?? _putInInbox,
       _openInbox = openInbox ?? (() => AppNav.push(Routes.inbox));

  static void _snack(String text, {String? action, VoidCallback? onAction}) =>
      Snack.show(text, actionLabel: action, onAction: onAction);

  /// The Inbox merges new rows into what it holds in memory, so it must hold the current account's rows first:
  /// this runs at app start (and after an account switch), before any screen has loaded it.
  static Future<void> _putInInbox(List<ImportedTx> rows) async {
    await InboxStore.instance.load();
    await InboxStore.instance.put(rows);
  }

  /// Bumped whenever the books changed, so screens that show them can reload.
  int revision = 0;
  bool _busy = false;
  Timer? _timer;

  static String _key(String user) => 'capture_ingested_v1:$user';
  static String _reviewKey(String user) => 'capture_reviews_inbox_v1:$user';

  Set<String> _done(String user, [String Function(String) key = _key]) {
    try {
      final raw = Prefs.getString(key(user));
      if (raw == null) return <String>{};
      final o = jsonDecode(raw);
      return o is List ? {for (final e in o) e.toString()} : <String>{};
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> _saveDone(
    String user,
    Set<String> ids, [
    String Function(String) key = _key,
  ]) {
    // Only the newest are needed: the ledger is asked for its most recent rows.
    final list = ids.toList();
    final keep = list.length > 2000 ? list.sublist(list.length - 2000) : list;
    return Prefs.setString(key(user), jsonEncode(keep));
  }

  /// A stable UUID for the app transaction of one captured payment, so a retry can never double it.
  static String appIdFor(String captureId) {
    final h = sha256.convert(utf8.encode('capture|$captureId')).toString();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20, 32)}';
  }

  static String _category(String name, int direction, cls.TxKind kind) {
    final guess = cls.classify(name, direction);
    // Use the guess only when it agrees on income or expense; a "transfer" or "refund" guess is not trusted here.
    if (guess.kind == kind) return guess.category;
    return switch (kind) {
      cls.TxKind.income => 'Pemasukan',
      cls.TxKind.refund => 'Refund',
      _ => 'Lainnya',
    };
  }

  static ImportedTx toImported(CapturedTx t) {
    final kind = t.direction > 0 ? cls.TxKind.income : cls.TxKind.expense;
    final name = t.merchant ?? 'Notifikasi';
    final category = _category(name, t.direction, kind);
    return ImportedTx(
      id: appIdFor(t.id),
      line: 0,
      raw: '', // the notification text is never kept
      date: t.occurredOn,
      time: null,
      description: name,
      merchant: t.merchant,
      amount: t.amount,
      direction: t.direction,
      kind: kind,
      category: category,
      account: null,
      currency: t.currency,
      reference: null,
      sourceFile: 'Notifikasi',
      batchId: 'capture',
      confidence: 1,
      needsReview: false,
      reasons: const [],
    );
  }

  /// Plain-language reason, for the Inbox, why the phone did not record a notification on its own.
  static String reviewReason(String code) => switch (code) {
    'POSSIBLE_DUPLICATE' => 'Mungkin duplikat dari notifikasi sebelumnya',
    'UNRECOGNIZED_FORMAT' => 'Format notifikasi belum dikenali',
    'AMBIGUOUS_TEMPLATE' ||
    'AMBIGUOUS_AMOUNT' ||
    'INVALID_AMOUNT' ||
    'MISSING_CURRENCY' => 'Nominal di notifikasi tidak jelas',
    'UNSUPPORTED_CURRENCY' => 'Mata uang selain Rupiah',
    'REFUND_OR_REVERSAL' => 'Refund atau pembatalan transaksi',
    'MODE_MANUAL_REVIEW' => 'Mode Tinjau manual',
    'NOT_IDENTIFIABLE' => 'Nama pengirim atau penerima tidak ada',
    'UPDATED_NOTIFICATION' => 'Notifikasinya berubah setelah dicatat',
    'IDENTITY_CONFLICT' => 'Bertentangan dengan transaksi sebelumnya',
    'NO_POCKET_MAPPING' => 'Belum ada rekening untuk sumber ini',
    _ => 'Perlu dicek',
  };

  /// A stable Inbox id for one review item of one phone.
  static String reviewIdFor(CapturedReview r) => appIdFor(
    'review|${r.sourcePackage}|${r.occurredAt.millisecondsSinceEpoch}|${r.id}',
  );

  /// A waiting Inbox row for one review item. A foreign amount, or one that could not be read, is left empty so the
  /// user fills in the rupiah amount before it can be recorded.
  static ImportedTx reviewToImported(CapturedReview r) {
    final adjustment = r.kind == 'REFUND' || r.kind == 'REVERSAL';
    final kind = switch (r.direction) {
      0 => cls.TxKind.unknown,
      > 0 => adjustment ? cls.TxKind.refund : cls.TxKind.income,
      _ => cls.TxKind.expense,
    };
    final rupiah = r.currency == null || r.currency == 'IDR';
    final foreign = !rupiah && r.amountMinor != null
        ? ' (${r.currency} ${(r.amountMinor! / 100).toStringAsFixed(2)})'
        : '';
    final name = r.merchant ?? 'Notifikasi ${r.sourceLabel ?? 'transaksi'}';
    final at = r.occurredAt;
    return ImportedTx(
      id: reviewIdFor(r),
      line: 0,
      raw: '', // the notification text is never kept
      date: DateTime(at.year, at.month, at.day),
      time: ClockTime(at.hour, at.minute),
      description: '$name$foreign',
      merchant: r.merchant,
      amount: rupiah && r.amountMinor != null ? r.amountMinor! / 100 : null,
      direction: r.direction,
      kind: kind,
      category: _category(name, r.direction, kind),
      account: null,
      currency: 'IDR',
      reference: null,
      sourceFile: 'Notifikasi',
      batchId: 'capture-review',
      confidence: 0.5,
      needsReview: true,
      reasons: [for (final c in r.reasons) reviewReason(c)],
      include: false,
    );
  }

  /// Moves notifications that need the user into the Inbox (which "item menunggu" and Tutup Hari read) and then
  /// closes them on the phone. Each reaches the Inbox once, even when closing it on the phone has to be retried.
  /// Returns how many were newly added.
  Future<int> _pullReviews(String user) async {
    final pending = await _ledger.pendingReviews();
    if (pending.isEmpty) return 0;
    final handed = _done(user, _reviewKey);
    final fresh = [
      for (final r in pending)
        if (!handed.contains(reviewIdFor(r))) r,
    ];
    if (fresh.isNotEmpty) {
      try {
        await _toInbox([for (final r in fresh) reviewToImported(r)]);
      } catch (_) {
        return 0; // nothing marked: the next pass retries
      }
      handed.addAll(fresh.map(reviewIdFor));
      await _saveDone(user, handed, _reviewKey);
    }
    await _ledger.handOverReviews([
      for (final r in pending)
        if (handed.contains(reviewIdFor(r))) r.id,
    ]);
    return fresh.length;
  }

  /// Brings in everything new: notifications that need the user go to the Inbox, recorded payments into the books.
  /// Returns the payments added now (empty when nothing, signed out, or a save failed: the next call retries, since
  /// nothing is marked done before the books accepted it).
  Future<List<IngestedRecord>> pull() async {
    if (_busy) return const [];
    final user = _userId();
    if (user == null) return const [];
    _busy = true;
    try {
      var waiting = 0;
      try {
        waiting = await _pullReviews(user);
      } catch (_) {
        // The review queue must never hold up recorded payments; the next pass retries it.
      }
      if (waiting > 0) {
        revision++;
        notifyListeners();
      }
      final records = await _pullPayments(user);
      // One message for both: a second snackbar would replace the first one.
      _tell(records, waiting);
      return records;
    } finally {
      _busy = false;
    }
  }

  Future<List<IngestedRecord>> _pullPayments(String user) async {
    final done = _done(user);
    final fresh = [
      for (final t in await _ledger.recent())
        if (!done.contains(t.id) && t.currency == 'IDR') t,
    ];
    if (fresh.isEmpty) return const [];
    try {
      await _commit([for (final t in fresh) toImported(t)], user);
    } catch (_) {
      return const [];
    }
    done.addAll(fresh.map((t) => t.id));
    await _saveDone(user, done);
    revision++;
    notifyListeners();
    return [for (final t in fresh) IngestedRecord(t, appIdFor(t.id))];
  }

  void _tell(List<IngestedRecord> records, int waiting) {
    final check = waiting == 0
        ? ''
        : '$waiting transaksi dari notifikasi perlu dicek di Inbox.';
    if (records.isEmpty) {
      if (waiting > 0) _announce(check, action: 'Lihat', onAction: _openInbox);
      return;
    }
    String line(IngestedRecord r) =>
        '${r.tx.direction > 0 ? '+' : '-'}${rupiah(r.tx.amount)} · ${r.title}';
    final also = waiting == 0 ? '' : ' $check';
    if (records.length == 1) {
      _announce(
        'Tercatat otomatis: ${line(records.single)}.$also',
        action: 'Urungkan',
        onAction: () => undo(records.single),
      );
    } else if (waiting > 0) {
      _announce(
        '${records.length} transaksi tercatat otomatis dari notifikasi.$also',
        action: 'Lihat',
        onAction: _openInbox,
      );
    } else {
      _announce(
        '${records.length} transaksi tercatat otomatis dari notifikasi.',
      );
    }
  }

  /// Takes one automatic record back out of the books and keeps it from coming back.
  Future<bool> undo(IngestedRecord r) async {
    try {
      await _deleteApp(r.appTxId);
    } catch (_) {
      _announce('Belum bisa diurungkan. Coba lagi sebentar lagi.');
      return false;
    }
    await _ledger.delete(r.tx.id);
    revision++;
    notifyListeners();
    _announce('Transaksi diurungkan.');
    return true;
  }

  /// Checks now and then while the app is on screen. The listener itself keeps recording in the background.
  void startWatching({Duration every = const Duration(seconds: 4)}) {
    _timer?.cancel();
    pull();
    _timer = Timer.periodic(every, (_) => pull());
  }

  void stopWatching() {
    _timer?.cancel();
    _timer = null;
  }
}
