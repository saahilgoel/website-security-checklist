# Website security checklist by Rootscan AI pentest

[Rootscan](https://rootscan.ai/) is an AI pentest for websites and web apps: free public security scan, paid AI pentests. Starts at $49. Typical custom apps around $149. Exact price shown before you pay. See [pricing](https://rootscan.ai/pricing/). This repository collects free website security checklists, including a [vibe coding security checklist](vibe-coding-security-checklist.md), plus a [penetration test report sample](pentest-report-sample.md) you can compare against a real report.

[![Free security scan by Rootscan](https://rootscan.ai/badge/scan.svg)](https://rootscan.ai/free-scan?url=YOUR-SITE.com&utm_source=github&utm_medium=readme_badge)

**Try it in your browser first (no sign-up):** https://rootscan.ai/free-scan?url=YOUR-SITE.com&utm_source=github&utm_medium=readme&utm_campaign=website-security-checklist

A practical, plain-language checklist for owners and small teams who run a website or web app. Work through it top to bottom. Most items take minutes and need no security background.

> **Use this only on sites you own or are authorised to check.** The checks below only read what any visitor's browser could read, but checking someone else's site without permission can still break their terms or the law.

Maintained by the Rootscan team (rootscan.ai). MIT licensed. Corrections welcome via issues.

## Checklist index

| Guide | Use it when |
|---|---|
| [Pre-launch security checklist](pre-launch-security-checklist.md) | You are about to launch any website or web app |
| [Vibe coding security checklist](vibe-coding-security-checklist.md) | Your app was built with Lovable, Bolt, v0, Cursor, Claude Code or similar |
| [Next.js security checklist](nextjs-security-checklist.md) | You run Next.js (App Router or Pages Router) |
| [Lovable and Supabase security checklist](lovable-supabase-security-checklist.md) | Your app uses Supabase, with Lovable or any other builder |
| [Pentest report sample and template](pentest-report-sample.md) | You need to read, judge or write a penetration test report |
| [`check.sh`](check.sh) | You want a passive, read-only command-line check of your own site |

The sections below are the general website checklist.

## 1. HTTPS and TLS

- [ ] The whole site loads over `https://`, including images, scripts and forms.
- [ ] `http://` requests redirect to `https://` with a permanent (301/308) redirect.
- [ ] The certificate is valid, not expired, and matches the domain (including `www` if you use it).
- [ ] The certificate renews automatically (Let's Encrypt, your host or CDN).
- [ ] Old TLS versions (1.0 and 1.1) are turned off; TLS 1.2 and 1.3 are on.
- [ ] No "mixed content": pages served over HTTPS do not load scripts or styles over HTTP.
- [ ] **HSTS** is set so browsers always use HTTPS:
  ```
  Strict-Transport-Security: max-age=31536000; includeSubDomains
  ```

Quick check:
```bash
curl -sI http://example.com | grep -i -E "^(HTTP|location)"
curl -sI https://example.com | grep -i strict-transport-security
```

## 2. Security headers

| Header | What it does | Sensible starting value |
|---|---|---|
| `Content-Security-Policy` | Limits which scripts, styles and frames can load; reduces XSS impact | Start in `Content-Security-Policy-Report-Only`, then enforce |
| `X-Content-Type-Options` | Stops browsers guessing file types | `nosniff` |
| `X-Frame-Options` or CSP `frame-ancestors` | Prevents clickjacking | `SAMEORIGIN` or `frame-ancestors 'self'` |
| `Referrer-Policy` | Limits what URLs leak to other sites | `strict-origin-when-cross-origin` |
| `Permissions-Policy` | Turns off browser features you don't use | e.g. `camera=(), microphone=(), geolocation=()` |

- [ ] Each header above is present on the homepage and on login/checkout pages.
- [ ] Headers are set once, at the web server, CDN or app framework, not duplicated with conflicting values.

Quick check:
```bash
curl -sI https://example.com
```

## 3. Exposed files and folders

Files that should never be downloadable from the public web:

- [ ] `.env`, `.env.local`, `.env.production` (database passwords, API keys)
- [ ] `.git/` (the whole source history, often including old secrets) and `.svn/`
- [ ] Backup and archive files: `backup.zip`, `site.tar.gz`, `db.sql`, `dump.sql`
- [ ] Editor and deploy leftovers: `.DS_Store`, `*.bak`, `*.old`, `config.php.bak`
- [ ] Debug pages: `phpinfo.php`, `server-status`, framework debug endpoints
- [ ] Admin panels are not linked publicly and require strong authentication (MFA where possible)
- [ ] Directory listing is disabled

If any of these are exposed: remove or block the file, then **rotate every secret it contained**. Deleting the file does not undo a leak.

Check for yourself (GET only, your own site):
```bash
./check.sh https://example.com
```

## 4. Cookies and CORS

Cookies used for login or sessions should carry:

- [ ] `Secure`: only sent over HTTPS
- [ ] `HttpOnly`: not readable by JavaScript
- [ ] `SameSite=Lax` or `SameSite=Strict`: limits cross-site sending (use `None` only with `Secure`, and only when needed)
- [ ] Sensible expiry; session cookies are cleared on logout

CORS (cross-origin resource sharing):

- [ ] `Access-Control-Allow-Origin` is not `*` on responses that include user data
- [ ] `Access-Control-Allow-Origin: *` is never combined with `Access-Control-Allow-Credentials: true`
- [ ] Allowed origins are an explicit list you control

## 5. CMS, plugin and theme hygiene

For WordPress, WooCommerce, Joomla, Drupal, Magento and similar:

- [ ] Core, plugins and themes are on current versions; auto-updates are on for security releases
- [ ] Unused plugins and themes are deleted, not just deactivated
- [ ] Plugins come from the official repository or a trusted vendor
- [ ] Admin usernames are not guessable defaults (`admin`); MFA is enabled for admins
- [ ] Login pages are rate-limited
- [ ] File editing from the admin dashboard is disabled (e.g. `DISALLOW_FILE_EDIT` in WordPress)
- [ ] Uploads folder cannot execute scripts
- [ ] Backups run automatically and a restore has been tested

## 6. Accounts, email and recovery

- [ ] MFA on hosting, DNS, domain registrar, CMS admin and email accounts
- [ ] Former staff and agencies have had access removed
- [ ] SPF, DKIM and DMARC are set for your domain so others can't easily spoof your email
- [ ] Domain auto-renew is on and registrar lock is enabled

## 7. After you fix things

- [ ] Re-run the checks above and confirm each item passes.
- [ ] Note the date and what changed, so the next check is quick.

---

For a deeper check of a site you own, [Rootscan (rootscan.ai)](https://rootscan.ai/) runs a free public security scan with no account, and offers AI pentests on a pay-per-pentest basis. Starts at $49. Typical custom apps around $149. Exact price shown before you pay.

## License

[MIT](LICENSE) © 2026 Shiprocket Inc.
