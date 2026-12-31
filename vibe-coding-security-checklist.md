# Vibe Coding Security Checklist: 25 Checks for AI-Built Apps

**Short answer:** AI-generated apps (Lovable, Bolt, v0, Cursor, Claude Code, Replit and similar) ship fast, but the same handful of mistakes recur: secrets in client-side code, missing authorization on API routes, databases open to any signed-in user, and no security headers. Work through the checks below before you share the URL publicly.

> **Scope:** run these only against apps you own or are authorised to test. Every command here is a plain GET/HEAD request, the same thing a browser does.

## Contents

1. [What are the security risks of vibe coding?](#1-what-are-the-security-risks-of-vibe-coding)
2. [Secrets and API keys](#2-secrets-and-api-keys)
3. [Authentication and sessions](#3-authentication-and-sessions)
4. [Authorization (the most-missed layer)](#4-authorization-the-most-missed-layer)
5. [Database and storage rules](#5-database-and-storage-rules)
6. [Input handling and injection](#6-input-handling-and-injection)
7. [Headers, TLS and CORS](#7-headers-tls-and-cors)
8. [Dependencies and build output](#8-dependencies-and-build-output)
9. [Reviewing AI-written code](#9-reviewing-ai-written-code)
10. [Final pre-share pass](#10-final-pre-share-pass)

## 1. What are the security risks of vibe coding?

AI assistants optimise for "it works", not "it is safe by default". Typical failures:

- **Hard-coded secrets:** API keys pasted into front-end files, which then ship to every visitor.
- **Authentication without authorization:** the app checks you are logged in, but not that the record you request is yours (IDOR / BOLA, CWE-639).
- **Permissive database rules:** row-level security off, or policies like `using (true)`.
- **Unvalidated input:** string-built SQL, `dangerouslySetInnerHTML`, `eval`, unrestricted file uploads.
- **Defaults left on:** debug mode, verbose errors, source maps, open CORS, example admin routes.
- **Unreviewed dependencies:** invented or outdated package names, and packages added without a lockfile review.

## 2. Secrets and API keys

- [ ] No secret keys (Stripe `sk_live_`, OpenAI/Anthropic keys, database URLs, service-role keys, AWS keys) appear in front-end code. Only keys designed to be public (for example Stripe `pk_`, Supabase anon key) may ship to the browser.
- [ ] `.env` files are in `.gitignore` and have never been committed. Check history too: `git log --all --full-history -- .env`.
- [ ] Any key that was ever pasted into a chat, a prompt or a public repo is **rotated**, not just deleted.
- [ ] Server-only keys are read in server code (API routes, edge functions), never prefixed with `NEXT_PUBLIC_`, `VITE_` or `REACT_APP_` (those prefixes expose a variable to the browser).
- [ ] Production source maps are off, or not publicly served, so your original code and comments are not downloadable.

Passive checks:

```bash
# Is .env or .git publicly readable? (expect 404/403, not 200)
curl -s -o /dev/null -w "%{http_code} /.env\n"      https://example.com/.env
curl -s -o /dev/null -w "%{http_code} /.git/HEAD\n" https://example.com/.git/HEAD

# Look for key-shaped strings in your own shipped JavaScript
curl -s https://example.com/ | grep -oE 'src="[^"]+\.js"' | head
curl -s https://example.com/assets/index.js | grep -oE '(sk_live_[A-Za-z0-9]{10,}|AKIA[0-9A-Z]{16}|sk-[A-Za-z0-9]{20,})' | head

# Are source maps served? (expect 404)
curl -s -o /dev/null -w "%{http_code}\n" https://example.com/assets/index.js.map
```

## 3. Authentication and sessions

- [ ] Use a managed auth provider (Supabase Auth, Clerk, Auth0, NextAuth/Auth.js) instead of AI-written password handling.
- [ ] Passwords are hashed with argon2id, bcrypt or scrypt, never stored in plain text or with MD5/SHA-1.
- [ ] Session cookies are `Secure`, `HttpOnly` and `SameSite=Lax` (or `Strict`).
- [ ] Login, signup and password reset are rate-limited.
- [ ] Password-reset and magic-link tokens are single-use and expire quickly.
- [ ] Admin accounts use MFA; there are no default or seeded demo accounts in production.
- [ ] Logout invalidates the session server-side.

## 4. Authorization (the most-missed layer)

Authentication answers "who are you?". Authorization answers "may you read or change this record?". AI-generated code often skips the second question.

- [ ] Every API route and server action checks ownership, not just login state. Query by `id AND owner_id = current_user`, not by `id` alone.
- [ ] Changing an ID in a URL or request body (`/api/invoices/101` to `/102`) never returns another user's data.
- [ ] Role and tenant values come from the server-side session, never from a field the client sends (`isAdmin`, `workspace_id`, `role`).
- [ ] Admin routes are checked on the server; hiding a menu item is not access control.
- [ ] Test with two ordinary accounts: account A must get 403/404 on every object that belongs to account B.

See the worked example in [pentest-report-sample.md](pentest-report-sample.md).

## 5. Database and storage rules

- [ ] Row-level security (RLS) is **enabled** on every table exposed through a client SDK or REST API.
- [ ] Policies reference `auth.uid()` (or equivalent), not `true`.
- [ ] The service-role / admin key is never used in browser code.
- [ ] Storage buckets are private unless files are meant to be public; signed URLs expire.
- [ ] File uploads check type and size on the server and are not served from a path that can execute scripts.

Details for Supabase-backed apps: [lovable-supabase-security-checklist.md](lovable-supabase-security-checklist.md).

## 6. Input handling and injection

- [ ] Database queries use parameters or an ORM, never string concatenation with user input.
- [ ] User-supplied HTML is escaped or sanitised (for example DOMPurify) before rendering; avoid `dangerouslySetInnerHTML` and `innerHTML` with untrusted data.
- [ ] No `eval`, `new Function` or shell commands built from user input.
- [ ] Redirect targets (`?next=`, `?redirect=`) are validated against an allow-list.
- [ ] Server-side URL fetching (webhooks, image proxies, "import from URL") blocks internal addresses (SSRF).
- [ ] Webhooks (Stripe and others) verify the signature before trusting the payload.

## 7. Headers, TLS and CORS

```bash
curl -sI https://example.com | grep -i -E "strict-transport|content-security|x-content-type|referrer-policy|permissions-policy|x-frame|access-control"
```

- [ ] HTTPS everywhere with HSTS (`Strict-Transport-Security: max-age=31536000; includeSubDomains`).
- [ ] `Content-Security-Policy` set (start in report-only mode), `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`.
- [ ] `Access-Control-Allow-Origin` is an explicit allow-list, never `*` together with credentials.
- [ ] No stack traces or debug pages visible on errors.

More detail in the main [README](README.md) and `check.sh`.

## 8. Dependencies and build output

- [ ] Lockfile committed; `npm audit` / `pip-audit` / `osv-scanner` run before launch.
- [ ] Every package an AI assistant added actually exists on the official registry and is the well-known one (typosquatting and "hallucinated package" attacks are real).
- [ ] Framework is on a patched version (see [nextjs-security-checklist.md](nextjs-security-checklist.md)).
- [ ] No test, seed or admin routes deployed to production.

```bash
npm audit --omit=dev
# or, language-agnostic:
osv-scanner --lockfile=package-lock.json
```

## 9. Reviewing AI-written code

Ask the assistant (or a reviewer) these specific questions about each route:

1. Who can call this? What happens when no one is logged in?
2. What stops user A reaching user B's record?
3. What happens with an unexpected type, a huge payload or a missing field?
4. Which secrets does this file touch, and does it run in the browser?
5. What is logged, and does it contain tokens or personal data?

## 10. Final pre-share pass

- [ ] Run [pre-launch-security-checklist.md](pre-launch-security-checklist.md).
- [ ] Run `./check.sh https://your-app.example` from this repo.
- [ ] Re-test after every large AI-generated change; fixes can reintroduce old bugs.

---

## About this checklist

Maintained by the Rootscan team (Shiprocket Inc). MIT licensed. Back to the [full checklist index](README.md). Only test sites you own or are authorised to test.

Rootscan ([rootscan.ai](https://rootscan.ai/)) runs a free website security scan with no account, and offers AI pentests for web apps on a pay-per-pentest basis. Starts at $49. Typical custom apps around $149. Exact price shown before you pay.
