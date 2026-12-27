alter table public.tasks
  add column if not exists inspection_remarks text;

alter table public.tasks
  drop constraint if exists tasks_status_check;

alter table public.tasks
  add constraint tasks_status_check
  check (
    status in (
      'created',
      'assigned',
      'accepted',
      'in_progress',
      'blocked',
      'submitted',
      'inspection_pending',
      'pending',
      'completed',
      'verified',
      'rework',
      'closed',
      'cancelled'
    )
  );

with latest_history as (
  select distinct on (task_id)
    task_id,
    lower(regexp_replace(trim(new_status), '[[:space:]-]+', '_', 'g')) as status
  from public.task_status_history
  order by task_id, changed_at desc, history_id desc
)
update public.tasks as tasks
set status = 'inspection_pending'
from latest_history
where latest_history.task_id = tasks.task_id
  and latest_history.status = 'inspection_pending'
  and lower(regexp_replace(trim(tasks.status), '[[:space:]-]+', '_', 'g')) =
      'submitted';

drop policy if exists "assigned inspectors can upload task evidence"
on storage.objects;
create policy "assigned inspectors can upload task evidence"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'task-evidence'
  and exists (
    select 1
    from public.task_assignments assignments
    where assignments.task_id::text = split_part(name, '/', 1)
      and assignments.assignment_role = 'inspector'
      and assignments.user_id::text =
          (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  )
);
