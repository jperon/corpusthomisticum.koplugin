-- Module loader: for each module, prefer the committed precompiled
-- sibling `<name>.lua` when the `<name>.lua.sha256` sidecar confirms it
-- still matches the current `<name>.moon` source, so the emulator skips
-- MoonScript's own compilation at every startup. Falls back to compiling
-- from the .moon on any doubt (missing sidecar, hash mismatch, unreadable
-- .lua), and then best-effort refreshes the committed pair.
local script_path = debug.getinfo(1, "S").source:match("@(.*/)")
local sha256 = require("ffi/sha2").sha256

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    return content
end

local function writeFile(path, content)
    local f = io.open(path, "wb")
    if not f then return false end
    f:write(content)
    f:close()
    return true
end

local function loadModule(name, moon_path, lua_path, hash_path)
    local moon_src = assert(readFile(moon_path), "missing source: " .. moon_path)
    local expected_hash = sha256(moon_src)

    local recorded_hash = readFile(hash_path)
    if recorded_hash and recorded_hash:match("^%x+") == expected_hash then
        local chunk = loadfile(lua_path)
        if chunk then return chunk end
        -- committed .lua exists but failed to load (corrupt?): fall
        -- through and recompile from source below.
    end

    local ok_moonscript, moonscript = pcall(require, "moonscript")
    if not ok_moonscript then
        error(("%s: no valid precompiled %s, and MoonScript is not " ..
            "available to compile %s"):format(name, lua_path, moon_path))
    end
    local chunk = assert(moonscript.loadfile(moon_path))

    -- Best-effort refresh of the committed sibling, never fatal if it
    -- can't be written (e.g. a read-only checkout).
    local ok_lua, lua_src = pcall(moonscript.to_lua, moon_src)
    if ok_lua and lua_src then
        writeFile(lua_path, lua_src)
        writeFile(hash_path, expected_hash)
    end

    return chunk
end

for _, name in ipairs({ "net", "parser", "catalog", "epub", "plugin" }) do
    local module_name = "corpusthomisticum_" .. name
    package.preload[module_name] = package.preload[module_name] or function(...)
        local chunk = loadModule(name, script_path .. name .. ".moon",
            script_path .. name .. ".lua", script_path .. name .. ".lua.sha256")
        return chunk(...)
    end
end

return require("corpusthomisticum_plugin")