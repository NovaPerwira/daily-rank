import 'package:flutter/material.dart';

import '../../../core/ui/components.dart';

/// The one purpose of auto-capture, stated the same way wherever the feature is offered.
const capturePurposeText =
    'Fitur ini hanya untuk mencatat transaksi. Notifikasi dibaca semata-mata untuk mengisi nominal, '
    'jenis, merchant, dan waktu transaksimu, bukan untuk tujuan lain.';

/// A tinted box with [capturePurposeText].
class CapturePurposeNotice extends StatelessWidget {
  const CapturePurposeNotice({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.primary.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 20, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            capturePurposeText,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Asks before auto-capture is switched on (before sign-in or in settings). True only on an explicit
/// "Setuju"; dismissing the sheet counts as no. It does not open Android settings itself.
Future<bool> showCaptureConsent(BuildContext context) async {
  final agreed = await showModalBottomSheet<bool>(
    context: context,
    // Above the app shell, so the bottom navigation bar does not cover the buttons.
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    builder: (_) => const _ConsentSheet(),
  );
  return agreed == true;
}

class _ConsentSheet extends StatelessWidget {
  const _ConsentSheet();

  Widget _point(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );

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
            'Catat otomatis dari notifikasi',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          const CapturePurposeNotice(),
          const SizedBox(height: 16),
          _point(
            Icons.filter_alt_outlined,
            'Hanya notifikasi transaksi dari aplikasi bank, e-wallet, dan belanja yang didukung (bisa kamu pilih di Profil). Pesan, kode OTP, dan notifikasi lain diabaikan.',
          ),
          _point(
            Icons.phone_android_rounded,
            'Diproses di perangkat ini. Isi notifikasi tidak diunggah dan tidak ditulis ke log.',
          ),
          _point(
            Icons.toggle_off_rounded,
            'Android akan meminta akses notifikasi. Kamu bisa mematikan fitur ini atau mencabut akses kapan saja, dan mencatat manual tetap bisa.',
          ),
          const SizedBox(height: 4),
          PrimaryButton(
            'Setuju dan aktifkan',
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 8),
          Center(
            child: AppTextButton(
              'Tidak sekarang',
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ),
        ],
      ),
    ),
  );
}
