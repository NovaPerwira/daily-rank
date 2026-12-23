package com.example.flutter_application_1.capture

import com.example.flutter_application_1.capture.SyntheticSources.notification
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** End to end: synthetic notification -> parsing -> real SQLite ledger. Fixtures are synthetic; see [SyntheticSources]. */
class CapturePipelineTest : LedgerTestBase() {
    private var settings: CaptureSettings? = CaptureSettings(true, SourceCategory.entries.toSet(), CaptureMode.HYBRID, SyntheticSources.ALL)
    private var pocket: String? = TestData.POCKET
    private var registry: SourceRegistry = SyntheticSources.registry

    private fun run(n: RawNotification): ProcessResult =
        CapturePipeline({ settings }, registry, repo, { pocket }, "com.own.app").process(n)

    private fun committed(r: ProcessResult) = (r as ProcessResult.Committed).result
    private fun ignored(r: ProcessResult) = (r as ProcessResult.Ignored).reason
    private fun nothingStored() {
        assertEquals(0L, db.count("capture_events"))
        assertEquals(0L, db.count("transactions"))
        assertEquals(0L, db.count("review_items"))
    }

    @Test fun aCompletedDebitIsRecordedAsIntegerMinorUnits() {
        val r = committed(run(notification())) as CommitResult.Recorded
        val tx = repo.transaction(r.txId)!!
        assertEquals(125_000_050L, tx.amountMinor)
        assertEquals(Direction.DEBIT, tx.direction)
        assertEquals("Toko Contoh", tx.merchant)
        assertEquals(TestData.POCKET, tx.pocketId)
        assertEquals(-125_000_050L, repo.pocketBalanceMinor(TestData.POCKET))
    }

    @Test fun aCompletedCreditIsRecordedAsIncome() {
        val r = committed(run(notification(text = SyntheticSources.BANK_CREDIT))) as CommitResult.Recorded
        assertEquals(Direction.CREDIT, repo.transaction(r.txId)!!.direction)
        assertEquals(50_000_000L, repo.pocketBalanceMinor(TestData.POCKET))
    }

    @Test fun englishNumberFormatSourcesAreRecordedWithTheSameMeaning() {
        val r = committed(run(notification(SyntheticSources.WALLET, SyntheticSources.WALLET_PAID))) as CommitResult.Recorded
        assertEquals(125_000_050L, repo.transaction(r.txId)!!.amountMinor)
    }

    @Test fun withoutAPocketMappingNothingIsRecordedAndTheCandidateWaitsInReview() {
        pocket = null
        val r = committed(run(notification())) as CommitResult.Queued
        assertEquals(listOf(ReviewReason.NO_POCKET_MAPPING), r.reasons)
        assertTrue(repo.transactions().isEmpty())
        assertEquals(125_000_050L, repo.pendingReviews().single().amountMinor)
    }

    @Test fun refundAndReversalNotificationsAreReviewedInEveryMode() {
        for (mode in CaptureMode.entries) {
            settings = CaptureSettings(true, SourceCategory.entries.toSet(), mode, SyntheticSources.ALL)
            val a = committed(run(notification(key = "r-$mode", text = "Pengembalian dana Rp75.000 dari Toko Contoh. Ref RFD-$mode")))
            val b = committed(run(notification(key = "v-$mode", text = "Pembatalan transaksi Rp75.000 dikembalikan. Ref REV-$mode")))
            assertTrue(a is CommitResult.Queued && b is CommitResult.Queued)
            assertTrue(ReviewReason.REFUND_OR_REVERSAL in (a as CommitResult.Queued).reasons)
        }
        assertTrue(repo.transactions().isEmpty())
    }

    @Test fun pendingFailedAndCancelledLeaveNoTraceAtAll() {
        assertEquals(IgnoreReason.PENDING, ignored(run(notification(text = "Transaksi Rp10.000 sedang diproses. Ref P-0001"))))
        assertEquals(IgnoreReason.FAILED, ignored(run(notification(text = "Transaksi Rp10.000 gagal. Ref F-0001"))))
        assertEquals(IgnoreReason.CANCELLED, ignored(run(notification(text = "Transaksi Rp10.000 dibatalkan. Ref C-0001"))))
        nothingStored()
    }

    @Test fun appsTheUserDidNotPickAreIgnored() {
        settings = CaptureSettings(true, SourceCategory.entries.toSet(), CaptureMode.AUTOMATIC, setOf(SyntheticSources.WALLET))
        assertEquals(IgnoreReason.APP_NOT_SELECTED, ignored(run(notification())))
        settings = CaptureSettings(true, SourceCategory.entries.toSet(), CaptureMode.AUTOMATIC, emptySet())
        assertEquals(IgnoreReason.APP_NOT_SELECTED, ignored(run(notification(SyntheticSources.WALLET, SyntheticSources.WALLET_PAID))))
        nothingStored()
    }

