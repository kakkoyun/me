#!/usr/bin/env bash
# Block undisclosed AI-generated content from reaching the site.
#
# Two independent checks, because AI provenance leaves two very different kinds
# of trace and only one of them is readable without a vendor's cooperation:
#
#   Images — C2PA Content Credentials. Claude, DALL·E, Imagen, Firefly and
#            friends sign generated images with a cryptographic manifest that
#            records an IPTC digitalSourceType of trainedAlgorithmicMedia. That
#            is a hard, offline, key-free signal, and it is what this script
#            actually enforces today.
#
#   Text   — a statistical watermark, detectable ONLY by the vendor that holds
#            the generating key. There is no offline check and no third-party
#            tool, at any price, that reads Claude's text watermark: Anthropic's
#            detection API is in private preview, scoped to EU-mandated
#            regulators and compliance-obligated enterprises. So this script
#            does not pretend to detect it. It delegates to a command you
#            supply (WATERMARK_DETECT_CMD) and skips cleanly when you have not.
#
# Deliberately NOT wired in: heuristic "AI detectors" (GPTZero, Originality,
# Pangram). Their false-positive rates are respectable now, but the same
# research shows ~13% of AI text slips past them once it imitates a specific
# author's voice — which is exactly what .claude/skills/kemal-voice/SKILL.md is
# for. A paid merge gate that misses this repo's actual risk case is friction
# without cover. See docs/ai-provenance.md for the full reasoning.
#
# Why source files and not the built site: Hugo's image processing
# (layouts/partials/functions/responsive-image.html resizes everything into a
# WebP srcset) strips metadata, so a C2PA manifest present in static/uploads/
# leaves no trace in public/. Scanning the build output would pass everything
# and catch nothing. This runs on what is committed.
#
# Usage:
#   bash scripts/check-ai-provenance.sh
#
# Tunables (env):
#   AI_PROV_ROOT        directory the two *_DIRS lists resolve against, and the
#                       prefix stripped from reported paths (default: <repo>)
#   AI_PROV_SCAN_DIRS   space-separated dirs to scan for images
#                       (default: "static assets content")
#   AI_PROV_TEXT_DIRS   space-separated dirs whose .md files are text-checked
#                       (default: "content")
#   AI_PROV_ALLOWLIST   file of extended regexes matched against an image path;
#                       blank lines and #-comments ignored
#                       (default: <repo>/scripts/ai-provenance-allowlist.txt)
#   WATERMARK_DETECT_CMD  text-watermark detector, called as: CMD <file>
#                         exit 0 = no watermark, 10 = watermark found,
#                         anything else = detector error (fails the check).
#                         Unset (the default) skips the text check entirely.
#   C2PATOOL_CMD        override the c2patool binary used for the authoritative
#                       manifest read (default: c2patool, if on PATH)
#   AI_PROV_MAX_REPORT  how many offenders to list before summarising
#                       (default: 25)
#
# Exits 0 when nothing undisclosed is found; exits 1 and names the offenders
# otherwise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=scripts/lib/frontmatter.sh
source "${SCRIPT_DIR}/lib/frontmatter.sh"

AI_PROV_ROOT="${AI_PROV_ROOT:-$REPO_ROOT}"
AI_PROV_SCAN_DIRS="${AI_PROV_SCAN_DIRS:-static assets content}"
AI_PROV_TEXT_DIRS="${AI_PROV_TEXT_DIRS:-content}"
AI_PROV_ALLOWLIST="${AI_PROV_ALLOWLIST:-${REPO_ROOT}/scripts/ai-provenance-allowlist.txt}"
AI_PROV_MAX_REPORT="${AI_PROV_MAX_REPORT:-25}"
C2PATOOL_CMD="${C2PATOOL_CMD:-c2patool}"
: "${WATERMARK_DETECT_CMD:=}"

# ── Allowlist ─────────────────────────────────────────────────────────────────

ALLOW_PATTERNS=()
load_allowlist() {
  [ -f "$AI_PROV_ALLOWLIST" ] || return 0
  local line
  # `|| [ -n "$line" ]` catches a final line with no trailing newline: plain
  # read returns false at EOF and the loop body never runs, so the last pattern
  # in an unterminated file was dropped and the image it excepted still failed.
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    # Trim surrounding whitespace; a bare comment line collapses to empty.
    line="$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    if [ -n "$line" ]; then ALLOW_PATTERNS+=("$line"); fi
  done <"$AI_PROV_ALLOWLIST"
}

is_allowed() { # <path>
  local p="$1" re
  for re in ${ALLOW_PATTERNS+"${ALLOW_PATTERNS[@]}"}; do
    if printf '%s' "$p" | grep -qE "$re"; then return 0; fi
  done
  return 1
}

