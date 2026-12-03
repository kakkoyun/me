#!/usr/bin/env bash
# Unit tests for scripts/check-ai-provenance.sh
#
# Self-contained and offline: each case builds an isolated tree of fixture files
# and points the checker at it. No network, no c2patool, no framework.
#
# The image fixtures are synthetic rather than real generated images, which is
# the right call and not a shortcut: the checker's contract is a byte scan for
# C2PA marker strings, so a fixture that contains those bytes exercises exactly
# the code path a real signed JPEG would. Committing a genuinely AI-generated
# image to prove the point would also mean committing an AI-generated image.
#
# The cases that matter most are the negative ones — a photographer named
# Claude, an algorithmicallyEnhanced denoise, a filename that says midjourney.
# A checker that blocks merges has to be right about what it lets through, or it
# gets switched off.
#
# Usage: bash scripts/test-check-ai-provenance.sh
set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/check-ai-provenance.sh"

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
  rm -rf "${TMP:?}/static" "${TMP:?}/content"
  mkdir -p "$TMP/static/uploads" "$TMP/content/posts"
  : >"$TMP/allowlist.txt"
}

# A C2PA manifest store, near enough. Both JUMBF markers the checker requires,
# plus whatever assertion strings the case is about.
write_signed_image() { # <name> <assertion-strings...>
  local file="$TMP/static/uploads/$1"
  shift
  {
    printf '\xff\xd8\xff\xe0JFIF'
    printf 'jumb\x00jumd'
    printf 'c2pa'
    local s
    for s in "$@"; do printf '\x00%s' "$s"; done
    printf '\x00\xff\xd9'
  } >"$file"
}

# No manifest at all: an ordinary photo.
write_plain_image() { # <name> <trailing-text>
  printf '\xff\xd8\xff\xe0JFIF%s\xff\xd9' "${2:-}" >"$TMP/static/uploads/$1"
}

write_post() { # <name> <frontmatter-body>
  printf -- '---\n%s\n---\n\nBody text.\n' "$2" >"$TMP/content/posts/$1"
}

# C2PATOOL_CMD is pointed at a name that cannot resolve, so the byte-scan path
# is what runs. Otherwise a machine that happens to have c2patool installed
# would silently test a different branch than CI does.
rc_of() {
  set +e
  env -u WATERMARK_DETECT_CMD \
    AI_PROV_ROOT="$TMP" \
    AI_PROV_SCAN_DIRS=static \
    AI_PROV_TEXT_DIRS=content \
    AI_PROV_ALLOWLIST="$TMP/allowlist.txt" \
    C2PATOOL_CMD=__no_such_c2patool__ \
    bash "$SCRIPT" >/dev/null 2>&1
  local r=$?
  set -e
  echo "$r"
}

echo "check-ai-provenance.sh"

# --- images that must pass ------------------------------------------------

reset
assert_rc "a tree with no images passes" 0 "$(rc_of)"

reset
write_plain_image clean.jpeg
assert_rc "an unsigned photo passes" 0 "$(rc_of)"

reset
write_signed_image camera.jpeg \
  'http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture' 'Leica M11'
assert_rc "a signed camera capture passes" 0 "$(rc_of)"

reset
write_signed_image denoised.jpeg \
  'http://cv.iptc.org/newscodes/digitalsourcetype/algorithmicallyEnhanced' \
  'Adobe Photoshop 26.0'
assert_rc "algorithmicallyEnhanced is not AI generation" 0 "$(rc_of)"

reset
write_signed_image credit.jpeg \
  'http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture' \
  'photographer: Claude Dubois'
assert_rc "a photo credited to a person named Claude passes" 0 "$(rc_of)"

# The vocabulary has several values that are machine-adjacent but carry no
# claim of generative authorship. Each of these is a separate term with its own
# definition, not a near-miss of a pattern — see the comment block in the
# checker for what each one means.
reset
write_signed_image edited.jpeg \
  'http://cv.iptc.org/newscodes/digitalsourcetype/humanEdits'
assert_rc "humanEdits is a human with non-generative tools" 0 "$(rc_of)"

reset
write_signed_image chart.png \
  'http://cv.iptc.org/newscodes/digitalsourcetype/dataDrivenMedia'
assert_rc "dataDrivenMedia is a chart, not generation" 0 "$(rc_of)"

reset
write_signed_image drawn.png \
  'http://cv.iptc.org/newscodes/digitalsourcetype/digitalCreation'
assert_rc "digitalCreation is a human using non-generative tools" 0 "$(rc_of)"

reset
write_signed_image shot.jpeg \
  'http://cv.iptc.org/newscodes/digitalsourcetype/compositeCapture'
