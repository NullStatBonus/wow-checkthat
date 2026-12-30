-- Makes the operations that the game forbids on a secret value fail in an addon's code (#1176, ct test option secrets).
-- Lua 5.1 has no metamethod for a boolean test, and == on a stand-in is only false. So the addon's source gets a call at each of these places:
--   if v then     becomes   if (N)(v) then            the same for elseif, while, until, not, and, or, #
--   a == b        becomes   ((N)(a , b))              the same for ~= < <= > >=
--   t[k] = v      becomes   t[(N)(k)] = v             the same for { [k] = v }
-- N is a number that says which operation it is. Numbers get a __call metamethod while a test with the option runs. So no name is added that an
-- addon could see, no local or upvalue is used up, and a file with its own environment works too. Lines stay where they were.
-- Module: G.rewrite(text) returns the new text, or nil and a reason. G.install(row) sets the metamethod; row(v) is the record of a secret.
-- G.remove() takes it away.
local M = {}
local BASE = 9007199254740880 -- near the largest whole number, so no addon calls it
local TEST, LEN, KEY = 1, 2, 9
local SWAPPED = 10 -- added to a comparison that gets its second value first
local COMPARE = { ["=="] = 3, ["~="] = 4, ["<"] = 5, ["<="] = 6, [">"] = 7, [">="] = 8 }
local LEFT = { ["or"] = 1, ["and"] = 2, ["<"] = 3, [">"] = 3, ["<="] = 3, [">="] = 3, ["~="] = 3, ["=="] = 3, [".."] = 5, ["+"] = 6, ["-"] = 6,
    ["*"] = 7, ["/"] = 7, ["%"] = 7, ["^"] = 10 }
local RIGHT = { [".."] = 4, ["^"] = 9 } -- these two go to the right
local UNARY = 8
local ENDS = { ["end"] = true, ["else"] = true, ["elseif"] = true, ["until"] = true }

