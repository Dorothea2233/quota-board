-- ============================================================
-- Quota 看板 · 云端实时库初始化
-- 用法：在 Supabase 控制台左侧 SQL Editor → New query → 整段粘贴 → Run
-- 只需执行一次。可重复执行，不会覆盖已有数据。
-- ============================================================

create table if not exists public.quota_boards (
  board_key   text primary key,
  payload     jsonb not null,
  rev         bigint not null default 1,
  updated_at  timestamptz not null default now()
);

-- 表本身不对外开放：只有下面的两个函数（凭口令哈希定位）能读写
alter table public.quota_boards enable row level security;
revoke all on table public.quota_boards from anon, authenticated;

-- 读取某口令对应的看板
create or replace function public.qb_load(p_key text)
returns jsonb
language sql
security definer
set search_path = public
as $$
  select payload from public.quota_boards where board_key = p_key;
$$;

-- 保存某口令对应的看板
create or replace function public.qb_save(p_key text, p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare v_rev bigint;
begin
  insert into public.quota_boards(board_key, payload, rev, updated_at)
  values (p_key, coalesce(p_payload, '{}'::jsonb), 1, now())
  on conflict (board_key) do update
    set payload = excluded.payload,
        rev = public.quota_boards.rev + 1,
        updated_at = now()
  returning rev into v_rev;
  return jsonb_build_object('rev', v_rev);
end;
$$;

grant execute on function public.qb_load(text) to anon, authenticated;
grant execute on function public.qb_save(text, jsonb) to anon, authenticated;

-- 实时推送走 Realtime Broadcast 通道，不需要额外建表或策略。
