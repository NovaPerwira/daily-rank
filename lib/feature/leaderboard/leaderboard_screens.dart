import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/demo/demo.dart';
import '../../core/nav/nav.dart';
import '../../core/services/supa.dart';
import '../../core/ui/components.dart';
import '../../core/ui/fintech.dart';
import '../../core/util/json.dart';
import 'leaderboard_repository.dart';

/// Top-100 leaderboard by total XP of all categories (opt-in anonymous).
/// Read on open, on resume (served from a 60 s cache) and on pull-to-refresh. It deliberately does NOT subscribe to
/// Realtime: pushing every change to every open client multiplies load by the number of users.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

final LeaderboardRepository _repo = LeaderboardRepository(
  fetchTop: (limit) async {
    if (kDemo) {
      return const [
        LeaderboardEntry('Nadia', false, 880),
        LeaderboardEntry('Dimas', false, 790),
        LeaderboardEntry('Anonim 9B', true, 720),
        LeaderboardEntry('Siti', false, 640),
        LeaderboardEntry('Budi', false, 590),
        LeaderboardEntry('Anonim 2C', true, 560),
        LeaderboardEntry('Rahmat', false, 540),
        LeaderboardEntry('Lina', false, 510),
      ];
    }
    final res = await Supa.client
        .from('leaderboard_entries')
        .select('display_name, anonymous, total_xp')
        .order('total_xp', ascending: false)
        .order('id', ascending: true)
        .limit(limit);
    return [
      for (final r in jsonObjects(res))
        LeaderboardEntry(
          r.str('display_name') ?? '',
          r.bool_('anonymous') ?? false,
          r.long('total_xp') ?? 0,
        ),
    ];
  },
  fetchMyRank: () async {
    if (kDemo) return const MyRank(7, 540, 30);
    final res = jsonObjects(await Supa.client.rpc('leaderboard_my_rank'));
    if (res.isEmpty) return null;
    final r = res.first;
    return MyRank(
      r.long('rank') ?? 0,
      r.long('total_xp') ?? 0,
      r.long('players') ?? 0,
    );
  },
);

