local Archiver = require("ffi/archiver")
local logger = require("logger")
local util = require("util")
local _ = require("gettext")
local epub = { }
epub.STYLESHEET = [[body { margin: 0; padding: 0; text-align: justify; }
h1 { text-align: center; font-size: 1.2em; margin: 1em 0; }
h2 { text-align: center; font-size: 1.05em; margin: 1em 0; }
p { margin: 0.4em 0; text-indent: 1.2em; }
.ref { font-size: 0.8em; vertical-align: super; }
]]
local CONTAINER_XML = [[<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>]]
local esc
esc = function(text)
  if not (text) then
    return ""
  end
  text = text:gsub("&", "&amp;")
  text = text:gsub("<", "&lt;")
  return (text:gsub(">", "&gt;"))
end
epub.suggestedFilename = function(title)
  local name = util.getSafeFilename((title or "opus"), nil, 100)
  return name .. ".epub"
end
epub.chapterFile = function(i)
  return "content-" .. tostring(i) .. ".xhtml"
end
epub.buildChapterXhtml = function(chapter, prev_path)
  local path = chapter.heading_path or { }
  local title_level = #path + 1
  if title_level > 6 then
    title_level = 6
  end
  local body = epub.applyStructureHeadings(chapter.body, chapter.structure or { }, title_level)
  local heading_lines = { }
  local _list_0 = epub.pathHeadings(path, prev_path)
  for _index_0 = 1, #_list_0 do
    local h = _list_0[_index_0]
    local level = h.level > 6 and 6 or h.level
    table.insert(heading_lines, '<h' .. level .. '>' .. esc(h.text) .. '</h' .. level .. '>')
  end
  table.insert(heading_lines, '<h' .. title_level .. '>' .. esc(chapter.title) .. '</h' .. title_level .. '>')
  return table.concat({
    '<?xml version="1.0" encoding="UTF-8"?>\n',
    '<html xmlns="http://www.w3.org/1999/xhtml" ',
    'xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="la">\n<head>\n<title>',
    esc(chapter.title),
    '</title>\n<link rel="stylesheet" type="text/css" href="style.css"/>\n',
    "</head>\n<body>\n",
    table.concat(heading_lines, "\n"),
    "\n",
    body,
    "\n</body>\n</html>"
  })
end
epub.buildOpf = function(title, chapters, source_url)
  local manifest, spine = { }, { }
  for i = 1, #chapters do
    table.insert(manifest, '<item id="c' .. i .. '" href="' .. epub.chapterFile(i) .. '" media-type="application/xhtml+xml"/>')
    table.insert(spine, '<itemref idref="c' .. i .. '"/>')
  end
  return table.concat({
    '<?xml version="1.0" encoding="UTF-8"?>\n',
    '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" ',
    'unique-identifier="bookid">\n',
    '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">\n',
    '<dc:identifier id="bookid">',
    esc(source_url or ("corpusthomisticum:" .. tostring(title))),
    "</dc:identifier>\n<dc:title>",
    esc(title),
    "</dc:title>\n<dc:language>la</dc:language>\n",
    "<dc:creator>Thomas de Aquino</dc:creator>\n",
    "<dc:source>",
    esc(source_url or ""),
    "</dc:source>\n",
    '<meta property="dcterms:modified">',
    os.date("!%Y-%m-%dT%H:%M:%SZ"),
    "</meta>\n</metadata>\n<manifest>\n",
    '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" ',
    'properties="nav"/>\n',
    table.concat(manifest, "\n"),
    '\n<item id="css" href="style.css" media-type="text/css"/>\n',
    "</manifest>\n<spine>\n",
    table.concat(spine, "\n"),
    "\n</spine>\n</package>"
  })
end
epub.commonPrefixLen = function(a, b)
  local common = 0
  while common < #a and common < #b and a[common + 1] == b[common + 1] do
    common = common + 1
  end
  return common
end
epub.pathHeadings = function(path, prev_path)
  local common = epub.commonPrefixLen(path, prev_path)
  local headings = { }
  for level = common + 1, #path do
    table.insert(headings, {
      level = level,
      text = path[level]
    })
  end
  return headings
end
epub.applyStructureHeadings = function(body, structure, base_level)
  if #structure == 0 then
    return body
  end
  local counter, cursor = 0, 1
  local walk = nil
  walk = function(nodes, depth)
    for _index_0 = 1, #nodes do
      local node = nodes[_index_0]
      local start_pos, end_pos = body:find(node.raw, cursor, true)
      if start_pos then
        counter = counter + 1
        node.id = "s" .. counter
        node.level = base_level + depth
        if node.level > 6 then
          node.level = 6
        end
        local replacement = '<h' .. node.level .. ' id="' .. node.id .. '">' .. esc(node.label) .. '</h' .. node.level .. '>'
        body = body:sub(1, start_pos - 1) .. replacement .. body:sub(end_pos + 1)
        cursor = start_pos + #replacement
      end
      walk(node.children, depth + 1)
    end
  end
  walk(structure, 1)
  return body
