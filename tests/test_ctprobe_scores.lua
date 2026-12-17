local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

local function session(client)
    local _, _, ns = CP.probe(H, T, { client = client, widgets = true, gameData = true,
        level8 = true, level9 = true })
    local rows = {}
    local function capture(event)
        ns.scoreEvidence(client == "era", function(key, row) rows[key] = row end, event)
    end
    return rows, capture
end

local function instance(kind, map)
    H.stub(_G, "GetInstanceInfo", function() return nil, kind, nil, nil, nil, nil, nil, map end)
end

test("Era records only the overworld START baseline and retains exact public tuple shape", function()
    local rows, capture = session("era")
    instance("none", 529)
    H.stub(_G, "issecretvalue", function(value) return value == 77 end)
    H.stub(_G, "C_UIWidgetManager", setmetatable({}, { __index = function() error("widget read") end }))
    local ids = {}
    H.stub(_G, "GetBattlegroundPoints", function(id)
        ids[#ids + 1] = id
        if id == 0 then return nil, 17, nil end
        return "raw player name", 77
    end)
    H.stub(_G, "GetBattlefieldWinner", nil)
    capture("PLAYER_ENTERING_WORLD")
    T.same(rows, {})
    T.same(ids, {})
    capture("START")
    T.same(ids, { 0, 1 })
    T.same(rows, { scoreIdle = { horde = { n = 3, "nil", 17, "nil" },
        alliance = { n = 2, "other", "secret" }, winner = "missing" } })
end)

test("Era uses both shown Arathi labels and leaves unrecognized text out of the report", function()
    local rows, capture = session("era")
    instance("pvp", 30)
    H.stub(_G, "GetBattlegroundPoints", function() error("raw error message") end)
    H.stub(_G, "GetBattlefieldWinner", function() return nil end)
    local labels = { [1893] = "Bases: 2  Resources: 600/2000", [1894] = "Bases: 3  Resources: 800/2000" }
    H.stub(_G, "C_UIWidgetManager", { GetIconAndTextWidgetVisualizationInfo = function(id)
        return { shownState = 1, text = labels[id] }
    end })
    capture("UPDATE_BATTLEFIELD_SCORE")
    T.same(rows, {})
    instance("pvp", 529)
    capture("UPDATE_BATTLEFIELD_SCORE")
    T.same(rows.scorePlaying, { horde = "error", alliance = "error", winner = { n = 1, "nil" },
        display = { horde = 800, alliance = 600, max = 2000, hordeBases = 3, allianceBases = 2 } })
    labels[1893] = labels[1893] .. " private note"
    capture("UPDATE_BATTLEFIELD_SCORE")
    T.eq(rows.scorePlaying.display, nil)
end)

test("Forever keeps paired bar ranges and uses complete icon rows for base counts", function()
    local rows, capture = session("forever")
    instance("pvp", 529)
    H.stub(_G, "GetBattlegroundPoints", function(id)
        if id == 0 then return 1720, nil end
        return 2000, 4, nil, {}, 6
    end)
    H.stub(_G, "GetBattlefieldWinner", function() return 1 end)
    local score = { shownState = 1, leftBarValue = 2000, rightBarValue = 1720,
        leftBarMax = 2000, rightBarMax = 2000 }
    local icons = { shownState = 1, leftIcons = {}, rightIcons = {} }
    for i = 1, 5 do
        icons.leftIcons[i] = { iconState = i <= 4 and 2 or 0 }
        icons.rightIcons[i] = { iconState = i == 5 and 1 or 0 }
    end
    H.stub(_G, "C_UIWidgetManager", {
        GetDoubleStatusBarWidgetVisualizationInfo = function(id) T.eq(id, 7467); return score end,
        GetDoubleStateIconRowVisualizationInfo = function(id) T.eq(id, 1645); return icons end,
    })
    capture("UPDATE_BATTLEFIELD_SCORE")
    T.same(rows.scoreFinal, { horde = { n = 2, 1720, "nil" }, alliance = "error", winner = { n = 1, 1 },
        display = { horde = 1720, alliance = 2000, max = 2000, hordeBases = 0, allianceBases = 4 } })
    icons.rightIcons[5] = nil
    capture("PVP_MATCH_COMPLETE")
    T.same(rows.scoreFinal.display, { horde = 1720, alliance = 2000, max = 2000 })
    H.stub(_G, "issecretvalue", function(v) return v == 1720 end)
    capture("PVP_MATCH_COMPLETE")
    T.eq(rows.scoreFinal.display, nil)
end)

finish()
