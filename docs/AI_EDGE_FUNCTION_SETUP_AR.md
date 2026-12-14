# Supabase Edge Function deployment notes

Deploy function directory `supabase/functions/wdrvm-ai-chat` as `wdrvm-ai-chat`.
Set secrets in Supabase, never in the Android app:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `WDRVM_AI_API_KEY`
- `WDRVM_AI_MODEL`
- optional `WDRVM_AI_BASE_URL` (OpenAI-compatible endpoint)
- `WDRVM_ALLOWED_ORIGIN` (replace the placeholder with the deployed app origin)

The client must call the deployed function URL and include the authenticated Supabase access token plus `organization_id`. The function verifies the user and active organization membership before loading a small, recent, tenant-scoped snapshot.

Important:
- This function depends on the migration `202612140001_wdrvm_saas_core.sql` being reviewed and applied to a staging project.
- It uses the user's JWT and RLS; it deliberately does not use a service-role key.
- Rate limiting, abuse monitoring, billing quotas, audit persistence, and provider-specific evaluation are still required before production.
- Verify that the Supabase project has the required Edge Function secrets configured.
- The function has not been deployed or integration-tested against a live Supabase project.
