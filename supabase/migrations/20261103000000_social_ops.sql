-- Social layer, operations: the weekly league settle on a schedule, moderation for the team, official budget templates,
-- the weekly group challenge and a curated Q&A (Tanya jawab). Builds on 20261102000000_social.sql.
-- Not applied to any Supabase project. Rollback: supabase/rollbacks/20261103000000_social_ops.down.sql

begin;

-- ── Weekly league settle, scheduled ───────────────────────────────────────────────────────────────────
-- Monday 00:05 in Asia/Jakarta is Sunday 17:05 UTC, and pg_cron runs in UTC. At that moment social_week_start() is the
-- new Monday, so "- 7" is the week that just ended. Safe to run twice. Where pg_cron is not available (a local test
-- database) the schedule is skipped with a notice and league_settle can be called by hand with the service role.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('daily-rank-league-settle', '5 17 * * 0',
      $cmd$select public.league_settle(public.social_week_start() - 7)$cmd$);
  else
    raise notice 'pg_cron is not available: schedule public.league_settle(social_week_start() - 7) yourself, weekly';
  end if;
end;
$$;

-- ── Official templates and moderation ─────────────────────────────────────────────────────────────────
alter table public.budget_templates alter column author_id drop not null;
alter table public.budget_templates add column official boolean not null default false;
alter table public.budget_templates
  add constraint budget_templates_official_author check (official = (author_id is null));

-- The listing now says which templates come from the team.
drop function if exists public.template_list(int, timestamptz);
create function public.template_list(p_limit int default 30, p_before timestamptz default null)
returns table (template_id uuid, title text, description text, payload jsonb, display_name text,
               uses_count int, posted_at timestamptz, is_mine boolean, official boolean)
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.social_uid();
begin
  return query
    select t.id, t.title, t.description, t.payload,
           case when t.official then 'Daily Rank' else public.social_alias(t.author_id) end,
           t.uses_count, t.created_at, coalesce(t.author_id = u, false), t.official
      from public.budget_templates t
     where not t.hidden and (p_before is null or t.created_at < p_before)
     order by t.official desc, t.created_at desc, t.id
     limit least(greatest(coalesce(p_limit, 30), 1), 50);
end;
$$;

-- Team-only functions (service role). Never callable from the app.
create or replace function public.admin_publish_official_template(p_title text, p_description text, p_payload jsonb)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare t text := btrim(p_title); d text := coalesce(btrim(p_description), ''); v_id uuid;
begin
  if char_length(t) not between 3 and 60 or char_length(d) > 280 or not public.template_payload_ok(p_payload) then
    perform public.social_fail('E_TEMPLATE_INVALID', 'title 3-60, description up to 280, categories only');
  end if;
  insert into public.budget_templates (author_id, official, title, description, payload)
    values (null, true, t, d, p_payload) returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.admin_hide_post(p_post uuid, p_hidden boolean default true) returns boolean
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  update public.community_posts x set hidden = p_hidden where x.id = p_post;
  get diagnostics n = row_count;
  return n > 0;
end;
$$;

create or replace function public.admin_hide_template(p_id uuid, p_hidden boolean default true) returns boolean
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  update public.budget_templates t set hidden = p_hidden where t.id = p_id;
  get diagnostics n = row_count;
  return n > 0;
end;
$$;

