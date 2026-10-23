import 'package:flutter/material.dart';
import 'package:life_rank/core/api/accounts_api.dart';
import 'package:life_rank/core/api/api_error.dart';
import 'package:life_rank/core/api/ledger_models.dart';
import 'package:life_rank/core/api/money.dart';
import 'package:life_rank/core/api/postgrest_gateway.dart';
import 'package:life_rank/core/model/pocket_category.dart';

/// Scriptable database seam: records every call, answers from the maps, and can be told to fail.
class FakeGateway implements PostgrestGateway {
  @override
  String? userId = 'user-1';

  final List<String> calls = [];
  final Map<String, List<Map<String, Object?>>> tables = {};
  Object? Function(String function, Map<String, Object?> params)? rpcHandler;
  ApiError? failNext;
  final List<Map<String, Object?>> rpcParams = [];

  void _maybeFail() {
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
  }

  @override
  Future<List<Map<String, Object?>>> select(
    String table, {
    String columns = '*',
    Map<String, Object> eq = const {},
    String? orderBy,
    bool ascending = true,
    int? limit,
  }) async {
    calls.add('select $table');
    _maybeFail();
    var rows = [...?tables[table]];
    for (final e in eq.entries) {
      rows = rows.where((r) => r[e.key] == e.value).toList();
    }
    if (limit != null && rows.length > limit) rows = rows.sublist(0, limit);
    return rows;
  }

  @override
  Future<Map<String, Object?>> insertOne(
    String table,
    Map<String, Object?> row,
  ) async {
    calls.add('insert $table');
    _maybeFail();
    final stored = {
      'id': 'new-${(tables[table] ?? []).length + 1}',
      'opening_date': '2026-03-10',
      ...row,
    };
    (tables[table] ??= []).add(stored);
    return stored;
  }

  @override
  Future<List<Map<String, Object?>>> update(
    String table,
    Map<String, Object?> values, {
    required Map<String, Object> eq,
  }) async {
    calls.add('update $table');
    _maybeFail();
    final out = <Map<String, Object?>>[];
    for (final r in tables[table] ?? const <Map<String, Object?>>[]) {
      if (eq.entries.every((e) => r[e.key] == e.value)) {
        r.addAll(values);
        out.add(r);
      }
    }
    return out;
  }

  @override
  Future<Object?> rpc(String function, Map<String, Object?> params) async {
    calls.add('rpc $function');
    rpcParams.add(params);
    _maybeFail();
    return rpcHandler?.call(function, params);
  }
}

Map<String, Object?> accountRow({
  String id = 'a1',
  String name = 'BCA',
  String type = 'bank',
  Object? balance = 1500000,
  Object? opening = 1500000,
  bool known = true,
  String? legacy,
}) => {
  'id': id,
  'name': name,
  'type': type,
  'scope': 'personal',
  'currency': 'IDR',
  'opening_balance': opening,
  'opening_balance_known': known,
  'opening_date': '2026-01-01',
  'is_liquid': true,
  'is_investable': false,
  'balance': balance,
  'legacy_pocket_id': legacy,
};

/// In-memory AccountsApi for screen tests.
class FakeAccountsApi implements AccountsApi {
  final List<LedgerAccount> accounts;
  final List<DeviceAccount> uploaded = [];
  final List<AccountDraft> created = [];
  final List<(String, AccountPatch)> patched = [];
  final List<String> archived = [];
  ApiError? listError;
  ApiError? saveError;
  int listCalls = 0;

  FakeAccountsApi([List<LedgerAccount>? initial]) : accounts = [...?initial];

  @override
  Future<List<LedgerAccount>> listAccounts() async {
    listCalls++;
    final e = listError;
    if (e != null) throw e;
    return [...accounts];
  }

  @override
  Future<LedgerAccount> createAccount(AccountDraft draft) async {
    final e = saveError;
    if (e != null) throw e;
    created.add(draft);
    final a = LedgerAccount.fromJson(
      accountRow(
        id: 'c${created.length}',
        name: draft.name,
        type: draft.type.wire,
        balance: (draft.openingBalance ?? Money.zero).toDecimalString(),
        opening: (draft.openingBalance ?? Money.zero).toDecimalString(),
        known: draft.openingBalance != null,
      ),
    );
    accounts.add(a);
    return a;
  }

  @override
  Future<LedgerAccount> updateAccount(String id, AccountPatch patch) async {
    final e = saveError;
    if (e != null) throw e;
    patched.add((id, patch));
    return accounts.firstWhere((a) => a.id == id);
  }

  @override
  Future<void> archiveAccount(String id) async {
    final e = saveError;
    if (e != null) throw e;
    archived.add(id);
    accounts.removeWhere((a) => a.id == id);
  }

  @override
  Future<List<UploadResult>> uploadDeviceAccounts(
    List<DeviceAccount> items,
  ) async {
    final e = saveError;
    if (e != null) throw e;
    uploaded.addAll(items);
    final out = <UploadResult>[];
    for (final i in items) {
      final existing = accounts
          .where((a) => a.legacyPocketId == i.legacyId)
          .firstOrNull;
      if (existing != null) {
        out.add(
          UploadResult(
            legacyId: i.legacyId,
            accountId: existing.id,
            outcome: UploadOutcome.exists,
          ),
        );
      } else {
        accounts.add(
          LedgerAccount.fromJson(
            accountRow(
              id: 'u-${i.legacyId}',
              name: i.name,
              type: i.type.wire,
              balance: i.openingBalance.toDecimalString(),
              opening: i.openingBalance.toDecimalString(),
              known: i.openingKnown,
              legacy: i.legacyId,
            ),
          ),
        );
        out.add(
          UploadResult(
            legacyId: i.legacyId,
            accountId: 'u-${i.legacyId}',
            outcome: UploadOutcome.created,
          ),
        );
      }
    }
    return out;
  }
}

WalletPocket pocket(
  String id,
  String name,
  double balance, {
  AccountType type = AccountType.bank,
  DateTime? created,
}) => WalletPocket(
  id: id,
  name: name,
  emoji: '💰',
  color: Colors.blue,
  initialBalance: balance,
  createdAt: created ?? DateTime(2025, 6, 1),
  type: type,
);

LedgerAccount account({
  String id = 'a1',
  String name = 'BCA',
  String type = 'bank',
  Object? balance = 1500000,
  bool known = true,
  String? legacy,
}) => LedgerAccount.fromJson(
  accountRow(
    id: id,
    name: name,
    type: type,
    balance: balance,
    known: known,
    legacy: legacy,
  ),
);
