import 'package:flutter/material.dart';

import '../../core/constants/rank_config.dart';
import '../../core/nav/nav.dart';
import '../../core/services/supa.dart';
import '../../core/ui/choices.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../../core/util/json.dart';
import '../auth/auth_store.dart';
import '../finance/finance_repository.dart';
import '../finance/personal_plan.dart';
import 'lesson_quiz.dart';

/// Learning & server-validated finance missions.
class LearningScreen extends StatefulWidget {
  const LearningScreen({super.key});
  @override
  State<LearningScreen> createState() => _LearningScreenState();
}

class _LearningScreenState extends State<LearningScreen> {
  bool _busy = false;
  String? _message;
  List<Json> _events = const [];
  PersonalPlan? _plan;
  final Map<String, QuizOption> _picked = {};
  final Set<String> _doneNow = {};

  @override
  void initState() {
    super.initState();
    _load();
    _loadPlan();
  }

  Future<void> _load() async {
    try {
      final user = Supa.client.auth.currentUser?.id;
      if (user == null) throw StateError('no user');
      final rows = await Supa.client
          .from('finance_reward_events')
          .select()
          .eq('user_id', user)
          .order('created_at', ascending: false)
          .limit(500);
      if (mounted) setState(() => _events = jsonObjects(rows));
    } catch (_) {
      if (mounted)
        setState(
          () => _message =
              'Riwayat belum tersedia. Periksa koneksi/migrasi backend.',
        );
    }
  }

  // Personalization is optional: without answers lessons keep their order.
  Future<void> _loadPlan() async {
    try {
      final r = FinanceRepository.forCurrentUser();
      await r.load();
      if (r.data.riskProfile != null && mounted)
        setState(
          () => _plan = PersonalPlan.fromAnswers(r.data.answers, Dates.today()),
        );
    } catch (_) {}
  }

  /// [answer] is the server payload; for lessons it comes from [LessonQuiz.payloadFor], never from a wrong option.
  Future<void> _complete(
    String id,
    bool? answer, {
    VoidCallback? onSaved,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await Supa.client.rpc(
        'complete_finance_activity',
        params: {'p_activity': id, 'p_answer': answer},
      );
      final award = num.tryParse('$res'.trim())?.toInt() ?? 0;
      onSaved?.call();
      await _load();
      await AuthStore.instance.refreshStats();
      _message = award == 0
          ? 'Sudah tercatat; tidak ada XP ganda.'
          : 'Tersimpan: $award XP.';
    } catch (_) {
      _message = 'Belum tersimpan. Tidak ada reward final; coba lagi.';
    }
    if (mounted) setState(() => _busy = false);
  }

  void _answer(Lesson lesson, QuizOption option) {
    if (_busy) return;
    setState(() {
      _picked[lesson.id] = option;
      _message = null;
    });
    final payload = LessonQuiz.payloadFor(option);
    if (payload != null)
      _complete(lesson.id, payload, onSaved: () => _doneNow.add(lesson.id));
  }

