import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/services/transaction_reminder_service.dart';
import '../../core/ui/choices.dart';
import '../../core/ui/components.dart';
import '../../core/ui/fintech.dart';
import '../autocapture/capture_settings_store.dart';
import '../autocapture/notification_access.dart';
import '../autocapture/ui/capture_consent.dart';
import 'reason_plan.dart';

const _times = [(19, 0), (20, 30), (22, 0)];

String _hm((int, int) t) =>
    '${t.$1.toString().padLeft(2, '0')}:${t.$2.toString().padLeft(2, '0')}';

/// Alasan masuk (R-01 to R-05 with V3-01 and V3-02): why Daily Rank, what the person wants, why recording has been
/// hard, a first plan, a sample insight and a small commitment. Nothing here needs an account; the choices are kept
/// on the device and applied after sign-in.
class ReasonFlowScreen extends StatefulWidget {
  final int initialStep;
  final ReasonPlan? initialPlan;
  final Future<void> Function(ReasonPlan plan)? save;

  /// Schedules the daily reminder; returns false when it could not (no permission, unsupported platform).
  final Future<bool> Function(int hour, int minute)? enableReminder;

  /// Applies the auto-capture choice to the device-wide capture settings (and, when on, asks Android
  /// for notification access).
  final Future<void> Function(bool enabled)? applyAutoCapture;
  final VoidCallback? onFinished;
  const ReasonFlowScreen({
    super.key,
    this.initialStep = 0,
    this.initialPlan,
    this.save,
    this.enableReminder,
    this.applyAutoCapture,
    this.onFinished,
  });

  @override
  State<ReasonFlowScreen> createState() => _ReasonFlowScreenState();
}

class _ReasonFlowScreenState extends State<ReasonFlowScreen> {
  static const _last = 6;
  late int _step = widget.initialStep;
  late ReasonPlan _plan = widget.initialPlan ?? ReasonPlanStore.read();
  bool _busy = false;

  void _go(int step) => setState(() => _step = step.clamp(0, _last));

  void _back() => _step == 0 ? AppNav.popOr(Routes.welcome) : _go(_step - 1);

  void _update(ReasonPlan p) => setState(() => _plan = p);

  Future<void> _finish() async {
    if (_busy) return;
    setState(() => _busy = true);
    var reminderOn = false;
    try {
      await (widget.save ?? ReasonPlanStore.write)(_plan);
      if (_plan.reminder) {
        reminderOn = await (widget.enableReminder ?? _enableLive)(
          _plan.hour,
          _plan.minute,
        );
      }
      if (captureSupported) {
        await (widget.applyAutoCapture ?? _applyCaptureLive)(_plan.autoCapture);
      }
    } catch (_) {
      // The plan is a convenience: a failed write or a refused permission never blocks signing up.
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (_plan.reminder && !reminderOn) {
      Snack.show(
        'Pengingat belum aktif. Kamu bisa menyalakannya nanti di Profil.',
      );
    }
    (widget.onFinished ?? () => AppNav.go(Routes.onboardingQuestions))();
  }

  static Future<bool> _enableLive(int h, int m) =>
      TransactionReminderService.instance.enable(hour: h, minute: m);

  /// Off writes "disabled". On enables capture for the supported bank, e-wallet and shopping apps the user
  /// agreed to (narrowed later in Profil) and opens Android's notification-access page if not granted yet.
  static Future<void> _applyCaptureLive(bool on) async {
    final settings = AutoCaptureSettingsStore.instance;
    await settings.setEnabled(on);
    if (!on) return;
    final access = NotificationAccessStore.instance;
    await access.refresh();
    final apps = access.apps;
    if (apps.isNotEmpty) {
      await settings.setApps({for (final a in apps) a.packageName});
      await settings.setSources({
        ...settings.settings.sources,
        for (final a in apps) a.category,
      });
    }
    if (access.access != NotificationAccess.granted) {
      await access.openSystemSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_step) {
      0 => _Why(onLogin: () => AppNav.push(Routes.login)),
      1 => _Goals(_plan, _update),
      2 => _Barriers(_plan, _update),
      3 => _FirstPlan(_plan),
      4 => _NinetyDays(_plan),
      5 => const _SampleInsight(),
      _ => _Commitment(_plan, _update),
    };
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            if (_step > 0) _Header(step: _step, onBack: _back),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey('reason-step-$_step'),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: body,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: _footer(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _footer() {
    Widget secondary(String text, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: AppTextButton(text, onPressed: onTap),
    );
    switch (_step) {
      case 0:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrimaryButton('Mulai, gratis', height: 54, onPressed: () => _go(1)),
            secondary('Saya sudah punya akun', () => AppNav.push(Routes.login)),
          ],
        );
      case 1:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrimaryButton(
              'Lanjut',
              height: 54,
              enabled: _plan.goals.isNotEmpty,
              onPressed: () => _go(2),
            ),
            const SizedBox(height: 6),
            Text(
              _plan.goals.isEmpty
                  ? 'Pilih satu tujuan atau lebih.'
                  : 'Bisa diubah kapan saja.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        );
      case 2:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrimaryButton(
              'Lanjut',
              height: 54,
              enabled: _plan.barrier != null,
              onPressed: () => _go(3),
            ),
            const SizedBox(height: 6),
            Text(
              'Tidak ada jawaban salah. Bisa diubah kapan saja di Profil.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        );
      case 3:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrimaryButton('Mulai', height: 54, onPressed: () => _go(4)),
            secondary('Isi riwayat 1 bulan dari impor', () {
              _update(_plan.copyWith(importFirst: true));
              _go(4);
            }),
          ],
        );
      case 4:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrimaryButton('Ini rencanaku', height: 54, onPressed: () => _go(5)),
            secondary('Atur ulang', () => _go(1)),
          ],
        );
      case 5:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrimaryButton(
              'Impor mutasi 1 bulan saya',
              height: 54,
              onPressed: () {
                _update(_plan.copyWith(importFirst: true));
                _go(6);
              },
            ),
            secondary('Lewati, mulai dari nol', () {
              _update(_plan.copyWith(importFirst: false));
              _go(6);
            }),
          ],
        );
      default:
        return PrimaryButton(
          'Mulai hari pertama',
          height: 54,
          loading: _busy,
          onPressed: _finish,
        );
    }
  }
}

