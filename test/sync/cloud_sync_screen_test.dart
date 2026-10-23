import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/feature/sync/cloud_sync_engine.dart';
import 'package:life_rank/feature/sync/cloud_sync_settings.dart';
import 'package:life_rank/feature/sync/ui/cloud_sync_screen.dart';

import 'sync_fakes.dart';

class _Rig {
  final settingsStorage = MemoryStorage();
  final bridge = FakeBridge();
  final FakeServer server;
  late final CloudSyncSettingsStore settings =
      CloudSyncSettingsStore.withStorage(settingsStorage);
  late final CloudSyncEngine engine;

  _Rig({FakeServer? server}) : server = server ?? FakeServer() {
    engine = CloudSyncEngine(
      settings: settings,
      bridge: bridge,
      transport: this.server,
      backoffStorage: MemoryStorage(),
    );
  }
}

Future<_Rig> _pump(
  WidgetTester tester, {
  FakeServer? server,
  bool configured = true,
  bool optedIn = false,
}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final rig = _Rig(server: server);
  if (optedIn) await rig.settings.enable(userId: 'user-1');
  await tester.pumpWidget(
    MaterialApp(
      home: CloudSyncScreen(engine: rig.engine, configured: configured),
    ),
  );
  await tester.pump();
  await tester.pump();
  return rig;
}

void main() {
  testWidgets(
    'off by default: explains what is and is not sent and offers an explicit opt-in',
    (tester) async {
      final r = await _pump(tester);
      expect(find.text('Mati'), findsOneWidget);
      expect(
        find.textContaining('Tidak ada yang dikirim ke server'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Tidak pernah dikirim: isi notifikasi'),
        findsOneWidget,
      );
      expect(
        find.textContaining('tetap bekerja tanpa sinkronisasi'),
        findsOneWidget,
      );
      expect(find.text('Aktifkan sinkronisasi'), findsOneWidget);
      expect(find.text('Sinkronkan sekarang'), findsNothing);
      expect(r.server.requestCount, 0);
      expect(r.settings.settings.enabled, isFalse);
    },
  );

  testWidgets('signed out: no way to switch it on, and a clear reason', (
    tester,
  ) async {
    final r = await _pump(
      tester,
      server: FakeServer(userId: null, isReady: false),
    );
    expect(find.text('Aktifkan sinkronisasi'), findsNothing);
    expect(find.text('Masuk dulu untuk mengaktifkan.'), findsOneWidget);
    expect(r.settings.settings.enabled, isFalse);
  });

  testWidgets(
    'Supabase not configured in this build: the option is not offered',
    (tester) async {
      await _pump(tester, configured: false);
      expect(find.text('Aktifkan sinkronisasi'), findsNothing);
    },
  );

  testWidgets('opt-in explains first; cancelling changes nothing', (
    tester,
  ) async {
    final r = await _pump(tester);
    await tester.tap(find.text('Aktifkan sinkronisasi'));
    await tester.pumpAndSettle();
    expect(find.text('Aktifkan sinkronisasi?'), findsOneWidget);
    expect(find.textContaining('tidak pernah isi notifikasi'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(r.settings.settings.enabled, isFalse);
    expect(r.server.requestCount, 0);
    expect(r.bridge.backfills, 0);
  });

  testWidgets(
    '"new transactions only" turns sync on without queueing history',
    (tester) async {
      final r = await _pump(tester);
      await tester.tap(find.text('Aktifkan sinkronisasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hanya transaksi baru'));
      await tester.pumpAndSettle();
      expect(r.settings.settings.enabled, isTrue);
      expect(r.settings.settings.userId, 'user-1');
      expect(r.bridge.backfills, 0);
      expect(find.text('Menyala'), findsOneWidget);
    },
  );

  testWidgets(
    '"include existing" queues the history once, by explicit choice',
    (tester) async {
      final r = await _pump(tester);
      await tester.tap(find.text('Aktifkan sinkronisasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sertakan yang sudah tercatat'));
      await tester.pumpAndSettle();
      expect(r.bridge.backfills, 1);
      expect(r.settings.settings.enabled, isTrue);
    },
  );

  testWidgets(
    '"sync now" uploads, shows the pending count, and reports a failure with a retry time',
    (tester) async {
      final r = await _pump(tester, optedIn: true);
      r.bridge.queue.addAll([op(1), op(2)]);
      await tester.tap(find.text('Sinkronkan sekarang'));
      await tester.pumpAndSettle();
      expect(r.server.requestCount, 1);
      expect(r.bridge.queue, isEmpty);
      expect(find.text('Menunggu dikirim: 0'), findsOneWidget);

      r.bridge.queue.add(op(3));
      r.server.failNext = 1;
      await tester.tap(find.text('Sinkronkan sekarang'));
      await tester.pumpAndSettle();
      expect(find.text('Akan dicoba lagi'), findsOneWidget);
      expect(find.textContaining('Percobaan berikutnya'), findsOneWidget);
      expect(find.text('Menunggu dikirim: 1'), findsOneWidget);
      expect(r.bridge.queue.length, 1); // nothing lost
    },
  );

  testWidgets('parked operations are shown, never hidden', (tester) async {
    final r = await _pump(tester, optedIn: true);
    r.server.rejectTx.add('tx-1');
    r.bridge.queue.add(op(1));
    await tester.tap(find.text('Sinkronkan sekarang'));
    await tester.pumpAndSettle();
    expect(find.text('Ditolak server: 1'), findsOneWidget);
  });

  testWidgets('a different signed-in account is told nothing is sent', (
    tester,
  ) async {
    final r = await _pump(
      tester,
      server: FakeServer(userId: 'user-2'),
      optedIn: true,
    );
    expect(find.text('Akun berbeda'), findsOneWidget);
    expect(find.text('Sinkronkan sekarang'), findsNothing);
    expect(r.server.requestCount, 0);
  });

  testWidgets('switching off clears the queue and stops requests', (
    tester,
  ) async {
    final r = await _pump(tester, optedIn: true);
    r.bridge.queue.add(op(1));
    await tester.tap(find.text('Matikan sinkronisasi'));
    await tester.pumpAndSettle();
    expect(r.settings.settings.enabled, isFalse);
    expect(r.bridge.queue, isEmpty);
    expect(find.text('Mati'), findsOneWidget);
    expect(r.server.requestCount, 0);
  });

  testWidgets(
    'deleting the cloud copy asks first and leaves local data alone',
    (tester) async {
      final r = await _pump(tester, optedIn: true);
      r.bridge.queue.add(op(1));
      r.server.revisions['tx-9'] = 1;
      await tester.tap(find.text('Hapus salinan cloud'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus salinan cloud?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(r.server.purged, 0);
      await tester.tap(find.text('Hapus salinan cloud'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
      expect(r.server.purged, 1);
      expect(r.bridge.queue.length, 1); // the local outbox is untouched
    },
  );

  testWidgets('a settings write that fails keeps sync off', (tester) async {
    final r = await _pump(tester);
    r.settingsStorage.failWrites = true;
    await tester.tap(find.text('Aktifkan sinkronisasi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hanya transaksi baru'));
    await tester.pumpAndSettle();
    expect(r.settings.settings.enabled, isFalse);
    expect(find.text('Mati'), findsOneWidget);
  });
}
