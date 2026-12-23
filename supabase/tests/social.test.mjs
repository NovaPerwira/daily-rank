// Tests for 20261102000000_social.sql on a disposable in-memory Postgres (PGlite) with stand-in auth.
// Not a live Supabase test. Covers the opt-ins, the privacy rules (no user ids, no amounts, no direct table access),
// leagues and their weekly settle, friend streaks, referrals, the community and the rollback.
import assert from 'node:assert/strict';
import { before, describe, it } from 'node:test';
import { A, B, newDatabase, one, rows, sqlText, uuid } from './harness.mjs';

const MIG = 'migrations/20261102000000_social.sql';
const DOWN = 'rollbacks/20261102000000_social.down.sql';

let db;
const C = uuid(901);
const D = uuid(902);
let seq = 0;

const call = (user, sql, params = []) => rows(db, user, sql, params);
const val = async (user, sql, params = []) => Object.values((await call(user, sql, params))[0] ?? {})[0];

// Error code of a failing call (the migration puts E_... in the error detail).
async function codeOf(user, sql, params = []) {
  try {
    await call(user, sql, params);
  } catch (e) {
    return e.detail ?? e.message;
  }
  return 'NO_ERROR';
}

const monday = async (offsetDays = 0) =>
  (await db.query('select (public.social_week_start() + $1::int)::text as d', [offsetDays])).rows[0].d;
const daysAgo = async (n) => (await db.query('select (public.social_today() - $1::int)::text as d', [n])).rows[0].d;
const addUser = (id) => db.query('insert into auth.users values ($1) on conflict do nothing', [id]);
const xp = (user, amount, at = 'now()') =>
  db.query(`insert into public.xp_transactions (user_id, reward_key, xp, created_at) values ($1, $2, $3, ${at})`, [
    user,
    `daily:2026-01-01:k${++seq}`, // a dated key = daily habit XP (what the league counts)
    amount,
  ]);
const closeDay = (user, day) =>
  db.query('insert into public.financial_check_ins (user_id, day) values ($1, $2::date) on conflict do nothing', [user, day]);

before(async () => {
  db = await newDatabase();
  await addUser(C);
  await addUser(D);
});

describe('access and privacy', () => {
  it('anonymous callers cannot call anything and signed-in users cannot read the tables', async () => {
    assert.match(await codeOf(null, 'select * from public.social_get()'), /permission denied|E_AUTH/);
    for (const t of ['social_settings', 'leagues', 'league_members', 'friendships', 'referrals', 'community_posts', 'budget_templates']) {
      assert.match(await codeOf(A, `select * from public.${t}`), /permission denied/, t);
    }
  });

  it('internal helpers and the weekly settle are not callable by clients', async () => {
    assert.match(await codeOf(A, 'select public.social_alias($1::uuid)', [B]), /permission denied/);
    assert.match(await codeOf(A, 'select public.league_settle(current_date)'), /permission denied/);
  });
});

describe('settings', () => {
  it('creates settings once, with everything off and a stable invite code', async () => {
    const s1 = await one(db, A, 'select * from public.social_get()');
    const s2 = await one(db, A, 'select * from public.social_get()');
    assert.equal(s1.league_opt_in, false);
    assert.equal(s1.friends_opt_in, false);
    assert.match(s1.invite_code, /^[0-9A-F]{8}$/);
    assert.equal(s1.invite_code, s2.invite_code);
  });

  it('validates the alias and keeps it when none is given', async () => {
    assert.equal(await codeOf(A, `select * from public.social_set(false, false, 'a')`), 'E_ALIAS_INVALID');
    assert.equal(await codeOf(A, `select * from public.social_set(false, false, '<script>')`), 'E_ALIAS_INVALID');
    const s = await one(db, A, `select * from public.social_set(false, false, 'Rahmat 7')`);
    assert.equal(s.alias, 'Rahmat 7');
    const kept = await one(db, A, 'select * from public.social_set(false, false)');
    assert.equal(kept.alias, 'Rahmat 7');
    const cleared = await one(db, A, `select * from public.social_set(false, false, '')`);
    assert.equal(cleared.alias, null);
  });
});

