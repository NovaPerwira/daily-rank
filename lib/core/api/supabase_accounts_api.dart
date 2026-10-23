import 'accounts_api.dart';
import 'api_error.dart';
import 'ledger_models.dart';
import 'ledger_requests.dart';
import 'postgrest_gateway.dart';

/// [AccountsApi] over PostgREST tables, the `account_balances` view and the RPC `upload_device_accounts`
/// (API/API_CONTRACT.md §7.1). Validation happens before sending so the user gets a precise message; the database
/// re-checks everything.
class SupabaseAccountsApi implements AccountsApi {
  final PostgrestGateway _db;
  final DateTime Function() _now;
  SupabaseAccountsApi(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const int _uploadBatch = 50;

  ApiError _invalid(List<FieldError> errors) => ApiError(
    ApiErrorCode.tryParse(errors.first.code) ?? ApiErrorCode.validationFailed,
  );

  LedgerAccount _parse(Map<String, Object?> row) {
    try {
      return LedgerAccount.fromJson(row);
    } on FormatException {
      // The server sent something outside the contract: report it, never guess.
      throw const ApiError(ApiErrorCode.unknown, 'malformed account');
    }
  }

  @override
  Future<List<LedgerAccount>> listAccounts() async {
    final rows = await _db.select('account_balances', orderBy: 'name');
    return [for (final r in rows) _parse(r)];
  }

  @override
  Future<LedgerAccount> createAccount(AccountDraft draft) async {
    final errors = draft.validate();
    if (errors.isNotEmpty) throw _invalid(errors);
    final user = _db.userId;
    if (user == null) throw const ApiError(ApiErrorCode.unauthenticated);
    return _parse(await _db.insertOne('accounts', draft.toRow(user)));
  }

  @override
  Future<LedgerAccount> updateAccount(String id, AccountPatch patch) async {
    if (patch.isEmpty) throw const ApiError(ApiErrorCode.validationFailed);
    final current = (await _db.select('accounts', eq: {'id': id}, limit: 1));
    if (current.isEmpty) throw const ApiError(ApiErrorCode.notFound);
    final isLiability = _parse(current.single).isLiability;
    final errors = patch.validate(isLiability: isLiability);
    if (errors.isNotEmpty) throw _invalid(errors);
    final rows = await _db.update('accounts', patch.toValues(), eq: {'id': id});
    if (rows.isEmpty) throw const ApiError(ApiErrorCode.notFound);
    return _parse(rows.single);
  }

  @override
  Future<void> archiveAccount(String id) async {
    final rows = await _db.update(
      'accounts',
      {'archived_at': _now().toUtc().toIso8601String()},
      eq: {'id': id},
    );
    if (rows.isEmpty) throw const ApiError(ApiErrorCode.notFound);
  }

  @override
  Future<List<UploadResult>> uploadDeviceAccounts(
    List<DeviceAccount> items,
  ) async {
    final out = <UploadResult>[];
    for (var i = 0; i < items.length; i += _uploadBatch) {
      final chunk = items.sublist(
        i,
        i + _uploadBatch > items.length ? items.length : i + _uploadBatch,
      );
      final raw = await _db.rpc('upload_device_accounts', {
        'p_items': [for (final a in chunk) a.toJson()],
      });
      if (raw is! List) {
        throw const ApiError(ApiErrorCode.unknown, 'unexpected upload answer');
      }
      final byId = <String, UploadResult>{};
      for (final r in raw) {
        if (r is! Map) continue;
        final legacy = r['out_legacy_id'];
        final outcome = switch (r['out_result']) {
          'created' => UploadOutcome.created,
          'exists' => UploadOutcome.exists,
          'rejected' => UploadOutcome.rejected,
          _ => null,
        };
        if (legacy is String && outcome != null) {
          final account = r['out_account_id'];
          final code = r['out_code'];
          byId[legacy] = UploadResult(
            legacyId: legacy,
            accountId: account is String ? account : null,
            outcome: outcome,
            code: code is String ? code : null,
          );
        }
      }
      for (final a in chunk) {
        final result = byId[a.legacyId];
        // An unanswered item is an incomplete reply. Fail loudly; sending the same list again is safe.
        if (result == null) {
          throw const ApiError(
            ApiErrorCode.serverError,
            'incomplete upload answer',
          );
        }
        out.add(result);
      }
    }
    return out;
  }
}
