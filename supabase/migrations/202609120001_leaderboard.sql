-- Apply after supabase/migrations.sql. No private profile data is published.
begin;
alter table public.profiles add column if not exists leaderboard_anonymous boolean not null default true;
alter table public.profiles add column if not exists leaderboard_id uuid not null default gen_random_uuid();
create unique index if not exists profiles_leaderboard_id on public.profiles(leaderboard_id);

create table public.leaderboard_entries (
  id uuid primary key references public.profiles(leaderboard_id) on delete cascade on update cascade,
  display_name text not null,
  anonymous boolean not null,
  total_xp bigint not null check (total_xp >= 0)
);
alter table public.leaderboard_entries enable row level security;
revoke all on public.leaderboard_entries from anon, authenticated;
grant select on public.leaderboard_entries to authenticated;
create policy leaderboard_read on public.leaderboard_entries for select to authenticated using (true);
create index leaderboard_score on public.leaderboard_entries(total_xp desc, id);

create function public.sync_leaderboard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.leaderboard_entries(id, display_name, anonymous, total_xp)
  select p.leaderboard_id,
    case when p.leaderboard_anonymous then 'Anonim' else p.username end,
    p.leaderboard_anonymous,
    coalesce(s.financial_xp::bigint + s.career_xp + s.habit_xp + s.knowledge_xp + s.health_xp, 0)
  from public.profiles p left join public.user_stats s on s.user_id = p.user_id
  where p.user_id = case when TG_OP = 'DELETE' then OLD.user_id else NEW.user_id end
  on conflict (id) do update set display_name = excluded.display_name,
    anonymous = excluded.anonymous, total_xp = excluded.total_xp;
  return null;
end;
$$;
revoke all on function public.sync_leaderboard() from public, anon, authenticated;
create trigger leaderboard_profile_sync after insert or update on public.profiles
for each row execute function public.sync_leaderboard();
create trigger leaderboard_stats_sync after insert or update or delete on public.user_stats
for each row execute function public.sync_leaderboard();

insert into public.leaderboard_entries
select p.leaderboard_id, case when p.leaderboard_anonymous then 'Anonim' else p.username end,
  p.leaderboard_anonymous,
  coalesce(s.financial_xp::bigint + s.career_xp + s.habit_xp + s.knowledge_xp + s.health_xp, 0)
from public.profiles p left join public.user_stats s on s.user_id = p.user_id;

-- Events carry only sanitized leaderboard fields; retain default replica identity.
alter publication supabase_realtime add table public.leaderboard_entries;
commit;
