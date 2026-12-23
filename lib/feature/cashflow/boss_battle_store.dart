import 'package:flutter/foundation.dart';

import '../../core/model/models.dart';
import '../../core/services/ai_services.dart';
import '../../core/services/local_stores.dart';
import '../auth/auth_store.dart';
import '../journey/journey.dart';
import 'cashflow_logic.dart';

/// Monthly bills as bosses (port of BossBattleProvider, including its sample bills).
class BossBattleStore extends ChangeNotifier {
  BossBattleStore._();
  static final BossBattleStore instance = BossBattleStore._();

  List<FixedBill> _bosses = const [];
  List<FixedBill> get bosses => _bosses;
  bool _started = false;

  void _set(List<FixedBill> next) {
    _bosses = next;
    notifyListeners();
  }

  /// Lazily creates the sample bosses the first time the battle screen opens.
  void ensureStarted() {
    if (_started) return;
    _started = true;
    final now = DateTime.now();
    _set([
      FixedBill(
        id: newId(),
        name: 'Internet Provider',
        amount: 350000,
        dueDate: now.add(const Duration(days: 3)),
      ),
      FixedBill(
        id: newId(),
        name: 'Listrik (PLN)',
        amount: 500000,
        dueDate: now.subtract(const Duration(days: 1)),
        status: 'overdue',
      ),
    ]);
    _applyAttacks();
    _loadBossProfiles();
  }

  Future<void> _loadBossProfiles() async {
    for (final boss in List.of(_bosses)) {
      if (boss.bossName != null) continue;
      try {
        final p = await AiQuestService.generateBossProfile(
          boss.name,
          boss.amount,
        );
        _set([
          for (final b in _bosses)
            if (b.id == boss.id)
              b.copyWith(
                bossName: p['bossName'],
                bossIcon: p['bossIcon'],
                bossTaunt: p['bossTaunt'],
              )
            else
              b,
        ]);
      } catch (e) {
        debugPrint(
          'BossBattle: failed to load boss profile for ${boss.name}: $e',
        );
      }
    }
  }

  void _applyAttacks() {
    final now = DateTime.now();
    _set([
      for (final b in _bosses)
        if (b.status == 'pending' && b.dueDate.isBefore(now))
          b.copyWith(status: 'overdue')
        else
          b,
    ]);
  }

  Future<void> defeatBoss(FixedBill boss) async {
    final userId = AuthStore.current.userId;
    if (userId == null) return;
    // Paying the bill records an expense transaction.
    await TransactionComposer.persist(
      TransactionModel(
        id: newId(),
        userId: userId,
        type: 'expense',
        amount: boss.amount,
        category: 'Tagihan - ${boss.name}',
        date: DateTime.now(),
      ),
    );
    // Paying a real bill is a money habit: once per bill per month.
    final n = DateTime.now();
    await JourneyStore.claim(
      'boss:${boss.id}:${n.year}-${n.month.toString().padLeft(2, '0')}',
      50,
    );
    _set([
      for (final b in _bosses)
        if (b.id == boss.id) b.copyWith(status: 'defeated') else b,
    ]);
    await AuthStore.instance.refreshStats();
  }
}
