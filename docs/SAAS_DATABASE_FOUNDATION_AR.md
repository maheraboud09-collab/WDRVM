# WDRVM SaaS foundation — database and tenant isolation

## Scope
This migration introduces a separate, prefixed schema foundation for organizations, memberships, sites, assets, read-only telemetry and audit events. It uses Supabase Auth identities and Row Level Security.

## Apply with caution
- This is a proposed staging migration, not an applied production database change.
- Review existing project schema, backup the database, and test against a disposable/staging Supabase project first.
- It does not migrate existing local app records into these tables.
- It intentionally provides no client-side telemetry insert or audit-write policy; ingestion/audit writes belong to a trusted server/edge gateway.
- The organization creator is not automatically granted an owner membership by this migration. A trusted onboarding RPC/server transaction must create the organization and its owner membership atomically. Do not work around this by trusting a client-supplied role.
- Supabase service-role credentials must never be embedded in the Android app or browser code.

## Required server workflows
1. Authenticated onboarding creates organization + owner membership in one server transaction.
2. Admin invites a user; invite acceptance creates membership only after identity verification.
3. Edge gateway authenticates with a per-gateway credential/certificate and writes telemetry through a server-side role.
4. API derives organization scope from the verified session and membership, never from an arbitrary client-provided organization ID.
5. Every sensitive mutation appends an audit event on the server.

## Required tests before production
- User A cannot read or mutate User B's organization, sites, assets, telemetry, memberships or audit records.
- Viewer/operator cannot modify configuration or memberships.
- Suspended memberships immediately lose access.
- Cross-organization site/asset references are rejected by composite foreign keys.
- Anonymous users cannot read tenant tables.
- Service credentials are server-only and rotated.
- Backups and restore are verified.
