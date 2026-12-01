# Writing for ADHD readers

This is the readability standard for posts on this site. It is written for
readers with ADHD, which in practice means it is written for everyone who
reads on a phone between two other things. The parts a machine can measure
are enforced by `scripts/check-readability.sh`; the rest is for the writer
and the reviewer.

It sits next to the voice guide, not on top of it. [REVIEW.md](../REVIEW.md)
and the `kemal-voice` skill say how a post should sound and how its story is
built. This page says how a post should be shaped so a distractible reader
can find the point, keep their place, and come back after a tab switch.

## Principles

1. **Front-load the point.** The first sentence of a paragraph says what the
   paragraph is for. The first paragraph of a section says what the section
   delivers. A reader who skims first sentences should still get the argument.
2. **One idea per paragraph.** When a paragraph changes subject halfway, split
   it there. Short paragraphs are not shallow ones: the depth lives in the
   sequence.
3. **Chunk with headings that say something.** A heading is a signpost, so
   "Why the cache misses" beats "Background". A reader who lost their place
   should be able to find it again by scanning headings alone.
4. **Use lists for sequences and sets.** Steps, options and checklists belong
   in lists. A story does not: turning a narrative into bullets strips out
   the "because" and "so" that carry it, and long runs of `**Term**:` bullets
   read as machine-written (see REVIEW.md).
5. **Emphasise sparingly.** Mark the one load-bearing phrase in a paragraph
   with `==mark==`, not the whole sentence. Bold is for terms the reader must
   not miss. If everything is highlighted, nothing is.
6. **Give long posts a TL;DR.** A `tldr` list of one to five one-line
   takeaways in the frontmatter, rendered at the top of the post. It is a
   promise of what the post delivers, not a teaser.
7. **Give long multi-section posts a table of contents.** `showToc: true`
   turns the headings into a map the reader can jump around in.

## Rules

The gate enforces the parts of the principles above that can be counted.
Thresholds are words, counted as whitespace-separated tokens with at least one
letter or digit. Every threshold can be overridden with the environment
variable shown, and `bash scripts/check-readability.sh --print-config` prints
the effective values. The test suite fails if this table and `--print-config`
disagree, so the table is the documentation of the defaults, not a copy of it.

| ID | Rule | Default threshold | Level | How to fix |
| --- | --- | --- | --- | --- |
| RD001 | Paragraph length. Lists are not paragraphs; blockquotes and admonitions are. | warning above `READABILITY_PARA_WARN=90`, error above `READABILITY_PARA_ERROR=150` | warning, error | Split where the idea changes and put the point first. A run of parallel items is a list. |
| RD002 | Section length: words between section breaks (`#` to `####` headings, or `---`). The text before the first break is a section too. | warning above `READABILITY_SECTION_WARN=350`, error above `READABILITY_SECTION_ERROR=600` | warning, error | Add a heading that says what the next part is about, or a `---` break at a change of scene. |
| RD003 | TL;DR required on long posts. | body of at least `READABILITY_TLDR_WORDS=1000` words with no `tldr` list | error | Add `tldr:` with one to five one-line takeaways to the frontmatter. |
| RD004 | Table of contents suggested on long multi-section posts. | body of at least `READABILITY_TOC_WORDS=1500` words and at least `READABILITY_TOC_HEADINGS=3` `##` to `####` headings, without `showToc: true` | warning | Add `showToc: true` to the frontmatter. |
| RD005 | Emphasis: a bold or `==mark==` span that is too long, too many marks in one paragraph, or too many spans in the post. | span over `READABILITY_EMPHASIS_WORDS=12` words; over `READABILITY_MARKS_PER_PARA=1` marks per paragraph; over `READABILITY_EMPHASIS_DENSITY=3` spans per 100 words | warning | Highlight the phrase that carries the paragraph and drop the rest. |
| RD000 | Baseline hygiene: a baselined post with no error left, or a baseline line for a file that does not exist. | none | error | Delete the line from `scripts/readability-baseline.txt`. |

The defaults were calibrated on the 27 posts in `content/posts/` in November
2026. Ninety-five percent of their paragraphs are 86 words or shorter and the
longest is 176, so a warning marks an outlier and an error marks a real wall
of text rather than the author's normal paragraph. Sections follow the same
logic: 95% are 356 words or shorter, and only two run past 600.

Sentence length is advisory only. Vale's `Readability.SentenceLength` rule
suggests splitting sentences over 40 words; it never fails a build.

