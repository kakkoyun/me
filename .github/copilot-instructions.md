# Copilot instructions

This repository is Kemal Akkoyun's personal blog: a Hugo static site on the
PaperMod theme (a git submodule), deployed to Netlify and published at
<https://kakkoyun.me>. These instructions apply to the whole repository, for
Copilot Chat, the Copilot cloud agent and Copilot code review.

Two path-specific files add to them, in `.github/instructions/`:

- `blog-posts.instructions.md` for posts and talks: the readability checklist,
  the voice rules and how to review prose.
- `site-readability.instructions.md` for CSS, layouts and `config.yaml`: the
  reading-surface invariants.

Agents: read `AGENTS.md` first. It has the commands, the hard rules and the
readability standard. `CLAUDE.md` has the full detail and the reasons.

## Layout

- `config.yaml` is the only site config (not `hugo.toml`).
- `themes/PaperMod/` is a submodule. Never edit it; override in `layouts/` or
  `assets/css/extended/`.
- Content is flat markdown in `content/posts/`, `content/talks/` and
  `content/notes/`, plus pages such as `about.md`. No page bundles.
- `public/` is gitignored build output. Never edit it or point to it.
- The notes list between `<!-- NOTE-LIST:START -->` and
  `<!-- NOTE-LIST:END -->` in `content/notes/_index.md` is written by
  `.github/workflows/main.yml`. Don't hand-edit it.
- Tool versions are pinned in `mise.toml`; Hugo is `hugo-extended`, mirrored
  into `HUGO_VERSION` in `netlify.toml`.

## Commands

- `make check` before a PR: lint, script tests and the readability gate.
- `make readability` after editing a post; `make prose` runs Vale (advisory).
- `make production`, then `make verify`, for layout, CSS or config changes.
- `make serve-draft` previews drafts and future-dated posts.

## Posts

- Filenames are kebab-case slugs with no date prefix:
  `content/posts/fosdem-2026.md`. One older post has a dated filename; it is
  legacy, so don't copy it.
- Front matter: `title`, `description`, `date` and `publishDate` (always
  both), `categories` (a one-item list), `tags` (always including `blog`),
  optional `tldr` (one to five one-line takeaways), `showToc` and `tocOpen`
  for long technical posts, `draft: true` for work in progress, optional
  `cover` (`image`, `alt`, `caption`) and `series`. Don't quote dates or
  booleans. Never write `promotedAt`; automation owns it.
- A new front matter key must also be declared in `static/admin/config.yml`,
  or the CMS drops it on the next save.
- New tags are lowercase and never start with `.`. Existing mixed-case tags
  (`eBPF`, `JVM`, `nodeJS`) stay.
- Images go in `static/uploads/` and are referenced as `/uploads/name.jpeg`,
  with a plain markdown image (`![alt text](/uploads/name.jpeg)`) or
  `cover.image`. Always write alt text. Never hand-write `<img>`: the render
  hook adds `width` and `height`, and `make verify` fails on an unsized image.
  The site has no Mermaid; ship diagrams as images.
- Code goes in fenced blocks with a language. Highlighting is configured in
  `config.yaml`.
- Site-specific markup: the `sidenote` and `tooltip` shortcodes, GitHub-style
  admonitions (`> [!NOTE]`) and `==text==` for a highlight.
- The voice is clear, explanatory, fun, whimsical, honest and open.
  `REVIEW.md` has the rules.

## Layouts and CSS

- Head additions go in `layouts/partials/extend_head.html`. Comments are
  Giscus, configured under `params.giscus`; analytics are Plausible and
  Hakanai, under `params.analytics`.
- Every content image goes through
  `layouts/partials/functions/responsive-image.html`. Don't add another image
  path.
- Keep JavaScript minimal and justify any addition. Avoid inline styles.
- Keep heading levels in order, without skipping one.
- `netlify.toml` proxies `/notes/*` to Obsidian Publish. Keep that redirect,
  and keep `static/_redirects` consistent with it.

## Commits and pull requests

- Prefix commits with the kind of change: `post:`, `layout:`, `ci:`, `docs:`.
  Don't mix theme overrides and a new post in one commit.
- For a layout change, explain its accessibility and performance impact in the
  PR description.
- Ask before adding a shortcode, an analytics provider or a dependency.
