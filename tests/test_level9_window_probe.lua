-- tools/ctprobe/CTProbeWindows in the fake client: it reads only the fixed lists with the allowed getters, waits out combat,
-- keeps to 40 frames a rendered frame and finishes. CT_PROBE_DUMP=1 prints the fake client's readings for tools/window_probe_compare.py.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local DIR = "tools/ctprobe/CTProbeWindows/"
local ALLOWED = {}
for name in ("GetObjectType IsShown IsVisible GetSize GetRect GetNumPoints GetPoint GetFrameStrata GetFrameLevel "
    .. "GetEffectiveScale GetID IsEnabled GetChecked IsForbidden GetName"):gmatch("%a+") do ALLOWED[name] = true end

local function read(path)
    local f = assert(io.open(path, "rb"))
    local text = f:read("*a")
    f:close()
    return (text:gsub("%-%-[^\n]*", ""))
end

test("window probe: the source calls only the listed getters on a Blizzard frame", function()
    local reader = read(DIR .. "Reader.lua")
    -- No method call syntax at all (path:gmatch is on a string): every getter goes through call() by name.
    T.eq(reader:gsub("path:gmatch", ""):match("[%w_%]%)]:[%a_]+%s*%("), nil)
    for name in reader:gmatch('[%(, ]"(%u%a+)"[%),]') do T.ok(ALLOWED[name], "Reader.lua names " .. name) end
    for _, file in ipairs({ "Reader.lua", "Checklist.lua" }) do
        local text = read(DIR .. file)
        for _, word in ipairs({ "Toggle", "ShowUIPanel", "HideUIPanel", "HookScript", "hooksecurefunc", "EnumerateFrames",
            "GetChildren", "GetRegions", "GetText", "pairs%(_G", "Click%(" }) do
            T.eq(text:find(word), nil, file .. " has " .. word)
        end
    end
    local status = os.execute("python3 tools/ctprobe/gen_windows.py --check >/dev/null")
    T.ok(status == 0 or status == true, "the window lists match the generator")
end)

-- How the fake client opens each window with its own means. A window it cannot open stays unread and is reported.
local function character(tab) return function() ToggleCharacter(tab) end end
local OPEN = {
    era = {
        character = character("PaperDollFrame"), reputation = character("ReputationFrame"), skills = character("SkillFrame"),
        honor = character("HonorFrame"), spellbook = function() ToggleSpellBook("spell") end,
        talents = function() ToggleTalentFrame() end, questlog = function() ToggleQuestLog() end,
        worldmap = function() ToggleWorldMap() end, friends = function() ToggleFriendsFrame(1) end,
        guild = function() ToggleGuildFrame() end, bags = function() ToggleBackpack() end,
        macros = function() ShowMacroFrame() end, gamemenu = function() ShowUIPanel(GameMenuFrame) end,
        settings = function() SettingsPanel:Open() end, help = function() HelpFrame:Show() end,
    },
    forever = {
        character = character("PaperDollFrame"), reputation = character("ReputationFrame"), skills = character("SkillsFrame"),
        spells = function() TogglePlayerSpellsFrame() end, professions = function() ToggleProfessionsBook() end,
        questlog = function() ToggleQuestLog() end, worldmap = function() ToggleWorldMap() end,
        friends = function() ToggleFriendsFrame() end, guild = function() ToggleGuildFrame() end,
        bags = function() ToggleBackpack() end, macros = function() ShowMacroFrame() end,
        gamemenu = function() ShowUIPanel(GameMenuFrame) end, settings = function() SettingsPanel:Open() end,
        help = function() HelpFrame:Show() end, calendar = function() ToggleCalendar() end,
    },
}

