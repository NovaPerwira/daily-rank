// M2 tests: unknown opening balances and the idempotent upload of device accounts, on the real SQL
// (disposable in-memory Postgres, two users). Not a live Supabase test.
import assert from 'node:assert/strict';
import { before, describe, it } from 'node:test';
import { A, B, as, newDatabase, one, rows, sqlText } from './harness.mjs';

const MIG = 'migrations/20261015000000_accounts_opening_and_upload.sql';
const DOWN = 'rollbacks/20261015000000_accounts_opening_and_upload.down.sql';

let db;

async function upload(user, items) {
  return as(db, user, async () => {
    try {
      return (await db.query('select * from public.upload_device_accounts($1::jsonb)', [JSON.stringify(items)])).rows;
    } catch (e) {
      await db.exec('rollback').catch(() => {});
      throw e;
    }
  });
}
const item = (id, over = {}) => ({ legacy_id: id, name: `DEMO ${id}`, type: 'bank', currency: 'IDR', opening_balance: 1500000, opening_known: true, opening_date: '2026-01-01', ...over });
const code = (c) => (e) => e.detail === c || assert.fail(`expected ${c}, got ${e.detail} (${e.message})`);
const count = async (user) => Number((await one(db, user, 'select count(*)::int as c from public.accounts')).c);

before(async () => {
  db = await newDatabase();
});

describe('migration', () => {
  it('is part of the chain, and a second run changes nothing', async () => {
    await db.exec(sqlText(MIG));
    const cols = (await db.query("select column_name from information_schema.columns where table_schema='public' and table_name='accounts'")).rows.map((r) => r.column_name);
    assert.ok(cols.includes('opening_balance_known'));
  });

  it('existing accounts default to a known opening balance and nothing else changes', async () => {
    await db.exec(`insert into public.accounts (id, user_id, name, type, opening_balance) values ('a1111111-0000-0000-0000-000000000001','${A}','Old','bank',500)`);
    const r = await one(db, A, 'select opening_balance::float8 as b, opening_balance_known as k from public.accounts');
    assert.deepEqual([r.b, r.k], [500, true]);
  });

  it('an unknown opening balance must be stored as zero', async () => {
    await assert.rejects(
      as(db, A, () => db.query(`insert into public.accounts (user_id,name,type,opening_balance,opening_balance_known) values ($1,'X','cash',100,false)`, [A])),
      /accounts_unknown_opening_is_zero|check/,
    );
    await as(db, A, () => db.query(`insert into public.accounts (user_id,name,type,opening_balance,opening_balance_known) values ($1,'Unknown','cash',0,false)`, [A]));
  });

  it('the balances view keeps its old columns and adds the new ones, still owner-only', async () => {
    const r = await one(db, A, `select id, balance::float8 as balance, opening_balance_known, opening_balance::float8 as ob, opening_date::text as od, legacy_pocket_id from public.account_balances where name='Old'`);
    assert.equal(r.balance, 500);
    assert.deepEqual([r.opening_balance_known, r.ob, r.legacy_pocket_id], [true, 500, null]);
    assert.equal((await rows(db, B, `select 1 from public.account_balances where name='Old'`)).length, 0);
    await assert.rejects(rows(db, null, 'select * from public.account_balances'), /permission denied/);
  });
});

