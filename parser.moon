-- Pure parsing helpers for corpusthomisticum.org pages. No network, no UI:
-- everything here is a plain function over strings, so it can be
-- unit-tested offline.

parser = {}

-- ---------------------------------------------------------------- entities --

-- The site declares ISO-8859-1: named entities are decoded to UTF-8, and any
-- raw high byte left over is treated as an ISO-8859-1 codepoint (which is,
-- by construction, numerically equal to the Unicode codepoint) and encoded
-- to UTF-8 too.
ENTITIES =
    quot: '"', apos: "'", lt: "<", gt: ">", amp: "&"
    nbsp: "\194\160", laquo: "«", raquo: "»", ldquo: "“", rdquo: "”"
    lsquo: "‘", rsquo: "’", hellip: "…", mdash: "—", ndash: "–"
    copy: "©", reg: "®", deg: "°", sect: "§", para: "¶", middot: "·"
    aacute: "á", agrave: "à", acirc: "â", auml: "ä", atilde: "ã", aring: "å"
    aelig: "æ", ccedil: "ç", eacute: "é", egrave: "è", ecirc: "ê", euml: "ë"
    iacute: "í", igrave: "ì", icirc: "î", iuml: "ï", ntilde: "ñ"
    oacute: "ó", ograve: "ò", ocirc: "ô", ouml: "ö", otilde: "õ", oslash: "ø"
    uacute: "ú", ugrave: "ù", ucirc: "û", uuml: "ü", yacute: "ý", yuml: "ÿ"
    Aacute: "Á", Agrave: "À", Acirc: "Â", Auml: "Ä", Atilde: "Ã", Aring: "Å"
    AElig: "Æ", Ccedil: "Ç", Eacute: "É", Egrave: "È", Ecirc: "Ê", Euml: "Ë"
    Iacute: "Í", Igrave: "Ì", Icirc: "Î", Iuml: "Ï", Ntilde: "Ñ"
    Oacute: "Ó", Ograve: "Ò", Ocirc: "Ô", Ouml: "Ö", Otilde: "Õ", Oslash: "Ø"
    Uacute: "Ú", Ugrave: "Ù", Ucirc: "Û", Uuml: "Ü", Yacute: "Ý"
    szlig: "ß", euro: "€", pound: "£", times: "×"
    -- Latin ordinals ("Iª", "IIIª pars"…) are all over the site's own
    -- titles and headings.
    ordf: "ª", ordm: "º"

floor = math.floor

codepointToUtf8 = (cp) ->
    return "" unless cp and cp > 0 and cp < 0x110000
    if cp < 0x80
        string.char cp
    elseif cp < 0x800
        string.char 0xC0 + floor(cp / 0x40), 0x80 + cp % 0x40
    elseif cp < 0x10000
        string.char 0xE0 + floor(cp / 0x1000), 0x80 + floor(cp % 0x1000 / 0x40),
            0x80 + cp % 0x40
    else
        string.char 0xF0 + floor(cp / 0x40000), 0x80 + floor(cp % 0x40000 / 0x1000),
            0x80 + floor(cp % 0x1000 / 0x40), 0x80 + cp % 0x40

-- Decodes named/numeric HTML entities, then any remaining raw byte >= 0x80
-- as ISO-8859-1. The result is plain UTF-8 text, not markup.
parser.decodeLatin1 = (text) ->
    return text unless text
    -- Raw bytes first: entity substitution below inserts genuine UTF-8, which
    -- this byte-by-byte pass would otherwise mangle by re-encoding it.
    text = text\gsub "[\128-\255]", (byte) -> codepointToUtf8 string.byte byte
    text = text\gsub "&#[xX](%x+);", (hex) -> codepointToUtf8 tonumber hex, 16
    text = text\gsub "&#(%d+);", (dec) -> codepointToUtf8 tonumber dec
    (text\gsub "&(%a+);", (name) -> ENTITIES[name] or "&#{name};")

-- Strips tags and collapses whitespace: used for titles and link labels.
parser.textOf = (html) ->
    return "" unless html
    text = html\gsub "<[^>]*>", ""
    text = parser.decodeLatin1 text
    text = text\gsub "%s+", " "
    text\match("^%s*(.-)%s*$") or ""

-- ------------------------------------------------------------- catalog tree --

-- iopera.html lists, in document order: category headers (an anchored
-- <SPAN CLASS="uno">), work/part titles at any of the "uno"/"cuatro"/"cinco"
-- levels (unanchored), and leaves as <TD><SPAN CLASS="negra"|"falsa">
-- <A HREF=…>label</A></SPAN></TD> pairs in a two-column table. A heading's
-- children are every leaf and deeper heading that follows it, up to the next
-- heading at the same or a shallower level.
HEADING_RANK = { uno: 1, cuatro: 2, cinco: 3 }

