-- Lua 5.1 scanner. The game runs Lua 5.1; LuaJIT, which runs the tests, accepts more. This finds what differs:
--   goto and ::labels::            rejected by Lua 5.1
--   \x \z \u{ in a short string    Lua 5.1 reads them as the plain letter, LuaJIT reads an escape
--   \M (any unknown escape)        Lua 5.1 reads the plain letter, LuaJIT rejects the file
-- The escape findings are warnings (M.isWarning): the game loads such a file. M.fixText(text) gives the text as the game reads
-- it, so the fake client can load the file with Lua 5.1's strings.
--   LL, ULL and i number suffixes  Lua 5.1 rejects the number, LuaJIT reads a 64-bit or imaginary number
--   [[ inside a [[ ]] string or comment   Lua 5.1 rejects the nesting; use [=[ ]=] (LuaJIT accepts it)
-- Module: local L = dofile("tools/lua51_check.lua"); L.check(path) and L.checkText(text, name) give a list of
-- "file:line: message". Command line (exit 1 on a finding):
--   luajit tools/lua51_check.lua [--globals] FILE.lua|FILE.toc ...
-- --globals also fails when a file outside a Libs or Libraries folder reads io, os, jit, ffi, require, package, loadfile or
-- dofile as a global (read from the bytecode listing, luajit -bl, so a field such as x.os does not count).
local M = {}

M.BANNED = { "io", "os", "jit", "ffi", "require", "package", "loadfile", "dofile" }

local KEYWORD = {}
for w in ("and break do else elseif end false for function if in local nil not or repeat return then true until while"):gmatch("%a+") do KEYWORD[w] = true end

-- Tokens after which a statement can start (or that end an expression, so the next word begins a statement).
local ENDS = {}
for w in ("then do else end repeat true false nil string number ) ] } ... ; ::"):gmatch("%S+") do ENDS[w] = true end

-- The escapes Lua 5.1 knows (a backslash then one of these, a digit or a line end); any other is read as the plain letter.
local KNOWN_ESCAPE = { a = true, b = true, f = true, n = true, r = true, t = true, v = true, ["\\"] = true, ['"'] = true, ["'"] = true, ["\n"] = true }

-- Whether a finding is a warning: the game loads the code, with a string that may not be what the author meant.
function M.isWarning(msg) return msg:find(": Lua 5.1 reads \\", 1, true) ~= nil end

-- checkText(text, name): findings, then the positions (in the text with line ends made \n) of the backslashes Lua 5.1 drops,
-- then that text.
function M.checkText(text, name, token)
    name = name or "?"
    text = text:gsub("\r\n", "\n"):gsub("\n\r", "\n"):gsub("\r", "\n") -- Lua counts \r\n, \n\r and a lone \r as one line end
    local out, drops = {}, {}
    local line, pos, n = 1, 1, #text
    local prev -- the last token: a name, keyword, or symbol
    local function add(msg) out[#out + 1] = ("%s:%d: %s"):format(name, line, msg) end
    local function lines(s) for _ in s:gmatch("\n") do line = line + 1 end end
    -- A long bracket [==[ ... ]==] starting at p. Returns the position after it, or nil when p is not one.
    local function longEnd(p)
        local eq = text:match("^%[(=*)%[", p)
        if not eq then return nil end
        local _, e = text:find("]" .. eq .. "]", p + #eq + 2, true)
        return (e or n) + 1
    end
    if text:sub(1, 1) == "#" then pos = (text:find("\n", 1, true) or n) end -- a first line starting with # is skipped
    -- Lua 5.1 rejects a [[ inside a level-0 long string or comment. a..b is the span of the whole bracket.
    local function nested(a, b)
        if not text:match("^%[%[", a) and not text:match("^%-%-%[%[", a) then return end
        local from = text:match("^%-%-", a) and a + 4 or a + 2
        local at = text:find("[[", from, true)
        if at and at < b then
            local save = line
            for _ in text:sub(a, at - 1):gmatch("\n") do line = line + 1 end
            add("Lua 5.1 rejects [[ inside a [[ ]] string or comment (nesting is deprecated). Use [=[ ]=] for the outer one.")
            line = save
        end
    end
    while pos <= n do
        local start = pos
        local c = text:sub(pos, pos)
        if c == "\n" then line = line + 1; pos = pos + 1
        elseif c:match("%s") then pos = pos + 1
        elseif text:sub(pos, pos + 1) == "--" then
            local e = longEnd(pos + 2)
            if e then nested(pos, e - 2); lines(text:sub(pos, e - 1)); pos = e
            else pos = (text:find("\n", pos, true) or n + 1) end
        elseif c == "[" and longEnd(pos) then
            local e = longEnd(pos); nested(pos, e - 2); lines(text:sub(pos, e - 1)); pos = e; prev = "string"
        elseif c == '"' or c == "'" then
            local p = pos + 1
            while p <= n do
                local d = text:sub(p, p)
                if d == "\\" then
                    local nx = text:sub(p + 1, p + 1)
                    if nx == "x" then add("Lua 5.1 reads \\x as the letter x, LuaJIT reads a hex byte. Use \\ddd for this byte.")
                    elseif nx == "z" then add("Lua 5.1 reads \\z as the letter z, LuaJIT skips the white space after it. Write the string on one line.")
                    elseif nx == "u" and text:sub(p + 2, p + 2) == "{" then add("Lua 5.1 reads \\u as the letter u, LuaJIT reads a code point. Use \\ddd bytes for this character.")
                    elseif nx ~= "" and not KNOWN_ESCAPE[nx] and not nx:match("%d") then
                        add(("Lua 5.1 reads \\%s as the letter %s, LuaJIT rejects the file. Write \\\\ for a backslash."):format(nx, nx))
                    end
                    if nx ~= "" and not KNOWN_ESCAPE[nx] and not nx:match("%d") then drops[#drops + 1] = p end
                    if nx == "\n" then line = line + 1 end
                    p = p + 2
                elseif d == c or d == "\n" then break
                else p = p + 1 end
            end
            pos = p + 1; prev = "string"
        elseif c:match("[%a_]") then
            local w = text:match("^[%w_]+", pos)
            if w == "goto" then
                local nxt = text:match("^%s*([%a_][%w_]*)", pos + 4)
                local starts = prev == nil or ENDS[prev] or (prev:match("^[%a_]") and not KEYWORD[prev] and prev ~= "goto")
                if nxt and not KEYWORD[nxt] and starts then
                    add("Lua 5.1 rejects goto. Use a flag, break or a function with return instead.")
                end
            end
            pos = pos + #w; prev = w
        elseif c:match("%d") or (c == "." and text:sub(pos + 1, pos + 1):match("%d")) then
            -- the whole numeral: mantissa, exponent, then every name character after it (LL, i, _000, b1010)
            local num = text:match("^0[xX]%x*%.?%x*", pos)
            local hexfloat = false
            if num then
                local ex = text:match("^[pP][+-]?%d+", pos + #num)
                hexfloat = ex ~= nil or num:find(".", 1, true) ~= nil
                num = num .. (ex or "")
            else
                num = text:match("^%d*%.?%d*", pos)
                num = num .. (text:match("^[eE][+-]?%d+", pos + #num) or "")
            end
            local suffix = text:match("^[%w_]*", pos + #num)
            local low = suffix:lower()
            -- Both M5 captures accept an integer hex mantissa with an unsigned p exponent.
            if hexfloat and not (suffix == "" and num:match("^0[xX]%x+[pP]%d+$")) then add("Unsupported hex number with a fraction or signed p exponent (" .. num .. suffix .. "). Write a decimal number.")
            elseif low == "ll" or low == "ull" then add("Lua 5.1 rejects the number suffix " .. suffix .. ". Use a plain number.")
            elseif low == "i" then add("Lua 5.1 rejects the number suffix " .. suffix .. ". Imaginary numbers do not exist there.")
            elseif num == "0" and low:match("^b[01]+$") then add("Lua 5.1 rejects a binary number (" .. num .. suffix .. "). Write a decimal or hex number.")
            elseif suffix:find("_", 1, true) then add("Lua 5.1 rejects _ inside a number (" .. num .. suffix .. "). Remove the underscore.") end
            pos = pos + #num + #suffix; prev = "number"
        elseif c == "&" or c == "|" or (c == "~" and text:sub(pos + 1, pos + 1) ~= "=")
            or ((c == "<" or c == ">") and text:sub(pos + 1, pos + 1) == c) then
            add("Lua 5.1 rejects this bit operator. Use the bit library instead.")
            pos = pos + ((c == "<" or c == ">") and 2 or 1)
            prev = c
        elseif text:sub(pos, pos + 1) == "::" then
            add("Lua 5.1 rejects :: (a goto label). Remove the label.")
            local label = text:match("^::%s*[%a_][%w_]*%s*::", pos)
            pos = pos + (label and #label or 2); prev = "::"
        elseif text:sub(pos, pos + 2) == "..." then pos = pos + 3; prev = "..."
        elseif text:sub(pos, pos + 1) == ".." then pos = pos + 2; prev = ".."
        else pos = pos + 1; prev = c end
        if token and not c:match("%s") and text:sub(start, start + 1) ~= "--" then
            token(start, pos, c)
        end
    end
    return out, drops, text
end

-- The text as Lua 5.1 reads it: each escape Lua 5.1 reads as a plain letter loses its backslash. Lines stay where they were.
local function fixed(_, drops, norm)
    if #drops == 0 then return norm end
    local parts, from = {}, 1
    for _, p in ipairs(drops) do parts[#parts + 1] = norm:sub(from, p - 1); from = p + 1 end
    parts[#parts + 1] = norm:sub(from)
    return table.concat(parts)
end

function M.fixText(text)
    return fixed(M.checkText(text, "?"))
end

-- M5: dynamic text chunks follow the same syntax and escape rules as TOC files.
local compile = loadstring

-- Both guards wrap a receiver without duplicating its evaluation or moving lines.
local function guardReceivers(text, name, calls)
    if text:byte(1) == 27 or text:sub(1, 1) == "#" then return end
    text = text:gsub("^\239\187\191", ""):gsub("\r\n", "\n"):gsub("\n\r", "\n"):gsub("\r", "\n")
    local tokens, at, open, stack, edits = {}, {}, {}, {}, {}
    local function identifier(i)
        local s = tokens[i]
        return s and s:match("^[%a_]") and not KEYWORD[s]
    end
    local function suffix(i)
        if tokens[i] == "]" then return open[i] end
        if identifier(i) and tokens[i-1] == "." then return i-1 end
    end
    local function receiver(i)
        while i > 0 do
            if identifier(i) then
                if tokens[i-1] ~= "." and tokens[i-1] ~= ":" then return i end
                i = i - 2
            elseif tokens[i] == "]" then
                i = open[i] - 1
            elseif tokens[i] == ")" then
                local p = open[i]
                if not identifier(p-1) and tokens[p-1] ~= ")" and tokens[p-1] ~= "]" then return p end
                i = p - 1
            else return end
        end
    end
    local braces = 0
    local function assignment(i)
        while i > 0 do
            local last = suffix(i)
            if last then
                local first = receiver(last - 1)
                if not first then return end
                edits[at[first]], edits[at[last]] = true, false
                i = first - 1
            elseif identifier(i) and braces == 0 then
                -- A bare name inside a constructor can be a field initializer.
                i = i - 1
            else return end
            if tokens[i] ~= "," then return end
            i = i - 1
        end
    end
    M.checkText(text, name, function(start, after, c)
        local i = #tokens + 1
        tokens[i], at[i] = text:sub(start, after-1), start
        if c == "{" then braces = braces + 1
        elseif c == "}" then braces = braces - 1
        elseif c == "(" or c == "[" and after == start+1 then
            if calls and c == "(" then
                -- Walk a named or indexed path, leaving definitions and calls
                -- on computed return values alone.
                local method = tokens[i-2] == ":" and identifier(i-1)
                local first = method and i-3 or i-1
                while suffix(first) do first = suffix(first)-1 end
                if identifier(first) and tokens[first-1] ~= "function" and tokens[first-1] ~= ":" then
                    edits[at[first]] = true
                    if method then
                        -- Keep comments and line breaks between ':' and the key.
                        edits[at[i-2]], edits[at[i-1]] = ",", '"' .. tokens[i-1] .. '"'
                        edits[start] = ',"method")'
                    elseif tokens[i-1] == "]" then
                        -- LuaJIT reports a literal string key as a field.
                        local key = open[i-1] == i-3 and tokens[i-2]
                        edits[start] = key and key:match("^[\"'][%a_][%w_]*[\"']$") and "," .. key .. ")" or ",false)"
                    elseif first < i-1 then
                        edits[start] = ',"' .. tokens[i-1] .. '")'
                    else
                        edits[start] = ',"' .. tokens[first] .. '","name")'
                    end
                end
            end
            stack[#stack+1] = i
        elseif c == "]" or c == ")" then
            open[i] = stack[#stack]
            stack[#stack] = nil
        elseif not calls and c == "=" and text:sub(after, after) ~= "=" and not (tokens[i-1] or ""):match("^[=<>~]$") then
            assignment(i-1)
        end
    end)
    if not next(edits) then return end
    local var = calls and "__ctCall" or "__ctWrite"
    while text:find(var, 1, true) do var = var .. "_" end
    local parts, from = { "local " .. var .. " = ...; return function(...) " }, 1
    for i, pos in ipairs(at) do
        local edit = edits[pos]
        if type(edit) == "string" then
            parts[#parts+1] = text:sub(from, pos-1) .. edit
            from = tokens[i] == "(" and pos or pos + #tokens[i]
        elseif edit ~= nil then
            parts[#parts+1] = text:sub(from, pos-1) .. (edits[pos] and var .. "(" or ")")
            from = pos
        end
    end
    -- A wrapper can exceed Lua's upvalue limit. Fall back to the original chunk.
    return compile(table.concat(parts) .. text:sub(from) .. "\nend", name)
end

-- LuaJIT bypasses __newindex for existing keys. In addon files using freeze,
-- a.b[k] = v becomes guard(a.b)[k] = v.
function M.guardWrites(text, name)
    return guardReceivers(text, name, false)
end

-- Pass the field name for legacy attribution, false for an indexed call.
-- obj:read(...) becomes guard(obj, "read", "method")(...), evaluating obj once.
function M.guardTestCalls(text, name)
    return guardReceivers(text, name, true)
end

function M.loadstring(text, name, mode)
    if type(text) ~= "string" or text:byte() == 27 then return compile(text, name, mode) end
    local findings, drops, norm = M.checkText(text, name or "loadstring")
    for _, msg in ipairs(findings) do
        if not M.isWarning(msg) then return nil, msg end
    end
    return compile(fixed(findings, drops, norm), name, mode)
end

-- LuaJIT stops at 65536 constants in one function, where the game's Lua 5.1 allows 262144. A data file with one very large table needs more.
-- split returns the same code with each large table constructor built from parts, each in a function of its own. Lines stay where they were.
-- It returns nil when it finds nothing to split, or when the file has more constants than the game allows.
local PART = 180000 -- bytes: too short to hold 65536 different constants
function M.split(text)
    text = text:gsub("^\239\187\191", "") -- the code goes behind a new first line, where a byte order mark is an error
    local distinct, count = {}, 0
    for word in text:gmatch("[%w_.]+") do
        if not distinct[word] then distinct[word] = true; count = count + 1 end
    end
    if count > 262144 then return nil end -- an upper bound of the constants; past it the game may refuse the file too
    distinct = nil
    local at, stack, big = 1, {}, {}
    while true do
        local s = text:find("[\"'%[%]{}(),;%-]", at)
        if not s then break end
        local c = text:sub(s, s)
        at = s + 1
        if c == '"' or c == "'" then
            while true do
                local e = text:find("[\\" .. c .. "]", at)
                if not e then return nil end
                at = e + 1
                if text:sub(e, e) == c then break end
                at = at + 1
            end
        elseif c == "-" or c == "[" then
            local eq = text:match(c == "-" and "^%-%[(=*)%[" or "^(=*)%[", at)
            if eq then
                local _, e = text:find("]" .. eq .. "]", at, true)
                if not e then return nil end
                at = e + 1
            elseif c == "-" and text:sub(at, at) == "-" then
                at = text:find("\n", at, true) or #text + 1
            end
        elseif c == "{" or c == "(" then stack[#stack + 1] = { from = s, seps = {} }
        elseif c == "}" or c == ")" then
            local t = table.remove(stack)
            if not t then return nil end
            t.to = s
            if c == "}" and s - t.from > PART then big[#big + 1] = t end
        elseif (c == "," or c == ";") and stack[#stack] then
            local t = stack[#stack]
            t.seps[#t.seps + 1] = s
        end
    end
    if #big == 0 or #stack > 0 then return nil end
    -- Only a table with a key for every entry is split: its parts merge without counting positions.
    local edits = {}
    for _, t in ipairs(big) do
        local from, start = t.from + 1, t.from + 1
        local cuts, keyed, names = {}, true, {}
        for i = 1, #t.seps + 1 do
            local sep = t.seps[i] or t.to
            local entry = text:sub(start, math.min(sep - 1, start + 4000)):gsub("%-%-%[(=*)%[.-%]%1%]", " "):gsub("%-%-[^\n]*", " ")
            if entry:find("%S") and not entry:find("^%s*%[[^%[=]") and not entry:find("^%s*[%a_][%w_]*%s*=[^=]") then keyed = false; break end
            -- A key that comes twice needs the game's own order of assignment (the second can be nil), so that table stays whole.
            local name = entry:match("^%s*([%a_][%w_]*)%s*=[^=]")
            name = name and '"' .. name .. '"' or (entry:match("^%s*%[%s*(.-)%s*%]%s*=") or ""):gsub("^'(.*)'$", '"%1"')
            if name ~= "" and names[name] then keyed = false; break end
            names[name] = true
            if t.seps[i] and sep - from > PART then cuts[#cuts + 1] = sep; from = sep + 1 end
            start = sep + 1
        end
        if keyed and #cuts > 0 then
            edits[#edits + 1] = { t.from, "__ct_join({(function() return {" }
            for _, cut in ipairs(cuts) do edits[#edits + 1] = { cut, "} end)(),(function() return {" } end
            edits[#edits + 1] = { t.to, "} end)()})" }
        end
    end
    if #edits == 0 then return nil end
    table.sort(edits, function(a, b) return a[1] < b[1] end)
    local out, last = { "local function __ct_join(p) local t = p[1]; for i = 2, #p do for k, v in next, p[i] do t[k] = v end end return t end " }, 1
    for _, e in ipairs(edits) do
        out[#out + 1] = text:sub(last, e[1] - 1)
        out[#out + 1] = e[2]
        last = e[1] + 1
    end
    out[#out + 1] = text:sub(last)
    return table.concat(out)
end

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a"); f:close()
    return s
end

function M.check(path)
    local text = readFile(path)
    if not text then return { path .. ":0: cannot read the file" } end
    return M.checkText(text, path)
end

-- Banned globals a file reads, as "file: reads the global name" (needs luajit on the path).
function M.bannedGlobals(path)
    local out, seen = {}, {}
    local p = io.popen("luajit -bl '" .. path:gsub("'", "'\\''") .. "' 2>&1")
    if not p then return { path .. ": cannot list the bytecode" } end
    local banned = {}
    for _, b in ipairs(M.BANNED) do banned[b] = true end
    local gReg -- the register that just received _G, so the next TGETS on it is _G.name or _G["name"]
    for l in p:lines() do
        local g = l:match('GGET%s.-;%s*"([^"]+)"')
        if not g and gReg then
            local src, key = l:match('TGETS%s+%d+%s+(%d+)%s+%d+%s*;%s*"([^"]+)"')
            if src == gReg then g = key end
        end
        gReg = nil
        if l:match('GGET%s+%d+%s+%d+%s*;%s*"_G"') then gReg = l:match("GGET%s+(%d+)") end
        if g and banned[g] and not seen[g] then seen[g] = true; out[#out + 1] = ("%s: reads the global %s. The game does not give addons this global."):format(path, g) end
        if l:find("luajit:", 1, true) then out[#out + 1] = l end
    end
    p:close()
    return out
end

local function main(args)
    local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
    local globals = false
    local files, base = {}, {} -- base: the addon folder of a file, so library folders are matched below it
    for _, a in ipairs(args) do
        if a == "--globals" then globals = true
        elseif a:match("%.toc$") then
            local H = select(5, dofile(here .. "/tests/harness.lua")())
            local list, err = H.tocFiles(a)
            if not list then io.stderr:write(a, ": ", err, "\n"); os.exit(1) end
            local dir = a:match("^(.*)/[^/]+$") or "."
            for _, f in ipairs(list) do files[#files + 1] = f; base[f] = dir end
        else files[#files + 1] = a; base[a] = a:match("^(.*)/[^/]+$") or "." end
    end
    local bad = 0
    for _, f in ipairs(files) do
        local found = M.check(f)
        local below = "/" .. f:sub(#base[f] + 2):lower()
        if globals and not below:find("/libs/", 1, true) and not below:find("/libraries/", 1, true) then
            for _, g in ipairs(M.bannedGlobals(f)) do found[#found + 1] = g end
        end
        for _, m in ipairs(found) do print(m); bad = bad + 1 end
    end
    os.exit(bad == 0 and 0 or 1)
end

if arg and arg[0] and arg[0]:find("lua51_check%.lua$") then main(arg) end
return M
