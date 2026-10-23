import 'package:flutter/material.dart';

import '../../../core/nav/nav.dart';
import '../../../core/ui/components.dart';
import '../capture_settings.dart';
import '../capture_settings_store.dart';
import '../capture_status.dart';
import '../notification_access.dart';

String _categoryTitle(CaptureSourceCategory c) => switch (c) {
  CaptureSourceCategory.bank => 'Bank',
  CaptureSourceCategory.wallet => 'E-wallet',
  CaptureSourceCategory.commerce => 'Belanja online',
};

String _categorySubtitle(CaptureSourceCategory c) => switch (c) {
  CaptureSourceCategory.bank => 'Notifikasi mobile banking',
  CaptureSourceCategory.wallet => 'Notifikasi dompet digital',
  CaptureSourceCategory.commerce => 'Notifikasi marketplace dan toko online',
};

IconData _categoryIcon(CaptureSourceCategory c) => switch (c) {
  CaptureSourceCategory.bank => Icons.account_balance_rounded,
  CaptureSourceCategory.wallet => Icons.account_balance_wallet_rounded,
  CaptureSourceCategory.commerce => Icons.shopping_bag_rounded,
};

String _modeTitle(CaptureMode m) => switch (m) {
  CaptureMode.automatic => 'Otomatis',
  CaptureMode.hybrid => 'Hybrid (disarankan)',
  CaptureMode.manualReview => 'Tinjau manual',
};

String _modeDescription(CaptureMode m) => switch (m) {
  CaptureMode.automatic => 'Semua transaksi yang terdeteksi langsung dicatat.',
  CaptureMode.hybrid =>
    'Transaksi yang meyakinkan dicatat otomatis. Yang meragukan menunggu konfirmasimu.',
  CaptureMode.manualReview =>
    'Semua transaksi menunggu konfirmasimu sebelum dicatat.',
};

/// Auto-capture settings: feature switch, source categories, mode, privacy and the real Android
/// notification-access state. Settings come from [AutoCaptureSettingsStore]; access comes from
/// [NotificationAccessStore]; the status shown is derived from both and never stored.
class AutoCaptureScreen extends StatefulWidget {
  final AutoCaptureSettingsStore? settingsStore;
  final NotificationAccessStore? accessStore;
  final Set<CaptureSourceCategory> verifiedSources;
  final VoidCallback? onManualEntry;
  const AutoCaptureScreen({
    super.key,
    this.settingsStore,
    this.accessStore,
    this.verifiedSources = verifiedSourceCategories,
    this.onManualEntry,
  });

  @override
  State<AutoCaptureScreen> createState() => _AutoCaptureScreenState();
}

