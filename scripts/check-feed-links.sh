#!/usr/bin/env bash
# Assert that no RSS feed in the built site carries a root-relative URL.
#
# Feed HTML leaves the site. Hakanai Broadcast mails each newsletter issue
# straight from its per-publication feed, Substack imports /substack.xml, and an
# external consumer posts from /feed.xml. None of them knows that
# href="/posts/x/" means https://kakkoyun.me/posts/x/. The Unwind #3 went out
# with every internal link root-relative, and Gmail's link wrapper turned each
# one into http:///posts/x/, a URL with no host.
#
# The feeds now run their HTML through
# layouts/partials/functions/absolute-urls.html. This script keeps it that way:
# a new feed template, or a new spot in an existing one that skips the partial,
# fails the build instead of the next newsletter.
#
# What counts as a feed: every *.xml under the public dir whose text contains
# "<rss". sitemap.xml and other XML are not mailed anywhere and are skipped.
#
# Feed HTML reaches the file in three shapes, and all three are checked:
#   - raw inside <![CDATA[ ... ]]>        href="/x"
#   - raw outside CDATA, when the minifier rewrote a short CDATA block as
#     escaped text                        &lt;a href="/x"&gt;
#   - entity-escaped in a <description>   &lt;a href=&#34;/x&#34;&gt;
# Inside CDATA only a literal quote counts. There, an escaped quote is text,
# typically an HTML code sample in a post (href=&quot;/x&quot;), not a link.
#
# Not flagged, matching what the partial rewrites: protocol-relative //host
# URLs, and a bare "/" (the partial leaves those alone too).
#
# Usage: bash scripts/check-feed-links.sh [public_dir]
#
# Tunables (env):
#   PUBLIC_DIR             directory to scan (default: public, or $1)
#   FEED_LINKS_MAX_REPORT  how many offenders to list before summarising
#                          (default: 25)
#
# Exits 0 when every feed is clean; 1 when a feed carries a root-relative URL,
# or when no feed was found (a check that scans nothing passes everything);
# 2 when the public dir does not exist.
set -euo pipefail

PUBLIC_DIR="${1:-${PUBLIC_DIR:-public}}"
MAX_REPORT="${FEED_LINKS_MAX_REPORT:-25}"

if [ ! -d "$PUBLIC_DIR" ]; then
  echo "check-feed-links: no such directory: $PUBLIC_DIR" >&2
  exit 2
fi

FEEDS=()
while IFS= read -r f; do
  if grep -q '<rss' "$f"; then
    FEEDS+=("$f")
  fi
done < <(find "$PUBLIC_DIR" -type f -name '*.xml' | LC_ALL=C sort)

if [ "${#FEEDS[@]}" -eq 0 ]; then
  echo "FAIL: no RSS feed found under $PUBLIC_DIR, so nothing was checked"
  exit 1
fi

# One awk pass over every feed. A minified feed is one long line, so each file
# is buffered whole and split on "<![CDATA[": part 1 is outside CDATA, and every
# later part is CDATA up to the first "]]>", then outside again.
# The awk program is deliberately single-quoted: its $0 is an awk field, not a
# shell variable, and the only value it needs from the shell arrives via -v.
# shellcheck disable=SC2016
REPORT=$(
  awk -v SQ="'" '
    BEGIN {
      WS = "[ \t\r\n]"
      ATTR = WS "(href|src)="
      # Inside CDATA: a literal quote, then "/" and anything but a second "/"
      # or the closing quote.
      RAW = ATTR "[\"" SQ "]/[^/\"" SQ "]"
      # Outside CDATA: literal or entity-escaped quotes.
      ESC = ATTR "([\"" SQ "]|&#34;|&quot;|&#39;|&#x27;)/[^/\"" SQ "&]"
      # srcset holds a comma-separated list, so its values are parsed rather
      # than pattern-matched: every candidate is checked, and only inside a
      # real srcset attribute, never in text such as "480w, /b.webp" in a
      # code sample. Inside CDATA a real attribute has a literal quote;
      # outside, the quote may also be entity-escaped.
      NQ_IN = split("\"|" SQ, Q_IN, "|")
      NQ_OUT = split("\"|" SQ "|&#34;|&quot;|&#39;|&#x27;", Q_OUT, "|")
    }
    function hit(file, t, at, len,    ctx, from) {
      from = at - 24
      if (from < 1) from = 1
      ctx = substr(t, from, len + 48)
      gsub(/[\r\n\t]+/, " ", ctx)
      print file "\t" ctx
    }
    function scan(t, re, file) {
      while (match(t, re)) {
        hit(file, t, RSTART, RLENGTH)
        t = substr(t, RSTART + RLENGTH)
      }
    }
    # scan_srcset <text> <quote list> <count> <file>: for each srcset="..." in
    # the text, written with any of the given quote forms, report every
    # candidate URL that starts with a single "/".
    function scan_srcset(t, qs, nq, file,    k, q, rest, end, val, nc, cand, c, u) {
      for (k = 1; k <= nq; k++) {
        q = qs[k]
        rest = t
        while (match(rest, WS "srcset=" q)) {
          rest = substr(rest, RSTART + RLENGTH)
          end = index(rest, q)
          if (end == 0) break
          val = substr(rest, 1, end - 1)
          nc = split(val, cand, ",")
          for (c = 1; c <= nc; c++) {
            u = cand[c]
            sub(/^[ \t\r\n]+/, "", u)
            sub(/[ \t\r\n].*/, "", u)
            if (u ~ /^\/[^\/]/) print file "\tsrcset=" q "... " u " ..." q
          }
          rest = substr(rest, end + length(q))
        }
      }
    }
    function check(file, buf,    n, parts, i, j, inside, outside) {
      n = split(buf, parts, /<!\[CDATA\[/)
      scan(parts[1], ESC, file)
      scan_srcset(parts[1], Q_OUT, NQ_OUT, file)
      for (i = 2; i <= n; i++) {
        j = index(parts[i], "]]>")
        if (j == 0) { inside = parts[i]; outside = "" }
        else { inside = substr(parts[i], 1, j - 1); outside = substr(parts[i], j + 3) }
        scan(inside, RAW, file)
        scan_srcset(inside, Q_IN, NQ_IN, file)
        scan(outside, ESC, file)
        scan_srcset(outside, Q_OUT, NQ_OUT, file)
      }
    }
    FNR == 1 && NR > 1 { check(prev, buf); buf = "" }
    { buf = buf $0 "\n"; prev = FILENAME }
    END { if (NR > 0) check(prev, buf) }
  ' "${FEEDS[@]}"
)

if [ -z "$REPORT" ]; then
  echo "OK: ${#FEEDS[@]} feed(s) checked, no root-relative URLs"
  exit 0
fi

TOTAL=$(printf '%s\n' "$REPORT" | wc -l | tr -d ' ')
NFILES=$(printf '%s\n' "$REPORT" | cut -f1 | LC_ALL=C sort -u | wc -l | tr -d ' ')
echo "FAIL: $TOTAL root-relative URL(s) in $NFILES feed(s). Feed HTML is mailed and"
echo "      imported off-site, where /path has no host. Run it through"
echo "      layouts/partials/functions/absolute-urls.html."
printf '%s\n' "$REPORT" | head -n "$MAX_REPORT" | awk -F '\t' '{ printf "  %s: ...%s...\n", $1, $2 }'
if [ "$TOTAL" -gt "$MAX_REPORT" ]; then
  echo "  ... and $((TOTAL - MAX_REPORT)) more"
fi
exit 1
