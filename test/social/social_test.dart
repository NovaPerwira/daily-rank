import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/api/api_error.dart';
import 'package:life_rank/core/api/social_api.dart';
import 'package:life_rank/core/api/supabase_social_api.dart';
import 'package:life_rank/core/nav/nav.dart';
import 'package:life_rank/core/theme/theme.dart';
import 'package:life_rank/feature/social/social_screens.dart';

import '../accounts/accounts_test_support.dart';

Widget app(Widget home) => MaterialApp(
  theme: buildAppTheme(false),
  scaffoldMessengerKey: scaffoldMessengerKey,
  home: home,
);

/// A scriptable [SocialApi]: keeps state in memory and records what the screens asked for.
class FakeSocial implements SocialApi {
  SocialSettings s = const SocialSettings(
    alias: null,
    leagueOn: false,
    friendsOn: false,
    inviteCode: 'AB12CD34',
  );
  List<LeagueRow> board = const [];
  List<FriendRow> friendRows = const [];
  List<GroupSummary> groupRows = const [];
  List<GroupMemberToday> members = const [];
  ReferralSummary referral = const ReferralSummary(0, 0);
  final calls = <String>[];
  ApiError? failWith;

  void _go(String name) {
    calls.add(name);
    final f = failWith;
    if (f != null) {
      failWith = null;
      throw f;
    }
  }

  @override
  Future<SocialSettings> settings() async {
    _go('settings');
    return s;
  }

  @override
  Future<SocialSettings> updateSettings({
    required bool league,
    required bool friends,
    String? alias,
  }) async {
    _go('updateSettings league=$league friends=$friends');
    s = SocialSettings(
      alias: alias ?? s.alias,
      leagueOn: league,
      friendsOn: friends,
      inviteCode: s.inviteCode,
    );
    return s;
  }

  @override
  Future<void> joinLeague() async => _go('joinLeague');

  @override
  Future<List<LeagueRow>> leagueBoard() async {
    _go('leagueBoard');
    return board;
  }

  @override
  Future<void> leaveLeague() async {
    _go('leaveLeague');
    s = SocialSettings(
      alias: s.alias,
      leagueOn: false,
      friendsOn: s.friendsOn,
      inviteCode: s.inviteCode,
    );
  }

  @override
  Future<List<FriendRow>> friends() async {
    _go('friends');
    return friendRows;
  }

  @override
  Future<void> requestFriend(String code) async => _go('requestFriend $code');

  @override
  Future<void> answerFriend(String id, {required bool accept}) async {
    _go('answerFriend $id $accept');
    friendRows = [
      for (final f in friendRows)
        if (f.id != id)
          f
        else if (accept)
          FriendRow(
            id: f.id,
            active: true,
            incoming: false,
            name: f.name,
            closedToday: false,
            weekClosed: 1,
            streakTogether: 0,
          ),
    ];
  }

  @override
  Future<void> removeFriend(String id) async {
    _go('removeFriend $id');
    friendRows = friendRows.where((f) => f.id != id).toList();
  }

  @override
  Future<ReferralSummary> referralSummary() async {
    _go('referralSummary');
    return referral;
  }

  @override
  Future<void> redeemReferral(String code) async => _go('redeemReferral $code');

  @override
  Future<List<GroupSummary>> groups() async {
    _go('groups');
    return groupRows;
  }

  @override
  Future<void> createGroup(String name, String description) async {
    _go('createGroup $name|$description');
    groupRows = [
      ...groupRows,
      GroupSummary(
        id: 'g${groupRows.length + 1}',
        name: name,
        description: description,
        joinCode: 'NEWCODE1',
        memberCount: 1,
        closedToday: 0,
        isOwner: true,
      ),
    ];
  }

  @override
  Future<void> joinGroup(String code) async => _go('joinGroup $code');

  @override
  Future<void> leaveGroup(String id) async {
    _go('leaveGroup $id');
    groupRows = groupRows.where((g) => g.id != id).toList();
  }

  @override
  Future<void> deleteGroup(String id) async {
    _go('deleteGroup $id');
    groupRows = groupRows.where((g) => g.id != id).toList();
  }

