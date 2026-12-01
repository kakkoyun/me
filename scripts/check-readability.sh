#!/usr/bin/env bash
# Readability gate for blog posts: the deterministic half of docs/readability.md.
#
# Long, unbroken text is where readers with ADHD (and plenty without) drop off.
# The standard in docs/readability.md asks for short paragraphs, sections that
# signpost, a TL;DR on long posts and sparing emphasis. This script measures the
# parts of that standard a machine can measure, so the review is about the
# writing rather than about counting words.
#
# Rules (thresholds below; docs/readability.md has the rationale):
#   RD001  paragraph length in words             warning > PARA_WARN, error > PARA_ERROR
#   RD002  words between section breaks          warning > SECTION_WARN, error > SECTION_ERROR
#   RD003  long post without a `tldr` list       error at >= TLDR_WORDS body words
#   RD004  long multi-section post without ToC   warning at >= TOC_WORDS and >= TOC_HEADINGS
#   RD005  emphasis: span > EMPHASIS_WORDS, more than MARKS_PER_PARA ==marks== in a
#          paragraph, or more than EMPHASIS_DENSITY spans per 100 words (all warnings)
#   RD000  baseline hygiene (see below)
#
# What counts as prose: paragraphs, list items and blockquote/admonition text,
# including words inside inline sidenote and tooltip shortcodes. Frontmatter,
# fenced code, indented code (four columns past the enclosing list item or
# blockquote, not continuing a paragraph), `highlight` shortcode bodies, HTML
# comments, raw HTML blocks (CommonMark's block starts; a paragraph that opens
# with an inline tag such as <abbr> is prose), tables (a header and delimiter
# row, outer pipes optional, also inside a list item), image-only lines,
# shortcode-only lines and link reference definitions are skipped. Lists never
# count as paragraph walls (they are a chunking device) but their words count
# toward section length. Section breaks are `#` to `####` headings and a
# thematic break (`---`, `- - -`, `***`) outside blockquotes.
#
# Suppression: a line `<!-- readability-ignore RD001 RD005 -->` applies to the
# next block. Before a heading it covers that heading's section (RD002); before
# the first block of the body it also covers the whole-post rules (RD003,
# RD004 and the RD005 density check).
#
# Grandfathering: posts listed in scripts/readability-baseline.txt predate the
# standard, so their errors are reported as warnings. The baseline only shrinks:
# a listed post with no error left fails the check until its line is removed
# (the ratchet), and so does a line naming a file that does not exist. With
# explicit file arguments only those files are ratcheted; the existence check
# runs on the full default scan.
#
# Usage:
#   bash scripts/check-readability.sh [file...]   default: content/posts/*.md minus _index.md
#   bash scripts/check-readability.sh --print-config
# A relative file argument is relative to READABILITY_ROOT, not to the current
# directory; an absolute one is used as given.
#
# Tunables (env), defaults calibrated on the published corpus:
#   READABILITY_PARA_WARN=90          READABILITY_PARA_ERROR=150
#   READABILITY_SECTION_WARN=350      READABILITY_SECTION_ERROR=600
#   READABILITY_TLDR_WORDS=1000       READABILITY_TOC_WORDS=1500
#   READABILITY_TOC_HEADINGS=3        READABILITY_EMPHASIS_WORDS=12
#   READABILITY_MARKS_PER_PARA=1      READABILITY_EMPHASIS_DENSITY=3
#   READABILITY_ROOT      repo root for default files and relative paths (default: this repo)
#   READABILITY_BASELINE  baseline file (default: $READABILITY_ROOT/scripts/readability-baseline.txt);
#                         a missing file means an empty baseline
#   READABILITY_TRACE=1   print every block and section with its word count to stderr
#   AWK                   awk command to run (default: awk; may carry words, e.g. "busybox awk");
#                         the program is POSIX awk and the tests run it under every awk found
#
# Output: `path:line: error|warning RDxxx message (how to fix)` per finding, then
# a summary. With GITHUB_ACTIONS=true it also emits ::error/::warning
# annotations (for posts that are not baselined, and for RD000) and, when
# GITHUB_STEP_SUMMARY is set, a per-post metrics table.
#
# Exits 0 when there are no errors, 1 when there is at least one, 2 on a usage
# or configuration problem.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/lib/frontmatter.sh
source "${SCRIPT_DIR}/lib/frontmatter.sh"

READABILITY_PARA_WARN="${READABILITY_PARA_WARN:-90}"
READABILITY_PARA_ERROR="${READABILITY_PARA_ERROR:-150}"
READABILITY_SECTION_WARN="${READABILITY_SECTION_WARN:-350}"
READABILITY_SECTION_ERROR="${READABILITY_SECTION_ERROR:-600}"
READABILITY_TLDR_WORDS="${READABILITY_TLDR_WORDS:-1000}"
READABILITY_TOC_WORDS="${READABILITY_TOC_WORDS:-1500}"
READABILITY_TOC_HEADINGS="${READABILITY_TOC_HEADINGS:-3}"
READABILITY_EMPHASIS_WORDS="${READABILITY_EMPHASIS_WORDS:-12}"
READABILITY_MARKS_PER_PARA="${READABILITY_MARKS_PER_PARA:-1}"
READABILITY_EMPHASIS_DENSITY="${READABILITY_EMPHASIS_DENSITY:-3}"

# The order --print-config prints in, and the names docs/readability.md quotes.
# scripts/test-check-readability.sh asserts the two agree.
CONFIG_VARS=(
  READABILITY_PARA_WARN
  READABILITY_PARA_ERROR
  READABILITY_SECTION_WARN
  READABILITY_SECTION_ERROR
  READABILITY_TLDR_WORDS
  READABILITY_TOC_WORDS
  READABILITY_TOC_HEADINGS
  READABILITY_EMPHASIS_WORDS
  READABILITY_MARKS_PER_PARA
  READABILITY_EMPHASIS_DENSITY
)

AWK="${AWK:-awk}"
READABILITY_TRACE="${READABILITY_TRACE:-}"

