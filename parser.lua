local parser = { }
local ENTITIES = {
  quot = '"',
  apos = "'",
  lt = "<",
  gt = ">",
  amp = "&",
  nbsp = "\194\160",
  laquo = "«",
  raquo = "»",
  ldquo = "“",
  rdquo = "”",
  lsquo = "‘",
  rsquo = "’",
  hellip = "…",
  mdash = "—",
  ndash = "–",
  copy = "©",
  reg = "®",
  deg = "°",
  sect = "§",
  para = "¶",
  middot = "·",
  aacute = "á",
  agrave = "à",
  acirc = "â",
  auml = "ä",
  atilde = "ã",
  aring = "å",
  aelig = "æ",
  ccedil = "ç",
  eacute = "é",
  egrave = "è",
  ecirc = "ê",
  euml = "ë",
  iacute = "í",
  igrave = "ì",
  icirc = "î",
  iuml = "ï",
  ntilde = "ñ",
  oacute = "ó",
  ograve = "ò",
  ocirc = "ô",
  ouml = "ö",
  otilde = "õ",
  oslash = "ø",
  uacute = "ú",
  ugrave = "ù",
  ucirc = "û",
  uuml = "ü",
  yacute = "ý",
  yuml = "ÿ",
  Aacute = "Á",
  Agrave = "À",
  Acirc = "Â",
  Auml = "Ä",
  Atilde = "Ã",
  Aring = "Å",
  AElig = "Æ",
  Ccedil = "Ç",
  Eacute = "É",
  Egrave = "È",
  Ecirc = "Ê",
  Euml = "Ë",
  Iacute = "Í",
  Igrave = "Ì",
  Icirc = "Î",
  Iuml = "Ï",
  Ntilde = "Ñ",
  Oacute = "Ó",
  Ograve = "Ò",
  Ocirc = "Ô",
  Ouml = "Ö",
  Otilde = "Õ",
  Oslash = "Ø",
  Uacute = "Ú",
  Ugrave = "Ù",
  Ucirc = "Û",
  Uuml = "Ü",
  Yacute = "Ý",
  szlig = "ß",
  euro = "€",
  pound = "£",
  times = "×",
  ordf = "ª",
  ordm = "º"
}
local floor = math.floor
local codepointToUtf8
codepointToUtf8 = function(cp)
  if not (cp and cp > 0 and cp < 0x110000) then
    return ""
  end
  if cp < 0x80 then
    return string.char(cp)
  elseif cp < 0x800 then
    return string.char(0xC0 + floor(cp / 0x40), 0x80 + cp % 0x40)
  elseif cp < 0x10000 then
    return string.char(0xE0 + floor(cp / 0x1000), 0x80 + floor(cp % 0x1000 / 0x40), 0x80 + cp % 0x40)
  else
    return string.char(0xF0 + floor(cp / 0x40000), 0x80 + floor(cp % 0x40000 / 0x1000), 0x80 + floor(cp % 0x1000 / 0x40), 0x80 + cp % 0x40)
  end
end
parser.decodeLatin1 = function(text)
  if not (text) then
    return text
  end
  text = text:gsub("[\128-\255]", function(byte)
    return codepointToUtf8(string.byte(byte))
  end)
  text = text:gsub("&#[xX](%x+);", function(hex)
    return codepointToUtf8(tonumber(hex, 16))
  end)
  text = text:gsub("&#(%d+);", function(dec)
    return codepointToUtf8(tonumber(dec))
  end)
  return (text:gsub("&(%a+);", function(name)
    return ENTITIES[name] or "&" .. tostring(name) .. ";"
  end))
end
parser.textOf = function(html)
  if not (html) then
    return ""
  end
  local text = html:gsub("<[^>]*>", "")
  text = parser.decodeLatin1(text)
  text = text:gsub("%s+", " ")
  return text:match("^%s*(.-)%s*$") or ""
