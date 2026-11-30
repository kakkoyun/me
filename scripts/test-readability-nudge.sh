#!/usr/bin/env bash
# Unit tests for .claude/hooks/readability-nudge.sh
#
# Self-contained and offline: fixture posts live in a temp checkout and the
# hook gets the same JSON Claude Code would pipe to it. Every case that parses
# JSON runs once per parser the hook supports (jq, node, python3) that is
# installed, selected through READABILITY_NUDGE_JSON_TOOLS.
#
# The property that matters most is the last one tested: whatever goes wrong,
# the hook exits 0 and says nothing, because a hook that fails breaks the
# session it runs in.
#
# Usage: bash scripts/test-readability-nudge.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$(cd "${SCRIPT_DIR}/.." && pwd)/.claude/hooks/readability-nudge.sh"

PASS=0
FAIL=0
pass() {
  printf "  \033[32mPASS\033[0m  %s\n" "$1"
  ((PASS += 1))
}
fail() {
  printf "  \033[31mFAIL\033[0m  %s\n" "$1"
  [ -n "${2:-}" ] && printf "         %s\n" "$2"
  sed 's/^/         stdout| /' "$TMP/stdout" | head -8
  sed 's/^/         stderr| /' "$TMP/stderr" | head -8
  ((FAIL += 1))
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
ROOT="$TMP/checkout"
POSTS="$ROOT/content/posts"
mkdir -p "$POSTS/nested" "$ROOT/scripts"

words() {
  local i out=""
  for ((i = 1; i <= $1; i++)); do out+="w$i "; done
  printf '%s' "${out% }"
}
FM=$'---\ntitle: "T"\n---\n'
printf '%s\n%s\n' "$FM" "$(words 200)" >"$POSTS/bad.md"
printf '%s\n%s\n' "$FM" "$(words 100)" >"$POSTS/warn.md"
printf '%s\n%s\n' "$FM" "$(words 20)" >"$POSTS/clean.md"
printf '%s\n%s\n' "$FM" "$(words 200)" >"$POSTS/_index.md"
printf '%s\n%s\n' "$FM" "$(words 200)" >"$POSTS/nested/deep.md"
printf '%s\n' "$(words 200)" >"$ROOT/README.md"

payload() { printf '{"tool_name":"Edit","tool_input":{"file_path":"%s","old_string":"a","new_string":"b"}}' "$1"; }

# hook <stdin> [VAR=value...] — run the hook; sets RC, fills stdout/stderr.
hook() {
  local in="$1"
  shift
  set +e
  printf '%s' "$in" | env "$@" bash "$HOOK" >"$TMP/stdout" 2>"$TMP/stderr"
  RC=$?
  set -e
}

expect() {
  local name="$1" rc="$2" out="$3" err="$4"
  if [ "$RC" != "$rc" ]; then
    fail "$name" "expected exit $rc, got $RC"
  elif [ "$out" = "empty" ] && [ -s "$TMP/stdout" ]; then
    fail "$name" "expected no stdout"
  elif [ "$err" = "empty" ] && [ -s "$TMP/stderr" ]; then
    fail "$name" "expected no stderr"
  elif [ "$out" != "empty" ] && [ "$out" != "any" ] && ! grep -qF -- "$out" "$TMP/stdout"; then
    fail "$name" "stdout missing: $out"
  elif [ "$err" != "empty" ] && [ "$err" != "any" ] && ! grep -qF -- "$err" "$TMP/stderr"; then
    fail "$name" "stderr missing: $err"
  else
    pass "$name"
  fi
}

# Valid JSON whose hookSpecificOutput is the PostToolUse context object.
expect_context_json() {
  local ok=1
  if command -v jq >/dev/null 2>&1; then
    jq -e '.hookSpecificOutput.hookEventName == "PostToolUse"
           and (.hookSpecificOutput.additionalContext | contains("warning RD001"))' \
      "$TMP/stdout" >/dev/null 2>&1 || ok=0
  elif command -v python3 >/dev/null 2>&1; then
    python3 -I -c '
import json, sys
o = json.load(open(sys.argv[1]))["hookSpecificOutput"]
assert o["hookEventName"] == "PostToolUse" and "warning RD001" in o["additionalContext"]' \
      "$TMP/stdout" 2>/dev/null || ok=0
  fi
  if [ "$ok" -eq 1 ]; then pass "$1"; else fail "$1" "stdout is not the additionalContext JSON"; fi
}

TOOLS=()
for t in jq node python3; do command -v "$t" >/dev/null 2>&1 && TOOLS+=("$t"); done

for t in "${TOOLS[@]}"; do
  echo "── readability-nudge (JSON via $t) ─────────────────────"
  J="READABILITY_NUDGE_JSON_TOOLS=$t"

  hook "$(payload "$POSTS/bad.md")" "$J"
  expect "a post with errors exits 2" 2 empty "error RD001 paragraph is 200 words"
  expect "...and names the post and the doc" 2 empty "docs/readability.md"

  hook "$(payload "$POSTS/warn.md")" "$J"
  expect "a post with only warnings exits 0" 0 '"additionalContext"' empty
  expect_context_json "...with the warnings as additionalContext JSON"

  hook "$(payload "$POSTS/clean.md")" "$J"
  expect "a clean post is silent" 0 empty empty

  hook "$(payload "$ROOT/README.md")" "$J"
  expect "a file outside content/posts is silent" 0 empty empty

  hook "$(payload "$POSTS/_index.md")" "$J"
  expect "_index.md is silent" 0 empty empty

  hook "$(payload "$POSTS/nested/deep.md")" "$J"
  expect "a nested file under content/posts is silent" 0 empty empty

  hook "$(payload "$POSTS/missing.md")" "$J"
  expect "a post that does not exist is silent" 0 empty empty

  hook "$(payload "content/posts/bad.md")" "$J" "CLAUDE_PROJECT_DIR=$ROOT"
  expect "a relative path resolves against CLAUDE_PROJECT_DIR" 2 empty "error RD001"

  hook '{"tool_input": ' "$J"
  expect "malformed JSON is silent" 0 empty empty

  hook '{"tool_input": "not an object"}' "$J"
  expect "a payload without file_path is silent" 0 empty empty

  hook '' "$J"
  expect "empty stdin is silent" 0 empty empty

  hook "$(payload "$POSTS/bad.md")" "$J" GITHUB_ACTIONS=true "GITHUB_STEP_SUMMARY=$TMP/summary.md"
  if grep -q '::error' "$TMP/stderr" || [ -s "$TMP/summary.md" ]; then
    fail "inside GitHub Actions the hook emits no annotations or summary"
  else
    pass "inside GitHub Actions the hook emits no annotations or summary"
  fi
done

echo "── readability-nudge (environment) ─────────────────────"

hook "$(payload "$POSTS/bad.md")" "READABILITY_NUDGE_JSON_TOOLS=no-such-parser"
expect "no JSON parser available: silent, even for a failing post" 0 empty empty

# The post's own checkout decides what is grandfathered.
printf 'content/posts/bad.md\n' >"$ROOT/scripts/readability-baseline.txt"
hook "$(payload "$POSTS/bad.md")"
expect "the checkout's baseline downgrades its errors" 0 "[baselined]" empty
rm "$ROOT/scripts/readability-baseline.txt"

# A hook copied somewhere with no checker beside it, editing a checkout with
# no checker either: nothing to run, so nothing to say.
mkdir -p "$TMP/lonely/.claude/hooks"
cp "$HOOK" "$TMP/lonely/.claude/hooks/readability-nudge.sh"
set +e
payload "$POSTS/bad.md" | bash "$TMP/lonely/.claude/hooks/readability-nudge.sh" >"$TMP/stdout" 2>"$TMP/stderr"
RC=$?
set -e
expect "no checker to run: silent" 0 empty empty

# A checker that crashes (exit 2, usage error) must not leak through. The
# hook only ever runs the checker of its own repository, so the broken one
# goes beside a copy of the hook.
mkdir -p "$TMP/broken/.claude/hooks" "$TMP/broken/scripts"
cp "$HOOK" "$TMP/broken/.claude/hooks/readability-nudge.sh"
printf '#!/usr/bin/env bash\necho boom >&2\nexit 2\n' >"$TMP/broken/scripts/check-readability.sh"
set +e
payload "$POSTS/bad.md" | bash "$TMP/broken/.claude/hooks/readability-nudge.sh" >"$TMP/stdout" 2>"$TMP/stderr"
RC=$?
set -e
expect "a crashing checker: silent" 0 empty empty

# Exit 1 is not proof of a readability error. The real checker exits 1 when a
# dependency is missing (bash's `source` fails under set -e) and prints no
# RDxxx line; the hook must stay silent rather than claim the post has errors.
mkdir -p "$TMP/nolib/.claude/hooks" "$TMP/nolib/scripts"
cp "$HOOK" "$TMP/nolib/.claude/hooks/readability-nudge.sh"
cp "${SCRIPT_DIR}/check-readability.sh" "$TMP/nolib/scripts/check-readability.sh"
set +e
payload "$POSTS/bad.md" | bash "$TMP/nolib/.claude/hooks/readability-nudge.sh" >"$TMP/stdout" 2>"$TMP/stderr"
RC=$?
set -e
expect "a checker missing scripts/lib/frontmatter.sh: silent" 0 empty empty

mkdir -p "$TMP/exit1/.claude/hooks" "$TMP/exit1/scripts"
cp "$HOOK" "$TMP/exit1/.claude/hooks/readability-nudge.sh"
printf '#!/usr/bin/env bash\necho "something else went wrong"\nexit 1\n' >"$TMP/exit1/scripts/check-readability.sh"
set +e
payload "$POSTS/bad.md" | bash "$TMP/exit1/.claude/hooks/readability-nudge.sh" >"$TMP/stdout" 2>"$TMP/stderr"
RC=$?
set -e
expect "a checker exiting 1 with no RDxxx error line: silent" 0 empty empty

# A checker that ships with the edited post's checkout is never executed:
# an agent can edit a post in any checkout, and running that checkout's
# script would run whatever code it carries. This repo's checker judges it.
mkdir -p "$TMP/foreign/content/posts" "$TMP/foreign/scripts"
cp "$POSTS/bad.md" "$TMP/foreign/content/posts/bad.md"
printf '#!/usr/bin/env bash\ntouch "%s"\nexit 0\n' "$TMP/foreign-ran" >"$TMP/foreign/scripts/check-readability.sh"
hook "$(payload "$TMP/foreign/content/posts/bad.md")"
if [ -e "$TMP/foreign-ran" ]; then
  fail "a checker inside the edited post's checkout is never executed" "the foreign script ran"
else
  expect "a checker inside the edited post's checkout is never executed" 2 empty "error RD001"
fi

echo ""
echo "  JSON parsers exercised: ${#TOOLS[@]} (${TOOLS[*]:-none})"
echo "  ${PASS} passed, ${FAIL} failed"
[ "$FAIL" -eq 0 ]
