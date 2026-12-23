import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/model/pocket_category.dart';
import '../../core/nav/nav.dart';
import '../../core/services/local_stores.dart';
import '../../core/services/transaction_reminder_service.dart';
import '../../core/ui/components.dart';
import '../../core/ui/fintech.dart';
import '../../core/util/format.dart';
import '../cashflow/cashflow_logic.dart';
import '../character/character.dart';
import '../onboarding/draft_store.dart';
import 'journey.dart';

/// First-run setup after the account exists, in the four steps of the design:
/// confirm the character, the first account, the main mission (a goal) and the budget with the reminder.
/// Skippable at any step and never forced twice.
class JourneySetupScreen extends StatefulWidget {
  const JourneySetupScreen({super.key});
  @override
  State<JourneySetupScreen> createState() => _JourneySetupScreenState();
}

class _JourneySetupScreenState extends State<JourneySetupScreen> {
  static const _steps = 4;
  int _step = 0;

  final _walletName = TextEditingController();
  final _walletBalance = TextEditingController();
  AccountType _walletType = AccountType.bank;
  int _walletsAdded = 0;

  final _goalTarget = TextEditingController();
  DateTime? _goalDeadline;

  final _income = TextEditingController();
  bool _reminder = true;
  bool _busy = false;

  Map<String, String> _answers = const {};

  @override
  void initState() {
    super.initState();
    JourneyStore.ensureLoaded();
    _answers = DraftStore.load()?.answers ?? const {};
    final p = JourneyStore.current.profile;
    if (p.monthlyIncome > 0) _income.text = idrGroup(p.monthlyIncome);
  }

  @override
  void dispose() {
    _walletName.dispose();
    _walletBalance.dispose();
    _goalTarget.dispose();
    _income.dispose();
    super.dispose();
  }

