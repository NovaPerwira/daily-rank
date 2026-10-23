package com.example.flutter_application_1.capture

import android.content.Context

/**
 * One database helper per process, shared by the notification listener and the Flutter channel, so
 * writers go through the same connection pool instead of fighting over the file.
 */
object LedgerProvider {
    @Volatile private var helper: LedgerOpenHelper? = null

    private fun helper(context: Context): LedgerOpenHelper =
        helper ?: synchronized(this) { helper ?: LedgerOpenHelper(context.applicationContext).also { helper = it } }

    /** The cloud-sync flag is read at write time, so switching it takes effect immediately. */
    fun repository(context: Context): CaptureRepository {
        val app = context.applicationContext
        return CaptureRepository(
            AndroidSqlDb(helper(app)),
            syncEnabled = {
                CloudSyncFlag.isEnabled(app.getSharedPreferences(CaptureSettings.PREFS_FILE, Context.MODE_PRIVATE).getString(CloudSyncFlag.PREFS_KEY, null))
            },
        )
    }
}
