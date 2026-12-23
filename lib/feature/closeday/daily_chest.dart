import '../../core/util/format.dart';
import '../importer/inbox.dart';
import '../journey/journey.dart';
import 'balance_check.dart';
import 'close_day_logic.dart';

/// One of the three daily missions. Each one is an outcome the user reached, never a tap on a button.
class DailyMission {
  final String title;
  final String hint;
  final bool done;
  const DailyMission(this.title, this.hint, this.done);
}

/// Today's missions and the chest they unlock. What the chest holds is fixed and shown before it is opened:
/// there is no random reward.
class DailyChestState {
  final List<DailyMission> missions;
  final bool claimed;
  const DailyChestState(this.missions, this.claimed);

  int get doneCount => missions.where((m) => m.done).length;
  bool get allDone => doneCount == missions.length;

  /// Opening is allowed once every mission is done and the chest was not opened today.
  bool get canOpen => allDone && !claimed;

  int get rewardXp => Xp.dailyChest;
}

DailyChestState dailyChestState({
  required bool dayClosed,
  required bool balanceChecked,
  required bool inboxClear,
  required bool chestClaimed,
}) => DailyChestState([
  DailyMission('Tutup Hari', 'Konfirmasi catatan hari ini', dayClosed),
  DailyMission(
    'Cek saldo 10 detik',
    'Cocokkan dengan saldo aslimu',
    balanceChecked,
  ),
  DailyMission(
    'Antrean bersih',
    'Tidak ada item yang menunggu tinjauan',
    inboxClear,
  ),
], chestClaimed);

String dailyChestKey(DateTime day) => 'daily:${Dates.iso(day)}:chest';

/// Everything the chest reads or writes, so tests run it without Supabase or preferences.
class DailyChestPorts {
  final DateTime Function() today;
  final bool Function(DateTime day) dayClosed;
  final bool Function(DateTime day) balanceChecked;
  final bool Function() inboxClear;
  final bool Function(DateTime day) chestClaimed;
  final Future<bool> Function(DateTime day, int xp) claim;
  const DailyChestPorts({
    required this.today,
    required this.dayClosed,
    required this.balanceChecked,
    required this.inboxClear,
    required this.chestClaimed,
    required this.claim,
  });

  factory DailyChestPorts.live() => DailyChestPorts(
    today: Dates.today,
    dayClosed: (d) => isDayClosed(JourneyStore.current.checkIns, d),
    balanceChecked: (d) {
      final s = BalanceSnapshotStore.read();
      return s != null && Dates.sameDay(s.date, d);
    },
    inboxClear: () =>
        !InboxStore.instance.items.any((i) => i.status == InboxStatus.pending),
    chestClaimed: (d) => JourneyStore.isClaimed(dailyChestKey(d)),
    claim: (d, xp) => JourneyStore.claim(dailyChestKey(d), xp),
  );

  DailyChestState read() {
    final d = today();
    return dailyChestState(
      dayClosed: dayClosed(d),
      balanceChecked: balanceChecked(d),
      inboxClear: inboxClear(),
      chestClaimed: chestClaimed(d),
    );
  }

  /// Opens today's chest. Returns the XP paid, or 0 when it is not ready or was already opened.
  Future<int> open() async {
    final s = read();
    if (!s.canOpen) return 0;
    return await claim(today(), s.rewardXp) ? s.rewardXp : 0;
  }
}
