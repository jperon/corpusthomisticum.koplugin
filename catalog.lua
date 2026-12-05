local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")
local Persist = require("persist")
local _ = require("gettext")
local net = require("corpusthomisticum_net")
local parser = require("corpusthomisticum_parser")
local catalog = { }
catalog.BASE_URL = "https://www.corpusthomisticum.org"
catalog.INDEX_URL = catalog.BASE_URL .. "/iopera.html"
catalog.TREE_TTL = 30 * 24 * 60 * 60
catalog.PAGE_TTL = 30 * 24 * 60 * 60
local cache_dir = nil
catalog.getCacheDir = function()
  if not (cache_dir) then
    cache_dir = DataStorage:getDataDir() .. "/cache/corpusthomisticum"
    if not (lfs.attributes(cache_dir, "mode")) then
      lfs.mkdir(cache_dir)
    end
  end
  return cache_dir
end
local cacheFile
cacheFile = function(key)
  local safe = key:gsub("[^%w%-%.]", "_")
  if #safe > 120 then
    safe = safe:sub(-120)
  end
  return catalog.getCacheDir() .. "/" .. safe .. ".lua"
end
catalog.readCache = function(key, ttl)
  local path = cacheFile(key)
  if not (lfs.attributes(path, "mode")) then
    return nil
  end
  local entry = Persist:new({
    path = path
  }):load()
  if not (entry and entry.fetched_at and entry.value) then
    return nil
  end
  if ttl and os.time() - entry.fetched_at > ttl then
    return nil, entry.value
  end
  return entry.value
end
catalog.writeCache = function(key, value)
  Persist:new({
    path = cacheFile(key)
  }):save({
    fetched_at = os.time(),
    value = value
  })
  return value
end
catalog.clearCache = function()
  local dir = catalog.getCacheDir()
  for name in lfs.dir(dir) do
    if name:match("%.lua$") then
      os.remove(dir .. "/" .. name)
    end
  end
  return true
end
local fetchCached
fetchCached = function(key, ttl, url, transform)
  local fresh, stale = catalog.readCache(key, ttl)
  if fresh then
    return fresh, true
  end
  local body, err = net.get(url)
  if not (body) then
    if stale then
      return stale, true
    end
    return nil, false, err
  end
  local value, transform_err = transform(body)
  if not (value) then
    if stale then
      return stale, true
    end
    return nil, false, transform_err or _("Could not read the page")
  end
  catalog.writeCache(key, value)
  return value, false
end
catalog.getTree = function(force)
  local key = "tree"
  local fresh, stale = catalog.readCache(key, catalog.TREE_TTL)
  if fresh and not force then
    return fresh, true
  end
  if force and fresh then
    stale = fresh
  end
  local body, err = net.get(catalog.INDEX_URL)
  if not (body) then
    if stale then
      return stale, true
    end
    return nil, false, err
  end
  local tree = parser.parseCatalog(body)
  if not (tree and #tree > 0) then
    if stale then
      return stale, true
    end
    return nil, false, _("Could not read the index")
  end
  catalog.writeCache(key, tree)
  return tree, false
end
catalog.treeAge = function()
  local path = cacheFile("tree")
  if not (lfs.attributes(path, "mode")) then
    return nil
  end
  local entry = Persist:new({
    path = path
  }):load()
  return entry and entry.fetched_at and (os.time() - entry.fetched_at)
end
catalog.getPage = function(url)
  local value, from_cache, err = fetchCached("page-" .. url, catalog.PAGE_TTL, url, function(html)
    return parser.parseDocument(html, url)
  end)
  if not (value) then
    return nil, from_cache, err
  end
  return value, from_cache
end
local isLeaf
isLeaf = function(node)
  return node.url ~= nil and not node.is_note
end
catalog.countLeaves = function(node)
  local count = 0
  local _list_0 = (node.children or { })
  for _index_0 = 1, #_list_0 do
    local child = _list_0[_index_0]
    if isLeaf(child) then
      count = count + 1
    else
      count = count + catalog.countLeaves(child)
    end
  end
  return count
end
catalog.buildWork = function(node, on_progress)
  local total = catalog.countLeaves(node)
  if total == 0 then
    return nil, _("Nothing to download")
  end
  local done, err, chapters = 0, nil, { }
  local walk = nil
  walk = function(n, path)
    local _list_0 = (n.children or { })
    for _index_0 = 1, #_list_0 do
      local child = _list_0[_index_0]
      if err then
        return 
      end
      if isLeaf(child) then
        local doc, _from_cache, page_err = catalog.getPage(child.url)
        if not (doc) then
          err = page_err
          return 
        end
        done = done + 1
        if on_progress then
          on_progress(done, total)
        end
        table.insert(chapters, {
          heading_path = path,
          title = child.label,
          body = doc.body,
          url = child.url,
          structure = parser.parseStructure(doc.body)
        })
      else
        local next_path
        do
          local _accum_0 = { }
          local _len_0 = 1
          for _index_1 = 1, #path do
            local label = path[_index_1]
            _accum_0[_len_0] = label
            _len_0 = _len_0 + 1
          end
          next_path = _accum_0
        end
        table.insert(next_path, child.label)
        walk(child, next_path)
        if err then
          return 
        end
      end
    end
  end
  walk(node, { })
  if err then
    return nil, err
  end
  return chapters
end
return catalog
