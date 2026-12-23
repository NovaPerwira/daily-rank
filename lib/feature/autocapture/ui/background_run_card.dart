import 'package:flutter/material.dart';

import '../../../core/nav/nav.dart';
import '../../../core/ui/components.dart';
import '../background_run.dart';

/// "Keep running in the background": the battery exemption (state read from Android) and, on phones whose
/// maker adds its own autostart manager, a shortcut to that page. Renders nothing off Android.
class BackgroundRunCard extends StatefulWidget {
  final BackgroundRunStore? store;
  const BackgroundRunCard({super.key, this.store});

  @override
  State<BackgroundRunCard> createState() => _BackgroundRunCardState();
}

class _BackgroundRunCardState extends State<BackgroundRunCard>
    with WidgetsBindingObserver {
  BackgroundRunStore get _store => widget.store ?? BackgroundRunStore.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back from the system dialog or settings page re-reads the real state.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _store.refresh();
  }

  Future<void> _open(Future<bool> Function() open) async {
    if (!await open()) {
      Snack.show('Pengaturan Android tidak dapat dibuka.', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final s = _store.status;
      if (s == null) return const SizedBox.shrink();
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(
                  Icons.battery_charging_full_rounded,
                  color: s.batteryExempt
                      ? AppColors.xpGreen
                      : AppColors.warning,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Tetap aktif di latar belakang',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (s.batteryExempt) Pill('Aktif', color: AppColors.xpGreen),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              s.batteryExempt
                  ? 'Transaksi tetap tercatat dan pengingat tetap muncul walau aplikasi tidak dibuka.'
                  : 'Penghematan baterai bisa menghentikan pencatatan otomatis dan pengingat saat aplikasi ditutup. '
                        'Izinkan aplikasi berjalan di latar belakang supaya tidak perlu dibuka.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            if (!s.batteryExempt) ...[
              const SizedBox(height: 10),
              Text(
                'Di halaman Info aplikasi, buka Baterai (atau Penggunaan baterai aplikasi), lalu pilih Tidak dibatasi.',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              TonalButton(
                'Buka pengaturan baterai',
                onPressed: () => _open(_store.openBatterySettings),
                leading: Icon(
                  Icons.battery_saver_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
            ],
            if (s.autostartPage) ...[
              const SizedBox(height: 12),
              Text(
                'HP ini punya pengaturan "Mulai otomatis" sendiri. Aktifkan kavushion di sana juga.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              TonalButton(
                'Buka pengaturan mulai otomatis',
                onPressed: () => _open(_store.openAutostart),
                leading: Icon(
                  Icons.rocket_launch_outlined,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}
