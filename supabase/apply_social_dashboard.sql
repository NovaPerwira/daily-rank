-- Social layer: small weekly leagues, friend streaks, referrals, and a small community (groups, questions and answers,
-- budget templates). Everything is OPT-IN and every table is reachable only through SECURITY DEFINER functions, so no
-- client can read another person's user id, username or amounts. Not applied to any Supabase project.
-- Rollback: supabase/rollbacks/20261102000000_social.down.sql
-- Design: blueprint/10-alasan-masuk-dan-gamifikasi.md section 3.7 and 3.8, blueprint/08 T7 and T9.
--
-- What other people can ever see about you:
--   league     : an alias (or "Anonim XXXX"), your XP for this week, your position. Nothing else.
--   friends    : only that you closed today, how many days this week, and the shared streak. Never an amount.
--   community  : groups are CLOSED: you join with the group's code, and joining means the other members see whether you
--                closed today (nothing else). Aliases, the text you posted and the time. Posts cannot contain links.
-- Assumptions (not measured): league size 30, tiers 1..5, 5 move up / 3 move down, weeks run Monday to Sunday in
-- Asia/Jakarta, 50 friends, 20 posts a day.

begin;

-- ── Helpers (internal: not callable by clients) ───────────────────────────────────────────────────────
create or replace function public.social_fail(p_code text, p_msg text) returns void
language plpgsql set search_path = '' as $$
begin
  raise exception '%', p_msg using errcode = '23514', detail = p_code;
end;
$$;

create or replace function public.social_uid() returns uuid
language plpgsql stable set search_path = '' as $$
declare u uuid := (select auth.uid());
begin
  if u is null then perform public.social_fail('E_AUTH', 'sign in first'); end if;
  return u;
end;
$$;

create or replace function public.social_today() returns date
language sql stable set search_path = '' as $$
  select (now() at time zone 'Asia/Jakarta')::date
$$;

-- Monday of the week that contains p_day.
create or replace function public.social_week_start(p_day date default null) returns date
language sql stable set search_path = '' as $$
  select d - (extract(isodow from d)::int - 1)
  from (select coalesce(p_day, (now() at time zone 'Asia/Jakarta')::date) as d) x
$$;

