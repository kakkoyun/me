{{- /* Markdown alternate for single pages (`index.md` on any URL).
       A front matter `tldr` list is emitted as a blockquote above the body,
       mirroring layouts/partials/tldr.html; both take their items from
       functions/tldr-items.html. Without `tldr` the output is exactly
       "# Title", a blank line, then the raw body. Every action below trims
       its own newline, so keep that byte-for-byte when editing. */ -}}
# {{ .Title }}

{{ with partial "functions/tldr-items.html" . }}> **TL;DR**
>
{{ range . }}> - {{ replace . "\n" " " }}
{{ end }}
{{ end -}}
{{ .RawContent }}
