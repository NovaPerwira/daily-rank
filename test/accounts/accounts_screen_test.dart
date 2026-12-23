import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/api/accounts_api.dart';
import 'package:life_rank/core/api/api_error.dart';
import 'package:life_rank/core/api/ledger_models.dart';
import 'package:life_rank/core/api/money.dart';
import 'package:life_rank/core/model/pocket_category.dart';
import 'package:life_rank/core/ui/components.dart';
import 'package:life_rank/feature/accounts/accounts_screen.dart';

import 'accounts_test_support.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeAccountsApi api, {
  List<WalletPocket> pockets = const [],
}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: AccountsScreen(
        api: api,
        devicePockets: () => pockets,
        now: () => DateTime(2026, 3, 10),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Finder _field(int i) => find.byType(TextFormField).at(i);

class _SlowApi extends FakeAccountsApi {
  final Completer<void> gate = Completer<void>();
  _SlowApi() : super();

  @override
  Future<LedgerAccount> createAccount(AccountDraft draft) async {
    await gate.future;
    return super.createAccount(draft);
  }
}

void main() {
  group('list', () {
    testWidgets(
      'groups assets and debts, shows exact amounts, owed money as "Utang", and flags a balance not entered',
      (tester) async {
        final api = FakeAccountsApi([
          account(id: 'a', name: 'BCA', balance: 1500000.5),
          account(
            id: 'b',
            name: 'GoPay',
            type: 'ewallet',
            balance: 0,
            known: false,
          ),
          account(id: 'c', name: 'Kartu', type: 'credit', balance: -250000),
        ]);
        await _pump(tester, api);
        expect(find.text('Aset'), findsOneWidget);
        expect(find.text('Utang'), findsOneWidget);
        // The total card and the row both show the only asset's balance.
        expect(find.text('Rp 1.500.000,50'), findsNWidgets(2));
        expect(find.text('Utang Rp 250.000'), findsOneWidget);
        expect(find.text('Saldo awal belum diisi'), findsOneWidget);
        expect(find.text('Kartu kredit / PayLater'), findsOneWidget);
      },
    );

    testWidgets('empty: says why and offers the one action', (tester) async {
      await _pump(tester, FakeAccountsApi());
      expect(find.textContaining('Mulai dengan satu rekening'), findsOneWidget);
      expect(find.text('Tambah rekening'), findsOneWidget);
    });

    testWidgets(
      'a retryable error offers "Coba lagi", which reloads; a non-retryable one only explains',
      (tester) async {
        final api = FakeAccountsApi([account()])
          ..listError = const ApiError(ApiErrorCode.networkUnavailable);
        await _pump(tester, api);
        expect(
          find.textContaining('Tidak ada koneksi internet'),
          findsOneWidget,
        );
        api.listError = null;
        await tester.tap(find.text('Coba lagi'));
        await tester.pump();
        await tester.pump();
        expect(find.text('BCA'), findsOneWidget);
        expect(find.textContaining('Tidak ada koneksi'), findsNothing);

        final api2 = FakeAccountsApi()
          ..listError = const ApiError(ApiErrorCode.unauthenticated);
        await tester.pumpWidget(const SizedBox());
        await _pump(tester, api2);
        expect(find.textContaining('Sesi berakhir'), findsOneWidget);
        expect(find.text('Coba lagi'), findsNothing);
      },
    );

    testWidgets('error text never shows a code or server wording', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeAccountsApi()
          ..listError = const ApiError(ApiErrorCode.serverError, 'XX000'),
      );
      expect(find.textContaining('XX000'), findsNothing);
      expect(find.textContaining('SERVER_ERROR'), findsNothing);
    });
  });

  group('uploading device accounts', () {
    final pockets = [
      pocket('cash', 'Cash', 0, type: AccountType.cash),
      pocket('p1', 'BCA', 1500000),
    ];

    testWidgets(
      'previews first, uploads on confirmation, and does not offer it again afterwards',
      (tester) async {
        final api = FakeAccountsApi();
        await _pump(tester, api, pockets: pockets);
        expect(find.text('Rekening di perangkat ini'), findsOneWidget);
        expect(
          find.textContaining('2 rekening belum tersimpan'),
          findsOneWidget,
        );
        expect(api.uploaded, isEmpty);

        await tester.tap(find.text('Lihat dan simpan'));
        await tester.pumpAndSettle();
        expect(find.text('Simpan rekening ke akunmu?'), findsOneWidget);
        expect(
          find.text('Belum diisi'),
          findsOneWidget,
        ); // the pocket with no balance
        expect(find.text('Rp 1.500.000'), findsOneWidget);
        expect(api.uploaded, isEmpty); // nothing sent while only previewing

        await tester.tap(find.text('Simpan 2 rekening'));
        await tester.pumpAndSettle();
        expect(api.uploaded.map((a) => a.legacyId), ['cash', 'p1']);
        expect(api.uploaded.first.openingKnown, isFalse);
        expect(find.text('Rekening di perangkat ini'), findsNothing);
        expect(find.text('BCA'), findsOneWidget);
      },
    );

    testWidgets('cancelling the preview sends nothing and keeps the offer', (
      tester,
    ) async {
      final api = FakeAccountsApi();
      await _pump(tester, api, pockets: pockets);
      await tester.tap(find.text('Lihat dan simpan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(api.uploaded, isEmpty);
      expect(find.text('Rekening di perangkat ini'), findsOneWidget);
    });

    testWidgets('pockets already on the server are not offered; the rest are', (
      tester,
    ) async {
      final api = FakeAccountsApi([
        account(id: 'u1', name: 'BCA', legacy: 'p1'),
        account(id: 'u2', name: 'Cash', type: 'cash', legacy: 'cash'),
      ]);
      await _pump(tester, api, pockets: pockets);
      expect(find.text('Rekening di perangkat ini'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await _pump(
        tester,
        FakeAccountsApi([account(id: 'u1', name: 'BCA', legacy: 'p1')]),
        pockets: pockets,
      );
      expect(find.textContaining('1 rekening belum tersimpan'), findsOneWidget);
    });

    testWidgets('a pocket that cannot be uploaded is explained and left out', (
      tester,
    ) async {
      final api = FakeAccountsApi();
      await _pump(
        tester,
        api,
        pockets: [pocket('ok', 'OK', 10), pocket('bad', 'Bad', 10.005)],
      );
      expect(find.textContaining('1 tidak bisa disimpan'), findsOneWidget);
      await tester.tap(find.text('Lihat dan simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak bisa disimpan'), findsOneWidget);
      expect(find.textContaining('Saldo awal tidak valid'), findsOneWidget);
      await tester.tap(find.text('Simpan 1 rekening'));
      await tester.pumpAndSettle();
      expect(api.uploaded.map((a) => a.legacyId), ['ok']);
    });

    testWidgets(
      'an upload failure keeps the offer so it can be repeated safely',
      (tester) async {
        final api = FakeAccountsApi()
          ..saveError = const ApiError(ApiErrorCode.networkUnavailable);
        await _pump(tester, api, pockets: pockets);
        await tester.tap(find.text('Lihat dan simpan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Simpan 2 rekening'));
        await tester.pumpAndSettle();
        expect(find.text('Rekening di perangkat ini'), findsOneWidget);
        expect(api.uploaded, isEmpty);
      },
    );
  });

  group('add', () {
    testWidgets(
      'a name is required, and nothing is sent until the form is valid',
      (tester) async {
        final api = FakeAccountsApi();
        await _pump(tester, api);
        await tester.tap(find.text('Tambah rekening'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Simpan'));
        await tester.pump();
        expect(
          find.text('Isi nama rekening (maksimal 80 karakter).'),
          findsOneWidget,
        );
        expect(api.created, isEmpty);
      },
    );

    testWidgets(
      'typed Indonesian amounts become exact money; blank means "not entered"',
      (tester) async {
        final api = FakeAccountsApi();
        await _pump(tester, api);
        await tester.tap(find.text('Tambah rekening'));
        await tester.pumpAndSettle();
        await tester.enterText(_field(0), 'BCA');
        await tester.enterText(_field(1), '1.500.000,50');
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(api.created.single.name, 'BCA');
        expect(api.created.single.type, LedgerAccountType.bank);
        expect(api.created.single.openingBalance, Money.parse('1500000.50'));

        await tester.tap(find.text('Tambah rekening'));
        await tester.pumpAndSettle();
        await tester.enterText(_field(0), 'Dompet');
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(api.created.last.openingBalance, isNull); // never a silent zero
      },
    );

    testWidgets('an unreadable amount is explained and not sent', (
      tester,
    ) async {
      final api = FakeAccountsApi();
      await _pump(tester, api);
      await tester.tap(find.text('Tambah rekening'));
      await tester.pumpAndSettle();
      await tester.enterText(_field(0), 'BCA');
      await tester.enterText(_field(1), '1,234');
      await tester.tap(find.text('Simpan'));
      await tester.pump();
      expect(find.textContaining('Jumlah tidak valid'), findsOneWidget);
      expect(api.created, isEmpty);
    });

    testWidgets(
      'a credit account asks for the debt and stores it as money owed',
      (tester) async {
        final api = FakeAccountsApi();
        await _pump(tester, api);
        await tester.tap(find.text('Tambah rekening'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kartu kredit / PayLater'));
        await tester.pump();
        expect(find.text('Jumlah utang saat ini'), findsOneWidget);
        await tester.enterText(_field(0), 'Kartu');
        await tester.enterText(_field(1), '2.500.000');
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(api.created.single.type, LedgerAccountType.credit);
        expect(
          api.created.single.openingBalance,
          Money.parse('-2500000', allowNegative: true),
        );
        expect(api.created.single.isLiquid, isFalse);
      },
    );

    testWidgets('trading is not offered here (optional module)', (
      tester,
    ) async {
      await _pump(tester, FakeAccountsApi());
      await tester.tap(find.text('Tambah rekening'));
      await tester.pumpAndSettle();
      expect(find.text('Trading'), findsNothing);
      expect(find.text('Investasi'), findsOneWidget);
    });

    testWidgets(
      'a server refusal is shown in plain words and the form stays open',
      (tester) async {
        final api = FakeAccountsApi()
          ..saveError = const ApiError(ApiErrorCode.networkUnavailable);
        await _pump(tester, api);
        await tester.tap(find.text('Tambah rekening'));
        await tester.pumpAndSettle();
        await tester.enterText(_field(0), 'BCA');
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Tidak ada koneksi internet'),
          findsOneWidget,
        );
        expect(find.text('Tambah rekening'), findsWidgets);
        expect(find.text('Simpan'), findsOneWidget);
      },
    );

    testWidgets('tapping Save twice sends one request', (tester) async {
      final api = _SlowApi();
      await _pump(tester, api);
      await tester.tap(find.text('Tambah rekening'));
      await tester.pumpAndSettle();
      await tester.enterText(_field(0), 'BCA');
      await tester.tap(find.text('Simpan'));
      await tester.pump();
      expect(
        find.text('Simpan'),
        findsNothing,
      ); // the button is busy (spinner) while the request runs
      await tester.tap(find.byType(PrimaryButton).last, warnIfMissed: false);
      await tester.pump();
      api.gate.complete();
      await tester.pumpAndSettle();
      expect(api.created.length, 1);
    });
  });

  group('edit and archive', () {
    testWidgets('the type is read-only; only changed fields are sent', (
      tester,
    ) async {
      final api = FakeAccountsApi([
        account(id: 'a', name: 'BCA', balance: 1500000),
      ]);
      await _pump(tester, api);
      await tester.tap(find.text('BCA'));
      await tester.pumpAndSettle();
      expect(find.text('Ubah rekening'), findsOneWidget);
      expect(find.textContaining('Jenis: Bank'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
      await tester.enterText(_field(0), 'BCA Utama');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      final (id, patch) = api.patched.single;
      expect(id, 'a');
      expect(patch.toValues(), {'name': 'BCA Utama'});
    });

    testWidgets(
      'entering the missing opening balance makes it known; clearing a known one changes nothing',
      (tester) async {
        final api = FakeAccountsApi([
          account(
            id: 'g',
            name: 'GoPay',
            type: 'ewallet',
            balance: 0,
            known: false,
          ),
          account(id: 'a', name: 'BCA'),
        ]);
        await _pump(tester, api);
        await tester.tap(find.text('GoPay'));
        await tester.pumpAndSettle();
        await tester.enterText(_field(1), '25.000');
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(api.patched.single.$2.openingBalance, Money.parse('25000'));

        await tester.tap(find.text('BCA'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Mengosongkan tidak mengubah saldo'),
          findsOneWidget,
        );
        await tester.enterText(_field(1), '');
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(api.patched.length, 1); // no second request
      },
    );

    testWidgets(
      'archiving asks first, then removes the account from the list',
      (tester) async {
        final api = FakeAccountsApi([account(id: 'a', name: 'BCA')]);
        await _pump(tester, api);
        await tester.tap(find.text('BCA'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Arsipkan rekening'));
        await tester.pumpAndSettle();
        expect(find.text('Arsipkan rekening?'), findsOneWidget);
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(api.archived, isEmpty);
        await tester.tap(find.text('Arsipkan rekening'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Arsipkan'));
        await tester.pumpAndSettle();
        expect(api.archived, ['a']);
        expect(find.text('BCA'), findsNothing);
      },
    );
  });

  testWidgets('accessibility: tap targets and labels', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      FakeAccountsApi([
        account(),
        account(
          id: 'b',
          name: 'Kartu',
          type: 'credit',
          balance: -1000,
          known: false,
        ),
      ]),
      pockets: [pocket('p', 'P', 5)],
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(
      tester.getSemantics(
        find.bySemanticsLabel(
          RegExp(
            'Kartu, Kartu kredit / PayLater, Utang Rp 1.000, saldo awal belum diisi',
          ),
        ),
      ),
      isNotNull,
    );
    handle.dispose();
  });
}
