package com.example.flutter_application_1.capture

import com.example.flutter_application_1.capture.SyntheticSources.notification
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Debug builds only: the emulator source in [BuildSources] runs through the real pipeline and ledger in automatic
 * mode, with every source mapped to the one book (the app's transactions are not linked to accounts yet).
 */
class DebugSourcesTest : LedgerTestBase() {
    private val shell = "com.android.shell"
    private var mode = CaptureMode.AUTOMATIC
    private val registry = SourceRegistry.of(BuildSources.profiles)

    private fun run(text: String, key: String = "k1"): ProcessResult =
        CapturePipeline(
            { CaptureSettings(true, SourceCategory.entries.toSet(), mode, setOf(shell)) },
            registry,
            repo,
            { TxNotificationListener.BOOK_POCKET },
            "com.own.app",
        ).process(notification(pkg = shell, title = "Dompet", text = text, key = key))

    @Test fun moneyInIsRecordedAutomaticallyAndRaisesTheBalance() {
        val r = (run("Uang masuk Rp 15.000 dari Budi Santoso") as ProcessResult.Committed).result as CommitResult.Recorded
        val tx = repo.transaction(r.txId)!!
        assertEquals(Direction.CREDIT, tx.direction)
        assertEquals(1_500_000L, tx.amountMinor) // Rp 15.000 in minor units (cents)
        assertEquals("Budi Santoso", tx.merchant)
        assertEquals(1_500_000L, repo.pocketBalanceMinor(TxNotificationListener.BOOK_POCKET))
    }

    @Test fun aPaymentIsRecordedAsADebit() {
        val r = (run("Pembayaran Rp 25.000 ke Kopi Kenangan berhasil") as ProcessResult.Committed).result as CommitResult.Recorded
        assertEquals(Direction.DEBIT, repo.transaction(r.txId)!!.direction)
        assertEquals(-2_500_000L, repo.pocketBalanceMinor(TxNotificationListener.BOOK_POCKET))
    }

    @Test fun anUnrecognisedMoneyTextIsReviewedNotRecorded() {
        val r = (run("Promo cashback Rp 5.000 untukmu") as ProcessResult.Committed).result
        assertTrue(r is CommitResult.Queued)
        assertTrue(repo.transactions().isEmpty())
    }

    @Test fun manualReviewModeStillAsksFirst() {
        mode = CaptureMode.MANUAL_REVIEW
        val r = (run("Uang masuk Rp 15.000 dari Budi Santoso") as ProcessResult.Committed).result
        assertTrue(r is CommitResult.Queued)
        assertTrue(repo.transactions().isEmpty())
    }

    @Test fun theSameNotificationIsNeverRecordedTwice() {
        run("Uang masuk Rp 15.000 dari Budi Santoso", key = "same")
        run("Uang masuk Rp 15.000 dari Budi Santoso", key = "same")
        assertEquals(1, repo.transactions().size)
    }

    @Test fun anUndoneRecordLeavesTheBalanceAndStaysDeleted() {
        val r = (run("Uang masuk Rp 15.000 dari Budi Santoso") as ProcessResult.Committed).result as CommitResult.Recorded
        val tx = repo.transaction(r.txId)!!
        assertTrue(repo.delete(tx.id, tx.revision) is EditResult.Done)
        assertEquals(0L, repo.pocketBalanceMinor(TxNotificationListener.BOOK_POCKET))
        assertTrue(repo.transactions().isEmpty())
        assertNull(repo.transactions().firstOrNull())
    }
}
