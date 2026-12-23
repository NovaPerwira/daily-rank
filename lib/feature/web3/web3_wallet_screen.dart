import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../auth/web3_identity.dart';
import 'web3_tracking.dart';

/// Exact on-chain decimals (e.g. 0.000021000000000001) trimmed for display.
String _shortAmount(String amount) {
  final v = double.tryParse(amount);
  if (v == null) return amount;
  if (v == 0) return amount;
  if (v >= 1000) return idrGroup(v);
  var s = double.parse(v.toStringAsPrecision(6)).toString();
  if (s.contains('e')) s = v.toStringAsFixed(8);
  if (s.contains('.'))
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s;
}

/// On-chain activity of a wallet-login account, recorded automatically.
class Web3WalletScreen extends StatefulWidget {
  const Web3WalletScreen({super.key});
  @override
  State<Web3WalletScreen> createState() => _Web3WalletScreenState();
}

class _Web3WalletScreenState extends State<Web3WalletScreen> {
  @override
  void initState() {
    super.initState();
    Web3TrackingController.instance.reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppTopBar(
      'Web3 Wallet',
      onBack: () => AppNav.popOr(Routes.profile),
      containerColor: Colors.transparent,
    ),
    body: ListenableBuilder(
      listenable: Web3TrackingController.instance,
      builder: (context, _) {
        final t = Web3TrackingController.instance.state;
        return t.isWalletAccount
            ? _TrackedWallet(t)
            : const _NotWalletAccount();
      },
    ),
  );
}

class _TrackedWallet extends StatelessWidget {
  final Web3State tracking;
  const _TrackedWallet(this.tracking);

  String _syncLabel(Web3WalletInfo? wallet) {
    if (tracking.syncing) return 'Menyinkronkan…';
    final last = wallet?.lastSyncedAt;
    if (last == null) return 'Menunggu sinkronisasi pertama';
    final diff = DateTime.now().difference(last);
    if (diff.inMinutes < 1) return 'Disinkron barusan';
    if (diff.inHours < 1) return 'Disinkron ${diff.inMinutes} menit lalu';
    if (diff.inDays < 1) return 'Disinkron ${diff.inHours} jam lalu';
    return 'Disinkron ${Dates.id(last, 'd MMM, HH:mm')}';
  }

