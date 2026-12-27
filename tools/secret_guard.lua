-- Makes the operations that the game forbids on a secret value fail in an addon's code (#1176, ct test option secrets).
-- Lua 5.1 has no metamethod for a boolean test, and == on a stand-in is only false. So the addon's source gets a call at each of these places:
--   if v then     becomes   if (N)(v) then            the same for elseif, while, until, not, and, or, #
--   a == b        becomes   ((N)(a , b))              the same for ~= < <= > >=
-- N is a number that says which operation it is. Numbers get a __call metamethod while a test with the option runs. So no name is added that an
-- addon could see, no local or upvalue is used up, and a file with its own environment works too. Lines stay where they were.
-- Module: G.rewrite(text) returns the new text, or nil and a reason. G.install(row) sets the metamethod; row(v) is the record of a secret.
-- G.remove() takes it away.
local M = {}
local BASE = 9007199254740880 -- near the largest whole number, so no addon calls it
local TEST, LEN = 1, 2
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
        want("(")
        while tok[i] and tok[i] ~= ")" do i = i + 1 end
        want(")"); block(); want("end")
    end
    local function constructor()
        want("{")
        while tok[i] and tok[i] ~= "}" do
            if tok[i] == "[" then i = i + 1; expr(0); want("]"); want("="); expr(0)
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
            if s == "." then i = i + 2
            elseif s == "[" then i = i + 1; expr(0); want("]")
            elseif s == ":" then i = i + 2; if tok[i] ~= "(" and tok[i] ~= "{" and not isString(tok[i]) then error("no call at token " .. i, 0) end
            elseif s == "(" then i = i + 1; if tok[i] ~= ")" then list() end; want(")")
            elseif s == "{" then constructor()
            elseif isString(s) then i = i + 1
            else return plain end
            plain = false
        end
    end
    function expr(limit)
        local first, plain = i, nil
        local s = tok[i]
        if s == "not" or s == "#" or s == "-" then
            i = i + 1
            local at = i
            local known = expr(UNARY)
            if s ~= "-" and not known then wrap(at, i - 1, s == "not" and TEST or LEN) end
            plain = true
        else plain = simple() end
        while LEFT[tok[i]] and LEFT[tok[i]] > limit do
            local op, at = tok[i], i
            i = i + 1
            if op == "and" or op == "or" then
                if not plain then wrap(first, at - 1, TEST) end
                local right = expr(LEFT[op])
                plain = plain and right
            elseif COMPARE[op] then
                expr(LEFT[op])
                -- The outer parentheses keep "return a == b" from being a tail call, which would lose the line of the error.
                pre[first] = ("((%.0f)("):format(BASE + COMPARE[op]) .. (pre[first] or "")
                instead[at], post[i - 1] = ",", (post[i - 1] or "") .. "))"
                changed, plain = true, true
            else
                expr(RIGHT[op] or LEFT[op])
                plain = true -- the operation itself fails on a secret
            end
        end
        return plain
    end
    local function condition() local first = i; if not expr(0) then wrap(first, i - 1, TEST) end end
    local function statement()
        local s = tok[i]
        i = i + 1
        if s == ";" or s == "break" then return
        elseif s == "if" then
            condition(); want("then"); block()
            while tok[i] == "elseif" do i = i + 1; condition(); want("then"); block() end
            if tok[i] == "else" then i = i + 1; block() end
            want("end")
        elseif s == "while" then condition(); want("do"); block(); want("end")
        elseif s == "do" then block(); want("end")
        elseif s == "repeat" then block(); want("until"); condition()
        elseif s == "for" then
            while tok[i] and tok[i] ~= "=" and tok[i] ~= "in" do i = i + 1 end
            i = i + 1
            list(); want("do"); block(); want("end")
        elseif s == "function" then
            while tok[i] and tok[i] ~= "(" do i = i + 1 end
            body()
        elseif s == "local" then
            if tok[i] == "function" then i = i + 2; body(); return end
            i = i + 1
            while tok[i] == "," do i = i + 2 end
            if tok[i] == "=" then i = i + 1; list() end
        elseif s == "return" then
            if tok[i] and tok[i] ~= ";" and not ENDS[tok[i]] then list() end
        else
            i = i - 1
            simple()
            while tok[i] == "," do i = i + 1; simple() end
            if tok[i] == "=" then i = i + 1; list() end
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

local hostType, setmeta = type, debug and debug.setmetatable
function M.install(row)
    local function check(v, what)
        local r = row(v)
        if r then error(("attempt to %s a secret %s value"):format(what, hostType(r.value)), 3) end
    end
    setmeta(0, { __call = function(n, a, b)
        local kind = n - BASE
        if kind == TEST then
            local r = row(a)
            if not r then return a end
            -- Only a secret boolean fails. The type of a secret is no secret, so nil is false and every other value is true.
            if hostType(r.value) == "boolean" then error("attempt to perform boolean test on a secret boolean value", 2) end
            if r.value == nil then return nil end
            return a
        elseif kind == LEN then check(a, "get length of"); return a
        elseif not (kind >= 3 and kind <= 8) then error("attempt to call a number value", 2) end
        check(a, "compare"); check(b, "compare")
        if kind == 3 then return a == b elseif kind == 4 then return a ~= b end
        local x, y = hostType(a), hostType(b)
        if x ~= y or x == "nil" or x == "boolean" then -- the message names the addon's line
            error(x == y and ("attempt to compare two %s values"):format(x) or ("attempt to compare %s with %s"):format(kind >= 7 and y or x, kind >= 7 and x or y), 2)
        end
        if kind == 5 then return a < b elseif kind == 6 then return a <= b elseif kind == 7 then return a > b end
        return a >= b
    end })
    M.on = true
end
function M.remove() if M.on then setmeta(0, nil); M.on = nil end end
return M
