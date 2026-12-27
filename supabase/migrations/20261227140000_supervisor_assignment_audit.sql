create table if not exists public.task_assignment_history (
  history_id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.tasks(task_id) on delete cascade,
  assignment_role text not null
    check (assignment_role in ('worker', 'crew_leader', 'inspector')),
  previous_user_id uuid references public.users(id) on delete set null,
  new_user_id uuid references public.users(id) on delete set null,
  changed_by uuid not null references public.users(id),
  changed_at timestamptz not null default now()
);

create index if not exists task_assignment_history_task_id_idx
  on public.task_assignment_history(task_id, changed_at desc);

alter table public.task_assignment_history enable row level security;

drop policy if exists "supervisors can read assignment history"
  on public.task_assignment_history;
create policy "supervisors can read assignment history"
  on public.task_assignment_history for select to authenticated
  using (public.current_app_role() = 'supervisor');

grant select on public.task_assignment_history to authenticated;
grant all on public.task_assignment_history to service_role;

drop policy if exists "supervisors can read task evidence"
  on public.task_evidence;
create policy "supervisors can read task evidence"
  on public.task_evidence for select to authenticated
  using (public.current_app_role() = 'supervisor');

drop policy if exists "supervisors can read task status history"
  on public.task_status_history;
create policy "supervisors can read task status history"
  on public.task_status_history for select to authenticated
  using (public.current_app_role() = 'supervisor');

drop policy if exists "supervisors can read task evidence files"
  on storage.objects;
create policy "supervisors can read task evidence files"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'task-evidence'
    and public.current_app_role() = 'supervisor'
  );

