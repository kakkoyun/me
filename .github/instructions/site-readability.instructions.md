---
applyTo: "assets/css/**,layouts/**,config.yaml"
---

# Reading-surface invariants

CSS, layouts and `config.yaml` shape the reading surface of the blog, which is
tuned for readers with ADHD and for anyone reading on a phone. Keep these
invariants unless the PR is about one of them, and say so in a review comment
when a change breaks one.

- Body typography stays as it is: the serif body, its size, its leading and
  its measure (about 70 characters), all set in
  `assets/css/extended/reading.css`. `readability.css` adds structure on top
  and must not override them.
- Text contrast is at least 4.5:1 against its background, in the light theme
  and in the dark one (`:root[data-theme="dark"]`). That covers body text,
  links, `<mark>`, `<strong>`, the TL;DR box and admonitions. A colour change
  needs both themes checked.
- One accent colour: `--accent` in `reading.css`, set once per theme, for links,
  underlines and edge rules. Body text, headings and titles stay ink. A new
  hard-coded hue outside the admonitions is a finding.
- No new JavaScript without a stated reason. Prefer CSS: the reading progress
  bar is CSS-only. Any script stays small, loads only on the page that needs
  it and leaves the page usable without it.
- Admonitions (`layouts/_default/_markup/render-blockquote.html`,
  `admonitions.css`) and the TL;DR box (`layouts/partials/tldr.html`,
  `readability.css`) share one idiom: a panel background and an accent edge.
  Keep them consistent with each other.
- Every `<img>` carries `width` and `height`. Content images go through
  `layouts/partials/functions/responsive-image.html`; don't add another image
  path. The build fails on an unsized image.
- Motion honours `prefers-reduced-motion: reduce`. A new animation or
  transition needs a reduced-motion rule that turns it off. Nothing advances
  on a timer: no auto-advancing carousels or rotating content (WCAG 2.2.2).
- Body text stays left-aligned with a ragged right edge: no
  `text-align: justify` and no `hyphens: auto` on the article body.
- `config.yaml` keeps goldmark's `mark` extension, which renders `==text==`
  as `<mark>`.
- Never edit `themes/PaperMod/`; override in `layouts/` or
  `assets/css/extended/`.

When reviewing, leave few comments, name the invariant a change breaks, and
suggest the concrete fix.
