local fixtures_dir = (debug.getinfo(1, "S").source:match("@(.*/)") or "./") .. "fixtures/"
local plugin_dir = (debug.getinfo(1, "S").source:match("@(.*/)") or "./") ..
    "../../custom_plugins/corpusthomisticum.koplugin/"
package.path = plugin_dir .. "?.lua;" .. package.path
local loadmoonfile = require("moonscript").loadfile

local function readFile(path)
    local f = assert(io.open(path, "r"))
    local content = f:read("*a")
    f:close()
    return content
end

local parser = loadmoonfile(plugin_dir .. "parser.moon")()

describe("corpusthomisticum parser", function()
    describe("parseCatalog", function()
        local html = readFile(fixtures_dir .. "catalog_sample.html")
        local tree = parser.parseCatalog(html)

        it("finds the top-level categories in order", function()
            assert.are.equal(2, #tree)
            assert.are.equal("OPERA MAIORA", tree[1].label)
            assert.are.equal("OM", tree[1].anchor)
            assert.are.equal("OPUSCULA", tree[2].label)
            assert.are.equal("OL", tree[2].anchor)
        end)

        it("nests a work under its category", function()
            local sententiis = tree[1].children[1]
            assert.are.equal("Scriptum super Sententiis", sententiis.label)
            assert.is_nil(sententiis.url)
        end)

        it("keeps direct leaves before a nested sub-heading", function()
            local sententiis = tree[1].children[1]
            assert.are.equal("Prooemium", sententiis.children[1].label)
            assert.are.equal("https://www.corpusthomisticum.org/snp0000.html",
                sententiis.children[1].url)
            assert.are.equal("Quaestio 1", sententiis.children[2].label)
            assert.are.equal("Liber 1", sententiis.children[3].label)
        end)

        it("nests leaves under a Liber sub-heading", function()
            local liber1 = tree[1].children[1].children[3]
            assert.are.equal("Distinctio 1", liber1.children[1].label)
            assert.are.equal("Distinctio 2 prooemium", liber1.children[2].label)
            assert.are.equal("Nota editoris", liber1.children[3].label)
            assert.is_true(liber1.children[3].is_note)
            assert.are.equal("Distinctio 2 articulus 3", liber1.children[4].label)
        end)

        it("does not mark ordinary leaves as notes", function()
            local sententiis = tree[1].children[1]
            assert.is_falsy(sententiis.children[1].is_note)
        end)

        it("ignores the decorative Adobe Flash schema link and keeps its siblings as direct leaves", function()
            -- Regression: a CLASS="seis" row (e.g. right after "Summa
            -- Theologiae" on the live site) used to be picked up as a
            -- heading, swallowing every leaf/heading that followed it into
            -- a dead-end node instead of their real parent.
            local sententiis = tree[1].children[1]
            for _, child in ipairs(sententiis.children) do
                assert.is_falsy(child.label:find("Schema operis", 1, true))
            end
            assert.are.equal("Prooemium", sententiis.children[1].label)
            assert.are.equal("Quaestio 1", sententiis.children[2].label)
        end)
    end)

    describe("parseDocument", function()
        local html = readFile(fixtures_dir .. "document_sample.html")
        local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/snp0000.html")

        it("extracts the section title", function()
            assert.are.equal("Prooemium", doc.title)
        end)

        it("extracts the body text", function()
            assert.is_truthy(doc.body:find("Ego sapientia effudi flumina", 1, true))
        end)

        it("excludes the page footer navigation", function()
            assert.is_falsy(doc.body:find("Ad indicem operum", 1, true))
            assert.is_falsy(doc.body:find("Iura omnia asservantur", 1, true))
        end)

        it("excludes the page header", function()
            assert.is_falsy(doc.body:find("Textum Parmae 1856 editum", 1, true))
        end)
    end)

    describe("parseDocument without a <DIV CLASS=\"G\"> section title", function()
        -- Some pages (e.g. the "Primae redactiones" fragments) go straight
        -- from the header into the text, with no section-title div.
        local html = readFile(fixtures_dir .. "document_sample_no_title.html")
        local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/spd3001.html")

        it("falls back to the page <TITLE> for the title", function()
            assert.are.equal("Primae redactiones Scripti super Sententiis, lib. 3 d. 1", doc.title)
        end)

        it("extracts the body text", function()
            assert.is_truthy(doc.body:find("Ad secundum dicendum", 1, true))
        end)

        it("excludes the page header", function()
            assert.is_falsy(doc.body:find("Fragmenta ab A. Dondaine", 1, true))
        end)

        it("excludes the page footer", function()
            assert.is_falsy(doc.body:find("Iura omnia asservantur", 1, true))
        end)
    end)

    describe("parseStructure", function()
        it("returns an empty list for a page with no internal markers", function()
            local html = readFile(fixtures_dir .. "document_sample.html")
            local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/snp0000.html")
            local structure = parser.parseStructure(doc.body)
            assert.are.equal(0, #structure)
        end)

        it("nests Caput under Liber", function()
            local html = readFile(fixtures_dir .. "document_sample_structured_capita.html")
            local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/scg1001.html")
            local structure = parser.parseStructure(doc.body)
            assert.are.equal(1, #structure)
            assert.are.equal("Liber 1", structure[1].label)
            assert.are.equal("B", structure[1].class)
            assert.are.equal(3, #structure[1].children)
            assert.are.equal("Caput 1", structure[1].children[1].label)
            assert.are.equal("C", structure[1].children[1].class)
            assert.are.equal("Caput 3", structure[1].children[3].label)
        end)

        it("nests Prooemium and Articulus as siblings under Quaestio", function()
            local html = readFile(fixtures_dir .. "document_sample_structured_quaestio.html")
            local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/sth1001.html")
            local structure = parser.parseStructure(doc.body)
            assert.are.equal(1, #structure)
            assert.are.equal("Prima pars", structure[1].label)
            local quaestio = structure[1].children[1]
            assert.are.equal("Quaestio 1", quaestio.label)
            assert.are.equal(3, #quaestio.children)
            assert.are.equal("Prooemium", quaestio.children[1].label)
            assert.are.equal("G", quaestio.children[1].class)
            assert.are.equal(0, #quaestio.children[1].children)
            assert.are.equal("Articulus 1", quaestio.children[2].label)
            assert.are.equal("Articulus 2", quaestio.children[3].label)
        end)

        it("nests Lectio directly under Liber when Caput/Articulus are absent", function()
            local html = readFile(fixtures_dir .. "document_sample_structured_lectio.html")
            local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/can1.html")
            local structure = parser.parseStructure(doc.body)
            assert.are.equal(1, #structure)
            assert.are.equal("Liber 1", structure[1].label)
            assert.are.equal(2, #structure[1].children)
            assert.are.equal("Lectio 1", structure[1].children[1].label)
            assert.are.equal("D", structure[1].children[1].class)
            assert.are.equal("Lectio 2", structure[1].children[2].label)
        end)

        it("keeps the raw DIV markup for later substitution", function()
            local html = readFile(fixtures_dir .. "document_sample_structured_capita.html")
            local doc = parser.parseDocument(html, "https://www.corpusthomisticum.org/scg1001.html")
            local structure = parser.parseStructure(doc.body)
            assert.are.equal('<DIV CLASS="B">Liber 1</DIV>', structure[1].raw)
            assert.are.equal('<DIV CLASS="C">Caput 1</DIV>', structure[1].children[1].raw)
        end)
    end)

    describe("decodeLatin1", function()
        it("decodes named HTML entities to UTF-8", function()
            assert.are.equal("Alarc\195\179n", parser.decodeLatin1("Alarc&oacute;n"))
        end)

        it("decodes raw ISO-8859-1 high bytes to UTF-8", function()
            -- 0xE9 is 'e' with acute accent in ISO-8859-1.
            assert.are.equal("caf\195\169", parser.decodeLatin1("caf\233"))
        end)

        it("decodes the Latin ordinal indicators used throughout the site's titles", function()
            assert.are.equal("I\194\170 q. 1", parser.decodeLatin1("I&ordf; q. 1"))
            assert.are.equal("III\194\186", parser.decodeLatin1("III&ordm;"))
        end)
    end)
end)
