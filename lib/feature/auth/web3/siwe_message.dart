import 'dart:convert';
import 'dart:math';

import 'package:eip55/eip55.dart';

/// Sign-In with Ethereum (EIP-4361) message accepted by Supabase
/// `signInWithWeb3`. Supabase verifies the signature, the issued-at window and
/// that [uri] is one of the project's allowed redirect URLs.
class SiweMessage {
  final String domain;
  final String address;
  final String statement;
  final Uri uri;
  final int chainId;
  final String nonce;
  final DateTime issuedAt;
  final DateTime expirationTime;

  SiweMessage({
    required Uri appUri,
    required String address,
    required this.chainId,
    required DateTime now,
    String? nonce,
    this.statement =
        'Masuk ke kavushion. Tanda tangan ini gratis, tidak mengirim transaksi, dan tidak memberi akses ke dana Anda.',
  }) : domain = appUri.host,
       uri = appUri,
       address = checksumAddress(address),
       nonce = nonce ?? generateNonce(),
       issuedAt = now.toUtc(),
       expirationTime = now.toUtc().add(const Duration(minutes: 10)) {
    if (appUri.scheme != 'https' || appUri.host.isEmpty) {
      throw ArgumentError.value(appUri, 'appUri', 'Must be an https URL');
    }
    if (chainId <= 0) throw ArgumentError.value(chainId, 'chainId');
    if (!RegExp(r'^[a-zA-Z0-9]{8,}$').hasMatch(this.nonce)) {
      throw ArgumentError.value(this.nonce, 'nonce');
    }
    if (statement.contains('\n')) {
      throw ArgumentError.value(statement, 'statement', 'Must be one line');
    }
  }

  static String checksumAddress(String address) {
    final value = address.trim();
    if (!RegExp(r'^0x[0-9a-fA-F]{40}$').hasMatch(value)) {
      throw ArgumentError.value(address, 'address', 'Not an EVM address');
    }
    return toChecksumAddress(value);
  }

  static String generateNonce([Random? random]) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final rng = random ?? Random.secure();
    return List.generate(16, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  String get text => [
    '$domain wants you to sign in with your Ethereum account:',
    address,
    '',
    statement,
    '',
    'URI: $uri',
    'Version: 1',
    'Chain ID: $chainId',
    'Nonce: $nonce',
    'Issued At: ${_iso(issuedAt)}',
    'Expiration Time: ${_iso(expirationTime)}',
  ].join('\n');

  /// `personal_sign` payload: UTF-8 bytes as 0x-prefixed hex, the encoding
  /// every WalletConnect wallet accepts.
  String get personalSignHex =>
      '0x${utf8.encode(text).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';

  static String _iso(DateTime t) =>
      '${t.toIso8601String().split('.').first}Z';
}
