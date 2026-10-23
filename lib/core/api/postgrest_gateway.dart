import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supa.dart';
import 'api_error.dart';

/// The few database operations the API layer needs. A thin seam so the repositories above it (parsing, error
/// mapping, validation) are tested with a fake, and only this file touches the Supabase SDK.
///
/// Every method throws [ApiError]; callers never see an SDK exception.
abstract class PostgrestGateway {
  /// The signed-in user's id, or null.
  String? get userId;

  Future<List<Map<String, Object?>>> select(
    String table, {
    String columns = '*',
    Map<String, Object> eq = const {},
    String? orderBy,
    bool ascending = true,
    int? limit,
  });

  /// Inserts one row and returns it.
  Future<Map<String, Object?>> insertOne(
    String table,
    Map<String, Object?> row,
  );

  /// Updates rows matching [eq] and returns them. Zero rows means nothing matched (not an error here).
  Future<List<Map<String, Object?>>> update(
    String table,
    Map<String, Object?> values, {
    required Map<String, Object> eq,
  });

  /// Calls a database function and returns its decoded JSON result.
  Future<Object?> rpc(String function, Map<String, Object?> params);
}

/// Real implementation over the Supabase SDK. Not unit-tested (it needs a live project); the logic that depends on
/// it is tested against a fake gateway.
class SupabasePostgrestGateway implements PostgrestGateway {
  const SupabasePostgrestGateway();

  @override
  String? get userId {
    if (!Supa.isConfigured) return null;
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Account switches mid-request must not write into the wrong account's data.
  void _sameUser(String? before) {
    if (before == null || userId != before) {
      throw const ApiError(ApiErrorCode.unauthenticated);
    }
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    final before = userId;
    if (before == null) throw const ApiError(ApiErrorCode.unauthenticated);
    try {
      final result = await body().timeout(const Duration(seconds: 30));
      _sameUser(before);
      return result;
    } on ApiError {
      rethrow;
    } on PostgrestException catch (e) {
      throw ApiError.fromPostgrest(
        code: e.code,
        message: e.message,
        details: e.details is String ? e.details as String : null,
      );
    } on AuthException {
      throw const ApiError(ApiErrorCode.unauthenticated);
    } on TimeoutException {
      throw const ApiError(ApiErrorCode.timeout);
    } on SocketException {
      throw const ApiError(ApiErrorCode.networkUnavailable);
    } on HttpException {
      throw const ApiError(ApiErrorCode.networkUnavailable);
    } catch (_) {
      throw const ApiError(ApiErrorCode.unknown);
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
  }) => _guard(() async {
    var q = Supa.client.from(table).select(columns);
    for (final e in eq.entries) {
      q = q.eq(e.key, e.value);
    }
    PostgrestTransformBuilder<List<Map<String, dynamic>>> t = q;
    if (orderBy != null) t = t.order(orderBy, ascending: ascending);
    if (limit != null) t = t.limit(limit);
    final rows = await t;
    return [for (final r in rows) Map<String, Object?>.from(r)];
  });

  @override
  Future<Map<String, Object?>> insertOne(
    String table,
    Map<String, Object?> row,
  ) => _guard(
    () async => Map<String, Object?>.from(
      await Supa.client.from(table).insert(row).select().single(),
    ),
  );

  @override
  Future<List<Map<String, Object?>>> update(
    String table,
    Map<String, Object?> values, {
    required Map<String, Object> eq,
  }) => _guard(() async {
    var q = Supa.client.from(table).update(values);
    for (final e in eq.entries) {
      q = q.eq(e.key, e.value);
    }
    final rows = await q.select();
    return [for (final r in rows) Map<String, Object?>.from(r)];
  });

  @override
  Future<Object?> rpc(String function, Map<String, Object?> params) =>
      _guard(() async => await Supa.client.rpc(function, params: params));
}
