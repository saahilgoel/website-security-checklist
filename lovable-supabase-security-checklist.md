# Lovable and Supabase Security Checklist

**Short answer:** is a Lovable app secure? It can be, but security depends on your Supabase configuration, not on the tool that generated the front end. The most common serious issue is **missing or permissive Row Level Security (RLS)**, which lets anyone holding the public anon key read or change data. The checks below also apply to Bolt, v0, Cursor and any other builder that connects to Supabase.

> Run these only on projects you own. Do not probe anyone else's Supabase project.

## Contents

1. [Why Supabase apps leak data](#1-why-supabase-apps-leak-data)
2. [Row Level Security](#2-row-level-security)
3. [Keys: anon vs service role](#3-keys-anon-vs-service-role)
4. [Auth settings](#4-auth-settings)
5. [Storage buckets](#5-storage-buckets)
6. [Edge functions and RPC](#6-edge-functions-and-rpc)
7. [Secrets in the front end](#7-secrets-in-the-front-end)
8. [Using the Supabase advisors](#8-using-the-supabase-advisors)
9. [Lovable-specific checks](#9-lovable-specific-checks)
10. [Test it as two users](#10-test-it-as-two-users)

## 1. Why Supabase apps leak data

Supabase exposes your Postgres tables over a REST API (PostgREST). The front end talks to it directly using the **anon key**, which is public by design. What protects each row is RLS. If RLS is off on a table in an exposed schema, the anon key can read and write that table. AI builders sometimes create tables without enabling RLS, or add a policy such as `using (true)` to "make it work".

## 2. Row Level Security

- [ ] RLS is **enabled on every table** in the `public` schema (or any schema exposed through the API).
- [ ] No policy uses `using (true)` or `with check (true)` for tables that hold user data.
- [ ] Policies tie rows to the signed-in user: `using (auth.uid() = user_id)`.
- [ ] Separate policies for `select`, `insert`, `update` and `delete`; `update` policies also have `with check`.
- [ ] Multi-tenant apps: policies check membership in the workspace/organisation, not just "is logged in".
- [ ] Views run with `security_invoker = true` (Postgres 15+), otherwise they can bypass RLS of the underlying tables.
- [ ] `security definer` functions set `search_path` and check `auth.uid()` internally.

Find tables without RLS (run in the SQL editor of your own project):

```sql
select schemaname, tablename, rowsecurity
from pg_tables
where schemaname = 'public'
order by rowsecurity, tablename;   -- rowsecurity = false needs attention
```

List policies and look for `true`:

```sql
select schemaname, tablename, policyname, cmd, qual, with_check
from pg_policies
where schemaname = 'public';
```

Example owner-only policy:

```sql
alter table public.notes enable row level security;

create policy "owners read own notes"
  on public.notes for select
  using (auth.uid() = user_id);

create policy "owners write own notes"
  on public.notes for insert
  with check (auth.uid() = user_id);
```

## 3. Keys: anon vs service role

| Key | Safe in browser? | Notes |
|---|---|---|
| `anon` / publishable key | Yes | Only as safe as your RLS policies |
| `service_role` / secret key | **Never** | Bypasses RLS entirely. Server-side only. |
| Database connection string | **Never** | Server-side only |

- [ ] The service-role key appears nowhere in the front-end code, repo history or build output.
- [ ] If it was ever exposed, **rotate it** in the Supabase dashboard (Project Settings, API).

Passive check on your own deployed site:

```bash
# service_role JWTs decode to a payload containing "role":"service_role"
curl -s https://your-app.example/assets/index.js \
  | grep -oE 'eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}' \
  | while read -r jwt; do
      payload=$(echo "$jwt" | cut -d. -f2 | tr '_-' '/+' | base64 -d 2>/dev/null)
      echo "$payload" | grep -o '"role":"[a-z_]*"'
    done | sort | uniq -c
# Expect only "anon". Any "service_role" means rotate the key now.
```

## 4. Auth settings

- [ ] Email confirmation is on unless you have a deliberate reason.
- [ ] Redirect URLs (Auth settings, URL configuration) are an explicit list, not wildcards for domains you do not control.
- [ ] Sign-ups are restricted if the app is invite-only.
- [ ] Password minimum length and leaked-password protection are enabled; MFA is on for admin users.
- [ ] Roles are stored in a table protected by RLS, **not** in `user_metadata`, which users can edit themselves. Use `app_metadata` or a roles table for authorization.

## 5. Storage buckets

- [ ] Buckets are private unless the files are intentionally public.
- [ ] Storage policies (on `storage.objects`) restrict access per user or per folder, for example `(storage.foldername(name))[1] = auth.uid()::text`.
- [ ] Signed URLs have short expiry.
- [ ] Upload size and MIME types are limited.

## 6. Edge functions and RPC

- [ ] Edge functions verify the JWT (`verify_jwt` on) unless the endpoint is intentionally public (for example a signed webhook).
- [ ] Webhook handlers (Stripe and others) verify signatures.
- [ ] Postgres functions callable via `rpc()` check `auth.uid()` and are not `security definer` without reason. Revoke `execute` from `anon`/`public` for functions that should not be public.
- [ ] Third-party API keys (OpenAI, email provider) live in edge-function secrets, never in browser code.

## 7. Secrets in the front end

Builders sometimes paste keys directly into components.

- [ ] Search your repository: `git grep -nE "sk_live_|sk-[A-Za-z0-9]{20,}|service_role|AKIA[0-9A-Z]{16}"`.
- [ ] Production bundles contain only public keys (see the check in section 3).
- [ ] Source maps are not publicly served: `curl -s -o /dev/null -w "%{http_code}\n" https://your-app.example/assets/index.js.map` should not return 200.

## 8. Using the Supabase advisors

- [ ] Open **Advisors** (Security) in the Supabase dashboard and clear every warning: RLS disabled, policy exists but RLS disabled, security-definer views, mutable function search paths, exposed auth users.
- [ ] Re-run advisors after every schema change.

## 9. Lovable-specific checks

- [ ] Review each generated migration or SQL change before applying it; look for `disable row level security` and `using (true)`.
- [ ] Use the built-in security scan or review step before publishing, and treat its output as a starting point, not proof of safety.
- [ ] Keep staging and production Supabase projects separate.
- [ ] Do not paste production keys into chat prompts; rotate any that you did.
- [ ] After connecting a custom domain, re-check headers: see [vibe-coding-security-checklist.md](vibe-coding-security-checklist.md#7-headers-tls-and-cors).

## 10. Test it as two users

The most reliable test is behavioural:

1. Create two ordinary accounts, A and B. Add a record as B.
2. Sign in as A. Try to read, edit and delete B's record by ID through the app and through the REST API with A's token.
3. Sign out and repeat with no token (anon).
4. Expected result for every attempt: empty result, 401, 403 or 404.

Anything else is a finding. A worked example of how a cross-account read is written up: [pentest-report-sample.md](pentest-report-sample.md).

---

## About this checklist

Maintained by the Rootscan team (Shiprocket Inc). MIT licensed. Back to the [full checklist index](README.md). Only test sites you own or are authorised to test.

Rootscan ([rootscan.ai](https://rootscan.ai/)) runs a free website security scan with no account, and offers AI pentests for web apps on a pay-per-pentest basis. Starts at $49. Typical custom apps around $149. Exact price shown before you pay.