assert_rc "compositeCapture is all real-life elements" 0 "$(rc_of)"

# "Mix or composite of several elements, any of which may or may not be
# generative AI" — the value cannot distinguish the two, so it must not fail a
# build. Note it shares a prefix with compositeSynthetic, which must fail.
reset
write_signed_image maybe.png \
  'http://cv.iptc.org/newscodes/digitalsourcetype/composite'
assert_rc "bare composite is ambiguous and does not fail" 0 "$(rc_of)"

reset
write_plain_image midjourney-talk-slide.png
assert_rc "an unsigned file whose NAME says midjourney passes" 0 "$(rc_of)"

# Unanchored generator tokens matched ordinary strings. aux:ImageNumber is a
# standard XMP field, so this case failed the gate on signed camera captures —
# the single worst false positive in the check.
reset
write_signed_image exif.jpeg \
  'http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture' \
  'aux:ImageNumber="12345"'
assert_rc "aux:ImageNumber does not read as Imagen" 0 "$(rc_of)"

reset
write_signed_image byline.jpeg \
  'http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture' \
  'photographer: Sora Tanaka'
assert_rc "a photo credited to a person named Sora passes" 0 "$(rc_of)"

reset
write_signed_image funder.jpeg \
  'http://cv.iptc.org/newscodes/digitalsourcetype/digitalCapture' \
  'Sponsored by a philanthropic foundation'
assert_rc "philanthropic does not read as anthropic" 0 "$(rc_of)"

# The anchoring must not cost real detections.
reset
write_signed_image imagen.png 'claim_generator' 'Imagen 3'
assert_rc "Imagen 3 as a generator still fails" 1 "$(rc_of)"

reset
write_signed_image openai.png 'claim_generator' 'OpenAI Sora'
assert_rc "OpenAI as a generator still fails" 1 "$(rc_of)"

# Real CBOR framing, which the NUL-separated fixtures above never exercised.
# A text string of length L is preceded by the header byte 0x60+L, a lowercase
# letter for every L in 1..23 — so the bytes read `fOpenAI`, and a left word
# boundary never matches. These are the cases that caught the gate letting a
# generator-only manifest through as `signed`.
write_cbor_image() { # <name> <string...>
  local file="$TMP/static/uploads/$1"
  shift
  {
    printf '\xff\xd8\xff\xe0JFIF'
    printf 'jumb\x00jumdc2pa'
    local s
    for s in "$@"; do
      # 0x60 + length: the CBOR text-string header for a short string.
      printf '%b' "$(printf '\\x%02x' $((0x60 + ${#s})))"
      printf '%s' "$s"
    done
    printf '\xff\xd9'
  } >"$file"
}

reset
write_cbor_image cbor-openai.jpeg 'claim_generator' 'OpenAI'
assert_rc "a CBOR-framed OpenAI generator fails (fOpenAI)" 1 "$(rc_of)"

reset
write_cbor_image cbor-mj.jpeg 'claim_generator' 'Midjourney'
assert_rc "a CBOR-framed Midjourney generator fails (jMidjourney)" 1 "$(rc_of)"

# The header byte's VALUE is what discriminates: "anthropic" would need chr(0x69)
# = 'i' in front of it, and philanthropic has 'l'. Same shape, opposite verdict.
reset
write_cbor_image cbor-phil.jpeg 'dc:description' 'Sponsored by a philanthropic foundation'
assert_rc "philanthropic inside a CBOR string still passes" 0 "$(rc_of)"

reset
write_cbor_image cbor-exif.jpeg 'aux:ImageNumber' '12345'
assert_rc "aux:ImageNumber inside a CBOR string still passes" 0 "$(rc_of)"

# The UTF-8 middle dot is not printable, so the byte scan used to split
# "DALL·E" across two lines and no spelling could match it.
reset
printf '\xff\xd8\xff\xe0JFIFjumb\x00jumdc2pa\x00claim_generator\x00DALL\xc2\xb7E 3\x00\xff\xd9' \
  >"$TMP/static/uploads/dall-middledot.jpeg"
assert_rc "DALL·E spelled with a middle dot fails" 1 "$(rc_of)"

# A marked image larger than a pipe buffer. This is the shape that made the
# old `printf | grep -q` pipeline a fail-open risk under pipefail.
reset
{
  printf '\xff\xd8\xff\xe0JFIF'
  printf 'jumb\x00jumdc2pa'
  printf '\x00http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia\x00'
  head -c 400000 /dev/zero | tr '\0' 'A'
  printf '\xff\xd9'
} >"$TMP/static/uploads/big-generated.jpeg"
assert_rc "a marked image far larger than a pipe buffer still fails" 1 "$(rc_of)"

