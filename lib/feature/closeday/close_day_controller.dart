import 'package:flutter/foundation.dart';

import '../../core/model/models.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../importer/import_engine.dart';
import '../importer/inbox.dart';
import '../importer/inbox_commit.dart';
import '../journey/journey.dart';
import 'close_day_logic.dart';
import 'close_kind_store.dart';

/// What the celebration screen shows after a day is closed.
class CloseResult {
  final DateTime day;
  final CloseKind kind;

  /// XP actually paid now (0 when today's check-in XP was already claimed elsewhere).
  final int xpPaid;
  final int streakDays;
  final int totalClosed;
  final int confirmedCount;
  final WeekProgress week;
  const CloseResult({
    required this.day,
    required this.kind,
    required this.xpPaid,
    required this.streakDays,
    required this.totalClosed,
    required this.confirmedCount,
    required this.week,
  });
}

/// Everything the controller touches outside itself, so tests can run it without Supabase or preferences.
class CloseDayPorts {
  final DateTime Function() today;
  final List<ImportedTx> Function() pending;
  final Future<void> Function() refresh;
  final Future<int> Function(List<ImportedTx> rows) commit;
  final Set<DateTime> Function() closedDays;
  final void Function(DateTime day, CloseKind kind) markClosed;
  final Future<int> Function(DateTime day) claimXp;
  final Future<int> Function() streakDays;

  /// Transactions already recorded today (manual entries never pass through the Inbox).
  final Future<int> Function() recordedToday;

  /// Extra XP for a close kind that earns it (a balance check pays once a day); null when there is none.
  final Future<int> Function(DateTime day, CloseKind kind)? claimKindXp;
  const CloseDayPorts({
    required this.today,
    required this.pending,
    required this.refresh,
    required this.commit,
    required this.closedDays,
    required this.markClosed,
    required this.claimXp,
    required this.streakDays,
    required this.recordedToday,
    this.claimKindXp,
  });

  /// The real app: the Inbox for waiting rows, `JourneyStore` for closed days and XP.
  factory CloseDayPorts.live() => CloseDayPorts(
    today: Dates.today,
    pending: () {
      final rows = [
        for (final i in InboxStore.instance.items)
          if (i.status == InboxStatus.pending) i.tx,
      ];
      rows.sort(
        (a, b) => (b.date ?? DateTime(1)).compareTo(a.date ?? DateTime(1)),
      );
      return rows;
    },
    refresh: () => InboxStore.instance.load(force: true),
    commit: (rows) {
      final uid = AuthStore.current.userId;
      if (uid == null) throw StateError('not signed in');
      return commitInboxItems(rows, uid);
    },
    closedDays: () => JourneyStore.current.checkIns,
    markClosed: (day, kind) {
      JourneyStore.ensureLoaded();
      JourneyStore.checkIn(day);
      CloseKindStore.set(day, kind);
    },
    // Same key as the existing "konfirmasi catatan hari ini" quest, so the XP is never paid twice.
    claimXp: (day) async =>
        await JourneyStore.claim('daily:${Dates.iso(day)}:checkin', Xp.checkIn)
        ? Xp.checkIn
        : 0,
    claimKindXp: (day, kind) async =>
        kind == CloseKind.balance &&
            await JourneyStore.claim(
              'daily:${Dates.iso(day)}:balance',
              Xp.balanceCheck,
            )
        ? Xp.balanceCheck
        : 0,
    streakDays: () async =>
        streak(await _transactions(), JourneyStore.current).days,
    recordedToday: () async {
      final t = Dates.today();
      return (await _transactions())
          .where((x) => Dates.sameDay(x.date, t))
          .length;
    },
  );

  static Future<List<TransactionModel>> _transactions() async {
    final uid = AuthStore.current.userId;
    if (uid == null) return const [];
    try {
      return await UserStatsService.getTransactions(uid);
    } catch (_) {
      return const [];
    }
  }
}

