# Next.js Security Checklist (App Router and Pages Router)

**Short answer:** most Next.js security problems come from five places: leaking server-only values to the client, missing authorization in route handlers and server actions, running an unpatched Next.js version, unsafe rendering of user content, and missing headers. This checklist covers each with concrete checks.

> Run commands only against apps you own or are authorised to test.

## Contents

1. [Keep Next.js and dependencies patched](#1-keep-nextjs-and-dependencies-patched)
2. [Environment variables and secrets](#2-environment-variables-and-secrets)
3. [Authentication and authorization](#3-authentication-and-authorization)
4. [Server Actions and Route Handlers](#4-server-actions-and-route-handlers)
5. [Middleware is not your only gate](#5-middleware-is-not-your-only-gate)
6. [Rendering untrusted content (XSS)](#6-rendering-untrusted-content-xss)
7. [Security headers and CSP](#7-security-headers-and-csp)
8. [Source maps, build output and `/_next/`](#8-source-maps-build-output-and-_next)
9. [Images, redirects and SSRF](#9-images-redirects-and-ssrf)
10. [Deployment checks](#10-deployment-checks)

## 1. Keep Next.js and dependencies patched

Next.js has had serious advisories, including middleware authorization bypass (CVE-2025-29927) and several denial-of-service and cache-poisoning issues. Treat framework upgrades as security work.

- [ ] Running a currently supported Next.js release with all security patches. Check the [Next.js security advisories](https://github.com/vercel/next.js/security/advisories) for your major version.
- [ ] `react` and `react-dom` are on matching patched versions (React Server Components issues have been fixed in patch releases).
- [ ] Dependabot, Renovate or a weekly `npm audit` is running.

```bash
npm ls next react react-dom
npm audit --omit=dev
```

Passive fingerprint of what visitors can see:

```bash
curl -sI https://example.com | grep -i -E "x-powered-by|server|x-vercel|x-nextjs"
```

- [ ] `X-Powered-By: Next.js` is removed with `poweredByHeader: false` in `next.config.js` (minor, but reduces fingerprinting).

## 2. Environment variables and secrets

- [ ] Only variables **prefixed `NEXT_PUBLIC_`** are inlined into browser bundles. Everything else stays on the server. Never give a secret the `NEXT_PUBLIC_` prefix.
- [ ] Server-only modules import `server-only` so a mistaken client import fails the build.
- [ ] `.env*` files are git-ignored and not publicly served.
- [ ] Search the built client bundle for secrets before every release.

```bash
# After `next build`: look for key-shaped strings in client output
grep -rE "(sk_live_|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----)" .next/static || echo "no matches"
```

## 3. Authentication and authorization

- [ ] Use a maintained auth library (Auth.js, Clerk, Supabase Auth, Auth0) rather than custom session code.
- [ ] Session cookies: `Secure`, `HttpOnly`, `SameSite=Lax`.
- [ ] **Authorization is checked next to the data access**, in a data-access layer that every page, route handler and action calls. Do not rely on layouts or UI hiding.
- [ ] Layouts do not re-render on navigation, so a check placed only in a layout may not run for every request. Check in each page or data function.
- [ ] Object-level checks: queries filter by the current user or tenant (`where: { id, ownerId: session.user.id }`).

## 4. Server Actions and Route Handlers

Every Server Action and `route.ts` handler is a public HTTP endpoint, even if you only call it from your own UI.

- [ ] Each action/handler verifies the session and the caller's permission **inside** the function.
- [ ] Inputs are validated with a schema (Zod, Valibot) on the server.
- [ ] State-changing handlers are `POST`/`PUT`/`DELETE`, not `GET`.
- [ ] CSRF: Server Actions compare `Origin` to `Host`; if you sit behind a proxy, configure `serverActions.allowedOrigins`. Custom route handlers that use cookies need their own CSRF protection (SameSite cookies plus an origin check).
- [ ] Return only the fields the client needs; do not return whole database rows.
- [ ] Unused exported actions are removed; closed-over variables in actions are not trusted as secret.

## 5. Middleware is not your only gate

- [ ] Middleware is used for coarse redirects, not as the only authorization layer. The `x-middleware-subrequest` bypass (CVE-2025-29927) showed why.
- [ ] If you must run on an affected version, block external requests carrying the `x-middleware-subrequest` header at your proxy or CDN while you upgrade.
- [ ] Protected pages and APIs also verify the session themselves.

## 6. Rendering untrusted content (XSS)

- [ ] React escapes by default; the risk is in `dangerouslySetInnerHTML`, `href={userInput}` (`javascript:` URLs) and unsanitised Markdown/HTML.
- [ ] Sanitise rich text with DOMPurify (or a server-side equivalent) before rendering.
- [ ] URLs from users are checked against `http:`/`https:` schemes.
- [ ] JSON embedded in `<script>` tags is serialised safely (escape `<`).

## 7. Security headers and CSP

Add headers in `next.config.js`:

```js
// next.config.js
const securityHeaders = [
  { key: "Strict-Transport-Security", value: "max-age=31536000; includeSubDomains" },
  { key: "X-Content-Type-Options", value: "nosniff" },
  { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
  { key: "Permissions-Policy", value: "camera=(), microphone=(), geolocation=()" },
  { key: "Content-Security-Policy", value: "frame-ancestors 'self'" },
];

module.exports = {
  poweredByHeader: false,
  async headers() {
    return [{ source: "/(.*)", headers: securityHeaders }];
  },
};
```

- [ ] Full CSP uses nonces (set in middleware) rather than `'unsafe-inline'` where possible; start with `Content-Security-Policy-Report-Only`.

```bash
curl -sI https://example.com | grep -i -E "content-security-policy|strict-transport|x-content-type|referrer-policy|permissions-policy"
```

## 8. Source maps, build output and `/_next/`

- [ ] `productionBrowserSourceMaps` is `false` (the default) unless you deliberately upload maps to an error tracker and do not serve them publicly.
- [ ] Nothing sensitive is baked into pages at build time (`getStaticProps`, static `generateStaticParams` output is public).

```bash
# Expect 404 for maps
curl -s -o /dev/null -w "%{http_code}\n" https://example.com/_next/static/chunks/main.js.map
```

## 9. Images, redirects and SSRF

- [ ] `images.remotePatterns` lists specific hosts, not `**`.
- [ ] Redirect and `?callbackUrl=` values are validated against an allow-list to prevent open redirects.
- [ ] Server-side `fetch(userUrl)` blocks private and metadata IP ranges (`127.0.0.0/8`, `10.0.0.0/8`, `169.254.169.254`, and so on).

## 10. Deployment checks

- [ ] Preview deployments are not publicly indexable or are protected by auth; previews often point at real data.
- [ ] Production and preview use separate secrets and databases.
- [ ] Error pages do not expose stack traces.
- [ ] Rate limiting on login, signup, password reset and expensive endpoints.
- [ ] Run [pre-launch-security-checklist.md](pre-launch-security-checklist.md) and `./check.sh` before launch.

---

## About this checklist

Maintained by the Rootscan team (Shiprocket Inc). MIT licensed. Back to the [full checklist index](README.md). Only test sites you own or are authorised to test.

Rootscan ([rootscan.ai](https://rootscan.ai/)) runs a free website security scan with no account, and offers AI pentests for web apps on a pay-per-pentest basis. Starts at $49. Typical custom apps around $149. Exact price shown before you pay.
