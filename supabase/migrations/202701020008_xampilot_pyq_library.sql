-- Separate PYQ and updates browsing, preserving the existing RPC signature and RLS.
begin;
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
 and (case
   when p_category='' then true
   when p_category='updates' then r.category in ('news','current-affairs')
   when p_category in ('pyq:paper','pyq:archive','pyq:notice') then r.category='pyq' and r.kind=split_part(p_category,':',2)
   else r.category=p_category end)
 and (cardinality(coalesce(p_exams,'{}'))=0 or cardinality(r.exam_tags)=0 or r.exam_tags && p_exams)
 and (coalesce(p_search,'')='' or strpos(lower(concat_ws(' ',r.title,r.summary,r.source_name,r.subject,array_to_string(r.exam_tags,' '))),lower(left(p_search,120)))>0)
 and (p_year is null or r.exam_year=p_year)
 and (coalesce(p_subject,'')='' or strpos(lower(r.subject),lower(left(p_subject,120)))>0)
 and (coalesce(p_stage,'')='' or lower(r.stage)=lower(left(p_stage,120)))
 and (coalesce(p_shift,'')='' or lower(r.shift)=lower(left(p_shift,80)))
 and (p_mode<>'saved' or p.bookmarked)
 order by case when p_category like 'pyq%' then case r.kind when 'paper' then 0 when 'archive' then 1 else 2 end else 0 end,
 case when p_category like 'pyq%' then r.exam_year end desc nulls last, r.resource_date desc nulls last,r.created_at desc,r.id
 offset greatest(0,least(coalesce(p_offset,0),100000))
 limit greatest(1,least(coalesce(p_limit,21),51));
$$;
revoke all on function public.xampilot_list_resources(text,text[],text,integer,text,text,text,text,integer,integer) from public,anon,authenticated;
grant execute on function public.xampilot_list_resources(text,text[],text,integer,text,text,text,text,integer,integer) to authenticated;


