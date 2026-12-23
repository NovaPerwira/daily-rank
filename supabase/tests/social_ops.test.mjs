// Tests for 20261103000000_social_ops.sql on a disposable in-memory Postgres (PGlite) with stand-in auth.
// Not a live Supabase test. pg_cron does not exist here, so the weekly schedule is only checked for being skipped
// cleanly; league_settle itself is covered in social.test.mjs.
import assert from 'node:assert/strict';
import { before, describe, it } from 'node:test';
import { A, B, newDatabase, one, rows, sqlText, uuid } from './harness.mjs';

const MIG = 'migrations/20261103000000_social_ops.sql';
const DOWN = 'rollbacks/20261103000000_social_ops.down.sql';

let db;
const C = uuid(801);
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
const daysAgo = async (n) => (await db.query('select (public.social_today() - $1::int)::text as d', [n])).rows[0].d;
const closeDay = (user, day) =>
  db.query('insert into public.financial_check_ins (user_id, day) values ($1, $2::date) on conflict do nothing', [user, day]);
const ok = JSON.stringify({ categories: [{ name: 'Makan', percent: 30 }, { name: 'Tabungan', percent: 20 }] });

before(async () => {
  db = await newDatabase();
  await db.query('insert into auth.users values ($1)', [C]);
});

describe('curated Q&A', () => {
  it('lists the published answers, filters by category and by words, and is closed to anonymous callers', async () => {
    const all = await call(A, 'select * from public.faq_list()');
    assert.equal(all.length, 4);
    assert.deepEqual(Object.keys(all[0]).sort(), ['answer', 'category', 'faq_id', 'question']);
    assert.deepEqual((await call(A, `select * from public.faq_list('privasi')`)).map((r) => r.category), ['privasi']);
    assert.equal((await call(A, `select * from public.faq_list(null, 'DANA DARURAT')`)).length, 1);
    assert.equal((await call(A, `select * from public.faq_list(null, 'tidak ada kata ini')`)).length, 0);
    assert.equal((await call(A, `select * from public.faq_list(null, '   ')`)).length, 4); // blank search = everything
    assert.match(await codeOf(null, 'select * from public.faq_list()'), /permission denied|E_AUTH/);
    assert.match(await codeOf(A, 'select * from public.faq_entries'), /permission denied/);
  });

  it('never shows an unpublished entry', async () => {
    await db.query(`update public.faq_entries set published = false where category = 'umum'`);
    assert.equal((await call(A, 'select * from public.faq_list()')).length, 2);
    await db.query('update public.faq_entries set published = true');
  });

  it('the notification text answer says it is not stored, as the Android listener does', async () => {
    const r = await one(db, A, `select * from public.faq_list('privasi')`);
    assert.match(r.answer, /tidak disimpan/);
  });
});

describe('official templates and moderation', () => {
  let official;

  it('only the team (service role) can publish an official template, and it must be valid', async () => {
    assert.match(await codeOf(A, `select public.admin_publish_official_template('Rencana 90 hari', '', $1::jsonb)`, [ok]), /permission denied/);
    official = (await db.query(`select public.admin_publish_official_template('Rencana 90 hari', 'Dasar', $1::jsonb) as id`, [ok])).rows[0].id;
    await assert.rejects(
      db.query(`select public.admin_publish_official_template('Rencana', '', $1::jsonb)`, [JSON.stringify({ categories: [{ name: 'x', percent: 500 }] })]),
      /categories only/,
    );
  });

  it('lists official templates first under the name Daily Rank, and users cannot delete them', async () => {
    await call(A, `select public.template_publish('Punya saya', '', $1::jsonb)`, [ok]);
    const list = await call(B, 'select * from public.template_list()');
    assert.equal(list[0].official, true);
    assert.equal(list[0].display_name, 'Daily Rank');
    assert.equal(list[0].is_mine, false);
    assert.equal(list[1].official, false);
    await call(A, 'select public.template_delete($1::uuid)', [official]);
    assert.equal((await call(B, 'select * from public.template_list()')).length, 2);
    assert.deepEqual(await val(B, 'select public.template_use($1::uuid)', [official]), JSON.parse(ok));
  });

  it('the team can hide a template and a post, and see what was reported most', async () => {
    assert.match(await codeOf(A, 'select public.admin_hide_template($1::uuid)', [official]), /permission denied/);
    assert.match(await codeOf(A, 'select * from public.admin_open_reports()'), /permission denied/);
    assert.equal((await db.query('select public.admin_hide_template($1::uuid) as r', [official])).rows[0].r, true);
    assert.equal((await call(B, 'select * from public.template_list()')).length, 1);
    assert.equal((await db.query('select public.admin_hide_template($1::uuid, false) as r', [official])).rows[0].r, true);
    assert.equal((await db.query('select public.admin_hide_template($1::uuid) as r', [uuid(1)])).rows[0].r, false);

    const group = await val(A, `select public.community_create_group('Grup uji')`);
    const code = (await call(A, 'select * from public.community_groups_list()'))[0].join_code;
    await call(B, 'select public.community_join_code($1)', [code]);
    await call(C, 'select public.community_join_code($1)', [code]);
    const post = await val(B, `select public.community_post($1::uuid, 'story', 'catatan saya')`, [group]);
    await call(A, 'select public.community_report($1::uuid, $2)', [post, 'spam']);
    await call(C, 'select public.community_report($1::uuid, $2)', [post, 'spam']);
    const open = (await db.query('select * from public.admin_open_reports()')).rows;
    assert.equal(open.length, 1);
    assert.equal(open[0].report_count, 2);
    assert.equal(open[0].hidden, false);
    assert.equal((await db.query('select public.admin_hide_post($1::uuid) as r', [post])).rows[0].r, true);
    assert.equal((await call(A, 'select * from public.community_feed($1::uuid)', [group])).length, 0);
    await db.query('select public.admin_hide_post($1::uuid, false)', [post]);
    assert.equal((await call(A, 'select * from public.community_feed($1::uuid)', [group])).length, 1);
  });
});

