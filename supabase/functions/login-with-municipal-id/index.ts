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

function jsonResponse(status: number, body: Record<string, string>) {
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

  if (
    typeof body !== "object" ||
    body === null ||
    !("municipal_id" in body) ||
    !("password" in body) ||
    typeof body.municipal_id !== "string" ||
    typeof body.password !== "string"
  ) {
    return jsonResponse(400, { error: "Invalid request." });
  }

  const municipalId = body.municipal_id.trim().toUpperCase();
  const password = body.password;
  if (!/^WRK-\d{3}$/.test(municipalId) || password.length === 0) {
    return jsonResponse(401, invalidCredentials);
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

  const { data: profile, error: profileError } = await adminClient
    .from("profiles")
    .select("id")
    .eq("municipal_id", municipalId)
    .maybeSingle();

  if (profileError) {
    console.error(
      "login-with-municipal-id: profile_lookup_failed",
      profileError.code,
    );
    return unavailable("profile_lookup_failed");
  }
  if (!profile?.id) {
    return jsonResponse(401, invalidCredentials);
  }

  const { data: userResult, error: userError } =
    await adminClient.auth.admin.getUserById(profile.id);
  const email = userResult.user?.email;
  if (userError) {
    return userError.status === 404
      ? jsonResponse(401, invalidCredentials)
      : unavailable("auth_user_lookup_failed");
  }
  if (!email) {
    return jsonResponse(401, invalidCredentials);
  }

  try {
    const { data, error } = await authClient.auth.signInWithPassword({
      email,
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

    return jsonResponse(200, {
      access_token: data.session.access_token,
      refresh_token: data.session.refresh_token,
    });
  } catch (error) {
    console.error(
      "login-with-municipal-id: auth_request_failed",
      error instanceof Error ? error.name : "unknown",
    );
    return unavailable("auth_request_failed");
  }
});
