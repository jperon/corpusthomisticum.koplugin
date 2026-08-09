-- Builds a multi-chapter EPUB3 out of the chapter list catalog.buildWork
-- returns: one XHTML file per chapter, and a nav.xhtml whose table of
-- contents mirrors the site's own Liber/Distinctio nesting.

Archiver = require "ffi/archiver"
logger = require "logger"
util = require "util"
_ = require "gettext"

epub = {}

epub.STYLESHEET = [[
body { margin: 0; padding: 0; text-align: justify; }
h1 { text-align: center; font-size: 1.2em; margin: 1em 0; }
h2 { text-align: center; font-size: 1.05em; margin: 1em 0; }
p { margin: 0.4em 0; text-indent: 1.2em; }
.ref { font-size: 0.8em; vertical-align: super; }
]]

CONTAINER_XML = [[<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>]]

esc = (text) ->
    return "" unless text
    text = text\gsub "&", "&amp;"
    text = text\gsub "<", "&lt;"
    (text\gsub ">", "&gt;")

-- Only characters that would break a filename; the title stays readable.
epub.suggestedFilename = (title) ->
    name = util.getSafeFilename (title or "opus"), nil, 100
    name .. ".epub"

epub.chapterFile = (i) -> "content-#{i}.xhtml"

-- Renders one heading per heading_path segment that diverges from the
-- previous chapter's (pathHeadings), then the chapter's own title one
-- level deeper, then its body with any internal Liber/Caput/Quaestio/
-- Articulus markers turned into anchored headings continuing that same
-- depth — so a reader's outline mirrors nav.xhtml's own nesting instead of
-- putting every chapter's title at the same <h1>.
epub.buildChapterXhtml = (chapter, prev_path) ->
    path = chapter.heading_path or {}
    title_level = #path + 1
    title_level = 6 if title_level > 6
    body = epub.applyStructureHeadings chapter.body, chapter.structure or {}, title_level

    heading_lines = {}
    for h in *epub.pathHeadings path, prev_path
        level = h.level > 6 and 6 or h.level
        table.insert heading_lines, '<h' .. level .. '>' .. esc(h.text) .. '</h' .. level .. '>'
    table.insert heading_lines, '<h' .. title_level .. '>' .. esc(chapter.title) .. '</h' .. title_level .. '>'

    table.concat {
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" '
        'xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="la">\n<head>\n<title>'
        esc chapter.title
        '</title>\n<link rel="stylesheet" type="text/css" href="style.css"/>\n'
        "</head>\n<body>\n"
        table.concat(heading_lines, "\n")
        "\n"
        body
        "\n</body>\n</html>"
    }

epub.buildOpf = (title, chapters, source_url) ->
    manifest, spine = {}, {}
    for i = 1, #chapters
        table.insert manifest, '<item id="c' .. i .. '" href="' .. epub.chapterFile(i) ..
            '" media-type="application/xhtml+xml"/>'
        table.insert spine, '<itemref idref="c' .. i .. '"/>'
    table.concat {
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" '
        'unique-identifier="bookid">\n'
        '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">\n'
        '<dc:identifier id="bookid">'
        esc source_url or ("corpusthomisticum:" .. tostring title)
        "</dc:identifier>\n<dc:title>"
        esc title
        "</dc:title>\n<dc:language>la</dc:language>\n"
        "<dc:creator>Thomas de Aquino</dc:creator>\n"
        "<dc:source>"
        esc source_url or ""
        "</dc:source>\n"
        '<meta property="dcterms:modified">'
        os.date "!%Y-%m-%dT%H:%M:%SZ"
        "</meta>\n</metadata>\n<manifest>\n"
        '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" '
        'properties="nav"/>\n'
        table.concat manifest, "\n"
        '\n<item id="css" href="style.css" media-type="text/css"/>\n'
        "</manifest>\n<spine>\n"
        table.concat spine, "\n"
        "\n</spine>\n</package>"
    }

-- Length of the shared leading segments of two lists of strings — used to
-- avoid re-opening/re-emitting heading_path levels a chapter shares with
-- its predecessor, both in nav.xhtml (buildNavList) and in each chapter's
-- own xhtml (pathHeadings).
epub.commonPrefixLen = (a, b) ->
    common = 0
    while common < #a and common < #b and a[common + 1] == b[common + 1]
        common += 1
    common

-- The heading_path segments (1-indexed level, text) that a chapter should
-- render as its own <hN> before its title: only the segments that diverge
-- from the previous chapter's path, so a run of chapters sharing an
-- ancestor heading (e.g. every capitulum of the same opusculum) does not
-- repeat that heading's text on every single page.
epub.pathHeadings = (path, prev_path) ->
    common = epub.commonPrefixLen path, prev_path
    headings = {}
    for level = common + 1, #path
        table.insert headings, { level: level, text: path[level] }
    headings