    @Test fun unsupportedPackagesAreIgnored() {
        assertEquals(IgnoreReason.UNSUPPORTED_PACKAGE, ignored(run(notification(pkg = SyntheticSources.UNLISTED))))
        assertEquals(IgnoreReason.UNSUPPORTED_PACKAGE, ignored(run(notification(pkg = "some.random.app"))))
        registry = SourceRegistry.of(emptyList())
        assertEquals(IgnoreReason.UNSUPPORTED_PACKAGE, ignored(run(notification())))
        nothingStored()
    }

    @Test fun disabledCategoriesAndFeatureAreIgnored() {
        settings = CaptureSettings(true, setOf(SourceCategory.WALLET), CaptureMode.HYBRID, SyntheticSources.ALL)
        assertEquals(IgnoreReason.CATEGORY_DISABLED, ignored(run(notification())))
        assertTrue(committed(run(notification(SyntheticSources.WALLET, SyntheticSources.WALLET_PAID))) is CommitResult.Recorded)
        settings = CaptureSettings(false, SourceCategory.entries.toSet(), CaptureMode.HYBRID, SyntheticSources.ALL)
        assertEquals(IgnoreReason.FEATURE_DISABLED, ignored(run(notification(key = "x"))))
        settings = null
        assertEquals(IgnoreReason.SETTINGS_INVALID, ignored(run(notification(key = "y"))))
        assertEquals(1, repo.transactions().size)
    }

    @Test fun ongoingSummaryAndOwnNotificationsAreIgnored() {
        assertEquals(IgnoreReason.ONGOING_OR_SUMMARY, ignored(run(notification(ongoing = true))))
        assertEquals(IgnoreReason.ONGOING_OR_SUMMARY, ignored(run(notification(summary = true))))
        assertEquals(IgnoreReason.OWN_PACKAGE, ignored(run(notification(pkg = "com.own.app"))))
        nothingStored()
    }

    @Test fun manualReviewModeNeverRecords() {
        settings = CaptureSettings(true, SourceCategory.entries.toSet(), CaptureMode.MANUAL_REVIEW, SyntheticSources.ALL)
        assertEquals(listOf(ReviewReason.MODE_MANUAL_REVIEW), (committed(run(notification())) as CommitResult.Queued).reasons)
        assertTrue(repo.transactions().isEmpty())
    }

    @Test fun anUnidentifiableTransactionIsReviewedInHybridButRecordedInAutomatic() {
        val text = "Debit otomatis Rp25.000."
        assertEquals(listOf(ReviewReason.NOT_IDENTIFIABLE), (committed(run(notification(key = "a", text = text))) as CommitResult.Queued).reasons)
        settings = CaptureSettings(true, SourceCategory.entries.toSet(), CaptureMode.AUTOMATIC, SyntheticSources.ALL)
        assertTrue(committed(run(notification(key = "b", text = text, time = 2_000_000_000L))) is CommitResult.Recorded)
    }

    @Test fun repostedNotificationsAreDuplicates() {
        val id = (committed(run(notification(key = "k1"))) as CommitResult.Recorded).txId
        assertEquals(CommitResult.Duplicate(id), committed(run(notification(key = "k1"))))
        assertEquals(1, repo.transactions().size)
    }

    @Test fun aPendingNotificationThatBecomesCompletedUnderTheSameKeyIsRecordedOnce() {
        assertEquals(IgnoreReason.PENDING, ignored(run(notification(key = "k2", text = "Transaksi Rp10.000 sedang diproses. Ref P-0001"))))
        val done = "Transfer keluar Rp10.000 ke Toko Contoh. Ref P-0001. Saldo Rp1.000"
        val id = (committed(run(notification(key = "k2", text = done))) as CommitResult.Recorded).txId
        assertEquals(CommitResult.Duplicate(id), committed(run(notification(key = "k2", text = done))))
        assertEquals(1, repo.transactions().size)
    }

    @Test fun aNotificationUpdatedAfterRecordingNeverChangesOrDuplicatesTheTransaction() {
        val id = (committed(run(notification(key = "k3"))) as CommitResult.Recorded).txId
        val r = committed(run(notification(key = "k3", text = "Transfer keluar Rp1.000 ke Toko Contoh. Ref ABC-123456. Saldo Rp1.000")))
        assertEquals(listOf(ReviewReason.UPDATED_NOTIFICATION), (r as CommitResult.Queued).reasons)
        assertEquals(1, repo.transactions().size)
        assertEquals(125_000_050L, repo.transaction(id)!!.amountMinor)
    }