/// State of the Tutup Hari screen. A day closes only through an explicit action:
/// confirming at least one waiting item, or saying there was nothing to record.
class CloseDayController extends ChangeNotifier {
  final CloseDayPorts _p;
  CloseDayController(this._p);
  factory CloseDayController.live() => CloseDayController(CloseDayPorts.live());

  List<ImportedTx> _items = const [];
  final List<ImportedTx> _done = [];
  int _committed = 0;
  int _recordedToday = 0;
  bool _busy = false;
  bool _loaded = false;
  String? _error;

  /// Rows still waiting, newest first.
  List<ImportedTx> get items => _items;

  /// Rows confirmed in this session, in the order they were confirmed (shown with a check).
  List<ImportedTx> get done => List.unmodifiable(_done);
  int get committed => _committed;

  /// Transactions recorded today by hand or confirmed here: the day has something to close.
  int get recordedToday => _recordedToday;
  bool get hasRecords => _committed > 0 || _recordedToday > 0;
  bool get busy => _busy;
  bool get loaded => _loaded;
  String? get error => _error;
  DateTime get day => _p.today();
  bool get alreadyClosed => isDayClosed(_p.closedDays(), day);
  WeekProgress get week => weekProgress(_p.closedDays(), day);
  int get readyCount => _items.where((t) => t.importable).length;

  /// Share of today's rows already confirmed, for the progress bar.
  double get progress {
    final total = _committed + _items.length;
    return total == 0 ? 0.0 : _committed / total;
  }

  bool get canConfirmAll => !alreadyClosed && !_busy && readyCount > 0;
  bool get canCloseEmpty =>
      !alreadyClosed && !_busy && _items.isEmpty && !hasRecords;
  bool get canFinish => !alreadyClosed && !_busy && hasRecords;

  Future<void> load() async {
    try {
      await _p.refresh();
    } catch (_) {
      // The device copy is still shown; the next refresh retries.
    }
    try {
      _recordedToday = await _p.recordedToday();
    } catch (_) {
      _recordedToday = 0;
    }
    _items = _p.pending();
    _loaded = true;
    notifyListeners();
  }

  Future<bool> confirm(ImportedTx tx) => _commit([tx]);

  Future<bool> confirmAll() => _commit([
    for (final t in _items)
      if (t.importable) t,
  ]);

  Future<bool> _commit(List<ImportedTx> rows) async {
    if (_busy || alreadyClosed || rows.isEmpty) return false;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final n = await _p.commit(rows);
      _committed += n;
      // Only rows that really left the Inbox count as done.
      final still = {for (final t in _p.pending()) t.id};
      _done.addAll(rows.where((t) => t.importable && !still.contains(t.id)));
      _items = _p.pending();
      return true;
    } catch (_) {
      _error =
          'Belum bisa dicatat. Datamu tetap aman di Inbox. Coba lagi sebentar lagi.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Closes today. Returns null when it is not allowed: already closed, nothing recorded or confirmed,
  /// or "nothing to record" while rows are waiting or something was recorded.
  Future<CloseResult?> close(CloseKind kind) async {
    if (alreadyClosed || _busy) return null;
    if (kind == CloseKind.confirmed && !hasRecords) return null;
    if (kind == CloseKind.empty && (_items.isNotEmpty || hasRecords)) {
      return null;
    }
    // A balance check never skips rows that still wait for review.
    if (kind == CloseKind.balance && _items.isNotEmpty) return null;
    _busy = true;
    notifyListeners();
    try {
      final d = day;
      _p.markClosed(d, kind);
      var xp = 0;
      try {
        xp = await _p.claimXp(d);
      } catch (_) {}
      try {
        xp += await _p.claimKindXp?.call(d, kind) ?? 0;
      } catch (_) {}
      var streakDays = 0;
      try {
        streakDays = await _p.streakDays();
      } catch (_) {}
      final closed = _p.closedDays();
      return CloseResult(
        day: d,
        kind: kind,
        xpPaid: xp,
        streakDays: streakDays,
        totalClosed: totalClosedDays(closed),
        confirmedCount: _committed,
        week: weekProgress(closed, d),
      );
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
