import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/choices.dart';
import '../../core/ui/components.dart';
import '../auth/auth_store.dart';
import '../character/character.dart';
import '../character/character_avatar.dart';
import '../character/character_screens.dart';
import 'assessment.dart';
import 'draft_store.dart';

class _Slide {
  final String title;
  final String body;
  final Widget Function() art;
  const _Slide(this.title, this.body, this.art);
}

final _slides = <_Slide>[
  _Slide(
    'Catat uang tanpa ribet',
    'Pengeluaran, pemasukan dan transfer antar rekening, cukup dua ketukan.',
    _ArtRecords.new,
  ),
  _Slide(
    'Pantau tujuan dan kekayaan bersih',
    'Lihat gambaran utuh keuanganmu dan seberapa dekat kamu ke tujuan.',
    _ArtGoals.new,
  ),
  _Slide(
    'Naik rank dari kebiasaan baik',
    'XP didapat dari mencatat, meninjau dan menabung, bukan dari besar uangmu.',
    _ArtRank.new,
  ),
];

/// The pale lavender disc every welcome illustration sits on.
class _Disc extends StatelessWidget {
  final Widget child;
  const _Disc({required this.child});

  @override
  Widget build(BuildContext context) => Container(
    width: 300,
    height: 300,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColors.primary.al(0.08),
      shape: BoxShape.circle,
    ),
    child: child,
  );
}

