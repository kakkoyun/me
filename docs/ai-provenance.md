# AI provenance checks

`scripts/check-ai-provenance.sh` blocks undisclosed AI-generated content from
merging. It runs in `make test`, which `lint.yml` runs on every pull request, and
on its own via `make provenance`.

This document is mostly about what the check *cannot* do, because that shaped
everything about what it does.

## The short version

| | Signal | Detectable from CI? | Status here |
|---|---|---|---|
| Images | C2PA Content Credentials | Yes — cryptographic, offline, no key | **Enforced** |
| Text | Statistical watermark (SynthID-style) | No — needs the vendor's key | Dormant seam |
| Text | Heuristic classifier | Yes, for money | Deliberately not wired |

**Landscape last reviewed: 2026-11-30.** The text half turns on the claim that
nothing can read Claude's watermark from CI, so that claim has an expiry date.
Re-check three things and update this line: Anthropic's [watermark
explainer](https://www.anthropic.com/news/claude-text-watermark) and [help
centre article](https://support.claude.com/en/articles/16266773-how-claude-marks-ai-generated-content)
for whether detection has left private preview; whether a request/response
shape has been published anywhere; and the IPTC vocabulary (one `curl`, below)
for new `digitalSourceType` values. The last review moved the image half and
left the text half alone.

## Images: C2PA Content Credentials

Generative image tools sign their output. Claude, DALL·E, Imagen, Firefly and
others attach a [C2PA](https://c2pa.org/) manifest — a cryptographically signed
record of how the file came to exist — and mark it with an IPTC
`digitalSourceType` of `trainedAlgorithmicMedia`. That is a hard signal: no
model, no threshold, no probability. Either the manifest says a machine
generated the pixels or it does not.

The check scans image sources for that marker and fails on any hit that is not
allowlisted.

### Which values count

The vocabulary has 20 terms. Do not guess which ones matter — ask it:

```bash
curl 'https://cv.iptc.org/newscodes/digitalsourcetype/?format=json'
```

Four terms implicate a generative model, and they do **not** share a suffix:

| Value | IPTC's own definition |
| --- | --- |
| `trainedAlgorithmicMedia` | Created using Generative AI |
| `compositeWithTrainedAlgorithmicMedia` | Edited using Generative AI (inpaint/outpaint) |
| `compositeSynthetic` | Composite, at least one element of which is Generative AI |
| `algorithmicMedia` | Pure algorithmic media — no training data |

This check originally matched the suffix `algorithmicMedia` and claimed, in a
comment, that one pattern covered the family. It did not: `compositeSynthetic`
has been in the vocabulary since 2022, and a GenAI-composited image passed the
gate clean. The pattern is now `algorithmicmedia|compositesynthetic` — the
suffix match still earns its place by covering any future `…AlgorithmicMedia`
term, but the family was never the whole set.

Four terms are excluded on purpose, each for its own reason:

- `algorithmicallyEnhanced` — "sharpening or applying noise reduction". An
  algorithm touched a real capture; that is half the conference photos on the
  site.
- `composite` — "any of which **may or may not** be generative AI". Ambiguous
  by definition, so it cannot fail a build. Note it is a prefix of
  `compositeSynthetic`, which does fail.
- `humanEdits`, `digitalCreation`, `dataDrivenMedia`, `compositeCapture` —
  non-generative tools, a human, a chart, and real-life captures respectively.

`algorithmicMedia` is the one judgement call: a fractal or a formula-drawn
figure is machine-made but not AI-generated. It stays in, because the site's
images are photographed, screenshotted or drawn — and because an image like
that arrives as a bare PNG with no manifest, so it never reaches the pattern.

### How it reads the manifest

A C2PA manifest is CBOR inside a JUMBF box tree — an APP11 segment in JPEG, a
`caBX` chunk in PNG, a RIFF chunk in WebP. CBOR stores text strings verbatim
rather than compressed, so the assertion values sit in the file as literal,
greppable bytes. The check byte-scans for them, which needs no CBOR parser and
is container-agnostic for free.

If `c2patool` happens to be on `PATH`, the check prefers it and uses its output
instead, because it validates the signing chain rather than pattern-matching
bytes. It is **not** pinned in `mise.toml` on purpose: the byte scan is the
contract, and making `make test` depend on a Rust binary would buy accuracy the
check does not rest on. Install it if you want the stronger read:

```bash
cargo install c2patool     # or: brew install c2patool
```

C2PA 2.4 adds `crJSON`, a JSON serialization of Content Credentials aimed at
HTML and structured text. Image files still carry CBOR-in-JUMBF, so the byte
scan is unaffected — but it would not see a crJSON manifest, which is worth
knowing before pointing this check at anything that is not an image.

### Checking one file by hand

Anthropic runs a free [Claude Content
Checker](https://claude.com/check-content): drop a file in and it reports
whether it carries a Claude-issued Content Credential. That is the same C2PA
signal this gate reads, which is a useful confirmation that the image half of
this check is aimed at something real — Claude signs the files it generates.
It is a per-file web form, so it is no substitute for the gate, but it is the
quickest way to settle an argument about one image.

Note it reads **files**, not prose. It is not a text-watermark checker, and
nothing in it changes the picture below.

### The second, weaker signal: generator names

A manifest that carries no `digitalSourceType` can still name the tool that
made the file. The check matches a short list of generative vendors against the
manifest bytes and reports that as `ai:tool` — a weaker verdict than
`ai:source`, though both fail.

Matching them needs a boundary rule, and both obvious rules are wrong. The
reasoning is in the comment block above `AI_GENERATOR_TOKENS`, but the short
version is worth having here, because both failure modes shipped:

- **Unanchored**, a token matches any word containing it. `imagen` matched
  `aux:ImageNumber`, a standard XMP field, so signed camera captures failed the
  gate.
- **Word-anchored**, the token misses CBOR. A CBOR text string is framed by a
  header byte `0x60+length`, which for every length 1–23 is a lowercase
  letter — `OpenAI` arrives as `fOpenAI`, and a left word boundary never
  matches.

What discriminates is the header byte's *value*: `chr(0x60+len(token))` is the
frame, anything else is an ordinary word. `fOpenAI` passes that test;
`philanthropic` ('l' where `anthropic` would need 'i') does not.

Two things follow. A token that is also a common word or name cannot be saved
by any boundary rule — which is why `sora` is gone for good and `openai` covers
that vendor instead. And the tier stays heuristic regardless: `firefly` still
matches a caption about insects. That is what the allowlist is for.

### What the image half does not cover

Two gaps are real, known, and deliberately not closed in code. Both would need
a network fetch inside `make test`, and every other suite in `scripts/` is
offline and deterministic by design — a gate that reaches the network is a gate
that goes red on someone else's outage.

**Remote images are not scanned.** `responsive-image.html` fetches remote
covers and inline images at build time (YouTube thumbnails for talks, and
`content/posts/ice-and-fire.md` references images by URL). The traversal here
walks local directories only, so a generated image referenced by URL publishes
unchecked. In practice the remote set is YouTube thumbnails, but the limit is
the limit: if you want a remote image gated, download it into
`static/uploads/` and reference it locally.

**An external manifest reference reads as `clean`.** C2PA allows an asset to
carry a *pointer* to a manifest stored elsewhere rather than an embedded one
(`c2patool -r` produces this). Nothing matches in the byte scan, so the file is
reported as having no manifest at all — even if the manifest it points to
declares AI generation. Closing this means dereferencing the pointer, i.e. the
network again. Worth knowing before trusting a `clean` verdict on an asset from
an unfamiliar pipeline; `c2patool` on `PATH` is the local answer, since it
resolves the reference itself.

### Why source files, not the build

Hugo's image pipeline (`layouts/partials/functions/responsive-image.html`)
resizes everything into a WebP srcset, and that strips metadata. A C2PA manifest
in `static/uploads/` leaves no trace in `public/`. A check that scanned the build
output would pass everything and catch nothing, so this one runs on what is
committed.

### When it fires

In order of preference:

1. **Replace the image.** A generated illustration is decoration nobody made.
2. **Allowlist it,** if the generated image is the *subject* of the post rather
   than decoration for it — a write-up about a model's failure modes needs to
   show the failure. Add the path to `scripts/ai-provenance-allowlist.txt` with
   a comment naming what generated it and why it belongs.

## Text: why there is no detector here

Claude watermarks its text output. The technique biases word choice using a
cryptographic key, so the text reads identically but the sequence can be checked
against what the key would have produced. It is real, and it is unreadable from
here, for two independent reasons.

**Detection is key-gated, by construction.** A watermark detector needs the key
that generated the mark. Anthropic's [detection
API](https://www.anthropic.com/news/claude-text-watermark) is in private preview,
and [Anthropic's help
centre](https://support.claude.com/en/articles/16266773-how-claude-marks-ai-generated-content)
scopes it to "eligible organizations as required under EU law (such as
regulators, law enforcement, media, fact-checkers, independent researchers,
educational organizations, and EU civil society groups)", plus "select
enterprises that are similarly obligated". Access is by application form. A
personal blog does not qualify.

No endpoint, request shape, response shape, pricing or rate limit is published
anywhere — the documentation path for it 404s, and Anthropic describes the
capability in prose only ("one can assign a probability that the text was
generated by Claude"). Google's SynthID-Text is open source, but
[detection still requires the generating
configuration](https://ai.google.dev/responsible/docs/safeguards/synthid) — it
reads Google's output and nothing else. Google's public
[SynthID Detector](https://synthid.com) portal has no public API and does not
cover Claude. There is no cross-vendor key registry, so there is still no tool
at any price that reads Claude's text watermark from CI.

**It would be the wrong gate anyway.** Anthropic's own explainer says the
watermark is sparse exactly where this repo lives: "Detecting a watermark also
doesn't work well on small samples"; "sparser on factual passages"; on code,
"where an exact output is required … the watermark isn't applied"; and "a
complete rewrite where every word is replaced" removes it. That describes a
hand-edited technical blog post precisely. Anthropic also notes the mark "may
not reliably" survive a non-default `temperature`, `top_p` or `top_k` on several
model versions, and publishes no accuracy or false-positive figures at all.

And a positive result means only that Claude *may have been involved* — it
"cannot distinguish 'Claude wrote this' from 'Claude heavily edited this'" —
which in this repo is true by design: `.claude/skills/blogmentation`,
`the-unwind` and `/capture` all draft with Claude. A gate that fires on the
intended workflow is a gate that gets switched off.

So the check does not pretend. It delegates.

### The `WATERMARK_DETECT_CMD` seam

Set `WATERMARK_DETECT_CMD` to a command and the text half switches on. It is
called once per published markdown file:

```
$WATERMARK_DETECT_CMD <path-to-file>
```

and must exit:

| Exit | Meaning |
|---|---|
| `0` | no watermark found |
| `10` | watermark found |
| anything else | detector error — **fails the check** |

An unexpected exit code is a failure rather than a pass, because a broken
detector that reads as "clean" is worse than no detector at all.

This is a command rather than a baked-in HTTP call for the reason above: no
vendor has published a detection API shape to code against, so there is nothing
honest to hardcode. When access does land, the adapter is a few lines — read the
file, call the endpoint, map the verdict onto those exit codes — and nothing in
`check-ai-provenance.sh` changes.

The same seam takes any other detector, including a heuristic classifier, if you
decide you want one.

### Disclosure beats detection

A watermark hit is not automatically a failure. The rule is disclosure, not
abstinence: a post that declares `aiAssisted` in its frontmatter passes with its
hit recorded, and an undeclared one fails.

```yaml
aiAssisted:
  - draft
```

**The list must have at least one item** — presence of the key is not
disclosure. `aiAssisted: false`, `aiAssisted: []` and a bare `aiAssisted:` with
nothing under it all fail, because each is a way of naming the key to make the
gate stop complaining without saying anything. The items themselves are
free-form: `draft`, `research`, `images`, `translation`.

The key is declared as `widget: hidden` on all three CMS collections so Sveltia
does not drop it on save (see [sveltia-cms.md](sveltia-cms.md)). Drafts are
skipped entirely; the gate is about what publishes, and that includes section
index pages (`_index.md`), which carry real prose.

## Heuristic classifiers: deliberately not wired in

GPTZero, Originality.ai and Pangram classify text as AI-written without any
watermark. Their false-positive rates have genuinely improved — Pangram reports
~0.01% on long passages, and the independent numbers broadly agree.

They are still not wired in here, because the same research shows [~13% of AI
text goes undetected once it imitates a specific author's
voice](https://epoch.ai/data-insights/ai-detectors-false-negatives). Writing in
Kemal's voice is exactly what `.claude/skills/kemal-voice/SKILL.md` exists to do.
A paid merge gate whose blind spot is this repo's actual risk case is friction
without cover.

The prose pipeline already covers this ground better, and advisedly stays
advisory: [REVIEW.md](../REVIEW.md), the `kemal-voice` skill, Vale's `Slop`
rules, and `/prose-review`. Those catch AI-*flavoured* prose, which is the thing
worth catching, whoever typed it.

If you change your mind, point `WATERMARK_DETECT_CMD` at a classifier. The exit
contract is the same.

## Making it block

The check fails `make test`, which runs in the `lint.yml` workflow. The script
exiting 1 blocks nothing on its own while the job is advisory, so making it
blocking means adding a required status check to the `master` ruleset.

**The check to require is `Script tests`, not `lint`.** `lint.yml` is *named*
Lint but emits no check by that name — its jobs report as `ShellCheck`,
`actionlint`, `shfmt` and `Script tests` (`.github/workflows/lint.yml`), and
`Script tests` is the one that runs `make test`. Requiring `lint` would leave
every PR waiting on a status that never arrives.

**One prerequisite before enabling it.** The repo's automation PRs — the daily
notes update from `main.yml` and the promotion-ledger stamp — are opened with
`GITHUB_TOKEN`, and GitHub deliberately suppresses workflow events for
token-authored actions (`main.yml` documents this in the comment above its
PR step). No `pull_request` event means no `Script tests` run, which means a
required check that can never be satisfied: those PRs would sit unmergeable,
and a promotion could then succeed without recording its ledger. Arrange for
the check to run on them first — a scoped GitHub App token is the usual
answer — or exempt those branches in the ruleset.
