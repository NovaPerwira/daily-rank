package com.example.flutter_application_1.capture

/**
 * Explicit confidence rules. A completed ordinary payment is recorded only when nothing below
 * applies. There is no numeric score.
 *
 * Always needs the user (every mode):
 *  - currency other than IDR
 *  - refund or reversal (it relates to an earlier transaction we cannot link)
 *  - possible duplicate of an earlier notification
 *  - the source has no pocket/account mapped to it
 * Mode rules for what is left:
 *  - manualReview: always the user
 *  - hybrid: recorded only if the merchant or a reference identifies it; otherwise the user
 *  - automatic: recorded
 */
object CaptureDecider {
    fun decide(tx: ParsedTx, mode: CaptureMode, pocketMapped: Boolean, possibleDuplicate: Boolean): Decision {
        val candidate = Candidate(tx.direction, tx.amountMinor, tx.currency, tx.merchant, tx.kind)

        val mustReview = buildList {
            if (tx.currency != "IDR") add(ReviewReason.UNSUPPORTED_CURRENCY)
            if (tx.kind != TxKind.PAYMENT) add(ReviewReason.REFUND_OR_REVERSAL)
            if (possibleDuplicate) add(ReviewReason.POSSIBLE_DUPLICATE)
            if (!pocketMapped) add(ReviewReason.NO_POCKET_MAPPING)
        }
        if (mustReview.isNotEmpty()) return Decision.Review(mustReview, candidate)

        return when (mode) {
            CaptureMode.MANUAL_REVIEW -> Decision.Review(listOf(ReviewReason.MODE_MANUAL_REVIEW), candidate)
            CaptureMode.HYBRID ->
                if (tx.merchant == null && tx.reference == null) {
                    Decision.Review(listOf(ReviewReason.NOT_IDENTIFIABLE), candidate)
                } else {
                    Decision.Record(candidate)
                }
            CaptureMode.AUTOMATIC -> Decision.Record(candidate)
        }
    }
}