-- Posts that were reported, most reported first: what the team reviews.
create or replace function public.admin_open_reports(p_limit int default 50)
returns table (post_id uuid, group_id uuid, body text, report_count int, hidden boolean, last_report timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.id, p.group_id, p.body, count(r.reporter_id)::int, p.hidden, max(r.created_at)
    from public.community_posts p join public.community_reports r on r.post_id = p.id
   group by p.id
   order by 4 desc, 6 desc
   limit least(greatest(coalesce(p_limit, 50), 1), 200)
$$;

-- ── Weekly group challenge ────────────────────────────────────────────────────────────────────────────
-- "Everyone closes the day": the number of days this week on which every current member closed. Progress only; it
-- pays nothing, so it cannot be farmed.
create or replace function public.community_challenge(p_group uuid)
returns table (target int, days_all_closed int, days_so_far int)
language plpgsql stable security definer set search_path = '' as $$
declare
  u uuid := public.social_uid();
  v_today date := public.social_today();
  v_week date := public.social_week_start(public.social_today());
begin
  if not exists (select 1 from public.community_members m where m.group_id = p_group and m.user_id = u) then
    perform public.social_fail('E_NOT_MEMBER', 'join the group first');
  end if;
  return query
    select 5,
           case when (select count(*) from public.community_members m where m.group_id = p_group) < 2 then 0
                else (select count(*)::int from generate_series(v_week, v_today, interval '1 day') d
                       where not exists (
                         select 1 from public.community_members m
                          where m.group_id = p_group
                            and not exists (select 1 from public.financial_check_ins c
                                             where c.user_id = m.user_id and c.day = d::date)))
           end,
           (v_today - v_week + 1);
end;
$$;

-- ── Curated Q&A ───────────────────────────────────────────────────────────────────────────────────────
-- Short answers written by the team, not a forum: an open forum invites investment pitches. Edited by the team in the
-- database; the app only reads published entries.
create table public.faq_entries (
  id         uuid primary key default gen_random_uuid(),
  category   text not null check (category in ('dana_darurat', 'utang', 'privasi', 'umum')),
  question   text not null check (char_length(question) between 5 and 200),
  answer     text not null check (char_length(answer) between 5 and 1500),
  position   int not null default 0,
  published  boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index faq_entries_category_idx on public.faq_entries (category, position);
alter table public.faq_entries enable row level security;
revoke all on table public.faq_entries from public, anon, authenticated;

create or replace function public.faq_list(p_category text default null, p_query text default null)
returns table (faq_id uuid, category text, question text, answer text)
language plpgsql stable security definer set search_path = '' as $$
declare q text := nullif(lower(btrim(p_query)), '');
begin
  perform public.social_uid();
  return query
    select f.id, f.category, f.question, f.answer
      from public.faq_entries f
     where f.published
       and (p_category is null or f.category = p_category)
       and (q is null or strpos(lower(f.question), q) > 0 or strpos(lower(f.answer), q) > 0)
     order by f.position, f.created_at, f.id
     limit 100;
end;
$$;

insert into public.faq_entries (category, question, answer, position) values
  ('dana_darurat', 'Berapa dana darurat yang cukup?',
   'Umumnya 3 sampai 6 bulan pengeluaran esensial. Ini edukasi umum; sesuaikan dengan kondisimu.', 10),
  ('umum', 'Apa beda Tercatat dan Perkiraan?',
   'Tercatat berasal dari catatan nyata. Perkiraan dihitung dari asumsi dan selalu diberi label Perkiraan.', 20),
  ('privasi', 'Apakah teks notifikasi saya disimpan?',
   'Tidak. Teks notifikasi tidak dicatat, tidak diunggah, dan tidak disimpan. Yang dicatat hanya jumlah, tanggal, dan jenis transaksinya.', 30),
  ('umum', 'Streak putus, apa yang terjadi?',
   'Total hari tertutupmu tidak pernah berkurang. Satu hari terlewat dalam sebulan dimaafkan oleh pembeku streak.', 40);

-- ── Access ────────────────────────────────────────────────────────────────────────────────────────────
revoke all on function public.template_list(int, timestamptz) from public, anon;
grant execute on function public.template_list(int, timestamptz) to authenticated;
revoke all on function public.community_challenge(uuid) from public, anon;
grant execute on function public.community_challenge(uuid) to authenticated;
revoke all on function public.faq_list(text, text) from public, anon;
grant execute on function public.faq_list(text, text) to authenticated;

revoke all on function public.admin_publish_official_template(text, text, jsonb),
                       public.admin_hide_post(uuid, boolean), public.admin_hide_template(uuid, boolean),
                       public.admin_open_reports(int) from public, anon, authenticated;
grant execute on function public.admin_publish_official_template(text, text, jsonb),
                          public.admin_hide_post(uuid, boolean), public.admin_hide_template(uuid, boolean),
                          public.admin_open_reports(int) to service_role;

commit;