class _Header extends StatelessWidget {
  final int step;
  final VoidCallback onBack;
  const _Header({required this.step, required this.onBack});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 20, 4),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Kembali',
          onPressed: onBack,
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
        ),
        Expanded(
          child: AppProgressBar(
            progress: step / 6,
            color: AppColors.primary,
            height: 6,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '$step/6',
          key: const ValueKey('reason-counter'),
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
      ],
    ),
  );
}

Text _title(String t) => Text(
  t,
  style: TextStyle(
    color: AppColors.textPrimary,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    height: 1.2,
  ),
);

Text _lead(String t) => Text(
  t,
  style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.5),
);

Widget _note(String t) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Icon(Icons.info_outline_rounded, size: 14, color: AppColors.textSecondary),
    const SizedBox(width: 6),
    Expanded(
      child: Text(
        t,
        style: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 11,
          height: 1.4,
        ),
      ),
    ),
  ],
);

// R-01
class _Why extends StatelessWidget {
  final VoidCallback onLogin;
  const _Why({required this.onLogin});

  static const _rows = [
    (
      Icons.schedule_rounded,
      '10 detik sehari',
      'Cukup periksa lalu tekan Betul. Tidak perlu mengetik tiap pengeluaran.',
    ),
    (
      Icons.bolt_rounded,
      'Tertangkap otomatis',
      'Notifikasi bank dan e-wallet jadi item siap diperiksa (Android). Bisa dimatikan.',
    ),
    (
      Icons.local_fire_department_outlined,
      'Kebiasaan yang terasa',
      'Level, streak yang pemaaf, dan peti harian. Hadiahnya dari kebiasaan, bukan besar uang.',
    ),
    (
      Icons.track_changes_rounded,
      'Menuju bebas finansial',
      'Tahap 1 sampai 6 dari angka nyata. Kamu selalu tahu langkah berikutnya.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: HeroBackground(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Pill('Daily Rank', color: Colors.white, fontSize: 10),
              const SizedBox(height: 14),
              const Text(
                'Berhenti mencatat?\nKamu tidak sendirian.',
                style: TextStyle(
                  color: HeaderColors.text,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Kebanyakan orang berhenti karena lupa atau malas, bukan karena tidak peduli. Daily Rank dibuat untuk itu.',
                style: TextStyle(
                  color: HeaderColors.textMuted,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      for (final r in _rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(r.$1, color: AppColors.primary, size: 40, radius: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.$2,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      r.$3,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

// R-02
class _Goals extends StatelessWidget {
  final ReasonPlan plan;
  final ValueChanged<ReasonPlan> onChange;
  const _Goals(this.plan, this.onChange);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title('Apa yang ingin kamu capai?'),
      const SizedBox(height: 6),
      _lead('Pilih satu atau lebih. Ini menentukan rencana 90 harimu.'),
      const SizedBox(height: 14),
      for (final g in ReasonGoal.values)
        ChoiceCard(
          g.title,
          description: g.hint,
          multi: true,
          selected: plan.goals.contains(g),
          onTap: () => onChange(
            plan.copyWith(
              goals: plan.goals.contains(g)
                  ? ({...plan.goals}..remove(g))
                  : {...plan.goals, g},
            ),
          ),
        ),
    ],
  );
}

// V3-01
class _Barriers extends StatelessWidget {
  final ReasonPlan plan;
  final ValueChanged<ReasonPlan> onChange;
  const _Barriers(this.plan, this.onChange);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title('Kenapa selama ini susah mencatat?'),
      const SizedBox(height: 6),
      _lead(
        'Jujur saja. Jawabanmu menentukan cara kami membantu. Pilih yang paling sering.',
      ),
      const SizedBox(height: 14),
      for (final b in Barrier.values)
        ChoiceCard(
          b.title,
          description: b.hint,
          selected: plan.barrier == b,
          onTap: () => onChange(plan.copyWith(barrier: b)),
        ),
    ],
  );
}

// V3-02
class _FirstPlan extends StatelessWidget {
  final ReasonPlan plan;
  const _FirstPlan(this.plan);

  @override
  Widget build(BuildContext context) {
    final b = plan.barrier ?? Barrier.forget;
    final steps = [
      (
        'Pengingat jam ${plan.timeLabel}',
        'Sesuai jam yang bisa kamu ubah. Mati kapan saja.',
      ),
      (
        'Tangkap dari notifikasi (Android)',
        'Opsional. Nyalakan nanti di Pencatatan otomatis.',
      ),
      ('Tutup hari: Betul / Ubah', 'Cukup beberapa detik per hari.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: HeroBackground(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  children: [
                    for (final t in b.planTags)
                      Pill(t, color: Colors.white, fontSize: 10),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  b.planTitle,
                  key: const ValueKey('reason-plan-title'),
                  style: const TextStyle(
                    color: HeaderColors.text,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  b.planBody,
                  style: const TextStyle(
                    color: HeaderColors.textMuted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Rencana awalmu',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                if (i > 0) const AppDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundColor: AppColors.primary.al(0.12),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              steps[i].$1,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              steps[i].$2,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (b.startsCalm) ...[
          const SizedBox(height: 12),
          AppCard(
            color: AppColors.primary.al(0.08),
            noBorder: true,
            padding: const EdgeInsets.all(12),
            child: _note(
              'Mode tenang akan aktif. Rank, XP, dan peti disembunyikan; bisa dinyalakan lagi di Capaian.',
            ),
          ),
        ],
      ],
    );
  }
}

// R-03
class _NinetyDays extends StatelessWidget {
  final ReasonPlan plan;
  const _NinetyDays(this.plan);

  @override
  Widget build(BuildContext context) {
    final steps = ninetyDayPlan(plan);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _title('Rencana 90 harimu')),
            Pill('Perkiraan', color: AppColors.gold, fontSize: 10),
          ],
        ),
        const SizedBox(height: 6),
        _lead(
          'Disusun dari tujuanmu dan 10 detik sehari. Angkanya perkiraan, bisa berubah.',
        ),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                if (i > 0) const AppDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.primary.al(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          steps[i].day,
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              steps[i].title,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              steps[i].hint,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (steps[i].reward != null)
                        Pill(
                          steps[i].reward!,
                          color: steps[i].xp
                              ? AppColors.gold
                              : AppColors.primary,
                          fontSize: 10,
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _note(
          'Perkiraan dari asumsi yang bisa kamu ubah. Bukan janji hasil dan bukan saran investasi.',
        ),
      ],
    );
  }
}

// R-04
class _SampleInsight extends StatelessWidget {
  const _SampleInsight();

  // Invented values for the sketch only; the screen says so.
  static const _bars = [
    ('Mkn', .25),
    ('Kopi', 1.0),
    ('Trans', .38),
    ('Blj', .22),
    ('Lain', .16),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title('Lihat dulu sebelum daftar'),
      const SizedBox(height: 6),
      _lead(
        'Ini contoh dengan data fiktif. Dengan mutasi 1 bulanmu, insight serupa muncul hari ini juga.',
      ),
      const SizedBox(height: 14),
      AppCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Pill('Contoh', color: Color(0xFF8A8A8A), fontSize: 10),
                const SizedBox(width: 8),
                Text(
                  'Insight bulan ini',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Kopi dan jajan Rp 1,2 jt, lebih besar dari tagihan listrik.',
              key: const ValueKey('reason-sample'),
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 96,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final b in _bars)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            width: 22,
                            height: 70 * b.$2,
                            decoration: BoxDecoration(
                              color: b.$2 == 1.0
                                  ? AppColors.primary
                                  : AppColors.primary.al(0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            b.$1,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Kurangi 3 kali seminggu: hemat sekitar Rp 400 rb per bulan.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _note('Contoh ilustrasi, bukan data pengguna. Bukan nasihat investasi.'),
    ],
  );
}

// R-05
class _Commitment extends StatelessWidget {
  final ReasonPlan plan;
  final ValueChanged<ReasonPlan> onChange;
  const _Commitment(this.plan, this.onChange);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title('Buat dirimu mudah ingat'),
      const SizedBox(height: 6),
      _lead(
        'Orang yang punya pemicu jadwal lebih mudah konsisten. Pilih yang cocok.',
      ),
      const SizedBox(height: 14),
      AppCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Jam Tutup Hari',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            ChipRow<(int, int)>(
              options: _times,
              selected: (plan.hour, plan.minute),
              label: _hm,
              onSelect: (t) =>
                  onChange(plan.copyWith(hour: t.$1, minute: t.$2)),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            IconBadge(
              Icons.notifications_active_outlined,
              color: AppColors.xpGreen,
              size: 40,
              radius: 12,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pengingat Tutup Hari',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Satu pengingat sehari. Berhenti kalau kamu mengabaikannya.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            AppSwitch(
              key: const ValueKey('reason-reminder'),
              value: plan.reminder,
              onChanged: (v) => onChange(plan.copyWith(reminder: v)),
            ),
          ],
        ),
      ),
      if (captureSupported) ...[
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconBadge(
                    Icons.bolt_rounded,
                    color: AppColors.primary,
                    size: 40,
                    radius: 12,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Catat otomatis dari notifikasi',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Opsional · transaksi bank dan e-wallet tercatat sendiri.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppSwitch(
                    key: const ValueKey('reason-autocapture'),
                    value: plan.autoCapture,
                    onChanged: (v) async {
                      // Off needs no question; on only after the user agreed to the purpose.
                      if (!v || await showCaptureConsent(context)) {
                        onChange(plan.copyWith(autoCapture: v));
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const CapturePurposeNotice(),
            ],
          ),
        ),
      ],
      const SizedBox(height: 12),
      _note('Kamu bisa mengubah atau mematikan ini kapan saja di Profil.'),
    ],
  );
}

