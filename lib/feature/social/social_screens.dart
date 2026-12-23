import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api/api_error.dart';
import '../../core/api/postgrest_gateway.dart';
import '../../core/api/social_api.dart';
import '../../core/api/supabase_social_api.dart';
import '../../core/nav/nav.dart';
import '../../core/ui/components.dart';

SocialApi liveSocialApi() =>
    SupabaseSocialApi(const SupabasePostgrestGateway());

/// Loads once, shows a spinner, an error with a retry, or the content; and runs actions with one place for errors.
mixin _SocialLoader<T extends StatefulWidget, D> on State<T> {
  D? data;
  bool loading = true;
  bool busy = false;
  String? error;

  Future<D> fetch();

  Future<void> reload() async {
    try {
      final d = await fetch();
      if (!mounted) return;
      setState(() {
        data = d;
        loading = false;
        error = null;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = socialErrorText(e);
      });
    }
  }

  /// Runs [action], then reloads. Returns false (and tells the user why) when it failed.
  Future<bool> act(Future<void> Function() action, {String? done}) async {
    if (busy) return false;
    setState(() => busy = true);
    try {
      await action();
      if (!mounted) return true;
      if (done != null) Snack.show(done);
      await reload();
      return true;
    } on ApiError catch (e) {
      if (mounted) Snack.show(socialErrorText(e), isError: true);
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget body(Widget Function(D data) build) {
    if (loading) return const LoadingBox();
    final d = data;
    if (d == null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ErrorBanner(error ?? 'Belum berhasil. Coba lagi sebentar lagi.'),
            PrimaryButton(
              'Coba lagi',
              onPressed: () {
                setState(() => loading = true);
                reload();
              },
            ),
          ],
        ),
      );
    }
    return build(d);
  }
}

Widget _title(String t, String sub) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      t,
      style: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
      ),
    ),
    const SizedBox(height: 2),
    Text(sub, style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
  ],
);

Widget _note(String t) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Icon(Icons.info_outline_rounded, size: 14, color: AppColors.textSecondary),
    const SizedBox(width: 6),
    Expanded(
      child: Text(
        t,
        style: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 11,
          height: 1.4,
        ),
      ),
    ),
  ],
);

/// Asks for one or two lines of text. Returns null when cancelled.
Future<List<String>?> _ask(
  BuildContext context, {
  required String title,
  required List<String> labels,
  required String action,
  String? hint,
}) {
  final controllers = [for (final _ in labels) TextEditingController()];
  return showDialog<List<String>>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                hint,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            ),
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AppTextField(
                key: ValueKey('ask-$i'),
                controller: controllers[i],
                label: labels[i],
                autoFocus: i == 0,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: () =>
              Navigator.pop(ctx, [for (final c in controllers) c.text.trim()]),
          child: Text(action),
        ),
      ],
    ),
  );
}

/// The card shown while a social feature is off: what it is, what others will see, and the switch.
class _OptIn extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String sees;
  final String action;
  final bool busy;
  final VoidCallback onEnable;
  const _OptIn({
    required this.icon,
    required this.title,
    required this.body,
    required this.sees,
    required this.action,
    required this.busy,
    required this.onEnable,
  });

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IconBadge(icon, color: AppColors.primary, size: 48, radius: 14),
        const SizedBox(height: 12),
        Text(
          title,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          body,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 10),
        _note(sees),
        const SizedBox(height: 14),
        PrimaryButton(action, loading: busy, onPressed: onEnable),
      ],
    ),
  );
}

// ── Liga ─────────────────────────────────────────────────────────────────────────────────────────────

class _LeagueData {
  final SocialSettings settings;
  final List<LeagueRow> board;
  const _LeagueData(this.settings, this.board);
}

/// Liga mingguan (Q-03): a small league of people at a similar stage, ranked by habit XP of the week.
class LeagueScreen extends StatefulWidget {
  final SocialApi? api;
  const LeagueScreen({super.key, this.api});

  @override
  State<LeagueScreen> createState() => _LeagueScreenState();
}

