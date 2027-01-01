-- XamPilot self-service account deletion. Run as the Supabase project administrator.
-- This migration installs a function only; it does not delete any existing accounts.
-- The workspace FK ON DELETE CASCADE removes all preparation and profile data atomically.
create or replace function public.xampilot_delete_own_account(
  p_expected_user_id uuid,
  p_confirmation text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  claims jsonb := auth.jwt();
begin
  if caller is null or auth.role() is distinct from 'authenticated'
    or p_expected_user_id is distinct from caller
    or p_confirmation is distinct from 'DELETE' then
    raise exception 'Account deletion not authorized' using errcode = '42501';
  end if;

  -- Require a live session bound to this caller and a recent password authentication.
  -- A refreshed access token alone does not renew the password AMR timestamp.
  if not exists (
    select 1 from auth.sessions s
    where s.user_id = caller and s.id::text = claims->>'session_id'
  ) or not exists (
    select 1
    from pg_catalog.jsonb_array_elements(
      case when pg_catalog.jsonb_typeof(claims->'amr') = 'array'
           then claims->'amr' else '[]'::jsonb end
    ) as m(value)
    where m.value->>'method' = 'password'
      and case when pg_catalog.jsonb_typeof(m.value->'timestamp') = 'number'
        then (m.value->>'timestamp')::numeric between
          extract(epoch from pg_catalog.now()) - 300 and extract(epoch from pg_catalog.now()) + 30
        else false end
  ) then
    raise exception 'Verify your password again before deleting your account' using errcode = '42501';
  end if;

  -- Never delete an arbitrary user supplied by the client.
  delete from auth.users where id = caller;
  if not found then
    raise exception 'Account no longer exists' using errcode = 'P0002';
  end if;
  return true;
end;
$$;
revoke all on function public.xampilot_delete_own_account(uuid,text) from public, anon;
grant execute on function public.xampilot_delete_own_account(uuid,text) to authenticated;
notify pgrst, 'reload schema';
