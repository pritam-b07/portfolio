-- Shared study resources: only authenticated users can read published resources.
-- Run in the existing XamPilot project. This migration does not change existing workspaces.
begin;
create table if not exists public.xampilot_resource_admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.xampilot_resource_admins enable row level security;
revoke all on public.xampilot_resource_admins from public, anon, authenticated;

create or replace function public.xampilot_is_resource_admin()
returns boolean language sql stable security definer set search_path = ''
as $$ select exists(select 1 from public.xampilot_resource_admins where user_id = (select auth.uid())); $$;
revoke all on function public.xampilot_is_resource_admin() from public, anon, authenticated;
grant execute on function public.xampilot_is_resource_admin() to authenticated;

create table if not exists public.xampilot_resources (
  id uuid primary key default gen_random_uuid(),
  category text not null check (category in ('news','current-affairs','pyq')),
  title text not null check (length(trim(title)) between 1 and 180),
  summary text not null default '' check (length(summary)<=2000),
  source_name text not null check (length(trim(source_name)) between 1 and 120),
  source_url text not null check (length(source_url)<=2048 and source_url ~ '^https://[^[:space:]]+$'),
  exam_tags text[] not null default '{}' check (cardinality(exam_tags)<=30),
  subject text not null default '' check (length(subject)<=120),
  exam_year integer check (exam_year between 1990 and 2100),
  stage text not null default '' check (length(stage)<=120),
  shift text not null default '' check (length(shift)<=80),
  resource_date date,
  kind text not null default 'article' check (kind in ('article','paper','archive','notice')),
  published boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.xampilot_resources enable row level security;
revoke all on public.xampilot_resources from public, anon, authenticated;
grant select, insert, update on public.xampilot_resources to authenticated;
drop policy if exists resource_select on public.xampilot_resources;
create policy resource_select on public.xampilot_resources for select to authenticated
using (published or (select public.xampilot_is_resource_admin()));
drop policy if exists resource_insert on public.xampilot_resources;
create policy resource_insert on public.xampilot_resources for insert to authenticated
with check ((select public.xampilot_is_resource_admin()));
drop policy if exists resource_update on public.xampilot_resources;
create policy resource_update on public.xampilot_resources for update to authenticated
using ((select public.xampilot_is_resource_admin())) with check ((select public.xampilot_is_resource_admin()));
create index if not exists xampilot_resources_browse on public.xampilot_resources (category, published, resource_date desc, created_at desc);
create index if not exists xampilot_resources_tags on public.xampilot_resources using gin (exam_tags);

create table if not exists public.xampilot_resource_progress (
  user_id uuid not null references auth.users(id) on delete cascade,
  resource_id uuid not null references public.xampilot_resources(id) on delete cascade,
  bookmarked boolean not null default false,
  reading_status text not null default 'unread' check (reading_status in ('unread','read','revised')),
  primary key (user_id, resource_id)
);
alter table public.xampilot_resource_progress enable row level security;
revoke all on public.xampilot_resource_progress from public, anon, authenticated;
grant select, insert, update on public.xampilot_resource_progress to authenticated;
drop policy if exists progress_select on public.xampilot_resource_progress;
create policy progress_select on public.xampilot_resource_progress for select to authenticated
using ((select auth.uid())=user_id);
drop policy if exists progress_insert on public.xampilot_resource_progress;
create policy progress_insert on public.xampilot_resource_progress for insert to authenticated
with check ((select auth.uid())=user_id and exists(select 1 from public.xampilot_resources r where r.id=resource_id and r.published));
drop policy if exists progress_update on public.xampilot_resource_progress;
create policy progress_update on public.xampilot_resource_progress for update to authenticated
using ((select auth.uid())=user_id)
with check ((select auth.uid())=user_id and exists(select 1 from public.xampilot_resources r where r.id=resource_id and r.published));

create or replace function public.xampilot_list_resources(
 p_category text, p_exams text[], p_search text, p_year integer, p_subject text, p_stage text, p_shift text,
 p_mode text, p_offset integer, p_limit integer
)
returns table(id uuid, category text, title text, summary text, source_name text, source_url text, exam_tags text[],
 subject text, exam_year integer, stage text, shift text, resource_date date, kind text, published boolean,
 bookmarked boolean, reading_status text)
language sql stable security invoker set search_path = ''
as $$
 select r.id,r.category,r.title,r.summary,r.source_name,r.source_url,r.exam_tags,r.subject,r.exam_year,r.stage,r.shift,
 r.resource_date,r.kind,r.published,coalesce(p.bookmarked,false),coalesce(p.reading_status,'unread')
 from public.xampilot_resources r
 left join public.xampilot_resource_progress p on p.resource_id=r.id and p.user_id=(select auth.uid())
 where (select auth.uid()) is not null
 and (case when p_mode='manage' then (select public.xampilot_is_resource_admin()) else r.published end)
 and (p_category='' or r.category=p_category)
 and (cardinality(coalesce(p_exams,'{}'))=0 or cardinality(r.exam_tags)=0 or r.exam_tags && p_exams)
 and (coalesce(p_search,'')='' or strpos(lower(concat_ws(' ',r.title,r.summary,r.source_name,r.subject,array_to_string(r.exam_tags,' '))),lower(left(p_search,120)))>0)
 and (p_year is null or r.exam_year=p_year)
 and (coalesce(p_subject,'')='' or strpos(lower(r.subject),lower(left(p_subject,120)))>0)
 and (coalesce(p_stage,'')='' or lower(r.stage)=lower(left(p_stage,120)))
 and (coalesce(p_shift,'')='' or lower(r.shift)=lower(left(p_shift,80)))
 and (p_mode<>'saved' or p.bookmarked)
 order by r.resource_date desc nulls last,r.created_at desc,r.id
 offset greatest(0,least(coalesce(p_offset,0),100000))
 limit greatest(1,least(coalesce(p_limit,21),51));
$$;
revoke all on function public.xampilot_list_resources(text,text[],text,integer,text,text,text,text,integer,integer) from public,anon,authenticated;
grant execute on function public.xampilot_list_resources(text,text[],text,integer,text,text,text,text,integer,integer) to authenticated;

-- Seed only verified official public source links; never copy personal candidate response sheets.
insert into public.xampilot_resources (id,category,title,summary,source_name,source_url,exam_tags,subject,resource_date,kind,published) values
('d1000000-0000-4000-8000-000000000001','news','DRDO marks its 69th foundation day','Revise DRDO’s institutional role and defence research for science and technology questions.','Press Information Bureau','https://www.pib.gov.in/PressReleseDetail.aspx?PRID=2358435','{}','Science & Technology','2027-01-02','article',true),
('d1000000-0000-4000-8000-000000000002','news','BIS issues a standard for school footwear','The first Indian standard for school shoes focuses on quality and safety. Revise the role of BIS in standardisation.','Press Information Bureau','https://www.pib.gov.in/PressReleseDetail.aspx?PRID=2358469','{}','General Awareness','2027-01-02','article',true),
('d1000000-0000-4000-8000-000000000003','current-affairs','Railways (Amendment) Act, 2026: official backgrounder','Read the official backgrounder and make revision notes on railway governance and legislative changes.','Press Information Bureau','https://www.pib.gov.in/PressReleseDetail.aspx?PRID=2358034',array['RRB JE','RRB NTPC Graduate','RRB NTPC Under Graduate','RRB Section Controller','RRB Station Master','RRB SSE','RRB Technician Grade I','RRB Technician Grade III'],'Indian Polity','2027-01-01','article',true),
('d1000000-0000-4000-8000-000000000004','current-affairs','Financial inclusion in India','Review banking access, financial inclusion and relevant government initiatives using this official backgrounder.','Press Information Bureau','https://www.pib.gov.in/PressReleseDetail.aspx?PRID=2358425','{}','Economics','2027-01-02','article',true),
('d1000000-0000-4000-8000-000000000005','current-affairs','RBI annual report 2025–26','Use the economic review, monetary policy and banking chapters for economy revision.','Reserve Bank of India','https://rbi.org.in/publications/annual-report/29-may-2026','{}','Economics','2026-05-29','article',true),
('d1000000-0000-4000-8000-000000000006','pyq','SSC official answer-key archive','Official notices and links to released answer keys and candidate response sheets. Access periods and personal-use rules may apply; this is not a downloadable paper.','Staff Selection Commission','https://ssc.gov.in/home/answer-key',array['SSC CGL','SSC CHSL','SSC MTS','SSC CPO','SSC GD'],'',null,'archive',true),
('d1000000-0000-4000-8000-000000000007','pyq','WBPSC previous-year question paper archive','Browse the commission’s published question papers. Availability varies by examination; this entry is an archive, not a specific clerkship paper.','West Bengal Public Service Commission','https://psc.wb.gov.in/previous_year_question_paper.jsp',array['WBPSC Clerkship','WBPSC WBCS'],'',null,'archive',true),
('d1000000-0000-4000-8000-000000000008','news','PIB daily press releases','Browse today’s official ministry releases. This source is updated by PIB, not an automated XamPilot news feed.','Press Information Bureau','https://www.pib.gov.in/AllRelease.aspx?lang=1&reg=22','{}','General Awareness',null,'archive',true),
('d1000000-0000-4000-8000-000000000009','pyq','UPSC official question paper archive','Publicly released previous-year papers, including the 2026 examinations.','Union Public Service Commission','https://www.upsc.gov.in/exam-documents/question-papers/?field_exam_name_value=2026',array['UPSC CSE','UPSC CDS','UPSC NDA','UPSC CAPF'],'',null,'archive',true)
on conflict (id) do nothing;
insert into public.xampilot_resources (id,category,title,summary,source_name,source_url,exam_tags,subject,exam_year,stage,resource_date,kind,published) values
('d1000000-0000-4000-8000-000000000010','pyq','RRB JE / DMS 2026 CBT-1: response-sheet notice','Official notice on viewing questions and answers. The candidate-only access window may have expired; this is a notice, not the question paper.','RRB Kolkata','https://www.rrbkolkata.gov.in/file/JE%20%2005_2025%20objection%20track%20Eng%20v.pdf',array['RRB JE'],'',2026,'CBT-1',null,'notice',true)
on conflict (id) do nothing;
insert into public.xampilot_resources (id,category,title,summary,source_name,source_url,exam_tags,subject,exam_year,stage,kind,published) values
('d1000000-0000-4000-8000-000000000011','pyq','UPSC Civil Services Prelims 2026 — General Studies Paper I','Official publicly released exam question paper (PDF).','Union Public Service Commission','https://upsc.gov.in/uploads/2026/07/QP_CSP_2026_GENERAL_STUDIES_PAPER-I_25052026.pdf',array['UPSC CSE'],'General Studies',2026,'Prelims GS-I','paper',true),
('d1000000-0000-4000-8000-000000000012','pyq','SSC CGL 2026 Tier-I: response-sheet notice','The official notice explains the limited window and personal-use restrictions. It is not a publicly shareable question paper.','Staff Selection Commission','https://ssc.gov.in/api/attachment/uploads/masterData/NoticeBoards/writeup_04112026.pdf',array['SSC CGL'],'',2026,'Tier-I','notice',true)
on conflict (id) do nothing;
commit;
-- Resource publishing role: after verifying the intended XamPilot account UUID, run privately:
-- insert into public.xampilot_resource_admins(user_id) values ('<verified-auth-user-uuid>') on conflict do nothing;