  static double _num(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  bool get _walletFilled => _walletName.text.trim().isNotEmpty;

  /// Saves the account in the form (if it has a name) and clears it for another one.
  void _saveWallet() {
    if (!_walletFilled) return;
    WalletPocketService.addPocket(
      _walletName.text.trim(),
      _walletType.emoji,
      AppColors.primary,
      _walletBalance.text.trim().isEmpty ? 0 : _num(_walletBalance),
      _walletType,
    );
    WalletStore.instance.reload();
    _walletsAdded++;
    _walletName.clear();
    _walletBalance.clear();
  }

  void _skip() {
    JourneyStore.skipSetup();
    AppNav.go(Routes.dashboard);
  }

  Future<void> _finish() async {
    setState(() => _busy = true);
    final income = _num(_income);
    final p = JourneyStore.current.profile;
    JourneyStore.saveProfile(
      p.copyWith(monthlyIncome: income, essentialExpense: income * 0.5),
    );
    if (_reminder) {
      try {
        await TransactionReminderService.instance.enable(hour: 20, minute: 0);
      } catch (_) {}
    }
    if (mounted) AppNav.go(Routes.dashboard);
  }

  void _next() {
    if (_step == 1) _saveWallet();
    if (_step == 2 && _num(_goalTarget) > 0) {
      JourneyStore.newGoal(
        'Dana darurat',
        '🛡️',
        _num(_goalTarget),
        _goalDeadline,
      );
      _goalTarget.clear();
    }
    if (_step == _steps - 1) {
      _finish();
    } else {
      setState(() => _step++);
    }
  }

  static const _titles = [
    'Konfirmasi karakter',
    'Dompet pertama',
    'Misi utama',
    'Budget dan pengingat',
  ];

  @override
  Widget build(BuildContext context) {
    final last = _step == _steps - 1;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Langkah ${_step + 1} dari $_steps',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _skip,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Text(
                            'Lewati',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var i = 0; i < _steps; i++) ...[
                        Expanded(
                          child: AppProgressBar(
                            progress: i <= _step ? 1 : 0,
                            height: 4,
                            durationMs: 0,
                          ),
                        ),
                        if (i < _steps - 1) const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _titles[_step],
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 14),
                    switch (_step) {
                      0 => _character(),
                      1 => _wallet(),
                      2 => _mission(),
                      _ => _budget(),
                    },
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PrimaryButton(
                    last ? 'Selesai, mulai catat' : 'Lanjut',
                    height: 54,
                    loading: _busy,
                    onPressed: _next,
                  ),
                  if (_step > 0) ...[
                    const SizedBox(height: 12),
                    Pressable(
                      onTap: () => setState(() => _step--),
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
                          'Kembali',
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

  // ── Step 1 ────────────────────────────────────────────────────────────────

  Widget _character() {
    final risk = RiskLevel.evaluate(_answers);
    final (name, line) = switch (risk) {
      RiskLevel.low => ('Strategist', 'Moderat · Standar 3 misi/hari'),
      RiskLevel.medium => ('Penjaga', 'Waspada · Misi ringan 2/hari'),
      RiskLevel.high => ('Pemulih', 'Perlu perhatian · Misi ringan 2/hari'),
    };
    final income = switch (_answers['income']) {
      'fixed' => 'Tetap',
      'variable' => 'Tidak tetap',
      'none' => 'Belum ada',
      _ => 'Belum diisi',
    };
    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              k,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ),
          Text(
            v,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: HeroBackground(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.al(0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.track_changes_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        line,
                        style: TextStyle(
                          color: Colors.white.al(0.75),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Karakter dari asesmen kamu sudah tersinkron. Aplikasi akan menyesuaikan misi, materi dan nada pengingat.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              row('Misi utama', 'Dana darurat'),
              row('Penghasilan', income),
              row('Gaya bantuan', 'Checklist'),
            ],
          ),
        ),
      ],
    );
  }

  // ── Step 2 ────────────────────────────────────────────────────────────────

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6, top: 4),
    child: Text(
      t,
      style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
    ),
  );

  Widget _chip(String label, bool on, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: on ? AppColors.primary : AppColors.fill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: on ? Colors.white : AppColors.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );

  Widget _wallet() {
    const types = [
      (AccountType.cash, 'Kas'),
      (AccountType.bank, 'Bank'),
      (AccountType.ewallet, 'E-wallet'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label('Nama rekening'),
        AppTextField(
          controller: _walletName,
          hint: 'BCA Tabungan',
          containerColor: AppColors.fill,
          leadingIcon: Icon(
            Icons.account_balance_outlined,
            color: AppColors.textSecondary,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        _label('Jenis'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (t, l) in types)
              _chip(l, _walletType == t, () => setState(() => _walletType = t)),
          ],
        ),
        const SizedBox(height: 12),
        _label('Saldo awal'),
        AppTextField(
          controller: _walletBalance,
          hint: '0',
          prefix: 'Rp ',
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            const ThousandsFormatter(),
          ],
          containerColor: AppColors.fill,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Boleh dikosongkan. Kosong dicatat sebagai Belum diisi, bukan nol.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _label('Per tanggal'),
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.fill,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 12),
              Text(
                Dates.id(Dates.today(), 'dd MMMM yyyy'),
                style: TextStyle(color: AppColors.textPrimary, fontSize: 14),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Pressable(
          onTap: _walletFilled ? () => setState(_saveWallet) : null,
          scale: 0.98,
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primary.al(0.08),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              _walletsAdded > 0
                  ? '+ Tambah rekening lagi ($_walletsAdded tersimpan)'
                  : '+ Tambah rekening kedua',
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Step 3 ────────────────────────────────────────────────────────────────

  Widget _mission() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            IconBadge(
              Icons.shield_outlined,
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
                    'Dana darurat',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Misi utama dari asesmen',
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
      const SizedBox(height: 14),
      _label('Target'),
      AppTextField(
        controller: _goalTarget,
        hint: '15.000.000',
        prefix: 'Rp ',
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          const ThousandsFormatter(),
        ],
        containerColor: AppColors.fill,
      ),
      const SizedBox(height: 12),
      _label('Tenggat (opsional)'),
      GestureDetector(
        onTap: () async {
          final now = Dates.today();
          final d = await showDatePicker(
            context: context,
            initialDate: _goalDeadline ?? DateTime(now.year + 1, now.month),
            firstDate: now,
            lastDate: DateTime(now.year + 30),
          );
          if (d != null) setState(() => _goalDeadline = d);
        },
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.fill,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 12),
              Text(
                _goalDeadline == null
                    ? 'Pilih tanggal'
                    : Dates.id(_goalDeadline!, 'MMMM yyyy'),
                style: TextStyle(
                  color: _goalDeadline == null
                      ? AppColors.textMuted
                      : AppColors.textPrimary,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      AppCard(
        color: AppColors.primary.al(0.08),
        noBorder: true,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: AppColors.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Tujuan memakai alokasi: uang tidak berpindah rekening, hanya ditandai.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  // ── Step 4 ────────────────────────────────────────────────────────────────

  Widget _budget() {
    final income = _num(_income);
    Widget line(String name, int pct, Color c) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$name $pct%',
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 12),
                ),
              ),
              Text(
                'Rp ${idrGroup(income * pct / 100)}',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          AppProgressBar(
            progress: pct / 100,
            color: c,
            track: AppColors.fill,
            height: 7,
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label('Penghasilan per bulan'),
        AppTextField(
          controller: _income,
          hint: '6.500.000',
          prefix: 'Rp ',
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            const ThousandsFormatter(),
          ],
          containerColor: AppColors.fill,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Template budget 50/30/20',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              line('Kebutuhan', 50, AppColors.primary),
              line('Keinginan', 30, AppColors.primary),
              line('Tabungan', 20, AppColors.primary),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              IconBadge(
                Icons.notifications_none_rounded,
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
                      'Pengingat catat harian',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Nada: ringkas, pukul 20:00',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              AppSwitch(
                value: _reminder,
                onChanged: (v) => setState(() => _reminder = v),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
