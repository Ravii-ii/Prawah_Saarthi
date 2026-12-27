alter table public.tasks
  add column if not exists submitted_at timestamptz,
  add column if not exists submitted_by text,
  add column if not exists blocked_reason text,
  add column if not exists blocked_notes text,
  add column if not exists expected_update_date date;

create table if not exists public.task_evidence (
  evidence_id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks(task_id) on delete cascade,
  image_storage_path text not null,
  latitude double precision not null,
  longitude double precision not null,
  captured_at timestamptz not null,
  uploaded_by text,
  created_at timestamptz not null default now()
);

create table if not exists public.task_status_history (
  history_id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks(task_id) on delete cascade,
  previous_status text,
  new_status text not null,
  changed_by text,
  changed_at timestamptz not null default now(),
  reason text,
  notes text
);

create index if not exists task_evidence_task_id_idx on public.task_evidence(task_id);
create index if not exists task_status_history_task_id_idx on public.task_status_history(task_id, changed_at);

insert into storage.buckets (id, name, public)
values ('task-evidence', 'task-evidence', false)
on conflict (id) do nothing;

alter table public.task_evidence enable row level security;
alter table public.task_status_history enable row level security;

drop policy if exists "assigned users can read task evidence" on public.task_evidence;
create policy "assigned users can read task evidence"
on public.task_evidence for select to authenticated
using (
  exists (
    select 1
    from public.task_assignments assignments
    where assignments.task_id = task_evidence.task_id
      and assignments.user_id::text =
          (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  )
);

drop policy if exists "assigned users can read task status history" on public.task_status_history;
create policy "assigned users can read task status history"
on public.task_status_history for select to authenticated
using (
  exists (
    select 1
    from public.task_assignments assignments
    where assignments.task_id = task_status_history.task_id
      and assignments.user_id::text =
          (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  )
);

drop policy if exists "assigned crew leaders can upload task evidence" on storage.objects;
create policy "assigned crew leaders can upload task evidence"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'task-evidence'
  and exists (
    select 1
    from public.task_assignments assignments
    where assignments.task_id::text = split_part(name, '/', 1)
      and assignments.assignment_role = 'crew_leader'
      and assignments.user_id::text =
          (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  )
);

drop policy if exists "assigned users can read task evidence files" on storage.objects;
create policy "assigned users can read task evidence files"
on storage.objects for select to authenticated
using (
  bucket_id = 'task-evidence'
  and exists (
    select 1
    from public.task_assignments assignments
    where assignments.task_id::text = split_part(name, '/', 1)
      and assignments.user_id::text =
          (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  )
);
