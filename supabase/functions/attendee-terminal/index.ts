const projectUrl = Deno.env.get("SUPABASE_URL");
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const basePath = "/attendee-terminal";

function reply(status: number, payload: Record<string, unknown>): Response {
  return Response.json(payload, {
    status,
    headers: { "cache-control": "no-store" },
  });
}

async function rpc(name: string, params: Record<string, unknown>) {
  if (!projectUrl || !serviceKey) throw new Error("Missing server configuration");
  const response = await fetch(`${projectUrl}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: {
      apikey: serviceKey,
      authorization: `Bearer ${serviceKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify(params),
  });
  if (!response.ok) throw new Error("Attendance database request failed");
  return await response.json();
}

Deno.serve(async (request) => {
  const path = new URL(request.url).pathname.replace(/^\/functions\/v1(?=\/)/, "");
  if (request.method === "GET" && path === `${basePath}/health`) {
    return reply(200, { status: "ok" });
  }
  const heartbeat = path === `${basePath}/device/heartbeat`;
  if (request.method !== "POST" || (!heartbeat && path !== `${basePath}/attendance`)) {
    return reply(404, { message: "Route unavailable" });
  }
  if (Number(request.headers.get("content-length")) > 2048) {
    return reply(413, { message: "Request is too large" });
  }

  let data;
  try {
    const body = await request.text();
    if (body.length > 2048) return reply(413, { message: "Request is too large" });
    data = JSON.parse(body);
  } catch {
    return reply(400, { message: "Invalid terminal request" });
  }
  if (typeof data?.deviceId !== "string" || !/^[a-f0-9]{32}$/.test(data.deviceId)) {
    return reply(403, { message: "Reader is not registered" });
  }

  try {
    if (heartbeat) {
      const reader = await rpc("validate_attendance_reader", { device_token: data.deviceId });
      return reader ? reply(200, { status: "ok" }) : reply(403, { message: "Reader is not registered" });
    }

    if (typeof data.rfidTag !== "string" ||
        !/^(?:[0-9a-f]{8}|[0-9a-f]{14}|[0-9a-f]{20})$/i.test(data.rfidTag) ||
        typeof data.timestamp !== "string" ||
        !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$/.test(data.timestamp)) {
      return reply(400, { message: "Check card or clock" });
    }
    // Attendee v2 prints its local IST clock without an offset.
    const timestamp = Date.parse(`${data.timestamp}+05:30`);
    if (!Number.isFinite(timestamp) ||
        new Date(timestamp + 330 * 60_000).toISOString().slice(0, 19) !== data.timestamp) {
      return reply(400, { message: "Check reader clock" });
    }
    const result = await rpc("record_attendance_card_scan", {
      device_token: data.deviceId,
      card_id: data.rfidTag.toUpperCase(),
      tap_time: new Date(timestamp).toISOString(),
    });
    switch (result?.type) {
      case "entry":
      case "exit":
      case "complete":
        return reply(200, { type: result.type, attendance: { userName: result.name } });
      case "stale":
        return reply(200, { type: "complete", attendance: { userName: "Old scan skipped" } });
      case "unknown":
        return reply(400, { message: "Card not assigned" });
      case "unauthorized":
        return reply(403, { message: "Reader is not registered" });
      case "invalid":
        return reply(400, { message: "Check card or clock" });
      default:
        return reply(503, { message: "Attendance unavailable" });
    }
  } catch {
    return reply(503, { message: "Attendance unavailable" });
  }
});
