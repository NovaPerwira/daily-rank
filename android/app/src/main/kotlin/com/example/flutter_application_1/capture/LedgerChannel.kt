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
        else -> throw NotImplementedError()
    }

    private fun refs(call: MethodCall): List<SyncRef> =
        (call.argument<List<Map<String, Any?>>>("refs") ?: throw IllegalArgumentException()).map {
            SyncRef(it["txId"] as? String ?: throw IllegalArgumentException(), (it["revision"] as? Number)?.toLong() ?: throw IllegalArgumentException())
        }

}
