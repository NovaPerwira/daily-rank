import 'package:flutter/material.dart';

import '../../core/model/models.dart';
import '../../core/nav/nav.dart';
import '../../core/services/local_stores.dart';
import '../../core/services/prefs.dart';
import '../../core/ui/choices.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../cashflow/cashflow_logic.dart';
import '../journey/journey.dart';
import '../onboarding/assessment.dart';
import '../onboarding/draft_store.dart';
import 'finance_repository.dart';
import 'personal_plan.dart';

const _zones = ['Asia/Jakarta', 'Asia/Makassar', 'Asia/Jayapura', 'UTC'];

/// The device zone when it is one we support, so the user is never asked about time zones.
String _deviceZone() {
  final off = DateTime.now().timeZoneOffset.inHours;
  final guess = switch (off) {
    7 => 'Asia/Jakarta',
    8 => 'Asia/Makassar',
    9 => 'Asia/Jayapura',
    _ => 'Asia/Jakarta',
  };
  return _zones.contains(guess) ? guess : 'Asia/Jakarta';
}

/// One answer of a setup question; [amount] is the rupiah estimate a range answer stands for.
class _Choice {
  final String id;
  final String emoji;
  final String label;
  final String? description;
  final int amount;
  const _Choice(
    this.id,
    this.emoji,
    this.label, {
    this.description,
    this.amount = 0,
  });
}

const _exact = 'exact';

const _walletChoices = [
  _Choice(
    'bank',
    '🏦',
    'Rekening bank',
    description: 'BCA, BRI, Mandiri, bank digital, dll.',
  ),
  _Choice(
    'ewallet',
    '📱',
    'E-wallet',
    description: 'GoPay, OVO, DANA, ShopeePay, dll.',
  ),
  _Choice('cash', '💵', 'Uang tunai', description: 'Dompet fisik di saku.'),
];

const _incomeChoices = [
  _Choice('lt3', '🪙', 'Di bawah Rp 3 juta', amount: 2000000),
  _Choice('3to5', '💵', 'Rp 3 – 5 juta', amount: 4000000),
  _Choice('5to10', '💰', 'Rp 5 – 10 juta', amount: 7500000),
  _Choice('10to20', '💎', 'Rp 10 – 20 juta', amount: 15000000),
  _Choice('gt20', '👑', 'Di atas Rp 20 juta', amount: 25000000),
  _Choice(
    'none',
    '🌱',
    'Belum ada / belum tentu',
    description: 'Pelajar, baru resign, atau penghasilan nggak menentu.',
  ),
  _Choice(_exact, '✏️', 'Aku isi angka pastinya'),
];

const _expenseChoices = [
  _Choice('lt2', '🍃', 'Di bawah Rp 2 juta', amount: 1500000),
  _Choice('2to4', '🏠', 'Rp 2 – 4 juta', amount: 3000000),
  _Choice('4to7', '🏡', 'Rp 4 – 7 juta', amount: 5500000),
  _Choice('7to12', '🏘️', 'Rp 7 – 12 juta', amount: 9500000),
  _Choice('gt12', '🏰', 'Di atas Rp 12 juta', amount: 15000000),
  _Choice(_exact, '✏️', 'Aku isi angka pastinya'),
];

/// Goals that become a savings goal with a target and deadline.
const _savingGoals = {'reserve', 'save', 'invest', 'freedom'};

/// Categories worth a monthly cap (savings and investing are goals, not spending).
const _budgetChoices = [
  _Choice('Makanan', '🍜', 'Makanan & jajan'),
  _Choice('Transport', '🚗', 'Transport & bensin'),
  _Choice('Belanja', '🛍️', 'Belanja online & offline'),
  _Choice('Hiburan', '🎮', 'Nongkrong & hiburan'),
  _Choice('Langganan', '📺', 'Langganan (streaming, aplikasi)'),
  _Choice('Tagihan', '📋', 'Tagihan (listrik, internet, pulsa)'),
  _Choice('Cicilan', '💳', 'Cicilan & paylater'),
  _Choice('Kesehatan', '🏥', 'Kesehatan'),
  _Choice('Pendidikan', '🎓', 'Pendidikan'),
];

/// Quiz answer → budget category that matches what the user said leaks money.
const _leakToBudget = {
  'food': 'Makanan',
  'online': 'Belanja',
  'hangout': 'Hiburan',
  'transport': 'Transport',
  'subs': 'Langganan',
};

