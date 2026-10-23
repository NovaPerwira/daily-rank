import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/choices.dart';
import '../../core/ui/components.dart';
import '../../core/ui/fintech.dart';
import '../auth/auth_store.dart';
import '../character/character.dart';
import '../character/character_avatar.dart';
import '../character/character_screens.dart';
import 'assessment.dart';
import 'draft_store.dart';

class _Slide {
  final String title;
  final String accent;
  final String body;
  final IconData icon;
  final RiskLevel risk;
  const _Slide(this.title, this.accent, this.body, this.icon, this.risk);
}

const _slides = [
  _Slide('Keuanganmu,', 'versi RPG', 'Catat uang, selesaikan misi harian, dan naik rank kebiasaan dari Pemula sampai Master Kebiasaan. Rank menilai konsistensimu, bukan jumlah hartamu.',
      Icons.sports_esports_rounded, RiskLevel.low),
  _Slide('Kenali', 'karaktermu', 'Pertanyaan singkat untuk menyesuaikan misi dan materi belajar. Jawaban sensitif boleh dilewati.', Icons.psychology_rounded, RiskLevel.low),
  // The calm mentor, not the "danger" face: a first impression should invite, not alarm.
  _Slide('Pembimbing', 'yang peka', 'Saat keuanganmu mulai masuk zona bahaya, pembimbingmu langsung kasih tahu langkah berikutnya.', Icons.local_fire_department_rounded, RiskLevel.medium),
];

/// Character on mint rings with floating glass icon chips, drawn on the dark hero header.
class _SlideIllustration extends StatelessWidget {
  final _Slide slide;
  const _SlideIllustration(this.slide);

  @override
  Widget build(BuildContext context) {
    final store = CharacterStore.instance;
    return SizedBox(
      width: 250,
      height: 250,
      child: Stack(alignment: Alignment.center, children: [
        Container(width: 232, height: 232, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.al(0.12)))),
        Container(
          width: 186,
          height: 186,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.al(0.06), border: Border.all(color: Colors.white.al(0.16))),
        ),
        Container(
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.al(0.85), width: 3)),
          child: CharacterAvatar(config: slide.risk == RiskLevel.medium ? store.mentor : store.hero, risk: slide.risk, size: 146),
        ),
        Positioned(top: 18, right: 6, child: _GlassChip(slide.icon, slide.risk.color)),
        Positioned(bottom: 22, left: 4, child: _GlassChip(Icons.savings_rounded, HeaderColors.accent)),
        Positioned(top: 36, left: 0, child: _GlassChip(Icons.emoji_events_rounded, AppColors.gold)),
      ]),
    );
  }
}

class _GlassChip extends StatelessWidget {
  final IconData icon;
  final Color tint;
  const _GlassChip(this.icon, this.tint);

