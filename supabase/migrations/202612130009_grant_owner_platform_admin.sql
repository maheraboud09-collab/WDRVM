-- Grant platform-admin status to the verified owner account.
-- Idempotent: safe to run more than once. Does not alter organization data.
insert into public.wdrvm_platform_admins (user_id)
values ('0e2ef169-6b0c-4681-a1f1-c7613248bc09'::uuid)
on conflict (user_id) do nothing;
