#!/usr/bin/env bash
# check.sh - passive website security check (GET/HEAD only)
#
# USE ONLY ON SITES YOU OWN OR ARE AUTHORISED TO CHECK.
# This script sends ordinary read requests, the same kind a visitor's browser
# makes. It does not log in, submit forms, send payloads or change anything.
# It is not a penetration test. A clean result is not proof of security.
#
# Usage: ./check.sh https://example.com
# Needs: bash, curl. Optional: openssl (for certificate expiry).
#
# MIT License, Copyright (c) 2026 Shiprocket Inc

set -u

if [ "${1:-}" = "" ] || [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,11p' "$0"
  exit 1
fi

command -v curl >/dev/null 2>&1 || { echo "curl is required" >&2; exit 1; }

TARGET="$1"
case "$TARGET" in
  http://*|https://*) ;;
  *) TARGET="https://$TARGET" ;;
esac
TARGET="${TARGET%/}"
HOSTPORT="${TARGET#*://}"; HOSTPORT="${HOSTPORT%%/*}"
HOST="${HOSTPORT%%:*}"

UA="website-security-checklist/check.sh (owner self-check)"
TIMEOUT=10
ISSUES=0

ok()   { printf '  [OK]   %s\n' "$*"; }
warn() { printf '  [WARN] %s\n' "$*"; ISSUES=$((ISSUES + 1)); }
info() { printf '  [INFO] %s\n' "$*"; }

headers_of() { curl -sS -I -L --max-redirs 5 --max-time "$TIMEOUT" -A "$UA" "$1" 2>/dev/null | tr -d '\r'; }
has_header() { printf '%s\n' "$1" | grep -qi "^$2:"; }

echo "Passive check for: $TARGET"
echo "Only run this on sites you own or are authorised to check."
echo

echo "1. HTTPS and TLS"
HTTP_URL="http://$HOSTPORT/"
HTTP_HEAD="$(curl -sS -I --max-time "$TIMEOUT" -A "$UA" "$HTTP_URL" 2>/dev/null | tr -d '\r')"
if [ -z "$HTTP_HEAD" ]; then
  info "http:// did not respond (may be fine if port 80 is closed)"
elif printf '%s\n' "$HTTP_HEAD" | grep -qi '^location:[[:space:]]*https://'; then
  ok "http:// redirects to https://"
else
  warn "http:// does not redirect to https://"
fi

HTTPS_URL="https://$HOSTPORT/"
HEAD="$(headers_of "$HTTPS_URL")"
if [ -z "$HEAD" ]; then
  warn "https:// did not respond or the TLS handshake failed"
else
  ok "https:// responds"
fi

if has_header "$HEAD" "strict-transport-security"; then
  ok "HSTS present: $(printf '%s\n' "$HEAD" | grep -i '^strict-transport-security:' | tail -1 | cut -d' ' -f2-)"
else
  warn "HSTS (Strict-Transport-Security) missing"
fi

if command -v openssl >/dev/null 2>&1; then
  PORT="${HOSTPORT##*:}"; [ "$PORT" = "$HOSTPORT" ] && PORT=443
  CERT_END="$(echo | timeout "$TIMEOUT" openssl s_client -servername "$HOST" -connect "$HOST:$PORT" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)"
  if [ -n "$CERT_END" ]; then
    if echo | timeout "$TIMEOUT" openssl s_client -servername "$HOST" -connect "$HOST:$PORT" 2>/dev/null | openssl x509 -noout -checkend 1209600 >/dev/null 2>&1; then
      ok "Certificate valid for more than 14 days (expires $CERT_END)"
    else
      warn "Certificate expires within 14 days or is expired (expires $CERT_END)"
    fi
  else
    info "Could not read certificate expiry"
  fi
else
  info "openssl not installed; skipped certificate expiry check"
fi
echo

echo "2. Security headers"
for h in content-security-policy x-content-type-options referrer-policy permissions-policy; do
  if has_header "$HEAD" "$h"; then ok "$h present"; else warn "$h missing"; fi
done
if has_header "$HEAD" "x-frame-options" || printf '%s\n' "$HEAD" | grep -qi '^content-security-policy:.*frame-ancestors'; then
  ok "Clickjacking protection present (X-Frame-Options or CSP frame-ancestors)"
