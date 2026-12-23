import 'package:flutter/material.dart' hide Banner;
import 'package:url_launcher/url_launcher.dart';

import '../../core/nav/nav.dart';
import '../../core/services/ai_quota.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../journey/journey_ui.dart';
import 'membership_policy.dart';
import 'membership_store.dart';

String _formatDate(int ms) =>
    Dates.id(DateTime.fromMillisecondsSinceEpoch(ms), 'd MMMM yyyy');

String? _formatResetTime(String? iso) {
  if (iso == null) return null;
  final d = DateTime.tryParse(iso);
  return d == null ? null : Dates.id(d.toLocal(), 'd MMM, HH:mm');
}

/// "LifeRank Pendamping": optional support for people who found the app useful. The free app stays complete.
class MembershipScreen extends StatefulWidget {
  const MembershipScreen({super.key});
  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MembershipStore.instance.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from the Play purchase sheet / Play subscription settings: re-check what Play and the server say.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) MembershipStore.instance.refresh();
  }

  Future<void> _openPlaySubscriptions() async {
    final uri = Uri.parse(
      'https://play.google.com/store/account/subscriptions?sku=${Uri.encodeComponent(MembershipConfig.productId)}',
    );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      MembershipStore.instance,
      AuthStore.instance,
      AiQuotaStore.quota,
    ]),
    builder: (context, _) {
      final ui = MembershipStore.instance.state;
      final isMember =
          ui.userId == AuthStore.current.userId &&
          MembershipStore.instance.isPendampingNow(ui);
      final busy =
          ui.flow.kind == FlowKind.launching ||
          ui.flow.kind == FlowKind.verifying;
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppTopBar(
          'LifeRank Pendamping',
          onBack: () => AppNav.popOr(Routes.profile),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Catatan, budget, tujuan, belajar, XP, dan rank di LifeRank tetap gratis. Pendamping adalah pilihan untuk kamu yang merasa terbantu dan ingin ruang bantuan AI yang lebih lega. Tidak wajib, kapan saja boleh berhenti.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              _StatusCard(
                ui: ui,
                isMember: isMember,
                quota: AiQuotaStore.quota.value,
                onRetry: () => MembershipStore.instance.refresh(),
              ),
              if (ui.flow.message != null) ...[
                const SizedBox(height: 12),
                _FlowBanner(
                  flow: ui.flow,
                  onDismiss: MembershipStore.instance.dismissFlow,
                ),
              ],
              if (ui.foreignPurchase) ...[
                const SizedBox(height: 12),
                const _Note(
                  'Google Play di perangkat ini punya langganan LifeRank yang terhubung ke akun LifeRank lain. Langganan itu tidak bisa dipakai di akun ini.',
                ),
              ],
              const SizedBox(height: 12),
              _ComparisonCard(allowances: ui.allowances),
              if (!isMember) ...[
                const SizedBox(height: 12),
                _PlansSection(ui: ui),
              ],
              const SizedBox(height: 12),
              TonalButton(
                'Pulihkan pembelian',
                enabled: !busy && !ui.loading,
                onPressed: () =>
                    MembershipStore.instance.refresh(explicit: true),
              ),
              const SizedBox(height: 4),
              AppTextButton(
                'Kelola atau batalkan langganan di Google Play',
                onPressed: _openPlaySubscriptions,
                fontSize: 14,
                weight: FontWeight.w600,
              ),
              const SizedBox(height: 12),
              Text(
                'Pembayaran diproses Google Play dan diperpanjang otomatis sampai kamu membatalkannya di Google Play. Setelah dibatalkan, aksesmu tetap berjalan sampai akhir periode yang sudah dibayar. Pendamping tidak memberi uang, XP tambahan, rank lebih cepat, atau hasil investasi.',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                isMember ? 'Kembali' : 'Tetap lanjut gratis',
                onPressed: () => AppNav.popOr(Routes.profile),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _StatusCard extends StatelessWidget {
  final MembershipUiState ui;
  final bool isMember;
  final AiQuota? quota;
  final VoidCallback onRetry;
  const _StatusCard({
    required this.ui,
    required this.isMember,
    required this.quota,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final exp = ui.snapshot.expiresAtMs;
    final reset = _formatResetTime(quota?.resetsAt);
    return AppCard(
      border: isMember ? AppColors.primary.al(0.5) : AppColors.cardBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Status akunmu'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  isMember
                      ? 'Pendamping'
                      : (ui.unconfirmed ? 'Belum terkonfirmasi' : 'Gratis'),
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (ui.loading)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: AppColors.primary,
                    strokeWidth: 2,
                  ),
                ),
            ],
          ),
          Text(
            MembershipPolicy.describe(ui.snapshot, isMember),
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          if (isMember && exp != null) ...[
            const SizedBox(height: 4),
            Text(
              ui.snapshot.autoRenewing
                  ? 'Perpanjangan otomatis berikutnya sekitar ${_formatDate(exp)}'
                  : 'Akses sampai ${_formatDate(exp)} (tidak diperpanjang otomatis)',
              style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
            ),
          ],
          if (ui.answered &&
              !ui.snapshot.verified &&
              !ui.statusFailed &&
              !ui.loading) ...[
            const SizedBox(height: 4),
            Text(
              'Server belum bisa memverifikasi langgananmu ke Google Play. Kalau kamu sudah berlangganan, aksesmu belum ditampilkan di sini. Fitur gratis tetap bisa dipakai.',
              style: TextStyle(color: AppColors.warning, fontSize: 12),
            ),
            AppTextButton(
              'Coba lagi',
              onPressed: onRetry,
              fontSize: 13,
              weight: FontWeight.w600,
            ),
          ],
          if (quota != null) ...[
            const SizedBox(height: 10),
            Text(
              'Jatah AI hari ini: ${quota!.used} dari ${quota!.limit} terpakai, sisa ${quota!.remaining}',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              'Dipakai bersama oleh Coach, Umpan Balik AI, dan baca struk dengan AI.${reset == null ? '' : ' Jatah diperbarui $reset.'}',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                height: 1.35,
              ),
            ),
          ],
          if (ui.statusFailed) ...[
            const SizedBox(height: 8),
            Text(
              'Tidak bisa memuat status dari server. Fitur gratis tetap bisa dipakai.',
              style: TextStyle(color: AppColors.warning, fontSize: 12),
            ),
            AppTextButton(
              'Coba lagi',
              onPressed: onRetry,
              fontSize: 13,
              weight: FontWeight.w600,
            ),
          ],
        ],
      ),
    );
  }
}

