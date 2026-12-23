import 'package:flutter/material.dart';

import '../../core/api/accounts_api.dart';
import '../../core/api/api_error.dart';
import '../../core/api/api_error_text.dart';
import '../../core/api/ledger_models.dart';
import '../../core/api/money.dart';
import '../../core/api/postgrest_gateway.dart';
import '../../core/api/supabase_accounts_api.dart';
import '../../core/demo/demo.dart';
import '../../core/model/pocket_category.dart';
import '../../core/nav/nav.dart';
import '../../core/services/local_stores.dart';
import '../../core/model/models.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/ui/components.dart';
import '../../core/ui/subnav.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../importer/inbox.dart';
import 'device_account_mapper.dart';
import 'money_text.dart';

String accountTypeLabel(LedgerAccountType t) => switch (t) {
  LedgerAccountType.cash => 'Kas',
  LedgerAccountType.bank => 'Bank',
  LedgerAccountType.ewallet => 'E-wallet',
  LedgerAccountType.savings => 'Tabungan',
  LedgerAccountType.credit => 'Kartu kredit / PayLater',
  LedgerAccountType.loan => 'Pinjaman',
  LedgerAccountType.investment => 'Investasi',
  LedgerAccountType.trading => 'Trading',
  LedgerAccountType.other => 'Lainnya',
};

/// Types offered when adding an account. Trading is an optional module and is not created from here.
const _addableTypes = [
  LedgerAccountType.cash,
  LedgerAccountType.bank,
  LedgerAccountType.ewallet,
  LedgerAccountType.savings,
  LedgerAccountType.credit,
  LedgerAccountType.loan,
  LedgerAccountType.investment,
  LedgerAccountType.other,
];

/// Rekening (S-16): where money lives or is owed, with balances computed by the server. Also offers a one-time,
/// repeatable upload of the accounts ("kantong") that exist only on this device.
class AccountsScreen extends StatefulWidget {
  final AccountsApi? api;
  final List<WalletPocket> Function()? devicePockets;
  final DateTime Function()? now;
  const AccountsScreen({super.key, this.api, this.devicePockets, this.now});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  late final AccountsApi _api =
      widget.api ??
      (kDemo
          ? DemoAccountsApi()
          : SupabaseAccountsApi(const SupabasePostgrestGateway()));
  List<WalletPocket> _pockets() =>
      (widget.devicePockets ?? WalletPocketService.getPockets)();
  DateTime _today() => (widget.now ?? DateTime.now)();

  List<LedgerAccount>? _accounts;
  ApiError? _error;
  bool _loading = true;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _api.listAccounts();
      if (mounted) {
        setState(() {
          _accounts = list;
          _loading = false;
        });
      }
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  PocketMapping get _mapping =>
      DeviceAccountMapper.map(_pockets(), today: _today());

  List<DeviceAccount> get _pending {
    final uploaded = {
      for (final a in _accounts ?? const <LedgerAccount>[]) ?a.legacyPocketId,
    };
    return _mapping.accounts
        .where((a) => !uploaded.contains(a.legacyId))
        .toList();
  }

