local ConfirmBox = require("ui/widget/confirmbox")
local DataStorage = require("datastorage")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local Menu = require("ui/widget/menu")
local NetworkMgr = require("ui/network/manager")
local Trapper = require("ui/trapper")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")
local ffiutil = require("ffi/util")
local _ = require("gettext")
local T = ffiutil.template
local catalog = require("corpusthomisticum_catalog")
local epub = require("corpusthomisticum_epub")
local parser = require("corpusthomisticum_parser")
local SETTINGS_KEY = "corpusthomisticum"
local Browser = Menu:extend({
  name = "corpusthomisticum_browser",
  is_borderless = true,
  is_popout = false,
  covers_fullscreen = true,
  title = _("Corpus Thomisticum")
})
Browser.init = function(self)
  self.stack = { }
  return Menu.init(self)
end
Browser.pushLevel = function(self, title, items)
  table.insert(self.stack, {
    title = title,
    items = items
  })
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _ = 2, #self.stack do
      _accum_0[_len_0] = { }
      _len_0 = _len_0 + 1
    end
    self.paths = _accum_0
  end
  return self:switchItemTable(title, items)
end
Browser.onReturn = function(self)
  if #self.stack <= 1 then
    return true
  end
  table.remove(self.stack)
  local level = self.stack[#self.stack]
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _ = 2, #self.stack do
      _accum_0[_len_0] = { }
      _len_0 = _len_0 + 1
    end
    self.paths = _accum_0
  end
  self:switchItemTable(level.title, level.items)
  return true
end
Browser.onMenuSelect = function(self, item)
  if item.callback then
    item.callback()
  end
  return true
end
local Corpusthomisticum = WidgetContainer:extend({
  name = "corpusthomisticum",
  is_doc_only = false
})
Corpusthomisticum.init = function(self)
  self.settings = G_reader_settings:readSetting(SETTINGS_KEY) or { }
  if self.ui.menu then
    return self.ui.menu:registerToMainMenu(self)
  end
end
Corpusthomisticum.saveSettings = function(self)
  G_reader_settings:saveSetting(SETTINGS_KEY, self.settings)
  return G_reader_settings:flush()
end
Corpusthomisticum.getDownloadDir = function(self)
  local dir = self.settings.download_dir
  if not (dir) then
    dir = (G_reader_settings:readSetting("home_dir") or DataStorage:getDataDir()) .. "/corpusthomisticum"
  end
  if not (lfs.attributes(dir, "mode")) then
    lfs.mkdir(dir)
  end
  return dir
end
Corpusthomisticum.addToMainMenu = function(self, menu_items)
  menu_items.corpusthomisticum = {
    text = _("Corpus Thomisticum"),
    sorting_hint = "search",
    sub_item_table = {
      {
        text = _("Percurrere opera"),
        keep_menu_open = false,
        callback = function()
          return self:onBrowse()
        end
      },
      {
        text = _("Aperire nexum…"),
        keep_menu_open = true,
        callback = function()
          return self:onOpenUrl()
        end
      },
      {
        text_func = function()
          return self:refreshMenuText()
        end,
        keep_menu_open = true,
        separator = true,
        callback = function(touchmenu_instance)
          return self:onRefreshCatalog(touchmenu_instance)
        end
      },
      {
        text = _("Delere indicem custoditum"),
        keep_menu_open = true,
        callback = function(touchmenu_instance)
          catalog.clearCache()
          if touchmenu_instance then
            touchmenu_instance:updateItems()
          end
          return UIManager:show(InfoMessage:new({
            text = _("Memoria deleta est.")
          }))
        end
      }
    }
  }
end
Corpusthomisticum.refreshMenuText = function(self)
  local age = catalog.treeAge()
  if not (age) then
    return _("Recensere indicem (nondum depromptum)")
  end
  local days = math.floor(age / (24 * 60 * 60))
  if days < 1 then
    return _("Recensere indicem (hodie depromptum)")
  elseif days == 1 then
    return _("Recensere indicem (heri depromptum)")
  else
    return T(_("Recensere indicem (ante %1 dies depromptum)"), days)
  end
end
Corpusthomisticum.onRefreshCatalog = function(self, touchmenu_instance)
  return NetworkMgr:runWhenOnline(function()
    return Trapper:wrap(function()
      Trapper:info(_("Index recensetur…"))
      local tree, _from_cache, err = catalog.getTree(true)
      Trapper:clear()
      if tree then
        if touchmenu_instance then
          touchmenu_instance:updateItems()
        end
        return UIManager:show(InfoMessage:new({
          text = _("Index recensitus est.")
        }))
      else
        return UIManager:show(InfoMessage:new({
          text = err or _("Recensio non successit.")
        }))
      end
    end)
  end)
end
Corpusthomisticum.showBrowser = function(self, title, items)
  if not (self.browser) then
    self.browser = Browser:new({
      title = title,
      item_table = items,
      close_callback = function()
        UIManager:close(self.browser)
        self.browser = nil
      end
    })
    self.browser.stack = {
      {
        title = title,
        items = items
      }
    }
    return UIManager:show(self.browser)
  else
    return self.browser:pushLevel(title, items)
  end
end
Corpusthomisticum.onBrowse = function(self)
  return NetworkMgr:runWhenOnline(function()
    return Trapper:wrap(function()
      return self:showRoot()
    end)
  end)
end
Corpusthomisticum.showRoot = function(self)
  Trapper:info(_("Index depromitur…"))
  local tree, _from_cache, err = catalog.getTree()
  Trapper:clear()
  if not (tree) then
    UIManager:show(InfoMessage:new({
      text = err or _("Index legi non potuit.")
    }))
    return 
  end
  local items
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #tree do
      local _continue_0 = false
      repeat
        local node = tree[_index_0]
        if node.is_note then
          _continue_0 = true
          break
        end
        local _value_0 = {
          text = node.label,
          callback = function()
            return self:showNode(node, node.label)
          end
        }
        _accum_0[_len_0] = _value_0
        _len_0 = _len_0 + 1
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
    items = _accum_0
  end
  return self:showBrowser(_("Corpus Thomisticum"), items)
end
Corpusthomisticum.showNode = function(self, node, title)
  local items = { }
  if node.children and #node.children > 0 then
    table.insert(items, {
      text = T(_("↓ Deprome “%1” totum in EPUB"), title),
      callback = function()
        return self:confirmDownloadNode(node, title)
      end
    })
  end
  local _list_0 = (node.children or { })
  for _index_0 = 1, #_list_0 do
    local _continue_0 = false
    repeat
      local child = _list_0[_index_0]
      if child.is_note then
        _continue_0 = true
        break
      end
      if child.url then
        table.insert(items, {
          text = child.label,
          callback = function()
            return self:confirmDownloadNode(child, child.label)
          end
        })
      else
        table.insert(items, {
          text = child.label,
          callback = function()
            return self:showNode(child, child.label)
          end
        })
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return self:showBrowser(title, items)
end
Corpusthomisticum.buildChapters = function(self, node, on_progress)
  if node.url then
    local doc, _from_cache, err = catalog.getPage(node.url)
    if not (doc) then
      return nil, err
    end
    return {
      {
        heading_path = { },
        title = doc.title,
        body = doc.body,
        url = doc.url,
        structure = parser.parseStructure(doc.body)
      }
    }
  end
  return catalog.buildWork(node, on_progress)
end
Corpusthomisticum.confirmDownloadNode = function(self, node, title)
  local path = self:getDownloadDir() .. "/" .. epub.suggestedFilename(title)
  local exists = lfs.attributes(path, "mode")
  local lines = {
    title
  }
  if exists then
    table.insert(lines, _("Hic liber jam exstat et reponetur."))
  end
  return UIManager:show(ConfirmBox:new({
    text = table.concat(lines, "\n") .. "\n\n" .. T(_("Servare in EPUB apud %1?"), self:getDownloadDir()),
    ok_text = _("Servare"),
    ok_callback = function()
      return Trapper:wrap(function()
        return self:downloadNode(node, title, path)
      end)
    end
  }))
end
Corpusthomisticum.downloadNode = function(self, node, title, path)
  local progress
  progress = function(done, total)
    return Trapper:info(T(_("Legitur pagina %1/%2…"), done, total))
  end
  Trapper:info(_("Depromitur…"))
  local chapters, err = self:buildChapters(node, progress)
  Trapper:clear()
  if not (chapters) then
    UIManager:show(InfoMessage:new({
      text = err or _("Depromi non potuit.")
    }))
    return 
  end
  Trapper:info(_("Codex componitur…"))
  local source_url = node.url or (chapters[1] and chapters[1].url)
  local ok, build_err = epub.build(title, chapters, path, source_url)
  Trapper:clear()
  if not (ok) then
    UIManager:show(InfoMessage:new({
      text = build_err or _("Codex confici non potuit.")
    }))
    return 
  end
  return UIManager:show(ConfirmBox:new({
    text = T(_("Servatus est in:\n%1\n\nNunc aperire?"), path),
    ok_text = _("Aperire"),
    ok_callback = function()
      if self.browser then
        UIManager:close(self.browser)
      end
      self.browser = nil
      local ReaderUI = require("apps/reader/readerui")
      return ReaderUI:showReader(path)
    end
  }))
end
Corpusthomisticum.onOpenUrl = function(self)
  local dialog = nil
  dialog = InputDialog:new({
    title = _("Aperire nexum corpusthomisticum.org"),
    description = _("Insere nexum unius paginae."),
    input = "https://www.corpusthomisticum.org/",
    buttons = {
      {
        {
          text = _("Reicere"),
          id = "close",
          callback = function()
            return UIManager:close(dialog)
          end
        },
        {
          text = _("Aperire"),
          is_enter_default = true,
          callback = function()
            local url = util.trim(dialog:getInputText())
            UIManager:close(dialog)
            if not (url:match("^https?://[%w%.%-]*corpusthomisticum%.org/")) then
              UIManager:show(InfoMessage:new({
                text = _("Hic nexus non est de corpusthomisticum.org.")
              }))
              return 
            end
            return NetworkMgr:runWhenOnline(function()
              return Trapper:wrap(function()
                return self:confirmDownloadNode({
                  url = url
                }, url)
              end)
            end)
          end
        }
      }
    }
  })
  UIManager:show(dialog)
  return dialog:onShowKeyboard()
end
return Corpusthomisticum
