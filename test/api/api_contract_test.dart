import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/api/api_error.dart';
import 'package:life_rank/core/api/ledger_models.dart';
import 'package:life_rank/core/api/ledger_requests.dart';
import 'package:life_rank/core/api/money.dart';

const _sqlPath = 'supabase/migrations/20261014000000_core_accounts_ledger.sql';
final _today = DateTime(2026, 3, 10);
final _key = IdempotencyKey.generate();
const _acct = 'a0000000-0000-0000-0000-000000000001';

Map<String, dynamic> _vectors() =>
    jsonDecode(File('API/contract_vectors.json').readAsStringSync())
        as Map<String, dynamic>;

DateTime _dateToken(String s) {
  if (s == 'TODAY') return _today;
  if (s.startsWith('TODAY+')) {
    return _today.add(Duration(days: int.parse(s.substring(6))));
  }
  final d = DateTime.parse(s);
  return DateTime(d.year, d.month, d.day);
}

CreateTransactionRequest _expense({
  Money? amount,
  DateTime? date,
  LedgerKind kind = LedgerKind.expense,
  String? reverses,
  String? source,
  FlowDirection? direction,
  String? category,
  String? note,
}) => CreateTransactionRequest(
  key: _key,
  accountId: _acct,
  kind: kind,
  amount: amount ?? Money.parse('100'),
  date: date ?? _today,
  reversesId: reverses,
  incomeSourceId: source,
  direction: direction,
  category: category,
  note: note,
);

/// Parameter names of a SQL function, read from the migration so the client can never drift from it.
List<String> _sqlParams(String function) {
  final sql = File(_sqlPath).readAsStringSync();
  final start = sql.indexOf('create or replace function public.$function(');
  expect(start, greaterThanOrEqualTo(0), reason: function);
  final end = sql.indexOf('returns', start);
  return RegExp(
    r'\bp_[a-z_]+',
  ).allMatches(sql.substring(start, end)).map((m) => m.group(0)!).toList();
}

