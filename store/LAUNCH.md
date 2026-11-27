# Throttle: App Store and Google Play launch

Status on 2026-11-19: the app builds for release on both platforms
(`flutter build appbundle`, `flutter build ios --release`). What's left is
mostly accounts, signing and store listings. Items marked **BLOCKER** will
stop a submission or get it rejected.

App identity, the same on both stores:

| | |
|---|---|
| Name on the phone | Throttle |
| Bundle ID / package | `com.wheelsclub.app` on both stores (permanent once published) |
| Live Activity extension | `com.wheelsclub.app.RideActivity` |
| App group | `group.com.wheelsclub.app` |
| Version | `pubspec.yaml` `version: 1.0.0+1`. Raise the `+N` build number for every upload. |
| Icons | `store/app_store_icon_1024.png`, `store/play_store_icon_512.png` |

---

## 1. Before either store

- [ ] **BLOCKER: website for the legal pages.** Deploy `../throttle_landing`
      (it already has `privacy.html` and `terms.html`), then set `siteUrl` in
      `lib/config/app_identity.dart`, e.g. `'https://throttle.bike'`. The Pro
      page and Settings then link to `/privacy` and `/terms`; both stores
      require these links. Make sure the privacy policy names what the app
      collects: location tracks, photos, email, name, purchases.
- [ ] **BLOCKER: RevenueCat keys.** Fill `revenueCatAppleKey` (`appl_…`) and
      `revenueCatGoogleKey` (`goog_…`) in `lib/config/env.dart`. Without them
      Pro can't be bought in the app.
- [ ] **BLOCKER (Apple guideline 1.2): reporting and blocking.** Throttle has
      user-generated content (rides, titles, photos, comments, profiles).
      Apple requires: a way to report a ride, comment or rider; a way to block
      a rider; and a commitment in the terms to act on reports within 24
      hours. Play has similar rules. None of this exists yet.
- [ ] Supabase: apply every migration in `supabase/migrations/` to the live
      project, deploy `send-push` and `revenuecat-webhook`, and set their
      secrets: `FIREBASE_SERVICE_ACCOUNT`, `SECRET_KEY` (the sb_secret_ key, also in Vault as service_role_key), `REVENUECAT_SECRET_KEY`,
      `REVENUECAT_WEBHOOK_AUTH`.
- [ ] Firebase (project `throttle-3540f`), which sends all pushes (FCM):
      Project settings → Service accounts → Generate new private key; the
      whole JSON file is the `FIREBASE_SERVICE_ACCOUNT` secret
      (`supabase secrets set FIREBASE_SERVICE_ACCOUNT="$(cat key.json)"`).
- [ ] **BLOCKER (Android pushes and builds):** `android/app/google-services.json`
      is registered for `com.wheelclub.app`, not `com.wheelsclub.app`, so the
      Android build fails. In Firebase add an Android app
      `com.wheelsclub.app` (with the debug and release SHA-1s) and replace
      the file.
- [ ] Supabase: work through the security lints (the exported CSVs in
      `supabase/`), and move to a paid plan. Free projects pause after a week
      without traffic.
- [ ] Map tiles: the app loads `tile.openstreetmap.org`. OSM's tile usage
      policy doesn't allow heavy use by apps. Before real traffic, switch to a
      tile provider with an app plan (MapTiler, Stadia, Thunderforest…):
      change `_url` in `lib/widgets/map_tiles.dart`.
- [ ] A support email or page. Both stores ask for one.

---

## 2. Apple App Store

### Account and signing

- [ ] **BLOCKER: join the Apple Developer Program** ($99/year,
      developer.apple.com/programs). Xcode currently signs with a free
      *Personal Team* (NVXSLTVSL2). A personal team can't use push
      notifications or upload to App Store Connect, so `flutter build ipa`
      fails at signing today. Enroll as an Individual (your name shows as the
      seller) or as an Organization (needs a D-U-N-S number; the company name
      shows).
- [ ] In Xcode (`open ios/Runner.xcworkspace`) → Signing & Capabilities, set
      the new paid team on both **Runner** and **RideActivity**, keep
      "Automatically manage signing" on. Xcode registers both App IDs with
      Push Notifications, App Groups and Sign in with Apple.
- [ ] APNs: Certificates, Identifiers & Profiles → Keys → new key with Apple
      Push Notifications service → download the `.p8` (you can only download
      it once). Upload it in Firebase → Project settings → Cloud Messaging →
      Apple app configuration → APNs Authentication Key (with its Key ID and
      your Team ID). FCM then reaches iPhones, development and App Store
      builds alike.
      (`aps-environment` in `Runner.entitlements` says `development`; Xcode
      switches it to production when it signs for the App Store.)
