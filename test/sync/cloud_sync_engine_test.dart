import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/feature/sync/cloud_sync_engine.dart';
import 'package:life_rank/feature/sync/cloud_sync_settings.dart';

import 'sync_fakes.dart';

class _Rig {
  final settingsStorage = MemoryStorage();
  final backoffStorage = MemoryStorage();
  final bridge = FakeBridge();
  final FakeServer server;
  late final CloudSyncSettingsStore settings =
      CloudSyncSettingsStore.withStorage(settingsStorage);
  DateTime now = DateTime(2024, 1, 1, 12);
  late final CloudSyncEngine engine;

  _Rig({FakeServer? server, int batchSize = 50})
    : server = server ?? FakeServer() {
    engine = CloudSyncEngine(
      settings: settings,
      bridge: bridge,
      transport: this.server,
      backoffStorage: backoffStorage,
      now: () => now,
      random: _Fixed(),
      batchSize: batchSize,
    );
  }

  Future<void> optIn({String user = 'user-1'}) =>
      settings.enable(userId: user, now: now);
}

class _Fixed implements Random {
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0;
  @override
  int nextInt(int max) => 0;
}

void main() {
  group('nothing happens unless the user opted in', () {
    test(
      'sync is off by default and makes no request and no bridge call',
      () async {
        final r = _Rig();
        r.bridge.queue.add(op(1));
        final report = await r.engine.runOnce();
        expect(report.skipped, SyncSkip.disabled);
        expect(r.server.requestCount, 0);
        expect(r.bridge.queue.length, 1);
      },
    );

    test('opted in but not signed in or not configured: no request', () async {
      final r = _Rig(server: FakeServer(isReady: false));
      await r.settings.enable(userId: 'user-1');
      r.bridge.queue.add(op(1));
      expect((await r.engine.runOnce()).skipped, SyncSkip.notReady);
      expect(r.server.requestCount, 0);
    });

    test(
      'a different account on the same phone never uploads the first account\'s transactions',
      () async {
        final r = _Rig(server: FakeServer(userId: 'user-2'));
        await r.optIn(user: 'user-1');
        r.bridge.queue.add(op(1));
        expect(
          (await r.engine.runOnce(force: true)).skipped,
          SyncSkip.accountMismatch,
        );
        expect(r.server.requestCount, 0);
      },
    );

    test('unreadable stored settings mean off', () async {
      final r = _Rig();
      r.settingsStorage.value = '{"schemaVersion":1,"enabled":true}';
      r.settings.load();
      expect(r.settings.settings.enabled, isFalse);
      expect(r.settings.unreadable, isTrue);
      expect((await r.engine.runOnce()).skipped, SyncSkip.disabled);
    });
  });

  group('uploading', () {
    test(
      'sends pending operations in bounded batches and removes them once acknowledged',
      () async {
        final r = _Rig(batchSize: 50);
        await r.optIn();
        for (var i = 0; i < 120; i++) {
          r.bridge.queue.add(op(i));
        }
        final report = await r.engine.runOnce();
        expect(report.failed, isFalse);
        expect(report.sent, 120);
        expect(report.acked, 120);
        expect(r.server.requests.map((b) => b.length), [50, 50, 20]);
        expect(r.bridge.queue, isEmpty);
        expect(r.bridge.batches.map((b) => b.sent), [50, 50, 20]);
      },
    );

    test('an empty outbox makes no request', () async {
      final r = _Rig();
      await r.optIn();
      final report = await r.engine.runOnce();
      expect(report.didWork, isTrue);
      expect(r.server.requestCount, 0);
    });

    test(
      'does not resend history: acknowledged operations are gone for good',
      () async {
        final r = _Rig();
        await r.optIn();
        r.bridge.queue.addAll([op(1), op(2)]);
        await r.engine.runOnce();
        await r.engine.runOnce();
        expect(r.server.requestCount, 1);
      },
    );

    test(
      'a run stops at the batch cap and the rest waits for the next run',
      () async {
        final r = _Rig(batchSize: 2);
        await r.optIn();
        for (var i = 0; i < 40; i++) {
          r.bridge.queue.add(op(i));
        }
        await r.engine.runOnce();
        expect(r.server.requestCount, 10);
        expect(r.bridge.queue.length, 20);
      },
    );

    test('concurrent runs share one pass', () async {
      final r = _Rig();
      await r.optIn();
      r.bridge.queue.add(op(1));
      final reports = await Future.wait([
        r.engine.runOnce(),
        r.engine.runOnce(),
        r.engine.runOnce(),
      ]);
      expect(r.server.requestCount, 1);
      expect(identical(reports[0], reports[1]), isTrue);
    });
  });

  group('retries, backoff and idempotency', () {
    test(
      'a failed request keeps everything queued and schedules an exponential retry',
      () async {
        final r = _Rig();
        await r.optIn();
        r.bridge.queue.add(op(1));
        r.server.failNext = 3;
        final first = await r.engine.runOnce();
        expect(first.failed, isTrue);
        expect(first.errorKind, 'StateError'); // type only, never the message
        expect(first.nextAttemptAt, r.now.add(const Duration(seconds: 30)));
        expect(r.bridge.queue.length, 1);

        // Too early: skipped, no request.
        r.now = r.now.add(const Duration(seconds: 10));
        expect((await r.engine.runOnce()).skipped, SyncSkip.backoff);
        expect(r.server.requestCount, 1);

        // Due: fails again, delay doubles.
        r.now = r.now.add(const Duration(seconds: 25));
        final second = await r.engine.runOnce();
        expect(second.nextAttemptAt, r.now.add(const Duration(minutes: 1)));
        r.now = r.now.add(const Duration(minutes: 2));
        final third = await r.engine.runOnce();
        expect(third.nextAttemptAt, r.now.add(const Duration(minutes: 2)));

        // Network is back: the same operation goes out and the backoff resets.
        r.now = r.now.add(const Duration(minutes: 3));
        final ok = await r.engine.runOnce();
        expect(ok.failed, isFalse);
        expect(r.bridge.queue, isEmpty);
        expect(r.engine.backoffState.attempts, 0);
        expect(r.server.requests.map((b) => b.single).toSet(), {'op-1-1'});
      },
    );

    test(
      '"sync now" ignores the backoff wait but not the other conditions',
      () async {
        final r = _Rig();
        await r.optIn();
        r.bridge.queue.add(op(1));
        r.server.failNext = 1;
        await r.engine.runOnce();
        final forced = await r.engine.runOnce(force: true);
        expect(forced.failed, isFalse);
        expect(r.bridge.queue, isEmpty);
      },
    );

    test('the backoff survives a restart', () async {
      final r = _Rig();
      await r.optIn();
      r.bridge.queue.add(op(1));
      r.server.failNext = 1;
      await r.engine.runOnce();
      final restarted = CloudSyncEngine(
        settings: r.settings,
        bridge: r.bridge,
        transport: r.server,
        backoffStorage: r.backoffStorage,
        now: () => r.now,
      );
      expect((await restarted.runOnce()).skipped, SyncSkip.backoff);
    });

    test('delays double up to the cap, with bounded jitter', () {
      expect(CloudSyncEngine.delayFor(1), const Duration(seconds: 30));
      expect(CloudSyncEngine.delayFor(2), const Duration(minutes: 1));
      expect(CloudSyncEngine.delayFor(5), const Duration(minutes: 8));
      expect(CloudSyncEngine.delayFor(30), CloudSyncEngine.maxDelay);
      expect(CloudSyncEngine.delayFor(1, 1), const Duration(seconds: 36));
      expect(
        CloudSyncEngine.delayFor(100, 1).inSeconds <= (6 * 3600 * 1.2).round(),
        isTrue,
      );
    });

    test(
      'a response lost after the server applied it is answered "duplicate" and cleaned up, never applied twice',
      () async {
        final r = _Rig();
        await r.optIn();
        r.bridge.queue.add(op(1));
        r.server.throwAfterApplying = true;
        final lost = await r.engine.runOnce();
        expect(lost.failed, isTrue);
        expect(
          r.bridge.queue.length,
          1,
        ); // still queued: we never saw the answer
        expect(r.server.revisions['tx-1'], 1);

        final retry = await r.engine.runOnce(force: true);
        expect(retry.failed, isFalse);
        expect(r.bridge.queue, isEmpty);
        expect(r.server.revisions, {'tx-1': 1});
        expect(r.server.requests.length, 2);
      },
    );

    test(
      'an acknowledgement that cannot be recorded locally is retried safely',
      () async {
        final r = _Rig();
        await r.optIn();
        r.bridge.queue.add(op(1));
        r.bridge.failAcks = 1;
        expect((await r.engine.runOnce()).failed, isTrue);
        expect(r.bridge.queue.length, 1);
        expect(
          (await r.engine.runOnce(force: true)).failed,
          isFalse,
        ); // server says duplicate -> ack
        expect(r.bridge.queue, isEmpty);
      },
    );

    test('a bridge failure is a failure with backoff, not a crash', () async {
      final r = _Rig();
      await r.optIn();
      r.bridge.failPending = true;
      final report = await r.engine.runOnce();
      expect(report.failed, isTrue);
      expect(r.server.requestCount, 0);
    });

    test('operations the server did not answer stay queued', () async {
      final r = _Rig();
      await r.optIn();
      r.bridge.queue.addAll([op(1), op(2)]);
      r.server.dropAnswers = true;
      final report = await r.engine.runOnce();
      expect(report.failed, isTrue);
      expect(r.bridge.queue.length, 2);
    });

    test(
      'a refused operation is parked, visible, and does not block the others',
      () async {
        final r = _Rig();
        await r.optIn();
        r.server.rejectTx.add('tx-2');
        r.bridge.queue.addAll([op(1), op(2), op(3)]);
        final report = await r.engine.runOnce();
        expect(report.rejected, 1);
        expect(report.acked, 2);
        expect(r.bridge.parked, {'tx-2'});
        expect((await r.bridge.stats()).rejected, 1);
        expect(r.bridge.queue.map((o) => o.txId), ['tx-2']);
        expect(
          r.engine.backoffState.attempts,
          0,
        ); // a refusal is not a network failure
      },
    );

    test(
      'a stale answer (server is already newer) is acknowledged without retry',
      () async {
        final r = _Rig();
        await r.optIn();
        r.server.revisions['tx-1'] = 5;
        r.bridge.queue.add(op(1, revision: 2));
        final report = await r.engine.runOnce();
        expect(report.acked, 1);
        expect(r.bridge.queue, isEmpty);
        expect(r.server.revisions['tx-1'], 5); // not overwritten
      },
    );

    test(
      'edits made offline reach the server as the newest revision only',
      () async {
        final r = _Rig();
        await r.optIn();
        r.bridge.queue.add(op(1, revision: 3, extra: {'amount_minor': 99}));
        await r.engine.runOnce();
        expect(r.server.revisions['tx-1'], 3);
        r.bridge.queue.add(op(1, revision: 4, extra: {'status': 'deleted'}));
        await r.engine.runOnce();
        expect(r.server.revisions['tx-1'], 4);
      },
    );
  });

  group('opting in and out', () {
    test('enabling needs a signed-in account and records which one', () async {
      final r = _Rig(server: FakeServer(userId: null));
      expect(await r.engine.enable(includeExisting: true), isFalse);
      expect(r.settings.settings.enabled, isFalse);

      final ok = _Rig();
      expect(await ok.engine.enable(includeExisting: false), isTrue);
      expect(ok.settings.settings.userId, 'user-1');
      expect(ok.settings.settings.optedInAt, ok.now);
    });

    test(
      'existing transactions are queued only when the user chose that',
      () async {
        final a = _Rig();
        await a.engine.enable(includeExisting: false);
        expect(a.bridge.backfills, 0);
        final b = _Rig();
        await b.engine.enable(includeExisting: true);
        expect(b.bridge.backfills, 1);
      },
    );

    test('signing in alone never starts an upload', () async {
      final r = _Rig(server: FakeServer(userId: 'user-9'));
      r.bridge.queue.add(op(1));
      await r.engine.runOnce();
      expect(r.server.requestCount, 0);
    });

    test(
      'a settings write that fails leaves sync off and the outbox untouched',
      () async {
        final r = _Rig();
        r.settingsStorage.failWrites = true;
        expect(await r.engine.enable(includeExisting: true), isFalse);
        expect(r.settings.settings.enabled, isFalse);
        expect(r.settings.lastSaveFailed, isTrue);
        expect(r.bridge.backfills, 0);
      },
    );

    test(
      'switching off clears what was waiting and stops all requests',
      () async {
        final r = _Rig();
        await r.engine.enable(includeExisting: false);
        r.bridge.queue.add(op(1));
        expect(await r.engine.disable(), isTrue);
        expect(r.bridge.clears, 1);
        expect(r.bridge.queue, isEmpty);
        expect((await r.engine.runOnce()).skipped, SyncSkip.disabled);
        expect(r.server.requestCount, 0);
      },
    );

    test('purging removes the cloud copy only when signed in', () async {
      final r = _Rig();
      r.server.revisions['tx-1'] = 1;
      expect(await r.engine.purgeCloudCopy(), 1);
      final offline = _Rig(server: FakeServer(isReady: false));
      expect(offline.engine.purgeCloudCopy(), throwsStateError);
    });
  });

  group('settings model', () {
    test('round trips and is strict', () {
      final s = CloudSyncSettings(
        enabled: true,
        userId: 'u',
        optedInAt: DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );
      expect(CloudSyncSettings.decode(s.encode()), s);
      for (final bad in [
        'nope',
        '[]',
        '{"schemaVersion":2,"enabled":false,"optedInAt":null,"userId":null}',
        '{"schemaVersion":1,"enabled":"yes","optedInAt":null,"userId":null}',
        '{"schemaVersion":1,"enabled":true,"optedInAt":null,"userId":null}',
        '{"schemaVersion":1,"enabled":false,"optedInAt":null,"userId":null,"extra":1}',
        '{"schemaVersion":1,"enabled":false}',
      ]) {
        expect(
          () => CloudSyncSettings.decode(bad),
          throwsFormatException,
          reason: bad,
        );
      }
    });

    test('is a separate key from the capture settings', () {
      expect(CloudSyncSettings.storageKey, isNot('auto_capture_settings'));
      expect(const CloudSyncSettings.off().enabled, isFalse);
    });
  });
}
