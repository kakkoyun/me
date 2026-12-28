# AGENTS.md

A short brief for any coding agent working in this repository: Claude Code,
Codex, Cursor, the Copilot cloud agent, and whatever comes next. It covers what
you need to make a correct change. Two files go deeper, and they win when this
one disagrees with them:

- [CLAUDE.md](CLAUDE.md): architecture, layout overrides, CI, integrations and
  the reason behind each convention.
- [docs/readability.md](docs/readability.md): the canonical "writing for ADHD
  readers" standard. Its rule table is the source of truth for every
  readability number below.

If you find this file stale, fix it in the same PR.

## What this repo is

Kemal Akkoyun's personal blog, published at <https://kakkoyun.me>: a Hugo
static site on the PaperMod theme (a git submodule), deployed to Netlify.

- Content is markdown in `content/posts/`, `content/talks/` and
  `content/notes/`, plus standalone pages such as `about.md` and `now.md`.
  Posts are flat files; there are no page bundles.
- The site config is one file, `config.yaml` (not `hugo.toml`). Theme
  overrides live in `layouts/` and `assets/css/extended/`.
- Every tool version is pinned in `mise.toml`. Makefile targets run tools
  through `mise exec --`, so the pinned build wins over whatever is on `PATH`.
- Posts have a distinct voice. Read [REVIEW.md](REVIEW.md) and
  `.agents/skills/kemal-voice/SKILL.md` before touching prose.

## Commands that matter

mise is the one manual install (`brew install mise`, or
`curl https://mise.run | sh`). On macOS use `gmake`: the system GNU Make 3.81
cannot parse this Makefile.

| Command | When |
| --- | --- |
| `make bootstrap` | First run: the pinned tools, the submodules and the Vale packages |
| `make check` | Before every PR: lint (shfmt, ShellCheck, actionlint), script tests and the readability gate |
| `make readability` | After editing a post: the readability gate on `content/posts/` (blocking in CI) |
| `make prose` | After editing prose: Vale with a summary count (advisory) |
| `make production` | The production build, with the flags Netlify uses |
| `make verify` | After `make production`: SEO, analytics and image-size smoke tests on `public/` |
| `make serve-draft` | Local preview, drafts and future-dated posts included |

## Hard rules

- **Never edit** `themes/PaperMod/` or `themes/typo/` (override in `layouts/` or
  `assets/css/extended/`), `public/` (build output, gitignored), or the notes
  list between `<!-- NOTE-LIST:START -->` and `<!-- NOTE-LIST:END -->` in
  `content/notes/_index.md`, which a daily workflow owns.
- **Front matter of a post:**
  - `title`, `description`, and both `date` and `publishDate`. `date` may be
    earlier than `publishDate`.
  - `categories` is a one-item list: `journal`, `deep-dive`, `reflection`,
    `engineering`, `technical-findings` or `blogmentation`.
  - `tags` always include `blog`. New tags are lowercase and never start with
    `.`; existing mixed-case tags (`eBPF`, `JVM`, `nodeJS`) stay as they are.
  - `tldr` is an optional list of one to five one-line takeaways, required on
    long posts (see below). Quote an item that starts with `*`, `[` or a
    backtick.
  - `showToc: true` (with `tocOpen: false`) on long technical posts.
  - `draft: true` for work in progress; a future `publishDate` for a scheduled
    post. Don't quote dates or booleans.
  - `promotedAt` is written by automation. Never edit it by hand.
- **A new front matter key** must also be declared in
  `static/admin/config.yml` (at least as `widget: hidden`), or the CMS
  silently drops it on the next save. `make test` fails if you forget.
- **Filenames** are kebab-case slugs with no date prefix
  (`fosdem-2026.md`). Parts of a series end in `-part-2`, `-part-3`. Talks
  are titled `talk: ...`, with `talks` as category and first tag.
- **Images** live in `static/uploads/` and are referenced as
  `/uploads/name.jpeg`, through a plain markdown image or `cover.image`, always
  with alt text. Never hand-write an `<img>`: the layouts add `width` and
  `height`, and `make verify` fails on an unsized image. A remote image from a
  new host needs an entry in `security.http.urls` in `config.yaml`. There is
  no Mermaid; diagrams ship as images.
- **JavaScript** stays minimal. Justify any addition.
- **Commits** start with the kind of change (`post:`, `layout:`, `ci:`,
  `docs:`, `scripts:`). Don't mix theme overrides and a new post in one commit.

## Writing for ADHD readers

Posts follow the standard in [docs/readability.md](docs/readability.md). It
is written for readers with ADHD, which in practice means for everyone reading
on a phone between two other things. `scripts/check-readability.sh` enforces
the part that can be counted, on `content/posts/*.md` only; talks, notes and
pages are out of scope. Words are whitespace-separated tokens with at least
one letter or digit.

