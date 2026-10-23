package com.example.flutter_application_1.capture

import com.example.flutter_application_1.capture.TestData.input
import com.example.flutter_application_1.capture.TestData.parsed
import java.util.concurrent.Callable
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Real threads, each on its own SQLite connection to the same throw-away file. */
class CaptureConcurrencyTest : LedgerTestBase() {
    private fun <T> parallel(threads: Int, task: (Int) -> T): List<T> {
        val pool = Executors.newFixedThreadPool(threads)
        val ready = CountDownLatch(threads)
        val go = CountDownLatch(1)
        try {
            val futures = (0 until threads).map { i ->
                pool.submit(Callable {
                    ready.countDown()
                    go.await()
                    task(i)
                })
            }
            ready.await()
            go.countDown()
            return futures.map { it.get(60, TimeUnit.SECONDS) }
        } finally {
            pool.shutdownNow()
        }
    }

    @Test fun theSameNotificationProcessedByManyThreadsCreatesOneTransaction() {
        val results = parallel(12) { repo.commit(input(key = "same")) }
        assertEquals(1, results.count { it is CommitResult.Recorded })
        assertEquals(11, results.count { it is CommitResult.Duplicate })
        assertEquals(1, repo.transactions().size)
        assertEquals(1L, repo.eventCount())
        assertEquals(1L, db.count("tx_audit"))
    }

    @Test fun manyNotificationsForOneBankReferenceCreateOneTransaction() {
        val results = parallel(12) { i -> repo.commit(input(key = "key-$i")) }
        assertEquals(1, results.count { it is CommitResult.Recorded })
        assertEquals(11, results.count { it is CommitResult.Duplicate })
        assertEquals(1, repo.transactions().size)
        assertEquals(12L, repo.eventCount()) // twelve notifications, one financial transaction
    }

    @Test fun differentReferencesInParallelAreAllRecordedExactlyOnce() {
        val results = parallel(16) { i -> repo.commit(input(key = "k$i", parsed = parsed(reference = "REF-%04d".format(i), amount = (i + 1) * 1_000_00L))) }
        assertTrue(results.all { it is CommitResult.Recorded })
        assertEquals(16, repo.transactions().size)
        assertEquals(16L, db.count("tx_audit"))
    }

    @Test fun parallelNotificationsWithoutReferencesNeverLoseOne() {
        val p = parsed(reference = null)
        val results = parallel(10) { i -> repo.commit(input(key = "n$i", parsed = p, time = 1_700_000_000_000L + i)) }
        // Whatever the interleaving, each notification ended as a transaction or a review item.
        assertEquals(10, results.size)
        assertEquals(10L, repo.eventCount())
        assertEquals(10, repo.transactions().size + repo.pendingReviews().size)
        // And the first one in is recorded; the rest are flagged, never silently merged or dropped.
        assertEquals(1, repo.transactions().size)
    }

    @Test fun editsRacingOnTheSameRevisionApplyOnce() {
        val id = recorded(amount = 100_000_00)
        val results = parallel(8) { i -> repo.correct(id, 1, TxChanges(amountMinor = (i + 1) * 1_000_00L)) }
        assertEquals(1, results.count { it is EditResult.Done })
        assertEquals(7, results.count { it == EditResult.Stale })
        assertEquals(2L, repo.transaction(id)!!.revision)
        assertEquals(2, repo.auditTrail(id).size)
    }

    @Test fun acceptingTheSameReviewItemFromManyThreadsRecordsOnce() {
        val item = (repo.commit(input(pocket = null)) as CommitResult.Queued).reviewId
        val results = parallel(8) { repo.resolveReview(item, Resolution.Accept(TestData.POCKET)) }
        assertEquals(1, results.count { it is ResolveResult.Resolved })
        assertEquals(7, results.count { it is ResolveResult.AlreadyResolved })
        assertEquals(1, repo.transactions().size)
        assertEquals(-100_000_00L, repo.pocketBalanceMinor(TestData.POCKET))
    }
}