parser.parseCatalog = (html) ->
    return {} unless html
    -- gmatch can't interleave several patterns, so every kind of event
    -- (anchored heading, unanchored heading, leaf) is matched separately and
    -- tagged with its byte offset, then merged back into document order.
    positioned = {}
    for pos, anchor, label in html\gmatch '()<A NAME="([^"]*)"><SPAN CLASS="%a+">(.-)</SPAN></A>'
        -- A category anchor always outranks plain work/part titles, even
        -- though both happen to use the same "uno" CSS class.
        table.insert positioned, { pos: pos, kind: "heading", anchor: anchor,
            rank: 0, label: parser.textOf label }
    for pos, class_name, label in html\gmatch '()<TD COLSPAN="2"><SPAN CLASS="(%a+)">(.-)</SPAN></TD>'
        -- "seis" is not an editorial heading: it is the decorative link to an
        -- external Adobe Flash "Schema operis" applet that some works have
        -- alongside their real table of contents (e.g. right after "Summa
        -- Theologiae" itself). Treating it as a heading swallows every leaf
        -- that follows into this dead-end node instead of its real parent.
        continue if class_name == "falsa" or class_name == "seis"
        table.insert positioned, { pos: pos, kind: "heading",
            rank: HEADING_RANK[class_name] or 1, label: parser.textOf label }
    for pos, class_name, url, label in html\gmatch '()<SPAN CLASS="(%a+)"><A HREF="([^"]+)">(.-)</A></SPAN>'
        continue unless class_name == "negra" or class_name == "falsa"
        table.insert positioned, { pos: pos, kind: "leaf", url: url,
            label: parser.textOf(label), is_note: class_name == "falsa" }
    table.sort positioned, (a, b) -> a.pos < b.pos

    root = { children: {} }
    -- One stack slot per currently open heading, root included at index 0.
    stack = { root }
    stack_rank = { 0 }
    for event in *positioned
        if event.kind == "heading"
            node = { label: event.label, anchor: event.anchor, children: {} }
            while #stack > 1 and stack_rank[#stack] >= event.rank
                table.remove stack
                table.remove stack_rank
            table.insert stack[#stack].children, node
            table.insert stack, node
            table.insert stack_rank, event.rank
        else
            table.insert stack[#stack].children, { label: event.label, url: event.url,
                is_note: event.is_note or nil }
    root.children

-- ------------------------------------------------------------ document page --

-- The page opens with a <DIV CLASS="centro"> header (portrait, edition
-- credit, index/next-page icons) that holds no nested <DIV>, so its first
-- </DIV> closes it. Most pages then have a <DIV CLASS="G"> section title
-- (e.g. "Prooemium") before the text; some (e.g. the "Primae redactiones"
-- fragments) go straight into the text without one. Either way, the body
-- runs up to the <DIV CLASS="centro"> footer that follows.
parser.parseDocument = (html, url) ->
    return nil, "empty document" unless html and #html > 0
    header_start = html\find '<DIV CLASS="centro">'
    return nil, "no page header found" unless header_start
    body_start = html\find "</DIV>", header_start, true
    return nil, "no page header found" unless body_start
    body_start += 6

    title = nil
    heading_start, heading_end, heading = html\find '^%s*<DIV CLASS="G">(.-)</DIV>', body_start
    if heading_start
        title = parser.textOf heading
        body_start = heading_end + 1
    else
        title = parser.textOf html\match '<TITLE>(.-)</TITLE>'
        title = title\gsub "^Thomas de Aquino,%s*", ""

    footer_start = html\find '<DIV CLASS="centro">', body_start, true
    raw = footer_start and html\sub(body_start, footer_start - 1) or html\sub(body_start)

    body = parser.decodeLatin1 raw
    body = body\match("^%s*(.-)%s*$") or ""
    { :url, :title, :body }

-- ------------------------------------------------------------ body structure --

-- Beyond a page's own title (already consumed by parseDocument when it
-- leads the body), corpusthomisticum.org marks internal editorial units
-- with unanchored DIVs: "B" (Liber/Pars), "C" (Caput), "D" (Quaestio or
-- Lectio, depending on the work), "E" (Articulus), and "G" (Prooemium,
-- reappearing in depth as the proem of a Quaestio/Articulus, not just at
-- the top of the page). Not every work uses every letter — a commentary
-- goes straight from "B" to "D" with no "C" — so nesting is driven by a
-- fixed rank per letter and a stack, exactly like parser.parseCatalog
-- nests "uno"/"cuatro"/"cinco": a marker closes every open level whose
-- rank is >= its own. "G" and "E" share a rank so a Prooemium and the
-- Articulus that follows it end up as siblings under the same Quaestio,
-- rather than the Articulus nesting under the Prooemium.
BODY_RANK = { B: 1, C: 2, D: 3, E: 4, G: 4 }

parser.parseStructure = (body) ->
    return {} unless body
    positioned = {}
    for pos, class_name, label in body\gmatch '()<DIV CLASS="([BCDEG])">(.-)</DIV>'
        table.insert positioned, { pos: pos, class: class_name, rank: BODY_RANK[class_name],
            label: parser.textOf(label), raw: '<DIV CLASS="' .. class_name .. '">' .. label .. '</DIV>' }
    return {} if #positioned == 0

    root = { children: {} }
    stack = { root }
    stack_rank = { 0 }
    for event in *positioned
        node = { label: event.label, class: event.class, raw: event.raw, children: {} }
        while #stack > 1 and stack_rank[#stack] >= event.rank
            table.remove stack
            table.remove stack_rank
        table.insert stack[#stack].children, node
        table.insert stack, node
        table.insert stack_rank, event.rank
    root.children

parser
