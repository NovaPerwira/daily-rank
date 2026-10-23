// Phase 3 tests: the real migrations on a disposable in-memory Postgres (PGlite), with two users.
// Not a live Supabase test: auth/storage are minimal stand-ins (see harness.mjs).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { before, describe, it } from 'node:test';
import { A, B, as, newDatabase, one, rows, sqlText, uuid } from './harness.mjs';

const MIG = 'migrations/20261014000000_core_accounts_ledger.sql';
const DOWN = 'rollbacks/20261014000000_core_accounts_ledger.down.sql';
const fixture = readFileSync(new URL('./fixtures/core_demo.sql', import.meta.url), 'utf8');

const BANK = 'a0000000-0000-0000-0000-000000000001';
const WALLET = 'a0000000-0000-0000-0000-000000000002';
const CARD = 'a0000000-0000-0000-0000-000000000003';
const BROKER = 'a0000000-0000-0000-0000-000000000004';
const USD = 'a0000000-0000-0000-0000-000000000005';
const B_BANK = 'b0000000-0000-0000-0000-000000000001';
const SALARY = 'c0000000-0000-0000-0000-000000000001';
const B_SRC = 'd0000000-0000-0000-0000-000000000001';

let db;
let n = 1000;
const key = () => uuid(++n);

// Run fn as `user`; if it throws, roll back so the session stays usable, then rethrow.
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
const fails = (user, fn, re) => assert.rejects(guarded(user, fn), re);
const q = (sql, params = []) => async () => (await db.query(sql, params)).rows;

const transfer = (user, from, to, amount, over = {}) =>
  guarded(user, async () => (await db.query(
    'select public.create_transfer($1::uuid,$2::uuid,$3::uuid,$4::numeric,$5::date,$6,$7::numeric,$8::numeric,$9::date,$10) as r',
    [over.key ?? key(), from, to, amount, over.date ?? '2026-03-10', over.note ?? null, over.toAmount ?? null, over.fx ?? null, over.fxDate ?? null, over.fxSource ?? null],
  )).rows[0].r);

const tx = (user, account, kind, amount, over = {}) =>
  guarded(user, async () => (await db.query(
    'select public.create_transaction($1::uuid,$2::uuid,$3,$4::numeric,$5::date,$6,$7,$8::uuid,$9::uuid,$10) as r',
    [over.key ?? key(), account, kind, amount, over.date ?? '2026-03-10', over.category ?? 'Food', over.note ?? null, over.source ?? null, over.reverses ?? null, over.direction ?? null],
  )).rows[0].r);

const voidTx = (user, id, k = key()) => guarded(user, async () => (await db.query('select public.void_transaction($1::uuid,$2::uuid) as r', [k, id])).rows[0].r);
const balance = async (user, account, on = '2026-12-31') => Number((await one(db, user, 'select public.account_balance($1::uuid,$2::date) as b', [account, on])).b);
// Data model definitions (financial-data-model.md §12): income, and expense net of linked refunds.
const totals = async (user) => (await one(db, user, `
  select coalesce(sum(case when kind='income' then amount end),0)::float8 as income,
         coalesce(sum(case when kind='expense' then amount when kind='refund' then -amount end),0)::float8 as expense
  from public.transactions where status='posted'`));

before(async () => {
  db = await newDatabase();
  await db.exec(fixture);
});

