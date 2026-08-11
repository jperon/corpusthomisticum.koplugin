-- Thin HTTP layer over LuaSocket, with the timeout handling KOReader expects.

http = require "socket.http"
ltn12 = require "ltn12"
socket = require "socket"
socketutil = require "socketutil"
socket_url = require "socket.url"
logger = require "logger"
_ = require "gettext"

net = {}

net.BLOCK_TIMEOUT = 10
net.TOTAL_TIMEOUT = 30

-- Returns body, or nil plus a human-readable message.
net.get = (url, block_timeout, total_timeout, headers) ->
    parsed = socket_url.parse url
    unless parsed and (parsed.scheme == "http" or parsed.scheme == "https")
        return nil, _("Unsupported URL")

    logger.dbg "corpusthomisticum: GET", url
    sink = {}
    socketutil\set_timeout (block_timeout or net.BLOCK_TIMEOUT),
        (total_timeout or net.TOTAL_TIMEOUT)
    request = {
        :url
        method: "GET"
        sink: ltn12.sink.table sink
    }
    request.headers = headers if headers
    code, _headers, status = socket.skip 1, http.request request
    socketutil\reset_timeout!

    if code == socketutil.TIMEOUT_CODE or code == socketutil.SSL_HANDSHAKE_CODE or
            code == socketutil.SINK_TIMEOUT_CODE
        return nil, _("Network timeout")
    unless type(code) == "number"
        logger.warn "corpusthomisticum: request failed", url, code, status
        return nil, _("Network error")
    unless code == 200
        return nil, _("Server returned an error") .. " (" .. tostring(code) .. ")"

    body = table.concat sink
    return nil, _("Empty response") if body == ""
    body

net.encode = (value) ->
    return "" unless value
    (tostring(value)\gsub "[^%w%-%.%_%~]", (c) ->
        c == " " and "+" or string.format "%%%02X", string.byte c)

net.decode = (value) ->
    return "" unless value
    value = value\gsub "+", " "
    (value\gsub "%%(%x%x)", (hex) -> string.char tonumber(hex, 16))

net.buildUrl = (base, params) ->
    parts = {}
    for key, value in pairs params or {}
        table.insert parts, net.encode(key) .. "=" .. net.encode(value)
    table.sort parts -- stable URLs make the cache predictable
    return base if #parts == 0
    base .. "?" .. table.concat parts, "&"

net