-- Rewrites each internal <DIV CLASS="B|C|D|E|G"> marker (parser.parseStructure's
-- output) into an anchored heading, one level per nesting depth below
-- base_level (the chapter's own title level, so the first internal marker
-- starts one level deeper). Walks in document order so ids ("s1", "s2", …)
-- stay stable and readable; a marker whose raw text can't be found again
-- (should not happen — raw is a verbatim slice of this same body) is left
-- untouched and gets no id, rather than erroring.
epub.applyStructureHeadings = (body, structure, base_level) ->
    return body if #structure == 0
    counter, cursor = 0, 1
    walk = nil
    walk = (nodes, depth) ->
        for node in *nodes
            start_pos, end_pos = body\find(node.raw, cursor, true)
            if start_pos
                counter += 1
                node.id = "s" .. counter
                node.level = base_level + depth
                node.level = 6 if node.level > 6
                replacement = '<h' .. node.level .. ' id="' .. node.id .. '">' ..
                    esc(node.label) .. '</h' .. node.level .. '>'
                body = body\sub(1, start_pos - 1) .. replacement .. body\sub(end_pos + 1)
                cursor = start_pos + #replacement
            walk node.children, depth + 1
    walk structure, 1
    body

-- Nested <li> entries for a chapter's internal structure (Quaestio,
-- Articulus, …), each linking to the anchored heading applyStructureHeadings
-- produced inside that chapter's own xhtml file — so browsing to "Articulus
-- 3" jumps straight to it without needing a separate file. A node without
-- an id (its raw marker text wasn't found in the body — see
-- applyStructureHeadings) is skipped rather than emitting a dead link.
epub.buildStructureList = (nodes, chapter_file) ->
    lines = {}
    for node in *nodes
        continue unless node.id
        table.insert lines, '<li><a href="' .. chapter_file .. '#' .. node.id .. '">' ..
            esc(node.label) .. '</a>'
        children = epub.buildStructureList node.children, chapter_file
        if #children > 0
            table.insert lines, '<ol>'
            for line in *children
                table.insert lines, line
            table.insert lines, '</ol>'
        table.insert lines, '</li>'
    lines

-- Builds the nested <ol> of nav.xhtml from the chapters' heading_path,
-- opening/closing a level of <li><ol> whenever the path diverges from the
-- previous chapter's, so the table of contents mirrors the site's own
-- Liber/Distinctio grouping instead of a flat list.
epub.buildNavList = (chapters) ->
    lines, prev_path = {}, {}
    for i, chapter in ipairs chapters
        path = chapter.heading_path or {}
        common = epub.commonPrefixLen path, prev_path
        for _j = #prev_path, common + 1, -1
            table.insert lines, "</ol></li>"
        for j = common + 1, #path
            table.insert lines, "<li><span>" .. esc(path[j]) .. "</span><ol>"
        structure_lines = epub.buildStructureList chapter.structure or {}, epub.chapterFile(i)
        if #structure_lines > 0
            table.insert lines, '<li><a href="' .. epub.chapterFile(i) .. '">' ..
                esc(chapter.title) .. "</a>"
            table.insert lines, '<ol>'
            for line in *structure_lines
                table.insert lines, line
            table.insert lines, '</ol>'
            table.insert lines, '</li>'
        else
            table.insert lines, '<li><a href="' .. epub.chapterFile(i) .. '">' ..
                esc(chapter.title) .. "</a></li>"
        prev_path = path
    for _j = #prev_path, 1, -1
        table.insert lines, "</ol></li>"
    table.concat lines, "\n"

epub.buildNav = (title, chapters) ->
    table.concat {
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" '
        'xmlns:epub="http://www.idpf.org/2007/ops">\n<head><title>'
        esc title
        '</title></head>\n<body>\n<nav epub:type="toc"><ol>\n'
        epub.buildNavList chapters
        "\n</ol></nav>\n</body>\n</html>"
    }

-- Writes the EPUB at path. Returns true, or false plus a message.
epub.build = (title, chapters, path, source_url) ->
    return false, _("Nothing to write") unless chapters and #chapters > 0

    ok, cre = pcall require, "libs/libkoreader-cre"
    balance = (xhtml) ->
        return xhtml unless ok and cre and cre.getBalancedHTML
        -- crengine chokes on unbalanced markup; belt-and-braces pass.
        balanced = cre.getBalancedHTML xhtml, 0x0
        (balanced and balanced != "") and balanced or xhtml

    -- Rendered before buildNav: applyStructureHeadings (inside
    -- buildChapterXhtml) assigns each structure node's id/level as a side
    -- effect, and buildNav's nested <li> entries need those ids to exist.
    xhtmls, prev_path = {}, {}
    for chapter in *chapters
        table.insert xhtmls, epub.buildChapterXhtml chapter, prev_path
        prev_path = chapter.heading_path or {}

    writer = Archiver.Writer\new{}
    tmp_path = path .. ".tmp"
    unless writer\open tmp_path, "epub"
        return false, _("Could not create the EPUB file")

    mtime = os.time!
    -- "mimetype" must come first and be stored uncompressed.
    writer\setZipCompression "store"
    writer\addFileFromMemory "mimetype", "application/epub+zip", mtime
    writer\setZipCompression "deflate"
    writer\addFileFromMemory "META-INF/container.xml", CONTAINER_XML, mtime
    writer\addFileFromMemory "OEBPS/content.opf", epub.buildOpf(title, chapters, source_url), mtime
    writer\addFileFromMemory "OEBPS/nav.xhtml", epub.buildNav(title, chapters), mtime
    writer\addFileFromMemory "OEBPS/style.css", epub.STYLESHEET, mtime
    for i, xhtml in ipairs xhtmls
        writer\addFileFromMemory "OEBPS/" .. epub.chapterFile(i), balance(xhtml), mtime
    writer\close!

    os.remove path
    unless os.rename tmp_path, path
        os.remove tmp_path
        return false, _("Could not save the EPUB file")
    logger.dbg "corpusthomisticum: wrote", path
    true

epub