describe('leagues', () => {
  it('needs the opt-in, then places the user in a tier 1 league once per week', async () => {
    assert.equal(await codeOf(B, 'select public.league_join()'), 'E_LEAGUE_OFF');
    await call(B, 'select * from public.social_set(true, false)');
    const id1 = await val(B, 'select public.league_join()');
    const id2 = await val(B, 'select public.league_join()');
    assert.equal(id1, id2);
    assert.equal((await db.query('select tier from public.leagues where id = $1', [id1])).rows[0].tier, 1);
  });

  it('shows only aliases and this week XP, never user ids, and flags the caller', async () => {
    await call(A, 'select * from public.social_set(true, false)');
    await call(A, 'select public.league_join()');
    await xp(A, 40);
    await xp(A, 500, `now() - interval '20 days'`); // outside this week
    await xp(B, 10);
    const board = await call(A, 'select * from public.league_board()');
    assert.deepEqual(Object.keys(board[0]).sort(), ['display_name', 'is_me', 'pos', 'week_xp', 'zone']);
    const me = board.find((r) => r.is_me);
    assert.match(me.display_name, /^Anonim [0-9A-F]{4}$/);
    assert.equal(me.week_xp, 40);
    assert.equal(me.pos, 1);
    assert.equal(board.length, 2);
    for (const r of board) assert.doesNotMatch(JSON.stringify(r), /00000000-0000-0000/);
  });

  it('turning the league off leaves this week and the board is empty', async () => {
    await call(B, 'select * from public.social_set(false, false)');
    assert.deepEqual(await call(B, 'select * from public.league_board()'), []);
    assert.equal(await codeOf(B, 'select public.league_join()'), 'E_LEAGUE_OFF');
  });

  it('opens a second league when the first one has 30 people', async () => {
    const ids = [];
    for (let i = 0; i < 31; i++) {
      const u = uuid(1000 + i);
      await addUser(u);
      ids.push(u);
      await call(u, 'select * from public.social_set(true, false)');
    }
    const leagues = new Set();
    for (const u of ids) leagues.add(await val(u, 'select public.league_join()'));
    const sizes = (await db.query('select count(*)::int n from public.league_members group by league_id order by 1 desc')).rows;
    assert.ok(sizes.every((r) => r.n <= 30), JSON.stringify(sizes));
    assert.ok(leagues.size >= 2);
  });

  it('refuses to settle a week that is not over or does not start on a Monday', async () => {
    await assert.rejects(db.query('select public.league_settle($1::date)', [await monday()]), /not over yet/);
    await assert.rejects(db.query('select public.league_settle($1::date)', [await monday(-6)]), /Monday/);
  });

  it('settles a finished week: top five move up with real XP, bottom three move down, next week starts there', async () => {
    const lastWeek = await monday(-7);
    const { rows: [{ id: leagueId }] } = await db.query(
      'insert into public.leagues (week_start, tier) values ($1::date, 2) returning id',
      [lastWeek],
    );
    const players = [];
    for (let i = 0; i < 16; i++) {
      const u = uuid(2000 + i);
      await addUser(u);
      players.push(u);
      await db.query('insert into public.league_members (league_id, user_id, week_start) values ($1, $2, $3::date)', [leagueId, u, lastWeek]);
      // Player 0 earns the most, player 15 earns nothing.
      if (i < 15) await xp(u, (15 - i) * 10, `('${lastWeek}'::date + interval '2 days')::timestamp at time zone 'Asia/Jakarta'`);
    }
    assert.equal((await db.query('select public.league_settle($1::date) as n', [lastWeek])).rows[0].n, 16);
    const out = (await db.query('select user_id, final_rank, outcome from public.league_members where league_id = $1', [leagueId])).rows;
    assert.equal(out.filter((r) => r.outcome === 'up').length, 5);
    assert.equal(out.filter((r) => r.outcome === 'down').length, 3);
    assert.equal(out.find((r) => r.user_id === players[0]).outcome, 'up');
    assert.equal(out.find((r) => r.user_id === players[15]).outcome, 'down'); // zero XP, last
    assert.equal(out.find((r) => r.user_id === players[7]).outcome, 'stay');

    // Safe to run twice.
    assert.equal((await db.query('select public.league_settle($1::date) as n', [lastWeek])).rows[0].n, 16);

    // This week the winner starts one tier higher and the last one one tier lower.
    await call(players[0], 'select * from public.social_set(true, false)');
    await call(players[15], 'select * from public.social_set(true, false)');
    const up = await val(players[0], 'select public.league_join()');
    const down = await val(players[15], 'select public.league_join()');
    assert.equal((await db.query('select tier from public.leagues where id = $1', [up])).rows[0].tier, 3);
    assert.equal((await db.query('select tier from public.leagues where id = $1', [down])).rows[0].tier, 1);
  });

  it('a league that is too small moves nobody', async () => {
    const week = await monday(-14);
    const { rows: [{ id }] } = await db.query('insert into public.leagues (week_start, tier) values ($1::date, 1) returning id', [week]);
    for (let i = 0; i < 6; i++) {
      const u = uuid(3000 + i);
      await addUser(u);
      await db.query('insert into public.league_members (league_id, user_id, week_start) values ($1, $2, $3::date)', [id, u, week]);
    }
    await db.query('select public.league_settle($1::date)', [week]);
    const out = (await db.query('select outcome from public.league_members where league_id = $1', [id])).rows;
    assert.ok(out.every((r) => r.outcome === 'stay'));
  });
});