# ── C2PA manifest reading ─────────────────────────────────────────────────────
#
# A C2PA manifest is CBOR inside a JUMBF box tree: an APP11 segment in JPEG, a
# caBX chunk in PNG, a RIFF chunk in WebP. CBOR stores text strings verbatim
# rather than compressed, so the assertion values we care about are present in
# the file as literal, greppable bytes — which is why a byte scan is sound here
# and does not need a CBOR parser. It is container-agnostic for free.
#
# c2patool is strictly better when available (it validates the signature chain
# and resolves the manifest we would otherwise only pattern-match), so use it
# when it happens to be installed. It is not pinned in mise.toml on purpose: the
# byte scan is the contract, and requiring a Rust binary to run `make test`
# would buy accuracy this check does not depend on.

# Which IPTC digitalSourceType values mean "a model made this".
#
# Checked against the live vocabulary rather than from memory — all 20 terms,
# with definitions, come back as JSON from:
#
#   curl 'https://cv.iptc.org/newscodes/digitalsourcetype/?format=json'
#
# Four of them implicate a generative model, and they do NOT share a suffix:
#
#   trainedAlgorithmicMedia                "Created using Generative AI"
#   compositeWithTrainedAlgorithmicMedia   "Edited using Generative AI" (inpaint/outpaint)
#   compositeSynthetic                     "Composite ... at least one of which is Generative AI"
#   algorithmicMedia                       "Pure algorithmic media" — no training data
#
# Hence two alternatives, not one. The suffix match carries the first, second
# and fourth, and keeps covering any future "...AlgorithmicMedia" term the
# vocabulary grows; compositeSynthetic has to be named outright.
#
# compositeSynthetic is not a new term — it has existed since 2022 and was
# simply missed when this check was first written, so a GenAI-composited image
# shipped clean. That is the whole argument for reading the vocabulary instead
# of pattern-matching what looks like a family.
#
# Deliberately NOT matched, each for its own reason:
#
#   algorithmicallyEnhanced   "sharpening or applying noise reduction" — an
#                             algorithm touched a real capture; no AI authorship.
#   composite                 "any of which may or may not be generative AI" —
#                             ambiguous by definition, so it cannot fail a build.
#   humanEdits                non-generative tools, by a human.
#   digitalCreation           "created by a human using non-generative tools".
#   dataDrivenMedia           "via human programming or creativity" — a chart.
#   compositeCapture          all elements are captures of real life.
#
# algorithmicMedia is the one judgement call: a fractal or a formula-drawn
# figure is machine-made but not AI-generated. It stays in because the site's
# images are photographed, screenshotted or drawn, and because an image like
# that reaches us as a bare PNG with no manifest at all — so it never gets as
# far as this pattern.
AI_SOURCE_TYPE_RE='algorithmicmedia|compositesynthetic'

# Generative tools that sign their output, for the case where a manifest names
# the generator but carries no digitalSourceType assertion. Kept narrow and
# explicit: a general-purpose editor in a provenance chain (Photoshop, Capture
# One, Lightroom) says nothing about how the pixels originated, so listing one
# here would flag every retouched conference photo.
#
# "claude" on its own is deliberately absent and must stay absent — it is a
# common given name, so a photo credited to a Claude would be flagged for the
# author's name rather than for anything about the image. The vendor-specific
# spellings below are the ones that actually appear in a claim generator.
#
# Matching these needs a boundary rule, and both obvious rules are wrong.
#
# Unanchored, a token matches anything containing it. Three did: `imagen` hit
# `aux:ImageNumber`, a STANDARD XMP field, so signed camera captures failed the
# gate; `anthropic` hit "philanthropic"; `sora` hit a credit line like "Sora
# Tanaka". (`sora` is gone for good — a bare given name cannot be rescued by
# any boundary rule. `openai` covers that vendor instead.)
#
# \b-anchored, the token misses the case that matters most. A CBOR text string
# is framed by a header byte 0x60+length, which for every length 1..23 lands on
# a lowercase letter: "OpenAI" (6) is preceded by 0x66, the letter 'f', so the
# bytes read `fOpenAI` and a left \b never matches. Anchoring alone therefore
# traded a confirmed false-positive class for a confirmed false-negative one,
# silently, because the fixtures in this suite wrote NUL separators instead of
# real CBOR framing and so passed either way.
#
# What discriminates is the header byte's VALUE. A CBOR string of length L is
# preceded by chr(0x60+L); an ordinary word is not, except by coincidence:
#
#   fOpenAI         'f' == chr(0x60+6),  len("OpenAI") == 6     → generator
#   philanthropic   'l' != chr(0x60+9),  len("anthropic") == 9  → ordinary word
#
# So a match counts when its right side is a non-alphanumeric AND its left side
# is either a non-alphanumeric or exactly that header byte. matches_generator
# below implements it.
#
# Even then this tier stays the weak one — `firefly` still matches a caption
# about insects — which is why it reports ai:tool rather than ai:source and why
# the allowlist exists.
AI_GENERATOR_TOKENS='dalle|dall-e|midjourney|stable diffusion|stablediffusion|firefly|imagen|gpt-image|anthropic|claude.ai|openai|flux.1|ideogram'

