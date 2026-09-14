import 'package:flutter/material.dart';
import '../../../core/services/supabase_service.dart';

class PrivacyPage extends StatefulWidget {
  const PrivacyPage({super.key});
  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> {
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
      final client = SupabaseService.client;
      final user = client.auth.currentUser;
      if (user == null) throw StateError('Login diperlukan');
      final row = await client
          .from('profiles')
          .select('leaderboard_anonymous')
          .eq('user_id', user.id)
          .single();
      if (mounted) {
        setState(() => _anonymous = row['leaderboard_anonymous'] as bool);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Pengaturan privasi belum dapat dimuat. Coba lagi.',
        );
      }
    }
  }

  Future<void> _save(bool value) async {
    setState(() => _saving = true);
    try {
      final client = SupabaseService.client;
      final user = client.auth.currentUser;
      if (user == null) throw StateError('Login diperlukan');
      await client
          .from('profiles')
          .update({'leaderboard_anonymous': value})
          .eq('user_id', user.id)
          .select('user_id')
          .single();
      if (mounted) setState(() => _anonymous = value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Gagal menyimpan privasi. Pengaturan sebelumnya tetap berlaku.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Privacy')),
    body: _error != null
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!),
                TextButton(onPressed: _load, child: const Text('Coba lagi')),
              ],
            ),
          )
        : _anonymous == null
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(20),
            children: [
              SwitchListTile(
                title: const Text('Anonim di leaderboard'),
                subtitle: const Text(
                  'Aktif: nama disembunyikan. Nonaktif: username ditampilkan bersama total XP.',
                ),
                value: _anonymous!,
                onChanged: _saving ? null : _save,
              ),
              if (_saving) const LinearProgressIndicator(),
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Perubahan berlaku untuk leaderboard di semua perangkat. Identitas yang sebelumnya sudah dilihat orang lain tidak dapat ditarik kembali.',
                ),
              ),
            ],
          ),
  );
}
