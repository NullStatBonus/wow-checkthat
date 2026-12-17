local _, ns = ...

-- Each operation gets a new probe-owned table. Never freeze a game object.
function ns.tableCheck()
    if InCombatLockdown() then ns.say("tablecheck: wait until combat ends") return end
    local version, build, _, interface = GetBuildInfo()
    local out = {revision=1, build=version .. "." .. build, interface=interface, status="unavailable"}
    CTProbeDB.measure = CTProbeDB.measure or {}
    CTProbeDB.measure.freezeWrites = out
    if type(table.freeze) == "function" then
        out.status = "complete"
        local function check(label, fn)
            local t = {x=1}
            if not pcall(table.freeze, t) then out.status = "freeze-rejected"; return end
            local before = getmetatable(t)
            out[label] = pcall(fn, t)
            out[label .. "Changed"] = t.x ~= 1 or t.y ~= nil or getmetatable(t) ~= before
        end
        check("add", function(t) t.y = 2 end)
        check("replace", function(t) t.x = 2 end)
        check("delete", function(t) t.x = nil end)
        check("rawAdd", function(t) rawset(t, "y", 2) end)
        check("rawReplace", function(t) rawset(t, "x", 2) end)
        check("metatable", function(t) setmetatable(t, {}) end)
    end
    ns.say("tablecheck: " .. out.status .. "; /reload to save")
end
