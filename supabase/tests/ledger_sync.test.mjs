// Runs the real migration against a throw-away, in-memory Postgres (PGlite). It never connects to a
// Supabase project. Supabase-specific pieces the migration depends on (the auth schema, auth.uid(),
// and the anon/authenticated roles) are recreated here as minimal stand-ins.
import { PGlite } from '@electric-sql/pglite';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { before, describe, it } from 'node:test';

const MIGRATION = new URL('../migrations/20261013000000_ledger_sync.sql', import.meta.url);
const A = '00000000-0000-0000-0000-00000000000a';
const B = '00000000-0000-0000-0000-00000000000b';

const uuid = (n) => `10000000-0000-0000-0000-${String(n).padStart(12, '0')}`;
const op = (n, over = {}) => ({
  op_id: uuid(1000 + n),
  tx_id: uuid(n),
  revision: 1,
  direction: 'DEBIT',
  kind: 'PAYMENT',
  amount_minor: 10000,
  currency: 'IDR',
  merchant: 'Toko Contoh',
  occurred_on: '2023-11-14',
  pocket_id: 'pocket-1',
  related_tx_id: null,
  category: 'bank',
  origin: 'capture',
  status: 'active',
  ...over,
});

let db;

async function as(user, fn) {
  await db.exec('reset role');
  await db.query("select set_config('request.jwt.claim.sub', $1, false)", [user ?? '']);
  await db.exec(user ? 'set role authenticated' : 'set role anon');
  try {
    return await fn();
  } finally {
    await db.exec('reset role');
  }
}
const sync = (user, ops) => as(user, async () => (await db.query('select * from public.sync_ledger_batch($1::jsonb)', [JSON.stringify(ops)])).rows);
const results = (rows) => rows.map((r) => r.out_result);
const rowsOf = (user, sql, params = []) => as(user, async () => (await db.query(sql, params)).rows);

before(async () => {
  db = new PGlite();
  await db.exec(`
    create role anon nologin; create role authenticated nologin; create role service_role nologin;
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable
      as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    grant usage on schema auth to anon, authenticated;
    grant execute on function auth.uid() to anon, authenticated;
    grant usage on schema public to anon, authenticated;
    insert into auth.users values ('${A}'), ('${B}');
  `);
  await db.exec(readFileSync(MIGRATION, 'utf8'));
});

describe('migration', () => {
  it('can be applied a second time without error or data loss', async () => {
    await sync(A, [op(900)]);
    await db.exec(readFileSync(MIGRATION, 'utf8'));
    const rows = await rowsOf(A, 'select id from public.ledger_transactions where id = $1', [uuid(900)]);
    assert.equal(rows.length, 1);
  });

  it('leaves the existing public.transactions table alone (it is not even referenced)', () => {
    const sql = readFileSync(MIGRATION, 'utf8').replace(/--.*$/gm, '');
    assert.doesNotMatch(sql, /public\.transactions\b/);
  });

  it('never uses the service role or security definer', () => {
    const sql = readFileSync(MIGRATION, 'utf8').replace(/--.*$/gm, '');
    assert.doesNotMatch(sql, /service_role/i);
    assert.doesNotMatch(sql, /security\s+definer/i);
  });
});

