# Throttle on Google Play: step by step

Run every command in a terminal (macOS Terminal, or the Terminal panel in the
Claude app) from the project folder:

```bash
cd ~/Projects/StravaBikers/wheelsclub
```

Packagp` (`applicationId` in
`android/app/build.gradle.kts`, matching Play Console). It can never change
once you upload it. iOS uses the same ID as its bundle ID.

---
p.

## Phase 2: Upload key (day 1, once ever)

4. Create the upload key. It asks you to pick a password:

   ```bash
   scripts/android_keys.sh create
   ```

   This creates `~/.android/throttle-upload.jks` and `android/key.properties`.
   From now on release builds are signed with it.
5. **Back up both now**: the `.jks` file and its password, in a password
   manager or another safe place. Never commit them (they're gitignored).
   Lose them and every future update needs Google support to reset the key.
6. Print the key's fingerprints:

   ```bash
   scripts/android_keys.sh
   ```

   Copy the **SHA-1** under "Release key".
7. **Google Sign-In for this key**: console.cloud.google.com, in the same
   project as the app's Web client ID → APIs & Services → Credentials →
   Create credentials → OAuth client ID → Android:
   - Package name `com.wheelsclub.app`.
   - SHA-1 from step 6.

   (You'll add a second one for Play's own key in step 17.)

   **Also for development:** Android OAuth clients are tied to the package
   name. The one you made earlier for `com.wheelsclub.wheelsclub` no longer
   matches, so add one more with package `com.wheelsclub.app` and the
   **debug** SHA-1 (also printed by the script). Otherwise Google sign-in
   stops working in `flutter run` builds.

## Phase 3: Build (day 1)

8. The version is in `pubspec.yaml` (`version: 1.0.0+1`): `1.0.0` is what
   users see, `+1` is the build number. The first upload can stay as is.
   **Every later upload needs a higher `+N`** (`1.0.0+2`, `1.0.1+3`…).
9. Build the bundle:

   ```bash
   flutter clean
   ```

   ```bash
   flutter pub get
   ```

   ```bash
   flutter build appbundle --release
   ```

   Output: `build/app/outputs/bundle/release/app-release.aab`
10. Check it's signed with the upload key, not the debug key:

    ```bash
    keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab | head -3
    ```

    It must say `CN=Throttle, O=WheelsClub`. If it says `Android Debug`,
    `android/key.properties` is missing: redo step 4.
11. Optional: try the release build on your own Android phone, connected
    with USB debugging on:

    ```bash
    flutter run --release
    ```

## Phase 4: Create the app in Play Console (day 1–2)

12. Play Console → **Create app**:
    - App name `Throttle` (30 characters max, can change later).
    - Default language: English.
    - App, **Free**. A free app can never become paid, but it can still
      sell subscriptions later.
    - Accept the declarations.
13. **Dashboard → Set up your app**. Fill in every task:
    - **Privacy policy**: your site's `/privacy` URL.
    - **App access**: "All or some functionality is restricted". Add the
      reviewer Google account from step 3 (email + password), with the
      instructions: "Tap Continue with Google and sign in with this account.
      To record a ride, tap Record → Start Ride outdoors."
    - **Ads**: No.
    - **Content rating**: email, category "All Other App Types"
      (or Social). Answer truthfully:
      - users can interact and share content: yes;
      - the app shares users' location with other users: yes (public rides
        show the route);
      - digital purchases: yes only if the app sells something in this
        version.
    - **Target audience**: 18 and over. Under 13 brings in the Families
      policy.
    - **News app**: No.
    - **Data safety**:
      - Collected: Location → Precise location; Personal info → Name, Email
        address, User IDs; Photos and videos → Photos; App activity → Other
        user-generated content (rides, comments).
      - Purpose: App functionality and Account management. Not shared with
        third parties (Supabase is your service provider, which doesn't
        count as sharing).
      - Encrypted in transit: Yes.
      - Users can request deletion: Yes.
      - Purchase history: add it only if this version sells Pro.
    - **Account deletion**: the in-app path (Settings → Delete account) plus
      your site's deletion-request page URL.
    - **Advertising ID**: No (the app doesn't use it).
    - **Government apps / Financial features / Health**: none or not
      applicable.
    - **Foreground service permissions**: the app uses a location foreground
      service.
      - Tick "Location".
      - Describe it: "Records the rider's route, distance and speed while a
        ride is in progress, including with the screen off; it starts when
        the rider taps Start Ride and stops when they tap Finish."
      - Link a short video (unlisted YouTube or a Drive link anyone can
        view). Show: tap Start Ride → the "Recording ride" notification
        appears → lock the screen → unlock → the track kept going → Finish.
14. **Store listing** (Grow users → Store presence → Main store listing):
    - Short description (80 characters max), full description (4,000 max).
    - App icon: `store/play_store_icon_512.png`.
    - Feature graphic: 1024×500 PNG/JPG (required).
    - Phone screenshots: 2–8, portrait, 1080×1920 or larger (4 or more at
      1080p+ to be eligible for promotion).
15. **Store settings**: category **Auto & Vehicles** (or Maps & Navigation /
    Sports), contact email, website.
16. **Countries/regions**: pick where to publish (set on each release track).

## Phase 5: Testing tracks (day 2 → day 16+)

17. **Internal testing** (Test and release → Testing → Internal testing):
    - Create release → upload `app-release.aab`.
    - On the first upload, Play asks about **Play App Signing**: keep
      "Google-generated key" and accept. Google re-signs the app for users.
    - Release notes → Save → Review release → Start rollout.
    - **Then:** Test and release → App integrity → App signing → copy the
      **App signing key SHA-1** → add another Android OAuth client in
      Google Cloud (same as step 7, this SHA-1). **Without it, Google
      sign-in fails for everyone who installs from Play.**
    - Testers tab: add your own Gmail, open the opt-in link on your phone,
      install from Play.
    - Check on a phone installed from Play:
      - Google sign-in and Apple sign-in;
      - onboarding;
      - record a short ride with the screen locked;
      - add a photo, save and share a ride;
      - follow someone;
      - delete a spare account.
18. **Closed testing** (required for personal accounts created after
    Nov 2023):
    - Testing → Closed testing → create a track → upload the same bundle,
      or promote the internal release.
    - Testers: an email list or a Google Group with **at least 12 people**.
    - Each tester opens the opt-in link, joins, installs from Play and stays
      opted in for **14 days in a row**. Take 15+ testers in case someone
      drops out.
    - Closed releases are reviewed (hours to a few days).
    - Ask testers to actually use it (record rides, post). Google asks what
      they found when you apply.
    - If you fix something meanwhile: bump `+N` in `pubspec.yaml`, rebuild
      (step 9), upload to the closed track. The 14 days keep counting.
19. After 14 days: Dashboard → **Apply for production**. Answer the
    questions about your test (how many testers, what feedback, what you
    changed). Google replies within about 7 days.

## Phase 6: Production

20. Production → Create release → **Add from library** (pick the tested
    bundle) or upload a newer one.
    - Countries.
    - Release notes.
    - Staged rollout, e.g. 20% then 100%.
    - Review release → Start rollout to Production.
21. Review of a new app takes from a few hours to about 7 days. You get an
    email when it's live. The store page URL is
    `https://play.google.com/store/apps/details?id=com.wheelsclub.app`.

## Later updates

22. Bump the version in `pubspec.yaml` (e.g. `1.0.1+2`), then:

    ```bash
    flutter build appbundle --release
    ```

    Production → Create release → upload → rollout.

## Before real users arrive (backend)

- Every migration in `supabase/migrations/` applied to the live Supabase
  project. Edge functions deployed and their secrets set.
- A paid Supabase plan (free projects pause after a week without traffic).
- Map tiles: `tile.openstreetmap.org` doesn't allow heavy app traffic.
  Switch to a provider with an app plan (MapTiler, Stadia, Thunderforest)
  before you have many riders.

## Never lose

- `~/.android/throttle-upload.jks` and its password.
- Access to the Play Console account (turn on 2-step verification).