describe('migration', () => {
  it('applies on top of every existing migration, and a second run changes nothing', async () => {
    const before = (await db.query("select count(*)::int as c from pg_constraint where conrelid='public.transactions'::regclass")).rows[0].c;
    await db.exec(sqlText(MIG));
    const after = (await db.query("select count(*)::int as c from pg_constraint where conrelid='public.transactions'::regclass")).rows[0].c;
    assert.equal(after, before);
    assert.equal((await db.query("select count(*)::int as c from pg_constraint where conrelid='public.transactions'::regclass and not convalidated and conname like 'transactions\\_%' escape '\\' and conname not in ('transactions_amount_positive','transactions_type_known','transactions_date_sane','transactions_text_lengths')")).rows[0].c, 0);
  });

  it('keeps legacy data and behaviour: rows written the old way still insert, update and delete', async () => {
    const id = (await guarded(A, q(`insert into public.transactions (user_id, type, amount, category, date) values ($1,'expense',25000,'Food','2026-03-01') returning id`, [A])))[0].id;
    const row = await one(db, A, 'select kind, account_id, status, currency, revision from public.transactions where id=$1', [id]);
    assert.deepEqual([row.kind, row.account_id, row.status, row.currency, row.revision], [null, null, 'posted', 'IDR', 1]);
    await guarded(A, q("update public.transactions set note='x' where id=$1", [id]));
    assert.equal((await one(db, A, 'select revision from public.transactions where id=$1', [id])).revision, 2);
    await guarded(A, q('delete from public.transactions where id=$1', [id]));
    assert.equal((await rows(db, A, 'select 1 from public.transactions where id=$1', [id])).length, 0);
  });

  it('upgrading an existing database preserves every row', async () => {
    const old = await newDatabase({ upTo: '20261013000000_ledger_sync.sql' });
    await old.exec(`
      insert into public.transactions (id,user_id,type,amount,category,date,note) values
        ('11111111-1111-1111-1111-111111111111','${A}','expense',500000,'Transfer','2026-02-01','[[wallet:w1]]Ke e-wallet'),
        ('22222222-2222-2222-2222-222222222222','${A}','income', 500000,'Transfer','2026-02-01','[[wallet:w2]]Dari bank'),
        ('33333333-3333-3333-3333-333333333333','${A}','saving',  100000,'Dana Darurat','2026-02-02',null),
        ('44444444-4444-4444-4444-444444444444','${B}','income', 9000000,'Gaji','2026-02-25',null);`);
    const snapshot = async () => (await old.query('select id,user_id,type,amount::text,category,date::text,note from public.transactions order by id')).rows;
    const before = await snapshot();
    await old.exec(sqlText(MIG));
    assert.deepEqual(await snapshot(), before);
    const r = (await old.query(`select count(*)::int as c from public.transactions where kind is null and account_id is null and status='posted' and revision=1`)).rows[0].c;
    assert.equal(r, 4);
  });

  it('the rollback removes the new objects, keeps legacy rows, restores the old delete policy, and the migration re-applies', async () => {
    const d = await newDatabase();
    await d.exec(`insert into public.transactions (id,user_id,type,amount,category,date) values ('55555555-5555-5555-5555-555555555555','${A}','expense',1000,'Food','2026-03-01');`);
    await d.exec(sqlText(DOWN));
    const cols = (await d.query("select column_name from information_schema.columns where table_name='transactions' and table_schema='public'")).rows.map((r) => r.column_name);
    for (const c of ['account_id', 'kind', 'status', 'transfer_group_id', 'revision']) assert.ok(!cols.includes(c), c);
    assert.equal((await d.query("select count(*)::int as c from information_schema.tables where table_schema='public' and table_name in ('accounts','income_sources','import_jobs','audit_logs','idempotency_keys')")).rows[0].c, 0);
    assert.equal((await d.query("select count(*)::int as c from public.transactions")).rows[0].c, 1);
    assert.match((await d.query("select qual from pg_policies where tablename='transactions' and policyname='transactions_delete_own'")).rows[0].qual, /auth\.uid\(\) = user_id/);
    await d.exec(sqlText(MIG));
    assert.equal((await d.query("select count(*)::int as c from public.transactions")).rows[0].c, 1);
  });
});

