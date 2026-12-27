alter table public.task_evidence
  add column if not exists captured_address text;