| ID | Rule | Default threshold | Level |
| --- | --- | --- | --- |
| RD001 | Paragraph length; list items don't count, blockquotes and admonitions do | warning above `READABILITY_PARA_WARN=90` words, error above `READABILITY_PARA_ERROR=150` | warning, error |
| RD002 | Section length between `#` to `####` headings or `---` breaks | warning above `READABILITY_SECTION_WARN=350` words, error above `READABILITY_SECTION_ERROR=600` | warning, error |
| RD003 | A `tldr` on long posts | a body of at least `READABILITY_TLDR_WORDS=1000` words with no `tldr` | error |
| RD004 | A table of contents on long multi-section posts | at least `READABILITY_TOC_WORDS=1500` words and `READABILITY_TOC_HEADINGS=3` headings without `showToc: true` | warning |
| RD005 | Sparing emphasis | a bold or `==mark==` span over `READABILITY_EMPHASIS_WORDS=12` words, over `READABILITY_MARKS_PER_PARA=1` mark in a paragraph, or over `READABILITY_EMPHASIS_DENSITY=3` spans per hundred words | warning |
| RD000 | Baseline hygiene | a baselined post with no error left, or a baseline line for a missing file | error |

`bash scripts/check-readability.sh --print-config` prints the live values.

What the script cannot count, and a reviewer will check:

- The point comes first: in the first sentence of a paragraph, and in the
  first paragraph of a section.
- One idea per paragraph. Split where the idea turns.
- Headings are signposts written in the author's voice ("Why the cache
  misses", not "Background").
- `==mark==` is the marker: the one keyword or sentence in a paragraph
  worth remembering, at most once per paragraph, and most sections need none
  or one. Bold is for terms the reader must not miss. Italic is for stress,
  titles, quotations, editorial notes and variables, never for a takeaway.
  Never bold whole sentences; never use bionic reading or justified text.
- The `tldr` promises what the body delivers. It is not a teaser.
- Lists hold steps, options and checklists. A story stays in prose.

**Story first, then chunks.** The voice guide says story beats completeness
and flags runs of `**Term**:` bullets as an AI tell. The standard says chunk,
list sequences and emphasise sparingly. They agree: chunking serves the story,
a post never becomes a listicle, emphasis marks one phrase, and a heading is a
signpost in the same voice as the prose.
`.agents/skills/kemal-voice/references/readable-structure.md` shows how, with
before-and-after examples.

**Baseline and ratchet.** Posts published before the standard are listed in
`scripts/readability-baseline.txt`; their errors are reported as
`[baselined]` warnings. Every new post is unlisted, so its errors fail CI. The
list only shrinks: **if you fix a baselined post, delete its line from
`scripts/readability-baseline.txt` in the same commit**, or the gate fails
with RD000. Never add a post to the baseline to get it past the gate.

**Suppressing a rule.** Put `<!-- readability-ignore RD001 -->` on the line
before the block; one comment can name several IDs. It is a visible decision
in the diff, so prefer fixing the text.

## Before you open a PR

- [ ] `make check` passes: lint, script tests and the readability gate.
- [ ] A post: `make prose` adds no Vale errors, and the prose holds up
      against REVIEW.md.
- [ ] A long post: a `tldr` whose items the body delivers (RD003), and
      `showToc: true` if it has several sections (RD004).
- [ ] A fixed baselined post: its line is gone from
      `scripts/readability-baseline.txt`.
- [ ] A layout, CSS or config change: `make production` then `make verify`.
- [ ] New front matter keys are declared in `static/admin/config.yml`.
- [ ] Commits are prefixed, and theme overrides are separate from posts.

## Where the guidance lives

- `CLAUDE.md`: the full reference, written for Claude Code but true for
  everyone.
- `REVIEW.md`: voice, story and scannability criteria for prose review.
- `docs/readability.md`: the readability standard and how the gate works.
- `.github/copilot-instructions.md`: repo-wide Copilot instructions.
- `.github/instructions/blog-posts.instructions.md`: Copilot review of posts
  and talks.
- `.github/instructions/site-readability.instructions.md`: Copilot review of
  the reading surface (CSS, layouts, `config.yaml`).
- `.agents/skills/`: the skills, such as `kemal-voice`. `.claude/skills` is a
  symlink to it, so the two are one directory.
- `.claude/commands/`: Claude Code slash commands (`/write-blog`,
  `/prose-review`, `/capture`).

`scripts/test-agent-docs.sh` (part of `make test`) keeps these files honest:
the thresholds above must equal `--print-config`, the skill directories must
match, and every Copilot `applyTo` glob must match a tracked file. The
convention it relies on: a readability threshold is written only as
`NAME=value` inline code, on a line that names its rule ID, and that line
spells any other number in words.