describe('row level security', () => {
  const owned = {
    accounts: `insert into public.accounts (user_id,name,type) values ($1,'RLS probe','cash') returning id`,
    income_sources: `insert into public.income_sources (user_id,name,kind) values ($1,'RLS probe','other') returning id`,
    import_jobs: `insert into public.import_jobs (user_id,source_kind,parser_id,parser_version) values ($1,'csv','p','1') returning id`,
  };

  for (const [table, insert] of Object.entries(owned)) {
    it(`${table}: owner only (cannot read, change, delete or create for another user; anon has nothing)`, async () => {
      const id = (await guarded(A, q(insert, [A])))[0].id;
      assert.equal((await rows(db, A, `select 1 from public.${table} where id=$1`, [id])).length, 1);
      assert.equal((await rows(db, B, `select 1 from public.${table} where id=$1`, [id])).length, 0);
      const del = await as(db, B, () => db.query(`delete from public.${table} where id=$1`, [id]));
      assert.equal(del.affectedRows, 0);
      await fails(B, q(insert, [A]), /row-level security/);
      await fails(null, q(`select * from public.${table}`), /permission denied/);
    });
  }

  it('imported_records and balance_snapshots: owner only, and a record cannot point at another user\'s job or account', async () => {
    const job = (await guarded(A, q(owned.import_jobs, [A])))[0].id;
    const rec = (await guarded(A, q(`insert into public.imported_records (user_id,import_job_id,row_number,row_hash) values ($1,$2,1,repeat('a',64)) returning id`, [A, job])))[0].id;
    assert.equal((await rows(db, B, 'select 1 from public.imported_records where id=$1', [rec])).length, 0);
    await fails(B, q(`insert into public.imported_records (user_id,import_job_id,row_number,row_hash) values ($1,$2,2,repeat('b',64))`, [B, job]), /foreign key/);
    await guarded(A, q(`insert into public.balance_snapshots (user_id,account_id,as_of,balance) values ($1,$2,'2026-03-31',100)`, [A, BANK]));
    assert.equal((await rows(db, B, 'select 1 from public.balance_snapshots')).length, 0);
    await fails(B, q(`insert into public.balance_snapshots (user_id,account_id,as_of,balance) values ($1,$2,'2026-04-30',1)`, [B, BANK]), /foreign key/);
  });

  it('audit_logs: readable by the owner only, never writable by a client', async () => {
    const id = (await tx(A, BANK, 'expense', 1000)).id;
    assert.ok((await rows(db, A, 'select 1 from public.audit_logs where entity_id=$1', [id])).length >= 1);
    assert.equal((await rows(db, B, 'select 1 from public.audit_logs where entity_id=$1', [id])).length, 0);
    await fails(A, q(`insert into public.audit_logs (user_id,entity,entity_id,action) values ($1,'transaction',$2,'created')`, [A, id]), /permission denied/);
    await fails(A, q('delete from public.audit_logs'), /permission denied/);
    await fails(A, q(`update public.audit_logs set detail='{}'`), /permission denied/);
  });

  it('idempotency_keys: another user\'s keys are invisible, and a key cannot be deleted by a client', async () => {
    const k = key();
    await tx(A, BANK, 'expense', 1000, { key: k });
    assert.equal((await rows(db, B, 'select 1 from public.idempotency_keys where key=$1', [k])).length, 0);
    await fails(A, q('delete from public.idempotency_keys where key=$1', [k]), /permission denied/);
  });

  it('cannot attach a transaction to another user\'s account, source or original', async () => {
    await fails(B, q(`insert into public.transactions (user_id,account_id,kind,type,amount,category,date) values ($1,$2,'expense','expense',10,'x','2026-03-01')`, [B, BANK]), /foreign key|account currency/);
    await fails(B, () => tx(B, BANK, 'expense', 10), /account not found/);
    await fails(B, () => tx(B, B_BANK, 'income', 10, { source: SALARY }), /foreign key|violates/);
    const exp = (await tx(A, BANK, 'expense', 100000)).id;
    await fails(B, () => tx(B, B_BANK, 'refund', 10, { reverses: exp }), /original transaction not found/);
    await fails(B, () => transfer(B, B_BANK, BANK, 10), /destination account not found/);
    await fails(B, () => voidTx(B, exp), /transaction not found/);
  });

  it('new-model transactions cannot be hard-deleted by a client (they are voided), and the helper functions are not open to anon', async () => {
    const id = (await tx(A, BANK, 'expense', 777)).id;
    const del = await as(db, A, () => db.query('delete from public.transactions where id=$1', [id]));
    assert.equal(del.affectedRows, 0);
    await fails(null, q('select public.account_balance($1::uuid)', [BANK]), /permission denied/);
    await fails(A, q('select public.purge_old_idempotency_keys()'), /permission denied/);
  });
});

describe('accounts', () => {
  const add = (user, cols) => guarded(user, q(`insert into public.accounts (user_id,name,type,scope,currency,opening_balance) values ($1,$2,$3,$4,$5,$6) returning id`,
    [user, cols.name ?? 'X', cols.type ?? 'cash', cols.scope ?? 'personal', cols.currency ?? 'IDR', cols.opening ?? 0]));

  it('enforces type/scope/liability/currency/name rules', async () => {
    await fails(A, () => add(A, { type: 'trading', scope: 'personal' }), /check/);
    await fails(A, () => add(A, { type: 'cash', scope: 'trading' }), /check/);
    await fails(A, () => add(A, { type: 'credit', opening: 500 }), /check/);
    await fails(A, () => add(A, { currency: 'idr' }), /check/);
    await fails(A, () => add(A, { name: '   ' }), /check/);
    await fails(A, () => add(A, { type: 'mystery' }), /check/);
    assert.ok((await add(A, { type: 'credit', opening: -1000 }))[0].id);
    assert.ok((await add(A, { type: 'cash', scope: 'business' }))[0].id);
  });

  it('derives is_liability from the type', async () => {
    assert.equal((await one(db, A, 'select is_liability from public.accounts where id=$1', [CARD])).is_liability, true);
    assert.equal((await one(db, A, 'select is_liability from public.accounts where id=$1', [BANK])).is_liability, false);
  });

  it('a device pocket id can be uploaded once per user (idempotent) and reused by another user', async () => {
    const ins = (u) => q(`insert into public.accounts (user_id,name,type,legacy_pocket_id) values ($1,'P','cash','pocket-1')`, [u]);
    await guarded(A, ins(A));
    await fails(A, ins(A), /duplicate key|unique/);
    await guarded(B, ins(B));
  });

  it('type, scope and currency are locked once an account has transactions', async () => {
    const id = (await add(A, { name: 'Lock' }))[0].id;
    await guarded(A, q(`update public.accounts set type='bank' where id=$1`, [id])); // still empty: allowed
    await tx(A, id, 'income', 100);
    await fails(A, q(`update public.accounts set type='ewallet' where id=$1`, [id]), /cannot change/);
    await fails(A, q(`update public.accounts set currency='USD' where id=$1`, [id]), /cannot change/);
    await guarded(A, q(`update public.accounts set name='Renamed' where id=$1`, [id]));
  });

  it('archived accounts reject new activity; opening balance changes are audited', async () => {
    const id = (await add(A, { name: 'Old' }))[0].id;
    await guarded(A, q('update public.accounts set archived_at=now(), opening_balance=50 where id=$1', [id]));
    await fails(A, () => tx(A, id, 'expense', 10), /account not found/);
    const a = await rows(db, A, `select detail from public.audit_logs where entity='account' and entity_id=$1`, [id]);
    assert.equal(a.length, 1);
    assert.deepEqual(a[0].detail.opening_balance, [0, 50]);
  });
});

