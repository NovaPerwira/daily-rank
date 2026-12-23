-- Rollback for 20261104000000_social_fixes.sql. Restores the previous league scoring (all XP) and the server-side
-- "today" (Asia/Jakarta) in the friend and group views. Loses no data.

begin;

drop function if exists public.community_challenge(uuid, date);
drop function if exists public.community_members_today(uuid, date);
drop function if exists public.community_groups_list(int, date);
drop function if exists public.friends_overview(date);
drop function if exists public.social_day(date);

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
      select m.user_id,
             coalesce((select sum(x.xp) from public.xp_transactions x
                        where x.user_id = m.user_id and x.created_at >= v_from
                          and x.created_at < v_from + interval '7 days'), 0)::int as xp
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
    select m.league_id, m.user_id,
           coalesce((select sum(x.xp) from public.xp_transactions x
                      where x.user_id = m.user_id and x.created_at >= v_from
                        and x.created_at < v_from + interval '7 days'), 0)::int as xp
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

create or replace function public.friends_overview()
returns table (friendship_id uuid, friend_status text, incoming boolean, display_name text,
               closed_today boolean, week_closed int, streak_together int)
language plpgsql stable security definer set search_path = '' as $$
declare
  u uuid := public.social_uid();
  v_today date := public.social_today();
  v_week date := public.social_week_start(public.social_today());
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

create or replace function public.community_groups_list(p_limit int default 50)
returns table (group_id uuid, name text, description text, join_code text, member_count int, closed_today int, is_owner boolean)
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.social_uid(); v_today date := public.social_today();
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

create or replace function public.community_members_today(p_group uuid)
returns table (display_name text, closed_today boolean, week_closed int, is_me boolean)
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.social_uid(); v_today date := public.social_today(); v_week date := public.social_week_start(public.social_today());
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

drop function if exists public.league_week_xp(uuid, timestamptz);

revoke all on function public.friends_overview(), public.community_groups_list(int),
                       public.community_members_today(uuid), public.community_challenge(uuid) from public, anon;
grant execute on function public.friends_overview(), public.community_groups_list(int),
                          public.community_members_today(uuid), public.community_challenge(uuid) to authenticated;

commit;
