-- Each function does one thing with a value. The test looks at the line of the error, so keep the lines. An error names the first line of a condition.
local _, ns = ...
SecretOps = {
    ["if"] = function(v) if v then return 1 end return 2 end,
    ["elseif"] = function(v) if not ns then return 0 elseif v then return 1 end return 2 end,
    ["while"] = function(v) while v do return 1 end return 2 end,
    ["until"] = function(v) repeat local x = v until x return 1 end,
    ["not"] = function(v) return not v end,
    ["and"] = function(v) return v and 1 end,
    ["or"] = function(v) return v or 1 end,
    ["=="] = function(v, w) return v == w end,
    ["~="] = function(v, w) return w ~= v end,
    ["<"] = function(v, w) return v < w end,
    [">="] = function(v, w) return w >= v end,
    ["#"] = function(v) return #v end,
    ["+"] = function(v) return v + 1 end,
    index = function(v) return v.name end,
    call = function(v) return v() end,
    method = function(v) return v:GetName() end,
    several = function(v)
        local list = { 1, 2 } -- a comment with if v == 1 then
        return list[1] == 1
            and v
            and 3
    end,
    keep = function(v) local t = { v }; return t[1] end,
    kind = function(v) return type(v) end,
    store = function(t, k) t.a, t[k] = 1, 1; return t[k] end,
    field = function(k) return ({ [k] = 1 })[k] end,
    join = function(v) return "a" .. v end,
    text = function(v) return assert(loadstring("local v = ...\nreturn v and 1", "=text"))(v) end,
}
