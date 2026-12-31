begin;

create extension if not exists pg_cron;

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.users(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 1 and 160),
  message text not null check (char_length(trim(message)) between 1 and 2000),
  type text not null check (type in (
    'task_assigned',
    'task_updated',
    'task_overdue',
    'leave_approved',
    'leave_rejected',
    'report_accepted',
    'report_rejected'
  )),
  related_item_type text not null check (
    related_item_type in ('task', 'leave_request', 'task_report')
  ),
  related_item_id uuid not null,
  created_at timestamptz not null default now(),
  is_read boolean not null default false,
  read_at timestamptz,
  constraint notifications_read_state_check check (
    (is_read = false and read_at is null)
    or (is_read = true and read_at is not null)
  )
);

create index notifications_recipient_created_idx
  on public.notifications(recipient_id, created_at desc);
create index notifications_unread_recipient_idx
  on public.notifications(recipient_id, created_at desc)
  where is_read = false;
create unique index notifications_one_overdue_per_task_recipient_idx
  on public.notifications(recipient_id, related_item_id)
  where type = 'task_overdue' and related_item_type = 'task';

alter table public.notifications enable row level security;
revoke all on public.notifications from public, anon, authenticated;
grant select on public.notifications to authenticated;
grant update (is_read, read_at) on public.notifications to authenticated;
grant all on public.notifications to service_role;

create policy notifications_read_own
  on public.notifications for select to authenticated
  using (
    recipient_id::text =
      (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  );
create policy notifications_update_read_own
  on public.notifications for update to authenticated
  using (
    recipient_id::text =
      (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  )
  with check (
    recipient_id::text =
      (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  );

create or replace function public.notify_task_assignment()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.new_user_id is null
     or new.new_user_id is not distinct from new.previous_user_id then
    return new;
  end if;

  insert into public.notifications (
    recipient_id, title, message, type, related_item_type, related_item_id
  )
  select
    employee.id,
    'Task assigned',
    format('You were assigned to "%s".', task.title),
    'task_assigned',
    'task',
    task.task_id
  from public.users as employee
  join public.tasks as task on task.task_id = new.task_id
  where employee.id = new.new_user_id
    and employee.access is true
    and employee.role in ('worker', 'crew_leader', 'inspector');

  return new;
end;
$$;

create trigger task_assignment_notification
after insert on public.task_assignment_history
for each row execute function public.notify_task_assignment();
revoke all on function public.notify_task_assignment()
  from public, anon, authenticated;

create or replace function public.notify_task_status_change()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.previous_status is null
     or new.new_status is not distinct from new.previous_status
     or (
       new.previous_status = 'created'
       and new.new_status = 'assigned'
     ) then
    return new;
  end if;

  insert into public.notifications (
    recipient_id, title, message, type, related_item_type, related_item_id
  )
  select
    employee.id,
    'Task updated',
    format('"%s" status changed to %s.', task.title, new.new_status),
    'task_updated',
    'task',
    task.task_id
  from public.task_assignments as assignment
  join public.users as employee on employee.id = assignment.user_id
  join public.tasks as task on task.task_id = new.task_id
  where assignment.task_id = new.task_id
    and employee.access is true
    and employee.role in ('worker', 'crew_leader', 'inspector');

  return new;
end;
$$;

create trigger task_status_notification
after insert on public.task_status_history
for each row execute function public.notify_task_status_change();
revoke all on function public.notify_task_status_change()
  from public, anon, authenticated;

create or replace function public.notify_leave_decision()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if old.status <> 'pending'
     or new.status not in ('approved', 'rejected')
     or new.status is not distinct from old.status then
    return new;
  end if;

  insert into public.notifications (
    recipient_id, title, message, type, related_item_type, related_item_id
  )
  select
    employee.id,
    case new.status
      when 'approved' then 'Leave request approved'
      else 'Leave request rejected'
    end,
    case new.status
      when 'approved' then 'Your leave request was approved.'
      else 'Your leave request was rejected.'
    end,
    case new.status
      when 'approved' then 'leave_approved'
      else 'leave_rejected'
    end,
    'leave_request',
    new.id
  from public.users as employee
  where employee.id = new.user_id
    and employee.access is true
    and employee.role = 'worker';

  return new;
end;
$$;

create trigger leave_decision_notification
after update of status on public.leave_requests
for each row execute function public.notify_leave_decision();
revoke all on function public.notify_leave_decision()
  from public, anon, authenticated;

create or replace function public.notify_report_decision()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if old.status <> 'pending'
     or new.status not in ('accepted', 'rejected')
     or new.status is not distinct from old.status then
    return new;
  end if;

  insert into public.notifications (
    recipient_id, title, message, type, related_item_type, related_item_id
  )
  select
    employee.id,
    case new.status
      when 'accepted' then 'Report accepted'
      else 'Report rejected'
    end,
    format('Your report "%s" was %s.', new.title, new.status),
    case new.status
      when 'accepted' then 'report_accepted'
      else 'report_rejected'
    end,
    'task_report',
    new.report_id
  from public.users as employee
  where employee.id = new.submitted_by
    and employee.access is true
    and employee.role in ('crew_leader', 'inspector');

  return new;
end;
$$;

create trigger report_decision_notification
after update of status on public.task_reports
for each row execute function public.notify_report_decision();
revoke all on function public.notify_report_decision()
  from public, anon, authenticated;

create or replace function public.create_overdue_task_notifications()
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  insert into public.notifications (
    recipient_id, title, message, type, related_item_type, related_item_id
  )
  select
    employee.id,
    'Task overdue',
    format('"%s" is past its due date.', task.title),
    'task_overdue',
    'task',
    task.task_id
  from public.tasks as task
  join public.task_assignments as assignment on assignment.task_id = task.task_id
  join public.users as employee on employee.id = assignment.user_id
  where task.due_date < (now() at time zone 'Asia/Kolkata')::date
    and lower(regexp_replace(trim(task.status), '[[:space:]-]+', '_', 'g'))
      not in ('completed', 'verified', 'cancelled')
    and employee.access is true
    and employee.role in ('worker', 'crew_leader', 'inspector')
  on conflict (recipient_id, related_item_id)
    where type = 'task_overdue' and related_item_type = 'task'
    do nothing;
$$;

revoke all on function public.create_overdue_task_notifications()
  from public, anon, authenticated;
grant execute on function public.create_overdue_task_notifications()
  to postgres, service_role;
do $$
begin
  execute format(
    'grant execute on function public.create_overdue_task_notifications() to %I',
    current_user
  );
end;
$$;

do $$
declare
  v_job_id bigint;
begin
  for v_job_id in
    select jobid
    from cron.job
    where jobname = 'prawah-overdue-notifications'
  loop
    perform cron.unschedule(v_job_id);
  end loop;

  perform cron.schedule(
    'prawah-overdue-notifications',
    '*/15 * * * *',
    'select public.create_overdue_task_notifications();'
  );
end;
$$;

do $$
begin
  if not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'notifications'
  ) then
    alter publication supabase_realtime add table public.notifications;
  end if;
end;
$$;

commit;
