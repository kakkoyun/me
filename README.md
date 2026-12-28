# me

[![Netlify Status](https://api.netlify.com/api/v1/badges/823ca2f7-48b6-4cb1-ae9c-e9340ac7d7d3/deploy-status)](https://app.netlify.com/sites/kakkoyun/deploys)
[![Hugo PaperMod](https://img.shields.io/badge/theme-hugo--PaperMod-3eaf7c)](https://github.com/adityatelange/hugo-PaperMod)

Source for [kakkoyun.me](https://kakkoyun.me) personal website including blog posts.

## Quick Start

Clone the repo and run the one-shot setup (wraps `check-hugo` for auto-install + theme init):

```shell
make local-setup
```

Then start the dev server:

```shell
make serve
```

Or include drafts & future-dated content:

```shell
make serve-draft
```

### Manual (alternative) setup

If you prefer manual steps:

```shell
git submodule update --init --recursive
```

Update the theme later with:

```shell
git submodule update --remote --merge
```

## Creative writing tools

The project-level `.mcp.json` gives Claude Code tools for finding references,
checking analytics, and adding visual material:

| Server | Use |
| --- | --- |
| `meme` | Search meme templates and create captioned images |
| `giphy` | Search rated GIFs and stickers |
| `readwise` | Search highlights and Reader documents |
| `plausible` | Query site analytics |
| `fal` | Find and run generative-media models |
| `pexels` | Search stock photos and videos |
| `pixabay` | Search stock photos, illustrations, vectors, and videos |

The credential-backed servers require Node.js 20 or newer and the 1Password
CLI. Their API keys remain as `op://` references and are resolved only when each
server starts. Clones outside the author's 1Password account must replace those
references and the `--account` value.

Run `claude`, open `/mcp`, approve the project servers, and authenticate Readwise.
`claude mcp list` shows their connection status.

Download selected media into `static/uploads/` instead of depending on remote
URLs. Keep the provider attribution with the image and add descriptive cover alt
text. fal model execution can incur charges, so check pricing first.

## What does it include?

* Overview page
* Blogposts
* Archive page
* Search functionality
* Multilingual support
* Light/Dark mode
* Netlify deployment

## Makefile Commands

This project includes a Makefile for common Hugo operations:

```shell
# Build the site
make build

# Run local development server
make serve

# Run server with drafts
make serve-draft

# Deploy to Netlify
make netlify-deploy
```

Run `make help` to see all available commands.

## Troubleshooting Local Preview

| Symptom | Likely Cause | Fix |
|---------|--------------|-----|
| Blank site / theme templates missing | Theme submodule not initialized | `make local-setup` or `git submodule update --init --recursive` |
| Image processing fails on WebP | Hugo without a WebP encoder (a standard build older than v0.153.0) | Run `mise install`; `make check-hugo` asserts the pinned Hugo lists libwebp in `hugo env` |
| Base URL links point to production domain when testing | `baseurl` + `canonifyUrls: true` in `config.yaml` | Run with a local override: `hugo server -D --baseURL http://localhost:1313 --canonifyURLs=false` if needed |
| 404s for newly added content | Draft or future-dated content | Use `make serve-draft` |
| Version mismatch warning | Installed Hugo != the `mise.toml` pin | Run `mise install`, or `make update-version` to bump the pin |

### Verifying Hugo & Theme

Check Hugo version & theme presence:

```shell
hugo version
test -f themes/PaperMod/theme.toml && echo THEME_OK || echo THEME_MISSING
```

### Clean Rebuild

Sometimes caches cause confusion:

```shell
make clean && make serve
```

## Updating Hugo Version

```shell
make update-version
```

This updates the `hugo-extended` pin in `mise.toml` and synchronizes `netlify.toml`.

## What open source tools I have used to build this?

* [Hugo](https://gohugo.io/overview/introduction/)
* Theme [Hugo PaperMod](https://github.com/adityatelange/hugo-PaperMod), with type and palette from [Typo](https://github.com/tomfran/typo)
* [Netlify](https://netlify.com/) for hosting and deployment

## Can I copy the code for my own website?

Of course, all except blog content is licensed with Apache 2 license.

## Documentation

For detailed information about the PaperMod theme configuration and features, see the [documentation](documentation.md) file.

- [Sveltia CMS](docs/sveltia-cms.md) -- the `/admin/` content editor: auth, the frontmatter-key guard, and rollback.
- [Substack syndication](docs/substack-syndication.md) -- the `/substack.xml` mirror feed.

## License and Copyright

This project is licensed under the [Apache License 2.0](LICENSE).
