import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/feature/autocapture/notification_access.dart';

import 'test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NotificationAccessStore', () {
    test('starts unchecked and unknown, never granted', () {
      final store = NotificationAccessStore.withGateway(FakeAccessGateway());
      expect(store.checked, isFalse);
      expect(store.access, NotificationAccess.unknown);
    });

    test('reports exactly what the OS says', () async {
      final g = FakeAccessGateway(NotificationAccess.granted);
      final store = NotificationAccessStore.withGateway(g);
      await store.refresh();
      expect(store.access, NotificationAccess.granted);
      expect(store.checked, isTrue);
      g.access = NotificationAccess.notGranted;
      await store.refresh();
      expect(store.access, NotificationAccess.notGranted);
    });

    test('concurrent refreshes share one request', () async {
      final g = FakeAccessGateway(NotificationAccess.granted);
      final store = NotificationAccessStore.withGateway(g);
      await Future.wait([store.refresh(), store.refresh(), store.refresh()]);
      expect(g.statusCalls, 1);
      await store.refresh();
      expect(g.statusCalls, 2);
    });

    test(
      'revocation after a grant is flagged and cleared on re-grant',
      () async {
        final g = FakeAccessGateway(NotificationAccess.granted);
        final store = NotificationAccessStore.withGateway(g);
        await store.refresh();
        expect(store.revoked, isFalse);
        g.access = NotificationAccess.notGranted;
        await store.refresh();
        expect(store.revoked, isTrue);
        g.access = NotificationAccess.granted;
        await store.refresh();
        expect(store.revoked, isFalse);
      },
    );

    test('not granted from the start is not a revocation', () async {
      final store = NotificationAccessStore.withGateway(FakeAccessGateway());
      await store.refresh();
      expect(store.revoked, isFalse);
    });

    test('returning from settings without access is flagged once', () async {
      final g = FakeAccessGateway();
      final store = NotificationAccessStore.withGateway(g);
      await store.refresh();
      expect(await store.openSystemSettings(), isTrue);
      expect(g.openCalls, 1);
      await store.refresh();
      expect(store.returnedWithoutGrant, isTrue);
      store.dismissNotices();
      expect(store.returnedWithoutGrant, isFalse);
      await store.refresh(); // a later refresh does not bring the notice back
      expect(store.returnedWithoutGrant, isFalse);
    });

    test('returning from settings with access clears the notice', () async {
      final g = FakeAccessGateway();
      final store = NotificationAccessStore.withGateway(g);
      await store.refresh();
      await store.openSystemSettings();
      g.access = NotificationAccess.granted;
      await store.refresh();
      expect(store.returnedWithoutGrant, isFalse);
      expect(store.access, NotificationAccess.granted);
    });

    test(
      'settings page that cannot be opened is reported and not treated as a pending return',
      () async {
        final g = FakeAccessGateway()..openResult = false;
        final store = NotificationAccessStore.withGateway(g);
        await store.refresh();
        expect(await store.openSystemSettings(), isFalse);
        expect(store.openFailed, isTrue);
        await store.refresh();
        expect(store.returnedWithoutGrant, isFalse);
      },
    );

    test(
      'an unanswerable check keeps previous flags and reports unknown',
      () async {
        final g = FakeAccessGateway(NotificationAccess.granted);
        final store = NotificationAccessStore.withGateway(g);
        await store.refresh();
        g.access = NotificationAccess.unknown;
        await store.refresh();
        expect(store.access, NotificationAccess.unknown);
        expect(store.revoked, isFalse);
      },
    );
  });

  group('MethodChannelNotificationAccessGateway', () {
    const gateway = MethodChannelNotificationAccessGateway();
    const channel = MethodChannel(
      MethodChannelNotificationAccessGateway.channelName,
    );

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    void mock(Future<Object?>? Function(MethodCall) handler) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, handler);
    }

    test(
      'non-Android platforms are unsupported without calling native code',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        var called = false;
        mock((_) async {
          called = true;
          return 'granted';
        });
        expect(await gateway.status(), NotificationAccess.unsupported);
        expect(await gateway.openSystemSettings(), isFalse);
        expect(called, isFalse);
      },
    );

    test('maps native answers', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      mock((c) async => c.method == 'getStatus' ? 'granted' : null);
      expect(await gateway.status(), NotificationAccess.granted);
      mock((c) async => 'notGranted');
      expect(await gateway.status(), NotificationAccess.notGranted);
    });

    test('unexpected native answers are unknown, not granted', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      for (final bad in [null, 'GRANTED', 'yes', 1]) {
        mock((_) async => bad);
        expect(
          await gateway.status(),
          NotificationAccess.unknown,
          reason: '$bad',
        );
      }
    });

    test(
      'channel errors and a missing handler are unknown, not crashes',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        mock((_) async => throw PlatformException(code: 'x'));
        expect(await gateway.status(), NotificationAccess.unknown);
        expect(await gateway.openSystemSettings(), isFalse);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        expect(await gateway.status(), NotificationAccess.unknown);
        expect(await gateway.openSystemSettings(), isFalse);
      },
    );

    test('openSettings forwards the result', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      mock((c) async => c.method == 'openSettings' ? true : null);
      expect(await gateway.openSystemSettings(), isTrue);
      mock((c) async => false);
      expect(await gateway.openSystemSettings(), isFalse);
    });
  });
}