describe('friends', () => {
  let codeB;

  it('needs the opt-in on both sides and gives one answer for every bad code', async () => {
    const mine = await one(db, A, 'select * from public.social_set(true, false)');
    assert.equal(await codeOf(A, 'select public.friend_request($1)', [mine.invite_code]), 'E_FRIENDS_OFF');
    await call(A, 'select * from public.social_set(true, true)');
    codeB = (await one(db, B, 'select * from public.social_get()')).invite_code; // B has friends off
    assert.equal(await codeOf(A, 'select public.friend_request($1)', [codeB]), 'E_FRIEND_CODE');
    assert.equal(await codeOf(A, 'select public.friend_request($1)', [mine.invite_code]), 'E_FRIEND_CODE'); // self
    assert.equal(await codeOf(A, `select public.friend_request('ZZZZZZZZ')`), 'E_FRIEND_CODE');
  });

  it('a request is pending until the other person accepts, and only they can accept', async () => {
    await call(B, 'select * from public.social_set(false, true)');
    const id = await val(A, 'select public.friend_request($1)', [codeB]);
    assert.equal(await codeOf(A, 'select public.friend_respond($1::uuid, true)', [id]), 'E_FRIEND_NOT_FOUND');
    const forB = await one(db, B, 'select * from public.friends_overview()');
    assert.equal(forB.friend_status, 'pending');
    assert.equal(forB.incoming, true);
    assert.equal(forB.closed_today, null); // nothing is shared before it is accepted
    await call(B, 'select public.friend_respond($1::uuid, true)', [id]);
    assert.equal((await one(db, A, 'select * from public.friends_overview()')).friend_status, 'active');
  });

  it('shares only whether they closed today, this week and the streak together', async () => {
    await closeDay(A, await daysAgo(0));
    await closeDay(A, await daysAgo(1));
    await closeDay(A, await daysAgo(2));
    await closeDay(B, await daysAgo(0));
    await closeDay(B, await daysAgo(1));
    // B skipped two days ago: the streak together is 2, not 3.
    const o = await one(db, A, 'select * from public.friends_overview()');
    assert.equal(o.closed_today, true);
    assert.equal(o.streak_together, 2);
    assert.ok(o.week_closed >= 1);
    assert.deepEqual(Object.keys(o).sort(), ['closed_today', 'display_name', 'friend_status', 'friendship_id', 'incoming', 'streak_together', 'week_closed']);
  });

  it('the streak together counts when today is not closed yet, and stops after a gap', async () => {
    await db.query('delete from public.financial_check_ins where user_id in ($1,$2)', [A, B]);
    for (const n of [1, 2, 4]) {
      await closeDay(A, await daysAgo(n));
      await closeDay(B, await daysAgo(n));
    }
    assert.equal((await one(db, A, 'select * from public.friends_overview()')).streak_together, 2);
    await db.query('delete from public.financial_check_ins where user_id in ($1,$2)', [A, B]);
    await closeDay(A, await daysAgo(3));
    await closeDay(B, await daysAgo(3));
    assert.equal((await one(db, A, 'select * from public.friends_overview()')).streak_together, 0);
  });

  it('hides everything again when the friend turns friends off', async () => {
    await call(B, 'select * from public.social_set(false, false)');
    const o = await one(db, A, 'select * from public.friends_overview()');
    assert.equal(o.friend_status, 'active');
    assert.equal(o.closed_today, null);
    assert.equal(o.streak_together, null);
    await call(B, 'select * from public.social_set(false, true)');
  });

  it('a stranger cannot remove someone else friendship; a member can', async () => {
    const { friendship_id: id } = await one(db, A, 'select * from public.friends_overview()');
    await call(C, 'select public.friend_remove($1::uuid)', [id]);
    assert.equal((await call(A, 'select * from public.friends_overview()')).length, 1);
    await call(B, 'select public.friend_remove($1::uuid)', [id]);
    assert.equal((await call(A, 'select * from public.friends_overview()')).length, 0);
  });

  it('requests that cross make them friends at once; declining deletes the request', async () => {
    await call(C, 'select * from public.social_set(false, true)');
    await call(D, 'select * from public.social_set(false, true)');
    const cc = (await one(db, C, 'select * from public.social_get()')).invite_code;
    const dc = (await one(db, D, 'select * from public.social_get()')).invite_code;
    const first = await val(C, 'select public.friend_request($1)', [dc]);
    const second = await val(D, 'select public.friend_request($1)', [cc]);
    assert.equal(first, second);
    assert.equal((await one(db, C, 'select * from public.friends_overview()')).friend_status, 'active');
    await call(C, 'select public.friend_remove($1::uuid)', [first]);
    const again = await val(C, 'select public.friend_request($1)', [dc]);
    await call(D, 'select public.friend_respond($1::uuid, false)', [again]);
    assert.equal((await call(C, 'select * from public.friends_overview()')).length, 0);
  });
});

