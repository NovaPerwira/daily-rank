import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/nav/nav.dart';
import '../../core/services/supa.dart';
import '../../core/ui/components.dart';
import '../../core/util/json.dart';

/// Realtime top-100 leaderboard by total XP of all categories (opt-in anonymous).
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> with WidgetsBindingObserver {
  List<Json>? _rows;
  String? _error;
  bool _live = false;
  int _request = 0;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    try {
      final ch = Supa.client.channel('leaderboard-${identityHashCode(this)}');
      ch.onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'leaderboard_entries', callback: (_) => _load()).subscribe((status, _) {
        final live = status == RealtimeSubscribeStatus.subscribed;
        if (mounted) setState(() => _live = live);
        if (live) _load();
      });
      _channel = ch;
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final ch = _channel;
    if (ch != null) unawaited(Supa.client.removeChannel(ch).then((_) {}, onError: (_) {}));
    super.dispose();
  }

  Future<void> _load() async {
    final r = ++_request;
    try {
      // Re-query the top 100 after every event, including changes outside the top 100.
      final res = await Supa.client.from('leaderboard_entries').select('id, display_name, anonymous, total_xp').order('total_xp', ascending: false).order('id', ascending: true).limit(100);
      if (r == _request && mounted) {
        setState(() {
          _rows = jsonObjects(res);
          _error = null;
        });
      }
    } catch (_) {
      if (r == _request && mounted) {
        setState(() {
          _rows = null;
          _error = 'Leaderboard belum dapat dimuat. Periksa koneksi lalu coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppTopBar('Leaderboard', onBack: () => AppNav.popOr(Routes.profile), actions: [
        IconButton(tooltip: 'Privacy', icon: Icon(Icons.privacy_tip_outlined, color: AppColors.primary), onPressed: () => AppNav.push(Routes.privacy)),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Icon(Icons.circle, size: 12, color: _live ? const Color(0xFF4CAF50) : AppColors.warning),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_live ? 'Realtime · Top 100' : 'Menghubungkan pembaruan realtime…', style: TextStyle(color: AppColors.textPrimary, fontSize: 17)),
                Text('🏅 Paling konsisten — peringkat dari XP perilaku sehat (mencatat, check-in, quest, review, goal), bukan dari kekayaan. Saldo dan nominal tidak pernah ditampilkan.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4)),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, style: TextStyle(color: AppColors.textSecondary)),
                    AppTextButton('Coba lagi', onPressed: _load),
                  ]),
                )
              : rows == null
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
                        if (rows.isEmpty) Padding(padding: const EdgeInsets.all(32), child: Text('Belum ada peserta. XP akun yang terdaftar akan muncul di sini.', style: TextStyle(color: AppColors.textSecondary))),
                        for (final row in rows)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            child: Row(children: [
                              Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: AppColors.primary.al(0.25), shape: BoxShape.circle),
                                // Ties share a rank (first row with the same XP).
                                child: Text('${rows.indexWhere((r) => (r.long('total_xp') ?? 0) == (row.long('total_xp') ?? 0)) + 1}', style: TextStyle(color: AppColors.textPrimary)),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(row.str('display_name') ?? '', style: TextStyle(color: AppColors.textPrimary, fontSize: 17)),
                                  if (row.bool_('anonymous') == true) Text('Identitas disembunyikan', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                                ]),
                              ),
                              Text('${row.long('total_xp') ?? 0} XP', style: TextStyle(color: AppColors.textPrimary)),
                            ]),
                          ),
                      ]),
                    ),
        ),
      ]),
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
      final row = await Supa.client.from('profiles').select('leaderboard_anonymous').eq('user_id', user.id).single();
      if (mounted) setState(() => _anonymous = row.bool_('leaderboard_anonymous') ?? false);
    } catch (_) {
      if (mounted) setState(() => _error = 'Pengaturan privasi belum dapat dimuat. Coba lagi.');
    }
  }

  Future<void> _save(bool value) async {
    setState(() => _saving = true);
    try {
      final user = Supa.client.auth.currentUser;
      if (user == null) throw StateError('Login diperlukan');
      await Supa.client.from('profiles').update({'leaderboard_anonymous': value}).eq('user_id', user.id).select('user_id').single();
      if (mounted) setState(() => _anonymous = value);
    } catch (_) {
      Snack.show('Gagal menyimpan privasi. Pengaturan sebelumnya tetap berlaku.');
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppTopBar('Privacy', onBack: () => AppNav.popOr(Routes.profile)),
        body: _error != null
            ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, style: TextStyle(color: AppColors.textSecondary)), AppTextButton('Coba lagi', onPressed: _load)]))
            : _anonymous == null
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Anonim di leaderboard', style: TextStyle(color: AppColors.textPrimary, fontSize: 17)),
                              Text('Aktif: nama disembunyikan. Nonaktif: username ditampilkan bersama total XP.', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                            ]),
                          ),
                          const SizedBox(width: 12),
                          AppSwitch(value: _anonymous!, onChanged: _saving ? null : _save),
                        ]),
                      ),
                      if (_saving) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text('Perubahan berlaku untuk leaderboard di semua perangkat. Identitas yang sebelumnya sudah dilihat orang lain tidak dapat ditarik kembali.', style: TextStyle(color: AppColors.textSecondary)),
                      ),
                    ]),
                  ),
      );
}
