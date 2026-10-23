import 'package:life_rank/feature/autocapture/capture_settings_store.dart';
import 'package:life_rank/feature/autocapture/notification_access.dart';

/// In-memory settings storage with switchable failures.
class FakeSettingsStorage implements CaptureSettingsStorage {
  String? value;
  bool failWrites = false;

  @override
  String? read() => value;

  @override
  Future<bool> write(String v) async {
    if (failWrites) return false;
    value = v;
    return true;
  }
}

/// Stands in for Android: the test decides what the OS reports.
class FakeAccessGateway implements NotificationAccessGateway {
  NotificationAccess access;
  bool openResult = true;
  int statusCalls = 0;
  int openCalls = 0;

  FakeAccessGateway([this.access = NotificationAccess.notGranted]);

  @override
  Future<NotificationAccess> status() async {
    statusCalls++;
    return access;
  }

  @override
  Future<bool> openSystemSettings() async {
    openCalls++;
    return openResult;
  }
}