describe('referrals', () => {
  it('records an invitation once, never for yourself, never for people who are not new', async () => {
    const codeA = (await one(db, A, 'select * from public.social_get()')).invite_code;
    const E = uuid(910);
    const F = uuid(911);
    await addUser(E);
    await addUser(F);
    assert.equal(await codeOf(A, 'select public.referral_redeem($1)', [codeA]), 'E_REFERRAL_CODE');
    assert.equal(await codeOf(E, `select public.referral_redeem('NOPE1234')`), 'E_REFERRAL_CODE');
    assert.equal(await val(E, 'select public.referral_redeem($1)', [codeA.toLowerCase()]), true);
    assert.equal(await codeOf(E, 'select public.referral_redeem($1)', [codeA]), 'E_REFERRAL_USED');
    for (const d of [1, 2, 3]) await closeDay(F, await daysAgo(d));
    assert.equal(await codeOf(F, 'select public.referral_redeem($1)', [codeA]), 'E_REFERRAL_NOT_NEW');

    let s = await one(db, A, 'select * from public.referral_summary()');
    assert.deepEqual([s.redeemed, s.activated], [1, 0]);
    await closeDay(E, await daysAgo(0));
    s = await one(db, A, 'select * from public.referral_summary()');
    assert.deepEqual([s.redeemed, s.activated], [1, 1]);
  });
});