- [ ] Sign in with Apple (Supabase's Apple provider, browser flow): create a
      Services ID and a Sign in with Apple key, and enter them in Supabase →
      Authentication → Providers → Apple. The secret Supabase generates from
      the key expires every 6 months; put a reminder in your calendar.

- [ ] **Google Sign-In on iPhone**: the bundle ID changed from
      `com.wheelsclub.wheelsclub` to `com.wheelsclub.app` on 2026-11-21. In
      Google Cloud Console → Credentials, open the iOS OAuth client
      (`204000702846-75nh…`, the one in `env.dart` `googleIosClientId` and
      `Info.plist`'s reversed-client-ID URL scheme) and change its Bundle ID
      to `com.wheelsclub.app`. Otherwise Google sign-in fails on iPhone.

### App Store Connect

- [ ] Agreements, Tax and Banking: sign the **Paid Apps** agreement and add
      bank and tax details. In-app purchases don't work without it, even in
      sandbox.
- [ ] Apps → New App: iOS, name "Throttle" (pick a different one if it's
      taken, e.g. "Throttle: Motorcycle Rides"), bundle ID
      `com.wheelsclub.app`, SKU `throttle-ios`.
- [ ] Subscription: Monetization → Subscriptions → group "Throttle Pro" →
      auto-renewable, 1 year, $15.99. Use the same product ID in RevenueCat's
      `pro` entitlement and its default offering.
- [ ] RevenueCat → the App Store app: add the In-App Purchase key (`.p8`) and
      set the App Store Server Notifications URL to RevenueCat's.
- [ ] Offer codes for founder friends: Subscriptions → Offer Codes.
- [ ] App Privacy (the nutrition label). Data linked to the user, not used
      for tracking: Precise Location, Email Address, Name, Photos, User ID,
      Purchase History, other User Content (rides, comments). Purpose: App
      Functionality.
- [ ] Age rating questionnaire: user-generated content → answer yes to
      unrestricted web access/UGC as it applies.
- [ ] Listing: subtitle, description (include the price, the auto-renewal
      terms and links to the Terms of Use and Privacy Policy), keywords,
      support URL, privacy policy URL, category Sports or Health & Fitness.
- [ ] Screenshots: 6.9" iPhone (1320×2868), at least 3. iPhone only: the app
      now targets iPhone only (you can add iPad in a later version; you can't
      drop iPad once it ships).
- [ ] App Review notes: sign-in is Apple or Google (reviewers can use Sign in
      with Apple). Explain that location "Always" is asked for so a ride keeps
      recording with the phone locked (background mode `location`), and that
      the Live Activity shows the ride in progress. Add a short video of a
      ride being recorded if you can.

### Build and upload

```bash
flutter build ipa --release
```

Then open `build/ios/archive/Runner.xcarchive` in Xcode → Organizer →
Distribute App → App Store Connect, or drag
`build/ios/ipa/*.ipa` into Apple's Transporter app. Test it in TestFlight
(including a sandbox purchase), then submit for review.

---

## 3. Google Play

### Account and signing

- [ ] Play Console developer account ($25, one time). New personal accounts
      must run a **closed test with at least 12 testers for 14 days** before
      Production is unlocked. Start this early.
- [ ] **BLOCKER: release key.** Today release builds fall back to the debug
      key, which Play rejects. Create the upload key once:

      ```bash
      scripts/android_keys.sh create
      ```

      Back up `~/.android/throttle-upload.jks` and its password (password
      manager). Lose them and you can't update the app without asking Google
      to reset the upload key.
- [ ] Play App Signing (on by default for new apps): Google re-signs the app
      with its own key. Copy the **App signing key** SHA-1 from Play Console →
      Test and release → App integrity.
- [ ] Google Sign-In: in Google Cloud Console → Credentials, add an Android
      OAuth client (package `com.wheelsclub.app`) for each SHA-1: the
      upload key (print it with `scripts/android_keys.sh`) and the Play app
      signing key. Without the Play one, Google sign-in fails for everyone who
      installs from Play.

### Play Console

- [ ] Subscription: Monetize → Subscriptions → `pro`, yearly base plan,
      $15.99. Link RevenueCat with a Google Cloud service account (JSON key)
      and turn on Real-time developer notifications (Pub/Sub topic from
      RevenueCat).
- [ ] App content:
  - Privacy policy URL.
  - **Account deletion**: the in-app delete exists (Settings → Delete
    account), but Play also needs a web link where people can ask for
    deletion without the app, e.g. a `/delete-account` page on the landing
    site.
  - Data safety: collects precise location, name, email, photos, user IDs,
    purchase history, app content; encrypted in transit; users can request
    deletion; nothing shared with third parties for ads.
  - **Foreground service declaration**: type `location`, "ride recording
    keeps GPS on with the screen off while a ride is in progress", with a
    short video.
  - Content rating questionnaire (user-generated content and interaction:
    yes), target audience 18+ or 13+, no ads.
  - App access: sign-in is required; reviewers can use any Google account.
- [ ] Listing: short description (80 characters), full description, the
      512×512 icon (`store/play_store_icon_512.png`), a 1024×500 feature
      graphic, at least 2 phone screenshots.

### Build and upload

```bash
flutter build appbundle --release
```

Upload `build/app/outputs/bundle/release/app-release.aab` to the closed
testing track first, then production.

---

## What was changed for launch (2026-11-19)

- iOS: home-screen name "Wheelsclub" → "Throttle"; iPhone only, portrait
  only; clearer location, camera and photos permission texts; export
  compliance answered in `Info.plist` (`ITSAppUsesNonExemptEncryption` =
  NO, so App Store Connect stops asking); removed the unused
  `remote-notification` background mode (pushes are plain alerts).
- Android: dropped `ACCESS_BACKGROUND_LOCATION`. The ride's location
  foreground service keeps GPS running with "while using the app", and
  asking for "all the time" would have triggered Play's separate
  background-location review. The "Allow all the time" prompt is now
  iPhone-only. Portrait only.
- New app icons on both platforms (the Flutter default was still in place),
  including Android adaptive and themed icons.
- Terms of Use and Privacy Policy links on the Pro page and in Settings
  (shown once `siteUrl` is set).
- Ride cards render the same at any phone text size; app-wide text scaling
  is capped at 1.2× so stats and overlays still fit; the login page and the
  Pro price fit on small phones.
- RevenueCat keys can live in `env.dart` instead of `--dart-define`.
