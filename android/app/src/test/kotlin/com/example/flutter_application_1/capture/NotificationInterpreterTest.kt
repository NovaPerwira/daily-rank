package com.example.flutter_application_1.capture

import com.example.flutter_application_1.capture.SyntheticSources.notification
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** All fixtures here are synthetic; see [SyntheticSources]. */
class NotificationInterpreterTest {
    private val interpreter = NotificationInterpreter()

    private fun matched(n: RawNotification, profile: SourceProfile = SyntheticSources.bank): ParsedTx {
        val r = interpreter.interpret(n, profile)
        if (r !is Interpretation.Matched) fail("expected Matched but was $r")
        return (r as Interpretation.Matched).tx
    }

    private fun ambiguous(n: RawNotification, profile: SourceProfile = SyntheticSources.bank): ReviewReason {
        val r = interpreter.interpret(n, profile)
        if (r !is Interpretation.Ambiguous) fail("expected Ambiguous but was $r")
        return (r as Interpretation.Ambiguous).reason
    }

    @Test fun successfulDebit() {
        val tx = matched(notification())
        assertEquals(Direction.DEBIT, tx.direction)
        assertEquals(TxStatus.COMPLETED, tx.status)
        assertEquals(TxKind.PAYMENT, tx.kind)
        assertEquals(125_000_050L, tx.amountMinor)
        assertEquals("IDR", tx.currency)
        assertEquals("Toko Contoh", tx.merchant)
        assertEquals("ABC-123456", tx.reference)
    }

    @Test fun successfulCredit() {
        val tx = matched(notification(text = SyntheticSources.BANK_CREDIT))
        assertEquals(Direction.CREDIT, tx.direction)
        assertEquals(50_000_000L, tx.amountMinor)
        assertEquals("Budi Contoh", tx.merchant)
    }

    @Test fun balanceIsNeverTheTransactionAmount() {
        val tx = matched(notification())
        assertEquals(125_000_050L, tx.amountMinor) // not the 9.999.999,00 balance
        val credit = matched(notification(text = SyntheticSources.BANK_CREDIT))
        assertEquals(50_000_000L, credit.amountMinor) // not the 3.500.000 balance
    }

    @Test fun referenceNumberIsNotTheAmount() {
        val tx = matched(notification())
        assertEquals("ABC-123456", tx.reference)
        assertTrue(tx.amountMinor != 123456L * 100)
    }

    @Test fun refundAndReversalAreKeptApartFromPayments() {
        val refund = matched(notification(text = "Pengembalian dana Rp75.000 dari Toko Contoh. Ref RFD-1001"))
        assertEquals(TxKind.REFUND, refund.kind)
        assertEquals(Direction.CREDIT, refund.direction)
        val reversal = matched(notification(text = "Pembatalan transaksi Rp75.000 dikembalikan. Ref REV-2002"))
        assertEquals(TxKind.REVERSAL, reversal.kind)
        assertNull(reversal.merchant)
    }

    @Test fun pendingFailedAndCancelledStatusesAreReadFromTheFormat() {
        assertEquals(TxStatus.PENDING, matched(notification(text = "Transaksi Rp10.000 sedang diproses. Ref P-0001")).status)
        assertEquals(TxStatus.FAILED, matched(notification(text = "Transaksi Rp10.000 gagal. Ref F-0001")).status)
        assertEquals(TxStatus.CANCELLED, matched(notification(text = "Transaksi Rp10.000 dibatalkan. Ref C-0001")).status)
    }

    @Test fun missingAmountMatchesNothingInsteadOfGuessing() {
        val r = interpreter.interpret(notification(text = "Transfer keluar ke Toko Contoh. Ref ABC-123456. Saldo Rp9.999.999,00"), SyntheticSources.bank)
        assertEquals(Interpretation.NoMatch, r)
    }

    @Test fun unreadableAmountInAKnownFormatIsAmbiguous() {
        assertEquals(ReviewReason.INVALID_AMOUNT, ambiguous(notification(text = "Transfer keluar Rp1,250,000.50 ke Toko Contoh. Ref ABC-123456. Saldo Rp1.000")))
        assertEquals(ReviewReason.INVALID_AMOUNT, ambiguous(notification(text = "Transfer keluar Rp0 ke Toko Contoh. Ref ABC-123456. Saldo Rp1.000")))
        assertEquals(ReviewReason.INVALID_AMOUNT, ambiguous(notification(text = "Transfer keluar Rp1.2.3 ke Toko Contoh. Ref ABC-123456. Saldo Rp1.000")))
    }