describe('community', () => {
  let group;
  let code;
  let question;
  const join = (user) => call(user, 'select public.community_join_code($1)', [code]);

  it('creates a closed group: the owner is a member, others see nothing until they have the code', async () => {
    assert.equal(await codeOf(A, `select public.community_create_group('ab')`), 'E_GROUP_INVALID');
    group = await val(A, `select public.community_create_group('  Mahasiswa hemat  ', 'Tips uang saku')`);
    const mine = (await call(A, 'select * from public.community_groups_list()'))[0];
    assert.equal(mine.group_id, group);
    assert.equal(mine.name, 'Mahasiswa hemat');
    assert.equal(mine.member_count, 1);
    assert.equal(mine.is_owner, true);
    assert.match(mine.join_code, /^[0-9A-F]{8}$/);
    code = mine.join_code;
    assert.deepEqual(await call(B, 'select * from public.community_groups_list()'), []); // not listed for outsiders
    assert.equal(await codeOf(B, 'select public.community_join_code($1)', ['ZZZZZZZZ']), 'E_GROUP_NOT_FOUND');
    assert.equal(await codeOf(A, 'select public.community_leave($1::uuid)', [group]), 'E_OWNER_CANNOT_LEAVE');
  });

  it('only members can post or read, and posts have no links', async () => {
    assert.equal(await codeOf(B, `select public.community_post($1::uuid, 'question', 'Berapa dana darurat?')`, [group]), 'E_NOT_MEMBER');
    assert.equal(await codeOf(B, 'select * from public.community_feed($1::uuid)', [group]), 'E_NOT_MEMBER');
    assert.equal(await codeOf(B, 'select * from public.community_members_today($1::uuid)', [group]), 'E_NOT_MEMBER');
    assert.equal(await val(B, 'select public.community_join_code($1)', [code.toLowerCase()]), group);
    await join(B); // joining twice is harmless
    question = await val(B, `select public.community_post($1::uuid, 'question', 'Berapa dana darurat yang pas?')`, [group]);
    assert.equal(await codeOf(B, `select public.community_post($1::uuid, 'story', 'lihat https://spam.example')`, [group]), 'E_NO_LINKS');
    assert.equal(await codeOf(B, `select public.community_post($1::uuid, 'story', 'cek www.spam.example')`, [group]), 'E_NO_LINKS');
    assert.equal(await codeOf(B, `select public.community_post($1::uuid, 'story', '   ')`, [group]), 'E_POST_INVALID');
    assert.equal(await codeOf(B, `select public.community_post($1::uuid, 'ad', 'halo')`, [group]), 'E_POST_INVALID');
  });

  it('shows who closed today and how many days this week, and nothing else about members', async () => {
    await closeDay(A, await daysAgo(0));
    const list = await call(B, 'select * from public.community_members_today($1::uuid)', [group]);
    assert.deepEqual(Object.keys(list[0]).sort(), ['closed_today', 'display_name', 'is_me', 'week_closed']);
    assert.equal(list.length, 2);
    assert.equal(list[0].closed_today, true); // closers first
    assert.equal(list.find((r) => r.is_me).closed_today, false);
    const g = (await call(B, 'select * from public.community_groups_list()'))[0];
    assert.equal(g.member_count, 2);
    assert.equal(g.closed_today, 1);
    await db.query('delete from public.financial_check_ins where user_id = $1', [A]);
  });

  it('answers need a question in the same group, and the feed shows aliases only', async () => {
    assert.equal(await codeOf(A, `select public.community_post($1::uuid, 'answer', 'Tiga bulan', null)`, [group]), 'E_POST_INVALID');
    assert.equal(await codeOf(A, `select public.community_post($1::uuid, 'story', 'x', $2::uuid)`, [group, question]), 'E_POST_INVALID');
    await call(A, `select public.community_post($1::uuid, 'answer', 'Mulai dari satu bulan.', $2::uuid)`, [group, question]);
    const feed = await call(A, 'select * from public.community_feed($1::uuid)', [group]);
    assert.equal(feed.length, 2);
    assert.deepEqual(Object.keys(feed[0]).sort(), ['body', 'display_name', 'is_mine', 'kind', 'parent_id', 'post_id', 'posted_at']);
    const answer = feed.find((r) => r.kind === 'answer');
    assert.equal(answer.is_mine, true);
    assert.equal(answer.parent_id, question);
  });

  it('three different reports hide a post; you cannot report your own, and one person counts once', async () => {
    assert.equal(await codeOf(B, 'select public.community_report($1::uuid)', [question]), 'E_POST_INVALID');
    await call(A, 'select public.community_report($1::uuid, $2)', [question, 'spam']);
    await call(A, 'select public.community_report($1::uuid, $2)', [question, 'spam lagi']);
    await join(C);
    await join(D);
    const visible = async (u) => (await call(u, 'select * from public.community_feed($1::uuid)', [group])).filter((r) => r.post_id === question).length;
    assert.equal(await visible(C), 1);
    await call(C, 'select public.community_report($1::uuid)', [question]);
    assert.equal(await visible(D), 1);
    await call(D, 'select public.community_report($1::uuid)', [question]);
    assert.equal(await visible(D), 0);
  });

  it('stops at 20 posts a day', async () => {
    const heavy = uuid(920);
    await addUser(heavy);
    await join(heavy);
    for (let i = 0; i < 20; i++) {
      await db.query(`insert into public.community_posts (group_id, author_id, kind, body) values ($1, $2, 'story', $3)`, [group, heavy, `catatan ${i}`]);
    }
    assert.equal(await codeOf(heavy, `select public.community_post($1::uuid, 'story', 'satu lagi')`, [group]), 'E_RATE_LIMIT');
  });

  it('a group holds at most 30 people', async () => {
    let n = (await db.query('select count(*)::int n from public.community_members where group_id = $1', [group])).rows[0].n;
    for (let i = 0; n < 30; i++, n++) {
      const u = uuid(4000 + i);
      await addUser(u);
      await join(u);
    }
    const late = uuid(4999);
    await addUser(late);
    assert.equal(await codeOf(late, 'select public.community_join_code($1)', [code]), 'E_GROUP_FULL');
  });

  it('members can leave, only the owner can delete the group, and deleting removes its posts', async () => {
    await call(C, 'select public.community_leave($1::uuid)', [group]);
    assert.equal(await codeOf(C, 'select * from public.community_feed($1::uuid)', [group]), 'E_NOT_MEMBER');
    await call(B, 'select public.community_delete_group($1::uuid)', [group]); // not the owner: nothing happens
    assert.equal((await db.query('select count(*)::int n from public.community_groups where id = $1', [group])).rows[0].n, 1);
    await call(A, 'select public.community_delete_group($1::uuid)', [group]);
    assert.equal((await db.query('select count(*)::int n from public.community_posts where group_id = $1', [group])).rows[0].n, 0);
  });
});

