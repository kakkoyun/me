#!/usr/bin/env bash
# Drift guards for the agent and reviewer guidance: AGENTS.md, CLAUDE.md,
# REVIEW.md, the Copilot instruction files, the skills and the slash commands.
#
# Those files are read by agents and reviewers that never run the code they
# describe. When one drifts from the code nothing fails; an agent just applies
# a stale rule. These guards turn the drift a script can see into a failed
# `make test`.
#
#   skills      .claude/skills and .agents/skills hold the same skills. Today
#               .claude/skills is a symlink to ../.agents/skills, which makes
#               every pair identical by construction, so the guard asserts the
#               symlink. If it ever becomes a real directory, every pair
#               must match file for file (byte-identical files, symlinks with
#               the same target). Either way .agents/skills/humanizer stays a
#               symlink to the vendored submodule, ../../tools/humanizer.
#
#   thresholds  Every readability threshold quoted in the guidance equals
#               `scripts/check-readability.sh --print-config`. The convention
#               that makes this checkable: a threshold is written only as
#               inline code `NAME=value` (`READABILITY_PARA_WARN=90`), on a
#               line that names its rule ID (RD001 to RD005), and that line
#               spells every other number in words. For every scanned file:
#                 - each NAME=value whose NAME is a threshold must carry the
#                   live value, and the line must name the rule that the rule
#                   table in docs/readability.md assigns it to (so a token that
#                   hard-wrapping pushed onto the next line fails too);
#                 - a line that names a rule ID must have no digit left once
#                   the rule IDs and NAME=value tokens are taken out.
#               The four rule summaries (AGENTS.md, CLAUDE.md,
#               .github/instructions/blog-posts.instructions.md and kemal-voice's
#               references/readable-structure.md) must quote every threshold,
#               so a new or renamed one cannot be missed. docs/readability.md
#               itself is guarded by test-check-readability.sh, not here.
#
#   applyTo     Every .github/instructions/*.instructions.md starts with front
#               matter holding an applyTo list, any excludeAgent is a value
#               Copilot knows, and every comma-separated glob matches at least
#               one file tracked by git (`git ls-files ':(glob)<glob>'`).
#
# Each guard first runs against a temp fixture holding a deliberate drift and
# must fail there, then runs against this repository, where it must pass. A
# guard that quietly stopped checking anything fails the suite as well.
#
# Usage: bash scripts/test-agent-docs.sh
#
# Tunables (env):
#   AGENT_DOCS_ROOT     repository to check (default: this script's repository)
#   AGENT_DOCS_VERBOSE  set to print what each guard reported, failures included
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${AGENT_DOCS_ROOT:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
CHECKER="${ROOT}/scripts/check-readability.sh"

# Guidance that may quote a threshold. Globs are relative to the root; the
# skill globs skip symlinked skills (humanizer is vendored, not ours).
SCAN_GLOBS=(
  AGENTS.md
  CLAUDE.md
  REVIEW.md
  .github/copilot-instructions.md
  ".github/instructions/*.md"
  ".agents/skills/*/*.md"
  ".agents/skills/*/references/*.md"
  ".claude/commands/*.md"
)
# Files that carry the full rule summary and must quote every threshold.
SUMMARY_FILES=(
  AGENTS.md
  CLAUDE.md
  .github/instructions/blog-posts.instructions.md
  .agents/skills/kemal-voice/references/readable-structure.md
)

PASS=0
FAIL=0
pass() {
  printf "  \033[32mPASS\033[0m  %s\n" "$1"
  ((PASS += 1))
}
fail() {
  printf "  \033[31mFAIL\033[0m  %s\n" "$1"
  if [ -s "$TMP/out" ]; then
    sed 's/^/         | /' "$TMP/out" | head -20
  fi
  ((FAIL += 1))
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# --- guard 1: skills ---------------------------------------------------------

# same_tree <a> <b> — print every difference between two skill trees.
same_tree() {
  local a="$1" b="$2" rc=0 entry
  if [ -L "$a" ] || [ -L "$b" ]; then
    if [ "$(readlink "$a" 2>/dev/null)" != "$(readlink "$b" 2>/dev/null)" ]; then
      echo "${a#"$ROOT_UNDER_TEST"/} and ${b#"$ROOT_UNDER_TEST"/}: not the same symlink"
      return 1
    fi
    return 0
  fi
  (cd "$a" && find . -mindepth 1 | sort) >"$TMP/tree.a"
  (cd "$b" && find . -mindepth 1 | sort) >"$TMP/tree.b"
  if ! cmp -s "$TMP/tree.a" "$TMP/tree.b"; then
    echo "${a#"$ROOT_UNDER_TEST"/} and ${b#"$ROOT_UNDER_TEST"/}: different files"
    rc=1
  fi
  while IFS= read -r entry; do
    [ -e "$b/$entry" ] || [ -L "$b/$entry" ] || continue
    if [ -L "$a/$entry" ] || [ -L "$b/$entry" ]; then
      if [ "$(readlink "$a/$entry" 2>/dev/null)" != "$(readlink "$b/$entry" 2>/dev/null)" ]; then
        echo "${a#"$ROOT_UNDER_TEST"/}/${entry#./}: symlink differs"
        rc=1
      fi
    elif [ -f "$a/$entry" ] && ! cmp -s "$a/$entry" "$b/$entry"; then
      echo "${a#"$ROOT_UNDER_TEST"/}/${entry#./}: content differs"
      rc=1
    fi
  done <"$TMP/tree.a"
  return "$rc"
}

# check_skills <root> — print problems, exit 1 if there are any.
check_skills() {
  local root="$1" rc=0 name
  local agents="$root/.agents/skills" claude="$root/.claude/skills"
  ROOT_UNDER_TEST="$root"
  if [ ! -d "$agents" ] || [ -L "$agents" ]; then
    echo ".agents/skills: missing or not a directory"
    return 1
  fi
  if [ -L "$claude" ]; then
    if [ "$(cd "$claude" 2>/dev/null && pwd -P)" != "$(cd "$agents" && pwd -P)" ]; then
      echo ".claude/skills: symlink to $(readlink "$claude"), expected ../.agents/skills"
      rc=1
    fi
  elif [ -d "$claude" ]; then
    (cd "$agents" && find . -mindepth 1 -maxdepth 1 | sed 's|^\./||' | sort) >"$TMP/names.a"
    (cd "$claude" && find . -mindepth 1 -maxdepth 1 | sed 's|^\./||' | sort) >"$TMP/names.c"
    while IFS= read -r name; do
      echo "skill $name: only in .agents/skills"
      rc=1
    done < <(comm -23 "$TMP/names.a" "$TMP/names.c")
    while IFS= read -r name; do
      echo "skill $name: only in .claude/skills"
      rc=1
    done < <(comm -13 "$TMP/names.a" "$TMP/names.c")
    while IFS= read -r name; do
      same_tree "$agents/$name" "$claude/$name" || rc=1
    done < <(comm -12 "$TMP/names.a" "$TMP/names.c")
  else
    echo ".claude/skills: missing"
    rc=1
  fi
  if [ ! -L "$agents/humanizer" ] || [ "$(readlink "$agents/humanizer")" != "../../tools/humanizer" ]; then
    echo ".agents/skills/humanizer: must be a symlink to ../../tools/humanizer"
    rc=1
  fi
  return "$rc"
}

# --- guard 2: thresholds -----------------------------------------------------

# rule_map <doc> — "NAME RDxxx" for every threshold in the doc's rule table.
rule_map() {
  awk '
    /^\| RD[0-9][0-9][0-9] / {
      id = substr($0, 3, 5)
      rest = $0
      while (match(rest, /READABILITY_[A-Z_]+=/)) {
        print substr(rest, RSTART, RLENGTH - 1), id
        rest = substr(rest, RSTART + RLENGTH)
      }
    }
  ' "$1"
}

# scan_file <cfg> <map> <rel-path> <file> <summary:0|1> — print problems.
# $TMP/known lists every READABILITY_ name the checker reads (see
# check_thresholds): a NAME=number token that is neither a threshold nor one
# of those settings is a typo, and fails rather than being skipped.
scan_file() {
  awk -v rel="$3" -v summary="$5" '
    FILENAME == ARGV[1] {
      eq = index($0, "=")
      if (eq) live[substr($0, 1, eq - 1)] = substr($0, eq + 1)
      next
    }
    FILENAME == ARGV[2] { rule[$1] = $2; next }
    FILENAME == ARGV[3] { known[$1] = 1; next }
    function problem(msg) {
      printf "%s:%d: %s\n", rel, FNR, msg
      bad = 1
    }
    {
      line = $0
      names_rule = (line ~ /(^|[^A-Za-z0-9_])RD[0-9][0-9][0-9]/)
      rest = line
      while (match(rest, /READABILITY_[A-Z_]+=[0-9.]+/)) {
        tok = substr(rest, RSTART, RLENGTH)
        rest = substr(rest, 1, RSTART - 1) " " substr(rest, RSTART + RLENGTH)
        eq = index(tok, "=")
        name = substr(tok, 1, eq - 1)
        value = substr(tok, eq + 1)
        if (!(name in live)) {
          # A setting such as READABILITY_TRACE=1 is fine; anything else is a typo.
          if (!(name in known))
            problem(name " is not a setting of scripts/check-readability.sh (misspelled?)")
          continue
        }
        seen[name] = 1
        if (value != live[name])
          problem(tok " but --print-config says " name "=" live[name])
        if (!(name in rule))
          problem(name " is not in the rule table of docs/readability.md")
        else if (index(line, rule[name]) == 0)
          problem(tok " must be on a line that names " rule[name])
      }
      if (names_rule) {
        gsub(/RD[0-9][0-9][0-9]/, " ", rest)
        if (rest ~ /[0-9]/)
          problem("a line that names a rule ID has a bare number; write thresholds as `NAME=value` and other numbers in words")
      }
    }
    END {
      if (summary == 1)
        for (name in live)
          if (!(name in seen)) {
            printf "%s: rule summary does not quote %s=%s\n", rel, name, live[name]
            bad = 1
          }
      exit bad
    }
  ' "$1" "$2" "$TMP/known" "$4"
}

# check_thresholds <root> <cfg> — print problems, exit 1 if there are any.
check_thresholds() {
  local root="$1" cfg="$2" rc=0 glob file rel is_summary s
  local doc="$root/docs/readability.md"
  if [ ! -f "$doc" ]; then
    echo "docs/readability.md: missing"
    return 1
  fi
  rule_map "$doc" >"$TMP/map"
  # Every READABILITY_ name the checker reads, thresholds and settings
  # (ROOT, BASELINE, TRACE, AWK) alike, so a new setting needs no edit here.
  grep -o 'READABILITY_[A-Z_]*' "$CHECKER" | sort -u >"$TMP/known"
  if [ ! -s "$cfg" ] || [ ! -s "$TMP/map" ]; then
    echo "no thresholds found in --print-config or in the rule table of docs/readability.md"
    return 1
  fi
  for s in "${SUMMARY_FILES[@]}"; do
    if [ ! -f "$root/$s" ]; then
      echo "$s: rule summary file is missing"
      rc=1
    fi
  done
  : >"$TMP/scanned"
  for glob in "${SCAN_GLOBS[@]}"; do
    for file in "$root"/$glob; do
      [ -f "$file" ] || continue
      rel="${file#"$root"/}"
      case "$rel" in
        .agents/skills/*)
          s="${rel#.agents/skills/}"
          [ -L "$root/.agents/skills/${s%%/*}" ] && continue
          ;;
      esac
      grep -qxF -- "$rel" "$TMP/scanned" && continue
      echo "$rel" >>"$TMP/scanned"
      is_summary=0
      for s in "${SUMMARY_FILES[@]}"; do
        [ "$s" = "$rel" ] && is_summary=1
      done
      scan_file "$cfg" "$TMP/map" "$rel" "$file" "$is_summary" || rc=1
    done
  done
  return "$rc"
}

# --- guard 3: applyTo --------------------------------------------------------

# check_apply_to <root> — print problems, exit 1 if there are any.
check_apply_to() {
  local root="$1" rc=0 file rel apply exclude glob found=0
  local -a globs
  for file in "$root"/.github/instructions/*.instructions.md; do
    [ -f "$file" ] || continue
    found=1
    rel="${file#"$root"/}"
    if [ "$(head -n 1 "$file")" != "---" ]; then
      echo "$rel: no front matter (the first line must be ---)"
      rc=1
      continue
    fi
    awk 'NR > 1 && /^---[[:space:]]*$/ { closed = 1; exit } NR > 1 { print } END { exit !closed }' \
      "$file" >"$TMP/fm" || {
      echo "$rel: front matter is never closed"
      rc=1
      continue
    }
    # The first applyTo line, with its surrounding quotes and spaces removed.
    apply="$(sed -n -e '/^applyTo:/{' -e 's/^applyTo:[[:space:]]*//' \
      -e "s/^[\"']//" -e "s/[\"'][[:space:]]*\$//" -e 'p' -e 'q' -e '}' "$TMP/fm")"
    if [ -z "$apply" ]; then
      echo "$rel: front matter has no applyTo"
      rc=1
      continue
    fi
    exclude="$(sed -n 's/^excludeAgent:[[:space:]]*//p' "$TMP/fm" | tr -d "\"' ")"
    case "$exclude" in
      "" | code-review | cloud-agent) ;;
      *)
        echo "$rel: excludeAgent \"$exclude\" is neither code-review nor cloud-agent"
        rc=1
        ;;
    esac
    IFS=',' read -r -a globs <<<"$apply"
    for glob in "${globs[@]}"; do
      glob="${glob#"${glob%%[![:space:]]*}"}"
      glob="${glob%"${glob##*[![:space:]]}"}"
      if [ -z "$glob" ]; then
        echo "$rel: empty glob in applyTo"
        rc=1
        continue
      fi
      # A git hook exports GIT_DIR; drop it so -C decides which repository.
      (
        unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
        git -C "$root" ls-files -- ":(glob)$glob"
      ) >"$TMP/ls"
      if [ ! -s "$TMP/ls" ]; then
        echo "$rel: applyTo glob \"$glob\" matches no tracked file"
        rc=1
      fi
    done
  done
  if [ "$found" -eq 0 ]; then
    echo ".github/instructions: no *.instructions.md files"
    rc=1
  fi
  return "$rc"
}

