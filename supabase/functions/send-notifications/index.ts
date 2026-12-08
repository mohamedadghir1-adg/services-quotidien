// Edge Function : génère les rappels dus, puis envoie les notifications via FCM (API HTTP v1).
// À appeler chaque minute (voir docs/NOTIFICATIONS.md). Déployer avec --no-verify-jwt :
// l'appel est protégé par l'en-tête secret x-cron-secret.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

function b64url(input: ArrayBuffer | string): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : new Uint8Array(input);
  let s = "";
  bytes.forEach((b) => (s += String.fromCharCode(b)));
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

// deno-lint-ignore no-explicit-any
async function accessToken(sa: any): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = String(sa.private_key).replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claim}`));
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${header}.${claim}.${b64url(sig)}`,
    }),
  });
  if (!r.ok) throw new Error(`oauth ${r.status}`);
  return (await r.json()).access_token;
}

Deno.serve(async (req) => {
  const secret = Deno.env.get("CRON_SECRET");
  if (!secret || req.headers.get("x-cron-secret") !== secret) {
    return new Response("forbidden", { status: 403 });
  }
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  const { data: enqueued, error: e1 } = await db.rpc("enqueue_due_notifications");
  if (e1) return new Response(JSON.stringify({ error: "enqueue_failed" }), { status: 500 });

  const saRaw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!saRaw) {
    return Response.json({ enqueued, sent: 0, note: "FCM_SERVICE_ACCOUNT non configuré : rien n'est envoyé" });
  }
  const sa = JSON.parse(saRaw);
  const { data: batch, error: e2 } = await db.rpc("claim_notifications", { p_limit: 100 });
  if (e2) return new Response(JSON.stringify({ error: "claim_failed" }), { status: 500 });
  if (!batch || batch.length === 0) return Response.json({ enqueued, sent: 0 });

  const at = await accessToken(sa);
  let sent = 0;
  // deno-lint-ignore no-explicit-any
  for (const n of batch as any[]) {
    if (!n.tokens || n.tokens.length === 0) {
      await db.rpc("mark_notification", { p_id: n.id, p_ok: true, p_error: "no_device" });
      continue;
    }
    let ok = false;
    let lastErr = "failed";
    for (const token of n.tokens as string[]) {
      const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: "POST",
        headers: { Authorization: `Bearer ${at}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token,
            notification: { title: n.title, body: n.body },
            data: n.route ? { route: n.route } : {},
            android: { priority: "HIGH" },
            apns: { payload: { aps: { sound: "default" } } },
          },
        }),
      });
      if (r.ok) {
        ok = true;
      } else {
        const t = await r.text();
        lastErr = `fcm_${r.status}`;
        if (r.status === 404 || t.includes("UNREGISTERED")) await db.rpc("delete_dead_token", { p_token: token });
      }
    }
    await db.rpc("mark_notification", { p_id: n.id, p_ok: ok, p_error: ok ? null : lastErr });
    if (ok) sent++;
  }
  return Response.json({ enqueued, claimed: batch.length, sent });
});
