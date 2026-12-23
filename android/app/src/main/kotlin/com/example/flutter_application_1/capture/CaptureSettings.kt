package com.example.flutter_application_1.capture

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * Native copy of the Dart `AutoCaptureSettings` (schema 2). It accepts only the exact current
 * schema: anything else returns null and the listener treats that as "do nothing". Older schemas are
 * migrated by the Dart side the next time the app starts.
 */
data class CaptureSettings(
    val enabled: Boolean,
    val sources: Set<SourceCategory>,
    val mode: CaptureMode,
    /** Package names the user explicitly chose to be read. Nothing else is ever processed. */
    val apps: Set<String>,
) {
    companion object {
        /** shared_preferences stores Dart key `auto_capture_settings` under this name. */
        const val PREFS_FILE = "FlutterSharedPreferences"
        const val PREFS_KEY = "flutter.auto_capture_settings"
        const val SCHEMA_VERSION = 2

        private val KEYS = setOf("schemaVersion", "enabled", "sources", "mode", "privacy", "apps")

        fun parse(json: String?): CaptureSettings? {
            if (json.isNullOrEmpty()) return null
            val obj = try {
                JSONObject(json)
            } catch (_: JSONException) {
                return null
            }
            if (obj.keys().asSequence().toSet() != KEYS) return null
            if (obj.opt("schemaVersion") != SCHEMA_VERSION) return null
            val enabled = obj.opt("enabled") as? Boolean ?: return null
            if (obj.opt("privacy") != "local") return null
            val mode = CaptureMode.fromWire(obj.opt("mode")) ?: return null
            val array = obj.opt("sources") as? JSONArray ?: return null
            val sources = linkedSetOf<SourceCategory>()
            for (i in 0 until array.length()) {
                val category = SourceCategory.fromWire(array.opt(i)) ?: return null
                if (!sources.add(category)) return null
            }
            val appArray = obj.opt("apps") as? JSONArray ?: return null
            val apps = linkedSetOf<String>()
            for (i in 0 until appArray.length()) {
                val pkg = appArray.opt(i) as? String ?: return null
                if (pkg.isEmpty() || !apps.add(pkg)) return null
            }
            return CaptureSettings(enabled, sources, mode, apps)
        }
    }
}
