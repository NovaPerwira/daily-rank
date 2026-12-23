import 'capture_settings.dart';
import 'capture_settings_store.dart';
import 'notification_access.dart';

/// Source categories that have at least one verified app (package ID and notification format checked
/// against real, sanitized examples). Only what the Android side reports, so the UI never claims support.
Set<CaptureSourceCategory> verifiedCategoriesOf(
  Iterable<CaptureSourceApp> apps,
) => {for (final a in apps) a.category};

/// True when at least one available app is picked by the user and its category is switched on.
bool hasChosenApp(
  AutoCaptureSettings settings,
  Iterable<CaptureSourceApp> apps,
) => apps.any(
  (a) =>
      settings.apps.contains(a.packageName) &&
      settings.sources.contains(a.category),
);

/// What the screen tells the user. Computed from settings, OS access and source support; never stored.
enum AutoCaptureState {
  /// The user turned the feature off.
  disabledByUser,

  /// On, but Android has not granted notification access.
  permissionMissing,

  /// On, access granted, every selected category has a verified source.
  ready,

  /// On, access granted, some selected categories have no verified source yet.
  partiallySupported,

  /// On, access granted, but none of the selected categories has a verified source yet.
  noVerifiedSources,

  /// Something the user must fix: unreadable settings, a failed save, no category selected, or access that could not be checked.
  needsAction,

  /// This device cannot do notification capture (not Android).
  unavailable,
}

enum AutoCaptureIssue {
  none,
  settingsUnreadable,
  settingsFromNewerVersion,
  saveFailed,
  noSourceSelected,

  /// Access is granted but the user has not picked any app to be read.
  noAppSelected,
  accessCheckFailed,
}

class AutoCaptureStatus {
  final AutoCaptureState state;
  final AutoCaptureIssue issue;
  const AutoCaptureStatus(this.state, [this.issue = AutoCaptureIssue.none]);

  /// Capture is only possible when this is true.
  bool get canCapture =>
      state == AutoCaptureState.ready ||
      state == AutoCaptureState.partiallySupported;

  @override
  bool operator ==(Object other) =>
      other is AutoCaptureStatus &&
      other.state == state &&
      other.issue == issue;

  @override
  int get hashCode => Object.hash(state, issue);
}

AutoCaptureStatus deriveAutoCaptureStatus({
  required AutoCaptureSettings settings,
  required CaptureSettingsLoadStatus loadStatus,
  required bool lastSaveFailed,
  required NotificationAccess access,
  required Set<CaptureSourceCategory> verified,
  required bool appChosen,
}) {
  if (access == NotificationAccess.unsupported) {
    return const AutoCaptureStatus(AutoCaptureState.unavailable);
  }
  if (loadStatus == CaptureSettingsLoadStatus.corrupted) {
    return const AutoCaptureStatus(
      AutoCaptureState.needsAction,
      AutoCaptureIssue.settingsUnreadable,
    );
  }
  if (loadStatus == CaptureSettingsLoadStatus.unsupportedVersion) {
    return const AutoCaptureStatus(
      AutoCaptureState.needsAction,
      AutoCaptureIssue.settingsFromNewerVersion,
    );
  }
  if (lastSaveFailed) {
    return const AutoCaptureStatus(
      AutoCaptureState.needsAction,
      AutoCaptureIssue.saveFailed,
    );
  }
  if (!settings.enabled) {
    return const AutoCaptureStatus(AutoCaptureState.disabledByUser);
  }
  if (settings.sources.isEmpty) {
    return const AutoCaptureStatus(
      AutoCaptureState.needsAction,
      AutoCaptureIssue.noSourceSelected,
    );
  }
  if (access == NotificationAccess.unknown) {
    return const AutoCaptureStatus(
      AutoCaptureState.needsAction,
      AutoCaptureIssue.accessCheckFailed,
    );
  }
  if (access == NotificationAccess.notGranted) {
    return const AutoCaptureStatus(AutoCaptureState.permissionMissing);
  }
  final supported = settings.sources.intersection(verified);
  if (supported.isEmpty) {
    return const AutoCaptureStatus(AutoCaptureState.noVerifiedSources);
  }
  if (!appChosen) {
    return const AutoCaptureStatus(
      AutoCaptureState.needsAction,
      AutoCaptureIssue.noAppSelected,
    );
  }
  if (supported.length < settings.sources.length) {
    return const AutoCaptureStatus(AutoCaptureState.partiallySupported);
  }
  return const AutoCaptureStatus(AutoCaptureState.ready);
}
