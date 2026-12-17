#!/usr/bin/env bash
# Unit tests for scripts/check-feed-links.sh
#
# Self-contained and offline: each case builds an isolated public dir of fake
# feeds and points the checker at it. No Hugo, no network, no framework.
#
# The cases that matter most are the near misses. A feed is mostly HTML that is
# either wrapped in CDATA or entity-escaped, and posts quote HTML in code
# samples, so a checker that greps for href="/ everywhere would fail builds on
# text, while one that only looks inside CDATA would miss the escaped
# <description> Hakanai's digest mails.
#
# Usage: bash scripts/test-check-feed-links.sh
set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/check-feed-links.sh"

PASS=0
FAIL=0
pass() {
  printf "  \033[32mPASS\033[0m  %s\n" "$1"
  ((PASS += 1))
}
fail() {
  printf "  \033[31mFAIL\033[0m  %s\n" "$1"
  printf "         expected exit: %s\n" "$2"
  printf "         actual exit:   %s\n" "$3"
  ((FAIL += 1))
}
assert_rc() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "$2" "$3"; fi; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

reset() {
  rm -rf "${TMP:?}/public"
  mkdir -p "$TMP/public"
}

# write_file <path under public> <text...>
write_file() {
  local file="$TMP/public/$1"
  shift
  mkdir -p "$(dirname "$file")"
  printf '%s' "$@" >"$file"
}

# feed <path> <item body as it appears inside <item>...</item>>
feed() {
  local path="$1"
  shift
  write_file "$path" '<?xml version="1.0" encoding="utf-8"?><rss version="2.0" xmlns:atom="http://www.w3.org/2005/Atom"><channel><title>t</title><link>https://kakkoyun.me/</link><atom:link href="https://kakkoyun.me/index.xml" rel="self" type="application/rss+xml"/><item><title>i</title><link>https://kakkoyun.me/posts/i/</link>' "$@" '</item></channel></rss>'
}

rc_of() {
  set +e
  bash "$SCRIPT" "$TMP/public" >"$TMP/out" 2>&1
  local rc=$?
  set -e
  echo "$rc"
}

ABS='<a href="https://kakkoyun.me/posts/x/">x</a>'

echo "check-feed-links.sh"

reset
feed index.xml "<description><![CDATA[<p>$ABS</p>]]></description>" "<content:encoded><![CDATA[<p>$ABS</p>]]></content:encoded>"
assert_rc "absolute links in CDATA pass" 0 "$(rc_of)"

reset
feed index.xml '<description>&lt;p&gt;&lt;a href=&#34;https://kakkoyun.me/posts/x/&#34;&gt;x&lt;/a&gt;&lt;/p&gt;</description>'
assert_rc "absolute link in an escaped description passes" 0 "$(rc_of)"

reset
feed newsletter/the-unwind/index.xml '<description><![CDATA[<p><a href="/notes/resources/x">notes</a></p>]]></description>'
assert_rc "root-relative href inside CDATA fails" 1 "$(rc_of)"
if grep -q 'newsletter/the-unwind/index.xml' "$TMP/out"; then pass "report names the offending feed"; else fail "report names the offending feed" "file in output" "$(cat "$TMP/out")"; fi

reset
feed index.xml '<content:encoded><![CDATA[<img src="/uploads/a.jpeg" alt="a" width="1" height="1">]]></content:encoded>'
assert_rc "root-relative img src inside CDATA fails" 1 "$(rc_of)"

reset
feed index.xml '<content:encoded><![CDATA[<source srcset="https://kakkoyun.me/a_480.webp 480w, /a_800.webp 800w">]]></content:encoded>'
assert_rc "root-relative later srcset candidate fails" 1 "$(rc_of)"

reset
feed index.xml '<content:encoded><![CDATA[<source srcset="/a_480.webp 480w, https://kakkoyun.me/a_800.webp 800w">]]></content:encoded>'
assert_rc "root-relative first srcset candidate fails" 1 "$(rc_of)"

reset
feed index.xml '<content:encoded><![CDATA[<source srcset="https://kakkoyun.me/a_480.webp 480w, https://kakkoyun.me/a_800.webp 800w">]]></content:encoded>'
assert_rc "all-absolute srcset passes" 0 "$(rc_of)"

reset
feed index.xml '<description>&lt;source srcset=&#34;https://kakkoyun.me/a_480.webp 480w, /a_800.webp 800w&#34;&gt;</description>'
assert_rc "root-relative later srcset candidate in an escaped description fails" 1 "$(rc_of)"

