create or replace function public.supervisor_create_task(
  p_supervisor_id uuid,
  p_title text,
  p_department text,
  p_service_type text,
  p_task_type text,
  p_address text,
  p_description text,
  p_priority text,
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
     or nullif(trim(p_service_type), '') is null
     or char_length(trim(p_service_type)) > 150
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

  insert into public.tasks (
    title,
    department,
    service_type,
    task_type,
    address,
    description,
    priority,
    due_date,
    status,
    created_by,
    instructions
  ) values (
    trim(p_title),
    trim(p_department),
    trim(p_service_type),
    trim(p_task_type),
    trim(p_address),
    nullif(trim(coalesce(p_description, '')), ''),
    p_priority,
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
  uuid, text, text, text, text, text, text, text, date, text
) from public, anon, authenticated;
grant execute on function public.supervisor_create_task(
  uuid, text, text, text, text, text, text, text, date, text
) to service_role;
