local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local function capture(ok, ...)
    if not ok then return { err = ... } end
    return { n = select("#", ...), v = { ... } }
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " character addon preferences survive save and reload", function()
        W.final(function(ctx)
            local me, other = UnitGUID("player"), "Player-1-999999"
            local a = C_AddOns
            a.DisableAddOn("mockaddon", other)
            T.eq(a.GetAddOnEnableState("MockAddon"), 1)
            T.eq(a.GetAddOnEnableState("MockAddon", me), 2)
            T.eq(a.GetAddOnEnableState("MockAddon", other), 0)
            T.eq(a.IsAddOnLoadable("MockAddon", other), false)
            T.eq(select(4, a.GetAddOnInfo("MockAddon")), true)
            a.SaveAddOns()
            a.EnableAddOn("MockAddon", other)
            T.eq(a.GetAddOnEnableState("MockAddon"), 2)
            a.ResetAddOns()
            T.eq(a.GetAddOnEnableState("MockAddon"), 1)
            ctx.reload()
            a = C_AddOns
            T.eq(a.GetAddOnEnableState("MockAddon", other), 0)
            a.DisableAllAddOns()
            a.EnableAddOn("MockAddon", me)
            T.eq(a.GetAddOnEnableState("MockAddon"), 1)
            T.eq(a.GetAddOnEnableState("MockAddon", other), 0)
            T.eq(a.IsAddOnLoadable("MockAddon", me), true)
            a.EnableAllAddOns(other)
            T.eq(a.GetAddOnEnableState("MockAddon", other), 2)
            a.DisableAllAddOns(me)
            T.eq(select(5, a.GetAddOnInfo("MockAddon")), "DISABLED")
            a.EnableAddOn("MockAddon")
            T.eq(a.GetAddOnEnableState("MockAddon"), 2)
        end, toc)
    end)
    test("level 9: addon queries match " .. name .. " H9", function()
        local fields = H.tocFields(toc)
        W.final(function(_, st)
            local h = sample(st, "H9")
            local api = C_AddOns
            -- The running probe can be enabled on only some characters.
            if h.enable.CTProbe.nameOnly.v[1] == 1 then
                api.DisableAddOn("MockAddon", "Player-1-999999")
            end
            for probe, addon in pairs({ CTProbe = "MockAddon", ctprobe = "mockaddon", CTProbeNoSuchAddon = "CTProbeNoSuchAddon" }) do
                local info = h.info[probe]
                -- The run loads the fixture's TOC. Sparse returns have string keys in JSON.
                local values = {}
                for i, value in pairs(info.v) do values[tonumber(i)] = value end
                if h.exists[probe].v[1] then
                    values[1], values[2], values[3] = addon, fields.title, fields.notes
                end
                T.same(capture(pcall(api.GetAddOnInfo, addon)), { n = info.n, v = values }, probe .. " info")
                T.same(capture(pcall(api.DoesAddOnExist, addon)), h.exists[probe], probe .. " exists")
                T.same(capture(pcall(api.GetAddOnDependencies, addon)), h.deps[probe], probe .. " deps")
                T.same({
                    nameOnly = capture(pcall(api.GetAddOnEnableState, addon)),
                    nameNil = capture(pcall(api.GetAddOnEnableState, addon, nil)),
                    nilName = capture(pcall(api.GetAddOnEnableState, nil, addon)),
                }, h.enable[probe], probe .. " enable")
            end
            local expected = h.index.err:gsub("range of 1 to %d+", "range of 1 to " .. api.GetNumAddOns())
            T.same(capture(pcall(api.GetAddOnInfo, 0)), { err = expected }, "invalid index")
        end, toc)
    end)
end

test("level 8 keeps legacy addon query results", function()
    T.eq(W.ok(8, function()
        return select("#", C_AddOns.GetAddOnInfo(1)) .. "/" .. C_AddOns.GetAddOnEnableState(nil, "MockAddon")
    end, W.ERA), "returned [7/0]")
end)

W.finish()