# matches_generator <text> — exit 0 if a generative tool name appears as a whole
# word or as a complete CBOR text string. Tokens are matched literally, so
# punctuation inside them (dall-e, flux.1, claude.ai) needs no escaping.
matches_generator() {
  awk -v toks="$AI_GENERATOR_TOKENS" '
    BEGIN { n = split(toks, T, "|"); found = 0 }
    {
      line = tolower($0)
      for (i = 1; i <= n; i++) {
        t = tolower(T[i]); L = length(t); off = 0
        while ((q = index(substr(line, off + 1), t)) > 0) {
          s = off + q; off = s
          # Right side must not continue a longer word: this is what keeps
          # aux:ImageNumber from reading as Imagen.
          if (substr(line, s + L, 1) ~ /[a-z0-9]/) continue
          if (s == 1) { found = 1; exit }
          lc = substr(line, s - 1, 1)
          if (lc !~ /[a-z0-9]/) { found = 1; exit }
          if (L <= 23 && lc == sprintf("%c", 96 + L)) { found = 1; exit }
        }
      }
    }
    END { exit(found ? 0 : 1) }
  ' <<<"$1"
}

# has_c2pa_manifest <file> — a JUMBF/C2PA manifest store is present.
#
# Both markers must appear: "jumd" alone is a generic JUMBF description box and
# shows up in unrelated metadata, while the "c2pa" label is what makes the box
# tree a Content Credentials manifest store.
# LC_ALL=C throughout: every read here is byte-oriented. In a UTF-8 locale a
# BSD/macOS tr or grep can reject arbitrary image bytes as an illegal multibyte
# sequence, and because the failure was swallowed it turned a marked image into
# a "signed" verdict — a fail-open on the maintainer's own laptop. GNU
# coreutils does not have the problem (verified), but the C locale is both the
# correct thing to ask for and free.
has_c2pa_manifest() { # <file>
  LC_ALL=C grep -aq 'jumd' "$1" 2>/dev/null && LC_ALL=C grep -aq 'c2pa' "$1" 2>/dev/null
}

# classify_image <file> — print a verdict token and return 0.
#
#   clean      no C2PA manifest at all
#   signed     manifest present, nothing indicating machine generation
#   ai:source  manifest asserts a machine-generated digitalSourceType
#   ai:tool    manifest names a known generative tool
#
# ai:source outranks ai:tool, and both fail. The distinction only shapes the
# message: "this image says it was generated" reads differently from "a
# generative tool appears in this image's history".
classify_image() { # <file>
  local file="$1" text=""

  if [ -n "$(command -v "$C2PATOOL_CMD" 2>/dev/null || true)" ]; then
    # c2patool exits non-zero for an asset with no manifest, which is a normal
    # outcome here rather than an error, so a failure falls through to the byte
    # scan instead of aborting the run.
    text="$("$C2PATOOL_CMD" "$file" 2>/dev/null || true)"
  fi

  # No c2patool, or it told us nothing: read the bytes. `strings` is not
  # guaranteed present (binutils is absent from slim images), so pull printable
  # runs out with tr, which is in POSIX. -cs collapses each run of
  # non-printables into one newline, so every embedded string lands on its own
  # line the way strings(1) would emit it.
  if [ -z "$text" ]; then
    if ! has_c2pa_manifest "$file"; then
      echo clean
      return 0
    fi
    # The 0xC2 0xB7 bytes of a U+00B7 middle dot are deleted before the
    # printable-run split, because they are not printable: without this
    # "DALL·E" arrives as "DALL" and "E" on separate lines and no spelling of
    # the token can match it. The result only ever feeds pattern matching, so
    # merging a few neighbouring strings costs nothing.
    text="$(LC_ALL=C tr -d '\302\267' <"$file" 2>/dev/null \
      | LC_ALL=C tr -cs '[:print:]' '\n' 2>/dev/null || true)"
  fi

  # Herestrings, not `printf … | grep -q`. Under `set -o pipefail` a grep -q
  # that matches early can close the pipe before printf has finished writing;
  # printf then dies of SIGPIPE, the pipeline reports its status, and a
  # positive match reads as no match. That is a fail-open whose likelihood
  # grows with file size. It did not reproduce on GNU grep here — grep -q
  # drained 20 MB rather than exiting early — but a herestring removes the
  # pipeline, and with it the whole class, at no cost.
  if LC_ALL=C grep -qiE "$AI_SOURCE_TYPE_RE" <<<"$text"; then
    echo ai:source
    return 0
  fi

  # Generator-name match, which is a weaker signal than the one above and is
  # treated as such: it says a generative tool's name appears somewhere in a
  # file that also carries a C2PA manifest, not that a specific manifest field
  # holds it. Field-accurate scoping is not available to a byte scan — CBOR puts
  # its string-length prefixes in the printable range, so a key and its value
  # cannot be reliably told apart from a neighbouring pair. The manifest
  # precondition in has_c2pa_manifest is what keeps this from firing on ordinary
  # files, and the allowlist is the remedy when it fires anyway.
  if matches_generator "$text"; then
    echo ai:tool
    return 0
  fi

  echo signed
}

