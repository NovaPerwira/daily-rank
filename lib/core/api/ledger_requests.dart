import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'ledger_models.dart';
import 'money.dart';

/// A problem found before sending, using the same stable codes the server would answer with.
class FieldError {
  final String field;
  final String code;
  const FieldError(this.field, this.code);

  @override
  bool operator ==(Object other) =>
      other is FieldError && other.field == field && other.code == code;

  @override
  int get hashCode => Object.hash(field, code);

  @override
  String toString() => '$field:$code';
}

/// One idempotency key per user *action*. Create it when the user confirms, keep it with the pending request,
/// and reuse it for every retry of that same request. A new action gets a new key.
class IdempotencyKey {
  IdempotencyKey._();
  static const Uuid _uuid = Uuid();
  static String generate() => _uuid.v4();
  static final RegExp _shape = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static bool isValid(String s) => _shape.hasMatch(s);
}

String _dateString(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The server allows 1990-01-01 up to the database date plus one day. The extra day is the slack that covers a
/// phone whose local date is ahead of the server's UTC date (up to +14 h).
bool _dateAllowed(DateTime date, DateTime today) {
  final d = DateTime.utc(date.year, date.month, date.day);
  final max = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).add(const Duration(days: 1));
  return !d.isBefore(DateTime.utc(1990, 1, 1)) && !d.isAfter(max);
}

/// Request for the RPC `create_transaction` (income, expense, refund, reversal, adjustment).
/// For transfers use [CreateTransferRequest].
class CreateTransactionRequest {
  final String key;
  final String accountId;
  final LedgerKind kind;
  final Money amount;
  final DateTime date;
  final String? category;
  final String? note;
  final String? incomeSourceId;
  final String? reversesId;
  final FlowDirection? direction;

  const CreateTransactionRequest({
    required this.key,
    required this.accountId,
    required this.kind,
    required this.amount,
    required this.date,
    this.category,
    this.note,
    this.incomeSourceId,
    this.reversesId,
    this.direction,
  });

  List<FieldError> validate({required DateTime today}) {
    final errors = <FieldError>[];
    if (!IdempotencyKey.isValid(key)) {
      errors.add(const FieldError('key', 'E_KEY_REQUIRED'));
    }
    if (kind == LedgerKind.transfer) {
      errors.add(const FieldError('kind', 'E_KIND_UNSUPPORTED'));
    }
    if (!amount.isPositive) {
      errors.add(const FieldError('amount', 'E_AMOUNT_INVALID'));
    }
    if (!_dateAllowed(date, today)) {
      errors.add(const FieldError('date', 'E_DATE_OUT_OF_RANGE'));
    }
    final links = kind == LedgerKind.refund || kind == LedgerKind.reversal;
    if (links && reversesId == null) {
      errors.add(const FieldError('reverses_id', 'E_ORIGINAL_REQUIRED'));
    }
    if (!links && reversesId != null) {
      errors.add(const FieldError('reverses_id', 'E_LINK_NOT_ALLOWED'));
    }
    if (incomeSourceId != null && kind != LedgerKind.income) {
      errors.add(const FieldError('income_source_id', 'E_SOURCE_NOT_ALLOWED'));
    }
    if (kind == LedgerKind.adjustment && direction == null) {
      errors.add(const FieldError('direction', 'E_DIRECTION_REQUIRED'));
    }
    if ((category?.length ?? 0) > 80) {
      errors.add(const FieldError('category', 'E_TEXT_TOO_LONG'));
    }
    if ((note?.length ?? 0) > 4000) {
      errors.add(const FieldError('note', 'E_TEXT_TOO_LONG'));
    }
    return errors;
  }

  /// Named parameters of the SQL function, `p_*`. Money travels as a decimal string, never as a float.
  Map<String, Object?> toRpcParams() => {
    'p_key': key,
    'p_account': accountId,
    'p_kind': kind.wire,
    'p_amount': amount.toDecimalString(),
    'p_date': _dateString(date),
    'p_category': category,
    'p_note': note,
    'p_income_source': incomeSourceId,
    'p_reverses': reversesId,
    'p_direction': direction == null
        ? null
        : (direction == FlowDirection.inflow ? 'inflow' : 'outflow'),
  };
}

/// Request for the RPC `create_transfer` (same-scope transfers between the user's own accounts).
class CreateTransferRequest {
  final String key;
  final String fromAccountId;
  final String toAccountId;
  final Money amount;
  final DateTime date;
  final String? note;