describe('weekly group challenge', () => {
  let group;
  let code;

  it('is for members only and counts the days on which EVERY member closed', async () => {
    group = await val(B, `select public.community_create_group('Tantangan')`);
    code = (await call(B, 'select * from public.community_groups_list()')).find((g) => g.group_id === group).join_code;
    assert.equal(await codeOf(A, 'select * from public.community_challenge($1::uuid)', [group]), 'E_NOT_MEMBER');
    // Alone in the group: nothing to compare with.
    await closeDay(B, await daysAgo(0));
    assert.equal((await one(db, B, 'select * from public.community_challenge($1::uuid)', [group])).days_all_closed, 0);

    await call(A, 'select public.community_join_code($1)', [code]);
    await db.query('delete from public.financial_check_ins');
    const today = new Date((await db.query(`select public.social_today()::text d`)).rows[0].d + 'T00:00:00Z');
    const weekday = (today.getUTCDay() + 6) % 7; // 0 = Monday
    // Both close today; only A closes yesterday (when yesterday is still this week).
    await closeDay(A, await daysAgo(0));
    await closeDay(B, await daysAgo(0));
    if (weekday >= 1) await closeDay(A, await daysAgo(1));
    const c = await one(db, A, 'select * from public.community_challenge($1::uuid)', [group]);
    assert.equal(c.target, 5);
    assert.equal(c.days_all_closed, 1);
    assert.equal(c.days_so_far, weekday + 1);
  });

  it('a member who has not closed lowers the count, and the numbers reveal nothing about who', async () => {
    await call(C, 'select public.community_join_code($1)', [code]);
    const c = await one(db, A, 'select * from public.community_challenge($1::uuid)', [group]);
    assert.equal(c.days_all_closed, 0);
    assert.deepEqual(Object.keys(c).sort(), ['days_all_closed', 'days_so_far', 'target']);
  });
});

describe('schedule', () => {
  it('the migration applies where pg_cron is missing, leaving the league settle callable by hand', async () => {
    assert.equal((await db.query(`select count(*)::int n from pg_extension where extname = 'pg_cron'`)).rows[0].n, 0);
    assert.match(await codeOf(A, 'select public.league_settle(current_date)'), /permission denied/);
    assert.equal((await db.query(`select count(*)::int n from pg_proc where proname = 'league_settle'`)).rows[0].n, 1);
  });
});

describe('rollback', () => {
  it('removes the Q&A, the official templates and the new functions, and keeps user templates', async () => {
    await db.exec(sqlText('rollbacks/20261104000000_social_fixes.down.sql')); // newer migration first
    await db.exec(sqlText(DOWN));
    assert.equal((await db.query(`select to_regclass('public.faq_entries') as t`)).rows[0].t, null);
    const gone = (await db.query(`
      select count(*)::int n from pg_proc where proname in ('faq_list','community_challenge','admin_hide_post',
        'admin_hide_template','admin_open_reports','admin_publish_official_template')`)).rows[0].n;
    assert.equal(gone, 0);
    const list = await call(B, 'select * from public.template_list()');
    assert.deepEqual(Object.keys(list[0]).sort(), ['description', 'display_name', 'is_mine', 'payload', 'posted_at', 'template_id', 'title', 'uses_count']);
    assert.equal(list.length, 1); // the official one is gone, the user's own stays
    assert.equal(list[0].title, 'Punya saya');
    await db.exec(sqlText(MIG));
    assert.equal((await call(A, 'select * from public.faq_list()')).length, 4);
  });
});
