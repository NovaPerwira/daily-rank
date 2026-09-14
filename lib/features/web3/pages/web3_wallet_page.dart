import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:reown_appkit/reown_appkit.dart';

class Web3WalletPage extends StatefulWidget {
  const Web3WalletPage({super.key});
  @override
  State<Web3WalletPage> createState() => _Web3WalletPageState();
}

class _Web3WalletPageState extends State<Web3WalletPage> {
  ReownAppKitModal? _modal;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  Future<void> _initialize() async {
    if (!mounted) return;
    final projectId = dotenv.env['REOWN_PROJECT_ID']?.trim() ?? '';
    final appUrl = dotenv.env['WEB3_APP_URL']?.trim() ?? '';
    if (projectId.isEmpty || !appUrl.startsWith('https://')) {
      setState(
        () => _error =
            'Koneksi wallet belum dikonfigurasi. Isi REOWN_PROJECT_ID dan WEB3_APP_URL pada konfigurasi aplikasi.',
      );
      return;
    }
    setState(() {
      _error = null;
      _ready = false;
    });
    try {
      final modal = ReownAppKitModal(
        context: context,
        projectId: projectId,
        enableAnalytics: false,
        disconnectOnDispose: true,
        metadata: PairingMetadata(
          name: 'kavushion',
          description: 'Life rank wallet connection',
          url: appUrl,
          icons: const [],
          redirect: const Redirect(
            native: 'kavushion://wallet',
            linkMode: false,
          ),
        ),
      );
      _modal = modal;
      await modal.init();
      if (!mounted) {
        await modal.dispose();
        return;
      }
      setState(() => _ready = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Layanan wallet tidak dapat terhubung. Periksa koneksi dan konfigurasi Reown.',
        );
      }
    }
  }

  @override
  void dispose() {
    if (_ready) _modal?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Web3 Wallet')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.account_balance_wallet_outlined, size: 64),
        const SizedBox(height: 20),
        const Text(
          'Hubungkan wallet',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        const Text(
          'Pilih wallet atau pindai QR, lalu setujui koneksi di wallet Anda. Alamat wallet tidak ditampilkan di leaderboard. Koneksi dilepas saat halaman ini ditutup.',
        ),
        const SizedBox(height: 24),
        if (_error != null)
          Text(_error!)
        else if (!_ready)
          const Center(child: CircularProgressIndicator())
        else ...[
          AppKitModalNetworkSelectButton(appKit: _modal!),
          AppKitModalConnectButton(appKit: _modal!),
          AppKitModalAccountButton(appKitModal: _modal!),
        ],
      ],
    ),
  );
}
