# Going live (free tiers)

This is how the pieces connect once the app is live:

```
 Flutter app (web on Firebase, Android APK, iOS)
        │  HTTPS + WebSocket
        ▼
 Backend API on Render  (Node.js + Express, free web service)
        │  Postgres connection
        ▼
 Database on Supabase  (free Postgres, 500 MB)
```

Do the steps in order: each one needs the URL from the step before it.

| Piece | Service | Cost |
|---|---|---|
| Code + CI | GitHub + GitHub Actions | Free |
| Database | Supabase | Free (pauses after 7 days with no activity) |
| Backend | Render | Free (sleeps after 15 min idle; ~50 s to wake) |
| Web app | Firebase Hosting | Free |
| Android | APK sideload / Play Store | Free / $25 one time |
| iOS | App Store / TestFlight | $99 per year (needs a Mac) |

---

## 1. Put the code on GitHub

Render deploys from GitHub, so the code has to live there first.

1. Create an empty repository on github.com (no README, no .gitignore).
2. In the project folder:
   ```bash
   git add .
   git commit -m "ClickUp-style app MVP"
   git remote add origin https://github.com/<you>/<repo>.git
   git push -u origin main
   ```
3. Check that `backend/.env` and `backend/.pgdata` did **not** get pushed. Both are in `backend/.gitignore`, so they shouldn't be.

After this, every push runs `.github/workflows/ci.yml` (the backend smoke tests on a real Postgres, plus Flutter analyze and tests). Results show in the repo's **Actions** tab.

## 2. Database: Supabase

1. Sign up at supabase.com → **New project**.
   - Pick a region close to your users (for India: *Mumbai, ap-south-1*).
   - Set a database password and save it somewhere safe.
2. When the project is ready, click **Connect** (top of the dashboard).
3. Copy the **Session pooler** connection string. It looks like:
   ```
   postgresql://postgres.abcdefgh:[YOUR-PASSWORD]@aws-0-ap-south-1.pooler.supabase.com:5432/postgres
   ```
   Replace `[YOUR-PASSWORD]` with your password.

   Why *Session pooler*: Supabase's "Direct connection" only works over IPv6, and Render's free servers only have IPv4. The Session pooler works on both and supports everything Prisma needs.

4. Optional: try it from your machine first.
   ```bash
   cd backend
   cp .env.example .env        # paste the string into DATABASE_URL
   npx prisma db push          # creates the tables in Supabase
   npm run dev                 # then use the app locally against Supabase
   ```
   You can see the tables in Supabase under **Table Editor**.

## 3. Backend: Render

1. Sign up at render.com with your GitHub account.
2. **New → Blueprint** → choose your repository. Render reads `render.yaml` from the repo.
3. Render asks for two values:
   - `DATABASE_URL`: the Supabase Session pooler string from step 2.
   - `CORS_ORIGIN`: put `*` for now. You'll change it in step 4.

   You don't set the JWT secrets: Render generates random ones.
4. Click **Apply**. The first deploy takes a few minutes. It runs `npm ci` and creates/updates the tables, then starts the server.
5. Open your service URL (something like `https://clickup-api-xxxx.onrender.com`):
   - `/health` should show `{"ok":true}`.
   - `/docs` shows the API documentation.

From now on, every `git push` to `main` redeploys the backend automatically.

**About sleeping:** on the free plan the server sleeps after 15 minutes without requests. The next request wakes it, which takes about 50 seconds. The app waits up to 60 seconds, so the first login after a break is slow but works. A paid plan ($7/month) removes this.

## 4. Web app: Firebase Hosting

1. Build the web app pointed at your backend:
   ```bash
   flutter build web --release --dart-define=API_URL=https://clickup-api-xxxx.onrender.com
   ```
2. Install the Firebase CLI and log in (once):
   ```bash
   npm install -g firebase-tools
   firebase login
   ```