reset
write_plain_image screenshot.png 'I generated this with DALL-E, said the post'
assert_rc "generator names in an unsigned file's bytes pass" 0 "$(rc_of)"

# --- images that must fail ------------------------------------------------

reset
write_signed_image generated.png \
  'http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia'
assert_rc "trainedAlgorithmicMedia fails" 1 "$(rc_of)"

reset
write_signed_image composite.png \
  'http://cv.iptc.org/newscodes/digitalsourcetype/compositeWithTrainedAlgorithmicMedia'
assert_rc "compositeWithTrainedAlgorithmicMedia fails" 1 "$(rc_of)"

reset
write_signed_image algo.png \
  'http://cv.iptc.org/newscodes/digitalsourcetype/algorithmicMedia'
assert_rc "algorithmicMedia fails" 1 "$(rc_of)"

# The regression this suite was missing. compositeSynthetic is the one
# generative value that does not end in "algorithmicMedia", so the original
# suffix-only pattern let a GenAI-composited image through.
reset
write_signed_image composited.png \
  'http://cv.iptc.org/newscodes/digitalsourcetype/compositeSynthetic'
assert_rc "compositeSynthetic fails (does not end in algorithmicMedia)" 1 "$(rc_of)"

reset
write_signed_image tool.png 'claim_generator' 'Midjourney v7'
assert_rc "a known generative tool in a signed image fails" 1 "$(rc_of)"

reset
write_signed_image firefly.png 'claim_generator_info' 'Adobe Firefly'
assert_rc "Adobe Firefly in a signed image fails" 1 "$(rc_of)"

# --- the allowlist --------------------------------------------------------

reset
write_signed_image wanted.png \
  'http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia'
printf '%s\n' '^static/uploads/wanted\.png$' >"$TMP/allowlist.txt"
assert_rc "an allowlisted AI image passes" 0 "$(rc_of)"

reset
write_signed_image other.png \
  'http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia'
printf '%s\n' '# just a comment' '' '^static/uploads/wanted\.png$' >"$TMP/allowlist.txt"
assert_rc "comments and blanks in the allowlist do not match everything" 1 "$(rc_of)"

# An editor that saves without a trailing newline used to lose the last
# pattern outright, so the image it excepted failed the gate anyway.
reset
write_signed_image wanted.png \
  'http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia'
printf '%s' '^static/uploads/wanted\.png$' >"$TMP/allowlist.txt"
assert_rc "an allowlist with no trailing newline still reads its last line" 0 "$(rc_of)"

# The committed allowlist is entirely comments, so a run that reads it must not
# mistake "no patterns" for a failure. `[ -n "$line" ] && arr+=(…)` as the last
# statement in the read loop returned 1 on the final blank line and set -e took
# the whole script down — silently, with exit 1 and no output.
reset
write_plain_image clean.jpeg
printf '%s\n' '# only comments here' '#' '' >"$TMP/allowlist.txt"
assert_rc "an all-comments allowlist does not fail the run" 0 "$(rc_of)"

# --- c2patool, when it is available ---------------------------------------
#
# The stub reports a generated asset for a file carrying none of the marker
# bytes, so a pass here can only come from the c2patool branch being taken.

reset
write_plain_image via-tool.png
cat >"$TMP/c2patool" <<'STUB'
#!/usr/bin/env bash
echo '{"digitalSourceType":"http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia"}'
STUB
chmod +x "$TMP/c2patool"
set +e
env -u WATERMARK_DETECT_CMD AI_PROV_ROOT="$TMP" \
  AI_PROV_SCAN_DIRS=static AI_PROV_TEXT_DIRS=content \
  AI_PROV_ALLOWLIST="$TMP/allowlist.txt" C2PATOOL_CMD="$TMP/c2patool" \
  bash "$SCRIPT" >/dev/null 2>&1
TOOL_RC=$?
set -e
assert_rc "c2patool's verdict is used when it is available" 1 "$TOOL_RC"

# --- the text watermark seam ----------------------------------------------

reset
write_post post.md 'title: "A Post"'
assert_rc "no WATERMARK_DETECT_CMD skips the text check" 0 "$(rc_of)"

# Detector contract: exit 0 clean, 10 watermarked, anything else is an error.
printf '#!/usr/bin/env bash\nexit 10\n' >"$TMP/detect-hit"
printf '#!/usr/bin/env bash\nexit 0\n' >"$TMP/detect-clean"
printf '#!/usr/bin/env bash\nexit 3\n' >"$TMP/detect-broken"
chmod +x "$TMP/detect-hit" "$TMP/detect-clean" "$TMP/detect-broken"

