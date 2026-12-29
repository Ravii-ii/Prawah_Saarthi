create table if not exists public.leave_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  start_date date not null,
  end_date date not null,
  total_days integer not null,
  reason text not null,
  status text not null default 'pending',
  reviewed_by uuid references public.users(id) on delete set null,
  reviewed_at timestamptz,
  review_remark text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint leave_requests_status_check
    check (status in ('pending', 'approved', 'rejected')),
  constraint leave_requests_date_range_check
    check (end_date >= start_date),
  constraint leave_requests_total_days_check
    check (total_days = end_date - start_date + 1),
  constraint leave_requests_reason_check
    check (
      char_length(reason) <= 500
      and char_length(regexp_replace(reason, '[[:space:]]', '', 'g')) >= 5
    ),
  constraint leave_requests_review_check
    check (
      (status = 'pending' and reviewed_by is null and reviewed_at is null)
      or
      (status in ('approved', 'rejected') and reviewed_by is not null and reviewed_at is not null)
    ),
  constraint leave_requests_review_remark_check
    check (review_remark is null or char_length(trim(review_remark)) <= 500)
);

create index if not exists leave_requests_user_created_idx
  on public.leave_requests(user_id, created_at desc);
create index if not exists leave_requests_status_created_idx
  on public.leave_requests(status, created_at desc);

drop trigger if exists leave_requests_set_updated_at on public.leave_requests;
create trigger leave_requests_set_updated_at
before update on public.leave_requests
for each row execute function public.update_updated_at();

alter table public.leave_requests enable row level security;

revoke all on public.leave_requests from PUBLIC, anon, authenticated;
grant select, insert on public.leave_requests to authenticated;
grant all on public.leave_requests to service_role;

drop policy if exists "employees and supervisors can read leave requests"
  on public.leave_requests;
create policy "employees and supervisors can read leave requests"
on public.leave_requests for select to authenticated
using (
  public.current_app_role() = 'supervisor'
  or (
    user_id::text = (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
    and public.current_app_role() in ('worker', 'crew_leader', 'inspector')
  )
);

drop policy if exists "employees can submit their own pending leave requests"
  on public.leave_requests;
create policy "employees can submit their own pending leave requests"
on public.leave_requests for insert to authenticated
with check (
  user_id::text = (auth.jwt() -> 'app_metadata' ->> 'employee_profile_id')
  and public.current_app_role() in ('worker', 'crew_leader', 'inspector')
  and start_date >= (now() at time zone 'Asia/Kolkata')::date
  and status = 'pending'
  and reviewed_by is null
  and reviewed_at is null
  and review_remark is null
);

create or replace function public.supervisor_review_leave_request(
  p_request_id uuid,
  p_supervisor_id uuid,
  p_status text,
  p_review_remark text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_request public.leave_requests%rowtype;
  v_remark text;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Leave decisions must use the authorized supervisor service.';
  end if;

  if p_status is null or p_status not in ('approved', 'rejected') then
    raise exception 'The leave decision is invalid.';
  end if;

  if not exists (
    select 1
      from public.users as supervisor
     where supervisor.id = p_supervisor_id
       and supervisor.role = 'supervisor'
       and supervisor.access is true
  ) then
    raise exception 'Only an active supervisor can review leave requests.';
  end if;

  v_remark := nullif(trim(p_review_remark), '');
  if v_remark is not null and char_length(v_remark) > 500 then
    raise exception 'The review remark must be 500 characters or fewer.';
  end if;
  if p_status = 'approved' then
    v_remark := null;
  end if;

  select *
    into v_request
    from public.leave_requests
   where id = p_request_id
   for update;
  if not found then
    raise exception 'Leave request was not found.';
  end if;
  if v_request.status <> 'pending' then
    raise exception 'This leave request has already been reviewed.';
  end if;

  update public.leave_requests
     set status = p_status,
         reviewed_by = p_supervisor_id,
         reviewed_at = now(),
         review_remark = v_remark
   where id = p_request_id
   returning * into v_request;

  return to_jsonb(v_request);
end;
$$;

revoke all on function public.supervisor_review_leave_request(
  uuid, uuid, text, text
) from public, anon, authenticated;
grant execute on function public.supervisor_review_leave_request(
  uuid, uuid, text, text
) to service_role;

do $$
begin
  if not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'leave_requests'
  ) then
    alter publication supabase_realtime add table public.leave_requests;
  end if;
end;
$$;
