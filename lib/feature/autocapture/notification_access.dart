import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'capture_settings.dart';

/// What Android says about this app's notification-listener access. Never derived from settings.
enum NotificationAccess {
  granted,
  notGranted,

  /// This platform has no notification-listener API (iOS, web, desktop).
  unsupported,

  /// The question could not be answered (platform channel failed). Not the same as "not granted".
  unknown,
}

/// One app this build can read (a verified source on the Android side).
class CaptureSourceApp {
  final String packageName;
  final String label;
  final CaptureSourceCategory category;
  const CaptureSourceApp(this.packageName, this.label, this.category);

  @override
  bool operator ==(Object other) =>
      other is CaptureSourceApp &&
      other.packageName == packageName &&
      other.label == label &&
      other.category == category;

  @override
  int get hashCode => Object.hash(packageName, label, category);
}

/// Bridge to the OS. Only reports state and opens the system page: it never reads notifications.
abstract class NotificationAccessGateway {
  Future<NotificationAccess> status();

  /// The apps this build can read. Empty off Android or when none is verified.
  Future<List<CaptureSourceApp>> sources();

  /// Opens the system "Notification access" page. Returns false when it could not be opened.
  Future<bool> openSystemSettings();
}

class MethodChannelNotificationAccessGateway
    implements NotificationAccessGateway {
  const MethodChannelNotificationAccessGateway();

  static const channelName = 'com.kavushion.liferank/notification_access';
  static const _channel = MethodChannel(channelName);

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<NotificationAccess> status() async {
    if (!_isAndroid) return NotificationAccess.unsupported;
    try {
      final r = await _channel.invokeMethod<Object?>('getStatus');
      return switch (r) {
        'granted' => NotificationAccess.granted,
        'notGranted' => NotificationAccess.notGranted,
        _ => NotificationAccess.unknown,
      };
    } on PlatformException {
      return NotificationAccess.unknown;
    } on MissingPluginException {
      return NotificationAccess.unknown;
    }
  }

  @override
  Future<List<CaptureSourceApp>> sources() async {
    if (!_isAndroid) return const [];
    try {
      final r = await _channel.invokeMethod<List<Object?>>('sources');
      return [
        for (final e in r ?? const <Object?>[])
          if (e is Map)
            if (e['packageName'] case final String pkg when pkg.isNotEmpty)
              if (CaptureSourceCategory.tryParse(e['category'])
                  case final category?)
                CaptureSourceApp(
                  pkg,
                  e['label'] is String ? e['label'] as String : pkg,
                  category,
                ),
      ];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  @override
  Future<bool> openSystemSettings() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<Object?>('openSettings') == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// The single holder of the OS permission state. Refreshed on demand (screen open, app resume,
/// after returning from system settings); there is no polling.
class NotificationAccessStore extends ChangeNotifier {
  NotificationAccessStore._(this._gateway);
  static final NotificationAccessStore instance = NotificationAccessStore._(
    const MethodChannelNotificationAccessGateway(),
  );

  @visibleForTesting
  NotificationAccessStore.withGateway(NotificationAccessGateway gateway)
    : _gateway = gateway;

  final NotificationAccessGateway _gateway;

  NotificationAccess _access = NotificationAccess.unknown;
  List<CaptureSourceApp> _apps = const [];
  bool _checked = false;
  bool _wasGranted = false;
  bool _awaitingReturn = false;
  bool _revoked = false;
  bool _returnedWithoutGrant = false;
  bool _openFailed = false;
  Future<void>? _inFlight;

  NotificationAccess get access => _access;

  /// The apps the user can choose from (read together with the access state).
  List<CaptureSourceApp> get apps => _apps;

  /// False until the first answer from the OS arrived.
  bool get checked => _checked;

  /// Access was granted earlier in this session and is gone now.
  bool get revoked => _revoked;

  /// The user went to system settings and came back without enabling access.
  bool get returnedWithoutGrant => _returnedWithoutGrant;

  /// The system settings page could not be opened.
  bool get openFailed => _openFailed;

  /// Reads the real state from Android. Concurrent calls share one request.
  Future<void> refresh() =>
      _inFlight ??= _refresh().whenComplete(() => _inFlight = null);

  Future<void> _refresh() async {
    final next = await _gateway.status();
    _apps = List.unmodifiable(await _gateway.sources());
    if (next == NotificationAccess.granted) {
      _wasGranted = true;
      _revoked = false;
      _returnedWithoutGrant = false;
      _awaitingReturn = false;
    } else if (next == NotificationAccess.notGranted) {
      if (_wasGranted) _revoked = true;
      _wasGranted = false;
      if (_awaitingReturn) {
        _returnedWithoutGrant = true;
        _awaitingReturn = false;
      }
    }
    _access = next;
    _checked = true;
    notifyListeners();
  }

  /// Sends the user to the system page. Call it only after the user agreed to the explanation.
  Future<bool> openSystemSettings() async {
    final ok = await _gateway.openSystemSettings();
    _openFailed = !ok;
    _awaitingReturn = ok;
    _returnedWithoutGrant = false;
    notifyListeners();
    return ok;
  }

  /// Hides the "you came back without access" and "access was turned off" notes.
  void dismissNotices() {
    if (!_returnedWithoutGrant && !_revoked && !_openFailed) return;
    _returnedWithoutGrant = false;
    _revoked = false;
    _openFailed = false;
    notifyListeners();
  }
}