describe('transfers (data model §5, invariants I-01, I-02)', () => {
  it('E1: moves balances, creates two linked legs, and changes neither income nor expense', async () => {
    const before = await totals(A);
    const b0 = [await balance(A, BANK), await balance(A, WALLET)];
    const r = await transfer(A, BANK, WALLET, 500000);
    assert.deepEqual([await balance(A, BANK), await balance(A, WALLET)], [b0[0] - 500000, b0[1] + 500000]);
    assert.deepEqual(await totals(A), before);
    const legs = await rows(db, A, 'select type,category,kind,account_id from public.transactions where transfer_group_id=$1 order by type', [r.transfer_group_id]);
    assert.deepEqual(legs.map((l) => [l.type, l.category, l.kind]), [['expense', 'Transfer', 'transfer'], ['income', 'Transfer', 'transfer']]);
    // The existing client excludes rows whose category is 'Transfer'; a new-model transfer is invisible to its totals too.
    const legacy = await one(db, A, `select coalesce(sum(amount) filter (where type='income' and category<>'Transfer'),0)::float8 as i from public.transactions where transfer_group_id=$1`, [r.transfer_group_id]);
    assert.equal(legacy.i, 0);
  });

  it('is atomic and validated', async () => {
    await fails(A, () => transfer(A, BANK, BANK, 10), /two different accounts/);
    await fails(A, () => transfer(A, BANK, WALLET, 0), /positive/);
    await fails(A, () => transfer(A, BANK, WALLET, -5), /positive/);
    await fails(A, () => transfer(A, BANK, WALLET, 10.005), /2 decimals/);
    await fails(A, () => transfer(A, BANK, WALLET, 10, { date: '1980-01-01' }), /date out of range/);
    await fails(A, () => transfer(A, BANK, WALLET, 10, { date: '2999-01-01' }), /date out of range/);
    await fails(A, () => transfer(A, BANK, uuid(9), 10), /destination account not found/);
    await fails(A, () => transfer(A, BANK, BROKER, 10), /not supported yet/);
    await fails(A, () => transfer(A, BANK, WALLET, 10, { toAmount: 11 }), /equal/);
    const left = (await rows(db, A, `select count(*)::int as c from public.transactions where kind='transfer' and amount=10 and date='2026-03-10'`))[0].c;
    assert.equal(left, 0);
  });

  it('cross-currency needs the received amount and the rate, date and source, and stores both amounts', async () => {
    await fails(A, () => transfer(A, BANK, USD, 1600000), /exchange rate/);
    const r = await transfer(A, BANK, USD, 1600000, { toAmount: 100, fx: 16000, fxDate: '2026-03-10', fxSource: 'manual' });
    const legs = await rows(db, A, 'select amount::float8 as amount, currency, fx_rate::float8 as fx from public.transactions where transfer_group_id=$1 order by type', [r.transfer_group_id]);
    assert.deepEqual(legs.map((l) => [l.amount, l.currency, l.fx]), [[1600000, 'IDR', 16000], [100, 'USD', 16000]]);
  });

  it('is idempotent: the same key replays the first answer and writes nothing more; a different request with that key is refused', async () => {
    const k = key();
    const first = await transfer(A, BANK, WALLET, 123456, { key: k });
    const again = await transfer(A, BANK, WALLET, 123456, { key: k });
    assert.deepEqual(again, first);
    assert.equal((await rows(db, A, 'select 1 from public.transactions where transfer_group_id=$1', [first.transfer_group_id])).length, 2);
    assert.equal((await one(db, A, `select count(*)::int as c from public.transactions where kind='transfer' and amount=123456`)).c, 2);
    await fails(A, () => transfer(A, BANK, WALLET, 999, { key: k }), /already used for a different request/);
    await fails(A, () => tx(A, BANK, 'expense', 5, { key: k }), /already used for a different request/);
  });

  it('a single leg, a third leg, or two legs on one account can never be committed', async () => {
    const g = uuid(5000);
    const leg = (acct, type, amount, group = g) => q(
      `insert into public.transactions (user_id,account_id,kind,type,amount,category,date,transfer_group_id) values ($1,$2,'transfer',$3,$4,'Transfer','2026-03-10',$5)`,
      [A, acct, type, amount, group]);
    await fails(A, leg(BANK, 'expense', 10), /exactly two legs/);
    await fails(A, () => db.transaction(async (t) => {
      await t.query(`insert into public.transactions (user_id,account_id,kind,type,amount,category,date,transfer_group_id) values ($1,$2,'transfer','expense',10,'Transfer','2026-03-10',$3)`, [A, BANK, g]);
      await t.query(`insert into public.transactions (user_id,account_id,kind,type,amount,category,date,transfer_group_id) values ($1,$2,'transfer','income',10,'Transfer','2026-03-10',$3)`, [A, BANK, g]);
    }), /two different accounts/);
    await fails(A, () => db.transaction(async (t) => {
      await t.query(`insert into public.transactions (user_id,account_id,kind,type,amount,category,date,transfer_group_id) values ($1,$2,'transfer','expense',10,'Transfer','2026-03-10',$3)`, [A, BANK, g]);
      await t.query(`insert into public.transactions (user_id,account_id,kind,type,amount,category,date,transfer_group_id) values ($1,$2,'transfer','income',11,'Transfer','2026-03-10',$3)`, [A, WALLET, g]);
    }), /equal amounts/);
    await fails(A, () => db.transaction(async (t) => {
      for (const [acct, type] of [[BANK, 'expense'], [WALLET, 'income'], [CARD, 'income']]) {
        await t.query(`insert into public.transactions (user_id,account_id,kind,type,amount,category,date,transfer_group_id) values ($1,$2,'transfer',$3,10,'Transfer','2026-03-10',$4)`, [A, acct, type, g]);
      }
    }), /exactly two legs/);
    assert.equal((await rows(db, A, 'select 1 from public.transactions where transfer_group_id=$1', [g])).length, 0);
  });

  it('legs cannot be edited alone, but can be edited together; kind and links are immutable', async () => {
    const r = await transfer(A, BANK, WALLET, 1000);
    await fails(A, q('update public.transactions set amount=2000 where id=$1', [r.out_id]), /equal amounts/);
    await db.exec('reset role');
    await guarded(A, () => db.transaction(async (t) => {
      await t.query('update public.transactions set amount=2000 where id=any($1::uuid[])', [[r.out_id, r.in_id]]);
    }));
    assert.equal(Number((await one(db, A, 'select amount from public.transactions where id=$1', [r.in_id])).amount), 2000);
    await fails(A, q(`update public.transactions set kind='expense' where id=$1`, [r.out_id]), /cannot change/);
    await fails(A, q('update public.transactions set transfer_group_id=gen_random_uuid() where id=$1', [r.out_id]), /cannot change/);
    await fails(A, q('update public.transactions set account_id=$2 where id=$1', [r.out_id, WALLET]), /two different accounts/);
  });

  it('voiding removes both legs from balances, is idempotent, and voided rows are frozen (I-15)', async () => {
    const b0 = await balance(A, BANK);
    const r = await transfer(A, BANK, WALLET, 40000);
    assert.equal(await balance(A, BANK), b0 - 40000);
    const k = key();
    const v = await voidTx(A, r.out_id, k);
    assert.equal(v.voided.length, 2);
    assert.deepEqual(await voidTx(A, r.out_id, k), v);
    assert.deepEqual((await voidTx(A, r.in_id)).voided, []);
    assert.equal(await balance(A, BANK), b0);
    await fails(A, q('update public.transactions set amount=1 where id=$1', [r.out_id]), /voided transaction cannot be changed/);
    await fails(A, q(`update public.transactions set status='voided', voided_at=now() where id=$1`, [r.in_id]), /voided transaction cannot be changed/);
  });

  it('one leg cannot be voided on its own', async () => {
    const r = await transfer(A, BANK, WALLET, 41000);
    await fails(A, q(`update public.transactions set status='voided' where id=$1`, [r.out_id]), /posted or voided together/);
  });
});

