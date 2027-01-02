-- きんこんかん島: 戦闘機の経費・爆弾代・相手の復旧費は 大統領が支払う（何回実行しても大丈夫です）
create or replace function public.kk_gov_expense(p_kind text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c bigint;
begin
  c := case p_kind when 'sortie' then 100000 when 'bomb' then 2000 when 'rebuild' then 500000 else 0 end;
  update kk_gov set bill = bill + c, war_cost = war_cost + case when war then c else 0 end
  where id = 1 and owner is not null and destroyed_at is null and c > 0;
  return jsonb_build_object('ok', found);
end $$;
grant execute on function public.kk_gov_expense(text) to anon, authenticated;
