import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/services/backup_service.dart';
import '../../core/services/transaction_reminder_service.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/theme/theme.dart';
import '../../core/ui/components.dart';
import '../../core/ui/fintech.dart';
import '../../core/ui/image_pick.dart';
import '../../core/ui/pickers.dart';
import '../../core/ui/shapes.dart';
import '../auth/auth_store.dart';
import '../autocapture/capture_settings_store.dart';
import '../autocapture/notification_access.dart';
import '../autocapture/ui/background_run_card.dart';
import '../autocapture/ui/capture_consent.dart';
import '../cashflow/cashflow_logic.dart';
import '../cashflow/ui/manage_sheets.dart';
import '../character/character.dart';
import '../character/character_avatar.dart';
import '../character/character_screens.dart';
import '../journey/journey_sync.dart';
import '../liferank/life_rank.dart';
import '../liferank/life_rank_ui.dart';
import '../membership/membership_store.dart';

class _SettingsLabel extends StatelessWidget {
  final String text;
  const _SettingsLabel(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 14,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.primaryLight, AppColors.primaryDark],
            ),
            borderRadius: BorderRadius.circular(99),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

/// Rounded group, as in the Taskly profile lists.
class _SettingsGroup extends StatelessWidget {
  final List<Widget> children;
  const _SettingsGroup(this.children);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: GradientBorderBox(
      radius: leafRadius(big: 30, small: 12),
      fill: AppColors.card,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(children: children),
      ),
    ),
  );
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool enabled;
  final Color? tint;
  final Widget? trailing;
  final VoidCallback? onTap;
  const _SettingsRow(
    this.icon,
    this.title, {
    this.subtitle,
    this.enabled = true,
    this.tint,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: enabled ? onTap : null,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            IconBadge(
              icon,
              color: enabled
                  ? (tint ?? AppColors.primary)
                  : AppColors.textMuted,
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
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            trailing ??
                Icon(
                  Icons.arrow_forward_rounded,
                  color: AppColors.textMuted,
                  size: 18,
                ),
          ],
        ),
      ),
    ),
  );
}

