-- corpusthomisticum.koplugin — percurre, quaere ac deprome opera S. Thomae de
-- Aquino ex corpusthomisticum.org, in EPUB conversa.
--
-- The site and its texts are entirely in Latin, so — unlike vatican.koplugin
-- — this plugin's own interface is written directly in Latin: there is no
-- language menu to translate away from.

ConfirmBox = require "ui/widget/confirmbox"
DataStorage = require "datastorage"
InfoMessage = require "ui/widget/infomessage"
InputDialog = require "ui/widget/inputdialog"
Menu = require "ui/widget/menu"
NetworkMgr = require "ui/network/manager"
Trapper = require "ui/trapper"
UIManager = require "ui/uimanager"
WidgetContainer = require "ui/widget/container/widgetcontainer"
lfs = require "libs/libkoreader-lfs"
logger = require "logger"
util = require "util"
ffiutil = require "ffi/util"
_ = require "gettext"
T = ffiutil.template

catalog = require "corpusthomisticum_catalog"
epub = require "corpusthomisticum_epub"
parser = require "corpusthomisticum_parser"

SETTINGS_KEY = "corpusthomisticum"

-- ------------------------------------------------------------------ browser --

Browser = Menu\extend{
    name: "corpusthomisticum_browser"
    is_borderless: true
    is_popout: false
    covers_fullscreen: true
    title: _("Corpus Thomisticum")
}

Browser.init = =>
    @stack = {}
    Menu.init @

