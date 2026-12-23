-- The text of a saved variables file (#1060). Format measured with CTProbeSaved on Era 1.15.9.71313 and Forever 1.60.1.71619.
-- A player's file is untrusted: read() accepts data only and never runs the text.
local M = {}
M.MAX_DEPTH = 190 -- the depth a file may nest is not measured (gap R18); this keeps the reader off the end of the C stack

-- The game keeps 16 significant digits, so 0.1 + 0.2 comes back as 0.3.
function M.number(v)
    if v ~= v or v == math.huge or v == -math.huge then return nil end
    return v == 0 and 0 or tonumber(("%.16g"):format(v))
end

local ESCAPES = { ["\\"] = "\\\\", ['"'] = '\\"', ["\n"] = "\\n", ["\r"] = "\\r", ["\0"] = "\\000" }
local function quoted(s) return '"' .. s:gsub('[\\"\n\r%z]', ESCAPES) .. '"' end
local function scalar(v)
    if type(v) == "string" then return quoted(v) end
    if type(v) == "number" then return ("%.16g"):format(v) end
    return tostring(v)
end
local ORDER = { number = 1, string = 2, boolean = 3 }
local function before(a, b)
    local x, y = type(a), type(b)
    if x ~= y then return ORDER[x] < ORDER[y] end
    if x == "boolean" then return a and not b end
    return a < b
end

-- names: the variables of the file, vars: their saved values. Keys are sorted; the game's own order follows its hash table.
function M.write(names, vars)
    local out = { "" }
    local function body(t)
        local n = #t
        for i = 1, n do
            local v = t[i]
            if type(v) == "table" then out[#out + 1] = "{"; body(v); out[#out + 1] = "},"
            else out[#out + 1] = scalar(v) .. "," end
        end
        local keys = {}
        for k in next, t do if not (type(k) == "number" and k >= 1 and k <= n and k % 1 == 0) then keys[#keys + 1] = k end end
        table.sort(keys, before)
        for _, k in ipairs(keys) do
            local v, head = t[k], "[" .. scalar(k) .. "] = "
            if type(v) == "table" then out[#out + 1] = head .. "{"; body(v); out[#out + 1] = "},"
            else out[#out + 1] = head .. scalar(v) .. "," end
        end
    end
    for _, name in ipairs(names) do
        local v = vars[name]
        if type(v) == "table" then out[#out + 1] = name .. " = {"; body(v); out[#out + 1] = "}"
        else out[#out + 1] = name .. " = " .. scalar(v) end
    end
    out[#out + 1] = ""
    return table.concat(out, "\r\n")
end

local UNESCAPE = { a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v" }
-- Returns the variables by name, or nil and the reason with its line.
function M.read(text)
    local at, find, sub, byte = 1, string.find, string.sub, string.byte
    if sub(text, 1, 3) == "\239\187\191" then at = 4 end
    local function fail(why)
        local line = 1
        for _ in sub(text, 1, at - 1):gmatch("\n") do line = line + 1 end
        error({ saved = ("line %d: %s"):format(line, why) }, 0)
    end
    local function space()
        while true do
            at = find(text, "[^ \t\r\n\f\v]", at) or #text + 1
            if sub(text, at, at + 1) ~= "--" then return end
            local eq = text:match("^%[(=*)%[", at + 2)
            if eq then
                local _, stop = find(text, "]" .. eq .. "]", at + 4, true)
                if not stop then fail("a comment has no end") end
                at = stop + 1
            else at = find(text, "\n", at, true) or #text + 1 end
        end
    end
    local function str()
        local quote, parts = sub(text, at, at), {}
        at = at + 1
        while true do
            local stop = find(text, quote == '"' and '["\\\n]' or "['\\\n]", at)
            if not stop then fail("a string has no end") end
            parts[#parts + 1] = sub(text, at, stop - 1)
            local c = sub(text, stop, stop)
            at = stop + 1
            if c == quote then return table.concat(parts) end
            if c == "\n" then at = stop; fail("a string has no end on its line") end
            local digits = text:match("^%d%d?%d?", at)
            if digits then
                if tonumber(digits) > 255 then fail("the escape \\" .. digits .. " is above 255") end
                parts[#parts + 1], at = string.char(tonumber(digits)), at + #digits
            else
                local e = sub(text, at, at)
                if e == "" then fail("a string has no end") end
                if e == "\r" and sub(text, at + 1, at + 1) == "\n" then e, at = "\n", at + 1 end
                parts[#parts + 1], at = UNESCAPE[e] or e, at + 1
            end
        end
    end
    local function number()
        local word = text:match("^%-?0[xX]%x+", at) or text:match("^%-?[%d.]+[eE][-+]?%d+", at) or text:match("^%-?[%d.]+", at)
        local v = word and tonumber(word)
        if not v or find(text, "^[%w_.]", at + #word) then fail("not a number") end
        at = at + #word
        return v == 0 and 0 or v
    end
    local value
    local function tableAt(depth)
        if depth > M.MAX_DEPTH then fail(("tables nest deeper than %d"):format(M.MAX_DEPTH)) end
        local out, slot = {}, 0
        at = at + 1
        while true do
            space()
            local c = sub(text, at, at)
            if c == "}" then at = at + 1; return out end
            if c == "" then fail("a table has no end") end
            local key
            if c == "[" then
                at = at + 1; space()
                key = value(depth); space()
                if key == nil or type(key) == "table" then fail("a key is text, a number or true or false") end
                if sub(text, at, at) ~= "]" then fail("] expected after a key") end
                at = at + 1; space()
                if sub(text, at, at) ~= "=" then fail("= expected after a key") end
                at = at + 1; space()
            else
                local word, stop = text:match("^([%a_][%w_]*)[ \t]*=()", at)
                if word then key, at = word, stop; space() else slot = slot + 1; key = slot end
            end
            out[key] = value(depth)
            space()
            c = byte(text, at)
            if c == 44 or c == 59 then at = at + 1 elseif c ~= 125 then fail("a comma or } expected") end
        end
    end
    function value(depth)
        local c = sub(text, at, at)
        if c == "{" then return tableAt(depth + 1) end
        if c == '"' or c == "'" then return str() end
        if find(c, "[%d.-]") then return number() end
        local word = text:match("^[%a_][%w_]*", at)
        if word == "true" or word == "false" or word == "nil" then
            at = at + #word
            if word == "nil" then return nil end
            return word == "true"
        end
        fail(c == "" and "the file ends before a value" or "only text, numbers, true, false, nil and tables may be saved")
    end
    local vars = {}
    local ok, err = pcall(function()
        space()
        while at <= #text do
            local name, stop = text:match("^([%a_][%w_]*)%s*=()", at)
            if not name then fail("a variable name and = expected") end
            at = stop; space()
            vars[name] = value(0)
            space()
            if sub(text, at, at) == ";" then at = at + 1; space() end
        end
    end)
    if ok then return vars end
    return nil, type(err) == "table" and err.saved or tostring(err)
end

return M
