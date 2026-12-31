-- Persistent content-addressed string.buffer binary cache for CheckThat static client data, UI source indexes, and parsed stock XML.
-- Keys include the LuaJIT VM signature and an exact content/stat stamp of all inputs so stale entries are never read.
-- Writes use atomic temp+rename so concurrent runs never observe partial files.
-- Active only when CT_CACHE_DIR (or M.setDir) is set and CT_CACHE ~= "0".
local M = {}
local okBuf, buffer = pcall(require, "string.buffer")
local okFfi, ffi = pcall(require, "ffi")
local bit = rawget(_G, "bit")
-- Capture all host libraries at module load time so this works even after a strict fake client hides _G.io / _G.os / _G.debug.
local ioOpen, osGetenv, osRename, osRemove, osExecute = io.open, os.getenv, os.rename, os.remove, os.execute
local mathFloor, stringFormat = math.floor, string.format
local tostring, tonumber, type, pcall, pairs, next, select = tostring, tonumber, type, pcall, pairs, next, select
local getmetatable, gethook = debug.getmetatable, debug.gethook
local pathSep = package.config:sub(1, 1)
local jitLib = rawget(_G, "jit")
local VM_SIG = (jitLib and jitLib.version or _VERSION) .. "|" .. (jitLib and jitLib.arch or "?") .. "|" .. (jitLib and jitLib.os or "?")
local MAGIC = "CTBIN1"
local seq = 0

-- Shared stamp map across modules in this process (populated by ct_zygote.lua / addon_test.lua from ct.py).
local stamps = package.loaded["checkthat.binCacheStamps"]
if type(stamps) ~= "table" then
    stamps = {}
    package.loaded["checkthat.binCacheStamps"] = stamps
end
M.stamps = stamps

local explicitDir, dirReady
function M.setDir(dir)
    explicitDir = dir
    dirReady = nil
end

local function cacheDir()
    local d = explicitDir
    if d == nil then d = osGetenv("CT_CACHE_DIR") end
    if not d or d == "" then return nil end
    return d
end

function M.enabled()
    return okBuf and osGetenv("CT_CACHE") ~= "0" and cacheDir() ~= nil
end

local function ensureDir(dir)
    if dirReady == dir then return true end
    if pathSep == "\\" then
        osExecute('mkdir "' .. dir:gsub('"', '') .. '" >NUL 2>&1')
    else
        osExecute("mkdir -p '" .. dir:gsub("'", "'\\''") .. "' 2>/dev/null")
    end
    dirReady = dir
    return true
end

-- Fast portable 128-bit content hash via LuaJIT FFI uint64 mixing (or pure Lua fallback).
local ffiCast, bxor, rol, tohex = okFfi and ffi.cast, bit and bit.bxor, bit and bit.rol, bit and bit.tohex
function M.hashBytes(str)
    local len = #str
    if ffiCast and bxor and rol and tohex then
        local words, n = ffiCast("const uint64_t *", str), mathFloor(len / 8)
        local a, b = 0x9E3779B97F4A7C15ULL, 0xC2B2AE3D27D4EB4FULL
        for i = 0, n - 1 do
            a = rol(bxor(a, words[i]) * 0x9FB21C651E98DF25ULL, 29)
            b = rol(b + words[i], 31) * 0x9E3779B185EBCA87ULL
        end
        for i = n * 8 + 1, len do
            local byte = str:byte(i)
            a = bxor(a, byte) * 0x100000001B3ULL
            b = bxor(b, byte + i) * 0x9E3779B185EBCA87ULL
        end
        return tohex(a, 16) .. tohex(b, 16) .. "_" .. stringFormat("%x", len)
    end
    local s1, s2 = 1, 0
    for i = 1, len do
        local byte = str:byte(i)
        s1 = (s1 * 33 + byte) % 4294967291
        s2 = (s2 * 131 + byte + i) % 4294967291
    end
    return stringFormat("%08x%08x_%x", s1, s2, len)
end

local function pathFor(name)
    local dir = cacheDir()
    if not dir then return nil end
    local safe = tostring(name):gsub("[^%w_%-%.]", "_")
    return dir .. "/" .. safe .. ".bin", dir
end

function M.get(name, stamp)
    if not M.enabled() or not stamp then return nil end
    local path = pathFor(name)
    if not path then return nil end
    local f = ioOpen(path, "rb")
    if not f then return nil end
    local raw = f:read("*a")
    f:close()
    if not raw or #raw < 32 then return nil end
    local header = MAGIC .. "\n" .. VM_SIG .. "\n" .. stamp .. "\n"
    if raw:sub(1, #header) ~= header then return nil end
    local nl = raw:find("\n", #header + 1, true)
    if not nl then return nil end
    local bodyLen = tonumber(raw:sub(#header + 1, nl - 1))
    if not bodyLen then return nil end
    local bodyStart = nl + 1
    local bodyEnd = bodyStart + bodyLen - 1
    if raw:sub(bodyEnd + 1) ~= "\n--END\n" then return nil end
    local ok, val = pcall(buffer.decode, raw:sub(bodyStart, bodyEnd))
    if not ok then return nil end
    return val
end

local getpid
if okFfi then
    local name = ffi.os == "Windows" and "GetCurrentProcessId" or "getpid"
    if pcall(ffi.cdef, "int " .. name .. "(void);") and pcall(function() return ffi.C[name] end) then
        getpid = function() return tonumber(ffi.C[name]()) end
    end
end

function M.put(name, stamp, value)
    if not M.enabled() or not stamp then return false end
    local path, dir = pathFor(name)
    if not path then return false end
    local okEnc, body = pcall(buffer.encode, value)
    if not okEnc or type(body) ~= "string" then return false end
    ensureDir(dir)
    seq = seq + 1
    local pid = getpid and getpid() or tostring({}):gsub("%W", "") -- never math.random: a test would find other numbers with a cold cache
    local tmp = path .. "." .. pid .. "." .. seq .. ".tmp"
    local f = ioOpen(tmp, "wb")
    if not f then return false end
    local header = MAGIC .. "\n" .. VM_SIG .. "\n" .. stamp .. "\n" .. tostring(#body) .. "\n"
    local okW = f:write(header, body, "\n--END\n")
    local okC = f:close()
    if not (okW and okC) then
        osRemove(tmp)
        return false
    end
    if not osRename(tmp, path) then
        osRemove(tmp)
        return false
    end
    return true
end

-- Only what string.buffer preserves identically.
local function isPlain(v)
    local kind = type(v)
    if kind ~= "table" then return kind == "string" or kind == "number" or kind == "boolean" end
    if getmetatable(v) then return false end
    for k, x in next, v do
        if not isPlain(k) or not isPlain(x) then return false end
    end
    return true
end

-- Wrap Json.Decode so large JSON files decode via string.buffer on cache hits. Skips when a debug hook is active so script budgets stay exact.
function M.wrapJsonDecode(decode, minBytes)
    local threshold = minBytes or 65536
    return function(text, ...)
        if type(text) ~= "string" or #text < threshold or select("#", ...) > 0 or gethook() or not M.enabled() then
            return decode(text, ...)
        end
        local stamp = M.hashBytes(text)
        local name = "json_" .. stamp
        local cached = M.get(name, stamp)
        if type(cached) == "table" then return cached end
        local v, err = decode(text)
        if type(v) == "table" and isPlain(v) then
            M.put(name, stamp, v)
        end
        return v, err
    end
end

function M.setStamps(map)
    if type(map) ~= "table" then return end
    for k, v in pairs(map) do stamps[k] = v end
end

return M