class _AutoCaptureScreenState extends State<AutoCaptureScreen>
    with WidgetsBindingObserver {
  AutoCaptureSettingsStore get _settings =>
      widget.settingsStore ?? AutoCaptureSettingsStore.instance;
  NotificationAccessStore get _access =>
      widget.accessStore ?? NotificationAccessStore.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _access.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back from Android settings (or from any other app) re-reads the real permission state.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _access.refresh();
  }

  Future<void> _change(Future<bool> change) async {
    final ok = await change;
    if (!ok) {
      Snack.show('Pengaturan tidak dapat disimpan. Coba lagi.', isError: true);
    }
  }

  Future<void> _requestAccess() async {
    final agreed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => const _AccessExplanationSheet(),
    );
    if (agreed != true || !mounted) return;
    await _access.openSystemSettings();
  }

  void _openManualEntry() =>
      (widget.onManualEntry ?? () => AppNav.push(Routes.addTransaction))();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppTopBar(
      'Pencatatan otomatis',
      onBack: () => AppNav.popOr(Routes.profile),
    ),
    body: ListenableBuilder(
      listenable: Listenable.merge([_settings, _access]),
      builder: (context, _) {
        final settings = _settings.settings;
        final status = deriveAutoCaptureStatus(
          settings: settings,
          loadStatus: _settings.loadStatus,
          lastSaveFailed: _settings.lastSaveFailed,
          access: _access.access,
          verified: widget.verifiedSources,
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          children: [
            _StatusCard(
              status: status,
              checking: !_access.checked,
              settings: settings,
              verified: widget.verifiedSources,
              access: _access,
              onRequestAccess: _requestAccess,
              onEnable: () => _change(_settings.setEnabled(true)),
              onResetSettings: () => _change(_settings.resetToDefaults()),
            ),
            const SizedBox(height: 16),
            _Section(
              'Pengaturan',
              children: [
                _ToggleRow(
                  icon: Icons.bolt_rounded,
                  title: 'Catat transaksi otomatis',
                  subtitle:
                      'Membaca notifikasi transaksi dari aplikasi yang didukung',
                  value: settings.enabled,
                  onChanged: (v) => _change(_settings.setEnabled(v)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Section(
              'Sumber',
              children: [
                for (final c in CaptureSourceCategory.values)
                  _ToggleRow(
                    icon: _categoryIcon(c),
                    title: _categoryTitle(c),
                    subtitle: widget.verifiedSources.contains(c)
                        ? _categorySubtitle(c)
                        : '${_categorySubtitle(c)} · belum ada aplikasi terverifikasi',
                    value: settings.sources.contains(c),
                    onChanged: settings.enabled
                        ? (v) => _change(
                            v
                                ? _settings.addSource(c)
                                : _settings.removeSource(c),
                          )
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _Section(
              'Mode pencatatan',
              children: [
                for (final m in CaptureMode.values)
                  _ModeRow(
                    title: _modeTitle(m),
                    description: _modeDescription(m),
                    selected: settings.mode == m,
                    onSelect: settings.enabled
                        ? () => _change(_settings.setMode(m))
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const _PrivacyCard(),
            if (!status.canCapture) ...[
              const SizedBox(height: 16),
              _ManualEntryCard(onTap: _openManualEntry),
            ],
          ],
        );
      },
    ),
  );
}

// ── Status ──────────────────────────────────────────────────────────────────

class _StatusCard extends StatelessWidget {
  final AutoCaptureStatus status;
  final bool checking;
  final AutoCaptureSettings settings;
  final Set<CaptureSourceCategory> verified;
  final NotificationAccessStore access;
  final VoidCallback onRequestAccess;
  final VoidCallback onEnable;
  final VoidCallback onResetSettings;
  const _StatusCard({
    required this.status,
    required this.checking,
    required this.settings,
    required this.verified,
    required this.access,
    required this.onRequestAccess,
    required this.onEnable,
    required this.onResetSettings,
  });

  String _names(Iterable<CaptureSourceCategory> cs) =>
      cs.map(_categoryTitle).join(', ');

  @override
  Widget build(BuildContext context) {
    if (checking) {
      return AppCard(
        child: Semantics(
          label: 'Memeriksa akses notifikasi',
          child: const Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Expanded(child: Text('Memeriksa akses notifikasi…')),
            ],
          ),
        ),
      );
    }

    final supported = settings.sources.intersection(verified);
    final unsupported = settings.sources.difference(verified);
    final (
      IconData icon,
      Color color,
      String title,
      String body,
    ) = switch (status.state) {
      AutoCaptureState.disabledByUser => (
        Icons.pause_circle_outline_rounded,
        AppColors.textMuted,
        'Dimatikan',
        'Pencatatan otomatis tidak berjalan. Kamu tetap bisa mencatat transaksi secara manual.',
      ),
      AutoCaptureState.permissionMissing => (
        Icons.lock_outline_rounded,
        AppColors.warning,
        'Perlu akses notifikasi',
        'Fitur ini menyala, tetapi Android belum memberi akses notifikasi, jadi belum ada notifikasi yang dibaca.',
      ),
      AutoCaptureState.ready => (
        Icons.check_circle_outline_rounded,
        AppColors.xpGreen,
        'Siap mencatat',
        'Akses notifikasi sudah diberikan dan semua sumber yang kamu pilih punya aplikasi terverifikasi.',
      ),
      AutoCaptureState.partiallySupported => (
        Icons.rule_rounded,
        AppColors.warning,
        'Sebagian sumber didukung',
        'Siap untuk ${_names(supported)}. ${_names(unsupported)} belum punya aplikasi terverifikasi, jadi catat manual untuk itu.',
      ),
      AutoCaptureState.noVerifiedSources => (
        Icons.hourglass_empty_rounded,
        AppColors.warning,
        'Belum ada sumber yang didukung',
        'Akses sudah diberikan, tetapi belum ada aplikasi bank, e-wallet, atau belanja yang terverifikasi. Belum ada transaksi yang dicatat otomatis.',
      ),
      AutoCaptureState.unavailable => (
        Icons.phone_android_rounded,
        AppColors.textMuted,
        'Tidak tersedia di perangkat ini',
        'Pencatatan otomatis hanya untuk Android. Catat transaksi secara manual.',
      ),
      AutoCaptureState.needsAction => (
        Icons.error_outline_rounded,
        AppColors.danger,
        'Perlu tindakanmu',
        switch (status.issue) {
          AutoCaptureIssue.settingsUnreadable =>
            'Pengaturan tersimpan tidak bisa dibaca, jadi pengaturan bawaan dipakai. Simpan ulang pengaturan untuk memperbaikinya.',
          AutoCaptureIssue.settingsFromNewerVersion =>
            'Pengaturan tersimpan dibuat oleh versi aplikasi yang lebih baru, jadi pengaturan bawaan dipakai. Perbarui aplikasi atau atur ulang.',
          AutoCaptureIssue.saveFailed =>
            'Perubahan terakhir tidak tersimpan. Pengaturan sebelumnya masih berlaku.',
          AutoCaptureIssue.noSourceSelected =>
            'Pilih minimal satu sumber agar ada yang bisa dicatat.',
          AutoCaptureIssue.accessCheckFailed =>
            'Status akses notifikasi tidak dapat diperiksa. Coba lagi sebentar lagi.',
          AutoCaptureIssue.none => 'Ada masalah pada pengaturan.',
        },
      ),
    };

    final notices = <String>[
      if (access.revoked) 'Akses notifikasi dicabut di Pengaturan Android.',
      if (access.returnedWithoutGrant)
        'Akses notifikasi belum diaktifkan. Kamu bisa mencobanya lagi kapan saja.',
      if (access.openFailed)
        'Pengaturan Android tidak dapat dibuka. Buka manual: Pengaturan > Notifikasi > Akses notifikasi.',
    ];

    return AppCard(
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
            for (final n in notices) ...[
              const SizedBox(height: 8),
              Text(
                n,
                style: TextStyle(
                  color: AppColors.warning,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (status.state == AutoCaptureState.permissionMissing) ...[
              const SizedBox(height: 14),
              PrimaryButton(
                'Beri akses notifikasi',
                onPressed: onRequestAccess,
              ),
            ],
            if (status.state == AutoCaptureState.disabledByUser) ...[
              const SizedBox(height: 14),
              TonalButton('Aktifkan', onPressed: onEnable),
            ],
            if (status.state == AutoCaptureState.needsAction &&
                (status.issue == AutoCaptureIssue.settingsUnreadable ||
                    status.issue ==
                        AutoCaptureIssue.settingsFromNewerVersion)) ...[
              const SizedBox(height: 14),
              TonalButton('Atur ulang pengaturan', onPressed: onResetSettings),
            ],
            if (status.state == AutoCaptureState.needsAction &&
                status.issue == AutoCaptureIssue.accessCheckFailed) ...[
              const SizedBox(height: 14),
              TonalButton('Periksa lagi', onPressed: access.refresh),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Rows ────────────────────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section(this.title, {required this.children});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: AccentHeader(
          title,
          color: AppColors.primary,
          letterSpacing: 0.5,
        ),
      ),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(children: children),
      ),
    ],
  );
}

class _ToggleRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  const _ToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return MergeSemantics(
      child: InkWell(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                IconBadge(
                  icon,
                  color: enabled ? AppColors.primary : AppColors.textMuted,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: enabled
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AppSwitch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeRow extends StatelessWidget {
  final String title;
  final String description;
  final bool selected;
  final VoidCallback? onSelect;
  const _ModeRow({
    required this.title,
    required this.description,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onSelect != null;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      label: '$title. $description',
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onSelect,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: !enabled
                        ? AppColors.textMuted
                        : (selected
                              ? AppColors.primary
                              : AppColors.textSecondary),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: enabled
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          description,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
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

// ── Privacy, manual entry, explanation ─────────────────────────────────────

class _PrivacyCard extends StatelessWidget {
  const _PrivacyCard();

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconBadge(Icons.shield_outlined, color: AppColors.xpGreen),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Privasi: hanya di perangkat',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Isi notifikasi diproses di perangkatmu. Isi notifikasi tidak diunggah, tidak ditulis ke log, dan tidak dikirim ke analitik.\n\n'
          'Perlu kamu tahu: akses notifikasi berarti Android mengizinkan aplikasi ini melihat notifikasi yang bisa berisi informasi sensitif. '
          'Kamu bisa mencabutnya kapan saja di Pengaturan Android.',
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

class _ManualEntryCard extends StatelessWidget {
  final VoidCallback onTap;
  const _ManualEntryCard({required this.onTap});

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Catat manual tetap bisa',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Pencatatan otomatis tidak perlu aktif untuk mencatat pemasukan dan pengeluaran.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        TonalButton(
          'Catat transaksi manual',
          onPressed: onTap,
          leading: Icon(Icons.edit_rounded, size: 18, color: AppColors.primary),
        ),
      ],
    ),
  );
}

/// Shown before the user is sent to Android settings. Opening settings only happens on "Buka".
class _AccessExplanationSheet extends StatelessWidget {
  const _AccessExplanationSheet();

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
            'Sebelum membuka Pengaturan Android',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          _point(
            Icons.visibility_outlined,
            'Akses notifikasi memungkinkan aplikasi ini melihat semua notifikasi di perangkat, termasuk pesan, kode OTP, dan saldo.',
          ),
          _point(
            Icons.phone_android_rounded,
            'Notifikasi hanya diproses di perangkat ini. Isinya tidak diunggah dan tidak ditulis ke log.',
          ),
          _point(
            Icons.filter_alt_outlined,
            'Nantinya hanya aplikasi bank, e-wallet, dan belanja yang terverifikasi yang akan dibaca. Saat ini aplikasi belum membaca isi notifikasi apa pun.',
          ),
          _point(
            Icons.toggle_off_rounded,
            'Kamu bisa mencabut akses kapan saja di Pengaturan Android. Mencatat manual tetap berfungsi tanpa akses ini.',
          ),
          _point(
            Icons.info_outline_rounded,
            'Jika Android menampilkan peringatan "Setelan terbatas", buka Info aplikasi, ketuk menu ⋮, lalu pilih "Izinkan setelan terbatas".',
          ),
          const SizedBox(height: 8),
          PrimaryButton(
            'Buka Pengaturan Android',
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 8),
          Center(
            child: AppTextButton(
              'Nanti saja',
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ),
        ],
      ),
    ),
  );
}
