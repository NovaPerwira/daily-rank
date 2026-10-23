-- DEMO / TEST FIXTURE ONLY. Fictional users and numbers. Never load this into a real project.
-- Loaded by supabase/tests/*.test.mjs into a disposable in-memory Postgres.
--
-- Two users (A, B) with fixed ids so tests can assert isolation. Opening balances match the worked examples
-- in architecture/financial-data-model.md (E1: bank 10,000,000 IDR).

insert into public.accounts (id, user_id, name, type, scope, currency, opening_balance, opening_date, is_liquid, is_investable) values
  ('a0000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000a', 'DEMO Bank',     'bank',    'personal', 'IDR', 10000000, date '2026-01-01', true,  false),
  ('a0000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000000a', 'DEMO E-wallet', 'ewallet', 'personal', 'IDR', 0,        date '2026-01-01', true,  false),
  ('a0000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-00000000000a', 'DEMO Card',     'credit',  'personal', 'IDR', 0,        date '2026-01-01', false, false),
  ('a0000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-00000000000a', 'DEMO Broker',   'trading', 'trading',  'IDR', 0,        date '2026-01-01', false, false),
  ('a0000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-00000000000a', 'DEMO USD',      'bank',    'personal', 'USD', 1000,     date '2026-01-01', true,  false),
  ('b0000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', 'DEMO B Bank',   'bank',    'personal', 'IDR', 2000000,  date '2026-01-01', true,  false);

insert into public.income_sources (id, user_id, name, kind, continues_without_work) values
  ('c0000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000a', 'DEMO Salary',     'salary',  false),
  ('c0000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000000a', 'DEMO Rental',     'other',   true),
  ('d0000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', 'DEMO B Freelance', 'freelance', false);