class _LeagueScreenState extends State<LeagueScreen>
    with _SocialLoader<LeagueScreen, _LeagueData> {
  late final SocialApi _api = widget.api ?? liveSocialApi();

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  Future<_LeagueData> fetch() async {
    final s = await _api.settings();
    if (!s.leagueOn) return _LeagueData(s, const []);
    // Joining is safe to repeat: it returns this week's league when there is one.
    await _api.joinLeague();
    return _LeagueData(s, await _api.leagueBoard());
  }

  Future<void> _enable(_LeagueData d) => act(
    () async =>
        _api.updateSettings(league: true, friends: d.settings.friendsOn),
  );

  Future<void> _leave() =>
      act(() => _api.leaveLeague(), done: 'Kamu keluar dari liga.');

  Widget _zoneLabel(String text, IconData icon, Color color) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
    child: Row(
      children: [
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const Spacer(),
        Icon(icon, size: 16, color: color),
      ],
    ),
  );

  Widget _row(LeagueRow r) => Container(
    key: ValueKey('league-row-${r.position}'),
    margin: const EdgeInsets.only(bottom: 2),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: r.isMe ? AppColors.primary.al(0.1) : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 28,
          child: Text(
            '${r.position}',
            style: TextStyle(
              color: r.zone == LeagueZone.up
                  ? AppColors.xpGreen
                  : r.zone == LeagueZone.down
                  ? AppColors.danger
                  : AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: Text(
            r.isMe ? '${r.name} (kamu)' : r.name,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: r.isMe ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          '${r.weekXp} XP',
          style: TextStyle(
            color: r.isMe ? AppColors.gold : AppColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

  Widget _board(_LeagueData d) {
    final me = d.board.where((r) => r.isMe).firstOrNull;
    final up = d.board.where((r) => r.zone == LeagueZone.up).toList();
    final mid = d.board.where((r) => r.zone == LeagueZone.stay).toList();
    final down = d.board.where((r) => r.zone == LeagueZone.down).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        if (me != null)
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Peringkat ${me.position}',
                  key: const ValueKey('league-position'),
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'dari ${d.board.length} orang · ${me.weekXp} XP minggu ini',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  switch (me.zone) {
                    LeagueZone.up =>
                      'Kamu di zona naik. Pertahankan sampai Minggu.',
                    LeagueZone.down =>
                      'Kamu di zona turun. Satu hari tertutup bisa mengubahnya.',
                    LeagueZone.stay => 'Posisimu aman minggu ini.',
                  },
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        if (up.isNotEmpty)
          _zoneLabel(
            'Zona naik',
            Icons.arrow_upward_rounded,
            AppColors.xpGreen,
          ),
        if (up.isNotEmpty)
          AppCard(
            padding: const EdgeInsets.all(6),
            child: Column(children: [for (final r in up) _row(r)]),
          ),
        if (mid.isNotEmpty) ...[
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.all(6),
            child: Column(children: [for (final r in mid) _row(r)]),
          ),
        ],
        if (down.isNotEmpty) ...[
          _zoneLabel(
            'Zona turun',
            Icons.arrow_downward_rounded,
            AppColors.danger,
          ),
          AppCard(
            padding: const EdgeInsets.all(6),
            child: Column(children: [for (final r in down) _row(r)]),
          ),
        ],
        const SizedBox(height: 16),
        _note(
          'Hanya nama tampilan dan XP minggu ini yang terlihat. Nama asli tidak dibagikan. XP datang dari kebiasaan, bukan besar uang.',
        ),
        const SizedBox(height: 12),
        Center(
          child: AppTextButton(
            'Keluar dari liga',
            fontSize: 14,
            color: AppColors.danger,
            onPressed: busy ? null : _leave,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppTopBar(
      'Liga mingguan',
      onBack: () => AppNav.popOr(Routes.capaian),
    ),
    body: body(
      (d) => d.settings.leagueOn
          ? _board(d)
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _OptIn(
                  icon: Icons.emoji_events_outlined,
                  title: 'Liga kecil, tiap minggu',
                  body:
                      'Kamu dikelompokkan dengan sekitar 30 orang di tahap yang mirip. Lima teratas naik liga, mulai lagi tiap Senin. Bisa kamu matikan kapan saja.',
                  sees:
                      'Orang lain hanya melihat nama tampilan (atau "Anonim") dan XP minggu ini.',
                  action: 'Nyalakan liga',
                  busy: busy,
                  onEnable: () => _enable(d),
                ),
              ],
            ),
    ),
  );
}

// ── Teman streak ─────────────────────────────────────────────────────────────────────────────────────

class _FriendsData {
  final SocialSettings settings;
  final List<FriendRow> friends;
  final ReferralSummary referral;
  const _FriendsData(this.settings, this.friends, this.referral);
}

/// Teman streak (Q-05) and Ajak teman (W-02): two people see only whether the other closed today.
class FriendsScreen extends StatefulWidget {
  final SocialApi? api;

  /// Opens the share sheet; tests replace it.
  final Future<void> Function(String text)? share;
  const FriendsScreen({super.key, this.api, this.share});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen>
    with _SocialLoader<FriendsScreen, _FriendsData> {
  late final SocialApi _api = widget.api ?? liveSocialApi();

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  Future<_FriendsData> fetch() async {
    final s = await _api.settings();
    if (!s.friendsOn)
      return _FriendsData(s, const [], const ReferralSummary(0, 0));
    return _FriendsData(s, await _api.friends(), await _api.referralSummary());
  }

  Future<void> _enable(_FriendsData d) => act(
    () async => _api.updateSettings(league: d.settings.leagueOn, friends: true),
  );

  Future<void> _addFriend() async {
    final r = await _ask(
      context,
      title: 'Tambah teman',
      labels: ['Kode teman'],
      action: 'Kirim permintaan',
      hint: 'Minta kode temanmu dari layar ini di aplikasinya.',
    );
    if (r == null || r.first.isEmpty) return;
    await act(() => _api.requestFriend(r.first), done: 'Permintaan terkirim.');
  }

  Future<void> _useReferral() async {
    final r = await _ask(
      context,
      title: 'Punya kode undangan?',
      labels: ['Kode undangan'],
      action: 'Pakai',
      hint: 'Hanya untuk akun yang baru mulai.',
    );
    if (r == null || r.first.isEmpty) return;
    await act(
      () => _api.redeemReferral(r.first),
      done: 'Kode undangan dipakai.',
    );
  }

  Future<void> _share(String code) async {
    final text =
        'Aku pakai Daily Rank buat tutup hari 10 detik tiap malam, nggak perlu ngetik pengeluaran. Coba bareng? Kodeku $code.';
    await (widget.share ?? (t) async => Share.share(t))(text);
  }

  Widget _friend(FriendRow f) {
    final String status;
    final Color color;
    if (!f.active) {
      status = f.incoming ? 'Ingin berteman' : 'Menunggu';
      color = AppColors.gold;
    } else if (!f.sharesStatus) {
      status = 'Tidak dibagikan';
      color = AppColors.textSecondary;
    } else if (f.closedToday!) {
      status = 'Sudah tutup';
      color = AppColors.xpGreen;
    } else {
      status = 'Belum tutup';
      color = AppColors.gold;
    }
    return AppCard(
      key: ValueKey('friend-${f.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  f.name,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Pill(status, color: color, fontSize: 10),
            ],
          ),
          if (f.sharesStatus) ...[
            const SizedBox(height: 4),
            Text(
              '${f.streakTogether ?? 0} hari berturut-turut bersama (tanpa pembeku) · ${f.weekClosed ?? 0} hari tertutup minggu ini',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
            ),
          ],
          if (!f.active && f.incoming) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: PrimaryButton(
                    'Terima',
                    height: 40,
                    fontSize: 13,
                    onPressed: busy
                        ? null
                        : () =>
                              act(() => _api.answerFriend(f.id, accept: true)),
                  ),
                ),
                const SizedBox(width: 8),
                AppTextButton(
                  'Tolak',
                  fontSize: 13,
                  onPressed: busy
                      ? null
                      : () => act(() => _api.answerFriend(f.id, accept: false)),
                ),
              ],
            ),
          ] else
            Align(
              alignment: Alignment.centerRight,
              child: AppTextButton(
                f.active ? 'Hapus teman' : 'Batalkan',
                fontSize: 12,
                color: AppColors.textSecondary,
                onPressed: busy
                    ? null
                    : () => act(() => _api.removeFriend(f.id)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _count(int n, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '$n',
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
      ),
      Text(
        label,
        style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
      ),
    ],
  );

  Widget _content(_FriendsData d) {
    final code = d.settings.inviteCode;
    final active = d.friends.where((f) => f.active).toList();
    final pending = d.friends.where((f) => !f.active).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kode kamu',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      code,
                      key: const ValueKey('invite-code'),
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                  AppTextButton(
                    'Salin',
                    fontSize: 13,
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: code));
                      if (mounted) Snack.show('Kode disalin.');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              PrimaryButton(
                'Bagikan undangan',
                height: 44,
                fontSize: 14,
                onPressed: () => _share(code),
              ),
              const SizedBox(height: 4),
              Center(
                child: AppTextButton(
                  'Tambah teman dengan kode',
                  fontSize: 13,
                  onPressed: busy ? null : _addFriend,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (d.friends.isEmpty)
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Belum ada teman. Bagikan kodemu atau masukkan kode temanmu.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ),
        for (final f in pending) _friend(f),
        for (final f in active) _friend(f),
        const SizedBox(height: 8),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Undanganmu',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _count(d.referral.redeemed, 'bergabung'),
                  const SizedBox(width: 24),
                  _count(d.referral.activated, 'sudah menutup hari'),
                ],
              ),
              const SizedBox(height: 4),
              AppTextButton(
                'Punya kode undangan?',
                fontSize: 13,
                onPressed: busy ? null : _useReferral,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _note(
          'Teman hanya melihat apakah kamu sudah menutup hari, bukan nominal. Tidak ada peringkat antar teman. Kamu bisa mematikannya kapan saja.',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppTopBar(
      'Teman streak',
      onBack: () => AppNav.popOr(Routes.capaian),
    ),
    body: body(
      (d) => d.settings.friendsOn
          ? _content(d)
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _OptIn(
                  icon: Icons.group_outlined,
                  title: 'Saling menjaga streak',
                  body:
                      'Tambahkan teman dengan kode. Kalian bisa melihat apakah masing-masing sudah menutup hari dan berapa hari berturut-turut kalian menutupnya bersama.',
                  sees:
                      'Teman hanya melihat sudah atau belum menutup hari. Tidak ada nominal.',
                  action: 'Nyalakan Teman streak',
                  busy: busy,
                  onEnable: () => _enable(d),
                ),
              ],
            ),
    ),
  );
}

