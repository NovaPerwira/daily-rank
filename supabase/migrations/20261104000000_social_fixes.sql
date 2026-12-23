-- Social layer, fixes found while auditing 20261102000000_social.sql against the design and the app's logic.
-- Not applied to any Supabase project. Rollback: supabase/rollbacks/20261104000000_social_fixes.down.sql
--
-- 1. League XP counts only HABIT XP. A reward key that carries a full date (daily:2026-11-02:checkin, save:2026-11-02,
--    inbox:2026-11-02:0) is a daily habit. One-off rewards (goal:<id> = 250 XP, plan:setup, achievements) have no date
--    and no longer decide a week's ranking.
-- 2. "Today" comes from the person's own device. The app records a closed day with the device's local date, while the
--    server used Asia/Jakarta, so for someone outside WIB the friend and group views could look one day off. The
--    functions that show "closed today" now take the client's date. It must lie within one day of the server's UTC date
--    (every real time zone fits), so it cannot be used to peek at other days. League weeks stay on Jakarta time: a
--    league is one shared clock for everybody in it.

begin;

-- ── 1. Habit XP only ──────────────────────────────────────────────────────────────────────────────────
create or replace function public.league_week_xp(p_user uuid, p_from timestamptz) returns int
language sql stable set search_path = '' as $$
  select coalesce(sum(x.xp), 0)::int
    from public.xp_transactions x
   where x.user_id = p_user
     and x.created_at >= p_from and x.created_at < p_from + interval '7 days'
     and x.reward_key ~ '[0-9]{4}-[0-9]{2}-[0-9]{2}'
$$;

create or replace function public.league_board()
returns table (pos int, display_name text, week_xp int, is_me boolean, zone text)
language plpgsql stable security definer set search_path = '' as $$
declare
  u uuid := public.social_uid();
  v_week date := public.social_week_start();
  v_id uuid;
  v_from timestamptz := (public.social_week_start()::timestamp at time zone 'Asia/Jakarta');
begin
  select m.league_id into v_id from public.league_members m where m.user_id = u and m.week_start = v_week;
  if v_id is null then return; end if;
  return query
    with scores as (
      select m.user_id, public.league_week_xp(m.user_id, v_from) as xp
        from public.league_members m where m.league_id = v_id),
    ranked as (
      select s.user_id, s.xp, (rank() over (order by s.xp desc))::int as rk, (count(*) over ())::int as sz
        from scores s)
    select r.rk, public.social_alias(r.user_id), r.xp, (r.user_id = u),
           public.league_zone(r.rk, r.sz, r.xp)
      from ranked r order by r.rk, md5(r.user_id::text);
end;
$$;

create or replace function public.league_settle(p_week date) returns int
language plpgsql security definer set search_path = '' as $$
declare v_from timestamptz; n int;
begin
  if extract(isodow from p_week) <> 1 then
    perform public.social_fail('E_WEEK_INVALID', 'a week starts on a Monday');
  end if;
  if p_week >= public.social_week_start() then
    perform public.social_fail('E_WEEK_OPEN', 'that week is not over yet');
  end if;
  v_from := (p_week::timestamp at time zone 'Asia/Jakarta');
  with scores as (
    select m.league_id, m.user_id, public.league_week_xp(m.user_id, v_from) as xp
      from public.league_members m where m.week_start = p_week),
  ranked as (
    select s.user_id, s.xp, (rank() over (partition by s.league_id order by s.xp desc))::int as rk,
           (count(*) over (partition by s.league_id))::int as sz
      from scores s)
  update public.league_members m
     set final_rank = r.rk, outcome = public.league_zone(r.rk, r.sz, r.xp)
    from ranked r where m.week_start = p_week and m.user_id = r.user_id;
  get diagnostics n = row_count;
  return n;
end;
$$;

-- ── 2. The person's own "today" ───────────────────────────────────────────────────────────────────────
create or replace function public.social_day(p_client date) returns date
language plpgsql stable set search_path = '' as $$
declare v_utc date := (now() at time zone 'utc')::date;
begin
  if p_client is null then return public.social_today(); end if;
  if p_client < v_utc - 1 or p_client > v_utc + 1 then
    perform public.social_fail('E_DATE_INVALID', 'the date is outside the allowed range');
  end if;
  return p_client;
