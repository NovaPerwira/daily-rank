import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/feature/autocapture/background_run.dart';
import 'package:life_rank/feature/autocapture/ui/background_run_card.dart';

class _FakeGateway implements BackgroundRunGateway {
  BackgroundRunStatus? next;
  bool opens;
  int statusCalls = 0;
  int batteryOpens = 0;
  int autostartOpens = 0;
  _FakeGateway(this.next, {this.opens = true});

  @override
  Future<BackgroundRunStatus?> status() async {
    statusCalls++;
    return next;
  }

  @override
  Future<bool> openBatterySettings() async {
    batteryOpens++;
    return opens;
  }

  @override
  Future<bool> openAutostart() async {
    autostartOpens++;
    return opens;
  }
}

const _restricted = BackgroundRunStatus(
  batteryExempt: false,
  autostartPage: false,
);
const _exempt = BackgroundRunStatus(batteryExempt: true, autostartPage: false);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BackgroundRunStore', () {
    test('has no status before the first answer', () {
      final store = BackgroundRunStore.withGateway(_FakeGateway(_exempt));
      expect(store.status, isNull);
    });

    test('reports exactly what the OS says and notifies', () async {
      final g = _FakeGateway(_restricted);
      final store = BackgroundRunStore.withGateway(g);
      var notified = 0;
      store.addListener(() => notified++);
      await store.refresh();
      expect(store.status!.batteryExempt, isFalse);
      g.next = _exempt;
      await store.refresh();
      expect(store.status!.batteryExempt, isTrue);
      expect(notified, 2);
    });

    test(
      'a failed channel clears the status instead of keeping a stale one',
      () async {
        final g = _FakeGateway(_exempt);
        final store = BackgroundRunStore.withGateway(g);
        await store.refresh();
        g.next = null;
        await store.refresh();
        expect(store.status, isNull);
      },
    );

    test('concurrent refreshes share one request', () async {
      final g = _FakeGateway(_exempt);
      final store = BackgroundRunStore.withGateway(g);
      await Future.wait([store.refresh(), store.refresh(), store.refresh()]);
      expect(g.statusCalls, 1);
      await store.refresh();
      expect(g.statusCalls, 2);
    });

    test(
      'opening settings goes through the gateway and returns its result',
      () async {
        final g = _FakeGateway(_restricted, opens: false);
        final store = BackgroundRunStore.withGateway(g);
        expect(await store.openBatterySettings(), isFalse);
        expect(await store.openAutostart(), isFalse);
        expect(g.batteryOpens, 1);
        expect(g.autostartOpens, 1);
      },
    );
  });

  group('MethodChannelBackgroundRunGateway', () {
    const gateway = MethodChannelBackgroundRunGateway();
    const channel = MethodChannel(
      MethodChannelBackgroundRunGateway.channelName,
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

    test('off Android nothing native is called', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      var called = false;
      mock((_) async {
        called = true;
        return true;
      });
      expect(await gateway.status(), isNull);
      expect(await gateway.openBatterySettings(), isFalse);
      expect(await gateway.openAutostart(), isFalse);
      expect(called, isFalse);
    });

    test('parses the status map', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      mock((call) async {
        expect(call.method, 'getStatus');
        return {'batteryExempt': true, 'autostartPage': true};
      });
      final s = await gateway.status();
      expect(s!.batteryExempt, isTrue);
      expect(s.autostartPage, isTrue);
    });

    test(
      'missing or malformed fields read as false, never as allowed',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        mock((_) async => {'batteryExempt': 'yes'});
        final s = await gateway.status();
        expect(s!.batteryExempt, isFalse);
        expect(s.autostartPage, isFalse);
      },
    );

    test('channel errors become null / false', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      mock((_) async => throw PlatformException(code: 'x'));
      expect(await gateway.status(), isNull);
      expect(await gateway.openBatterySettings(), isFalse);
      mock((_) async => null);
      expect(await gateway.openAutostart(), isFalse);
    });

    test('calls the native method names the Kotlin side handles', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final calls = <String>[];
      mock((call) async {
        calls.add(call.method);
        return true;
      });
      expect(await gateway.openBatterySettings(), isTrue);
      expect(await gateway.openAutostart(), isTrue);
      expect(calls, ['openBatterySettings', 'openAutostart']);
    });
  });

  group('BackgroundRunCard', () {
    Future<_FakeGateway> pump(
      WidgetTester tester,
      BackgroundRunStatus? status,
    ) async {
      final g = _FakeGateway(status);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BackgroundRunCard(
                key:
                    UniqueKey(), // a fresh state per pump, so each store is read
                store: BackgroundRunStore.withGateway(g),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return g;
    }

    testWidgets('renders nothing when the OS gave no answer', (tester) async {
      await pump(tester, null);
      expect(find.text('Tetap aktif di latar belakang'), findsNothing);
    });

    testWidgets('not exempt: explains the steps and opens battery settings', (
      tester,
    ) async {
      final g = await pump(tester, _restricted);
      expect(find.textContaining('Tidak dibatasi'), findsOneWidget);
      expect(find.text('Aktif'), findsNothing);
      await tester.tap(find.text('Buka pengaturan baterai'));
      await tester.pumpAndSettle();
      expect(g.batteryOpens, 1);
    });

    testWidgets('exempt: shows Aktif and no battery button', (tester) async {
      await pump(tester, _exempt);
      expect(find.text('Aktif'), findsOneWidget);
      expect(find.text('Buka pengaturan baterai'), findsNothing);
    });

    testWidgets('autostart shortcut only on phones that have the page', (
      tester,
    ) async {
      await pump(tester, _exempt);
      expect(find.text('Buka pengaturan mulai otomatis'), findsNothing);

      final g = await pump(
        tester,
        const BackgroundRunStatus(batteryExempt: true, autostartPage: true),
      );
      await tester.tap(find.text('Buka pengaturan mulai otomatis'));
      await tester.pumpAndSettle();
      expect(g.autostartOpens, 1);
    });

    testWidgets('returning to the app re-reads the state', (tester) async {
      final g = await pump(tester, _restricted);
      g.next = _exempt;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Aktif'), findsOneWidget);
    });
  });
}
