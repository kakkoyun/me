# Readable structure

How to shape a post so a skimming, easily distracted reader can find the
point, keep their place and pick the thread back up after a tab switch,
without the post turning into a brochure. `SKILL.md` covers words and tone,
`story-playbook.md` covers the arc. This file covers the shape of the page.

The standard behind it is [docs/readability.md](../../../../docs/readability.md),
written for readers with ADHD, which in practice means everyone reading on a
phone between two other things. The numbers live there and
`make readability` enforces them. This file is the craft part the script
can't count.

## Story first, then chunks

The playbook says story beats completeness, and REVIEW.md flags long runs of
`**Term**:` bullets as an AI tell. The readability standard says chunk, use
lists for sequences and emphasise sparingly. These pull in the same direction.

Chunking serves the story. A heading marks each rung of the ladder, a
paragraph break marks each turn in the idea, and the connection sentences
still carry the reader across both. A post never becomes a listicle: lists
hold steps, options and checklists, while the "because" and the "so" stay in
prose. Emphasis marks the one load-bearing phrase, not the sentence around it
and not every term in sight. And a heading is a signpost in the author's
voice. "The cache will lie to us" is a signpost and a joke; "Caching" is a
filing label.

When a readability fix and the story disagree, change the shape and keep the
story: split the paragraph, add the heading, move the aside. Don't delete the
connective tissue to hit a number.

## What the gate counts

| ID | What it counts | Default threshold |
| --- | --- | --- |
| RD001 | Words in a paragraph; list items don't count, blockquotes and admonitions do | warning above `READABILITY_PARA_WARN=90`, error above `READABILITY_PARA_ERROR=150` |
| RD002 | Words in a section, between `#` to `####` headings or `---` breaks | warning above `READABILITY_SECTION_WARN=350`, error above `READABILITY_SECTION_ERROR=600` |
| RD003 | A `tldr` on long posts | error from `READABILITY_TLDR_WORDS=1000` body words with no `tldr` |
| RD004 | A table of contents on long multi-section posts | warning from `READABILITY_TOC_WORDS=1500` words and `READABILITY_TOC_HEADINGS=3` headings without `showToc: true` |
| RD005 | Emphasis | warning for a span over `READABILITY_EMPHASIS_WORDS=12` words, over `READABILITY_MARKS_PER_PARA=1` mark per paragraph, or over `READABILITY_EMPHASIS_DENSITY=3` spans per hundred words |
| RD000 | Baseline hygiene | error when a baselined post has no error left, or a baseline line names a missing file |

Warnings are judgment calls; errors fail CI, except in posts listed in
`scripts/readability-baseline.txt`. If you fix a listed post, delete its line
in the same commit. The ratchet only turns one way.

## Headings are signposts

A reader who scrolled away, answered a message and came back should find
their place from the headings alone. A topic label doesn't help them; a
heading that says what the section delivers does.

Before:

```markdown
## Background
## Implementation
## Caching
## Results
```

After:

```markdown
## Where all those receipts come from
## Building our own stopwatch
## The cache will lie to us
## Timing the real thing
```

The after version reads as the story's table of contents. It also keeps the
joke. Keep headings short enough to scan, and keep emojis out of them: Hugo
builds anchor IDs from heading text, and in-post links depend on those.

## Split paragraphs where the idea turns

The words "though", "but", "meanwhile", "years later" and a change of actor
usually mark a turn. That's where the paragraph wants to split, and the new
paragraph should open with its own point.

Before, one paragraph doing three jobs:

```markdown
`-toolexec` tells `go build` to run each compiler, assembler and linker call
through a program we pick, and here we picked `/usr/bin/time`, which makes it
a stopwatch, although timing wasn't the plan: Russ Cox added the flag so the
toolchain could run under valgrind or with a stashed compiler, and years later
he called `-toolexec=time` an accident, a mostly happy one, which is the happy
accident this post is about, and we'll follow the stopwatch the whole way.
```

After, three paragraphs, each with its point up front:

```markdown
`-toolexec` tells `go build` to run each compiler, assembler and linker call
through a program we pick. Here we picked `/usr/bin/time`, which makes it a
stopwatch. A chatty stopwatch, but a stopwatch. ⏱️

Timing wasn't the plan, though. Russ Cox added the flag so the toolchain
could run under valgrind, or with a stashed copy of the compiler. Years later
he called `-toolexec=time` "an accident - a mostly happy one".

That happy accident is what we're here for, and we'll follow the stopwatch
the whole way.
```

The split kept "though", so the reader still feels the turn. It also gave
the joke a sentence of its own, where it lands better. Short paragraphs are
not shallow ones; the depth lives in the sequence.

## The marker: one per paragraph, and sparingly

`==mark==` is the marker. The site draws it as a highlighter-pen stroke, so it
reads as "if you read nothing else here, read this": a keyword or a sentence
worth remembering. The limit is one per paragraph (the gate's RD005), and in
practice most sections need none or one. Bold is for a term the reader must
not miss, such as a flag or a definition on first use, never for decoration.

Italic is not a marker. Keep it for stress on an ordinary word ("it *is*
possible"), titles of works, quotations, editorial notes and variables. When
an italic phrase is really something to remember, it becomes a marker
instead.

Before:

```markdown
**The cache key includes the tool ID but not the `-toolexec` flag.** So
==a wrapper that rewrites the compiler's output== but
==answers `-V=full` like the real compiler== will ==poison the cache==,
and ==nothing will tell you==.
```

After:

```markdown
The cache key includes the tool ID, but not the `-toolexec` flag. A wrapper
that rewrites the compiler's output but answers `-V=full` like the real
compiler ==hands its rewritten package to the next build that asks==, and
nothing in the output says so.
```

One mark, on the phrase that carries the paragraph, and it doubles as the
punchline. No bolded sentence, no bionic reading, no highlighter confetti.

## Write the `tldr` last

The `tldr` is a promise of what the post delivers, one to five one-line
takeaways in the front matter, rendered as a box at the top of the post.
Write it from the finished draft, then check every item against the body.
An item the body never pays off is a broken promise.

Before, a teaser and a table of contents:

```yaml
tldr:
  - "We explore -toolexec."
  - "Caching is tricky!"
  - "Plus a look at a real tool."
```

After, takeaways:

```yaml
tldr:
  - "`go build -toolexec` runs every compiler and linker call through a program we choose."
  - "That's enough to time a build, rewrite code and add packages without patching Go."
  - "The cache key ignores `-toolexec`, so a wrapper that changes the output must change its `-V=full` answer too."
  - "otelc does all of this for a whole program, and we time it with the same stopwatch."
```

Each item is a sentence in the post's own voice, and each says something the
reader can use without reading further. A small joke is fine when the claim
stays exact. Quote an item that starts with `*`, `[` or a backtick, since YAML
reads those as syntax.

## When not to use a list

A list is right for steps in order, a set of options, a checklist, or
parallel items with no causal link between them. A list is wrong for a story
or an argument, where item two happens because of item one: bullets delete the
"because".

Before, a story flattened into labelled bullets:

```markdown
- **The problem:** builds were slow.
- **The cause:** the cache missed on every run.
- **The fix:** stop stamping the time into a generated file.
- **The result:** the cache hits again.
```

After, the same facts as a story:

```markdown
Builds were slow, and not in the interesting way. The cache missed on every
run because a generator stamped the current time into a file the compiler
read, so every build looked brand new. Once the timestamp went, the cache
started hitting again and the builds got boring. Boring is the goal.
```

And a list that earns its place, because the reader will do these in order:

```markdown
To try it yourself:

1. Clone the companion repository.
2. Run `make step2` to build the stopwatch.
3. Run `make step6-poison` and watch the cache lie.
```

## Before you run `make readability`

- Every heading says what its section delivers.
- Every paragraph opens with its point and carries one idea.
- At most one `==mark==` per paragraph, on the load-bearing phrase; most sections need none or one.
- Italic only for stress, titles, quotes, notes and variables; a phrase worth remembering is a marker.
- Every `tldr` item is something the body delivers.
- Lists hold sequences and sets; the story is in prose.

Then run `make readability`. Fix the errors, read the warnings, and decide.
A `<!-- readability-ignore RD001 -->` comment on the line before a block is
an honest choice when a block is long on purpose; prefer fixing the text.