function M.rewrite(text)
    local Lua51 = M.lua51
    if text:byte(1) == 27 then return nil, "it is bytecode" end
    text = text:gsub("^\239\187\191", ""):gsub("\r\n", "\n"):gsub("\n\r", "\n"):gsub("\r", "\n")
    local tok, from, to = {}, {}, {}
    Lua51.checkText(text, "?", function(start, after)
        local s, n = text:sub(start, after - 1), #tok
        if s == "=" and (tok[n] == "=" or tok[n] == "~" or tok[n] == "<" or tok[n] == ">") and to[n] == start then
            tok[n], to[n] = tok[n] .. s, after
        else tok[n + 1], from[n + 1], to[n + 1] = s, start, after end
    end)
    local pre, post, instead, changed = {}, {}, {}, false
    local i = 1
    local expr, block
    local key --  the last index of the path that simple read, { first token, last token }
    -- The locals of the function that is read now. An upvalue is not one: Lua reads it before the right side of a comparison runs.
    local scope = {}
    local function declare(name) scope[name] = true end
    local function inside(fn)
        local outer = scope
        scope = setmetatable({}, { __index = outer })
        fn()
        scope = outer
    end
    local function want(s)
        if tok[i] ~= s then error("expected " .. s .. " at token " .. i, 0) end
        i = i + 1
    end
    local function wrap(first, last, kind)
        pre[first] = ("(%.0f)("):format(BASE + kind) .. (pre[first] or "")
        post[last] = (post[last] or "") .. ")"
        changed = true
    end
    local function list() expr(0); while tok[i] == "," do i = i + 1; expr(0) end end
    local function body() -- after the word function and its name
        local outer = scope
        scope = { self = true }
        want("(")
        while tok[i] and tok[i] ~= ")" do declare(tok[i]); i = i + 1 end
        want(")"); block(); want("end")
        scope = outer
    end
    local function constructor()
        want("{")
        while tok[i] and tok[i] ~= "}" do
            if tok[i] == "[" then
                i = i + 1
                local first = i
                if not expr(0) then wrap(first, i - 1, KEY) end
                want("]"); want("="); expr(0)
            elseif tok[i + 1] == "=" then i = i + 2; expr(0)
            else expr(0) end
            if tok[i] == "," or tok[i] == ";" then i = i + 1 end
        end
        want("}")
    end
    local function isString(s) return s ~= nil and (s:match("^[\"']") or #s > 1 and s:sub(1, 1) == "[") and true end
    -- Whether the value is never a secret: a constant, a table, a function, or the answer of a comparison or of not.
    local function simple()
        local s = tok[i]
        key = nil
        if s == nil then error("the file ends in an expression", 0) end
        if s == "nil" or s == "true" or s == "false" or s:match("^%.?%d") then i = i + 1; return true end
        if s == "..." then i = i + 1; return false end
        if s == "function" then i = i + 1; body(); return true end
        if s == "{" then constructor(); return true end
        local plain = false
        if isString(s) then i = i + 1; return true
        elseif s == "(" then i = i + 1; plain = expr(0); want(")")
        elseif s:match("^[%a_]") then i = i + 1
        else error("no expression at token " .. i, 0) end
        while true do
            s = tok[i]
            local found
            if s == "." then i = i + 2
            elseif s == "[" then
                i = i + 1
                local first = i
                if not expr(0) then found = { first, i - 1 } end
                want("]")
            elseif s == ":" then i = i + 2; if tok[i] ~= "(" and tok[i] ~= "{" and not isString(tok[i]) then error("no call at token " .. i, 0) end
            elseif s == "(" then i = i + 1; if tok[i] ~= ")" then list() end; want(")")
            elseif s == "{" then constructor()
            elseif isString(s) then i = i + 1
            else return plain end
            plain, key = false, found
        end
    end
    -- Returns whether the value is never a secret. Then, for a boolean test of the whole: the first token of the last part that nothing tested yet,
    -- and whether that part is never a secret. In "a and b or c" the parts a and b have their test already, so only c needs one.
    function expr(limit)
        local first, plain = i, nil
        local s = tok[i]
        if s == "not" or s == "#" or s == "-" then
            i = i + 1
            local at = i
            plain = expr(UNARY)
            if s ~= "-" then
                if not plain then wrap(at, i - 1, s == "not" and TEST or LEN) end
                plain = s == "not"
            end
        else plain = simple() end
        local part, partPlain = first, plain
        while LEFT[tok[i]] and LEFT[tok[i]] > limit do
            local op, at = tok[i], i
            i = i + 1
            if op == "and" or op == "or" then
                if not partPlain then wrap(part, at - 1, TEST) end
                local right, rightPart, rightPlain = expr(LEFT[op])
                plain, part, partPlain = plain and right, rightPart, rightPlain
            elseif COMPARE[op] then
                expr(LEFT[op])
                -- Lua reads a local on the left after the right side ran. A call can change it, so the helper gets it last.
                local late = first == at - 1 and scope[tok[first]]
                -- The outer parentheses keep "return a == b" from being a tail call, which would lose the line of the error.
                pre[first] = ("((%.0f)("):format(BASE + COMPARE[op] + (late and SWAPPED or 0)) .. (pre[first] or "")
                instead[at] = late and "" or ","
                if late then instead[first] = "" end
                post[i - 1] = (post[i - 1] or "") .. (late and ", " .. tok[first] or "") .. "))"
                changed, plain, part, partPlain = true, true, first, true
            else
                plain = expr(RIGHT[op] or LEFT[op]) and plain -- a metamethod can give a secret
                part, partPlain = first, plain
            end
        end
        return plain, part, partPlain
    end
    local function condition()
        local _, part, plain = expr(0)
        if not plain then wrap(part, i - 1, TEST) end
    end
    local function scoped() inside(block) end
    local function statement()
        local s = tok[i]
        i = i + 1
        if s == ";" or s == "break" then return
        elseif s == "if" then
            condition(); want("then"); scoped()
            while tok[i] == "elseif" do i = i + 1; condition(); want("then"); scoped() end
            if tok[i] == "else" then i = i + 1; scoped() end
            want("end")
        elseif s == "while" then condition(); want("do"); scoped(); want("end")
        elseif s == "do" then scoped(); want("end")
        elseif s == "repeat" then inside(function() block(); want("until"); condition() end)
        elseif s == "for" then
            local from1 = i
            while tok[i] and tok[i] ~= "=" and tok[i] ~= "in" do i = i + 1 end
            local to1 = i - 1
            i = i + 1
            list(); want("do")
            inside(function() for n = from1, to1 do declare(tok[n]) end; block() end)
            want("end")
        elseif s == "function" then
            while tok[i] and tok[i] ~= "(" do i = i + 1 end
            body()
        elseif s == "local" then
            if tok[i] == "function" then declare(tok[i + 1]); i = i + 2; body(); return end
            local names = { tok[i] }
            i = i + 1
            while tok[i] == "," do names[#names + 1] = tok[i + 1]; i = i + 2 end
            if tok[i] == "=" then i = i + 1; list() end
            for _, name in ipairs(names) do declare(name) end
        elseif s == "return" then
            if tok[i] and tok[i] ~= ";" and not ENDS[tok[i]] then list() end
        else
            i = i - 1
            simple()
            local keys = { key }
            while tok[i] == "," do i = i + 1; simple(); keys[#keys + 1] = key end
            if tok[i] == "=" then
                for _, k in ipairs(keys) do wrap(k[1], k[2], KEY) end
                i = i + 1; list()
            end
        end
    end
    function block() while tok[i] and not ENDS[tok[i]] do statement() end end
    local ok, why = pcall(function() block(); if tok[i] then error("unexpected " .. tok[i], 0) end end)
    if not ok then return nil, why end
    if not changed then return text end
    local out, last = {}, 1
    for n = 1, #tok do
        if pre[n] or post[n] or instead[n] then
            out[#out + 1] = text:sub(last, from[n] - 1) .. (pre[n] or "") .. (instead[n] or tok[n]) .. (post[n] or "")
            last = to[n]
        end
    end
    out[#out + 1] = text:sub(last)
    return table.concat(out)
end

local hostType, getmeta, setmeta = type, debug and debug.getmetatable, debug and debug.setmetatable
local function meta(v, name) local mt = getmeta(v); return hostType(mt) == "table" and rawget(mt, name) or nil end
local OLD = {} -- what install replaced, { table, key, value }
-- P gives secrets, the table from a secret to its record, hide(...), which makes values secret, and trusted(level), whether the simulator or Blizzard's code calls.
function M.install(P)
    M.remove()
    -- Read directly: this runs for each comparison and table write of an addon, and a call costs a budget hook (#1248).
    local secrets = P.secrets
    local function refuse(r, what) error(("attempt to %s a secret %s value"):format(what, hostType(r.value)), 3) end
    M.old = getmeta(0)
    setmeta(0, { __call = function(n, a, b)
        local kind = n - BASE
        if kind == TEST then
            local r = secrets[a]
            if not r then return a end
            -- Only a secret boolean fails. The type of a secret is no secret, so nil is false and every other value is true.
            if hostType(r.value) == "boolean" then error("attempt to perform boolean test on a secret boolean value", 2) end
            if r.value == nil then return nil end
            return a
        elseif kind == LEN then if secrets[a] then refuse(secrets[a], "get length of") end; return a
        elseif kind == KEY then if secrets[a] then refuse(secrets[a], "store a table key that is") end; return a end
        if kind > SWAPPED then kind, a, b = kind - SWAPPED, b, a end
        if not (kind >= 3 and kind <= 8) then error("attempt to call a number value", 2) end
        local r = secrets[a] or secrets[b]
        if r then refuse(r, "compare") end
        if kind == 3 then return a == b elseif kind == 4 then return a ~= b end
        local x, y = hostType(a), hostType(b)
        -- The message names the addon's line. A pair with a metamethod is left to Lua.
        if x ~= y or x ~= "number" and x ~= "string" and not (meta(a, "__lt") or meta(a, "__le")) then
            if kind >= 7 then x, y = y, x end
            error(x == y and ("attempt to compare two %s values"):format(x) or ("attempt to compare %s with %s"):format(x, y), 2)
        end
        if kind == 5 then return a < b elseif kind == 6 then return a <= b elseif kind == 7 then return a > b end
        return a >= b
    end })
    M.on = true
    local function replace(t, name, make)
        local old = hostType(t) == "table" and rawget(t, name)
        if hostType(old) ~= "function" then return end
        OLD[#OLD + 1] = { t, name, old }
        rawset(t, name, make(old))
    end
    -- type names the real type of a secret.
    replace(_G, "type", function(old) return function(...)
        local r = secrets[(...)]
        if r and not P.trusted(2) then return old(r.value) end
        return old(...)
    end end)
    -- Numbers have no metatable in the game.
    replace(_G, "getmetatable", function(old) return function(...)
        if hostType((...)) == "number" then return nil end
        return old(...)
    end end)
    -- The game lets an addon put secret texts and numbers into a text, which is then a secret too.
    local function joins(old)
        return function(...)
            local values, n, secret = { ... }, select("#", ...), false
            for i = 1, n do
                local r = secrets[values[i]]
                if r then values[i], secret = r.value, true end
            end
            if not secret or P.trusted(2) then return old(...) end
            return P.hide(old(unpack(values, 1, n)))
        end
    end
    for _, name in ipairs({ "format", "strjoin", "strconcat" }) do replace(_G, name, joins) end
    for _, name in ipairs({ "format", "join", "concat" }) do replace(_G.string, name, joins) end
end
function M.remove()
    if not M.on then return end
    for i = #OLD, 1, -1 do local o = OLD[i]; rawset(o[1], o[2], o[3]); OLD[i] = nil end
    setmeta(0, M.old)
    M.on, M.old = nil, nil
end
return M
