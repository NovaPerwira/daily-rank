import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What Android says about running while the app is closed.
class BackgroundRunStatus {
  /// Exempt from battery optimization (Doze / app standby will not hold back capture or the reminder).
  final bool batteryExempt;

  /// This phone's maker has its own autostart manager that can kill the app (Xiaomi, Oppo, Vivo, ...).
  /// Its state cannot be read, so the app can only open the page.
  final bool autostartPage;

  const BackgroundRunStatus({
    required this.batteryExempt,
    required this.autostartPage,
  });
}

/// Bridge to the OS. Only reports state and opens system pages.
abstract class BackgroundRunGateway {
  /// Null off Android or when the platform channel failed.
  Future<BackgroundRunStatus?> status();

  /// Opens the app's info page, where the user sets battery usage to "Unrestricted". False when nothing
  /// could be opened. (Not the one-tap system dialog: its permission is restricted on Google Play.)
  Future<bool> openBatterySettings();

  /// Opens the maker's autostart page, or the app's info page. False when nothing could be opened.
  Future<bool> openAutostart();
}

class MethodChannelBackgroundRunGateway implements BackgroundRunGateway {
  const MethodChannelBackgroundRunGateway();

  static const channelName = 'com.kavushion.liferank/background_run';
  static const _channel = MethodChannel(channelName);

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<BackgroundRunStatus?> status() async {
    if (!_isAndroid) return null;
    try {
      final r = await _channel.invokeMapMethod<String, Object?>('getStatus');
      if (r == null) return null;
      return BackgroundRunStatus(
        batteryExempt: r['batteryExempt'] == true,
        autostartPage: r['autostartPage'] == true,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> openBatterySettings() => _call('openBatterySettings');

  @override
  Future<bool> openAutostart() => _call('openAutostart');

  Future<bool> _call(String method) async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<Object?>(method) == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// The single holder of the background-run state. Refreshed on demand (screen open, app resume), no polling.
class BackgroundRunStore extends ChangeNotifier {
  BackgroundRunStore._(this._gateway);
  static final BackgroundRunStore instance = BackgroundRunStore._(
    const MethodChannelBackgroundRunGateway(),
  );

  @visibleForTesting
  BackgroundRunStore.withGateway(BackgroundRunGateway gateway)
    : _gateway = gateway;

  final BackgroundRunGateway _gateway;

  BackgroundRunStatus? _status;
  Future<void>? _inFlight;

  /// Null until the first answer, and always null off Android.
  BackgroundRunStatus? get status => _status;

  Future<void> refresh() =>
      _inFlight ??= _refresh().whenComplete(() => _inFlight = null);

  Future<void> _refresh() async {
    _status = await _gateway.status();
    notifyListeners();
  }

  Future<bool> openBatterySettings() => _gateway.openBatterySettings();

  Future<bool> openAutostart() => _gateway.openAutostart();
}
