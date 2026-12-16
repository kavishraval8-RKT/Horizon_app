const projectUrl = Deno.env.get("SUPABASE_URL");
const userApiKey = Deno.env.get("SUPABASE_ANON_KEY");
const adminApiKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

const browserHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, apikey, x-client-info, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
  "cache-control": "no-store",
};

function reply(status: number, data: Record<string, unknown>) {
  return Response.json(data, { status, headers: browserHeaders });
}

function initialPassword() {
  const random = crypto.getRandomValues(new Uint8Array(24));
  return "Hz!" + Array.from(random, (byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function resetMemberPassword(values: Record<string, unknown>, userHeaders: Record<string, string>) {
  const memberId = values.member_id;
  const password = values.password;
  if (typeof memberId !== "string" ||
      !/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(memberId) ||
      typeof password !== "string" || Array.from(password).length < 8 ||
      new TextEncoder().encode(password).length > 72) {
    return reply(400, { message: "Choose a member and enter a password of at least 8 characters, up to 72 bytes." });
  }

  const query = new URLSearchParams({ select: "id", id: `eq.${memberId}`, role: "eq.member" });
  const profile = await fetch(`${projectUrl}/rest/v1/profiles?${query}`, { headers: userHeaders });
  if (!profile.ok) return reply(503, { message: "Could not check the member profile." });
  if ((await profile.json()).length !== 1) {
    return reply(404, { message: "Only member accounts can be reset here." });
  }

  const updated = await fetch(`${projectUrl}/auth/v1/admin/users/${memberId}`, {
    method: "PUT",
    headers: {
      apikey: adminApiKey!,
      authorization: `Bearer ${adminApiKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({ password }),
  });
  return updated.ok
    ? reply(200, { updated: true })
    : reply(422, { message: "Supabase could not save that password. Check the project's password requirements." });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response(null, { headers: browserHeaders });
  if (request.method !== "POST") return reply(405, { message: "Use POST." });
  if (!projectUrl || !userApiKey || !adminApiKey) {
    return reply(503, { message: "Team member setup is unavailable." });
  }
  const authorization = request.headers.get("authorization");
  if (!authorization?.startsWith("Bearer ")) return reply(401, { message: "Sign in again." });

  try {
    const userHeaders = { apikey: userApiKey, authorization, "content-type": "application/json" };
    const user = await fetch(`${projectUrl}/auth/v1/user`, { headers: userHeaders });
    if (!user.ok) return reply(401, { message: "Sign in again." });
    const caller = await user.json();
    const permission = await fetch(`${projectUrl}/rest/v1/rpc/is_horizon_admin`, {
      method: "POST",
      headers: userHeaders,
      body: "{}",
    });
    if (!permission.ok || await permission.json() !== true || typeof caller.id !== "string") {
      return reply(403, { message: "Only active admins can manage team members." });
    }

    let values;
    try {
      const body = await request.text();
      if (body.length > 2048) return reply(400, { message: "Team member details are too long." });
      values = JSON.parse(body);
    } catch {
      return reply(400, { message: "Enter valid team member details." });
    }

    if (values?.action === "reset_password") {
      return await resetMemberPassword(values, userHeaders);
    }

    const name = typeof values?.name === "string" ? values.name.trim() : "";
    const email = typeof values?.email === "string" ? values.email.trim().toLowerCase() : "";
    const role = values?.role;
    const active = values?.active;
    const uid = values?.card_uid;
    if (name.length === 0 || Array.from(name).length > 100 || email.length > 254 ||
        !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
        (role !== "member" && role !== "admin") || typeof active !== "boolean") {
      return reply(400, { message: "Check the name, email, role and active status." });
    }
    if (uid != null && (typeof uid !== "string" || !/^(?:[0-9A-F]{8}|[0-9A-F]{14}|[0-9A-F]{20})$/.test(uid))) {
      return reply(400, { message: "Enter a valid RFID card ID or leave it blank." });
    }

    if (uid != null) {
      const query = new URLSearchParams({ select: "card_uid", card_uid: `eq.${uid}` });
      const card = await fetch(`${projectUrl}/rest/v1/attendance_cards?${query}`, { headers: userHeaders });
      if (!card.ok) return reply(503, { message: "Could not check the card assignment." });
      if ((await card.json()).length > 0) return reply(409, { message: "That card is already assigned." });
    }

    const password = initialPassword();
    const created = await fetch(`${projectUrl}/auth/v1/admin/users`, {
      method: "POST",
      headers: {
        apikey: adminApiKey,
        authorization: `Bearer ${adminApiKey}`,
        "content-type": "application/json",
      },
      body: JSON.stringify({
        email,
        email_confirm: true,
        password,
        user_metadata: { name },
        app_metadata: { horizon_team_setup: { admin_id: caller.id, role, active, card_uid: uid } },
      }),
    });
    if (!created.ok) {
      const failure = await created.json().catch(() => ({}));
      if (failure.error_code === "email_exists" || failure.code === "email_exists" ||
          failure.error_code === "user_already_exists") {
        return reply(409, { message: "An account already uses that email." });
      }
      return reply(422, { message: "Could not create the member. Check the email and card assignment." });
    }
    return reply(201, { email, initial_password: password });
  } catch {
    return reply(503, { message: "Horizon could not confirm the change. Check the member's account before retrying." });
  }
});
