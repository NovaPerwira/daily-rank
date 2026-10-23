// API contract tests against the real SQL: the shared validation vectors (API/contract_vectors.json) must give the
// same verdicts here as in the Dart client tests, and every error must carry its stable code (DETAIL).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { before, describe, it } from 'node:test';
import { A, B, as, newDatabase, sqlText, uuid } from './harness.mjs';

const vectors = JSON.parse(readFileSync(new URL('../../API/contract_vectors.json', import.meta.url), 'utf8'));
const fixture = readFileSync(new URL('./fixtures/core_demo.sql', import.meta.url), 'utf8');
const BANK = 'a0000000-0000-0000-0000-000000000001';
const WALLET = 'a0000000-0000-0000-0000-000000000002';
const B_BANK = 'b0000000-0000-0000-0000-000000000001';

let db;
let n = 9000;
const key = () => uuid(++n);

async function call(user, sql, params) {
  return as(db, user, async () => {
    try {
      return (await db.query(sql, params)).rows[0];
    } catch (e) {
      await db.exec('rollback').catch(() => {});
      throw e;
    }
  });
}
const create = (user, account, kind, amount, date = '2026-03-10', over = {}) =>
  call(user, 'select public.create_transaction($1::uuid,$2::uuid,$3,$4::numeric,$5::date,$6,null,null,$7::uuid,$8) as r',
    [over.key ?? key(), account, kind, amount, date, 'Food', over.reverses ?? null, over.direction ?? null]);
const code = (c) => (e) => e.detail === c || assert.fail(`expected ${c} but got ${e.detail} (${e.message})`);

before(async () => {
  db = await newDatabase();
  await db.exec(fixture);
});

describe('shared vectors: the server verdicts equal the client verdicts', () => {
  it('amount', async () => {
    for (const v of vectors.amount) {
      if (v.valid) await create(A, BANK, 'expense', v.input);
      else await assert.rejects(create(A, BANK, 'expense', v.input), code('E_AMOUNT_INVALID'), `amount "${v.input}"`);
    }
  });

  it('date', async () => {
    const today = (await db.query('select current_date::text as d')).rows[0].d;
    const shift = (days) => (days === 0 ? today : new Date(Date.parse(today) + days * 86400000).toISOString().slice(0, 10));
    for (const v of vectors.date) {
      const input = v.input === 'TODAY' ? shift(0) : v.input.startsWith('TODAY+') ? shift(Number(v.input.slice(6))) : v.input;
      if (v.valid) await create(A, BANK, 'expense', '1', input);
      else await assert.rejects(create(A, BANK, 'expense', '1', input), code('E_DATE_OUT_OF_RANGE'), `date "${v.input}"`);
    }
  });

  it('kind', async () => {
    for (const v of vectors.kind) {
      if (v.valid) await create(A, BANK, v.input, '1');
      else await assert.rejects(create(A, BANK, v.input, '1'), code('E_KIND_UNSUPPORTED'), `kind "${v.input}"`);
    }
  });
});

