import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const invalidCredentials = {
  error: "Invalid Email / Municipal ID or Password.",
  code: "invalid_credentials",
};

function jsonResponse(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function unavailable(code: string) {
  console.error(`login-with-municipal-id: ${code}`);
  return jsonResponse(503, {
    error: "Authentication service is unavailable.",
    code,
  });
}

function supportedRole(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const normalized = value.trim().toLowerCase().replace(/[\s-]+/g, "_");
  switch (normalized) {
    case "worker":
    case "field_worker":
      return "worker";
    case "crew_leader":
      return "crew_leader";
    case "inspector":
      return "inspector";
    case "supervisor":
    case "dispatcher":
    case "supervisor/dispatcher":
      return "supervisor";
    default:
      return null;
  }
}

type EmployeeContact = {
  name: string;
  municipal_id: string;
  phone: string;
};

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (request.method !== "POST") {
    return jsonResponse(405, { error: "Method not allowed." });
  }

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return jsonResponse(400, { error: "Invalid request." });
  }

  if (typeof body !== "object" || body === null) {
    return jsonResponse(400, { error: "Invalid request." });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const publishableKey =
    request.headers.get("apikey") ??
    Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
    Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !publishableKey || !serviceRoleKey) {
    return unavailable("missing_runtime_configuration");
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const authClient = createClient(supabaseUrl, publishableKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  if ("action" in body && body.action === "profile") {
    const authorization = request.headers.get("Authorization");
    const accessToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!accessToken) {
      return jsonResponse(401, { error: "Authentication is required." });
    }

    const { data: authData, error: authError } = await authClient.auth.getUser(
      accessToken,
    );
    if (authError || !authData.user?.email) {
      return jsonResponse(401, { error: "Authentication is required." });
    }

    const { data: profile, error: profileError } = await adminClient
      .from("users")
      .select("id,first_name,last_name,role")
      .eq("email", authData.user.email)
      .maybeSingle();

    if (profileError) {
      console.error(
        "login-with-municipal-id: profile_lookup_failed",
        profileError.code,
      );
      return unavailable("profile_lookup_failed");
    }
    if (!profile) {
      return jsonResponse(404, {
        error: "No employee profile matches the authenticated account.",
        code: "profile_not_found",
      });
    }

    const role = supportedRole(profile.role);
    if (!role) {
      return jsonResponse(409, {
        error: "The employee profile has no supported role.",
        code: "profile_role_invalid",
      });
    }

    return jsonResponse(200, {
      profile_id: String(profile.id),
      role,
      first_name: typeof profile.first_name === "string"
        ? profile.first_name
        : "",
      last_name: typeof profile.last_name === "string"
        ? profile.last_name
        : "",
    });
  }

  if ("action" in body && body.action === "task_team") {
    if (!("task_ids" in body) || !Array.isArray(body.task_ids)) {
      return jsonResponse(400, { error: "Task IDs are required." });
    }

    const requestedTaskIds = [
      ...new Set(
        body.task_ids.filter(
          (taskId): taskId is string =>
            typeof taskId === "string" && taskId.trim().length > 0,
        ),
      ),
    ];
    if (requestedTaskIds.length > 100) {
      return jsonResponse(400, { error: "Too many task IDs were requested." });
    }
    if (requestedTaskIds.length === 0) {
      return jsonResponse(200, { teams: [] });
    }

    const authorization = request.headers.get("Authorization");
    const accessToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!accessToken) {
      return jsonResponse(401, { error: "Authentication is required." });
    }

    const { data: authData, error: authError } = await authClient.auth.getUser(
      accessToken,
    );
    if (authError || !authData.user?.email) {
      return jsonResponse(401, { error: "Authentication is required." });
    }

    const { data: profile, error: profileError } = await adminClient
      .from("users")
      .select("id,role")
      .eq("email", authData.user.email)
      .maybeSingle();
    if (profileError || !profile) {
      console.error(
        "login-with-municipal-id: task_team_profile_lookup_failed",
        profileError?.code ?? "profile_not_found",
      );
      return unavailable("task_team_profile_lookup_failed");
    }

    const role = supportedRole(profile.role);
    if (!role) {
      return jsonResponse(409, {
        error: "The employee profile has no supported role.",
        code: "profile_role_invalid",
      });
    }

    const { data: ownAssignments, error: ownAssignmentsError } =
      await adminClient
        .from("task_assignments")
        .select("task_id")
        .eq("user_id", String(profile.id))
        .eq("assignment_role", role)
        .in("task_id", requestedTaskIds);
    if (ownAssignmentsError) {
      console.error(
        "login-with-municipal-id: task_team_assignment_lookup_failed",
        ownAssignmentsError.code,
      );
      return unavailable("task_team_assignment_lookup_failed");
    }

    const authorizedTaskIds = [
      ...new Set((ownAssignments ?? []).map((assignment) => assignment.task_id)),
    ].filter((taskId): taskId is string => typeof taskId === "string");
    const teams = new Map<
      string,
      {
        task_id: string;
        crew_leader_assigned: boolean;
        crew_leader_name: string;
        inspector_id: string | null;
        worker_names: string[];
        crew_leader: EmployeeContact | null;
        workers: EmployeeContact[];
      }
    >(
      authorizedTaskIds.map((taskId) => [
        taskId,
        {
          task_id: taskId,
          crew_leader_assigned: false,
          crew_leader_name: "",
          inspector_id: null,
          worker_names: [],
          crew_leader: null,
          workers: [],
        },
      ]),
    );

    const leaderIdByTask = new Map<string, string>();
    const inspectorIdByTask = new Map<string, string>();
    const workerIdsByTask = new Map<string, Set<string>>();
    if (authorizedTaskIds.length > 0) {
      const { data: tasks, error: tasksError } = await adminClient
        .from("tasks")
        .select("task_id,assigned_crew_leader_id,assigned_inspector_id")
        .in("task_id", authorizedTaskIds);
      if (tasksError) {
        console.error(
          "login-with-municipal-id: task_team_task_lookup_failed",
          tasksError.code,
        );
        return unavailable("task_team_task_lookup_failed");
      }

      for (const task of tasks ?? []) {
        const taskId = typeof task.task_id === "string" ? task.task_id : null;
        const leaderId = typeof task.assigned_crew_leader_id === "string"
          ? task.assigned_crew_leader_id
          : null;
        const inspectorId = typeof task.assigned_inspector_id === "string"
          ? task.assigned_inspector_id
          : null;
        if (taskId && leaderId) leaderIdByTask.set(taskId, leaderId);
        if (taskId && inspectorId) {
          inspectorIdByTask.set(taskId, inspectorId);
        }
      }

      const { data: leaderAssignments, error: leaderAssignmentsError } =
        await adminClient
          .from("task_assignments")
          .select("task_id,user_id")
          .in("task_id", authorizedTaskIds)
          .eq("assignment_role", "crew_leader");
      if (leaderAssignmentsError) {
        console.error(
          "login-with-municipal-id: task_team_leader_lookup_failed",
          leaderAssignmentsError.code,
        );
        return unavailable("task_team_leader_lookup_failed");
      }

      for (const assignment of leaderAssignments ?? []) {
        const taskId = typeof assignment.task_id === "string"
          ? assignment.task_id
          : null;
        const leaderId = typeof assignment.user_id === "string"
          ? assignment.user_id
          : null;
        if (taskId && leaderId && !leaderIdByTask.has(taskId)) {
          leaderIdByTask.set(taskId, leaderId);
        }
      }

      const { data: inspectorAssignments, error: inspectorAssignmentsError } =
        await adminClient
          .from("task_assignments")
          .select("task_id,user_id")
          .in("task_id", authorizedTaskIds)
          .eq("assignment_role", "inspector");
      if (inspectorAssignmentsError) {
        console.error(
          "login-with-municipal-id: task_team_inspector_lookup_failed",
          inspectorAssignmentsError.code,
        );
        return unavailable("task_team_inspector_lookup_failed");
      }

      for (const assignment of inspectorAssignments ?? []) {
        const taskId = typeof assignment.task_id === "string"
          ? assignment.task_id
          : null;
        const inspectorId = typeof assignment.user_id === "string"
          ? assignment.user_id
          : null;
        if (taskId && inspectorId && !inspectorIdByTask.has(taskId)) {
          inspectorIdByTask.set(taskId, inspectorId);
        }
      }
    }

    if (authorizedTaskIds.length > 0) {
      const { data: workerAssignments, error: workerAssignmentsError } =
        await adminClient
          .from("task_assignments")
          .select("task_id,user_id")
          .in("task_id", authorizedTaskIds)
          .eq("assignment_role", "worker");
      if (workerAssignmentsError) {
        console.error(
          "login-with-municipal-id: task_team_worker_lookup_failed",
          workerAssignmentsError.code,
        );
        return unavailable("task_team_worker_lookup_failed");
      }

      for (const assignment of workerAssignments ?? []) {
        const taskId = typeof assignment.task_id === "string"
          ? assignment.task_id
          : null;
        const workerId = typeof assignment.user_id === "string"
          ? assignment.user_id
          : null;
        if (taskId && workerId) {
          const workerIds = workerIdsByTask.get(taskId) ?? new Set<string>();
          workerIds.add(workerId);
          workerIdsByTask.set(taskId, workerIds);
        }
      }
    }

    const relatedUserIds = [
      ...new Set([
        ...leaderIdByTask.values(),
        ...[...workerIdsByTask.values()].flatMap((ids) => [...ids]),
      ]),
    ];
    const contactById = new Map<string, EmployeeContact>();
    if (relatedUserIds.length > 0) {
      const { data: relatedUsers, error: relatedUsersError } = await adminClient
        .from("users")
        .select("id,first_name,last_name,municipal_id,phone")
        .in("id", [...new Set(relatedUserIds)]);
      if (relatedUsersError) {
        console.error(
          "login-with-municipal-id: task_team_user_lookup_failed",
          relatedUsersError.code,
        );
        return unavailable("task_team_user_lookup_failed");
      }

      for (const user of relatedUsers ?? []) {
        const name = [
          user.first_name,
          user.last_name,
        ].filter((part): part is string =>
          typeof part === "string" && part.trim().length > 0
        ).map((part) => part.trim()).join(" ");
        const fallback = typeof user.municipal_id === "string"
          ? user.municipal_id
          : "";
        contactById.set(String(user.id), {
          name: name || fallback || "Employee",
          municipal_id: fallback,
          phone: typeof user.phone === "string" ? user.phone : "",
        });
      }
    }

    for (const team of teams.values()) {
      const leaderId = leaderIdByTask.get(team.task_id);
      const leader = leaderId ? contactById.get(leaderId) ?? null : null;
      team.crew_leader_assigned = leaderId != null;
      team.crew_leader_name = leader?.name ?? "";
      team.inspector_id = inspectorIdByTask.get(team.task_id) ?? null;
      team.crew_leader = leader
        ? {
          ...leader,
          phone: role === "worker" || role === "inspector" ? leader.phone : "",
        }
        : null;
      team.workers = [
        ...(workerIdsByTask.get(team.task_id) ?? new Set<string>()),
      ]
        .map((workerId) => contactById.get(workerId))
        .filter((contact): contact is EmployeeContact => contact != null)
        .map((contact) => ({
          ...contact,
          phone: role === "crew_leader" || role === "inspector"
            ? contact.phone
            : "",
        }));
      team.worker_names = team.workers.map((worker) => worker.name);
    }

    return jsonResponse(200, { teams: [...teams.values()] });
  }

  if ("action" in body && body.action === "task_transition") {
    const authorization = request.headers.get("Authorization");
    const accessToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!accessToken) {
      return jsonResponse(401, { error: "Authentication is required." });
    }

    const taskId =
      "task_id" in body && typeof body.task_id === "string"
        ? body.task_id.trim()
        : "";
    const transition =
      "transition" in body && typeof body.transition === "string"
        ? body.transition.trim().toLowerCase().replace(/[\s-]+/g, "_")
        : "";
    if (!taskId || !transition) {
      return jsonResponse(400, { error: "Task and transition are required." });
    }

    const { data: authData, error: authError } = await authClient.auth.getUser(
      accessToken,
    );
    if (authError || !authData.user?.email) {
      return jsonResponse(401, { error: "Authentication is required." });
    }

    const { data: profile, error: profileError } = await adminClient
      .from("users")
      .select("id,role")
      .eq("email", authData.user.email)
      .maybeSingle();
    if (profileError || !profile) {
      return jsonResponse(403, { error: "Employee profile unavailable." });
    }

    const role = supportedRole(profile.role);
    const isCrewLeaderTransition = role === "crew_leader" &&
      ["in_progress", "blocked", "submitted"].includes(transition);
    const isInspectorTransition = role === "inspector" &&
      ["rework", "verified"].includes(transition);
    if (!isCrewLeaderTransition && !isInspectorTransition) {
      return jsonResponse(403, {
        error: "This role cannot perform the requested task transition.",
      });
    }

    const profileId = String(profile.id);
    const assignmentRole = role === "crew_leader" ? "crew_leader" : "inspector";
    const { data: assignment, error: assignmentError } = await adminClient
      .from("task_assignments")
      .select("task_id")
      .eq("task_id", taskId)
      .eq("user_id", profileId)
      .eq("assignment_role", assignmentRole)
      .maybeSingle();
    if (assignmentError || !assignment) {
      return jsonResponse(403, {
        error: "The authenticated user is not assigned to this task.",
      });
    }

    const { data: task, error: taskError } = await adminClient
      .from("tasks")
      .select("*")
      .eq("task_id", taskId)
      .maybeSingle();
    if (taskError || !task) {
      return jsonResponse(404, { error: "Task is unavailable." });
    }
    const assignedProfileId = role === "crew_leader"
      ? task.assigned_crew_leader_id
      : task.assigned_inspector_id;
    if (
      typeof assignedProfileId === "string" &&
      assignedProfileId &&
      assignedProfileId !== profileId
    ) {
      return jsonResponse(403, {
        error: "The authenticated user is not the assigned task reviewer.",
      });
    }

    const previousStatus =
      typeof task.status === "string"
        ? task.status.trim().toLowerCase().replace(/[\s-]+/g, "_")
        : "";
    const now = new Date().toISOString();
    const targetStatus = transition === "submitted"
      ? "inspection_pending"
      : transition === "rework"
      ? "pending"
      : transition === "verified"
      ? "completed"
      : transition;
    let updates: Record<string, unknown> = {
      status: targetStatus,
      updated_at: now,
    };
    const details =
      "details" in body && typeof body.details === "object" && body.details
        ? body.details as Record<string, unknown>
        : {};

    if (transition === "in_progress") {
      if (
        previousStatus !== "created" &&
        previousStatus !== "assigned" &&
        previousStatus !== "accepted" &&
        previousStatus !== "pending" &&
        previousStatus !== "blocked"
      ) {
        return jsonResponse(409, {
          error: "This task cannot be started from its current status.",
        });
      }
      updates = {
        ...updates,
        ...(typeof details.feedback === "string"
          ? { task_feedback: details.feedback.trim() }
          : {}),
      };
    } else if (transition === "blocked") {
      if (previousStatus !== "in_progress") {
        return jsonResponse(409, {
          error: "Only an in-progress task can be marked blocked.",
        });
      }
      const reason =
        typeof details.blocked_reason === "string"
          ? details.blocked_reason.trim()
          : "";
      if (!reason) {
        return jsonResponse(400, {
          error: "A blocking reason is required.",
        });
      }
      updates = {
        ...updates,
        blocked_reason: reason,
        task_feedback: reason,
        blocked_notes:
          typeof details.blocked_notes === "string"
            ? details.blocked_notes.trim()
            : null,
        expected_update_date: expectedDate,
      };
    } else if (transition === "submitted") {
      if (previousStatus !== "in_progress") {
        return jsonResponse(409, {
          error: "Only an in-progress task can be submitted.",
        });
      }
      if (!Array.isArray(details.evidence)) {
        return jsonResponse(400, { error: "Completion evidence is required." });
      }
      const evidence = details.evidence as unknown[];
      if (evidence.length < 1 || evidence.length > 3) {
        return jsonResponse(400, {
          error: "A task requires 1 to 3 completion images.",
        });
      }
      for (const item of evidence) {
        if (
          typeof item !== "object" ||
          item === null ||
          typeof (item as Record<string, unknown>).image_storage_path !== "string" ||
          typeof (item as Record<string, unknown>).latitude !== "number" ||
          typeof (item as Record<string, unknown>).longitude !== "number" ||
          typeof (item as Record<string, unknown>).captured_at !== "string" ||
          typeof (item as Record<string, unknown>).captured_address !== "string"
        ) {
          return jsonResponse(400, {
            error: "Every image requires storage path and GPS metadata.",
          });
        }
        const row = item as Record<string, unknown>;
        const storagePath = row.image_storage_path as string;
        const latitude = row.latitude as number;
        const longitude = row.longitude as number;
        if (
          !storagePath.startsWith(`${taskId}/`) ||
          !(row.captured_address as string).trim() ||
          !Number.isFinite(latitude) ||
          latitude < -90 ||
          latitude > 90 ||
          !Number.isFinite(longitude) ||
          longitude < -180 ||
          longitude > 180
        ) {
          return jsonResponse(400, {
            error: "Evidence must belong to this task and include valid GPS coordinates.",
          });
        }
      }
      updates = {
        ...updates,
        submitted_at: now,
        submitted_by: profileId,
        task_feedback:
          typeof details.feedback === "string" ? details.feedback.trim() : null,
      };
    } else if (isInspectorTransition) {
      if (
        previousStatus !== "inspection_pending" &&
        previousStatus !== "submitted"
      ) {
        return jsonResponse(409, {
          error: "Only a submitted task can be inspected.",
        });
      }

      const evidence = details.evidence === undefined
        ? []
        : details.evidence;
      if (!Array.isArray(evidence) || evidence.length > 3) {
        return jsonResponse(400, {
          error: "Inspection evidence must contain at most 3 images.",
        });
      }
      for (const item of evidence) {
        if (
          typeof item !== "object" ||
          item === null ||
          typeof (item as Record<string, unknown>).image_storage_path !== "string" ||
          typeof (item as Record<string, unknown>).latitude !== "number" ||
          typeof (item as Record<string, unknown>).longitude !== "number" ||
          typeof (item as Record<string, unknown>).captured_at !== "string" ||
          typeof (item as Record<string, unknown>).captured_address !== "string"
        ) {
          return jsonResponse(400, {
            error: "Every inspection image requires storage path and GPS metadata.",
          });
        }
        const row = item as Record<string, unknown>;
        const storagePath = row.image_storage_path as string;
        const latitude = row.latitude as number;
        const longitude = row.longitude as number;
        if (
          !storagePath.startsWith(`${taskId}/`) ||
          !(row.captured_address as string).trim() ||
          !Number.isFinite(latitude) ||
          latitude < -90 ||
          latitude > 90 ||
          !Number.isFinite(longitude) ||
          longitude < -180 ||
          longitude > 180
        ) {
          return jsonResponse(400, {
            error: "Inspection evidence must belong to this task and include valid GPS coordinates.",
          });
        }
      }
      updates = {
        ...updates,
        inspection_remarks:
          typeof details.remarks === "string" ? details.remarks.trim() : null,
      };
    } else {
      return jsonResponse(400, {
        error: "Unsupported task transition.",
      });
    }

    let evidenceRows: Record<string, unknown>[] = [];
    if (transition === "submitted" || isInspectorTransition) {
      const evidence = Array.isArray(details.evidence) ? details.evidence : [];
      evidenceRows = evidence.map((item) => {
        const evidence = item as Record<string, unknown>;
        return {
          task_id: taskId,
          image_storage_path: evidence.image_storage_path,
          latitude: evidence.latitude,
          longitude: evidence.longitude,
          captured_at: evidence.captured_at,
          captured_address: evidence.captured_address,
          uploaded_by: profileId,
        };
      });
      if (evidenceRows.length > 0) {
        const { error: evidenceError } = await adminClient
          .from("task_evidence")
          .insert(evidenceRows);
        if (evidenceError) {
          console.error(
            "login-with-municipal-id: task_evidence_insert_failed",
            evidenceError.code,
          );
          return unavailable("task_evidence_insert_failed");
        }
      }
    }

    const cleanupEvidence = async () => {
      if (evidenceRows.length === 0) return;
      const paths = evidenceRows.map(
        (evidence) => evidence.image_storage_path as string,
      );
      const { error: rowsCleanupError } = await adminClient
        .from("task_evidence")
        .delete()
        .eq("task_id", taskId)
        .in("image_storage_path", paths);
      if (rowsCleanupError) {
        console.error(
          "login-with-municipal-id: task_evidence_cleanup_failed",
          rowsCleanupError.code,
        );
      }
      const { error: filesCleanupError } = await adminClient.storage
        .from("task-evidence")
        .remove(paths);
      if (filesCleanupError) {
        console.error(
          "login-with-municipal-id: task_evidence_file_cleanup_failed",
          filesCleanupError.message,
        );
      }
    };

    const { data: updatedTask, error: updateError } = await adminClient
      .from("tasks")
      .update(updates)
      .eq("task_id", taskId)
      .eq("status", task.status)
      .select("*")
      .maybeSingle();
    if (updateError || !updatedTask) {
      await cleanupEvidence();
      return jsonResponse(409, {
        error: "Task status changed concurrently or is unavailable.",
      });
    }

    const { error: historyError } = await adminClient
      .from("task_status_history")
      .insert({
      task_id: taskId,
      previous_status: task.status,
      new_status: targetStatus,
      changed_by: profileId,
      changed_at: now,
      reason:
        typeof details.blocked_reason === "string"
          ? details.blocked_reason
          : typeof details.remarks === "string" && transition === "rework"
          ? details.remarks.trim()
          : null,
      notes:
        typeof details.blocked_notes === "string"
          ? details.blocked_notes
          : typeof details.remarks === "string"
          ? details.remarks.trim()
          : null,
      });
    if (historyError) {
      console.error(
        "login-with-municipal-id: task_status_history_insert_failed",
        historyError.code,
      );
      const rollbackUpdates: Record<string, unknown> = {
        status: task.status,
        updated_at: task.updated_at,
      };
      const originalTask = task as Record<string, unknown>;
      for (const column of Object.keys(updates)) {
        if (column !== "status" && column !== "updated_at") {
          rollbackUpdates[column] = originalTask[column] ?? null;
        }
      }
      const { data: rolledBackTask, error: rollbackError } = await adminClient
        .from("tasks")
        .update(rollbackUpdates)
        .eq("task_id", taskId)
        .eq("status", targetStatus)
        .eq("updated_at", now)
        .select("task_id")
        .maybeSingle();
      if (rollbackError || !rolledBackTask) {
        console.error(
          "login-with-municipal-id: task_status_rollback_failed",
          rollbackError?.code ?? "task_not_restored",
        );
      }
      await cleanupEvidence();
      return unavailable("task_status_history_insert_failed");
    }

    return jsonResponse(200, { task: updatedTask });
  }

  if (
    !("municipal_id" in body) ||
    !("password" in body) ||
    typeof body.municipal_id !== "string" ||
    typeof body.password !== "string"
  ) {
    return jsonResponse(400, { error: "Invalid request." });
  }

  const municipalId = body.municipal_id.trim().toUpperCase();
  const password = body.password;
  if (!/^(WRK|INS|SUP|CL)-\d{3}$/.test(municipalId) || password.length === 0) {
    return jsonResponse(401, invalidCredentials);
  }

  const { data: user, error: userLookupError } = await adminClient
    .from("users")
    .select("id,email,first_name,last_name,role")
    .eq("municipal_id", municipalId)
    .maybeSingle();

  if (userLookupError) {
    console.error(
      "login-with-municipal-id: user_lookup_failed",
      userLookupError.code,
    );
    return unavailable("user_lookup_failed");
  }
  if (typeof user?.email !== "string" || user.email.length === 0) {
    return jsonResponse(401, invalidCredentials);
  }

  const role = supportedRole(user.role);
  if (!role) {
    return jsonResponse(409, {
      error: "The employee profile has no supported role.",
      code: "profile_role_invalid",
    });
  }

  const firstName =
    typeof user.first_name === "string" ? user.first_name.trim() : "";
  const lastName =
    typeof user.last_name === "string" ? user.last_name.trim() : "";

  try {
    const { data, error } = await authClient.auth.signInWithPassword({
      email: user.email,
      password,
    });

    if (error) {
      const status = error.status ?? 0;
      return status >= 500
        ? unavailable("auth_provider_unavailable")
        : jsonResponse(401, invalidCredentials);
    }
    if (!data.session) {
      return unavailable("auth_session_missing");
    }

    const appMetadataError = await adminClient.auth.admin.updateUserById(
      data.session.user.id,
      {
        app_metadata: {
          ...data.session.user.app_metadata,
          role,
          employee_profile_id: String(user.id),
        },
      },
    );
    if (appMetadataError.error) {
      console.error(
        "login-with-municipal-id: role_update_failed",
        appMetadataError.error.code,
      );
      return unavailable("role_update_failed");
    }

    return jsonResponse(200, {
      access_token: data.session.access_token,
      refresh_token: data.session.refresh_token,
      first_name: firstName,
      last_name: lastName,
      role,
      profile_id: String(user.id),
    });
  } catch (error) {
    console.error(
      "login-with-municipal-id: auth_request_failed",
      error instanceof Error ? error.name : "unknown",
    );
    return unavailable("auth_request_failed");
  }
});