-- ── Settings: alias, opt-ins, invite code ────────────────────────────────────────────────────────────
create table public.social_settings (
  user_id       uuid primary key references auth.users (id) on delete cascade,
  alias         text check (alias is null or alias ~ '^[A-Za-z0-9 _.-]{3,20}$'),
  league_opt_in boolean not null default false,
  friends_opt_in boolean not null default false,
  invite_code   text not null unique,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create or replace function public.new_invite_code() returns text
language plpgsql volatile set search_path = '' as $$
declare c text;
begin
  loop
    c := upper(substr(md5(gen_random_uuid()::text), 1, 8));
    exit when not exists (select 1 from public.social_settings where invite_code = c);
  end loop;
  return c;
end;
$$;
alter table public.social_settings alter column invite_code set default public.new_invite_code();

create or replace function public.social_alias(p_user uuid) returns text
language sql stable set search_path = '' as $$
  select coalesce(
    (select s.alias from public.social_settings s where s.user_id = p_user),
    'Anonim ' || upper(substr(md5(p_user::text), 1, 4)))
$$;

create or replace function public.social_get() returns public.social_settings
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid(); r public.social_settings;
begin
  insert into public.social_settings (user_id) values (u) on conflict do nothing;
  select * into r from public.social_settings where user_id = u;
  return r;
end;
$$;

-- ── Leagues ──────────────────────────────────────────────────────────────────────────────────────────
create table public.leagues (
  id         uuid primary key default gen_random_uuid(),
  week_start date not null,
  tier       smallint not null check (tier between 1 and 5),
  created_at timestamptz not null default now()
);
create index leagues_week_tier_idx on public.leagues (week_start, tier);

create table public.league_members (
  league_id  uuid not null references public.leagues (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  week_start date not null,
  final_rank int,
  outcome    text check (outcome in ('up', 'down', 'stay')),
  joined_at  timestamptz not null default now(),
  primary key (week_start, user_id)
);
create index league_members_league_idx on public.league_members (league_id);

-- p_alias: null keeps it, '' clears it. Turning the league off also leaves this week's league.
create or replace function public.social_set(p_league boolean, p_friends boolean, p_alias text default null)
returns public.social_settings
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid(); r public.social_settings; a text := nullif(btrim(p_alias), '');
begin
  if p_alias is not null and a is not null and a !~ '^[A-Za-z0-9 _.-]{3,20}$' then
    perform public.social_fail('E_ALIAS_INVALID', 'alias must be 3-20 letters, digits, space . _ -');
  end if;
  perform public.social_get();
  update public.social_settings s
     set league_opt_in = p_league, friends_opt_in = p_friends,
         alias = case when p_alias is null then s.alias else a end, updated_at = now()
   where s.user_id = u;
  if not p_league then
    delete from public.league_members m where m.user_id = u and m.week_start = public.social_week_start();
  end if;
  select * into r from public.social_settings where user_id = u;
  return r;
end;
$$;

-- Where a rank falls: moving up needs real XP this week; nobody moves down in a small league.
create or replace function public.league_zone(p_rank int, p_size int, p_xp int) returns text
language sql immutable set search_path = '' as $$
  select case
    when p_xp > 0 and p_size >= 10 and p_rank <= 5 then 'up'
    when p_size >= 15 and p_rank > p_size - 3 then 'down'
    else 'stay' end
$$;

create or replace function public.league_join() returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  u uuid := public.social_uid();
  v_week date := public.social_week_start();
  v_tier smallint := 1;
  v_prev record;
  v_id uuid;
begin
  if not coalesce((select s.league_opt_in from public.social_settings s where s.user_id = u), false) then
    perform public.social_fail('E_LEAGUE_OFF', 'turn the league on first');
  end if;
  select m.league_id into v_id from public.league_members m where m.user_id = u and m.week_start = v_week;
  if v_id is not null then return v_id; end if;

  -- Start where last settled week left you: up, down or the same tier.
  select l.tier, m.outcome into v_prev
    from public.league_members m join public.leagues l on l.id = m.league_id
   where m.user_id = u and m.week_start < v_week
   order by m.week_start desc limit 1;
  if found then
    v_tier := (case v_prev.outcome
      when 'up' then least(v_prev.tier + 1, 5)
      when 'down' then greatest(v_prev.tier - 1, 1)
      else v_prev.tier end)::smallint;
  end if;

  perform pg_advisory_xact_lock(hashtext('league:' || v_week::text || ':' || v_tier::text));
  select l.id into v_id from public.leagues l
   where l.week_start = v_week and l.tier = v_tier
     and (select count(*) from public.league_members m where m.league_id = l.id) < 30
   order by l.created_at, l.id limit 1;
  if v_id is null then
    insert into public.leagues (week_start, tier) values (v_week, v_tier) returning id into v_id;
  end if;
  insert into public.league_members (league_id, user_id, week_start) values (v_id, u, v_week);
  return v_id;
end;
$$;

-- This week's board of your league. Only aliases and XP; the caller's row is flagged.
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

create or replace function public.league_leave() returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid();
begin
  perform public.social_get();
  update public.social_settings s set league_opt_in = false, updated_at = now() where s.user_id = u;
  delete from public.league_members m where m.user_id = u and m.week_start = public.social_week_start();
end;
$$;

-- Closes a finished week: final rank and the move for next week. Run once a week by a scheduler with the service
-- role (for example Monday 00:05 Asia/Jakarta). Safe to run twice: it recomputes the same values.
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

-- ── Friends (streak only, no amounts) ────────────────────────────────────────────────────────────────
create table public.friendships (
  id           uuid primary key default gen_random_uuid(),
  user_low     uuid not null references auth.users (id) on delete cascade,
  user_high    uuid not null references auth.users (id) on delete cascade,
  requested_by uuid not null references auth.users (id) on delete cascade,
  status       text not null default 'pending' check (status in ('pending', 'active')),
  created_at   timestamptz not null default now(),
  accepted_at  timestamptz,
  check (user_low < user_high),
  check (requested_by = user_low or requested_by = user_high),
  unique (user_low, user_high)
);
create index friendships_high_idx on public.friendships (user_high);

create or replace function public.friend_request(p_code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  u uuid := public.social_uid(); t uuid; lo uuid; hi uuid; f record; v_id uuid;
begin
  if not coalesce((select s.friends_opt_in from public.social_settings s where s.user_id = u), false) then
    perform public.social_fail('E_FRIENDS_OFF', 'turn friends on first');
  end if;
  -- One answer for "no such code", "that is you" and "they have not turned friends on": no way to probe who exists.
  select s.user_id into t from public.social_settings s
   where s.invite_code = upper(btrim(p_code)) and s.friends_opt_in;
  if t is null or t = u then perform public.social_fail('E_FRIEND_CODE', 'unknown code'); end if;
  if (select count(*) from public.friendships x where x.user_low = u or x.user_high = u) >= 50 then
    perform public.social_fail('E_FRIEND_LIMIT', 'too many friends');
  end if;
  lo := case when u < t then u else t end;
  hi := case when u < t then t else u end;
  select * into f from public.friendships x where x.user_low = lo and x.user_high = hi;
  if found then
    if f.status = 'pending' and f.requested_by <> u then
      update public.friendships x set status = 'active', accepted_at = now() where x.id = f.id;
    end if;
    return f.id;
  end if;
  if (select count(*) from public.friendships x where x.requested_by = u and x.status = 'pending') >= 20 then
    perform public.social_fail('E_FRIEND_LIMIT', 'too many open requests');
  end if;
  insert into public.friendships (user_low, user_high, requested_by) values (lo, hi, u) returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.friend_respond(p_id uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid(); f record;
begin
  select * into f from public.friendships x
   where x.id = p_id and (x.user_low = u or x.user_high = u) and x.status = 'pending' and x.requested_by <> u;
  if not found then perform public.social_fail('E_FRIEND_NOT_FOUND', 'no such request'); end if;
  if p_accept then
    update public.friendships x set status = 'active', accepted_at = now() where x.id = p_id;
  else
    delete from public.friendships x where x.id = p_id;
  end if;
end;
$$;

create or replace function public.friend_remove(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid();
begin
  delete from public.friendships x where x.id = p_id and (x.user_low = u or x.user_high = u);
end;
$$;

-- Days in a row, ending today or yesterday, on which BOTH people closed the day.
create or replace function public.shared_streak(a uuid, b uuid, p_today date) returns int
language sql stable set search_path = '' as $$
  with common as (
    select c1.day from public.financial_check_ins c1
      join public.financial_check_ins c2 on c2.day = c1.day and c2.user_id = b
     where c1.user_id = a and c1.day <= p_today and c1.day > p_today - 400),
  isl as (select day, day - (row_number() over (order by day))::int as grp from common),
  anchor as (select grp from isl where day >= p_today - 1 order by day desc limit 1)
  select coalesce((select count(*)::int from isl where grp = (select grp from anchor)), 0)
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

-- ── Referrals ────────────────────────────────────────────────────────────────────────────────────────
-- The invite code of social_settings doubles as the referral code. This only RECORDS who invited whom. What the
-- invitation is worth (for example Premium days) is a billing decision and is deliberately not granted here.
create table public.referrals (
  referred_id uuid primary key references auth.users (id) on delete cascade,
  referrer_id uuid not null references auth.users (id) on delete cascade,
  created_at  timestamptz not null default now(),
  check (referred_id <> referrer_id)
);
create index referrals_referrer_idx on public.referrals (referrer_id);

create or replace function public.referral_redeem(p_code text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid(); r uuid;
begin
  if exists (select 1 from public.referrals x where x.referred_id = u) then
    perform public.social_fail('E_REFERRAL_USED', 'already used an invitation');
  end if;
  -- For people who have only just started: three closed days or more means they were not new.
  if (select count(*) from public.financial_check_ins c where c.user_id = u) >= 3 then
    perform public.social_fail('E_REFERRAL_NOT_NEW', 'invitations are for new accounts');
  end if;
  select s.user_id into r from public.social_settings s where s.invite_code = upper(btrim(p_code));
  if r is null or r = u then perform public.social_fail('E_REFERRAL_CODE', 'unknown code'); end if;
  if (select count(*) from public.referrals x where x.referrer_id = r) >= 50 then
    perform public.social_fail('E_REFERRAL_LIMIT', 'this code has reached its limit');
  end if;
  insert into public.referrals (referred_id, referrer_id) values (u, r);
  return true;
end;
$$;

-- How many people used my code, and how many of them have closed at least one day.
create or replace function public.referral_summary() returns table (redeemed int, activated int)
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.social_uid();
begin
  return query
    select count(*)::int,
           (count(*) filter (where exists (select 1 from public.financial_check_ins c where c.user_id = x.referred_id)))::int
      from public.referrals x where x.referrer_id = u;
end;
$$;

-- ── Community: groups, questions and answers ─────────────────────────────────────────────────────────
create or replace function public.new_group_code() returns text
language plpgsql volatile set search_path = '' as $$
declare c text;
begin
  loop
    c := upper(substr(md5(gen_random_uuid()::text), 1, 8));
    exit when not exists (select 1 from public.community_groups where join_code = c);
  end loop;
  return c;
end;
$$;

create table public.community_groups (
  id          uuid primary key default gen_random_uuid(),
  join_code   text not null unique default 'PENDING0',
  name        text not null check (char_length(name) between 3 and 60),
  description text not null default '' check (char_length(description) <= 280),
  created_by  uuid not null references auth.users (id) on delete cascade,
  created_at  timestamptz not null default now()
);

alter table public.community_groups alter column join_code set default public.new_group_code();

create table public.community_members (
  group_id   uuid not null references public.community_groups (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  role       text not null default 'member' check (role in ('member', 'owner')),
  created_at timestamptz not null default now(),
  primary key (group_id, user_id)
);
create index community_members_user_idx on public.community_members (user_id);

create table public.community_posts (
  id         uuid primary key default gen_random_uuid(),
  group_id   uuid not null references public.community_groups (id) on delete cascade,
  author_id  uuid not null references auth.users (id) on delete cascade,
  kind       text not null check (kind in ('question', 'answer', 'story')),
  parent_id  uuid references public.community_posts (id) on delete cascade,
  body       text not null check (char_length(body) between 1 and 2000),
  hidden     boolean not null default false,
  created_at timestamptz not null default now(),
  check ((kind = 'answer') = (parent_id is not null))
);
create index community_posts_group_idx on public.community_posts (group_id, created_at desc);
create index community_posts_author_idx on public.community_posts (author_id, created_at desc);
create index community_posts_parent_idx on public.community_posts (parent_id);

create table public.community_reports (
  post_id     uuid not null references public.community_posts (id) on delete cascade,
  reporter_id uuid not null references auth.users (id) on delete cascade,
  reason      text not null default '' check (char_length(reason) <= 200),
  created_at  timestamptz not null default now(),
  primary key (post_id, reporter_id)
);

create or replace function public.community_create_group(p_name text, p_description text default '')
returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid(); v_id uuid; n text := btrim(p_name); d text := coalesce(btrim(p_description), '');
begin
  if char_length(n) not between 3 and 60 or char_length(d) > 280 then
    perform public.social_fail('E_GROUP_INVALID', 'name 3-60 characters, description up to 280');
  end if;
  if (select count(*) from public.community_groups g where g.created_by = u) >= 3 then
    perform public.social_fail('E_GROUP_LIMIT', 'you can own up to 3 groups');
  end if;
  insert into public.community_groups (name, description, created_by) values (n, d, u) returning id into v_id;
  insert into public.community_members (group_id, user_id, role) values (v_id, u, 'owner');
  return v_id;
end;
$$;

-- Groups are closed: the only way in is the code. At most 30 people per group, 20 groups per person.
create or replace function public.community_join_code(p_code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid(); v_id uuid;
begin
  select g.id into v_id from public.community_groups g where g.join_code = upper(btrim(p_code));
  if v_id is null then perform public.social_fail('E_GROUP_NOT_FOUND', 'no such group'); end if;
  if exists (select 1 from public.community_members m where m.group_id = v_id and m.user_id = u) then return v_id; end if;
  if (select count(*) from public.community_members m where m.group_id = v_id) >= 30 then
    perform public.social_fail('E_GROUP_FULL', 'this group is full');
  end if;
  if (select count(*) from public.community_members m where m.user_id = u) >= 20 then
    perform public.social_fail('E_GROUP_LIMIT', 'you can be in up to 20 groups');
  end if;
  insert into public.community_members (group_id, user_id) values (v_id, u);
  return v_id;
end;
$$;

-- The owner cannot leave; they delete the group instead.
create or replace function public.community_leave(p_group uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid();
begin
  if exists (select 1 from public.community_members m where m.group_id = p_group and m.user_id = u and m.role = 'owner') then
    perform public.social_fail('E_OWNER_CANNOT_LEAVE', 'owners delete the group instead');
  end if;
  delete from public.community_members m where m.group_id = p_group and m.user_id = u;
end;
$$;

create or replace function public.community_delete_group(p_group uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid();
begin
  delete from public.community_groups g where g.id = p_group and g.created_by = u;
end;
$$;

-- Only the groups I belong to, with the code to invite others.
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

-- Who in my group has closed today. Joining a group is the consent to show exactly this and nothing else.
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

-- Posts carry no links (this is not a place for ads), at most 20 a day, and three different reports hide a post.
create or replace function public.community_post(p_group uuid, p_kind text, p_body text, p_parent uuid default null)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid(); b text := btrim(p_body); v_id uuid;
begin
  if not exists (select 1 from public.community_members m where m.group_id = p_group and m.user_id = u) then
    perform public.social_fail('E_NOT_MEMBER', 'join the group first');
  end if;
  if p_kind not in ('question', 'answer', 'story') then
    perform public.social_fail('E_POST_INVALID', 'unknown kind');
  end if;
  if b is null or char_length(b) not between 1 and 2000 then
    perform public.social_fail('E_POST_INVALID', 'text must be 1-2000 characters');
  end if;
  if b ~* '(https?://|www\.)' then perform public.social_fail('E_NO_LINKS', 'links are not allowed'); end if;
  if p_kind = 'answer' then
    if not exists (select 1 from public.community_posts q
                    where q.id = p_parent and q.group_id = p_group and q.kind = 'question' and not q.hidden) then
      perform public.social_fail('E_POST_INVALID', 'an answer needs a question in the same group');
    end if;
  elsif p_parent is not null then
    perform public.social_fail('E_POST_INVALID', 'only answers have a parent');
  end if;
  if (select count(*) from public.community_posts x
       where x.author_id = u and x.created_at > now() - interval '24 hours') >= 20 then
    perform public.social_fail('E_RATE_LIMIT', 'too many posts today');
  end if;
  insert into public.community_posts (group_id, author_id, kind, parent_id, body)
    values (p_group, u, p_kind, case when p_kind = 'answer' then p_parent end, b) returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.community_feed(p_group uuid, p_limit int default 30, p_before timestamptz default null)
returns table (post_id uuid, parent_id uuid, kind text, body text, display_name text, posted_at timestamptz, is_mine boolean)
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := public.social_uid();
begin
  if not exists (select 1 from public.community_members m where m.group_id = p_group and m.user_id = u) then
    perform public.social_fail('E_NOT_MEMBER', 'join the group first');
  end if;
  return query
    select p.id, p.parent_id, p.kind, p.body, public.social_alias(p.author_id), p.created_at, (p.author_id = u)
      from public.community_posts p
     where p.group_id = p_group and not p.hidden and (p_before is null or p.created_at < p_before)
     order by p.created_at desc, p.id
     limit least(greatest(coalesce(p_limit, 30), 1), 50);
end;
$$;

create or replace function public.community_report(p_post uuid, p_reason text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid(); p record;
begin
  select * into p from public.community_posts x where x.id = p_post;
  if not found or not exists (select 1 from public.community_members m where m.group_id = p.group_id and m.user_id = u) then
    perform public.social_fail('E_POST_NOT_FOUND', 'no such post');
  end if;
  if p.author_id = u then perform public.social_fail('E_POST_INVALID', 'you cannot report your own post'); end if;
  insert into public.community_reports (post_id, reporter_id, reason)
    values (p_post, u, left(coalesce(p_reason, ''), 200)) on conflict do nothing;
  if (select count(*) from public.community_reports r where r.post_id = p_post) >= 3 then
    update public.community_posts x set hidden = true where x.id = p_post;
  end if;
end;
$$;

create or replace function public.community_delete_post(p_post uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid();
begin
  delete from public.community_posts x where x.id = p_post and x.author_id = u;
end;
$$;

-- ── Community: budget templates (percentages only, never amounts) ────────────────────────────────────
create table public.budget_templates (
  id          uuid primary key default gen_random_uuid(),
  author_id   uuid not null references auth.users (id) on delete cascade,
  title       text not null check (char_length(title) between 3 and 60),
  description text not null default '' check (char_length(description) <= 280),
  payload     jsonb not null,
  uses_count  int not null default 0 check (uses_count >= 0),
  hidden      boolean not null default false,
  created_at  timestamptz not null default now()
);
create index budget_templates_created_idx on public.budget_templates (created_at desc);
create index budget_templates_author_idx on public.budget_templates (author_id);

create table public.template_uses (
  template_id uuid not null references public.budget_templates (id) on delete cascade,
  user_id     uuid not null references auth.users (id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (template_id, user_id)
);

-- {"categories": [{"name": "Makan", "percent": 30}, ...]}: 1-20 rows, nothing else, total up to 100.
create or replace function public.template_payload_ok(p jsonb) returns boolean
language plpgsql immutable set search_path = '' as $$
declare e jsonb; total numeric := 0; n int := 0;
begin
  if p is null or jsonb_typeof(p) <> 'object' then return false; end if;
  if (select count(*) from jsonb_object_keys(p)) <> 1 or not (p ? 'categories') then return false; end if;
  if jsonb_typeof(p -> 'categories') <> 'array' then return false; end if;
  for e in select * from jsonb_array_elements(p -> 'categories') loop
    n := n + 1;
    if jsonb_typeof(e) <> 'object' then return false; end if;
    if (select count(*) from jsonb_object_keys(e)) <> 2 or not (e ? 'name') or not (e ? 'percent') then return false; end if;
    if jsonb_typeof(e -> 'name') <> 'string' or char_length(e ->> 'name') not between 1 and 30 then return false; end if;
    if jsonb_typeof(e -> 'percent') <> 'number' then return false; end if;
    if (e ->> 'percent')::numeric < 0 or (e ->> 'percent')::numeric > 100 then return false; end if;
    total := total + (e ->> 'percent')::numeric;
  end loop;
  return n between 1 and 20 and total <= 100.01;
end;
$$;

create or replace function public.template_publish(p_title text, p_description text, p_payload jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid(); t text := btrim(p_title); d text := coalesce(btrim(p_description), ''); v_id uuid;
begin
  if char_length(t) not between 3 and 60 or char_length(d) > 280 then
    perform public.social_fail('E_TEMPLATE_INVALID', 'title 3-60 characters, description up to 280');
  end if;
  if (t || ' ' || d) ~* '(https?://|www\.)' then perform public.social_fail('E_NO_LINKS', 'links are not allowed'); end if;
  if not public.template_payload_ok(p_payload) then
    perform public.social_fail('E_TEMPLATE_INVALID', 'categories only: name and percent, up to 100 in total');
  end if;
  if (select count(*) from public.budget_templates x where x.author_id = u) >= 10 then
    perform public.social_fail('E_TEMPLATE_LIMIT', 'you can publish up to 10 templates');
  end if;
  insert into public.budget_templates (author_id, title, description, payload)
    values (u, t, d, p_payload) returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.template_list(p_limit int default 30, p_before timestamptz default null)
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

-- Returns the payload and counts the use once per person.
create or replace function public.template_use(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid(); v_payload jsonb; n int;
begin
  select t.payload into v_payload from public.budget_templates t where t.id = p_id and not t.hidden;
  if v_payload is null then perform public.social_fail('E_TEMPLATE_NOT_FOUND', 'no such template'); end if;
  insert into public.template_uses (template_id, user_id) values (p_id, u) on conflict do nothing;
  get diagnostics n = row_count;
  if n > 0 then update public.budget_templates t set uses_count = t.uses_count + 1 where t.id = p_id; end if;
  return v_payload;
end;
$$;

create or replace function public.template_delete(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.social_uid();
begin
  delete from public.budget_templates t where t.id = p_id and t.author_id = u;
end;
$$;

-- ── Access: tables are closed, only the functions below are callable ────────────────────────────────
do $$
declare t text;
begin
  foreach t in array array['social_settings', 'leagues', 'league_members', 'friendships', 'referrals',
                           'community_groups', 'community_members', 'community_posts', 'community_reports',
                           'budget_templates', 'template_uses'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
  end loop;
end;
$$;

do $$
declare r record;
begin
  -- Internal helpers: nobody calls these directly.
  for r in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname = any (array['social_fail', 'social_uid', 'social_today',
              'social_week_start', 'new_invite_code', 'new_group_code', 'social_alias', 'league_zone', 'shared_streak',
              'template_payload_ok']) loop
    execute format('revoke all on function %s from public, anon, authenticated', r.sig);
  end loop;
  -- Client API: signed-in users only.
  for r in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname = any (array['social_get', 'social_set', 'league_join',
              'league_board', 'league_leave', 'friend_request', 'friend_respond', 'friend_remove', 'friends_overview',
              'referral_redeem', 'referral_summary', 'community_create_group', 'community_join_code', 'community_leave',
              'community_delete_group', 'community_groups_list', 'community_members_today', 'community_post', 'community_feed',
              'community_report', 'community_delete_post', 'template_publish', 'template_list', 'template_use',
              'template_delete']) loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end;
$$;

-- Weekly settle: scheduler only.
revoke all on function public.league_settle(date) from public, anon, authenticated;
grant execute on function public.league_settle(date) to service_role;

commit;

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
