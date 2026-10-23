-- Web3 wallet login + automatic on-chain activity tracking.
-- Additive. Wallet rows are created by the web3-sync Edge Function only, from
-- the address Supabase Auth verified at sign-in (never from client input).
begin;

create table public.web3_wallets (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 address text not null check(address ~ '^0x[0-9a-f]{40}$'),
 tracking_enabled boolean not null default true,
 -- chain id -> last block fully ingested, e.g. {"1": 21000000}
 cursors jsonb not null default '{}' check(jsonb_typeof(cursors)='object'),
 last_synced_at timestamptz,
 last_error text,
 created_at timestamptz not null default now(),
 unique(user_id,address)
);
alter table public.web3_wallets enable row level security;
create policy web3_wallet_owner_read on public.web3_wallets for select to authenticated using(user_id=auth.uid());
create policy web3_wallet_owner_toggle on public.web3_wallets for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
revoke all on public.web3_wallets from public,anon,authenticated;
grant select on public.web3_wallets to authenticated;
-- Owners may pause/resume tracking; everything else is server-owned.
grant update(tracking_enabled) on public.web3_wallets to authenticated;

create table public.web3_activity (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 wallet_id uuid not null references public.web3_wallets(id) on delete cascade,
 chain_id integer not null,
 tx_hash text not null check(tx_hash ~ '^0x[0-9a-f]{64}$'),
 occurred_at timestamptz not null,
 kind text not null check(kind in ('receive','send','swap','contract','failed')),
 legs jsonb not null default '[]' check(jsonb_typeof(legs)='array'),
 net_idr bigint not null default 0,
 gas_idr bigint not null default 0 check(gas_idr>=0),
 -- App transactions created from this activity. Deleting them is respected:
 -- the activity row stays, so the same hash is never re-imported.
 transaction_ids uuid[] not null default '{}',
 created_at timestamptz not null default now(),
 unique(wallet_id,chain_id,tx_hash)
);
create index web3_activity_user_time on public.web3_activity(user_id,occurred_at desc);
alter table public.web3_activity enable row level security;
create policy web3_activity_owner on public.web3_activity for select to authenticated using(user_id=auth.uid());
revoke all on public.web3_activity from public,anon,authenticated;
grant select on public.web3_activity to authenticated;

-- Atomic per wallet: activity rows, their app transactions, and the block
-- cursors commit together, so a crash never skips or duplicates a hash.
create function public.ingest_web3_activity(p_wallet uuid,p_items jsonb,p_cursors jsonb,p_error text default null)
returns integer language plpgsql security definer set search_path=public,pg_temp as $$
declare
 w public.web3_wallets;
 item jsonb; act uuid; tx uuid; ids uuid[]; tz text; d date;
 net bigint; gas bigint; cat text; added integer:=0;
begin
 if jsonb_typeof(coalesce(p_items,'[]'))<>'array' or jsonb_typeof(coalesce(p_cursors,'{}'))<>'object' then
  raise exception 'invalid payload';
 end if;
 select * into w from web3_wallets where id=p_wallet for update;
 if not found then raise exception 'unknown wallet'; end if;
 select data->>'timezone' into tz from finance_plans where user_id=w.user_id;
 if tz is null or tz not in ('UTC','Asia/Jakarta','Asia/Makassar','Asia/Jayapura') then tz:='Asia/Jakarta'; end if;

 for item in select value from jsonb_array_elements(coalesce(p_items,'[]')) loop
  net:=coalesce((item->>'net_idr')::bigint,0);
  gas:=greatest(coalesce((item->>'gas_idr')::bigint,0),0);
  cat:=item->>'category';
  if cat is not null and cat not in ('Kripto Masuk','Kripto Keluar','Swap Kripto') then raise exception 'invalid category'; end if;

  insert into web3_activity(user_id,wallet_id,chain_id,tx_hash,occurred_at,kind,legs,net_idr,gas_idr)
  values(w.user_id,w.id,(item->>'chain_id')::integer,lower(item->>'tx_hash'),
         to_timestamp((item->>'timestamp')::bigint),item->>'kind',coalesce(item->'legs','[]'),net,gas)
  on conflict(wallet_id,chain_id,tx_hash) do nothing
  returning id into act;
  continue when act is null;

  added:=added+1;
  ids:='{}';
  d:=(to_timestamp((item->>'timestamp')::bigint) at time zone tz)::date;
  -- "[[wallet:web3]]" files these under the Web3 pocket (WalletProvider.encodeNote).
  if net<>0 and cat is not null then
   insert into transactions(user_id,type,amount,category,income_type,note,date)
   values(w.user_id,case when net>0 then 'income' else 'expense' end,abs(net),cat,
          case when net>0 then 'side' end,'[[wallet:web3]]'||left(coalesce(item->>'label',''),240),d)
   returning id into tx;
   ids:=ids||tx;
  end if;
  if gas>0 then
   insert into transactions(user_id,type,amount,category,note,date)
   values(w.user_id,'expense',gas,'Biaya Gas','[[wallet:web3]]Gas · '||left(coalesce(item->>'label',''),230),d)
   returning id into tx;
   ids:=ids||tx;
  end if;
  update web3_activity set transaction_ids=ids where id=act;
 end loop;

 update web3_wallets
 set cursors=cursors||coalesce(p_cursors,'{}'),last_synced_at=now(),last_error=left(p_error,500)
 where id=w.id;
 return added;
end $$;
revoke all on function public.ingest_web3_activity(uuid,jsonb,jsonb,text) from public,anon,authenticated;
grant execute on function public.ingest_web3_activity(uuid,jsonb,jsonb,text) to service_role;
commit;
