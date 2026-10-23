-- Parent ownership must also hold on UPDATE, not only INSERT: a client must not be able to
-- re-point an existing row at another user's goal or debt.

drop policy if exists goal_contributions_owner_update on public.goal_contributions;
create policy goal_contributions_owner_update on public.goal_contributions for update to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.financial_goals g where g.id = goal_id and g.user_id = (select auth.uid()))
  );

drop policy if exists debt_payments_owner_update on public.debt_payments;
create policy debt_payments_owner_update on public.debt_payments for update to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.debts d where d.id = debt_id and d.user_id = (select auth.uid()))
  );