  @override
  Widget build(BuildContext context) {
    final wallet = tracking.wallets.firstOrNull;
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final recent = tracking.activity
        .where((a) => a.occurredAt.isAfter(cutoff))
        .toList();
    final inflow = recent
        .where((a) => a.netIdr > 0)
        .fold(0, (s, a) => s + a.netIdr);
    final outflow = recent.fold(
      0,
      (s, a) => s + (a.netIdr < 0 ? -a.netIdr : 0) + a.gasIdr,
    );
    final address = wallet?.address ?? AuthStore.current.walletAddress ?? '';
    final active = wallet?.trackingEnabled ?? true;
    return RefreshIndicator(
      onRefresh: () => Web3TrackingController.instance.sync(force: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF8B5CF6).al(0.35),
                  AppColors.primary.al(0.2),
                ],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF8B5CF6).al(0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('💎', style: TextStyle(fontSize: 26)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            shortAddress(address),
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'monospace',
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _syncLabel(wallet),
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Salin alamat',
                      icon: Icon(
                        Icons.copy_rounded,
                        color: AppColors.textSecondary,
                        size: 18,
                      ),
                      onPressed: address.isEmpty
                          ? null
                          : () {
                              Clipboard.setData(ClipboardData(text: address));
                              Snack.show('Alamat disalin');
                            },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Chip(
                      active ? '● AUTO-TRACK AKTIF' : '❚❚ DIJEDA',
                      active ? AppColors.xpGreen : AppColors.warning,
                    ),
                    for (final n in chainNames.values)
                      _Chip(n, AppColors.textSecondary),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  'Masuk · 30 hari',
                  rupiah(inflow),
                  AppColors.xpGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Stat(
                  'Keluar + gas · 30 hari',
                  rupiah(outflow),
                  AppColors.danger,
                ),
              ),
            ],
          ),
          if (tracking.error != null || wallet?.lastError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.al(0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.warning.al(0.3)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.sync_problem_rounded,
                    color: AppColors.warning,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tracking.error ??
                          'Sebagian jaringan belum tersinkron. Dicoba lagi otomatis.',
                      style: TextStyle(color: AppColors.warning, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (wallet != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.cardBorder, width: 1.2),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Catat otomatis ke Transaksi',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Kirim, terima, swap & biaya gas masuk ke dompet "Web3 Wallet".',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppSwitch(
                    value: wallet.trackingEnabled,
                    onChanged: (v) async {
                      try {
                        await Web3TrackingController.instance.setTracking(
                          wallet,
                          v,
                        );
                      } catch (_) {}
                    },
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          Text(
            'AKTIVITAS ON-CHAIN',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 8),
          if (tracking.activity.isEmpty)
            _EmptyActivity(tracking.syncing || wallet == null),
          for (final a in tracking.activity) _ActivityTile(a),
        ],
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  final Web3Activity a;
  const _ActivityTile(this.a);

  @override
  Widget build(BuildContext context) {
    final (icon, color, title) = switch (a.kind) {
      'receive' => (Icons.south_west_rounded, AppColors.xpGreen, 'Diterima'),
      'send' => (Icons.north_east_rounded, AppColors.danger, 'Dikirim'),
      'swap' => (Icons.swap_horiz_rounded, AppColors.info, 'Swap'),
      'failed' => (
        Icons.error_outline_rounded,
        AppColors.warning,
        'Transaksi gagal',
      ),
      _ => (
        Icons.widgets_outlined,
        AppColors.textSecondary,
        'Interaksi kontrak',
      ),
    };
    final legs = a.legs
        .map(
          (l) =>
              '${l.incoming ? '+' : '−'}${_shortAmount(l.amount)} ${l.symbol}',
        )
        .join('  ');
    final total = a.netIdr - a.gasIdr;
    final url = a.explorerUrl;
    return InkWell(
      onTap: url == null
          ? null
          : () => launchUrl(url, mode: LaunchMode.externalApplication),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.al(0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (legs.isNotEmpty) legs,
                      a.chainName,
                      Dates.id(a.occurredAt, 'd MMM HH:mm'),
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${total > 0 ? '+' : (total < 0 ? '−' : '')}${rupiah(total.abs())}',
                  style: TextStyle(
                    color: total > 0
                        ? AppColors.xpGreen
                        : AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (a.gasIdr > 0)
                  Text(
                    'gas ${rupiah(a.gasIdr)}',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NotWalletAccount extends StatelessWidget {
  const _NotWalletAccount();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        Icon(
          Icons.account_balance_wallet_outlined,
          color: AppColors.primaryLight,
          size: 56,
        ),
        const SizedBox(height: 16),
        Text(
          'Pelacakan on-chain otomatis',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Fitur ini khusus akun yang masuk dengan Web3 Wallet. Alamat wallet diverifikasi saat '
          'masuk, lalu kiriman, penerimaan, swap stablecoin, dan biaya gas di Ethereum, Polygon, '
          'Arbitrum, Base, Optimism, dan BNB Chain dicatat ke Transaksi tanpa input manual.\n\n'
          'Akunmu saat ini memakai email atau Google. Untuk mencoba, keluar lalu pilih '
          '"Lanjut dengan Web3 Wallet" — ini membuat akun terpisah.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary, height: 1.6),
        ),
      ],
    ),
  );
}

class _EmptyActivity extends StatelessWidget {
  final bool syncing;
  const _EmptyActivity(this.syncing);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      children: [
        if (syncing)
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          Icon(Icons.inbox_outlined, color: AppColors.textMuted, size: 36),
        const SizedBox(height: 12),
        Text(
          syncing
              ? 'Mengambil riwayat 30 hari terakhir…'
              : 'Belum ada aktivitas. Transaksi baru akan muncul otomatis.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textMuted),
        ),
      ],
    ),
  );
}

class _Stat extends StatelessWidget {
  final String label, value;
  final Color color;
  const _Stat(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.cardBorder, width: 1.2),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          style: TextStyle(
            color: color,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

class _Chip extends StatelessWidget {
  final String text;
  final Color color;
  const _Chip(this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.al(0.12),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );
}