describe('row level security', () => {
  it('is enabled on both tables', async () => {
    const { rows } = await db.query(
      "select relname, relrowsecurity from pg_class where relname in ('ledger_transactions','ledger_sync_ops') order by relname",
    );
    assert.deepEqual(rows.map((r) => [r.relname, r.relrowsecurity]), [['ledger_sync_ops', true], ['ledger_transactions', true]]);
  });

  it('gives anon no access to tables or functions', async () => {
    await assert.rejects(rowsOf(null, 'select * from public.ledger_transactions'), /permission denied/);
    await assert.rejects(rowsOf(null, 'select * from public.ledger_sync_ops'), /permission denied/);
    await assert.rejects(as(null, () => db.query("insert into public.ledger_sync_ops values ($1,$2,$3,1,'applied')", [A, uuid(1), uuid(2)])), /permission denied/);
    await assert.rejects(sync(null, [op(1)]), /permission denied/);
    await assert.rejects(as(null, () => db.query('select public.purge_my_ledger()')), /permission denied/);
  });

  it('shows each user only their own rows', async () => {
    await sync(A, [op(10)]);
    await sync(B, [op(11)]);
    assert.deepEqual((await rowsOf(A, 'select id from public.ledger_transactions where id in ($1,$2) order by id', [uuid(10), uuid(11)])).map((r) => r.id), [uuid(10)]);
    assert.deepEqual((await rowsOf(B, 'select id from public.ledger_transactions where id in ($1,$2) order by id', [uuid(10), uuid(11)])).map((r) => r.id), [uuid(11)]);
    assert.equal((await rowsOf(B, 'select * from public.ledger_sync_ops where tx_id = $1', [uuid(10)])).length, 0);
  });

  it('refuses a direct insert on behalf of another user', async () => {
    await assert.rejects(
      as(B, () => db.query(
        `insert into public.ledger_transactions (id,user_id,direction,kind,amount_minor,currency,occurred_on,pocket_id,category,origin,status,revision)
         values ($1,$2,'DEBIT','PAYMENT',100,'IDR','2023-01-01','p','bank','capture','active',1)`, [uuid(20), A])),
      /row-level security/,
    );
  });

  it('lets a user neither update nor delete another user\'s rows', async () => {
    await sync(A, [op(30)]);
    const upd = await as(B, () => db.query('update public.ledger_transactions set amount_minor = 1 where id = $1', [uuid(30)]));
    const del = await as(B, () => db.query('delete from public.ledger_transactions where id = $1', [uuid(30)]));
    assert.equal(upd.affectedRows, 0);
    assert.equal(del.affectedRows, 0);
    assert.equal((await rowsOf(A, 'select amount_minor from public.ledger_transactions where id = $1', [uuid(30)]))[0].amount_minor, 10000);
  });

  it('cannot hand a row to another user through an update', async () => {
    await sync(A, [op(31)]);
    await assert.rejects(as(A, () => db.query('update public.ledger_transactions set user_id = $1 where id = $2', [B, uuid(31)])), /row-level security/);
  });
});

