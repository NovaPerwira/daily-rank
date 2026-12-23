package com.example.flutter_application_1

import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import com.example.flutter_application_1.capture.LedgerChannel
import com.example.flutter_application_1.capture.VerifiedSources
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        LedgerChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        BackgroundRunChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIFICATION_ACCESS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getStatus" -> result.success(if (hasNotificationAccess()) "granted" else "notGranted")
                    "openSettings" -> result.success(openNotificationAccessSettings())
                    // The apps this build can read, so the user picks among them before granting access.
                    "sources" -> result.success(
                        VerifiedSources.registry.profiles().map {
                            mapOf("packageName" to it.packageName, "label" to it.label, "category" to it.category.wire)
                        },
                    )
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Reads the real state from the system: the user's list of enabled notification listeners.
     * It never depends on any app preference.
     */
    private fun hasNotificationAccess(): Boolean {
        val enabled = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
        if (enabled.isNullOrEmpty()) return false
        return enabled.split(":").any { ComponentName.unflattenFromString(it)?.packageName == packageName }
    }

    private fun openNotificationAccessSettings(): Boolean = try {
        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    companion object {
        // Must match MethodChannelNotificationAccessGateway.channelName in Dart.
        const val NOTIFICATION_ACCESS_CHANNEL = "com.kavushion.liferank/notification_access"
    }
}