usage() {
  sed -n 's/^#   bash /  bash /p' "${BASH_SOURCE[0]}"
}

print_config() {
  local v
  for v in "${CONFIG_VARS[@]}"; do
    printf '%s=%s\n' "$v" "${!v}"
  done
}

# Validated before anything else, so --print-config never prints a value the
# check itself would refuse.
for v in "${CONFIG_VARS[@]}"; do
  if ! [[ "${!v}" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
    echo "check-readability: $v must be a non-negative number, got '${!v}'" >&2
    exit 2
  fi
done

FILES=()
while [ $# -gt 0 ]; do
  case "$1" in
    --print-config)
      print_config
      exit 0
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      FILES+=("$@")
      break
      ;;
    -*)
      echo "check-readability: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
    *) FILES+=("$1") ;;
  esac
  shift
done

# Word-split so a multi-call binary works too: AWK="busybox awk".
read -r -a AWK_CMD <<<"$AWK"
if [ ${#AWK_CMD[@]} -eq 0 ] || ! command -v "${AWK_CMD[0]}" >/dev/null 2>&1; then
  echo "check-readability: awk binary not found: $AWK" >&2
  exit 2
fi

READABILITY_ROOT="$(cd "${READABILITY_ROOT:-$REPO_ROOT}" && pwd -P)"
READABILITY_BASELINE="${READABILITY_BASELINE:-${READABILITY_ROOT}/scripts/readability-baseline.txt}"

# Repo-relative path when the file lives under READABILITY_ROOT, absolute
# otherwise. Baseline entries and annotations both use this form.
relpath() {
  local dir base
  dir="$(cd "$(dirname "$1")" && pwd -P)"
  base="$(basename "$1")"
  case "$dir/$base" in
    "$READABILITY_ROOT"/*) printf '%s\n' "${dir#"$READABILITY_ROOT"/}/$base" ;;
    *) printf '%s\n' "$dir/$base" ;;
  esac
}

# in_lines <needle> <newline-separated haystack>. Plain string matching, no
# associative arrays, so the script also runs under macOS's bash 3.2.
in_lines() {
  case $'\n'"$2"$'\n' in
    *$'\n'"$1"$'\n'*) return 0 ;;
    *) return 1 ;;
  esac
}

DEFAULT_SCAN=0
if [ ${#FILES[@]} -eq 0 ]; then
  DEFAULT_SCAN=1
  for f in "$READABILITY_ROOT"/content/posts/*.md; do
    [ -f "$f" ] || continue
    [ "$(basename "$f")" = "_index.md" ] && continue
    FILES+=("$f")
  done
  if [ ${#FILES[@]} -eq 0 ]; then
    echo "check-readability: no posts found in $READABILITY_ROOT/content/posts" >&2
    exit 2
  fi
fi

# A relative file argument names a file under READABILITY_ROOT, never under
# the current directory, so the result does not depend on where the check is
# run from. With READABILITY_ROOT unset that is this repository.
for i in "${!FILES[@]}"; do
  case "${FILES[$i]}" in
    /*) ;;
    *) FILES[i]="$READABILITY_ROOT/${FILES[$i]}" ;;
  esac
done

for f in "${FILES[@]}"; do
  if [ ! -f "$f" ]; then
    echo "check-readability: no such file: $f" >&2
    exit 2
  fi
done

# Baseline: one repo-relative path per line, #-comments and blank lines ignored.
# BASELINE holds the paths, BASELINE_LINES the matching line numbers.
BASELINE=""
BASELINE_LINES=""
if [ -f "$READABILITY_BASELINE" ]; then
  n=0
  while IFS= read -r entry || [ -n "$entry" ]; do
    n=$((n + 1))
    entry="${entry%%#*}"
    entry="${entry#"${entry%%[![:space:]]*}"}"
    entry="${entry%"${entry##*[![:space:]]}"}"
    [ -n "$entry" ] || continue
    BASELINE="${BASELINE}${BASELINE:+$'\n'}${entry}"
    BASELINE_LINES="${BASELINE_LINES}${BASELINE_LINES:+$'\n'}${n}"
  done <"$READABILITY_BASELINE"
fi
BASELINE_REL="$(relpath "$READABILITY_BASELINE" 2>/dev/null || printf '%s' "$READABILITY_BASELINE")"

GHA=0
[ "${GITHUB_ACTIONS:-}" = "true" ] && GHA=1

gh_data() {
  local s="$1"
  s="${s//%/%25}"
  s="${s//$'\r'/%0D}"
  s="${s//$'\n'/%0A}"
  printf '%s' "$s"
}
gh_prop() {
  local s
  s="$(gh_data "$1")"
  s="${s//:/%3A}"
  s="${s//,/%2C}"
  printf '%s' "$s"
}

ERRORS=0
WARNINGS=0
BASELINED=0
SUMMARY_ROWS=""
# Annotations for the file being reported. Off for baselined posts: Actions
# shows at most 10 warning annotations per step, and the grandfathered backlog
# would push a new post's warnings out of view. Their findings stay in the log
# and in the summary table.
ANNOTATE=1

# report <path> <line> <level> <id> <message> <fix>
report() {
  printf '%s:%s: %s %s %s (%s)\n' "$1" "$2" "$3" "$4" "$5" "$6"
  if [ "$3" = "error" ]; then
    ERRORS=$((ERRORS + 1))
  else
    WARNINGS=$((WARNINGS + 1))
  fi
  if [ "$GHA" -eq 1 ] && [ "$ANNOTATE" -eq 1 ]; then
    printf '::%s file=%s,line=%s,title=%s::%s\n' "$3" "$(gh_prop "$1")" "$2" "$(gh_prop "$4")" \
      "$(gh_data "$5 ($6)")"
  fi
}

# The awk program is deliberately single-quoted: its $0 and friends are awk
# fields, not shell variables, and every value it needs arrives via -v. It keeps
# to POSIX awk (no gensub, asort, IGNORECASE, \y, length(array) or {n,m}
# intervals) so it behaves the same under gawk, mawk and macOS's BSD awk.
# shellcheck disable=SC2016
READABILITY_AWK='
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }

function has_id(set, id) { return index(" " set " ", " " id " ") > 0 }

function add_finding(line, level, id, msg, fix) {
  nf++
  fl[nf] = line
  ft[nf] = level "\t" id "\t" msg "\t" fix
}

function strip_comments(s,   p, q, rest) {
  while ((p = index(s, "<!--")) > 0) {
    rest = substr(s, p + 4)
    q = index(rest, "-->")
    if (q == 0) return substr(s, 1, p - 1)
    s = substr(s, 1, p - 1) " " substr(rest, q + 3)
  }
  return s
}

# Text a reader actually reads: tooltip terms kept, other shortcode tags
# dropped (a sidenote body stays, its tags go), image alt text and link
# targets dropped, inline HTML tags dropped.
function prose(s,   st, ln, tag, term) {
  s = strip_comments(s)
  while (match(s, /\{\{[<%][ \t]*tooltip[ \t][^}]*[>%]\}\}/)) {
    st = RSTART
    ln = RLENGTH
    tag = substr(s, st, ln)
    term = ""
    if (match(tag, /term="[^"]*"/)) term = substr(tag, RSTART + 6, RLENGTH - 7)
    else if (match(tag, /"[^"]*"/)) term = substr(tag, RSTART + 1, RLENGTH - 2)
    s = substr(s, 1, st - 1) " " term " " substr(s, st + ln)
  }
  gsub(/\{\{[<%][^}]*[>%]\}\}/, " ", s)
  gsub(/!\[[^]]*\]\([^)]*\)/, " ", s)
  gsub(/\]\([^)]*\)/, " ", s)
  gsub(/\]\[[^]]*\]/, " ", s)
  gsub(/<\/?[A-Za-z][^>]*>/, " ", s)
  return s
}

# A word is a whitespace-separated token with at least one letter or digit, so
# list markers, dashes, arrows and emoji do not count.
function count_words(s,   n, i, a, c) {
  n = split(s, a, /[ \t]+/)
  c = 0
  for (i = 1; i <= n; i++) if (a[i] ~ /[A-Za-z0-9]/) c++
  return c
}

# The text emphasis is searched in: inline code, comments, link targets and
# shortcode tags removed, so ** in code or == in a URL is not emphasis.
function emph_text(s) {
  s = strip_comments(s)
  gsub(/``([^`]|`[^`])*``/, " x ", s)
  gsub(/`[^`]*`/, " x ", s)
  gsub(/\]\([^)]*\)/, "] ", s)
  gsub(/\{\{[<%][^}]*[>%]\}\}/, " ", s)
  return s
}

# Count delimiter-d spans in s. An opener must be followed by a non-space and a
# closer preceded by one (CommonMark flanking, approximately); __ must not sit
# inside a word. Updates emax (longest span in words) and eover (spans longer
# than the limit).
function emph_scan(s, d,   dl, sl, pos, rest, p, open, before, after, q0, r, q, cl, cb, ca, found, inner, w, n) {
  dl = length(d)
  sl = length(s)
  n = 0
  pos = 1
  while (pos <= sl) {
    rest = substr(s, pos)
    p = index(rest, d)
    if (p == 0) break
    open = pos + p - 1
    before = (open > 1) ? substr(s, open - 1, 1) : " "
    after = substr(s, open + dl, 1)
    if (after == "" || after == " " || after == "\t" || (d != "**" && after == substr(d, 1, 1)) || (d == "__" && before ~ /[A-Za-z0-9]/)) {
      pos = open + dl
      continue
    }
    q0 = open + dl
    found = 0
    while (q0 <= sl) {
      r = substr(s, q0)
      q = index(r, d)
      if (q == 0) break
      cl = q0 + q - 1
      cb = substr(s, cl - 1, 1)
      ca = substr(s, cl + dl, 1)
      if (cl > open + dl && cb != " " && cb != "\t" && !(d == "__" && ca ~ /[A-Za-z0-9]/)) {
        found = 1
        break
      }
      q0 = cl + 1
    }
    if (!found) {
      pos = open + dl
      continue
    }
    inner = substr(s, open + dl, cl - open - dl)
    w = count_words(prose(inner))
    n++
    if (w > emax) emax = w
    if (w > EW) eover++
    pos = cl + dl
  }
  return n
}

function is_image_only(c,   t, n) {
  t = c
  n = gsub(/!\[[^]]*\]\([^)]*\)/, "", t)
  if (n == 0) return 0
  gsub(/\[[ \t]*\]\([^)]*\)/, "", t)
  gsub(/[ \t]/, "", t)
  return t == ""
}

function heading_level(c,   t, n) {
  t = c
  sub(/^[ \t]*/, "", t)
  n = 0
  while (substr(t, n + 1, 1) == "#") n++
  return n
}

# Columns of leading whitespace in s when s starts at column col (default 0),
# a tab advancing to the next multiple of 4.
function indent_width(s, col,   i, n, w, ch) {
  w = col + 0
  n = length(s)
  for (i = 1; i <= n; i++) {
    ch = substr(s, i, 1)
    if (ch == " ") w++
    else if (ch == "\t") w += 4 - w % 4
    else break
  }
  return w - col
}

# Column where the content of a list item starts: past the marker and the spaces
# after it, or one past the marker when it is followed by nothing or by 5+
# spaces (then the content is itself indented code). A tab after the marker
# counts from the column it sits at, so -<tab> and 1.<tab> both reach column 4.
function item_col(c,   t, w, m, sp) {
  t = c
  sub(/^[ \t]*/, "", t)
  w = indent_width(c)
  match(t, /^([-*+]|[0-9]+[.)])/)
  m = RLENGTH
  t = substr(t, m + 1)
  sp = indent_width(t, w + m)
  if (sp == 0 || sp > 4 || t ~ /^[ \t]*$/) sp = 1
  return w + m + sp
}