end;
$$;

drop function if exists public.friends_overview();
create function public.friends_overview(p_today date default null)
returns table (friendship_id uuid, friend_status text, incoming boolean, display_name text,
               closed_today boolean, week_closed int, streak_together int)
language plpgsql stable security definer set search_path = '' as $$
declare
  u uuid := public.social_uid();
  v_today date := public.social_day(p_today);
  v_week date := public.social_week_start(public.social_day(p_today));
begin
  return query
    select f.id, f.status, (f.status = 'pending' and f.requested_by <> u), public.social_alias(o.id),
           case when v.ok then exists (select 1 from public.financial_check_ins c where c.user_id = o.id and c.day = v_today) end,
           case when v.ok then (select count(*)::int from public.financial_check_ins c
                                 where c.user_id = o.id and c.day between v_week and v_today) end,
           case when v.ok then public.shared_streak(u, o.id, v_today) end
      from public.friendships f
      cross join lateral (select case when f.user_low = u then f.user_high else f.user_low end as id) o
      cross join lateral (select f.status = 'active'
              and coalesce((select s.friends_opt_in from public.social_settings s where s.user_id = o.id), false)
              and coalesce((select s.friends_opt_in from public.social_settings s where s.user_id = u), false) as ok) v
     where f.user_low = u or f.user_high = u
     order by f.created_at, f.id;
end;
$$;

drop function if exists public.community_groups_list(int);
create function public.community_groups_list(p_limit int default 50, p_today date default null)
returns table (group_id uuid, name text, description text, join_code text, member_count int, closed_today int, is_owner boolean)
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.social_uid(); v_today date := public.social_day(p_today);
begin
  return query
    select g.id, g.name, g.description, g.join_code,
           (select count(*)::int from public.community_members m where m.group_id = g.id),
           (select count(*)::int from public.community_members m
             where m.group_id = g.id
               and exists (select 1 from public.financial_check_ins c where c.user_id = m.user_id and c.day = v_today)),
           (g.created_by = u)
      from public.community_groups g
     where exists (select 1 from public.community_members me where me.group_id = g.id and me.user_id = u)
     order by g.created_at desc, g.id
     limit least(greatest(coalesce(p_limit, 50), 1), 100);
end;
$$;

drop function if exists public.community_members_today(uuid);
create function public.community_members_today(p_group uuid, p_today date default null)
returns table (display_name text, closed_today boolean, week_closed int, is_me boolean)
language plpgsql stable security definer set search_path = '' as $$
declare
  u uuid := public.social_uid();
  v_today date := public.social_day(p_today);
  v_week date := public.social_week_start(public.social_day(p_today));
begin
  if not exists (select 1 from public.community_members m where m.group_id = p_group and m.user_id = u) then
    perform public.social_fail('E_NOT_MEMBER', 'join the group first');
  end if;
  return query
    select public.social_alias(m.user_id),
           exists (select 1 from public.financial_check_ins c where c.user_id = m.user_id and c.day = v_today),
           (select count(*)::int from public.financial_check_ins c where c.user_id = m.user_id and c.day between v_week and v_today),
           (m.user_id = u)
      from public.community_members m where m.group_id = p_group
     order by 2 desc, m.created_at, m.user_id;
end;
$$;

drop function if exists public.community_challenge(uuid);
create function public.community_challenge(p_group uuid, p_today date default null)
returns table (target int, days_all_closed int, days_so_far int)
language plpgsql stable security definer set search_path = '' as $$
declare
  u uuid := public.social_uid();
  v_today date := public.social_day(p_today);
  v_week date := public.social_week_start(public.social_day(p_today));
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

-- ── Access ────────────────────────────────────────────────────────────────────────────────────────────
revoke all on function public.league_week_xp(uuid, timestamptz), public.social_day(date)
  from public, anon, authenticated;

revoke all on function public.friends_overview(date), public.community_groups_list(int, date),
                       public.community_members_today(uuid, date), public.community_challenge(uuid, date)
  from public, anon;
grant execute on function public.friends_overview(date), public.community_groups_list(int, date),
                          public.community_members_today(uuid, date), public.community_challenge(uuid, date)
  to authenticated;

-- league_board and league_settle were replaced in place: their grants are unchanged.

commit;
