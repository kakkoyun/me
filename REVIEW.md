# REVIEW.md

Prose review criteria for this blog. Used by:

- The author, as a self-edit checklist before opening a PR.
- The `prose-review.yml` GitHub Action, **label-triggered only** (apply the `prose-review` label to a PR to fire it). Loads this file plus [.claude/skills/kemal-voice/SKILL.md](.claude/skills/kemal-voice/SKILL.md) before reviewing.
- The local `vale` config, whose rules in [styles/Slop/](styles/Slop/) mirror the vocabulary lists below.
- Copilot code review, through [.github/instructions/blog-posts.instructions.md](.github/instructions/blog-posts.instructions.md), a self-contained copy of the checks it needs from this file and from [docs/readability.md](docs/readability.md).

## Scope

Applies to every file under `content/posts/` and `content/talks/`. Skip `content/notes/` (mirrored from Obsidian via the daily cron). Skip code blocks, frontmatter, shortcode arguments, and URL targets.

## Tone

Aim for: **clear, explanatory, fun, whimsical, honest, open**. Take the technical material seriously; do not take yourself seriously.

What that means in practice:

- **Clear**: plain language. Define jargon the first time it shows up. Concrete examples over abstractions.
- **Explanatory**: walk the reader through the reasoning. Show your work. Conclusions without setup land flat.
- **Fun and whimsical**: humor is welcome. Casual phrasing, asides, the occasional pun. Word choice can be playful.
- **Not too serious about itself**: no self-importance. No marketing tone. No false gravity around routine engineering decisions.
- **Serious about the topic**: precision in technical details. Numbers, not vibes. Name actual systems, versions, error modes.
- **Honest**: acknowledge limits. Say "this is a proof of concept" or "I haven't tried this in production" when true. Show dead ends if they teach something.
- **Open**: comfortable with uncertainty. "I'm not sure", "I'd love to be told I'm wrong", and similar are fine and good.

## Patterns to scrutinize (not blanket-banned, but check yourself)

These read as AI-flavored when overused. A single instance is fine; a paragraph built from them is not.

- **Em-dash parenthetical asides** ("— X —" pairs). The most distinctive AI prose tell. Prefer commas or parens for asides. Vale: `Slop.Density`, suggestion.
- **Negative parallelism** ("It's not X, it's Y", "not just X, but Y", "not only X, but Y"). Classic AI rhetorical setup. Rewrite as a direct statement unless the contrast is load-bearing. Vale: `Slop.Parallelism`, suggestion.
- **Triadic rhythm**. Three parallel clauses in a row ("Static compilation. No LD_PRELOAD. Unique calling convention.") can be effective once. Twice in the same post feels like a tic. Not Vale-detected; review by eye.
- **Bolded-bullet structure**. Long stretches of `**Term**: explanation` bullets are an AI tell. Prose paragraphs with one or two bolded callouts read more naturally. Not Vale-detected.

## Story and flow

A post can pass every vocabulary rule and still read as a schematic list of facts. Check the story too. The full guidance is in [.agents/skills/kemal-voice/references/story-playbook.md](.agents/skills/kemal-voice/references/story-playbook.md).

- **Opening.** Prose first, not a heading. Does it say what we'll do together and show a concrete experiment early?
- **Togetherness.** "We" for the journey, "I" for opinions and jokes. Flag imperative, instruction-manual stretches ("Ask the `go` command to...").
- **Code blocks.** Each one is introduced before it and explained after it. Flag any block the reader meets cold or is left to decode alone.
- **Connection sentences.** Does every section end with a sentence that leads into the next heading? Flag sections that just stop.
- **Running thread and callbacks.** Is there one thread through the post, and is every planted idea paid off explicitly?
- **Distractions.** Flag capture captions, "see the full output" links, reference lists at the end, and asides that are true but don't move the story.
- **Ending.** Something to try and a crescendo, not a summary.

## Scannability (ADHD-friendly)

A post can tell a good story and still be hard to follow on a phone between two other things. The readability gate (`make readability`, blocking in CI) counts what can be counted: paragraph and section length, the `tldr`, the table of contents and emphasis. Its numbers live in [docs/readability.md](docs/readability.md); read the gate's output instead of recounting. Check by eye what it cannot count:

