# Pre-Launch Security Checklist for Websites and Web Apps

**Short answer:** before launch, confirm eight things: HTTPS and HSTS, security headers, no exposed files, no secrets in client code, authorization on every API, hardened accounts and cookies, patched dependencies, and working backups plus logging. Each section below is a quick pass/fail list you can finish in an afternoon.

> Only test sites you own or are authorised to test. Commands are GET/HEAD requests only.

## Contents

1. [Domain, DNS and email](#1-domain-dns-and-email)
2. [HTTPS and TLS](#2-https-and-tls)
3. [Security headers](#3-security-headers)
4. [Exposed files and debug endpoints](#4-exposed-files-and-debug-endpoints)
5. [Secrets and configuration](#5-secrets-and-configuration)
6. [Authentication, sessions and cookies](#6-authentication-sessions-and-cookies)
7. [Authorization and data access](#7-authorization-and-data-access)
8. [Input, uploads and third-party scripts](#8-input-uploads-and-third-party-scripts)
9. [Dependencies and platform](#9-dependencies-and-platform)
10. [Logging, backups and incident basics](#10-logging-backups-and-incident-basics)
11. [Launch-day script](#11-launch-day-script)

## 1. Domain, DNS and email

- [ ] Registrar account has MFA; domain lock and auto-renew are on.
- [ ] DNS provider account has MFA; no dangling CNAMEs pointing at services you no longer use (subdomain takeover).
- [ ] SPF, DKIM and DMARC are published for your sending domain.

```bash
dig +short TXT example.com | grep -i spf
dig +short TXT _dmarc.example.com
```

## 2. HTTPS and TLS

- [ ] All pages and assets load over HTTPS; `http://` redirects with 301/308.
- [ ] Certificate valid, auto-renewing, covers `www` and apex.
- [ ] TLS 1.2+ only; HSTS enabled (`Strict-Transport-Security: max-age=31536000; includeSubDomains`).

```bash
curl -sI http://example.com  | grep -i -E "^(HTTP|location)"
curl -sI https://example.com | grep -i strict-transport-security
echo | openssl s_client -connect example.com:443 -servername example.com 2>/dev/null | openssl x509 -noout -dates
```

## 3. Security headers

| Header | Target value |
|---|---|
| `Content-Security-Policy` | Defined (start with `Report-Only`) |
| `X-Content-Type-Options` | `nosniff` |
| `Referrer-Policy` | `strict-origin-when-cross-origin` |
| `Permissions-Policy` | Disable unused features |
| `frame-ancestors` (CSP) or `X-Frame-Options` | `'self'` / `SAMEORIGIN` |

```bash
curl -sI https://example.com | grep -i -E "content-security-policy|x-content-type|referrer-policy|permissions-policy|x-frame-options"
```

## 4. Exposed files and debug endpoints

Each of these should return 404 or 403, never 200:

```bash
for p in .env .env.production .git/HEAD .git/config .svn/entries backup.zip db.sql dump.sql \
         .DS_Store phpinfo.php server-status wp-config.php.bak composer.json.bak; do
  printf '%s  /%s\n' "$(curl -s -o /dev/null -w '%{http_code}' "https://example.com/$p")" "$p"
done
```

- [ ] Directory listing off.
- [ ] No staging, test or admin subdomains publicly reachable without authentication.
- [ ] `robots.txt` does not advertise sensitive paths (it is public, not a lock).
- [ ] Source maps not served in production.

## 5. Secrets and configuration

- [ ] No secrets in the repository, its history, client bundles or error pages.
- [ ] Production secrets differ from development secrets.
- [ ] Any key ever exposed has been rotated.
- [ ] Debug mode and verbose errors are off.

```bash
git log --all --oneline -S"sk_live_" | head      # history search for a key prefix
git grep -nE "(AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----)"
```

## 6. Authentication, sessions and cookies

- [ ] MFA available (required for admins).
- [ ] Rate limiting and lockout on login, signup and password reset.
- [ ] Cookies carry `Secure`, `HttpOnly`, `SameSite=Lax` or `Strict`.
- [ ] Reset and invite tokens are single-use and short-lived.
- [ ] No default credentials or demo accounts.

```bash
curl -sI https://example.com/login | grep -i set-cookie
```

## 7. Authorization and data access

- [ ] Every API route checks that the caller may access that specific record (object-level checks).
- [ ] Admin functions are enforced on the server.
- [ ] Two-account test passed: account A cannot read or modify account B's data by changing an ID.
- [ ] CORS is an explicit allow-list; no `*` with credentials.
- [ ] Rate limits on expensive or enumerable endpoints.

Why this matters most: see [pentest-report-sample.md](pentest-report-sample.md).

## 8. Input, uploads and third-party scripts

- [ ] Parameterised queries everywhere; user content escaped on output.
- [ ] Uploads: size and type limits, stored outside the web root or on object storage, never executed.
- [ ] Third-party scripts are limited, loaded from known sources, and use Subresource Integrity where practical.
- [ ] Webhooks verify signatures; server-side URL fetches block internal IP ranges.

## 9. Dependencies and platform

- [ ] Framework, CMS, plugins and libraries are patched; lockfile committed.
- [ ] `npm audit`, `pip-audit` or `osv-scanner` run clean or with accepted exceptions.
- [ ] CMS: unused plugins deleted, admin file editing disabled, auto-updates on for security releases.
- [ ] Hosting, CDN and database dashboards have MFA and least-privilege team access.

## 10. Logging, backups and incident basics

- [ ] Authentication events and errors are logged without logging passwords or tokens.
- [ ] Automated backups exist and a restore has been tested.
- [ ] You know who gets alerts, and where users can report a vulnerability: publish `/.well-known/security.txt`.

```text
# /.well-known/security.txt
Contact: mailto:security@example.com
Expires: 2027-12-31T23:59:59Z
Preferred-Languages: en
```

## 11. Launch-day script

```bash
# from the root of this repository
./check.sh https://example.com
```

`check.sh` is a passive, read-only script covering HTTPS, headers, exposed paths and cookies. A clean result is not proof of security; it is a baseline.

For framework-specific lists see [nextjs-security-checklist.md](nextjs-security-checklist.md), [lovable-supabase-security-checklist.md](lovable-supabase-security-checklist.md) and [vibe-coding-security-checklist.md](vibe-coding-security-checklist.md).

---

## About this checklist

Maintained by the Rootscan team (Shiprocket Inc). MIT licensed. Back to the [full checklist index](README.md). Only test sites you own or are authorised to test.

Rootscan ([rootscan.ai](https://rootscan.ai/)) runs a free website security scan with no account, and offers AI pentests for web apps on a pay-per-pentest basis. Starts at $49. Typical custom apps around $149. Exact price shown before you pay.
