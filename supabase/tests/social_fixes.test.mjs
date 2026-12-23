// Tests for 20261104000000_social_fixes.sql on a disposable in-memory Postgres (PGlite) with stand-in auth.
// Covers: the league counts habit XP only, and the friend / group views use the person's own "today".
import assert from 'node:assert/strict';
import { before, describe, it } from 'node:test';
import { A, B, newDatabase, one, rows, sqlText, uuid } from './harness.mjs';

const MIG = 'migrations/20261104000000_social_fixes.sql';
const DOWN = 'rollbacks/20261104000000_social_fixes.down.sql';

let db;
const C = uuid(701);
const call = (user, sql, params = []) => rows(db, user, sql, params);
const val = async (user, sql, params = []) => Object.values((await call(user, sql, params))[0] ?? {})[0];
async function codeOf(user, sql, params = []) {
  try {
    await call(user, sql, params);
  } catch (e) {
    return e.detail ?? e.message;
  }
  return 'NO_ERROR';
}
let seq = 0;
const xp = (user, key, amount) =>
  db.query('insert into public.xp_transactions (user_id, reward_key, xp) values ($1, $2, $3)', [user, `${key}#${++seq}`, amount]);
const utcDay = async (offset = 0) => (await db.query(`select ((now() at time zone 'utc')::date + $1::int)::text d`, [offset])).rows[0].d;
const closeDay = (user, day) =>
  db.query('insert into public.financial_check_ins (user_id, day) values ($1, $2::date) on conflict do nothing', [user, day]);

before(async () => {
  db = await newDatabase();
  await db.query('insert into auth.users values ($1)', [C]);
});

describe('league counts habit XP only', () => {
  it('a dated reward key counts; one-off rewards (goal, setup, achievements) do not', async () => {
    await call(A, 'select * from public.social_set(true, false)');
    await call(B, 'select * from public.social_set(true, false)');
    await call(A, 'select public.league_join()');
    await call(B, 'select public.league_join()');
    await xp(A, 'daily:2026-11-02:checkin', 10);
    await xp(A, 'save:2026-11-02', 30);
    await xp(A, 'inbox:2026-11-02:0', 5);
    await xp(A, 'goal:11111111-1111-1111-1111-111111111111', 250);
    await xp(A, 'plan:setup', 100);
    await xp(A, 'ach:first_step', 50);
    await xp(B, 'daily:2026-11-02:checkin', 20);
    const board = await call(A, 'select * from public.league_board()');
    assert.equal(board.find((r) => r.is_me).week_xp, 45);
    assert.equal(board.find((r) => !r.is_me).week_xp, 20);
    assert.equal(board[0].is_me, true); // A leads on habits, not because of the 250 XP goal
  });

  it('a big one-off reward cannot flip the ranking', async () => {
    await xp(B, 'goal:22222222-2222-2222-2222-222222222222', 5000);
    const board = await call(A, 'select * from public.league_board()');
    assert.equal(board.find((r) => !r.is_me).week_xp, 20);
    assert.equal(board[0].is_me, true);
  });

  it('the weekly settle uses the same rule', async () => {
    const week = (await db.query('select (public.social_week_start() - 7)::text d')).rows[0].d;
    const { rows: [{ id }] } = await db.query('insert into public.leagues (week_start, tier) values ($1::date, 1) returning id', [week]);
    for (const u of [A, B]) {
      await db.query('insert into public.league_members (league_id, user_id, week_start) values ($1, $2, $3::date)', [id, u, week]);
    }
    const when = `('${week}'::date + interval '2 days')::timestamp at time zone 'Asia/Jakarta'`;
    await db.query(`insert into public.xp_transactions (user_id, reward_key, xp, created_at) values ($1, 'daily:${week}:checkin', 10, ${when})`, [A]);
    await db.query(`insert into public.xp_transactions (user_id, reward_key, xp, created_at) values ($1, 'goal:aaaa', 900, ${when})`, [B]);
    await db.query('select public.league_settle($1::date)', [week]);
    const out = (await db.query('select user_id, final_rank from public.league_members where league_id = $1', [id])).rows;
    assert.equal(out.find((r) => r.user_id === A).final_rank, 1); // A wins on habits; B's 900 goal XP does not count
  });

  it('the helpers are not callable by clients', async () => {
    assert.match(await codeOf(A, 'select public.league_week_xp($1::uuid, now())', [A]), /permission denied/);
    assert.match(await codeOf(A, 'select public.social_day(null)'), /permission denied/);
  });
});

