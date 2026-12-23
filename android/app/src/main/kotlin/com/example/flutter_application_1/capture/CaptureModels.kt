package com.example.flutter_application_1.capture

// Pure Kotlin (no android.* imports) so everything in this file set runs in JVM unit tests.

/** Source category. A category is NOT a package ID: package IDs live in [SourceProfile]. */
enum class SourceCategory(val wire: String) {
    BANK("bank"),
    WALLET("wallet"),
    COMMERCE("commerce");

    companion object {
        fun fromWire(value: Any?): SourceCategory? = entries.firstOrNull { it.wire == value }
    }
}

enum class CaptureMode(val wire: String) {
    AUTOMATIC("automatic"),
    HYBRID("hybrid"),
    MANUAL_REVIEW("manualReview");

    companion object {
        fun fromWire(value: Any?): CaptureMode? = entries.firstOrNull { it.wire == value }
    }
}

enum class Direction { DEBIT, CREDIT }

enum class TxStatus { COMPLETED, PENDING, FAILED, CANCELLED }

/** [PAYMENT] is an ordinary movement. Refunds and reversals relate to an earlier transaction. */
enum class TxKind { PAYMENT, REFUND, REVERSAL }

/** Declares how numbers are written in a source's notifications. Never guessed from the text. */
enum class NumberFormat { ID, EN }

/**
 * The few fields read from a notification. Text fields are already length-capped by the caller.
 * toString is redacted on purpose so the content cannot reach a log by accident.
 */
class RawNotification(
    val packageName: String,
    val key: String,
    val postTimeMillis: Long,
    val title: String?,
    val text: String?,
    val bigText: String?,
    val isOngoing: Boolean = false,
    val isGroupSummary: Boolean = false,
) {
    override fun toString(): String = "RawNotification(redacted)"
}

/** What was recognised in a notification: normalized fields only, never the text itself. */
class ParsedTx(
    val templateId: String,
    val direction: Direction,
    val status: TxStatus,
    val kind: TxKind,
    /** Amount in 1/100 of the currency unit, so no floating point is involved. */
    val amountMinor: Long,
    val currency: String,
    val merchant: String?,
    /** Used only to build the duplicate fingerprint; never stored or shown. */
    val reference: String?,
) {
    override fun toString(): String = "ParsedTx(redacted)"
}

/** Normalized values kept for the review queue. No notification text, no reference number. */
data class Candidate(
    val direction: Direction,
    val amountMinor: Long,
    val currency: String,
    val merchant: String?,
    val kind: TxKind,
)

enum class IgnoreReason {
    SETTINGS_INVALID,
    FEATURE_DISABLED,
    OWN_PACKAGE,
    ONGOING_OR_SUMMARY,
    UNSUPPORTED_PACKAGE,
    CATEGORY_DISABLED,
    APP_NOT_SELECTED,
    EMPTY,
    OVERSIZED,
    NOT_A_TRANSACTION,
    PENDING,
    FAILED,
    CANCELLED,
    DUPLICATE,
}

enum class ReviewReason {
    UNRECOGNIZED_FORMAT,
    AMBIGUOUS_TEMPLATE,
    AMBIGUOUS_AMOUNT,
    INVALID_AMOUNT,
    MISSING_CURRENCY,
    UNSUPPORTED_CURRENCY,
    REFUND_OR_REVERSAL,
    POSSIBLE_DUPLICATE,
    NO_POCKET_MAPPING,
    MODE_MANUAL_REVIEW,
    NOT_IDENTIFIABLE,
    UPDATED_NOTIFICATION,
    IDENTITY_CONFLICT,
}

sealed interface Decision {
    /** Not a transaction to act on, or not allowed to be processed. Nothing is stored. */
    data class Ignore(val reason: IgnoreReason) : Decision

    /** Needs the user. [candidate] is null when nothing could be read reliably. */
    data class Review(val reasons: List<ReviewReason>, val candidate: Candidate?) : Decision

    /** Every required field is valid and the confidence rules passed for the current mode. */
    data class Record(val candidate: Candidate) : Decision
}