Browser.pushLevel = (title, items) =>
    table.insert @stack, { :title, :items }
    @paths = [{} for _ = 2, #@stack]
    @switchItemTable title, items

Browser.onReturn = =>
    return true if #@stack <= 1
    table.remove @stack
    level = @stack[#@stack]
    @paths = [{} for _ = 2, #@stack]
    @switchItemTable level.title, level.items
    true

Browser.onMenuSelect = (item) =>
    item.callback! if item.callback
    true

-- ------------------------------------------------------------------- plugin --

Corpusthomisticum = WidgetContainer\extend{
    name: "corpusthomisticum"
    is_doc_only: false
}

Corpusthomisticum.init = =>
    @settings = G_reader_settings\readSetting(SETTINGS_KEY) or {}
    @ui.menu\registerToMainMenu @ if @ui.menu

Corpusthomisticum.saveSettings = =>
    G_reader_settings\saveSetting SETTINGS_KEY, @settings
    G_reader_settings\flush!

Corpusthomisticum.getDownloadDir = =>
    dir = @settings.download_dir
    unless dir
        dir = (G_reader_settings\readSetting("home_dir") or
            DataStorage\getDataDir!) .. "/corpusthomisticum"
    lfs.mkdir dir unless lfs.attributes dir, "mode"
    dir

-- --------------------------------------------------------------- main menu --

Corpusthomisticum.addToMainMenu = (menu_items) =>
    menu_items.corpusthomisticum = {
        text: _("Corpus Thomisticum")
        sorting_hint: "search"
        sub_item_table: {
            {
                text: _("Percurrere opera")
                keep_menu_open: false
                callback: -> @onBrowse!
            }
            {
                text: _("Aperire nexum…")
                keep_menu_open: true
                callback: -> @onOpenUrl!
            }
            {
                text_func: -> @refreshMenuText!
                keep_menu_open: true
                separator: true
                callback: (touchmenu_instance) -> @onRefreshCatalog touchmenu_instance
            }
            {
                text: _("Delere indicem custoditum")
                keep_menu_open: true
                callback: (touchmenu_instance) ->
                    catalog.clearCache!
                    touchmenu_instance\updateItems! if touchmenu_instance
                    UIManager\show InfoMessage\new text: _("Memoria deleta est.")
            }
        }
    }

Corpusthomisticum.refreshMenuText = =>
    age = catalog.treeAge!
    return _("Recensere indicem (nondum depromptum)") unless age
    days = math.floor age / (24 * 60 * 60)
    if days < 1
        _("Recensere indicem (hodie depromptum)")
    elseif days == 1
        _("Recensere indicem (heri depromptum)")
    else
        T _("Recensere indicem (ante %1 dies depromptum)"), days

Corpusthomisticum.onRefreshCatalog = (touchmenu_instance) =>
    NetworkMgr\runWhenOnline -> Trapper\wrap ->
        Trapper\info _("Index recensetur…")
        tree, _from_cache, err = catalog.getTree true
        Trapper\clear!
        if tree
            touchmenu_instance\updateItems! if touchmenu_instance
            UIManager\show InfoMessage\new text: _("Index recensitus est.")
        else
            UIManager\show InfoMessage\new text: err or _("Recensio non successit.")

-- ------------------------------------------------------------- navigation --

Corpusthomisticum.showBrowser = (title, items) =>
    unless @browser
        @browser = Browser\new{
            title: title
            item_table: items
            close_callback: ->
                UIManager\close @browser
                @browser = nil
        }
        @browser.stack = { { :title, :items } }
        UIManager\show @browser
    else
        @browser\pushLevel title, items

Corpusthomisticum.onBrowse = =>
    NetworkMgr\runWhenOnline -> Trapper\wrap -> @showRoot!

Corpusthomisticum.showRoot = =>
    Trapper\info _("Index depromitur…")
    tree, _from_cache, err = catalog.getTree!
    Trapper\clear!
    unless tree
        UIManager\show InfoMessage\new text: err or _("Index legi non potuit.")
        return
    items = for node in *tree
        continue if node.is_note
        {
            text: node.label
            callback: -> @showNode node, node.label
        }
    @showBrowser _("Corpus Thomisticum"), items

-- A node either has children (a category, a work, a Liber…) — in which case
-- it is browsed further, with a leading entry to download it whole — or it
-- is a leaf page, downloaded directly on tap.
Corpusthomisticum.showNode = (node, title) =>
    items = {}
    if node.children and #node.children > 0
        table.insert items, {
            text: T _("↓ Deprome “%1” totum in EPUB"), title
            callback: -> @confirmDownloadNode node, title
        }
    for child in *(node.children or {})
        continue if child.is_note
        if child.url
            table.insert items, {
                text: child.label
                callback: -> @confirmDownloadNode child, child.label
            }
        else
            table.insert items, {
                text: child.label
                callback: -> @showNode child, child.label
            }
    @showBrowser title, items

-- ---------------------------------------------------------------- download --

-- Builds the chapter list for any node: a single-page leaf becomes a
-- one-chapter "work", a heading is aggregated recursively via buildWork.
Corpusthomisticum.buildChapters = (node, on_progress) =>
    if node.url
        doc, _from_cache, err = catalog.getPage node.url
        return nil, err unless doc
        return { { heading_path: {}, title: doc.title, body: doc.body, url: doc.url,
            structure: parser.parseStructure(doc.body) } }
    catalog.buildWork node, on_progress

Corpusthomisticum.confirmDownloadNode = (node, title) =>
    path = @getDownloadDir! .. "/" .. epub.suggestedFilename title
    exists = lfs.attributes path, "mode"
    lines = { title }
    table.insert lines, _("Hic liber jam exstat et reponetur.") if exists

    UIManager\show ConfirmBox\new
        text: table.concat(lines, "\n") .. "\n\n" ..
            T _("Servare in EPUB apud %1?"), @getDownloadDir!
        ok_text: _("Servare")
        ok_callback: -> Trapper\wrap -> @downloadNode node, title, path

Corpusthomisticum.downloadNode = (node, title, path) =>
    progress = (done, total) ->
        Trapper\info T _("Legitur pagina %1/%2…"), done, total
    Trapper\info _("Depromitur…")
    chapters, err = @buildChapters node, progress
    Trapper\clear!
    unless chapters
        UIManager\show InfoMessage\new text: err or _("Depromi non potuit.")
        return

    Trapper\info _("Codex componitur…")
    source_url = node.url or (chapters[1] and chapters[1].url)
    ok, build_err = epub.build title, chapters, path, source_url
    Trapper\clear!
    unless ok
        UIManager\show InfoMessage\new text: build_err or _("Codex confici non potuit.")
        return

    UIManager\show ConfirmBox\new
        text: T _("Servatus est in:\n%1\n\nNunc aperire?"), path
        ok_text: _("Aperire")
        ok_callback: ->
            UIManager\close @browser if @browser
            @browser = nil
            ReaderUI = require "apps/reader/readerui"
            ReaderUI\showReader path

-- ---------------------------------------------------------------- open URL --

Corpusthomisticum.onOpenUrl = =>
    dialog = nil
    dialog = InputDialog\new
        title: _("Aperire nexum corpusthomisticum.org")
        description: _("Insere nexum unius paginae.")
        input: "https://www.corpusthomisticum.org/"
        buttons: { {
            {
                text: _("Reicere")
                id: "close"
                callback: -> UIManager\close dialog
            }
            {
                text: _("Aperire")
                is_enter_default: true
                callback: ->
                    url = util.trim dialog\getInputText!
                    UIManager\close dialog
                    unless url\match "^https?://[%w%.%-]*corpusthomisticum%.org/"
                        UIManager\show InfoMessage\new
                            text: _("Hic nexus non est de corpusthomisticum.org.")
                        return
                    NetworkMgr\runWhenOnline -> Trapper\wrap ->
                        @confirmDownloadNode { :url }, url
            }
        } }
    UIManager\show dialog
    dialog\onShowKeyboard!

Corpusthomisticum
