-- epub.moon requires a handful of KOReader runtime modules (archive writing,
-- logging, gettext) that only exist inside a running app. None of the pure
-- rendering functions under test here call into them, so stub just enough
-- for `require` to succeed when the module is loaded standalone.
package.preload["ffi/archiver"] = function()
    return { Writer = { new = function() return {} end } }
end
package.preload["logger"] = function()
    return { dbg = function() end }
end
package.preload["util"] = function()
    return { getSafeFilename = function(name) return name end }
end
package.preload["gettext"] = function()
    return function(s) return s end
end

local plugin_dir = (debug.getinfo(1, "S").source:match("@(.*/)") or "./") ..
    "../../custom_plugins/corpusthomisticum.koplugin/"
package.path = plugin_dir .. "?.lua;" .. package.path
local loadmoonfile = require("moonscript").loadfile
local epub = loadmoonfile(plugin_dir .. "epub.moon")()

describe("corpusthomisticum epub", function()
    describe("commonPrefixLen", function()
        it("is 0 for disjoint lists", function()
            assert.are.equal(0, epub.commonPrefixLen({ "a" }, { "b" }))
        end)

        it("counts the shared leading segments", function()
            assert.are.equal(2, epub.commonPrefixLen({ "a", "b", "c" }, { "a", "b", "d" }))
        end)

        it("is capped by the shorter list", function()
            assert.are.equal(1, epub.commonPrefixLen({ "a" }, { "a", "b" }))
        end)

        it("is 0 against an empty list", function()
            assert.are.equal(0, epub.commonPrefixLen({ "a", "b" }, {}))
        end)
    end)

    describe("pathHeadings", function()
        it("emits every level for the first chapter", function()
            local headings = epub.pathHeadings({ "Opuscula theologica", "Compendium theologiae" }, {})
            assert.are.equal(2, #headings)
            assert.are.equal(1, headings[1].level)
            assert.are.equal("Opuscula theologica", headings[1].text)
            assert.are.equal(2, headings[2].level)
            assert.are.equal("Compendium theologiae", headings[2].text)
        end)

        it("omits segments shared with the previous chapter", function()
            local prev = { "Opuscula theologica", "Compendium theologiae" }
            local headings = epub.pathHeadings({ "Opuscula theologica", "Compendium theologiae" }, prev)
            assert.are.equal(0, #headings)
        end)

        it("emits only the diverging suffix", function()
            local prev = { "Opuscula theologica", "Compendium theologiae" }
            local headings = epub.pathHeadings({ "Opuscula theologica", "Opuscula polemica" }, prev)
            assert.are.equal(1, #headings)
            assert.are.equal(2, headings[1].level)
            assert.are.equal("Opuscula polemica", headings[1].text)
        end)

        it("returns an empty list for a leaf with no heading_path", function()
            assert.are.equal(0, #epub.pathHeadings({}, {}))
        end)
    end)

    describe("applyStructureHeadings", function()
        it("returns the body unchanged when there is no structure", function()
            local body = "<P>hello</P>"
            assert.are.equal(body, epub.applyStructureHeadings(body, {}, 2))
        end)

        it("replaces a single top-level marker with an anchored heading", function()
            local body = '<DIV CLASS="B">Liber 1</DIV><P>text</P>'
            local structure = { { label = "Liber 1", class = "B", raw = '<DIV CLASS="B">Liber 1</DIV>', children = {} } }
            local result = epub.applyStructureHeadings(body, structure, 1)
            assert.are.equal('<h2 id="s1">Liber 1</h2><P>text</P>', result)
            assert.are.equal("s1", structure[1].id)
            assert.are.equal(2, structure[1].level)
        end)

        it("nests children one level deeper and numbers ids in document order", function()
            local body = '<DIV CLASS="B">Liber 1</DIV><DIV CLASS="C">Caput 1</DIV><P>a</P><DIV CLASS="C">Caput 2</DIV><P>b</P>'
            local structure = {
                {
                    label = "Liber 1", class = "B", raw = '<DIV CLASS="B">Liber 1</DIV>',
                    children = {
                        { label = "Caput 1", class = "C", raw = '<DIV CLASS="C">Caput 1</DIV>', children = {} },
                        { label = "Caput 2", class = "C", raw = '<DIV CLASS="C">Caput 2</DIV>', children = {} },
                    },
                },
            }
            local result = epub.applyStructureHeadings(body, structure, 1)
            assert.are.equal(
                '<h2 id="s1">Liber 1</h2><h3 id="s2">Caput 1</h3><P>a</P><h3 id="s3">Caput 2</h3><P>b</P>',
                result)
            assert.are.equal("s1", structure[1].id)
            assert.are.equal("s2", structure[1].children[1].id)
            assert.are.equal("s3", structure[1].children[2].id)
        end)

        it("caps the heading level at h6", function()
            local body = '<DIV CLASS="B">Liber 1</DIV>'
            local structure = { { label = "Liber 1", class = "B", raw = '<DIV CLASS="B">Liber 1</DIV>', children = {} } }
            local result = epub.applyStructureHeadings(body, structure, 6)
            assert.are.equal('<h6 id="s1">Liber 1</h6>', result)
        end)

        it("escapes markup-significant characters in the label", function()
            local body = '<DIV CLASS="B">A &amp; B</DIV>'
            local structure = { { label = "A & B", class = "B", raw = '<DIV CLASS="B">A &amp; B</DIV>', children = {} } }
            local result = epub.applyStructureHeadings(body, structure, 1)
            assert.are.equal('<h2 id="s1">A &amp; B</h2>', result)
        end)
    end)

    describe("buildChapterXhtml", function()
        it("renders a leaf chapter's own title as h1 when heading_path is empty", function()
            local chapter = { title = "De ente et essentia", body = "<P>text</P>", heading_path = {} }
            local xhtml = epub.buildChapterXhtml(chapter, {})
            assert.is_truthy(xhtml:find('<h1>De ente et essentia</h1>', 1, true))
        end)

        it("renders heading_path segments before the chapter's own title, at increasing depth", function()
            local chapter = {
                title = "Liber 1 capita 1-184", body = "<P>text</P>",
                heading_path = { "Opuscula theologica", "Compendium theologiae" },
            }
            local xhtml = epub.buildChapterXhtml(chapter, {})
            assert.is_truthy(xhtml:find('<h1>Opuscula theologica</h1>', 1, true))
            assert.is_truthy(xhtml:find('<h2>Compendium theologiae</h2>', 1, true))
            assert.is_truthy(xhtml:find('<h3>Liber 1 capita 1-184</h3>', 1, true))
        end)

        it("omits heading_path segments shared with the previous chapter", function()
            local prev_path = { "Opuscula theologica", "Compendium theologiae" }
            local chapter = {
                title = "Liber 2", body = "<P>text</P>",
                heading_path = { "Opuscula theologica", "Compendium theologiae" },
            }
            local xhtml = epub.buildChapterXhtml(chapter, prev_path)
            assert.is_falsy(xhtml:find('<h1>', 1, true))
            assert.is_falsy(xhtml:find('<h2>', 1, true))
            assert.is_truthy(xhtml:find('<h3>Liber 2</h3>', 1, true))
        end)

        it("renders internal structure markers below the chapter's own title level", function()
            local chapter = {
                title = "Capita 1-3", body = '<DIV CLASS="B">Liber 1</DIV><P>a</P>',
                heading_path = { "Summa contra Gentiles" },
                structure = { { label = "Liber 1", class = "B", raw = '<DIV CLASS="B">Liber 1</DIV>', children = {} } },
            }
            local xhtml = epub.buildChapterXhtml(chapter, {})
            assert.is_truthy(xhtml:find('<h1>Summa contra Gentiles</h1>', 1, true))
            assert.is_truthy(xhtml:find('<h2>Capita 1-3</h2>', 1, true))
            assert.is_truthy(xhtml:find('<h3 id="s1">Liber 1</h3>', 1, true))
        end)
    end)

    describe("buildStructureList", function()
        it("returns one <li><a> per node, nested for children", function()
            local structure = {
                {
                    label = "Quaestio 1", id = "s1", children = {
                        { label = "Articulus 1", id = "s2", children = {} },
                        { label = "Articulus 2", id = "s3", children = {} },
                    },
                },
            }
            local lines = epub.buildStructureList(structure, "content-5.xhtml")
            local html = table.concat(lines, "\n")
            assert.is_truthy(html:find('<a href="content-5.xhtml#s1">Quaestio 1</a>', 1, true))
            assert.is_truthy(html:find('<a href="content-5.xhtml#s2">Articulus 1</a>', 1, true))
            assert.is_truthy(html:find('<a href="content-5.xhtml#s3">Articulus 2</a>', 1, true))
        end)

        it("skips a node that never got an id", function()
            local structure = { { label = "Orphan", id = nil, children = {} } }
            local lines = epub.buildStructureList(structure, "content-1.xhtml")
            assert.are.equal(0, #lines)
        end)
    end)

    describe("buildNavList with internal structure", function()
        it("nests structure entries under their chapter's own <li>", function()
            local chapters = {
                {
                    title = "Quaestio 1", heading_path = { "Summa Theologiae" },
                    structure = { { label = "Articulus 1", id = "s1", children = {} } },
                },
            }
            local nav = epub.buildNavList(chapters)
            assert.is_truthy(nav:find('<a href="content-1.xhtml">Quaestio 1</a>', 1, true))
            assert.is_truthy(nav:find('<a href="content-1.xhtml#s1">Articulus 1</a>', 1, true))
        end)

        it("adds no nested <ol> for a chapter without structure", function()
            local chapters = { { title = "De ente et essentia", heading_path = {}, structure = {} } }
            local nav = epub.buildNavList(chapters)
            assert.are.equal('<li><a href="content-1.xhtml">De ente et essentia</a></li>', nav)
        end)

        it("closes a one-level heading before opening the next unrelated one", function()
            -- Regression: two successive chapters under different,
            -- unnested heading_path groups (e.g. "Principium Rigans
            -- montes" followed by "Compendium theologiae", both direct
            -- children of the downloaded category) used to close with
            -- "</li></ol>" — li before ol — which is invalid for a
            -- "<li>text<ol>...</ol></li>" group (ol is the innermost open
            -- tag and must close first). crengine's tag-soup recovery
            -- then garbled the following heading's own label.
            local chapters = {
                { title = "Recensio vulgata", heading_path = { "Principium Rigans montes" }, structure = {} },
                { title = "Liber 1", heading_path = { "Compendium theologiae" }, structure = {} },
            }
            local nav = epub.buildNavList(chapters)
            assert.are.equal(table.concat({
                '<li><span>Principium Rigans montes</span><ol>',
                '<li><a href="content-1.xhtml">Recensio vulgata</a></li>',
                '</ol></li>',
                '<li><span>Compendium theologiae</span><ol>',
                '<li><a href="content-2.xhtml">Liber 1</a></li>',
                '</ol></li>',
            }, "\n"), nav)
        end)
    end)
end)
