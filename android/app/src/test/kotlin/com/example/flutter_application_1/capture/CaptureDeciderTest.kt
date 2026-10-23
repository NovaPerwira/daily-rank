package com.example.flutter_application_1.capture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CaptureDeciderTest {
    private fun tx(
        kind: TxKind = TxKind.PAYMENT,
        currency: String = "IDR",
        merchant: String? = "Toko Contoh",
        reference: String? = "REF-0001",
        direction: Direction = Direction.DEBIT,
    ) = ParsedTx("t", direction, TxStatus.COMPLETED, kind, 10_000_00, currency, merchant, reference)

    private fun decide(t: ParsedTx, mode: CaptureMode, mapped: Boolean = true, dup: Boolean = false) = CaptureDecider.decide(t, mode, mapped, dup)

    private fun reasons(d: Decision) = (d as Decision.Review).reasons

    @Test fun identifiedPaymentIsRecordedInHybridAndAutomatic() {
        assertTrue(decide(tx(), CaptureMode.HYBRID) is Decision.Record)
        assertTrue(decide(tx(), CaptureMode.AUTOMATIC) is Decision.Record)
    }

    @Test fun manualReviewNeverRecords() {
        assertEquals(listOf(ReviewReason.MODE_MANUAL_REVIEW), reasons(decide(tx(), CaptureMode.MANUAL_REVIEW)))
    }

    @Test fun hybridNeedsSomethingThatIdentifiesTheTransaction() {
        assertEquals(listOf(ReviewReason.NOT_IDENTIFIABLE), reasons(decide(tx(merchant = null, reference = null), CaptureMode.HYBRID)))
        assertTrue(decide(tx(merchant = null), CaptureMode.HYBRID) is Decision.Record) // reference identifies it
        assertTrue(decide(tx(reference = null), CaptureMode.HYBRID) is Decision.Record) // merchant identifies it
    }

    @Test fun automaticAcceptsAnUnidentifiedButValidPayment() {
        assertTrue(decide(tx(merchant = null, reference = null), CaptureMode.AUTOMATIC) is Decision.Record)
    }

    @Test fun hardReasonsAlwaysGoToReviewInEveryMode() {
        for (mode in CaptureMode.entries) {
            assertEquals(listOf(ReviewReason.UNSUPPORTED_CURRENCY), reasons(decide(tx(currency = "USD"), mode)))
            assertEquals(listOf(ReviewReason.REFUND_OR_REVERSAL), reasons(decide(tx(kind = TxKind.REFUND), mode)))
            assertEquals(listOf(ReviewReason.REFUND_OR_REVERSAL), reasons(decide(tx(kind = TxKind.REVERSAL), mode)))
            assertEquals(listOf(ReviewReason.POSSIBLE_DUPLICATE), reasons(decide(tx(), mode, dup = true)))
            assertEquals(listOf(ReviewReason.NO_POCKET_MAPPING), reasons(decide(tx(), mode, mapped = false)))
        }
    }

    @Test fun allHardReasonsAreReportedTogether() {
        val r = reasons(decide(tx(currency = "USD", kind = TxKind.REFUND), CaptureMode.AUTOMATIC, mapped = false, dup = true))
        assertEquals(
            listOf(ReviewReason.UNSUPPORTED_CURRENCY, ReviewReason.REFUND_OR_REVERSAL, ReviewReason.POSSIBLE_DUPLICATE, ReviewReason.NO_POCKET_MAPPING),
            r,
        )
    }

    @Test fun reviewCandidateCarriesNormalisedFieldsOnly() {
        val c = (decide(tx(), CaptureMode.MANUAL_REVIEW) as Decision.Review).candidate!!
        assertEquals(Candidate(Direction.DEBIT, 10_000_00, "IDR", "Toko Contoh", TxKind.PAYMENT), c)
    }
}