else
  warn "No X-Frame-Options and no CSP frame-ancestors"
fi
echo

echo "3. Cookies"
COOKIES="$(printf '%s\n' "$HEAD" | grep -i '^set-cookie:' || true)"
if [ -z "$COOKIES" ]; then
  info "No Set-Cookie on the homepage response"
else
  printf '%s\n' "$COOKIES" | while IFS= read -r c; do
    name="$(printf '%s' "$c" | sed -E 's/^[Ss]et-[Cc]ookie:[[:space:]]*([^=]+)=.*/\1/')"
    missing=""
    printf '%s' "$c" | grep -qi 'secure'   || missing="$missing Secure"
    printf '%s' "$c" | grep -qi 'httponly' || missing="$missing HttpOnly"
    printf '%s' "$c" | grep -qi 'samesite' || missing="$missing SameSite"
    if [ -z "$missing" ]; then echo "  [OK]   cookie '$name' has Secure, HttpOnly, SameSite"
    else echo "  [WARN] cookie '$name' missing:$missing"; fi
  done
fi

CORS="$(printf '%s\n' "$HEAD" | grep -i '^access-control-allow-origin:' | tail -1 || true)"
if [ -n "$CORS" ]; then
  if printf '%s' "$CORS" | grep -q '\*' && printf '%s\n' "$HEAD" | grep -qi '^access-control-allow-credentials:[[:space:]]*true'; then
    warn "CORS allows any origin (*) together with credentials"
  else
    info "CORS header: $(printf '%s' "$CORS" | cut -d' ' -f2-)"
  fi
fi
echo

echo "4. Common exposed paths (GET, status only)"
# A 200 is only flagged if the body looks like the real file, to avoid false
# positives from sites that return their homepage for every path.
PATHS=".env .env.local .env.production .git/HEAD .git/config .svn/entries .DS_Store backup.zip backup.sql db.sql dump.sql config.php.bak phpinfo.php server-status wp-config.php.bak"
HOME_SIG="$(curl -sS -L --max-time "$TIMEOUT" -A "$UA" "$HTTPS_URL" 2>/dev/null | head -c 300 | cksum | cut -d' ' -f1)"
for p in $PATHS; do
  url="https://$HOSTPORT/$p"
  tmp="$(mktemp)"
  code="$(curl -sS --max-time "$TIMEOUT" -A "$UA" -o "$tmp" -w '%{http_code}' "$url" 2>/dev/null)"
  [ -z "$code" ] && code=000
  if [ "$code" = "200" ]; then
    sig="$(head -c 300 "$tmp" | cksum | cut -d' ' -f1)"
    if [ "$sig" = "$HOME_SIG" ]; then
      info "/$p returned 200 but matches the homepage (likely a catch-all page)"
    elif [ "$p" = "backup.zip" ] && head -c 2 "$tmp" | grep -q 'PK'; then
      warn "/$p is publicly downloadable (zip archive)"
    elif grep -qiE '<html|<!doctype' "$tmp"; then
      case "$p" in
        phpinfo.php|server-status) warn "/$p returned an HTML page; check it manually" ;;
        *) info "/$p returned 200 HTML (probably a custom page, check manually)" ;;
      esac
    else
      warn "/$p is publicly readable (HTTP 200)"
    fi
  elif [ "$code" = "403" ]; then
    ok "/$p blocked (403)"
  elif [ "$code" = "000" ]; then
    info "/$p could not be checked (request failed or timed out)"
  else
    ok "/$p not exposed ($code)"
  fi
  rm -f "$tmp"
  sleep 0.3
done
echo

echo "5. Directory listing"
for d in uploads wp-content/uploads; do
  body="$(curl -sS --max-time "$TIMEOUT" -A "$UA" "https://$HOSTPORT/$d/" 2>/dev/null || true)"
  if printf '%s' "$body" | grep -qi 'Index of /'; then warn "/$d/ shows a directory listing"; fi
done
ok "Directory listing check done"
echo

echo "Done. Warnings: $ISSUES"
echo "Reminder: this is a passive check of public responses, not a penetration test."