describe('budget templates', () => {
  const ok = JSON.stringify({ categories: [{ name: 'Makan', percent: 30 }, { name: 'Tabungan', percent: 20 }] });
  let id;

  it('publishes percentages only', async () => {
    id = await val(A, `select public.template_publish('Anggaran mahasiswa', 'Dasar 50/30/20', $1::jsonb)`, [ok]);
    const bad = [
      { categories: [{ name: 'Makan', percent: 30, amount: 500000 }] },
      { categories: [{ name: 'Makan', percent: 80 }, { name: 'Lain', percent: 40 }] },
      { categories: [{ name: 'Makan', percent: -1 }] },
      { categories: [{ name: 'Makan', percent: '30' }] },
      { categories: [{ name: '', percent: 10 }] },
      { categories: [] },
      { categories: Array.from({ length: 21 }, (_, i) => ({ name: `k${i}`, percent: 1 })) },
      { categories: [{ name: 'Makan', percent: 30 }], balance: 12000000 },
      [{ name: 'Makan', percent: 30 }],
    ];
    for (const p of bad) {
      assert.equal(await codeOf(A, `select public.template_publish('Judul bagus', '', $1::jsonb)`, [JSON.stringify(p)]), 'E_TEMPLATE_INVALID', JSON.stringify(p));
    }
    assert.equal(await codeOf(A, `select public.template_publish('Judul bagus', 'lihat https://x.example', $1::jsonb)`, [ok]), 'E_NO_LINKS');
    assert.equal(await codeOf(A, `select public.template_publish('x', '', $1::jsonb)`, [ok]), 'E_TEMPLATE_INVALID');
  });

  it('lists it, counts a use once per person, and only the author can delete it', async () => {
    const list = await call(B, 'select * from public.template_list()');
    assert.equal(list.length, 1);
    assert.equal(list[0].is_mine, false);
    assert.equal(list[0].uses_count, 0);
    const p1 = await val(B, 'select public.template_use($1::uuid)', [id]);
    await call(B, 'select public.template_use($1::uuid)', [id]);
    assert.deepEqual(p1, JSON.parse(ok));
    await call(C, 'select public.template_use($1::uuid)', [id]);
    assert.equal((await call(B, 'select * from public.template_list()'))[0].uses_count, 2);
    await call(B, 'select public.template_delete($1::uuid)', [id]); // not the author
    assert.equal((await call(B, 'select * from public.template_list()')).length, 1);
    await call(A, 'select public.template_delete($1::uuid)', [id]);
    assert.equal((await call(B, 'select * from public.template_list()')).length, 0);
    assert.equal(await codeOf(B, 'select public.template_use($1::uuid)', [id]), 'E_TEMPLATE_NOT_FOUND');
  });

  it('a hidden template is neither listed nor usable', async () => {
    const hid = await val(A, `select public.template_publish('Disembunyikan', '', $1::jsonb)`, [ok]);
    await db.query('update public.budget_templates set hidden = true where id = $1', [hid]);
    assert.equal((await call(B, 'select * from public.template_list()')).length, 0);
    assert.equal(await codeOf(B, 'select public.template_use($1::uuid)', [hid]), 'E_TEMPLATE_NOT_FOUND');
  });
});

