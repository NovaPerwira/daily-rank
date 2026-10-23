import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/api/accounts_api.dart';
import 'package:life_rank/core/api/api_error.dart';
import 'package:life_rank/core/api/api_error_text.dart';
import 'package:life_rank/core/api/ledger_models.dart';
import 'package:life_rank/core/api/money.dart';
import 'package:life_rank/core/api/supabase_accounts_api.dart';
import 'package:life_rank/core/model/pocket_category.dart';
import 'package:life_rank/feature/accounts/device_account_mapper.dart';
import 'package:life_rank/feature/accounts/money_text.dart';

import 'accounts_test_support.dart';

final _today = DateTime(2026, 3, 10);

void main() {
  group('money text', () {
    test('formats exactly, with Indonesian separators', () {
      expect(formatMoney(Money.parse('1500000')), 'Rp 1.500.000');
      expect(formatMoney(Money.parse('1500000.5')), 'Rp 1.500.000,50');
      expect(formatMoney(Money.parse('0.05')), 'Rp 0,05');
      expect(formatMoney(Money.zero), 'Rp 0');
      expect(
        formatMoney(Money.parse('-250.00', allowNegative: true)),
        '-Rp 250',
      );
      expect(
        formatMoney(Money.parse('9999999999999.99')),
        'Rp 9.999.999.999.999,99',
      );
    });

    test('parses what people type', () {
      const ok = {
        '1500000': 150000000,
        '1.500.000': 150000000,
        '1.500.000,50': 150000050,
        'Rp 25.000': 2500000,
        'rp25000': 2500000,
        '12,5': 1250,
        '12.50': 1250,
        '0,50': 50,
        '0': 0,
        ' 100 ': 10000,
        '999.999': 99999900,
        '1,234.56': 123456,
      };
      ok.forEach(
        (input, minor) =>
            expect(parseMoneyInput(input)?.minor, minor, reason: input),
      );
    });

    test('refuses what is ambiguous or wrong instead of guessing', () {
      for (final bad in [
        '',
        ' ',
        'abc',
        '1,234',
        '1,500,000',
        '1.5.0',
        '1..5',
        '.5',
        '5.',
        ',5',
        '007',
        '1.234.56',
        '12,345,67',
        '-5',
        '1e3',
        '99999999999999',
        '1.50.000',
      ]) {
        expect(parseMoneyInput(bad), isNull, reason: 'input "$bad"');
      }
    });

    test('what is displayed can be typed back', () {
      for (final m in [
        '0',
        '1',
        '0.05',
        '1234.5',
        '1500000',
        '1500000.99',
        '9999999999999.99',
      ]) {
        final money = Money.parse(m);
        final text = formatMoney(money).replaceFirst('Rp ', '');
        expect(parseMoneyInput(text), money, reason: m);
      }
    });
  });

  group('device pockets -> accounts', () {
    test('maps types, keeps ids, and treats a zero balance as not entered', () {
      final m = DeviceAccountMapper.map([
        pocket('cash', 'Cash', 0, type: AccountType.cash),
        pocket('p1', 'BCA', 1500000),
        pocket('p2', 'GoPay', 25000.5, type: AccountType.ewallet),
      ], today: _today);
      expect(m.problems, isEmpty);
      expect(m.accounts.map((a) => a.legacyId), ['cash', 'p1', 'p2']);
      expect(m.accounts[0].openingKnown, isFalse);
      expect(m.accounts[0].openingBalance, Money.zero);
      expect(m.accounts[1].openingKnown, isTrue);
      expect(m.accounts[1].openingBalance.minor, 150000000);
      expect(m.accounts[2].openingBalance.minor, 2500050);
      expect(m.accounts[2].type, LedgerAccountType.ewallet);
    });

    test('a credit pocket\'s debt becomes money owed (negative)', () {
      final a = DeviceAccountMapper.map([
        pocket('c', 'Kartu', 2500000, type: AccountType.credit),
      ], today: _today).accounts.single;
      expect(a.type, LedgerAccountType.credit);
      expect(a.openingBalance.minor, -250000000);
      expect(a.openingKnown, isTrue);
      expect(a.toJson()['opening_balance'], '-2500000.00');
    });

    test(
      'trading, crypto and investment pockets become plain investment accounts (the trading module is optional)',
      () {
        final m = DeviceAccountMapper.map([
          pocket('t', 'Broker', 10, type: AccountType.trading),
          pocket('k', 'Kripto', 10, type: AccountType.crypto),
          pocket('i', 'Reksa', 10, type: AccountType.investment),
          pocket('o', 'Lain', 10, type: AccountType.other),
        ], today: _today);
        expect(m.accounts.map((a) => a.type), [
          LedgerAccountType.investment,
          LedgerAccountType.investment,
          LedgerAccountType.investment,
          LedgerAccountType.other,
        ]);
      },
    );

    test(
      'reports pockets that cannot be uploaded and never rounds a balance',
      () {
        final m = DeviceAccountMapper.map([
          pocket('ok', 'OK', 10),
          pocket('', 'No id', 10),
          pocket('long' * 20, 'Long id', 10),
          pocket('n', '   ', 10),
          pocket('d', 'Decimals', 10.005),
          pocket('big', 'Huge', 1e14),
          pocket('ok', 'Duplicate id', 5),
        ], today: _today);
        expect(m.accounts.map((a) => a.legacyId), ['ok']);
        expect(m.problems.map((p) => p.pocketId), [
          '',
          'long' * 20,
          'n',
          'd',
          'big',
          'ok',
        ]);
        expect(m.problems.every((p) => p.reason.isNotEmpty), isTrue);
      },
    );

    test(
      'opening date: the pocket\'s day unless it is before 1990 or in the future',
      () {
        DateTime d(DateTime created) => DeviceAccountMapper.map([
          pocket('x', 'X', 1, created: created),
        ], today: _today).accounts.single.openingDate;
        expect(d(DateTime(2025, 6, 1, 23, 59)), DateTime(2025, 6, 1));
        expect(d(DateTime(1980, 1, 1)), DateTime(2026, 3, 10));
        expect(d(DateTime(2027, 1, 1)), DateTime(2026, 3, 10));
      },
    );

    test('the default Cash pocket maps like any other', () {
      final m = DeviceAccountMapper.map(WalletPocket.defaults, today: _today);
      expect(m.accounts.single.legacyId, 'cash');
      expect(m.accounts.single.openingKnown, isFalse);
    });
  });

  group('account drafts and patches', () {
    test('a draft without a balance is unknown, not zero', () {
      final row = const AccountDraft(
        name: ' BCA ',
        type: LedgerAccountType.bank,
      ).toRow('u');
      expect(row['name'], 'BCA');
      expect(row['opening_balance'], '0.00');
      expect(row['opening_balance_known'], false);
      expect(row['scope'], 'personal');
      expect(row['currency'], 'IDR');
    });

    test('a draft with a balance is known and sent as a string', () {
      final row = AccountDraft(
        name: 'BCA',
        type: LedgerAccountType.bank,
        openingBalance: Money.parse('1500000.5'),
      ).toRow('u');
      expect(row['opening_balance'], '1500000.50');
      expect(row['opening_balance_known'], true);
    });

    test('validation mirrors the database', () {
      expect(
        const AccountDraft(
          name: '  ',
          type: LedgerAccountType.bank,
        ).validate().single.code,
        'E_ACCOUNT_INVALID',
      );
      expect(
        AccountDraft(name: 'x' * 81, type: LedgerAccountType.bank).validate(),
        isNotEmpty,
      );
      expect(
        const AccountDraft(
          name: 'T',
          type: LedgerAccountType.trading,
        ).validate().single.field,
        'type',
      );
      expect(
        AccountDraft(
          name: 'Card',
          type: LedgerAccountType.credit,
          openingBalance: Money.parse('5'),
        ).validate().single.code,
        'E_AMOUNT_INVALID',
      );
      expect(
        AccountDraft(
          name: 'Card',
          type: LedgerAccountType.credit,
          openingBalance: Money.parse('-5', allowNegative: true),
        ).validate(),
        isEmpty,
      );
    });

    test(
      'a patch only carries what changed, and entering a balance makes it known',
      () {
        expect(const AccountPatch().isEmpty, isTrue);
        final v = AccountPatch(
          name: ' New ',
          openingBalance: Money.parse('10'),
        ).toValues();
        expect(v, {
          'name': 'New',
          'opening_balance': '10.00',
          'opening_balance_known': true,
        });
        expect(const AccountPatch(isLiquid: false).toValues(), {
          'is_liquid': false,
        });
      },
    );
  });

  group('SupabaseAccountsApi', () {
    late FakeGateway db;
    late SupabaseAccountsApi api;
    setUp(() {
      db = FakeGateway();
      api = SupabaseAccountsApi(db, now: () => DateTime.utc(2026, 3, 10, 12));
    });

    test('lists accounts from the balances view with exact balances', () async {
      db.tables['account_balances'] = [
        accountRow(balance: 1500000.5),
        accountRow(
          id: 'a2',
          name: 'Kartu',
          type: 'credit',
          balance: -250000,
          opening: -250000,
        ),
      ];
      final list = await api.listAccounts();
      expect(list.map((a) => a.balance!.minor), [150000050, -25000000]);
      expect(list[1].isLiability, isTrue);
      expect(db.calls, ['select account_balances']);
    });

    test('a reply outside the contract is an error, not a guess', () async {
      db.tables['account_balances'] = [accountRow(type: 'mystery')];
      await expectLater(
        api.listAccounts(),
        throwsA(
          isA<ApiError>().having((e) => e.code, 'code', ApiErrorCode.unknown),
        ),
      );
      db.tables['account_balances'] = [accountRow(balance: 1.234)];
      await expectLater(api.listAccounts(), throwsA(isA<ApiError>()));
    });

    test('database errors reach the caller as ApiError', () async {
      db.failNext = const ApiError(ApiErrorCode.networkUnavailable);
      await expectLater(
        api.listAccounts(),
        throwsA(
          isA<ApiError>().having((e) => e.code.retryable, 'retryable', isTrue),
        ),
      );
    });

    test(
      'creating validates first (no request when invalid) and needs a signed-in user',
      () async {
        await expectLater(
          api.createAccount(
            const AccountDraft(name: '', type: LedgerAccountType.bank),
          ),
          throwsA(
            isA<ApiError>().having(
              (e) => e.code,
              'code',
              ApiErrorCode.accountInvalid,
            ),
          ),
        );
        expect(db.calls, isEmpty);
        db.userId = null;
        await expectLater(
          api.createAccount(
            const AccountDraft(name: 'BCA', type: LedgerAccountType.bank),
          ),
          throwsA(
            isA<ApiError>().having(
              (e) => e.code,
              'code',
              ApiErrorCode.unauthenticated,
            ),
          ),
        );
        expect(db.calls, isEmpty);
      },
    );

    test(
      'creating inserts the row with the user id and returns the parsed account',
      () async {
        final a = await api.createAccount(
          AccountDraft(
            name: 'BCA',
            type: LedgerAccountType.bank,
            openingBalance: Money.parse('100'),
          ),
        );
        expect(a.name, 'BCA');
        expect(db.tables['accounts']!.single['user_id'], 'user-1');
        expect(db.tables['accounts']!.single['opening_balance'], '100.00');
      },
    );

    test(
      'updating checks the account exists and validates against its real type',
      () async {
        db.tables['accounts'] = [
          accountRow(id: 'card', type: 'credit', opening: -10, balance: -10),
        ];
        await expectLater(
          api.updateAccount('missing', const AccountPatch(name: 'x')),
          throwsA(
            isA<ApiError>().having(
              (e) => e.code,
              'code',
              ApiErrorCode.notFound,
            ),
          ),
        );
        await expectLater(
          api.updateAccount(
            'card',
            AccountPatch(openingBalance: Money.parse('5')),
          ),
          throwsA(
            isA<ApiError>().having(
              (e) => e.code,
              'code',
              ApiErrorCode.amountInvalid,
            ),
          ),
        );
        await expectLater(
          api.updateAccount('card', const AccountPatch()),
          throwsA(isA<ApiError>()),
        );
        final updated = await api.updateAccount(
          'card',
          const AccountPatch(name: 'Kartu baru'),
        );
        expect(updated.name, 'Kartu baru');
      },
    );

    test(
      'archiving sets a timestamp, and a missing account is not found',
      () async {
        db.tables['accounts'] = [accountRow(id: 'a1')];
        await api.archiveAccount('a1');
        expect(
          db.tables['accounts']!.single['archived_at'],
          '2026-03-10T12:00:00.000Z',
        );
        await expectLater(
          api.archiveAccount('nope'),
          throwsA(
            isA<ApiError>().having(
              (e) => e.code,
              'code',
              ApiErrorCode.notFound,
            ),
          ),
        );
      },
    );

    Object? echo(String fn, Map<String, Object?> p) => [
      for (final i in (p['p_items'] as List).cast<Map<String, Object?>>())
        {
          'out_legacy_id': i['legacy_id'],
          'out_account_id': 'acc-${i['legacy_id']}',
          'out_result': 'created',
          'out_code': null,
        },
    ];

    DeviceAccount dev(int n) => DeviceAccount(
      legacyId: 'p$n',
      name: 'P$n',
      type: LedgerAccountType.bank,
      openingBalance: Money.parse('1'),
      openingKnown: true,
      openingDate: DateTime(2026, 1, 1),
    );

    test(
      'upload is sent in batches of 50 and every item gets an answer',
      () async {
        db.rpcHandler = echo;
        final results = await api.uploadDeviceAccounts([
          for (var i = 0; i < 120; i++) dev(i),
        ]);
        expect(results.length, 120);
        expect(
          db.calls.where((c) => c == 'rpc upload_device_accounts').length,
          3,
        );
        expect(db.rpcParams.map((p) => (p['p_items'] as List).length), [
          50,
          50,
          20,
        ]);
        expect(results.first.outcome, UploadOutcome.created);
        expect(results.first.accountId, 'acc-p0');
      },
    );

    test('upload payload carries normalized account fields only', () async {
      db.rpcHandler = echo;
      await api.uploadDeviceAccounts([dev(1)]);
      final item = (db.rpcParams.single['p_items'] as List).single as Map;
      expect(item.keys.toSet(), {
        'legacy_id',
        'name',
        'type',
        'currency',
        'opening_balance',
        'opening_known',
        'opening_date',
      });
      expect(item['opening_balance'], '1.00');
      expect(item['opening_date'], '2026-01-01');
    });

    test(
      'rejected items are reported with their code; an unanswered item fails loudly',
      () async {
        db.rpcHandler = (fn, p) => [
          {
            'out_legacy_id': 'p1',
            'out_account_id': null,
            'out_result': 'rejected',
            'out_code': 'E_ACCOUNT_INVALID',
          },
        ];
        final r = await api.uploadDeviceAccounts([dev(1)]);
        expect(r.single.outcome, UploadOutcome.rejected);
        expect(r.single.code, 'E_ACCOUNT_INVALID');
        db.rpcHandler = (fn, p) => <Object?>[];
        await expectLater(
          api.uploadDeviceAccounts([dev(1)]),
          throwsA(
            isA<ApiError>().having(
              (e) => e.code,
              'code',
              ApiErrorCode.serverError,
            ),
          ),
        );
        db.rpcHandler = (fn, p) => 'not a list';
        await expectLater(
          api.uploadDeviceAccounts([dev(1)]),
          throwsA(isA<ApiError>()),
        );
      },
    );

    test(
      'sending the same list again is safe: the server answers "exists"',
      () async {
        var first = true;
        db.rpcHandler = (fn, p) => [
          for (final i in (p['p_items'] as List).cast<Map<String, Object?>>())
            {
              'out_legacy_id': i['legacy_id'],
              'out_account_id': 'acc-1',
              'out_result': first ? 'created' : 'exists',
            },
        ];
        expect(
          (await api.uploadDeviceAccounts([dev(1)])).single.outcome,
          UploadOutcome.created,
        );
        first = false;
        expect(
          (await api.uploadDeviceAccounts([dev(1)])).single.outcome,
          UploadOutcome.exists,
        );
      },
    );
  });

  group('error text', () {
    test(
      'every code has a user-facing sentence that leaks nothing internal',
      () {
        for (final c in ApiErrorCode.values) {
          final t = apiErrorText(c);
          expect(t.trim(), isNotEmpty, reason: c.wire);
          expect(t.contains('E_'), isFalse, reason: c.wire);
          expect(
            RegExp(
              r'sql|postgres|constraint|rls|exception|null',
              caseSensitive: false,
            ).hasMatch(t),
            isFalse,
            reason: '${c.wire}: $t',
          );
        }
      },
    );
  });

  group('account model', () {
    test(
      'unknown opening balance, balance and legacy id are read; old rows default to known',
      () {
        final a = LedgerAccount.fromJson(
          accountRow(known: false, opening: 0, balance: 0, legacy: 'p1'),
        );
        expect(a.openingBalanceKnown, isFalse);
        expect(a.legacyPocketId, 'p1');
        final old = Map<String, Object?>.of(accountRow())
          ..remove('opening_balance_known')
          ..remove('balance')
          ..remove('legacy_pocket_id');
        final b = LedgerAccount.fromJson(old);
        expect(b.openingBalanceKnown, isTrue);
        expect(b.balance, isNull);
        expect(
          () => LedgerAccount.fromJson(
            accountRow(known: false)..['opening_balance_known'] = 'no',
          ),
          throwsFormatException,
        );
      },
    );
  });
}
