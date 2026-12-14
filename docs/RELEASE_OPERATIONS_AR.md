# WDRVM onboarding and release operations

## First owner onboarding
Migration `202612140002_wdrvm_owner_onboarding.sql` adds an authenticated, idempotent RPC that creates the first organization and owner membership atomically. The browser must call this RPC only after a Supabase authenticated session exists. It must not create owner memberships directly from client table inserts.

## Current app integration
The current Android/web app signs in anonymously when no session exists and calls an organization bootstrap RPC. The SaaS foundation branch changes that bootstrap to `wdrvm_create_org_with_owner`. This is a technical bridge for testing, not a production identity strategy: before selling subscriptions, require verified email/password or enterprise SSO, account recovery, and a durable user identity.

## Release blockers
- Apply migrations to a disposable/staging Supabase project, never production first.
- Verify that the existing app tables/RPCs and the new prefixed schema coexist; no automatic migration of legacy `wdrvm_records` is included.
- Test two independent authenticated users and prove all cross-tenant reads/writes are denied.
- Configure Edge Function secrets: `WDRVM_AI_API_KEY`, `WDRVM_AI_MODEL`, `WDRVM_AI_BASE_URL`, `WDRVM_ALLOWED_ORIGINS`.
- Allowed origins must include the actual deployed web origin and the Capacitor Android origin used by the app; do not use wildcard CORS with credentials.
- Deploy `wdrvm-ai-chat` only after migrations and membership onboarding are live.
- No AI provider is configured by this repository; provider selection and billing are customer/operator decisions.
- No PLC/SCADA write capability is included. Hardware integration begins with a read-only edge gateway and OT approval.

## Android build
The GitHub Actions workflow `android-release-check.yml` prepares web assets, runs syntax checks, builds a debug APK and uploads it as an artifact. This validates reproducible packaging in CI; it does not replace installation and testing on a physical Android device.