-- Curated official source URLs; no personal response sheets or copied papers.
insert into public.xampilot_resources (id,category,title,summary,source_name,source_url,exam_tags,subject,exam_year,stage,resource_date,kind,published) values
('d2000000-0000-4000-8000-000000000001','pyq','UPSC CSE 2026 Mains — General Studies I','Official question paper PDF published by UPSC.','Union Public Service Commission','https://upsc.gov.in/uploads/2026/09/QP-CSM-26-010926-GENERAL-STUDIES-PAPER-I-1.pdf',array['UPSC CSE'],'General Studies',2026,'Mains GS-I',null,'paper',true),
('d2000000-0000-4000-8000-000000000002','pyq','UPSC CSE 2026 Mains — General Studies II','Official question paper PDF published by UPSC.','Union Public Service Commission','https://upsc.gov.in/uploads/2026/09/QP-CSM-26-010926-GENERAL-STUDIES-PAPER-II-1.pdf',array['UPSC CSE'],'General Studies',2026,'Mains GS-II',null,'paper',true),
('d2000000-0000-4000-8000-000000000003','pyq','UPSC CSE 2026 Mains — General Studies III','Official question paper PDF published by UPSC.','Union Public Service Commission','https://upsc.gov.in/uploads/2026/09/QP-CSM-26-010926-GENERAL-STUDIES-PAPER-III-1.pdf',array['UPSC CSE'],'General Studies',2026,'Mains GS-III',null,'paper',true),
('d2000000-0000-4000-8000-000000000004','pyq','UPSC CSE 2026 Mains — General Studies IV','Official question paper PDF published by UPSC.','Union Public Service Commission','https://upsc.gov.in/uploads/2026/09/QP-CSM-26-010926-GENERAL-STUDIES-PAPER-IV-1.pdf',array['UPSC CSE'],'General Studies',2026,'Mains GS-IV',null,'paper',true),
('d2000000-0000-4000-8000-000000000005','pyq','UPSC CSE 2026 Mains — Essay','Official question paper PDF published by UPSC.','Union Public Service Commission','https://upsc.gov.in/uploads/2026/09/QP-CSM-26-010926-ESSAY-1.pdf',array['UPSC CSE'],'Essay',2026,'Mains Essay',null,'paper',true),
('d2000000-0000-4000-8000-000000000006','pyq','UPSC CSE 2026 Mains — Sociology Paper I','Official question paper PDF published by UPSC.','Union Public Service Commission','https://upsc.gov.in/uploads/2026/09/QP-CSM-26-010926-Optional-SOCIOLOGY-PAPER_I-1.pdf',array['UPSC CSE'],'Sociology',2026,'Mains Optional I',null,'paper',true),
('d2000000-0000-4000-8000-000000000007','pyq','UPSC CSE 2026 Mains — Sociology Paper II','Official question paper PDF published by UPSC.','Union Public Service Commission','https://upsc.gov.in/uploads/2026/09/QP-CSM-26-010926-Optional-SOCIOLOGY-PAPER_II-1.pdf',array['UPSC CSE'],'Sociology',2026,'Mains Optional II',null,'paper',true),
('d2000000-0000-4000-8000-000000000008','pyq','UPSC CAPF 2026 — General Studies, Essay and Comprehension','Official question paper PDF published by UPSC.','Union Public Service Commission','https://upsc.gov.in/uploads/2026/07/QP-CAPF-Exam-2026-GENERAL-STUDIES-ESSAY-AND-COMPREHENSION-200726.pdf',array['UPSC CAPF'],'General Studies',2026,'Paper II',null,'paper',true),
('d2000000-0000-4000-8000-000000000009','pyq','UPSC CSE 2026 Prelims — official papers collection','Expand Question Paper under Documents & Downloads to find the officially released papers.','Union Public Service Commission','https://www.upsc.gov.in/active-examinations/civil-services-preliminary-examination-2026/',array['UPSC CSE'],'',2026,'Prelims',null,'archive',true),
('d2000000-0000-4000-8000-000000000010','pyq','UPSC NDA & NA II 2026 — official papers collection','Expand Question Paper under Documents & Downloads to find the officially released papers.','Union Public Service Commission','https://www.upsc.gov.in/active-examinations/national-defence-academy-and-naval-academy-examination-ii-2026/',array['UPSC NDA'],'',2026,'II',null,'archive',true),
('d2000000-0000-4000-8000-000000000011','pyq','UPSC CDS II 2026 — official papers collection','Expand Question Paper under Documents & Downloads to find the officially released papers.','Union Public Service Commission','https://cms.upsc.gov.in/active-examinations/combined-defence-services-examination-ii-2026/',array['UPSC CDS'],'',2026,'II',null,'archive',true),
('d2000000-0000-4000-8000-000000000012','pyq','UPSC CAPF 2026 — official papers collection','Expand Question Paper under Documents & Downloads to find the officially released papers.','Union Public Service Commission','https://cms.upsc.gov.in/active-examinations/central-armed-police-forces-acs-examination-2026/',array['UPSC CAPF'],'',2026,'Written',null,'archive',true),
('d2000000-0000-4000-8000-000000000013','pyq','UPSC previous-year papers — historical archive','Browse older UPSC exam papers by exam name. This is the official historical collection.','Union Public Service Commission','https://cms.upsc.gov.in/archived-exam-documents/question-papers/',array['UPSC CSE','UPSC CDS','UPSC NDA','UPSC CAPF'],'',null,'',null,'archive',true),
('d2000000-0000-4000-8000-000000000014','pyq','RRB NTPC Graduate 2026 CBT-1 — response-sheet notice','Official instructions for the candidate-only response-sheet access window (6–12 April 2026). This is not a question paper.','RRB Chandigarh','https://www.rrbcdg.gov.in/uploads/2025/06-NTPCG/062025NTPCG-CBT1_ObjectionTracker.pdf',array['RRB NTPC Graduate'],'',2026,'CBT-1','2026-04-06','notice',true) ,
('d2000000-0000-4000-8000-000000000015','pyq','UPSC CSE 2026 Mains — all official papers collection','Expand Question Paper under Documents & Downloads for the full set of published compulsory and optional papers.','Union Public Service Commission','https://www.upsc.gov.in/active-examinations/civil-services-main-examination-2026/',array['UPSC CSE'],'',2026,'Mains',null,'archive',true)
on conflict (id) do nothing;
commit;
select kind,count(*) from public.xampilot_resources where category='pyq' and published group by kind order by kind;
