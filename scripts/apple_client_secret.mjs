// Makes the "Secret Key (for OAuth)" for Supabase's Apple provider: a JWT
// signed with your Sign in with Apple key (.p8). Runs locally; the key
// never leaves this Mac. Apple caps it at 6 months, so run it again before
// it expires (the expiry date is printed).
//
//   node scripts/apple_client_secret.mjs <TEAM_ID> <KEY_ID> <SERVICES_ID> <path/to/AuthKey_XXXX.p8>
//
// e.g. node scripts/apple_client_secret.mjs ABCDE12345 XYZ987ABCD com.wheelsclub.app.signin ~/Downloads/AuthKey_XYZ987ABCD.p8

import { createPrivateKey, sign } from "node:crypto";
import { readFileSync } from "node:fs";

const [teamId, keyId, servicesId, keyPath] = process.argv.slice(2);
if (!teamId || !keyId || !servicesId || !keyPath) {
  console.error(
    "Usage: node scripts/apple_client_secret.mjs <TEAM_ID> <KEY_ID> <SERVICES_ID> <path/to/AuthKey.p8>",
  );
  process.exit(1);
}

const now = Math.floor(Date.now() / 1000);
const exp = now + 180 * 24 * 60 * 60; // just under Apple's 6-month limit
const b64 = (v) =>
  Buffer.from(typeof v === "string" ? v : JSON.stringify(v)).toString("base64url");

const header = b64({ alg: "ES256", kid: keyId });
const claims = b64({
  iss: teamId,
  iat: now,
  exp,
  aud: "https://appleid.apple.com",
  sub: servicesId,
});
const key = createPrivateKey(readFileSync(keyPath.replace(/^~/, process.env.HOME)));
const signature = sign("sha256", Buffer.from(`${header}.${claims}`), {
  key,
  dsaEncoding: "ieee-p1363", // JWT wants raw r||s, not DER
}).toString("base64url");

console.log(`${header}.${claims}.${signature}`);
console.error(`\nExpires ${new Date(exp * 1000).toDateString()}: make a new one before then.`);