# expect <label> <want: pass|fail> <command...> — run a guard and check it.
expect() {
  local label="$1" want="$2" got=pass
  shift 2
  "$@" >"$TMP/out" 2>&1 || got=fail
  if [ "$want" = "$got" ]; then
    pass "$label"
    if [ -n "${AGENT_DOCS_VERBOSE:-}" ] && [ -s "$TMP/out" ]; then
      sed 's/^/         > /' "$TMP/out"
    fi
    : >"$TMP/out"
  else
    fail "$label (expected the guard to $want)"
  fi
}

# --- fixtures: each guard must catch a deliberate drift ----------------------

LIVE_CFG="$TMP/live.cfg"
(unset "${!READABILITY_@}" && bash "$CHECKER" --print-config) >"$LIVE_CFG"

echo "── agent docs: the guards catch drift ──────────────────"

FX="$TMP/fx"
skills_fixture() {
  rm -rf "$FX"
  mkdir -p "$FX/.agents/skills/voice/references" "$FX/.claude"
  printf 'voice\n' >"$FX/.agents/skills/voice/SKILL.md"
  printf 'story\n' >"$FX/.agents/skills/voice/references/story.md"
  ln -s ../../tools/humanizer "$FX/.agents/skills/humanizer"
  ln -s ../.agents/skills "$FX/.claude/skills"
}