    @Test fun sameReferenceLaterFromAnotherNotificationIsADuplicate() {
        val id = (committed(run(notification(key = "k1"))) as CommitResult.Recorded).txId
        assertEquals(CommitResult.Duplicate(id), committed(run(notification(key = "k9", time = 1_000_000L + 6 * 3_600_000L))))
    }

    @Test fun repeatedPurchaseWithoutAReferenceIsFlaggedInsideTheWindowAndNewAfterIt() {
        val text = "Debit kartu Rp50.000 di Toko Contoh."
        assertTrue(committed(run(notification(key = "a", text = text, time = 1_000_000L))) is CommitResult.Recorded)
        val flagged = committed(run(notification(key = "b", text = text, time = 1_060_000L)))
        assertEquals(listOf(ReviewReason.POSSIBLE_DUPLICATE), (flagged as CommitResult.Queued).reasons)
        val later = committed(run(notification(key = "c", text = text, time = 1_000_000L + CaptureRepository.SIMILAR_WINDOW_MILLIS * 3)))
        assertTrue(later is CommitResult.Recorded)
        assertEquals(2, repo.transactions().size)
        assertEquals(1, repo.pendingReviews().size)
    }

    @Test fun unrecognisedFinancialLookingTextIsReviewedWithoutAnyAmount() {
        val r = committed(run(notification(text = "Pembayaran tagihan Rp 1.000.000 telah dilakukan"))) as CommitResult.Queued
        assertEquals(listOf(ReviewReason.UNRECOGNIZED_FORMAT), r.reasons)
        val item = repo.pendingReviews().single()
        assertNull(item.amountMinor)
        assertEquals(CommitResult.Duplicate(null), committed(run(notification(text = "Pembayaran tagihan Rp 1.000.000 telah dilakukan"))))
    }

    @Test fun unrelatedTextIsIgnoredAndStoresNothing() {
        for (text in listOf("Kode OTP Anda 123456", "Promo akhir tahun!", "Anda memiliki 3 pesan baru", "Saldo kartu: 2.000.000")) {
            assertEquals(text, IgnoreReason.NOT_A_TRANSACTION, ignored(run(notification(text = text))))
        }
        nothingStored()
    }

    @Test fun unreadableAmountsInAKnownFormatAreReviewed() {
        val r = committed(run(notification(text = "Transfer keluar Rp1,250,000.50 ke Toko Contoh. Ref ABC-123456. Saldo Rp1.000"))) as CommitResult.Queued
        assertEquals(listOf(ReviewReason.INVALID_AMOUNT), r.reasons)
        assertNull(repo.pendingReviews().single().amountMinor)
    }

    @Test fun foreignCurrencyIsReviewedNotConverted() {
        val r = committed(run(notification(SyntheticSources.WALLET, "You paid USD 12.50 to Warung Contoh (ref W-100201)"))) as CommitResult.Queued
        assertEquals(listOf(ReviewReason.UNSUPPORTED_CURRENCY), r.reasons)
    }

    @Test fun malformedAndOversizedPayloadsStoreNothing() {
        assertEquals(IgnoreReason.EMPTY, ignored(run(RawNotification(SyntheticSources.BANK, "k", 0, null, null, null))))
        val big = "Transfer keluar Rp1.000 ke Toko Contoh. Ref ABC-123456. Saldo Rp1.000 " + "x".repeat(5000)
        assertEquals(IgnoreReason.OVERSIZED, ignored(run(notification(text = big))))
        nothingStored()
    }

    @Test fun theLedgerFileNeverContainsNotificationTextOrBankReferences() {
        pocket = null
        run(notification(key = "a"))
        run(notification(key = "b", text = SyntheticSources.BANK_CREDIT))
        run(notification(key = "c", text = "Pembayaran tagihan Rp 1.000.000 telah dilakukan"))
        pocket = TestData.POCKET
        run(notification(key = "d", text = "Debit kartu Rp50.000 di Toko Contoh."))
        val stored = db.dumpAllValues().joinToString("\n")
        for (secret in listOf("ABC-123456", "XYZ-987654", "Saldo", "Transfer keluar", "Dana masuk", "Pembayaran tagihan", "9.999.999", "Info")) {
            assertFalse("found '$secret' in the ledger", stored.contains(secret))
        }
        assertTrue(stored.isNotEmpty())
    }

    @Test fun productionRegistryClaimsNoSupportedApp() {
        for (pkg in listOf(SyntheticSources.BANK, SyntheticSources.WALLET, SyntheticSources.COMMERCE, "com.google.android.gm", "")) {
            assertNull(pkg, VerifiedSources.registry.lookup(pkg))
        }
    }
}