3. Set up hosting (once), in the project folder:
   ```bash
   firebase init hosting
   ```
   Answer:
   - *Project*: create a new one, or pick one you made at console.firebase.google.com
   - *Public directory*: `build/web`
   - *Configure as a single-page app*: **Yes**
   - *Set up automatic builds with GitHub*: No
   - *Overwrite build/web/index.html*: **No**
4. Deploy:
   ```bash
   firebase deploy --only hosting
   ```
   It prints your URL, e.g. `https://your-project.web.app`.
5. Lock the backend to your site: in Render → your service → **Environment**, change `CORS_ORIGIN` from `*` to `https://your-project.web.app` and save. Render restarts the server. This only affects browsers; the mobile apps aren't affected by CORS.

To update the website later: run the `flutter build web ...` command again, then `firebase deploy --only hosting`.

*GitHub Pages instead of Firebase:* build with `--base-href "/<repo>/"` added, then publish the contents of `build/web` to a `gh-pages` branch.

## 5. Android

**Before the first release, set your own app id** (it can never change once the app is on the Play Store):
- `android/app/build.gradle.kts` → `applicationId = "com.example.click_up"` → e.g. `"com.yourname.taskapp"`. Leave `namespace` as it is.
- `android/app/src/main/AndroidManifest.xml` → `android:label="click_up"` → the name shown under the icon.

### Quick: APK for testing (free)
```bash
flutter build apk --release --dart-define=API_URL=https://clickup-api-xxxx.onrender.com
```
The file is `build/app/outputs/flutter-apk/app-release.apk`. Send it to a phone (WhatsApp, Drive, USB), open it, and allow "install unknown apps" when asked.

### Play Store ($25 one time)
1. Create an upload key (once, and keep the file and passwords safe; losing them means you can't update the app):
   ```bash
   keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. Add signing config as described in the Flutter docs: *Build and release an Android app* (`android/key.properties` + `signingConfigs` in `build.gradle.kts`). Don't commit `key.properties` or the `.jks` file.
3. Build the bundle Play Store wants:
   ```bash
   flutter build appbundle --release --dart-define=API_URL=https://clickup-api-xxxx.onrender.com
   ```
4. Create a developer account at play.google.com/console and upload `build/app/outputs/bundle/release/app-release.aab`. Start with the **Internal testing** track.

For each new version, raise `version:` in `pubspec.yaml` (e.g. `1.0.0+1` → `1.0.1+2`; the number after `+` must always go up).

## 6. iOS (needs a Mac with Xcode, $99/year)

1. Join the Apple Developer Program.
2. Open `ios/Runner.xcworkspace` in Xcode → **Runner** target → **Signing & Capabilities**: choose your Team and set a unique Bundle Identifier.
3. Build:
   ```bash
   flutter build ipa --release --dart-define=API_URL=https://clickup-api-xxxx.onrender.com
   ```
4. Upload the `.ipa` with the **Transporter** app, then test through TestFlight before submitting for review.

The iOS build hasn't been tested yet, so expect to fix small signing or setup issues the first time.

## 7. Production checklist

- [ ] `/health` on the Render URL returns `{"ok":true}`.
- [ ] Sign up on the live web app, create a task, open it on a second device: it should appear on the second device without refreshing.
- [ ] `CORS_ORIGIN` is set to your real web URL (not `*`).
- [ ] **Never** run `npm run seed` against the live database: it creates a demo account whose password is in the code.
- [ ] `npm run smoke` against production works (`API_URL=https://... npm run smoke`) but leaves test users behind; use it only when needed.
- [ ] If nobody uses the app for 7 days, Supabase pauses the database: restore it from the Supabase dashboard.

## Later, when you build these features

| Feature | What to set up |
|---|---|
| File attachments | Cloudflare R2 bucket + API keys (free 10 GB) |
| Email notifications | Resend or SendGrid API key |
| Error tracking | Sentry (free 5k events/month) |
| More than one backend server | Upstash Redis for presence (free tier) |
| Real user data you can't lose | Switch from `prisma db push` to `prisma migrate` so schema changes are versioned |
