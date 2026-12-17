local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

local function session()
    local st, fire, ns = CP.probe(H, T, { client = "forever", widgets = true, gameData = true,
        level8 = true, level9 = true, clock = { frameStep = 1 / 32 } })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71346", "", 16001 end)
    fire("PLAYER_LOGIN")
    return st, ns.gaps
end

test("widget collection paces the approved readers and saves their real results", function()
    local st, G = session()
    local calls, times = {}, {}
    for id, reader in pairs(G.readers) do
        local original = reader.fn
        if original then
            reader.fn = function(...)
                calls[#calls + 1] = id
                times[#times + 1] = GetTime()
                return original(...)
            end
        end
    end
    SlashCmdList.CTPROBE("gaps widgets")
    st.advance(0.75)
    T.same(calls, { "W7" })
    st.setCombat(true)
    st.advance(2)
    T.same(calls, { "W7" })
    st.setCombat(false)
    st.advance(12)
    T.same(calls, { "W7", "W11", "W10", "W9" })
    for i = 2, #times do T.ok(times[i] - times[i - 1] >= 1) end

    local db = G.db()
    T.eq(#db.W7.v.samples, 12)
    T.ok(db.W11.v.editBox and db.W11.v.buttonPanel)
    T.ok(db.W10.v.layouts)
    T.eq(db.W9.v.duration, 0.5)
    T.eq(db.W21, nil, "SOLO Settings reader stays separate")
    T.eq(CTProbeDB.collect, nil)
    T.eq(CTProbeDB.inventory, nil)
    T.ok(CP.has("widgets: readings saved"))

    SlashCmdList.CTPROBE("gaps widgets")
    st.advance(12)
    T.eq(#calls, 4, "saved readings are skipped")
end)

test("stopping widget collection discards an in-flight reader's result", function()
    local st, G = session()
    for _, id in ipairs({ "W7", "W11", "W10" }) do G.put(id, { saved = true, layouts = { sample = true } }) end
    local started = false
    local original = G.readers.W9.fn
    G.readers.W9.fn = function(...)
        started = true
        return original(...)
    end
    SlashCmdList.CTPROBE("gaps widgets")
    T.ok(started)
    SlashCmdList.CTPROBE("gaps stop")
    st.advance(12)
    T.eq(G.db().W9, nil)
    T.eq(G.db().W7.v.saved, true)
end)

test("W9 stops an animation when the loop callback never arrives", function()
    local st, G = session()
    local frame, group
    local create = CreateFrame
    H.stub(_G, "CreateFrame", function(...)
        local f = create(...)
        local createGroup = f.CreateAnimationGroup
        f.CreateAnimationGroup = function(self)
            frame, group = self, createGroup(self)
            local setScript = group.SetScript
            group.SetScript = function(g, event, fn)
                if event ~= "OnLoop" then setScript(g, event, fn) end
            end
            return group
        end
        return f
    end)
    local result
    G.readers.W9.fn(function(value) result = value end)
    st.advance(2)
    T.ok(group:IsPlaying())
    T.eq(result, nil)
    st.advance(5)
    T.eq(result.looping, "REPEAT")
    T.eq(group:IsPlaying(), false)
    T.eq(frame:IsShown(), false)
    for _, row in ipairs(result.events) do T.ok(row.ev ~= "OnStop") end
end)

test("empty layout snapshots stay open for retry", function()
    local st, G = session()
    G.put("W7", { saved = true })
    G.put("W11", { saved = true })
    G.readers.W10.fn = function(done) done({ layouts = {}, noLayouts = true }) end
    SlashCmdList.CTPROBE("gaps widgets")
    st.advance(3)
    T.eq(G.db().W10, nil)
    T.eq(G.db().W9, nil)
end)

test("contracts capture protection and all 215 explicit getters without running restricted code or setter trials", function()
    local st, G = session()
    local executions, widgets = 0, {}
    local create = CreateFrame
    H.stub(_G, "CreateFrame", function(kind, name, parent, template)
        local f = create(kind, name, parent, template)
        if template == "SecureHandlerBaseTemplate" then f.Execute = function() executions = executions + 1 end end
        widgets[#widgets+1] = f
        return f
    end)
    SlashCmdList.CTPROBE("gaps contracts")
    st.advance(4)
    local db = G.db()
    T.ok(db.W19)
    T.same(db.W19.v.protected, { n = 2, v = { true, true } })
    T.eq(executions, 0)
    local count, types = 0, 0
    for _, row in pairs(db.W23.v.types) do
        types = types + 1
        T.eq(row.setters, nil)
        T.eq(row.methods, nil)
        T.eq(row.getters.GetAlpha, nil)
        T.ok(row.getters.GetScript.err)
        for _ in pairs(row.getters) do count = count + 1 end
    end
    T.eq(types, 14)
    T.eq(count, 215)
    for _, w in ipairs(widgets) do T.ok(not w:IsShown()) end
end)

test("contracts stop between widgets and discard partial results", function()
    local st, G = session()
    G.put("W19", { protected = { n = 2, v = { true, true } } })
    local create, count = CreateFrame, 0
    H.stub(_G, "CreateFrame", function(...) count = count + 1; return create(...) end)
    SlashCmdList.CTPROBE("gaps contracts")
    T.ok(count > 0)
    local started = count
    SlashCmdList.CTPROBE("gaps stop")
    st.advance(3)
    T.eq(count, started)
    T.eq(G.db().W23, nil)
    T.eq(G.pendingBatch, nil)
end)

test("panel refresh leaves occupied slots and item links alone", function()
    local st, G = session()
    local busy, links = true, 0
    H.stub(_G, "GetUIPanel", function(slot) if busy and slot == "center" then return UIParent end end)
    H.stub(_G, "SetItemRef", function() links = links + 1 end)
    SlashCmdList.CTPROBE("gaps panel")
    st.advance(2)
    T.eq(G.db().W24, nil)
    T.eq(CTProbePanel, nil)
    busy = false
    SlashCmdList.CTPROBE("gaps panel")
    st.advance(2)
    T.ok(G.db().W24)
    T.eq(links, 0)
    T.eq(G.db().W24.v.afterShow.shown, true)
    T.eq(CTProbePanel:IsShown(), false)
    T.eq(UIPanelWindows.CTProbePanel, nil)
end)
test("focused tooltip command never falls back to the legacy text reader", function()
    local st, G = session()
    local called = 0
    G.publicTooltip = function() called = called + 1; return G.WAIT end
    G.readers.T3.fn = function() return { private = true } end
    SlashCmdList.CTPROBE("gaps tooltip")
    st.advance(2)
    T.eq(called, 1)
    T.eq(G.db().T3, nil)
end)

test("controls require a free list, avoid enumeration and ignore later dropdowns", function()
    local st, G = session()
    local enumerated = false
    H.stub(_G, "EnumerateFrames", function() enumerated = true end)
    local list = DropDownList1
    list:Show()
    SlashCmdList.CTPROBE("gaps controls")
    st.advance(2)
    T.ok(list:IsShown())
    T.eq(G.db().W15, nil)
    list:Hide()
    SlashCmdList.CTPROBE("gaps controls")
    st.advance(2)
    T.ok(G.db().W15)
    local result = G.db().W15.v
    T.eq(enumerated, false)
    T.eq(result.menu, nil)
    T.eq(result.dropdown.owner, true)
    T.eq(list:IsShown(), false)
    T.ok(result.sliders.UISliderTemplate.minmax)
    list:Show()
    list:Hide()
    T.same(result.dropdown.events, { "OnShow", "OnHide" })
end)

test("template refresh attempts only previously rejected types, once each and one per update", function()
    local st, G = session()
    local create, calls, seen, previous = CreateFrame, 0, {}, nil
    H.stub(_G, "CreateFrame", function(kind, name, parent, template)
        if template then
            calls = calls + 1
            seen[template] = (seen[template] or 0) + 1
            if previous == GetTime() then seen.burst = true end
            previous = GetTime()
        end
        return create(kind, name, parent, template)
    end)
    SlashCmdList.CTPROBE("gaps templates")
    T.eq(calls, 1)
    st.advance(5)
    T.eq(calls, 53)
    T.eq(seen.burst, nil)
    T.eq(seen.CustomAuraButtonTemplate, nil)
    local result = G.db().W12.v
    T.eq(result.count, 53)
    for template, entry in pairs(result.templates) do
        T.eq(seen[template], 1)
        T.ok(entry.err:find("forbidden frame", 1, true))
    end
end)

test("reputation snapshots keep only ordered row types from the current provider", function()
    local _, G = session()
    local root = CreateFrame("Frame")
    local box = CreateFrame("Frame", nil, root)
    local rows = { { isHeader = true, isChild = false, name = "private" },
        { isHeader = true, isChild = true }, { isHeader = false, isChild = true } }
    local provider = { GetCollection = function() return rows end, GetSize = function() return #rows end }
    box.GetDataProvider = function() return provider end
    box.GetExtent = function() return 409 end
    H.stub(_G, "ReputationFrame", root)
    root.ScrollBox = box
    T.eq(G.scrollReading(root).boxes[1].rowKinds, "HSE")
    rows[1].isHeader = "unknown"
    T.eq(G.scrollReading(root).boxes[1].rowKinds, nil)
end)
finish()
