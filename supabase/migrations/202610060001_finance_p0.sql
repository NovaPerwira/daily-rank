-- P0 additive migration. Apply to staging before release; never run against production blindly.
-- Existing transactions, profiles, legacy XP are preserved.
begin;
create table public.finance_plans (
 user_id uuid primary key references auth.users(id) on delete cascade,
 data jsonb not null default '{}' check(jsonb_typeof(data)='object'),
 revision integer not null default 1,
 updated_at timestamptz not null default now()
);
alter table public.finance_plans enable row level security;
create policy finance_plan_owner on public.finance_plans for select to authenticated using(user_id=auth.uid());
revoke all on public.finance_plans from public, anon, authenticated;
grant select on public.finance_plans to authenticated;
create function public.save_finance_plan(p_data jsonb,p_revision integer) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
declare uid uuid:=auth.uid(); changed integer;
begin
 if uid is null then raise exception 'authentication required'; end if;
 if jsonb_typeof(p_data)<>'object' or octet_length(p_data::text)>65536 then raise exception 'invalid plan'; end if;
 if p_revision=0 then
  insert into finance_plans(user_id,data,revision) values(uid,p_data-'revision',1) on conflict do nothing;
 else
  update finance_plans set data=p_data-'revision',revision=revision+1,updated_at=now() where user_id=uid and revision=p_revision;
 end if;
 get diagnostics changed=row_count;
 if changed<>1 then raise exception 'plan conflict: reload before saving'; end if;
end $$;
revoke all on function public.save_finance_plan(jsonb,integer) from public,anon;
grant execute on function public.save_finance_plan(jsonb,integer) to authenticated;
create table public.finance_reward_events (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 source_event_id text not null,
 rule_version integer not null default 1,
 xp_delta integer not null check(xp_delta>=0),
 reason text not null,
 created_at timestamptz not null default now(),
 unique(user_id,source_event_id)
);
alter table public.finance_reward_events enable row level security;
create policy finance_reward_owner on public.finance_reward_events for select to authenticated using(user_id=auth.uid());
revoke all on public.finance_reward_events from public,anon,authenticated;
grant select on public.finance_reward_events to authenticated;
-- Server-owned balancing config. Activity values do not depend on money or risk.
create table public.finance_reward_rules(activity text primary key,xp integer not null check(xp between 0 and 100));
insert into public.finance_reward_rules values ('review',30),('weekly',30),('cashflow',40),('reserve',40),('risk',40);
revoke all on public.finance_reward_rules from public,anon,authenticated;
create function public.complete_finance_activity(p_activity text,p_answer boolean default null) returns integer
language plpgsql security definer set search_path=public,pg_temp as $$
declare uid uuid:=auth.uid(); event_key text; award integer; result integer; tz text;
begin
 if uid is null then raise exception 'authentication required'; end if;
 select xp into award from finance_reward_rules where activity=p_activity;
 if award is null then raise exception 'unknown activity'; end if;
 -- Serialize activity awards per account, including across timezone changes.
 perform pg_advisory_xact_lock(hashtextextended(uid::text,0));
 select coalesce(data->>'timezone','UTC') into tz from finance_plans where user_id=uid;
 tz:=coalesce(tz,'UTC');
 if tz not in ('UTC','Asia/Jakarta','Asia/Makassar','Asia/Jayapura') then tz:='UTC'; end if;
 if p_activity in ('review','weekly') then
   event_key:=p_activity||':'||case when p_activity='weekly' then to_char(now() at time zone tz,'IYYY-IW') else to_char(now() at time zone tz,'YYYY-MM-DD') end;
   if exists(select 1 from finance_reward_events where user_id=uid and reason=p_activity and created_at>now()-case when p_activity='weekly' then interval '6 days' else interval '20 hours' end) then return 0; end if;
 else
   if p_answer is distinct from false then raise exception 'knowledge check: review the explanation'; end if;
   event_key:='lesson:'||p_activity||':v1';
 end if;
 insert into finance_reward_events(user_id,source_event_id,xp_delta,reason) values(uid,event_key,award,p_activity) on conflict do nothing;
 get diagnostics result=row_count;
 if result=1 then
  insert into user_stats(user_id,financial_xp) values(uid,award)
  on conflict(user_id) do update set financial_xp=user_stats.financial_xp+excluded.financial_xp;
 end if;
 return award*result;
end $$;
revoke all on function public.complete_finance_activity(text,boolean) from public,anon;
grant execute on function public.complete_finance_activity(text,boolean) to authenticated;
-- Keep historical XP; reject client attempts to set/reset financial progress.
create function public.protect_financial_xp() returns trigger language plpgsql set search_path=public,pg_temp as $$
begin
 if current_user in ('authenticated','anon') then
  if TG_OP='DELETE' then raise exception 'financial XP is server-owned'; end if;
  if TG_OP='INSERT' then
   if new.financial_xp<>0 then raise exception 'financial XP is server-owned'; end if;
  elsif new.financial_xp is distinct from old.financial_xp or new.user_id is distinct from old.user_id then
   raise exception 'financial XP is server-owned';
  end if;
 end if;
 return new;
end $$;
create trigger protect_financial_xp before insert or update or delete on public.user_stats for each row execute function public.protect_financial_xp();
commit;