# ── Image check ───────────────────────────────────────────────────────────────

IMAGE_TOTAL=0
IMAGE_SIGNED=0
IMAGE_ALLOWED=0
IMAGE_BAD=()

check_images() {
  local dirs=() d
  for d in $AI_PROV_SCAN_DIRS; do
    [ -d "${AI_PROV_ROOT}/${d}" ] && dirs+=("${AI_PROV_ROOT}/${d}")
  done
  [ ${#dirs[@]} -eq 0 ] && return 0

  local file rel verdict
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    rel="${file#"${AI_PROV_ROOT}"/}"
    IMAGE_TOTAL=$((IMAGE_TOTAL + 1))

    verdict="$(classify_image "$file")"
    case "$verdict" in
      clean) ;;
      signed) IMAGE_SIGNED=$((IMAGE_SIGNED + 1)) ;;
      ai:*)
        if is_allowed "$rel"; then
          IMAGE_ALLOWED=$((IMAGE_ALLOWED + 1))
        else
          IMAGE_BAD+=("${verdict}"$'\t'"${rel}")
        fi
        ;;
    esac
  done < <(find "${dirs[@]}" -type f \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \
    -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.avif' -o -iname '*.tif' \
    -o -iname '*.tiff' \) 2>/dev/null | sort)
}

# ── Text check ────────────────────────────────────────────────────────────────
#
# Runs only when WATERMARK_DETECT_CMD is set. The seam is a command rather than
# a baked-in HTTP call because no vendor has published a detection API shape to
# code against: Anthropic's is in private preview with no documented endpoint,
# and SynthID's open-source detector needs the generating key, which only the
# generating vendor holds. A command contract lets whatever ships later be
# plugged in without touching this script.
#
# A watermark hit is NOT automatically a failure. Claude legitimately drafts
# content here (.claude/skills/blogmentation, the-unwind, /capture), so the
# rule is disclosure, not abstinence: a post that declares `aiAssisted` in its
# frontmatter passes with its hit recorded. An undeclared one fails.

TEXT_TOTAL=0
TEXT_DISCLOSED=0
TEXT_BAD=()
TEXT_ERRORS=()