// ── Komunitas (grup tertutup) ────────────────────────────────────────────────────────────────────────

/// Komunitas (W-04): small closed groups joined with a code. Members see who closed today and nothing else.
class GroupsScreen extends StatefulWidget {
  final SocialApi? api;
  final Future<void> Function(String text)? share;
  const GroupsScreen({super.key, this.api, this.share});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen>
    with _SocialLoader<GroupsScreen, List<GroupSummary>> {
  late final SocialApi _api = widget.api ?? liveSocialApi();

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  Future<List<GroupSummary>> fetch() => _api.groups();

  Future<void> _create() async {
    final r = await _ask(
      context,
      title: 'Buat grup',
      labels: ['Nama grup', 'Deskripsi (opsional)'],
      action: 'Buat',
    );
    if (r == null || r.first.isEmpty) return;
    await act(() => _api.createGroup(r[0], r[1]), done: 'Grup dibuat.');
  }

  Future<void> _join() async {
    final r = await _ask(
      context,
      title: 'Gabung dengan kode',
      labels: ['Kode grup'],
      action: 'Gabung',
      hint:
          'Dengan bergabung, anggota lain bisa melihat apakah kamu sudah menutup hari.',
    );
    if (r == null || r.first.isEmpty) return;
    await act(() => _api.joinGroup(r.first), done: 'Kamu bergabung.');
  }

  Future<void> _open(GroupSummary g) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true, // above the shell bottom bar
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => _GroupSheet(group: g, api: _api, share: widget.share),
    );
    if (changed == true) await reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppTopBar('Komunitas', onBack: () => AppNav.popOr(Routes.capaian)),
    body: body(
      (groups) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _title(
            'Grup',
            'Grup kecil tertutup untuk saling menjaga konsistensi',
          ),
          const SizedBox(height: 14),
          if (groups.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Kamu belum ada di grup. Buat grup, atau gabung dengan kode dari temanmu.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            ),
          for (final g in groups)
            AppCard(
              key: ValueKey('group-${g.id}'),
              onTap: () => _open(g),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  IconBadge(
                    Icons.groups_2_outlined,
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
                          g.name,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${g.memberCount} anggota · ${g.closedToday} sudah tutup hari ini',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                ],
              ),
            ),
          const SizedBox(height: 6),
          PrimaryButton(
            'Buat grup',
            leading: const Icon(Icons.add_rounded, color: Colors.white),
            onPressed: busy ? null : _create,
          ),
          const SizedBox(height: 8),
          TonalButton('Gabung dengan kode', onPressed: busy ? null : _join),
          const SizedBox(height: 16),
          AppCard(
            color: AppColors.primary.al(0.08),
            noBorder: true,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Aturan semua grup',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Hanya status hari tertutup yang terlihat. Tidak ada nominal, tidak ada ajakan investasi, tidak ada tautan keluar. Anggota bisa keluar kapan saja.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _GroupSheet extends StatefulWidget {
  final GroupSummary group;
  final SocialApi api;
  final Future<void> Function(String text)? share;
  const _GroupSheet({required this.group, required this.api, this.share});

  @override
  State<_GroupSheet> createState() => _GroupSheetState();
}

class _GroupSheetState extends State<_GroupSheet>
    with _SocialLoader<_GroupSheet, List<GroupMemberToday>> {
  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  Future<List<GroupMemberToday>> fetch() =>
      widget.api.groupMembers(widget.group.id);

  Future<void> _leave() async {
    final g = widget.group;
    final ok = await act(
      () => g.isOwner
          ? widget.api.deleteGroup(g.id)
          : widget.api.leaveGroup(g.id),
      done: g.isOwner ? 'Grup dihapus.' : 'Kamu keluar dari grup.',
    );
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: SheetHandle()),
            const SizedBox(height: 12),
            Text(
              g.name,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (g.description.isNotEmpty)
              Text(
                g.description,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            const SizedBox(height: 12),
            body(
              (members) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Hari ini · ${members.where((m) => m.closedToday).length} dari ${members.length} sudah tutup',
                    key: const ValueKey('group-today'),
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final m in members)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              m.isMe ? '${m.name} (kamu)' : m.name,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Pill(
                            m.closedToday ? 'Sudah tutup' : 'Belum tutup',
                            color: m.closedToday
                                ? AppColors.xpGreen
                                : AppColors.gold,
                            fontSize: 10,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Kode grup: ${g.joinCode}',
                    key: const ValueKey('group-code'),
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                AppTextButton(
                  'Bagikan',
                  fontSize: 13,
                  onPressed: () async =>
                      (widget.share ?? (t) async => Share.share(t))(
                        'Gabung grup "${g.name}" di Daily Rank dengan kode ${g.joinCode}.',
                      ),
                ),
              ],
            ),
            AppTextButton(
              g.isOwner ? 'Hapus grup' : 'Keluar dari grup',
              fontSize: 13,
              color: AppColors.danger,
              onPressed: busy ? null : _leave,
            ),
          ],
        ),
      ),
    );
  }
}