/// Profile tab: account, financial preferences, reminder, data, RPG mode and logout.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  bool _uploadingAvatar = false;
  bool _exporting = false;
  bool _reminderEnabled = false;
  bool _reminderLoading = true;
  // Assumed until Android answers, so the "not exact" row does not flash on open.
  bool _exactReminder = true;
  int _hour = 20;
  int _minute = 0;
  bool _gamesOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    CharacterStore.instance.ensureLoaded();
    WalletStore.instance.load();
    final s = TransactionReminderService.instance.loadSettings();
    _reminderEnabled = s.enabled;
    _hour = s.hour;
    _minute = s.minute;
    _reminderLoading = false;
    _refreshExact();
    if (!MembershipStore.instance.state.snapshot.verified)
      MembershipStore.instance.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The exact-alarm permission can change in Android settings at any time; re-read it on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshExact();
  }

  Future<void> _refreshExact() async {
    final svc = TransactionReminderService.instance;
    final exact = await svc.canScheduleExact();
    if (!mounted || exact == _exactReminder) return;
    setState(() => _exactReminder = exact);
    // Granted outside the app: re-schedule so today's reminder uses the exact alarm.
    if (exact && _reminderEnabled) {
      await svc.updateTime(hour: _hour, minute: _minute);
    }
  }

  /// Off at once; on only after the purpose disclaimer is agreed to. When Android access is still missing,
  /// the auto-capture screen opens so the user can pick the apps and grant it.
  Future<void> _toggleAutoCapture(bool on) async {
    final store = AutoCaptureSettingsStore.instance;
    if (on && !await showCaptureConsent(context)) return;
    if (!await store.setEnabled(on)) {
      Snack.show('Pengaturan tidak dapat disimpan. Coba lagi.', isError: true);
      return;
    }
    if (!on) return;
    final access = NotificationAccessStore.instance;
    await access.refresh();
    if (access.access != NotificationAccess.granted ||
        store.settings.apps.isEmpty) {
      AppNav.push(Routes.autoCapture);
    }
  }

  Future<void> _requestExact() async {
    final exact = await TransactionReminderService.instance.requestExact();
    if (mounted) setState(() => _exactReminder = exact);
  }

  Future<void> _pickAvatar() async {
    if (_uploadingAvatar) return;
    final bytes = await AppImagePicker.gallery(maxWidth: 1024, quality: 80);
    final user = AuthStore.current.userId;
    if (bytes == null || user == null) return;
    setState(() => _uploadingAvatar = true);
    if (await UserStatsService.uploadAvatar(user, bytes) != null)
      await AuthStore.instance.refreshProfile();
    if (mounted) setState(() => _uploadingAvatar = false);
  }

  Future<void> _toggleReminder(bool enabled) async {
    setState(() => _reminderLoading = true);
    try {
      final svc = TransactionReminderService.instance;
      if (enabled) {
        final granted = await svc.enable(hour: _hour, minute: _minute);
        _reminderEnabled = granted;
        if (!granted)
          Snack.show('Izin notifikasi diperlukan untuk mengaktifkan reminder.');
        // Then the exact-time permission (Android 12+), so the reminder is not up to an hour late.
        if (granted && !await svc.canScheduleExact()) {
          _exactReminder = await svc.requestExact();
        }
      } else {
        await svc.disable();
        _reminderEnabled = false;
      }
    } catch (e) {
      Snack.show('Reminder gagal diperbarui. ${friendlyError(e)}.');
    }
    if (mounted) setState(() => _reminderLoading = false);
  }

  Future<void> _pickReminderTime() async {
    final r = await pickAppTime(context, _hour, _minute);
    if (r == null) return;
    setState(() {
      _hour = r.$1;
      _minute = r.$2;
      _reminderLoading = true;
    });
    final ok = await TransactionReminderService.instance.updateTime(
      hour: r.$1,
      minute: r.$2,
    );
    if (!ok) Snack.show('Waktu reminder tidak dapat dijadwalkan.');
    if (mounted) setState(() => _reminderLoading = false);
  }

  Future<void> _export(bool json) async {
    final user = AuthStore.current.userId;
    if (user == null) return;
    setState(() => _exporting = true);
    try {
      if (json) {
        await BackupService.exportTransactionsJson(user);
      } else {
        await BackupService.exportTransactionsCsv(user);
      }
      Snack.show(
        json
            ? 'Backup JSON berhasil diekspor!'
            : 'Backup CSV berhasil diekspor!',
      );
    } catch (e) {
      Snack.show('Ekspor gagal. ${friendlyError(e)}.', isError: true);
    }
    if (mounted) setState(() => _exporting = false);
  }

  void _exportSheet() => showAppSheet<void>(
    context,
    backgroundColor: AppColors.surface,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(child: SheetHandle()),
            const SizedBox(height: 16),
            Text(
              'Pilih Format Backup',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Backup mencakup nominal, kategori, tanggal, serta catatan keperluan/sumber dana.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 20),
            _ExportOption(
              '📊',
              'Format CSV (Excel / Spreadsheet)',
              'Tabel rapi untuk dibuka di Excel atau Google Sheets',
              () {
                Navigator.pop(ctx);
                _export(false);
              },
            ),
            const SizedBox(height: 10),
            _ExportOption(
              '📦',
              'Format JSON (Backup Lengkap)',
              'Struktur utuh dengan metadata & ringkasan otomatis',
              () {
                Navigator.pop(ctx);
                _export(true);
              },
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _logout() async {
    final ok = await confirmDialog(
      context,
      title: 'Keluar dari akun?',
      message:
          'Catatanmu tetap tersimpan di akun. Kamu bisa masuk lagi kapan saja.',
      confirmLabel: 'Keluar',
      destructive: true,
    );
    if (!ok) return;
    await AuthStore.instance.logout();
    WalletStore.instance.reset();
    AppNav.go(Routes.login);
  }

  @override
  Widget build(BuildContext context) => DarkHeaderRegistration(
    child: ListenableBuilder(
      listenable: Listenable.merge([
        AuthStore.instance,
        CharacterStore.instance,
        ThemeStore.instance,
        MembershipStore.instance,
        JourneySync.status,
      ]),
      builder: (context, _) {
        final auth = AuthStore.current;
        final themeStore = ThemeStore.instance;
        final char = CharacterStore.instance;
        final membership = MembershipStore.instance.state;
        final isMember =
            membership.userId == auth.userId &&
            MembershipStore.instance.isPendampingNow(membership);
        final url = auth.profile?.avatarUrl;
        final rank = lifeRank(auth.stats?.totalXp ?? 0);
        final sync = JourneySync.status.value;
        return Scaffold(
          backgroundColor: AppColors.background,
          body: SingleChildScrollView(
            child: Column(
              children: [
                HeroBackground(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    MediaQuery.paddingOf(context).top + 8,
                    16,
                    50,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Profil',
                              style: TextStyle(
                                color: HeaderColors.text,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const ThemeTogglePill(),
                          const SizedBox(width: 8),
                          GlassIconButton(
                            icon: Icons.help_outline_rounded,
                            description: 'Bantuan',
                            onTap: () => AppNav.push(Routes.privacy),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          GestureDetector(
                            onTap: _pickAvatar,
                            child: Container(
                              width: 104,
                              height: 104,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.al(0.1),
                                border: Border.all(
                                  color: rankFrameColor(),
                                  width: 3,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: _uploadingAvatar
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        color: HeaderColors.accent,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : (url != null && url.isNotEmpty)
                                  ? Image.network(
                                      url,
                                      width: 104,
                                      height: 104,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          CharacterAvatar(
                                            config: char.hero,
                                            risk: char.risk,
                                            size: 104,
                                          ),
                                    )
                                  : CharacterAvatar(
                                      config: char.hero,
                                      risk: char.risk,
                                      size: 104,
                                    ),
                            ),
                          ),
                          GestureDetector(
                            onTap: _pickAvatar,
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: HeaderColors.accent,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: HeaderColors.mid,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                color: HeaderColors.start,
                                size: 16,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      GradientText(
                        auth.profile?.username ?? 'Akun',
                        gradient: Gradients.accentText,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        auth.user?.email ?? '',
                        style: const TextStyle(
                          color: HeaderColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${rank.rank.emoji} ${rank.label} · ${lifeTitle(auth.stats)}',
                        style: TextStyle(
                          color: rank.rank.color,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          RiskBadge(char.risk),
                          const SizedBox(width: 8),
                          InkWell(
                            borderRadius: BorderRadius.circular(99),
                            onTap: () => AppNav.push(Routes.character),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: HeaderColors.stroke),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.face_rounded,
                                    color: HeaderColors.text,
                                    size: 16,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Ubah karakter',
                                    style: TextStyle(
                                      color: HeaderColors.text,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                ContentSheet(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _SettingsLabel('Dukungan'),
                        _SettingsGroup([
                          _SettingsRow(
                            Icons.favorite_rounded,
                            'LifeRank Pendamping',
                            subtitle: isMember
                                ? 'Aktif · kelola langganan'
                                : 'Opsional · fitur inti tetap gratis',
                            onTap: () => AppNav.push(Routes.membership),
                          ),
                        ]),
                        const _SettingsLabel('Karakter'),
                        _SettingsGroup([
                          _SettingsRow(
                            Icons.psychology_rounded,
                            'Karakter pembimbing',
                            subtitle: char.mentor.name,
                            trailing: CharacterAvatar(
                              config: char.mentor,
                              risk: char.risk,
                              size: 36,
                              animated: false,
                            ),
                            onTap: () => AppNav.push(Routes.character),
                          ),
                          _SettingsRow(
                            Icons.quiz_rounded,
                            'Ulangi kuis karakter',
                            subtitle: 'Sesuaikan misi harian dan saran tujuan',
                            onTap: () =>
                                AppNav.push(Routes.onboardingQuestions),
                          ),
                        ]),
                        const _SettingsLabel('Tampilan'),
                        _SettingsGroup([
                          _SettingsRow(
                            Icons.dark_mode_rounded,
                            'Tema',
                            subtitle: themeStore.mode.label,
                            trailing: AppSwitch(
                              value: AppColors.palette.isDark,
                              onChanged: (v) => themeStore.set(
                                v ? AppThemeMode.dark : AppThemeMode.light,
                              ),
                            ),
                            onTap: () => themeStore.set(
                              AppColors.palette.isDark
                                  ? AppThemeMode.light
                                  : AppThemeMode.dark,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: SegmentedPills<AppThemeMode>(
                              options: AppThemeMode.values,
                              selected: themeStore.mode,
                              label: (m) => m.label,
                              onSelect: themeStore.set,
                              icon: (m) => switch (m) {
                                AppThemeMode.system =>
                                  Icons.brightness_auto_rounded,
                                AppThemeMode.light => Icons.light_mode_rounded,
                                AppThemeMode.dark => Icons.dark_mode_rounded,
                              },
                            ),
                          ),
                        ]),
                        const _SettingsLabel('Preferensi keuangan'),
                        _SettingsGroup([
                          _SettingsRow(
                            Icons.account_balance_wallet_outlined,
                            'Kelola dompet',
                            onTap: () => showManageWalletsSheet(context),
                          ),
                          _SettingsRow(
                            Icons.category_outlined,
                            'Kategori pengeluaran',
                            tint: AppColors.danger,
                            onTap: () =>
                                showManageCategoriesSheet(context, 'expense'),
                          ),
                          _SettingsRow(
                            Icons.category_rounded,
                            'Kategori pemasukan',
                            tint: AppColors.xpGreen,
                            onTap: () =>
                                showManageCategoriesSheet(context, 'income'),
                          ),
                        ]),
                        const _SettingsLabel('Rekening'),
                        _SettingsGroup([
                          _SettingsRow(
                            Icons.account_balance_wallet_outlined,
                            'Rekening & saldo',
                            subtitle:
                                'Bank, e-wallet, kartu, dan utang · saldo dihitung server',
                            onTap: () => AppNav.push(Routes.accounts),
                          ),
                        ]),
                        const _SettingsLabel('Pencatatan otomatis'),
                        _SettingsGroup([
                          ListenableBuilder(
                            listenable: AutoCaptureSettingsStore.instance,
                            builder: (context, _) {
                              final on = AutoCaptureSettingsStore
                                  .instance
                                  .settings
                                  .enabled;
                              return _SettingsRow(
                                Icons.bolt_rounded,
                                'Catat dari notifikasi',
                                subtitle: on
                                    ? 'Aktif · hanya untuk mencatat transaksi'
                                    : 'Mati · hanya untuk mencatat transaksi',
                                trailing: AppSwitch(
                                  key: const ValueKey('profile-autocapture'),
                                  value: on,
                                  onChanged: _toggleAutoCapture,
                                ),
                                onTap: () => AppNav.push(Routes.autoCapture),
                              );
                            },
                          ),
                          _SettingsRow(
                            Icons.cloud_sync_outlined,
                            'Sinkron transaksi tercatat',
                            subtitle: 'Opsional · mati secara bawaan',
                            onTap: () => AppNav.push(Routes.cloudSync),
                          ),
                        ]),
                        const _SettingsLabel('Pengingat'),
                        _SettingsGroup([
                          _SettingsRow(
                            Icons.notifications_none_rounded,
                            'Push notifications',
                            subtitle:
                                'Ingatkan setiap hari pukul ${formatTime(_hour, _minute)}',
                            trailing: AppSwitch(
                              value: _reminderEnabled,
                              onChanged: _reminderLoading
                                  ? null
                                  : _toggleReminder,
                            ),
                            onTap: _reminderLoading
                                ? null
                                : () => _toggleReminder(!_reminderEnabled),
                          ),
                          _SettingsRow(
                            Icons.schedule_rounded,
                            'Reminder time',
                            enabled: !_reminderLoading,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  formatTime(_hour, _minute),
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textSecondary,
                                ),
                              ],
                            ),
                            onTap: _pickReminderTime,
                          ),
                          if (_reminderEnabled && !_exactReminder)
                            _SettingsRow(
                              Icons.alarm_rounded,
                              'Pengingat tepat waktu',
                              subtitle:
                                  'Belum diizinkan · pengingat bisa telat hingga 1 jam',
                              trailing: Text(
                                'Izinkan',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onTap: _requestExact,
                            ),
                        ]),
                        if (_reminderEnabled)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 20),
                            child: BackgroundRunCard(),
                          ),
                        const _SettingsLabel('Data'),
                        _SettingsGroup([
                          _SettingsRow(
                            Icons.sync_rounded,
                            'Sinkronisasi cloud',
                            subtitle: switch (sync) {
                              SyncStatus.synced =>
                                'Tersinkron — goals, budget, utang & XP aman di akunmu',
                              SyncStatus.syncing => 'Menyinkronkan…',
                              SyncStatus.offline =>
                                'Offline — perubahan dikirim saat online',
                              SyncStatus.notSetUp =>
                                'Tabel server belum dibuat (jalankan migrasi SQL)',
                              SyncStatus.idle => 'Ketuk untuk sinkron sekarang',
                            },
                            tint: sync == SyncStatus.synced
                                ? AppColors.xpGreen
                                : AppColors.primary,
                            onTap: () => JourneySync.sync(),
                          ),
                          _SettingsRow(
                            Icons.file_download_outlined,
                            'Ekspor transaksi',
                            trailing: _exporting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppColors.textSecondary,
                                  ),
                            onTap: _exporting ? null : _exportSheet,
                          ),
                          _SettingsRow(
                            Icons.file_upload_outlined,
                            'Impor transaksi',
                            onTap: () => AppNav.push(Routes.importer),
                          ),
                        ]),
                        // Optional game extras sit behind one row so settings stay about settings.
                        const _SettingsLabel('Permainan'),
                        _SettingsGroup([
                          _SettingsRow(
                            Icons.sports_esports_outlined,
                            'Arena & permainan',
                            subtitle:
                                'Opsional: HP keuangan, boss tagihan, leaderboard',
                            trailing: Icon(
                              _gamesOpen
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              color: AppColors.textMuted,
                              size: 20,
                            ),
                            onTap: () =>
                                setState(() => _gamesOpen = !_gamesOpen),
                          ),
                          if (_gamesOpen) ...[
                            _SettingsRow(
                              Icons.sports_esports_outlined,
                              'Arena',
                              subtitle:
                                  'Rank, HP keuangan, zona aman & kantong uang',
                              onTap: () => AppNav.push(Routes.arena),
                            ),
                            _SettingsRow(
                              Icons.task_alt_rounded,
                              'Tugas & boss tagihan',
                              subtitle:
                                  'Kalahkan tagihan bulanan & to-do keuangan',
                              onTap: () => AppNav.push(Routes.tasksGame),
                            ),
                            _SettingsRow(
                              Icons.leaderboard_outlined,
                              'Leaderboard',
                              subtitle: 'Top 100, ikut secara anonim',
                              onTap: () => AppNav.push(Routes.leaderboard),
                            ),
                          ],
                        ]),
                        const _SettingsLabel('Privasi & Web3'),
                        _SettingsGroup([
                          _SettingsRow(
                            Icons.privacy_tip_outlined,
                            'Privasi',
                            onTap: () => AppNav.push(Routes.privacy),
                          ),
                          _SettingsRow(
                            Icons.token_outlined,
                            'Web3 Wallet',
                            onTap: () => AppNav.push(Routes.web3Wallet),
                          ),
                        ]),
                        _SettingsGroup([
                          _SettingsRow(
                            Icons.logout_rounded,
                            'Keluar',
                            tint: AppColors.danger,
                            trailing: const SizedBox.shrink(),
                            onTap: _logout,
                          ),
                        ]),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ExportOption extends StatelessWidget {
  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _ExportOption(this.emoji, this.title, this.subtitle, this.onTap);
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
