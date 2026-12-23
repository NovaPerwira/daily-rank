import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/api/api_error.dart';
import 'package:life_rank/core/api/cashflow_api.dart';
import 'package:life_rank/core/api/money.dart';

import '../accounts/accounts_test_support.dart';

Map<String, Object?> payload({
  Object? income = 6000000,
  Object? expense = 200000,
  Object? net = 5800000,
  Object? rate = 0.966667,
  int ledger = 9,
  int legacy = 0,
  bool complete = true,
}) => {
  'formula_version': 'fv1',
  'month': '2026-03-01',
  'income': income,
  'expense': expense,
  'net_saving': net,
  'savings_rate': rate,
  'ledger_rows': ledger,
  'legacy_rows': legacy,
  'complete': complete,
};

void main() {
  late FakeGateway db;
  late SupabaseCashflowApi api;

  setUp(() {
    db = FakeGateway();
    api = SupabaseCashflowApi(db);
  });

  test('asks the server for the first day of the month, once', () async {
    db.rpcHandler = (_, _) => payload();
    await api.monthlyCashflow(DateTime(2026, 3, 17, 14, 30));
    expect(db.calls, ['rpc monthly_cashflow']);
    expect(db.rpcParams.single, {'p_month': '2026-03-01'});
  });

  test(
    'reads exact money, never a float (D-08), and the savings rate',
    () async {
      db.rpcHandler = (_, _) =>
          payload(income: '6000000.00', expense: 200000, net: 5800000.5);
      final r = await api.monthlyCashflow(DateTime(2026, 3));
      expect(r.income, Money.ofMinor(600000000));
      expect(r.expense, Money.ofMinor(20000000));
      expect(r.netSaving, Money.ofMinor(580000050));
      expect(r.savingsRate, closeTo(0.966667, 1e-9));
      expect(r.formulaVersion, 'fv1');
      expect(r.month, DateTime(2026, 3));
      expect(r.complete, isTrue);
    },
  );

  test(
    'income of zero gives an unknown rate (null), not 0 or infinity',
    () async {
      db.rpcHandler = (_, _) =>
          payload(income: 0, expense: 25000, net: -25000, rate: null);
      final r = await api.monthlyCashflow(DateTime(2026, 4));
      expect(r.savingsRate, isNull);
      expect(r.netSaving.isNegative, isTrue);
    },
  );

  test(
    'legacy rows make the figure partial instead of being guessed at',
    () async {
      db.rpcHandler = (_, _) => payload(legacy: 4, complete: false);
      final r = await api.monthlyCashflow(DateTime(2026, 3));
      expect(r.legacyRows, 4);
      expect(r.complete, isFalse);
    },
  );

  test('a response outside the contract is reported, never guessed', () async {
    for (final bad in <Object?>[
      null,
      'nope',
      payload(income: 'abc'),
      payload(income: 12.345),
      payload(rate: 'x'),
      payload(ledger: -1),
      {...payload(), 'complete': 'yes'},
      {...payload(), 'month': 'soon'},
    ]) {
      db.rpcHandler = (_, _) => bad;
      await expectLater(
        api.monthlyCashflow(DateTime(2026, 3)),
        throwsA(
          isA<ApiError>().having((e) => e.code, 'code', ApiErrorCode.unknown),
        ),
        reason: '$bad',
      );
    }
  });

  test('database errors pass through with their stable code', () async {
    db.failNext = const ApiError(ApiErrorCode.unauthenticated);
    await expectLater(
      api.monthlyCashflow(DateTime(2026, 3)),
      throwsA(
        isA<ApiError>().having(
          (e) => e.code,
          'code',
          ApiErrorCode.unauthenticated,
        ),
      ),
    );
  });
}
