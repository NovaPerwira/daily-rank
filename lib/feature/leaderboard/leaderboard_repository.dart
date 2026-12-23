import 'dart:async';

/// One row of the public board. Only sanitized fields exist here: no balances, no amounts.
class LeaderboardEntry {
  final String name;
  final bool anonymous;
  final int xp;
  const LeaderboardEntry(this.name, this.anonymous, this.xp);
}

/// The caller's own place on the board.
class MyRank {
  final int rank;
  final int xp;
  final int players;
  const MyRank(this.rank, this.xp, this.players);
}

class LeaderboardSnapshot {
  final List<LeaderboardEntry> top;
  final MyRank? me;
  final DateTime loadedAt;
  const LeaderboardSnapshot(this.top, this.me, this.loadedAt);
}

typedef TopFetcher = Future<List<LeaderboardEntry>> Function(int limit);
typedef RankFetcher = Future<MyRank?> Function();

/// Reads the board without a push channel.
///
/// Why: a Realtime subscription on a shared table delivers every change to every open client, and each client then
/// re-queries the top list, so the load grows with clients x events (quadratic in the number of users). Here a
/// reading is cached for [ttl], concurrent callers share one request, and refreshing is an explicit user action.
class LeaderboardRepository {
  LeaderboardRepository({
    required TopFetcher fetchTop,
    required RankFetcher fetchMyRank,
    DateTime Function() clock = DateTime.now,
    this.ttl = const Duration(seconds: 60),
    this.limit = 100,
  }) : _fetchTop = fetchTop,
       _fetchMyRank = fetchMyRank,
       _clock = clock;

  final TopFetcher _fetchTop;
  final RankFetcher _fetchMyRank;
  final DateTime Function() _clock;
  final Duration ttl;
  final int limit;

  LeaderboardSnapshot? _cached;
  Future<LeaderboardSnapshot>? _inFlight;

  /// The last good reading, kept so a failed refresh can still show something (marked stale by the caller).
  LeaderboardSnapshot? get cached => _cached;

  /// Returns the cached reading while it is younger than [ttl] (unless [force]), otherwise fetches once for all callers.
  /// A failing "my rank" never hides the list; a failing list throws and leaves the previous reading in [cached].
  Future<LeaderboardSnapshot> load({bool force = false}) {
    final c = _cached;
    if (!force && c != null && _clock().difference(c.loadedAt) < ttl) {
      return Future.value(c);
    }
    return _inFlight ??= _fetch().whenComplete(() => _inFlight = null);
  }

  Future<LeaderboardSnapshot> _fetch() async {
    final meFuture = _fetchMyRank().then<MyRank?>(
      (v) => v,
      onError: (Object _) => null,
    );
    final top = await _fetchTop(limit);
    final me = await meFuture;
    return _cached = LeaderboardSnapshot(top, me, _clock());
  }

  /// Rank of [xp] within [top]: ties share the first position with that XP.
  static int rankOf(List<LeaderboardEntry> top, int xp) =>
      top.indexWhere((e) => e.xp == xp) + 1;
}
