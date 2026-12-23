import 'package:flutter/material.dart';

import '../../../core/nav/nav.dart';
import '../../../core/services/supa.dart';
import '../../../core/ui/components.dart';
import '../cloud_sync_engine.dart';
import '../cloud_sync_settings.dart';
import '../ledger_bridge.dart';

/// Optional cloud copy of captured transactions. Separate from auto-capture: capture works the same
/// with this off, and this is never switched on as a side effect of anything else.
class CloudSyncScreen extends StatefulWidget {
  final CloudSyncEngine? engine;

  /// Whether Supabase is configured in this build; defaults to the real configuration.
  final bool? configured;
  const CloudSyncScreen({super.key, this.engine, this.configured});

  @override
  State<CloudSyncScreen> createState() => _CloudSyncScreenState();
}

class _CloudSyncScreenState extends State<CloudSyncScreen> {
  CloudSyncEngine get _engine =>
      widget.engine ?? CloudSyncController.instance.engine;
  CloudSyncSettingsStore get _settings => _engine.settings;
  bool get _configured => widget.configured ?? Supa.isConfigured;

  /// The shared controller reports the result to the rest of the app; an injected engine (tests) runs directly.
  Future<SyncReport> _syncForced() => widget.engine == null
      ? CloudSyncController.instance.syncNow(force: true)
      : _engine.runOnce(force: true);

  SyncStats _stats = const SyncStats(0, 0);
  SyncReport? _report;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refreshStats();
  }

  Future<void> _refreshStats() async {
    try {
      final s = await _engine.bridge.stats();
      if (mounted) setState(() => _stats = s);
    } catch (_) {
      // The count is informational.
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      Snack.show('Terjadi masalah. Coba lagi nanti.', isError: true);
    }
    await _refreshStats();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _enable() async {
    final choice = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true, // above the shell bottom bar
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => const _OptInSheet(),
    );
    if (choice == null || !mounted) return;
    await _run(() async {
      final ok = await _engine.enable(includeExisting: choice);
      if (!ok) {
        Snack.show(
          'Sinkronisasi tidak dapat diaktifkan. Pastikan kamu sudah masuk.',
          isError: true,
        );
        return;
      }
      _report = await _syncForced();
    });
  }

  Future<void> _syncNow() => _run(() async {
    _report = await _syncForced();
  });

  Future<void> _disable() => _run(() async {
    if (!await _engine.disable()) {
      Snack.show('Pengaturan tidak dapat disimpan. Coba lagi.', isError: true);
    }
    _report = null;
  });

  Future<void> _purge() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus salinan cloud?'),
        content: const Text(
          'Semua transaksi tercatat yang sudah diunggah dihapus dari server. Data di perangkat ini tidak berubah.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await _run(() async {
      final n = await _engine.purgeCloudCopy();
      Snack.show('Salinan cloud dihapus ($n baris).');
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppTopBar(
      'Sinkron transaksi tercatat',
      onBack: () => AppNav.popOr(Routes.profile),
    ),
    body: ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final s = _settings.settings;
        final transport = _engine.transport;
        final signedIn = transport.userId != null;
        final otherAccount =
            s.enabled && signedIn && transport.userId != s.userId;
        final (
          String title,
          String body,
          IconData icon,
          Color color,
        ) = !s.enabled
            ? (
                'Mati',
                'Transaksi yang tercatat tetap di perangkat ini. Tidak ada yang dikirim ke server.',
                Icons.cloud_off_rounded,
                AppColors.textMuted,
              )
            : otherAccount
            ? (
                'Akun berbeda',
                'Sinkronisasi dinyalakan oleh akun lain di perangkat ini, jadi tidak ada yang dikirim. Matikan lalu aktifkan lagi dengan akun ini jika diinginkan.',
                Icons.person_off_rounded,
                AppColors.warning,
              )
            : !signedIn
            ? (
                'Perlu masuk',
                'Masuk ke akunmu agar sinkronisasi bisa berjalan. Selama belum masuk, tidak ada yang dikirim.',
                Icons.lock_outline_rounded,
                AppColors.warning,
              )
            : _report?.failed == true
            ? (
                'Akan dicoba lagi',
                'Pengiriman terakhir gagal. Data tetap aman di perangkat dan akan dikirim ulang otomatis.',
                Icons.sync_problem_rounded,
                AppColors.warning,
              )
            : (
                'Menyala',
                'Transaksi baru dan perubahan dikirim dalam kelompok kecil saat aplikasi dibuka.',
                Icons.cloud_done_rounded,
                AppColors.xpGreen,
              );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          children: [
            AppCard(
              child: Semantics(
                liveRegion: true,
                container: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(icon, color: color),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      body,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    if (s.enabled && !otherAccount) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Menunggu dikirim: ${_stats.pending}',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      if (_stats.rejected > 0)
                        Text(
                          'Ditolak server: ${_stats.rejected}',
                          style: TextStyle(
                            color: AppColors.warning,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                    if (_report?.failed == true &&
                        _report?.nextAttemptAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Percobaan berikutnya: ${_report!.nextAttemptAt!.toLocal().toString().substring(0, 16)}',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (_settings.unreadable) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Pengaturan tersimpan tidak bisa dibaca, jadi sinkronisasi dimatikan.',
                        style: TextStyle(
                          color: AppColors.warning,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (!s.enabled && signedIn && _configured)
                      PrimaryButton(
                        'Aktifkan sinkronisasi',
                        onPressed: _busy ? null : _enable,
                      ),
                    if (!s.enabled && !signedIn)
                      Text(
                        'Masuk dulu untuk mengaktifkan.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    if (s.enabled && !otherAccount && signedIn)
                      PrimaryButton(
                        'Sinkronkan sekarang',
                        loading: _busy,
                        onPressed: _busy ? null : _syncNow,
                      ),
                    if (s.enabled) ...[
                      const SizedBox(height: 8),
                      TonalButton(
                        'Matikan sinkronisasi',
                        onPressed: _busy ? null : _disable,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const _InfoCard(),
            if (signedIn) ...[
              const SizedBox(height: 16),
              TonalButton(
                'Hapus salinan cloud',
                color: AppColors.danger,
                onPressed: _busy ? null : _purge,
              ),
            ],
          ],
        );
      },
    ),
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard();

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Yang dikirim dan tidak dikirim',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Dikirim: jumlah, arah (masuk/keluar), jenis, mata uang, tanggal, nama merchant, dompet, dan status.\n\n'
          'Tidak pernah dikirim: isi notifikasi, kunci notifikasi, nama aplikasi bank, nomor referensi, atau data debug.\n\n'
          'Pencatatan otomatis tetap bekerja tanpa sinkronisasi, termasuk saat tidak ada internet. Mengaktifkan sinkronisasi tidak mengubah privasi pencatatan: notifikasi tetap diproses di perangkat.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ],
    ),
  );
}

/// The explicit opt-in. Returns true to include existing transactions, false for new ones only, null to cancel.
class _OptInSheet extends StatelessWidget {
  const _OptInSheet();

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
            'Aktifkan sinkronisasi?',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Salinan transaksi tercatat disimpan di akunmu di server. Yang dikirim hanya nilai transaksi (jumlah, arah, tanggal, merchant, dompet), tidak pernah isi notifikasi.\n\n'
            'Pilih apa yang dikirim:',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            'Hanya transaksi baru',
            onPressed: () => Navigator.of(context).pop(false),
          ),
          const SizedBox(height: 8),
          TonalButton(
            'Sertakan yang sudah tercatat',
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 8),
          Center(
            child: AppTextButton(
              'Batal',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    ),
  );
}
