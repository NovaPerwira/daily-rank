import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/feature/autocapture/capture_settings.dart';
import 'package:life_rank/feature/autocapture/capture_settings_store.dart';
import 'package:life_rank/feature/autocapture/capture_status.dart';
import 'package:life_rank/feature/autocapture/notification_access.dart';

const _all = {
  CaptureSourceCategory.bank,
  CaptureSourceCategory.wallet,
  CaptureSourceCategory.commerce,
};

AutoCaptureStatus _derive({
  AutoCaptureSettings? settings,
  CaptureSettingsLoadStatus load = CaptureSettingsLoadStatus.loaded,
  bool saveFailed = false,
  NotificationAccess access = NotificationAccess.granted,
  Set<CaptureSourceCategory> verified = _all,
  bool appChosen = true,
}) => deriveAutoCaptureStatus(
  settings: settings ?? AutoCaptureSettings.defaults(),
  loadStatus: load,
  lastSaveFailed: saveFailed,
  access: access,
  verified: verified,
  appChosen: appChosen,
);

const _bankApp = CaptureSourceApp(
  'test.bank',
  'Contoh',
  CaptureSourceCategory.bank,
);

void main() {
  test('verified categories are only those the build reports an app for', () {
    expect(verifiedCategoriesOf(const []), isEmpty);
    expect(verifiedCategoriesOf(const [_bankApp]), {
      CaptureSourceCategory.bank,
    });
  });

  test('an app counts as chosen only when picked and its category is on', () {
    final s = AutoCaptureSettings.defaults();
    expect(hasChosenApp(s, const [_bankApp]), isFalse);
    final picked = s.copyWith(apps: {'test.bank'});
    expect(hasChosenApp(picked, const [_bankApp]), isTrue);
    expect(
      hasChosenApp(
        picked.copyWith(sources: {CaptureSourceCategory.wallet}),
        const [_bankApp],
      ),
      isFalse,
    );
    expect(hasChosenApp(picked, const []), isFalse);
  });

  test('access granted but no app picked asks the user to pick one', () {
    expect(
      _derive(appChosen: false),
      const AutoCaptureStatus(
        AutoCaptureState.needsAction,
        AutoCaptureIssue.noAppSelected,
      ),
    );
    // Missing access is reported first: the user picks apps while granting it.
    expect(
      _derive(appChosen: false, access: NotificationAccess.notGranted).state,
      AutoCaptureState.permissionMissing,
    );
  });

  test('disabled by user wins over permission state', () {
    final off = AutoCaptureSettings.defaults().copyWith(enabled: false);
    for (final a in [
      NotificationAccess.granted,
      NotificationAccess.notGranted,
      NotificationAccess.unknown,
    ]) {
      expect(
        _derive(settings: off, access: a).state,
        AutoCaptureState.disabledByUser,
        reason: a.name,
      );
    }
  });

  test(
    'enabled preference alone never means ready: missing permission is reported',
    () {
      final s = _derive(access: NotificationAccess.notGranted);
      expect(s.state, AutoCaptureState.permissionMissing);
      expect(s.canCapture, isFalse);
    },
  );

  test(
    'ready needs enabled, access and verified sources for every selected category',
    () {
      final s = _derive();
      expect(s.state, AutoCaptureState.ready);
      expect(s.canCapture, isTrue);
    },
  );

  test(
    'partially supported when only some selected categories are verified',
    () {
      final s = _derive(verified: {CaptureSourceCategory.bank});
      expect(s.state, AutoCaptureState.partiallySupported);
      expect(s.canCapture, isTrue);
    },
  );

  test('selecting only verified categories is ready even if others exist', () {
    final onlyBank = AutoCaptureSettings.defaults().copyWith(
      sources: {CaptureSourceCategory.bank},
    );
    expect(
      _derive(settings: onlyBank, verified: {CaptureSourceCategory.bank}).state,
      AutoCaptureState.ready,
    );
  });

  test('access granted but nothing verified is not ready', () {
    final s = _derive(verified: {});
    expect(s.state, AutoCaptureState.noVerifiedSources);
    expect(s.canCapture, isFalse);
  });

  test('default build (no verified sources) never reports ready', () {
    final s = deriveAutoCaptureStatus(
      settings: AutoCaptureSettings.defaults(),
      loadStatus: CaptureSettingsLoadStatus.missing,
      lastSaveFailed: false,
      access: NotificationAccess.granted,
      verified: verifiedCategoriesOf(const []),
      appChosen: false,
    );
    expect(s.state, AutoCaptureState.noVerifiedSources);
  });

  test('errors that need the user', () {
    expect(
      _derive(load: CaptureSettingsLoadStatus.corrupted),
      const AutoCaptureStatus(
        AutoCaptureState.needsAction,
        AutoCaptureIssue.settingsUnreadable,
      ),
    );
    expect(
      _derive(load: CaptureSettingsLoadStatus.unsupportedVersion),
      const AutoCaptureStatus(
        AutoCaptureState.needsAction,
        AutoCaptureIssue.settingsFromNewerVersion,
      ),
    );
    expect(
      _derive(saveFailed: true),
      const AutoCaptureStatus(
        AutoCaptureState.needsAction,
        AutoCaptureIssue.saveFailed,
      ),
    );
    expect(
      _derive(settings: AutoCaptureSettings.defaults().copyWith(sources: {})),
      const AutoCaptureStatus(
        AutoCaptureState.needsAction,
        AutoCaptureIssue.noSourceSelected,
      ),
    );
    expect(
      _derive(access: NotificationAccess.unknown),
      const AutoCaptureStatus(
        AutoCaptureState.needsAction,
        AutoCaptureIssue.accessCheckFailed,
      ),
    );
  });

  test('unsupported platform is unavailable', () {
    expect(
      _derive(access: NotificationAccess.unsupported).state,
      AutoCaptureState.unavailable,
    );
  });

  test('every state is reachable', () {
    final seen = <AutoCaptureState>{
      _derive(
        settings: AutoCaptureSettings.defaults().copyWith(enabled: false),
      ).state,
      _derive(access: NotificationAccess.notGranted).state,
      _derive().state,
      _derive(verified: {CaptureSourceCategory.bank}).state,
      _derive(verified: {}).state,
      _derive(saveFailed: true).state,
      _derive(access: NotificationAccess.unsupported).state,
    };
    expect(seen, AutoCaptureState.values.toSet());
  });
}
