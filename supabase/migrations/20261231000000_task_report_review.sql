create table if not exists public.task_reports (
  report_id uuid primary key default gen_random_uuid(),
  submitted_by uuid not null references public.users(id) on delete cascade,
  title text not null,
  description text not null,
  location text not null,
  priority text not null,
  photo_storage_path text,
  status text not null default 'pending',
  reviewed_by uuid references public.users(id),
  reviewed_at timestamptz,
  rejection_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint task_reports_title_check
    check (
      char_length(trim(title)) between 1 and 200
      and char_length(trim(description)) between 1 and 5000
      and char_length(trim(location)) between 1 and 500
    ),
  constraint task_reports_priority_check
    check (priority in ('low', 'medium', 'high', 'urgent')),
  constraint task_reports_status_check
    check (status in ('pending', 'accepted', 'rejected')),
  constraint task_reports_review_check
    check (
      (status = 'pending'
        and reviewed_by is null
        and reviewed_at is null
        and rejection_reason is null)
      or
      (status = 'accepted'
        and reviewed_by is not null
        and reviewed_at is not null
        and rejection_reason is null)
      or
      (status = 'rejected'
        and reviewed_by is not null
        and reviewed_at is not null
        and nullif(trim(rejection_reason), '') is not null
        and char_length(trim(rejection_reason)) <= 500)
    )
);

alter table public.tasks
  add column if not exists source_report_id uuid unique
  references public.task_reports(report_id);

create index if not exists task_reports_submitter_created_idx
  on public.task_reports(submitted_by, created_at desc);
create index if not exists task_reports_status_created_idx
  on public.task_reports(status, created_at desc);

drop trigger if exists task_reports_set_updated_at on public.task_reports;
create trigger task_reports_set_updated_at
before update on public.task_reports
for each row execute function public.update_updated_at();

alter table public.task_reports enable row level security;
revoke all on public.task_reports from public, anon, authenticated;
grant select on public.task_reports to authenticated;
grant all on public.task_reports to service_role;

drop policy if exists "reporters and supervisors can read task reports"
  on public.task_reports;
create policy "reporters and supervisors can read task reports"
on public.task_reports for select to authenticated
using (
  public.current_app_role() = 'supervisor'
  or (
    submitted_by::text =
      (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
    and public.current_app_role() in ('crew_leader', 'inspector')
  )
);

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'task-reports',
  'task-reports',
  false,
  10485760,
  array['image/jpeg']
)
on conflict (id) do nothing;

drop policy if exists "reporters can upload their own report photos"
  on storage.objects;
create policy "reporters can upload their own report photos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'task-reports'
  and split_part(name, '/', 1) =
    (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  and public.current_app_role() in ('crew_leader', 'inspector')
);

drop policy if exists "reporters and supervisors can read report photos"
  on storage.objects;
