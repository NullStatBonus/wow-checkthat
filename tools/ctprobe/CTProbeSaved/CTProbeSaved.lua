-- Gap #1060: how the game writes a saved variables file, and what comes back. The file itself is the main evidence.
-- PRIVACY: it writes only the made-up values below, the build and what they looked like after a load.
local function deep(n) return n > 0 and { deep(n - 1) } or "bottom" end
local function values()
    local shared = { 1 }
    return {
        numbers = { third = 1 / 3, tenth = 0.1, big = 2 ^ 53, bigger = 2 ^ 63, huge = 1e300, tiny = 1e-300, minusZero = -0, half = 0.5, negative = -12, hex = 4294967295 },
        strings = { newline = "a\nb", crlf = "a\r\nb", tab = "a\tb", quote = 'a"b', apostrophe = "a'b", backslash = "a\\b", zero = "a\0b", bell = "a\7b",
            delete = "a\127b", accent = "\195\169", badUtf8 = "a\233b", color = "|cffff0000red|r", brackets = "]]", empty = "" },
        keys = { ["a b"] = 1, ["1"] = "text one", [1] = "number one", [1.5] = 2, [-1] = 3, [true] = 4, [false] = 5, ["end"] = 6, ["\195\169"] = 7, ["a\nb"] = 8 },
        list = { 1, 2, 3 }, hole = { 1, nil, 3 }, trailing = { 1, 2, nil }, emptyTable = {}, deep = deep(50),
        shared = { one = shared, two = shared }, booleans = { yes = true, no = false },
        dropped = { func = function() end, frame = CreateFrame("Frame"), kept = 1 },
        meta = setmetatable({ own = 1 }, { __index = { inherited = 2 } }),
    }
end
local function look(v, depth)
    if type(v) == "number" then return ("number %.17g"):format(v) end
    if type(v) == "string" then return "string " .. v:gsub("[^%w%p ]", function(c) return ("<%d>"):format(c:byte()) end) end
    if type(v) ~= "table" then return tostring(v) end
    if (depth or 0) > 60 then return "too deep" end
    local rows = {}
    for k, x in next, v do rows[#rows + 1] = look(k, (depth or 0) + 1) .. " = " .. look(x, (depth or 0) + 1) end
    table.sort(rows)
    return "{" .. table.concat(rows, "; ") .. "}"
end
CTProbeSavedValues = "set while the file loads"
CTProbeSavedNever = "set while the file loads, never saved before"
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == "CTProbeSaved" then
        local version, build = GetBuildInfo()
        local key = tostring(version) .. "." .. tostring(build)
        CTProbeSavedSeen = type(CTProbeSavedSeen) == "table" and CTProbeSavedSeen or {}
        local seen = CTProbeSavedSeen[key] or { loads = 0 }
        CTProbeSavedSeen[key] = seen
        seen.loads = seen.loads + 1
        seen.never = seen.never or look(CTProbeSavedNever)
        if type(CTProbeSavedValues) == "table" then
            seen.values = {}
            for k, v in pairs(CTProbeSavedValues) do seen.values[k] = look(v) end
            seen.odd = look(CTProbeSavedOddValues)
            seen.sharedStays = CTProbeSavedValues.shared and CTProbeSavedValues.shared.one == CTProbeSavedValues.shared.two
        end
        CTProbeSavedValues, CTProbeSavedNever = values(), nil
        f.back = seen.values ~= nil
    elseif event == "PLAYER_LOGIN" then
        print("|cff33ff99CTProbeSaved|r: " .. (f.back and "done. Type /reload once more to save." or "step 1 of 2. Type /reload now."))
    end
end)