describe('sync_ledger_batch', () => {
  it('rejects an unauthenticated caller (no user in the session)', async () => {
    await db.exec('reset role');
    await db.query("select set_config('request.jwt.claim.sub', '', false)");
    await db.exec('set role authenticated');
    try {
      await assert.rejects(db.query('select * from public.sync_ledger_batch($1::jsonb)', [JSON.stringify([op(40)])]), /not authenticated/);
    } finally {
      await db.exec('reset role');
    }
  });

  it('applies a new operation and answers duplicate when it is sent again', async () => {
    assert.deepEqual(results(await sync(A, [op(50)])), ['applied']);
    assert.deepEqual(results(await sync(A, [op(50)])), ['duplicate']);
    assert.equal((await rowsOf(A, 'select * from public.ledger_transactions where id = $1', [uuid(50)])).length, 1);
    assert.equal((await rowsOf(A, 'select * from public.ledger_sync_ops where tx_id = $1', [uuid(50)])).length, 1);
  });

  it('is idempotent inside one batch that repeats an operation', async () => {
    const o = op(51);
    assert.deepEqual(results(await sync(A, [o, o])), ['applied', 'duplicate']);
  });

  it('applies a higher revision, ignores a lower one as stale, and ignores an equal edit', async () => {
    await sync(A, [op(60, { revision: 1 })]);
    assert.deepEqual(results(await sync(A, [{ ...op(60, { revision: 3, amount_minor: 30000 }), op_id: uuid(2060) }])), ['applied']);
    assert.deepEqual(results(await sync(A, [{ ...op(60, { revision: 2, amount_minor: 20000 }), op_id: uuid(2061) }])), ['stale']);
    assert.deepEqual(results(await sync(A, [{ ...op(60, { revision: 3, amount_minor: 99999 }), op_id: uuid(2062) }])), ['stale']);
    const row = (await rowsOf(A, 'select amount_minor, revision from public.ledger_transactions where id = $1', [uuid(60)]))[0];
    assert.deepEqual([Number(row.amount_minor), Number(row.revision)], [30000, 3]);
  });

  it('lets a delete win over an edit at the same revision, and keeps it deleted', async () => {
    await sync(A, [op(70, { revision: 1 })]);
    assert.deepEqual(results(await sync(A, [{ ...op(70, { revision: 1, status: 'deleted' }), op_id: uuid(2070) }])), ['applied']);
    assert.deepEqual(results(await sync(A, [{ ...op(70, { revision: 1, status: 'active', amount_minor: 5 }), op_id: uuid(2071) }])), ['stale']);
    assert.equal((await rowsOf(A, 'select status from public.ledger_transactions where id = $1', [uuid(70)]))[0].status, 'deleted');
  });

  it('rejects an invalid operation but still applies the valid ones in the same batch', async () => {
    const batch = [op(80), op(81, { amount_minor: 0 }), op(82, { currency: 'idr' }), op(83, { direction: 'SIDEWAYS' }),
      op(84, { kind: 'REFUND', related_tx_id: null }), op(85, { occurred_on: 'not-a-date' }), op(86, { merchant: 'x'.repeat(61) }), op(87)];
    assert.deepEqual(results(await sync(A, batch)), ['applied', 'rejected', 'rejected', 'rejected', 'rejected', 'rejected', 'rejected', 'applied']);
    const ids = (await rowsOf(A, 'select id from public.ledger_transactions where id = any($1::uuid[]) order by id', [[80, 81, 82, 83, 84, 85, 86, 87].map(uuid)])).map((r) => r.id);
    assert.deepEqual(ids, [uuid(80), uuid(87)]);
  });

  it('does not record a rejected operation, so a corrected resend can still be applied', async () => {
    assert.deepEqual(results(await sync(A, [op(90, { amount_minor: -1 })])), ['rejected']);
    assert.deepEqual(results(await sync(A, [op(90)])), ['applied']);
  });

  it('cannot be used to take over another user\'s transaction id', async () => {
    await sync(A, [op(100, { amount_minor: 111 })]);
    assert.deepEqual(results(await sync(B, [{ ...op(100, { amount_minor: 222, revision: 9 }), op_id: uuid(3100) }])), ['rejected']);
    assert.equal((await rowsOf(A, 'select amount_minor from public.ledger_transactions where id = $1', [uuid(100)]))[0].amount_minor, 111);
    assert.equal((await rowsOf(B, 'select * from public.ledger_transactions where id = $1', [uuid(100)])).length, 0);
  });

  it('takes the owner from the session, never from the payload', async () => {
    await sync(A, [{ ...op(110), user_id: B }]);
    assert.equal((await rowsOf(A, 'select * from public.ledger_transactions where id = $1', [uuid(110)])).length, 1);
    assert.equal((await rowsOf(B, 'select * from public.ledger_transactions where id = $1', [uuid(110)])).length, 0);
  });

  it('refuses malformed input and oversized batches', async () => {
    await assert.rejects(as(A, () => db.query("select * from public.sync_ledger_batch('{}'::jsonb)")), /ops must be an array/);
    await assert.rejects(sync(A, Array.from({ length: 201 }, (_, i) => op(5000 + i))), /too many operations/);
    assert.equal((await sync(A, Array.from({ length: 200 }, (_, i) => op(6000 + i)))).length, 200);
  });

  it('accepts a linked refund and refuses an unlinked one', async () => {
    await sync(A, [op(120)]);
    assert.deepEqual(results(await sync(A, [op(121, { kind: 'REFUND', direction: 'CREDIT', related_tx_id: uuid(120) })])), ['applied']);
    assert.deepEqual(results(await sync(A, [op(122, { kind: 'REFUND', direction: 'CREDIT' })])), ['rejected']);
  });
});

describe('purge_my_ledger', () => {
  it('removes only the caller\'s cloud copy', async () => {
    await sync(A, [op(130)]);
    await sync(B, [op(131)]);
    const removed = (await as(A, () => db.query('select public.purge_my_ledger() as n'))).rows[0].n;
    assert.ok(removed >= 1);
    assert.equal((await rowsOf(A, 'select * from public.ledger_transactions')).length, 0);
    assert.equal((await rowsOf(A, 'select * from public.ledger_sync_ops')).length, 0);
    assert.ok((await rowsOf(B, 'select * from public.ledger_transactions')).length >= 1);
  });
});
