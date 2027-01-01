-- Unify JE/DMS comparison aliases without changing existing workspace records.
-- Supports the expanded exam catalog and private custom exam names.
-- XamPilot: opt-in performance comparison, no public profile table or access to private workspaces.
-- Run in the same Supabase project after the original mission_workspaces migration.
-- A signed-in participant may see only other opted-in participants' public display names
-- and aggregate metrics, calculated from their saved records by PostgreSQL.
create or replace function public.xampilot_compare(p_days integer default 30, p_exam text default 'All')
returns table (
  display_name text, is_you boolean, study_hours numeric,
  valid_mocks bigint, average_score numeric, weighted_accuracy numeric, coverage numeric
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  end_day date := (current_timestamp at time zone 'Asia/Kolkata')::date;
  start_day date;
begin
  if caller is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_days is null or p_days not in (7,30,90) then
    raise exception 'Choose a 7, 30 or 90 day window' using errcode = '22023';
  end if;
  -- Exam names are compared as values, never interpolated into SQL.
  if p_exam is null or pg_catalog.btrim(p_exam) = '' or pg_catalog.char_length(p_exam) > 120 then
    raise exception 'Unknown examination' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.mission_workspaces w
    where w.user_id = caller
      and w.payload->'profile'->'shareComparison' = 'true'::jsonb
      and pg_catalog.btrim(coalesce(w.payload->'profile'->>'displayName','')) <> ''
  ) then
    raise exception 'Enable comparison sharing in your profile first' using errcode = '42501';
  end if;
  start_day := end_day - (p_days - 1);
  return query
  with participants as (
    select w.user_id, w.payload,
      pg_catalog.left(pg_catalog.btrim(w.payload->'profile'->>'displayName'), 60) as nickname
    from public.mission_workspaces w
    where w.payload->'profile'->'shareComparison' = 'true'::jsonb
      and pg_catalog.jsonb_typeof(w.payload->'profile'->'displayName') = 'string'
      and pg_catalog.btrim(coalesce(w.payload->'profile'->>'displayName','')) <> ''
  ), study_totals as (
    select p.user_id, coalesce(sum(
      case when pg_catalog.jsonb_typeof(r->'hours') = 'number' then
        case when (r->>'hours')::numeric between 0 and 24 then (r->>'hours')::numeric else 0 end
      else 0 end
    ),0) as hours
    from participants p
    cross join lateral pg_catalog.jsonb_array_elements(
      case when pg_catalog.jsonb_typeof(p.payload->'study') = 'array' then p.payload->'study' else '[]'::jsonb end
    ) r
    where r->>'date' between start_day::text and end_day::text
    group by p.user_id
  ), raw_mocks as (
    select p.user_id,
      case when r->>'entryMode' = 'automatic' and pg_catalog.jsonb_typeof(r->'enteredScore') = 'number'
        then (r->>'enteredScore')::numeric end as entered_score,
      case when pg_catalog.jsonb_typeof(r->'total') = 'number' then (r->>'total')::numeric end as total,
      case when pg_catalog.jsonb_typeof(r->'attempted') = 'number' then (r->>'attempted')::numeric end as attempted,
      case when pg_catalog.jsonb_typeof(r->'correct') = 'number' then (r->>'correct')::numeric end as correct,
      case when pg_catalog.jsonb_typeof(r->'wrong') = 'number' then (r->>'wrong')::numeric end as wrong,
      case when pg_catalog.jsonb_typeof(r->'marks') = 'number' then (r->>'marks')::numeric
        when r->>'marks' is null then case when r->>'exam' = 'SSC CGL' then 2::numeric else 1::numeric end end as marks,
      case when pg_catalog.jsonb_typeof(r->'penalty') = 'number' then (r->>'penalty')::numeric
        when r->>'penalty' is null then case when r->>'exam' = 'SSC CGL' then 0.5::numeric else 1::numeric/3 end end as penalty
    from participants p
    cross join lateral pg_catalog.jsonb_array_elements(
      case when pg_catalog.jsonb_typeof(p.payload->'mocks') = 'array' then p.payload->'mocks' else '[]'::jsonb end
    ) r
    where r->>'date' between start_day::text and end_day::text
      and r->>'type' = 'Full mock' and (p_exam = 'All' or r->>'exam' = p_exam
        or (p_exam in ('RRB JE','RRB DMS','RRB JE / DMS') and r->>'exam' in ('RRB JE','RRB DMS','RRB JE / DMS')))
  ), valid as (
    select * from raw_mocks
    where total > 0 and total = trunc(total)
      and attempted between 0 and total and attempted = trunc(attempted)
      and correct >= 0 and correct = trunc(correct) and wrong >= 0 and wrong = trunc(wrong)
      and correct + wrong = attempted and marks > 0 and penalty >= 0
      and (entered_score is null or
        (entered_score between -attempted*penalty-0.005000001 and attempted*marks+0.005000001
         and (attempted > 0 or entered_score = 0)))
  ), mock_totals as (
    select v.user_id, count(*) as n,
      avg(coalesce(v.entered_score,v.correct*v.marks-v.wrong*v.penalty)/nullif(v.total*v.marks,0)) as avg_score,
      sum(v.correct)/nullif(sum(v.attempted),0) as acc,
      sum(v.attempted)/nullif(sum(v.total),0) as cov
    from valid v group by v.user_id
  )
  select p.nickname, p.user_id = caller,
    round(coalesce(s.hours,0),2), coalesce(m.n,0),
    round(m.avg_score,6), round(m.acc,6), round(m.cov,6)
  from participants p
  left join study_totals s on s.user_id = p.user_id
  left join mock_totals m on m.user_id = p.user_id
  order by m.avg_score desc nulls last, coalesce(s.hours,0) desc, p.nickname;
end;
$$;
revoke all on function public.xampilot_compare(integer,text) from public;
revoke all on function public.xampilot_compare(integer,text) from anon;
grant execute on function public.xampilot_compare(integer,text) to authenticated;
notify pgrst, 'reload schema';