skills_fixture
expect "skills: the .claude/skills symlink passes" pass check_skills "$FX"

skills_fixture
rm "$FX/.claude/skills"
cp -RP "$FX/.agents/skills" "$FX/.claude/skills"
expect "skills: identical copies pass" pass check_skills "$FX"
printf 'voice, edited\n' >"$FX/.claude/skills/voice/references/story.md"
expect "skills: a copy that differs by one file fails" fail check_skills "$FX"

skills_fixture
rm "$FX/.claude/skills"
cp -RP "$FX/.agents/skills" "$FX/.claude/skills"
rm -r "$FX/.claude/skills/voice"
expect "skills: a skill missing from one side fails" fail check_skills "$FX"

skills_fixture
rm "$FX/.claude/skills"
mkdir -p "$FX/elsewhere"
ln -s ../elsewhere "$FX/.claude/skills"
expect "skills: a symlink to the wrong directory fails" fail check_skills "$FX"

skills_fixture
rm "$FX/.agents/skills/humanizer"
mkdir "$FX/.agents/skills/humanizer"
expect "skills: humanizer that is not a symlink fails" fail check_skills "$FX"

# A complete rule table built from the live config, one row per threshold.
thresholds_fixture() {
  local s map_name map_id
  rm -rf "$FX"
  mkdir -p "$FX/docs"
  cp "$ROOT/docs/readability.md" "$FX/docs/readability.md"
  rule_map "$FX/docs/readability.md" >"$TMP/fx.map"
  for s in "${SUMMARY_FILES[@]}"; do
    mkdir -p "$(dirname "$FX/$s")"
    {
      echo "| ID | Threshold |"
      echo "| --- | --- |"
      while read -r map_name map_id; do
        echo "| $map_id | \`$map_name=$(sed -n "s/^$map_name=//p" "$LIVE_CFG")\` |"
      done <"$TMP/fx.map"
    } >"$FX/$s"
  done
}

