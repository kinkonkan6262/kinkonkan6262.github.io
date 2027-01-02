-- ===== 島の消滅: 大統領が 戦争に負けた・降伏した時、全部の島が 消える =====
-- 元に戻す時（管理者だけ）:  update kk_gov set destroyed_at = null;
alter table public.kk_gov add column if not exists destroyed_at timestamptz;

create or replace function public.kk_gov_end(p_result text) returns void
language sql security definer set search_path = public as $$
  update kk_gov set war = false, last_result = p_result, last_at = now(),
    destroyed_at = case when p_result in ('lose','surrender') then now() else destroyed_at end,
    us = kk_gov_full(), them = kk_gov_full(),
    next_attack = now() + interval '1 day' + random() * interval '2 days'
  where id = 1 and war $$;

create or replace function public.kk_gov_get(p_owner text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare g kk_gov; me boolean;
begin
  update kk_gov set seen = now() where id = 1 and owner = p_owner;
  perform kk_gov_step();
  select * into g from kk_gov where id = 1;
  me := g.owner is not null and g.owner = p_owner;
  return jsonb_build_object('president', g.pname, 'me', coalesce(me, false), 'war', g.war,
    'us', case when g.war then g.us else kk_gov_full() end,
    'them', case when g.war then g.them else kk_gov_full() end,
    'war_cost', g.war_cost, 'destroyed', g.destroyed_at is not null, 'result', g.last_result,
    'result_at', extract(epoch from g.last_at),
    'tax', case when me then g.tax else 0 end,
    'bill', case when me then g.bill else 0 end);
end $$;

create or replace function public.kk_gov_buy(p_owner text, p_name text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(length(p_owner), 0) < 10 then return '{"ok":false}'::jsonb; end if;
  update kk_gov set owner = p_owner, pname = left(coalesce(nullif(trim(p_name), ''), 'だれか'), 8),
    seen = now(), tax = 0, bill = 0, next_attack = now() + interval '1 day' + random() * interval '2 days'
  where id = 1 and owner is null and destroyed_at is null;
  return jsonb_build_object('ok', found);
end $$;

-- 勝ち負け: コンピュータが戦い、町民が応援する
create or replace function public.kk_gov_step() returns void
language plpgsql security definer set search_path = public as $$
declare g kk_gov; u jsonb; t jsonb; k text; n int; i int; c bigint := 0;
  kinds text[] := array['jet','tank','tank','ship','sub','drone','drone','drone','missile','missile'];
begin
  select * into g from kk_gov where id = 1 for update;
  -- 14日 こない大統領は 交代できるようにする
  if g.owner is not null and not g.war and g.seen < now() - interval '14 days' then
    update kk_gov set owner = null, pname = null, tax = 0, bill = 0, next_attack = null where id = 1;
    return;
  end if;
  if not g.war then
    if g.owner is not null and g.next_attack <= now() then
      -- 大統領が しばらく いない時は 攻めてこない
      if g.seen > now() - interval '1 day' then
        update kk_gov set war = true, war_start = now(), war_tick = now(), war_cost = 0,
          us = kk_gov_full(), them = kk_gov_full() where id = 1;
      end if;
    end if;
    return;
  end if;
  u := g.us; t := g.them;
  n := least(floor(extract(epoch from now() - g.war_tick) / 60)::int, 30);
  for i in 1..n loop
    for j in 1..2 loop
      k := kinds[1 + floor(random() * array_length(kinds, 1))::int];
      if (u->>k)::int > 0 then u := jsonb_set(u, array[k], to_jsonb((u->>k)::int - 1)); c := c + kk_gov_price(k); end if;
      k := kinds[1 + floor(random() * array_length(kinds, 1))::int];
      if (t->>k)::int > 0 then t := jsonb_set(t, array[k], to_jsonb((t->>k)::int - 1)); end if;
    end loop;
  end loop;
  if n > 0 then
    update kk_gov set us = u, them = t, war_tick = now(), bill = bill + c, war_cost = war_cost + c where id = 1;
  end if;
  -- どちらかが 4割以下になるか、30分たったら、残った戦力が 多い方の 勝ち
  if kk_gov_power(t) <= kk_gov_power(kk_gov_full()) * 0.4 or kk_gov_power(u) <= kk_gov_power(kk_gov_full()) * 0.4
     or g.war_start < now() - interval '30 minutes' then
    if kk_gov_power(u) > kk_gov_power(t) then perform kk_gov_end('win');
    elsif kk_gov_power(u) < kk_gov_power(t) then perform kk_gov_end('lose');
    else perform kk_gov_end('ceasefire');
    end if;
  end if;
end $$;
