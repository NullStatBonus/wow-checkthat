-- Offline level 8 (#370): C_EncodingUtil as the game has it (wiki and EncodingUtilDocumentation.lua): Base64 and hex, Deflate
-- and Zlib compression (the bundled LibDeflate), Gzip (measured by CTProbe, Era 1.15.9.71313 and Forever 1.60.1.71309, gap M11: it compresses and
-- round-trips; here a gzip header and trailer around LibDeflate's raw Deflate), CBOR and JSON. An addon that ships its
-- data compressed (QuestieDB) loads offline. Same contract as tests/fake_defaults.lua: return function(env) -> defs.
local function loadDeflate(root, loadfile)
    local saved = rawget(_G, "LibStub")
    rawset(_G, "LibStub", nil) -- LibDeflate registers with LibStub when it sees one; this copy stays the fake client's own
    local chunk = loadfile(root .. "/CheckThat/Libs/LibDeflate/LibDeflate.lua")
    local ok, lib = pcall(chunk)
    rawset(_G, "LibStub", saved)
    return ok and lib or nil
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64URL = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function b64encode(s, alphabet, pad)
    local out = {}
    for i = 1, #s, 3 do
        local a, b, c = s:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local chars = 2 + (b and 1 or 0) + (c and 1 or 0)
        for j = 1, 4 do
            if j <= chars then
                local idx = math.floor(n / 2 ^ (6 * (4 - j))) % 64
                out[#out + 1] = alphabet:sub(idx + 1, idx + 1)
            elseif pad then out[#out + 1] = "=" end
        end
    end
    return table.concat(out)
end
local function b64decode(s, alphabet)
    local map = {}
    for i = 1, 64 do map[alphabet:sub(i, i)] = i - 1 end
    s = s:gsub("[%s=]", "")
    local out, bits, n = {}, 0, 0
    for i = 1, #s do
        local v = map[s:sub(i, i)]
        if v == nil then return nil end
        n = n * 64 + v; bits = bits + 6
        if bits >= 8 then
            bits = bits - 8
            local byte = math.floor(n / 2 ^ bits) % 256
            out[#out + 1] = string.char(byte)
            n = n % 2 ^ bits
        end
    end
    return table.concat(out)
end

-- CBOR (RFC 8949) for the types Lua has: integers, floats, strings, booleans, nil, arrays and maps.
local function cborDecode(s)
    local pos = 1
    local function byte() local b = s:byte(pos); pos = pos + 1; return b end
    local function uint(n) local v = 0; for _ = 1, n do v = v * 256 + byte() end; return v end
    local function arg(info)
        if info < 24 then return info end
        if info == 24 then return uint(1) elseif info == 25 then return uint(2) elseif info == 26 then return uint(4) elseif info == 27 then return uint(8) end
        error("indefinite or reserved length")
    end
    local function float(bytes)
        local b = { s:byte(pos, pos + bytes - 1) }; pos = pos + bytes
        if bytes == 2 then
            local h = b[1] * 256 + b[2]
            local sign = h >= 32768 and -1 or 1
            local e, m = math.floor(h / 1024) % 32, h % 1024
            if e == 0 then return sign * m * 2 ^ -24 elseif e == 31 then return m == 0 and sign * math.huge or 0 / 0 end
            return sign * (1 + m / 1024) * 2 ^ (e - 15)
        end
        local sign = b[1] >= 128 and -1 or 1
        if bytes == 4 then
            local e = (b[1] % 128) * 2 + math.floor(b[2] / 128)
            local m = ((b[2] % 128) * 256 + b[3]) * 256 + b[4]
            if e == 0 then return sign * m * 2 ^ -149 elseif e == 255 then return m == 0 and sign * math.huge or 0 / 0 end
            return sign * (1 + m / 2 ^ 23) * 2 ^ (e - 127)
        end
        local e = (b[1] % 128) * 16 + math.floor(b[2] / 16)
        local m = b[2] % 16
        for i = 3, 8 do m = m * 256 + b[i] end
        if e == 0 then return sign * m * 2 ^ -1074 elseif e == 2047 then return m == 0 and sign * math.huge or 0 / 0 end
        return sign * (1 + m / 2 ^ 52) * 2 ^ (e - 1023)
    end
    local item
    function item()
        local ib = byte()
        local major, info = math.floor(ib / 32), ib % 32
        if major == 0 then return arg(info)
        elseif major == 1 then return -1 - arg(info)
        elseif major == 2 or major == 3 then local n = arg(info); local v = s:sub(pos, pos + n - 1); pos = pos + n; return v
        elseif major == 4 then local t = {}; for i = 1, arg(info) do t[i] = item() end; return t
        elseif major == 5 then local t = {}; for _ = 1, arg(info) do local k = item(); t[k] = item() end; return t
        elseif major == 6 then arg(info); return item() -- a tag: its value
        else
            if info == 20 then return false elseif info == 21 then return true elseif info == 22 or info == 23 then return nil
            elseif info == 25 then return float(2) elseif info == 26 then return float(4) elseif info == 27 then return float(8) end
            error("unsupported simple value")
        end
    end
    local ok, v = pcall(item)
    if ok then return v end
    return nil
end
local function cborEncode(v)
    local out = {}
    local function head(major, n)
        if n < 24 then out[#out + 1] = string.char(major * 32 + n)
        elseif n < 256 then out[#out + 1] = string.char(major * 32 + 24, n)
        elseif n < 65536 then out[#out + 1] = string.char(major * 32 + 25, math.floor(n / 256), n % 256)
        elseif n < 4294967296 then out[#out + 1] = string.char(major * 32 + 26, math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
        else
            local b = {}
            for i = 8, 1, -1 do b[i] = n % 256; n = math.floor(n / 256) end
            out[#out + 1] = string.char(major * 32 + 27, unpack(b))
        end
    end
    local function double(x)
        local sign = x < 0 and 128 or 0
        x = math.abs(x)
        local m, e = math.frexp(x)
        local bytes
        if x == 0 then bytes = { sign, 0, 0, 0, 0, 0, 0, 0 }
        else
            e = e + 1022
            m = (m * 2 - 1) * 2 ^ 52
            bytes = {}
            for i = 8, 3, -1 do bytes[i] = m % 256; m = math.floor(m / 256) end
            bytes[2] = (e % 16) * 16 + m
            bytes[1] = sign + math.floor(e / 16)
        end
        out[#out + 1] = string.char(0xfb, unpack(bytes))
    end
    local function enc(x)
        local t = type(x)
        if x == nil then out[#out + 1] = string.char(0xf6)
        elseif t == "boolean" then out[#out + 1] = string.char(x and 0xf5 or 0xf4)
        elseif t == "number" then
            if x % 1 == 0 and x >= -2 ^ 53 and x <= 2 ^ 53 then if x >= 0 then head(0, x) else head(1, -1 - x) end
            else double(x) end
        elseif t == "string" then head(3, #x); out[#out + 1] = x
        elseif t == "table" then
            -- an array only when its keys are exactly 1 to n (# alone can count over a hole and hide a named key)
            local count, array = 0, true
            for k in pairs(x) do count = count + 1; if type(k) ~= "number" or k % 1 ~= 0 or k < 1 then array = false end end
            if array then for i = 1, count do if x[i] == nil then array = false end end end
            local n = count
            if array then head(4, n); for i = 1, n do enc(x[i]) end
            else head(5, count); for k, w in pairs(x) do enc(k); enc(w) end end
        else error("cannot serialize a " .. t) end
    end
    enc(v)
    return table.concat(out)
end

-- CRC-32 of a string (the gzip trailer), with the host's bit library read once when this file loads.
local bit = rawget(_G, "bit")
local CRC = {}
if bit then
    for i = 0, 255 do
        local c = i
        for _ = 1, 8 do if bit.band(c, 1) == 1 then c = bit.bxor(0xEDB88320, bit.rshift(c, 1)) else c = bit.rshift(c, 1) end end
        CRC[i] = c % 4294967296
    end
end
local function crc32(s)
    if not bit then return 0 end
    local c = 0xFFFFFFFF
    for i = 1, #s do c = bit.bxor(CRC[bit.band(bit.bxor(c, s:byte(i)), 255)], bit.rshift(c, 8)) % 4294967296 end
    return bit.bxor(c, 0xFFFFFFFF) % 4294967296
end
local function le32(n) return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256) end

return function(env)
    local d = {}
    local root, load = env.root or ".", env.loadfile or loadfile
    local deflate = load and loadDeflate(root, load)
    local function method(m)
        if m == nil or m == 0 or m == "Deflate" then return "deflate" elseif m == 1 or m == "Zlib" then return "zlib" elseif env.level9 and (m == 2 or m == "Gzip") then return "gzip" end -- Gzip: level 9 only (#424)
        return nil
    end
    d["C_EncodingUtil.EncodeBase64"] = function(s, variant) return b64encode(tostring(s), (variant == 1 or variant == "StandardUrlSafe") and B64URL or B64, true) end
    d["C_EncodingUtil.DecodeBase64"] = function(s, variant) return b64decode(tostring(s), (variant == 1 or variant == "StandardUrlSafe") and B64URL or B64) end
    d["C_EncodingUtil.EncodeHex"] = function(s) return (tostring(s):gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end
    d["C_EncodingUtil.DecodeHex"] = function(s) return (tostring(s):gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end)) end
    d["C_EncodingUtil.CompressString"] = function(s, m, level)
        if s == nil and env.level9 then error("bad argument #1 to '?' (Usage: local output = C_EncodingUtil.CompressString(source [, method, level]))", 2) end
        local how = method(m)
        if not deflate or not how then return nil end
        local cfg = type(level) == "number" and { level = math.max(0, math.min(9, level)) } or nil
        if how == "zlib" then return deflate:CompressZlib(tostring(s), cfg) end
        if how == "gzip" then
            s = tostring(s)
            return "\31\139\8\0\0\0\0\0\0\255" .. deflate:CompressDeflate(s, cfg) .. le32(crc32(s)) .. le32(#s % 4294967296)
        end
        return deflate:CompressDeflate(tostring(s), cfg)
    end
    d["C_EncodingUtil.DecompressString"] = function(s, m)
        local how = method(m)
        if not deflate or not how or type(s) ~= "string" then return nil end
        if how == "zlib" then return (deflate:DecompressZlib(s)) end
        if how == "gzip" then
            if s:byte(1) ~= 31 or s:byte(2) ~= 139 or #s < 18 then return nil end
            return (deflate:DecompressDeflate(s:sub(11, -9)))
        end
        return (deflate:DecompressDeflate(s))
    end
    d["C_EncodingUtil.SerializeCBOR"] = function(v) return cborEncode(v) end
    d["C_EncodingUtil.DeserializeCBOR"] = function(s) if type(s) == "string" then return cborDecode(s) end end
    local jns = {}
    local jchunk = load and load(root .. "/CheckThat/Model/Json.lua")
    if jchunk then jchunk("CheckThat", jns) end
    if jns.Json then
        d["C_EncodingUtil.SerializeJSON"] = function(v) return jns.Json.Encode(v) end
        d["C_EncodingUtil.DeserializeJSON"] = function(s) return (jns.Json.Decode(s)) end
    end
    return d
end
