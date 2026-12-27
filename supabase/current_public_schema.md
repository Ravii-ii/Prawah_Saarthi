# Current Supabase application schema

Live catalog inspection of project `ayufspnnzfztirfuvbad` on 2026-12-27.
This documents the application-owned `public` schema and the task-evidence
storage configuration; Supabase-managed schemas are not expanded here.

## Tables

`NULL` means nullable. Unlisted defaults are `NULL`.

### `public.municipal_id_counters`

| Column | Type | Null | Default |
|---|---|---:|---|
| `role` | text | No | |
| `last_number` | bigint | No | `0` |

Primary key: `role`.

### `public.task_assignments`

| Column | Type | Null | Default |
|---|---|---:|---|
| `assignment_id` | uuid | No | `gen_random_uuid()` |
| `task_id` | uuid | No | |
| `user_id` | uuid | No | |
| `assignment_role` | text | No | |
| `assigned_at` | timestamptz | No | `now()` |

Primary key: `assignment_id`. Unique: (`task_id`, `user_id`).
Foreign keys: `task_id` → `tasks.task_id` (cascade delete);
`user_id` → `users.id` (cascade delete).
Check: `assignment_role` is `worker`, `crew_leader`, or `inspector`.

### `public.task_evidence`

| Column | Type | Null | Default |
|---|---|---:|---|
| `evidence_id` | uuid | No | `gen_random_uuid()` |
| `task_id` | uuid | No | |
| `image_storage_path` | text | No | |
| `latitude` | double precision | No | |
| `longitude` | double precision | No | |
| `captured_at` | timestamptz | No | |
| `uploaded_by` | text | Yes | |
| `created_at` | timestamptz | No | `now()` |
| `captured_address` | text | Yes | |

Primary key: `evidence_id`. Foreign key: `task_id` → `tasks.task_id`
(cascade delete).

### `public.task_status_history`

| Column | Type | Null | Default |
|---|---|---:|---|
| `history_id` | uuid | No | `gen_random_uuid()` |
| `task_id` | uuid | No | |
| `previous_status` | text | Yes | |
| `new_status` | text | No | |
| `changed_by` | text | Yes | |
| `changed_at` | timestamptz | No | `now()` |
| `reason` | text | Yes | |
| `notes` | text | Yes | |

Primary key: `history_id`. Foreign key: `task_id` → `tasks.task_id`
(cascade delete).

### `public.tasks`

| Column | Type | Null | Default |
|---|---|---:|---|
| `task_id` | uuid | No | `gen_random_uuid()` |
| `title` | text | No | |
| `description` | text | Yes | |
| `case_id` | uuid | Yes | |
| `department` | text | No | |
| `service_type` | text | No | |
| `task_type` | text | No | |
| `address` | text | No | |
| `latitude` | double precision | Yes | |
| `longitude` | double precision | Yes | |
| `asset_id` | text | Yes | |
| `priority` | text | No | `'medium'` |
| `due_at` | timestamptz | Yes | |
| `status` | text | No | `'created'` |
| `created_by` | uuid | Yes | |
| `assigned_crew_leader_id` | uuid | Yes | |
| `assigned_inspector_id` | uuid | Yes | |
| `instructions` | text | Yes | |
| `task_template_id` | uuid | Yes | |
| `template_version` | integer | Yes | |
| `rejection_reason` | text | Yes | |
| `cancellation_reason` | text | Yes | |
| `created_at` | timestamptz | No | `now()` |
| `updated_at` | timestamptz | No | `now()` |
| `version` | integer | No | `1` |
| `due_date` | date | Yes | |
| `submitted_at` | timestamptz | Yes | |
| `submitted_by` | text | Yes | |
| `blocked_reason` | text | Yes | |
| `blocked_notes` | text | Yes | |
| `expected_update_date` | date | Yes | |
| `task_feedback` | text | Yes | |
| `inspection_remarks` | text | Yes | |

