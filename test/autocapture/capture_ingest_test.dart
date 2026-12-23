import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/services/prefs.dart';
import 'package:life_rank/feature/autocapture/capture_ingest.dart';
import 'package:life_rank/feature/autocapture/captured_ledger.dart';
import 'package:life_rank/feature/importer/classifier.dart' as cls;
import 'package:life_rank/feature/importer/import_engine.dart';
import 'package:life_rank/feature/importer/inbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeLedger implements CapturedLedger {
  List<CapturedTx> rows = [];
  final deleted = <String>[];
  @override
  Future<List<CapturedTx>> recent({int limit = 100}) async => [...rows];
  @override
  Future<bool> delete(String id) async {
    deleted.add(id);
    rows.removeWhere((r) => r.id == id);
    return true;
  }

  List<CapturedReview> reviews = [];
  final handedOver = <int>[];
  var failHandOver = false;
  var failReviews = false;
  @override
  Future<List<CapturedReview>> pendingReviews() async {
    if (failReviews) throw StateError('channel');
    return [...reviews];
  }

  @override
  Future<int> handOverReviews(List<int> ids) async {
    if (failHandOver) return 0;
    handedOver.addAll(ids);
    reviews.removeWhere((r) => ids.contains(r.id));
    return ids.length;
  }
}

CapturedReview review(
  int id, {
  List<String> reasons = const ['MODE_MANUAL_REVIEW'],
  String? direction = 'DEBIT',
  String? kind = 'PAYMENT',
  int? minor = 800000,
  String? currency = 'IDR',
  String? merchant = 'Warung Contoh',
}) => CapturedReview.tryParse({
  'id': id,
  'reasons': reasons,
  'direction': direction,
  'kind': kind,
  'amountMinor': minor,
  'currency': currency,
  'merchant': merchant,
  'occurredAt': DateTime(2026, 11, 2, 9, 30).millisecondsSinceEpoch,
  'sourcePkg': 'com.example.wallet',
  'label': 'Dompet Contoh',
})!;

CapturedTx tx(
  String id, {
  int direction = 1,
  int minor = 1500000,
  String? merchant = 'Budi Santoso',
  String currency = 'IDR',
}) => CapturedTx(
  id: id,
  direction: direction,
  amountMinor: minor,
  currency: currency,
  merchant: merchant,
  occurredOn: DateTime(2026, 11, 2),
  sourcePackage: 'com.example.wallet',
);

