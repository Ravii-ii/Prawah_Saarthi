import {
  createClient,
  type SupabaseClient,
} from "https://esm.sh/@supabase/supabase-js@2";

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

function isUuid(value: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
    .test(value);
}

function isIsoDate(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const parsed = Date.parse(`${value}T00:00:00.000Z`);
  return Number.isFinite(parsed) &&
    new Date(parsed).toISOString().slice(0, 10) === value;
}

type EmployeeContact = {
  name: string;
  municipal_id: string;
  phone: string;
};

type SupervisorAuthorization =
  | { profileId: string }
  | { response: Response };

type ReportSubmitterAuthorization =
  | { profileId: string }
  | { response: Response };

async function requireSupervisor(
  request: Request,
  authClient: SupabaseClient,
  adminClient: SupabaseClient,
): Promise<SupervisorAuthorization> {
  const authorization = request.headers.get("Authorization");
  const accessToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!accessToken) {
    return { response: jsonResponse(401, { error: "Authentication is required." }) };
  }

  const { data: authData, error: authError } = await authClient.auth.getUser(
    accessToken,
  );
  if (authError || !authData.user?.email) {
    return { response: jsonResponse(401, { error: "Authentication is required." }) };
  }

  const { data: profile, error: profileError } = await adminClient
    .from("users")
    .select("id,role,access")
    .eq("email", authData.user.email)
    .maybeSingle();
  if (profileError) {
    console.error(
      "login-with-municipal-id: supervisor_profile_lookup_failed",
      profileError.code,
    );
    return { response: unavailable("supervisor_profile_lookup_failed") };
  }
  if (!profile || supportedRole(profile.role) !== "supervisor" || !profile.access) {
    return {
      response: jsonResponse(403, {
        error: "Only active supervisors can use supervisor tools.",
      }),
    };
  }
  return { profileId: String(profile.id) };
}

