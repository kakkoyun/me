#!/usr/bin/env bash
# Post-build SEO/analytics smoke test.
# Usage: bash scripts/verify-build.sh [public_dir]
# Exits 0 on success, 1 if any check fails.
set -euo pipefail

PUBLIC_DIR="${1:-public}"
ERRORS=0

fail() {
  echo "FAIL: $1"
  ERRORS=$((ERRORS + 1))
}

# 1. robots.txt must exist and allow crawling
if [ ! -f "$PUBLIC_DIR/robots.txt" ]; then
  fail "robots.txt not found in $PUBLIC_DIR"
elif ! grep -q 'Allow: /' "$PUBLIC_DIR/robots.txt"; then
  fail "robots.txt missing 'Allow: /'"
fi

# 2. robots.txt must not point to localhost
if grep -qi 'localhost' "$PUBLIC_DIR/robots.txt"; then
  fail "robots.txt contains localhost URLs"
fi

# 3. sitemap.xml must not contain localhost
if grep -qi 'localhost' "$PUBLIC_DIR/sitemap.xml"; then
  fail "sitemap.xml contains localhost URLs"
fi

# 4. sitemap.xml must not include /search/
if grep -q '/search/' "$PUBLIC_DIR/sitemap.xml"; then
  fail "sitemap.xml contains /search/ (should be excluded)"
fi

# 5. No dot-prefixed directories in the publish dir.
# Netlify drops every file and directory whose name starts with a dot (only
# `.well-known` is exempt), so a page Hugo generated there is a 404 in
# production while sitemap.xml still advertises it. This is how /tags/.net/
# (the urlized form of the `.Net` tag) went missing. Give the term a URL-safe
# slug and a term page carrying the display title instead.
while IFS= read -r dir; do
  [ -z "$dir" ] && continue
  fail "$dir is dot-prefixed — Netlify drops it from the deploy, so that page 404s in production"
done < <(find "$PUBLIC_DIR" -mindepth 1 -type d -name '.*' ! -name '.well-known')

# Find a sample post page for HTML checks
SAMPLE_PAGE=$(find "$PUBLIC_DIR" -name 'index.html' -path '*/posts/*' | head -1)

if [ -n "$SAMPLE_PAGE" ]; then
  # 6. Production pages must not have noindex
  if grep -q 'content="noindex' "$SAMPLE_PAGE"; then
    fail "Production pages have noindex meta tag ($SAMPLE_PAGE)"
  fi

  # 7. Plausible script URL must not contain a space after https://
  if grep -q 'https:// ' "$SAMPLE_PAGE"; then
    fail "Broken URL detected (space after 'https://') in $SAMPLE_PAGE"
  fi

  # 8. No empty href in alternate link tags
  if grep -qE 'href=""[^>]*rel="alternate"' "$SAMPLE_PAGE" || grep -qE 'rel="alternate"[^>]*href=""' "$SAMPLE_PAGE"; then
    fail "Empty href in alternate link tag in $SAMPLE_PAGE"
  fi
else
  echo "WARN: No post index.html found under $PUBLIC_DIR/posts/ — skipping HTML checks"
fi

# 9. Every <img> must carry intrinsic dimensions. Delegated to a dedicated
# script because it has its own unit tests and its own allowlist; see the header
# of scripts/check-image-sizes.sh for why this is a hard failure.
if ! bash "$(dirname "${BASH_SOURCE[0]}")/check-image-sizes.sh" "$PUBLIC_DIR"; then
  fail "unsized images in $PUBLIC_DIR (see above)"
fi

# 10. No feed may carry a root-relative URL. Feed HTML is mailed (Hakanai) and
# imported (Substack) off-site, where href="/posts/x/" has no host; Gmail turned
# every internal link in The Unwind #3's email into http:///posts/x/. Delegated
# for the same reason as #9: its own unit tests live in
# scripts/test-check-feed-links.sh.
if ! bash "$(dirname "${BASH_SOURCE[0]}")/check-feed-links.sh" "$PUBLIC_DIR"; then
  fail "root-relative URLs in feeds under $PUBLIC_DIR (see above)"
fi

# 11. /index.xml must be the home feed. When Hugo finds no home template for the
# RSS format it silently renders another home XML template there instead: from
# 2026-11-09 /index.xml was a copy of the promotion feed, without newsletter
# issues, talks and `promote: false` posts. A feed's self link names the feed.
if ! grep -qE '<atom:link href="?[^" ]*/index\.xml"? rel="?self' "$PUBLIC_DIR/index.xml"; then
  fail "index.xml is missing or is not the home feed (its self link is not /index.xml); see layouts/index.rss.xml"
fi

if [ "$ERRORS" -gt 0 ]; then
  echo ""
  echo "FAILED: $ERRORS check(s) failed"
  exit 1
fi

echo "OK: All SEO/analytics smoke checks passed"