end
epub.buildStructureList = function(nodes, chapter_file)
  local lines = { }
  for _index_0 = 1, #nodes do
    local _continue_0 = false
    repeat
      local node = nodes[_index_0]
      if not (node.id) then
        _continue_0 = true
        break
      end
      table.insert(lines, '<li><a href="' .. chapter_file .. '#' .. node.id .. '">' .. esc(node.label) .. '</a>')
      local children = epub.buildStructureList(node.children, chapter_file)
      if #children > 0 then
        table.insert(lines, '<ol>')
        for _index_1 = 1, #children do
          local line = children[_index_1]
          table.insert(lines, line)
        end
        table.insert(lines, '</ol>')
      end
      table.insert(lines, '</li>')
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return lines
end
epub.buildNavList = function(chapters)
  local lines, prev_path = { }, { }
  for i, chapter in ipairs(chapters) do
    local path = chapter.heading_path or { }
    local common = epub.commonPrefixLen(path, prev_path)
    for _j = #prev_path, common + 1, -1 do
      table.insert(lines, "</ol></li>")
    end
    for j = common + 1, #path do
      table.insert(lines, "<li><span>" .. esc(path[j]) .. "</span><ol>")
    end
    local structure_lines = epub.buildStructureList(chapter.structure or { }, epub.chapterFile(i))
    if #structure_lines > 0 then
      table.insert(lines, '<li><a href="' .. epub.chapterFile(i) .. '">' .. esc(chapter.title) .. "</a>")
      table.insert(lines, '<ol>')
      for _index_0 = 1, #structure_lines do
        local line = structure_lines[_index_0]
        table.insert(lines, line)
      end
      table.insert(lines, '</ol>')
      table.insert(lines, '</li>')
    else
      table.insert(lines, '<li><a href="' .. epub.chapterFile(i) .. '">' .. esc(chapter.title) .. "</a></li>")
    end
    prev_path = path
  end
  for _j = #prev_path, 1, -1 do
    table.insert(lines, "</ol></li>")
  end
  return table.concat(lines, "\n")
end
epub.buildNav = function(title, chapters)
  return table.concat({
    '<?xml version="1.0" encoding="UTF-8"?>\n',
    '<html xmlns="http://www.w3.org/1999/xhtml" ',
    'xmlns:epub="http://www.idpf.org/2007/ops">\n<head><title>',
    esc(title),
    '</title></head>\n<body>\n<nav epub:type="toc"><ol>\n',
    epub.buildNavList(chapters),
    "\n</ol></nav>\n</body>\n</html>"
  })
end
epub.build = function(title, chapters, path, source_url)
  if not (chapters and #chapters > 0) then
    return false, _("Nothing to write")
  end
  local ok, cre = pcall(require, "libs/libkoreader-cre")
  local balance
  balance = function(xhtml)
    if not (ok and cre and cre.getBalancedHTML) then
      return xhtml
    end
    local balanced = cre.getBalancedHTML(xhtml, 0x0)
    return (balanced and balanced ~= "") and balanced or xhtml
  end
  local xhtmls, prev_path = { }, { }
  for _index_0 = 1, #chapters do
    local chapter = chapters[_index_0]
    table.insert(xhtmls, epub.buildChapterXhtml(chapter, prev_path))
    prev_path = chapter.heading_path or { }
  end
  local writer = Archiver.Writer:new({ })
  local tmp_path = path .. ".tmp"
  if not (writer:open(tmp_path, "epub")) then
    return false, _("Could not create the EPUB file")
  end
  local mtime = os.time()
  writer:setZipCompression("store")
  writer:addFileFromMemory("mimetype", "application/epub+zip", mtime)
  writer:setZipCompression("deflate")
  writer:addFileFromMemory("META-INF/container.xml", CONTAINER_XML, mtime)
  writer:addFileFromMemory("OEBPS/content.opf", epub.buildOpf(title, chapters, source_url), mtime)
  writer:addFileFromMemory("OEBPS/nav.xhtml", epub.buildNav(title, chapters), mtime)
  writer:addFileFromMemory("OEBPS/style.css", epub.STYLESHEET, mtime)
  for i, xhtml in ipairs(xhtmls) do
    writer:addFileFromMemory("OEBPS/" .. epub.chapterFile(i), balance(xhtml), mtime)
  end
  writer:close()
  os.remove(path)
  if not (os.rename(tmp_path, path)) then
    os.remove(tmp_path)
    return false, _("Could not save the EPUB file")
  end
  logger.dbg("corpusthomisticum: wrote", path)
  return true
end
return epub
