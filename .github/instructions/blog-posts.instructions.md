---
applyTo: "content/posts/**/*.md,content/talks/**/*.md"
---

# Blog posts and talks

These files are the prose of Kemal Akkoyun's blog: posts in `content/posts/`
and talk pages in `content/talks/`. Review them for readability and voice.
This file is self-contained on purpose; it repeats what you need from
`docs/readability.md` and `REVIEW.md`, so you never have to open them.

If you are writing or editing a post rather than reviewing one, apply the same
checks to your own draft and run `make readability` before you finish.

## Readability checklist

The blog is written for readers with ADHD, which in practice means for
everyone reading on a phone between two other things. A blocking CI gate,
`scripts/check-readability.sh`, counts the part that can be counted, on
`content/posts/*.md`. Talks are not gated; use the same numbers as guidance
there. A word is a whitespace-separated token with at least one letter or
digit.

| ID | Rule | Default threshold | Level |
| --- | --- | --- | --- |
| RD001 | Paragraph length; list items don't count, blockquotes and admonitions do | warning above `READABILITY_PARA_WARN=90` words, error above `READABILITY_PARA_ERROR=150` | warning, error |
| RD002 | Section length between `#` to `####` headings or `---` breaks | warning above `READABILITY_SECTION_WARN=350` words, error above `READABILITY_SECTION_ERROR=600` | warning, error |
| RD003 | A `tldr` front matter list on long posts | a body of at least `READABILITY_TLDR_WORDS=1000` words with no `tldr` | error |
| RD004 | A table of contents on long multi-section posts | at least `READABILITY_TOC_WORDS=1500` words and `READABILITY_TOC_HEADINGS=3` headings without `showToc: true` | warning |
| RD005 | Sparing emphasis | a bold or `==mark==` span over `READABILITY_EMPHASIS_WORDS=12` words, over `READABILITY_MARKS_PER_PARA=1` mark in a paragraph, or over `READABILITY_EMPHASIS_DENSITY=3` spans per hundred words | warning |
| RD000 | Baseline hygiene | a post listed in `scripts/readability-baseline.txt` with no error left, or a line naming a missing file | error |

Posts published before the standard are listed in
`scripts/readability-baseline.txt`, and their errors are reported as
warnings. A PR that fixes a listed post must delete its line from that file
in the same commit (RD000). A `<!-- readability-ignore RD001 -->` comment on
the line before a block suppresses a rule for that block; it should come with
a reason the reviewer can see.

## What the gate cannot check

These need judgment, and they are where a review adds the most:

- The point comes first. The first sentence of a paragraph says what the
  paragraph is for, and the first paragraph of a section says what the section
  delivers. Someone who reads only first sentences should still get the
  argument.
- Headings signpost. A heading says what the section delivers ("Why the cache
  misses", not "Background"), in the author's voice. A reader who lost their
  place finds it again from the headings alone.
- One idea per paragraph. When a paragraph changes subject halfway, it should
  split there, and the new paragraph should open with its own point.
- A `==mark==` is the marker (drawn as a highlighter stroke). It sits on the
  one keyword or sentence of its paragraph worth remembering, never more
  than one per paragraph, and most sections need none or one. A section
  where every paragraph carries a mark is a finding. Bold is for terms the
  reader must not miss, not for decoration.
- Italic is not a marker: it is for stress on an ordinary word, titles of
  works, quotations, editorial notes and variables. An italic phrase that is
  really a takeaway should be a marker; a quotation or a title in a marker
  is a finding.
- Every `tldr` item is a takeaway the body delivers. A teaser, a table of
  contents or a claim the body never makes is a finding.
- Lists hold steps, options and checklists. A story stays in prose: chopping a
  narrative into bullets removes the "because" and "so" that carry it, and a
  run of `**Term**: explanation` bullets reads as machine-written.

Chunking serves the story; it never replaces it. The voice guide says story
beats completeness, and the readability standard says chunk and emphasise
sparingly. They don't conflict: a heading is a signpost in the author's voice,
a paragraph break follows a turn in the story, and a post must never become a
listicle.

## Voice

The target tone is clear, explanatory, fun, whimsical, honest and open. The
author takes the technical material seriously and does not take themselves
seriously. First person, contractions, humour, asides, the odd emoji and
honest hedging ("I'm not sure", "this is a proof of concept") are all on-tone.

Hard-banned vocabulary; flag every occurrence in prose:
`delve`, `tapestry`, `rich tapestry`, `leverage`, `utilize`, `seamless`,
`paradigm`, `ecosystem`, `unleash`, `unlock the power`,
`navigate the landscape`, `the landscape of`,
`in today's fast-paced/digital/world/ever-evolving`, `it's important to note`,
`it's worth noting`, `dive deep`, `deep dive into`, `comprehensive guide`,
`comprehensive overview`, `game-changer`, `game-changing`, `revolutionize`,
`revolutionary`, `cutting-edge`, `state-of-the-art`, `bleeding-edge`,
`harness` (as verb), `embark`, `embark on a journey`, `realm of`, `foster` (in
the metaphorical sense), `the world of`, `nuanced`, `multifaceted`, `synergy`,
`synergistic`, `holistic approach`, `meticulous`, `elevate` (as in "elevate
your X"), `groundbreaking`, `testament to`, `vibrant`.

Formulaic openers; flag them at the start of a paragraph: "In this
post/article/guide, we'll ...", "Let's dive into ..." or "Let's explore ...",
"It's worth/important noting/to note that ...", "At its core, ...", "In
conclusion, ...", "In summary, ...", "To summarize, ...", "As we (can see /
have seen), ...", "Without further ado, ...", "Buckle up, ...", "Imagine a
world/scenario where ...", "Picture this: ...".

Worth a second look when they cluster, not when they appear once: em-dash
asides, "it's not X, it's Y" contrasts, three parallel clauses in a row.

## How to review

- Leave at most about five comments. Banned vocabulary and formulaic openers
  first, then the judgment checks above, then clusters of the patterns in the
  voice section.
- Phrase each comment as a suggestion with a concrete rewrite, as a suggestion
  block when the fix fits on a line or two.
- Keep the author's voice. Suggest the smallest change that fixes the problem,
  and never rewrite a passage into your own style.
- Don't flag the grandfathered mixed-case tags (`eBPF`, `JVM`, `nodeJS`).
- Don't repeat what the readability gate already reports, and never for a post
  in `scripts/readability-baseline.txt`: CI lists those findings already.
  Comment on what the gate cannot count.
- Never suggest bionic reading, justified text, auto-hyphenation or bolding
  whole sentences, and never suggest turning a narrative into bullets.
- The review is advisory. Don't request changes.

## What not to review

- Code blocks and inline code.
- Front matter values, shortcode arguments and link targets. The one
  exception: whether the `tldr` items match what the body delivers.
