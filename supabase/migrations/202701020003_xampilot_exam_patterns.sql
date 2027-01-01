-- Shared reference catalog; authenticated users can read, not write.
-- Prior-cycle rules are preparation defaults, not confirmed 2027 exam patterns.
create table if not exists public.exam_patterns (
  id text primary key,
  exam text not null,
  stage text not null,
  total integer check (total > 0),
  marks numeric check (marks > 0),
  penalty_numerator integer check (penalty_numerator >= 0),
  penalty_denominator integer check (penalty_denominator > 0),
  duration integer check (duration > 0),
  source text not null,
  source_url text not null default '',
  status text not null check (status in ('prior-cycle','confirmed','pending')),
  note text not null default '',
  sort_order integer not null,
  unique (exam, stage),
  check (status = 'pending' or (total is not null and marks is not null and penalty_numerator is not null and penalty_denominator is not null and duration is not null))
);
alter table public.exam_patterns enable row level security;
revoke all on public.exam_patterns from anon, authenticated;
grant select on public.exam_patterns to authenticated;
drop policy if exists exam_patterns_read on public.exam_patterns;
create policy exam_patterns_read on public.exam_patterns for select to authenticated using (true);

insert into public.exam_patterns (id, exam, stage, total, marks, penalty_numerator, penalty_denominator, duration, source, source_url, status, note, sort_order) values
  ('rrb-je-cbt-1', 'RRB JE', 'CBT-1', 100, 1, 1, 3, 90, 'CEN 05/2025', 'https://www.rrbcdg.gov.in/uploads/2025/05-JE/052025JE-CEN.pdf', 'prior-cycle', '', 1),
  ('rrb-je-cbt-2', 'RRB JE', 'CBT-2', 150, 1, 1, 3, 120, 'CEN 05/2025', 'https://www.rrbcdg.gov.in/uploads/2025/05-JE/052025JE-CEN.pdf', 'prior-cycle', '', 2),
  ('rrb-dms-cbt-1', 'RRB DMS', 'CBT-1', 100, 1, 1, 3, 90, 'CEN 05/2025', 'https://www.rrbcdg.gov.in/uploads/2025/05-JE/052025JE-CEN.pdf', 'prior-cycle', '', 3),
  ('rrb-dms-cbt-2', 'RRB DMS', 'CBT-2', 150, 1, 1, 3, 120, 'CEN 05/2025', 'https://www.rrbcdg.gov.in/uploads/2025/05-JE/052025JE-CEN.pdf', 'prior-cycle', '', 4),
  ('rrb-section-controller-cbt', 'RRB Section Controller', 'CBT', 100, 1, 1, 3, 120, 'CEN 04/2025 §13.1', 'https://entri.app/blog/wp-content/uploads/2025/09/CEN_04_2025_Section_Controller_CEN_08_09_2025-1_compressed.pdf', 'prior-cycle', '', 5),
  ('rrb-sse-cbt', 'RRB SSE', 'CBT', null, null, null, null, null, '2027 CEN awaited', '', 'pending', 'No confirmed pattern; enter the mock provider’s rules.', 6),
  ('rrb-technician-grade-i-cbt', 'RRB Technician Grade I', 'CBT', 100, 1, 1, 3, 90, 'CEN 02/2025', 'https://www.rrbcdg.gov.in/uploads/2025/02-TECH/022025-CEN_updated.pdf', 'prior-cycle', '', 7),
  ('rrb-technician-grade-iii-cbt', 'RRB Technician Grade III', 'CBT', 100, 1, 1, 3, 90, 'CEN 02/2025', 'https://www.rrbcdg.gov.in/uploads/2025/02-TECH/022025-CEN_updated.pdf', 'prior-cycle', '', 8),
  ('rrb-station-master-cbt-1', 'RRB Station Master', 'CBT-1', 100, 1, 1, 3, 90, 'CEN 05/2024 (NTPC)', 'https://www.rrbcdg.gov.in/uploads/2024/05-NTPCG/Detailed%20CEN%2005-2024%20NTPC.pdf', 'prior-cycle', 'Prior NTPC Station Master pattern; separate 2027 CEN awaited.', 9),
  ('rrb-station-master-cbt-2', 'RRB Station Master', 'CBT-2', 120, 1, 1, 3, 90, 'CEN 05/2024 (NTPC)', 'https://www.rrbcdg.gov.in/uploads/2024/05-NTPCG/Detailed%20CEN%2005-2024%20NTPC.pdf', 'prior-cycle', 'Prior NTPC Station Master pattern; separate 2027 CEN awaited.', 10),
  ('rrb-ntpc-graduate-cbt-1', 'RRB NTPC Graduate', 'CBT-1', 100, 1, 1, 3, 90, 'CEN 05/2024 (NTPC)', 'https://www.rrbcdg.gov.in/uploads/2024/05-NTPCG/Detailed%20CEN%2005-2024%20NTPC.pdf', 'prior-cycle', '', 11),
  ('rrb-ntpc-graduate-cbt-2', 'RRB NTPC Graduate', 'CBT-2', 120, 1, 1, 3, 90, 'CEN 05/2024 (NTPC)', 'https://www.rrbcdg.gov.in/uploads/2024/05-NTPCG/Detailed%20CEN%2005-2024%20NTPC.pdf', 'prior-cycle', '', 12),
  ('rrb-ntpc-under-graduate-cbt-1', 'RRB NTPC Under Graduate', 'CBT-1', 100, 1, 1, 3, 90, 'CEN 07/2025', 'https://www.rrbcdg.gov.in/uploads/2025/07-NTPCUG/072025NTPCUG-CEN.pdf', 'prior-cycle', '', 13),
  ('rrb-ntpc-under-graduate-cbt-2', 'RRB NTPC Under Graduate', 'CBT-2', 120, 1, 1, 3, 90, 'CEN 07/2025', 'https://www.rrbcdg.gov.in/uploads/2025/07-NTPCUG/072025NTPCUG-CEN.pdf', 'prior-cycle', '', 14),
  ('rrb-isolated-categories-cbt', 'RRB Isolated Categories', 'CBT', 100, 1, 1, 3, 90, 'CEN 08/2025', 'https://www.rrbcdg.gov.in/uploads/2025/08-ISOL/082025-ISOL_CEN.pdf', 'prior-cycle', 'Standard objective CBT; check post-specific exceptions.', 15),
  ('ssc-cgl-tier-i', 'SSC CGL', 'Tier-I', 100, 2, 1, 2, 60, 'SSC CGL 2026 notice', 'https://ssc.gov.in/api/attachment/uploads/masterData/NoticeBoards/Notice_of_adv_cgl_2026.pdf', 'prior-cycle', '15 minutes per section.', 16),
  ('ssc-cgl-tier-ii-paper-i-merit', 'SSC CGL', 'Tier-II Paper I (merit)', 130, 3, 1, 1, 120, 'SSC CGL 2026 notice', 'https://ssc.gov.in/api/attachment/uploads/masterData/NoticeBoards/Notice_of_adv_cgl_2026.pdf', 'prior-cycle', 'Sections I–II only; excludes qualifying computer and DEST.', 17),
  ('ssc-cgl-tier-ii-paper-i-objective', 'SSC CGL', 'Tier-II Paper I (objective)', 150, 3, 1, 1, 135, 'SSC CGL 2026 notice', 'https://ssc.gov.in/api/attachment/uploads/masterData/NoticeBoards/Notice_of_adv_cgl_2026.pdf', 'prior-cycle', 'Includes 20 qualifying computer questions; excludes DEST. This is not the merit score.', 18),
  ('ssc-cgl-tier-ii-paper-ii-statistics', 'SSC CGL', 'Tier-II Paper II (Statistics)', 100, 2, 1, 2, 120, 'SSC CGL 2026 notice', 'https://ssc.gov.in/api/attachment/uploads/masterData/NoticeBoards/Notice_of_adv_cgl_2026.pdf', 'prior-cycle', 'Applicable statistical posts only.', 19),
  ('ssc-cgl-tier-ii-paper-iii-finance', 'SSC CGL', 'Tier-II Paper III (Finance)', 100, 2, 1, 2, 120, 'SSC CGL 2026 notice', 'https://ssc.gov.in/api/attachment/uploads/masterData/NoticeBoards/Notice_of_adv_cgl_2026.pdf', 'prior-cycle', 'Applicable AAO posts only.', 20)
on conflict (id) do update set
  exam = excluded.exam,
  stage = excluded.stage,
  total = excluded.total,
  marks = excluded.marks,
  penalty_numerator = excluded.penalty_numerator,
  penalty_denominator = excluded.penalty_denominator,
  duration = excluded.duration,
  source = excluded.source,
  source_url = excluded.source_url,
  status = excluded.status,
  note = excluded.note,
  sort_order = excluded.sort_order;
notify pgrst, 'reload schema';