void main() {
  late FakeLedger ledger;
  late List<List<ImportedTx>> committed;
  late List<String> deletedApp;
  late List<String> said;
  late List<(String?, void Function()?)> actions;
  String? user;
  var failCommit = false;
  var failDelete = false;

  CaptureIngest make() => CaptureIngest(
    ledger: ledger,
    userId: () => user,
    commit: (rows, uid) async {
      if (failCommit) throw StateError('network');
      committed.add(rows);
      return rows.length;
    },
    deleteApp: (id) async {
      if (failDelete) throw StateError('network');
      deletedApp.add(id);
    },
    announce: (text, {action, onAction}) {
      said.add(text);
      actions.add((action, onAction));
    },
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Prefs.useInstance(await SharedPreferences.getInstance());
    ledger = FakeLedger();
    committed = [];
    deletedApp = [];
    said = [];
    actions = [];
    user = 'user-1';
    failCommit = false;
    failDelete = false;
  });

  group('CapturedTx.tryParse', () {
    test('reads a valid row and turns minor units into rupiah', () {
      final t = CapturedTx.tryParse({
        'id': 'a1',
        'direction': 'CREDIT',
        'amountMinor': 1500000,
        'currency': 'IDR',
        'merchant': ' Budi Santoso ',
        'occurredOn': '2026-11-02',
        'sourcePkg': 'com.example.wallet',
      })!;
      expect([t.direction, t.amount, t.merchant], [1, 15000.0, 'Budi Santoso']);
      expect(t.occurredOn, DateTime(2026, 11, 2));
    });

    test('rejects anything outside the contract instead of guessing', () {
      Map<String, Object?> row(Map<String, Object?> over) => {
        'id': 'a1',
        'direction': 'DEBIT',
        'amountMinor': 100,
        'occurredOn': '2026-11-02',
        ...over,
      };
      expect(CapturedTx.tryParse(row({})), isNotNull);
      expect(CapturedTx.tryParse(row({'direction': 'SIDEWAYS'})), isNull);
      expect(CapturedTx.tryParse(row({'amountMinor': 0})), isNull);
      expect(CapturedTx.tryParse(row({'amountMinor': -5})), isNull);
      expect(CapturedTx.tryParse(row({'occurredOn': 'kemarin'})), isNull);
      expect(CapturedTx.tryParse(row({'id': ''})), isNull);
      expect(CapturedTx.tryParse('not a map'), isNull);
      expect(CapturedTx.tryParse(row({'merchant': '  '}))!.merchant, isNull);
    });
  });

  group('conversion', () {
    test('income and expense keep their direction, with a stable UUID id', () {
      final inc = CaptureIngest.toImported(tx('a1'));
      expect(inc.kind, cls.TxKind.income);
      expect(inc.direction, 1);
      expect(inc.amount, 15000.0);
      expect(inc.raw, isEmpty); // the notification text is never kept
      expect(
        inc.id,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(CaptureIngest.toImported(tx('a1')).id, inc.id); // deterministic
      expect(CaptureIngest.toImported(tx('a2')).id, isNot(inc.id));
      final out = CaptureIngest.toImported(
        tx('b1', direction: -1, merchant: 'Kopi Kenangan'),
      );
      expect(out.kind, cls.TxKind.expense);
      expect(out.importable, isTrue);
    });
  });

  group('pull', () {
    test(
      'records a new payment once, and never again on later checks',
      () async {
        ledger.rows = [tx('a1')];
        final ingest = make();
        final r = await ingest.pull();
        expect(r.length, 1);
        expect(committed.single.single.amount, 15000.0);
        expect(ingest.revision, 1);
        expect(said.single, contains('Tercatat otomatis'));
        expect(said.single, contains('Rp 15.000'));
        expect(actions.single.$1, 'Urungkan');
        expect(await ingest.pull(), isEmpty);
        expect(committed.length, 1);
        // A fresh instance (app restarted) knows from the saved list as well.
        expect(await make().pull(), isEmpty);
        expect(committed.length, 1);
      },
    );

    test(
      'a failed save marks nothing done, so the next check retries it',
      () async {
        ledger.rows = [tx('a1')];
        final ingest = make();
        failCommit = true;
        expect(await ingest.pull(), isEmpty);
        expect(ingest.revision, 0);
        expect(said, isEmpty);
        failCommit = false;
        expect((await ingest.pull()).length, 1);
      },
    );

    test(
      'does nothing while signed out, and picks it up once signed in',
      () async {
        ledger.rows = [tx('a1')];
        user = null;
        final ingest = make();
        expect(await ingest.pull(), isEmpty);
        expect(committed, isEmpty);
        user = 'user-1';
        expect((await ingest.pull()).length, 1);
      },
    );

    test(
      'other currencies are left alone, and several payments make one summary line',
      () async {
        ledger.rows = [
          tx('a1'),
          tx('a2', direction: -1, minor: 2500000),
          tx('a3', currency: 'USD'),
        ];
        final r = await make().pull();
        expect(r.length, 2);
        expect(said.single, '2 transaksi tercatat otomatis dari notifikasi.');
      },
    );

    test('the saved list is per account', () async {
      ledger.rows = [tx('a1')];
      expect((await make().pull()).length, 1);
      user = 'user-2';
      expect((await make().pull()).length, 1);
    });
  });

  group('undo', () {
    test(
      'removes it from the books, keeps it from coming back and bumps the revision',
      () async {
        ledger.rows = [tx('a1')];
        final ingest = make();
        final r = (await ingest.pull()).single;
        expect(await ingest.undo(r), isTrue);
        expect(deletedApp, [r.appTxId]);
        expect(ledger.deleted, ['a1']);
        expect(ingest.revision, 2);
        expect(await ingest.pull(), isEmpty);
        expect(said.last, 'Transaksi diurungkan.');
      },
    );

    test('the Urungkan button of the message does the same', () async {
      ledger.rows = [tx('a1')];
      final ingest = make();
      await ingest.pull();
      actions.single.$2!();
      await Future<void>.delayed(Duration.zero);
      expect(deletedApp.length, 1);
    });

    test(
      'if the books cannot be changed, nothing is lost and the user is told',
      () async {
        ledger.rows = [tx('a1')];
        final ingest = make();
        final r = (await ingest.pull()).single;
        failDelete = true;
        expect(await ingest.undo(r), isFalse);
        expect(ledger.deleted, isEmpty);
        expect(said.last, contains('Belum bisa diurungkan'));
      },
    );
  });

  group('review items go to the Inbox', () {
    late List<List<ImportedTx>> inbox;
    var failInbox = false;
    var opened = 0;

    CaptureIngest makeWithInbox() => CaptureIngest(
      ledger: ledger,
      userId: () => user,
      commit: (rows, uid) async {
        committed.add(rows);
        return rows.length;
      },
      deleteApp: (id) async {},
      announce: (text, {action, onAction}) {
        said.add(text);
        actions.add((action, onAction));
      },
      toInbox: (rows) async {
        if (failInbox) throw StateError('storage');
        inbox.add(rows);
      },
      openInbox: () => opened++,
    );

    setUp(() {
      inbox = [];
      failInbox = false;
      opened = 0;
    });

    test(
      'a manual-review payment waits in the Inbox, ready to confirm, and is closed on the phone',
      () async {
        ledger.reviews = [review(1)];
        await makeWithInbox().pull();
        final row = inbox.single.single;
        expect(row.amount, 8000);
        expect(row.kind, cls.TxKind.expense);
        expect(row.date, DateTime(2026, 11, 2));
        expect(row.importable, isTrue);
        expect(row.needsReview, isTrue);
        expect(row.raw, isEmpty);
        expect(row.reasons, ['Mode Tinjau manual']);
        expect(ledger.handedOver, [1]);
        expect(
          committed,
          isEmpty,
        ); // nothing reaches the books before the user confirms
        expect(said.single, contains('perlu dicek di Inbox'));
        actions.single.$2!();
        expect(opened, 1);
      },
    );

    test('an unreadable notification waits with an empty amount', () async {
      ledger.reviews = [
        review(
          2,
          reasons: ['UNRECOGNIZED_FORMAT'],
          direction: null,
          kind: null,
          minor: null,
          currency: null,
          merchant: null,
        ),
      ];
      await makeWithInbox().pull();
      final row = inbox.single.single;
      expect(row.amount, isNull);
      expect(row.kind, cls.TxKind.unknown);
      expect(row.importable, isFalse);
      expect(row.description, 'Notifikasi Dompet Contoh');
      expect(row.reasons, ['Format notifikasi belum dikenali']);
    });

    test('a foreign amount is never taken as rupiah', () async {
      ledger.reviews = [
        review(
          3,
          reasons: ['UNSUPPORTED_CURRENCY'],
          currency: 'USD',
          minor: 1250,
        ),
      ];
      await makeWithInbox().pull();
      final row = inbox.single.single;
      expect(row.amount, isNull);
      expect(row.currency, 'IDR');
      expect(row.description, contains('USD 12.50'));
    });

    test('a refund coming in is a refund', () async {
      ledger.reviews = [
        review(
          4,
          reasons: ['REFUND_OR_REVERSAL'],
          direction: 'CREDIT',
          kind: 'REFUND',
        ),
      ];
      await makeWithInbox().pull();
      expect(inbox.single.single.kind, cls.TxKind.refund);
    });

    test(
      'each item reaches the Inbox once, even when closing it on the phone fails',
      () async {
        ledger.reviews = [review(5)];
        ledger.failHandOver = true;
        final ingest = makeWithInbox();
        await ingest.pull();
        await ingest.pull();
        expect(inbox.length, 1);
        ledger.failHandOver = false;
        await ingest.pull();
        expect(inbox.length, 1);
        expect(ledger.handedOver, [5]);
        expect(ledger.reviews, isEmpty);
      },
    );

    test(
      'when the Inbox cannot save, nothing is closed on the phone and the next pass retries',
      () async {
        ledger.reviews = [review(6)];
        failInbox = true;
        final ingest = makeWithInbox();
        await ingest.pull();
        expect(ledger.handedOver, isEmpty);
        failInbox = false;
        await ingest.pull();
        expect(inbox.single.single.id, CaptureIngest.reviewIdFor(review(6)));
        expect(ledger.handedOver, [6]);
      },
    );

    test(
      'a payment and a review in the same pass share one message, keeping Urungkan',
      () async {
        ledger.reviews = [review(10)];
        ledger.rows = [tx('a1')];
        await makeWithInbox().pull();
        expect(said.single, contains('Tercatat otomatis'));
        expect(
          said.single,
          contains('1 transaksi dari notifikasi perlu dicek'),
        );
        expect(actions.single.$1, 'Urungkan');
      },
    );

    test('signed out: nothing is moved', () async {
      ledger.reviews = [review(7)];
      user = null;
      await makeWithInbox().pull();
      expect(inbox, isEmpty);
      expect(ledger.handedOver, isEmpty);
    });

    test(
      'a failing review step never stops recorded payments from coming in',
      () async {
        ledger.reviews = [review(8)];
        ledger.failReviews = true;
        ledger.rows = [tx('a1')];
        final ingest = CaptureIngest(
          ledger: ledger,
          userId: () => user,
          commit: (rows, uid) async {
            committed.add(rows);
            return rows.length;
          },
          deleteApp: (id) async {},
          announce: (text, {action, onAction}) => said.add(text),
          toInbox: (rows) async => throw StateError('storage'),
          openInbox: () {},
        );
        final added = await ingest.pull();
        expect(added.length, 1);
        expect(committed.single.single.id, CaptureIngest.appIdFor('a1'));
      },
    );
  });

  group('the real Inbox', () {
    tearDown(() {
      InboxStore.instance.clearAccountCache();
      AccountScope.setUser(null);
    });

    test(
      'adding before the Inbox was loaded keeps the rows already on the device',
      () async {
        AccountScope.setUser('user-1');
        final existing = ImportedTx(
          id: 'old-row',
          line: 1,
          raw: 'Kopi',
          date: DateTime(2026, 11, 1),
          time: null,
          description: 'Kopi',
          merchant: 'Kopi',
          amount: 20000,
          direction: -1,
          kind: cls.TxKind.expense,
          category: 'Makanan',
          account: null,
          currency: 'IDR',
          reference: null,
          sourceFile: 'mutasi.csv',
          batchId: 'b1',
          confidence: 0.5,
          needsReview: true,
          reasons: const [],
        );
        await Prefs.setString(
          'transaction_inbox_v1:user-1',
          jsonEncode([
            {...InboxCodec.toMap(existing), 'status': 'pending'},
          ]),
        );
        InboxStore.instance
            .clearAccountCache(); // app just started: nothing loaded yet
        ledger.reviews = [review(9)];
        await CaptureIngest(
          ledger: ledger,
          userId: () => user,
          commit: (rows, uid) async => rows.length,
          deleteApp: (id) async {},
          announce: (text, {action, onAction}) {},
          openInbox: () {},
        ).pull();
        final stored =
            jsonDecode(Prefs.getString('transaction_inbox_v1:user-1')!) as List;
        expect(stored.map((o) => (o as Map)['id']).toSet(), {
          'old-row',
          CaptureIngest.reviewIdFor(review(9)),
        });
      },
    );
  });
}
