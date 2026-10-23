import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'cloud_sync_settings.dart';
import 'ledger_bridge.dart';
import 'sync_transport.dart';

/// Why a run did nothing. Every one of these makes no network request.
enum SyncSkip { disabled, notReady, accountMismatch, backoff }

class SyncReport {
  final SyncSkip? skipped;
  final int sent;
  final int acked;
  final int rejected;
  final bool failed;

  /// Exception type only, never its message (messages can echo request content).
  final String? errorKind;
  final DateTime? nextAttemptAt;

  const SyncReport({
    this.skipped,
    this.sent = 0,
    this.acked = 0,
    this.rejected = 0,
    this.failed = false,
    this.errorKind,
    this.nextAttemptAt,
  });

  bool get didWork => skipped == null;
}

/// Uploads the local outbox in small batches. Local capture never waits for it and never depends on it.
///
/// - Nothing happens (no request) unless the user switched sync on, Supabase is configured, the same
///   account that opted in is signed in, and no backoff is pending.
/// - Operations carry a stable id, so a retry after a lost response is answered `duplicate` by the server.
/// - Only an explicit server answer removes an operation from the outbox; anything else leaves it for the next run.
/// - Failures back off exponentially (state persisted, so it survives a restart).
class CloudSyncEngine {
  CloudSyncEngine({
    required this.settings,
    required this.bridge,
    required this.transport,
    KeyValueStorage? backoffStorage,
    DateTime Function()? now,
    Random? random,
    this.batchSize = 50,
    this.maxBatchesPerRun = 10,
  }) : _backoff =
           backoffStorage ?? const PrefsKeyValueStorage('cloud_sync_backoff'),
       _now = now ?? DateTime.now,
       _random = random ?? Random();

  final CloudSyncSettingsStore settings;
  final LedgerBridge bridge;
  final SyncTransport transport;
  final int batchSize;
  final int maxBatchesPerRun;
  final KeyValueStorage _backoff;
  final DateTime Function() _now;
  final Random _random;

  static const baseDelay = Duration(seconds: 30);
  static const maxDelay = Duration(hours: 6);

  Future<SyncReport>? _running;

  /// Delay before retry number [attempt] (1-based): 30 s, 1 min, 2 min, ... capped at 6 h, with up to 20% jitter.
  static Duration delayFor(int attempt, [double jitter01 = 0]) {
    final exp = baseDelay.inSeconds * pow(2, min(attempt - 1, 20)).toInt();
    final capped = min(exp, maxDelay.inSeconds);
    return Duration(
      milliseconds: (capped * 1000 * (1 + 0.2 * jitter01)).round(),
    );
  }

  ({int attempts, DateTime? nextAt}) get backoffState {
    try {
      final raw = _backoff.read();
      if (raw == null) return (attempts: 0, nextAt: null);
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final attempts = j['attempts'] as int;
      final next = j['nextAtMs'] as int?;
      return (
        attempts: attempts,
        nextAt: next == null ? null : DateTime.fromMillisecondsSinceEpoch(next),
      );
    } catch (_) {
      return (attempts: 0, nextAt: null);
    }
  }

  Future<void> _saveBackoff(int attempts, DateTime? nextAt) async {
    try {
      await _backoff.write(
        jsonEncode({
          'attempts': attempts,
          'nextAtMs': nextAt?.millisecondsSinceEpoch,
        }),
      );
    } catch (_) {
      // Worst case the next run retries sooner than planned.
    }
  }

  /// Runs one sync pass. Concurrent calls share the pass already running. [force] (the user tapped
  /// "sync now") ignores a pending backoff but never ignores the other conditions.
  Future<SyncReport> runOnce({bool force = false}) =>
      _running ??= _run(force).whenComplete(() => _running = null);

