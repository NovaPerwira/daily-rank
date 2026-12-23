package com.example.flutter_application_1.capture

sealed interface ProcessResult {
    /** Not stored: unsupported, disabled, not a transaction, not completed, or unreadable beyond review. */
    data class Ignored(val reason: IgnoreReason) : ProcessResult

    data class Committed(val result: CommitResult) : ProcessResult
}

/**
 * Turns one notification into a stored outcome. Pre-filters and parsing happen here; everything that
 * touches stored state (identity, duplicates, recording, review) happens in [CaptureRepository] inside
 * one database transaction. No Android types, no logging, no raw text leaves this class.
 */
class CapturePipeline(
    private val settings: () -> CaptureSettings?,
    private val registry: SourceRegistry,
    private val repository: CaptureRepository,
    /** The pocket the user mapped to this source, or null. Without one nothing is recorded automatically. */
    private val pocketFor: (SourceProfile) -> String?,
    private val ownPackage: String,
    private val interpreter: NotificationInterpreter = NotificationInterpreter(),
) {
    /** Processes one notification and records latency and outcome counters (numbers only). */
    fun process(n: RawNotification): ProcessResult {
        val started = System.nanoTime()
        val result = processInner(n)
        val quiet = result is ProcessResult.Ignored && (result.reason == IgnoreReason.SETTINGS_INVALID || result.reason == IgnoreReason.FEATURE_DISABLED)
        if (!quiet) {
            try {
                if (result is ProcessResult.Ignored) repository.recordIgnored(result.reason)
                repository.recordProcessing(System.nanoTime() - started)
            } catch (_: RuntimeException) {
                // Metrics are best effort.
            }
        }
        return result
    }

    private fun processInner(n: RawNotification): ProcessResult {
        val s = settings() ?: return ProcessResult.Ignored(IgnoreReason.SETTINGS_INVALID)
        if (!s.enabled) return ProcessResult.Ignored(IgnoreReason.FEATURE_DISABLED)
        if (n.packageName == ownPackage) return ProcessResult.Ignored(IgnoreReason.OWN_PACKAGE)
        if (n.isOngoing || n.isGroupSummary) return ProcessResult.Ignored(IgnoreReason.ONGOING_OR_SUMMARY)
        val profile = registry.lookup(n.packageName) ?: return ProcessResult.Ignored(IgnoreReason.UNSUPPORTED_PACKAGE)
        if (profile.category !in s.sources) return ProcessResult.Ignored(IgnoreReason.CATEGORY_DISABLED)
        if (n.packageName !in s.apps) return ProcessResult.Ignored(IgnoreReason.APP_NOT_SELECTED)

        val eventId = CaptureRepository.eventId(n.packageName, n.key)
        val pocket = pocketFor(profile)

        fun commit(parsed: ParsedTx?, reasons: List<ReviewReason>, contentHash: String, refHash: String? = null) =
            ProcessResult.Committed(
                repository.commit(
                    CaptureInput(eventId, n.packageName, profile.category, n.postTimeMillis, contentHash, parsed, refHash, reasons, s.mode, pocket),
                ),
            )

        return when (val result = interpreter.interpret(n, profile)) {
            is Interpretation.Rejected -> ProcessResult.Ignored(result.reason)
            is Interpretation.Ambiguous ->
                commit(null, listOf(result.reason), unreadableHash(n, listOf(result.reason)))
            Interpretation.NoMatch ->
                // The cue only says "this looks financial"; no number is read from the text.
                if (MONEY_CUE.containsMatchIn(interpreter.combinedText(n))) {
                    commit(null, listOf(ReviewReason.UNRECOGNIZED_FORMAT), unreadableHash(n, listOf(ReviewReason.UNRECOGNIZED_FORMAT)))
                } else {
                    ProcessResult.Ignored(IgnoreReason.NOT_A_TRANSACTION)
                }
            is Interpretation.Matched -> {
                val tx = result.tx
                when (tx.status) {
                    TxStatus.PENDING -> ProcessResult.Ignored(IgnoreReason.PENDING)
                    TxStatus.FAILED -> ProcessResult.Ignored(IgnoreReason.FAILED)
                    TxStatus.CANCELLED -> ProcessResult.Ignored(IgnoreReason.CANCELLED)
                    TxStatus.COMPLETED ->
                        commit(tx, emptyList(), recognisedHash(n.packageName, tx), tx.reference?.let { CaptureRepository.refHash(n.packageName, it) })
                }
            }
        }
    }

    /** Hash of normalized recognised fields, so an identical re-post is detected without keeping any text. */
    private fun recognisedHash(pkg: String, tx: ParsedTx): String =
        Hashing.sha256Hex("v|$pkg|${tx.templateId}|${tx.direction}|${tx.kind}|${tx.amountMinor}|${tx.currency}|${tx.merchant.orEmpty()}")

    /** One-way hash of the unreadable text: detects "same notification again" without storing it. */
    private fun unreadableHash(n: RawNotification, reasons: List<ReviewReason>): String =
        Hashing.sha256Hex("u|${n.packageName}|${reasons.joinToString(",")}|${interpreter.combinedText(n)}")

    private companion object {
        val MONEY_CUE = Regex("""(?i)\b(?:rp|idr)\.?\s?\d""")
    }
}
