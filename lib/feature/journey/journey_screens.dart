import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/model/models.dart';
import '../../core/nav/nav.dart';
import '../../core/services/ai_quota.dart';
import '../../core/services/ai_services.dart';
import '../../core/services/local_stores.dart';
import '../../core/services/prefs.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../../core/util/year_month.dart';
import '../auth/auth_store.dart';
import '../character/character.dart';
import '../character/character_avatar.dart';
import '../cashflow/cashflow_logic.dart';
import '../character/character_screens.dart';
import '../finance/finance_repository.dart';
import '../importer/inbox.dart';
import '../membership/membership_screen.dart';
import '../membership/membership_store.dart';
import '../onboarding/draft_store.dart';
import 'ai_feedback.dart';
import 'insights.dart';
import 'journey.dart';
import 'journey_data.dart';
import 'journey_ui.dart';
import 'pulse.dart';

// ── Insights, simulation, automation ───────────────────────────────────────

/// Proactive insights (pace, budget burn, unusual spend, subscriptions…); dismissible per month.
class InsightsCard extends StatelessWidget {
  final JourneyData d;
  final int max;
  const InsightsCard(this.d, {super.key, this.max = 3});

  @override
  Widget build(BuildContext context) {
    final month = YearMonth.now().toString();
    final list = smartInsights(d)
        .where((i) => !d.state.claimed.contains('dismiss:$month:${i.id}'))
        .take(max)
        .toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Insight untukmu', trailing: '✨'),
          for (final ins in list)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ins.emoji, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ins.title,
                          style: TextStyle(
                            color: ins.positive
                                ? AppColors.xpGreen
                                : AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          ins.body,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              if (ins.subscription != null) ...[
                                SmallAction(
                                  'Jadikan berulang',
                                  onTap: () {
                                    final s = ins.subscription!;
                                    final today = Dates.today();
                                    // Already paid this month → next run is next month.
                                    JourneyStore.addRecurring(
                                      RecurringRule(
                                        id: newId(),
                                        type: 'expense',
                                        amount: s.amount,
                                        category: s.category,
                                        note: s.note,
                                        dayOfMonth: s.dayOfMonth,
                                        start: today,
                                        lastRun: today,
                                      ),
                                    );
                                    Snack.show(
                                      '${s.category} dicatat otomatis tiap tanggal ${s.dayOfMonth} 🔁',
                                    );
                                  },
                                ),
                                const SizedBox(width: 8),
                              ],
                              InkWell(
                                onTap: () =>
                                    JourneyStore.dismiss('$month:${ins.id}'),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    'Sembunyikan',
                                    style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Advanced simulation: 3 return scenarios over 30 years with extra saving, lump sum, return and inflation sliders.
class AdvancedSimulationCard extends StatefulWidget {
  final JourneyData d;
  const AdvancedSimulationCard(this.d, {super.key});
  @override
  State<AdvancedSimulationCard> createState() => _AdvancedSimulationCardState();
}

class _AdvancedSimulationCardState extends State<AdvancedSimulationCard> {
  double _extra = 0;
  double _lump = 0;
  late double _ret = widget.d.state.profile.expectedReturn;
  late double _infl = widget.d.state.profile.inflation;

  String _yearLabel(int? y) => y == null ? '(>30 th)' : '($y th)';

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    const years = 30;
    final saving = d.plan.monthlySaving + _extra;
    final nw = d.netWorthValue.value;
    final base = project(nw, saving, _ret, _infl, years, lumpSum: _lump);
    final low = project(nw, saving, _ret - 3, _infl, years, lumpSum: _lump);
    final high = project(nw, saving, _ret + 3, _infl, years, lumpSum: _lump);
    final target = d.plan.target;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Simulasi lanjutan (30 tahun)'),
          const SizedBox(height: 10),
          _ProjectionChart([low, base, high], target),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _Legend(
                AppColors.textMuted,
                'Pesimis ${_yearLabel(yearReached(low, target))}',
              ),
              _Legend(
                AppColors.primary,
                'Dasar ${_yearLabel(yearReached(base, target))}',
              ),
              _Legend(
                AppColors.xpGreen,
                'Optimis ${_yearLabel(yearReached(high, target))}',
              ),
            ],
          ),
          const SizedBox(height: 10),
          _SimSlider(
            'Tambahan nabung / bulan',
            '+${formatIdrCompact(_extra)}',
            _extra,
            0,
            5000000,
            (v) => setState(() => _extra = (v / 50000).toInt() * 50000.0),
          ),
          _SimSlider(
            'Dana sekaligus (bonus, THR)',
            formatIdrCompact(_lump),
            _lump,
            0,
            100000000,
            (v) => setState(() => _lump = (v / 1000000).toInt() * 1000000.0),
          ),
          _SimSlider(
            'Return / tahun',
            '${_ret.toStringAsFixed(1)}%',
            _ret,
            0,
            15,
            (v) => setState(() => _ret = (v * 2).toInt() / 2),
          ),
          _SimSlider(
            'Inflasi / tahun',
            '${_infl.toStringAsFixed(1)}%',
            _infl,
            0,
            10,
            (v) => setState(() => _infl = (v * 2).toInt() / 2),
          ),
          Text(
            'Nilai riil (sudah dikurangi inflasi). Skenario ±3% return. Simulasi edukatif, bukan proyeksi pasti atau saran investasi.',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String text;
  const _Legend(this.color, this.text);
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text(
        text,
        style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
      ),
    ],
  );
}

class _SimSlider extends StatelessWidget {
  final String label;
  final String value;
  final double v;
  final double min;
  final double max;
  final ValueChanged<double> onChange;
  const _SimSlider(
    this.label,
    this.value,
    this.v,
    this.min,
    this.max,
    this.onChange,
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor: AppColors.primary,
          inactiveTrackColor: AppColors.fill,
          thumbColor: AppColors.primary,
        ),
        child: Slider(
          value: v.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChange,
        ),
      ),
    ],
  );
}

