-- A level 9 run without Blizzard's UI code names what it used and cannot check (tests/fake_level10.lua, #1129).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local Runner = dofile("tools/entry_runner.lua")
local TOC = { era = "tests/fixtures/MockAddon/MockAddon_Vanilla.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }
local both = { "era", "forever" }
local function run(client, hook, level)
    local r = Runner.run({ toc = TOC[client], level = level or 9, steps = { { hook = "test" } } }, { uiSource = false, hooks = { test = hook } })
    assert(r.ok, r.steps[1] and r.steps[1].detail)
    return r.needsLevel10
end
for _, client in ipairs(both) do
    test(client .. ": every function that differs is noted when a test calls it", function()
        local want = {}
        for name in pairs(H.level10Needs(client)) do want[#want + 1] = name end
        table.sort(want)
        assert(#want > 15, "the list is empty")
        local got = run(client, function()
            for _, name in ipairs(want) do
                local space, key = name:match("^([^.]+)%.(.+)$")
                if name == "window GameMenuFrame" then ShowUIPanel(GameMenuFrame)
                elseif name == "window SettingsPanel" then SettingsPanel:Close()
                else pcall(space and _G[space][key] or _G[name]) end
            end
        end)
        T.same(got, want)
    end)
    test(client .. ": other calls, our own calls and older levels note nothing", function()
        T.eq(run(client, function() CreateFrame("Frame"):Show(); GetTime(); ShowUIPanel(CreateFrame("Frame")) end), nil, "nothing used")
        T.eq(run(client, function() CreateFramePool("Frame") end, 8), nil, "level 8")
        T.same(run(client, function() local pool = CreateFramePool("Frame"); pool:Acquire(); pool:ReleaseAll() end), { "CreateFramePool" })
    end)
    test(client .. ": the functions keep their identity, errors and security", function()
        run(client, function(ctx)
            T.eq(issecurevariable("CreateFramePool"), true, "secure")
            T.eq(SettingsPanel.Close, SettingsPanelMixin and SettingsPanelMixin.Close or SettingsPanel.Close, "one function under two names")
            local ok, err = pcall(function() SecondsToTime({}) end)
            T.ok(ok or not tostring(err):find("fake_level10", 1, true), tostring(err))
        end)
    end)
    test(client .. ": the caller decides, also through pcall and a secure hook", function()
        T.same(run(client, function() local make = CreateFramePool; pcall(make, "Frame") end), { "CreateFramePool" }, "pcall")
        T.same(run(client, function()
            local called
            hooksecurefunc("CreateFramePool", function() called = true end)
            CreateFramePool("Frame")
            T.eq(called, true)
        end), { "CreateFramePool" }, "a hooked function")
        T.same(run(client, function() GameMenuFrame:Show() end), { "window GameMenuFrame" }, "a direct Show, and not what our menu calls")
        T.same(run(client, function() if SettingsPanelMixin and SettingsPanelMixin.Close then SettingsPanelMixin.Close(SettingsPanel) else SettingsPanel:Close() end end), { "window SettingsPanel" })
        for _, method in ipairs({ "SetScript", "HookScript" }) do
            T.same(run(client, function(ctx)
                local box = CreateFrame("EditBox", nil, CreateFrame("ScrollFrame", nil, UIParent))
                box[method](box, "OnShow", CreateFramePool)
                box:Hide(); box:Show(); ctx.advance(0.1)
            end), { "CreateFramePool" }, method .. ": the client runs it")
        end
        local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p '" .. dir .. "'")
        T.finally(function() os.execute("rm -rf '" .. dir .. "'") end)
        local f = assert(io.open(dir .. "/fake_widgets.lua", "w")); f:write("return function() CreateFramePool('Frame') end"); f:close()
        local chunk = assert(loadfile(dir .. "/fake_widgets.lua"))()
        T.same(run(client, function() chunk() end), { "CreateFramePool" }, "the name of the addon's file does not matter")
    end)
end
finish()
