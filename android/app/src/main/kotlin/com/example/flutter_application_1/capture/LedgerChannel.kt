package com.example.flutter_application_1.capture

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Lets the Dart sync engine read and acknowledge the outbox. Exposes normalized transaction fields
 * and counters only; never notification text. Database work runs off the main thread.
 */
class LedgerChannel(private val context: Context, messenger: BinaryMessenger) {
    companion object {
        // Must match LedgerBridge.channelName in Dart.
        const val NAME = "com.kavushion.liferank/ledger"
    }

    private val repository by lazy { LedgerProvider.repository(context) }
    private val worker: ExecutorService = Executors.newSingleThreadExecutor { r -> Thread(r, "ledger-channel").apply { isDaemon = true } }
    private val main = Handler(Looper.getMainLooper())

    init {
        MethodChannel(messenger, NAME).setMethodCallHandler { call, result ->
            worker.execute {
                try {
                    val value = handle(call)
                    main.post { result.success(value) }
                } catch (e: IllegalArgumentException) {
                    main.post { result.error("bad_args", null, null) }
                } catch (e: NotImplementedError) {
                    main.post { result.notImplemented() }
                } catch (e: Exception) {
                    main.post { result.error("ledger_error", e.javaClass.simpleName, null) } // class name only
                }
            }
        }
    }

    private fun handle(call: MethodCall): Any? = when (call.method) {
        "syncPending" -> repository.pendingSyncOps(call.argument<Int>("limit") ?: 50).map(SyncPayload::of)
        "syncAck" -> repository.ackSync(refs(call))
        "syncReject" -> repository.rejectSync(refs(call))
        "retryRejected" -> repository.retryRejectedSync()
        "enqueueBackfill" -> repository.enqueueBackfill()
        "clearSyncOutbox" -> repository.clearSyncOutbox()
        "syncStats" -> repository.syncStats().let { mapOf("pending" to it.pending, "rejected" to it.rejected) }
        "recordSync" -> {
            repository.recordSyncBatch(
                call.argument<Int>("sent") ?: 0, call.argument<Int>("acked") ?: 0, call.argument<Int>("rejected") ?: 0, call.argument<Boolean>("failed") ?: false,
            )
            null
        }
        "metrics" -> repository.metricsSnapshot()
        // The app's own books: the most recent recorded payments, as plain fields (never notification text).
        "captured" -> repository.transactions()
            .filter { it.kind == TxKind.PAYMENT }
            .takeLast((call.argument<Int>("limit") ?: 100).coerceIn(1, 500))
            .map(::capturedOf)
        // Undo of an automatic record: marks it deleted here so it is never brought into the books again.
        "deleteCaptured" -> {
            val id = call.argument<String>("id") ?: throw IllegalArgumentException()
            val tx = repository.transaction(id)
            tx == null || repository.delete(id, tx.revision) is EditResult.Done
        }
        "pendingReviewCount" -> repository.pendingReviews().size
        // Notifications that need the user, as normalized fields (never notification text). The app moves them
        // into its Inbox and then closes them here with "handOverReviews", so each is handed over once.
        "pendingReviews" -> repository.pendingReviews().map(::reviewOf)
        "handOverReviews" -> {
            val ids = call.argument<List<Number>>("ids") ?: throw IllegalArgumentException()
            ids.count { repository.resolveReview(it.toLong(), Resolution.Dismiss) !is ResolveResult.NotFound }
        }
        else -> throw NotImplementedError()
    }

    private fun refs(call: MethodCall): List<SyncRef> =
        (call.argument<List<Map<String, Any?>>>("refs") ?: throw IllegalArgumentException()).map {
            SyncRef(it["txId"] as? String ?: throw IllegalArgumentException(), (it["revision"] as? Number)?.toLong() ?: throw IllegalArgumentException())
        }

}

/** Normalized fields only: the amount in minor units, the direction and the merchant name. */
private fun capturedOf(t: StoredTx): Map<String, Any?> = mapOf(
    "id" to t.id,
    "direction" to t.direction.name,
    "amountMinor" to t.amountMinor,
    "currency" to t.currency,
    "merchant" to t.merchant,
    "occurredAt" to t.occurredAt,
    "occurredOn" to t.occurredOn,
    "sourcePkg" to t.sourcePkg,
    "revision" to t.revision,
)

/** A review item for the app's Inbox. [label] is the app's name as the user knows it. */
private fun reviewOf(r: ReviewItem): Map<String, Any?> = mapOf(
    "id" to r.id,
    "reasons" to r.reasons,
    "direction" to r.direction?.name,
    "kind" to r.kind?.name,
    "amountMinor" to r.amountMinor,
    "currency" to r.currency,
    "merchant" to r.merchant,
    "occurredAt" to r.occurredAt,
    "sourcePkg" to r.sourcePkg,
    "label" to VerifiedSources.registry.lookup(r.sourcePkg)?.label,
)