  /// Cross-currency only: the amount received and the rate used, with its date and source.
  final Money? toAmount;
  final String? fxRate;
  final DateTime? fxRateDate;
  final String? fxSource;

  const CreateTransferRequest({
    required this.key,
    required this.fromAccountId,
    required this.toAccountId,
    required this.amount,
    required this.date,
    this.note,
    this.toAmount,
    this.fxRate,
    this.fxRateDate,
    this.fxSource,
  });

  /// [sameCurrency] comes from the two accounts; the client knows it, the server re-checks it.
  List<FieldError> validate({
    required DateTime today,
    required bool sameCurrency,
  }) {
    final errors = <FieldError>[];
    if (!IdempotencyKey.isValid(key)) {
      errors.add(const FieldError('key', 'E_KEY_REQUIRED'));
    }
    if (fromAccountId == toAccountId) {
      errors.add(const FieldError('to_account', 'E_TRANSFER_SAME_ACCOUNT'));
    }
    if (!amount.isPositive) {
      errors.add(const FieldError('amount', 'E_AMOUNT_INVALID'));
    }
    if (!_dateAllowed(date, today)) {
      errors.add(const FieldError('date', 'E_DATE_OUT_OF_RANGE'));
    }
    if (sameCurrency) {
      if (toAmount != null && toAmount != amount) {
        errors.add(const FieldError('to_amount', 'E_TRANSFER_AMOUNT_MISMATCH'));
      }
    } else {
      if (toAmount == null ||
          fxRate == null ||
          fxRateDate == null ||
          fxSource == null) {
        errors.add(const FieldError('fx', 'E_FX_REQUIRED'));
      } else if (!toAmount!.isPositive) {
        errors.add(const FieldError('to_amount', 'E_AMOUNT_INVALID'));
      }
    }
    return errors;
  }

  Map<String, Object?> toRpcParams() => {
    'p_key': key,
    'p_from': fromAccountId,
    'p_to': toAccountId,
    'p_amount': amount.toDecimalString(),
    'p_date': _dateString(date),
    'p_note': note,
    'p_to_amount': toAmount?.toDecimalString(),
    'p_fx_rate': fxRate,
    'p_fx_rate_date': fxRateDate == null ? null : _dateString(fxRateDate!),
    'p_fx_source': fxSource,
  };
}

/// Request for the RPC `void_transaction`.
class VoidTransactionRequest {
  final String key;
  final String transactionId;
  const VoidTransactionRequest({
    required this.key,
    required this.transactionId,
  });

  Map<String, Object?> toRpcParams() => {'p_key': key, 'p_id': transactionId};
}

/// Keyset position for lists ordered by date (newest first) then id. Opaque to callers.
/// The filter below selects the rows strictly after the cursor in that order.
class Cursor {
  final DateTime date;
  final String id;
  const Cursor(this.date, this.id);

  String encode() => base64Url.encode(
    utf8.encode(jsonEncode({'v': 1, 'd': _dateString(date), 'i': id})),
  );

  /// Null for anything that is not a cursor this client produced (tampered, truncated, wrong version).
  static Cursor? tryDecode(String s) {
    try {
      final j = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(s))),
      );
      if (j is! Map || j['v'] != 1 || j.length != 3) return null;
      final d = j['d'];
      final i = j['i'];
      if (d is! String ||
          i is! String ||
          !IdempotencyKey.isValid(i) ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d)) {
        return null;
      }
      final parsed = DateTime.tryParse(d);
      if (parsed == null) return null;
      return Cursor(DateTime(parsed.year, parsed.month, parsed.day), i);
    } catch (_) {
      return null;
    }
  }

  /// PostgREST `or` filter for "after this row" when ordering by `date desc, id desc`.
  String toPostgrestFilter() {
    final d = _dateString(date);
    return 'date.lt.$d,and(date.eq.$d,id.lt.$id)';
  }
}

/// One page of a list plus the cursor for the next one (null at the end).
class Page<T> {
  static const int defaultSize = 50;
  static const int maxSize = 100;

  final List<T> items;
  final String? nextCursor;
  const Page(this.items, this.nextCursor);

  /// Clamps a requested page size to the contract (1..100).
  static int clampSize(int? requested) =>
      (requested ?? defaultSize).clamp(1, maxSize);
}