describe('every failure carries a stable code', () => {
  it('the migration has a detail code on every raise', () => {
    const lines = ['migrations/20261014000000_core_accounts_ledger.sql', 'migrations/20261015000000_accounts_opening_and_upload.sql']
      .flatMap((f) => sqlText(f).split('\n'))
      .filter((l) => l.includes('raise exception'));
    assert.ok(lines.length >= 40);
    for (const l of lines) assert.match(l, /detail = 'E_[A-Z_]+'/, l.trim());
  });

  it('unauthenticated', async () => {
    await assert.rejects(call(null, 'select public.create_transaction($1::uuid,$2::uuid,$3,$4::numeric,$5::date) as r', [key(), BANK, 'expense', '1', '2026-03-10']), (e) => /permission denied/.test(e.message));
    await db.exec('reset role');
    await db.query("select set_config('request.jwt.claim.sub', '', false)");
    await db.exec('set role authenticated');
    try {
      await assert.rejects(db.query('select public.create_transaction($1::uuid,$2::uuid,$3,$4::numeric,$5::date)', [key(), BANK, 'expense', '1', '2026-03-10']), code('E_UNAUTHENTICATED'));
    } finally {
      await db.exec('reset role');
    }
  });

  it('lookups and links', async () => {
    await assert.rejects(create(B, BANK, 'expense', '1'), code('E_ACCOUNT_NOT_FOUND'));
    await assert.rejects(create(A, BANK, 'refund', '1'), code('E_ORIGINAL_REQUIRED'));
    await assert.rejects(create(A, BANK, 'refund', '1', '2026-03-10', { reverses: uuid(1) }), code('E_ORIGINAL_NOT_FOUND'));
    await assert.rejects(create(A, BANK, 'expense', '1', '2026-03-10', { reverses: uuid(1) }), code('E_LINK_NOT_ALLOWED'));
    await assert.rejects(create(A, BANK, 'adjustment', '1'), code('E_DIRECTION_REQUIRED'));
    await assert.rejects(call(A, 'select public.void_transaction($1::uuid,$2::uuid)', [key(), uuid(2)]), code('E_TRANSACTION_NOT_FOUND'));
  });

  it('idempotency', async () => {
    const k = key();
    await create(A, BANK, 'expense', '5', '2026-03-10', { key: k });
    await assert.rejects(create(A, BANK, 'expense', '6', '2026-03-10', { key: k }), code('E_KEY_REUSED'));
    await assert.rejects(call(A, 'select public.create_transaction(null,$1::uuid,$2,$3::numeric,$4::date)', [BANK, 'expense', '1', '2026-03-10']), code('E_KEY_REQUIRED'));
  });

  it('transfers', async () => {
    const t = (from, to, amount, extra = [null, null, null, null]) =>
      call(A, 'select public.create_transfer($1::uuid,$2::uuid,$3::uuid,$4::numeric,$5::date,null,$6::numeric,$7::numeric,$8::date,$9)', [key(), from, to, amount, '2026-03-10', ...extra]);
    await assert.rejects(t(BANK, BANK, '1'), code('E_TRANSFER_SAME_ACCOUNT'));
    await assert.rejects(t(BANK, uuid(3), '1'), code('E_DEST_ACCOUNT_NOT_FOUND'));
    await assert.rejects(t(uuid(3), BANK, '1'), code('E_SOURCE_ACCOUNT_NOT_FOUND'));
    await assert.rejects(t(BANK, 'a0000000-0000-0000-0000-000000000004', '1'), code('E_TRANSFER_SCOPE'));
    await assert.rejects(t(BANK, WALLET, '1', ['2', null, null, null]), code('E_TRANSFER_AMOUNT_MISMATCH'));
    await assert.rejects(t(BANK, 'a0000000-0000-0000-0000-000000000005', '1'), code('E_FX_REQUIRED'));
    await assert.rejects(t(BANK, WALLET, '0'), code('E_AMOUNT_INVALID'));
  });

  it('rules enforced at commit by triggers', async () => {
    const exp = (await create(A, BANK, 'expense', '100')).r.id;
    await create(A, BANK, 'refund', '60', '2026-03-10', { reverses: exp });
    await assert.rejects(create(A, BANK, 'refund', '60', '2026-03-10', { reverses: exp }), code('E_REFUND_EXCEEDS_ORIGINAL'));
    const inc = (await create(A, BANK, 'income', '10')).r.id;
    await assert.rejects(create(A, BANK, 'refund', '1', '2026-03-10', { reverses: inc }), code('E_REFUND_TARGET_INVALID'));
    await assert.rejects(call(A, 'select public.void_transaction($1::uuid,$2::uuid)', [key(), exp]), code('E_VOID_BLOCKED_BY_LINKS'));
    await assert.rejects(create(A, WALLET, 'reversal', '1', '2026-03-10', { reverses: exp }), code('E_REVERSAL_INVALID'));
    await assert.rejects(call(A, `update public.transactions set kind='income' where id=$1`, [exp]), code('E_IMMUTABLE'));
    const row = (await call(A, 'select public.create_transaction($1::uuid,$2::uuid,$3,$4::numeric,$5::date) as r', [key(), BANK, 'expense', '7', '2026-03-10'])).r.id;
    await call(A, 'select public.void_transaction($1::uuid,$2::uuid)', [key(), row]);
    await assert.rejects(call(A, 'update public.transactions set amount=9 where id=$1', [row]), code('E_VOIDED_IMMUTABLE'));
    await assert.rejects(call(A, `insert into public.transactions (user_id,account_id,kind,type,amount,category,date,currency) values ($1,$2,'expense','expense',1,'x','2026-03-10','USD')`, [A, BANK]), code('E_CURRENCY_MISMATCH'));
  });

  it('account lock', async () => {
    await assert.rejects(call(A, `update public.accounts set type='ewallet' where id=$1`, [BANK]), code('E_ACCOUNT_LOCKED'));
  });

  it('a user cannot learn anything about another user\'s ids from the code', async () => {
    const mine = (await create(A, BANK, 'expense', '3')).r.id;
    const asB = await create(B, B_BANK, 'refund', '1', '2026-03-10', { reverses: mine }).catch((e) => e);
    const missing = await create(B, B_BANK, 'refund', '1', '2026-03-10', { reverses: uuid(77) }).catch((e) => e);
    assert.equal(asB.detail, missing.detail); // "not found" looks identical for a foreign id and a missing id
  });
});
