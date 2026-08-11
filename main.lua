-- Moonscript loader: compiles the .moon sources on the fly and registers each
-- one under a "corpusthomisticum_" prefixed module name, so they can require
-- each other without polluting the global module namespace.
local script_path = debug.getinfo(1, "S").source:match("@(.*/)")
local loadmoonfile = require("moonscript").loadfile

for _, name in ipairs({ "net", "parser", "catalog", "epub", "plugin" }) do
    local module_name = "corpusthomisticum_" .. name
    package.preload[module_name] = package.preload[module_name]
        or loadmoonfile(script_path .. name .. ".moon")
end

return require("corpusthomisticum_plugin")