check_text() {
  [ -n "$WATERMARK_DETECT_CMD" ] || return 0

  local dirs=() d
  for d in $AI_PROV_TEXT_DIRS; do
    [ -d "${AI_PROV_ROOT}/${d}" ] && dirs+=("${AI_PROV_ROOT}/${d}")
  done
  [ ${#dirs[@]} -eq 0 ] && return 0

  local file rel rc
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    rel="${file#"${AI_PROV_ROOT}"/}"

    # Drafts are not published, so they are not this gate's business yet.
    # fm_get hands back the whole value including any trailing YAML comment, so
    # `draft: true # work in progress` arrived as "true # work in progress" and
    # compared unequal — gating a page Hugo never publishes. Compare the first
    # whitespace-delimited word instead. Done here rather than in fm_get, which
    # cannot strip a "#" that belongs inside a quoted string.
    local draft_val
    draft_val="$(fm_get "$file" draft)"
    [ "${draft_val%%[[:space:]]*}" = "true" ] && continue

    TEXT_TOTAL=$((TEXT_TOTAL + 1))

    set +e
    "$WATERMARK_DETECT_CMD" "$file" >/dev/null 2>&1
    rc=$?
    set -e

    case "$rc" in
      0) ;;
      10)
        # Presence of the key is not disclosure. fm_has only greps for
        # "^aiAssisted:", so `aiAssisted: false`, `aiAssisted: []` and a bare
        # `aiAssisted:` with nothing under it all passed a watermarked post —
        # the three spellings someone reaches for to make a gate shut up.
        # fm_list returns the non-empty items of the documented block list, but
        # "non-empty" is not the same as "says something": `- null`, `- ~` and
        # `- # draft` are all null YAML items that survive it as literal text.
        # Require one item that is not a null spelling and not a bare comment.
        if [ -n "$(fm_list "$file" aiAssisted \
          | grep -vxE '[[:space:]]*(null|Null|NULL|~)[[:space:]]*' \
          | grep -vE '^[[:space:]]*#' || true)" ]; then
          TEXT_DISCLOSED=$((TEXT_DISCLOSED + 1))
        else
          TEXT_BAD+=("$rel")
        fi
        ;;
      *) TEXT_ERRORS+=("${rel}"$'\t'"exit ${rc}") ;;
    esac
    # _index.md is NOT excluded. Section index files carry published prose —
    # content/notes/_index.md and the newsletter index are both rendered by
    # layouts/_default/list.html — so skipping them left real pages ungated.
    # Caveat for whoever enables a detector: content/notes/_index.md is
    # rewritten daily by main.yml from an RSS feed, so a detector that fires on
    # it will fail that automation's PR, not a human's.
  done < <(find "${dirs[@]}" -type f -name '*.md' 2>/dev/null | sort)
}

# ── Run ───────────────────────────────────────────────────────────────────────

load_allowlist
check_images
check_text

STATUS=0

if [ ${#IMAGE_BAD[@]} -gt 0 ]; then
  STATUS=1
  echo "FAIL: ${#IMAGE_BAD[@]} of ${IMAGE_TOTAL} image(s) carry AI-generation provenance and are not disclosed" >&2
  echo "" >&2
  printf '%s\n' "${IMAGE_BAD[@]}" \
    | head -n "$AI_PROV_MAX_REPORT" \
    | awk -F'\t' '{
        what = ($1 == "ai:source") \
          ? "declares a machine-generated digitalSourceType" \
          : "names a generative AI tool in its provenance chain"
        printf "  %s\n      %s\n", $2, what
      }' >&2
  if [ ${#IMAGE_BAD[@]} -gt "$AI_PROV_MAX_REPORT" ]; then
    echo "  … and $((${#IMAGE_BAD[@]} - AI_PROV_MAX_REPORT)) more" >&2
  fi
  echo "" >&2
  echo "If the image is meant to be here, say so: add its path to" >&2
  echo "${AI_PROV_ALLOWLIST#"${REPO_ROOT}"/} with a comment naming what generated it." >&2
  echo "If it is not, replace it with one you made or shot yourself." >&2
fi

if [ ${#TEXT_ERRORS[@]} -gt 0 ]; then
  STATUS=1
  echo "" >&2
  echo "FAIL: the watermark detector errored on ${#TEXT_ERRORS[@]} file(s)" >&2
  printf '  %s\n' "${TEXT_ERRORS[@]}" >&2
  echo "" >&2
  echo "WATERMARK_DETECT_CMD must exit 0 (clean), 10 (watermark found), and" >&2
  echo "nothing else. An unexpected exit is treated as a broken gate, not a pass." >&2
fi

if [ ${#TEXT_BAD[@]} -gt 0 ]; then
  STATUS=1
  echo "" >&2
  echo "FAIL: ${#TEXT_BAD[@]} published file(s) carry an AI text watermark without disclosure" >&2
  printf '  %s\n' "${TEXT_BAD[@]}" >&2
  echo "" >&2
  echo "Either rewrite it in your own words, or disclose the assistance by adding" >&2
  echo "to that post's frontmatter:" >&2
  echo "" >&2
  echo "  aiAssisted:" >&2
  echo "    - draft" >&2
fi

[ "$STATUS" -eq 0 ] || exit 1

echo "OK: ${IMAGE_TOTAL} image(s) scanned for C2PA AI-generation markers, none undisclosed" \
  "(${IMAGE_SIGNED} signed but not AI-generated, ${IMAGE_ALLOWED} allowlisted)"

if [ -n "$WATERMARK_DETECT_CMD" ]; then
  echo "OK: ${TEXT_TOTAL} published file(s) checked for text watermarks" \
    "(${TEXT_DISCLOSED} disclosed via aiAssisted)"
else
  echo "SKIP: text watermark check — WATERMARK_DETECT_CMD is unset." \
    "See docs/ai-provenance.md."
fi