describe('income, expense, refunds, reversals, adjustments', () => {
  it('records income with a source and rejects sources on anything else', async () => {
    const r = await tx(A, BANK, 'income', 12000000, { category: 'Gaji', source: SALARY });
    assert.equal(r.revision, 1);
    await fails(A, () => tx(A, BANK, 'expense', 10, { source: SALARY }), /only income/);
    await fails(A, q(`update public.transactions set type='expense' where id=$1`, [r.id]), /cannot change/);
  });

  it('validates amounts and dates', async () => {
    for (const a of [0, -1, 10.001, 1e13]) await fails(A, () => tx(A, BANK, 'expense', a), /amount must be positive/);
    await fails(A, () => tx(A, BANK, 'expense', 10, { date: '1980-01-01' }), /date out of range/);
    await fails(A, () => tx(A, BANK, 'expense', 10, { date: '2999-01-01' }), /date out of range/);
    await fails(A, () => tx(A, BANK, 'transfer', 10), /unsupported kind/);
    await fails(A, () => tx(A, BANK, 'adjustment', 10), /direction/);
  });

  it('E2: a refund reduces net expense, is not income, and cannot exceed the original (I-04)', async () => {
    const before = await totals(A);
    const exp = (await tx(A, BANK, 'expense', 300000, { category: 'Food' })).id;
    await tx(A, WALLET, 'refund', 100000, { reverses: exp });
    const after = await totals(A);
    assert.equal(after.expense - before.expense, 200000);
    assert.equal(after.income - before.income, 0);
    await tx(A, WALLET, 'refund', 200000, { reverses: exp });
    assert.equal((await totals(A)).expense - before.expense, 0);
    await fails(A, () => tx(A, WALLET, 'refund', 1, { reverses: exp }), /exceed the original/);
  });

  it('a refund must refer to an existing posted expense, with a link, in the same currency', async () => {
    const inc = (await tx(A, BANK, 'income', 1000, { category: 'Gaji' })).id;
    await fails(A, () => tx(A, BANK, 'refund', 10, { reverses: inc }), /must refer to an expense/);
    await fails(A, () => tx(A, BANK, 'refund', 10), /original transaction is required/);
    await fails(A, () => tx(A, BANK, 'expense', 10, { reverses: inc }), /only refunds and reversals/);
    await fails(A, () => tx(A, BANK, 'refund', 10, { reverses: uuid(9)}), /original transaction not found/);
    const exp = (await tx(A, BANK, 'expense', 5000)).id;
    await fails(A, () => tx(A, USD, 'refund', 10, { reverses: exp }), /original currency/);
    const t = await transfer(A, BANK, WALLET, 50);
    await fails(A, () => tx(A, BANK, 'refund', 10, { reverses: t.out_id }), /must refer to an expense/);
  });

  it('an original with live refunds cannot be voided until they are; a voided original takes no refund', async () => {
    const exp = (await tx(A, BANK, 'expense', 9000)).id;
    const ref = (await tx(A, BANK, 'refund', 4000, { reverses: exp })).id;
    await fails(A, () => voidTx(A, exp), /void the linked refunds/);
    await voidTx(A, ref);
    await voidTx(A, exp);
    await fails(A, () => tx(A, BANK, 'refund', 10, { reverses: exp }), /voided/);
  });

  it('a reversal mirrors the original in the same account and cannot itself be reversed', async () => {
    const exp = (await tx(A, BANK, 'expense', 7000)).id;
    const rev = (await tx(A, BANK, 'reversal', 7000, { reverses: exp })).id;
    const row = await one(db, A, 'select type, category from public.transactions where id=$1', [rev]);
    assert.deepEqual([row.type, row.category], ['income', 'Food']);
    await fails(A, () => tx(A, BANK, 'reversal', 1, { reverses: exp }), /exceed the original/);
    await fails(A, () => tx(A, BANK, 'reversal', 1, { reverses: rev }), /opposite direction/);
    const exp2 = (await tx(A, BANK, 'expense', 100)).id;
    await fails(A, () => tx(A, WALLET, 'reversal', 100, { reverses: exp2 }), /same account/);
  });

  it('reconciliation: a statement balance differing from the computed one yields a difference an adjustment resolves, outside income/expense', async () => {
    const acct = (await guarded(A, q(`insert into public.accounts (user_id,name,type,opening_balance,opening_date) values ($1,'Recon','bank',1000,'2026-01-01') returning id`, [A])))[0].id;
    await tx(A, acct, 'expense', 300, { date: '2026-02-01' });
    await guarded(A, q(`insert into public.balance_snapshots (user_id,account_id,as_of,balance) values ($1,$2,'2026-02-28',650)`, [A, acct]));
    const diff = async () => Number((await one(db, A, `select public.reconciliation_difference($1::uuid,'2026-02-28') as d`, [acct])).d);
    assert.equal(await diff(), -50);
    const before = await totals(A);
    await tx(A, acct, 'adjustment', 50, { date: '2026-02-28', direction: 'outflow' });
    assert.equal(await diff(), 0);
    assert.deepEqual(await totals(A), before);
  });
});

