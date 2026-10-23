-- Additive: reward rules for lessons suggested by the personalized plan.
begin;
insert into public.finance_reward_rules values ('debt',40),('saving',40)
on conflict (activity) do nothing;
commit;
