# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

[AGENTS.md](AGENTS.md) is the short cross-agent summary of this file (commands, hard rules, the readability standard, a pre-PR checklist) for Codex, Cursor, Copilot and Claude alike; this file is the full reference.

## Project Overview

Hugo static site (personal blog) using PaperMod theme, deployed to Netlify. Published at <https://kakkoyun.me>. All tool versions are pinned in `mise.toml`; the Hugo version is mirrored into `netlify.toml` (`HUGO_VERSION`) because Netlify builds with its own Hugo.

## Build Commands

Every target below installs the tools it needs on first use — see Tool Versions.
On a fresh checkout, `make bootstrap` gets you everything at once.

```bash
make bootstrap          # mise install + git submodules + Vale packages (start here)
make tools              # mise install — every tool pinned in mise.toml
make serve              # Local dev server (fast render disabled)
make serve-draft        # Dev server with drafts and future-dated posts
make production         # Production build: hugo --gc --minify --enableGitInfo
make clean              # Remove public/ and clean destination
make verify             # Post-build SEO/analytics smoke tests + image-size and feed-link checks (scripts/verify-build.sh)
make deploy-all         # Full pipeline: validate + clean + build + verify + deploy
make netlify-preview    # Preview build with future posts included
make local-setup        # First-time setup: install Hugo, init submodule, dry-run build
make check-hugo         # Verify Hugo pin is installed, encodes WebP, and is mirrored in netlify.toml
make update-version     # Update Hugo to latest, sync mise.toml + netlify.toml
make theme-update       # Pull latest PaperMod theme submodule
make buffer-update      # Pull latest buffer-cli submodule
make humanizer-update   # Pull latest humanizer skill submodule
make vale-sync          # Fetch third-party Vale style packages (proselint, write-good)
make vale               # Run Vale prose linter on content/
make provenance         # AI-provenance gate: C2PA markers on images (+ text watermarks, if enabled)
make test               # Script unit tests + CMS field and frontmatter checks + agent-doc drift guards
make fmt                # Format shell scripts with shfmt (style from .editorconfig)
make fmt-check          # Fail if any shell script is unformatted
make lint               # shfmt --check + ShellCheck + actionlint
make check              # Pre-commit gate: lint + test + readability (run before opening a PR)
make prose              # Alias for vale with a summary count
make readability        # Readability gate on content/posts (blocking; also part of make check)
make links              # Offline internal link check (mirrors the links-internal CI job)
make links-external     # Full external link check (mirrors the weekly cron)
make lighthouse         # Lighthouse CI against the local build (needs Chrome)
```

### Tool Versions

`mise.toml` pins every tool the checks run — Hugo (`hugo-extended`), shfmt,
ShellCheck, actionlint, Vale, lychee, Node, and the two npm tools (MJML,
@lhci/cli) — as the single source of truth. `mise install` (or `make tools`)
fetches them; Makefile targets run every tool through `mise exec --`, so the
pinned build wins over a brew- or apt-installed copy whether or not the shell
has mise activated. CI installs per-job subsets via `jdx/mise-action` (with
the mise CLI itself pinned and Renovate-updated); the lychee/vale wrapper
actions read their version straight out of mise.toml.

- mise is the one manual install (`brew install mise`, or
  `curl https://mise.run | sh`). Every tool-dependent target fails with that
  hint via `require-mise` if it is missing. The first `mise` command in a
  fresh clone prompts once to trust the config.
- `hugo-extended` is a legacy name. Hugo v0.170.0 removed the extended
  edition with LibSass (the site uses no Sass), and the `hugo_extended_*`
  archives mise fetches are now aliases of the one standard build, so
  `hugo version` no longer says `+extended`. What the site needs is WebP
  encoding for its responsive images, which every build has had since
  v0.153.0 moved libwebp to WASM. `make check-hugo` asserts that capability
  (the libwebp line in `hugo env`), not an edition name.
- **Netlify runs its own mise against `mise.toml`** (probe-verified). That is
  why the file has no `min_version` floor — a floor newer than Netlify's mise
  fails every deploy in the dependency stage — and why `mise.toml` is in
  `netlify-ignore.sh` BUILD_PATHS: a pin Netlify cannot install must fail
  the PR's preview, not the next unrelated production deploy. `HUGO_VERSION`
  in `netlify.toml` stays the documented way Netlify picks its Hugo.
- `npm:@lhci/cli` is frozen at 0.15.1: 0.16.0 fails mise's aube trust
  policy (its chromium-bidi dependency lost trusted-publisher evidence),
  and no CI job installs lhci, so Renovate updates are disabled for it until
  upstream evidence is restored.
- Renovate keeps the pins current: the native `mise` manager handles the dev
  tools, a regex manager owns the `hugo-extended` line with the same depName as
  `netlify.toml`'s `HUGO_VERSION` (native mise cannot update it — nested aqua
  package), so the Hugo group updates both files in one PR, and another regex
  manager updates the pinned mise CLI in workflows. Updates are weekly
  (Monday), skip releases younger than three days, and automerge once every
  check on the PR is green — Renovate's own automerge, which waits for all
  checks including the path-triggered build job. A red PR stays open for a
  human. MJML majors, Node majors, GitHub Actions majors and submodule
  updates are deliberately excluded from automerge.

## Architecture