# The content column of the innermost open list item a line indented ind
# belongs to, or 0 outside a list. pop closes the deeper items it leaves.
function list_base(ind, pop,   k) {
  if (!inlist || ld == 0) return 0
  k = ld
  while (k > 1 && ind < ls[k]) k--
  if (pop) ld = k
  return ls[k]
}

# CommonMark HTML block starts. "html1" is <pre>, <script>, <style> or
# <textarea>, which runs to its end tag. "html" is a declaration, processing
# instruction or block-level tag (<div>, <details>, <figure>...), which runs
# to a blank line and can interrupt a paragraph. "html7" is any other complete
# tag alone on its line, which runs to a blank line but cannot interrupt a
# paragraph. A line that opens with an inline tag and goes on with text
# (<abbr>ADHD</abbr> is...) is none of them: it is prose.
function html_kind(c,   t) {
  t = tolower(c)
  if (t ~ /^[ \t]*<(pre|script|style|textarea)([ \t>]|$)/) return "html1"
  if (t ~ /^[ \t]*<[!?]/) return "html"
  if (t ~ /^[ \t]*<\/?(address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h[1-6]|head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|nav|noframes|ol|optgroup|option|p|param|search|section|summary|table|tbody|td|tfoot|th|thead|title|tr|track|ul)([ \t>]|\/>|$)/) return "html"
  if (t ~ /^[ \t]*<[a-z][a-z0-9-]*([ \t][^<>]*)?\/?>[ \t]*$/ || t ~ /^[ \t]*<\/[a-z][a-z0-9-]*[ \t]*>[ \t]*$/) return "html7"
  return ""
}

