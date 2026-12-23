import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/feature/closeday/close_day_controller.dart';
import 'package:life_rank/feature/closeday/close_day_logic.dart';
import 'package:life_rank/feature/importer/classifier.dart';
import 'package:life_rank/feature/importer/import_engine.dart';

ImportedTx tx(
  String id, {
  double? amount = 25000,
  TxKind kind = TxKind.expense,
}) => ImportedTx(
  id: id,
  line: 1,
  raw: 'raw $id',
  date: DateTime(2026, 11, 26),
  time: null,
  description: 'Kopi $id',
  merchant: 'Kopi',
  amount: amount,
  direction: -1,
  kind: kind,
  category: 'Makanan',
  account: 'GoPay',
  currency: 'IDR',
  reference: null,
  sourceFile: 'mutasi.csv',
  batchId: 'b',
  confidence: .9,
  needsReview: false,
  reasons: const [],
);

class Fake {
  List<ImportedTx> waiting;
  final Set<DateTime> closed = {};
  final marks = <CloseKind>[];
  int xpPaid = 0;
  bool xpAlreadyClaimed = false;
  bool commitFails = false;
  int recorded = 0;
  int claimCalls = 0;
  Fake(this.waiting);

  CloseDayPorts ports() => CloseDayPorts(
    today: () => DateTime(2026, 11, 26),
    pending: () => List.of(waiting),
    refresh: () async {},
    commit: (rows) async {
      if (commitFails) throw StateError('server down');
      final ids = rows.map((r) => r.id).toSet();
      waiting = waiting.where((t) => !ids.contains(t.id)).toList();
      return rows.where((r) => r.importable).length;
    },
    closedDays: () => closed,
    markClosed: (d, k) {
      closed.add(DateTime(d.year, d.month, d.day));
      marks.add(k);
    },
    claimXp: (d) async {
      claimCalls++;
      return xpAlreadyClaimed ? 0 : 10;
    },
    streakDays: () async => closed.length,
    recordedToday: () async => recorded,
  );
}

void main() {
  test('loads the waiting rows and reports what can be done', () async {
    final f = Fake([tx('a'), tx('b', amount: null)]);
    final c = CloseDayController(f.ports());
    await c.load();
    expect(c.items.length, 2);
    expect(c.readyCount, 1, reason: 'a row without an amount is not ready');
    expect(c.canConfirmAll, isTrue);
    expect(
      c.canCloseEmpty,
      isFalse,
      reason: 'rows are waiting, so "nothing to record" would be untrue',
    );
    expect(c.canFinish, isFalse, reason: 'nothing confirmed yet');
    expect(c.alreadyClosed, isFalse);
  });

  test(
    'confirming all ready rows leaves the incomplete one and allows closing',
    () async {
      final f = Fake([tx('a'), tx('b', amount: null), tx('c')]);
      final c = CloseDayController(f.ports());
      await c.load();
      expect(await c.confirmAll(), isTrue);
      expect(c.committed, 2);
      expect(c.items.map((t) => t.id), ['b']);
      expect(c.canFinish, isTrue);
      expect(c.progress, closeTo(2 / 3, 1e-9));
    },
  );

  test(
    'closing after a confirmation pays the XP once and returns the result',
    () async {
      final f = Fake([tx('a')]);
      final c = CloseDayController(f.ports());
      await c.load();
      await c.confirm(f.waiting.first);
      final r = await c.close(CloseKind.confirmed);
      expect(r, isNotNull);
      expect(r!.kind, CloseKind.confirmed);
      expect(r.xpPaid, 10);
      expect(r.confirmedCount, 1);
      expect(r.totalClosed, 1);
      expect(r.streakDays, 1);
      expect(r.week.days[3].mark, DayMark.closed);
      expect(f.marks, [CloseKind.confirmed]);
      expect(c.alreadyClosed, isTrue);
    },
  );

  test(
    'closing twice is refused: no second mark and no second XP claim',
    () async {
      final f = Fake([tx('a')]);
      final c = CloseDayController(f.ports());
      await c.load();
      await c.confirmAll();
      expect(await c.close(CloseKind.confirmed), isNotNull);
      expect(await c.close(CloseKind.confirmed), isNull);
      expect(f.claimCalls, 1);
      expect(f.marks.length, 1);
    },
  );

  test(
    '"nothing to record" is only allowed when nothing is waiting and nothing was confirmed',
    () async {
      final waiting = Fake([tx('a')]);
      final c1 = CloseDayController(waiting.ports());
      await c1.load();
      expect(
        await c1.close(CloseKind.empty),
        isNull,
        reason: 'a row is waiting',
      );

      final empty = Fake([]);
      final c2 = CloseDayController(empty.ports());
      await c2.load();
      expect(c2.canCloseEmpty, isTrue);
      final r = await c2.close(CloseKind.empty);
      expect(r!.kind, CloseKind.empty);
      expect(empty.marks, [CloseKind.empty]);
    },
  );

  test(
    'a confirmed close needs at least one confirmation (no one-tap farming)',
    () async {
      final f = Fake([tx('a')]);
      final c = CloseDayController(f.ports());
      await c.load();
      expect(await c.close(CloseKind.confirmed), isNull);
      expect(f.closed, isEmpty);
      expect(f.claimCalls, 0);
    },
  );

  test(
    'XP already claimed elsewhere today gives 0 but the day still closes',
    () async {
      final f = Fake([tx('a')])..xpAlreadyClaimed = true;
      final c = CloseDayController(f.ports());
      await c.load();
      await c.confirmAll();
      final r = await c.close(CloseKind.confirmed);
      expect(r!.xpPaid, 0);
      expect(c.alreadyClosed, isTrue);
    },
  );

  test(
    'a failed commit keeps the rows, shows a friendly error and does not close the day',
    () async {
      final f = Fake([tx('a')])..commitFails = true;
      final c = CloseDayController(f.ports());
      await c.load();
      expect(await c.confirmAll(), isFalse);
      expect(c.error, isNotNull);
      expect(c.error!.toLowerCase(), isNot(contains('exception')));
      expect(c.items.length, 1);
      expect(c.committed, 0);
      expect(c.alreadyClosed, isFalse);
      // A retry works once the problem is gone, and clears the error.
      f.commitFails = false;
      expect(await c.confirmAll(), isTrue);
      expect(c.error, isNull);
    },
  );

  test('an already closed day cannot confirm or close again', () async {
    final f = Fake([tx('a')]);
    f.closed.add(DateTime(2026, 11, 26));
    final c = CloseDayController(f.ports());
    await c.load();
    expect(c.alreadyClosed, isTrue);
    expect(c.canConfirmAll, isFalse);
    expect(await c.confirmAll(), isFalse);
    expect(await c.close(CloseKind.empty), isNull);
  });

  test(
    'something recorded by hand today lets the day close as confirmed even with an empty Inbox',
    () async {
      final f = Fake([])..recorded = 3;
      final c = CloseDayController(f.ports());
      await c.load();
      expect(c.recordedToday, 3);
      expect(c.canFinish, isTrue);
      expect(
        c.canCloseEmpty,
        isFalse,
        reason: 'saying "nothing to record" would contradict the 3 records',
      );
      expect(await c.close(CloseKind.empty), isNull);
      final r = await c.close(CloseKind.confirmed);
      expect(r!.kind, CloseKind.confirmed);
      expect(f.marks, [CloseKind.confirmed]);
    },
  );
}
