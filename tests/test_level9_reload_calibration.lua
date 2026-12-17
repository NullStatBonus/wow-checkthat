local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local sample = W.calibration()

local function packed(...)
    return { n = select("#", ...), v = { ... } }
end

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

-- Replay each saved counter, including the previous session seen by the dependent addon.
for _, suffix in ipairs({ "Vanilla", "Camelot" }) do
    local toc = "tools/ctprobe/CTProbeDepB/CTProbeDepB_" .. suffix .. ".toc"
    test("reload restores dependency data before dependent files on " .. suffix, function()
        W.final(function(ctx, st)
            sample(st, "H3", function(expected)
                local before = assert(expected.a.addonLoaded.counterBefore)
                CTProbeDepADB.counter = before
                CTProbeDepBDB.last = { depACounter = before }
                ctx.reload()
                T.same(CTProbeDepA, expected.a)
                T.same(CTProbeDepB, expected.b)
                T.eq(type(CTProbeDepADB), expected.depADb)
                T.same(CTProbeDepADB, { counter = expected.depACounterNow })
                T.same(CTProbeDepBDB, { last = expected.depBDbLast })
                T.same(packed(C_AddOns.IsAddOnLoaded("CTProbeDepA")), expected.depALoaded)
                T.same(packed(C_AddOns.IsAddOnLoaded("CTProbeDepB")), expected.depBLoaded)
            end)
        end, toc)
    end)

    test("reload restores demand-loaded data at ADDON_LOADED on " .. suffix, function()
        W.final(function(ctx, st)
            loadLoD()
            sample(st, "H5", function(expected)
                CTProbeLoDDB.loads = assert(expected.record.ADDON_LOADED.counterBefore)
                ctx.reload()
                T.eq(type(CTProbeLoD), expected.globalBefore)
                T.eq(CTProbeLoDDB, nil)
                T.same(packed(C_AddOns.IsAddOnLoaded("CTProbeLoD")), expected.loadedBefore)
                T.same(packed(C_AddOns.IsAddOnLoadOnDemand("CTProbeLoD")), expected.lod)
                T.same(packed(C_AddOns.LoadAddOn("CTProbeLoD")), expected.load)
                T.same(packed(C_AddOns.IsAddOnLoaded("CTProbeLoD")), expected.loadedAfter)
                ctx.advance(1)
                T.same(CTProbeLoD, expected.record)
                T.eq(type(CTProbeLoDDB), expected.dbNow)
                T.same(CTProbeLoDDB, { loads = expected.counterNow })
            end)
            local loads = CTProbeLoDDB.loads
            ctx.reload()
            T.eq(CTProbeLoDDB, nil)
            ctx.reload()
            loadLoD()
            T.eq(CTProbeLoDDB.loads, loads + 1)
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
        ["Late/Late.toc"] = "## Interface: 11509\n## LoadOnDemand: 1\n## SavedVariablesPerCharacter: LateDB\nLate.xml\n",
        ["Late/Late.xml"] = [[<Ui><Frame name="DeferredFixture"><Scripts>
            <OnLoad>self.initialized = dofile == nil and io == nil</OnLoad>
        </Scripts></Frame></Ui>]],
    }
    local dir = W.tmpTree(files)
    T.finally(function()
        for name in pairs(files) do os.remove(dir .. "/" .. name) end
        for _, folder in ipairs({ "Early", "Late", "Main" }) do os.remove(dir .. "/" .. folder) end
        os.remove(dir)
    end)
    W.ok(9, function(ctx)
        local loaded, reason
        C_Timer.After(0, function() loaded, reason = C_AddOns.LoadAddOn("Late") end)
        ctx.advance(0)
        T.ok(loaded, reason)
        T.eq(DeferredFixture.initialized, true)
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