- **Theme:** PaperMod git submodule at `themes/PaperMod/`. Never edit theme files directly; override via `layouts/` or `assets/css/extended/`. It supplies the plumbing (search, archive, SEO head, base CSS); the look comes from [Typo](https://github.com/tomfran/typo), a second submodule at `themes/typo/`. Hugo does not load Typo as a theme: `module.mounts` in `config.yaml` picks its palette and fonts, and `reading.css` and `header.css` in `assets/css/extended/` do the rest.
- **Config:** Single `config.yaml` (not `hugo.toml`). All site params, menus, taxonomies, analytics, and comments config live here.
- **Content:** Flat markdown files in `content/posts/`, `content/talks/`, `content/notes/`, plus standalone pages (`about.md`, `now.md`, etc.).
- **Images:** Stored in `static/uploads/` and referenced as `/uploads/filename.jpeg`. That directory is mounted into `assets/` as well (`module.mounts` in `config.yaml`) so Hugo can process the same files it serves verbatim. No page bundles currently used. See Cover and Inline Image Conventions.
- **Output:** `public/` is the build output (gitignored, never commit edits there).

### Layout Overrides (over PaperMod)

- `layouts/partials/extend_head.html` -- Injects markdown alternate links, the body-font preload, Plausible analytics, Hakanai tracker
- `layouts/partials/header.html` -- Typo's header: site name, then the `main` menu on a wrapping monospace line with the theme toggle. No script, no hamburger. On the homepage it also emits the banner (`assets/img/banner.jpeg`) as a faded, decorative backdrop: colour on light, greyscale on dark The site name is the homepage's `<h1>`, so `content/_index.md` starts with the bio and no heading
- `layouts/partials/comments.html` -- Giscus (GitHub Discussions) comment integration
- `layouts/partials/author.html` -- Custom author bio partial
- `layouts/index.html` -- The homepage: intro, topics, reading paths, recent posts, talks and notes, newsletter. Text only, no cover images. See Homepage Curation
- `layouts/_default/list.html` -- Section and term lists. Every entry on one page, grouped by year; deliberately no pagination (`static/_redirects` 301s the old `/page/N/` URLs)
- `layouts/partials/entry-row.html` -- The one text row (title, optional description, date) every list uses: homepage, sections, tags, "Keep reading". Styled with the rest of the index surfaces in `assets/css/extended/index-lists.css`
- `layouts/partials/topics.html` -- Topic links with counts from `params.topics`, on the homepage and `/posts/`. An entry that is not an existing tag fails the build
- `layouts/partials/related.html` -- "Keep reading" on posts and talks: three pages from Hugo's related content (`related:` in `config.yaml`), minus any that `page-links.html` already lists
- `layouts/partials/extend_footer.html` -- Site index in the footer: `menu.footer` plus the social links. A page dropped from the header menu belongs here
- `layouts/_default/list.md` -- Markdown alternate template for list/taxonomy pages (LLM-friendly output)
- `layouts/_default/terms.html` -- Taxonomy list page (`/tags/`, `/categories/`). Labels terms with
  the raw term name so lowercase tags stay lowercase, with a `linkTitle` front-matter escape hatch
  for terms whose slug cannot carry the display form (see `content/tags/dotnet/`)
- `layouts/_default/single.md` -- Markdown alternate template for single posts (LLM-friendly output)
- `layouts/_default/_markup/render-image.html` -- Markdown image render hook; decides loading priority and delegates to `functions/responsive-image.html`
- `layouts/_partials/cover.html` -- Cover image override. Upstream emitted a bare, unsized `<img>` for anything that was not a page-bundle resource, which was every cover on the site; this keeps upstream's behaviour (hidden covers, full-image link, caption) and delegates the `<img>`
- `layouts/partials/functions/responsive-image.html` -- **Where every content image is produced.** Resolves page-bundle, global-asset and remote sources; emits a `<picture>` with a WebP srcset and a `sizes` matching the 672px reading measure. **Contract: it always emits `width` and `height`, on every branch including each failure branch.** Both image callers above go through it — do not add a third path. One `<img>` tag is deliberately outside it and stays that way: the optional site logo in `layouts/partials/header.html` (off by default; sized from `params.label.iconWidth`/`iconHeight` when `params.label.icon` is set)
- `layouts/_default/_markup/render-blockquote.html` -- GitHub/Obsidian-style admonitions (see Admonitions under Content Conventions)
- `layouts/_partials/templates/schema_json.html` -- Rich JSON-LD `@graph` (home: WebSite+Person with sameAs; posts/newsletter: BlogPosting+BreadcrumbList; talks: Article; lists: CollectionPage). Replaces PaperMod's stock schema partial; deliberately emits no `articleBody`
- `layouts/partials/functions/link-index.html` -- Site-wide internal-link index built by scanning `.RawContent` (markdown links + reference definitions). **Contract: call only as `partialCached "functions/link-index.html" site`** — never with variant args, never as plain `partial`. Deliberately NOT a render hook, so rendered HTML/feeds stay byte-identical to stock output
- `layouts/partials/feeds/rss.xml` -- The generic RSS body, shared by `layouts/index.rss.xml` (home, `/index.xml`) and `layouts/_default/rss.xml` (sections and terms). **Keep `index.rss.xml`:** without it Hugo renders `/index.xml` with `index.feed.xml` or `index.substack.xml`, which drop content; `verify-build.sh` checks for that
- `layouts/partials/functions/absolute-urls.html` -- Rewrites root-relative `href`/`src`/`srcset` in rendered HTML to absolute `https://kakkoyun.me/...` URLs. **Every feed runs its item HTML through it** (`rss.xml`, `index.substack.xml`, `index.feed.xml`, both `.Content` and `.Summary`), because feed HTML leaves the site: Hakanai mails the per-publication newsletter feed verbatim, and Gmail turned every relative link in The Unwind #3's email into `http:///x/`. `scripts/check-feed-links.sh` (in `verify-build.sh`) fails the build if a feed carries a root-relative URL again. Relative links in content stay fine; the feeds fix them on the way out
- `layouts/partials/functions/fold-notes.html` -- Turns sidenotes and tooltips into parentheses for every feed. It matches the shortcodes' markup, so change them together
- `layouts/partials/page-links.html` -- "Links to / Linked from" nav on posts/talks/newsletter singles, fed by the link index
- `layouts/partials/tldr.html` -- TL;DR box from the optional `tldr` front matter list, rendered by `single.html` after the series nav and before the ToC. An `<aside>` named by a non-heading `<p>` label, so it stays out of the ToC; each item goes through `RenderString` (inline markdown)
- `assets/css/extended/reading.css` -- The base: maps the site's colour tokens onto Typo's palette for both themes, sets the one accent (`--accent`, amber, used for links, underlines and edge rules), the fonts (Literata for text, Monaspace for labels), size, leading and measure. Change the palette by pointing the `00-typo-palette.css` mount at another file in `themes/typo/assets/css/colors/`
- `assets/css/extended/header.css` -- The header and the homepage's faded banner
- `assets/css/extended/readability.css` -- Readability layer over `reading.css`, which keeps the fonts, size, leading and measure: the highlighter marker (`<mark>`) and bold in ink (`<strong>`), upright plain blockquotes, heading rhythm, a short accent `<hr>`, list spacing, the TL;DR box and a CSS-only reading progress bar (scroll-driven animation on the empty `.reading-progress` element `single.html` emits). Scoped to `.post-content.md-content`; it loads before `reading.css` in the alphabetical bundle and wins on specificity. Admonitions are deliberately left untouched
- `layouts/_default/graph.html` + `layouts/_default/graph.json.json` -- `/graph/` content-graph page and its JSON endpoint (`/graph/index.json`); rendering via dependency-free canvas force sim in `assets/js/graph.js` (~5.5 KB minified, loads only on that page; wheel/pinch zoom, background-drag pan, keyboard-accessible view controls)
- `layouts/robots.txt` -- Explicitly welcomes AI crawlers, references `llms.txt`
- `layouts/partials/start-here.html` -- Homepage reading paths (Go, eBPF, open source), one row per path, all visible at once and with no JavaScript. Driven by `params.startHere` in `config.yaml`; see Homepage Curation below

### Homepage Curation

The homepage's three reading paths are driven by `params.startHere` in
`config.yaml` and rendered by `layouts/partials/start-here.html`. Internal
post paths resolve via `site.GetPage` and fail the build when stale; a
`{title, url}` map entry links externally (guest posts on other blogs).
`postsPerPath` caps how many rows each path shows. Three rules:

- `content/start-here.md` is **additive-only**: keep its existing sections, append
  new ones. Every path's `pathUrl` anchor must match a heading on that page
  (Hugo's auto-generated heading ids, lowercased and hyphenated).
- Order a path's `posts` by 12-month Plausible visitors, descending. Refresh
  when re-curating: query the Plausible Stats API for site `kakkoyun.me`
  (12mo, breakdown `event:page` filtered to `/posts/*`, ordered by visitors) —
  or the Plausible MCP tools in an agent session — and reorder. Traffic is
  advisory, not absolute: a new post with no traffic yet still belongs if it
  is the strongest on-topic piece.
- The third path promotes whichever theme has the strongest current content
  (open source today). Agentic engineering takes the slot back once it has
  enough posts. The sections on `content/start-here.md` stay separate either
  way; swapping a path is a config-only change.

### Custom Shortcodes

- `{{< sidenote >}}content{{< /sidenote >}}` -- Tufte-style margin notes (params: `side`, `label`, `id`). Inline Markdown only: the note is a `<span>`, because a block element would end the paragraph it sits in
- `{{< tooltip "Term" >}}definition{{< /tooltip >}}` -- CSS-only hover tooltips (params: `term`, `placement`)
- Styles in `assets/css/extended/sidenotes-tooltips.css`

### LLM-Friendly Output

Every page generates a markdown alternate (`index.md` appended to any URL) via `layouts/_default/single.md` and `list.md`. `static/llms.txt` is a committed static file (not generated). The `robots.txt` explicitly allows AI crawlers (GPTBot, Claude-Web, etc.).

## Content Conventions

### Blog Post Frontmatter

```yaml
---
title: "Post Title"
description: "One-sentence description."
tldr:                         # optional; 1-5 items, one short sentence each; inline markdown ok
  - "**Key point** in one sentence."
date: 2026-02-13T00:00:00Z
publishDate: 2026-02-13T00:00:00Z
categories:
  - journal   # one of: journal, deep-dive, reflection, engineering, technical-findings, blogmentation
tags:
  - blog      # include "blog" tag by convention
  - topic-tag
cover:                        # optional
  image: /uploads/photo.jpeg
  alt: Descriptive alt text
  caption: Caption text
  width: 1280                 # optional; only when the image can't be measured at build time
  height: 720                 # optional; set with width, or not at all
showToc: true                 # optional, for long technical posts
tocOpen: false                # optional
draft: true                   # for WIP content; use future publishDate for scheduled posts instead
promote: false                # optional; skip social-media promotion (defaults to promotable when omitted)
promotedAt:                   # written by automation, never by hand — the promotion ledger
  - 2026-02-13T06:03:00Z
substack: false               # optional; exclude from the Substack syndication feed (included when omitted)
aiAssisted:                   # optional; disclose AI involvement (free-form: draft, research, images…)
  - draft
---
```

- Always include both `date` and `publishDate`
- `categories` is a single-value list
- For cross-posted content, add `showCanonicalLink: true` and `canonicalUrl:`
- For multi-part posts, add `series:` field with the human-readable series title (e.g., `series: "Fantastic Symbols and Where to Find Them"`)
- Do not quote scalar YAML values (dates, booleans) — only quote strings that contain special characters
- Use `draft: true` for WIP content; use a future `publishDate` (with `draft` omitted) for scheduled posts
- Set `promote: false` to publish a post but opt it out of both social-media promotion paths: the Claude+Buffer workflow (`scripts/find-promotable-posts.sh`) and the `/feed.xml` promotion feed
- `promotedAt` is the promotion ledger, appended by `scripts/record-promotion.sh` after each successful run and read back by `find-promotable-posts.sh` to avoid re-promoting. Do not edit it by hand; deleting an entry re-promotes the post on the next cron, which is occasionally what you want
- `date` may be earlier than `publishDate` — writing over months and publishing later is the normal shape. Nothing in the publishing or promotion pipeline reads `date`, so there is no need to bump it before merging. It does still drive list/archive **ordering** and, on a post where the two differ, the single-post page shows both ("Written … · Published …", see `layouts/partials/post_meta_single.html`)
- `aiAssisted` is the AI-disclosure field `scripts/check-ai-provenance.sh` reads. When the text-watermark half of that check is enabled, a post with a watermark hit passes if it declares **at least one item** here and fails otherwise — `aiAssisted: false`, `aiAssisted: []` and a bare `aiAssisted:` are not disclosure. Items are free-form (`draft`, `research`, `images`, `translation`); absence of the key means "nothing to disclose". See [docs/ai-provenance.md](docs/ai-provenance.md)
- Set `substack: false` to publish a post but exclude it from the Substack syndication feed (`/substack.xml`, see [docs/substack-syndication.md](docs/substack-syndication.md))
- `tldr` is an optional list of 1-5 items, each one short sentence (the limit counts items, not sentences), inline markdown allowed. `layouts/partials/tldr.html` renders it as a TL;DR box between the series nav and the ToC, and `single.md` puts it at the top of the `index.md` alternate; absent or empty renders nothing. Quote an item that starts with `*`, `[` or a backtick, since YAML reads those as syntax
- Any new frontmatter key must also be declared in `static/admin/config.yml` (as `widget: hidden` at minimum). Sveltia CMS only serializes fields it knows about, so an undeclared key is dropped the next time that post is saved through the editor. `scripts/check-cms-fields.sh` fails `make test` if you forget (see [docs/sveltia-cms.md](docs/sveltia-cms.md))

### Content Types

Each category has a distinct purpose, tone, and structure:

| Category | Purpose | Tone | Structure |
| --- | --- | --- | --- |
| `journal` | Conference recaps, event field notes, personal updates | Informal narrative | Intro → sections by day/topic → reflections |
| `deep-dive` | Long-form technical analysis (often cross-posted) | Technical, explanatory | Problem statement → technical walkthrough → conclusion |
| `reflection` | Career/personal essays, lessons learned | Introspective, narrative | Context/motivation → numbered lessons or reflections → takeaways |
| `engineering` | Talk companion articles, technical experiments | Technical with storytelling | Story hook → technical sections → benchmarks/experiments → conclusion |
| `technical-findings` | Tool evaluations, discovery write-ups | Evaluative, practical | Setup → evaluation sections → pros/cons → recommendations |
| `blogmentation` | Documentation-as-blog, how-to tutorials | Tutorial, step-by-step | Problem → solution with code snippets → results |

### Tag Conventions

- Always include `blog` as a tag on posts (every post in `content/posts/`)
- Use lowercase for new tags (`observability`, not `Observability`)
- Existing mixed-case tags (`eBPF`, `JVM`, `nodeJS`) are grandfathered — do not normalize them
- **A tag must never start with `.`.** Hugo urlizes `.Net` to `/tags/.net/`, and Netlify
  drops every dot-prefixed directory from the publish directory (only `.well-known` is
  exempt) — so the page 404s in production while `sitemap.xml` still advertises it and the
  post still links to it. That is exactly what Search Console reported. The tag is now
  stored as `dotnet`, with `content/tags/dotnet/_index.md` carrying `linkTitle: ".Net"` so
  the displayed label is unchanged, and `static/_redirects` 301s the old path. Check #5 in
  `scripts/verify-build.sh` fails the build if a dot-prefixed directory reappears under
  `public/`
- Talks always use `talks` as their first tag

### Filename Conventions

- Use kebab-case slugs: `fosdem-2026.md`, `ice-and-fire.md`
- Do not prefix with dates — the `2024-03-21-` prefix on one post is legacy, do not repeat it
- Multi-part posts: append `-part-2`, `-part-3` to the base slug (e.g., `fantastic-symbols-and-where-to-find-them-part-2.md`)

### Cover and Inline Image Conventions

- Blog posts: local images stored in `static/uploads/`, referenced as `/uploads/filename.jpeg`
- Talks: YouTube thumbnail URLs — `https://img.youtube.com/vi/{VIDEO_ID}/maxresdefault.jpg`
- Always include `alt` text; `caption` is optional

**Every `<img>` on the site must carry `width` and `height`.** This is enforced,
not advisory — `scripts/check-image-sizes.sh` scans the built HTML and fails
`make verify` (and the `build-verify` CI job) if any image ships without
dimensions. `.lighthouserc.yml` asserts `unsized-images` as a hard error on top
of that.

You should never have to think about it, because you should never hand-write an
`<img>`. Write a normal markdown image (`![alt](/uploads/foo.jpeg)`) or set
`cover.image` in frontmatter, and the layouts do the rest:

- `static/uploads/` is mounted into `assets/` as well (`module.mounts` in
  `config.yaml`), so `/uploads/foo.jpeg` still serves the untouched original
  while Hugo can also treat it as a processable resource. **Do not move these
  files into `assets/`** — published posts, Substack imports and posted social
  cards all reference the `/uploads/` URLs.
- Remote images — YouTube thumbnails included — are fetched at build time by
  `resources.GetRemote`, localised, and served from our own origin with a WebP
  srcset. A fetch that fails degrades to the remote URL and is still sized from
  a table of known URL shapes.
- **A remote image from a new host needs a line in `security.http.urls`**
  (`config.yaml`). Hugo's default lets a build fetch any URL a markdown file
  names, and CI builds pull request branches, so the allowlist is scoped to the
  hosts the content actually uses. Without the entry the fetch is denied, the
  image falls back unsized, and `check-image-sizes.sh` fails the build.
- SVG and GIF are published as-is (Hugo's resize flattens an animated GIF).
  SVG dimensions are recovered from the `<svg>` root's `width`/`height` or
  `viewBox`.

When the check does fire, in order of preference: add `cover.width` and
`cover.height` to the post's frontmatter; teach
`layouts/partials/functions/responsive-image.html` the URL shape if it is a
family rather than a one-off; or, last resort, add the src to
`scripts/image-size-allowlist.txt` with a comment saying why it is unknowable.

### Admonitions

GitHub-style alert blockquotes render as tinted admonition boxes with icons (types: `note`, `tip`, `important`, `warning`, `caution`):

```markdown
> [!NOTE]
> Body with **markdown**.

> [!tip] Custom Title
> Obsidian-style custom titles work too.
```

Rendered by `layouts/_default/_markup/render-blockquote.html`, styled in `assets/css/extended/admonitions.css` (light + dark). Regular blockquotes are unaffected. The raw syntax degrades gracefully on GitHub and in the `/index.md` markdown alternates.

- `==text==` is the **marker**: goldmark's mark extension (`config.yaml`) renders it as `<mark>`, and `assets/css/extended/readability.css` draws it as a highlighter-pen stroke in the accent amber (a peach wash on light, deep amber on dark), sweeping in left to right as it scrolls into view unless the reader prefers reduced motion. Use it for the keyword or sentence a reader should remember, at most one per paragraph. **Bold** is ink, carried by weight alone. *Italic* keeps its other jobs and is not a marker: stress on an ordinary word, titles of works, quotations, editorial notes, variables. Like the alert syntax, `==` stays raw in the `/index.md` alternates.

### Talk Frontmatter

Talk titles are prefixed with `"talk: "`. Categories and first tag are always `talks`.

### Static Pages

Standalone pages (`about.md`, `now.md`, etc.) disable metadata display: `comments: false`, `disableShare: true`, `showWordCount: false`, `showReadingTime: false`.

## Prose Quality

Layered defenses against AI-slop prose and walls of text. The voice and style checks below are advisory and never block a merge. The exception is the readability gate (`make readability`, `readability.yml`): it fails a PR when a post that is not in its baseline has an error-level finding. See Readability (ADHD-friendly) below.

- **[AGENTS.md](AGENTS.md)** -- the cross-agent brief (Codex, Cursor, the Copilot cloud agent, Claude): commands, hard rules, the "Writing for ADHD readers" rules and thresholds, the baseline workflow and a pre-PR checklist. Points back here and to `docs/readability.md` for depth.
- **[REVIEW.md](REVIEW.md)** -- voice and prose-quality criteria. Companion to the Vale rules and the `prose-review.yml` workflow.
- **[.claude/skills/kemal-voice/SKILL.md](.claude/skills/kemal-voice/SKILL.md)** -- Anthropic-format skill. Auto-loads when editing files under `content/posts/`, `content/talks/`, `content/notes/`. Encodes tone, banned vocabulary, formulaic openers, patterns to scrutinize, and tone-by-category notes.
- **[.agents/skills/kemal-voice/references/story-playbook.md](.agents/skills/kemal-voice/references/story-playbook.md)** -- how a post is built: the deep-dive arc, a running thread, foreshadowing and callbacks, introducing and explaining every code block, inline sources, what to cut, signature moves from earlier posts, a whimsy budget, and the tooling gotchas below. Read it before drafting or restructuring a post.
- **[.agents/skills/kemal-voice/references/readable-structure.md](.agents/skills/kemal-voice/references/readable-structure.md)** -- shaping a post for skimming readers in the author's voice: headings as signposts, splitting paragraphs where the idea turns, one `==mark==` per section at most, writing the `tldr`, and when not to use a list, each with a before-and-after example.
- **[.claude/commands/write-blog.md](.claude/commands/write-blog.md)** -- `/write-blog <idea> [--guest <host>]`, the end-to-end pipeline from an idea to a draft PR: worktree, story shaping, evidence and real captures, drafting, independent reviews, the quality chain and mechanical gates, Hugo and difit previews, and the approval-gated draft PR. Each revision round is its own commit.
- **[docs/readability.md](docs/readability.md)** -- the "writing for ADHD readers" standard and the one prose check that blocks: `scripts/check-readability.sh` enforces paragraph and section length, a `tldr` on long posts, a ToC suggestion and sparing emphasis (rules RD001-RD005), with pre-standard posts grandfathered in `scripts/readability-baseline.txt`. Run with `make readability`; a PostToolUse hook (`.claude/hooks/readability-nudge.sh`) feeds findings back to agents editing posts.
- **Vale** (`.vale.ini` + `styles/Slop/`) -- runs automatically on every content PR via `prose.yml` (reviewdog inline annotations). Run locally with `make vale`.
- **[.claude/commands/prose-review.md](.claude/commands/prose-review.md)** -- `/prose-review` slash command. Wraps the upstream `code-review` plugin with prose-specific priorities (banned vocab, formulaic openers, em-dash density, do-not-flag list, output format). Single source of truth for the procedure; `prose-review.yml` references it. Invoke locally as `/prose-review owner/repo/pull/N` to review a PR before merging.
- **[.claude/commands/capture.md](.claude/commands/capture.md)** -- `/capture blogmentation [topic]` to draft a short-form solution post (300-800 words, `categories: [blogmentation]`). Use `--weekly` to scan recent Claude Code sessions and surface candidates. Skill at `.agents/skills/blogmentation/SKILL.md`.
- **`prose-review.yml`** -- Claude prose reviewer. Triggered on demand by applying the `prose-review` label to a PR. Follows the procedure in `.claude/commands/prose-review.md` and pulls voice rules from `REVIEW.md` and the `kemal-voice` skill.
- **`claude-code-review.yml`** -- generic code reviewer. Triggered on demand by applying the `claude-review` label.
- **[.github/copilot-instructions.md](.github/copilot-instructions.md)** -- repo-wide Copilot instructions (Chat, the cloud agent and code review), aligned with this file; sends agents to `AGENTS.md`.
- **[.github/instructions/blog-posts.instructions.md](.github/instructions/blog-posts.instructions.md)** -- Copilot path instructions for `content/posts/` and `content/talks/`: the readability checklist with its thresholds, the judgment checks the gate cannot do, the hard-banned vocabulary and openers from `REVIEW.md`, and how to review (about five suggestions with concrete rewrites, voice kept). Self-contained, because Copilot code review is not documented to read `AGENTS.md` or follow links.
- **[.github/instructions/site-readability.instructions.md](.github/instructions/site-readability.instructions.md)** -- Copilot path instructions for `assets/css/**`, `layouts/**` and `config.yaml`: the reading-surface invariants (typography, contrast in both themes, no new JS without a reason, admonitions and the TL;DR box in step, sized images, `prefers-reduced-motion`).

**Target tone:** clear, explanatory, fun, whimsical, honest, open. Take the technical material seriously; do not take yourself seriously. See `REVIEW.md` for the full description.

**Patterns to scrutinize, not preserve:** em-dash parenthetical asides (`— X —`), negative parallelism ("it's not X, it's Y" / "not just X, but Y"), and triadic rhythm all read as AI-flavored when overused. Vale flags the first two at `suggestion` (via `Slop.Density` and `Slop.Parallelism`). Triadic rhythm is review-by-eye. A single instance is fine; clusters are not.

**Before opening a PR with a new post:** run `make prose` and `make readability`. First-time setup: `mise install` (fetches Vale) and `make vale-sync`.

**Story over completeness.** A post that passes every vocabulary rule can still read as a schematic list of facts. Tell it as something we do together, introduce and explain every code block, link sources inline, and move true-but-distracting detail to a backup document. The story playbook above has the details. Chunking for skimming readers serves the story rather than replacing it: split paragraphs and add signpost headings, but never turn a narrative into bullets (`readable-structure.md`).

**Drafting gotchas** (all hit while writing a long post):

- A markdownlint auto-fix (MD010) can turn tabs in code blocks into spaces after an edit. Restore tabs as the last step and check the staged blob: `git show :<path> | grep -c $'\t'`.
- A footnote definition that starts with a link (`[^x]: [text](url)`) makes `layouts/partials/functions/link-index.html` fail the build. Start footnotes with a plain word.
- The site has no Mermaid support; ship diagrams as images in `static/uploads/`.
- `lychee` needs `--root-dir "$PWD/static"` for `/uploads/` links, and GitHub blob pages sometimes answer 503; confirm those with `gh api`.
- macOS ships GNU Make 3.81, which can't parse this Makefile; use `gmake`.
- `hugo server -D -F` previews drafts and future-dated posts.
- `make readability` blocks CI on a new post. Check one post with `bash scripts/check-readability.sh content/posts/<slug>.md`; the PostToolUse hook already runs it after every edit an agent makes to a post.

### Readability (ADHD-friendly)

[docs/readability.md](docs/readability.md) is the canonical standard: posts are shaped for readers with ADHD, which in practice means for everyone reading on a phone between two other things. Do not change its rules or thresholds without changing `scripts/check-readability.sh` in the same PR; `scripts/test-check-readability.sh` fails when the doc's rule table and `--print-config` disagree. Every surface below teaches or applies that one standard:

- **Spec**: `docs/readability.md`. Principles, the rule table, how the gate works, and why bionic reading, justified text and auto-hyphenation are out of scope.
- **Checker**: `scripts/check-readability.sh` (bash and POSIX awk, no mise), run by `make readability` and by `make check`. `--print-config` prints the effective thresholds; `READABILITY_TRACE=1` prints every block's word count.
- **Vale**: `Readability.SentenceLength` (`styles/Readability/`) suggests splitting sentences over forty words. Advisory only.
- **Hook**: `.claude/hooks/readability-nudge.sh`, a PostToolUse hook on `Edit|Write|MultiEdit` of a post. Errors go back to the agent to fix (exit 2), warnings arrive as context, a clean post is silent.
- **CI**: `readability.yml`, blocking, on PRs against any base branch and on `master` pushes that touch posts or the gate.
- **Copilot**: `.github/instructions/blog-posts.instructions.md` (review of posts and talks) and `site-readability.instructions.md` (the reading surface). `.github/copilot-instructions.md` and `AGENTS.md` carry the summary.
- **Review**: REVIEW.md's "Scannability (ADHD-friendly)" section, used by `/prose-review` and `prose-review.yml`.
- **Skills**: `kemal-voice` and its `references/readable-structure.md`; `blogpost`, `blogmentation`, `/write-blog` and `/capture` run `make readability` as a step.
- **Drift guards**: `scripts/test-agent-docs.sh` in `make test` (below).

The rules, at their defaults:

| ID | Rule | Default threshold | Level |
| --- | --- | --- | --- |
| RD001 | Paragraph length (list items don't count; blockquotes and admonitions do) | warning above `READABILITY_PARA_WARN=90` words, error above `READABILITY_PARA_ERROR=150` | warning, error |
| RD002 | Section length between `#` to `####` headings or `---` breaks | warning above `READABILITY_SECTION_WARN=350` words, error above `READABILITY_SECTION_ERROR=600` | warning, error |
| RD003 | A `tldr` on long posts | a body of at least `READABILITY_TLDR_WORDS=1000` words with no `tldr` | error |
| RD004 | A ToC on long multi-section posts | at least `READABILITY_TOC_WORDS=1500` words and `READABILITY_TOC_HEADINGS=3` headings without `showToc: true` | warning |
| RD005 | Sparing emphasis | a bold or `==mark==` span over `READABILITY_EMPHASIS_WORDS=12` words, over `READABILITY_MARKS_PER_PARA=1` mark per paragraph, or over `READABILITY_EMPHASIS_DENSITY=3` spans per hundred words | warning |
| RD000 | Baseline hygiene | a baselined post with no error left, or a line naming a missing file | error |

**Threshold convention.** In guidance files a readability threshold is written only as `NAME=value` inline code, on a line that names its rule ID, and that line spells any other number in words. `scripts/test-agent-docs.sh` checks every such token against `--print-config` and against the rule the doc assigns it, flags stray digits on rule lines, and requires the full set in `AGENTS.md`, this file, `blog-posts.instructions.md` and `readable-structure.md`. A hard-wrapped line that puts a token on a different line from its rule ID fails too; rewrap it. The same script asserts that `.claude/skills` is still the symlink to `.agents/skills` (or, if it ever becomes a real directory, that every pair of skills is byte-identical, with `humanizer` a symlink to `tools/humanizer`), and that every `applyTo` glob in `.github/instructions/` matches a tracked file.

**Baseline and ratchet.** `scripts/readability-baseline.txt` lists the posts that predate the standard; their errors are reported as `[baselined]` warnings. Every new post is unlisted, so its errors fail. The list only shrinks: when you fix a baselined post, delete its line in the same commit, or the gate fails with RD000. A line for a deleted post fails the same way. Never add a post to the baseline to get it past the gate.

**Suppressing a rule.** A comment line applies to the next block: `<!-- readability-ignore RD001 -->`, with several IDs allowed in one comment. Before a heading it covers that section (RD002); before the first block of the body it also covers the whole-post rules. It is a visible decision in the diff; prefer fixing the text.

**Story and chunks.** The voice guide's "story over completeness" and its warning about runs of `**Term**:` bullets do not conflict with the standard's "chunk, list sequences, emphasise sparingly". Chunking serves the story, a post never becomes a listicle, emphasis marks the one load-bearing phrase, and a heading is a signpost written in the author's voice. Say this wherever the two rule sets meet.

**Automatic Copilot review (a user action).** Copilot code review reads `.github/copilot-instructions.md` plus the matching `.github/instructions/*.instructions.md`, and it is not documented to read `AGENTS.md`, which is why those files are self-contained. To have Copilot review every PR, the repository owner adds the "Automatically request Copilot code review" rule to a branch ruleset under Settings → Rules → Rulesets (optionally with "Review new pushes" and "Review draft pull requests"). It needs a Copilot Pro, Pro+, Max, Business or Enterprise plan. Nothing in this repository can turn it on.

**Stacked PRs get reduced CI.** `build.yml`, `lint.yml` and `links.yml` run on pull requests only when the base is `master` (`branches: [master]`). A PR stacked on another branch gets just the workflows without that filter, such as `readability.yml` and `prose.yml`, until it is retargeted to `master`. Run `make check` and `make production && make verify` locally before trusting a stacked PR's checks.

## AI Provenance

`scripts/check-ai-provenance.sh` blocks undisclosed AI-generated content. Unlike
the prose defenses above, this one **is** blocking: it runs in `make test` (so in
`lint.yml`) and on its own via `make provenance`. Full reasoning in
[docs/ai-provenance.md](docs/ai-provenance.md).

- **Images are enforced.** Generative tools sign their output with a C2PA
  manifest carrying an IPTC `digitalSourceType` of `trainedAlgorithmicMedia`.
  That is cryptographic, offline and key-free, so the check byte-scans image
  sources for it (CBOR stores text verbatim inside JUMBF, so no parser is
  needed; `c2patool` is preferred when on `PATH` but deliberately not pinned in
  `mise.toml`). The escape hatch is
  `scripts/ai-provenance-allowlist.txt`, for a generated image that is the
  *subject* of a post rather than decoration.
- **Four `digitalSourceType` values count, and they do not share a suffix** —
  `trainedAlgorithmicMedia`, `compositeWithTrainedAlgorithmicMedia`,
  `compositeSynthetic` and `algorithmicMedia`. Do not infer the set from a
  naming pattern; read the live vocabulary with
  `curl 'https://cv.iptc.org/newscodes/digitalsourcetype/?format=json'`. The
  check shipped matching only the `algorithmicMedia` suffix and let
  `compositeSynthetic` (a GenAI composite) through. `algorithmicallyEnhanced`
  (denoise on a real capture) and bare `composite` ("may or may not be
  generative AI") are excluded on purpose.
- **It scans sources, not `public/`.** Hugo's image processing strips metadata,
  so a manifest in `static/uploads/` leaves no trace in the build. A check
  pointed at the build output would pass everything.
- **Text watermarks are a dormant seam, not a detector.** Claude watermarks its
  text, but detection is key-gated: Anthropic's API is private-preview and
  scoped to EU-mandated regulators and compliance-obligated enterprises, and
  SynthID only reads Google's own output (its public portal has no API and does
  not cover Claude). Nothing at any price reads Claude's text watermark from CI.
  So the check delegates to `WATERMARK_DETECT_CMD`
  (called as `CMD <file>`; exit 0 clean, 10 watermarked, anything else a failure)
  and skips cleanly when unset. **Do not hardcode a guessed endpoint** — no
  vendor has published a shape to code against, and Anthropic's own API
  documentation path 404s. Re-checked 2026-11-30; `docs/ai-provenance.md` says
  what to re-verify and when that claim expires.
- **Anthropic's free [Claude Content Checker](https://claude.com/check-content)**
  reads C2PA Content Credentials on a single **file** — handy for settling an
  argument about one image, and confirmation that the image half of this gate
  targets a real signal. It is not a text-watermark checker.
- **Disclosure, not abstinence.** A watermark hit on a post declaring at least
  one `aiAssisted` item passes. Claude legitimately drafts here
  (`blogmentation`, `the-unwind`, `/capture`), so a gate that fired on the
  intended workflow would just get switched off.
- **Two known gaps in the image half, both left open on purpose:** remote
  images (fetched at build time by `responsive-image.html`) are not scanned,
  and an asset carrying an *external* manifest reference rather than an
  embedded one reads as `clean`. Closing either needs a network fetch inside
  `make test`, and every other suite in `scripts/` is offline by design. Keep
  gated images local, in `static/uploads/`.
- **Heuristic classifiers are deliberately not wired in.** Their false-positive
  rates are fine now, but ~13% of AI text evades them once it imitates a
  specific author's voice — which is what `kemal-voice` is for. The blind spot
  is this repo's actual risk case.

## CI/CD

GitHub Actions workflows:

- **`build.yml`** -- Build & verify on push/PR to master. Runs production build + `verify-build.sh` (which includes `scripts/check-image-sizes.sh` — a build with any unsized `<img>` fails here — and `scripts/check-feed-links.sh` — a build whose feeds carry a root-relative URL fails here), then Lighthouse CI (Performance >= 90, Accessibility >= 97, Best Practices >= 95, SEO >= 97 — `.lighthouserc.yml` is the source of truth). **The Lighthouse step is `continue-on-error`, so no Lighthouse assertion can fail the job** — `error` level in `.lighthouserc.yml` means "reported", not "blocking". `scripts/lighthouse-summary.sh` writes the assertion results into the run summary so a failure is visible on every run, and a score drop on `master` comments on the existing `lighthouse` issue rather than skipping once one is open. That combination is deliberate: the assertions previously ran red for seven weeks with the job green and the issue silent. Both jobs cache `resources/_gen`: covers are processed into WebP srcsets and remote covers are fetched at build time, so a cold cache is slow and a flaky upstream host would otherwise be a build failure. `config.yaml` points Hugo's `getresource` cache into that same directory — its default lives outside the working tree, where nothing persists it.
- **`links.yml`** -- Weekly + push/PR link checking via lychee. Settings shared with
  `make links` / `make links-external` live in `lychee.toml` (accept codes, retries,
  timeout, concurrency, the exclude list and the reason for each exclusion); only
  path-dependent flags stay in the YAML, so the two cannot drift and a link failure
  is reproducible locally. Excludes social platforms that block bots. Auto-creates issue on broken links. Also carries the `security-headers` job (master pushes + weekly cron): `scripts/check-live-headers.sh` asserts the deployed site really serves the `netlify.toml` security headers (a header rule leaves no trace in the build output, so nothing else would notice one going missing), and `scripts/check-repo-access.sh` asserts push access is exactly `kakkoyun` — the invariant CMS sign-in rests on.
- **`main.yml`** -- Daily cron updates `content/notes/_index.md` from Obsidian Publish RSS feed. Do not hand-edit the area between `<!-- NOTE-LIST:START -->` comment tags. It does **not** push to master: `skip_commit: true` plus a branch → PR → squash-merge step, so the `master` ruleset needs no bypass actor. Before merging, the workflow waits for the PR's checks to finish: the ruleset has required CodeQL code-scanning results since its Oct 2026 edit, and a merge attempted while the analysis is still pending is refused with "the base branch policy prohibits the merge" — that refusal left one duplicate open PR per day through November 2026 until the wait was added. A run also closes any `automation/notes-*` PR an earlier failed run left open, so failures self-clean instead of piling up. `enable_keepalive: false` is also deliberate — it defaults to **on** and makes a dummy commit straight to the default branch every ~50 days, a push that appears nowhere in the workflow file.
- **`deploy-scheduled.yml`** -- Daily cron at `00:10 UTC` (+ manual `workflow_dispatch`) that POSTs the Netlify build hook so **future-dated posts go live on their publish day**. The production build omits `--buildFuture` (see `netlify.toml`), so a post merged ahead of its `publishDate` stays hidden until a build runs at/after that date; a push to master only rebuilds when something is pushed, so this cron is what flips scheduled posts visible. A pre-flight `check` job runs `scripts/posts-publishing-today.sh` and skips the Netlify hook entirely when nothing is due, so the cron only consumes a build minute on a publishing day; `workflow_dispatch` bypasses the gate (the human pressing it has already decided). After triggering the build it verifies a *today-dated* post actually went live (same `scripts/posts-publishing-today.sh` + `scripts/check-post-live.sh`) rather than blindly sleeping — Netlify's atomic deploys keep the homepage at 200 off the old build, so reachability alone wouldn't prove freshness. Needs the `NETLIFY_BUILD_HOOK_URL` secret. Use the manual dispatch as a "publish now" button. **This is the publishing mechanism — promotion (below) no longer rebuilds.**
- **`lint.yml`** -- shfmt, ShellCheck, and actionlint, all at the versions pinned in
  `mise.toml` and installed per-job by `jdx/mise-action`, plus `make test` (which includes `scripts/test-check-image-sizes.sh` and `scripts/test-check-feed-links.sh`). Each job asserts the resolved tool version matches the mise pin, so a runner-preinstalled tool shadowing the pin fails loudly. ShellCheck and actionlint emit native GitHub annotations, so findings still appear inline on the PR diff without an action wrapper choosing the binary. The ShellCheck job takes its file list from `make print-shell-files`, i.e. the Makefile's own `SHELL_FILES`; the previous reviewdog step globbed `scripts/*.sh`, so a shell script anywhere else was linted locally but not in CI. Any finding fails the job, matching `make lint`. `make test` includes `scripts/check-admin-csp.sh`, which fails if `static/admin/index.html` is edited without recomputing the inline-script sha256 hashes pinned in the `/admin/*` CSP, and `scripts/check-ai-provenance.sh`, which fails on any image whose C2PA Content Credentials say it was AI-generated (see AI Provenance above). **The `Script tests` job is what makes the provenance gate blocking** — and only while `Script tests` is a required status check in the `master` ruleset. Require that exact name: `lint.yml` is *named* Lint but emits no check called `lint`, so requiring `lint` would wait forever. Before enabling it, note that the automation PRs (daily notes, promotion ledger) are opened with `GITHUB_TOKEN`, which suppresses workflow events — so the required check never runs on them and they become unmergeable. See [docs/ai-provenance.md](docs/ai-provenance.md). It also runs `scripts/test-agent-docs.sh`, the drift guards for the agent and reviewer guidance (see Readability under Prose Quality).
- **`prose.yml`** -- Vale prose lint on `content/**/*.md` PRs. Advisory (does not block). Auto-fires on content paths.
- **`readability.yml`** -- Readability gate (`scripts/check-readability.sh`, standard in `docs/readability.md`) on PRs and `master` pushes touching `content/posts/**` or the gate itself. **Blocking**, unlike the other prose checks: it counts words against fixed thresholds, so a finding is reproducible with `make readability`. Grandfathered posts (`scripts/readability-baseline.txt`) only warn; a baselined post that becomes clean fails until its line is removed (the ratchet). Emits annotations and a per-post metrics table in the run summary. Bash and awk only, no mise.
- **`prose-review.yml`** -- Claude prose review. Label-triggered only (apply `prose-review` to fire). Reads `REVIEW.md` and the `kemal-voice` skill. Advisory.
- **`claude-code-review.yml`** -- Generic code reviewer. Label-triggered only (apply `claude-review` to fire). Advisory.
- **`claude.yml`** -- `@claude` mention handler.
- **`merge-schedule.yml`** -- Auto-merges PRs containing a `/schedule YYYY-MM-DD` (or ISO 8601) directive in the description once the scheduled time has passed. Runs every 6 hours at `:30` plus on `pull_request` events. Used for **series posts** that cross-link each other: Hugo's `publishDate` controls visibility, but the PRs themselves must land on master in the intended order so internal links resolve. `require_statuses_success: true` waits for build + links + prose checks to go green before merging. Add `/schedule 2026-06-08T07:00:00Z` at the bottom of the PR description (ISO 8601 is timezone-safe). Failed merges get the `merge-schedule-failed` label. **Gotcha:** the action's directive parser uses the regex `/(^|\n)\/schedule/` and does **not** respect markdown code fences. Any line in the PR body starting with `/schedule ...` is treated as a directive, even inside a triple-backtick block. Wrap examples in list items (`- \`/schedule ...\``) or otherwise avoid line-starts.

## Key Integrations

- **Netlify:** Deployment platform. `/notes/*` is proxied (200 rewrite) to Obsidian Publish -- do not remove this redirect from `netlify.toml`. `static/_redirects` also exists for additional Netlify redirect rules; keep both files consistent. It carries the legacy-URL 301s too — the pre-Hugo `/blog/posts/YYYY/MM/DD/<slug>` permalinks and `/tags/.net` — which is what keeps Search Console's "Not found (404)" list from refilling.
- **Giscus:** Comments via GitHub Discussions on `kakkoyun/me`. Config in `config.yaml` under `params.giscus`.
- **Plausible + Hakanai:** Dual analytics. Extend via `params.analytics` in `config.yaml`.
- **Renovate:** Auto-updates tool pins in `mise.toml` (dev tools via the native mise manager, `hugo-extended` via a regex manager that pairs with `netlify.toml` so one PR updates both), the pinned mise CLI in workflows, GitHub Actions, and submodules. Weekly schedule (Monday), three-day release cooldown, and automerge once all checks on the PR are green — except MJML majors and Node majors, which wait for a human.
- **Substack:** Blog posts are syndicated to Substack via a dedicated, Substack-tuned RSS feed at `/substack.xml` (output format `substack` in `config.yaml`, template `layouts/index.substack.xml`). Hugo stays canonical; Substack is a one-directional mirror you feed via `Settings → Import`. The feed emits full-text `<content:encoded>` with absolutised image/link URLs and a top "Originally published at" backlink (Substack supports no canonical tag). Opt a post out with `substack: false`. Setup and post-import steps are in [docs/substack-syndication.md](docs/substack-syndication.md).
- **Sveltia CMS:** Git-based content editor served at `/admin/`. `static/admin/index.html` (pinned CDN bundle + matching SRI hash) and `static/admin/config.yml` are hand-maintained -- no Hugo module, no npm dependency, no build step. Auth is a **GitHub App** scoped to this repo alone, whose client ID and secret live in Netlify's OAuth provider (Site settings → Access control → OAuth), so `config.yml` needs no `base_url`. A GitHub App (not a classic OAuth App) on purpose: its user token carries only `app permissions ∩ signer's permissions ∩ where the app is installed`, so a stranger who completes the sign-in flow gets a token that can touch nothing. There is no allowlist inside Sveltia — the repo's push list *is* the allowlist. `netlify.toml` serves a CSP on `/admin/*` (the GitHub token sits in localStorage there); **never add `Cross-Origin-Opener-Policy` to that block** — sign-in is a popup that `postMessage`s the token to `window.opener` and COOP breaks it. **A new frontmatter key must also be declared in `static/admin/config.yml` or the CMS silently drops it on save**; `scripts/check-cms-fields.sh` enforces this via `make test` in CI. See [docs/sveltia-cms.md](docs/sveltia-cms.md).

## Buffer CLI Integration

Social media scheduling via [erickhun/buffer-cli](https://github.com/erickhun/buffer-cli), installed as a git submodule at `tools/buffer-cli/`.

- **Binary:** `~/.local/bin/buffer-cli` (raw upstream binary, macOS ARM64)
- **Wrapper:** `scripts/buffer` → injects `BUFFER_AUTH_TOKEN` from 1Password (`op://Private/Buffer API Token/credential`), then execs `buffer-cli`
- **PATH entry:** `~/.local/bin/buffer` → symlink to `scripts/buffer`
- **Skill:** `~/.claude/skills/buffer/SKILL.md` → global symlink to `tools/buffer-cli/.claude/skills/skill.md` (auto-updates with `make buffer-update`; invoke via `/buffer` in any Claude Code session)
- **1Password:** Token stored at `op://Private/Buffer API Token/credential` in the Personal account (Private vault)

The wrapper pattern means the upstream skill's `buffer get-account` / `buffer post` calls work unmodified. In CI, set `BUFFER_AUTH_TOKEN` directly as an environment variable to skip the `op read` call.

### Social Media Promotion Pipeline

Two paths can promote a post, one active at a time. **See
[docs/promotion.md](docs/promotion.md) for the full runbook.**

- **External feed consumer (active)**: a full-text promotion feed is served at
  `/feed.xml` (`feed` output format in `config.yaml`, template
  `layouts/index.feed.xml`). It lists every `content/posts` post with `promote`
  not false — the same flag `find-promotable-posts.sh` reads. An external system
  consumes it and posts to social media. The feed is stateless: no `promotedAt`,
  no date window; the consumer dedupes.
- **Claude + Buffer workflow (paused)**: `.github/workflows/promote-post.yml`.
  Its nightly `schedule` trigger is commented out (see the `on:` block); the
  manual `workflow_dispatch` stays live. Use the "Run workflow" button to
  promote on demand — blank `post_path` promotes everything due inside the 30-day
  lookback, a specific `post_path` re-promotes one post and ignores the ledger,
  `dry_run` installs a stub `buffer-cli`. Re-enabling the cron is documented in
  the workflow file and in docs/promotion.md.

There is **no push trigger** on the workflow: `claude-code-action` rejects the
`push` event type ("Unsupported event type: push"), so promotion runs only on
`schedule` and `workflow_dispatch` events.

**The window and the `promotedAt` ledger are one mechanism** (Claude + Buffer
path only). The cron used to match `publishDate == today` exactly, which gave
every post a single one-day window: a post merged after its publish day had
passed — written in May, merged in July, published in September is the normal
shape here — or merged after the 6 AM cron on its own publish day, was never
promoted and was not even logged as skipped. The window is now 30 days, which
is only safe because `scripts/record-promotion.sh` appends a timestamp to the
post's `promotedAt` list after a successful run and `find-promotable-posts.sh`
skips anything that has one. Widening the window without the ledger would
re-post the same link every morning for a month; keeping the ledger without the
window would still miss late merges. Both, or neither. **The external consumer
never stamps `promotedAt`** — so a re-enabled cron will see posts the external
system already promoted as still un-promoted (see docs/promotion.md for the
re-enable checklist).

Before posting, a **liveness guard** (`Verify posts are live`) maps each candidate to its
public URL (`content/posts/<slug>.md` → `/posts/<slug>/`) and polls it; a post that is not
reachable is dropped with a warning, so the workflow never posts a link to a 404. The
`/feed.xml` consumer has no equivalent guard: `deploy-scheduled.yml` (00:10 UTC) publishes
before any normal consumer schedule, but a consumer polling right after a merge should
tolerate a not-yet-live link.

All date/draft/ledger validation is deterministic bash in `scripts/find-promotable-posts.sh`,
and the `promotedAt` stamp is written by `scripts/record-promotion.sh` — the workflow needs
`contents: write` to push it back. Claude handles only the creative work: reading the post,
crafting messages, posting to Buffer.

Two known limits, both documented in the scripts: success is only known at step granularity,
so a run that posted to Twitter but failed on LinkedIn still stamps as promoted (recover with
a manual dispatch); and because `content/` is in `BUILD_PATHS` (`scripts/netlify-ignore.sh`),
each stamp commit costs one Netlify rebuild.

Posts go to Twitter + LinkedIn + Bluesky. Twitter/Bluesky use threads (message + link).
LinkedIn includes the link in the main post body.

Two skills shape the writing and are wired into both the local command and the CI workflow:

- **`kemal-voice`** (`.claude/skills/kemal-voice/SKILL.md`) — author voice, banned vocabulary, formulaic openers, patterns to scrutinize. Applied while drafting.
- **`humanizer`** (`.claude/skills/humanizer/SKILL.md`) — AI-pattern detector from [blader/humanizer](https://github.com/blader/humanizer), vendored as a git submodule at `tools/humanizer/` with `.claude/skills/humanizer` as a symlink. Applied as a revision pass after drafting. The CI workflow initialises just this submodule (`tools/humanizer`) before the action runs; sync locally with `make humanizer-update`.

Local: `/project:promote-post content/posts/<slug>.md` in any Claude Code session.

## Shell Script Conventions

`scripts/` is now load-bearing — publishing, promotion, and the frontmatter
ledger all run through it — so the scripts are linted and formatted as strictly
as any other source.

- **Formatting is enforced**, not advisory. `make fmt` formats, `make fmt-check`
  gates, and CI runs the same target with the same pinned shfmt (`mise.toml`).
  Style lives in `.editorconfig` (2-space, indented `case` branches, `||` at line
  start) which shfmt reads directly, so there are no formatter flags anywhere to
  drift out of sync with your editor.
- **`.shellcheckrc` sets `external-sources=true`.** Without it ShellCheck refuses
  to follow `source` and the `# shellcheck source=scripts/lib/frontmatter.sh`
  directives are inert — every caller just reports SC1091 and the shared helpers
  are never checked against how callers actually use them.
- **Scripts are discovered by shebang, not by extension** (`SHELL_FILES` in the
  Makefile). `scripts/buffer` has no `.sh` suffix and was previously linted by
  nothing at all.
- Conventions the tooling assumes, all pre-existing: `#!/usr/bin/env bash`,
  `set -euo pipefail`, quoted expansions, a header comment saying what the script
  is for and listing its env tunables. Deviations from `set -e` are deliberate and
  commented — `check-post-live.sh` and `netlify-ignore.sh` use exit codes as
  signal, and `scripts/lib/frontmatter.sh` sets no flags because it is sourced.
- Shared frontmatter parsing belongs in `scripts/lib/frontmatter.sh`. Do not add
  a fourth copy of the awk block — that duplication is what the library replaced.
- Every script gets a `scripts/test-<name>.sh` companion wired into `make test`.
  The existing suites are self-contained: temp dirs, stubbed commands via env
  seams (`LIVE_PROBE_CMD`), pinned clocks (`TODAY_OVERRIDE`), no network. When a
  script shells out to a tool (as `validate-emails.sh` does to `mjml`), it calls
  the bare name so tests can stub it on `PATH` — the Makefile wraps the call in
  `mise exec --` instead of the script knowing about mise.
- A comment whose first word is `shellcheck` is parsed as a directive and fails
  the lint with SC1073. Reword it — this bites when writing about ShellCheck.

## Commit Style

Prefix with content type when relevant: `post: add profiling guide`, `layout: fix mobile nav`, `ci: update lighthouse thresholds`. Do not mix theme overrides with new articles in the same commit. Minimize JS additions -- the site favors a minimal JS footprint.