  @override
  Widget build(BuildContext context) => Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(color: Colors.white.al(0.12), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white.al(0.2))),
        child: Icon(icon, color: tint, size: 24),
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
  void initState() {
    super.initState();
    CharacterStore.instance.ensureLoaded();
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _slides.length - 1;
    final top = MediaQuery.of(context).padding.top;
    return DarkHeaderRegistration(
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(children: [
          Expanded(
            child: PageView.builder(
              controller: _pager,
              itemCount: _slides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) {
                final slide = _slides[i];
                return SingleChildScrollView(
                  child: Column(children: [
                    HeroBackground(
                      padding: EdgeInsets.only(top: top + 24, bottom: 56),
                      child: SizedBox(width: double.infinity, child: Center(child: Appear(scaleFrom: 0.7, durationMs: 450, child: _SlideIllustration(slide)))),
                    ),
                    ContentSheet(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(children: [
                          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Text(slide.title, style: TextStyle(color: AppColors.textPrimary, fontSize: 28, fontWeight: FontWeight.w700)),
                            const SizedBox(width: 8),
                            GradientText(slide.accent, gradient: Gradients.primary, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                          ]),
                          const SizedBox(height: 10),
                          Text(slide.body, textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary, fontSize: 14, height: 1.5)),
                        ]),
                      ),
                    ),
                  ]),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PagerDots(count: _slides.length, current: _page),
                const SizedBox(height: 20),
                PrimaryButton(
                  last ? 'Mulai petualangan' : 'Lanjut',
                  height: 56,
                  leading: Icon(last ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded, size: 20),
                  onPressed: () {
                    if (last) {
                      AppNav.push(Routes.onboardingQuestions);
                    } else {
                      _pager.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                    }
                  },
                ),
                AppTextButton('Sudah punya akun', onPressed: () => AppNav.push(Routes.login), weight: FontWeight.w600),
              ]),
            ),
          ),
        ]),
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
  List<AssessmentQuestion> get _questions => assessmentQuestions.where((q) => q.isVisible(_answers)).toList();

  @override
  void initState() {
    super.initState();
    final d = DraftStore.load();
    _answers.addAll(d?.answers ?? const {});
    // A finished quiz restarts at question 1 with the old answers ticked, not on the last question.
    _step = (d?.complete == true) ? 0 : (d?.step ?? 0).clamp(0, _questions.length - 1);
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
      await DraftStore.save(Map.of(_answers), done ? total : next, complete: done);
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
    final chapters = assessmentChapters.where((c) => questions.any((x) => x.chapter == c.id)).toList();
    final chapterIndex = chapters.indexWhere((c) => c.id == q.chapter);
    final chapter = chapters[chapterIndex];
    final picked = q.selected(_answers[q.id]);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              IconButton(
                tooltip: 'Kembali',
                onPressed: _busy ? null : () => _step > 0 ? _move(_step - 1) : AppNav.popOr(Routes.welcome),
                icon: Icon(Icons.arrow_back_rounded, color: AppColors.textSecondary),
              ),
              Expanded(child: _ChapterProgress(chapterIds: chapters.map((c) => c.id).toList(), chapterIndex: chapterIndex, step: _step, questions: questions)),
              const SizedBox(width: 12),
              Text('${_step + 1}/${questions.length}', style: TextStyle(color: AppColors.textMuted, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 24),
            Text('${chapter.emoji}  BAB ${chapterIndex + 1} · ${chapter.title.toUpperCase()}',
                style: TextStyle(color: AppColors.primaryLight, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
            const SizedBox(height: 12),
            Text(q.titleFor(_answers), style: TextStyle(color: AppColors.textPrimary, fontSize: 26, fontWeight: FontWeight.w800, height: 1.2)),
            const SizedBox(height: 8),
            Text(q.hint, style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 24),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: AppColors.danger))),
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
                                Future.delayed(const Duration(milliseconds: 220), () {
                                  if (mounted) _move(_step + 1);
                                });
                              }
                            },
                    ),
                  );
                },
              ),
            ),
            if (q.multi)
              PrimaryButton(
                picked.isEmpty ? 'Pilih minimal satu' : 'Lanjut (${picked.length} dipilih)',
                onPressed: () => _move(_step + 1),
                enabled: !_busy && picked.isNotEmpty,
                height: 54,
              ),
            Center(
              child: AppTextButton('Lewati pertanyaan ini', color: AppColors.textMuted, enabled: !_busy, onPressed: () {
                _answers.remove(q.id);
                _move(_step + 1);
              }),
            ),
            if (_step == 0)
              Text('Jawaban disimpan di perangkat selama 7 hari sampai kamu membuat akun. Tanpa nominal atau identitas.',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
          ]),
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
  const _ChapterProgress({required this.chapterIds, required this.chapterIndex, required this.step, required this.questions});

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < chapterIds.length; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i == chapterIds.length - 1 ? 0 : 4),
              child: () {
                final inChapter = [for (var k = 0; k < questions.length; k++) if (questions[k].chapter == chapterIds[i]) k];
                final double value;
                if (i < chapterIndex) {
                  value = 1;
                } else if (i > chapterIndex || inChapter.isEmpty) {
                  value = 0;
                } else {
                  value = inChapter.where((k) => k < step).length / inChapter.length;
                }
                return AppProgressBar(progress: value, durationMs: 300);
              }(),
            ),
          ),
      ]);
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
      WidgetsBinding.instance.addPostFrameCallback((_) => CharacterStore.instance.updateRisk(RiskLevel.evaluate(a)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const LoadingBox();
    final current = _answers;
    if (current == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: PrimaryButton('Selesaikan pertanyaan dulu', expand: false, onPressed: () => AppNav.go(Routes.onboardingQuestions))),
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
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('KARAKTERMU SIAP', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 2)),
            const SizedBox(height: 16),
            Appear(scaleFrom: 0.85, durationMs: 400, child: _HeroCard(p: p, color: color, risk: risk)),
            const SizedBox(height: 20),
            Text('Tempo: ${p.tempoLabel} • Jalur: ${p.learningTrack}', style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            _ResultSection('Kenapa hasilnya begini', [
              for (final r in p.reasons) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('• $r', style: TextStyle(color: AppColors.textSecondary))),
            ]),
            _ResultSection('Quest pertamamu', [
              for (final q in p.starterQuests)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Icon(Icons.flag_rounded, color: AppColors.gold),
                    const SizedBox(width: 16),
                    Expanded(child: Text(q, style: TextStyle(color: AppColors.textPrimary))),
                  ]),
                ),
            ]),
            Text('Profil ini bersifat edukatif untuk menyesuaikan quest dan materi — bukan rekomendasi produk atau asesmen profil risiko resmi.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
            const SizedBox(height: 20),
            PrimaryButton(signedIn ? 'Simpan ke akunku' : 'Simpan karakterku — buat akun', height: 54, onPressed: () => AppNav.go(signedIn ? Routes.setup : Routes.register)),
            Center(
              child: AppTextButton('Ubah jawaban', onPressed: () async {
                await DraftStore.save(current, 0);
                AppNav.go(Routes.onboardingQuestions);
              }),
            ),
            Center(
              child: AppTextButton('Hapus jawaban', onPressed: () async {
                await DraftStore.clear();
                setState(() => _answers = null);
              }),
            ),
          ]),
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
        gradient: LinearGradient(colors: [color.al(0.25), AppColors.card], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: color.al(0.6), width: 2),
      ),
      child: Column(children: [
        Stack(alignment: Alignment.bottomRight, children: [
          Container(
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: risk.color.al(0.7), width: 3)),
            child: CharacterAvatar(config: hero, risk: risk, size: 112),
          ),
          Text(p.persona.emoji, style: const TextStyle(fontSize: 28)),
        ]),
        const SizedBox(height: 8),
        RiskBadge(risk),
        const SizedBox(height: 8),
        Text(p.persona.label, style: TextStyle(color: AppColors.textPrimary, fontSize: 28, fontWeight: FontWeight.w900)),
        Text(p.persona.title, style: TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(color: color.al(0.2), borderRadius: BorderRadius.circular(999)),
          child: Text(p.statusLabel, textAlign: TextAlign.center, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 16),
        Text(p.persona.description, textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary, height: 1.4)),
      ]),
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
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: AppColors.cardBorder, width: 1.2)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title.toUpperCase(), style: TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
          const SizedBox(height: 12),
          ...children,
        ]),
      );
}
