local http = require("socket.http")
local ltn12 = require("ltn12")
local socket = require("socket")
local socketutil = require("socketutil")
local socket_url = require("socket.url")
local logger = require("logger")
local _ = require("gettext")
local net = { }
net.BLOCK_TIMEOUT = 10
net.TOTAL_TIMEOUT = 30
net.get = function(url, block_timeout, total_timeout, headers)
  local parsed = socket_url.parse(url)
  if not (parsed and (parsed.scheme == "http" or parsed.scheme == "https")) then
    return nil, _("Unsupported URL")
  end
  logger.dbg("corpusthomisticum: GET", url)
  local sink = { }
  socketutil:set_timeout((block_timeout or net.BLOCK_TIMEOUT), (total_timeout or net.TOTAL_TIMEOUT))
  local request = {
    url = url,
    method = "GET",
    sink = ltn12.sink.table(sink)
  }
  if headers then
    request.headers = headers
  end
  local code, _headers, status = socket.skip(1, http.request(request))
  socketutil:reset_timeout()
  if code == socketutil.TIMEOUT_CODE or code == socketutil.SSL_HANDSHAKE_CODE or code == socketutil.SINK_TIMEOUT_CODE then
    return nil, _("Network timeout")
  end
  if not (type(code) == "number") then
    logger.warn("corpusthomisticum: request failed", url, code, status)
    return nil, _("Network error")
  end
  if not (code == 200) then
    return nil, _("Server returned an error") .. " (" .. tostring(code) .. ")"
  end
  local body = table.concat(sink)
  if body == "" then
    return nil, _("Empty response")
  end
  return body
end
net.encode = function(value)
  if not (value) then
    return ""
  end
  return (tostring(value):gsub("[^%w%-%.%_%~]", function(c)
    return c == " " and "+" or string.format("%%%02X", string.byte(c))
  end))
end
net.decode = function(value)
  if not (value) then
    return ""
  end
  value = value:gsub("+", " ")
  return (value:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end))
end
net.buildUrl = function(base, params)
  local parts = { }
  for key, value in pairs(params or { }) do
    table.insert(parts, net.encode(key) .. "=" .. net.encode(value))
  end
  table.sort(parts)
  if #parts == 0 then
    return base
  end
  return base .. "?" .. table.concat(parts, "&")
end
return net
