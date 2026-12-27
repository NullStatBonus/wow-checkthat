-- Decoded JSON files on disk, for the test suite of this repository (#1095). Decoding a large file takes 30 to 400 ms, and reading the same tables in
-- LuaJIT's binary form takes a tenth of that. Each test process needs the same few files.
-- The Makefile sets CT_DECODED to build/decoded. Without it nothing is stored, so ct test leaves no files with an addon author.
-- A copy is named after a hash of the text. A changed file never reads an old copy, and any other value of CT_DECODED is just another folder.
-- return function(dir, io, os) gives wrap(decode), or nil when this LuaJIT has no string.buffer.
local LARGE, VERSION = 100000, "1"
return function(dir, io, os)
    local hasBuffer, buffer = pcall(require, "string.buffer")
    local hasFfi, ffi = pcall(require, "ffi")
    if not hasBuffer or not hasFfi then return nil end
    local bit = require("bit")
    -- Kept here: a strict client hides its host's libraries while an addon runs.
    local bxor, rol, tohex, cast = bit.bxor, bit.rol, bit.tohex, ffi.cast
    local open, rename, remove, execute = io.open, os.rename, os.remove, os.execute
    local getmetatable, gethook, next, pcall, type, tostring, floor = debug.getmetatable, debug.gethook, next, pcall, type, tostring, math.floor
    local encode, decodeBuffer = buffer.encode, buffer.decode
    local made = false
    local function hash(text)
        local words, n = cast("const uint64_t *", text), floor(#text / 8)
        local a, b = 0x9E3779B97F4A7C15ULL, 0xC2B2AE3D27D4EB4FULL
        for i = 0, n - 1 do
            a = rol(bxor(a, words[i]) * 0x9FB21C651E98DF25ULL, 29)
            b = rol(b + words[i], 31) * 0x9E3779B185EBCA87ULL
        end
        for i = n * 8 + 1, #text do a = bxor(a, text:byte(i)) * 0x100000001B3ULL end
        return tohex(a, 16) .. tohex(b, 16) .. "-" .. #text
    end
    -- Only what the binary form keeps exactly.
    local function plain(v)
        local kind = type(v)
        if kind ~= "table" then return kind == "string" or kind == "number" or kind == "boolean" end
        if getmetatable(v) then return false end
        for k, x in next, v do if not plain(k) or not plain(x) then return false end end
        return true
    end
    local function store(path, v)
        if not made then made = true; execute("mkdir -p '" .. dir:gsub("'", "'\\''") .. "' 2>/dev/null") end
        -- Test processes run side by side. A rename is whole or not at all.
        local part = path .. "." .. tostring({}):match("0x%x+") .. os.time()
        local f = open(part, "wb")
        if not f then return end
        local ok = f:write(encode(v))
        f:close()
        if not ok or not rename(part, path) then remove(part) end
    end
    return function(decode)
        return function(text, ...)
            -- A debug hook counts instructions, so the budget of a run stays the same with and without a copy.
            if type(text) ~= "string" or #text < LARGE or select("#", ...) > 0 or gethook() then return decode(text, ...) end
            local path = dir .. "/" .. VERSION .. "-" .. hash(text)
            local f = open(path, "rb")
            if f then
                local data = f:read("*a")
                f:close()
                local ok, v = pcall(decodeBuffer, data)
                if ok and type(v) == "table" then return v end
            end
            local v, err = decode(text)
            if type(v) == "table" and plain(v) then store(path, v) end
            return v, err
        end
    end
end