thresholds_fixture
expect "thresholds: a correct rule table passes" pass check_thresholds "$FX" "$LIVE_CFG"

thresholds_fixture
sed 's/READABILITY_PARA_WARN=[0-9]*/READABILITY_PARA_WARN=91/' "$FX/AGENTS.md" >"$TMP/edit"
mv "$TMP/edit" "$FX/AGENTS.md"
expect "thresholds: a changed number fails" fail check_thresholds "$FX" "$LIVE_CFG"

thresholds_fixture
echo "| RD001 | paragraphs over 150 words fail |" >>"$FX/CLAUDE.md"
expect "thresholds: a bare number next to a rule ID fails" fail check_thresholds "$FX" "$LIVE_CFG"

thresholds_fixture
echo "| RD002 | \`READABILITY_PARA_ERROR=$(sed -n 's/^READABILITY_PARA_ERROR=//p' "$LIVE_CFG")\` |" >>"$FX/AGENTS.md"
expect "thresholds: a threshold next to the wrong rule ID fails" fail check_thresholds "$FX" "$LIVE_CFG"

thresholds_fixture
# The backticks are markdown inline code, not a command substitution.
# shellcheck disable=SC2016
printf 'RD003 asks for a tldr from\n`READABILITY_TLDR_WORDS=%s` words.\n' \
  "$(sed -n 's/^READABILITY_TLDR_WORDS=//p' "$LIVE_CFG")" >"$FX/REVIEW.md"
