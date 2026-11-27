// RevenueCat webhook: whenever a rider's Throttle Pro changes in the App
// Store or Google Play (bought, renewed, cancelled, expired, refunded,
// moved to another account), RevenueCat calls this. Rather than trust the
// event's details, it asks RevenueCat what each rider involved has now and
// records that (apply_store_pro), so out-of-order or repeated events can't
// leave Pro wrong.
//
// Riders are identified by their Supabase user id (the app logs in to
// RevenueCat with it).
//
// Secrets:
//   REVENUECAT_WEBHOOK_AUTH  the Authorization header value set on the
//                            webhook in RevenueCat
//   REVENUECAT_SECRET_KEY    a RevenueCat secret API key (sk_…)
// Deploy with --no-verify-jwt (RevenueCat sends its own header, not a
// Supabase token).
import { createClient } from "jsr:@supabase/supabase-js@2";

const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);

const AUTH = Deno.env.get("REVENUECAT_WEBHOOK_AUTH") ?? "";
const SECRET = Deno.env.get("REVENUECAT_SECRET_KEY") ?? "";
const ENTITLEMENT = "pro";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

type Entitlement = { expires_date: string | null; product_identifier: string };

// What RevenueCat says the rider has: Pro until when, bought where.
async function proOf(userId: string): Promise<{ source: "apple" | "google"; endsAt: string | null } | null> {
  const res = await fetch(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(userId)}`, {
    headers: { Authorization: `Bearer ${SECRET}` },
  });
  if (!res.ok) throw new Error(`RevenueCat ${res.status}: ${(await res.text()).slice(0, 300)}`);
  const subscriber = (await res.json()).subscriber;
  const ent: Entitlement | undefined = subscriber?.entitlements?.[ENTITLEMENT];
  if (!ent) return null;
  const store = subscriber?.subscriptions?.[ent.product_identifier]?.store;
  return {
    source: store === "play_store" ? "google" : "apple",
    // Null is a lifetime grant: far in the future.
    endsAt: ent.expires_date ?? "2999-01-01T00:00:00Z",
  };
}

async function sync(userId: string) {
  const pro = await proOf(userId);
  if (!pro) {
    // Nothing in either store (anymore): end any store grants now.
    for (const source of ["apple", "google"]) {
      const { error } = await db.rpc("apply_store_pro", { p_user: userId, p_source: source, p_ends_at: null });
      if (error) throw error;
    }
    return;
  }
  const { error } = await db.rpc("apply_store_pro", {
    p_user: userId,
    p_source: pro.source,
    p_ends_at: pro.endsAt,
  });
  if (error) throw error;
  console.log(`revenuecat-webhook: ${userId} Pro (${pro.source}) until ${pro.endsAt}`);
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  if (!AUTH || req.headers.get("authorization") !== AUTH) {
    return new Response("Unauthorized", { status: 401 });
  }
  // deno-lint-ignore no-explicit-any
  let event: any;
  try {
    event = (await req.json()).event;
  } catch {
    return new Response("Bad payload", { status: 400 });
  }
  if (!event) return new Response("No event", { status: 400 });
  if (event.type === "TEST") return Response.json({ ok: true });

  // Everyone the event touches; anonymous RevenueCat ids aren't riders.
  const users = new Set<string>(
    [
      event.app_user_id,
      event.original_app_user_id,
      ...(event.aliases ?? []),
      ...(event.transferred_from ?? []),
      ...(event.transferred_to ?? []),
    ].filter((id: unknown) => typeof id === "string" && UUID.test(id)),
  );

  try {
    for (const id of users) await sync(id);
  } catch (err) {
    // Non-2xx makes RevenueCat retry, so a blip doesn't lose a purchase.
    console.error(`revenuecat-webhook: ${event.type} failed`, err);
    return new Response("Handler error", { status: 500 });
  }
  return Response.json({ ok: true, riders: users.size });
});