  Future<void> _openForm({LedgerAccount? account}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true, // above the shell bottom bar
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => _AccountForm(api: _api, account: account),
    );
    if (saved == true) await _load();
  }

  Future<void> _upload(
    List<DeviceAccount> items,
    List<PocketProblem> problems,
  ) async {
    final go = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true, // above the shell bottom bar
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => _UploadPreview(items: items, problems: problems),
    );
    if (go != true || !mounted) return;
    setState(() => _uploading = true);
    try {
      final results = await _api.uploadDeviceAccounts(items);
      final created = results
          .where((r) => r.outcome == UploadOutcome.created)
          .length;
      final existed = results
          .where((r) => r.outcome == UploadOutcome.exists)
          .length;
      final rejected = results
          .where((r) => r.outcome == UploadOutcome.rejected)
          .length;
      Snack.show(
        [
          if (created > 0) '$created rekening tersimpan',
          if (existed > 0) '$existed sudah ada',
          if (rejected > 0) '$rejected ditolak',
        ].join(' · '),
        isError: rejected > 0,
      );
      await _load();
    } on ApiError catch (e) {
      Snack.show(apiErrorText(e.code), isError: true);
    }
    if (mounted) setState(() => _uploading = false);
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _accounts;
    final assets = [...?accounts?.where((a) => !a.isLiability)];
    final debts = [...?accounts?.where((a) => a.isLiability)];
    final mapping = accounts == null ? null : _mapping;
    final pending = accounts == null ? const <DeviceAccount>[] : _pending;
    final problems = mapping?.problems ?? const <PocketProblem>[];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            MediaQuery.of(context).padding.top + 16,
            16,
            40,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Catatan',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.8,
                        ),
                      ),
                      Text(
                        'Saldo dan kecocokan tiap rekening',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (accounts != null)
                  Tooltip(
                    message: 'Tambah rekening',
                    child: GestureDetector(
                      onTap: () => _openForm(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          shape: BoxShape.circle,
                          boxShadow: softShadow(),
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          color: AppColors.textPrimary,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            CatatanSubnav(
              current: Routes.accounts,
              waiting: InboxStore.instance.pendingOnly,
            ),
            const SizedBox(height: 14),
            if (accounts != null && accounts.isNotEmpty) ...[
              _TotalCard(assets: assets, debts: debts),
              const SizedBox(height: 18),
            ],
            if (_loading && accounts == null) const _Skeleton(),
            if (_error != null) _ErrorCard(error: _error!, onRetry: _load),
            if (accounts != null && (pending.isNotEmpty || problems.isNotEmpty))
              _UploadBanner(
                busy: _uploading,
                count: pending.length,
                problems: problems.length,
                onPressed: () => _upload(pending, problems),
              ),
            if (accounts != null && accounts.isEmpty && pending.isEmpty)
              AppCard(
                child: Text(
                  'Mulai dengan satu rekening. Cukup nama dan jenisnya; saldo awal boleh dikosongkan.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            if (assets.isNotEmpty)
              _Group(
                title: 'Aset',
                accounts: assets,
                onTap: (a) => _openForm(account: a),
              ),
            if (debts.isNotEmpty)
              _Group(
                title: 'Utang',
                accounts: debts,
                onTap: (a) => _openForm(account: a),
              ),
            if (accounts != null && widget.api == null)
              const _RecentTransactions(),
            const SizedBox(height: 16),
            if (accounts != null)
              PrimaryButton('Tambah rekening', onPressed: () => _openForm()),
            const SizedBox(height: 70),
          ],
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat rekening',
    child: Column(
      children: [
        for (var i = 0; i < 3; i++)
          Container(
            height: 64,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: AppColors.fill,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
      ],
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  final ApiError error;
  final VoidCallback onRetry;
  const _ErrorCard({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) => AppCard(
    child: Semantics(
      liveRegion: true,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            apiErrorText(error.code),
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              height: 1.4,
            ),
          ),
          if (error.code.retryable) ...[
            const SizedBox(height: 12),
            TonalButton('Coba lagi', onPressed: onRetry),
          ],
        ],
      ),
    ),
  );
}

class _UploadBanner extends StatelessWidget {
  final bool busy;
  final int count;
  final int problems;
  final VoidCallback onPressed;
  const _UploadBanner({
    required this.busy,
    required this.count,
    required this.problems,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Rekening di perangkat ini',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (count > 0) '$count rekening belum tersimpan di akunmu.',
              if (problems > 0)
                '$problems tidak bisa disimpan; lihat alasannya di pratinjau.',
            ].join(' '),
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            'Lihat dan simpan',
            loading: busy,
            onPressed: busy ? null : onPressed,
          ),
        ],
      ),
    ),
  );
}