enum _Step {
  personalize,
  wallet,
  balance,
  income,
  expense,
  goal,
  target,
  deadline,
  budget,
}

/// Months shown as deadline choices (null = no deadline).
List<int?> _deadlineChoices(String goal) =>
    goal == 'freedom' ? [60, 120, 240, null] : [6, 12, 36, 60, null];

String _monthsLabel(int m) =>
    m % 12 == 0 ? '${m ~/ 12} tahun lagi' : '$m bulan lagi';

/// First-run financial plan (route /setup): one question per screen, every answer a radio or
/// checkbox card. Writes the wallet to the finance plan and the goal, budgets and freedom profile
/// to the journey, so the dashboard has a real plan without a second setup.
class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});
  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  FinanceRepository? _repo;
  FinanceData _data = FinanceData();
  AssessmentDraft? _draft;
  bool _loading = true;
  bool _loadFailed = false;
  bool _busy = false;
  bool _finished = false;

  /// True when this account has no plan yet; false when only new quiz answers wait to be saved.
  bool _firstRun = true;
  int _stepIndex = 0;
  bool _showErrors = false;

  // Answers
  String? _personalize;
  String? _walletType;
  String? _balanceMode;
  String _balance = '';
  String? _income;
  String _incomeExact = '';
  String? _expense;
  String _expenseExact = '';
  String? _goal;
  String? _targetMode;
  String _target = '';
  int? _deadline;
  bool _deadlinePicked = false;
  final Map<String, String> _budgets = {};
  bool _noBudget = false;
  bool _prefilled = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = FinanceRepository.forCurrentUser();
      await r.load();
      _repo = r;
      _data = r.data;
      final d = DraftStore.load();
      _draft = (d != null && d.complete && d.id != r.data.json['draftId'])
          ? d
          : null;
      _loadFailed = false;
      _firstRun = !r.data.setupComplete;
      // A finished plan with nothing new to save: this page has no job, go home.
      if (r.data.setupComplete && _draft == null && !_finished) {
        AppNav.go(Routes.dashboard);
        return;
      }
    } catch (_) {
      _loadFailed = true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Answers that personalise the suggestions: the new quiz when the user keeps it, else the saved one.
  Map<String, String> get _answers =>
      _personalize == 'use' ? (_draft?.answers ?? const {}) : _data.answers;
  PersonalPlan? get _plan => _answers.isEmpty
      ? null
      : PersonalPlan.fromAnswers(_answers, Dates.today());

  /// Pre-select what the quiz already told us, once.
  void _prefill() {
    final a = _answers;
    if (_goal == null) {
      final g = primaryGoal(a);
      if (g != null &&
          const {'spending', 'reserve', 'debt', 'save', 'invest'}.contains(g))
        _goal = g;
    }
    if (_income == null && a['income'] == 'none') _income = 'none';
    if (_budgets.isEmpty && !_noBudget) {
      final picked = (a['spend_leak']?.split(',') ?? const <String>[])
          .map((e) => _leakToBudget[e])
          .whereType<String>();
      final fromPlan = (_plan?.budgetCategories ?? const <String>[]).where(
        (c) => _budgetChoices.any((b) => b.id == c),
      );
      for (final c in {...picked, ...fromPlan}) {
        _budgets[c] = '';
      }
    }
    if (!_deadlinePicked) {
      _deadline = switch (a['horizon']) {
        'lt1' => 12,
        '1to3' => 36,
        '3to5' || 'gt5' => 60,
        _ => _deadline,
      };
    }
  }

  int get _incomeAmount => _income == _exact
      ? (int.tryParse(_incomeExact) ?? 0)
      : (_incomeChoices.where((c) => c.id == _income).firstOrNull?.amount ?? 0);
  int get _expenseAmount => _expense == _exact
      ? (int.tryParse(_expenseExact) ?? 0)
      : (_expenseChoices.where((c) => c.id == _expense).firstOrNull?.amount ??
            0);

  // Classic 4% rule: 25× a year of essential spending.
  int get _freedomNumber => _expenseAmount * 12 * 25;

  int? get _suggestedTarget {
    final v = switch (_goal) {
      'reserve' => _expenseAmount * 6,
      'freedom' => _freedomNumber,
      _ => null,
    };
    return (v ?? 0) > 0 ? v : null;
  }

  int get _targetAmount =>
      (_targetMode == 'suggested' && _suggestedTarget != null)
      ? _suggestedTarget!
      : (int.tryParse(_target) ?? 0);

  List<_Choice> get _goalChoices => [
    const _Choice(
      'reserve',
      '🛡️',
      'Punya dana darurat',
      description:
          'Bantalan 6 bulan kebutuhan pokok. Fondasi sebelum hal lain.',
    ),
    const _Choice(
      'debt',
      '💳',
      'Lunas utang',
      description: 'Cicilan, kartu kredit, paylater, atau pinjaman.',
    ),
    _Choice(
      'save',
      '🎯',
      (_goal == 'save' || primaryGoal(_answers) == 'save')
          ? (_plan?.goalTitle ?? 'Nabung untuk sesuatu')
          : 'Nabung untuk sesuatu',
      description: 'Gadget, liburan, nikah, DP rumah…',
    ),
    const _Choice(
      'invest',
      '📈',
      'Kumpulkan modal investasi',
      description: 'Mulai dari modal kecil sambil belajar.',
    ),
    const _Choice(
      'freedom',
      '🗝️',
      'Langsung kejar financial freedom',
      description: 'Hidup dari hasil aset, bukan dari gaji.',
    ),
    const _Choice(
      'spending',
      '🧭',
      'Rapikan pengeluaran dulu',
      description: 'Belum mau target, fokus atur belanja bulanan.',
    ),
  ];

  _Choice? get _goalChoice =>
      _goalChoices.where((c) => c.id == _goal).firstOrNull;

  List<_Step> get _steps {
    final out = <_Step>[];
    if (_draft != null || _data.riskProfile == null) out.add(_Step.personalize);
    if (_firstRun) {
      out.addAll([
        _Step.wallet,
        _Step.balance,
        _Step.income,
        _Step.expense,
        _Step.goal,
      ]);
      if (_goal != null && _goal != 'spending') out.add(_Step.target);
      if (_savingGoals.contains(_goal)) out.add(_Step.deadline);
      out.add(_Step.budget);
    }
    return out;
  }

  /// Null when the step is answered; otherwise what is still missing.
  String? _missing(_Step? s) {
    switch (s) {
      case _Step.personalize:
        return _personalize == null ? 'Pilih salah satu dulu' : null;
      case _Step.wallet:
        return _walletType == null ? 'Pilih salah satu dulu' : null;
      case _Step.balance:
        if (_balanceMode == null) return 'Pilih salah satu dulu';
        if (_balanceMode == _exact && _balance.isEmpty)
          return 'Isi saldonya dulu';
        return null;
      case _Step.income:
        if (_income == null) return 'Pilih kisaran penghasilan';
        if (_income == _exact && (int.tryParse(_incomeExact) ?? 0) <= 0)
          return 'Isi angkanya dulu';
        return null;
      case _Step.expense:
        if (_expense == null) return 'Pilih kisaran kebutuhan pokok';
        if (_expense == _exact && (int.tryParse(_expenseExact) ?? 0) <= 0)
          return 'Isi angkanya dulu';
        return null;
      case _Step.goal:
        return _goal == null ? 'Pilih satu tujuan' : null;
      case _Step.target:
        if (_suggestedTarget != null && _targetMode == null)
          return 'Pilih salah satu dulu';
        if (_targetAmount <= 0)
          return _goal == 'debt'
              ? 'Isi kira-kira sisa utangmu'
              : 'Isi targetnya dulu';
        return null;
      case _Step.deadline:
        return (!_deadlinePicked && _deadline == null)
            ? 'Pilih tenggatnya'
            : null;
      case _Step.budget:
        if (_noBudget) return null;
        if (_budgets.isEmpty)
          return 'Centang minimal satu, atau pilih "Nanti saja"';
        if (_budgets.values.any((v) => (int.tryParse(v) ?? 0) <= 0))
          return 'Isi batas untuk setiap kategori yang dicentang';
        return null;
      case null:
        return null;
    }
  }

  void _syncWallet(FinanceRepository r, AccountType type) {
    if (AccountScope.user != r.user) throw StateError('Sesi akun berubah');
    WalletPocketService.upsertPocket(
      WalletPocket(
        id: 'finance-primary',
        name: r.data.json['wallet'] as String? ?? '',
        emoji: type.emoji,
        color: const Color(0xFF2563EB),
        initialBalance: r.data.openingBalance?.toDouble() ?? 0.0,
        createdAt: DateTime.now(),
        type: type,
      ),
    );
    WalletStore.instance.reload();
  }

  Future<void> _save() async {
    final r = _repo;
    if (r == null || _busy) return;
    setState(() => _busy = true);
    try {
      final d = _draft;
      if (_personalize == 'use' && d != null)
        await r.importAnswers(d.id, d.answers, replace: true);
      // Kept or declined, the draft is settled: don't ask again on the next login.
      if (d != null && _personalize != null) await DraftStore.clear();
      if (!_firstRun) {
        Snack.show(
          _personalize == 'use'
              ? 'Karaktermu diperbarui'
              : 'Jawaban lama tetap dipakai',
        );
        markSetupDone(r.user);
        AppNav.go(Routes.dashboard);
        return;
      }
      final type = switch (_walletType) {
        'bank' => AccountType.bank,
        'ewallet' => AccountType.ewallet,
        _ => AccountType.cash,
      };
      final opening = _balanceMode == _exact ? int.tryParse(_balance) : null;
      await r.setup(
        _walletChoices.firstWhere((c) => c.id == _walletType).label,
        opening,
        _deviceZone(),
      );
      _syncWallet(r, type);
      markSetupDone(r.user);

      JourneyStore.ensureLoaded();
      final current = JourneyStore.current.profile;
      final gc = _goalChoice;
      JourneyStore.saveProfile(
        current.copyWith(
          monthlyIncome: _incomeAmount.toDouble(),
          incomeType: _answers['income'] == 'variable'
              ? 'mixed'
              : current.incomeType,
          balance: (opening ?? 0).toDouble(),
          essentialExpense: _expenseAmount.toDouble(),
          dream: gc == null ? current.dream : '${gc.emoji} ${gc.label}',
        ),
      );
      final today = Dates.today();
      final until = _deadline == null
          ? null
          : YearMonthShift.addMonths(today, _deadline!);
      if (_goal == 'debt') {
        JourneyStore.newDebt(
          'Utang saat ini',
          _targetAmount.toDouble(),
          _targetAmount.toDouble(),
          0.0,
          0.0,
          null,
        );
      } else if (_savingGoals.contains(_goal)) {
        final name = _goal == 'freedom' ? 'Financial freedom' : gc!.label;
        JourneyStore.newGoal(
          name,
          gc!.emoji,
          _targetAmount.toDouble(),
          until,
          'finance-primary',
        );
      }
      if (!_noBudget) {
        _budgets.forEach(
          (category, limit) =>
              JourneyStore.setBudget(category, double.parse(limit)),
        );
      }
      try {
        await JourneyStore.claim('plan:setup', 50);
      } catch (_) {}
      _data = r.data;
      if (mounted) setState(() => _finished = true);
    } catch (e) {
      Snack.show('Belum tersimpan. ${friendlyError(e)}', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _next() {
    final step = _currentStep;
    if (_missing(step) != null) {
      setState(() => _showErrors = true);
      return;
    }
    setState(() => _showErrors = false);
    if (step == _Step.personalize && _personalize == 'quiz') {
      AppNav.go(Routes.onboardingQuestions);
      return;
    }
    if (_stepIndex >= _steps.length - 1) {
      _save();
    } else {
      setState(() => _stepIndex++);
    }
  }

  void _back() {
    setState(() => _showErrors = false);
    if (_stepIndex > 0) {
      setState(() => _stepIndex--);
    } else if (AppNav.canPop) {
      AppNav.pop();
    }
  }

  _Step? get _currentStep {
    final steps = _steps;
    if (steps.isEmpty) return null;
    return steps[_stepIndex.clamp(0, steps.length - 1)];
  }

  @override
  Widget build(BuildContext context) {
    if (!_prefilled && !_loading) {
      _prefilled = true;
      _prefill();
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      resizeToAvoidBottomInset: true,
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_loadFailed) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('📡', style: TextStyle(fontSize: 44)),
            const SizedBox(height: 12),
            Text(
              'Rencanamu belum bisa dimuat',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Periksa koneksi internetmu lalu coba lagi.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            PrimaryButton('Coba lagi', onPressed: _load),
          ],
        ),
      );
    }
    if (_finished) {
      final gc = _goalChoice;
      final until = _deadline == null ? '' : ' • ${_monthsLabel(_deadline!)}';
      return _DoneView(
        walletLabel: _walletChoices
            .where((c) => c.id == _walletType)
            .map((c) => '${c.emoji} ${c.label}')
            .firstOrNull,
        goalLine: (gc != null && _goal != 'spending')
            ? '${gc.emoji} ${_goal == 'debt' ? 'Lunasi' : gc.label}: ${formatIdrCompact(_targetAmount.toDouble())}$until'
            : null,
        budgetCount: _noBudget ? 0 : _budgets.length,
        freedomNumber: _freedomNumber > 0 ? _freedomNumber : null,
        onRecord: () {
          AppNav.go(Routes.dashboard);
          Future.microtask(() => AppNav.push(Routes.addTransaction));
        },
        onHome: () => AppNav.go(Routes.dashboard),
      );
    }
    final step = _currentStep;
    if (step == null) return const Center(child: CircularProgressIndicator());
    final steps = _steps;
    final canBack = _stepIndex > 0 || AppNav.canPop;
    final missing = _missing(step);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Kembali',
                onPressed: (!_busy && canBack) ? _back : null,
                icon: Icon(
                  Icons.arrow_back_rounded,
                  color: canBack ? AppColors.textSecondary : Colors.transparent,
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    for (var i = 0; i < steps.length; i++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: i == steps.length - 1 ? 0 : 4,
                          ),
                          child: AppProgressBar(
                            progress: i <= _stepIndex ? 1 : 0,
                            durationMs: 300,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${_stepIndex + 1}/${steps.length}',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _stepContent(step),
              ),
            ),
          ),
          if (_showErrors && missing != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                missing,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ),
          PrimaryButton(
            step == _Step.personalize && _personalize == 'quiz'
                ? 'Mulai kuis'
                : (_stepIndex == steps.length - 1
                      ? 'Simpan rencanaku'
                      : 'Lanjut'),
            onPressed: _next,
            enabled: !_busy,
            loading: _busy,
            height: 54,
          ),
        ],
      ),
    );
  }

  List<Widget> _stepContent(_Step step) {
    final a = _answers;
    switch (step) {
      case _Step.personalize:
        final d = _draft;
        if (d != null) {
          return [
            _question(
              '🧙',
              'KARAKTERMU',
              'Simpan hasil kuis karakter ke akun ini?',
              _data.answers.isEmpty
                  ? 'Quest harian dan saran tujuan akan disesuaikan dengan jawabanmu.'
                  : 'Akun ini sudah punya jawaban lama. Pilih mana yang mau dipakai.',
            ),
            ChoiceCard(
              _data.answers.isEmpty
                  ? 'Ya, pakai jawabanku'
                  : 'Pakai jawaban yang baru',
              selected: _personalize == 'use',
              onTap: () => setState(() => _personalize = 'use'),
              emoji: '✅',
              badge: 'Disarankan',
            ),
            ChoiceCard(
              _data.answers.isEmpty
                  ? 'Nggak, mulai tanpa kuis'
                  : 'Tetap pakai jawaban lama',
              selected: _personalize == 'skip',
              onTap: () => setState(() => _personalize = 'skip'),
              emoji: '⏭️',
            ),
          ];
        }
        return [
          _question(
            '🧙',
            'KARAKTERMU',
            'Mau kenalan dulu lewat kuis singkat?',
            '±2 menit. Jawabanmu dipakai untuk menyesuaikan quest harian dan saran tujuan.',
          ),
          ChoiceCard(
            'Ya, isi kuis dulu',
            selected: _personalize == 'quiz',
            onTap: () => setState(() => _personalize = 'quiz'),
            emoji: '📝',
            badge: 'Disarankan',
            description: 'Setelah selesai kamu kembali ke sini.',
          ),
          ChoiceCard(
            'Nanti saja, langsung atur keuangan',
            selected: _personalize == 'skip',
            onTap: () => setState(() => _personalize = 'skip'),
            emoji: '⏭️',
            description: 'Kuis bisa diisi kapan saja dari Profil.',
          ),
        ];
      case _Step.wallet:
        return [
          _question(
            '👛',
            'DOMPET UTAMA',
            'Uangmu paling banyak disimpan di mana?',
            'Pilih satu dulu. Dompet lain bisa ditambah nanti di Cashflow.',
          ),
          for (final c in _walletChoices)
            ChoiceCard(
              c.label,
              selected: _walletType == c.id,
              onTap: () => setState(() => _walletType = c.id),
              emoji: c.emoji,
              description: c.description,
            ),
        ];
      case _Step.balance:
        final name =
            _walletChoices
                .where((c) => c.id == _walletType)
                .map((c) => c.label.toLowerCase())
                .firstOrNull ??
            'dompet';
        return [
          _question(
            '💰',
            'SALDO AWAL',
            'Kira-kira berapa isi $name kamu sekarang?',
            'Ini titik awal saldo, bukan dihitung sebagai pemasukan.',
          ),
          ChoiceCard(
            'Aku isi sekarang',
            selected: _balanceMode == _exact,
            onTap: () => setState(() => _balanceMode = _exact),
            emoji: '✏️',
            badge: 'Disarankan',
            description: 'Biar saldo di aplikasi sama dengan aslinya.',
          ),
          if (_balanceMode == _exact)
            MoneyInput(
              value: _balance,
              onChanged: (v) => setState(() => _balance = v),
              label: 'Saldo sekarang',
              padding: const EdgeInsets.only(bottom: 12),
              isError: _showErrors && _balance.isEmpty,
              autoFocus: true,
            ),
          ChoiceCard(
            'Nanti saja',
            selected: _balanceMode == 'later',
            onTap: () => setState(() => _balanceMode = 'later'),
            emoji: '⏭️',
            description: 'Saldo dimulai dari Rp 0. Bisa diubah di Cashflow.',
          ),
        ];
      case _Step.income:
        return [
          _question(
            '💼',
            'PEMASUKAN',
            'Penghasilanmu per bulan kira-kira berapa?',
            'Kisaran saja. Dipakai untuk menghitung berapa yang bisa ditabung.',
          ),
          for (final c in _incomeChoices) ...[
            ChoiceCard(
              c.label,
              selected: _income == c.id,
              onTap: () => setState(() => _income = c.id),
              emoji: c.emoji,
              description: c.description,
            ),
            if (c.id == _exact && _income == _exact)
              MoneyInput(
                value: _incomeExact,
                onChanged: (v) => setState(() => _incomeExact = v),
                label: 'Penghasilan per bulan',
                padding: const EdgeInsets.only(bottom: 12),
                isError: _showErrors && _incomeExact.isEmpty,
                autoFocus: true,
              ),
          ],
        ];
      case _Step.expense:
        return [
          _question(
            '🏠',
            'KEBUTUHAN POKOK',
            'Biaya hidup wajibmu sebulan kira-kira?',
            'Makan, tempat tinggal, transport, tagihan, dan cicilan. Ini dasar perkiraan dana darurat dan angka financial freedom (target perencanaan, bukan jaminan).',
          ),
          for (final c in _expenseChoices) ...[
            ChoiceCard(
              c.label,
              selected: _expense == c.id,
              onTap: () => setState(() => _expense = c.id),
              emoji: c.emoji,
              description: c.description,
            ),
            if (c.id == _exact && _expense == _exact)
              MoneyInput(
                value: _expenseExact,
                onChanged: (v) => setState(() => _expenseExact = v),
                label: 'Kebutuhan pokok per bulan',
                padding: const EdgeInsets.only(bottom: 12),
                isError: _showErrors && _expenseExact.isEmpty,
                autoFocus: true,
              ),
          ],
        ];
      case _Step.goal:
        return [
          _question(
            '🎯',
            'MISI UTAMA',
            'Apa yang mau kamu capai duluan?',
            primaryGoal(a) != null
                ? 'Sudah kami pilihkan sesuai kuismu. Boleh diganti.'
                : 'Pilih satu. Misi lain bisa ditambah nanti di Goals.',
          ),
          for (final c in _goalChoices)
            ChoiceCard(
              c.label,
              selected: _goal == c.id,
              onTap: () => setState(() {
                if (_goal != c.id) {
                  _targetMode = null;
                  _target = '';
                }
                _goal = c.id;
              }),
              emoji: c.emoji,
              description: c.description,
              badge: c.id == primaryGoal(a) ? 'Dari kuismu' : null,
            ),
        ];
      case _Step.target:
        if (_goal == 'debt') {
          return [
            _question(
              '💳',
              'TARGET',
              'Total sisa utangmu sekarang kira-kira?',
              'Gabungan semua cicilan, kartu kredit, dan paylater. Rinciannya bisa ditambah nanti.',
            ),
            MoneyInput(
              value: _target,
              onChanged: (v) => setState(() => _target = v),
              label: 'Sisa utang',
              isError: _showErrors && _targetAmount <= 0,
              autoFocus: true,
            ),
          ];
        }
        final sug = _suggestedTarget;
        return [
          _question(
            '🏁',
            'TARGET',
            'Berapa target ${_goalChoice?.label.toLowerCase() ?? 'tujuanmu'}?',
            null,
          ),
          if (sug != null) ...[
            ChoiceCard(
              'Pakai saran: ${rupiah(sug)}',
              selected: _targetMode == 'suggested',
              onTap: () => setState(() => _targetMode = 'suggested'),
              emoji: '💡',
              badge: 'Disarankan',
              description: _goal == 'freedom'
                  ? 'Perkiraan ilustratif: 25× kebutuhan pokok setahun (skenario tarik 4% di tahun pertama). Hasil nyata bergantung pada imbal hasil, inflasi, dan jangka waktu; ubah sesuai keadaanmu.'
                  : '6 bulan × kebutuhan pokokmu.',
            ),
            ChoiceCard(
              'Aku tentukan sendiri',
              selected: _targetMode == 'custom',
              onTap: () => setState(() => _targetMode = 'custom'),
              emoji: '✏️',
            ),
          ],
          if (sug == null || _targetMode == 'custom') ...[
            MoneyInput(
              value: _target,
              onChanged: (v) => setState(() => _target = v),
              label: 'Target',
              isError: _showErrors && _targetAmount <= 0,
            ),
            const SizedBox(height: 8),
            Text(
              'Atau pilih cepat:',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 6),
            ChipRow<int?>(
              options: const [
                1000000,
                5000000,
                10000000,
                25000000,
                50000000,
                100000000,
              ],
              selected: int.tryParse(_target),
              label: (v) => formatIdrCompact(v!.toDouble()),
              onSelect: (v) => setState(() => _target = v.toString()),
            ),
          ],
        ];
      case _Step.deadline:
        return [
          _question(
            '📅',
            'TENGGAT',
            'Kapan target ini mau tercapai?',
            'Di bawah tiap pilihan ada berapa yang perlu disisihkan per bulan.',
          ),
          for (final m in _deadlineChoices(_goal ?? '')) _deadlineCard(m),
        ];
      case _Step.budget:
        return [
          _question(
            '🛡️',
            'BATAS BELANJA',
            'Pengeluaran apa yang mau kamu jaga tiap bulan?',
            'Centang yang sering bikin bocor, lalu isi batasnya. Tetap di bawah batas = dapat XP.',
          ),
          for (final c in _budgetChoices) ...[
            ChoiceCard(
              c.description ?? c.label,
              multi: true,
              selected: _budgets.containsKey(c.id),
              onTap: () => setState(() {
                if (_budgets.containsKey(c.id)) {
                  _budgets.remove(c.id);
                } else {
                  _budgets[c.id] = '';
                  _noBudget = false;
                }
              }),
              emoji: c.emoji,
              badge:
                  (_budgets.containsKey(c.id) &&
                      a.isNotEmpty &&
                      (_plan?.budgetCategories.contains(c.id) ?? false))
                  ? 'Dari kuismu'
                  : null,
            ),
            if (_budgets.containsKey(c.id))
              MoneyInput(
                value: _budgets[c.id] ?? '',
                onChanged: (v) => setState(() => _budgets[c.id] = v),
                label: 'Batas ${c.label.toLowerCase()} per bulan',
                padding: const EdgeInsets.only(left: 12, bottom: 12),
                isError:
                    _showErrors &&
                    (int.tryParse(_budgets[c.id] ?? '') ?? 0) <= 0,
                action: TextInputAction.next,
              ),
          ],
          ChoiceCard(
            'Nanti saja, aku mau catat dulu',
            multi: true,
            selected: _noBudget,
            onTap: () => setState(() {
              _noBudget = !_noBudget;
              if (_noBudget) _budgets.clear();
            }),
            emoji: '⏭️',
            description:
                'Setelah sebulan mencatat, batas yang pas lebih mudah ditentukan.',
          ),
        ];
    }
  }

  Widget _deadlineCard(int? m) {
    final monthly = (m != null && _targetAmount > 0) ? _targetAmount / m : null;
    final saving = _incomeAmount - _expenseAmount;
    final String desc;
    if (monthly == null) {
      desc = 'Santai, nabung sesuai kemampuan.';
    } else if (saving > 0 && monthly > saving) {
      desc = '≈ ${rupiah(monthly)}/bulan — lebih dari perkiraan sisa uangmu';
    } else {
      desc = '≈ ${rupiah(monthly)}/bulan';
    }
    return ChoiceCard(
      m == null ? 'Tanpa tenggat' : _monthsLabel(m),
      selected:
          (_deadlinePicked && _deadline == m) ||
          (!_deadlinePicked && _deadline == m && m != null),
      onTap: () => setState(() {
        _deadline = m;
        _deadlinePicked = true;
      }),
      emoji: m == null ? '♾️' : '📆',
      description: desc,
    );
  }

  Widget _question(String emoji, String chapter, String title, String? hint) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$emoji  $chapter',
              style: TextStyle(
                color: AppColors.primaryLight,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                height: 1.25,
              ),
            ),
            if (hint != null) ...[
              const SizedBox(height: 6),
              Text(
                hint,
                style: TextStyle(color: AppColors.textSecondary, height: 1.4),
              ),
            ],
          ],
        ),
      );
}

