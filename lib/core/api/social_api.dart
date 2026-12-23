import 'api_error.dart';

/// Client contract of the social functions (API/SOCIAL_API.md). Nothing here carries a user id, a username or an
/// amount of money: only aliases, XP of the week and whether someone closed their day.

class SocialSettings {
  final String? alias;
  final bool leagueOn;
  final bool friendsOn;

  /// Doubles as the friend code and the referral code.
  final String inviteCode;
  const SocialSettings({
    required this.alias,
    required this.leagueOn,
    required this.friendsOn,
    required this.inviteCode,
  });
}

enum LeagueZone {
  up,
  down,
  stay;

  static LeagueZone parse(Object? v) => values.firstWhere(
    (z) => z.name == v,
    orElse: () => throw const FormatException('league zone'),
  );
}

class LeagueRow {
  final int position;
  final String name;
  final int weekXp;
  final bool isMe;
  final LeagueZone zone;
  const LeagueRow({
    required this.position,
    required this.name,
    required this.weekXp,
    required this.isMe,
    required this.zone,
  });
}

class FriendRow {
  final String id;
  final bool active;

  /// A request somebody else sent me and I still have to answer.
  final bool incoming;
  final String name;

  /// Null until the friendship is active and both people turned friends on: nothing is shared before that.
  final bool? closedToday;
  final int? weekClosed;
  final int? streakTogether;
  const FriendRow({
    required this.id,
    required this.active,
    required this.incoming,
    required this.name,
    this.closedToday,
    this.weekClosed,
    this.streakTogether,
  });

  bool get sharesStatus => closedToday != null;
}

class ReferralSummary {
  final int redeemed;
  final int activated;
  const ReferralSummary(this.redeemed, this.activated);
}

class GroupSummary {
  final String id;
  final String name;
  final String description;
  final String joinCode;
  final int memberCount;
  final int closedToday;
  final bool isOwner;
  const GroupSummary({
    required this.id,
    required this.name,
    required this.description,
    required this.joinCode,
    required this.memberCount,
    required this.closedToday,
    required this.isOwner,
  });
}

class GroupMemberToday {
  final String name;
  final bool closedToday;
  final int weekClosed;
  final bool isMe;
  const GroupMemberToday({
    required this.name,
    required this.closedToday,
    required this.weekClosed,
    required this.isMe,
  });
}

abstract class SocialApi {
  Future<SocialSettings> settings();

  /// [alias] null keeps it, an empty string clears it.
  Future<SocialSettings> updateSettings({
    required bool league,
    required bool friends,
    String? alias,
  });

  Future<void> joinLeague();
  Future<List<LeagueRow>> leagueBoard();
  Future<void> leaveLeague();

  Future<List<FriendRow>> friends();
  Future<void> requestFriend(String code);
  Future<void> answerFriend(String id, {required bool accept});
  Future<void> removeFriend(String id);

  Future<ReferralSummary> referralSummary();
  Future<void> redeemReferral(String code);

  Future<List<GroupSummary>> groups();
  Future<void> createGroup(String name, String description);
  Future<void> joinGroup(String code);
  Future<void> leaveGroup(String id);
  Future<void> deleteGroup(String id);
  Future<List<GroupMemberToday>> groupMembers(String id);
}

/// What the user reads for a social error. Never the server message. Falls back to the generic text of the core error.
String socialErrorText(ApiError e) => switch (e.serverCode) {
  'E_ALIAS_INVALID' =>
    'Nama tampilan 3 sampai 20 karakter: huruf, angka, spasi, titik, garis bawah, atau tanda hubung.',
  'E_LEAGUE_OFF' => 'Nyalakan Liga dulu.',
  'E_FRIENDS_OFF' => 'Nyalakan Teman streak dulu.',
  'E_FRIEND_CODE' =>
    'Kode tidak dikenal, atau pemiliknya belum menyalakan Teman streak.',
  'E_FRIEND_LIMIT' => 'Daftar temanmu atau permintaanmu sudah penuh.',
  'E_FRIEND_NOT_FOUND' => 'Permintaan ini sudah tidak ada.',
  'E_REFERRAL_CODE' => 'Kode undangan tidak dikenal.',
  'E_REFERRAL_USED' => 'Kamu sudah pernah memakai kode undangan.',
  'E_REFERRAL_NOT_NEW' => 'Kode undangan hanya untuk akun yang baru mulai.',
  'E_REFERRAL_LIMIT' => 'Kode ini sudah mencapai batas pemakaian.',
  'E_GROUP_INVALID' =>
    'Nama grup 3 sampai 60 karakter, deskripsi paling banyak 280.',
  'E_GROUP_LIMIT' => 'Kamu sudah mencapai batas jumlah grup.',
  'E_GROUP_FULL' => 'Grup ini sudah penuh (30 anggota).',
  'E_GROUP_NOT_FOUND' => 'Kode grup tidak dikenal.',
  'E_OWNER_CANNOT_LEAVE' => 'Pemilik tidak bisa keluar. Hapus grupnya.',
  'E_NOT_MEMBER' => 'Kamu bukan anggota grup ini.',
  'E_DATE_INVALID' =>
    'Tanggal di perangkatmu tidak cocok dengan server. Periksa jam dan zona waktu.',
  _ => switch (e.code) {
    ApiErrorCode.unauthenticated =>
      'Sesi berakhir. Masuk lagi untuk melanjutkan.',
    ApiErrorCode.networkUnavailable ||
    ApiErrorCode.timeout => 'Periksa koneksi internetmu lalu coba lagi.',
    _ => 'Belum berhasil. Coba lagi sebentar lagi.',
  },
};