expect "thresholds: a threshold wrapped away from its rule ID fails" fail check_thresholds "$FX" "$LIVE_CFG"

thresholds_fixture
grep -v 'READABILITY_TOC_HEADINGS' "$FX/.agents/skills/kemal-voice/references/readable-structure.md" >"$TMP/edit"
mv "$TMP/edit" "$FX/.agents/skills/kemal-voice/references/readable-structure.md"
expect "thresholds: a rule summary missing a threshold fails" fail check_thresholds "$FX" "$LIVE_CFG"

thresholds_fixture
echo "| RD003 | \`READABILITY_TLDR_WORD=$(sed -n 's/^READABILITY_TLDR_WORDS=//p' "$LIVE_CFG")\` |" >>"$FX/AGENTS.md"
expect "thresholds: a misspelled threshold name fails" fail check_thresholds "$FX" "$LIVE_CFG"

thresholds_fixture
# The backticks are markdown inline code, not a command substitution.
# shellcheck disable=SC2016
echo 'Run with `READABILITY_TRACE=1` to see every block.' >>"$FX/REVIEW.md"
expect "thresholds: a non-threshold setting such as TRACE passes" pass check_thresholds "$FX" "$LIVE_CFG"

apply_fixture() {
  rm -rf "$FX"
  mkdir -p "$FX/.github/instructions" "$FX/content/posts" "$FX/layouts/partials"
  printf 'post\n' >"$FX/content/posts/a.md"
  printf 'partial\n' >"$FX/layouts/partials/b.html"
  printf 'site\n' >"$FX/config.yaml"
  printf -- '---\napplyTo: "%s"\n---\n\n# Rules\n' "$1" >"$FX/.github/instructions/x.instructions.md"
  (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    git -C "$FX" init -q
    git -C "$FX" add -A
  ) >/dev/null 2>&1
}

apply_fixture "content/posts/**/*.md,layouts/**,config.yaml"
expect "applyTo: globs that match tracked files pass" pass check_apply_to "$FX"

apply_fixture "content/posts/**/*.md,content/talks/**/*.md"
expect "applyTo: a glob that matches nothing fails" fail check_apply_to "$FX"

apply_fixture "content/posts/**/*.md"
printf -- '---\ndescription: none\n---\n' >"$FX/.github/instructions/y.instructions.md"
expect "applyTo: front matter without applyTo fails" fail check_apply_to "$FX"

apply_fixture "content/posts/**/*.md"
printf -- '---\napplyTo: "config.yaml"\nexcludeAgent: "reviewer"\n---\n' >"$FX/.github/instructions/y.instructions.md"
expect "applyTo: an unknown excludeAgent fails" fail check_apply_to "$FX"

# --- this repository ---------------------------------------------------------

echo "── agent docs: this repository ─────────────────────────"
expect "skills: .claude/skills and .agents/skills match" pass check_skills "$ROOT"
expect "thresholds: guidance quotes the live --print-config values" pass check_thresholds "$ROOT" "$LIVE_CFG"
expect "applyTo: every Copilot instruction glob matches a tracked file" pass check_apply_to "$ROOT"

echo ""
echo "  ${PASS} passed, ${FAIL} failed"
[ "$FAIL" -eq 0 ]
