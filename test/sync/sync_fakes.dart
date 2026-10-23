import 'package:life_rank/feature/sync/cloud_sync_settings.dart';
import 'package:life_rank/feature/sync/ledger_bridge.dart';
import 'package:life_rank/feature/sync/sync_transport.dart';

class MemoryStorage implements KeyValueStorage {
  String? value;
  bool failWrites = false;
  bool throwOnRead = false;

  @override
  String? read() {
    if (throwOnRead) throw StateError('read');
    return value;
  }

  @override
  Future<bool> write(String v) async {
    if (failWrites) return false;
    value = v;
    return true;
  }
}

SyncOp op(int n, {int revision = 1, Map<String, Object?> extra = const {}}) =>
    SyncOp(
      opId: 'op-$n-$revision',
      txId: 'tx-$n',
      revision: revision,
      payload: {
        'op_id': 'op-$n-$revision',
        'tx_id': 'tx-$n',
        'revision': revision,
        'direction': 'DEBIT',
        'kind': 'PAYMENT',
        'amount_minor': 10000,
        'currency': 'IDR',
        'merchant': 'Toko Contoh',
        'occurred_on': '2023-11-14',
        'pocket_id': 'pocket-1',
        'related_tx_id': null,
        'category': 'bank',
        'origin': 'capture',
        'status': 'active',
        ...extra,
      },
    );

/// An in-memory outbox with the same acknowledgement rules as the native one.
class FakeBridge implements LedgerBridge {
  final List<SyncOp> queue = [];
  final Set<String> parked = {};
  int backfills = 0;
  int clears = 0;
  int backfillSize = 0;
  bool failPending = false;
  int failAcks = 0;
  final List<({int sent, int acked, int rejected, bool failed})> batches = [];

  @override
  Future<List<SyncOp>> pending(int limit) async {
    if (failPending) throw StateError('channel');
    return queue.where((o) => !parked.contains(o.txId)).take(limit).toList();
  }

  @override
  Future<void> ack(List<SyncRef> refs) async {
    if (refs.isNotEmpty && failAcks > 0) {
      failAcks--;
      throw StateError('ack lost');
    }
    for (final r in refs) {
      queue.removeWhere((o) => o.txId == r.txId && o.revision <= r.revision);
    }
  }

  @override
  Future<void> reject(List<SyncRef> refs) async {
    for (final r in refs) {
      parked.add(r.txId);
    }
  }

  @override
  Future<int> enqueueBackfill() async {
    backfills++;
    return backfillSize;
  }

  @override
  Future<void> clearOutbox() async {
    clears++;
    queue.clear();
    parked.clear();
  }

  @override
  Future<SyncStats> stats() async => SyncStats(
    queue.where((o) => !parked.contains(o.txId)).length,
    queue.where((o) => parked.contains(o.txId)).length,
  );

  @override
  Future<void> recordBatch({
    required int sent,
    required int acked,
    required int rejected,
    required bool failed,
  }) async {
    batches.add((sent: sent, acked: acked, rejected: rejected, failed: failed));
  }

  @override
  Future<Map<String, int>> metrics() async => const {};
}

/// Answers like the SQL function: a repeated op id is a duplicate; a lower or equal revision is stale.
class FakeServer implements SyncTransport {
  @override
  bool isReady;
  @override
  String? userId;
  final Map<String, int> revisions = {};
  final Set<String> seenOps = {};
  final Set<String> rejectTx = {};
  final List<List<String>> requests = [];
  int failNext = 0;
  bool dropAnswers = false;
  bool throwAfterApplying = false;
  int purged = 0;

  FakeServer({this.isReady = true, this.userId = 'user-1'});

  int get requestCount => requests.length;

  @override
  Future<Map<String, SyncResult>> push(List<SyncOp> ops) async {
    requests.add([for (final o in ops) o.opId]);
    if (failNext > 0) {
      failNext--;
      throw StateError('network down');
    }
    final out = <String, SyncResult>{};
    for (final o in ops) {
      if (seenOps.contains(o.opId)) {
        out[o.opId] = SyncResult.duplicate;
      } else if (rejectTx.contains(o.txId)) {
        out[o.opId] = SyncResult.rejected;
      } else {
        final current = revisions[o.txId];
        if (current == null || o.revision > current) {
          revisions[o.txId] = o.revision;
          out[o.opId] = SyncResult.applied;
        } else {
          out[o.opId] = SyncResult.stale;
        }
        seenOps.add(o.opId);
      }
    }
    if (throwAfterApplying) {
      throwAfterApplying = false;
      throw StateError('response lost');
    }
    return dropAnswers ? {} : out;
  }

  @override
  Future<int> purge() async {
    final n = revisions.length;
    revisions.clear();
    seenOps.clear();
    purged++;
    return n;
  }
}