# A GFM table delimiter row (--- | :---:), with or without outer pipes.
function is_delim(s) {
  return s ~ /\|/ && s ~ /^[ \t]*\|?[ \t]*:?-+:?[ \t]*(\|[ \t]*:?-+:?[ \t]*)*\|?[ \t]*$/
}

# Number of cells in a table row: unescaped pipes, outer ones not counted.
function cells(s,   t) {
  t = trim(s)
  gsub(/\\\|/, "", t)
  sub(/^\|/, "", t)
  sub(/\|$/, "", t)
  return gsub(/\|/, "", t) + 1
}

# CommonMark: only a bullet with content or an ordered item numbered 1 can
# interrupt a paragraph.
function item_interrupts(c) {
  return c ~ /^[ \t]*[-*+][ \t]+[^ \t]/ || c ~ /^[ \t]*1[.)][ \t]+[^ \t]/
}

# A table runs to a blank line or to a block that can interrupt a paragraph.
# Such a block starts within three columns of the container of the table
# (column tbase): a line four or more past it is a row, whatever it looks
# like. A list item also ends it when it sits left of the table: it is the
# next item of the list the table is in.
function ends_table(c,   k, r) {
  if (c ~ /^[ \t]*$/) return 1
  r = indent_width(c) - tbase
  if (r >= 4) return 0
  k = classify(c)
  if (k ~ /^(heading|fence|hr|comment|html|html1)$/) return 1
  return k == "list" && (item_interrupts(c) || r < 0)
}