  @override
  Widget build(BuildContext context) {
    final order = _plan?.lessonOrder ?? const <String>[];
    int pos(Lesson l) {
      final i = order.indexOf(l.id);
      return i == -1 ? order.length : i;
    }

    final ordered = [...lessons]..sort((a, b) => pos(a).compareTo(pos(b)));
    final completed = {
      ...LessonQuiz.completedIds(_events.map((e) => e.str('reason'))),
      ..._doneNow,
    };
    // Canonical XP: the same user_stats total and ladder the rest of the app shows.
    final xp = AuthStore.current.stats?.totalXp ?? 0;
    final rank = RankConfig.getRankInfo(xp);
    final nextRank = RankConfig.getNextRank(xp);
    final topics = _plan?.topics ?? const <InvestTopic>[];
    TextStyle sec([double s = 14]) =>
        TextStyle(color: AppColors.textSecondary, fontSize: s);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppTopBar(
        'Belajar & misi finansial',
        onBack: AppNav.canPop ? AppNav.pop : null,
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Misi bermakna, bukan banyaknya belanja. Jawaban salah tidak mengurangi XP dan boleh dicoba lagi. Reward hanya sekali per materi; nilai XP ditetapkan server.',
            style: sec(),
          ),
          const SizedBox(height: 8),
          AppCard(
            radius: 12,
            noBorder: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${rank.emoji} Rank kebiasaan: ${rank.name}',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                AppProgressBar(
                  progress: RankConfig.getProgressToNextRank(xp),
                  height: 7,
                ),
                const SizedBox(height: 6),
                Text(
                  nextRank == null
                      ? '$xp XP • rank tertinggi tercapai'
                      : '$xp XP • ${RankConfig.getXpToNextRank(xp)} XP lagi ke ${nextRank.name}',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                Text(
                  'Rank ini menilai kebiasaan dan belajarmu, bukan kondisi keuanganmu. Capaian keuangan nyata (dana darurat, bebas utang, dll.) ada di Perjalanan.',
                  style: sec(12),
                ),
              ],
            ),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _message!,
                style: TextStyle(color: AppColors.primaryLight),
              ),
            ),
          for (final lesson in ordered)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _lessonCard(
                lesson,
                completed.contains(lesson.id),
                order.contains(lesson.id),
              ),
            ),
          if (topics.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Topik pilihanmu',
              style: TextStyle(fontSize: 20, color: AppColors.textPrimary),
            ),
            Text(
              'Pengenalan singkat sesuai yang kamu centang. Ini materi belajar, bukan rekomendasi produk.',
              style: sec(),
            ),
            for (final t in topics)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: AppCard(
                  radius: 12,
                  noBorder: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.title,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 17,
                        ),
                      ),
                      Text(t.body, style: sec(13)),
                    ],
                  ),
                ),
              ),
          ],
          const SizedBox(height: 8),
          Text(
            'Review harian: periksa catatan hari ini. Bila tidak ada transaksi, kamu tetap dapat check-in. Tidak perlu belanja demi streak.',
            style: sec(),
          ),
          const SizedBox(height: 8),
          PrimaryButton(
            'Saya sudah review, termasuk jika tidak ada transaksi',
            fontSize: 15,
            enabled: !_busy,
            onPressed: () => _complete('review', null),
          ),
          const SizedBox(height: 8),
          Text(
            'Review mingguan: bandingkan catatan dengan budget dan tujuanmu. Data kosong bukan bukti tidak ada pengeluaran. Perubahan rencana harus kamu konfirmasi.',
            style: sec(),
          ),
          const SizedBox(height: 8),
          PrimaryButton(
            'Konfirmasi review mingguan',
            fontSize: 15,
            enabled: !_busy,
            onPressed: () => _complete('weekly', null),
          ),
          const SizedBox(height: 8),
          Text(
            'Materi selesai: ${completed.length} dari ${lessons.length}',
            style: TextStyle(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(
            'Riwayat reward (maksimal 500 aktivitas terbaru)',
            style: TextStyle(color: AppColors.textPrimary),
          ),
          for (final e in _events)
            Text(
              '${e.str('reason')} • ${e.int_('xp_delta')} XP • ${e.str('created_at')}',
              style: sec(13),
            ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _lessonCard(Lesson lesson, bool done, bool recommended) {
    final choice = _picked[lesson.id];
    final shown =
        choice ??
        (done ? lesson.options.where((o) => o.correct).firstOrNull : null);
    return AppCard(
      radius: 12,
      noBorder: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (done)
            Text(
              '✅ Selesai',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            )
          else if (recommended)
            Text(
              '⭐ Disarankan untukmu',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          Text(
            lesson.title,
            style: TextStyle(fontSize: 20, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(lesson.body, style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          Text(
            lesson.scenario,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          if (!done)
            for (final o in lesson.options)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: ChoiceCard(
                  o.text,
                  selected: choice == o,
                  onTap: _busy ? null : () => _answer(lesson, o),
                ),
              ),
          if (shown != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${shown.correct ? '✅ Tepat. ' : '❌ Belum tepat. '}${shown.feedback}${shown.correct ? '' : ' Baca lagi penjelasannya lalu coba pilihan lain.'}',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}