local function lua(v, out)
    if type(v) == "table" then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) if type(a) == type(b) then return a < b end return type(a) == "number" end)
        out[#out + 1] = "{"
        for _, k in ipairs(keys) do
            out[#out + 1] = type(k) == "string" and ("[%q]="):format(k) or "[" .. k .. "]="
            lua(v[k], out)
            out[#out + 1] = ",\n"
        end
        out[#out + 1] = "}"
    elseif type(v) == "string" then
        out[#out + 1] = ("%q"):format(v)
    else
        out[#out + 1] = tostring(v)
    end
end

local function frames(ctx, n) for _ = 1, n do ctx.advance(0.05) end end
-- Past the delay after entering the world, and until the login reading is saved.
local function settle(ctx)
    for _ = 1, 200 do
        if CTProbeWindowsDB.login then return end
        ctx.advance(0.1)
    end
    error("the login reading did not finish")
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function title()
    for _, region in ipairs({ CTProbeWindowsFrame:GetRegions() }) do
        local text = region.GetText and region:GetText()
        if text and (text:find("Wait") or text:find("window") or text:find("Finished")) then return text end
    end
end

local getinfo = debug.getinfo -- the addon under test does not see debug
-- Stock UI code reaches the same stand-ins (GameTooltip's OnHide hides its shopping tooltips), so only the probe's calls count.
local function fromProbe()
    local level = 3 -- past fromProbe and the stand-in's method
    local info = getinfo(level, "S")
    while info and info.what == "C" do level = level + 1; info = getinfo(level, "S") end -- the probe calls through pcall
    return info ~= nil and info.source:find("CTProbeWindows", 1, true) ~= nil
end

-- A stand-in for a Blizzard frame that records each method the probe calls on it or on anything below it.
local function spy(real, record)
    local made = {}
    local function wrap(object)
        if made[object] then return made[object] end
        local proxy = setmetatable({}, {
            __index = function(_, key)
                local value = object[key]
                if type(value) == "function" then
                    return function(_, ...) if fromProbe() then record(key) end return value(object, ...) end
                elseif type(value) == "table" then
                    return wrap(value)
                end
                return value
            end,
            __newindex = function(_, key) if fromProbe() then record("write " .. tostring(key)) end end,
        })
        made[object] = proxy
        return proxy
    end
    return wrap(real)
end

-- The probe's own lists, so the test knows each window's top frames.
local TOPS, LOGIN = {}, {}
for name, suffix in pairs({ era = "Vanilla", forever = "Camelot" }) do
    local ns = {}
    assert(loadfile(DIR .. "Windows_" .. suffix .. ".lua"))("CTProbeWindows", ns)
    TOPS[name], LOGIN[name] = {}, ns.login
    for _, w in ipairs(ns.windows) do TOPS[name][w.id] = w.tops end
end

local DUMP = os.getenv("CT_PROBE_DUMP")
for _, client in ipairs({ { "era", "Vanilla" }, { "forever", "Camelot" } }) do
    local name, toc = client[1], DIR .. "CTProbeWindows_" .. client[2] .. ".toc"

    test("window probe: " .. name .. " reads every window the fake client can open", function()
        local db, cannot, perFrame, called, total = nil, {}, 0, {}, 0
        W.ok(9, function(ctx)
            ctx.character({ talents = { canUseUI = true } })
            settle(ctx)
            frames(ctx, 2)
                        local counter = CreateFrame("Frame")
            local reads = 0
            counter:SetScript("OnUpdate", function() perFrame, reads = math.max(perFrame, reads), 0 end)
            local ids = {}
            for id in pairs(OPEN[name]) do ids[#ids + 1] = id end
            table.sort(ids)
            for _, id in ipairs(ids) do
                local opened = pcall(OPEN[name][id])
                frames(ctx, 1)
                -- Swap the open top frames for spies while the probe reads them.
                local swapped = {}
                for _, top in ipairs(TOPS[name][id]) do
                    local real = rawget(_G, top)
                    -- A spy returns the real frames from GetPoint, so a dump read through spies would lose the names of anchor targets.
                    if not DUMP and type(real) == "table" and real:IsShown() then
                        swapped[top] = real
                        rawset(_G, top, spy(real, function(method)
                            called[method] = true
                            if method == "GetObjectType" then reads, total = reads + 1, total + 1 end
                        end))
                    end
                end
                frames(ctx, 30)
                for top, real in pairs(swapped) do rawset(_G, top, real) end
                if not opened or not CTProbeWindowsDB.windows[id] then cannot[#cannot + 1] = id end
                if CloseAllWindows then pcall(CloseAllWindows) end
                frames(ctx, 2)
            end
            db = CTProbeWindowsDB
        end, toc)
        T.ok(db and next(db.windows), "windows were read")
        for method in pairs(called) do T.ok(ALLOWED[method], "the probe called " .. method) end
        T.ok(DUMP or total > 100, "the spy saw the reads")
        T.ok(db.windows.character.ui.scale, "each window has its own screen")
        T.ok(perFrame <= 40, "frames read in one rendered frame: " .. perFrame)
        T.ok(db.windows.character, "the character window")
        io.write(("window probe %s: %d read, at most %d frames a rendered frame, cannot open: %s\n"):format(
            name, (function() local n = 0 for _ in pairs(db.windows) do n = n + 1 end return n end)(), perFrame,
            #cannot > 0 and table.concat(cannot, " ") or "none"))
        if DUMP then
            local out = {}
            lua(db, out)
            io.write("--- CTProbeWindows ", name, "\nCTProbeWindowsDB = ", table.concat(out), "\n")
        end
    end)

    test("window probe: " .. name .. " takes the login reading after a delay, out of combat, within the limit", function()
        W.ok(9, function(ctx)
            local reads, perFrame, called, total = 0, 0, {}, 0
            local counter = CreateFrame("Frame")
            counter:SetScript("OnUpdate", function() perFrame, reads = math.max(perFrame, reads), 0 end)
            local swapped = {}
            for _, frame in ipairs(LOGIN[name]) do
                local real = rawget(_G, frame)
                if type(real) == "table" then
                    swapped[frame] = real
                    rawset(_G, frame, spy(real, function(method)
                        called[method] = true
                        if method == "IsShown" then reads, total = reads + 1, total + 1 end
                    end))
                end
            end
            frames(ctx, 40) -- two seconds
            T.eq(CTProbeWindowsDB.login, nil)
            T.ok(title():find("Wait"), title())
            ctx.combat(true)
            frames(ctx, 120)
            T.eq(CTProbeWindowsDB.login, nil)
            T.eq(total, 0)
            ctx.combat(false)
            settle(ctx)
            frames(ctx, 1)
            for frame, real in pairs(swapped) do rawset(_G, frame, real) end
            for method in pairs(called) do T.ok(method == "IsShown" or method == "IsForbidden", "called " .. method) end
            T.eq(count(CTProbeWindowsDB.login), #LOGIN[name])
            T.ok(total > 40, "the spy saw the reads: " .. total) -- only the listed frames that the fake client has
            T.ok(perFrame <= 40, "frames read in one rendered frame: " .. perFrame)
            T.eq(CTProbeWindowsDB.login.MailFrame, false)
            T.eq(CTProbeWindowsDB.login.CharacterFrame, false)
            T.ok(title():find("Open each window once"), title())
        end, toc)
    end)

    test("window probe: " .. name .. " does nothing in combat and finishes with Finish", function()
        W.ok(9, function(ctx)
            settle(ctx)
            local button = name == "era" and CharacterFrameCloseButton or CharacterFrame.CloseButton
            button.IsForbidden = function() return true end
            ToggleCharacter("PaperDollFrame")
            ctx.combat(true)
            T.ok(CharacterFrame:IsShown(), "the window is open while in combat")
            frames(ctx, 30)
            T.eq(next(CTProbeWindowsDB.windows), nil)
            ctx.combat(false)
            frames(ctx, 30)
            local read = CTProbeWindowsDB.windows.character
            T.ok(read)
            T.same(read.frames[name == "era" and "CharacterFrameCloseButton" or "CharacterFrame.CloseButton"], { forbidden = true })
            T.eq(CTProbeWindowsDB.done, nil)
            local clicked
            for _, child in ipairs({ CTProbeWindowsFrame:GetChildren() }) do
                if child:GetText() == "Finish" then child:Click() clicked = true end
            end
            T.ok(clicked and CTProbeWindowsDB.done, "finished")
            ShowUIPanel(GameMenuFrame)
            frames(ctx, 30)
            T.eq(CTProbeWindowsDB.windows.gamemenu, nil, "a finished result does not change")
            HideUIPanel(GameMenuFrame)
            T.ok(title():find("Finished, some windows skipped. Type /reload"), title())
            -- A second login of the same build keeps the finished result and its login reading.
            local login = count(CTProbeWindowsDB.login)
            ctx.reload()
            frames(ctx, 120)
            T.ok(CTProbeWindowsDB.done and CTProbeWindowsDB.windows.character, "kept after a reload")
            local extra = CTProbeWindowsDB.extra
            T.eq(extra.text[1].stage, "file load")
            T.eq(extra.text[#extra.text].stage, "1 s later")
            T.ok(extra.text[1].GameFontNormal.fresh > 0, "a text height")
            T.eq(extra.tooltip.events[1].what, "SetHyperlink first")
            T.eq(count(CTProbeWindowsDB.login), login)
            T.ok(title():find("Finished"), title())
        end, toc)
    end)

    test("window probe: " .. name .. " reads the character row only on its own tab", function()
        W.ok(9, function(ctx)
            settle(ctx)
            ToggleCharacter("ReputationFrame")
            frames(ctx, 40)
            T.ok(CTProbeWindowsDB.windows.reputation, "the reputation row")
            T.eq(CTProbeWindowsDB.windows.character, nil)
            ToggleCharacter("PaperDollFrame")
            frames(ctx, 40)
            T.ok(CTProbeWindowsDB.windows.character, "the character row")
        end, toc)
    end)

    test("window probe: " .. name .. " frames hidden after login in game are hidden here", function()
        local Json = {}
        assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", Json)
        local f = assert(io.open("tests/fixtures/CTProbe/login-frames.json"))
        local measured = Json.Json.Decode(f:read("*a")).clients[name]
        f:close()
        W.ok(9, function(ctx)
            settle(ctx)
            local wrong = {}
            for _, frame in ipairs(measured.hidden) do
                if CTProbeWindowsDB.login[frame] == true then wrong[#wrong + 1] = frame end
            end
            T.eq(table.concat(wrong, " "), "")
        end, toc)
    end)
end
W.finish()