/// Calendar-month addition keeping the day (clamped to the month length).
class YearMonthShift {
  YearMonthShift._();
  static DateTime addMonths(DateTime d, int months) {
    final total = d.year * 12 + (d.month - 1) + months;
    final y = total ~/ 12;
    final m = total % 12 + 1;
    final day = d.day.clamp(1, Dates.daysInMonth(y, m));
    return DateTime(y, m, day);
  }
}

/// Celebration + summary after the plan is saved, ending on the first real action.
class _DoneView extends StatelessWidget {
  final String? walletLabel;
  final String? goalLine;
  final int budgetCount;
  final int? freedomNumber;
  final VoidCallback onRecord;
  final VoidCallback onHome;
  const _DoneView({
    required this.walletLabel,
    required this.goalLine,
    required this.budgetCount,
    required this.freedomNumber,
    required this.onRecord,
    required this.onHome,
  });

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 24),
        const Appear(
          scaleFrom: 0.6,
          durationMs: 450,
          child: Text('🎉', style: TextStyle(fontSize: 64)),
        ),
        const SizedBox(height: 12),
        Text(
          'Rencanamu siap!',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 26,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.gold.al(0.12),
            borderRadius: BorderRadius.circular(50),
          ),
          child: Text(
            '+50 XP • Misi "Susun rencana" selesai',
            style: TextStyle(
              color: AppColors.gold,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 24),
        AppCard(
          radius: 20,
          child: Column(
            children: [
              if (walletLabel != null)
                _SummaryRow('Dompet utama', walletLabel!),
              if (goalLine != null) _SummaryRow('Misi utama', goalLine!),
              _SummaryRow(
                'Batas belanja',
                budgetCount == 0
                    ? 'Diatur nanti'
                    : '$budgetCount kategori dijaga',
              ),
              if (freedomNumber != null)
                _SummaryRow(
                  'Angka financial freedom',
                  formatIdrCompact(freedomNumber!.toDouble()),
                ),
            ],
          ),
        ),
        if (freedomNumber != null) ...[
          const SizedBox(height: 8),
          Text(
            'Ini perkiraan ilustratif: 25× pengeluaran pokok setahun, yaitu skenario menarik 4% dari dana di tahun pertama. Apakah dana bertahan bergantung pada hasil investasi, inflasi, dan lamanya masa yang dibutuhkan. Bukan jaminan atau saran investasi. Rank XP menilai kebiasaanmu, bukan seberapa dekat kamu dengan angka ini.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
        ],
        const SizedBox(height: 24),
        Text(
          'Quest pertamamu',
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '📝 Catat transaksi hari ini, lalu konfirmasi "catatan hari ini lengkap" di Misi Hari Ini → +10 XP',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 24),
        PrimaryButton(
          'Catat transaksi pertama',
          onPressed: onRecord,
          height: 54,
        ),
        AppTextButton('Ke Beranda', onPressed: onHome),
      ],
    ),
  );
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  const _SummaryRow(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}