function classify(c,   h) {
  if (c ~ /^[ \t]*$/) return "blank"
  if (c ~ /^[ \t]*(```|~~~)/) return "fence"
  if (c ~ /^[ \t]*<!--/) return "comment"
  if (c ~ /^[ \t]*#+([ \t]|$)/ && heading_level(c) <= 6) return "heading"
  if (c ~ /^ ? ? ?-[ \t]*-[ \t]*-[ \t-]*$/ || c ~ /^ ? ? ?\*[ \t]*\*[ \t]*\*[ \t*]*$/ || c ~ /^ ? ? ?_[ \t]*_[ \t]*_[ \t_]*$/) return "hr"
  if (c ~ /^[ \t]*=+[ \t]*$/) return "setext"
  if (c ~ /^[ \t]*\|/) return "table"
  if (c ~ /^[ \t]*\{\{[<%][ \t]*highlight([ \t][^}]*)?[>%]\}\}/) return "highlight"
  if (c ~ /^[ \t]*\{\{[<%][^}]*[>%]\}\}[ \t]*$/) return "shortcode"
  if (c ~ /^[ \t]*<[A-Za-z][A-Za-z0-9.+-]*:/) return "text"
  h = html_kind(c)
  if (h != "") return h
  if (is_image_only(c)) return "image"
  if (c ~ /^[ \t]*\[\^[^]]+\]:/) return "footnote"
  if (c ~ /^[ \t]*\[[^]^][^]]*\]:/) return "refdef"
  if (c ~ /^[ \t]*[-*+]([ \t]|$)/ || c ~ /^[ \t]*[0-9]+[.)]([ \t]|$)/) return "list"
  return "text"
}

function fence_close(c,   t, n) {
  t = trim(c)
  if (t == "") return 0
  n = length(t)
  if (fc == "`") gsub(/`/, "", t)
  else gsub(/~/, "", t)
  return t == "" && n >= flen
}

# Every block boundary takes the pending readability-ignore IDs with it. The
# first block of the body also opens the first section and carries the IDs
# that suppress the whole-post rules.
function consume_marker(isbreak,   s) {
  s = pending
  pending = ""
  if (!seen_first) {
    seen_first = 1
    doc_ign = s
    if (!isbreak) {
      sec_line = FNR
      sec_ign = s
      sec_words = 0
    }
  }
  return s
}

function start_block(type, qq) {
  btype = type
  bq = qq
  bline = FNR
  btext = ""
  bn = 0
  bign = consume_marker(0)
}

# bprev and blast keep the block before its last line and that line, so a
# table header found at the end of a paragraph can be taken back out of it.
function append(t) {
  bprev = btext
  blast = t
  btext = btext " " t
  bn++
}

function end_block(   w, txt, nb, nm) {
  if (btype == "") return
  w = count_words(prose(btext))
  words += w
  sec_words += w
  if (trace) print "B\t" bline "\t" (bq ? "quote-" : "") btype "\t" w
  txt = emph_text(btext)
  emax = 0
  eover = 0
  nb = emph_scan(txt, "**") + emph_scan(txt, "__")
  nm = emph_scan(txt, "==")
  spans += nb + nm
  if (eover > 0 && !has_id(bign, "RD005"))
    add_finding(bline, "warning", "RD005", "bold or ==highlight== span is " emax " words; keep spans to " EW " or fewer", "emphasise the load-bearing phrase, not the sentence")
  if (btype == "para") {
    if (w > maxpara) maxpara = w
    if (nm > MP && !has_id(bign, "RD005"))
      add_finding(bline, "warning", "RD005", "paragraph has " nm " ==highlights==; use at most " MP, "keep the one highlight that carries the paragraph")
    if (!has_id(bign, "RD001")) {
      if (w > PE)
        add_finding(bline, "error", "RD001", "paragraph is " w " words; the limit is " PE, "split it so each paragraph carries one idea, with the point in its first sentence")
      else if (w > PW)
        add_finding(bline, "warning", "RD001", "paragraph is " w " words; aim for " PW " or fewer", "split it so each paragraph carries one idea, with the point in its first sentence")
    }
  }
  btype = ""
}

function close_section() {
  if (sec_line == 0) return
  if (trace) print "S\t" sec_line "\tsection\t" sec_words
  if (sec_words > maxsec) maxsec = sec_words
  if (!has_id(sec_ign, "RD002")) {
    if (sec_words > SE)
      add_finding(sec_line, "error", "RD002", "section runs " sec_words " words without a heading or break; the limit is " SE, "add a ## to #### heading that says what comes next, or a --- break")
    else if (sec_words > SW)
      add_finding(sec_line, "warning", "RD002", "section runs " sec_words " words without a heading or break; aim for " SW " or fewer", "add a ## to #### heading that says what comes next, or a --- break")
  }
  sec_line = 0
  sec_words = 0
}

function section_break(ign) {
  close_section()
  sec_line = FNR
  sec_ign = ign
  sec_words = 0
}

BEGIN {
  PW = para_warn + 0; PE = para_error + 0
  SW = section_warn + 0; SE = section_error + 0
  TW = tldr_words + 0; CW = toc_words + 0; CH = toc_headings + 0
  EW = emphasis_words + 0; MP = marks_per_para + 0; ED = emphasis_density + 0
  infm = 0; infence = 0; incomment = 0; inhtml = 0; inicode = 0; inhl = 0; intable = 0; tbase = 0; hq = 0
  btype = ""; inlist = 0; ld = 0; lastq = 0; prevtab = 0
  pending = ""; seen_first = 0; doc_ign = ""
  sec_line = 0; sec_words = 0; sec_ign = ""
  words = 0; maxpara = 0; maxsec = 0; headings = 0; spans = 0; nf = 0
}

{
  raw = $0
  sub(/\r$/, "", raw)

  if (FNR == 1 && raw ~ /^---[ \t]*$/) { infm = 1; next }
  if (infm) {
    if (raw ~ /^---[ \t]*$/) infm = 0
    next
  }
  wastab = prevtab
  prevtab = 0

  q = 0
  c = raw
  if (c ~ /^ ? ? ?>/) {
    q = 1
    while (c ~ /^ ? ? ?>/) sub(/^ ? ? ?> ?/, "", c)
  }

  if (infence) {
    if (fq && !q) {
      infence = 0
    } else {
      if (fence_close(fq ? c : raw)) infence = 0
      next
    }
  }
  if (inhl) {
    if (raw ~ /\{\{[<%][ \t]*\/[ \t]*highlight[ \t]*[>%]\}\}/) inhl = 0
    next
  }
  if (incomment) {
    if (index(raw, "-->") > 0) incomment = 0
    next
  }
  # An HTML block runs to its end tag (<pre> and friends) or to a blank line.
  # Inside a blockquote a bare > is that blank line, and a line that leaves
  # the quote ends the block with it. At the top level a > line is HTML.
  if (inhtml) {
    if (hq && !q) {
      inhtml = 0
    } else if (hend) {
      if (tolower(raw) ~ /<\/(pre|script|style|textarea)>/) inhtml = 0
      next
    } else {
      if ((hq ? c : raw) !~ /^[ \t]*$/) next
      inhtml = 0
    }
  }
  if (inicode) {
    if (q == icq && (c ~ /^[ \t]*$/ || indent_width(c) >= icol)) next
    inicode = 0
  }
  if (intable) {
    if (q == tq && !ends_table(c)) next
    intable = 0
  }

  if (q != lastq) inlist = 0
  lastq = q

  # GitHub/Obsidian admonition marker: the quote starts here, its title words
  # (if any) are part of the block.
  if (q && c ~ /^[ \t]*\[![A-Za-z]+\][-+]?/) {
    sub(/^[ \t]*\[![A-Za-z]+\][-+]?[ \t]*/, "", c)
    if (btype == "" || !bq) {
      end_block()
      start_block("para", 1)
    }
    append(c)
    next
  }

  # Indentation counts from the container: the content column of the list
  # item the line sits in, else the blockquote (c has its > stripped) or the
  # page. Four or more columns past it can start no block: the line is
  # indented code, or text continuing the block above.
  ind = 0
  base = 0
  if (c !~ /^[ \t]*$/) {
    ind = indent_width(c)
    base = list_base(ind, (btype == ""))
  }
  rel = ind - base

  # GFM table: a delimiter row under a header row with as many cells. The
  # header is the last line of the paragraph or list item text above (taken
  # back out of it) or a pipe-led line just skipped. Rows run to the end of
  # the paragraph, so pipe-less rows (a | b) are skipped too.
  if (rel < 4 && is_delim(c)) {
    if ((btype == "para" || btype == "list") && q == bq && blast ~ /\|/ && cells(blast) == cells(c)) {
      if (bn > 1) {
        btext = bprev
        end_block()
      } else {
        btype = ""
      }
      intable = 1
      tq = q
      tbase = base
      next
    }
    if (wastab && cells(tabhdr) == cells(c)) {
      intable = 1
      tq = q
      tbase = base
      next
    }
  }

  kind = classify(c)
  if (rel >= 4 && kind != "blank") kind = "text"

  if (btype != "" && q != bq) {
    if (!q && bq && btype == "para" && kind == "text") {
      append(c)
      next
    }
    end_block()
  }

  if (kind == "blank") {
    end_block()
    next
  }

  # Indented code, checked before anything it might contain: four columns
  # past the container, where no paragraph is open to continue.
  if (btype == "" && rel >= 4) {
    consume_marker(0)
    inicode = 1
    icq = q
    icol = base + 4
    next
  }

  # Anything else that starts in column 0 ends a list; only indented lines
  # (and new items) keep it going across blank lines.
  if (kind != "list" && kind != "text" && kind != "footnote" && c !~ /^[ \t]/) inlist = 0

  # The highlight shortcode is a code block: skip through its closing tag.
  if (kind == "highlight") {
    end_block()
    consume_marker(0)
    if (c !~ /\{\{[<%][ \t]*\/[ \t]*highlight[ \t]*[>%]\}\}/) inhl = 1
    next
  }

  if (kind == "fence") {
    end_block()
    consume_marker(0)
    t = trim(c)
    fc = substr(t, 1, 1)
    flen = 0
    while (substr(t, flen + 1, 1) == fc) flen++
    infence = 1
    fq = q
    next
  }

  if (kind == "comment") {
    end_block()
    if (c ~ /<!--[ \t]*readability-ignore[ \t]/) {
      t = c
      sub(/^.*readability-ignore[ \t]+/, "", t)
      sub(/-->.*$/, "", t)
      gsub(/,/, " ", t)
      n = split(t, ids, /[ \t]+/)
      for (i = 1; i <= n; i++) if (ids[i] ~ /^RD[0-9][0-9][0-9]$/) pending = pending " " ids[i]
    }
    t = substr(c, index(c, "<!--") + 4)
    if (index(t, "-->") == 0) incomment = 1
    next
  }

  if (kind == "heading") {
    end_block()
    lvl = heading_level(c)
    if (!q && lvl <= 4) {
      section_break(consume_marker(1))
      if (lvl >= 2) headings++
    } else {
      consume_marker(0)
    }
    inlist = 0
    next
  }

  # A setext underline, an unbroken run of = or of -, straight under
  # paragraph text makes that text a heading, so it is dropped rather than
  # counted as prose. A spaced - - - is a thematic break even there, and so
  # is --- with a blank line above it; both are handled below.
  if (btype == "para" && !q && !bq && c ~ /^ ? ? ?(=+|-+)[ \t]*$/) {
    t = bign " " consume_marker(1)
    hl = bline
    btype = ""
    section_break(t)
    sec_line = hl
    inlist = 0
    next
  }
  if (kind == "setext") kind = "text"

  if (kind == "hr") {
    end_block()
    if (!q) section_break(consume_marker(1))
    else consume_marker(0)
    inlist = 0
    next
  }

  # A reference definition or a lone inline tag cannot interrupt a paragraph;
  # inside one it is text (tags are dropped when counting). Block-level HTML
  # can, so it ends the paragraph like any other block.
  if (kind == "refdef" && btype == "para") kind = "text"
  if (kind == "html7" && btype != "") kind = "text"

  if (kind == "table" || kind == "shortcode" || kind == "image" || kind == "refdef" || kind ~ /^html/) {
    end_block()
    consume_marker(0)
    if (kind ~ /^html/) {
      inhtml = 1
      hq = q
      hend = (kind == "html1")
      if (hend && tolower(c) ~ /<\/(pre|script|style|textarea)>/) inhtml = 0
    }
    if (kind == "table") {
      prevtab = 1
      tabhdr = c
    }
    next
  }

  if (kind == "list" && btype == "para") {
    # Any other list marker is a wrapped line of the paragraph.
    if (item_interrupts(c)) end_block()
    else kind = "text"
  }

  # Open list items, innermost last, by content column: a new item closes
  # every item it is not indented into.
  if (kind == "list") {
    if (btype != "list") {
      end_block()
      start_block("list", q)
    }
    if (!inlist) ld = 0
    while (ld > 0 && ind < ls[ld]) ld--
    ls[++ld] = item_col(c)
    inlist = 1
    t = c
    sub(/^[ \t]*([-*+]|[0-9]+[.)])[ \t]*/, "", t)
    sub(/^\[[ xX]\][ \t]+/, "", t)
    append(t)
    next
  }

  # A footnote body continues four columns in, like a list item.
  if (kind == "footnote") {
    end_block()
    start_block("list", q)
    inlist = 1
    ld = 1
    ls[1] = ind + 4
    t = c
    sub(/^[ \t]*\[\^[^]]+\]:[ \t]*/, "", t)
    append(t)
    next
  }

  if (btype != "") {
    append(c)
    next
  }
  if (inlist && c ~ /^[ \t]/) {
    start_block("list", q)
    append(c)
    next
  }
  inlist = 0
  start_block("para", q)
  append(c)
}