/// Auto-capture reads Android notifications; nowhere else is it offered.
bool get captureSupported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// R-06 Cara kerjanya: the loop and the honest rules, reachable at any time.
class HowItWorksScreen extends StatelessWidget {
  const HowItWorksScreen({super.key});

  static const _steps = [
    (
      Icons.bolt_rounded,
      '1. Tangkap',
      'Notifikasi dan struk jadi item siap diperiksa.',
    ),
    (
      Icons.check_rounded,
      '2. Tutup hari',
      'Periksa lalu tekan Betul. 10 detik.',
    ),
    (
      Icons.local_fire_department_outlined,
      '3. XP dan streak',
      'Hari tertutup memberi XP. Satu hari terlewat tidak menghapus total.',
    ),
    (
      Icons.card_giftcard_rounded,
      '4. Peti dan rank',
      'Hadiah terlihat di muka, tidak acak.',
    ),
    (
      Icons.track_changes_rounded,
      '5. Jalur Kebebasan',
      'Tahap dari angka nyata. Selalu ada langkah berikutnya.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppTopBar(
      'Cara kerjanya',
      onBack: () => AppNav.popOr(Routes.capaian),
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        _title('Satu lingkaran kecil, tiap hari'),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              for (final s in _steps)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconBadge(
                        s.$1,
                        color: AppColors.primary,
                        size: 36,
                        radius: 11,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.$2,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              s.$3,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11,
                                height: 1.4,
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
        const SizedBox(height: 14),
        AppCard(
          color: AppColors.primary.al(0.08),
          noBorder: true,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Aturan jujur',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'XP tidak pernah datang dari besar uang atau risiko. Mode tenang menyembunyikan rank, XP, dan peti. Total hari tertutupmu tidak pernah berkurang.',
                key: const ValueKey('how-rules'),
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