class _FlowBanner extends StatelessWidget {
  final PurchaseFlow flow;
  final VoidCallback onDismiss;
  const _FlowBanner({required this.flow, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final color = switch (flow.kind) {
      FlowKind.verified => AppColors.xpGreen,
      FlowKind.failed => AppColors.danger,
      _ => AppColors.primary,
    };
    final busy =
        flow.kind == FlowKind.launching || flow.kind == FlowKind.verifying;
    return AppCard(
      border: color.al(0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (busy) ...[
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: color,
                    strokeWidth: 2,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  flow.message ?? '',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (!busy) AppTextButton('Tutup', onPressed: onDismiss, fontSize: 13),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);
  @override
  Widget build(BuildContext context) => AppCard(
    child: Text(
      text,
      style: TextStyle(
        color: AppColors.textSecondary,
        fontSize: 12,
        height: 1.4,
      ),
    ),
  );
}

class _ComparisonCard extends StatelessWidget {
  final (int, int)? allowances;
  const _ComparisonCard({required this.allowances});

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CardTitle('Gratis dan Pendamping'),
        const SizedBox(height: 8),
        const _CompareRow('', 'Gratis', 'Pendamping', header: true),
        const _CompareRow(
          'Catat transaksi manual, budget & tujuan dasar',
          '✓',
          '✓',
        ),
        const _CompareRow('Literasi keuangan, kuis, XP & rank', '✓', '✓'),
        const _CompareRow(
          'Catch-up, review mingguan & bulanan dasar',
          '✓',
          '✓',
        ),
        const _CompareRow(
          'Ekspor data, impor file & OCR di perangkat',
          '✓',
          '✓',
        ),
        _CompareRow(
          'Jatah AI per hari (Coach, Umpan Balik, baca struk AI)',
          allowances?.$1.toString() ?? '–',
          allowances?.$2.toString() ?? '–',
        ),
        const _CompareRow(
          'Tinjauan pribadi AI untuk review bulanan',
          'Sesuai jatah AI',
          'Sesuai jatah AI',
        ),
        const SizedBox(height: 6),
        Text(
          allowances == null
              ? 'Jumlah jatah dimuat dari server. Tanda – berarti belum bisa dimuat.'
              : 'Jatah dihitung server per hari dan diperbarui tengah malam UTC. Bukan tanpa batas.',
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 11,
            height: 1.35,
          ),
        ),
      ],
    ),
  );
}