rc_with_detector() { # <detector> — set after env -u strips the inherited one
  set +e
  env -u WATERMARK_DETECT_CMD \
    AI_PROV_ROOT="$TMP" \
    AI_PROV_SCAN_DIRS=static AI_PROV_TEXT_DIRS=content \
    AI_PROV_ALLOWLIST="$TMP/allowlist.txt" C2PATOOL_CMD=__no_such_c2patool__ \
    WATERMARK_DETECT_CMD="$1" \
    bash "$SCRIPT" >/dev/null 2>&1
  local r=$?
  set -e
  echo "$r"
}

reset
write_post post.md 'title: "A Post"'
assert_rc "a clean detector passes" 0 "$(rc_with_detector "$TMP/detect-clean")"

reset
write_post post.md 'title: "A Post"'
assert_rc "an undisclosed watermark hit fails" 1 "$(rc_with_detector "$TMP/detect-hit")"

reset
write_post post.md 'title: "A Post"
aiAssisted:
  - draft'
assert_rc "a watermark hit disclosed via aiAssisted passes" 0 \
  "$(rc_with_detector "$TMP/detect-hit")"

reset
write_post post.md 'title: "A Post"
draft: true'
assert_rc "a draft is not gated" 0 "$(rc_with_detector "$TMP/detect-hit")"

# fm_get used to return the trailing comment along with the value, so this
# compared unequal to "true" and gated a page Hugo never publishes.
reset
write_post post.md 'title: "A Post"
draft: true # work in progress'
assert_rc "a draft with a trailing YAML comment is not gated" 0 \
  "$(rc_with_detector "$TMP/detect-hit")"

reset
write_post post.md 'title: "A Post"'
assert_rc "a detector that errors fails the check" 1 \
  "$(rc_with_detector "$TMP/detect-broken")"

# A nested `aiAssisted:` under some other key must not count as disclosure —
# the lookup anchors to column 0 precisely so this stays a failure.
reset
write_post post.md 'title: "A Post"
cover:
  aiAssisted: true'
assert_rc "a nested aiAssisted is not disclosure" 1 "$(rc_with_detector "$TMP/detect-hit")"

# Declaring the key without declaring anything is not disclosure either. These
# are the three spellings that let a watermarked post through when presence of
# the key was the whole test.
reset
write_post post.md 'title: "A Post"
aiAssisted: false'
assert_rc "aiAssisted: false is not disclosure" 1 "$(rc_with_detector "$TMP/detect-hit")"

reset
write_post post.md 'title: "A Post"
aiAssisted: []'
assert_rc "an empty inline aiAssisted list is not disclosure" 1 \
  "$(rc_with_detector "$TMP/detect-hit")"

reset
write_post post.md 'title: "A Post"
aiAssisted:
tags:
  - blog'
assert_rc "a bare aiAssisted key with no items is not disclosure" 1 \
  "$(rc_with_detector "$TMP/detect-hit")"

# Null YAML items survive fm_list as literal text, so "non-empty" was not the
# same as "says something".
reset
write_post post.md 'title: "A Post"
aiAssisted:
  - null'
assert_rc "an aiAssisted list of only null is not disclosure" 1 \
  "$(rc_with_detector "$TMP/detect-hit")"

reset
write_post post.md 'title: "A Post"
aiAssisted:
  - ~'
assert_rc "an aiAssisted list of only ~ is not disclosure" 1 \
  "$(rc_with_detector "$TMP/detect-hit")"

reset
write_post post.md 'title: "A Post"
aiAssisted:
  - # draft'
assert_rc "an aiAssisted item that is only a comment is not disclosure" 1 \
  "$(rc_with_detector "$TMP/detect-hit")"

# The frontmatter example in CLAUDE.md annotates every key inline. A post
# copied from it must still parse as a disclosure.
reset
write_post post.md 'title: "A Post"
aiAssisted:                   # optional; disclose AI involvement
  - draft'
assert_rc "a trailing comment on the aiAssisted key does not break disclosure" 0 \
  "$(rc_with_detector "$TMP/detect-hit")"

# Section index files carry published prose, so the detector has to see them.
reset
printf -- '---\ntitle: "Notes"\n---\n\nBody text.\n' >"$TMP/content/posts/_index.md"
assert_rc "_index.md is gated like any other published page" 1 \
  "$(rc_with_detector "$TMP/detect-hit")"

reset
printf -- '---\ntitle: "Notes"\naiAssisted:\n  - draft\n---\n\nBody.\n' \
  >"$TMP/content/posts/_index.md"
assert_rc "a disclosed _index.md passes" 0 "$(rc_with_detector "$TMP/detect-hit")"

# --- summary --------------------------------------------------------------

echo ""
echo "  $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