  @override
  Future<List<GroupMemberToday>> groupMembers(String id) async {
    _go('groupMembers $id');
    return members;
  }
}

ApiError serverError(String code) =>
    ApiError.fromPostgrest(code: '23514', message: 'x', details: code);

void main() {
  group('SupabaseSocialApi parsing', () {
    late FakeGateway gw;
    late SupabaseSocialApi api;
    setUp(() {
      gw = FakeGateway();
      api = SupabaseSocialApi(gw, today: () => DateTime(2026, 11, 2));
    });

    test('settings accepts a single object and a one-row list', () async {
      final row = {
        'alias': 'Rahmat 7',
        'league_opt_in': true,
        'friends_opt_in': false,
        'invite_code': 'AB12CD34',
      };
      gw.rpcHandler = (f, p) => row;
      var s = await api.settings();
      expect(
        [s.alias, s.leagueOn, s.friendsOn, s.inviteCode],
        ['Rahmat 7', true, false, 'AB12CD34'],
      );
      gw.rpcHandler = (f, p) => [row];
      s = await api.settings();
      expect(s.inviteCode, 'AB12CD34');
    });

    test('updateSettings sends the alias only when given', () async {
      gw.rpcHandler = (f, p) => {
        'alias': null,
        'league_opt_in': true,
        'friends_opt_in': true,
        'invite_code': 'X',
      };
      await api.updateSettings(league: true, friends: true);
      expect(gw.rpcParams.last.containsKey('p_alias'), isFalse);
      await api.updateSettings(league: true, friends: true, alias: '');
      expect(gw.rpcParams.last['p_alias'], '');
    });

    test(
      'league board rows are parsed; a zone outside the contract is an error, not a guess',
      () async {
        gw.rpcHandler = (f, p) => [
          {
            'pos': 1,
            'display_name': 'Anonim 9B',
            'week_xp': 720,
            'is_me': false,
            'zone': 'up',
          },
          {
            'pos': 7,
            'display_name': 'Rahmat',
            'week_xp': 540.0,
            'is_me': true,
            'zone': 'stay',
          },
        ];
        final b = await api.leagueBoard();
        expect(b.map((r) => r.position), [1, 7]);
        expect(b[1].weekXp, 540);
        expect(b[1].isMe, isTrue);
        expect(b[0].zone, LeagueZone.up);
        gw.rpcHandler = (f, p) => [
          {
            'pos': 1,
            'display_name': 'x',
            'week_xp': 1,
            'is_me': false,
            'zone': 'sideways',
          },
        ];
        await expectLater(
          api.leagueBoard(),
          throwsA(
            isA<ApiError>().having((e) => e.code, 'code', ApiErrorCode.unknown),
          ),
        );
      },
    );

    test(
      'friends keep null fields null: nothing is shared before it is accepted',
      () async {
        gw.rpcHandler = (f, p) => [
          {
            'friendship_id': 'f1',
            'friend_status': 'pending',
            'incoming': true,
            'display_name': 'Dimas',
            'closed_today': null,
            'week_closed': null,
            'streak_together': null,
          },
          {
            'friendship_id': 'f2',
            'friend_status': 'active',
            'incoming': false,
            'display_name': 'Nadia',
            'closed_today': true,
            'week_closed': 4,
            'streak_together': 12,
          },
        ];
        final f = await api.friends();
        expect(f[0].active, isFalse);
        expect(f[0].sharesStatus, isFalse);
        expect(f[0].streakTogether, isNull);
        expect(f[1].closedToday, isTrue);
        expect(f[1].streakTogether, 12);
      },
    );

    test(
      'groups, members and referrals are parsed; empty results are empty',
      () async {
        gw.rpcHandler = (f, p) => switch (f) {
          'community_groups_list' => [
            {
              'group_id': 'g1',
              'name': 'Tim',
              'description': '',
              'join_code': 'AAAA1111',
              'member_count': 8,
              'closed_today': 6,
              'is_owner': true,
            },
          ],
          'community_members_today' => [
            {
              'display_name': 'Nadia',
              'closed_today': true,
              'week_closed': 3,
              'is_me': false,
            },
          ],
          'referral_summary' => [
            {'redeemed': 3, 'activated': 2},
          ],
          _ => null,
        };
        final g = (await api.groups()).single;
        expect(
          [g.name, g.memberCount, g.closedToday, g.isOwner, g.joinCode],
          ['Tim', 8, 6, true, 'AAAA1111'],
        );
        expect((await api.groupMembers('g1')).single.closedToday, isTrue);
        final r = await api.referralSummary();
        expect([r.redeemed, r.activated], [3, 2]);
        gw.rpcHandler = (f, p) => null;
        expect(await api.groups(), isEmpty);
        expect((await api.referralSummary()).redeemed, 0);
      },
    );

    test("friend and group calls carry the device's own day", () async {
      gw.rpcHandler = (f, p) => null;
      await api.friends();
      expect(gw.rpcParams.last, {'p_today': '2026-11-02'});
      await api.groups();
      expect(gw.rpcParams.last, {'p_today': '2026-11-02'});
      await api.groupMembers('g1');
      expect(gw.rpcParams.last, {'p_group': 'g1', 'p_today': '2026-11-02'});
    });

    test('codes are trimmed and the right parameters are sent', () async {
      gw.rpcHandler = (f, p) => null;
      await api.requestFriend('  AB12CD34 ');
      expect(gw.rpcParams.last, {'p_code': 'AB12CD34'});
      await api.answerFriend('f1', accept: false);
      expect(gw.rpcParams.last, {'p_id': 'f1', 'p_accept': false});
      await api.joinGroup(' ZZ ');
      expect(gw.rpcParams.last, {'p_code': 'ZZ'});
      await api.createGroup('Tim', 'Desk');
      expect(gw.rpcParams.last, {'p_name': 'Tim', 'p_description': 'Desk'});
    });
  });

  group('errors', () {
    test(
      'a server E_ code outside the core ledger is kept, with a readable text',
      () {
        final e = serverError('E_FRIEND_CODE');
        expect(e.code, ApiErrorCode.ruleViolation);
        expect(e.serverCode, 'E_FRIEND_CODE');
        expect(socialErrorText(e), contains('Kode tidak dikenal'));
      },
    );

    test(
      'a core code keeps no serverCode, and unknown codes fall back to a safe text',
      () {
        final core = ApiError.fromPostgrest(
          code: '23514',
          details: 'E_AMOUNT_INVALID',
        );
        expect(core.serverCode, isNull);
        expect(socialErrorText(core), isNot(contains('E_')));
        expect(
          socialErrorText(const ApiError(ApiErrorCode.networkUnavailable)),
          contains('koneksi'),
        );
        expect(
          socialErrorText(serverError('E_SOMETHING_NEW')),
          'Belum berhasil. Coba lagi sebentar lagi.',
        );
      },
    );

    test('every social error code the database can raise has a text', () {
      const codes = [
        'E_ALIAS_INVALID',
        'E_LEAGUE_OFF',
        'E_FRIENDS_OFF',
        'E_FRIEND_CODE',
        'E_FRIEND_LIMIT',
        'E_FRIEND_NOT_FOUND',
        'E_REFERRAL_CODE',
        'E_REFERRAL_USED',
        'E_REFERRAL_NOT_NEW',
        'E_REFERRAL_LIMIT',
        'E_GROUP_INVALID',
        'E_GROUP_LIMIT',
        'E_GROUP_FULL',
        'E_GROUP_NOT_FOUND',
        'E_OWNER_CANNOT_LEAVE',
        'E_NOT_MEMBER',
        'E_DATE_INVALID',
      ];
      for (final c in codes) {
        expect(
          socialErrorText(serverError(c)),
          isNot('Belum berhasil. Coba lagi sebentar lagi.'),
          reason: c,
        );
      }
    });
  });

  group('LeagueScreen', () {
    testWidgets(
      'off: explains what others see, and turning it on joins and shows the board',
      (tester) async {
        final api = FakeSocial()
          ..board = const [
            LeagueRow(
              position: 1,
              name: 'Nadia',
              weekXp: 880,
              isMe: false,
              zone: LeagueZone.up,
            ),
            LeagueRow(
              position: 2,
              name: 'Rahmat',
              weekXp: 540,
              isMe: true,
              zone: LeagueZone.stay,
            ),
          ];
        await tester.pumpWidget(app(LeagueScreen(api: api)));
        await tester.pumpAndSettle();
        expect(find.text('Liga kecil, tiap minggu'), findsOneWidget);
        expect(find.textContaining('nama tampilan'), findsOneWidget);
        expect(api.calls, ['settings']); // nothing is joined before the opt-in
        await tester.tap(find.text('Nyalakan liga'));
        await tester.pumpAndSettle();
        expect(
          api.calls,
          containsAllInOrder([
            'updateSettings league=true friends=false',
            'joinLeague',
            'leagueBoard',
          ]),
        );
        expect(find.byKey(const ValueKey('league-position')), findsOneWidget);
        expect(find.text('Peringkat 2'), findsOneWidget);
        expect(find.text('Rahmat (kamu)'), findsOneWidget);
        expect(find.text('880 XP'), findsOneWidget);
        expect(find.text('Zona naik'), findsOneWidget);
      },
    );

    testWidgets('leaving the league returns to the opt-in', (tester) async {
      final api = FakeSocial()
        ..s = const SocialSettings(
          alias: null,
          leagueOn: true,
          friendsOn: false,
          inviteCode: 'X',
        )
        ..board = const [
          LeagueRow(
            position: 1,
            name: 'Rahmat',
            weekXp: 0,
            isMe: true,
            zone: LeagueZone.stay,
          ),
        ];
      await tester.pumpWidget(app(LeagueScreen(api: api)));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Keluar dari liga'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Keluar dari liga'));
      await tester.pumpAndSettle();
      expect(api.calls, contains('leaveLeague'));
      expect(find.text('Nyalakan liga'), findsOneWidget);
    });

    testWidgets('a failing load shows a safe message and a retry that works', (
      tester,
    ) async {
      final api = FakeSocial()..failWith = serverError('E_AUTH');
      await tester.pumpWidget(app(LeagueScreen(api: api)));
      await tester.pumpAndSettle();
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.textContaining('E_'), findsNothing);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Nyalakan liga'), findsOneWidget);
    });
  });

  group('FriendsScreen', () {
    testWidgets(
      'off: asks first; on: shows the code, accepts a request, shows only what is shared',
      (tester) async {
        final api = FakeSocial()
          ..friendRows = const [
            FriendRow(id: 'f1', active: false, incoming: true, name: 'Dimas'),
            FriendRow(
              id: 'f2',
              active: true,
              incoming: false,
              name: 'Nadia',
              closedToday: true,
              weekClosed: 4,
              streakTogether: 12,
            ),
            FriendRow(id: 'f3', active: true, incoming: false, name: 'Budi'),
          ];
        await tester.pumpWidget(
          app(FriendsScreen(api: api, share: (_) async {})),
        );
        await tester.pumpAndSettle();
        expect(find.text('Saling menjaga streak'), findsOneWidget);
        expect(api.calls, ['settings']);
        await tester.tap(find.text('Nyalakan Teman streak'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('invite-code')), findsOneWidget);
        expect(find.text('AB12CD34'), findsOneWidget);
        expect(find.text('Ingin berteman'), findsOneWidget);
        expect(find.text('Sudah tutup'), findsOneWidget);
        expect(
          find.text(
            '12 hari berturut-turut bersama (tanpa pembeku) · 4 hari tertutup minggu ini',
          ),
          findsOneWidget,
        );
        expect(find.text('Tidak dibagikan'), findsOneWidget);
        await tester.tap(find.text('Terima'));
        await tester.pumpAndSettle();
        expect(api.calls, contains('answerFriend f1 true'));
        expect(find.text('Ingin berteman'), findsNothing);
      },
    );

    testWidgets(
      'adding a friend by code sends it, and a refused code shows a readable message',
      (tester) async {
        final api = FakeSocial()
          ..s = const SocialSettings(
            alias: null,
            leagueOn: false,
            friendsOn: true,
            inviteCode: 'AB12CD34',
          );
        await tester.pumpWidget(
          app(FriendsScreen(api: api, share: (_) async {})),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tambah teman dengan kode'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('ask-0')), 'ZZZZZZZZ');
        await tester.tap(find.text('Kirim permintaan'));
        await tester.pumpAndSettle();
        expect(api.calls, contains('requestFriend ZZZZZZZZ'));

        api.failWith = serverError('E_FRIEND_CODE');
        await tester.tap(find.text('Tambah teman dengan kode'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('ask-0')), 'NOPE');
        await tester.tap(find.text('Kirim permintaan'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Kode tidak dikenal'), findsOneWidget);
      },
    );

    testWidgets('sharing hands the code to the share sheet', (tester) async {
      String? shared;
      final api = FakeSocial()
        ..s = const SocialSettings(
          alias: null,
          leagueOn: false,
          friendsOn: true,
          inviteCode: 'AB12CD34',
        );
      await tester.pumpWidget(
        app(FriendsScreen(api: api, share: (t) async => shared = t)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bagikan undangan'));
      await tester.pumpAndSettle();
      expect(shared, contains('AB12CD34'));
    });
  });

  group('GroupsScreen', () {
    testWidgets(
      'lists my groups with the count of people who closed, and creates one',
      (tester) async {
        final api = FakeSocial()
          ..groupRows = const [
            GroupSummary(
              id: 'g1',
              name: 'Tim Finance',
              description: '',
              joinCode: 'AAAA1111',
              memberCount: 8,
              closedToday: 6,
              isOwner: false,
            ),
          ];
        await tester.pumpWidget(app(GroupsScreen(api: api)));
        await tester.pumpAndSettle();
        expect(find.text('8 anggota · 6 sudah tutup hari ini'), findsOneWidget);
        expect(
          find.textContaining('tidak ada ajakan investasi'),
          findsOneWidget,
        );
        await tester.tap(find.text('Buat grup'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('ask-0')),
          'Kos Merpati',
        );
        await tester.tap(find.text('Buat'));
        await tester.pumpAndSettle();
        expect(api.calls, contains('createGroup Kos Merpati|'));
        expect(find.text('Kos Merpati'), findsOneWidget);
      },
    );

    testWidgets(
      'a wrong join code is explained; the group sheet shows who closed and the code',
      (tester) async {
        final api = FakeSocial()
          ..groupRows = const [
            GroupSummary(
              id: 'g1',
              name: 'Tim Finance',
              description: 'Kantor',
              joinCode: 'AAAA1111',
              memberCount: 2,
              closedToday: 1,
              isOwner: false,
            ),
          ]
          ..members = const [
            GroupMemberToday(
              name: 'Nadia',
              closedToday: true,
              weekClosed: 3,
              isMe: false,
            ),
            GroupMemberToday(
              name: 'Rahmat',
              closedToday: false,
              weekClosed: 2,
              isMe: true,
            ),
          ];
        await tester.pumpWidget(
          app(GroupsScreen(api: api, share: (_) async {})),
        );
        await tester.pumpAndSettle();
        api.failWith = serverError('E_GROUP_NOT_FOUND');
        await tester.tap(find.text('Gabung dengan kode'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('ask-0')), 'BAD');
        await tester.tap(find.text('Gabung'));
        await tester.pumpAndSettle();
        expect(find.text('Kode grup tidak dikenal.'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('group-g1')));
        await tester.pumpAndSettle();
        expect(find.text('Hari ini · 1 dari 2 sudah tutup'), findsOneWidget);
        expect(find.text('Rahmat (kamu)'), findsOneWidget);
        expect(find.text('Kode grup: AAAA1111'), findsOneWidget);
        await tester.tap(find.text('Keluar dari grup'));
        await tester.pumpAndSettle();
        expect(api.calls, contains('leaveGroup g1'));
        expect(find.byKey(const ValueKey('group-g1')), findsNothing);
      },
    );
  });
}