class _ProjectionChart extends StatelessWidget {
  final List<List<ProjectionPoint>> series;
  final double target;
  const _ProjectionChart(this.series, this.target);

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 150,
        width: double.infinity,
        child: CustomPaint(
          painter: _ChartPainter(
            series,
            target,
            [AppColors.textMuted, AppColors.primary, AppColors.xpGreen],
            AppColors.cardBorder,
            AppColors.gold,
          ),
        ),
      ),
      Row(
        children: [
          Expanded(
            child: Text(
              'Sekarang',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          ),
          if (target > 0)
            Expanded(
              child: Text(
                '— — target ${formatIdrCompact(target)}',
                style: TextStyle(color: AppColors.gold, fontSize: 11),
              ),
            ),
          Text(
            '30 th',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
        ],
      ),
    ],
  );
}

class _ChartPainter extends CustomPainter {
  final List<List<ProjectionPoint>> series;
  final double target;
  final List<Color> colors;
  final Color grid;
  final Color targetColor;
  _ChartPainter(
    this.series,
    this.target,
    this.colors,
    this.grid,
    this.targetColor,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final all = series.expand((e) => e).map((p) => p.value);
    final maxV =
        ((all.reduce((a, b) => a > b ? a : b) > target
                    ? all.reduce((a, b) => a > b ? a : b)
                    : target) *
                1.05)
            .clamp(1.0, double.infinity);
    final minV = all
        .reduce((a, b) => a < b ? a : b)
        .clamp(double.negativeInfinity, 0.0);
    double y(double v) =>
        size.height - ((v - minV) / (maxV - minV) * size.height);
    for (var i = 0; i <= 3; i++) {
      canvas.drawLine(
        Offset(0, size.height * i / 3),
        Offset(size.width, size.height * i / 3),
        Paint()
          ..color = grid
          ..strokeWidth = 1,
      );
    }
    if (target > 0) {
      final ty = y(target);
      final p = Paint()
        ..color = targetColor
        ..strokeWidth = 2;
      for (var x = 0.0; x < size.width; x += 18) {
        canvas.drawLine(
          Offset(x, ty),
          Offset((x + 10).clamp(0, size.width), ty),
          p,
        );
      }
    }
    for (var i = 0; i < series.length; i++) {
      final pts = series[i];
      final path = Path();
      for (var j = 0; j < pts.length; j++) {
        final px = size.width * pts[j].year / pts.last.year;
        if (j == 0) {
          path.moveTo(px, y(pts[j].value));
        } else {
          path.lineTo(px, y(pts[j].value));
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors[i]
          ..style = PaintingStyle.stroke
          ..strokeWidth = i == 1 ? 3 : 2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => true;
}

/// Automation: move a share of every income into a goal.
class AutoSaveCard extends StatelessWidget {
  final JourneyData d;
  const AutoSaveCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final goals = d.state.goals.where((g) => !g.done).toList();
    if (goals.isEmpty) return const SizedBox.shrink();
    final rule = d.state.autoSave;
    return AppCard(
      border: rule != null ? AppColors.primary.al(0.4) : AppColors.cardBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Auto-save',
            trailing: rule != null ? 'Aktif' : 'Mati',
            trailingColor: rule != null
                ? AppColors.xpGreen
                : AppColors.textMuted,
          ),
          const SizedBox(height: 4),
          Text(
            'Setiap pemasukan dicatat, sisihkan otomatis ke tujuan.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          ChipRow<int>(
            options: const [0, 5, 10, 20, 30],
            selected: rule?.percent ?? 0,
            label: (p) => p == 0 ? 'Mati' : '$p%',
            onSelect: (pct) => JourneyStore.setAutoSave(
              pct == 0
                  ? null
                  : AutoSaveRule(rule?.goalId ?? goals.first.id, pct),
            ),
          ),
          if (rule != null) ...[
            const SizedBox(height: 8),
            ChipRow<String>(
              options: goals.map((g) => g.id).toList(),
              selected: rule.goalId,
              label: (id) {
                final g = goals.where((x) => x.id == id).firstOrNull;
                return g == null ? '' : '${g.emoji} ${g.name}';
              },
              onSelect: (id) =>
                  JourneyStore.setAutoSave(AutoSaveRule(id, rule.percent)),
            ),
          ],
        ],
      ),
    );
  }
}

// ── AI feedback ────────────────────────────────────────────────────────────

/// Assessment answers (persona, goal) for personalising feedback: account copy first, local draft as fallback.
Future<Map<String, String>> loadAssessmentAnswers() async {
  final user = AuthStore.current.userId;
  if (user == null) return const {};
  try {
    final a = FinanceData(await SupabaseFinanceBackend().load(user)).answers;
    if (a.isNotEmpty) return a;
  } catch (_) {}
  return DraftStore.load()?.answers ?? const {};
}

/// Generates feedback once per day / when the data changes.
class _AutoRefresh extends StatefulWidget {
  final JourneyData d;
  final Widget child;
  const _AutoRefresh({required this.d, required this.child});
  @override
  State<_AutoRefresh> createState() => _AutoRefreshState();
}

class _AutoRefreshState extends State<_AutoRefresh> {
  String? _lastKey;
  Map<String, String> _answers = const {};

  @override
  void initState() {
    super.initState();
    AiFeedbackStore.instance.ensureLoaded();
    CharacterStore.instance.ensureLoaded();
    loadAssessmentAnswers().then((a) {
      _answers = a;
      _maybe();
    });
  }

