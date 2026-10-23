package com.example.flutter_application_1.capture

import org.json.JSONException
import org.json.JSONObject

/**
 * Native view of the user's cloud-sync choice, kept in its own Dart setting (`cloud_sync_settings`),
 * separate from the capture settings. Anything other than the exact current schema means "off".
 * Sync is off unless the user switched it on; the capture setting never implies it.
 */
object CloudSyncFlag {
    const val PREFS_KEY = "flutter.cloud_sync_settings"
    private const val SCHEMA_VERSION = 1
    private val KEYS = setOf("schemaVersion", "enabled", "optedInAt", "userId")

    fun isEnabled(json: String?): Boolean {
        if (json.isNullOrEmpty()) return false
        val obj = try {
            JSONObject(json)
        } catch (_: JSONException) {
            return false
        }
        if (obj.keys().asSequence().toSet() != KEYS) return false
        if (obj.opt("schemaVersion") != SCHEMA_VERSION) return false
        return obj.opt("enabled") == true
    }
}
