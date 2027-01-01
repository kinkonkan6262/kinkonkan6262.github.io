-- きんこんかん島 パチンコ・パチスロ：住民みんなの データ共有
create table if not exists public.kk_pachi(
  day date not null, idx int not null,
  g int not null default 0, bb int not null default 0, rb int not null default 0,
  h int not null default 0, since int not null default 0,
  primary key(day, idx));
alter table public.kk_pachi enable row level security;
revoke all on public.kk_pachi from anon, authenticated;

create or replace function public.kk_pachi_list() returns jsonb
language sql security definer set search_path = public as $$
  with t as (select (now() at time zone 'Asia/Tokyo')::date as d)
  select jsonb_build_object(
    'rows', coalesce((select jsonb_agg(jsonb_build_object('i',idx,'o',t.d-day,'g',g,'bb',bb,'rb',rb,'h',h))
                      from kk_pachi, t where day >= t.d-2), '[]'::jsonb),
    'since', coalesce((select jsonb_agg(jsonb_build_object('i',x.idx,'s',x.since))
                       from (select distinct on (idx) idx, since from kk_pachi order by idx, day desc) x), '[]'::jsonb));
$$;

create or replace function public.kk_pachi_add(p_idx int, p_g int, p_bb int, p_rb int, p_h int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  d date := (now() at time zone 'Asia/Tokyo')::date;
  vg int := least(greatest(coalesce(p_g,0),0),200);
  vb int := least(greatest(coalesce(p_bb,0),0),1);
  vr int := least(greatest(coalesce(p_rb,0),0),1);
  vh int := least(greatest(coalesce(p_h,0),0),1);
  hit boolean;
  s int;
begin
  if p_idx is null or p_idx < 0 or p_idx > 199 then return null; end if;
  hit := vb + vr + vh > 0;
  select since into s from kk_pachi where idx = p_idx order by day desc limit 1;
  insert into kk_pachi as k (day, idx, g, bb, rb, h, since)
  values (d, p_idx, vg, vb, vr, vh, case when hit then 0 else coalesce(s,0) + vg end)
  on conflict (day, idx) do update
    set g = k.g + vg, bb = k.bb + vb, rb = k.rb + vr, h = k.h + vh,
        since = case when hit then 0 else k.since + vg end;
  return kk_pachi_list();
end $$;

grant execute on function public.kk_pachi_list() to anon, authenticated;
grant execute on function public.kk_pachi_add(int,int,int,int,int) to anon, authenticated;