describe('rollback', () => {
  it('removes the social objects, keeps XP and check-ins, and can be applied again', async () => {
    const count = async (t) => (await db.query(`select count(*)::int n from public.${t}`)).rows[0].n;
    const before = { xp: await count('xp_transactions'), days: await count('financial_check_ins') };
    await db.exec(sqlText('rollbacks/20261104000000_social_fixes.down.sql')); // newest migration first
    await db.exec(sqlText('rollbacks/20261103000000_social_ops.down.sql')); // newer migration first
    await db.exec(sqlText(DOWN));
    const left = (await db.query(`
      select count(*)::int n from pg_proc p join pg_namespace s on s.oid = p.pronamespace
       where s.nspname = 'public' and (p.proname like 'social\\_%' or p.proname like 'league\\_%' or p.proname like 'friend%'
         or p.proname like 'community\\_%' or p.proname like 'template\\_%' or p.proname like 'referral\\_%')`)).rows[0].n;
    assert.equal(left, 0);
    assert.equal((await db.query(`select to_regclass('public.friendships') as t`)).rows[0].t, null);
    assert.equal(await count('xp_transactions'), before.xp);
    assert.equal(await count('financial_check_ins'), before.days);
    await db.exec(sqlText(MIG));
    assert.equal((await one(db, A, 'select * from public.social_get()')).league_opt_in, false);
  });
});
