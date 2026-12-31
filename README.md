# prawah_sarthi

Genralized app

## Getting Started

This project is a starting point for a Flutter application.

## Supabase setup

The app has the Supabase project URL and publishable key configured as defaults
in `lib/supabase_config.dart`. To override them locally, copy
`supabase_config.example.json` to `supabase_config.json`, fill in the values,
and run the app with:

```sh
flutter run --dart-define-from-file=supabase_config.json
```

The local override file is ignored by Git. The publishable key is intended for
client apps; never put a `service_role` or secret key in Flutter.

Email/password sign-in uses Supabase Auth. Work ID sign-in uses the
`login-with-municipal-id` Edge Function, which looks up `users.email` by
`users.municipal_id`, returns the user's first and last names, and verifies the
password through Supabase Auth. IDs may use the `WRK`, `INS`, `SUP`, or `CL`
prefix. The email must belong to an Auth user; passwords are never read from
the `users` table.
Deploy it from the project root after linking the project:

```sh
supabase login
supabase link --project-ref ayufspnnzfztirfuvbad
supabase functions deploy login-with-municipal-id
```

The function reads `SUPABASE_SERVICE_ROLE_KEY` only from the Supabase Edge
Function environment; that key must never be added to Flutter or committed.

## Role-based home screen and tasks

The Home screen requests the signed-in employee's profile through the
authenticated `profile` action of `login-with-municipal-id`. The Edge Function
validates the Supabase session, resolves the matching `public.users` row by
the authenticated email, and returns its `id`, `role`, `first_name`, and
`last_name`. This supports schemas where `public.users.id` differs from the
Supabase Auth UUID. That profile ID must match `task_assignments.user_id`.
Supported `public.users.role` values are `worker`, `crew_leader`, `inspector`,
and `supervisor`.

Current assignments are read from `public.task_assignments`, filtered by the
profile ID and matching `assignment_role`; assignments are not
excluded just because they were created before today. Task fields and details
are loaded from `public.tasks` by `task_id`.
An authenticated `task_team` action verifies the employee's assignments before
returning a worker's crew-leader name or a crew leader's assigned worker names.
Client task and assignment reads remain subject to Supabase row-level security.
The summary treats `Completed` and `Verified` as completed;
`Submitted`, `Blocked`, and `Rework` remain pending; `Cancelled` is neither
pending nor completed. Task details are fetched by the selected `task_id` and
remain subject to RLS.

Municipal ID sign-in and the profile action use `public.users.role` for the
employee's role. Notifications, attendance, map data, and sync queue data are
not connected and do not show fabricated records.

## Task execution workflow

The Task Details screen synchronizes task changes through Supabase real-time
subscriptions. Assigned Crew Leaders can start accepted tasks, mark in-progress
tasks blocked, and submit 1–3 geotagged completion images. Workers have a
read-only view of status, history, blocking information, and evidence.
Address lookup uses Android's native geocoder first; if that fails, the app
sends the captured coordinates to OpenStreetMap Nominatim and displays
OpenStreetMap attribution with the evidence.

Before deploying workflow changes, apply the migrations in
`supabase/migrations/` and deploy the `login-with-municipal-id` Edge Function.
The server action validates the authenticated employee, crew-leader assignment,
status transition, and required GPS evidence metadata.

## Leave request management

The employee leave screen lets field workers, crew leaders, and inspectors
submit and view their own leave requests. Supervisors can review requests from
the Leave Requests item in the hamburger menu. Employee history and supervisor
counts refresh from Supabase Realtime; decisions are made through the
authenticated `login-with-municipal-id` Edge Function and an atomic,
service-role-only database function.

Before using this feature, apply
`supabase/migrations/20261229000000_leave_request_management.sql` to the linked
Supabase project and deploy the updated `login-with-municipal-id` Edge Function.
From the project root, after linking the project, run:

```sh
supabase db push
supabase functions deploy login-with-municipal-id
```

The migration adds `public.leave_requests`, its indexes and update timestamp
trigger, employee/supervisor RLS policies, the protected supervisor review
function, and Realtime publication membership. Employees can insert only their
own pending requests and cannot update or delete requests; only an active
supervisor can make a one-time approval or rejection. Employee names, roles,
and municipal IDs are read from the existing `public.users` profile table.

## Task report review

Crew Leaders and Inspectors can submit task reports with a camera photo.
Supervisors can reject reports with a required reason or create a task from a
report. Task creation and the Accepted decision are committed atomically, and
the database prevents more than one task from being linked to a report.

Before using this feature, apply
`supabase/migrations/20261231000000_task_report_review.sql` to the linked
Supabase project and deploy the updated `login-with-municipal-id` Edge Function:

```sh
supabase db push
supabase functions deploy login-with-municipal-id
```

The migration adds `public.task_reports`, report-specific role-scoped RLS,
protected submission and review functions, a private `task-reports` photo
bucket, and Realtime publication membership.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
