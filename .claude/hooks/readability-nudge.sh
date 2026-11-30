#!/usr/bin/env bash
# Claude Code PostToolUse hook: tell the agent when an edit leaves a blog post
# failing the readability gate (scripts/check-readability.sh, docs/readability.md).
#
# Registered in .claude/settings.json for Edit|Write|MultiEdit. The contract
# (https://code.claude.com/docs/en/hooks): the hook gets JSON on stdin with
# tool_input.file_path. Exit 2 sends stderr to Claude as feedback; the tool has
# already run, so nothing is blocked or undone. Exit 0 with a JSON object on
# stdout carrying hookSpecificOutput.additionalContext adds that text to
# Claude's context. Exit 0 with no output says nothing.
#
# For content/posts/*.md (not _index.md, nothing nested):
#   errors          exit 2, findings on stderr, so the agent fixes them now
#                   instead of finding out from the blocking CI job
#   warnings only   exit 0, findings as additionalContext
#   clean           exit 0, no output
#
# The checker is always the one in this hook's own repository, never a script
# from the checkout the edited post lives in (that would run whatever code
# the checkout carries). That checkout's baseline is still used, read as data,
# so an edit inside a git worktree is grandfathered by the worktree's list.
#
# A hook must never break a session. Every other path (another file, no JSON
# parser, unparsable input, a missing or crashing checker, a checker that
# fails without printing an RDxxx error) ends in a silent exit 0. That is why this script deliberately does not use `set -euo
# pipefail`: an unexpected failure must fall through to the silent exit, not
# abort with a status Claude Code would report.
#
# Tunables (env):
#   READABILITY_NUDGE_JSON_TOOLS  parsers to try, in order (default: "jq node python3");
#                                 the tests use it to pick one, or to simulate none
#   CLAUDE_PROJECT_DIR            set by Claude Code; resolves a relative file_path

input="$(cat 2>/dev/null)" || exit 0
[ -n "$input" ] || exit 0

tool=""
for t in ${READABILITY_NUDGE_JSON_TOOLS-jq node python3}; do
  if command -v "$t" >/dev/null 2>&1; then
    tool="$t"
    break
  fi
done
[ -n "$tool" ] || exit 0

# json_file_path: print tool_input.file_path from the JSON on stdin, or nothing.
json_file_path() {
  case "$tool" in
    jq) jq -r '.tool_input.file_path // empty | strings' 2>/dev/null ;;
    node)
      node -e '
        let s = "";
        process.stdin.on("data", (d) => { s += d; }).on("end", () => {
          try {
            const j = JSON.parse(s);
            const p = j && j.tool_input && j.tool_input.file_path;
            if (typeof p === "string") process.stdout.write(p);
          } catch (e) {}
        });' 2>/dev/null
      ;;
    python3)
      python3 -I -c '
import json, sys
try:
    p = json.load(sys.stdin)["tool_input"]["file_path"]
except Exception:
    sys.exit(0)
if isinstance(p, str):
    sys.stdout.write(p)' 2>/dev/null
      ;;
  esac
}

# json_context <text>: print the PostToolUse additionalContext object.
json_context() {
  case "$tool" in
    jq)
      jq -n --arg c "$1" \
        '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $c}}' 2>/dev/null
      ;;
    node)
      node -e 'process.stdout.write(JSON.stringify({hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: process.argv[1]}}))' \
        "$1" 2>/dev/null
      ;;
    python3)
      python3 -I -c 'import json, sys; sys.stdout.write(json.dumps({"hookSpecificOutput": {"hookEventName": "PostToolUse", "additionalContext": sys.argv[1]}}))' \
        "$1" 2>/dev/null
      ;;
  esac
}

file_path="$(printf '%s' "$input" | json_file_path)"
[ -n "$file_path" ] || exit 0
case "$file_path" in
  /*) ;;
  *) file_path="${CLAUDE_PROJECT_DIR:-$PWD}/$file_path" ;;
esac

case "$file_path" in
  */content/posts/_index.md) exit 0 ;;
  */content/posts/*/*) exit 0 ;;
  */content/posts/*.md) ;;
  *) exit 0 ;;
esac
[ -f "$file_path" ] || exit 0

root="${file_path%/content/posts/*}"
hook_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)" || exit 0
# Always this repository's own checker, never one found next to the edited
# file: an agent can edit a post in any checkout on the machine, and running
# a script from that checkout would execute whatever code it carries. The
# post's checkout is still passed as READABILITY_ROOT, so its baseline (read
# as data, never executed) decides what is grandfathered there.
checker="$hook_dir/../../scripts/check-readability.sh"
[ -f "$checker" ] || exit 0

# Plain text only: no Actions annotations or step summary, even when the
# session itself runs inside GitHub Actions (claude.yml).
out="$(READABILITY_ROOT="$root" GITHUB_ACTIONS="" GITHUB_STEP_SUMMARY="" \
  bash "$checker" "$file_path" 2>/dev/null)"
rc=$?

findings="$(printf '%s\n' "$out" | grep -E ': (error|warning) RD[0-9]{3} ')"
rel="${file_path#"$root"/}"

# Exit 1 alone does not prove a readability error: the checker also exits 1
# when it fails before checking anything (bash's `source` under set -e, for
# a missing scripts/lib/frontmatter.sh). Only an error-level RDxxx line is
# worth interrupting the agent for; anything else is the silent exit.
if [ "$rc" -eq 1 ] && ! printf '%s\n' "$findings" | grep -qE ': error RD[0-9]{3} '; then
  exit 0
fi

case "$rc" in
  1)
    {
      echo "Readability gate: $rel has errors, and the readability CI job blocks on them."
      echo "Fix them before moving on. The rules and fixes are in docs/readability.md."
      printf '%s\n' "$findings"
    } >&2
    exit 2
    ;;
  0)
    [ -n "$findings" ] || exit 0
    ctx="Readability warnings for $rel (advisory, see docs/readability.md):
$findings"
    json_context "$ctx"
    exit 0
    ;;
  *) exit 0 ;;
esac