  Future<SyncReport> _run(bool force) async {
    final s = settings.settings;
    if (!s.enabled) return const SyncReport(skipped: SyncSkip.disabled);
    if (!transport.isReady) return const SyncReport(skipped: SyncSkip.notReady);
    if (transport.userId != s.userId) {
      return const SyncReport(skipped: SyncSkip.accountMismatch);
    }
    final state = backoffState;
    if (!force && state.nextAt != null && _now().isBefore(state.nextAt!)) {
      return SyncReport(skipped: SyncSkip.backoff, nextAttemptAt: state.nextAt);
    }

    var sent = 0, acked = 0, rejected = 0;
    for (var i = 0; i < maxBatchesPerRun; i++) {
      List<SyncOp> ops;
      try {
        ops = await bridge.pending(batchSize);
      } catch (e) {
        return _fail(state.attempts, sent, acked, rejected, e);
      }
      if (ops.isEmpty) break;

      Map<String, SyncResult> answers;
      try {
        answers = await transport.push(ops);
      } catch (e) {
        await _record(ops.length, 0, 0, failed: true);
        return _fail(state.attempts, sent + ops.length, acked, rejected, e);
      }

      final ackRefs = <SyncRef>[];
      final rejectRefs = <SyncRef>[];
      var unanswered = 0;
      for (final op in ops) {
        switch (answers[op.opId]) {
          case SyncResult.applied || SyncResult.duplicate || SyncResult.stale:
            ackRefs.add(SyncRef(op.txId, op.revision));
          case SyncResult.rejected:
            rejectRefs.add(SyncRef(op.txId, op.revision));
          case null:
            unanswered++; // no answer: keep it, try again later
        }
      }
      try {
        await bridge.ack(ackRefs);
        await bridge.reject(rejectRefs);
      } catch (e) {
        // The server has them but we could not record it. A retry is answered 'duplicate'; nothing is lost.
        return _fail(state.attempts, sent + ops.length, acked, rejected, e);
      }
      sent += ops.length;
      acked += ackRefs.length;
      rejected += rejectRefs.length;
      await _record(
        ops.length,
        ackRefs.length,
        rejectRefs.length,
        failed: unanswered > 0,
      );
      if (unanswered > 0) {
        return _fail(
          state.attempts,
          sent,
          acked,
          rejected,
          StateError('missing_result'),
        );
      }
      if (ops.length < batchSize) break;
    }
    await _saveBackoff(0, null);
    return SyncReport(sent: sent, acked: acked, rejected: rejected);
  }

  Future<SyncReport> _fail(
    int previousAttempts,
    int sent,
    int acked,
    int rejected,
    Object error,
  ) async {
    final attempts = previousAttempts + 1;
    final next = _now().add(delayFor(attempts, _random.nextDouble()));
    await _saveBackoff(attempts, next);
    return SyncReport(
      sent: sent,
      acked: acked,
      rejected: rejected,
      failed: true,
      errorKind: error.runtimeType.toString(),
      nextAttemptAt: next,
    );
  }

  Future<void> _record(
    int sent,
    int acked,
    int rejected, {
    required bool failed,
  }) async {
    try {
      await bridge.recordBatch(
        sent: sent,
        acked: acked,
        rejected: rejected,
        failed: failed,
      );
    } catch (_) {
      // Counters are best effort.
    }
  }

  // ── Opt in / out ─────────────────────────────────────────────────────────

  /// Switches sync on for the signed-in account. Existing transactions are queued only when
  /// [includeExisting] is true (the user's explicit choice); otherwise only new activity is.
  Future<bool> enable({required bool includeExisting}) async {
    final user = transport.userId;
    if (user == null) return false;
    if (!await settings.enable(userId: user, now: _now())) return false;
    await _saveBackoff(0, null);
    if (includeExisting) {
      try {
        await bridge.enqueueBackfill();
      } catch (_) {
        return true; // sync is on; the user can retry the backfill by switching it off and on
      }
    }
    return true;
  }

  /// Switches sync off and forgets anything waiting to upload. The cloud copy is left alone.
  Future<bool> disable() async {
    final ok = await settings.disable();
    if (ok) {
      try {
        await bridge.clearOutbox();
      } catch (_) {}
      await _saveBackoff(0, null);
    }
    return ok;
  }

  /// Deletes this user's cloud copy. The on-device ledger is not touched.
  Future<int> purgeCloudCopy() async {
    if (!transport.isReady) throw StateError('not_ready');
    return transport.purge();
  }
}

/// Runs the engine when the app starts and comes back to the foreground. There is no timer and no
/// polling: a pass costs nothing when sync is off.
class CloudSyncController extends ChangeNotifier with WidgetsBindingObserver {
  CloudSyncController(this.engine);
  static final CloudSyncController instance = CloudSyncController(
    CloudSyncEngine(
      settings: CloudSyncSettingsStore.instance,
      bridge: const MethodChannelLedgerBridge(),
      transport: const SupabaseSyncTransport(),
    ),
  );

  final CloudSyncEngine engine;
  bool _started = false;
  SyncReport? lastReport;

  void start() {
    if (_started) return;
    _started = true;
    CloudSyncSettingsStore.instance.load();
    WidgetsBinding.instance.addObserver(this);
    unawaited(syncNow());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(syncNow());
  }

  Future<SyncReport> syncNow({bool force = false}) async {
    SyncReport report;
    try {
      report = await engine.runOnce(force: force);
    } catch (e) {
      report = SyncReport(failed: true, errorKind: e.runtimeType.toString());
    }
    lastReport = report;
    notifyListeners();
    return report;
  }
}