END {
  end_block()
  close_section()

  if (!has_id(doc_ign, "RD003") && words >= TW && !has_tldr)
    add_finding(1, "error", "RD003", "post body is " words " words with no tldr; one is required from " TW " words", "add a tldr: list of 1-5 one-line takeaways to the frontmatter")
  if (!has_id(doc_ign, "RD004") && words >= CW && headings >= CH && !show_toc)
    add_finding(1, "warning", "RD004", "post body is " words " words across " headings " section headings with no table of contents", "add showToc: true to the frontmatter")
  if (!has_id(doc_ign, "RD005") && words > 0 && spans * 100 / words > ED)
    add_finding(1, "warning", "RD005", spans " emphasis spans in " words " words is " sprintf("%.1f", spans * 100 / words) " per 100 words; aim for " ED " or fewer", "if everything is highlighted, nothing is: keep the few that matter")

  # Insertion sort by line, stable, so findings read top to bottom.
  for (i = 2; i <= nf; i++) {
    kl = fl[i]
    kt = ft[i]
    j = i - 1
    while (j >= 1 && fl[j] > kl) {
      fl[j + 1] = fl[j]
      ft[j + 1] = ft[j]
      j--
    }
    fl[j + 1] = kl
    ft[j + 1] = kt
  }
  for (i = 1; i <= nf; i++) print "F\t" fl[i] "\t" ft[i]
  print "M\t" words "\t" maxpara "\t" maxsec "\t" headings "\t" spans
}
'

