-- Mission 2027: one versioned private workspace per authenticated user.
-- Run once in a dedicated Supabase project with Email authentication enabled.
create table if not exists public.mission_workspaces (
  user_id uuid primary key references auth.users(id) on delete cascade,
  payload jsonb not null check (
    jsonb_typeof(payload) = 'object'
    and payload @> '{"version":1}'::jsonb
    and octet_length(payload::text) <= 8388608
  ),
  revision bigint not null default 0 check (revision >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.mission_workspaces enable row level security;
revoke all on public.mission_workspaces from anon;
revoke all on public.mission_workspaces from authenticated;
grant select, insert, update on public.mission_workspaces to authenticated;
drop policy if exists mission_read_own on public.mission_workspaces;
create policy mission_read_own on public.mission_workspaces for select to authenticated
  using ((select auth.uid()) = user_id);
drop policy if exists mission_insert_own on public.mission_workspaces;
create policy mission_insert_own on public.mission_workspaces for insert to authenticated
  with check ((select auth.uid()) = user_id and revision = 0);
drop policy if exists mission_update_own on public.mission_workspaces;
create policy mission_update_own on public.mission_workspaces for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create or replace function public.mission_workspace_update_stamp()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.user_id is distinct from old.user_id then
    raise exception 'Workspace ownership cannot be changed';
  end if;
  if new.revision is distinct from old.revision + 1 then
    raise exception 'Workspace revision must increase by one';
  end if;
  new.created_at := old.created_at;
  new.updated_at := now();
  return new;
end; $$;
drop trigger if exists mission_workspace_stamp on public.mission_workspaces;
create trigger mission_workspace_stamp before update on public.mission_workspaces
  for each row execute function public.mission_workspace_update_stamp();
