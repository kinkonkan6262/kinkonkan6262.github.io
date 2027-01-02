-- きんこんかん島 政府・大統領・軍事基地（何回実行しても大丈夫です）
create table if not exists public.kk_gov(
  id int primary key default 1 check (id = 1),
  owner text, pname text, seen timestamptz,
  tax bigint not null default 0,      -- 大統領が まだ受け取っていない税金
  bill bigint not null default 0,     -- 大統領が まだ払っていない戦費
  war boolean not null default false,
  war_start timestamptz, war_tick timestamptz,
  war_cost bigint not null default 0,
  us jsonb not null default '{}'::jsonb,
  them jsonb not null default '{}'::jsonb,
  next_attack timestamptz,
  last_result text, last_at timestamptz);
insert into public.kk_gov(id) values (1) on conflict do nothing;
alter table public.kk_gov enable row level security;
revoke all on public.kk_gov from anon, authenticated;

create or replace function public.kk_gov_full() returns jsonb language sql immutable as $$
  select '{"jet":10,"tank":20,"ship":5,"sub":3,"missile":50,"drone":30}'::jsonb $$;

-- 戦力の強さ（ミサイルは数えない）
create or replace function public.kk_gov_power(f jsonb) returns int language sql immutable as $$
  select (f->>'jet')::int*3 + (f->>'tank')::int*2 + (f->>'ship')::int*5 + (f->>'sub')::int*5 + (f->>'drone')::int $$;

-- 1つ こわす。こわれた種類の 修理代を返す
create or replace function public.kk_gov_price(k text) returns bigint language sql immutable as $$
  select case k when 'jet' then 2000000 when 'tank' then 1000000 when 'ship' then 10000000
    when 'sub' then 8000000 when 'drone' then 200000 when 'missile' then 500000 else 0 end::bigint $$;

create or replace function public.kk_gov_end(p_result text) returns void
language sql security definer set search_path = public as $$
  update kk_gov set war = false, last_result = p_result, last_at = now(),
    us = kk_gov_full(), them = kk_gov_full(),
    next_attack = now() + interval '1 day' + random() * interval '2 days'
  where id = 1 and war $$;

-- 時間が たった分だけ 戦いを すすめる（コンピュータが 管理）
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
  if kk_gov_power(t) <= kk_gov_power(kk_gov_full()) * 0.4 then perform kk_gov_end('win');
  elsif kk_gov_power(u) <= kk_gov_power(kk_gov_full()) * 0.1 then perform kk_gov_end('lose');
  elsif g.war_start < now() - interval '30 minutes' then perform kk_gov_end('ceasefire');
  end if;
end $$;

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
    'war_cost', g.war_cost, 'result', g.last_result,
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
  where id = 1 and owner is null;
  return jsonb_build_object('ok', found);
end $$;

create or replace function public.kk_gov_resign(p_owner text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  update kk_gov set owner = null, pname = null, tax = 0, bill = 0, next_attack = null
  where id = 1 and owner = p_owner and not war and bill = 0;
  return jsonb_build_object('ok', found);
end $$;

-- 住民が はらった税金を 大統領に まわす
create or replace function public.kk_gov_tax(p_amount bigint) returns void
language sql security definer set search_path = public as $$
  update kk_gov set tax = tax + least(greatest(coalesce(p_amount, 0), 0), 1000000)
  where id = 1 and owner is not null $$;

-- 大統領が 税金を受け取り、戦費を引きわたす
create or replace function public.kk_gov_settle(p_owner text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare g kk_gov;
begin
  select * into g from kk_gov where id = 1 and owner = p_owner for update;
  if not found then return '{"tax":0,"bill":0}'::jsonb; end if;
  update kk_gov set tax = 0, bill = 0 where id = 1;
  return jsonb_build_object('tax', g.tax, 'bill', g.bill);
end $$;

-- 大統領の決定: 停戦・降伏・ミサイル発射
create or replace function public.kk_war_decide(p_owner text, p_choice text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare g kk_gov; u jsonb; t jsonb; k text; i int; c bigint;
begin
  select * into g from kk_gov where id = 1 and owner = p_owner and war for update;
  if not found then return '{"ok":false}'::jsonb; end if;
  if p_choice in ('ceasefire', 'surrender') then
    perform kk_gov_end(p_choice);
  elsif p_choice = 'missile' then
    u := g.us; t := g.them;
    if (u->>'missile')::int < 5 then return '{"ok":false,"why":"empty"}'::jsonb; end if;
    u := jsonb_set(u, '{missile}', to_jsonb((u->>'missile')::int - 5));
    c := 5 * kk_gov_price('missile');
    for i in 1..3 loop
      k := (array['jet','tank','ship','sub','drone'])[1 + floor(random() * 5)::int];
      if (t->>k)::int > 0 then t := jsonb_set(t, array[k], to_jsonb((t->>k)::int - 1)); end if;
    end loop;
    update kk_gov set us = u, them = t, bill = bill + c, war_cost = war_cost + c where id = 1;
    perform kk_gov_step();
  else
    return '{"ok":false}'::jsonb;
  end if;
  return '{"ok":true}'::jsonb;
end $$;

-- 町民の参加: 出撃（戦費は大統領）
create or replace function public.kk_war_sortie(p_weapon text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c bigint := case p_weapon when 'jet' then 80000 when 'tank' then 50000 else 15000 end;
begin
  update kk_gov set bill = bill + c, war_cost = war_cost + c where id = 1 and war;
  return jsonb_build_object('ok', found);
end $$;

-- 町民が 敵を たおした
create or replace function public.kk_war_hit(p_kind text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare g kk_gov;
begin
  select * into g from kk_gov where id = 1 and war for update;
  if not found or p_kind is null or p_kind not in ('jet','tank','ship','sub','drone') then return '{"ok":false}'::jsonb; end if;
  if (g.them->>p_kind)::int > 0 then
    update kk_gov set them = jsonb_set(them, array[p_kind], to_jsonb((them->>p_kind)::int - 1)) where id = 1;
    perform kk_gov_step();
  end if;
  return '{"ok":true}'::jsonb;
end $$;

revoke execute on function public.kk_gov_end(text), public.kk_gov_step() from public, anon, authenticated;
grant execute on function public.kk_gov_get(text), public.kk_gov_buy(text, text), public.kk_gov_resign(text),
  public.kk_gov_tax(bigint), public.kk_gov_settle(text), public.kk_war_decide(text, text),
  public.kk_war_sortie(text), public.kk_war_hit(text) to anon, authenticated;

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
