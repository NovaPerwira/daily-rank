/// Every error the API can report, with its stable wire code. The E_* codes below the first group are raised by
/// the SQL functions and triggers (`detail = 'E_…'`); the rest come from constraint names, the transport or the
/// client. UI text is chosen from the code, never from the server message.
enum ApiErrorCode {
  // Raised by the database. A test keeps this list equal to the codes in
  // supabase/migrations/20261014000000_core_accounts_ledger.sql.
  unauthenticated('E_UNAUTHENTICATED'),
  keyRequired('E_KEY_REQUIRED'),
  keyReused('E_KEY_REUSED'),
  kindUnsupported('E_KIND_UNSUPPORTED'),
  amountInvalid('E_AMOUNT_INVALID'),
  dateOutOfRange('E_DATE_OUT_OF_RANGE'),
  accountNotFound('E_ACCOUNT_NOT_FOUND'),
  sourceAccountNotFound('E_SOURCE_ACCOUNT_NOT_FOUND'),
  destAccountNotFound('E_DEST_ACCOUNT_NOT_FOUND'),
  originalRequired('E_ORIGINAL_REQUIRED'),
  originalNotFound('E_ORIGINAL_NOT_FOUND'),
  originalVoided('E_ORIGINAL_VOIDED'),
  linkNotAllowed('E_LINK_NOT_ALLOWED'),
  sourceNotAllowed('E_SOURCE_NOT_ALLOWED'),
  directionRequired('E_DIRECTION_REQUIRED'),
  transferSameAccount('E_TRANSFER_SAME_ACCOUNT'),
  transferScope('E_TRANSFER_SCOPE'),
  transferAmountMismatch('E_TRANSFER_AMOUNT_MISMATCH'),
  transferInvalid('E_TRANSFER_INVALID'),
  fxRequired('E_FX_REQUIRED'),
  currencyMismatch('E_CURRENCY_MISMATCH'),
  refundTargetInvalid('E_REFUND_TARGET_INVALID'),
  reversalInvalid('E_REVERSAL_INVALID'),
  refundExceedsOriginal('E_REFUND_EXCEEDS_ORIGINAL'),
  transactionNotFound('E_TRANSACTION_NOT_FOUND'),
  legacyVoid('E_LEGACY_VOID'),
  voidBlockedByLinks('E_VOID_BLOCKED_BY_LINKS'),
  voidedImmutable('E_VOIDED_IMMUTABLE'),
  immutable('E_IMMUTABLE'),
  accountLocked('E_ACCOUNT_LOCKED'),
  batchTooLarge('E_BATCH_TOO_LARGE'),
  accountInvalid('E_ACCOUNT_INVALID'),

  // Mapped from constraint names on direct table writes.
  textTooLong('E_TEXT_TOO_LONG'),

  // Client and transport.
  stale('E_STALE'),
  forbidden('FORBIDDEN'),
  notFound('NOT_FOUND'),
  conflict('CONFLICT'),
  invalidReference('INVALID_REFERENCE'),
  ruleViolation('RULE_VIOLATION'),
  validationFailed('VALIDATION_FAILED'),
  rateLimited('RATE_LIMITED'),
  networkUnavailable('NETWORK'),
  timeout('TIMEOUT'),
  serverError('SERVER_ERROR'),
  unknown('UNKNOWN');

  final String wire;
  const ApiErrorCode(this.wire);

  static ApiErrorCode? tryParse(String? wire) {
    for (final c in values) {
      if (c.wire == wire) return c;
    }
    return null;
  }

  /// Safe to repeat the same request (same idempotency key) without asking the user.
  bool get retryable =>
      this == networkUnavailable ||
      this == timeout ||
      this == serverError ||
      this == rateLimited;

  /// Localisation key for the UI, e.g. "api.error.E_AMOUNT_INVALID".
  String get messageKey => 'api.error.$wire';
}

class ApiError implements Exception {
  final ApiErrorCode code;

  /// Developer diagnostics only (a SQLSTATE); never shown to users and never carries amounts or notes.
  final String? debug;

  /// The raw `E_…` code of a function outside the core ledger (for example the social API), which has no entry in
  /// [ApiErrorCode]. Null for every error the core API knows. Safe to show to the app, never to the user as text.
  final String? serverCode;
  const ApiError(this.code, [this.debug, this.serverCode]);

  /// Maps a PostgREST/Postgres error. [details] is the Postgres DETAIL, which carries our stable code.
  /// Constraint names are read from [message] for direct table writes.
  factory ApiError.fromPostgrest({
    String? code,
    String? message,
    String? details,
  }) {
    final fromDetail = ApiErrorCode.tryParse(details);
    if (fromDetail != null) return ApiError(fromDetail, code);
    final extra = details != null && RegExp(r'^E_[A-Z_]+$').hasMatch(details)
        ? details
        : null;

    final constraint = RegExp(
      r'constraint "([^"]+)"',
    ).firstMatch(message ?? '')?.group(1);
    final fromConstraint = constraint == null
        ? null
        : _constraintCodes[constraint];
    if (fromConstraint != null) return ApiError(fromConstraint, code);

    final mapped = switch (code) {
      '42501' => ApiErrorCode.forbidden,
      'PGRST301' || 'PGRST303' => ApiErrorCode.unauthenticated,
      'P0002' || 'PGRST116' => ApiErrorCode.notFound,
      '23505' => ApiErrorCode.conflict,
      '23503' => ApiErrorCode.invalidReference,
      '23514' || '23502' => ApiErrorCode.ruleViolation,
      '22023' ||
      '22P02' ||
      '22003' ||
      '22007' ||
      '22008' => ApiErrorCode.validationFailed,
      '40001' || '40P01' || '55P03' || '57014' => ApiErrorCode.serverError,
      '429' => ApiErrorCode.rateLimited,
      _ =>
        (code != null && code.startsWith('XX'))
            ? ApiErrorCode.serverError
            : ApiErrorCode.unknown,
    };
    return ApiError(mapped, code, extra);
  }

  /// Names of the constraints on `transactions` that a direct write can trip.
  static const Map<String, ApiErrorCode> _constraintCodes = {
    'transactions_text_lengths': ApiErrorCode.textTooLong,
    'transactions_kind_amount_positive': ApiErrorCode.amountInvalid,
    'transactions_amount_positive': ApiErrorCode.amountInvalid,
    'transactions_date_sane': ApiErrorCode.dateOutOfRange,
    'transactions_currency_format': ApiErrorCode.validationFailed,
    'transactions_account_owner_fk': ApiErrorCode.accountNotFound,
    'transactions_income_source_owner_fk': ApiErrorCode.invalidReference,
  };

  @override
  String toString() => 'ApiError(${code.wire})';
}
