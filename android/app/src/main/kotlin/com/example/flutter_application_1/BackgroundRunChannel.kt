package com.example.flutter_application_1

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Keeps capture and the daily reminder alive while the app is closed. The notification listener is bound by
 * the system and alarms survive reboots, but battery optimization and OEM "autostart" managers (Xiaomi, Oppo,
 * Vivo, ...) can still kill both. This channel reports the battery-exemption state and opens the pages where
 * the user lifts those limits. Autostart state cannot be read on any OEM, so it is only offered, never reported.
 */
class BackgroundRunChannel(private val activity: Activity, messenger: BinaryMessenger) {
    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getStatus" -> result.success(
                    mapOf("batteryExempt" to isBatteryExempt(), "autostartPage" to autostartPages().isNotEmpty()),
                )
                "openBatterySettings" -> result.success(openBatterySettings())
                "openAutostart" -> result.success(openAutostart())
                else -> result.notImplemented()
            }
        }
    }

    private fun isBatteryExempt(): Boolean {
        val pm = activity.getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(activity.packageName)
    }

    /**
     * The app's info page, where every maker puts the per-app battery setting ("App battery usage" ->
     * "Unrestricted"). Deliberately not the ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS dialog: that needs
     * the Play-restricted REQUEST_IGNORE_BATTERY_OPTIMIZATIONS permission. The full list is the last resort.
     */
    private fun openBatterySettings(): Boolean =
        start(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri())) ||
            start(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))

    /** The OEM autostart page when one exists, else the app's info page (battery and background options). */
    private fun openAutostart(): Boolean =
        autostartPages().any { start(Intent().setComponent(it)) } ||
            start(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri()))

    private fun autostartPages(): List<ComponentName> =
        OEM_AUTOSTART[Build.MANUFACTURER.lowercase()].orEmpty().map { (pkg, cls) -> ComponentName(pkg, cls) }

    private fun packageUri() = Uri.parse("package:${activity.packageName}")

    private fun start(intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false // the OEM page exists but is not exported on this ROM version
    }

    companion object {
        // Must match MethodChannelBackgroundRunGateway.channelName in Dart.
        const val CHANNEL = "com.kavushion.liferank/background_run"

        private val XIAOMI = listOf(
            "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity",
        )
        private val OPPO = listOf(
            "com.coloros.safecenter" to "com.coloros.safecenter.permission.startup.StartupAppListActivity",
            "com.coloros.safecenter" to "com.coloros.safecenter.startupapp.StartupAppListActivity",
            "com.oppo.safe" to "com.oppo.safe.permission.startup.StartupAppListActivity",
        )
        private val VIVO = listOf(
            "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
            "com.iqoo.secure" to "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity",
        )
        private val HUAWEI = listOf(
            "com.huawei.systemmanager" to "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
            "com.huawei.systemmanager" to "com.huawei.systemmanager.optimize.process.ProtectActivity",
        )
        private val TRANSSION = listOf(
            "com.transsion.phonemaster" to "com.cyin.himgr.autostart.AutoStartActivity",
        )

        /** Keyed by lowercase Build.MANUFACTURER. */
        private val OEM_AUTOSTART = mapOf(
            "xiaomi" to XIAOMI, "redmi" to XIAOMI, "poco" to XIAOMI,
            "oppo" to OPPO, "realme" to OPPO, "oneplus" to OPPO,
            "vivo" to VIVO, "iqoo" to VIVO,
            "huawei" to HUAWEI, "honor" to HUAWEI,
            "infinix" to TRANSSION, "tecno" to TRANSSION, "itel" to TRANSSION,
            "samsung" to listOf("com.samsung.android.lool" to "com.samsung.android.sm.battery.ui.BatteryActivity"),
            "asus" to listOf("com.asus.mobilemanager" to "com.asus.mobilemanager.powersaver.PowerSaverSettings"),
        )
    }
}
