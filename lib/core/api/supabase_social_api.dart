import '../util/format.dart';
import 'api_error.dart';
import 'postgrest_gateway.dart';
import 'social_api.dart';

/// [SocialApi] over the RPC functions of `20261102000000_social.sql`. Parsing is strict: a row outside the contract is
/// reported as an error instead of being guessed at.
class SupabaseSocialApi implements SocialApi {
  final PostgrestGateway _db;

  /// The person's own calendar day. The server shows "closed today" for this day, so someone outside WIB sees
  /// their own today and not Jakarta's.
  final DateTime Function() _today;
  SupabaseSocialApi(this._db, {DateTime Function()? today})
    : _today = today ?? Dates.today;

  Map<String, Object?> get _day => {'p_today': Dates.iso(_today())};

  static const _malformed = ApiError(
    ApiErrorCode.unknown,
    'malformed social row',
  );

  /// PostgREST returns a list for set-returning functions and an object for a single composite row.
  static List<Map<String, Object?>> _rows(Object? raw) {
    if (raw == null) return const [];
    final list = raw is List ? raw : [raw];
    return [
      for (final r in list)
        if (r is Map) Map<String, Object?>.from(r) else throw _malformed,
    ];
  }

  static Map<String, Object?> _one(Object? raw) {
    final rows = _rows(raw);
    if (rows.isEmpty) throw _malformed;
    return rows.first;
  }

  static T _as<T>(Map<String, Object?> r, String key) {
    final v = r[key];
    if (v is T) return v as T;
    throw _malformed;
  }

  static T? _opt<T>(Map<String, Object?> r, String key) {
    final v = r[key];
    if (v == null) return null;
    if (v is T) return v as T;
    throw _malformed;
  }

  /// Counts come back as int, but a numeric string or double must not crash the screen.
  static int _int(Map<String, Object?> r, String key) {
    final v = r[key];
    if (v is int) return v;
    if (v is num) return v.toInt();
    throw _malformed;
  }

  static int? _intOpt(Map<String, Object?> r, String key) =>
      r[key] == null ? null : _int(r, key);

  SocialSettings _settings(Object? raw) {
    final r = _one(raw);
    return SocialSettings(
      alias: _opt<String>(r, 'alias'),
      leagueOn: _as<bool>(r, 'league_opt_in'),
      friendsOn: _as<bool>(r, 'friends_opt_in'),
      inviteCode: _as<String>(r, 'invite_code'),
    );
  }

  @override
  Future<SocialSettings> settings() async =>
      _settings(await _db.rpc('social_get', {}));

  @override
  Future<SocialSettings> updateSettings({
    required bool league,
    required bool friends,
    String? alias,
  }) async => _settings(
    await _db.rpc('social_set', {
      'p_league': league,
      'p_friends': friends,
      if (alias != null) 'p_alias': alias,
    }),
  );

  @override
  Future<void> joinLeague() async {
    await _db.rpc('league_join', {});
  }

  @override
  Future<List<LeagueRow>> leagueBoard() async {
    final rows = _rows(await _db.rpc('league_board', {}));
    try {
      return [
        for (final r in rows)
          LeagueRow(
            position: _int(r, 'pos'),
            name: _as<String>(r, 'display_name'),
            weekXp: _int(r, 'week_xp'),
            isMe: _as<bool>(r, 'is_me'),
            zone: LeagueZone.parse(r['zone']),
          ),
      ];
    } on FormatException {
      throw _malformed;
    }
  }

  @override
  Future<void> leaveLeague() async {
    await _db.rpc('league_leave', {});
  }

  @override
  Future<List<FriendRow>> friends() async {
    final rows = _rows(await _db.rpc('friends_overview', _day));
    return [
      for (final r in rows)
        FriendRow(
          id: _as<String>(r, 'friendship_id'),
          active: _as<String>(r, 'friend_status') == 'active',
          incoming: _as<bool>(r, 'incoming'),
          name: _as<String>(r, 'display_name'),
          closedToday: _opt<bool>(r, 'closed_today'),
          weekClosed: _intOpt(r, 'week_closed'),
          streakTogether: _intOpt(r, 'streak_together'),
        ),
    ];
  }

  @override
  Future<void> requestFriend(String code) async {
    await _db.rpc('friend_request', {'p_code': code.trim()});
  }

  @override
  Future<void> answerFriend(String id, {required bool accept}) async {
    await _db.rpc('friend_respond', {'p_id': id, 'p_accept': accept});
  }

  @override
  Future<void> removeFriend(String id) async {
    await _db.rpc('friend_remove', {'p_id': id});
  }

  @override
  Future<ReferralSummary> referralSummary() async {
    final rows = _rows(await _db.rpc('referral_summary', {}));
    if (rows.isEmpty) return const ReferralSummary(0, 0);
    return ReferralSummary(
      _int(rows.first, 'redeemed'),
      _int(rows.first, 'activated'),
    );
  }

  @override
  Future<void> redeemReferral(String code) async {
    await _db.rpc('referral_redeem', {'p_code': code.trim()});
  }

  @override
  Future<List<GroupSummary>> groups() async {
    final rows = _rows(await _db.rpc('community_groups_list', _day));
    return [
      for (final r in rows)
        GroupSummary(
          id: _as<String>(r, 'group_id'),
          name: _as<String>(r, 'name'),
          description: _as<String>(r, 'description'),
          joinCode: _as<String>(r, 'join_code'),
          memberCount: _int(r, 'member_count'),
          closedToday: _int(r, 'closed_today'),
          isOwner: _as<bool>(r, 'is_owner'),
        ),
    ];
  }

  @override
  Future<void> createGroup(String name, String description) async {
    await _db.rpc('community_create_group', {
      'p_name': name,
      'p_description': description,
    });
  }

  @override
  Future<void> joinGroup(String code) async {
    await _db.rpc('community_join_code', {'p_code': code.trim()});
  }

  @override
  Future<void> leaveGroup(String id) async {
    await _db.rpc('community_leave', {'p_group': id});
  }

  @override
  Future<void> deleteGroup(String id) async {
    await _db.rpc('community_delete_group', {'p_group': id});
  }

  @override
  Future<List<GroupMemberToday>> groupMembers(String id) async {
    final rows = _rows(
      await _db.rpc('community_members_today', {'p_group': id, ..._day}),
    );
    return [
      for (final r in rows)
        GroupMemberToday(
          name: _as<String>(r, 'display_name'),
          closedToday: _as<bool>(r, 'closed_today'),
          weekClosed: _int(r, 'week_closed'),
          isMe: _as<bool>(r, 'is_me'),
        ),
    ];
  }
}