class _MiniRow extends StatelessWidget {
  final IconData icon;
  final Color tone;
  final String title;
  final String sub;
  final String amount;
  final Color amountColor;
  const _MiniRow(
    this.icon,
    this.tone,
    this.title,
    this.sub,
    this.amount,
    this.amountColor,
  );

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconBadge(icon, color: tone, size: 40, iconSize: 20, radius: 12),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              sub,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 10),
            ),
          ],
        ),
      ),
      Text(
        amount,
        style: TextStyle(
          color: amountColor,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

/// Slide 1: three sample records in one card.
class _ArtRecords extends StatelessWidget {
  const _ArtRecords();

  @override
  Widget build(BuildContext context) => _Disc(
    child: Container(
      width: 272,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        boxShadow: softShadow(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MiniRow(
            Icons.coffee_outlined,
            AppColors.gold,
            'Makan siang',
            'GoPay',
            '-Rp 35.000',
            AppColors.textPrimary,
          ),
          Divider(height: 18, color: AppColors.cardBorder),
          _MiniRow(
            Icons.south_west_rounded,
            AppColors.xpGreen,
            'Gaji November',
            'BCA',
            '+Rp 6.000.000',
            AppColors.xpGreen,
          ),
          Divider(height: 18, color: AppColors.cardBorder),
          _MiniRow(
            Icons.swap_horiz_rounded,
            AppColors.primary,
            'BCA → GoPay',
            'Transfer',
            'Rp 300.000',
            AppColors.textSecondary,
          ),
        ],
      ),
    ),
  );
}

/// Slide 2: net worth bubble over two goal bars.
class _ArtGoals extends StatelessWidget {
  const _ArtGoals();

  Widget _goal(String name, String pct, double p, Color c) => Container(
    width: 230,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      boxShadow: softShadow(),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              pct,
              style: TextStyle(
                color: c,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        AppProgressBar(progress: p, color: c, track: AppColors.fill, height: 7),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => _Disc(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 130,
          height: 130,
          decoration: BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Kekayaan bersih',
                style: TextStyle(color: Colors.white.al(0.8), fontSize: 10),
              ),
              const SizedBox(height: 2),
              const Text(
                'Rp 13,2 jt',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _goal('Dana darurat', '83%', 0.83, AppColors.xpGreen),
        const SizedBox(height: 8),
        _goal('Liburan Bali', '32%', 0.32, AppColors.primary),
      ],
    ),
  );
}

/// Slide 3: rank badge, XP and a streak.
class _ArtRank extends StatelessWidget {
  const _ArtRank();

  @override
  Widget build(BuildContext context) => _Disc(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 70,
          height: 70,
          decoration: BoxDecoration(
            color: AppColors.gold,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.emoji_events_outlined,
            color: Colors.white,
            size: 36,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Pengatur',
          style: TextStyle(
            color: AppColors.primary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(999),
          ),
          child: const Text(
            '2.340 XP',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          width: 190,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(16),
            boxShadow: softShadow(),
          ),
          child: Row(
            children: [
              Icon(
                Icons.local_fire_department_outlined,
                color: AppColors.gold,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                'Streak 12 hari',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pager = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _start() => AppNav.push(Routes.reason);

  @override
  Widget build(BuildContext context) {
    final last = _page == _slides.length - 1;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Text(
                      'D',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Daily Rank',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => AppNav.push(Routes.onboardingQuestions),
                    child: Text(
                      'Lewati',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pager,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) {
                  final slide = _slides[i];
                  return Column(
                    children: [
                      Expanded(
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: slide.art(),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          children: [
                            Text(
                              slide.title,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              slide.body,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PagerDots(count: _slides.length, current: _page),
                  const SizedBox(height: 16),
                  PrimaryButton(
                    last ? 'Mulai' : 'Lanjut',
                    height: 54,
                    onPressed: () {
                      if (last) {
                        _start();
                      } else {
                        _pager.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                        );
                      }
                    },
                  ),
                  if (last) ...[
                    const SizedBox(height: 12),
                    Pressable(
                      onTap: () => AppNav.push(Routes.login),
                      scale: 0.98,
                      child: Container(
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.cardBorder),
                        ),
                        child: Text(
                          'Saya sudah punya akun',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  final VoidCallback? onComplete;
  const OnboardingScreen({super.key, this.onComplete});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final Map<String, String> _answers = {};
  int _step = 0;
  bool _loaded = false;
  bool _busy = false;
  String? _error;

  /// Follow-up questions depend on the chosen goal.
  List<AssessmentQuestion> get _questions =>
      assessmentQuestions.where((q) => q.isVisible(_answers)).toList();

  @override
  void initState() {
    super.initState();
    final d = DraftStore.load();
    _answers.addAll(d?.answers ?? const {});
    // A finished quiz restarts at question 1 with the old answers ticked, not on the last question.
    _step = (d?.complete == true)
        ? 0
        : (d?.step ?? 0).clamp(0, _questions.length - 1);
    _loaded = true;
  }

  Future<void> _move(int next) async {
    if (_busy) return;
    setState(() => _busy = true);
    final total = _questions.length;
    final done = next >= total;
    if (done) {
      final visible = visibleAnswers(_answers);
      _answers
        ..clear()
        ..addAll(visible);
    }
    try {
      await DraftStore.save(
        Map.of(_answers),
        done ? total : next,
        complete: done,
      );
      _error = null;
      if (done) {
        if (widget.onComplete != null) {
          widget.onComplete!();
        } else {
          AppNav.go(Routes.onboardingResult);
        }
      } else if (mounted) {
        _step = next;
      }
    } catch (_) {
      _error = 'Jawaban belum tersimpan. Coba lagi.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const LoadingBox();
    final questions = _questions;
    final q = questions[_step.clamp(0, questions.length - 1)];
    final chapters = assessmentChapters
        .where((c) => questions.any((x) => x.chapter == c.id))
        .toList();
    final chapterIndex = chapters.indexWhere((c) => c.id == q.chapter);
    final chapter = chapters[chapterIndex];
    final picked = q.selected(_answers[q.id]);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: _busy
                        ? null
                        : () => _step > 0
                              ? _move(_step - 1)
                              : AppNav.popOr(Routes.welcome),
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Expanded(
                    child: _ChapterProgress(
                      chapterIds: chapters.map((c) => c.id).toList(),
                      chapterIndex: chapterIndex,
                      step: _step,
                      questions: questions,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${_step + 1}/${questions.length}',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                '${chapter.emoji}  BAB ${chapterIndex + 1} · ${chapter.title.toUpperCase()}',
                style: TextStyle(
                  color: AppColors.primaryLight,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                q.titleFor(_answers),
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(q.hint, style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 24),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: q.options.length,
                  itemBuilder: (context, i) {
                    final o = q.options[i];
                    return Appear(
                      key: ValueKey('${q.id}:${o.id}'),
                      delayMs: 40 * i,
                      durationMs: 200,
                      slideX: 0.05,
                      child: ChoiceCard(
                        o.label,
                        multi: q.multi,
                        selected: picked.contains(o.id),
                        onTap: _busy
                            ? null
                            : () {
                                if (q.multi) {
                                  final next = q.toggle(_answers[q.id], o.id);
                                  setState(() {
                                    if (next.isEmpty) {
                                      _answers.remove(q.id);
                                    } else {
                                      _answers[q.id] = next;
                                    }
                                  });
                                } else {
                                  setState(() => _answers[q.id] = o.id);
                                  Future.delayed(
                                    const Duration(milliseconds: 220),
                                    () {
                                      if (mounted) _move(_step + 1);
                                    },
                                  );
                                }
                              },
                      ),
                    );
                  },
                ),
              ),
              if (q.multi)
                PrimaryButton(
                  picked.isEmpty
                      ? 'Pilih minimal satu'
                      : 'Lanjut (${picked.length} dipilih)',
                  onPressed: () => _move(_step + 1),
                  enabled: !_busy && picked.isNotEmpty,
                  height: 54,
                ),
              Center(
                child: AppTextButton(
                  'Lewati pertanyaan ini',
                  color: AppColors.textMuted,
                  enabled: !_busy,
                  onPressed: () {
                    _answers.remove(q.id);
                    _move(_step + 1);
                  },
                ),
              ),
              if (_step == 0)
                Text(
                  'Jawaban disimpan di perangkat selama 7 hari sampai kamu membuat akun. Tanpa nominal atau identitas.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChapterProgress extends StatelessWidget {
  final List<String> chapterIds;
  final int chapterIndex;
  final int step;
  final List<AssessmentQuestion> questions;
  const _ChapterProgress({
    required this.chapterIds,
    required this.chapterIndex,
    required this.step,
    required this.questions,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < chapterIds.length; i++)
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i == chapterIds.length - 1 ? 0 : 4),
            child: () {
              final inChapter = [
                for (var k = 0; k < questions.length; k++)
                  if (questions[k].chapter == chapterIds[i]) k,
              ];
              final double value;
              if (i < chapterIndex) {
                value = 1;
              } else if (i > chapterIndex || inChapter.isEmpty) {
                value = 0;
              } else {
                value =
                    inChapter.where((k) => k < step).length / inChapter.length;
              }
              return AppProgressBar(progress: value, durationMs: 300);
            }(),
          ),
        ),
    ],
  );
}

/// Result card shown after the assessment; signed-in users save to their account via setup.
class AssessmentResultScreen extends StatefulWidget {
  const AssessmentResultScreen({super.key});
  @override
  State<AssessmentResultScreen> createState() => _AssessmentResultScreenState();
}

class _AssessmentResultScreenState extends State<AssessmentResultScreen> {
  Map<String, String>? _answers;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    final d = DraftStore.load();
    _answers = (d?.complete == true) ? d!.answers : null;
    _loaded = true;
    CharacterStore.instance.ensureLoaded();
    final a = _answers;
    if (a != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => CharacterStore.instance.updateRisk(RiskLevel.evaluate(a)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const LoadingBox();
    final current = _answers;
    if (current == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: PrimaryButton(
            'Selesaikan pertanyaan dulu',
            expand: false,
            onPressed: () => AppNav.go(Routes.onboardingQuestions),
          ),
        ),
      );
    }
    final p = RiskProfile.fromAnswers(current);
    final color = AppColors.primaryLight;
    final signedIn = AuthStore.current.isAuthenticated;
    final risk = RiskLevel.evaluate(current);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'KARAKTERMU SIAP',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 16),
              Appear(
                scaleFrom: 0.85,
                durationMs: 400,
                child: _HeroCard(p: p, color: color, risk: risk),
              ),
              const SizedBox(height: 20),
              Text(
                'Tempo: ${p.tempoLabel} • Jalur: ${p.learningTrack}',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              _ResultSection('Kenapa hasilnya begini', [
                for (final r in p.reasons)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '• $r',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
              ]),
              _ResultSection('Quest pertamamu', [
                for (final q in p.starterQuests)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(Icons.flag_rounded, color: AppColors.gold),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            q,
                            style: TextStyle(color: AppColors.textPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
              ]),
              Text(
                'Profil ini bersifat edukatif untuk menyesuaikan quest dan materi — bukan rekomendasi produk atau asesmen profil risiko resmi.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                signedIn ? 'Simpan ke akunku' : 'Simpan karakterku — buat akun',
                height: 54,
                onPressed: () =>
                    AppNav.go(signedIn ? Routes.setup : Routes.register),
              ),
              Center(
                child: AppTextButton(
                  'Ubah jawaban',
                  onPressed: () async {
                    await DraftStore.save(current, 0);
                    AppNav.go(Routes.onboardingQuestions);
                  },
                ),
              ),
              Center(
                child: AppTextButton(
                  'Hapus jawaban',
                  onPressed: () async {
                    await DraftStore.clear();
                    setState(() => _answers = null);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  final RiskProfile p;
  final Color color;
  final RiskLevel risk;
  const _HeroCard({required this.p, required this.color, required this.risk});

  @override
  Widget build(BuildContext context) {
    final hero = CharacterStore.instance.hero;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [color.al(0.25), AppColors.card],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: color.al(0.6), width: 2),
      ),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.bottomRight,
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: risk.color.al(0.7), width: 3),
                ),
                child: CharacterAvatar(config: hero, risk: risk, size: 112),
              ),
              Text(p.persona.emoji, style: const TextStyle(fontSize: 28)),
            ],
          ),
          const SizedBox(height: 8),
          RiskBadge(risk),
          const SizedBox(height: 8),
          Text(
            p.persona.label,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 28,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            p.persona.title,
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: color.al(0.2),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              p.statusLabel,
              textAlign: TextAlign.center,
              style: TextStyle(color: color, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            p.persona.description,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _ResultSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _ResultSection(this.title, this.children);

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AppColors.cardBorder, width: 1.2),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        ...children,
      ],
    ),
  );
}