async function requireReportSubmitter(
  request: Request,
  authClient: SupabaseClient,
  adminClient: SupabaseClient,
): Promise<ReportSubmitterAuthorization> {
  const authorization = request.headers.get("Authorization");
  const accessToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!accessToken) {
    return { response: jsonResponse(401, { error: "Authentication is required." }) };
  }

  const { data: authData, error: authError } = await authClient.auth.getUser(
    accessToken,
  );
  if (authError || !authData.user?.email) {
    return { response: jsonResponse(401, { error: "Authentication is required." }) };
  }

  const { data: profile, error: profileError } = await adminClient
    .from("users")
    .select("id,role,access")
    .eq("email", authData.user.email)
    .maybeSingle();
  if (profileError) {
    console.error(
      "login-with-municipal-id: report_submitter_profile_lookup_failed",
      profileError.code,
    );
    return { response: unavailable("report_submitter_profile_lookup_failed") };
  }
  if (
    !profile ||
    !["crew_leader", "inspector"].includes(supportedRole(profile.role) ?? "") ||
    !profile.access
  ) {
    return {
      response: jsonResponse(403, {
        error: "Only active Crew Leaders and Inspectors can submit reports.",
      }),
    };
  }
  return { profileId: String(profile.id) };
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

  if ("action" in body && body.action === "submit_task_report") {
    const submitterAuth = await requireReportSubmitter(
      request,
      authClient,
      adminClient,
    );
    if ("response" in submitterAuth) return submitterAuth.response;

    const title = typeof body.title === "string" ? body.title.trim() : "";
    const description = typeof body.description === "string"
      ? body.description.trim()
      : "";
    const location = typeof body.location === "string"
      ? body.location.trim()
      : "";
    const priority = typeof body.priority === "string"
      ? body.priority.trim().toLowerCase()
      : "";
    const photoStoragePath = body.photo_storage_path == null
      ? null
      : typeof body.photo_storage_path === "string"
      ? body.photo_storage_path.trim()
      : undefined;

    if (
      !title ||
      title.length > 200 ||
      !description ||
      description.length > 5000 ||
      !location ||
      location.length > 500 ||
      !["low", "medium", "high", "urgent"].includes(priority) ||
      photoStoragePath === undefined
    ) {
      return jsonResponse(400, { error: "Complete the required report details." });
    }

    const { data: report, error } = await adminClient.rpc("submit_task_report", {
      p_submitter_id: submitterAuth.profileId,
      p_title: title,
      p_description: description,
      p_location: location,
      p_priority: priority,
      p_photo_storage_path: photoStoragePath,
    });
    if (error) {
      console.error(
        "login-with-municipal-id: task_report_submit_failed",
        error.code,
      );
      if (error.code === "P0001" || error.code === "22023") {
        return jsonResponse(400, { error: error.message });
      }
      return unavailable("task_report_submit_failed");
    }
    if (typeof report !== "object" || report === null) {
      console.error("login-with-municipal-id: task_report_submit_invalid_result");
      return unavailable("task_report_submit_invalid_result");
    }
    return jsonResponse(201, { report });
  }

  if (
    "action" in body &&
    (body.action === "supervisor_dashboard" ||
      body.action === "supervisor_task_details" ||
      body.action === "supervisor_create_task" ||
      body.action === "supervisor_save_assignments" ||
      body.action === "supervisor_task_reports" ||
      body.action === "supervisor_review_task_report" ||
      body.action === "supervisor_leave_requests" ||
      body.action === "supervisor_review_leave_request")
  ) {
    const supervisorAuth = await requireSupervisor(
      request,
      authClient,
      adminClient,
    );
    if ("response" in supervisorAuth) return supervisorAuth.response;

    if (body.action === "supervisor_leave_requests") {
      const requests: Record<string, unknown>[] = [];
      const pageSize = 500;

      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await adminClient
          .from("leave_requests")
          .select("*")
          .order("created_at", { ascending: false })
          .range(offset, offset + pageSize - 1);
        if (error) {
          console.error(
            "login-with-municipal-id: supervisor_leave_requests_lookup_failed",
            error.code,
          );
          return unavailable("supervisor_leave_requests_lookup_failed");
        }
        requests.push(...(data ?? []));
        if ((data?.length ?? 0) < pageSize) break;
      }

      const employeeIds = [
        ...new Set(
          requests
            .map((leaveRequest) => leaveRequest.user_id)
            .filter((id): id is string => typeof id === "string" && isUuid(id)),
        ),
      ];
      const { data: employees, error: employeesError } = employeeIds.length === 0
        ? { data: [], error: null }
        : await adminClient
          .from("users")
          .select("id,first_name,last_name,municipal_id,role")
          .in("id", employeeIds);
      if (employeesError) {
        console.error(
          "login-with-municipal-id: supervisor_leave_employee_lookup_failed",
          employeesError.code,
        );
        return unavailable("supervisor_leave_employee_lookup_failed");
      }

      const employeesById = new Map<string, Record<string, unknown>>();
      for (const employee of employees ?? []) {
        employeesById.set(String(employee.id), {
          id: employee.id,
          first_name: employee.first_name,
          last_name: employee.last_name,
          municipal_id: employee.municipal_id,
          role: employee.role,
        });
      }
      const supportedEmployeeRoles = new Set([
        "worker",
        "crew_leader",
        "inspector",
      ]);
      return jsonResponse(200, {
        requests: requests.flatMap((leaveRequest) => {
          const employee = employeesById.get(String(leaveRequest.user_id));
          if (
            !employee ||
            typeof employee.role !== "string" ||
            !supportedEmployeeRoles.has(employee.role)
          ) {
            return [];
          }
          return [{ ...leaveRequest, employee }];
        }),
      });
    }

    if (body.action === "supervisor_task_reports") {
      const reports: Record<string, unknown>[] = [];
      const pageSize = 500;

      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await adminClient
          .from("task_reports")
          .select("*")
          .order("created_at", { ascending: false })
          .range(offset, offset + pageSize - 1);
        if (error) {
          console.error(
            "login-with-municipal-id: supervisor_task_reports_lookup_failed",
            error.code,
          );
          return unavailable("supervisor_task_reports_lookup_failed");
        }
        reports.push(...(data ?? []));
        if ((data?.length ?? 0) < pageSize) break;
      }

      const submitterIds = [
        ...new Set(
          reports
            .map((report) => report.submitted_by)
            .filter((id): id is string => typeof id === "string" && isUuid(id)),
        ),
      ];
      const { data: submitters, error: submittersError } =
        submitterIds.length === 0
          ? { data: [], error: null }
          : await adminClient
            .from("users")
            .select("id,first_name,last_name,municipal_id,role")
            .in("id", submitterIds);
      if (submittersError) {
        console.error(
          "login-with-municipal-id: task_report_submitters_lookup_failed",
          submittersError.code,
        );
        return unavailable("task_report_submitters_lookup_failed");
      }

      const submittersById = new Map<string, Record<string, unknown>>();
      for (const submitter of submitters ?? []) {
        if (!["crew_leader", "inspector"].includes(
          supportedRole(submitter.role) ?? "",
        )) continue;
        submittersById.set(String(submitter.id), {
          id: submitter.id,
          first_name: submitter.first_name,
          last_name: submitter.last_name,
          municipal_id: submitter.municipal_id,
          role: submitter.role,
        });
      }
      return jsonResponse(200, {
        reports: reports.flatMap((report) => {
          const submitter = submittersById.get(String(report.submitted_by));
          return submitter ? [{ ...report, submitter }] : [];
        }),
      });
    }

    if (body.action === "supervisor_review_task_report") {
      const reportId = typeof body.report_id === "string"
        ? body.report_id.trim()
        : "";
      const decision = body.decision;
      const rejectionReason = body.rejection_reason;
      if (
        !isUuid(reportId) ||
        (decision !== "accepted" && decision !== "rejected") ||
        (rejectionReason != null && typeof rejectionReason !== "string") ||
        (typeof rejectionReason === "string" &&
          rejectionReason.trim().length > 500) ||
        (decision === "rejected" &&
          (typeof rejectionReason !== "string" ||
            rejectionReason.trim().length === 0))
      ) {
        return jsonResponse(400, { error: "Report decision details are invalid." });
      }

      const title = typeof body.title === "string" ? body.title.trim() : "";
      const department = typeof body.department === "string"
        ? body.department.trim()
        : "";
      const taskType = typeof body.task_type === "string"
        ? body.task_type.trim()
        : "";
      const address = typeof body.address === "string"
        ? body.address.trim()
        : "";
      const description = body.description == null
        ? null
        : typeof body.description === "string"
        ? body.description.trim() || null
        : undefined;
      const instructions = body.instructions == null
        ? null
        : typeof body.instructions === "string"
        ? body.instructions.trim() || null
        : undefined;
      const priority = typeof body.priority === "string"
        ? body.priority.trim().toLowerCase()
        : "";
      const startDate = typeof body.start_date === "string"
        ? body.start_date.trim()
        : null;
      const dueDate = typeof body.due_date === "string"
        ? body.due_date.trim()
        : null;

      if (
        decision === "accepted" &&
        (!title ||
          title.length > 200 ||
          !department ||
          department.length > 150 ||
          !taskType ||
          taskType.length > 150 ||
          !address ||
          address.length > 500 ||
          description === undefined ||
          (description?.length ?? 0) > 5000 ||
          instructions === undefined ||
          (instructions?.length ?? 0) > 5000 ||
          !["low", "medium", "high", "urgent"].includes(priority) ||
          !startDate ||
          !dueDate ||
          !isIsoDate(startDate) ||
          !isIsoDate(dueDate) ||
          dueDate < startDate)
      ) {
        return jsonResponse(400, {
          error: "Complete the required task details and valid dates.",
        });
      }

      const { data, error } = await adminClient.rpc(
        "supervisor_review_task_report",
        {
          p_report_id: reportId,
          p_supervisor_id: supervisorAuth.profileId,
          p_decision: decision,
          p_rejection_reason: typeof rejectionReason === "string"
            ? rejectionReason.trim()
            : null,
          p_title: decision === "accepted" ? title : null,
          p_department: decision === "accepted" ? department : null,
          p_task_type: decision === "accepted" ? taskType : null,
          p_address: decision === "accepted" ? address : null,
          p_description: decision === "accepted" ? description : null,
          p_priority: decision === "accepted" ? priority : null,
          p_start_date: decision === "accepted" ? startDate : null,
          p_due_date: decision === "accepted" ? dueDate : null,
          p_instructions: decision === "accepted" ? instructions : null,
        },
      );
      if (error) {
        console.error(
          "login-with-municipal-id: supervisor_task_report_review_failed",
          error.code,
        );
        if (
          error.code === "P0001" ||
          error.code === "22023" ||
          error.code === "23505"
        ) {
          return jsonResponse(409, { error: error.message });
        }
        return unavailable("supervisor_task_report_review_failed");
      }
      if (
        typeof data !== "object" ||
        data === null ||
        !("report" in data) ||
        !("task" in data)
      ) {
        console.error(
          "login-with-municipal-id: supervisor_task_report_review_invalid_result",
        );
        return unavailable("supervisor_task_report_review_invalid_result");
      }
      return jsonResponse(200, { report: data.report, task: data.task });
    }

    if (body.action === "supervisor_review_leave_request") {
      const requestId = typeof body.request_id === "string"
        ? body.request_id.trim()
        : "";
      const status = body.status;
      const reviewRemark = body.review_remark;
      if (
        !isUuid(requestId) ||
        (status !== "approved" && status !== "rejected") ||
        (reviewRemark != null && typeof reviewRemark !== "string") ||
        (typeof reviewRemark === "string" && reviewRemark.trim().length > 500)
      ) {
        return jsonResponse(400, { error: "Leave decision details are invalid." });
      }

      const { data, error } = await adminClient.rpc(
        "supervisor_review_leave_request",
        {
          p_request_id: requestId,
          p_supervisor_id: supervisorAuth.profileId,
          p_status: status,
          p_review_remark: typeof reviewRemark === "string"
            ? reviewRemark.trim()
            : null,
        },
      );
      if (error) {
        console.error(
          "login-with-municipal-id: supervisor_leave_review_failed",
          error.code,
        );
        if (error.code === "P0001" || error.code === "22023") {
          return jsonResponse(409, { error: error.message });
        }
        return unavailable("supervisor_leave_review_failed");
      }
      if (typeof data !== "object" || data === null) {
        console.error(
          "login-with-municipal-id: supervisor_leave_review_invalid_result",
        );
        return unavailable("supervisor_leave_review_invalid_result");
      }
      return jsonResponse(200, { request: data });
    }

    if (body.action === "supervisor_dashboard") {
      const tasks: Record<string, unknown>[] = [];
      const assignments: Record<string, unknown>[] = [];
      const workforce: Record<string, unknown>[] = [];
      const pageSize = 500;

      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await adminClient
          .from("tasks")
          .select("*")
          .order("updated_at", { ascending: false })
          .range(offset, offset + pageSize - 1);
        if (error) {
          console.error(
            "login-with-municipal-id: supervisor_tasks_lookup_failed",
            error.code,
          );
          return unavailable("supervisor_tasks_lookup_failed");
        }
        tasks.push(...(data ?? []));
        if ((data?.length ?? 0) < pageSize) break;
      }

      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await adminClient
          .from("task_assignments")
          .select("task_id,user_id,assignment_role,assigned_at")
          .order("assigned_at", { ascending: false })
          .range(offset, offset + pageSize - 1);
        if (error) {
          console.error(
            "login-with-municipal-id: supervisor_assignments_lookup_failed",
            error.code,
          );
          return unavailable("supervisor_assignments_lookup_failed");
        }
        assignments.push(...(data ?? []));
        if ((data?.length ?? 0) < pageSize) break;
      }

      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await adminClient
          .from("users")
          .select("id,first_name,last_name,municipal_id,role,access,phone")
          .in("role", ["worker", "crew_leader", "inspector"])
          .order("first_name", { ascending: true })
          .range(offset, offset + pageSize - 1);
        if (error) {
          console.error(
            "login-with-municipal-id: supervisor_workforce_lookup_failed",
            error.code,
          );
          return unavailable("supervisor_workforce_lookup_failed");
        }
        workforce.push(...(data ?? []));
        if ((data?.length ?? 0) < pageSize) break;
      }

      return jsonResponse(200, { tasks, assignments, workforce });
    }

    if (body.action === "supervisor_create_task") {
      const title = typeof body.title === "string" ? body.title.trim() : "";
      const department = typeof body.department === "string"
        ? body.department.trim()
        : "";
      const taskType = typeof body.task_type === "string"
        ? body.task_type.trim()
        : "";
      const address = typeof body.address === "string"
        ? body.address.trim()
        : "";
      const description = body.description == null
        ? null
        : typeof body.description === "string"
        ? body.description.trim() || null
        : undefined;
      const instructions = body.instructions == null
        ? null
        : typeof body.instructions === "string"
        ? body.instructions.trim() || null
        : undefined;
      const priority = typeof body.priority === "string"
        ? body.priority.trim().toLowerCase()
        : "";
      const startDate = typeof body.start_date === "string"
        ? body.start_date.trim()
        : null;
      const dueDate = typeof body.due_date === "string"
        ? body.due_date.trim()
        : null;

      if (
        !title ||
        title.length > 200 ||
        !department ||
        department.length > 150 ||
        !taskType ||
        taskType.length > 150 ||
        !address ||
        address.length > 500 ||
        description === undefined ||
        (description?.length ?? 0) > 5000 ||
        instructions === undefined ||
        (instructions?.length ?? 0) > 5000 ||
        !["low", "medium", "high", "urgent"].includes(priority) ||
        !startDate ||
        !isIsoDate(startDate) ||
        !dueDate ||
        !isIsoDate(dueDate) ||
        dueDate < startDate
      ) {
        return jsonResponse(400, {
          error: "Complete the required task details and valid dates.",
        });
      }

      const { data: createdTask, error: createError } = await adminClient.rpc(
        "supervisor_create_task",
        {
          p_supervisor_id: supervisorAuth.profileId,
          p_title: title,
          p_department: department,
          p_service_type: null,
          p_task_type: taskType,
          p_address: address,
          p_description: description,
          p_priority: priority,
          p_start_date: startDate,
          p_due_date: dueDate,
          p_instructions: instructions,
        },
      );
      if (createError) {
        console.error(
          "login-with-municipal-id: supervisor_task_create_failed",
          createError.code,
        );
        if (createError.code === "P0001" || createError.code === "22023") {
          return jsonResponse(409, { error: createError.message });
        }
        return unavailable("supervisor_task_create_failed");
      }
      const task = Array.isArray(createdTask) ? createdTask[0] : createdTask;
      if (typeof task !== "object" || task === null) {
        console.error("login-with-municipal-id: supervisor_task_create_invalid_result");
        return unavailable("supervisor_task_create_invalid_result");
      }
      return jsonResponse(201, { task });
    }

    if (body.action === "supervisor_task_details") {
      const taskId = typeof body.task_id === "string" ? body.task_id.trim() : "";
      if (!isUuid(taskId)) {
        return jsonResponse(400, { error: "A task ID is required." });
      }

      const { data: task, error: taskError } = await adminClient
        .from("tasks")
        .select("*")
        .eq("task_id", taskId)
        .maybeSingle();
      if (taskError) {
        console.error(
          "login-with-municipal-id: supervisor_task_lookup_failed",
          taskError.code,
        );
        return unavailable("supervisor_task_lookup_failed");
      }
      if (!task) return jsonResponse(404, { error: "Task was not found." });

      const [
        assignmentsResult,
        assignmentHistoryResult,
        statusHistoryResult,
        evidenceResult,
      ] = await Promise.all([
        adminClient
          .from("task_assignments")
          .select("task_id,user_id,assignment_role,assigned_at")
          .eq("task_id", taskId)
          .order("assigned_at", { ascending: true }),
        adminClient
          .from("task_assignment_history")
          .select(
            "history_id,assignment_role,previous_user_id,new_user_id,changed_by,changed_at",
          )
          .eq("task_id", taskId)
          .order("changed_at", { ascending: false }),
        adminClient
          .from("task_status_history")
          .select(
            "history_id,task_id,previous_status,new_status,changed_by,changed_at,reason,notes",
          )
          .eq("task_id", taskId)
          .order("changed_at", { ascending: false }),
        adminClient
          .from("task_evidence")
          .select(
            "evidence_id,task_id,image_storage_path,latitude,longitude,captured_at,captured_address,uploaded_by",
          )
          .eq("task_id", taskId)
          .order("captured_at", { ascending: true }),
      ]);
      const detailErrors = [
        assignmentsResult.error,
        assignmentHistoryResult.error,
        statusHistoryResult.error,
        evidenceResult.error,
      ];
      const failedDetail = detailErrors.find((error) => error != null);
      if (failedDetail) {
        console.error(
          "login-with-municipal-id: supervisor_task_details_lookup_failed",
          failedDetail.code,
        );
        return unavailable("supervisor_task_details_lookup_failed");
      }

      const assignmentHistory = assignmentHistoryResult.data ?? [];
      const statusHistory = statusHistoryResult.data ?? [];
      const evidence = evidenceResult.data ?? [];
      const personIds = [
        ...(assignmentsResult.data ?? []).map((row) => row.user_id),
        ...assignmentHistory.flatMap((row) => [
          row.previous_user_id,
          row.new_user_id,
          row.changed_by,
        ]),
        ...statusHistory.map((row) => row.changed_by),
        ...evidence.map((row) => row.uploaded_by),
      ].filter((id): id is string => typeof id === "string" && id.length > 0);
      const uniquePersonIds = [...new Set(personIds)];
      const validPersonIds = uniquePersonIds.filter(isUuid);
      const { data: people, error: peopleError } = validPersonIds.length === 0
        ? { data: [], error: null }
        : await adminClient
          .from("users")
          .select("id,first_name,last_name,municipal_id,role,access,phone")
          .in("id", validPersonIds);
      if (peopleError) {
        console.error(
          "login-with-municipal-id: supervisor_task_people_lookup_failed",
          peopleError.code,
        );
        return unavailable("supervisor_task_people_lookup_failed");
      }

      return jsonResponse(200, {
        task,
        assignments: assignmentsResult.data ?? [],
        assignment_history: assignmentHistory,
        status_history: statusHistory,
        evidence,
        people: people ?? [],
      });
    }

    const taskId = typeof body.task_id === "string" ? body.task_id.trim() : "";
    const rawWorkerIds = body.worker_ids;
    if (
      !taskId ||
      !isUuid(taskId) ||
      !Array.isArray(rawWorkerIds) ||
      rawWorkerIds.some((id) => typeof id !== "string" || !isUuid(id)) ||
      rawWorkerIds.length > 100
    ) {
      return jsonResponse(400, { error: "Assignment details are invalid." });
    }
    const workerIds = [...new Set(rawWorkerIds as string[])];
    const crewLeaderId = body.crew_leader_id == null
      ? null
      : typeof body.crew_leader_id === "string"
      ? body.crew_leader_id
      : undefined;
    const inspectorId = body.inspector_id == null
      ? null
      : typeof body.inspector_id === "string"
      ? body.inspector_id
      : undefined;
    if (
      crewLeaderId === undefined ||
      inspectorId === undefined ||
      (crewLeaderId !== null && !isUuid(crewLeaderId)) ||
      (inspectorId !== null && !isUuid(inspectorId))
    ) {
      return jsonResponse(400, { error: "Assignment details are invalid." });
    }

    const { error: saveError } = await adminClient.rpc(
      "supervisor_update_task_assignments",
      {
        p_task_id: taskId,
        p_supervisor_id: supervisorAuth.profileId,
        p_worker_ids: workerIds,
        p_crew_leader_id: crewLeaderId,
        p_inspector_id: inspectorId,
      },
    );
    if (saveError) {
      console.error(
        "login-with-municipal-id: supervisor_assignment_save_failed",
        saveError.code,
      );
      if (saveError.code === "P0001" || saveError.code === "22023") {
        return jsonResponse(409, { error: saveError.message });
      }
      return unavailable("supervisor_assignment_save_failed");
    }
    return jsonResponse(200, { saved: true });
  }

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
      .select("id,first_name,last_name,municipal_id,phone,role")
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
      municipal_id: typeof profile.municipal_id === "string"
        ? profile.municipal_id
        : "",
      phone: typeof profile.phone === "string" ? profile.phone : "",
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
