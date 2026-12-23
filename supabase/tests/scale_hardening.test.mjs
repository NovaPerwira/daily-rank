// Tests for 20261016000000_scale_hardening.sql on a disposable in-memory Postgres (PGlite) with two users.
// Not a live Supabase test: auth/storage/realtime are minimal stand-ins (see harness.mjs).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { before, describe, it } from 'node:test';
import { A, B, as, newDatabase, one, rows, sqlText, uuid } from './harness.mjs';

const MIG = 'migrations/20261016000000_scale_hardening.sql';
const DOWN = 'rollbacks/20261016000000_scale_hardening.down.sql';
const fixture = readFileSync(new URL('./fixtures/core_demo.sql', import.meta.url), 'utf8');

const BANK = 'a0000000-0000-0000-0000-000000000001';
const WALLET = 'a0000000-0000-0000-0000-000000000002';
const SALARY = 'c0000000-0000-0000-0000-000000000001';

let db;
let n = 5000;
const key = () => uuid(++n);

async function guarded(user, fn) {
  return as(db, user, async () => {
    try {
      return await fn();
    } catch (e) {
      await db.exec('rollback').catch(() => {});
      throw e;
    }
  });
}
const tx = (user, account, kind, amount, over = {}) =>
  guarded(user, async () => (await db.query(
    'select public.create_transaction($1::uuid,$2::uuid,$3,$4::numeric,$5::date,$6,$7,$8::uuid,$9::uuid,$10) as r',
    [key(), account, kind, amount, over.date ?? '2026-03-10', over.category ?? 'Food', null, over.source ?? null, over.reverses ?? null, null],
  )).rows[0].r);
const cashflow = async (user, month) => (await one(db, user, 'select public.monthly_cashflow($1::date) as r', [month])).r;

before(async () => {
  db = await newDatabase(); // applies every migration, including the one under test
  await db.exec(fixture);
});

describe('migration', () => {
  it('re-applies without error and changes nothing', async () => {
    const count = async () => (await db.query("select (select count(*) from pg_indexes where schemaname='public') as i, (select count(*) from pg_policies where schemaname='public') as p")).rows[0];
    const before_ = await count();
    await db.exec(sqlText(MIG));
    assert.deepEqual(await count(), before_);
  });

  it('adds the user_id indexes that were missing', async () => {
    const names = (await db.query("select indexname from pg_indexes where schemaname='public'")).rows.map((r) => r.indexname);
    for (const i of ['career_entries_user_idx', 'knowledge_entries_user_idx', 'health_entries_user_date_idx', 'achievements_user_idx', 'quests_user_date_idx', 'finance_reward_events_user_time_idx']) {
      assert.ok(names.includes(i), i);
    }
  });

  it('the five policies evaluate auth.uid() once per statement', async () => {
    const q = await db.query(`select policyname, coalesce(qual,'') || ' ' || coalesce(with_check,'') as expr from pg_policies
      where policyname in ('finance_plan_owner','finance_reward_owner','web3_wallet_owner_read','web3_wallet_owner_toggle','web3_activity_owner')`);
    assert.equal(q.rows.length, 5);
    for (const r of q.rows) assert.match(r.expr, /select\s+auth\.uid\(\)/i, r.policyname);
  });

  it('owner isolation is unchanged: a user reads only their own rows', async () => {
    await db.exec(`
      insert into public.web3_wallets (user_id, address) values
        ('${A}','0x${'a'.repeat(40)}'), ('${B}','0x${'b'.repeat(40)}');
      insert into public.finance_reward_events (user_id, source_event_id, xp_delta, reason) values
        ('${A}','e1',10,'review'), ('${B}','e2',10,'review');`);
    assert.deepEqual((await rows(db, A, 'select user_id from public.web3_wallets')).map((r) => r.user_id), [A]);
    assert.deepEqual((await rows(db, B, 'select user_id from public.finance_reward_events')).map((r) => r.user_id), [B]);
  });
});

describe('leaderboard', () => {
  before(async () => {
    await db.exec(`
      insert into public.profiles (user_id, username) values ('${A}','alice'), ('${B}','bob');
      insert into public.user_stats (user_id, financial_xp) values ('${A}', 500), ('${B}', 200);`);
  });

  it('is no longer broadcast to every connected client', async () => {
    const r = await db.query("select count(*)::int as c from pg_publication_tables where pubname='supabase_realtime' and tablename='leaderboard_entries'");
    assert.equal(r.rows[0].c, 0);
  });

  it('keeps the board in step with XP and skips writes when nothing visible changed', async () => {
    const entry = async () => (await db.query(`select e.total_xp::int as xp, e.xmin::text as v from public.leaderboard_entries e join public.profiles p on p.leaderboard_id=e.id where p.user_id='${A}'`)).rows[0];
    const first = await entry();
    assert.equal(first.xp, 500);
    await db.exec(`update public.user_stats set updated_at = now() where user_id='${A}'`); // no visible change
    assert.equal((await entry()).v, first.v, 'row must not be rewritten');
    await db.exec(`update public.user_stats set financial_xp = 650 where user_id='${A}'`);
    const after = await entry();
    assert.equal(after.xp, 650);
    assert.notEqual(after.v, first.v);
  });

  it('answers "where am I" with one row, per caller', async () => {
    const a = await one(db, A, 'select rank::int as rank, total_xp::int as xp, players::int as players from public.leaderboard_my_rank()');
    assert.deepEqual({ ...a }, { rank: 1, xp: 650, players: 2 });
    const b = await one(db, B, 'select rank::int as rank, total_xp::int as xp, players::int as players from public.leaderboard_my_rank()');
    assert.deepEqual({ ...b }, { rank: 2, xp: 200, players: 2 });
    await assert.rejects(rows(db, null, 'select * from public.leaderboard_my_rank()'), /permission denied/);
  });
});