end
local HEADING_RANK = {
  uno = 1,
  cuatro = 2,
  cinco = 3
}
parser.parseCatalog = function(html)
  if not (html) then
    return { }
  end
  local positioned = { }
  for pos, anchor, label in html:gmatch('()<A NAME="([^"]*)"><SPAN CLASS="%a+">(.-)</SPAN></A>') do
    table.insert(positioned, {
      pos = pos,
      kind = "heading",
      anchor = anchor,
      rank = 0,
      label = parser.textOf(label)
    })
  end
  for pos, class_name, label in html:gmatch('()<TD COLSPAN="2"><SPAN CLASS="(%a+)">(.-)</SPAN></TD>') do
    local _continue_0 = false
    repeat
      if class_name == "falsa" or class_name == "seis" then
        _continue_0 = true
        break
      end
      table.insert(positioned, {
        pos = pos,
        kind = "heading",
        rank = HEADING_RANK[class_name] or 1,
        label = parser.textOf(label)
      })
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  for pos, class_name, url, label in html:gmatch('()<SPAN CLASS="(%a+)"><A HREF="([^"]+)">(.-)</A></SPAN>') do
    local _continue_0 = false
    repeat
      if not (class_name == "negra" or class_name == "falsa") then
        _continue_0 = true
        break
      end
      table.insert(positioned, {
        pos = pos,
        kind = "leaf",
        url = url,
        label = parser.textOf(label),
        is_note = class_name == "falsa"
      })
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  table.sort(positioned, function(a, b)
    return a.pos < b.pos
  end)
  local root = {
    children = { }
  }
  local stack = {
    root
  }
  local stack_rank = {
    0
  }
  for _index_0 = 1, #positioned do
    local event = positioned[_index_0]
    if event.kind == "heading" then
      local node = {
        label = event.label,
        anchor = event.anchor,
        children = { }
      }
      while #stack > 1 and stack_rank[#stack] >= event.rank do
        table.remove(stack)
        table.remove(stack_rank)
      end
      table.insert(stack[#stack].children, node)
      table.insert(stack, node)
      table.insert(stack_rank, event.rank)
    else
      table.insert(stack[#stack].children, {
        label = event.label,
        url = event.url,
        is_note = event.is_note or nil
      })
    end
  end
  return root.children
end
parser.parseDocument = function(html, url)
  if not (html and #html > 0) then
    return nil, "empty document"
  end
  local header_start = html:find('<DIV CLASS="centro">')
  if not (header_start) then
    return nil, "no page header found"
  end
  local body_start = html:find("</DIV>", header_start, true)
  if not (body_start) then
    return nil, "no page header found"
  end
  body_start = body_start + 6
  local title = nil
  local heading_start, heading_end, heading = html:find('^%s*<DIV CLASS="G">(.-)</DIV>', body_start)
  if heading_start then
    title = parser.textOf(heading)
    body_start = heading_end + 1
  else
    title = parser.textOf(html:match('<TITLE>(.-)</TITLE>'))
    title = title:gsub("^Thomas de Aquino,%s*", "")
  end
  local footer_start = html:find('<DIV CLASS="centro">', body_start, true)
  local raw = footer_start and html:sub(body_start, footer_start - 1) or html:sub(body_start)
  local body = parser.decodeLatin1(raw)
  body = body:match("^%s*(.-)%s*$") or ""
  return {
    url = url,
    title = title,
    body = body
  }
end
local BODY_RANK = {
  B = 1,
  C = 2,
  D = 3,
  E = 4,
  G = 4
}
parser.parseStructure = function(body)
  if not (body) then
    return { }
  end
  local positioned = { }
  for pos, class_name, label in body:gmatch('()<DIV CLASS="([BCDEG])">(.-)</DIV>') do
    table.insert(positioned, {
      pos = pos,
      class = class_name,
      rank = BODY_RANK[class_name],
      label = parser.textOf(label),
      raw = '<DIV CLASS="' .. class_name .. '">' .. label .. '</DIV>'
    })
  end
  if #positioned == 0 then
    return { }
  end
  local root = {
    children = { }
  }
  local stack = {
    root
  }
  local stack_rank = {
    0
  }
  for _index_0 = 1, #positioned do
    local event = positioned[_index_0]
    local node = {
      label = event.label,
      class = event.class,
      raw = event.raw,
      children = { }
    }
    while #stack > 1 and stack_rank[#stack] >= event.rank do
      table.remove(stack)
      table.remove(stack_rank)
    end
    table.insert(stack[#stack].children, node)
    table.insert(stack, node)
    table.insert(stack_rank, event.rank)
  end
  return root.children
end
return parser