create or replace function public.supervisor_update_task_assignments(
  p_task_id uuid,
  p_supervisor_id uuid,
  p_worker_ids uuid[],
  p_crew_leader_id uuid,
  p_inspector_id uuid
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_task public.tasks%rowtype;
  v_worker_ids uuid[];
  v_existing_workers uuid[];
  v_existing_crew_leader_id uuid;
  v_existing_inspector_id uuid;
  v_next_status text;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Supervisor assignment updates must use the authorized service.';
  end if;

  if not exists (
    select 1
    from public.users as supervisor
    where supervisor.id = p_supervisor_id
      and supervisor.role = 'supervisor'
      and supervisor.access is true
  ) then
    raise exception 'Only an active supervisor can change assignments.';
  end if;

  select *
    into v_task
    from public.tasks
   where task_id = p_task_id
   for update;
  if not found then
    raise exception 'Task was not found.';
  end if;

  select coalesce(array_agg(user_id order by user_id), '{}'::uuid[])
    into v_existing_workers
    from public.task_assignments
   where task_id = p_task_id and assignment_role = 'worker';
  select user_id
    into v_existing_crew_leader_id
    from public.task_assignments
   where task_id = p_task_id and assignment_role = 'crew_leader'
   limit 1;
  select user_id
    into v_existing_inspector_id
    from public.task_assignments
   where task_id = p_task_id and assignment_role = 'inspector'
   limit 1;

  select coalesce(array_agg(distinct worker_id order by worker_id), '{}'::uuid[])
    into v_worker_ids
    from unnest(coalesce(p_worker_ids, '{}'::uuid[])) as selected(worker_id);

  if exists (
    select 1
      from unnest(v_worker_ids) as selected(user_id)
      left join public.users as person on person.id = selected.user_id
     where person.id is null
        or person.role <> 'worker'
         or (
           person.access is not true
           and not (selected.user_id = any(v_existing_workers))
         )
  ) then
    raise exception 'Choose only active field workers.';
  end if;

  if p_crew_leader_id is not null and not exists (
    select 1
      from public.users as person
     where person.id = p_crew_leader_id
       and person.role = 'crew_leader'
       and (
         person.access is true
         or p_crew_leader_id = v_existing_crew_leader_id
         or p_crew_leader_id = v_task.assigned_crew_leader_id
       )
  ) then
    raise exception 'Choose an active crew leader.';
  end if;

  if p_inspector_id is not null and not exists (
    select 1
      from public.users as person
     where person.id = p_inspector_id
       and person.role = 'inspector'
       and (
         person.access is true
         or p_inspector_id = v_existing_inspector_id
         or p_inspector_id = v_task.assigned_inspector_id
       )
  ) then
    raise exception 'Choose an active inspector.';
  end if;

  if p_crew_leader_id = any(v_worker_ids)
     or p_inspector_id = any(v_worker_ids)
     or (p_crew_leader_id is not null and p_crew_leader_id = p_inspector_id) then
    raise exception 'A person cannot be assigned to multiple roles on one task.';
  end if;

  if p_inspector_id is not null
     and p_inspector_id is distinct from v_task.assigned_inspector_id
     and v_task.submitted_at is null
     and lower(regexp_replace(trim(v_task.status), '[[:space:]-]+', '_', 'g'))
         not in (
           'submitted', 'inspection_pending', 'pending',
           'completed', 'verified', 'rework'
         ) then
    raise exception 'An inspector can be assigned only after the team submits the task.';
  end if;

  insert into public.task_assignment_history (
    task_id, assignment_role, previous_user_id, new_user_id, changed_by
  )
  select p_task_id, 'worker', old_worker.user_id, null, p_supervisor_id
    from unnest(v_existing_workers) as old_worker(user_id)
   where not (old_worker.user_id = any(v_worker_ids));

  insert into public.task_assignment_history (
    task_id, assignment_role, previous_user_id, new_user_id, changed_by
  )
  select p_task_id, 'worker', null, new_worker.user_id, p_supervisor_id
    from unnest(v_worker_ids) as new_worker(user_id)
   where not (new_worker.user_id = any(v_existing_workers));

  if v_existing_crew_leader_id is distinct from p_crew_leader_id then
    insert into public.task_assignment_history (
      task_id, assignment_role, previous_user_id, new_user_id, changed_by
    ) values (
      p_task_id, 'crew_leader', v_existing_crew_leader_id,
      p_crew_leader_id, p_supervisor_id
    );
  end if;

  if v_existing_inspector_id is distinct from p_inspector_id then
    insert into public.task_assignment_history (
      task_id, assignment_role, previous_user_id, new_user_id, changed_by
    ) values (
      p_task_id, 'inspector', v_existing_inspector_id,
      p_inspector_id, p_supervisor_id
    );
  end if;

  delete from public.task_assignments
   where task_id = p_task_id
     and assignment_role = 'worker'
     and not (user_id = any(v_worker_ids));
  insert into public.task_assignments (task_id, user_id, assignment_role)
  select p_task_id, worker_id, 'worker'
    from unnest(v_worker_ids) as selected(worker_id)
  on conflict (task_id, user_id) do nothing;

  if v_existing_crew_leader_id is distinct from p_crew_leader_id then
    delete from public.task_assignments
     where task_id = p_task_id and assignment_role = 'crew_leader';
    if p_crew_leader_id is not null then
      insert into public.task_assignments (task_id, user_id, assignment_role)
      values (p_task_id, p_crew_leader_id, 'crew_leader');
    end if;
  end if;

  if v_existing_inspector_id is distinct from p_inspector_id then
    delete from public.task_assignments
     where task_id = p_task_id and assignment_role = 'inspector';
    if p_inspector_id is not null then
      insert into public.task_assignments (task_id, user_id, assignment_role)
      values (p_task_id, p_inspector_id, 'inspector');
    end if;
  end if;

  v_next_status := v_task.status;
  if v_task.status = 'created'
     and (cardinality(v_worker_ids) > 0 or p_crew_leader_id is not null) then
    v_next_status := 'assigned';
  end if;

  update public.tasks
     set assigned_crew_leader_id = p_crew_leader_id,
         assigned_inspector_id = p_inspector_id,
         status = v_next_status
   where task_id = p_task_id;

  if v_next_status is distinct from v_task.status then
    insert into public.task_status_history (
      task_id, previous_status, new_status, changed_by, reason
    ) values (
      p_task_id, v_task.status, v_next_status, p_supervisor_id::text,
      'Task assigned by supervisor'
    );
  end if;
end;
$$;

revoke all on function public.supervisor_update_task_assignments(
  uuid, uuid, uuid[], uuid, uuid
) from public, anon, authenticated;
grant execute on function public.supervisor_update_task_assignments(
  uuid, uuid, uuid[], uuid, uuid
) to service_role;
