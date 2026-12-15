local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function loadLoD()
    T.same({ C_AddOns.IsAddOnLoaded("CTProbeLoD") }, { false, false })
    T.eq(CTProbeLoD, nil)
    T.eq(C_AddOns.IsAddOnLoadOnDemand("CTProbeLoD"), true)
    T.eq(CTProbeLoDDB, nil)
    local function loaded(...)
        T.eq(select("#", ...), 2)
        T.same({ ... }, { true })
    end
    loaded(C_AddOns.LoadAddOn("CTProbeLoD"))
    T.same({ C_AddOns.IsAddOnLoaded("CTProbeLoD") }, { true, true })
end

-- CTProbe H3, Era 1.15.9.71313 and Forever 1.60.1.71346.
-- Normalize the saved counter to 1. All retained readings agree on the relative values.
for _, suffix in ipairs({ "Vanilla", "Camelot" }) do
    local toc = "tools/ctprobe/CTProbeDepB/CTProbeDepB_" .. suffix .. ".toc"
    test("reload restores dependency data before dependent files on " .. suffix, function()
        W.ok(9, function(ctx)
            ctx.reload()
            T.same(CTProbeDepA, {
                fileScope = { db = "nil" },
                addonLoaded = { db = "table", counterBefore = 1, counterAfter = 2 },
                order = { "file", "ADDON_LOADED" },
            })
            T.same(CTProbeDepB, {
                fileScope = { depADb = "table", depACounter = 2, depAGlobal = "table", depAAddonLoadedSeen = true },
                addonLoaded = { depADb = "table", depACounter = 2, depAGlobal = "table", ownDb = "table",
                    previousSession = { depACounter = 1 } },
                order = { "file", "ADDON_LOADED" },
            })
            T.same(CTProbeDepADB, { counter = 2 })
            T.same(CTProbeDepBDB, { last = { depACounter = 2 } })
        end, toc)
    end)

    -- CTProbe H5, same builds. Check the second session, after a real runner reload.
    test("reload restores demand-loaded data at ADDON_LOADED on " .. suffix, function()
        W.ok(9, function(ctx)
            loadLoD()
            ctx.reload()
            loadLoD()
            ctx.advance(1)
            T.same(CTProbeLoD, {
                fileScope = { db = "nil", loggedIn = true },
                ADDON_LOADED = { db = "table", loggedIn = true, counterBefore = 1, counterAfter = 2 },
                order = { "file", "ADDON_LOADED" },
            })
            T.same(CTProbeLoDDB, { loads = 2 })
            ctx.reload()
            T.eq(CTProbeLoDDB, nil)
            ctx.reload()
            loadLoD()
            T.eq(CTProbeLoDDB.loads, 3)
            CTProbeLoDDB = nil
            ctx.reload()
            loadLoD()
            T.eq(CTProbeLoDDB.loads, 1)
        end, toc)
    end)
end

test("load-on-demand and dependency character data stay with their owner", function()
    local files = {
        ["Main/Main.toc"] = "## Interface: 11509\n## Dependencies: Early\nMain.lua\n",
        ["Main/Main.lua"] = "",
        ["Early/Early.toc"] = "## Interface: 11509\n## SavedVariablesPerCharacter: EarlyDB\nEarly.lua\n",
        ["Early/Early.lua"] = "",
        ["Late/Late.toc"] = "## Interface: 11509\n## LoadOnDemand: 1\n## SavedVariablesPerCharacter: LateDB\nLate.lua\n",
        ["Late/Late.lua"] = "",
    }
    local dir = W.tmpTree(files)
    T.finally(function()
        for name in pairs(files) do os.remove(dir .. "/" .. name) end
        for _, folder in ipairs({ "Early", "Late", "Main" }) do os.remove(dir .. "/" .. folder) end
        os.remove(dir)
    end)
    W.ok(9, function(ctx)
        T.ok(C_AddOns.LoadAddOn("Late"))
        EarlyDB, LateDB = "first", false
        ctx.reload({ character = { name = "Other", realm = "Realm" } })
        T.eq(EarlyDB, nil)
        T.ok(C_AddOns.LoadAddOn("Late"))
        T.eq(LateDB, nil)
        EarlyDB, LateDB = "second", true
        ctx.reload({ character = { name = "Tester", realm = "Realm" } })
        T.eq(EarlyDB, "first")
        T.ok(C_AddOns.LoadAddOn("Late"))
        T.eq(LateDB, false)
    end, dir .. "/Main/Main.toc")
end)

W.finish()
