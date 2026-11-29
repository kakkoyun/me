{{- /* Markdown alternate for single pages (`index.md` on any URL).
       A front matter `tldr` list is emitted as a blockquote above the body,
       mirroring layouts/partials/tldr.html. Without `tldr` the output is
       exactly "# Title", a blank line, then the raw body. Every action below
       trims its own newline, so keep that byte-for-byte when editing. */ -}}
# {{ .Title }}

{{ $raw := .Params.tldr -}}
{{ if and $raw (not (reflect.IsSlice $raw)) }}{{ $raw = slice $raw }}{{ end -}}
{{ $items := slice -}}
{{ range $raw }}{{ with trim (string .) " \t\r\n" }}{{ $items = $items | append (replace . "\n" " ") }}{{ end }}{{ end -}}
{{ with $items }}> **TL;DR**
>
{{ range . }}> - {{ . }}
{{ end }}
{{ end -}}
{{ .RawContent }}