  void _maybe() {
    final d = widget.d;
    if (d.loading) return;
    final key = AiFeedbackStore.instance.dataKey(d);
    if (key == _lastKey) return;
    _lastKey = key;
    final c = CharacterStore.instance;
    unawaited(AiFeedbackStore.instance.refresh(d, c.mentor, c.risk, _answers));
  }

  @override
  void didUpdateWidget(covariant _AutoRefresh old) {
    super.didUpdateWidget(old);
    _maybe();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Home card: the guide's latest personal feedback with the top action.
class AiFeedbackCard extends StatelessWidget {
  final JourneyData d;
  const AiFeedbackCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) => _AutoRefresh(
    d: d,
    child: ListenableBuilder(
      listenable: Listenable.merge([
        AiFeedbackStore.instance,
        CharacterStore.instance,
      ]),
      builder: (context, _) {
        final store = AiFeedbackStore.instance;
        final fb = store.current;
        final loading = store.loading;
        final mentor = CharacterStore.instance.mentor;
        final risk = CharacterStore.instance.risk;
        return AppCard(
          onTap: () => AppNav.push(Routes.feedback),
          border: AppColors.primary.al(0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: risk.color.al(0.6), width: 2),
                    ),
                    child: CharacterAvatar(
                      config: mentor,
                      risk: risk,
                      size: 44,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Feedback dari ${mentor.name}',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                        Text(
                          loading && fb == null
                              ? 'Menganalisis keuanganmu…'
                              : (fb?.headline ?? 'Siapkan feedback personal'),
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _AiBadge(fb?.fromAi == true, loading),
                ],
              ),
              if (fb != null) ...[
                const SizedBox(height: 8),
                Text(
                  fb.summary,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                if (fb.actions.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.al(0.08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Text('🎯', style: TextStyle(fontSize: 16)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                fb.actions.first.title,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (fb.actions.first.impact.trim().isNotEmpty)
                                Text(
                                  fb.actions.first.impact,
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    ),
  );
}

class _AiBadge extends StatelessWidget {
  final bool fromAi;
  final bool loading;
  const _AiBadge(this.fromAi, this.loading);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: fromAi ? AppColors.primary.al(0.12) : AppColors.fill,
      borderRadius: BorderRadius.circular(40),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (loading)
          SizedBox(
            width: 10,
            height: 10,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: AppColors.primary,
            ),
          )
        else
          Icon(
            Icons.auto_awesome_rounded,
            color: fromAi ? AppColors.primary : AppColors.textMuted,
            size: 12,
          ),
        const SizedBox(width: 4),
        Text(
          fromAi ? 'AI' : 'Analisis',
          style: TextStyle(
            color: fromAi ? AppColors.primary : AppColors.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

/// Full analysis: diagnosis, strengths, risks, prioritised actions (tickable), weekly focus.
class FeedbackScreen extends StatelessWidget {
  const FeedbackScreen({super.key});

  @override
  Widget build(BuildContext context) => JourneyBuilder(
    builder: (context, d, reload) => _AutoRefresh(
      d: d,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          AiFeedbackStore.instance,
          CharacterStore.instance,
        ]),
        builder: (context, _) => _FeedbackBody(d: d),
      ),
    ),
  );
}

class _FeedbackBody extends StatefulWidget {
  final JourneyData d;
  const _FeedbackBody({required this.d});
  @override
  State<_FeedbackBody> createState() => _FeedbackBodyState();
}

class _FeedbackBodyState extends State<_FeedbackBody> {
  final Set<int> _closed = {};

  @override
  Widget build(BuildContext context) {
    final store = AiFeedbackStore.instance;
    final fb = store.current;
    final loading = store.loading;
    final mentor = CharacterStore.instance.mentor;
    final risk = CharacterStore.instance.risk;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppTopBar(
        'AI Feedback',
        onBack: () => AppNav.popOr(Routes.dashboard),
        actions: [
          IconButton(
            tooltip: 'Perbarui',
            onPressed: loading
                ? null
                : () async {
                    final answers = await loadAssessmentAnswers();
                    await store.refresh(
                      widget.d,
                      mentor,
                      risk,
                      answers,
                      force: true,
                    );
                  },
            icon: Icon(Icons.refresh_rounded, color: AppColors.primary),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: risk.color.al(0.6), width: 2),
                  ),
                  child: CharacterAvatar(config: mentor, risk: risk, size: 64),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mentor.name,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        fb == null
                            ? 'Belum ada analisis'
                            : 'Dianalisis ${Dates.sameDay(fb.date, Dates.today()) ? 'hari ini' : Dates.iso(fb.date)}',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 4),
                      RiskBadge(risk),
                    ],
                  ),
                ),
                _AiBadge(fb?.fromAi == true, loading),
              ],
            ),
            const SizedBox(height: 14),
            if (fb == null)
              AppCard(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                ),
              )
            else ...[
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fb.headline,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      fb.summary,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              if (fb.strengths.isNotEmpty) ...[
                const SizedBox(height: 12),
                _BulletCard(
                  'Yang sudah bagus',
                  '✅',
                  fb.strengths,
                  AppColors.xpGreen,
                ),
              ],
              if (fb.risks.isNotEmpty) ...[
                const SizedBox(height: 12),
                _BulletCard(
                  'Perlu diwaspadai',
                  '⚠️',
                  fb.risks,
                  AppColors.warning,
                ),
              ],
              const SizedBox(height: 12),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CardTitle(
                      'Langkah prioritas',
                      trailing: '+10 XP / langkah',
                      trailingColor: AppColors.primary,
                    ),
                    for (var i = 0; i < fb.actions.length; i++)
                      _actionTile(fb, i, mentor),
                  ],
                ),
              ),
              if (fb.focus.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                AppCard(
                  border: AppColors.primary.al(0.35),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const CardTitle('Fokus minggu ini'),
                      const SizedBox(height: 4),
                      Text(
                        '🔭 ${fb.focus}',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (fb.encouragement.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '“${fb.encouragement}”',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TonalButton(
                'Diskusikan dengan AI Coach',
                onPressed: () => AppNav.push(Routes.coach),
              ),
              const SizedBox(height: 12),
              Text(
                '${fb.fromAi ? 'Dibuat AI dari data transaksi, tujuan, budget & riwayat saranmu. ' : 'AI sedang tidak tersedia — ini analisis otomatis dari datamu. '}Bukan nasihat keuangan profesional dan bukan rekomendasi investasi.',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actionTile(AiFeedback f, int i, CharacterConfig mentor) {
    final a = f.actions[i];
    final done = AiFeedbackStore.instance.isDone(a);
    final open = i == 0 ? !_closed.contains(i) : _closed.contains(i);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(
          () => open
              ? (i == 0 ? _closed.add(i) : _closed.remove(i))
              : (i == 0 ? _closed.remove(i) : _closed.add(i)),
        ),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: done ? AppColors.xpGreen.al(0.06) : AppColors.fill.al(0.5),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: done ? AppColors.xpGreen.al(0.4) : AppColors.cardBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        color: AppColors.onPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      a.title,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: done ? AppColors.xpGreen : AppColors.textMuted,
                    size: 20,
                  ),
                ],
              ),
              if (open)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.detail,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                      if (a.impact.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '📈 ${a.impact}',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      if (!done) ...[
                        const SizedBox(height: 8),
                        SmallAction(
                          'Sudah saya lakukan',
                          onTap: () async {
                            AiFeedbackStore.instance.markDone(a);
                            if (await JourneyStore.claim(
                              'feedback:${Dates.iso(f.date)}:${a.title.hashCode}',
                              10,
                            )) {
                              Snack.show(
                                'Mantap! +10 XP · ${mentor.name} akan menyesuaikan saran berikutnya',
                              );
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BulletCard extends StatelessWidget {
  final String title;
  final String bullet;
  final List<String> items;
  final Color color;
  const _BulletCard(this.title, this.bullet, this.items, this.color);

  @override
  Widget build(BuildContext context) => AppCard(
    border: color.al(0.3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        for (final it in items)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(bullet, style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    it,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

// ── Personal review (AI) ───────────────────────────────────────────────────

/// Prompt for the guided personal review: built only from the month summary the user already sees plus coach context.
String personalReviewPrompt(MonthlyReview r, String context) {
  final s = r.summary;
  final facts = jsonEncode({
    'month': r.month.toString(),
    'income': s.income.round(),
    'expense': s.expense.round(),
    'left': s.saved.round(),
    'savingRatePercent': s.savingRate == null
        ? null
        : (s.savingRate! * 10).round() / 10.0,
    'previousMonthExpense': r.previous.expense.round(),
    'netWorthChange': r.netWorthChange?.round(),
    'healthScoreChange': r.healthChange,
    'wins': r.wins,
    'problems': r.problems,
    'nextGoals': r.nextGoals,
  });
  return '''
Kamu adalah pendamping keuangan di aplikasi "kavushion". Tulis tinjauan pribadi untuk bulan ini dalam Bahasa Indonesia yang hangat dan jujur (sapa dengan "kamu").
Format: (1) satu paragraf pendek yang mengakui usaha nyata user dari data, (2) satu pola yang paling layak diperhatikan, (3) tepat 2 langkah kecil untuk bulan depan.
Aturan:
- Gunakan HANYA data di bawah. Sebut angka Rupiah nyata. Jangan mengarang angka, tren, atau perbandingan yang tidak ada.
- Maksimal 170 kata. Jangan menghakimi atau membuat user merasa bersalah.
- Jangan menjanjikan penghematan atau hasil tertentu. Jangan merekomendasikan produk/aset investasi, kripto, atau trading.
- Kamu bukan penasihat keuangan berlisensi.
Ringkasan bulan (JSON): $facts
Konteks lebih luas (JSON): $context
''';
}

/// Optional AI-written reading of the month. It spends the same shared daily AI allowance as the coach;
/// the review itself stays complete without it.
class PersonalReviewCard extends StatefulWidget {
  final JourneyData d;
  final MonthlyReview r;
  const PersonalReviewCard({super.key, required this.d, required this.r});
  @override
  State<PersonalReviewCard> createState() => _PersonalReviewCardState();
}

class _PersonalReviewCardState extends State<PersonalReviewCard> {
  bool _loading = false;
  String? _text;
  String? _note;
  bool _exhausted = false;

  @override
  void didUpdateWidget(covariant PersonalReviewCard old) {
    super.didUpdateWidget(old);
    if (old.r.month != widget.r.month) {
      _loading = false;
      _text = null;
      _note = null;
      _exhausted = false;
    }
  }

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _note = null;
      _exhausted = false;
    });
    try {
      final t = (await AiClient.complete(
        personalReviewPrompt(widget.r, coachContext(widget.d)),
      )).trim();
      _text = t.isEmpty ? null : t;
      if (_text == null)
        _note = 'AI tidak memberi jawaban. Review di atas tetap berlaku.';
    } on AiQuotaExceededException {
      _exhausted = true;
      _note =
          'Jatah AI hari ini sudah habis dan diperbarui besok. Review di atas tetap lengkap.';
    } catch (e) {
      _note = 'Tinjauan AI belum tersedia. ${friendlyError(e)}.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final hasData = r.summary.income > 0 || r.summary.expense > 0;
    return ValueListenableBuilder<AiQuota?>(
      valueListenable: AiQuotaStore.quota,
      builder: (context, quota, _) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CardTitle('Tinjauan pribadi dengan AI'),
            const SizedBox(height: 6),
            Text(
              'Bacaan singkat atas bulan ini dari datamu sendiri, dengan satu pola dan dua langkah kecil. Memakai jatah AI harianmu${quota == null ? '' : ' (sisa ${quota.remaining} dari ${quota.limit})'}.',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            if (_text != null) ...[
              const SizedBox(height: 8),
              Text(
                _text!,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              Text(
                'Dibuat AI dari datamu; bukan nasihat keuangan profesional.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
            ],
            if (_note != null) ...[
              const SizedBox(height: 8),
              Text(
                _note!,
                style: TextStyle(
                  color: AppColors.warning,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
            if (_exhausted)
              AppTextButton(
                'Lihat jatah AI',
                onPressed: () => AppNav.push(Routes.membership),
                fontSize: 13,
              ),
            const SizedBox(height: 8),
            TonalButton(
              _loading
                  ? 'Menyusun…'
                  : (!hasData
                        ? 'Belum ada transaksi bulan ini'
                        : (_text != null
                              ? 'Buat ulang'
                              : '✨ Buat tinjauan pribadi')),
              enabled: hasData && !_loading,
              onPressed: _generate,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Monthly review ─────────────────────────────────────────────────────────

class MonthlyReviewScreen extends StatefulWidget {
  const MonthlyReviewScreen({super.key});
  @override
  State<MonthlyReviewScreen> createState() => _MonthlyReviewScreenState();
}

class _MonthlyReviewScreenState extends State<MonthlyReviewScreen> {
  YearMonth _month = YearMonth.now().minusMonths(1);
  bool _invite = false;

  @override
  Widget build(BuildContext context) => JourneyBuilder(
    builder: (context, d, _) {
      final r = monthlyReview(d.txs, d.state, _month);
      final key = 'review:$_month';
      final claimed = d.state.claimed.contains(key);
      final now = YearMonth.now();
      final canNext = _month.compareTo(now) < 0;
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppTopBar(
          'Review Bulanan',
          onBack: () => AppNav.popOr(Routes.stats),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Bulan sebelumnya',
                    onPressed: () =>
                        setState(() => _month = _month.minusMonths(1)),
                    icon: Icon(
                      Icons.chevron_left_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      Dates.id(_month.atDay(1), 'MMMM yyyy'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Bulan berikutnya',
                    onPressed: canNext
                        ? () => setState(() => _month = _month.plusMonths(1))
                        : null,
                    icon: Icon(
                      Icons.chevron_right_rounded,
                      color: canNext ? AppColors.primary : AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              if (d.loading)
                Padding(
                  padding: const EdgeInsets.all(40),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                )
              else ...[
                const SizedBox(height: 8),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const CardTitle('Your Month'),
                      const SizedBox(height: 10),
                      _ReviewLine('Pemasukan', money(r.summary.income)),
                      _ReviewLine('Pengeluaran', money(r.summary.expense)),
                      _ReviewLine('Tersisa', money(r.summary.saved)),
                      _ReviewLine(
                        'Saving rate',
                        r.summary.savingRate == null
                            ? '–'
                            : '${r.summary.savingRate!.toStringAsFixed(1)}%',
                      ),
                      _ReviewLine(
                        'Perubahan net worth',
                        r.netWorthChange == null
                            ? '–'
                            : '${r.netWorthChange! >= 0 ? '+' : '−'}${money(r.netWorthChange!.abs())}',
                      ),
                      _ReviewLine(
                        'Perubahan health score',
                        r.healthChange == null
                            ? '–'
                            : '${r.healthChange! >= 0 ? '+' : ''}${r.healthChange} poin',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _ReviewList('Your Wins', '✅', r.wins, AppColors.xpGreen),
                if (r.problems.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _ReviewList(
                    'Your Problems',
                    '⚠️',
                    r.problems,
                    AppColors.warning,
                  ),
                ],
                const SizedBox(height: 12),
                _ReviewList(
                  'Bulan Depan',
                  '🎯',
                  r.nextGoals,
                  AppColors.primary,
                ),
                const SizedBox(height: 12),
                TonalButton(
                  '✨ Analisis AI mendalam',
                  onPressed: () => AppNav.push(Routes.feedback),
                ),
                const SizedBox(height: 12),
                PersonalReviewCard(d: d, r: r),
                const SizedBox(height: 12),
                if (canNext)
                  PrimaryButton(
                    claimed
                        ? 'Review selesai ✓'
                        : 'Selesai review · +${Xp.monthlyReview} XP',
                    enabled: !claimed,
                    onPressed: () async {
                      // Only a really completed review (the XP claim went through) can lead to the gentle invitation.
                      if (await JourneyStore.claim(key, Xp.monthlyReview)) {
                        Snack.show(
                          'Review $_month selesai · +${Xp.monthlyReview} XP',
                        );
                        final inv = await InvitationStore.offerAfterReview();
                        if (mounted) setState(() => _invite = inv);
                      }
                    },
                  ),
                if (_invite) ...[
                  const SizedBox(height: 12),
                  PendampingInviteCard(
                    onOpen: () {
                      setState(() => _invite = false);
                      AppNav.push(Routes.membership);
                    },
                    onDismiss: () => setState(() => _invite = false),
                  ),
                ],
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _ReviewLine extends StatelessWidget {
  final String label;
  final String value;
  const _ReviewLine(this.label, this.value);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _ReviewList extends StatelessWidget {
  final String title;
  final String bullet;
  final List<String> items;
  final Color color;
  const _ReviewList(this.title, this.bullet, this.items, this.color);

  @override
  Widget build(BuildContext context) => AppCard(
    border: color.al(0.35),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        for (final it in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(bullet, style: const TextStyle(fontSize: 13)),
                Expanded(
                  child: Text(
                    '  $it',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Home/Progress card shown in the first days of a month until the review is done.
class ReviewPromptCard extends StatelessWidget {
  final JourneyData d;
  const ReviewPromptCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final month = pendingReviewMonth(d.state, d.txs);
    if (month == null) return const SizedBox.shrink();
    return AppCard(
      onTap: () => AppNav.push(Routes.review),
      border: AppColors.primary.al(0.45),
      child: Row(
        children: [
          const Text('🗓️', style: TextStyle(fontSize: 24)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Review ${Dates.id(month.atDay(1), 'MMMM')} siap',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Lihat wins, masalah, dan target bulan ini · +${Xp.monthlyReview} XP',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}

// ── AI Financial Coach ─────────────────────────────────────────────────────

class _ChatMessage {
  final bool fromUser;
  final String text;
  const _ChatMessage(this.fromUser, this.text);
}

/// Client-side guard for the AI endpoint: spacing between calls. The daily allowance is enforced by the server.
class _CoachLimiter {
  static const _key = 'coach_calls_v1';
  static const _minGapMs = 6000;

  static String? check() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final today = Dates.iso(Dates.today());
    final calls = (Prefs.getStringList(_key) ?? const <String>[])
        .where((e) => e.startsWith(today))
        .toList();
    final last = calls.isEmpty
        ? 0
        : (int.tryParse(calls.last.substring(calls.last.indexOf('|') + 1)) ??
              0);
    if (now - last < _minGapMs)
      return 'Tunggu beberapa detik sebelum bertanya lagi.';
    Prefs.setStringList(_key, [...calls, '$today|$now']);
    return null;
  }
}

const _suggestions = [
  'Kenapa bulan ini aku boros?',
  'Gimana supaya bisa nabung lebih banyak?',
  'Kapan aku bisa financial freedom?',
  'Utang mana yang sebaiknya dilunasi dulu?',
];

String _localAnswer(String question, JourneyData d) {
  final q = question.toLowerCase();
  if (q.contains('boros') || q.contains('habis') || q.contains('pengeluaran'))
    return explainSpending(d.txs);
  if (q.contains('nabung') || q.contains('tabung') || q.contains('saving'))
    return saveMorePlan(d.txs);
  if (q.contains('freedom') || q.contains('bebas finansial')) {
    return d.state.profile.setupDone
        ? 'Target financial freedom kamu ${money(d.plan.target)}, posisi saat ini ${money(d.plan.current)} (${(d.plan.progress * 100).toInt()}%). Dengan pola sekarang: ${d.plan.yearsLabel}.'
        : 'Isi profil Financial Freedom di tab Goals dulu supaya target dan estimasi waktunya bisa dihitung.';
  }
  if (q.contains('utang') || q.contains('hutang')) {
    Debt? top;
    for (final x in d.state.debts.where((x) => !x.paidOff)) {
      if (top == null || x.interest > top.interest) top = x;
    }
    if (top == null)
      return 'Belum ada utang aktif yang tercatat. Tambahkan di tab Goals → Utang.';
    return 'Secara umum, melunasi utang berbunga tertinggi lebih dulu (metode avalanche) menghemat bunga paling banyak. Dari datamu, itu ${top.name} (${top.interest.toStringAsFixed(1)}%/th, sisa ${money(top.remaining)}). Tetap bayar minimum utang lainnya.';
  }
  return '${explainSpending(d.txs)}\n\n${saveMorePlan(d.txs)}';
}

String _coachPrompt(String question, String context, String local) =>
    '''
Kamu adalah AI Financial Coach di aplikasi personal finance "kavushion". Jawab dalam Bahasa Indonesia yang santai tapi profesional (sapa user dengan "kamu").
Aturan:
- Gunakan HANYA data JSON di bawah. Sebut angka nyata (Rupiah) dan bandingkan dengan bulan sebelumnya bila relevan. Jangan mengarang data.
- Maksimal 120 kata, beri 1–3 langkah konkret yang realistis.
- Jangan merekomendasikan produk/aset investasi tertentu, leverage, kripto, atau trading spesifik. Jangan menjanjikan hasil.
- Kamu bukan penasihat keuangan berlisensi.
Data user (JSON): $context
Analisis otomatis: $local
Pertanyaan: $question
''';

class CoachScreen extends StatefulWidget {
  const CoachScreen({super.key});
  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> {
  final List<_ChatMessage> _messages = [];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _thinking = false;
  JourneyData? _d;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollDown() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients)
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
  });

  Future<void> _ask(String question) async {
    final q = question.trim();
    final d = _d;
    if (q.isEmpty || _thinking || d == null) return;
    setState(() {
      _input.clear();
      _messages.add(_ChatMessage(true, q));
      _thinking = true;
    });
    _scrollDown();
    final local = _localAnswer(q, d);
    final blocked = _CoachLimiter.check();
    String answer;
    if (blocked != null) {
      answer = '$local\n\n($blocked)';
    } else {
      try {
        final r = (await AiClient.complete(
          _coachPrompt(q, coachContext(d), local),
        )).trim();
        answer = r.isEmpty ? local : r;
      } on AiQuotaExceededException {
        answer =
            '$local\n\n(Jatah AI hari ini sudah habis dan diperbarui besok. Analisis cepat dari datamu tetap tersedia.)';
      } catch (_) {
        // No API key / network: the data-based analysis still answers.
        answer = local;
      }
    }
    if (!mounted) return;
    setState(() {
      _messages.add(_ChatMessage(false, answer));
      _thinking = false;
    });
    _scrollDown();
  }

  @override
  Widget build(BuildContext context) => JourneyBuilder(
    builder: (context, d, _) {
      _d = d;
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppTopBar(
          'Coach Keuangan AI',
          onBack: () => AppNav.popOr(Routes.dashboard),
        ),
        body: Column(
          children: [
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.fill,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Insight dari data transaksimu sendiri. AI bukan penasihat keuangan profesional dan tidak memberi rekomendasi investasi spesifik.',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                children: [
                  if (_messages.isEmpty) ...[
                    Column(
                      children: [
                        const Text('🧭', style: TextStyle(fontSize: 40)),
                        Text(
                          'Tanya apa saja soal keuanganmu',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Coach membaca pemasukan, pengeluaran, budget, tujuan, dan utangmu.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    InsightsCard(d, max: 6),
                  ],
                  for (final m in _messages)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _Bubble(m),
                    ),
                  if (_thinking)
                    const _Bubble(
                      _ChatMessage(false, 'Menganalisis data kamu…'),
                    ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final s in _suggestions)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(50),
                        onTap: () => _ask(s),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(50),
                            border: Border.all(
                              color: AppColors.primary.al(0.4),
                              width: 1.2,
                            ),
                          ),
                          child: Text(
                            s,
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _input,
                        hint: 'Tulis pertanyaan…',
                        imeAction: TextInputAction.send,
                        maxLength: 300,
                        onSubmitted: () => _ask(_input.text),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: AppColors.primary,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _thinking ? null : () => _ask(_input.text),
                        child: SizedBox(
                          width: 50,
                          height: 50,
                          child: Icon(
                            Icons.send_rounded,
                            color: AppColors.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Bubble extends StatelessWidget {
  final _ChatMessage m;
  const _Bubble(this.m);

  @override
  Widget build(BuildContext context) => Align(
    alignment: m.fromUser ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 300),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: m.fromUser ? AppColors.primary : AppColors.card,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(m.fromUser ? 18 : 4),
          bottomRight: Radius.circular(m.fromUser ? 4 : 18),
        ),
        border: m.fromUser ? null : Border.all(color: AppColors.cardBorder),
      ),
      child: Text(
        m.text,
        style: TextStyle(
          color: m.fromUser ? AppColors.onPrimary : AppColors.textPrimary,
          fontSize: 13,
          height: 1.45,
        ),
      ),
    ),
  );
}

// ── Catch-up / weekly summary ──────────────────────────────────────────────

/// Pulse for the current journey data, plus the number of inbox items waiting.
Pulse pulseFor(JourneyData d) {
  final pending = InboxStore.instance.pendingOnly;
  return pulse(
    d.txs,
    WalletStore.instance.state.pockets,
    d.state.checkIns,
    pending,
    (p) => WalletStore.instance.getPocketBalance(p.id, d.txs),
  );
}

/// Shown only after a gap or with a backlog. Neutral tone: no guilt, no lost-streak messaging.
class CatchUpCard extends StatefulWidget {
  final JourneyData d;
  const CatchUpCard(this.d, {super.key});
  @override
  State<CatchUpCard> createState() => _CatchUpCardState();
}

class _CatchUpCardState extends State<CatchUpCard> {
  @override
  void initState() {
    super.initState();
    InboxStore.instance.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: InboxStore.instance,
    builder: (context, _) {
      final d = widget.d;
      final p = pulseFor(d);
      final dismissKey = 'catchup:${Dates.iso(Dates.today())}';
      if (!needsCatchUp(p) || d.state.claimed.contains('dismiss:$dismissKey'))
        return const SizedBox.shrink();
      final steps = catchUpSteps(p.inboxPending, p.unrecordedDays.length);
      final bits = [
        if (p.inboxPending > 0) '${p.inboxPending} transaksi menunggu di Inbox',
        if (p.unrecordedDays.isNotEmpty)
          '${p.unrecordedDays.length} hari belum dicek',
      ];
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppCard(
          border: AppColors.primary.al(0.45),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '👋 Selamat datang kembali',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${bits.isEmpty ? 'Yuk rapikan catatan yang tertinggal' : bits.join(' · ')}. Bisa diselesaikan dalam $steps langkah kecil.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: PrimaryButton(
                      'Mulai pelan-pelan',
                      height: 44,
                      onPressed: () => AppNav.push(Routes.catchUp),
                    ),
                  ),
                  TextButton(
                    onPressed: () => JourneyStore.dismiss(dismissKey),
                    child: Text(
                      'Nanti',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Catch-up Mode: import → review in small batches → confirm empty days. Everything can wait.
class CatchUpScreen extends StatefulWidget {
  const CatchUpScreen({super.key});
  @override
  State<CatchUpScreen> createState() => _CatchUpScreenState();
}

class _CatchUpScreenState extends State<CatchUpScreen> {
  @override
  void initState() {
    super.initState();
    InboxStore.instance.load();
  }

  @override
  Widget build(BuildContext context) => JourneyBuilder(
    builder: (context, d, _) => ListenableBuilder(
      listenable: InboxStore.instance,
      builder: (context, _) {
        final p = pulseFor(d);
        final today = Dates.today();
        final days = [for (var i = 1; i <= 14; i++) Dates.addDays(today, -i)]
            .where(
              (day) =>
                  !d.txs.any((t) => t.date == day) &&
                  !d.state.checkIns.contains(day),
            )
            .toList();
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppTopBar(
            'Catch-up',
            onBack: () => AppNav.popOr(Routes.dashboard),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tidak apa-apa ada jeda. Kita rapikan sedikit demi sedikit — yang ragu boleh ditunda.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 14),
                _StepCard(
                  '1',
                  'Impor mutasi atau struk',
                  'Opsional — CSV, Excel, PDF, foto. Transaksi masuk ke tanggal aslinya.',
                  false,
                  [
                    TonalButton(
                      'Impor',
                      onPressed: () => AppNav.push(Routes.importer),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _StepCard(
                  '2',
                  'Review Inbox',
                  p.inboxPending == 0
                      ? 'Tidak ada yang menunggu ✨'
                      : '${p.inboxPending} transaksi · 10 per langkah',
                  p.inboxPending == 0,
                  [
                    if (p.inboxPending > 0)
                      TonalButton(
                        'Review 10 berikutnya',
                        onPressed: () => AppNav.push(Routes.catchUpReview),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                _StepCard(
                  '3',
                  'Cek hari yang kosong',
                  days.isEmpty
                      ? 'Semua hari 2 minggu terakhir sudah tercatat atau dicek ✨'
                      : '${days.length} hari tanpa catatan. Pilih "Tidak ada transaksi" atau catat.',
                  days.isEmpty,
                  [
                    for (final day in days.take(7))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                Dates.id(day, 'EEE, d MMM'),
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                JourneyStore.checkIn(day);
                                Snack.show(
                                  '${Dates.id(day, 'd MMM')} ditandai: tidak ada transaksi',
                                );
                              },
                              child: Text(
                                'Tidak ada',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  AppNav.push(Routes.addTransaction),
                              child: Text(
                                'Catat',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (days.length > 7)
                      Text(
                        '+${days.length - 7} hari lagi — selesaikan yang di atas dulu.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (p.inboxPending == 0 && days.isEmpty)
                  AppCard(
                    border: AppColors.xpGreen.al(0.4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '✅ Catatanmu sudah rapi lagi',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Angka di dashboard sekarang jauh lebih bisa dipercaya.',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        PrimaryButton(
                          'Kembali ke Beranda',
                          height: 44,
                          onPressed: () => AppNav.go(Routes.dashboard),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _StepCard extends StatelessWidget {
  final String n;
  final String title;
  final String subtitle;
  final bool done;
  final List<Widget> children;
  const _StepCard(this.n, this.title, this.subtitle, this.done, this.children);

  @override
  Widget build(BuildContext context) => AppCard(
    border: done ? AppColors.xpGreen.al(0.4) : AppColors.cardBorder,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: done ? AppColors.xpGreen : AppColors.primary,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Text(
                done ? '✓' : n,
                style: TextStyle(
                  color: AppColors.onPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (children.isNotEmpty) ...[const SizedBox(height: 8), ...children],
      ],
    ),
  );
}

/// Weekly summary the "review this week" quest points to; acknowledging it is the rewarded action.
class WeeklySummaryScreen extends StatefulWidget {
  const WeeklySummaryScreen({super.key});
  @override
  State<WeeklySummaryScreen> createState() => _WeeklySummaryScreenState();
}

class _WeeklySummaryScreenState extends State<WeeklySummaryScreen> {
  bool _invite = false;

  @override
  Widget build(BuildContext context) => JourneyBuilder(
    builder: (context, d, _) {
      final today = Dates.today();
      final start = Dates.addDays(today, -(today.weekday - 1));
      final prevStart = Dates.addDays(start, -7);
      List<TransactionModel> week(DateTime from, DateTime to) => d.txs
          .where(
            (t) =>
                !t.date.isBefore(from) && !t.date.isAfter(to) && !t.isTransfer,
          )
          .toList();
      final now = week(start, today);
      final prev = week(prevStart, Dates.addDays(prevStart, today.weekday - 1));
      double out(List<TransactionModel> l) =>
          l
              .where((t) => t.type == 'expense')
              .fold(0.0, (a, t) => a + t.amount) -
          l.where((t) => t.isRefund).fold(0.0, (a, t) => a + t.amount);
      final totals = <String, double>{};
      for (final t in now.where((t) => t.type == 'expense')) {
        totals[t.category ?? 'Lainnya'] =
            (totals[t.category ?? 'Lainnya'] ?? 0) + t.amount;
      }
      final top =
          (totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
              .take(3)
              .toList();
      var covered = 0;
      for (var day = start; !day.isAfter(today); day = Dates.addDays(day, 1)) {
        if (d.txs.any((t) => t.date == day) || d.state.checkIns.contains(day))
          covered++;
      }
      final key = 'weekly:${Dates.iso(start)}:summary';
      final claimed = d.state.claimed.contains(key);
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppTopBar(
          'Ringkasan minggu ini',
          onBack: () => AppNav.popOr(Routes.stats),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${Dates.id(start, 'd MMM')} – ${Dates.id(today, 'd MMM')}',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Keluar ${money(out(now))}',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Periode sama minggu lalu: ${money(out(prev))}',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      'Masuk ${money(now.where((t) => t.type == 'income' && !t.isRefund).fold(0.0, (a, t) => a + t.amount))}',
                      style: TextStyle(color: AppColors.xpGreen, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Hari tercatat/dicek: $covered dari ${today.weekday}',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (top.isNotEmpty) ...[
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pengeluaran terbesar',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      for (final e in top)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  e.key,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Text(
                                money(e.value),
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                claimed ? 'Sudah ditinjau ✓' : 'Sudah saya tinjau · +40 XP',
                enabled: !claimed,
                onPressed: () async {
                  // Only a really completed review (the XP claim went through) can lead to the gentle invitation.
                  if (await JourneyStore.claim(key, 40)) {
                    Snack.show('📚 +40 XP Wawasan');
                    final inv = await InvitationStore.offerAfterReview();
                    if (mounted) setState(() => _invite = inv);
                  }
                },
              ),
              if (_invite) ...[
                const SizedBox(height: 12),
                PendampingInviteCard(
                  onOpen: () {
                    setState(() => _invite = false);
                    AppNav.push(Routes.membership);
                  },
                  onDismiss: () => setState(() => _invite = false),
                ),
              ],
              if (!d.txs.any((t) => !t.date.isBefore(start))) ...[
                const SizedBox(height: 8),
                Text(
                  'Belum ada catatan minggu ini, jadi ringkasan ini belum menggambarkan kondisi sebenarnya.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
