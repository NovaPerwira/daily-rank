import 'dart:async';

import 'package:flutter/widgets.dart';
import '../../../core/services/prefs.dart';
import 'package:reown_appkit/reown_appkit.dart';

import 'siwe_message.dart';

class Web3Config {
  static String get projectId => Env.reownProjectId.trim();
  static String get appUrl => Env.web3AppUrl.trim();
  static bool get isConfigured =>
      projectId.isNotEmpty && appUrl.startsWith('https://');
}

class WalletSignature {
  final String address;
  final String message;
  final String signature;
  const WalletSignature(this.address, this.message, this.signature);
}

class WalletConnectorException implements Exception {
  final String message;
  const WalletConnectorException(this.message);
  @override
  String toString() => message;
}

/// Thin wrapper over Reown AppKit: pick a wallet, then `personal_sign` a SIWE
/// message. The WalletConnect session is only needed for signing; tracking
/// runs server-side from the verified address, so it is disconnected after.
class WalletConnector {
  ReownAppKitModal? _modal;
  final _connected = StreamController<String?>.broadcast();

  /// Emits the connected address, or null on disconnect.
  Stream<String?> get connectionChanges => _connected.stream;

  String? get address => _modal?.session?.getAddress('eip155');
  bool get isConnected => _modal?.isConnected == true && address != null;

  Future<void> init(BuildContext context) async {
    if (!Web3Config.isConfigured) {
      throw const WalletConnectorException(
        'Login wallet belum dikonfigurasi. Isi REOWN_PROJECT_ID dan WEB3_APP_URL.',
      );
    }
    final modal = ReownAppKitModal(
      context: context,
      projectId: Web3Config.projectId,
      enableAnalytics: false,
      disconnectOnDispose: true,
      metadata: PairingMetadata(
        name: 'kavushion',
        description: 'Masuk dengan wallet & lacak aktivitas on-chain',
        url: Web3Config.appUrl,
        icons: const [],
        redirect: const Redirect(native: 'kavushion://wallet', linkMode: false),
      ),
    );
    modal.onModalConnect.subscribe(_onConnect);
    modal.onModalDisconnect.subscribe(_onDisconnect);
    _modal = modal;
    await modal.init();
  }

  void _onConnect(ModalConnect? _) => _connected.add(address);
  void _onDisconnect(ModalDisconnect? _) => _connected.add(null);

  Future<void> openWalletPicker() => _modal!.openModalView();

  Future<WalletSignature> signIn({DateTime? now}) async {
    final modal = _modal;
    final from = address;
    if (modal == null || from == null) {
      throw const WalletConnectorException('Hubungkan wallet terlebih dahulu.');
    }
    final caip = _caipChain(modal.selectedChain?.chainId);
    final message = SiweMessage(
      appUri: Uri.parse(Web3Config.appUrl),
      address: from,
      chainId: int.parse(caip.split(':').last),
      now: now ?? DateTime.now(),
    );
    final result = await modal.request(
      topic: modal.session!.topic,
      chainId: caip,
      request: SessionRequestParams(
        method: 'personal_sign',
        params: [message.personalSignHex, message.address],
      ),
    );
    if (result is! String || !result.startsWith('0x')) {
      throw const WalletConnectorException('Tanda tangan ditolak di wallet.');
    }
    return WalletSignature(message.address, message.text, result);
  }

  /// Non-EVM chains are not supported by the tracker, so default to mainnet.
  static String _caipChain(String? chainId) {
    if (chainId == null || chainId.isEmpty) return 'eip155:1';
    final caip = chainId.contains(':') ? chainId : 'eip155:$chainId';
    return caip.startsWith('eip155:') ? caip : 'eip155:1';
  }

  Future<void> dispose() async {
    final modal = _modal;
    _modal = null;
    await _connected.close();
    if (modal == null) return;
    modal.onModalConnect.unsubscribe(_onConnect);
    modal.onModalDisconnect.unsubscribe(_onDisconnect);
    try {
      if (modal.isConnected) await modal.disconnect();
    } catch (_) {
      // Best effort: the wallet may already have dropped the session.
    }
    await modal.dispose();
  }
}