describe('upload_device_accounts', () => {
  it('creates accounts, and sending the same pockets again creates nothing', async () => {
    const before = await count(A);
    const first = await upload(A, [item('cash', { type: 'cash' }), item('p-bca'), item('p-gopay', { type: 'ewallet', opening_balance: 0, opening_known: false })]);
    assert.deepEqual(first.map((r) => r.out_result), ['created', 'created', 'created']);
    assert.equal((await count(A)) - before, 3);
    const again = await upload(A, [item('cash', { type: 'cash' }), item('p-bca'), item('p-gopay', { type: 'ewallet' })]);
    assert.deepEqual(again.map((r) => r.out_result), ['exists', 'exists', 'exists']);
    assert.deepEqual(again.map((r) => r.out_account_id), first.map((r) => r.out_account_id));
    assert.equal((await count(A)) - before, 3);
  });

  it('stores unknown balances as unknown (zero + flag) and known ones as given', async () => {
    const g = await one(db, A, `select opening_balance::float8 as b, opening_balance_known as k from public.accounts where legacy_pocket_id='p-gopay'`);
    assert.deepEqual([g.b, g.k], [0, false]);
    const b = await one(db, A, `select opening_balance::float8 as b, opening_balance_known as k, opening_date::text as d from public.accounts where legacy_pocket_id='p-bca'`);
    assert.deepEqual([b.b, b.k, b.d], [1500000, true, '2026-01-01']);
    const hidden = await one(db, A, `select opening_balance::float8 as b, opening_balance_known as k from public.accounts where legacy_pocket_id='p-gopay'`);
    assert.equal(hidden.k, false);
  });

  it('an item that claims to be unknown cannot smuggle in a number', async () => {
    const r = await upload(A, [item('smuggle', { opening_balance: 999, opening_known: false })]);
    assert.equal(r[0].out_result, 'created');
    const a = await one(db, A, `select opening_balance::float8 as b, opening_balance_known as k from public.accounts where legacy_pocket_id='smuggle'`);
    assert.deepEqual([a.b, a.k], [0, false]);
  });

  it('liabilities are stored as money owed (negative) and flags follow the type', async () => {
    await upload(A, [item('p-card', { type: 'credit', opening_balance: -2500000 }), item('p-save', { type: 'savings' }), item('p-inv', { type: 'investment' })]);
    const card = await one(db, A, `select is_liability, opening_balance::float8 as b from public.accounts where legacy_pocket_id='p-card'`);
    assert.deepEqual([card.is_liability, card.b], [true, -2500000]);
    const save = await one(db, A, `select is_liquid, is_investable from public.accounts where legacy_pocket_id='p-save'`);
    assert.deepEqual([save.is_liquid, save.is_investable], [true, false]);
    const inv = await one(db, A, `select is_liquid, is_investable, scope from public.accounts where legacy_pocket_id='p-inv'`);
    assert.deepEqual([inv.is_liquid, inv.is_investable, inv.scope], [false, true, 'personal']);
  });

  it('reports bad items one by one and still creates the good ones', async () => {
    const before = await count(A);
    const out = await upload(A, [
      item('ok-1'),
      item('bad-type', { type: 'trading' }), // trading cannot enter through this door (personal scope)
      item('bad-name', { name: '   ' }),
      item('bad-liability', { type: 'credit', opening_balance: 100 }),
      item('bad-decimals', { opening_balance: 10.005 }),
      item('bad-huge', { opening_balance: 1e13 }),
      item('bad-unknown-type', { type: 'mystery' }),
      item('bad-currency', { currency: 'idr' }),
      { name: 'no legacy id', type: 'cash' },
      item('ok-2'),
    ]);
    assert.deepEqual(out.map((r) => r.out_result), ['created', 'rejected', 'rejected', 'rejected', 'rejected', 'rejected', 'rejected', 'rejected', 'rejected', 'created']);
    assert.equal(out[4].out_code, 'E_AMOUNT_INVALID');
    assert.equal(out[1].out_code, 'E_ACCOUNT_INVALID');
    assert.equal((await count(A)) - before, 2);
  });

  it('refuses oversized batches and non-arrays, and requires a signed-in user', async () => {
    await assert.rejects(upload(A, Array.from({ length: 51 }, (_, i) => item(`many-${i}`))), code('E_BATCH_TOO_LARGE'));
    await assert.rejects(as(db, A, () => db.query(`select * from public.upload_device_accounts('{}'::jsonb)`)), code('E_ACCOUNT_INVALID'));
    assert.equal((await upload(A, Array.from({ length: 50 }, (_, i) => item(`fifty-${i}`)))).filter((r) => r.out_result === 'created').length, 50);
    await db.exec('reset role');
    await db.query("select set_config('request.jwt.claim.sub', '', false)");
    await db.exec('set role authenticated');
    try {
      await assert.rejects(db.query(`select * from public.upload_device_accounts('[]'::jsonb)`), code('E_UNAUTHENTICATED'));
    } finally {
      await db.exec('reset role');
    }
    await assert.rejects(as(db, null, () => db.query(`select * from public.upload_device_accounts('[]'::jsonb)`)), /permission denied/);
  });

  it('is per user: the same device id for another user creates their own account and never touches the first user\'s', async () => {
    const forB = await upload(B, [item('p-bca', { name: 'B BCA', opening_balance: 7 })]);
    assert.equal(forB[0].out_result, 'created');
    const a = await one(db, A, `select name from public.accounts where legacy_pocket_id='p-bca'`);
    assert.equal(a.name, 'DEMO p-bca');
    assert.equal((await rows(db, B, `select 1 from public.accounts where name like 'DEMO%'`)).length, 0);
    const mapping = await rows(db, B, `select legacy_pocket_id from public.account_balances`);
    assert.deepEqual(mapping.map((r) => r.legacy_pocket_id), ['p-bca']);
  });

  it('uploaded accounts work with the ledger rules (a transfer between them)', async () => {
    const ids = await upload(A, [item('t-1', { type: 'cash' }), item('t-2', { type: 'ewallet' })]);
    const r = await as(db, A, async () => (await db.query(
      `select public.create_transfer('30000000-0000-0000-0000-000000000001'::uuid,$1::uuid,$2::uuid,100000::numeric,'2026-03-10'::date) as r`,
      [ids[0].out_account_id, ids[1].out_account_id])).rows[0].r);
    assert.ok(r.transfer_group_id);
  });
});

describe('rollback', () => {
  it('restores the previous shape and keeps the accounts', async () => {
    const d = await newDatabase();
    await d.exec(`insert into public.accounts (id, user_id, name, type, opening_balance, opening_balance_known) values ('a2222222-0000-0000-0000-000000000001','${A}','Keep','bank',0,false)`);
    await d.exec(sqlText(DOWN));
    const cols = (await d.query("select column_name from information_schema.columns where table_schema='public' and table_name='accounts'")).rows.map((r) => r.column_name);
    assert.ok(!cols.includes('opening_balance_known'));
    assert.equal((await d.query('select count(*)::int as c from public.accounts')).rows[0].c, 1);
    const view = (await d.query("select column_name from information_schema.columns where table_name='account_balances'")).rows.map((r) => r.column_name);
    assert.ok(!view.includes('opening_balance_known'));
    assert.ok(view.includes('balance'));
    await d.exec(sqlText(MIG));
    assert.equal((await d.query("select opening_balance_known as k from public.accounts")).rows[0].k, true); // the flag is back at its default
  });
});
