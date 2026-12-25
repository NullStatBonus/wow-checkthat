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
    test(client .. ": an error still names the caller, and the function stays secure", function()
        run(client, function()
            T.eq(issecurevariable("CreateFramePool"), true, "secure")
            local ok, err = pcall(function() CreateFramePool("NoSuchType"):Acquire() end)
            T.eq(ok or not err:find("fake_level10", 1, true), true, tostring(err))
        end)
    end)
end
finish()