describe('credit cards and balances', () => {
  it('E3: card spending raises the debt, paying it is a transfer, and the expense is counted once', async () => {
    const e0 = (await totals(A)).expense;
    const bank0 = await balance(A, BANK);
    await tx(A, CARD, 'expense', 500000, { category: 'Shopping' });
    assert.equal(await balance(A, CARD), -500000);
    assert.equal(await balance(A, BANK), bank0);
    await transfer(A, BANK, CARD, 500000);
    assert.equal(await balance(A, CARD), 0);
    assert.equal(await balance(A, BANK), bank0 - 500000);
    assert.equal((await totals(A)).expense - e0, 500000);
  });

  it('balances respect the opening date and the as-of date, and match an independent sum (I-03)', async () => {
    const acct = (await guarded(A, q(`insert into public.accounts (user_id,name,type,opening_balance,opening_date) values ($1,'Dates','cash',100,'2026-02-01') returning id`, [A])))[0].id;
    await tx(A, acct, 'income', 50, { date: '2026-02-05', category: 'x' });
    await tx(A, acct, 'expense', 30, { date: '2026-02-10' });
    await tx(A, acct, 'expense', 999, { date: '2026-01-15' }); // before the opening date: ignored
    assert.equal(await balance(A, acct, '2026-02-07'), 150);
    assert.equal(await balance(A, acct, '2026-12-31'), 120);
    const raw = await rows(db, A, `select type, amount::float8 as amount from public.transactions where account_id=$1 and status='posted' and date>='2026-02-01'`, [acct]);
    assert.equal(100 + raw.reduce((s, r) => s + (r.type === 'income' ? r.amount : -r.amount), 0), 120);
    assert.equal(Number((await one(db, A, 'select balance from public.account_balances where id=$1', [acct])).balance), 120);
  });

  it('the balances view shows only the caller\'s non-archived accounts', async () => {
    const mine = await rows(db, A, 'select id from public.account_balances');
    assert.ok(mine.some((r) => r.id === BANK));
    assert.ok(!mine.some((r) => r.id === B_BANK));
  });
});

