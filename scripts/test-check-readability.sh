#!/usr/bin/env bash
# Unit tests for scripts/check-readability.sh
#
# Self-contained and offline: every case writes fixture markdown into a temp
# repo root and points the checker at it with READABILITY_ROOT. No Hugo, no
# network, no framework.
#
# The awk program inside the checker promises POSIX awk, so the whole suite runs
# once per awk implementation found on PATH (awk, mawk, gawk, original-awk,
# nawk, busybox awk). macOS's /usr/bin/awk is the BWK awk that original-awk
# packages. The run says how many implementations it exercised.
#
# Usage: bash scripts/test-check-readability.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SCRIPT="${SCRIPT_DIR}/check-readability.sh"
DOC="${REPO_ROOT}/docs/readability.md"

PASS=0
FAIL=0
pass() {
  printf "  \033[32mPASS\033[0m  %s\n" "$1"
  ((PASS += 1))
}
fail() {
  printf "  \033[31mFAIL\033[0m  %s\n" "$1"
  [ -n "${2:-}" ] && printf "         %s\n" "$2"
  if [ -f "$TMP/out" ]; then
    sed 's/^/         | /' "$TMP/out" | head -20
  fi
  ((FAIL += 1))
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
ROOT="$TMP/repo"
POSTS="$ROOT/content/posts"

reset() {
  rm -rf "$ROOT"
  mkdir -p "$POSTS" "$ROOT/scripts"
}

# words <n> [prefix] — n distinct words, one line.
words() {
  local i out="" p="${2:-w}"
  for ((i = 1; i <= $1; i++)); do out+="$p$i "; done
  printf '%s' "${out% }"
}

# wrapped <n> — n words hard-wrapped at 10 per line, the way most posts are.
wrapped() {
  local i out="" p="${2:-w}"
  for ((i = 1; i <= $1; i++)); do
    out+="$p$i"
    if ((i % 10 == 0)); then out+=$'\n'; else out+=" "; fi
  done
  printf '%s' "${out%[ $'\n']}"
}

FM='---
title: "T"
date: 2026-11-01T00:00:00Z
publishDate: 2026-11-01T00:00:00Z
---'

# post <name> — write stdin as content/posts/<name>.
post() { cat >"$POSTS/$1"; }

# check [args...] — run the checker; output in $TMP/out, exit code in $RC.
check() {
  set +e
  READABILITY_ROOT="$ROOT" GITHUB_ACTIONS="${GITHUB_ACTIONS_FAKE:-}" \
    GITHUB_STEP_SUMMARY="${GITHUB_STEP_SUMMARY_FAKE:-}" \
    AWK="$CUR_AWK" bash "$SCRIPT" "$@" >"$TMP/out" 2>&1
  RC=$?
  set -e
}

expect_rc() {
  if [ "$RC" = "$2" ]; then pass "$1"; else fail "$1" "expected exit $2, got $RC"; fi
}
# expect_out <name> <fixed string>
expect_out() {
  if grep -qF -- "$2" "$TMP/out"; then pass "$1"; else fail "$1" "missing: $2"; fi
}
expect_no() {
  if grep -qF -- "$2" "$TMP/out"; then fail "$1" "unexpected: $2"; else pass "$1"; fi
}
expect_count() {
  local n
  n=$(grep -cF -- "$2" "$TMP/out" || true)
  if [ "$n" = "$3" ]; then pass "$1"; else fail "$1" "expected $3 x '$2', got $n"; fi
}

suite() {
  echo "── check-readability (AWK=$CUR_AWK) ─────────────────────"

  # --- RD001 paragraph length ------------------------------------------------
  reset
  post wall.md <<EOF
$FM

Short opener.

$(wrapped 200)

Closing line.
EOF
  check "$POSTS/wall.md"
  expect_rc "RD001: a 200-word paragraph fails" 1
  expect_out "RD001: error at the paragraph's first line" "content/posts/wall.md:9: error RD001 paragraph is 200 words"

  reset
  post warm.md <<EOF
$FM

$(words 100)
EOF
  check "$POSTS/warm.md"
  expect_rc "RD001: a 100-word paragraph passes" 0
  expect_out "RD001: ...with a warning" "content/posts/warm.md:7: warning RD001 paragraph is 100 words"

  reset
  post ok.md <<EOF
$FM

$(words 60)

$(words 60)
EOF
  check "$POSTS/ok.md"
  expect_rc "RD001: two 60-word paragraphs are clean" 0
  expect_no "RD001: ...and silent" "RD001"

  reset
  post quote.md <<EOF
$FM

> [!NOTE]
$(wrapped 160 | sed 's/^/> /')
EOF
  check "$POSTS/quote.md"
  expect_rc "RD001: an admonition is a paragraph after stripping >" 1
  expect_out "RD001: ...reported at the admonition's first line" "content/posts/quote.md:7: error RD001 paragraph is 160 words"

  reset
  post list.md <<EOF
$FM

Intro.

- $(words 200)
- $(words 30)
EOF
  check "$POSTS/list.md"
  expect_no "RD001: a list is not a paragraph wall" "RD001"

  reset
  post side.md <<EOF
$FM

$(words 80) {{< sidenote side="alternate" >}}$(words 20 s){{< /sidenote >}} and {{< tooltip term="Term" >}}$(words 5 t){{< /tooltip >}}.
EOF
  check "$POSTS/side.md"
  expect_out "RD001: sidenote and tooltip bodies count as prose" "paragraph is 107 words"

  # --- RD002 section length --------------------------------------------------
  reset
  post sec.md <<EOF
$FM

## First

$(words 80)

$(words 80)

$(words 80)

$(words 80)

$(words 80)

$(words 80)

$(words 80)

$(words 80)

## Second

$(words 50)
EOF
  check "$POSTS/sec.md"
  expect_rc "RD002: a 640-word section fails" 1
  expect_out "RD002: error at the heading that opens it" "content/posts/sec.md:7: error RD002 section runs 640 words"
  expect_no "RD002: the short section is fine" "sec.md:25:"

  reset
  post open.md <<EOF
$FM

$(words 80)

$(words 80)

$(words 80)

$(words 80)

$(words 80)

## Later

$(words 10)
EOF
  check "$POSTS/open.md"
  expect_rc "RD002: a 400-word opening section passes" 0
  expect_out "RD002: the opening counts as a section (warning)" "content/posts/open.md:7: warning RD002 section runs 400 words"

  reset
  {
    echo "$FM"
    echo ""
    for _ in 1 2 3 4 5; do
      words 80
      echo ""
      echo ""
    done
    echo "---"
    echo ""
    for _ in 1 2 3 4 5; do
      words 80
      echo ""
      echo ""
    done
  } >"$POSTS/hr.md"
  READABILITY_SECTION_WARN=1000 check "$POSTS/hr.md"
  expect_rc "RD002: a --- thematic break splits 800 words into two sections" 0
  expect_no "RD002: ...so neither half is flagged" "RD002"
  # Same body minus the break; the frontmatter's own --- lines must not split it.
  printf '%s\n\n' "$FM" >"$POSTS/hr2.md"
  awk 'NR > 6 && $0 != "---"' "$POSTS/hr.md" >>"$POSTS/hr2.md"
  check "$POSTS/hr2.md"
  expect_rc "RD002: without the break the same 800 words fail" 1
  expect_out "RD002: frontmatter delimiters are not breaks" "content/posts/hr2.md:7: error RD002 section runs 800 words"

  reset
  post setext.md <<EOF
$FM

$(words 300)

<!-- readability-ignore RD002 -->
Setext Heading Words
====================

$(words 300)

$(words 300)

Another Heading
---

$(words 300)
EOF
  READABILITY_PARA_WARN=1000 READABILITY_PARA_ERROR=1000 READABILITY_SECTION_WARN=299 READABILITY_TLDR_WORDS=5000 \
    check "$POSTS/setext.md"
  expect_rc "RD002: setext headings (=== and ---) are section breaks" 0
  expect_out "RD002: ...whose text is not counted as prose" "content/posts/setext.md:7: warning RD002 section runs 300 words"
  expect_out "RD002: ...and whose section starts at the heading text" "content/posts/setext.md:17: warning RD002 section runs 300 words"
  expect_no "RD002: ...and a suppression before one covers its section" "setext.md:10:"

  # --- RD003 TL;DR -----------------------------------------------------------
  long_body() {
    local i
    for ((i = 1; i <= $1; i++)); do
      echo "## Part $i"
      echo ""
      words 50
      echo ""
      echo ""
      words 50
      echo ""
      echo ""
    done
  }

  reset
  {
    echo "$FM"
    echo ""
    long_body 12
  } >"$POSTS/long.md"
  check "$POSTS/long.md"
  expect_rc "RD003: a 1200-word body with no tldr fails" 1
  expect_out "RD003: reported at line 1" "content/posts/long.md:1: error RD003 post body is 1200 words with no tldr"

  reset
  {
    printf '%s\n' '---' 'title: "T"' 'tldr:' '  - First takeaway.' '  - Second takeaway.' '---' ''
    long_body 12
  } >"$POSTS/long.md"
  check "$POSTS/long.md"
  expect_no "RD003: a tldr block list satisfies it" "RD003"

  reset
  {
    printf '%s\n' '---' 'title: "T"' 'tldr: ["One takeaway."]' '---' ''
    long_body 12
  } >"$POSTS/long.md"
  check "$POSTS/long.md"
  expect_no "RD003: an inline tldr list satisfies it" "RD003"

  reset
  {
    printf '%s\n' '---' 'title: "T"' 'tldr: []' '---' ''
    long_body 12
  } >"$POSTS/long.md"
  check "$POSTS/long.md"
  expect_out "RD003: an empty tldr list does not" "error RD003"

  reset
  {
    echo "$FM"
    echo ""
    long_body 9
  } >"$POSTS/mid.md"
  check "$POSTS/mid.md"
  expect_no "RD003: a 900-word body needs no tldr" "RD003"

  # --- RD004 ToC -------------------------------------------------------------
  reset
  {
    printf '%s\n' '---' 'title: "T"' 'tldr:' '  - Takeaway.' '---' ''
    long_body 16
  } >"$POSTS/toc.md"
  check "$POSTS/toc.md"
  expect_rc "RD004: a missing ToC is only a warning" 0
  expect_out "RD004: 1600 words and 16 headings suggest a ToC" "content/posts/toc.md:1: warning RD004"

  reset
  {
    printf '%s\n' '---' 'title: "T"' 'showToc: true' 'tldr:' '  - Takeaway.' '---' ''
    long_body 16
  } >"$POSTS/toc.md"
  check "$POSTS/toc.md"
  expect_no "RD004: showToc: true satisfies it" "RD004"

  # toc_case <name> <expect: yes|no> <showToc line> — yes means RD004 is satisfied.
  toc_case() {
    reset
    {
      printf '%s\n' '---' 'title: "T"' "$3" 'tldr:' '  - Takeaway.' '---' ''
      long_body 16
    } >"$POSTS/toc.md"
    check "$POSTS/toc.md"
    if [ "$2" = yes ]; then
      expect_no "RD004: $1 satisfies it" "RD004"
    else
      expect_out "RD004: $1 does not satisfy it" "warning RD004"
    fi
  }
  toc_case "showToc: true with a trailing comment" yes 'showToc: true # long post'
  toc_case "showToc: true with a tab before the comment" yes $'showToc: true\t# long post'
  toc_case "a quoted \"true\" with a trailing comment" yes 'showToc: "true"   # quoted'
  toc_case "showToc: false with a comment saying true" no 'showToc: false # true'
  toc_case "a quoted string holding a hash" no 'showToc: "true # not a comment"'
  toc_case "a key with only a comment" no 'showToc:   # true'

  reset
  {
    printf '%s\n' '---' 'title: "T"' 'tldr:' '  - Takeaway.' '---' '' '## One' ''
    for _ in $(seq 1 10); do
      words 80
      echo ""
      echo ""
    done
    echo "## Two"
    echo ""
    for _ in $(seq 1 10); do
      words 80
      echo ""
      echo ""
    done
  } >"$POSTS/two.md"
  READABILITY_SECTION_ERROR=5000 READABILITY_SECTION_WARN=5000 check "$POSTS/two.md"
  expect_no "RD004: two headings is not multi-section enough" "RD004"

  # --- RD005 emphasis --------------------------------------------------------
  reset
  post emph.md <<EOF
$FM

Lead **$(words 15 b)** tail $(words 40).

Lead **just this phrase** tail $(words 40).
EOF
  check "$POSTS/emph.md"
  expect_rc "RD005: emphasis findings are warnings" 0
  expect_out "RD005a: a 15-word bold span warns" "content/posts/emph.md:7: warning RD005 bold or ==highlight== span is 15 words"
  expect_no "RD005a: a 3-word bold span is fine" "emph.md:9:"

  reset
  post mark.md <<EOF
$FM

One ==highlight== and ==another one== in $(words 60).

Only ==one highlight== here, plus **bold** and $(words 60).

Code \`a == b\` and \`**x**\` and a [link](https://e.com/?q==x==) are not emphasis $(words 30).
EOF
  check "$POSTS/mark.md"
  expect_out "RD005b: two ==marks== in one paragraph warn" "content/posts/mark.md:7: warning RD005 paragraph has 2 ==highlights=="
  expect_no "RD005b: one mark is fine" "mark.md:9:"
  expect_no "RD005: code spans and URLs hold no emphasis" "mark.md:11:"

  reset
  post dense.md <<EOF
$FM

**a** **b** **c** **d** $(words 50)

==e== $(words 40)
EOF
  check "$POSTS/dense.md"
  expect_out "RD005c: 5 spans in 95 words is too dense" "content/posts/dense.md:1: warning RD005 5 emphasis spans in 95 words is 5.3 per 100 words"

  reset
  post sparse.md <<EOF
$FM

**a** $(words 60)

$(words 60)
EOF
  check "$POSTS/sparse.md"
  expect_no "RD005c: 1 span in 121 words is fine" "RD005"

  # --- what is not prose -----------------------------------------------------
  reset
  post code.md <<EOF
$FM

Before.

\`\`\`text
$(words 300)
\`\`\`

~~~
$(wrapped 300)
~~~

1. A step:

   \`\`\`sh
   $(words 300)
   \`\`\`

2. Another step.

<!--
$(words 300)
-->

| a | b |
|---|---|
| $(words 300) | x |

<div>
$(words 300)
</div>

![$(words 300)](/uploads/x.jpeg)

{{< youtube abcdefg >}}

    $(words 300)

After.
EOF
  check "$POSTS/code.md"
  expect_rc "skip: code, comments, tables, HTML, images, shortcodes" 0
  expect_no "skip: ...produce no findings" "RD00"

  reset
  post fm.md <<EOF
---
title: "T"
description: "$(words 300)"
summary: |
  $(words 300)
---

Body.
EOF
  check "$POSTS/fm.md"
  expect_no "skip: frontmatter words are not counted" "RD00"

  # --- suppression -----------------------------------------------------------
  reset
  post ign.md <<EOF
$FM

<!-- readability-ignore RD001 -->
$(words 200)

$(words 200)
EOF
  check "$POSTS/ign.md"
  expect_no "ignore: the next block is suppressed" "ign.md:8: error RD001"
  expect_out "ignore: the block after it is not" "content/posts/ign.md:10: error RD001"
  expect_out "ignore: unlisted rules still apply to that block" "content/posts/ign.md:8: warning RD002"

  reset
  {
    echo "$FM"
    echo ""
    echo "<!-- readability-ignore RD002 RD003 -->"
    long_body 12
  } >"$POSTS/ign2.md"
  READABILITY_SECTION_WARN=50 check "$POSTS/ign2.md"
  expect_no "ignore: before the first block it covers RD003" "RD003"
  expect_no "ignore: ...and that block's section" "ign2.md:8:"
  expect_out "ignore: later sections are still checked" "content/posts/ign2.md:14: warning RD002"

  # --- baseline and ratchet --------------------------------------------------
  reset
  post wall.md <<EOF
$FM

$(words 200)
EOF
  post clean.md <<EOF
$FM

$(words 20)
EOF
  printf '# comment\ncontent/posts/wall.md\n' >"$ROOT/scripts/readability-baseline.txt"
  check
  expect_rc "baseline: a grandfathered post passes" 0
  expect_out "baseline: ...with its error downgraded" "content/posts/wall.md:7: warning RD001 paragraph is 200 words; the limit is 150 [baselined]"

  post new.md <<EOF
$FM

$(words 200)
EOF
  check
  expect_rc "baseline: a new post beside it is still enforced" 1
  expect_out "baseline: ...as an error" "content/posts/new.md:7: error RD001"
  rm "$POSTS/new.md"

  printf 'content/posts/wall.md\ncontent/posts/clean.md\n' >"$ROOT/scripts/readability-baseline.txt"
  check
  expect_rc "ratchet: a clean post in the baseline fails" 1
  expect_out "ratchet: ...pointing at its baseline line" "scripts/readability-baseline.txt:2: error RD000 content/posts/clean.md is clean"

  check "$POSTS/clean.md"
  expect_rc "ratchet: also with the file named explicitly" 1

  printf 'content/posts/wall.md\ncontent/posts/gone.md\n' >"$ROOT/scripts/readability-baseline.txt"
  check
  expect_rc "baseline: an entry for a missing file fails" 1
  expect_out "baseline: ...naming the entry" "scripts/readability-baseline.txt:2: error RD000 baseline entry content/posts/gone.md does not exist"
  check "$POSTS/wall.md"
  expect_rc "baseline: explicit file runs skip the existence check" 0

  printf 'content/posts/wall.md\n' >"$ROOT/scripts/readability-baseline.txt"
  rm "$POSTS/wall.md"
  post wall.md <<EOF
$FM

$(words 20)
EOF
  check
  expect_rc "ratchet: fixing a baselined post fails until its line goes" 1

  # --- output modes ----------------------------------------------------------
  reset
  post gha.md <<EOF
$FM

$(words 200)
EOF
  : >"$TMP/summary.md"
  GITHUB_ACTIONS_FAKE=true GITHUB_STEP_SUMMARY_FAKE="$TMP/summary.md" check "$POSTS/gha.md"
  expect_out "gha: ::error annotation with file, line and title" "::error file=content/posts/gha.md,line=7,title=RD001::paragraph is 200 words; the limit is 150 (split it"
  # The backticks are markdown in the summary table, not command substitution.
  # shellcheck disable=SC2016
  if grep -qF '| `content/posts/gha.md` | 200 | 200 | 200 | no | 1 | 0 | no |' "$TMP/summary.md"; then
    pass "gha: step summary row has the per-post metrics"
  else
    fail "gha: step summary row has the per-post metrics" "$(cat "$TMP/summary.md")"
  fi
  check "$POSTS/gha.md"
  expect_no "gha: no annotations outside Actions" "::error"

  printf 'content/posts/gha.md\n' >"$ROOT/scripts/readability-baseline.txt"
  GITHUB_ACTIONS_FAKE=true check "$POSTS/gha.md"
  expect_no "gha: baselined posts are not annotated" "::warning"
  expect_out "gha: ...but still listed in the log" "warning RD001 paragraph is 200 words; the limit is 150 [baselined]"
  rm "$ROOT/scripts/readability-baseline.txt"

  reset
  post a.md <<EOF
$FM

$(words 200)
EOF
  READABILITY_PARA_ERROR=250 check "$POSTS/a.md"
  expect_rc "env: raising READABILITY_PARA_ERROR turns the error off" 0
  expect_out "env: ...leaving a warning" "warning RD001 paragraph is 200 words"

  # --- HTML blocks versus inline tags ----------------------------------------
  # Only a CommonMark HTML block start hides a block. A paragraph that opens
  # with an inline tag is prose like any other.
  reset
  post inline.md <<EOF
$FM

<abbr>ADHD</abbr> is $(words 200)

<kbd>Ctrl</kbd> and $(words 200)

<span class="x">Span</span> $(words 200)

<a href="https://e.com">link</a> $(words 200)

</em> stray closer $(words 200)
EOF
  check "$POSTS/inline.md"
  expect_count "html: a paragraph opening with an inline tag is prose" "error RD001" 5
  expect_out "html: ...counted from its first line" "content/posts/inline.md:7: error RD001 paragraph is 202 words"

  reset
  post blocks.md <<EOF
$FM

Before.

<div class="x">
$(words 300)
</div>

<figure>
$(words 300)
</figure>

<details>
<summary>$(words 300)</summary>
</details>

<span>
$(words 300)
</span>

<pre>
$(words 300)

$(words 300)
</pre>

<SCRIPT type="text/javascript">

$(words 300)
</SCRIPT>

<?php $(words 300) ?>

After.
EOF
  check "$POSTS/blocks.md"
  expect_rc "html: block tags, a lone tag, and pre/script through their end tag are skipped" 0
  expect_no "html: ...with no findings" "RD00"

  reset
  post interrupt.md <<EOF
$FM

Lead line.
<div>
$(words 300)
</div>
EOF
  READABILITY_TRACE=1 check "$POSTS/interrupt.md"
  expect_out "html: a block tag interrupts a paragraph" "trace content/posts/interrupt.md:7: para 2 words"
  expect_no "html: ...so the HTML is not counted" "RD001"

  # Inside a blockquote the HTML block ends with the quote's blank line (a
  # bare >) or with the quote itself; a top-level one runs to a blank line.
  reset
  post qhtml.md <<EOF
$FM

> <div class="x">
> $(words 300)
> </div>
>
> Quote prose $(words 20).

> <details>
> $(words 300)
> </details>
Lazy line $(words 5).

> <pre>
> $(words 300)
>
> $(words 300)
> </pre>
>
> After the pre.

<div>
> $(words 300)
</div>

After.
EOF
  READABILITY_TRACE=1 check "$POSTS/qhtml.md"
  expect_rc "html: an HTML block inside a blockquote is skipped" 0
  expect_out "html: ...up to the quote's blank > line, so the prose after it counts" "trace content/posts/qhtml.md:11: quote-para 22 words"
  expect_out "html: ...or up to the line that leaves the quote" "trace content/posts/qhtml.md:16: para 7 words"
  expect_out "html: a quoted <pre> still runs to its end tag across bare > lines" "trace content/posts/qhtml.md:24: quote-para 3 words"
  expect_out "html: ...and a top-level block still hides the > lines in it" "trace content/posts/qhtml.md:7: section 33 words"

  # --- indented code ---------------------------------------------------------
  reset
  post icode.md <<EOF
$FM

Before.

    \`\`\`text
    $(words 10)

After $(words 200)
EOF
  check "$POSTS/icode.md"
  expect_out "icode: a fence line inside indented code opens no fence" "content/posts/icode.md:12: error RD001 paragraph is 201 words"

  reset
  post icode2.md <<EOF
$FM

Intro.

    - $(words 400)
    - $(words 400)
    # not a heading

Outro.
EOF
  READABILITY_TRACE=1 check "$POSTS/icode2.md"
  expect_rc "icode: list-looking lines inside indented code are code" 0
  expect_out "icode: ...and add no words to the section" "trace content/posts/icode2.md:7: section 2 words"

  reset
  post icont.md <<EOF
$FM

$(words 100)
    $(words 100)
EOF
  check "$POSTS/icont.md"
  expect_out "icode: an indented line continues a paragraph" "content/posts/icont.md:7: error RD001 paragraph is 200 words"

  reset
  post ilist.md <<EOF
$FM

1. Example:

       $(words 300)

   Still the first item, $(words 20).

2. Next.

- Bullet.

      $(words 300)

  Continuation of the bullet.
  - Nested.

        $(words 300)

    Nested continuation.

    \`\`\`sh
    $(words 300)
    \`\`\`
EOF
  READABILITY_TRACE=1 check "$POSTS/ilist.md"
  expect_out "icode: code indented past a list item's content column is code" "trace content/posts/ilist.md:7: section 34 words"
  expect_out "icode: ...while a continuation at the content column is prose" "trace content/posts/ilist.md:11: list 24 words"

  # A tab after the marker runs to the next tab stop, so -<tab> and 1.<tab>
  # both put the content at column 4, and code sits at column 8.
  reset
  {
    echo "$FM"
    echo ""
    printf -- '-\tItem one.\n\n\t    %s\n\n\tContinuation of item one, %s.\n\n' "$(words 300)" "$(words 5)"
    printf '1.\tStep.\n\n\t\t%s\n\n\tStep continuation.\n\n' "$(words 300)"
    printf -- '-\tOuter.\n\n    -\tInner.\n\n\t\t    %s\n\n\t\tInner continuation.\n' "$(words 300)"
  } >"$POSTS/itab.md"
  READABILITY_TRACE=1 check "$POSTS/itab.md"
  expect_no "icode: code four columns past a -<tab> item's content is code" "trace content/posts/itab.md:9:"
  expect_no "icode: ...and past a 1.<tab> item's content" "trace content/posts/itab.md:15:"
  expect_no "icode: ...and past a nested -<tab> item's content" "trace content/posts/itab.md:23:"
  expect_out "icode: a continuation at a -<tab> item's content column is prose" "trace content/posts/itab.md:11: list 9 words"
  expect_out "icode: ...and at a nested one's" "trace content/posts/itab.md:25: list 2 words"
  expect_out "icode: ...so the section holds only the items' prose" "trace content/posts/itab.md:7: section 18 words"

  reset
  post iquote.md <<EOF
$FM

> Quote intro.
>
>     $(words 300)
>
> Quote outro.
EOF
  READABILITY_TRACE=1 check "$POSTS/iquote.md"
  expect_out "icode: indented code inside a blockquote is code" "trace content/posts/iquote.md:7: section 4 words"

  # --- tables ----------------------------------------------------------------
  reset
  post table.md <<EOF
$FM

Intro.

Name | Description
--- | ---
$(words 300) | x
alpha | $(words 300)

Lead $(words 5)
Name | Description
:-- | --:
a | $(words 300)

| Name | Description |
| --- | --- |
$(words 300) | x

a | b | c
--- | ---

After.
EOF
  READABILITY_TRACE=1 check "$POSTS/table.md"
  expect_rc "table: tables without outer pipes are skipped" 0
  expect_no "table: ...with no findings" "RD00"
  expect_out "table: ...and the paragraph above a header row stays a paragraph" "trace content/posts/table.md:14: para 6 words"
  expect_out "table: a delimiter row that does not match the header is text" "trace content/posts/table.md:23: para 3 words"
  expect_out "table: ...so the section holds only prose" "trace content/posts/table.md:7: section 11 words"

  # A table inside a list item: the header and delimiter rows sit at the
  # item's content column, after a blank line or straight under the item's
  # text. Its rows run to a blank line or to the next item.
  reset
  post ltable.md <<EOF
$FM

- Item one:

  Name | Description
  --- | ---
  $(words 300) | x

  Item one again.

- Item two:
  Name | Description
  :-- | --:
  a | $(words 300)
  $(words 300) | b
- Item three.

1. Step:
   | Key | Value |
   | --- | --- |
   | a | $(words 300) |
2. Next step.

- a | b
  --- | ---
  $(words 300) | x

- one | two | three
  --- | ---
EOF
  READABILITY_TRACE=1 check "$POSTS/ltable.md"
  expect_rc "table: a table inside a list item is skipped" 0
  expect_out "table: ...so the item's text before it is all that counts" "trace content/posts/ltable.md:7: list 2 words"
  expect_out "table: ...and text after it in the same item is list prose" "trace content/posts/ltable.md:13: list 3 words"
  expect_out "table: ...and under the item's text the header is taken back out" "trace content/posts/ltable.md:15: list 2 words"
  expect_out "table: ...and the next item ends the table" "trace content/posts/ltable.md:20: list 2 words"
  expect_out "table: ...also for an ordered item" "trace content/posts/ltable.md:26: list 2 words"
  expect_out "table: a delimiter that does not match the item's header is text" "trace content/posts/ltable.md:32: list 3 words"
  expect_out "table: ...so the section holds only the items' prose" "trace content/posts/ltable.md:7: section 15 words"

  reset
  post ttable.md <<EOF
$FM

a | b
--- | ---
$(words 300) | x
- Item straight after the table.
EOF
  READABILITY_TRACE=1 check "$POSTS/ttable.md"
  expect_out "table: a list item ends a top-level table too" "trace content/posts/ttable.md:10: list 5 words"
  expect_out "table: ...and the rows stay skipped" "trace content/posts/ttable.md:7: section 5 words"

  # Four or more columns past the table's container a line starts no block,
  # so a list marker, heading or fence there is a row, as goldmark renders
  # it. Within three columns an item still ends the table.
  reset
  post itable.md <<EOF
$FM

a | b
--- | ---
x | y
    - cell | x
    # heading | x
$(words 200) | x

After.
EOF
  READABILITY_TRACE=1 check "$POSTS/itable.md"
  expect_rc "table: a list marker four columns in is a row" 0
  expect_no "table: ...so the row after it is no paragraph" "RD001"
  expect_out "table: ...and the section holds only prose" "trace content/posts/itable.md:7: section 1 words"

  reset
  post iltable.md <<EOF
$FM

- Item:

  a | b
  --- | ---
  x | y
      - cell | x
      1. one | x
      \`\`\`fence | x
  $(words 200) | x
     - Nested item.

After.
EOF
  READABILITY_TRACE=1 check "$POSTS/iltable.md"
  expect_no "table: ...also four columns past a list item's content" "trace content/posts/iltable.md:15:"
  expect_out "table: ...while an item three columns past it ends the table" "trace content/posts/iltable.md:16: list 2 words"
  expect_out "table: ...so the section holds only the items' prose" "trace content/posts/iltable.md:7: section 4 words"

  # --- thematic breaks and setext underlines ---------------------------------
  reset
  post spaced.md <<EOF
$FM

$(words 300)
- - -
$(words 300)
* * *
$(words 300)

Two-dash heading
--
$(words 300)
EOF
  READABILITY_TRACE=1 READABILITY_SECTION_WARN=1000 check "$POSTS/spaced.md"
  expect_out "hr: a spaced - - - after a paragraph keeps the paragraph" "trace content/posts/spaced.md:7: para 300 words"
  expect_out "hr: ...and is a section break" "trace content/posts/spaced.md:7: section 300 words"
  expect_out "hr: ...so the next section starts at the break" "trace content/posts/spaced.md:8: section 300 words"
  expect_out "hr: * * * after a paragraph is a break too" "trace content/posts/spaced.md:10: section 300 words"
  expect_out "hr: a contiguous -- underline is still a setext heading" "trace content/posts/spaced.md:13: section 300 words"

  # --- TL;DR detection matches the renderer ----------------------------------
  # tldr_case <name> <expect: yes|no> <frontmatter lines...>
  tldr_case() {
    local name="$1" want="$2"
    shift 2
    reset
    {
      printf '%s\n' '---' 'title: "T"' "$@" 'tags:' '  - blog' '---' ''
      long_body 12
    } >"$POSTS/tl.md"
    check "$POSTS/tl.md"
    if [ "$want" = yes ]; then
      expect_no "tldr: $name counts" "RD003"
    else
      expect_out "tldr: $name does not count" "error RD003"
    fi
  }
  tldr_case "a key with a trailing comment" yes 'tldr:   # optional, 1-5 items' '  - "x"'
  tldr_case "an unindented block list" yes 'tldr:' '- "x"'
  tldr_case "a quoted scalar" yes 'tldr: "one line"'
  tldr_case "a plain scalar" yes 'tldr: one line # comment'
  tldr_case "a folded block scalar" yes 'tldr: >-' '  one line,' '  folded'
  tldr_case "an item holding a hash in quotes" yes 'tldr:' '  - "C# is #1"'
  tldr_case "a plain item with a comment" yes 'tldr:' '  - x  # note'
  tldr_case "a block-scalar item" yes 'tldr:' '  - |' '    text'
  tldr_case "a flow list with one real item" yes "tldr: [\" \", 'b']"
  tldr_case "whitespace-only and empty items" no 'tldr:' '  - " "' "  - ''" $'  - "\t"'
  tldr_case "null items" no 'tldr:' '  -' '  - ~' '  - null' '  - # nothing'
  tldr_case "a mapping item (Hugo skips it)" no 'tldr:' '  - Note: this is a map'
  tldr_case "a nested list item" no 'tldr:' '  - - x' '  - [y]'
  tldr_case "a flow list of empty strings" no "tldr: ['']"
  tldr_case "a flow list of blanks" no "tldr: [\" \", '', ~]"
  tldr_case "an empty flow list" no 'tldr: []'
  tldr_case "an empty string" no 'tldr: ""'
  tldr_case "null" no 'tldr: null'
  tldr_case "false" no 'tldr: false'
  tldr_case "a key with no items" no 'tldr:   # todo'
  tldr_case "a blank block scalar" no 'tldr: |' '  '
  tldr_case "a flow map" no 'tldr: {a: b}'

  # --- highlight shortcode ---------------------------------------------------
  reset
  post hl.md <<EOF
$FM

Intro.

{{< highlight go >}}
$(wrapped 300)

$(wrapped 300)
{{< /highlight >}}

{{% highlight sh "linenos=table" %}}
$(words 300)
{{% /highlight %}}

{{< highlight text >}}$(words 300){{< /highlight >}}

After.
EOF
  check "$POSTS/hl.md"
  expect_rc "highlight: shortcode bodies are code" 0
  expect_no "highlight: ...with no findings" "RD00"
}

# --- path resolution ---------------------------------------------------------
# A relative file argument resolves against READABILITY_ROOT, which defaults to
# the checker's own repository, never against the current directory.
path_suite() {
  echo "── check-readability (relative paths) ──────────────────"
  CUR_AWK="awk"
  local here="$PWD"

  reset
  post rel.md <<EOF
$FM

$(words 200)
EOF
  mkdir -p "$TMP/elsewhere/content/posts"
  printf '%s\n\n%s\n' "$FM" "$(words 20)" >"$TMP/elsewhere/content/posts/rel.md"
  cd "$TMP/elsewhere"
  check content/posts/rel.md
  cd "$here"
  expect_rc "path: a relative path resolves against READABILITY_ROOT, not the CWD" 1
  expect_out "path: ...and is reported repo-relative" "content/posts/rel.md:7: error RD001"

  cd "$TMP/elsewhere"
  check "$TMP/elsewhere/content/posts/rel.md"
  cd "$here"
  expect_rc "path: an absolute path is used as given" 0

  cd "$TMP"
  check content/posts/nope.md
  cd "$here"
  expect_rc "path: a relative path missing under READABILITY_ROOT is a usage error" 2
  expect_out "path: ...naming the resolved path" "/repo/content/posts/nope.md"

  # Unset: the checker's own repository. A copy of the checker in a temp tree
  # makes that tree the default root.
  rm -rf "$TMP/own"
  mkdir -p "$TMP/own/scripts/lib" "$TMP/own/content/posts"
  cp "$SCRIPT" "$TMP/own/scripts/"
  cp "$SCRIPT_DIR/lib/frontmatter.sh" "$TMP/own/scripts/lib/"
  printf '%s\n\n%s\n' "$FM" "$(words 200)" >"$TMP/own/content/posts/rel.md"
  cd "$TMP/elsewhere"
  set +e
  env -u READABILITY_ROOT GITHUB_ACTIONS= GITHUB_STEP_SUMMARY= bash "$TMP/own/scripts/check-readability.sh" content/posts/rel.md >"$TMP/out" 2>&1
  RC=$?
  set -e
  cd "$here"
  expect_rc "path: with READABILITY_ROOT unset, the checker's repository is the root" 1
  expect_out "path: ...so the CWD's same-named file is not the one checked" "content/posts/rel.md:7: error RD001"
}

# --- fm_get, which the checker reads showToc with ----------------------------
# scripts/lib/frontmatter.sh has no suite of its own; its callers' suites cover
# the shapes they read. These pin the trailing-comment handling: a comment is
# not part of a scalar, and a # inside a quoted scalar is not a comment.
frontmatter_suite() {
  echo "── frontmatter fm_get (trailing comments) ──────────────"
  # shellcheck source=scripts/lib/frontmatter.sh
  source "$SCRIPT_DIR/lib/frontmatter.sh"
  local f="$TMP/fm.md"

  # fm_case <name> <frontmatter line> <expected fm_get value of key k>
  fm_case() {
    local got
    printf '%s\n' '---' "$2" '---' '' 'Body.' >"$f"
    got="$(fm_get "$f" k)"
    if [ "$got" = "$3" ]; then pass "fm_get: $1"; else fail "fm_get: $1" "expected [$3], got [$got]"; fi
  }
  fm_case "a plain scalar" 'k: true' 'true'
  fm_case "a trailing comment is dropped" 'k: true # note' 'true'
  fm_case "...after a tab too" $'k: 2026-11-01T00:00:00Z\t# scheduled' '2026-11-01T00:00:00Z'
  fm_case "a key with only a comment is empty" 'k:   # ledger' ''
  fm_case "a # inside a word is kept" 'k: C#' 'C#'
  fm_case "a # after a slash is kept" 'k: https://e.com/#frag' 'https://e.com/#frag'
  fm_case "a double-quoted # is kept" 'k: "C# is #1"' 'C# is #1'
  fm_case "...and a comment after the quotes is dropped" 'k: "C# is #1"  # title' 'C# is #1'
  fm_case "a single-quoted # is kept" "k: 'C# is #1' # title" 'C# is #1'
  fm_case "an escaped quote does not end a double-quoted value" 'k: "say \"#1\" now" # c' 'say \#1\ now'
  fm_case "an unterminated quoted value keeps its hash" 'k: "first line # still text' 'first line # still text'
  fm_case "a flow list is returned as written" 'k: [a, b] # c' '[a, b] # c'
}

# --- awk-independent cases ---------------------------------------------------
config_suite() {
  echo "── check-readability (config and doc) ──────────────────"
  CUR_AWK="awk"

  reset
  check --print-config
  expect_rc "--print-config exits 0" 0
  expect_count "--print-config prints ten NAME=value lines" "READABILITY_" 10
  expect_out "--print-config shows the defaults" "READABILITY_PARA_ERROR=150"

  READABILITY_PARA_ERROR=175 check --print-config
  expect_out "--print-config shows an env override" "READABILITY_PARA_ERROR=175"

  READABILITY_PARA_WARN=lots check --print-config
  expect_rc "a non-numeric threshold is a usage error" 2

  check "$TMP/nope.md"
  expect_rc "a missing file is a usage error" 2

  check --bogus
  expect_rc "an unknown option is a usage error" 2

  # Drift guard: every NAME=value in the doc's rule table must equal
  # --print-config, and every config name must appear in that table.
  if [ ! -f "$DOC" ]; then
    fail "doc: $DOC exists"
    return
  fi
  doc_cfg="$TMP/doc.cfg"
  # The doc writes each threshold as inline code, `NAME=value`; match the backticks literally.
  # shellcheck disable=SC2016
  grep -E '^\| RD[0-9]{3} ' "$DOC" | grep -oE '`READABILITY_[A-Z_]+=[0-9.]+`' | tr -d '`' | sort -u >"$doc_cfg"
  (unset "${!READABILITY_@}" && bash "$SCRIPT" --print-config) | sort -u >"$TMP/live.cfg"
  if [ -s "$doc_cfg" ] && diff -u "$TMP/live.cfg" "$doc_cfg" >"$TMP/out" 2>&1; then
    pass "doc: rule-table thresholds match --print-config"
  else
    fail "doc: rule-table thresholds match --print-config" "diff live (-) vs docs/readability.md (+)"
  fi
}

# One run per distinct implementation: on Debian `awk` and `nawk` are symlinks
# to mawk or gawk, so resolve them and skip repeats.
AWKS=()
SEEN=""
for candidate in awk mawk gawk original-awk nawk "busybox awk"; do
  bin="${candidate%% *}"
  path="$(command -v "$bin" 2>/dev/null)" || continue
  if [ "$candidate" = "busybox awk" ]; then
    busybox awk 'BEGIN{}' </dev/null >/dev/null 2>&1 || continue
  fi
  real="$(readlink -f "$path" 2>/dev/null || printf '%s' "$path")"
  case $'\n'"$SEEN"$'\n' in *$'\n'"$real"$'\n'*) continue ;; esac
  SEEN="${SEEN}"$'\n'"${real}"
  AWKS+=("$candidate")
done

config_suite
frontmatter_suite
path_suite
for CUR_AWK in "${AWKS[@]}"; do
  suite
done

echo ""
echo "  awk implementations exercised: ${#AWKS[@]} (${AWKS[*]})"
[ "${#AWKS[@]}" -lt 2 ] && echo "  note: only one awk found; install mawk or gawk to test portability"
echo "  ${PASS} passed, ${FAIL} failed"
[ "$FAIL" -eq 0 ]