# Prints how many TL;DR items the post renders, by the rules of
# layouts/partials/functions/tldr-items.html: a list counts its items that are
# non-blank strings once trimmed (null, blank, nested lists and maps are
# skipped), a bare scalar counts as one item, and null, "", false, 0, [] and a
# map count as none. RD003 asks for at least one, so it agrees with the box a
# reader sees. Covers the YAML this repo can plausibly hold: block lists
# indented or not, a comment after the key or an item, quoted and plain
# scalars, block scalars (| and >) and one-line or wrapped flow lists. Not a
# YAML parser: anchors, tags and multi-document files are out of scope.
# Same POSIX-awk rules as the program above.
# shellcheck disable=SC2016
TLDR_AWK='
function trim(s) { sub(/^[ \t\r]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
function indent(s) { match(s, /^ */); return RLENGTH }

# 1 when a quoted scalar (s starts at its opening quote) holds visible text.
function quoted_counts(s,   q, i, n, ch, out) {
  q = substr(s, 1, 1)
  n = length(s)
  out = ""
  for (i = 2; i <= n; i++) {
    ch = substr(s, i, 1)
    if (q == "\"" && ch == "\\") {
      i++
      ch = substr(s, i, 1)
      out = out ((ch == "t" || ch == "n" || ch == "r" || ch == " ") ? " " : "x")
      continue
    }
    if (ch == q) {
      if (q == "\047" && substr(s, i + 1, 1) == "\047") { out = out "x"; i++; continue }
      break
    }
    out = out ch
  }
  return trim(out) != ""
}

# 1 when one value is a non-blank string. a is the text on its own line (after
# "- " or "key:"), b the more-indented lines that follow it, joined.
function value_counts(a, b,   v, c) {
  v = trim(a)
  if (v ~ /^#/) v = ""
  if (v == "") {
    v = trim(b)
    b = ""
    if (v == "") return 0
  }
  c = substr(v, 1, 1)
  if (c == "[" || c == "{" || v ~ /^-([ \t]|$)/) return 0
  if (c == "|" || c == ">") return trim(b) != ""
  if (c == "\"" || c == "\047") return quoted_counts(v " " b)
  sub(/[ \t]#.*$/, "", v)
  if (v ~ /:([ \t]|$)/) return 0
  if (v ~ /^(null|Null|NULL|~)$/) return 0
  return 1
}

# Items of a flow list; s starts at its "[".
function flow_count(s,   i, n, ch, depth, item, inq, q, cnt) {
  n = length(s)
  depth = 0
  inq = 0
  item = ""
  cnt = 0
  for (i = 2; i <= n; i++) {
    ch = substr(s, i, 1)
    if (inq) {
      if (q == "\"" && ch == "\\") { item = item ch substr(s, i + 1, 1); i++; continue }
      if (ch == q) {
        if (q == "\047" && substr(s, i + 1, 1) == "\047") { item = item ch ch; i++; continue }
        inq = 0
      }
      item = item ch
      continue
    }
    if (ch == "\"" || ch == "\047") { inq = 1; q = ch }
    else if (ch == "[" || ch == "{") depth++
    else if (ch == "]" || ch == "}") {
      if (depth == 0) return cnt + value_counts(item, "")
      depth--
    } else if (ch == "," && depth == 0) {
      cnt += value_counts(item, "")
      item = ""
      continue
    }
    item = item ch
  }
  return cnt + value_counts(item, "")
}

function count(   v, c, i, t, rest, first, seqind, have, cur1, curc, cnt) {
  if (!found) return 0
  v = trim(v1)
  if (v ~ /^#/) v = ""
  if (v != "") {
    rest = ""
    for (i = 1; i <= nc; i++) {
      t = trim(kid[i])
      if (t != "" && (t !~ /^#/ || v ~ /^[|>]/)) rest = rest " " t
    }
    c = substr(v, 1, 1)
    if (c == "[") return flow_count(v " " rest)
    if (c == "{") return 0
    t = v
    sub(/[ \t]#.*$/, "", t)
    if (t ~ /^(false|False|FALSE|[-+]?0+(\.0*)?)$/) return 0
    return value_counts(v, rest)
  }
  first = 0
  for (i = 1; i <= nc; i++) {
    t = trim(kid[i])
    if (t != "" && t !~ /^#/) { first = i; break }
  }
  if (!first) return 0
  if (trim(kid[first]) !~ /^-([ \t]|$)/) {
    rest = ""
    for (i = first; i <= nc; i++) rest = rest " " trim(kid[i])
    return value_counts(rest, "")
  }
  seqind = indent(kid[first])
  have = 0
  cnt = 0
  for (i = first; i <= nc; i++) {
    t = trim(kid[i])
    if (t == "") continue
    if (indent(kid[i]) == seqind && t ~ /^-([ \t]|$)/) {
      if (have) cnt += value_counts(cur1, curc)
      have = 1
      cur1 = substr(t, 2)
      curc = ""
      continue
    }
    if (t ~ /^#/ && (indent(kid[i]) <= seqind || trim(cur1) !~ /^[|>]/)) continue
    curc = curc " " t
  }
  if (have) cnt += value_counts(cur1, curc)
  return cnt
}

FNR == 1 {
  if ($0 !~ /^---[ \t]*\r?$/) exit
  infm = 1
  next
}
infm && /^---[ \t]*\r?$/ { exit }
infm {
  line = $0
  sub(/\r$/, "", line)
  if (!found) {
    if (line ~ /^tldr:([ \t]|$)/) { found = 1; v1 = substr(line, 6) }
    next
  }
  if (done) next
  if (line ~ /^[^ \t#-]/) { done = 1; next }
  if (line ~ /^#/) next
  kid[++nc] = line
}
END { print count() }
'

CHECKED_REL=""
CHECKED_WB=""
TAB=$'\t'

for f in "${FILES[@]}"; do
  rel="$(relpath "$f")"

  has_tldr=0
  tldr_items="$("${AWK_CMD[@]}" "$TLDR_AWK" "$f")"
  [ "${tldr_items:-0}" -gt 0 ] && has_tldr=1
  show_toc=0
  [ "$(fm_get "$f" showToc)" = "true" ] && show_toc=1

  baselined=0
  ANNOTATE=1
  if in_lines "$rel" "$BASELINE"; then
    baselined=1
    ANNOTATE=0
    BASELINED=$((BASELINED + 1))
  fi

  out="$("${AWK_CMD[@]}" \
    -v para_warn="$READABILITY_PARA_WARN" \
    -v para_error="$READABILITY_PARA_ERROR" \
    -v section_warn="$READABILITY_SECTION_WARN" \
    -v section_error="$READABILITY_SECTION_ERROR" \
    -v tldr_words="$READABILITY_TLDR_WORDS" \
    -v toc_words="$READABILITY_TOC_WORDS" \
    -v toc_headings="$READABILITY_TOC_HEADINGS" \
    -v emphasis_words="$READABILITY_EMPHASIS_WORDS" \
    -v marks_per_para="$READABILITY_MARKS_PER_PARA" \
    -v emphasis_density="$READABILITY_EMPHASIS_DENSITY" \
    -v has_tldr="$has_tldr" \
    -v show_toc="$show_toc" \
    -v trace="$READABILITY_TRACE" \
    "$READABILITY_AWK" "$f")"

  would_be_errors=0
  file_errors=0
  file_warnings=0
  metrics=""
  while IFS="$TAB" read -r kind a b c d e; do
    case "$kind" in
      F)
        level="$b"
        msg="$d"
        if [ "$level" = "error" ]; then
          would_be_errors=$((would_be_errors + 1))
          if [ "$baselined" -eq 1 ]; then
            level="warning"
            msg="$msg [baselined]"
          fi
        fi
        report "$rel" "$a" "$level" "$c" "$msg" "$e"
        if [ "$level" = "error" ]; then
          file_errors=$((file_errors + 1))
        else
          file_warnings=$((file_warnings + 1))
        fi
        ;;
      M) metrics="$a$TAB$b$TAB$c" ;;
      B | S) printf 'trace %s:%s: %s %s words\n' "$rel" "$a" "$b" "$c" >&2 ;;
    esac
  done <<<"$out"

  CHECKED_REL="${CHECKED_REL}${CHECKED_REL:+$'\n'}${rel}"
  CHECKED_WB="${CHECKED_WB}${CHECKED_WB:+$'\n'}${would_be_errors}"

  IFS="$TAB" read -r m_words m_para m_sec <<<"$metrics"
  tldr_cell="no"
  [ "$has_tldr" -eq 1 ] && tldr_cell="yes"
  base_cell="no"
  [ "$baselined" -eq 1 ] && base_cell="yes"
  SUMMARY_ROWS="${SUMMARY_ROWS}| \`${rel}\` | ${m_words} | ${m_para} | ${m_sec} | ${tldr_cell} | ${file_errors} | ${file_warnings} | ${base_cell} |"$'\n'
done

# Ratchet and baseline hygiene. Walk the baseline in file order so findings
# point at the line to delete. These are always annotated.
ANNOTATE=1
if [ -n "$BASELINE" ]; then
  i=0
  while IFS= read -r entry; do
    i=$((i + 1))
    bline="$(printf '%s\n' "$BASELINE_LINES" | sed -n "${i}p")"
    if in_lines "$entry" "$CHECKED_REL"; then
      # Index of entry among the checked files gives its would-be error count.
      idx="$(printf '%s\n' "$CHECKED_REL" | grep -nxF -- "$entry" | head -1 | cut -d: -f1)"
      wb="$(printf '%s\n' "$CHECKED_WB" | sed -n "${idx}p")"
      if [ "$wb" -eq 0 ]; then
        report "$BASELINE_REL" "$bline" error RD000 \
          "$entry is clean: it has no error-level findings left" \
          "remove its line from the baseline so the gate enforces it from now on"
      fi
    elif [ "$DEFAULT_SCAN" -eq 1 ]; then
      if [ ! -f "$READABILITY_ROOT/$entry" ]; then
        report "$BASELINE_REL" "$bline" error RD000 \
          "baseline entry $entry does not exist" \
          "remove the line, or fix the path if the post was renamed"
      else
        report "$BASELINE_REL" "$bline" error RD000 \
          "baseline entry $entry is not a post this check scans" \
          "list only content/posts/*.md files in the baseline"
      fi
    fi
  done <<<"$BASELINE"
fi

if [ "$GHA" -eq 1 ] && [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Readability"
    echo ""
    echo "Errors: ${ERRORS}, warnings: ${WARNINGS}. Standard: \`docs/readability.md\`."
    echo ""
    echo "| Post | Words | Longest paragraph | Longest section | TL;DR | Errors | Warnings | Baselined |"
    echo "| --- | ---: | ---: | ---: | --- | ---: | ---: | --- |"
    printf '%s' "$SUMMARY_ROWS"
  } >>"$GITHUB_STEP_SUMMARY"
fi

echo "readability: ${#FILES[@]} file(s) checked (${BASELINED} baselined), ${ERRORS} error(s), ${WARNINGS} warning(s)"
if [ "$ERRORS" -gt 0 ]; then
  echo "readability: see docs/readability.md for the standard and how to fix each rule"
  exit 1
fi
exit 0