## How the gate works

**Scope.** `make readability` checks every `content/posts/*.md` except
`_index.md`. Talks, notes and standalone pages are out of scope. Prose means
paragraphs, list items and blockquote text, including the words inside inline
`sidenote` and `tooltip` shortcodes, because a reader reads them. Frontmatter,
code (fenced, indented, or inside a `highlight` shortcode), HTML comments, raw
HTML blocks, tables (with or without outer pipes, at the top level or inside a
list item), image-only lines, lines that are only a shortcode, and link
reference definitions are skipped. Blocks are found the way CommonMark finds
them: a paragraph that merely opens with an inline tag such as `<abbr>` is
prose, and indentation counts from the enclosing list item or blockquote.
For `RD003`, a `tldr` counts when it renders at least one item: blank, null
and non-string items do not count, and a single string counts as one. Each
finding is reported at the first line of the block it is about, or at line 1
for a whole-post rule:

```text
content/posts/example.md:42: error RD001 paragraph is 180 words; the limit is 150 (split it ...)
```

**Baseline.** Posts published before this standard are listed in
`scripts/readability-baseline.txt`. Their errors are reported as warnings
tagged `[baselined]`, so the backlog is visible without blocking unrelated
work. A post that is not listed, which includes every new post, has its
errors enforced.

**Ratchet.** The baseline only shrinks. When a listed post has no error left,
the check fails with `RD000` until its line is deleted, so a fixed post cannot
slip back. A line naming a file that does not exist fails the same way. When
the checker is given explicit files, only those files are ratcheted; the
missing-file check runs on the full scan.

**Suppression.** A comment line applies to the next block:

```markdown
<!-- readability-ignore RD001 -->
This one paragraph is long on purpose, and the reviewer can see why.
```

Several IDs can share one comment. Before a heading, the comment covers that
heading's section (`RD002`). Before the first block of the body, it also
covers the whole-post rules (`RD003`, `RD004` and the density part of
`RD005`). A suppression is a visible decision in the diff; prefer fixing the
text.

**Running it.**

```console
$ make readability                                        # the full scan, as CI runs it
$ bash scripts/check-readability.sh content/posts/x.md    # one post
$ READABILITY_TRACE=1 bash scripts/check-readability.sh content/posts/x.md   # every block's word count
```

A relative path is read from `READABILITY_ROOT`, which defaults to the
repository root, never from the current directory; an absolute path is used
as given.

**CI.** `.github/workflows/readability.yml` runs the full scan on pull
requests and pushes to `master` that touch posts or the gate itself. It is
blocking, unlike the Vale and Claude prose reviews: those judge style, where
a false positive is common and a human should decide, while this gate counts
words, and a post that fails it fails for a reason anyone can verify. Findings
for posts that are not baselined appear as annotations on the diff, and every
post gets a row in the run summary's metrics table.

**The hook.** `.claude/hooks/readability-nudge.sh` runs after every Claude
Code `Edit`, `Write` or `MultiEdit` on a post. Errors are sent back to the
agent to fix before it moves on; warnings are added as context; a clean post
produces no output. The hook never fails a session: if anything it needs is
missing, or the checker fails without reporting an `RDxxx` error, it stays
silent.

## A note on evidence

These practices come from plain-language and readability guidance (the US
Federal Plain Language Guidelines, GOV.UK's content design guidance, the W3C
guidance on making content usable for people with cognitive and learning
disabilities) and from what ADHD readers report about the text they abandon.
Controlled evidence specific to ADHD is thin. Treat the rules as good defaults
that help most readers and cost little, not as a clinical intervention, and
expect the thresholds to move as we learn from the posts that follow them.

## Out of scope, and why

- **Bionic reading** (bolding the first half of every word). Controlled tests
  found no benefit to reading speed, for example Snell (2024), "No, Bionic
  Reading does not work", *Acta Psychologica*. It also contradicts the
  emphasis rule: when every word is partly bold, bold stops meaning anything.
- **Justified text.** Stretching lines to an even right edge leaves uneven
  gaps between words, which makes it harder to track along a line. WCAG
  1.4.8 asks for text that is not justified, and the site keeps a ragged
  right edge.
- **Auto-hyphenation.** Splitting words across lines makes the reader
  reassemble them, which is extra work for exactly the readers this page is
  for. Narrow screens get whole words and a ragged edge instead.
