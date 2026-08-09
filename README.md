# corpusthomisticum.koplugin

Browse and download the complete works of Thomas Aquinas from
[corpusthomisticum.org](https://www.corpusthomisticum.org) (the Alarcón /
Fundación Tomás de Aquino edition), converted to EPUB on the device.

The site is legacy HTML from the 1990s (tables, ISO-8859-1, uppercase tags),
and its own index (`iopera.html`) references *pages*, not works — the Summa
Theologiae alone is split across roughly 140 of them. This plugin rebuilds
the work/section hierarchy from that index and, when a whole work or section
is picked, downloads every page under it and assembles a single
multi-chapter EPUB, with a table of contents mirroring the site's own
Liber/Distinctio grouping.

Unlike `vatican.koplugin` (its sibling in this same `custom_plugins/`, and
the template this plugin follows), there is no language to pick: the site
and its texts are entirely in Latin, and **so is this plugin's own
interface** — there is nothing to translate away from.

## Installing

Custom plugins live outside `plugins/`, so KOReader must be told where to
look:

    Menu → Settings → Plugin management → (long press) → extra plugin paths

Add the `custom_plugins` directory of this repository, then enable *Corpus
Thomisticum*.

## Using it

* **Percurrere opera** (Browse) — category → work → (Liber → Distinctio →)
  page. Any level with children offers "↓ Deprome … totum in EPUB" to
  download everything under it as one book; a leaf page downloads on its
  own as a single-chapter EPUB.
* **Aperire nexum…** (Open a link) — paste the URL of a single page.

## How the site is read

There is no API, so the plugin parses what the site itself renders.

| Need | Source |
| --- | --- |
| Work/section hierarchy | `iopera.html`: an anchored `<SPAN CLASS="uno">` is a top-level category, an unanchored `"uno"`/`"cuatro"`/`"cinco"` heading is a work or part, and `<TD><SPAN CLASS="negra"|"falsa"><A HREF=…>` pairs are the leaf pages |
| Page body | between a page's `<DIV CLASS="G">` section title and the `<DIV CLASS="centro">` footer that follows it |
| Internal structure (Liber/Caput/Quaestio/Lectio/Articulus) | `<DIV CLASS="B"\|"C"\|"D"\|"E"\|"G">` markers inside the page body, turned into anchored headings and nested `nav.xhtml` entries pointing into the same chapter file — no extra files |
| Encoding | the site declares ISO-8859-1: named entities are decoded, and any remaining raw byte ≥ 0x80 is re-encoded from Latin-1 to UTF-8 |

`CLASS="falsa"` entries (editorial notes, e.g. "Nota editoris") are excluded
from whole-work downloads but stay reachable individually while browsing.

## Caching

The index and every fetched page are cached under `<data dir>/cache/corpusthomisticum`
for 30 days — the site essentially never changes — and can be cleared or
force-refreshed from the plugin menu. Downloading a large work (e.g. the
Summa Theologiae) re-uses the per-page cache, so retrying after a partial
failure does not re-fetch pages already read.

## Development

The sources are MoonScript, compiled at load time by the vendored
`moonscript/` (as with the other plugins in `custom_plugins/`). To
syntax-check them without starting KOReader:

    luajit moonc.lua *.moon

Offline unit tests — the parser (`parser.moon`) and the pure EPUB-rendering
helpers (`epub.moon`); `catalog.moon` and the plugin menu wiring stay
untested here, as network/UI orchestration (same split as `vatican.koplugin`):

    busted spec/unit/parser_spec.lua spec/unit/epub_spec.lua

And to try the plugin by hand:

    nix run .#run
