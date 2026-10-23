import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

enum AuthMethod { email, google, web3 }

final _evmAddress = RegExp(r'0x[0-9a-fA-F]{40}');

/// EVM address of a Supabase "web3" identity, or null for other accounts.
///
/// Supabase stores the verified address inside the identity subject
/// (`web3:ethereum:0x…`) and custom claims; the exact nesting has changed
/// between Auth releases, so the first EVM address anywhere in the web3
/// identity is used. The server applies the same rule.
String? walletAddressOf(User? user) {
  for (final identity in user?.identities ?? const <UserIdentity>[]) {
    if (identity.provider != 'web3') continue;
    final raw = jsonEncode({
      'id': identity.id,
      'identity_id': identity.identityId,
      'data': identity.identityData,
    });
    final match = _evmAddress.firstMatch(raw);
    if (match != null) return match.group(0)!.toLowerCase();
  }
  return null;
}

AuthMethod authMethodOf(User? user) {
  if (walletAddressOf(user) != null) return AuthMethod.web3;
  final provider = user?.appMetadata['provider'];
  final providers = user?.appMetadata['providers'];
  if (provider == 'google' ||
      (providers is List && providers.contains('google'))) {
    return AuthMethod.google;
  }
  return AuthMethod.email;
}

String shortAddress(String address) => address.length < 12
    ? address
    : '${address.substring(0, 6)}…${address.substring(address.length - 4)}';

/// Display name for a freshly created account that never typed a username.
String defaultUsername(User user) {
  final meta = user.userMetadata ?? const {};
  for (final key in ['username', 'full_name', 'name']) {
    final value = meta[key];
    if (value is String && value.trim().length >= 3) return value.trim();
  }
  final wallet = walletAddressOf(user);
  if (wallet != null) return 'Hero ${wallet.substring(2, 8)}';
  final local = (user.email ?? '').split('@').first;
  return local.length >= 3 ? local : 'Hero ${user.id.substring(0, 6)}';
}
