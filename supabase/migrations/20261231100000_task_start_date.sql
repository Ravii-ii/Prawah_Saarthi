begin;

alter table public.tasks
  add column start_date date;

update public.tasks
   set start_date = coalesce(
     due_date,
     (created_at at time zone 'Asia/Kolkata')::date
   )
 where start_date is null;

alter table public.tasks
  alter column start_date set not null;

alter table public.tasks
  add constraint tasks_due_date_not_before_start_date
  check (due_date is null or due_date >= start_date);

drop function if exists public.supervisor_review_task_report(
  uuid, uuid, text, text, text, text, text, text, text, text, date, text
);
drop function if exists public.supervisor_create_task(
  uuid, text, text, text, text, text, text, text, date, text
);

create function public.supervisor_create_task(
  p_supervisor_id uuid,
  p_title text,
  p_department text,
  p_service_type text,
  p_task_type text,
  p_address text,
  p_description text,
  p_priority text,
  p_start_date date,
  p_due_date date,
  p_instructions text
)
returns public.tasks
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_task public.tasks%rowtype;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Task creation must use the authorized service.';
  end if;

  if not exists (
    select 1
      from public.users as supervisor
     where supervisor.id = p_supervisor_id
       and supervisor.role = 'supervisor'
       and supervisor.access is true
  ) then
    raise exception 'Only an active supervisor can create tasks.';
  end if;

  if nullif(trim(p_title), '') is null
     or char_length(trim(p_title)) > 200
     or nullif(trim(p_department), '') is null
     or char_length(trim(p_department)) > 150
     or char_length(coalesce(trim(p_service_type), '')) > 150
     or nullif(trim(p_task_type), '') is null
     or char_length(trim(p_task_type)) > 150
     or nullif(trim(p_address), '') is null
     or char_length(trim(p_address)) > 500
     or char_length(coalesce(p_description, '')) > 5000
     or char_length(coalesce(p_instructions, '')) > 5000 then
    raise exception 'Enter all required task details within the allowed lengths.';
  end if;

  if p_priority is null
     or p_priority not in ('low', 'medium', 'high', 'urgent') then
    raise exception 'Choose a valid task priority.';
  end if;

  if p_start_date is null
     or p_due_date is null
     or p_due_date < p_start_date then
    raise exception 'Choose a due date on or after the start date.';
  end if;

  insert into public.tasks (
    title,
    department,
    service_type,
    task_type,
    address,
    description,
    priority,
    start_date,
    due_date,
    status,
    created_by,
    instructions
  ) values (
    trim(p_title),
    trim(p_department),
    nullif(trim(coalesce(p_service_type, '')), ''),
    trim(p_task_type),
    trim(p_address),
    nullif(trim(coalesce(p_description, '')), ''),
    p_priority,
    p_start_date,
    p_due_date,
    'created',
    p_supervisor_id,
    nullif(trim(coalesce(p_instructions, '')), '')
  )
  returning * into v_task;

  insert into public.task_status_history (
    task_id,
    previous_status,
    new_status,
    changed_by,
    reason
  ) values (
    v_task.task_id,
    null,
    'created',
    p_supervisor_id::text,
    'Task created by supervisor'
  );

  return v_task;
end;
$$;

revoke all on function public.supervisor_create_task(
  uuid, text, text, text, text, text, text, text, date, date, text
) from public, anon, authenticated;
grant execute on function public.supervisor_create_task(
  uuid, text, text, text, text, text, text, text, date, date, text
) to service_role;

create function public.supervisor_review_task_report(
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
  p_start_date date default null,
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

  if p_start_date is null
     or p_due_date is null
     or p_due_date < p_start_date then
    raise exception 'Choose a due date on or after the start date.';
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
    p_start_date,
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
  uuid, uuid, text, text, text, text, text, text, text, text, date, date, text
) from public, anon, authenticated;
grant execute on function public.supervisor_review_task_report(
  uuid, uuid, text, text, text, text, text, text, text, text, date, date, text
) to service_role;

commit;