void main() {
  group('Money', () {
    test('parses exactly and round-trips', () {
      expect(Money.parse('1234.5').minor, 123450);
      expect(Money.parse('0.01').minor, 1);
      expect(Money.parse('9999999999999.99').minor, Money.maxMinor);
      expect(
        Money.parse('-0.05', allowNegative: true).toDecimalString(),
        '-0.05',
      );
      expect(Money.parse('7').toDecimalString(), '7.00');
    });

    test('rejects what the server would not accept', () {
      for (final s in [
        '',
        ' 1',
        '1 ',
        '1e3',
        '1,5',
        '1.234',
        '.5',
        '5.',
        'abc',
        '0x10',
        '10000000000000',
        '--1',
        '+1',
      ]) {
        expect(Money.tryParse(s), isNull, reason: s);
      }
      expect(Money.tryParse('-1'), isNull); // unsigned by default
    });

    test('sums without drift, unlike floating point', () {
      expect(0.1 + 0.2 == 0.3, isFalse);
      expect(Money.parse('0.10') + Money.parse('0.20'), Money.parse('0.30'));
      var total = Money.zero;
      for (var i = 0; i < 10000; i++) {
        total = total + Money.parse('0.01');
      }
      expect(total, Money.parse('100.00'));
    });

    test('reads JSON numbers only when they are exact in 1/100 units', () {
      expect(Money.fromJson(12.34).minor, 1234);
      expect(Money.fromJson(5).minor, 500);
      expect(Money.fromJson('-3.40').minor, -340);
      expect(Money.fromJson(1234567890123.45).minor, 123456789012345);
      for (final bad in [
        1.234,
        double.nan,
        double.infinity,
        1e14,
        null,
        true,
        '1.2.3',
      ]) {
        expect(
          () => Money.fromJson(bad),
          throwsA(anyOf(isA<FormatException>(), isA<RangeError>())),
          reason: '$bad',
        );
      }
    });

    test('is bounded', () {
      expect(() => Money.ofMinor(Money.maxMinor + 1), throwsRangeError);
      expect(
        () => Money.parse('9999999999999.99') + Money.parse('0.01'),
        throwsRangeError,
      );
    });
  });

  group('shared validation vectors agree with the client rules', () {
    test('amount', () {
      for (final v in (_vectors()['amount'] as List)) {
        final input = v['input'] as String;
        final parsed = Money.tryParse(input);
        final accepted = parsed != null && parsed.isPositive;
        expect(accepted, v['valid'], reason: 'amount "$input"');
      }
    });

    test('date', () {
      for (final v in (_vectors()['date'] as List)) {
        final input = v['input'] as String;
        final errors = _expense(
          date: _dateToken(input),
        ).validate(today: _today);
        expect(
          !errors.any((e) => e.field == 'date'),
          v['valid'],
          reason: 'date "$input"',
        );
      }
    });

    test('kind for create_transaction', () {
      for (final v in (_vectors()['kind'] as List)) {
        final input = v['input'] as String;
        final kind = LedgerKind.values
            .where((k) => k.wire == input)
            .firstOrNull;
        final accepted = kind != null && kind != LedgerKind.transfer;
        expect(accepted, v['valid'], reason: 'kind "$input"');
      }
      expect(
        _expense(kind: LedgerKind.transfer).validate(today: _today),
        contains(const FieldError('kind', 'E_KIND_UNSUPPORTED')),
      );
    });
  });

  group('request validation', () {
    test(
      'a valid request has no errors',
      () => expect(_expense().validate(today: _today), isEmpty),
    );

    test('mirrors the server rules with the same codes', () {
      expect(
        _expense(amount: Money.zero).validate(today: _today),
        contains(const FieldError('amount', 'E_AMOUNT_INVALID')),
      );
      expect(
        _expense(kind: LedgerKind.refund).validate(today: _today),
        contains(const FieldError('reverses_id', 'E_ORIGINAL_REQUIRED')),
      );
      expect(
        _expense(reverses: 'x').validate(today: _today),
        contains(const FieldError('reverses_id', 'E_LINK_NOT_ALLOWED')),
      );
      expect(
        _expense(source: 'x').validate(today: _today),
        contains(const FieldError('income_source_id', 'E_SOURCE_NOT_ALLOWED')),
      );
      expect(
        _expense(kind: LedgerKind.adjustment).validate(today: _today),
        contains(const FieldError('direction', 'E_DIRECTION_REQUIRED')),
      );
      expect(
        _expense(category: 'x' * 81).validate(today: _today),
        contains(const FieldError('category', 'E_TEXT_TOO_LONG')),
      );
      expect(
        _expense(note: 'x' * 4001).validate(today: _today),
        contains(const FieldError('note', 'E_TEXT_TOO_LONG')),
      );
      final bad = CreateTransactionRequest(
        key: 'nope',
        accountId: _acct,
        kind: LedgerKind.expense,
        amount: Money.parse('1'),
        date: _today,
      );
      expect(
        bad.validate(today: _today),
        contains(const FieldError('key', 'E_KEY_REQUIRED')),
      );
    });

    test(
      'a refund with its original is valid; only income may name a source',
      () {
        expect(
          _expense(
            kind: LedgerKind.refund,
            reverses: _acct,
          ).validate(today: _today),
          isEmpty,
        );
        expect(
          _expense(
            kind: LedgerKind.income,
            source: 'c0000000-0000-0000-0000-000000000001',
          ).validate(today: _today),
          isEmpty,
        );
      },
    );

    test('transfer rules, same and different currency', () {
      CreateTransferRequest t({
        String? to,
        Money? toAmount,
        String? fx,
        DateTime? fxDate,
        String? fxSource,
        Money? amount,
      }) => CreateTransferRequest(
        key: _key,
        fromAccountId: _acct,
        toAccountId: to ?? 'b',
        amount: amount ?? Money.parse('500'),
        date: _today,
        toAmount: toAmount,
        fxRate: fx,
        fxRateDate: fxDate,
        fxSource: fxSource,
      );
      expect(t().validate(today: _today, sameCurrency: true), isEmpty);
      expect(
        t(to: _acct).validate(today: _today, sameCurrency: true),
        contains(const FieldError('to_account', 'E_TRANSFER_SAME_ACCOUNT')),
      );
      expect(
        t(
          toAmount: Money.parse('501'),
        ).validate(today: _today, sameCurrency: true),
        contains(const FieldError('to_amount', 'E_TRANSFER_AMOUNT_MISMATCH')),
      );
      expect(
        t().validate(today: _today, sameCurrency: false),
        contains(const FieldError('fx', 'E_FX_REQUIRED')),
      );
      expect(
        t(
          toAmount: Money.parse('30'),
          fx: '16000',
          fxDate: _today,
          fxSource: 'manual',
        ).validate(today: _today, sameCurrency: false),
        isEmpty,
      );
    });

    test('parameter names equal the SQL function signatures', () {
      expect(
        _expense().toRpcParams().keys.toList()..sort(),
        _sqlParams('create_transaction')..sort(),
      );
      expect(
        CreateTransferRequest(
          key: _key,
          fromAccountId: 'a',
          toAccountId: 'b',
          amount: Money.parse('1'),
          date: _today,
        ).toRpcParams().keys.toList()..sort(),
        _sqlParams('create_transfer')..sort(),
      );
      expect(
        VoidTransactionRequest(
          key: _key,
          transactionId: _acct,
        ).toRpcParams().keys.toList()..sort(),
        _sqlParams('void_transaction')..sort(),
      );
    });

    test('money and dates travel as strings, never as floats', () {
      final p = _expense(amount: Money.parse('1234.5')).toRpcParams();
      expect(p['p_amount'], '1234.50');
      expect(p['p_date'], '2026-03-10');
      expect(jsonEncode(p), contains('"p_amount":"1234.50"'));
    });

    test('idempotency keys are valid and unique', () {
      final keys = {for (var i = 0; i < 1000; i++) IdempotencyKey.generate()};
      expect(keys.length, 1000);
      expect(keys.every(IdempotencyKey.isValid), isTrue);
      expect(IdempotencyKey.isValid('not-a-key'), isFalse);
    });
  });

  group('errors', () {
    test(
      'every code the database raises is known to the client, and nothing server-only is missing',
      () {
        final sql = Directory('supabase/migrations')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.sql'))
            .map((f) => f.readAsStringSync())
            .join('\n');
        final inSql = RegExp(
          r"detail = '(E_[A-Z_]+)'",
        ).allMatches(sql).map((m) => m.group(1)!).toSet();
        expect(inSql, isNotEmpty);
        for (final code in inSql) {
          expect(
            ApiErrorCode.tryParse(code),
            isNotNull,
            reason: '$code is raised by SQL but missing from ApiErrorCode',
          );
        }
        const clientOnly = {'E_STALE', 'E_TEXT_TOO_LONG'};
        final inDart = ApiErrorCode.values
            .map((c) => c.wire)
            .where((w) => w.startsWith('E_') && !clientOnly.contains(w))
            .toSet();
        expect(
          inDart.difference(inSql),
          isEmpty,
          reason: 'declared in Dart but never raised by SQL',
        );
      },
    );

    test('the contract document lists every error code', () {
      final doc = File('API/API_CONTRACT.md').readAsStringSync();
      for (final c in ApiErrorCode.values) {
        expect(
          doc.contains('`${c.wire}`'),
          isTrue,
          reason: '${c.wire} is not documented in API/API_CONTRACT.md',
        );
      }
    });

    test('wire codes are unique', () {
      final wires = ApiErrorCode.values.map((c) => c.wire).toList();
      expect(wires.toSet().length, wires.length);
    });

    test(
      'the stable detail code wins; constraint names and SQLSTATE are fallbacks',
      () {
        expect(
          ApiError.fromPostgrest(
            code: '23514',
            message: 'anything',
            details: 'E_REFUND_EXCEEDS_ORIGINAL',
          ).code,
          ApiErrorCode.refundExceedsOriginal,
        );
        expect(
          ApiError.fromPostgrest(
            code: '23514',
            message:
                'new row violates check constraint "transactions_text_lengths"',
          ).code,
          ApiErrorCode.textTooLong,
        );
        expect(
          ApiError.fromPostgrest(code: '42501', message: 'x').code,
          ApiErrorCode.forbidden,
        );
        expect(
          ApiError.fromPostgrest(code: '23505').code,
          ApiErrorCode.conflict,
        );
        expect(
          ApiError.fromPostgrest(code: '23503').code,
          ApiErrorCode.invalidReference,
        );
        expect(
          ApiError.fromPostgrest(code: '22023').code,
          ApiErrorCode.validationFailed,
        );
        expect(
          ApiError.fromPostgrest(code: 'PGRST301').code,
          ApiErrorCode.unauthenticated,
        );
        expect(
          ApiError.fromPostgrest(code: '40001').code,
          ApiErrorCode.serverError,
        );
        expect(
          ApiError.fromPostgrest(code: 'WEIRD').code,
          ApiErrorCode.unknown,
        );
        expect(ApiError.fromPostgrest().code, ApiErrorCode.unknown);
      },
    );

    test('an unknown detail text is not trusted as a code', () {
      expect(
        ApiError.fromPostgrest(code: '22023', details: 'E_MADE_UP').code,
        ApiErrorCode.validationFailed,
      );
    });

    test('retry and message keys', () {
      expect(ApiErrorCode.networkUnavailable.retryable, isTrue);
      expect(ApiErrorCode.keyReused.retryable, isFalse);
      expect(ApiErrorCode.amountInvalid.retryable, isFalse);
      expect(
        ApiErrorCode.amountInvalid.messageKey,
        'api.error.E_AMOUNT_INVALID',
      );
    });

    test('an error never carries a message that could echo user data', () {
      final e = ApiError.fromPostgrest(
        code: '22023',
        message: 'Rp 1.500.000 Toko Contoh',
        details: null,
      );
      expect(e.toString().contains('Toko'), isFalse);
      expect(e.debug, '22023');
    });
  });

  group('models are strict', () {
    Map<String, Object?> tx([Map<String, Object?> over = const {}]) => {
      'id': 'b0000000-0000-0000-0000-000000000009',
      'account_id': _acct,
      'kind': 'expense',
      'type': 'expense',
      'amount': 12.5,
      'currency': 'IDR',
      'category': 'Food',
      'note': null,
      'date': '2026-03-10',
      'status': 'posted',
      'revision': 1,
      ...over,
    };

    test('reads a transaction and signs its amount', () {
      final t = LedgerTransaction.fromJson(tx());
      expect(t.amount.minor, 1250);
      expect(t.signedAmount.minor, -1250);
      expect(
        LedgerTransaction.fromJson(
          tx({'type': 'income', 'kind': 'income'}),
        ).signedAmount.minor,
        1250,
      );
      expect(
        LedgerTransaction.fromJson(tx({'status': 'voided'})).signedAmount,
        Money.zero,
      );
    });

    test('refuses legacy rows, unknown values and malformed fields', () {
      expect(
        () => LedgerTransaction.fromJson(tx({'kind': null})),
        throwsFormatException,
      );
      expect(
        () => LedgerTransaction.fromJson(tx({'account_id': null})),
        throwsFormatException,
      );
      expect(
        () => LedgerTransaction.fromJson(tx({'kind': 'gift'})),
        throwsFormatException,
      );
      expect(
        () => LedgerTransaction.fromJson(tx({'status': 'archived'})),
        throwsFormatException,
      );
      expect(
        () => LedgerTransaction.fromJson(tx({'amount': 1.234})),
        throwsFormatException,
      );
      expect(
        () => LedgerTransaction.fromJson(tx({'amount': 0})),
        throwsFormatException,
      );
      expect(
        () => LedgerTransaction.fromJson(tx({'currency': 'idr'})),
        throwsFormatException,
      );
      expect(
        () => LedgerTransaction.fromJson(tx({'date': '10/03/2026'})),
        throwsFormatException,
      );
      expect(
        () => LedgerTransaction.fromJson(tx({'revision': 0})),
        throwsFormatException,
      );
      expect(
        () => LedgerTransaction.fromJson(tx({'revision': '1'})),
        throwsFormatException,
      );
      expect(
        () => LedgerTransaction.fromJson(tx({'id': null})),
        throwsFormatException,
      );
    });

    test('reads accounts, income sources and RPC results', () {
      final a = LedgerAccount.fromJson({
        'id': _acct,
        'name': 'Bank',
        'type': 'credit',
        'scope': 'personal',
        'currency': 'IDR',
        'opening_balance': -100.0,
        'opening_date': '2026-01-01',
        'is_liquid': false,
        'is_investable': false,
        'archived_at': null,
      });
      expect(a.isLiability, isTrue);
      expect(a.openingBalance.minor, -10000);
      expect(
        () => LedgerAccount.fromJson({'id': _acct}),
        throwsFormatException,
      );
      expect(
        IncomeSource.fromJson({
          'id': 'i',
          'name': 'Salary',
          'kind': 'business_distribution',
          'continues_without_work': false,
          'active': true,
        }).kind,
        IncomeSourceKind.businessDistribution,
      );
      expect(
        CreateTransferResult.fromJson({
          'transfer_group_id': 'g',
          'out_id': 'o',
          'in_id': 'i',
        }).inId,
        'i',
      );
      expect(
        VoidResult.fromJson({
          'voided': ['a', 'b'],
        }).voided,
        ['a', 'b'],
      );
      expect(() => VoidResult.fromJson({'voided': 'a'}), throwsFormatException);
      expect(
        () => CreateTransactionResult.fromJson({'id': 'x'}),
        throwsFormatException,
      );
    });
  });

  group('pagination', () {
    test('cursor round-trips and builds the keyset filter', () {
      final c = Cursor(
        DateTime(2026, 3, 10),
        'b0000000-0000-0000-0000-000000000009',
      );
      final back = Cursor.tryDecode(c.encode())!;
      expect(back.date, c.date);
      expect(back.id, c.id);
      expect(
        c.toPostgrestFilter(),
        'date.lt.2026-03-10,and(date.eq.2026-03-10,id.lt.b0000000-0000-0000-0000-000000000009)',
      );
    });

    test(
      'anything that is not our cursor is refused (and cannot inject into the filter)',
      () {
        for (final s in [
          '',
          'abc',
          base64Url.encode(utf8.encode('{"v":2,"d":"2026-03-10","i":"x"}')),
          base64Url.encode(utf8.encode('[1]')),
          base64Url.encode(
            utf8.encode(
              '{"v":1,"d":"2026-03-10)),or(id.neq.x","i":"b0000000-0000-0000-0000-000000000009"}',
            ),
          ),
          base64Url.encode(
            utf8.encode('{"v":1,"d":"2026-03-10","i":"x,or(user_id.neq.0)"}'),
          ),
        ]) {
          expect(Cursor.tryDecode(s), isNull, reason: s);
        }
      },
    );

    test('page size is clamped to the contract', () {
      expect(Page.clampSize(null), 50);
      expect(Page.clampSize(0), 1);
      expect(Page.clampSize(500), 100);
      expect(Page.clampSize(25), 25);
    });
  });
}