- **Point first.** Does the first sentence of each paragraph say what the paragraph is for, and the first paragraph of each section say what the section delivers? Read only the first sentences: is the argument still there?
- **Headings signpost.** Each heading says what its section delivers, in the author's voice ("The cache will lie to us", not "Caching"). Could a reader who lost their place find it again from the headings alone?
- **One idea per paragraph.** Flag a paragraph that changes subject halfway; suggest the split and the new paragraph's opening sentence.
- **Emphasis.** One `==mark==` on the load-bearing phrase, and most sections need none. Bold for terms the reader must not miss. Flag marked or bolded whole sentences and decorative bold.
- **The `tldr` delivers.** Every item is a takeaway the body actually delivers, not a teaser or a table of contents.
- **Lists hold sequences.** Steps, options and checklists go in lists; the story stays in prose. Flag a narrative chopped into bullets.

Chunking serves the story; it never replaces it. A paragraph break at a turn in the story, or a heading in the author's voice, helps the reader. A post turned into a listicle does not, and that includes long runs of `**Term**:` bullets (see Patterns to scrutinize). Never suggest bionic reading, justified text or bolding whole sentences.

## Hard-banned vocabulary (Vale: error)

Surface any occurrence as a high-priority finding. Mirrored in `styles/Slop/Vocabulary.yml` and in `.github/instructions/blog-posts.instructions.md` (Copilot code review); keep the three in step.

`delve`, `tapestry`, `rich tapestry`, `leverage`, `utilize`, `seamless`, `paradigm`, `ecosystem`, `unleash`, `unlock the power`, `navigate the landscape`, `the landscape of`, `in today's fast-paced/digital/world/ever-evolving`, `it's important to note`, `it's worth noting`, `dive deep`, `deep dive into`, `comprehensive guide`, `comprehensive overview`, `game-changer`, `game-changing`, `revolutionize`, `revolutionary`, `cutting-edge`, `state-of-the-art`, `bleeding-edge`, `harness` (as verb), `embark`, `embark on a journey`, `realm of`, `foster` (in the metaphorical sense), `the world of`, `nuanced`, `multifaceted`, `synergy`, `synergistic`, `holistic approach`, `meticulous`, `elevate` (as in "elevate your X"), `groundbreaking`, `testament to`, `vibrant`.

## Formulaic AI openers (Vale: warning)

Flag at paragraph start. Mirrored in `styles/Slop/Openers.yml`.

- "In this post/article/guide, we'll …"
- "Let's dive into …" / "Let's explore …"
- "It's worth/important noting/to note that …"
- "At its core, …"
- "In conclusion, …" / "In summary, …" / "To summarize, …"
- "As we (can see / have seen), …"
- "Without further ado, …"
- "Buckle up, …"
- "Imagine a world/scenario where …"
- "Picture this: …"

## Tone by category

Mirrors the table in `CLAUDE.md`. Use to calibrate review notes.

| Category | Expected tone |
|---|---|
| `journal` | Informal narrative, first-person, conference-recap energy, comfortable with "I felt", "I noticed" |
| `deep-dive` | Technical, explanatory and conversational; a concrete experiment up front, one step per section, a running thread, code blocks introduced and explained, a crescendo at the end |
| `reflection` | Introspective, lessons-learned framing, self-aware ("Too cheesy? I know"), short paragraphs fine |
| `engineering` | Technical with a storytelling hook, benchmarks/experiments, conclusion grounded in trade-offs |
| `technical-findings` | Evaluative, setup → eval → pros/cons → recommendation, opinionated |
| `blogmentation` | Tutorial, problem → solution → result, code-heavy, numbered or imperative steps |

## Review output format

- Inline review comments: up to 5, prose-only, one sentence each.
- One summary comment with: category-fit assessment, a one-line story-and-flow assessment, a one-line scannability assessment (the by-eye checks above, citing `make readability` output rather than recounting it), list of any unflagged patterns worth a second look, and a verdict (`ship` / `minor edits` / `revise`).
- Advisory only. Never block.