describe('transaction constraints', () => {
  const acct = (cols) => ('account' in cols ? cols.account : BANK);
  const insert = (cols) => q(
    `insert into public.transactions (user_id,account_id,kind,type,amount,category,date,transfer_group_id,reverses_id,status,voided_at,fx_rate,fx_rate_date,currency)
     values ($1,$2,$3,$4,$5,'x','2026-03-01',$6,$7,$8,$9,$10,$11,$12)`,
    [A, acct(cols), cols.kind ?? 'expense', cols.type ?? 'expense', cols.amount ?? 10, cols.group ?? null, cols.reverses ?? null,
      cols.status ?? 'posted', cols.voidedAt ?? null, cols.fx ?? null, cols.fxDate ?? null, cols.currency ?? 'IDR']);

  const cases = {
    'unknown kind': [{ kind: 'gift' }, /check/],
    'kind without an account': [{ account: null }, /check/],
    'zero amount': [{ amount: 0 }, /check/],
    'a saving-type row bound to an account': [{ type: 'saving' }, /check/],
    'transfer without a group': [{ kind: 'transfer' }, /check/],
    'a group on a non-transfer': [{ group: uuid(1) }, /check/],
    'refund without a link': [{ kind: 'refund', type: 'income' }, /check/],
    'voided without a timestamp': [{ status: 'voided' }, /check/],
    'a timestamp on a posted row': [{ voidedAt: '2026-03-01' }, /check/],
    'half an exchange rate': [{ fx: 1.5 }, /check/],
    'a zero exchange rate': [{ fx: 0, fxDate: '2026-03-01' }, /check/],
    'lower-case currency': [{ currency: 'idr' }, /check|account currency/],
    'a currency different from the account\'s': [{ currency: 'USD' }, /account currency/],
    'unknown status': [{ status: 'archived' }, /check/],
  };
  for (const [name, [cols, re]] of Object.entries(cases)) {
    it(`refuses ${name}`, async () => {
      await fails(A, insert(cols), re);
    });
  }
});

