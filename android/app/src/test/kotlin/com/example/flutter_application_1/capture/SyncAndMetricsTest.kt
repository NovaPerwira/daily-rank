package com.example.flutter_application_1.capture

import com.example.flutter_application_1.capture.SyntheticSources.notification
import com.example.flutter_application_1.capture.TestData.POCKET
import com.example.flutter_application_1.capture.TestData.input
import com.example.flutter_application_1.capture.TestData.parsed
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SyncAndMetricsTest : LedgerTestBase() {
    private fun pipeline() = CapturePipeline(
        { CaptureSettings(true, SourceCategory.entries.toSet(), CaptureMode.HYBRID, SyntheticSources.ALL) },
        SyntheticSources.registry, repo, { POCKET }, "com.own.app",
    )

    // ── Outbox ──────────────────────────────────────────────────────────────

    @Test fun editsMadeWhileOfflineAreFoldedIntoOneUploadWithAStableOperationId() {
        syncOn = true
        val id = recorded(amount = 100_000_00)
        repo.correct(id, 1, TxChanges(amountMinor = 90_000_00))
        repo.correct(id, 2, TxChanges(merchant = "Toko Baru"))
        val ops = repo.pendingSyncOps(50)
        assertEquals(1, ops.size)
        val op = ops.single()
        assertEquals(3L, op.revision)
        assertEquals("upsert", op.op)
        assertEquals(90_000_00L, op.tx.amountMinor)
        assertEquals(op.opId, repo.pendingSyncOps(50).single().opId) // same operation on every retry
        assertEquals(3, db.count("sync_outbox")) // nothing is dropped until the server confirms
    }

    @Test fun acknowledgingDropsEverythingUpToTheConfirmedRevisionAndKeepsNewerEdits() {
        syncOn = true
        val id = recorded()
        repo.correct(id, 1, TxChanges(amountMinor = 90_000_00))
        val sent = repo.pendingSyncOps(50).single() // revision 2 goes out
        repo.correct(id, 2, TxChanges(amountMinor = 80_000_00)) // edited while the request was in flight
        assertEquals(2, repo.ackSync(listOf(SyncRef(sent.txId, sent.revision))))
        val next = repo.pendingSyncOps(50).single()
        assertEquals(3L, next.revision)
        assertEquals(80_000_00L, next.tx.amountMinor)
        repo.ackSync(listOf(SyncRef(next.txId, next.revision)))
        assertTrue(repo.pendingSyncOps(50).isEmpty())
        assertEquals(0L, db.count("sync_outbox"))
    }

    @Test fun anAckThatIsRepeatedOrForAnUnknownTransactionChangesNothing() {
        syncOn = true
        val id = recorded()
        val ref = SyncRef(id, 1)
        assertEquals(1, repo.ackSync(listOf(ref)))
        assertEquals(0, repo.ackSync(listOf(ref)))
        assertEquals(0, repo.ackSync(listOf(SyncRef("unknown", 9))))
    }

    @Test fun aDeletionIsSentAsADeleteOperation() {
        syncOn = true
        val id = recorded()
        repo.delete(id, 1)
        val op = repo.pendingSyncOps(50).single()
        assertEquals("delete", op.op)
        assertEquals("deleted", op.tx.status)
        assertEquals(2L, op.revision)
    }

    @Test fun batchesAreBoundedAndOrderedOldestFirst() {
        syncOn = true
        val ids = (1..7).map { recorded(key = "k$it", ref = "REF-000$it", amount = it * 1_000_00L) }
        val batch = repo.pendingSyncOps(3)
        assertEquals(ids.take(3), batch.map { it.txId })
        repo.ackSync(batch.map { SyncRef(it.txId, it.revision) })
        assertEquals(ids.drop(3).take(3), repo.pendingSyncOps(3).map { it.txId })
        assertEquals(4L, repo.syncStats().pending)
    }

    @Test fun refusedOperationsAreParkedVisibleAndCanBePutBack() {
        syncOn = true
        val id = recorded()
        assertEquals(1, repo.rejectSync(listOf(SyncRef(id, 1))))
        assertTrue(repo.pendingSyncOps(50).isEmpty())
        assertEquals(1L, repo.syncStats().rejected)
        assertEquals(0L, repo.syncStats().pending)
        assertEquals(1, db.count("sync_outbox").toInt()) // still there: never silently dropped
        assertEquals(1, repo.retryRejectedSync())
        assertEquals(1, repo.pendingSyncOps(50).size)
    }

    @Test fun backfillQueuesExistingTransactionsOnceAndOnlyWhenAsked() {
        val a = recorded(key = "a", ref = "REF-AAAA")
        recorded(key = "b", ref = "REF-BBBB")
        val c = recorded(key = "c", ref = "REF-CCCC")
        repo.delete(c, 1)
        assertEquals(0, repo.syncStats().pending.toInt()) // sync was off: nothing was queued on the way
        assertEquals(3, repo.enqueueBackfill())
        assertEquals(0, repo.enqueueBackfill()) // again: nothing new
        assertEquals(3L, repo.syncStats().pending)
        assertEquals(setOf("upsert", "delete"), repo.pendingSyncOps(50).map { it.op }.toSet())
        assertTrue(repo.pendingSyncOps(50).any { it.txId == a })
    }

    @Test fun switchingSyncOffClearsWhatWasWaiting() {
        syncOn = true
        recorded()
        assertEquals(1, repo.clearSyncOutbox())
        assertEquals(0L, repo.syncStats().pending)
        syncOn = false
        recorded(key = "later", ref = "REF-LATER")
        assertEquals(0L, repo.syncStats().pending) // and nothing new is queued while off
    }

    @Test fun uploadPayloadsCarryNormalisedValuesOnly() {
        syncOn = true
        pipeline().process(notification(key = "secret-notification-key"))
        val op = repo.pendingSyncOps(50).single()
        val payload = SyncPayload.of(op)
        assertEquals(SyncPayload.KEYS, payload.keys)
        val text = payload.values.joinToString("|")
        for (forbidden in listOf(SyncPayload.KEYS.size.toString().let { SyntheticSources.BANK }, "secret-notification-key", "ABC-123456", "Saldo", "Transfer keluar", op.tx.refHash ?: "x")) {
            assertFalse("payload leaks '$forbidden'", text.contains(forbidden))
        }
        assertEquals("bank", payload["category"]) // the category, not the app
        assertEquals(125_000_050L, payload["amount_minor"])
    }

    @Test fun capturingNeverTouchesTheOutboxWhileSyncIsOff() {
        pipeline().process(notification())
        assertEquals(1, repo.transactions().size)
        assertEquals(0L, db.count("sync_outbox"))
    }

    // ── Cloud-sync flag (separate from the capture settings) ───────────────

    @Test fun theNativeFlagIsOffUnlessTheUserTurnedItOnWithTheExactSchema() {
        fun json(enabled: String = "true", version: String = "1") = """{"schemaVersion":$version,"enabled":$enabled,"optedInAt":1700000000000,"userId":"u1"}"""
        assertTrue(CloudSyncFlag.isEnabled(json()))
        for (bad in listOf(null, "", "garbage", "[]", json(enabled = "false"), json(enabled = "\"true\""), json(version = "2"), json(version = "0"),
            """{"schemaVersion":1,"enabled":true}""", """{"schemaVersion":1,"enabled":true,"optedInAt":1,"userId":"u","extra":1}""")) {
            assertFalse("$bad", CloudSyncFlag.isEnabled(bad))
        }
    }

    @Test fun theCaptureSettingsNeverImplySync() {
        // The capture settings JSON has no sync field, and the flag reads a different key entirely.
        assertTrue(CloudSyncFlag.PREFS_KEY != CaptureSettings.PREFS_KEY)
        assertFalse(CloudSyncFlag.isEnabled("""{"schemaVersion":1,"enabled":true,"sources":["bank"],"mode":"hybrid","privacy":"local"}"""))
    }

    // ── Metrics ─────────────────────────────────────────────────────────────

    @Test fun countersTrackOutcomesLatencyAndIgnoredReasons() {
        val p = pipeline()
        p.process(notification(key = "a")) // recorded
        p.process(notification(key = "a")) // duplicate
        p.process(notification(key = "b", text = "Transfer keluar Rp1,250,000.50 ke Toko Contoh. Ref ZZZ-111111. Saldo Rp1.000")) // review
        p.process(notification(key = "c", text = "Transaksi Rp10.000 sedang diproses. Ref P-0001")) // ignored: pending
        val m = repo.metricsSnapshot()
        assertEquals(3L, m[Metrics.EVENTS])
        assertEquals(1L, m[Metrics.RECORDED])
        assertEquals(1L, m[Metrics.DUPLICATE])
        assertEquals(1L, m[Metrics.REVIEW])
        assertEquals(1L, m["${Metrics.REASON_PREFIX}INVALID_AMOUNT"])
        assertEquals(1L, m["${Metrics.IGNORED_PREFIX}PENDING"])
        assertEquals(4L, m[Metrics.PROCESS_COUNT])
        assertEquals(3L, m[Metrics.DB_COUNT])
        assertTrue(m.getValue(Metrics.PROCESS_NS_MAX) > 0)
        assertTrue(m.getValue(Metrics.DB_NS_TOTAL) >= m.getValue(Metrics.DB_NS_MAX))
        // Derived rates, as a reader of the counters would compute them.
        assertEquals(1.0 / 3.0, m.getValue(Metrics.DUPLICATE).toDouble() / m.getValue(Metrics.EVENTS), 1e-9)
    }

    @Test fun featureOffOrBadSettingsRecordNothingAtAll() {
        CapturePipeline({ null }, SyntheticSources.registry, repo, { POCKET }, "x").process(notification())
        CapturePipeline({ CaptureSettings(false, emptySet(), CaptureMode.HYBRID, SyntheticSources.ALL) }, SyntheticSources.registry, repo, { POCKET }, "x").process(notification())
        assertTrue(repo.metricsSnapshot().isEmpty())
    }

    @Test fun syncBatchCountersAreRecorded() {
        repo.recordSyncBatch(sent = 5, acked = 4, rejected = 1, failed = false)
        repo.recordSyncBatch(sent = 3, acked = 0, rejected = 0, failed = true)
        val m = repo.metricsSnapshot()
        assertEquals(2L, m[Metrics.SYNC_BATCHES])
        assertEquals(8L, m[Metrics.SYNC_SENT])
        assertEquals(4L, m[Metrics.SYNC_ACKED])
        assertEquals(1L, m[Metrics.SYNC_REJECTED])
        assertEquals(1L, m[Metrics.SYNC_FAILED_BATCHES])
    }

    @Test fun metricsHoldOnlyFixedCodeNamesAndNumbers() {
        val p = pipeline()
        p.process(notification(key = "a", text = "Pembayaran tagihan Rp 1.000.000 telah dilakukan"))
        p.process(notification(key = "b"))
        val allowed = Regex("""^[a-z_]+(\.[A-Z_]+)?$""")
        for ((name, value) in repo.metricsSnapshot()) {
            assertTrue("odd metric name '$name'", allowed.matches(name))
            assertTrue(value >= 0)
        }
        val dump = db.dumpAllValues().joinToString("\n")
        assertFalse(dump.contains("Pembayaran tagihan"))
    }

    // ── The notification callback never uses the network ──────────────────

    @Test fun nothingInTheCapturePackageCanOpenAConnection() {
        val dir = File("src/main/kotlin/com/example/flutter_application_1/capture")
        assertTrue("source folder not found from ${File(".").absolutePath}", dir.isDirectory)
        val banned = listOf("java.net", "javax.net", "okhttp", "HttpURLConnection", "android.net", "WebSocket", "supabase", "io.ktor")
        val files = dir.listFiles { f -> f.extension == "kt" }!!
        assertTrue(files.size > 10)
        for (f in files) {
            val text = f.readText()
            for (b in banned) assertFalse("${f.name} mentions '$b'", text.contains(b, ignoreCase = true))
        }
    }

    @Test fun anInsertedTransactionKeepsFullPrecisionInTheOutboxPayload() {
        syncOn = true
        commit(input(parsed = parsed(amount = 9_999_999_999_999_00L, reference = "BIG-0001")))
        assertEquals(9_999_999_999_999_00L, SyncPayload.of(repo.pendingSyncOps(1).single())["amount_minor"])
    }
}