create policy "reporters and supervisors can read report photos"
on storage.objects for select to authenticated
using (
  bucket_id = 'task-reports'
  and exists (
    select 1
      from public.task_reports reports
     where reports.photo_storage_path = objects.name
       and (
         public.current_app_role() = 'supervisor'
         or reports.submitted_by::text =
           (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
       )
  )
);

drop policy if exists "reporters can remove unsubmitted report photos"
  on storage.objects;
create policy "reporters can remove unsubmitted report photos"
on storage.objects for delete to authenticated
using (
  bucket_id = 'task-reports'
  and split_part(name, '/', 1) =
    (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  and public.current_app_role() in ('crew_leader', 'inspector')
  and not exists (
    select 1
      from public.task_reports reports
     where reports.photo_storage_path = objects.name
  )
);

create or replace function public.submit_task_report(
  p_submitter_id uuid,
  p_title text,
  p_description text,
  p_location text,
  p_priority text,
  p_photo_storage_path text default null
)
returns public.task_reports
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_report public.task_reports%rowtype;
  v_submitter public.users%rowtype;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Report submission must use the authorized service.';
  end if;

  select *
    into v_submitter
    from public.users
   where id = p_submitter_id
     and access is true
     and role in ('crew_leader', 'inspector');
  if not found then
    raise exception 'Only active Crew Leaders and Inspectors can submit reports.';
  end if;

  if nullif(trim(p_title), '') is null
     or char_length(trim(p_title)) > 200
     or nullif(trim(p_description), '') is null
     or char_length(trim(p_description)) > 5000
     or nullif(trim(p_location), '') is null
     or char_length(trim(p_location)) > 500
     or p_priority is null
     or p_priority not in ('low', 'medium', 'high', 'urgent') then
    raise exception 'Enter valid report details.';
  end if;

  if p_photo_storage_path is not null and (
    split_part(p_photo_storage_path, '/', 1) <> p_submitter_id::text
    or right(lower(p_photo_storage_path), 4) <> '.jpg'
    or not exists (
      select 1
        from storage.objects
       where bucket_id = 'task-reports'
         and name = p_photo_storage_path
    )
  ) then
    raise exception 'The report photo is invalid or unavailable.';
  end if;

  insert into public.task_reports (
    submitted_by,
    title,
    description,
    location,
    priority,
    photo_storage_path
  ) values (
    p_submitter_id,
    trim(p_title),
    trim(p_description),
    trim(p_location),
    p_priority,
    p_photo_storage_path
  )
  returning * into v_report;

  return v_report;
end;
$$;

revoke all on function public.submit_task_report(
  uuid, text, text, text, text, text
) from public, anon, authenticated;
grant execute on function public.submit_task_report(
  uuid, text, text, text, text, text
) to service_role;

create or replace function public.supervisor_review_task_report(
  p_report_id uuid,
  p_supervisor_id uuid,
  p_decision text,
  p_rejection_reason text default null,
  p_title text default null,
  p_department text default null,
  p_task_type text default null,
  p_address text default null,
  p_description text default null,
  p_priority text default null,
  p_due_date date default null,
  p_instructions text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_report public.task_reports%rowtype;
  v_task public.tasks%rowtype;
  v_reason text;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Report review must use the authorized supervisor service.';
  end if;

  if not exists (
    select 1
      from public.users as supervisor
     where supervisor.id = p_supervisor_id
       and supervisor.role = 'supervisor'
       and supervisor.access is true
  ) then
    raise exception 'Only an active supervisor can review reports.';
  end if;

  select *
    into v_report
    from public.task_reports
   where report_id = p_report_id
   for update;
  if not found then
    raise exception 'Report was not found.';
  end if;
  if v_report.status <> 'pending' then
    raise exception 'This report has already been reviewed.';
  end if;

  if p_decision = 'rejected' then
    v_reason := nullif(trim(p_rejection_reason), '');
    if v_reason is null or char_length(v_reason) > 500 then
      raise exception 'A rejection reason of 500 characters or fewer is required.';
    end if;

    update public.task_reports
       set status = 'rejected',
           reviewed_by = p_supervisor_id,
           reviewed_at = now(),
           rejection_reason = v_reason
     where report_id = p_report_id
     returning * into v_report;

    return jsonb_build_object('report', to_jsonb(v_report), 'task', null);
  end if;

  if p_decision is distinct from 'accepted'
     or p_rejection_reason is not null then
    raise exception 'The report decision is invalid.';
  end if;

  v_task := public.supervisor_create_task(
    p_supervisor_id,
    coalesce(p_title, ''),
    coalesce(p_department, ''),
    null,
    coalesce(p_task_type, ''),
    coalesce(p_address, ''),
    p_description,
    coalesce(p_priority, ''),
    p_due_date,
    p_instructions
  );

  update public.tasks
     set source_report_id = p_report_id
   where task_id = v_task.task_id
   returning * into v_task;

  update public.task_reports
     set status = 'accepted',
         reviewed_by = p_supervisor_id,
         reviewed_at = now(),
         rejection_reason = null
   where report_id = p_report_id
   returning * into v_report;

  return jsonb_build_object('report', to_jsonb(v_report), 'task', to_jsonb(v_task));
end;
$$;

revoke all on function public.supervisor_review_task_report(
  uuid, uuid, text, text, text, text, text, text, text, text, date, text
) from public, anon, authenticated;
grant execute on function public.supervisor_review_task_report(
  uuid, uuid, text, text, text, text, text, text, text, text, date, text
) to service_role;

do $$
begin
  if not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'task_reports'
  ) then
    alter publication supabase_realtime add table public.task_reports;
  end if;
end;
$$;