describe('audit trail (data model §9)', () => {
  it('records creation, edits and voiding with normalized values only', async () => {
    const id = (await tx(A, BANK, 'expense', 1000, { note: 'SECRET NOTE TEXT', category: 'Food' })).id;
    await guarded(A, q(`update public.transactions set amount=1500, category='Dining' where id=$1`, [id]));
    await voidTx(A, id);
    const log = await rows(db, A, 'select action, revision, detail from public.audit_logs where entity_id=$1 order by id', [id]);
    assert.deepEqual(log.map((l) => l.action), ['created', 'updated', 'voided']);
    assert.deepEqual(log[1].detail.amount, [1000, 1500]);
    assert.deepEqual(log[1].detail.category, ['Food', 'Dining']);
    assert.equal(JSON.stringify(log).includes('SECRET NOTE TEXT'), false);
  });
});

describe('import traceability (I-17, I-20)', () => {
  it('one transaction per imported record, and the record must belong to the same user', async () => {
    const job = (await guarded(A, q(`insert into public.import_jobs (user_id,source_kind,parser_id,parser_version,file_sha256) values ($1,'csv','demo','1',repeat('c',64)) returning id`, [A])))[0].id;
    const rec = (await guarded(A, q(`insert into public.imported_records (user_id,import_job_id,row_number,row_hash,normalized) values ($1,$2,1,repeat('d',64),'{"amount":100}') returning id`, [A, job])))[0].id;
    const make = (user, acct) => q(`insert into public.transactions (user_id,account_id,kind,type,amount,category,date,import_record_id) values ($1,$2,'expense','expense',100,'x','2026-03-01',$3)`, [user, acct, rec]);
    await guarded(A, make(A, BANK));
    await fails(A, make(A, BANK), /duplicate key|unique/);
    await fails(B, make(B, B_BANK), /foreign key|duplicate key/);
    await fails(A, q(`insert into public.imported_records (user_id,import_job_id,row_number,row_hash) values ($1,$2,1,repeat('e',64))`, [A, job]), /duplicate key|unique/);
    await fails(A, q(`insert into public.imported_records (user_id,import_job_id,row_number,row_hash) values ($1,$2,2,'not-a-hash')`, [A, job]), /check/);
    await fails(A, q(`insert into public.imported_records (user_id,import_job_id,row_number,row_hash,normalized) values ($1,$2,3,repeat('f',64),$3)`, [A, job, JSON.stringify({ x: 'y'.repeat(9000) })]), /check/);
  });
});

describe('account deletion', () => {
  it('removes all of a user\'s data, including transfer pairs and audit rows, and leaves other users untouched', async () => {
    const d = await newDatabase();
    await d.exec(fixture);
    await as(d, A, async () => {
      await d.query(`select public.create_transfer($1::uuid,$2::uuid,$3::uuid,100,'2026-03-10'::date) `, [uuid(1), BANK, WALLET]);
      const e = (await d.query(`select public.create_transaction($1::uuid,$2::uuid,'expense',50,'2026-03-10'::date,'Food') as r`, [uuid(2), BANK])).rows[0].r;
      await d.query(`select public.create_transaction($1::uuid,$2::uuid,'refund',20,'2026-03-10'::date,null,null,null,$3::uuid) `, [uuid(3), BANK, e.id]);
    });
    await as(d, B, () => d.query(`select public.create_transaction($1::uuid,$2::uuid,'expense',70,'2026-03-10'::date,'Food')`, [uuid(4), B_BANK]));
    await d.exec(`delete from auth.users where id='${A}'`);
    for (const t of ['accounts', 'transactions', 'audit_logs', 'idempotency_keys', 'income_sources']) {
      assert.equal((await d.query(`select count(*)::int as c from public.${t} where user_id='${A}'`)).rows[0].c, 0, t);
    }
    assert.equal((await d.query(`select count(*)::int as c from public.transactions where user_id='${B}'`)).rows[0].c, 1);
    assert.equal((await d.query(`select count(*)::int as c from public.accounts where user_id='${B}'`)).rows[0].c, 1);
  });
});

describe('maintenance', () => {
  it('expires old idempotency keys (service role only)', async () => {
    await tx(A, BANK, 'expense', 1);
    await db.exec(`update public.idempotency_keys set created_at = now() - interval '10 days'`);
    await db.exec('set role service_role');
    const n = (await db.query('select public.purge_old_idempotency_keys() as n')).rows[0].n;
    await db.exec('reset role');
    assert.ok(n >= 1);
    assert.equal((await db.query('select count(*)::int as c from public.idempotency_keys where created_at < now() - interval \'7 days\'')).rows[0].c, 0);
  });
});
