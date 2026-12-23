local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

local function byName(rows)
    local out = {}
    for _, row in ipairs(rows) do
        local key = row.command
        T.ok(not out[key], key)
        out[key] = { row.commandType, row.category, row.help or "" }
    end
    return out
end

-- Replay the older console inventory without the command 71542 added.
local function consoleProfile(st, build)
    if (st.surface.build == "1.60.1.71542" or st.surface.build == "1.60.1.71619") and build ~= st.surface.build then
        T.eq(st.surface.cvars["actionbook-encount-state"], "")
        H.stub(st.surface.cvars, "actionbook-encount-state", nil)
    end
    if st.surface.build == "1.60.1.71619" and build ~= st.surface.build then
        T.eq(st.surface.cvars.userTCPSelection, "0")
        H.stub(st.surface.cvars, "userTCPSelection", nil)
    end
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " C1 console command metadata", function()
        W.final(function(_, st)
            local full, actual = false
            sample(st, "C1", function(row, build)
                if not actual then
                    consoleProfile(st, build)
                    actual = readers()("C1")
                end
                T.eq(actual.n, row.n)
                T.same(actual.categories, row.categories)
                T.same(actual.types, row.types)
                if row.rows then
                    full = true
                    T.same(byName(actual.rows), byName(row.rows))
                end
            end)
            T.ok(full)
        end, toc)
    end)
    test(name .. " C3 CVar flags and defaults", function()
        W.final(function(ctx, st)
            local expected, build = sample(st, "C3")
            consoleProfile(st, build)
            st.cvarBuild = build
            local actual
            readers()("C3", function(result) actual = result end)
            for _ = 1, math.ceil(expected.n / 100) do
                if actual then break end
                ctx.advance(0)
            end
            T.ok(actual)
            T.same(actual, expected)
        end, toc)
    end)
    test(name .. " C4 empty flags and non-bitfield results", function()
        W.final(function(_, st)
            local row = sample(st, "C4")
            -- Only the length and six queried bits were recorded.
            SetCVar("closedInfoFrames", row.valueLength > 0 and string.char(2) .. string.rep("@", row.valueLength - 1) or "")
            T.same(readers()("C4"), row)
        end, toc)
    end)
end
test("Forever C3 71427 metadata leaves current overrides and older profiles intact", function()
    W.withState(9, function(_, st)
        local api = C_CVar
        local cache = "CACHE-WQST-QuestV2RecordCount"
        local census = api.GetCVarDefault(cache)
        if st.surface.build == "1.60.1.71427" then T.eq(census, "") end
        api.SetCVar("PraiseTheSun", "1")
        st.cvarBuild = "1.60.1.71309"
        T.eq(select(6, api.GetCVarInfo("autoRangedCombat")), false)
        T.eq(api.GetCVarDefault("PraiseTheSun"), "0")
        st.cvarBuild = "1.60.1.71427"
        T.eq((api.GetCVarDefault(cache:lower())), nil)
        T.eq(select(6, api.GetCVarInfo("AUTORANGEDCOMBAT")), true)
        T.eq(select("#", api.GetCVarInfo("PraiseTheSun")), 7)
        local current, default = api.GetCVarInfo("praisethesun")
        T.eq(current, "1")
        T.eq(default, nil)
        T.eq((api.GetCVarDefault("PraiseTheSun")), nil)
        st.cvarBuild = "1.60.1.71346"
        T.eq(select(6, api.GetCVarInfo("autoRangedCombat")), false)
        T.eq(api.GetCVarDefault("PraiseTheSun"), "0")
        st.cvarBuild = nil
        T.eq((api.GetCVarDefault(cache)), census)
    end, W.FOREVER, nil, H.uiSourceDir("forever"))
end)
W.finish()