reset
feed index.xml '<description>&lt;source srcset="https://kakkoyun.me/a_480.webp 480w, /a_800.webp 800w"&gt;</description>'
assert_rc "root-relative later srcset candidate after minifier unwrap fails" 1 "$(rc_of)"

reset
feed index.xml '<content:encoded><![CDATA[<pre><code>widths: 480w, /a_800.webp 800w</code></pre>]]></content:encoded>'
assert_rc "srcset-like text in a code sample (not an attribute) passes" 0 "$(rc_of)"

reset
feed index.xml '<content:encoded><![CDATA[<pre><code>&lt;img srcset=&quot;/a.webp 1x, /b.webp 2x&quot;&gt;</code></pre>]]></content:encoded>'
assert_rc "escaped srcset attribute in a code sample passes" 0 "$(rc_of)"

reset
feed index.xml '<content:encoded><![CDATA[<source srcset="/a_480.webp 480w, /a_800.webp 800w">]]></content:encoded>'
rc_of >/dev/null
if grep -q '^FAIL: 2 root-relative URL(s) in 1 feed(s)' "$TMP/out"; then pass "each relative srcset candidate is counted"; else fail "each relative srcset candidate is counted" "FAIL: 2 ... in 1 feed(s)" "$(head -1 "$TMP/out")"; fi

reset
feed index.xml '<description>&lt;p&gt;See &lt;a href=&#34;/posts/x/&#34;&gt;x&lt;/a&gt;&lt;/p&gt;</description>'
assert_rc "root-relative href in an escaped description fails" 1 "$(rc_of)"

reset
feed index.xml '<description>&lt;p&gt;&lt;a href=&quot;/posts/x/&quot;&gt;x&lt;/a&gt;&lt;/p&gt;</description>'
assert_rc "root-relative href escaped with &quot; fails" 1 "$(rc_of)"

reset
feed index.xml '<description>&lt;p&gt;&lt;a href="/posts/x/"&gt;x&lt;/a&gt;&lt;/p&gt;</description>'
assert_rc "minifier-unwrapped CDATA (raw quotes, escaped tags) fails" 1 "$(rc_of)"

reset
feed index.xml '<content:encoded><![CDATA[<p><a href="//cdn.example.com/x">x</a><img src="//cdn.example.com/a.png" width="1" height="1"></p>]]></content:encoded>'
assert_rc "protocol-relative //host URLs pass" 0 "$(rc_of)"

reset
feed index.xml '<content:encoded><![CDATA[<pre><code>&lt;a href=&quot;/posts/x/&quot;&gt;</code></pre>]]></content:encoded>'
assert_rc "HTML code sample inside CDATA (goldmark-escaped) passes" 0 "$(rc_of)"

reset
feed index.xml '<content:encoded><![CDATA[<pre><code>&lt;a href=&#34;/posts/x/&#34;&gt;</code></pre>]]></content:encoded>'
assert_rc "HTML code sample inside CDATA (chroma-escaped) passes" 0 "$(rc_of)"

reset
feed index.xml "<description><![CDATA[<p>$ABS</p>]]></description>"
write_file sitemap.xml '<?xml version="1.0"?><urlset><url><loc href="/posts/x/">x</loc></url></urlset>'
assert_rc "non-RSS XML (sitemap.xml) is skipped" 0 "$(rc_of)"

reset
feed a.xml '<description><![CDATA[<a href="/a/">a</a>]]></description>'
feed b/index.xml '<description><![CDATA[<a href="https://kakkoyun.me/b/">b</a>]]></description>'
feed c/index.xml '<description><![CDATA[<a href="/c/">c</a> <a href="/d/">d</a>]]></description>'
rc=$(rc_of)
assert_rc "offenders across several feeds fail" 1 "$rc"
if grep -q '^FAIL: 3 root-relative URL(s) in 2 feed(s)' "$TMP/out"; then pass "summary counts URLs and feeds"; else fail "summary counts URLs and feeds" "FAIL: 3 ... in 2 feed(s)" "$(head -1 "$TMP/out")"; fi

reset
write_file index.html '<html><a href="/posts/x/">x</a></html>'
assert_rc "no feed at all fails (nothing was checked)" 1 "$(rc_of)"

rm -rf "${TMP:?}/public"
assert_rc "missing public dir is a usage error" 2 "$(rc_of)"

echo
echo "  $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
