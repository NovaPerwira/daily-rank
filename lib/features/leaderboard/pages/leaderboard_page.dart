import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/supabase_service.dart';

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});
  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage>
    with WidgetsBindingObserver {
  RealtimeChannel? _channel;
  List<Map<String, dynamic>>? _rows;
  String? _error;
  bool _live = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _channel = SupabaseService.client
        .channel('leaderboard-${identityHashCode(this)}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'leaderboard_entries',
          callback: (_) => _load(),
        )
        .subscribe((status, error) {
          if (!mounted) return;
          setState(() => _live = status == RealtimeSubscribeStatus.subscribed);
          if (_live) _load();
        });
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    try {
      // Re-query top 100 after every event, including changes outside the top 100.
      final rows = await SupabaseService.client
          .from('leaderboard_entries')
          .select('id,display_name,anonymous,total_xp')
          .order('total_xp', ascending: false)
          .order('id')
          .limit(100);
      if (mounted && request == _request) {
        setState(() {
          _rows = rows;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted && request == _request) {
        setState(() {
          _rows = null;
          _error =
              'Leaderboard belum dapat dimuat. Periksa koneksi lalu coba lagi.';
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_channel != null) {
      unawaited(SupabaseService.client.removeChannel(_channel!));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Leaderboard'),
      actions: [
        IconButton(
          tooltip: 'Privacy',
          onPressed: () => context.push('/privacy'),
          icon: const Icon(Icons.privacy_tip_outlined),
        ),
      ],
    ),
    body: Column(
      children: [
        ListTile(
          leading: Icon(
            Icons.circle,
            size: 12,
            color: _live ? Colors.green : Colors.orange,
          ),
          title: Text(
            _live ? 'Realtime · Top 100' : 'Menghubungkan pembaruan realtime…',
          ),
          subtitle: const Text(
            'Peringkat berdasarkan total XP semua kategori. XP sama mendapat peringkat sama.',
          ),
        ),
        Expanded(
          child: _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!),
                        TextButton(
                          onPressed: _load,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : _rows == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: _rows!.isEmpty ? 1 : _rows!.length,
                    itemBuilder: (context, index) {
                      if (_rows!.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(32),
                          child: Text(
                            'Belum ada peserta. XP akun yang terdaftar akan muncul di sini.',
                          ),
                        );
                      }
                      final row = _rows![index];
                      final rank =
                          _rows!.indexWhere(
                            (other) => other['total_xp'] == row['total_xp'],
                          ) +
                          1;
                      return ListTile(
                        leading: CircleAvatar(child: Text('$rank')),
                        title: Text(row['display_name'] as String),
                        subtitle: row['anonymous'] == true
                            ? const Text('Identitas disembunyikan')
                            : null,
                        trailing: Text('${row['total_xp']} XP'),
                      );
                    },
                  ),
                ),
        ),
      ],
    ),
  );
}
