import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../feature/journey/insights.dart';
import '../nav/nav.dart';
import 'prefs.dart';

class TransactionReminderSettings {
  final bool enabled;
  final int hour;
  final int minute;
  const TransactionReminderSettings({required this.enabled, required this.hour, required this.minute});
}

/// Owns the single daily reminder used by the transaction experience.
class TransactionReminderService {
  TransactionReminderService._();
  static final instance = TransactionReminderService._();

  static const _notificationId = 1001;
  static const _enabledKey = 'transaction_reminder_enabled';
  static const _hourKey = 'transaction_reminder_hour';
  static const _minuteKey = 'transaction_reminder_minute';
  static const _route = '/add-transaction';

  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  DateTime? _lastRefresh;

  bool get isSupported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS);

  Future<void> initialize() async {
    if (_initialized || !isSupported) return;

    tz_data.initializeTimeZones();
    await _setDeviceTimezone();

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      macOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
    );
    await _notifications.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (r) {
        final p = r.payload;
        if (p != null && p.isNotEmpty) PendingRoute.route.value = p;
      },
    );
    _initialized = true;

    // Tapped while the app was closed.
    final launch = await _notifications.getNotificationAppLaunchDetails();
    final payload = launch?.notificationResponse?.payload;
    if (launch?.didNotificationLaunchApp == true && payload != null && payload.isNotEmpty) PendingRoute.route.value = payload;

    final saved = loadSettings();
    if (saved.enabled) {
      await _schedule(saved.hour, saved.minute);
    }
  }

  TransactionReminderSettings loadSettings() => TransactionReminderSettings(
        enabled: Prefs.getBool(_enabledKey) ?? false,
        hour: Prefs.getInt(_hourKey) ?? 20,
        minute: Prefs.getInt(_minuteKey) ?? 0,
      );

  Future<bool> enable({required int hour, required int minute}) async {
    if (!isSupported) return false;
    await initialize();
    final permitted = await _requestPermission();
    if (!permitted) return false;

    await _schedule(hour, minute);
    _saveSettings(enabled: true, hour: hour, minute: minute);
    return true;
  }

  Future<void> disable() async {
    if (isSupported) {
      await initialize();
      await _notifications.cancel(id: _notificationId);
    }
    final current = loadSettings();
    _saveSettings(enabled: false, hour: current.hour, minute: current.minute);
  }

  Future<bool> updateTime({required int hour, required int minute}) async {
    final current = loadSettings();
    if (!current.enabled) {
      _saveSettings(enabled: false, hour: hour, minute: minute);
      return true;
    }
    return enable(hour: hour, minute: minute);
  }

  /// Re-schedules with the freshest journey message (streak at risk, budget, goal), at most every 10 minutes.
  Future<void> refreshContent() async {
    if (!isSupported || !_initialized) return;
    final saved = loadSettings();
    if (!saved.enabled) return;
    final last = _lastRefresh;
    if (last != null && DateTime.now().difference(last).inMinutes < 10) return;
    _lastRefresh = DateTime.now();
    try {
      await _schedule(saved.hour, saved.minute);
    } catch (e) {
      debugPrint('Reminder refresh skipped: ${e.runtimeType}');
    }
  }

  Future<bool> _requestPermission() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission() ?? true;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _notifications.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      return await _notifications.resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    return false;
  }

  Future<void> _schedule(int hour, int minute) async {
    await _notifications.cancel(id: _notificationId);
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));

    // A meaningful journey message when there is one; otherwise the plain reminder.
    final msg = JourneyNotifications.message() ?? ('Catat transaksi hari ini', 'Cukup tulis singkat, misalnya: makan siang 25rb.');

    await _notifications.zonedSchedule(
      id: _notificationId,
      title: msg.$1,
      body: msg.$2,
      scheduledDate: next,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_transaction_reminder',
          'Pengingat catat transaksi harian',
          channelDescription: 'Pengingat harian untuk mencatat transaksi.',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
        macOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: _route,
    );
  }

  void _saveSettings({required bool enabled, required int hour, required int minute}) {
    Prefs.setBool(_enabledKey, enabled);
    Prefs.setInt(_hourKey, hour);
    Prefs.setInt(_minuteKey, minute);
  }

  Future<void> _setDeviceTimezone() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      final offset = DateTime.now().timeZoneOffset.inHours;
      final fallback = switch (offset) {
        7 => 'Asia/Jakarta',
        8 => 'Asia/Makassar',
        9 => 'Asia/Jayapura',
        _ => 'UTC',
      };
      tz.setLocalLocation(tz.getLocation(fallback));
    }
  }
}
