// Sends a new notification to the rider's phones (iPhone and Android)
// through Firebase Cloud Messaging (HTTP v1). FCM reaches iPhones through
// APNs, with the APNs key uploaded in the Firebase console (Project
// settings > Cloud Messaging > Apple app configuration). Called by the
// notifications_push_ai trigger (migration 20261119120000_push_tokens.sql)
// with { notification_id }.
//
// Secrets (supabase secrets set ...):
//   FIREBASE_SERVICE_ACCOUNT  the JSON key of a service account of the
//                             throttle-3540f project (Firebase console >
//                             Project settings > Service accounts >
//                             Generate new private key), as one string
//   SECRET_KEY                the project's secret API key (sb_secret_...,
//                             Project settings > API Keys), the same value
//                             as Vault's service_role_key. The trigger sends
//                             it and this function reads the database with it.
// SUPABASE_URL is provided by Supabase. Without SECRET_KEY it falls back to
// the legacy SUPABASE_SERVICE_ROLE_KEY (retired in 2027).
// Deployed with verify_jwt = false (supabase/config.toml): the secret key
// isn't a JWT, so the check below is what keeps other callers out.

import { createClient } from "jsr:@supabase/supabase-js@2";

const secretKey = Deno.env.get("SECRET_KEY") ??
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const supabase = createClient(Deno.env.get("SUPABASE_URL")!, secretKey);

type Token = { token: string; platform: string; environment: string };

Deno.serve(async (req) => {
  // Only the trigger (with the secret key) may call this.
  const auth = req.headers.get("Authorization") ?? "";
  if (!secretKey || auth !== `Bearer ${secretKey}`) {
    return new Response("forbidden", { status: 403 });
  }
  const { notification_id } = await req.json().catch(() => ({}));
  if (!notification_id) return new Response("no notification", { status: 400 });

  const { data: n } = await supabase
    .from("notifications")
    .select("id, user_id, kind, ride_id, actor:profiles!notifications_actor_id_fkey(username, display_name), ride:rides(title)")
    .eq("id", notification_id)
    .maybeSingle();
  if (!n) return new Response("gone", { status: 200 }); // taken back already

  const actor = (n.actor as { username?: string; display_name?: string } | null);
  const who = actor?.username ? `@${actor.username}` : actor?.display_name ?? "A rider";
  const ride = (n.ride as { title?: string } | null)?.title;
  const body = n.kind === "kudos"
    ? `${who} gave kudos on ${ride ? `“${ride}”` : "your ride"} 🔥`
    : `${who} started following you`;

  const { data: tokens } = await supabase
    .from("push_tokens")
    .select("token, platform, environment")
    .eq("user_id", n.user_id);

  const unread = await supabase
    .from("notifications")
    .select("id", { count: "exact", head: true })
    .eq("user_id", n.user_id)
    .is("read_at", null);

  let sent = 0;
  for (const t of (tokens ?? []) as Token[]) {
    const result = await sendFcm(t.token, {
      notification: { title: "Throttle", body },
      data: { kind: String(n.kind), ride_id: n.ride_id ? String(n.ride_id) : "" },
      apns: { payload: { aps: { sound: "default", badge: unread.count ?? 1 } } },
      android: { notification: { sound: "default" } },
    });
    if (result === "sent") sent++;
    // The app was deleted, the token is stale, or it's an old APNs token
    // from before FCM: forget it. The phone registers a fresh one.
    if (result === "gone") {
      await supabase.from("push_tokens").delete().eq("token", t.token);
    }
  }
  return Response.json({ sent });
});

type ServiceAccount = { project_id: string; client_email: string; private_key: string };
const account: ServiceAccount = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "{}");

async function sendFcm(
  token: string,
  message: Record<string, unknown>,
): Promise<"sent" | "gone" | "failed"> {
  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,
    {
      method: "POST",
      headers: {
        authorization: `Bearer ${await accessToken()}`,
        "content-type": "application/json",
      },
      body: JSON.stringify({ message: { token, ...message } }),
    },
  );
  if (res.ok) return "sent";
  const text = await res.text();
  console.log("FCM", res.status, text);
  // 404 UNREGISTERED: the app is gone. 400 about the token itself: not a
  // valid FCM token. Any other 400 is our message's fault, so keep tokens.
  if (res.status === 404 || text.includes("UNREGISTERED")) return "gone";
  if (res.status === 400 && /registration token/i.test(text)) return "gone";
  return "failed";
}

// Google wants an OAuth access token, got with a JWT signed by the
// service account's key (RS256). It lasts an hour; it's reused for 50
// minutes while the function stays warm.
let cached: { token: string; at: number } | null = null;

async function accessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && now - cached.at < 50 * 60) return cached.token;
  const pem = account.private_key
    .replace(/-----[^-]+-----/g, "")
    .replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const b64 = (data: Uint8Array | string) =>
    btoa(typeof data === "string" ? data : String.fromCharCode(...data))
      .replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
  const header = b64(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64(JSON.stringify({
    iss: account.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      new TextEncoder().encode(`${header}.${claims}`),
    ),
  );
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${header}.${claims}.${b64(signature)}`,
    }),
  });
  if (!res.ok) throw new Error(`Google token: ${res.status} ${await res.text()}`);
  const { access_token } = await res.json();
  cached = { token: access_token, at: now };
  return access_token;
}