    @Test fun localeIsDeclaredByTheSourceNotGuessed() {
        val en = matched(notification(WALLET(), SyntheticSources.WALLET_PAID), SyntheticSources.wallet)
        assertEquals(125_000_050L, en.amountMinor)
        assertEquals("IDR", en.currency)
        // An Indonesian-formatted amount in an English-format template is rejected, not reinterpreted.
        assertEquals(
            ReviewReason.INVALID_AMOUNT,
            ambiguous(notification(WALLET(), "You paid IDR 1.250.000,50 to Warung Contoh (ref W-100200)"), SyntheticSources.wallet),
        )
    }

    private fun WALLET() = SyntheticSources.WALLET

    @Test fun currencyComesFromTheTextWhenTheFormatCarriesIt() {
        val tx = matched(notification(WALLET(), "You paid USD 12.50 to Warung Contoh (ref W-100201)"), SyntheticSources.wallet)
        assertEquals("USD", tx.currency)
        assertEquals(1250L, tx.amountMinor)
    }

    @Test fun missingMerchantAndReferenceStayNull() {
        val tx = matched(notification(text = "Debit otomatis Rp25.000."))
        assertNull(tx.merchant)
        assertNull(tx.reference)
    }

    @Test fun invalidReferenceIsDroppedNotTrusted() {
        val tx = matched(notification(text = "Dana masuk Rp1.000 dari Budi Contoh. Ref A-1. Saldo Rp2.000"))
        assertNull(tx.reference)
    }

    @Test fun differentAmountsInOneTextAreAmbiguous() {
        val n = notification(SyntheticSources.COMMERCE, "Voucher Rp5.000 dan Voucher Rp7.000")
        assertEquals(ReviewReason.AMBIGUOUS_AMOUNT, ambiguous(n, SyntheticSources.commerce))
    }

    @Test fun twoFormatsMatchingOneTextIsAmbiguous() {
        val n = notification(SyntheticSources.COMMERCE, "Pembayaran berhasil Rp5.000 untuk Toko Contoh. No ORD-1001")
        assertEquals(ReviewReason.AMBIGUOUS_TEMPLATE, ambiguous(n, SyntheticSources.commerce))
    }

    @Test fun bigTextWinsOverShortText() {
        val tx = matched(notification(text = "Ringkasan", bigText = SyntheticSources.BANK_DEBIT))
        assertEquals(125_000_050L, tx.amountMinor)
    }

    @Test fun titleIsPartOfTheReadText() {
        val tx = matched(notification(title = "Transfer keluar Rp1.000 ke Toko Contoh.", text = "Ref ABC-123456. Saldo Rp2.000"))
        assertEquals(1_000_00L, tx.amountMinor)
    }

    @Test fun nonBreakingSpacesAndControlCharactersAreNormalised() {
        val text = "Transfer keluar Rp1.250.000,50 ke  Toko Contoh.\u0007 Ref ABC-123456.\nSaldo Rp9.999.999,00"
        assertEquals("Toko Contoh", matched(notification(text = text)).merchant)
    }

    @Test fun merchantIsBounded() {
        val long = "A".repeat(200)
        val tx = matched(notification(text = "Debit kartu Rp1.000 di $long."))
        assertEquals(60, tx.merchant!!.length)
    }

    @Test fun oversizedPayloadIsRejectedNotTruncatedAndParsed() {
        val big = SyntheticSources.BANK_DEBIT + " " + "x".repeat(NotificationInterpreter.MAX_TEXT_CHARS)
        val r = interpreter.interpret(notification(text = big), SyntheticSources.bank)
        assertEquals(IgnoreReason.OVERSIZED, (r as Interpretation.Rejected).reason)
    }

    @Test fun emptyAndMissingFieldsAreHandled() {
        for (n in listOf(
            RawNotification(SyntheticSources.BANK, "k", 0, null, null, null),
            RawNotification(SyntheticSources.BANK, "k", 0, "", "  ", ""),
            RawNotification(SyntheticSources.BANK, "k", 0, " ", "\u0007", null),
        )) {
            assertEquals(IgnoreReason.EMPTY, (interpreter.interpret(n, SyntheticSources.bank) as Interpretation.Rejected).reason)
        }
        // Only a title, no body: still read.
        assertEquals(Interpretation.NoMatch, interpreter.interpret(RawNotification(SyntheticSources.BANK, "k", 0, "Halo", null, null), SyntheticSources.bank))
    }

    @Test fun unrelatedTextMatchesNothing() {
        assertEquals(Interpretation.NoMatch, interpreter.interpret(notification(text = "Kode OTP Anda 123456. Jangan bagikan."), SyntheticSources.bank))
    }

    @Test fun redactedToStringKeepsContentOutOfLogs() {
        val n = notification()
        assertEquals("RawNotification(redacted)", n.toString())
        assertEquals("ParsedTx(redacted)", matched(n).toString())
    }
}