class _LeaderboardScreenState extends State<LeaderboardScreen>
    with WidgetsBindingObserver {
  LeaderboardSnapshot? _snap;
  String? _error;
  bool _stale = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _snap = _repo.cached;
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final r = ++_request;
    try {
      final snap = await _repo.load(force: force);
      if (r == _request && mounted) {
        setState(() {
          _snap = snap;
          _error = null;
          _stale = false;
        });
      }
    } catch (_) {
      if (r == _request && mounted) {
        setState(() {
          // Keep what is on screen and say it is old, instead of blanking the list.
          _stale = _snap != null;
          _error = _snap == null
              ? 'Leaderboard belum dapat dimuat. Periksa koneksi lalu coba lagi.'
              : null;
        });
      }
    }
  }

  static const _avatarColors = [
    Color(0xFFEC4899),
    Color(0xFF3B82F6),
    Color(0xFF14B8A6),
    Color(0xFFF59E0B),
    Color(0xFF8B5CF6),
    Color(0xFF64748B),
    Color(0xFFEF4444),
  ];

  Widget _hero(MyRank? me) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: HeroBackground(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _chip('Top 100'),
              const SizedBox(width: 8),
              _chip(_stale ? 'Data lama' : 'Diperbarui'),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white.al(0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.emoji_events_outlined,
                  color: Color(0xFFFFB347),
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me == null ? 'Peringkat' : 'Peringkat ${me.rank}',
                      style: const TextStyle(
                        color: HeaderColors.text,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                    Text(
                      me == null
                          ? 'Papan konsistensi'
                          : 'dari ${me.players} · ${me.xp} XP',
                      style: const TextStyle(
                        color: HeaderColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Peringkat dari XP kebiasaan sehat, bukan dari kekayaan. Saldo dan nominal tidak pernah ditampilkan.',
            style: TextStyle(
              color: HeaderColors.textMuted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _chip(String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white.al(0.16),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      t,
      style: const TextStyle(
        color: HeaderColors.text,
        fontSize: 10,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _row(List<LeaderboardEntry> rows, LeaderboardEntry row, MyRank? me) {
    final rank = LeaderboardRepository.rankOf(rows, row.xp);
    final mine = me != null && me.rank == rank && me.xp == row.xp;
    final name = row.name.isEmpty ? 'Anonim' : row.name;
    final color =
        _avatarColors[name.codeUnits.fold<int>(0, (a, c) => a + c) %
            _avatarColors.length];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: mine ? AppColors.primary.al(0.08) : null,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '$rank',
              style: TextStyle(
                color: rank <= 5 ? AppColors.xpGreen : AppColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Text(
              name.characters.first.toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              mine ? '$name (kamu)' : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: mine ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            '${row.xp} XP',
            style: TextStyle(
              color: mine ? AppColors.gold : AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _snap?.top;
    final me = _snap?.me;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppTopBar(
        'Peringkat',
        onBack: () => AppNav.popOr(Routes.profile),
        actions: [
          IconButton(
            tooltip: 'Privacy',
            icon: Icon(Icons.privacy_tip_outlined, color: AppColors.primary),
            onPressed: () => AppNav.push(Routes.privacy),
          ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _error!,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  AppTextButton(
                    'Coba lagi',
                    onPressed: () => _load(force: true),
                  ),
                ],
              ),
            )
          : rows == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => _load(force: true),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  _hero(me),
                  const SizedBox(height: 16),
                  if (rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'Belum ada peserta. XP akun yang terdaftar akan muncul di sini.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: softShadow(),
                      ),
                      child: Column(
                        children: [for (final row in rows) _row(rows, row, me)],
                      ),
                    ),
                  const SizedBox(height: 16),
                  AppCard(
                    onTap: () => AppNav.push(Routes.privacy),
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Nama di papan',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Atur apakah namamu disamarkan untuk orang asing.',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Leaderboard privacy: anonymous display toggle stored on the profile.
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});
  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  bool? _anonymous;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final user = Supa.client.auth.currentUser;
      if (user == null) throw StateError('Login diperlukan');
      final row = await Supa.client
          .from('profiles')
          .select('leaderboard_anonymous')
          .eq('user_id', user.id)
          .single();
      if (mounted)
        setState(
          () => _anonymous = row.bool_('leaderboard_anonymous') ?? false,
        );
    } catch (_) {
      if (mounted)
        setState(
          () => _error = 'Pengaturan privasi belum dapat dimuat. Coba lagi.',
        );
    }
  }

  Future<void> _save(bool value) async {
    setState(() => _saving = true);
    try {
      final user = Supa.client.auth.currentUser;
      if (user == null) throw StateError('Login diperlukan');
      await Supa.client
          .from('profiles')
          .update({'leaderboard_anonymous': value})
          .eq('user_id', user.id)
          .select('user_id')
          .single();
      if (mounted) setState(() => _anonymous = value);
    } catch (_) {
      Snack.show(
        'Gagal menyimpan privasi. Pengaturan sebelumnya tetap berlaku.',
      );
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppTopBar('Privacy', onBack: () => AppNav.popOr(Routes.profile)),
    body: _error != null
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, style: TextStyle(color: AppColors.textSecondary)),
                AppTextButton('Coba lagi', onPressed: _load),
              ],
            ),
          )
        : _anonymous == null
        ? const Center(child: CircularProgressIndicator())
        : Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Anonim di leaderboard',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 17,
                              ),
                            ),
                            Text(
                              'Aktif: nama disembunyikan. Nonaktif: username ditampilkan bersama total XP.',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      AppSwitch(
                        value: _anonymous!,
                        onChanged: _saving ? null : _save,
                      ),
                    ],
                  ),
                ),
                if (_saving)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Perubahan berlaku untuk leaderboard di semua perangkat. Identitas yang sebelumnya sudah dilihat orang lain tidak dapat ditarik kembali.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
  );
}
