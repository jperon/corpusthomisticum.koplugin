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

local loadmoonfile = require("moonscript").loadfile

local plugin_dir = (debug.getinfo(1, "S").source:match("@(.*/)") or "./") .. "../../"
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
end)