class _CompareRow extends StatelessWidget {
  final String label;
  final String free;
  final String paid;
  final bool header;
  const _CompareRow(this.label, this.free, this.paid, {this.header = false});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          flex: 16,
          child: Text(
            label,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              height: 1.3,
            ),
          ),
        ),
        Expanded(
          flex: 8,
          child: Text(
            free,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: header ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        Expanded(
          flex: 9,
          child: Text(
            paid,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 12,
              fontWeight: header ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _PlansSection extends StatelessWidget {
  final MembershipUiState ui;
  const _PlansSection({required this.ui});

  @override
  Widget build(BuildContext context) {
    final plans = ui.plans;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pilihan langganan',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        switch (plans) {
          PlansLoading() => Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  color: AppColors.primary,
                  strokeWidth: 2,
                ),
              ),
            ),
          ),
          PlansUnavailable(:final reason) => AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Langganan belum bisa dibeli saat ini',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  reason,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                AppTextButton(
                  'Coba muat ulang',
                  onPressed: () => MembershipStore.instance.refresh(),
                  fontSize: 13,
                  weight: FontWeight.w600,
                ),
              ],
            ),
          ),
          PlansAvailable(:final options) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ui.unconfirmed) ...[
                const _Note(
                  'Status akunmu belum bisa dikonfirmasi, jadi pembelian dinonaktifkan sementara supaya kamu tidak ditagih dua kali. Coba muat ulang.',
                ),
                AppTextButton(
                  'Coba muat ulang',
                  onPressed: () => MembershipStore.instance.refresh(),
                  fontSize: 13,
                  weight: FontWeight.w600,
                ),
              ] else if (!ui.purchaseAvailable && !ui.loading) ...[
                const _Note(
                  'Harga sudah dimuat dari Google Play, tetapi server verifikasi pembelian belum siap. Pembelian dinonaktifkan supaya kamu tidak membayar tanpa kepastian aktif.',
                ),
                AppTextButton(
                  'Coba muat ulang',
                  onPressed: () => MembershipStore.instance.refresh(),
                  fontSize: 13,
                  weight: FontWeight.w600,
                ),
              ],
              for (final o in options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${o.formattedPrice} ${o.renewalLabel}',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Diperpanjang otomatis ${o.renewalLabel} sampai kamu membatalkannya di Google Play.',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 10),
                        PrimaryButton(
                          'Pilih paket ${o.renewalLabel}',
                          enabled: ui.canPurchase,
                          loading:
                              ui.flow.kind == FlowKind.launching ||
                              ui.flow.kind == FlowKind.verifying,
                          onPressed: () =>
                              MembershipStore.instance.startPurchase(o),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        },
      ],
    );
  }
}

/// Shown once after a weekly/monthly review was really completed. Celebrates the work, offers more help,
/// never blocks, and is easy to dismiss.
class PendampingInviteCard extends StatelessWidget {
  final VoidCallback onOpen;
  final VoidCallback onDismiss;
  const PendampingInviteCard({
    super.key,
    required this.onOpen,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) => AppCard(
    border: AppColors.primary.al(0.45),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Review selesai, kerja bagus 👏',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Kalau kamu ingin pendamping tambahan untuk membaca polamu, LifeRank Pendamping memberi jatah AI harian yang lebih besar. Semua fitur yang kamu pakai sekarang tetap gratis.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: TonalButton('Lihat Pendamping', onPressed: onOpen)),
            AppTextButton(
              'Nanti saja',
              onPressed: onDismiss,
              fontSize: 14,
              weight: FontWeight.w600,
            ),
          ],
        ),
      ],
    ),
  );
}
