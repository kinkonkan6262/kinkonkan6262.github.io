-- きんこんかん島 ブロック冒険 用テーブル(Supabase の SQL Editor で1回だけ実行)
create table if not exists public.block_edits (
  x int not null,
  y int not null,
  z int not null,
  t smallint not null,
  updated_at timestamptz not null default now(),
  primary key (x, y, z),
  constraint block_edits_range check (x between 0 and 159 and y between 1 and 47 and z between 0 and 159 and t between 0 and 21)
);
alter table public.block_edits enable row level security;

drop policy if exists block_edits_read on public.block_edits;
drop policy if exists block_edits_insert on public.block_edits;
drop policy if exists block_edits_update on public.block_edits;
create policy block_edits_read   on public.block_edits for select to anon, authenticated using (true);
create policy block_edits_insert on public.block_edits for insert to anon, authenticated with check (true);
create policy block_edits_update on public.block_edits for update to anon, authenticated using (true) with check (true);
-- 削除(delete)は許可しない。
revoke all on public.block_edits from anon, authenticated;
grant select, insert, update on public.block_edits to anon, authenticated;
