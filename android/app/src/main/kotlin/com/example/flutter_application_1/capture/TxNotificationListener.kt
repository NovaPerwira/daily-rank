package com.example.flutter_application_1.capture

import android.app.Notification
import android.content.ComponentName
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/**
 * Receives notifications while Android allows it (access granted, service bound). It runs without a
 * foreground service or polling.
 *
 * The callback does no I/O and no parsing: it drops notifications from packages that are not in the
 * verified registry (an in-memory lookup), copies a few length-capped fields, and hands them to one
 * bounded worker. Notification text is never logged, uploaded or persisted.
 */
class TxNotificationListener : NotificationListenerService() {
    companion object {
        private const val TAG = "TxCapture"
        private const val QUEUE_CAPACITY = 64

        /** The one book every captured transaction goes to; the app has no per-account transactions yet. */
        const val BOOK_POCKET = "buku"
    }

    private var worker: ThreadPoolExecutor? = null
    private var pipeline: CapturePipeline? = null

    override fun onCreate() {
        super.onCreate()
        // A plain bounded executor instead of coroutines: no extra dependency, and shutdownNow() in
        // onDestroy() ends all pending work with the service.
        worker = ThreadPoolExecutor(1, 1, 0L, TimeUnit.MILLISECONDS, ArrayBlockingQueue(QUEUE_CAPACITY)) { r ->
            Thread(r, "tx-capture").apply { isDaemon = true; priority = Thread.MIN_PRIORITY }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val executor = worker ?: return
        val raw = try {
            extract(sbn)
        } catch (_: RuntimeException) {
            null // malformed extras or a bad parcel: skip this notification
        } ?: return
        try {
            executor.execute { process(raw) }
        } catch (_: RejectedExecutionException) {
            // Queue full (a burst): newest is dropped; capture is best-effort and never blocks the system.
        }
    }

    /** The system disconnects the listener when access is revoked or the process is rebound. */
    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        try {
            NotificationListenerService.requestRebind(ComponentName(this, TxNotificationListener::class.java))
        } catch (_: RuntimeException) {
            // Access was revoked: nothing to rebind. The settings screen reports the real state.
        }
    }

    override fun onDestroy() {
        worker?.shutdownNow()
        worker = null
        pipeline = null
        super.onDestroy()
    }

    private fun extract(sbn: StatusBarNotification?): RawNotification? {
        sbn ?: return null
        val packageName = sbn.packageName ?: return null
        if (packageName == this.packageName) return null
        // In-memory lookup only; with the empty production registry every notification stops here.
        if (VerifiedSources.registry.lookup(packageName) == null) return null
        val notification = sbn.notification ?: return null
        val extras = notification.extras
        return RawNotification(
            packageName = packageName,
            key = sbn.key ?: "$packageName:${sbn.id}:${sbn.tag}",
            postTimeMillis = sbn.postTime,
            title = capped(extras?.getCharSequence(Notification.EXTRA_TITLE)),
            text = capped(extras?.getCharSequence(Notification.EXTRA_TEXT)),
            bigText = capped(extras?.getCharSequence(Notification.EXTRA_BIG_TEXT)),
            isOngoing = notification.flags and Notification.FLAG_ONGOING_EVENT != 0,
            isGroupSummary = notification.flags and Notification.FLAG_GROUP_SUMMARY != 0,
        )
    }

    /** Keeps at most one character more than the limit, so oversized text is detected without copying it all. */
    private fun capped(value: CharSequence?): String? {
        value ?: return null
        val limit = NotificationInterpreter.MAX_TEXT_CHARS + 1
        return if (value.length > limit) value.subSequence(0, limit).toString() else value.toString()
    }

    private fun process(raw: RawNotification) {
        try {
            val prefs = getSharedPreferences(CaptureSettings.PREFS_FILE, MODE_PRIVATE)
            val pipe = pipeline ?: CapturePipeline(
                settings = { CaptureSettings.parse(prefs.getString(CaptureSettings.PREFS_KEY, null)) },
                registry = VerifiedSources.registry,
                // Writes the outbox only while the user has switched cloud sync on. No network here, ever.
                repository = LedgerProvider.repository(this),
                // Every transaction of the app lives in one book (transactions are not linked to accounts yet), so
                // every source maps to it. Whether a notification is recorded or reviewed is the capture mode's call.
                pocketFor = { BOOK_POCKET },
                ownPackage = packageName,
            ).also { pipeline = it }
            pipe.process(raw)
        } catch (e: Exception) {
            Log.w(TAG, "capture step failed: ${e.javaClass.simpleName}") // class name only, never content
        }
    }
}
