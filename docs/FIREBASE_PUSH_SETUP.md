# Firebase Push Notifications (FCM) & Supabase Edge Function Setup

This guide explains how to enable **real push notifications** on Android and iOS for the Demo Bank App (Module 7 — Phase 2). Without these credentials, the app still runs cleanly using in-app + local notifications.

---

## 1. Create a Firebase Project
1. Open [Firebase Console](https://console.firebase.google.com/) and create a project (e.g. `demo-bank-learning`).
2. Enable **Cloud Messaging (FCM HTTP v1 API)**.

---

## 2. Android Setup
1. In Firebase Console → **Project Settings** → **Add Android App**:
   - Package name: `com.demobank.demo_bank_app` (matches `android/app/build.gradle.kts`).
2. Download `google-services.json` and place it at:
   - `android/app/google-services.json` (add to `.gitignore`, never commit secrets).
3. In `android/settings.gradle.kts`, add the Google Services plugin:
   ```kotlin
   id("com.google.gms.google-services") version "4.4.2" apply false
   ```
4. In `android/app/build.gradle.kts`, apply the plugin:
   ```kotlin
   id("com.google.gms.google-services")
   ```
5. `POST_NOTIFICATIONS` permission, default FCM channel metadata (`demo_bank_transactions`), and Java 17 core library desugaring are already configured in this repo.

---

## 3. iOS Setup
1. In Firebase Console → **Add iOS App** with your Xcode Bundle Identifier.
2. Download `GoogleService-Info.plist` and add it to `ios/Runner/` via Xcode.
3. In Xcode → **Signing & Capabilities**, add:
   - **Push Notifications**
   - **Background Modes** → check **Remote notifications**
4. In Apple Developer Portal, create an **APNs Auth Key (.p8)** and upload it to Firebase Console → **Cloud Messaging** → **Apple app configuration**.

---

## 4. Deploy `send_push` Edge Function & Secrets (Never in the App!)
1. In Firebase Console → **Project Settings** → **Service accounts** → **Generate new private key** (JSON file).
2. Store the service account JSON in **Supabase Secrets**:
   ```bash
   supabase secrets set FCM_SERVICE_ACCOUNT_JSON='{"project_id":"...","client_email":"...","private_key":"-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n"}'
   supabase secrets set PUSH_DISPATCH_SECRET='replace-with-strong-random-secret'
   ```
3. Deploy the Edge Function:
   ```bash
   supabase functions deploy send_push --no-verify-jwt
   ```
4. Invoke manually (or schedule every minute via Supabase Cron / `pg_net`):
   ```bash
   curl -X POST https://<PROJECT_REF>.supabase.co/functions/v1/send_push \
     -H "Authorization: Bearer <SUPABASE_SERVICE_ROLE_KEY>" \
     -H "Content-Type: application/json" \
     -d '{}'
   ```

---

## 5. Privacy & Security Guarantees
- Service account keys stay strictly in Supabase Secrets (never bundled in Flutter).
- Lock-screen push payloads omit exact amounts unless the user explicitly enables `show_amount_in_push = true` (default `false`).
- Full account numbers, balances, card PANs, OTPs, and PINs are stripped before dispatch.
- Invalid/unregistered FCM tokens are automatically marked `is_active = false`.

