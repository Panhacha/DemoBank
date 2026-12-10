# Security Review

Review date: 2026-12-10

Scope: Flutter app, web admin, web portal, and Supabase migrations. This was a
read-only source review focused on authentication, authorization, QR login,
secret handling, and deployment security. No changes were made to application
code as part of the review.

## Findings

### 1. Hardcoded fallback key for TOTP secret encryption

- **Severity:** High
- **Confidence:** 9/10
- **Location:** `supabase/migrations/00023_module8_phase2_two_factor_auth.sql:104-125`
- **Impact:** `_mfa_encryption_key()` returns a repository-defined fallback key
  when `app.mfa_encryption_key` is not configured. TOTP secrets encrypted with
  this key can be decrypted by anyone who obtains the stored ciphertext and
  knows the source-visible fallback.
- **Recommendation:** Remove the source-defined fallback and fail closed when a
  secure, externally managed database/Vault key is unavailable. Rotate existing
  TOTP secrets after deploying the change.

### 2. Broad access to active QR login sessions

- **Severity:** Medium
- **Confidence:** 9/10
- **Location:** `supabase/migrations/00002_rls_policies.sql:117-132`
- **Impact:** `anon` and `authenticated` roles have direct access to
  `qr_sessions`, and the SELECT policy is not scoped to a specific browser or
  user. Active session tokens and related status fields may be enumerable.
- **Recommendation:** Remove direct anonymous SELECT access and avoid exposing
  session rows through broad table policies. Restrict session creation and
  status lookup to narrowly scoped RPCs that validate an unguessable session
  identifier and do not permit enumeration.

## Follow-up

These are findings only; no remediation has been applied. Validate the current
database grants and policies against the deployed Supabase project before
applying any migration, and test QR login and MFA flows after remediation.
