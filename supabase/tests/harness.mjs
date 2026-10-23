// Shared harness: a disposable in-memory Postgres (PGlite) with minimal stand-ins for the Supabase pieces the
// migrations depend on (auth schema + auth.uid(), anon/authenticated roles, storage tables, realtime publication),
// then the REAL repository SQL applied in order. It never connects to a Supabase project.
import { PGlite } from '@electric-sql/pglite';
import { readFileSync, readdirSync } from 'node:fs';

const ROOT = new URL('../', import.meta.url);
export const A = '00000000-0000-0000-0000-00000000000a';
export const B = '00000000-0000-0000-0000-00000000000b';

export const sqlText = (relative) => readFileSync(new URL(relative, ROOT), 'utf8');
export const migrationFiles = () => readdirSync(new URL('migrations/', ROOT)).sort();

export async function newDatabase({ upTo = null } = {}) {
  const db = new PGlite();
  await db.exec(`
    create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable
      as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    create schema storage;
    create table storage.buckets (id text primary key, name text, public boolean);
    create table storage.objects (bucket_id text, name text);
    create function storage.foldername(n text) returns text[] language sql immutable as $$ select string_to_array(n, '/') $$;
    create publication supabase_realtime;
    grant usage on schema auth, public to anon, authenticated;
    grant execute on function auth.uid() to anon, authenticated;
    alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
    alter default privileges in schema public grant all on sequences to anon, authenticated;
    insert into auth.users values ('${A}'), ('${B}');
  `);
  await db.exec(sqlText('migrations.sql'));
  for (const f of migrationFiles()) {
    if (upTo && f > upTo) break;
    await db.exec(sqlText(`migrations/${f}`));
  }
  return db;
}

// Run `fn` as an authenticated user (or anon when user is null). Always resets the role.
export async function as(db, user, fn) {
  await db.exec('reset role');
  await db.query("select set_config('request.jwt.claim.sub', $1, false)", [user ?? '']);
  await db.exec(user ? 'set role authenticated' : 'set role anon');
  try {
    return await fn();
  } finally {
    await db.exec('reset role');
  }
}

export const rows = async (db, user, sql, params = []) => as(db, user, async () => (await db.query(sql, params)).rows);
export const one = async (db, user, sql, params = []) => (await rows(db, user, sql, params))[0];
export const uuid = (n) => `20000000-0000-0000-0000-${String(n).padStart(12, '0')}`;
