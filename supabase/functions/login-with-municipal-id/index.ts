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
        worker_names: string[];
      }
    >(
      authorizedTaskIds.map((taskId) => [
        taskId,
        {
          task_id: taskId,
          crew_leader_assigned: false,
          crew_leader_name: "",
          worker_names: [],
        },
      ]),
    );

    const leaderIdByTask = new Map<string, string>();
    const workerIdsByTask = new Map<string, Set<string>>();
    if (role === "worker" && authorizedTaskIds.length > 0) {
      const { data: tasks, error: tasksError } = await adminClient
        .from("tasks")
        .select("task_id,assigned_crew_leader_id")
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
        if (taskId && leaderId) leaderIdByTask.set(taskId, leaderId);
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
    } else if (role === "crew_leader" && authorizedTaskIds.length > 0) {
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
    const nameById = new Map<string, string>();
    if (relatedUserIds.length > 0) {
      const { data: relatedUsers, error: relatedUsersError } = await adminClient
        .from("users")
        .select("id,first_name,last_name,municipal_id")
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
        nameById.set(String(user.id), name || fallback);
      }
    }

    for (const team of teams.values()) {
      if (role === "worker") {
        const leaderId = leaderIdByTask.get(team.task_id);
        team.crew_leader_assigned = leaderId != null;
        team.crew_leader_name = leaderId ? nameById.get(leaderId) ?? "" : "";
      } else if (role === "crew_leader") {
        team.worker_names = [
          ...(workerIdsByTask.get(team.task_id) ?? new Set<string>()),
        ]
          .map((workerId) => nameById.get(workerId) ?? "")
          .filter((name) => name.length > 0);
      }
    }

    return jsonResponse(200, { teams: [...teams.values()] });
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