describe('monthly_cashflow (fv1, personal lens)', () => {
  let marchResult;
  before(async () => {
    await tx(A, BANK, 'income', 6000000, { source: SALARY, category: 'Gaji' });
    const food = (await tx(A, BANK, 'expense', 300000)).id;
    await tx(A, BANK, 'refund', 100000, { reverses: food });
    const mistake = (await tx(A, BANK, 'expense', 40000)).id;
    await tx(A, BANK, 'reversal', 40000, { reverses: mistake });
    const voided = (await tx(A, BANK, 'expense', 70000)).id;
    await guarded(A, async () => (await db.query('select public.void_transaction($1::uuid,$2::uuid)', [key(), voided])));
    await guarded(A, async () => (await db.query(
      'select public.create_transfer($1::uuid,$2::uuid,$3::uuid,$4::numeric,$5::date,$6,$7::numeric,$8::numeric,$9::date,$10) as r',
      [key(), BANK, WALLET, 500000, '2026-03-10', null, null, null, null, null])));
    await tx(A, BANK, 'expense', 25000, { date: '2026-04-02' }); // another month
    await db.exec(`insert into public.transactions (user_id, type, amount, category, date) values ('${A}','expense',9000,'Food','2026-03-05')`); // legacy row
    marchResult = await cashflow(A, '2026-03-15');
  });

  it('sums income, and expense net of refunds and reversals; transfers and voided rows never count (E1, E2, I-02, I-15)', () => {
    assert.equal(marchResult.formula_version, 'fv1');
    assert.equal(marchResult.month, '2026-03-01');
    assert.equal(Number(marchResult.income), 6000000);
    assert.equal(Number(marchResult.expense), 200000);
    assert.equal(Number(marchResult.net_saving), 5800000);
    assert.equal(Number(marchResult.savings_rate), 0.966667);
  });

  it('never guesses at legacy rows: it counts them and says the figure is partial', () => {
    assert.equal(marchResult.legacy_rows, 1);
    assert.equal(marchResult.complete, false);
  });

  it('scopes to the requested calendar month', async () => {
    const april = await cashflow(A, '2026-04-30');
    assert.equal(Number(april.expense), 25000);
    assert.equal(Number(april.income), 0);
    assert.equal(april.savings_rate, null, 'unknown (null), never 0 or infinity, when income is 0');
    assert.equal(april.complete, true);
  });

  it('is private to the caller', async () => {
    const b = await cashflow(B, '2026-03-15');
    assert.equal(Number(b.income), 0);
    assert.equal(Number(b.expense), 0);
    assert.equal(b.ledger_rows, 0);
    await assert.rejects(rows(db, null, "select public.monthly_cashflow('2026-03-01')"), /permission denied/);
  });
});

describe('seed_daily_financial_todos (security fix)', () => {
  const todos = async (user) => Number((await db.query(`select count(*)::int as c from public.financial_todos where user_id='${user}'`)).rows[0].c);

  it('a user can seed their own todos, and seeding twice in a day does not duplicate', async () => {
    await guarded(A, async () => db.query('select public.seed_daily_financial_todos($1::uuid)', [A]));
    await guarded(A, async () => db.query('select public.seed_daily_financial_todos($1::uuid)', [A]));
    assert.equal(await todos(A), 5);
  });

  it("a user can NOT seed (or probe) another user's todos", async () => {
    await assert.rejects(guarded(A, async () => db.query('select public.seed_daily_financial_todos($1::uuid)', [B])), /not allowed/);
    assert.equal(await todos(B), 0);
  });

  it('anonymous callers have no access at all', async () => {
    await assert.rejects(guarded(null, async () => db.query('select public.seed_daily_financial_todos($1::uuid)', [A])), /permission denied/);
  });
});

describe('rollback', () => {
  it('restores the previous objects, loses no data, and the migration re-applies', async () => {
    const d = await newDatabase();
    await d.exec(`insert into public.profiles (user_id, username) values ('${A}','alice'); insert into public.user_stats (user_id, financial_xp) values ('${A}', 5);`);
    await d.exec(sqlText(DOWN));
    assert.equal((await d.query("select count(*)::int as c from pg_proc where proname in ('monthly_cashflow','leaderboard_my_rank')")).rows[0].c, 0);
    assert.equal((await d.query("select count(*)::int as c from pg_publication_tables where pubname='supabase_realtime' and tablename='leaderboard_entries'")).rows[0].c, 1);
    assert.match((await d.query("select qual from pg_policies where policyname='finance_plan_owner'")).rows[0].qual, /user_id\s*=\s*auth\.uid\(\)/);
    assert.equal((await d.query("select count(*)::int as c from pg_indexes where indexname='quests_user_date_idx'")).rows[0].c, 0);
    assert.equal((await d.query('select count(*)::int as c from public.leaderboard_entries')).rows[0].c, 1);
    await d.exec(sqlText(MIG));
    assert.equal((await d.query("select count(*)::int as c from pg_proc where proname='monthly_cashflow'")).rows[0].c, 1);
  });
});
