import 'package:flutter/foundation.dart';

import '../../core/services/prefs.dart';

/// Mode tenang: hides rank, XP, chests and the leaderboard for people who find them stressful. Only the money
/// features remain. A device setting kept per account; turning it off brings everything back unchanged.
class CalmMode extends ChangeNotifier {
  CalmMode._();
  static final CalmMode instance = CalmMode._();

  static String _key() => 'calm_mode_v1:${AccountScope.user ?? 'guest'}';

  static bool get on => Prefs.getBool(_key()) ?? false;

  static Future<void> set(bool value) async {
    await Prefs.setBool(_key(), value);
    instance.notifyListeners();
  }
}
