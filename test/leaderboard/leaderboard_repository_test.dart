import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/feature/leaderboard/leaderboard_repository.dart';

void main() {
  late DateTime now;
  late int topCalls;
  late int rankCalls;
  late LeaderboardRepository repo;
  bool topFails = false;
  bool rankFails = false;

  setUp(() {
    now = DateTime(2026, 11, 1, 10);
    topCalls = 0;
    rankCalls = 0;
    topFails = false;
    rankFails = false;
    repo = LeaderboardRepository(
      clock: () => now,
      fetchTop: (limit) async {
        topCalls++;
        await Future<void>.delayed(Duration.zero);
        if (topFails) throw StateError('network');
        return [
          for (var i = 0; i < 3; i++)
            LeaderboardEntry('p$i', i.isOdd, 900 - i * 100),
        ];
      },
      fetchMyRank: () async {
        rankCalls++;
        await Future<void>.delayed(Duration.zero);
        if (rankFails) throw StateError('rank');
        return const MyRank(2, 800, 128);
      },
    );
  });

  test(
    'a second read inside the TTL is served from the cache, with no request',
    () async {
      final first = await repo.load();
      now = now.add(const Duration(seconds: 59));
      final second = await repo.load();
      expect(identical(first, second), isTrue);
      expect(topCalls, 1);
      expect(rankCalls, 1);
    },
  );

  test('after the TTL, or when forced, it fetches again', () async {
    await repo.load();
    now = now.add(const Duration(seconds: 61));
    await repo.load();
    expect(topCalls, 2);
    await repo.load(force: true);
    expect(topCalls, 3);
  });

  test('concurrent callers share one request (no stampede)', () async {
    final results = await Future.wait([
      for (var i = 0; i < 20; i++) repo.load(force: true),
    ]);
    expect(topCalls, 1);
    expect(rankCalls, 1);
    expect(results.every((r) => identical(r, results.first)), isTrue);
  });

  test('a failing "my rank" never hides the list', () async {
    rankFails = true;
    final snap = await repo.load();
    expect(snap.top, hasLength(3));
    expect(snap.me, isNull);
  });

  test(
    'a failing list throws, keeps the previous good reading, and allows a retry',
    () async {
      final good = await repo.load();
      topFails = true;
      await expectLater(repo.load(force: true), throwsStateError);
      expect(identical(repo.cached, good), isTrue);
      topFails = false;
      final again = await repo.load(force: true);
      expect(again.top, hasLength(3));
    },
  );

  test('ties share the first rank with that XP', () {
    const board = [
      LeaderboardEntry('a', false, 500),
      LeaderboardEntry('b', false, 400),
      LeaderboardEntry('c', true, 400),
      LeaderboardEntry('d', false, 100),
    ];
    expect(LeaderboardRepository.rankOf(board, 500), 1);
    expect(LeaderboardRepository.rankOf(board, 400), 2);
    expect(LeaderboardRepository.rankOf(board, 100), 4);
  });
}
