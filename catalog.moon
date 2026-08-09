-- Catalogue of works and pages, and aggregation of a whole subtree into the
-- chapter list an EPUB is built from.
--
-- corpusthomisticum.org offers no catalogue API, so the tree is parsed out
-- of the site's own index page (iopera.html). The site is static enough
-- that everything is cached on disk with a long time to live, refreshed
-- only on explicit request from the menu — unlike vatican.va there is no
-- daily background refresh, since this corpus does not change.

DataStorage = require "datastorage"
lfs = require "libs/libkoreader-lfs"
Persist = require "persist"
_ = require "gettext"

net = require "corpusthomisticum_net"
parser = require "corpusthomisticum_parser"

catalog = {}

catalog.BASE_URL = "https://www.corpusthomisticum.org"
catalog.INDEX_URL = catalog.BASE_URL .. "/iopera.html"

catalog.TREE_TTL = 30 * 24 * 60 * 60
catalog.PAGE_TTL = 30 * 24 * 60 * 60

cache_dir = nil

catalog.getCacheDir = ->
    unless cache_dir
        cache_dir = DataStorage\getDataDir! .. "/cache/corpusthomisticum"
        lfs.mkdir cache_dir unless lfs.attributes cache_dir, "mode"
    cache_dir

cacheFile = (key) ->
    safe = key\gsub "[^%w%-%.]", "_"
    safe = safe\sub(-120) if #safe > 120
    catalog.getCacheDir! .. "/" .. safe .. ".lua"

catalog.readCache = (key, ttl) ->
    path = cacheFile key
    return nil unless lfs.attributes path, "mode"
    entry = Persist\new(path: path)\load!
    return nil unless entry and entry.fetched_at and entry.value
    return nil, entry.value if ttl and os.time! - entry.fetched_at > ttl
    entry.value

catalog.writeCache = (key, value) ->
    Persist\new(path: cacheFile key)\save { fetched_at: os.time!, :value }
    value

catalog.clearCache = ->
    dir = catalog.getCacheDir!
    for name in lfs.dir dir
        os.remove dir .. "/" .. name if name\match "%.lua$"
    true

-- Fetches an URL, going through the cache. Returns value, from_cache.
-- A network failure prefers a stale cached copy over an error.
fetchCached = (key, ttl, url, transform) ->
    fresh, stale = catalog.readCache key, ttl
    return fresh, true if fresh
    body, err = net.get url
    unless body
        return stale, true if stale
        return nil, false, err
    value, transform_err = transform body
    unless value
        return stale, true if stale
        return nil, false, transform_err or _("Could not read the page")
    catalog.writeCache key, value
    value, false

-- --------------------------------------------------------------------- tree --

catalog.getTree = (force) ->
    key = "tree"
    fresh, stale = catalog.readCache key, catalog.TREE_TTL
    return fresh, true if fresh and not force
    stale = fresh if force and fresh
    body, err = net.get catalog.INDEX_URL
    unless body
        return stale, true if stale
        return nil, false, err
    tree = parser.parseCatalog body
    unless tree and #tree > 0
        return stale, true if stale
        return nil, false, _("Could not read the index")
    catalog.writeCache key, tree
    tree, false

catalog.treeAge = ->
    path = cacheFile "tree"
    return nil unless lfs.attributes path, "mode"
    entry = Persist\new(path: path)\load!
    entry and entry.fetched_at and (os.time! - entry.fetched_at)

-- --------------------------------------------------------------------- page --

catalog.getPage = (url) ->
    value, from_cache, err = fetchCached "page-" .. url, catalog.PAGE_TTL, url, (html) ->
        parser.parseDocument html, url
    return nil, from_cache, err unless value
    value, from_cache

-- ------------------------------------------------------------ aggregation --

-- Leaves are pages (have a url) that are not editorial notes.
isLeaf = (node) -> node.url != nil and not node.is_note

catalog.countLeaves = (node) ->
    count = 0
    for child in *(node.children or {})
        if isLeaf child
            count += 1
        else
            count += catalog.countLeaves child
    count

-- Walks a subtree in document order and downloads every leaf page (through
-- the page cache), returning a flat chapter list: { heading_path, title,
-- body, url }. heading_path carries the chain of ancestor headings (e.g.
-- {"Liber 1"}) so the EPUB builder can group chapters under a nested table
-- of contents. on_progress, if given, is called (done, total) after every
-- page fetched.
catalog.buildWork = (node, on_progress) ->
    total = catalog.countLeaves node
    return nil, _("Nothing to download") if total == 0
    done, err, chapters = 0, nil, {}
    walk = nil
    walk = (n, path) ->
        for child in *(n.children or {})
            return if err
            if isLeaf child
                doc, _from_cache, page_err = catalog.getPage child.url
                unless doc
                    err = page_err
                    return
                done += 1
                on_progress done, total if on_progress
                table.insert chapters, { heading_path: path, title: child.label,
                    body: doc.body, url: child.url, structure: parser.parseStructure(doc.body) }
            else
                next_path = [label for label in *path]
                table.insert next_path, child.label
                walk child, next_path
                return if err
    walk node, {}
    return nil, err if err
    chapters

catalog