describe("the person's own today", () => {
  it('without a date the server day is used, as before', async () => {
    const f = (await db.query('select public.social_day(null)::text d')).rows[0].d;
    assert.match(f, /^\d{4}-\d{2}-\d{2}$/);
  });

  it('a friend who closed on the caller local day shows as closed today', async () => {
    await call(A, 'select * from public.social_set(true, true)');
    await call(B, 'select * from public.social_set(true, true)');
    const codeB = (await one(db, B, 'select * from public.social_get()')).invite_code;
    const id = await val(A, 'select public.friend_request($1)', [codeB]);
    await call(B, 'select public.friend_respond($1::uuid, true)', [id]);
    await db.query('delete from public.financial_check_ins');
    const tomorrow = await utcDay(1); // a device far ahead of UTC (for example UTC+14) is already on this day
    await closeDay(B, tomorrow);
    const asLocal = await one(db, A, 'select * from public.friends_overview($1::date)', [tomorrow]);
    assert.equal(asLocal.closed_today, true);
    const asServer = await one(db, A, 'select * from public.friends_overview($1::date)', [await utcDay(0)]);
    assert.equal(asServer.closed_today, false);
  });

  it('refuses a date more than one day from the server UTC date (no peeking at other days)', async () => {
    assert.equal(await codeOf(A, 'select * from public.friends_overview($1::date)', [await utcDay(3)]), 'E_DATE_INVALID');
    assert.equal(await codeOf(A, 'select * from public.friends_overview($1::date)', [await utcDay(-3)]), 'E_DATE_INVALID');
    assert.equal(await codeOf(A, 'select * from public.friends_overview($1::date)', [await utcDay(-1)]), 'NO_ERROR');
  });

  it('group views take the date too, and calling without it still works', async () => {
    const group = await val(A, `select public.community_create_group('Grup tanggal')`);
    const code = (await call(A, 'select * from public.community_groups_list()')).find((g) => g.group_id === group).join_code;
    await call(B, 'select public.community_join_code($1)', [code]);
    await db.query('delete from public.financial_check_ins');
    const day = await utcDay(1);
    await closeDay(A, day);
    await closeDay(B, day);
    const list = (await call(A, 'select * from public.community_groups_list(50, $1::date)', [day])).find((g) => g.group_id === group);
    assert.equal(list.closed_today, 2);
    const members = await call(A, 'select * from public.community_members_today($1::uuid, $2::date)', [group, day]);
    assert.ok(members.every((m) => m.closed_today));
    const ch = await one(db, A, 'select * from public.community_challenge($1::uuid, $2::date)', [group, day]);
    assert.equal(ch.days_all_closed, 1);
    assert.equal((await call(A, 'select * from public.community_groups_list()')).length, 1);
    assert.equal(await codeOf(A, 'select * from public.community_challenge($1::uuid, $2::date)', [group, await utcDay(5)]), 'E_DATE_INVALID');
  });

  it('only one signature of each function exists (no ambiguous overloads)', async () => {
    const n = (await db.query(`select proname, count(*)::int c from pg_proc
      where proname in ('friends_overview','community_groups_list','community_members_today','community_challenge') group by proname`)).rows;
    assert.ok(n.every((r) => r.c === 1), JSON.stringify(n));
  });
});

describe('rollback', () => {
  it('restores the previous behaviour and signatures, and can be applied again', async () => {
    await db.exec(sqlText(DOWN));
    const sigs = (await db.query(`select proname, pg_get_function_identity_arguments(oid) a from pg_proc
      where proname in ('friends_overview','community_groups_list','community_members_today','community_challenge') order by 1`)).rows;
    assert.deepEqual(sigs.map((s) => s.a), ['p_group uuid', 'p_limit integer', 'p_group uuid', '']);
    assert.equal((await db.query(`select count(*)::int n from pg_proc where proname in ('league_week_xp','social_day')`)).rows[0].n, 0);
    // The old board counts every XP again.
    const board = await call(A, 'select * from public.league_board()');
    assert.ok(board.find((r) => !r.is_me).week_xp >= 5000);
    await db.exec(sqlText(MIG));
    assert.equal((await call(A, 'select * from public.friends_overview()')).length, 1);
  });
});