class _Group extends StatelessWidget {
  final String title;
  final List<LedgerAccount> accounts;
  final ValueChanged<LedgerAccount> onTap;
  const _Group({
    required this.title,
    required this.accounts,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              for (final a in accounts)
                _AccountRow(account: a, onTap: () => onTap(a)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// "Total aset" with the debt under it; only accounts whose balance the server returned are summed.
class _TotalCard extends StatelessWidget {
  final List<LedgerAccount> assets;
  final List<LedgerAccount> debts;
  const _TotalCard({required this.assets, required this.debts});

  @override
  Widget build(BuildContext context) {
    final total = assets.fold<int>(0, (a, e) => a + (e.balance?.minor ?? 0));
    final owed = debts
        .fold<int>(0, (a, e) => a + (e.balance?.minor ?? 0))
        .abs();
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total aset',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            formatMoney(Money.ofMinor(total)),
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 28,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
            ),
          ),
          if (owed > 0) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  'Total utang  ',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
                Text(
                  formatMoney(Money.ofMinor(owed)),
                  style: TextStyle(
                    color: AppColors.danger,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  final LedgerAccount account;
  final VoidCallback onTap;
  const _AccountRow({required this.account, required this.onTap});

  (IconData, Color) _look() => switch (account.type) {
    LedgerAccountType.bank => (
      Icons.account_balance_outlined,
      AppColors.primary,
    ),
    LedgerAccountType.ewallet => (
      Icons.account_balance_wallet_outlined,
      AppColors.xpGreen,
    ),
    LedgerAccountType.cash => (Icons.local_cafe_outlined, AppColors.gold),
    LedgerAccountType.savings => (
      Icons.savings_outlined,
      const Color(0xFF1FA89A),
    ),
    LedgerAccountType.credit ||
    LedgerAccountType.loan => (Icons.credit_card_outlined, AppColors.danger),
    LedgerAccountType.investment ||
    LedgerAccountType.trading => (Icons.show_chart_rounded, AppColors.primary),
    LedgerAccountType.other => (
      Icons.account_balance_wallet_outlined,
      AppColors.primary,
    ),
  };

  Widget _chip(String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: c.al(0.12),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      t,
      style: TextStyle(color: c, fontSize: 10, fontWeight: FontWeight.w700),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final b = account.balance;
    final amount = b == null
        ? ''
        : (account.isLiability ? 'Utang ${formatMoney(-b)}' : formatMoney(b));
    final unknown = !account.openingBalanceKnown;
    final shown = unknown && account.isLiability ? 'Belum diisi' : amount;
    final (icon, tone) = _look();
    return Semantics(
      button: true,
      label:
          '${account.name}, ${accountTypeLabel(account.type)}${amount.isEmpty ? '' : ', $amount'}${unknown ? ', saldo awal belum diisi' : ''}',
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  IconBadge(icon, color: tone, size: 44, radius: 12),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.name,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          accountTypeLabel(account.type),
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (shown.isNotEmpty)
                        Text(
                          shown,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      const SizedBox(height: 4),
                      // Nothing reconciles balances against a statement yet, so a known balance is "not checked".
                      if (unknown)
                        _chip('Saldo awal belum diisi', AppColors.primary)
                      else
                        _chip('Belum dicek', AppColors.textSecondary),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UploadPreview extends StatelessWidget {
  final List<DeviceAccount> items;
  final List<PocketProblem> problems;
  const _UploadPreview({required this.items, required this.problems});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SheetHandle(),
          const SizedBox(height: 16),
          Text(
            'Simpan rekening ke akunmu?',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Nama, jenis, dan saldo awal rekening ini disimpan di akunmu. Mengirim ulang tidak membuat rekening ganda. '
            'Saldo awal 0 disimpan sebagai "belum diisi", bukan nol pasti.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          for (final a in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${a.name} · ${accountTypeLabel(a.type)}',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    a.openingKnown
                        ? (a.type.isLiability
                              ? 'Utang ${formatMoney(-a.openingBalance)}'
                              : formatMoney(a.openingBalance))
                        : 'Belum diisi',
                    style: TextStyle(
                      color: a.openingKnown
                          ? AppColors.textPrimary
                          : AppColors.textMuted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          if (problems.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Tidak bisa disimpan',
              style: TextStyle(
                color: AppColors.warning,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final p in problems)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${p.name.isEmpty ? p.pocketId : p.name}: ${p.reason}',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 16),
          if (items.isNotEmpty)
            PrimaryButton(
              'Simpan ${items.length} rekening',
              onPressed: () => Navigator.of(context).pop(true),
            ),
          const SizedBox(height: 8),
          Center(
            child: AppTextButton(
              items.isEmpty ? 'Tutup' : 'Batal',
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AccountForm extends StatefulWidget {
  final AccountsApi api;
  final LedgerAccount? account;
  const _AccountForm({required this.api, required this.account});

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  late final TextEditingController _name = TextEditingController(
    text: widget.account?.name ?? '',
  );
  late final TextEditingController _opening = TextEditingController(
    text: widget.account != null && widget.account!.openingBalanceKnown
        ? formatMoney(
            widget.account!.isLiability
                ? -widget.account!.openingBalance
                : widget.account!.openingBalance,
          ).replaceFirst('Rp ', '')
        : '',
  );
  late LedgerAccountType _type = widget.account?.type ?? LedgerAccountType.bank;
  late bool _liquid = widget.account?.isLiquid ?? true;
  String? _nameError;
  String? _openingError;
  String? _formError;
  bool _saving = false;

  bool get _editing => widget.account != null;

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _nameError = _openingError = _formError = null;
    });
    final name = _name.text.trim();
    if (name.isEmpty || name.length > 80) {
      setState(() => _nameError = 'Isi nama rekening (maksimal 80 karakter).');
      return;
    }
    Money? opening;
    final raw = _opening.text.trim();
    if (raw.isNotEmpty) {
      final parsed = parseMoneyInput(raw);
      if (parsed == null) {
        setState(
          () => _openingError =
              'Jumlah tidak valid. Contoh: 1.500.000 atau 25000,50',
        );
        return;
      }
      opening = _type.isLiability ? -parsed : parsed;
    }

    setState(() => _saving = true);
    try {
      if (_editing) {
        final a = widget.account!;
        final patch = AccountPatch(
          name: name == a.name ? null : name,
          openingBalance:
              opening != null &&
                  (opening != a.openingBalance || !a.openingBalanceKnown)
              ? opening
              : null,
          isLiquid: _liquid == a.isLiquid ? null : _liquid,
        );
        if (!patch.isEmpty) await widget.api.updateAccount(a.id, patch);
      } else {
        await widget.api.createAccount(
          AccountDraft(
            name: name,
            type: _type,
            openingBalance: opening,
            isLiquid: _liquid && !_type.isLiability,
          ),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _formError = apiErrorText(e.code);
          _saving = false;
        });
      }
    }
  }

  Future<void> _archive() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Arsipkan rekening?'),
        content: const Text(
          'Rekening disembunyikan dari daftar. Riwayat transaksinya tetap tersimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Arsipkan'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    setState(() => _saving = true);
    try {
      await widget.api.archiveAccount(widget.account!.id);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _formError = apiErrorText(e.code);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final owed = _type.isLiability;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetHandle(),
              const SizedBox(height: 16),
              Text(
                _editing ? 'Ubah rekening' : 'Tambah rekening',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _name,
                label: 'Nama rekening',
                hint: 'Contoh: BCA, GoPay, Dompet',
                isError: _nameError != null,
                supportingText: _nameError,
              ),
              const SizedBox(height: 12),
              if (_editing)
                Text(
                  'Jenis: ${accountTypeLabel(_type)}. Jenis dan mata uang tidak bisa diubah setelah ada transaksi.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in _addableTypes)
                      ChoiceChip(
                        label: Text(accountTypeLabel(t)),
                        selected: _type == t,
                        onSelected: (_) => setState(() {
                          _type = t;
                          _liquid =
                              !t.isLiability &&
                              t != LedgerAccountType.investment;
                        }),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _opening,
                label: owed ? 'Jumlah utang saat ini' : 'Saldo awal',
                hint: 'Kosongkan jika belum tahu',
                prefix: 'Rp ',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                isError: _openingError != null,
                supportingText:
                    _openingError ??
                    (_editing && widget.account!.openingBalanceKnown
                        ? 'Mengosongkan tidak mengubah saldo yang sudah diisi.'
                        : null),
              ),
              if (!owed) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Termasuk dana siap pakai (likuid)',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    AppSwitch(
                      value: _liquid,
                      onChanged: (v) => setState(() => _liquid = v),
                    ),
                  ],
                ),
              ],
              if (_formError != null) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _formError!,
                    style: TextStyle(color: AppColors.danger, fontSize: 13),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                'Simpan',
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
              if (_editing) ...[
                const SizedBox(height: 8),
                Center(
                  child: AppTextButton(
                    'Arsipkan rekening',
                    color: AppColors.danger,
                    onPressed: _saving ? null : _archive,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Finology-style account card for the horizontal carousel.
/// "Transaksi" list under the account cards, grouped by day.
class _RecentTransactions extends StatefulWidget {
  const _RecentTransactions();
  @override
  State<_RecentTransactions> createState() => _RecentTransactionsState();
}

class _RecentTransactionsState extends State<_RecentTransactions> {
  List<TransactionModel> _txs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = AuthStore.current.userId;
    if (uid == null) return;
    try {
      final list = await UserStatsService.fetchTransactions(uid);
      if (mounted) setState(() => _txs = list.take(12).toList());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_txs.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Transaksi',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < _txs.length; i++) ...[
          if (i == 0 || !Dates.sameDay(_txs[i].date, _txs[i - 1].date))
            Padding(
              padding: EdgeInsets.only(
                top: i == 0 ? 0 : 10,
                bottom: 8,
                left: 2,
              ),
              child: Text(
                Dates.id(_txs[i].date, 'dd MMM yyyy'),
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          _row(_txs[i]),
        ],
      ],
    );
  }

  Widget _row(TransactionModel tx) {
    final income = tx.type == 'income';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: softShadow(),
      ),
      child: Row(
        children: [
          IconBadge(
            income ? Icons.south_west_rounded : Icons.north_east_rounded,
            color: income ? AppColors.xpGreen : AppColors.primary,
            size: 42,
            radius: 12,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              tx.category ?? 'Tanpa kategori',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '${income ? '+' : '-'}Rp ${idrGroup(tx.amount)}',
            style: TextStyle(
              color: income ? AppColors.xpGreen : AppColors.danger,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
