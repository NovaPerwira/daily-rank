import '../../core/model/models.dart';
import '../../core/util/year_month.dart';
import 'journey.dart';

/// Last loaded transactions, for instant feedback on screens that don't load the journey themselves.
class JourneyCache {
  JourneyCache._();
  static List<TransactionModel> txs = const [];
}

/// Everything the journey cards need, derived from transactions + the local journey store.
class JourneyData {
  final List<TransactionModel> txs;
  final JourneyState state;
  final int xp;
  final bool loading;
  final List<WalletPocket> pockets;

  late final MonthSummary month = monthSummary(txs);
  late final MonthSummary lastMonth = monthSummary(
    txs,
    YearMonth.now().minusMonths(1),
  );
  late final NetWorth netWorthValue = netWorth(state, txs, pockets);
  late final FreedomPlan plan = freedomPlan(
    state.profile,
    netWorthValue.value,
    month.income > 0 ? month.income : state.profile.monthlyIncome,
    month.expense > 0 ? month.expense : state.profile.essentialExpense,
  );
  late final HealthScore health = healthScore(state, month, netWorthValue);
  late final int? healthDelta = (() {
    final prev = state.healthHistory[YearMonth.now().minusMonths(1).toString()];
    return prev == null ? null : health.total - prev;
  })();
  late final LevelProgress level = levelFor(xp);
  late final Streak streakInfo = streak(txs, state);
  late final List<Quest> questList = quests(txs, state);
  late final List<Achievement> achievementList = achievements(
    txs,
    state,
    netWorthValue,
    streakInfo.days,
  );
  late final List<Phase> phases = roadmap(txs, state, plan);

  JourneyData(
    this.txs,
    this.state,
    this.xp,
    this.loading, [
    this.pockets = const [],
  ]);
}
