-- Rollback for 20261103000000_social_ops.sql. Removes the Q&A entries, the official templates, the challenge, the admin
-- functions and the weekly schedule. User-made templates, groups and posts are kept.

begin;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('daily-rank-league-settle');
  end if;
exception when others then
  raise notice 'league settle schedule was not found: %', sqlerrm;
end;
$$;

drop function if exists public.faq_list(text, text);
drop table if exists public.faq_entries;
drop function if exists public.community_challenge(uuid);
drop function if exists public.admin_open_reports(int);
drop function if exists public.admin_hide_template(uuid, boolean);
drop function if exists public.admin_hide_post(uuid, boolean);
drop function if exists public.admin_publish_official_template(text, text, jsonb);

-- Official templates have no author, so they cannot exist once the column is NOT NULL again.
delete from public.budget_templates where official;
alter table public.budget_templates drop constraint if exists budget_templates_official_author;
alter table public.budget_templates drop column if exists official;
alter table public.budget_templates alter column author_id set not null;

-- The previous template_list (20261102000000_social.sql), without the official flag.
drop function if exists public.template_list(int, timestamptz);
create function public.template_list(p_limit int default 30, p_before timestamptz default null)
returns table (template_id uuid, title text, description text, payload jsonb, display_name text,
               uses_count int, posted_at timestamptz, is_mine boolean)
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.social_uid();
begin
  return query
    select t.id, t.title, t.description, t.payload, public.social_alias(t.author_id), t.uses_count, t.created_at,
           (t.author_id = u)
      from public.budget_templates t
     where not t.hidden and (p_before is null or t.created_at < p_before)
     order by t.created_at desc, t.id
     limit least(greatest(coalesce(p_limit, 30), 1), 50);
end;
$$;
revoke all on function public.template_list(int, timestamptz) from public, anon;
grant execute on function public.template_list(int, timestamptz) to authenticated;

commit;