Primary key: `task_id`.
Foreign keys: `created_by` → `users.id`;
`assigned_crew_leader_id` → `users.id`;
`assigned_inspector_id` → `users.id`.
Check: priority is `low`, `medium`, `high`, or `urgent`.
Check: status is `created`, `assigned`, `accepted`, `in_progress`, `blocked`,
`submitted`, `inspection_pending`, `pending`, `completed`, `verified`,
`rework`, `closed`, or `cancelled`.

### `public.users`

| Column | Type | Null | Default |
|---|---|---:|---|
| `id` | uuid | No | |
| `first_name` | text | No | |
| `last_name` | text | No | |
| `phone` | text | Yes | |
| `email` | text | No | |
| `municipal_id` | text | No | |
| `role` | text | No | |
| `access` | boolean | No | `true` |
| `created_at` | timestamptz | Yes | `now()` |
| `updated_at` | timestamptz | Yes | `now()` |

Primary key: `id`. Unique: `email`, `municipal_id`, `phone`.
Foreign key: `id` → `auth.users.id` (cascade delete).
Check: role is `worker`, `crew_leader`, `inspector`, or `supervisor`.

## Indexes

In addition to primary-key and unique-constraint indexes:

- `task_assignments`: `idx_task_assignments_task (task_id)`,
  `idx_task_assignments_user (user_id)`
- `task_evidence`: `task_evidence_task_id_idx (task_id)`
- `task_status_history`: `task_status_history_task_id_idx (task_id, changed_at)`
- `tasks`: `idx_tasks_crew_leader (assigned_crew_leader_id)`,
  `idx_tasks_due_at (due_at)`, `idx_tasks_inspector (assigned_inspector_id)`,
  `idx_tasks_status (status)`

## Row-level security

RLS is enabled on all six tables; it is not forced.

- `task_assignments`: authenticated users can select their own assignments;
  supervisors can select all assignments.
- `tasks`: authenticated users can select tasks assigned directly to them,
  tasks in their assignment rows, or all tasks if supervisor.
- `task_evidence`: authenticated users can select evidence for assigned tasks.
- `task_status_history`: authenticated users can select history for assigned
  tasks.
- `municipal_id_counters` and `users`: RLS is enabled; no policies were found
  for these tables.

## Task evidence storage

Private bucket: `task-evidence`; no bucket-level size or MIME-type limits.

Policies on `storage.objects`:

- Assigned crew leaders can insert objects into `task-evidence`.
- Assigned inspectors can insert objects into `task-evidence`.
- Assigned users can select objects from `task-evidence`.

## Functions and triggers

Public functions:

- `current_app_role()` → text, SQL, security definer.
- `generate_municipal_id()` → trigger, PL/pgSQL, security definer.
- `handle_new_user()` → trigger, PL/pgSQL, security definer.
- `update_updated_at()` → trigger, PL/pgSQL.

Triggers:

- `auth.users`: `on_auth_user_created` calls `handle_new_user()` after insert.
- `public.tasks`: `update_tasks_updated_at` calls `update_updated_at()` before
  update.
- `public.users`: `set_municipal_id` calls `generate_municipal_id()` before
  insert.

No views were found in `public`. Supabase-managed schemas are present separately
(`auth`, `storage`, `realtime`, `extensions`, `graphql`, `graphql_public`,
`pgbouncer`, `supabase_migrations`, and `vault`).

## Supervisor dashboard schema additions

Migration `20261227140000_supervisor_assignment_audit.sql` was applied to the
linked production project after the catalog snapshot above. It adds the
`public.task_assignment_history` audit table and the
`public.supervisor_update_task_assignments` service-role-only function, plus
supervisor read policies for task evidence, task status history, and task
evidence storage.

Migration `20261228000000_supervisor_create_task.sql` adds the service-role-only
`public.supervisor_create_task` function. It creates a task and its initial
status-history entry atomically. This migration has been applied to the linked
production project.
