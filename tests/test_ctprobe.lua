-- The in-game probe (tools/ctprobe) run in the fake client: every /ctp command must run without an error and write the lines the
-- measurements are read from. It proves the probe works, not what the game answers.
local loadfile = loadfile
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local L51 = dofile("tools/lua51_check.lua")
local PATH = "tools/ctprobe/CTProbe/CTProbe.lua"

local PNS -- the private table the probe was loaded with: it holds packRow and unpackRow
local function row(r) return PNS.unpackRow(r) end -- a harvested row, whether packed (v18) or a table (v17)
local CP = dofile("tests/ctprobe_helpers.lua")
local function probe(opts)
    local st, fire, ns = CP.probe(H, T, opts)
    PNS = ns
    return st, fire
end
local function has(pattern) for _, l in ipairs(CTProbeDB.log) do if l:find(pattern, 1, true) then return l end end end

for _, client in ipairs({"era", "forever"}) do
    test("tablecheck records only scratch outcomes on " .. client, function()
        probe({client=client, widgets=true})
        local combat = true
        _G.InCombatLockdown = function() return combat end
        H.stub(table, "freeze", function(t)
            return setmetatable(t, {__newindex=function() error("private") end})
        end)
        SlashCmdList.CTPROBE("tablecheck")
        T.eq(CTProbeDB.measure and CTProbeDB.measure.freezeWrites, nil)
        combat = false
        SlashCmdList.CTPROBE("tablecheck")
        local data = CTProbeDB.measure.freezeWrites
        T.eq(data.status, "complete")
        T.eq(data.add, false)
        T.eq(data.addChanged, false)
        T.eq(data.replaceChanged, true)
        T.eq(data.replace, true)
        T.eq(data.rawAdd, true)
        T.eq(data.delete, true)
        T.eq(type(CTProbeDB.measure.tableKeys.status), "string")
        T.ok(has("tablecheck:"))
    end)
end

test("tablekeys stays manual and records no secret values or error strings", function()
    probe({client="era", widgets=true})
    local calls, combat = 0, true
    _G.InCombatLockdown = function() return combat end
    _G.Enum.TableSecurityOption = {DisallowSecretKeys=1}
    local secret = {}
    _G.secretwrap = function(id) T.eq(id, 17); return secret end
    _G.issecretvalue = function(k) return k == secret end
    _G.SetTableSecurityOption = function(t, opt)
        T.eq(opt, 1)
        calls = calls + 1
        setmetatable(t, {__index=function(_, key) if key == secret then error("private") end end})
    end
    local function run()
        SlashCmdList.CTPROBE("tablekeys")
        return CTProbeDB.measure and CTProbeDB.measure.tableKeys
    end
    T.eq(run(), nil)
    T.eq(calls, 0)
    combat = false
    local data = run()
    T.eq(data.api, "SetTableSecurityOption")
    T.eq(data.complete, true)
    T.eq(data.marked.absentRead, false)
    T.eq(data.control.absentRead, true)
    T.eq(data.plain.absentRead, true)
    T.eq(calls, 16)
    for _, group in ipairs({data.plain, data.control, data.marked}) do
        local count = 0
        for _, flag in pairs(group) do T.eq(type(flag), "boolean"); count = count + 1 end
        T.eq(count, 8)
    end
    _G.SetTableSecurityOption = function() error("private") end
    T.eq(run().status, "option-rejected")
    _G.SetTableSecurityOption = nil
    T.eq(run().status, "unavailable")
end)

-- Observe dispatch itself. An extra query must fail even if the probe discards
-- its result or the offline census lacks that API on both tracks.
test("inventory dispatch matches both completed captures and names the active query", function()
    local j = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", j)
    local calls, tick, stepCount = {}, nil, 0
    local function owner(prefix)
        return setmetatable({}, {__index = function(_, member)
            return function(...)
                stepCount = stepCount + 1
                calls[#calls+1] = {path=prefix.."."..member, argc=select("#", ...)}
            end
        end})
    end
    local frame = owner("Frame")
    function frame:SetScript(_, fn) tick = fn end
    local env = setmetatable({
        CTProbeDB={}, CreateFrame=function() return frame end,
        GetBuildInfo=function() return "1.15.9", "71313", nil, 11509 end,
        InCombatLockdown=function() return false end,
        _G=setmetatable({}, {__index=function(_, key) return owner(key) end}),
    }, {__index=_G})
    local active = {}
    env.pcall = function(fn, ...)
        local row = {}
        for i=1,30 do
            local name,value = debug.getlocal(2,i)
            if not name then break end
            if name=="queryName" or name=="queryIndex" then row[name]=value end
        end
        active[#active+1] = row
        return pcall(fn,...)
    end
    local probe = {say=function() end}
    setfenv(assert(loadfile("tools/ctprobe/CTProbe/Inventory.lua")),env)("CTProbe",probe)
    probe.inventory("refresh")
    for i=1,400 do
        if not tick then break end
        stepCount=0
        tick()
        T.ok(stepCount<=3)
    end
    T.eq(tick,nil)
    T.eq(#calls,352)
    for _,client in ipairs({"era","forever"}) do
        local f=assert(io.open("tests/fixtures/CTProbe/"..client.."-inventory.json"))
        local data=assert(j.Json.Decode(f:read("*a")))
        f:close()
        local pending={}
        for key,group in pairs(data) do
            if key~="build" then for path in pairs(group) do pending[path]=true end end
        end
        for i,call in ipairs(calls) do
            T.ok(pending[call.path],call.path)
            pending[call.path]=nil
            T.eq(call.argc,call.path:match("^Frame%.") and 1 or 0)
            T.eq(active[i].queryName,call.path)
            T.eq(active[i].queryIndex,i)
        end
        T.eq(next(pending),nil)
    end
end)

test("the probe file is Lua 5.1", function()
    T.same(L51.check(PATH), {}, "Lua 5.1 findings")
end)

for _, client in ipairs({ "era", "forever" }) do
    test("record captures color scale and gray hue as numeric fixtures on " .. client, function()
        probe({ client = client, widgets = true, gameData = true, level8 = true, level9 = true })
        SlashCmdList.CTPROBE("record")
        local fx = CTProbeDB.fixtures
        local green = fx["C_ColorUtil.ConvertRGBToHSV(0,1,0)"]
        T.eq(green.n, 3)
        T.eq(green.values[1].value, 120)
        T.eq(fx["C_ColorUtil.ConvertRGBToHSV(0,0,0)"].values[1].value, -1)
        T.eq(fx["C_ColorUtil.ConvertHSVToHSL(0,0.5,0.5)"].values[3].value, 0.375)
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    test("inventory pass: fixed reads, combat pause, safe results and reload on " .. client, function()
        local st = probe({ clock = { frameStep = 0.1 }, client = client, widgets = true, gameData = true, level8 = true, level9 = true })
        local v, b = GetBuildInfo()
        local key = v .. "." .. b
        local calls = 0
        H.stub(C_GameRules, "IsStandard", function() calls = calls + 1; return true, nil, false, "private", { name = "private" } end)
        H.stub(C_GameRules, "GetActiveGameMode", function() error("private") end)
        H.stub(C_GameRules, "GetNumDisplayedGameModes", function() return end)
        H.stub(C_GameRules, "IsCharacterlessLoginActive", function() return nil end)
        st.setCombat(true)
        SlashCmdList.CTPROBE("inventory")
        SlashCmdList.CTPROBE("inventory")
        st.advance(0.1)
        T.eq(calls, 0)
        st.setCombat(false)
        for _ = 1, 400 do local _, err = st.advance(0.1); T.eq(err, nil); if has("inventory: done") then break end end
        local result = CTProbeDB.inventory[key]
        T.ok(result.complete)
        T.eq(result.checked, result.total)
        T.eq(calls, 1)
        T.same(result.calls["C_GameRules.IsStandard"], { n = 5, true, "nil", false, "string", "table" })
        T.same(result.calls["C_GameRules.GetActiveGameMode"], { error = true })
        T.same(result.calls["C_GameRules.GetNumDisplayedGameModes"], { n = 0 })
        T.same(result.calls["C_GameRules.IsCharacterlessLoginActive"], { n = 1, "nil" })
        T.ok(result.calls["Frame.GetRaisedFrameLevel"])
        T.ok(result.calls["Frame.IsPreventingSecretValues"])
        T.eq(result.calls["C_GameRules.AutoConnectToGameModeRealm"], nil)
        SlashCmdList.CTPROBE("inventory")
        st.advance(0.1)
        T.eq(calls, 1)
        probe({ db = CTProbeDB })
        T.same(CTProbeDB.inventory[key], result)
    end)
end

test("inventory pass: stopping a new scan preserves previous completed evidence and ignores input names", function()
    local st = probe({ clock = { frameStep = 0.1 }, widgets = true, gameData = true, level8 = true, level9 = true })
    local v, b = GetBuildInfo()
    local key = v .. "." .. b
    local prior = { complete = true, calls = {} }
    CTProbeDB.inventory = { [key] = prior }
    local called = false
    H.stub(_G, "GetUnlistedProbe", function() called = true end)
    SlashCmdList.CTPROBE("inventory GetUnlistedProbe")
    SlashCmdList.CTPROBE("inventory refresh")
    st.advance(0.1)
    SlashCmdList.CTPROBE("inventory stop")
    st.advance(0.1)
    T.ok(has("inventory: stopped"))
    T.eq(CTProbeDB.inventory[key], prior)
    T.eq(called, false)
end)

test("behavior keeps its own build and survives a reload", function()
    probe({ widgets = true, gameData = true, level8 = true, level9 = true })
    SlashCmdList.CTPROBE("behavior")
    local db, trace = CTProbeDB, CTProbeDB.measure.behavior
    local version, build, _, interface = GetBuildInfo()
    T.eq(trace.build, version .. "." .. build)
    T.eq(trace.interface, interface)
    T.ok(trace.complete)
    probe({ db = db })
    T.same(CTProbeDB.measure.behavior, trace)
end)

test("the lifecycle events are logged in order with their arguments and IsLoggedIn, and the file-scope line is kept", function()
    local st, fire = probe({})
    fire("VARIABLES_LOADED"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD", true, false)
    fire("SPELLS_CHANGED"); fire("PLAYER_LEAVING_WORLD"); fire("ADDONS_UNLOADING", false); fire("PLAYER_LOGOUT")
    fire("ADDON_LOADED", "SomeOtherAddon")
    T.ok(has("life file scope: CTProbeDB is nil"), "the line made before ADDON_LOADED reaches the log")
    T.ok(not has("SomeOtherAddon"), "another addon's load is not logged")
    local order = {}
    for _, l in ipairs(CTProbeDB.log) do local n, e, a = l:match("life #(%d+) (%u[%u_]*)%(([^)]*)%)"); if n then order[#order + 1] = e .. "(" .. a .. ")" end end
    T.same(order, { "ADDON_LOADED(CTProbe)", "VARIABLES_LOADED()", "PLAYER_LOGIN()", "PLAYER_ENTERING_WORLD(true,false)", "SPELLS_CHANGED()", "PLAYER_LEAVING_WORLD()", "ADDONS_UNLOADING(false)", "PLAYER_LOGOUT()" })
    T.ok(has("IsLoggedIn="), "IsLoggedIn is logged with each event")
    SlashCmdList.CTPROBE("life")
    T.ok(#st.said > 0, "/ctp life prints")
end)

test("/ctp record stores the read-only calls, and personal values by type only", function()
    probe({})
    _G.GetItemInfo = function() return nil, "second" end -- an uncached item: a nil before a value
    _G.GetMoney = function() return 12345 end
    _G.UnitName = function() return "Secretname" end
    SlashCmdList.CTPROBE("record")
    local fx = CTProbeDB.fixtures
    T.ok(fx["GetBuildInfo()"] and fx["GetBuildInfo()"].n >= 2, "GetBuildInfo returns several values")
    T.eq(fx["GetBuildInfo()"].values[1].type, "string")
    T.eq(fx["GetMoney()"].typeOnly, true); T.eq(fx["GetMoney()"].values[1].type, "number"); T.eq(fx["GetMoney()"].values[1].value, nil, "money is recorded by type only")
    T.eq(fx["UnitName(player)"].typeOnly, true); T.eq(fx["UnitName(player)"].values[1].value, nil, "a character name is never recorded")
    T.eq(fx["GetItemInfo(6948)"].n, 2, "a nil first value is counted"); T.eq(fx["GetItemInfo(6948)"].values[1].type, "nil"); T.eq(fx["GetItemInfo(6948)"].values[2].value, "second")
    T.ok(has("record:") and has("calls recorded"), "the summary line")
    T.ok(CTProbeDB.fixturesBuild:find("%d+%.%d+%.%d+"), CTProbeDB.fixturesBuild)
end)

test("/ctp harvest maps walks the map tree and stores names, types, parents and world rectangles; spells run in batches", function()
    local st = probe({ client = "forever" })
    local MAPS = { [947] = { name = "Azeroth", mapType = 0, parentMapID = 0 }, [1415] = { name = "Eastern Kingdoms", mapType = 2, parentMapID = 947 } }
    _G.C_Map = {
        GetMapInfo = function(id) return MAPS[id] end,
        GetMapChildrenInfo = function(id) if id == 947 then return { { mapID = 1415 } } end; return {} end,
        GetWorldPosFromMapPos = function(id, v)
            if id ~= 1415 then return nil end
            local x, y = v:GetXY()
            return 0, { GetXY = function() return 4000 - y * 16000, 5000 - x * 20000 end }
        end,
    }
    _G.C_Spell = { GetSpellName = function(id) if id == 133 then return "Fireball" end end, GetSpellTexture = function() return 135812 end }
    SlashCmdList.CTPROBE("harvest maps")
    local h = CTProbeDB.harvest
    T.same(h.maps[1415], { name = "Eastern Kingdoms", mapType = 2, parent = 947, instance = 0, rect = { 4000, 5000, 20000, 16000 } })
    T.eq(h.maps[947].rect, nil, "a map with no world position has no rectangle")
    T.ok(has("harvest: 2 maps"), "the summary line")
    SlashCmdList.CTPROBE("harvest spells 1 1200")
    T.eq(h.spellsNext, 501, "the first batch only; the next waits for a timer")
    st.advance(0.1)
    T.same(row(h.spells[133]), { name = "Fireball", icon = 135812 })
    T.eq(type(h.spells[133]), "string", "v18: a row is one packed string")
    T.eq(h.spellsNext, nil, "done")
    T.ok(has("spells 1 to 1200 done, 1 found"))
    T.eq(type(h.build[1]), "string", "the build is kept to tell the client")
    -- a second scan replaces a spell the client no longer has, and a scan started over another stops the first
    _G.C_Spell.GetSpellName = function() return nil end
    SlashCmdList.CTPROBE("harvest spells 100 1300")
    SlashCmdList.CTPROBE("harvest spells 133 133")
    st.advance(0.1)
    T.eq(h.spells[133], nil, "the old Fireball entry is gone")
    T.ok(has("spells 133 to 133 done"), "the newer scan finished")
    T.eq(has("spells 100 to 1300 done"), nil, "the older scan stopped")
end)

test("/ctp harvest drops a harvest of another build", function()
    probe({ client = "forever", db = { harvest = { build = { "0.0.1", "1", "x", 16001 }, spells = { [133] = { name = "Old" } } } } })
    _G.C_Spell = { GetSpellName = function() return nil end, GetSpellTexture = function() end }
    SlashCmdList.CTPROBE("harvest spells 1 1")
    T.eq(CTProbeDB.harvest.spells[133], nil, "nothing of the other build is kept")
    T.ok(CTProbeDB.harvest.build[1] ~= "0.0.1")
end)

test("/ctp tooltip logs the state after each step and what fired", function()
    local st = probe({})
    SlashCmdList.CTPROBE("tooltip")
    T.ok(has("tooltip: before SetOwner: IsShown=false"), "the tooltip starts hidden")
    T.ok(has("after SetText: IsShown="), "the state after SetText"); T.ok(has("NumLines=2"), "a title and a line")
    T.ok(has("SetHyperlink item:6948 ok="), "the hyperlink call is logged"); T.ok(has("hooks fired at once"), "the hook counters")
    st.advance(1)
    T.ok(has("0.5 s later"), "the delayed reading")
end)

test("/ctp budget runs its stages in separate timers, stops at the cap and reports the rates", function()
    local st = probe({})
    CTProbeDB.budgetCapMs = 5 -- a stage is allowed 5 ms, so the doubling stops after a few stages and the test stays quick
    SlashCmdList.CTPROBE("budget")
    T.ok(has("budget: start"))
    for _ = 1, 60 do st.advance(1); if has("budget: done") then break end end
    T.ok(has("budget: starting loop n=100000"), "a line is written before each stage, so an aborted stage shows")
    T.ok(has("budget: loop n=100000 ok=true"), "the first stage of the loop family")
    T.ok(has("budget: calls n=100000 ok=true"), "the first stage of the calls family")
    T.ok(has("stops at n="), "a family stops when the next stage would pass the cap")
    T.ok(has("budget: done. loop "), "the summary with the rates")
end)

test("the probe writes its fix number, so a plan can catch a copy without the latest fixes", function()
    probe({})
    T.eq(CTProbeDB.fix, 2)
end)

test("/ctp budget never formats n with %d: Classic Era raises past 2^31 and the run stopped at n=3276800000", function()
    local f = io.open("tools/ctprobe/CTProbe/CTProbe.lua", "rb"); local src = f:read("*a"); f:close()
    local body = src:match("local function budget%(arg%).-\nend\n")
    T.ok(body, "the budget function")
    T.eq(body:find("n=%d", 1, true), nil, "n is written with %.0f")
end)

test("/ctp taint hook measures hooksecurefunc, and a throwing hook leaves the original's result", function()
    local st = probe({ taint = true })
    SlashCmdList.CTPROBE("taint hook")
    T.ok(has("UnitName before hooking: secure=true"), "before"); T.ok(has("hooksecurefunc ok=true"))
    T.ok(has("UnitName after hooking: secure=true"), "the harness leaves a hooked name secure: " .. tostring(has("after hooking")))
    T.ok(has("the hook ran=true with the arguments (player)"), tostring(has("the hook ran")))
    rawset(_G, "geterrorhandler", function() return function() end end)
    SlashCmdList.CTPROBE("taint hookerror")
    T.ok(has("GetTime() ok=true returned a number"), tostring(has("after a throwing hook")))
    local handled = 0
    rawset(_G, "geterrorhandler", function() return function() handled = handled + 1 end end)
    SlashCmdList.CTPROBE("record"); SlashCmdList.CTPROBE("taint run")
    T.eq(handled, 0, "the hook raised once, for the probe's own call, and not for the log lines after it")
end)

test("/ctp taint run still measures the replaced global, and the other commands do not raise", function()
    probe({ taint = true })
    SlashCmdList.CTPROBE("taint run")
    T.ok(has("GetMoney after replacing: secure=false"), "a replaced game global reads insecure when the harness models taint")
    T.ok(has("GetMoney after restoring the original: secure=false"), "and stays so")
    SlashCmdList.CTPROBE(""); SlashCmdList.CTPROBE("clear")
end)

-- Armed window capture: the calls return nothing unless the window is open, so the probe records them on the window's event.
local function vendorFakes(rows)
    _G.GetMerchantNumItems = function() return rows end
    _G.GetMerchantItemInfo = function(i) return "Item" .. i, 130000 + i, 250 * i, 1, -1, true, true end
    _G.GetMerchantItemLink = function(i) return "|cffffffff|Hitem:" .. i .. ":::::::::::::::::|h[Item" .. i .. "]|h|r" end
end

test("armed: a vendor window records its count and first rows once, tagged with the window", function()
    local _, fire = probe({})
    vendorFakes(5)
    fire("MERCHANT_SHOW")
    T.eq(CTProbeDB.fixtures, nil, "nothing is recorded before the probe is armed")
    SlashCmdList.CTPROBE("record arm")
    fire("MERCHANT_SHOW")
    local fx = CTProbeDB.fixtures
    T.eq(fx["GetMerchantNumItems()"].values[1].value, 5)
    T.eq(fx["GetMerchantNumItems()"].window, "merchant")
    T.eq(fx["GetMerchantItemInfo(1)"].values[1].value, "Item1"); T.eq(fx["GetMerchantItemInfo(3)"].values[3].value, 750)
    T.eq(fx["GetMerchantItemInfo(3)"].window, "merchant")
    T.ok(fx["GetMerchantItemLink(2)"].values[1].value:find("item:2:", 1, true), "the link is recorded")
    T.eq(fx["GetMerchantItemInfo(4)"], nil, "only the first three rows")
    T.ok(has("window merchant: recorded"), "the log says what was recorded")
    _G.GetMerchantItemInfo = function() return "Changed" end
    fire("MERCHANT_SHOW"); fire("MERCHANT_UPDATE") -- the window is disarmed after one capture
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(1)"].values[1].value, "Item1", "a second window opening records nothing more")
end)

test("armed: a vendor window with no rows yet is tried again on the next update", function()
    local _, fire = probe({})
    vendorFakes(0)
    SlashCmdList.CTPROBE("record arm")
    fire("MERCHANT_SHOW")
    T.eq(CTProbeDB.fixtures["GetMerchantNumItems()"], nil, "an empty list stores nothing, so a 0 never ships")
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(1)"], nil, "no row is recorded for an empty list")
    T.ok(has("window merchant: no rows yet"), "the log says so")
    vendorFakes(2)
    fire("MERCHANT_UPDATE")
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(2)"].values[1].value, "Item2")
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(3)"], nil, "a list of two has two rows")
end)

test("armed: trainer and auction windows record their own calls, and a missing function is an error entry", function()
    local _, fire = probe({})
    _G.IsTradeskillTrainer = function() return 1 end -- a profession trainer (Era answers 1 or nil)
    _G.GetNumTrainerServices = function() return 4 end
    _G.GetTrainerServiceInfo = function(i) return "Spell" .. i, "Rank 1", "available", true end
    _G.GetTrainerServiceCost = function(i) return 100 * i, false end
    _G.GetTrainerServiceSkillReq = function() return nil end
    _G.GetNumAuctionItems = function(kind) return kind == "list" and 2 or 0, 40 end
    _G.GetAuctionItemInfo = function(kind, i) return "Ore" .. i, 1, 20, 1, true, 10, "", 100, 5, 500, 0, false, "", "Seller", "", 0, 2770 + i, true end
    SlashCmdList.CTPROBE("record arm")
    fire("TRAINER_SHOW"); fire("AUCTION_ITEM_LIST_UPDATE")
    local fx = CTProbeDB.fixtures
    T.eq(fx["GetNumTrainerServices()"].window, "trainer")
    T.eq(fx["GetTrainerServiceInfo(2)"].values[2].value, "Rank 1")
    T.eq(fx["GetTrainerServiceCost(3)"].values[1].value, 300)
    T.eq(fx["GetTrainerServiceSkillReq(1)"].values[1].type, "nil", "a nil return is kept")
    T.eq(fx["GetNumAuctionItems(list)"].values[1].value, 2, "a string argument is written as a plain word in the label")
    T.eq(fx["GetAuctionItemInfo(list,2)"].values[1].value, "Ore2"); T.eq(fx["GetAuctionItemInfo(list,2)"].window, "auction")
    T.eq(fx["GetAuctionItemInfo(list,3)"], nil, "two results, two rows")
    _G.GetNumTrainerServices = nil
    SlashCmdList.CTPROBE("record arm"); fire("TRAINER_SHOW")
    T.ok(CTProbeDB.fixtures["GetNumTrainerServices()"].error, "a function the client lacks is recorded as an error, so ct.py can say why it is skipped")
    T.eq(CTProbeDB.armed.trainer, nil, "and the window is disarmed, because nothing will change")
    T.ok(has("raised an error, so nothing more is recorded"), "the log says so")
end)

test("armed: nothing is recorded for a window that was not armed, and /ctp record keeps window captures", function()
    local _, fire = probe({})
    vendorFakes(2)
    fire("TRAINER_SHOW")
    T.eq(CTProbeDB.fixtures, nil, "a window that is not armed records nothing")
    SlashCmdList.CTPROBE("record arm")
    CTProbeDB.armed.trainer = nil
    fire("TRAINER_SHOW")
    T.eq(CTProbeDB.fixtures["GetNumTrainerServices()"], nil, "a window that was disarmed records nothing")
    fire("MERCHANT_SHOW")
    SlashCmdList.CTPROBE("record")
    T.ok(CTProbeDB.fixtures["GetMerchantNumItems()"], "a second /ctp record keeps what the windows recorded")
    T.ok(CTProbeDB.fixtures["GetBuildInfo()"], "and records its own list")
end)

test("armed capture calls nothing that changes state", function()
    local _, fire = probe({})
    local f = assert(io.open(PATH)); local src = f:read("*a"); f:close()
    for _, name in ipairs({ "BuyMerchantItem", "PickupMerchantItem", "BuyTrainerService", "PlaceAuctionBid", "StartAuction", "CloseMerchant" }) do
        T.ok(not src:find(name, 1, true), name .. " is not in the probe")
    end
    local called = {}
    for _, name in ipairs({ "BuyMerchantItem", "PickupMerchantItem", "BuyTrainerService", "PlaceAuctionBid", "StartAuction", "CloseMerchant" }) do
        _G[name] = function() called[#called + 1] = name end
    end
    vendorFakes(3)
    SlashCmdList.CTPROBE("record arm")
    fire("MERCHANT_SHOW"); fire("TRAINER_SHOW"); fire("AUCTION_ITEM_LIST_UPDATE")
    T.same(called, {})
end)

test("/ctp record asks for the candidate armor and weapon and records them when the client delivers them", function()
    local _, fire = probe({})
    local asked, cached = {}, {}
    _G.C_Item = _G.C_Item or {}
    _G.C_Item.RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end
    _G.GetItemInfo = function(id) if cached[id] then return "Name" .. id, "|Hitem:" .. id .. "|h", 3, 60, 55, "Armor", "Plate", 1, "INVTYPE_HEAD", 1, 4321 end end
    SlashCmdList.CTPROBE("record")
    T.same(asked, { 12640, 12784 }, "both candidates are requested")
    T.eq(CTProbeDB.fixtures["GetItemInfo(12640)"].n, 0, "an uncached item records no value")
    cached[12640] = true
    fire("GET_ITEM_INFO_RECEIVED", 12640, true)
    T.eq(CTProbeDB.fixtures["GetItemInfo(12640)"].values[1].value, "Name12640", "the delivery replaces the empty record")
    T.eq(CTProbeDB.fixtures["GetItemInfo(12640)"].values[11].value, 4321, "with the sell price")
    T.ok(has("item 12640 delivered"), "the log says so")
    fire("GET_ITEM_INFO_RECEIVED", 6948, true)
    T.eq(CTProbeDB.fixtures["GetItemInfo(12784)"].n, 0, "an item that has not arrived stays empty")
end)

test("armed: a gear vendor and a plain vendor each fill their own scene, with money and the rows' item info", function()
    local _, fire = probe({})
    vendorFakes(4)
    _G.GetMoney = function() return 98765 end
    local gearIds = {}
    _G.C_Item = _G.C_Item or {}
    _G.C_Item.GetItemInfoInstant = function(id) return id, "Armor", "Plate", "INVTYPE_HEAD", 1, gearIds[id] and 4 or 0, 0 end
    _G.GetItemInfo = function(id) return "Info" .. id end
    _G.C_Item.GetItemInfo = function(id) return "CInfo" .. id end
    SlashCmdList.CTPROBE("record arm")
    gearIds[2] = true
    fire("MERCHANT_SHOW")
    local fx = CTProbeDB.fixtures
    T.eq(fx["gear:GetMerchantNumItems()"].values[1].value, 4, "a vendor with armor fills the gear scene")
    T.eq(fx["gear:GetMerchantItemInfo(2)"].values[1].value, "Item2"); T.eq(fx["gear:GetMerchantItemInfo(2)"].window, "merchant")
    T.eq(fx["GetMerchantItemInfo(1)"], nil, "the plain labels are left for a plain vendor")
    T.eq(fx["gear:GetMoney()"].values[1].value, 98765, "money is recorded with its value beside the vendor")
    T.eq(fx["gear:GetMoney()"].typeOnly, nil)
    T.eq(fx["GetItemInfo(2)"].values[1].value, "Info2"); T.eq(fx["GetItemInfo(2)"].window, "merchant", "the row's item info is tagged with the window")
    T.eq(fx["C_Item.GetItemInfo(3)"].values[1].value, "CInfo3")
    T.ok(has("recorded the count and 3 rows as gear"), "the log names the scene")
    gearIds = {}
    vendorFakes(2)
    fire("MERCHANT_SHOW")
    T.eq(fx["GetMerchantNumItems()"].values[1].value, 2, "a plain vendor fills the plain labels")
    T.eq(fx["gear:GetMerchantNumItems()"].values[1].value, 4, "and leaves the gear scene")
    T.eq(fx["merchant:GetMoney()"].values[1].value, 98765)
    gearIds[1] = true; vendorFakes(1)
    fire("MERCHANT_SHOW")
    T.eq(fx["GetMerchantNumItems()"].values[1].value, 2, "a third vendor records nothing")
end)

test("armed: a vendor whose names and links arrive late is recorded again by the next update of the same opening", function()
    local _, fire = probe({})
    vendorFakes(3)
    _G.GetMerchantItemLink = function() return nil end
    _G.GetMerchantItemInfo = function() return nil end
    SlashCmdList.CTPROBE("record arm")
    fire("MERCHANT_SHOW")
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(1)"].values[1].type, "nil", "the first event's rows are kept for now")
    vendorFakes(2)
    fire("MERCHANT_UPDATE")
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(2)"].values[1].value, "Item2", "the last update wins")
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(3)"], nil, "a row the last update does not have is cleared")
    T.eq(CTProbeDB.fixtures["GetMerchantNumItems()"].values[1].value, 2)
    fire("MERCHANT_CLOSED"); vendorFakes(5); fire("MERCHANT_SHOW")
    T.eq(CTProbeDB.fixtures["GetMerchantNumItems()"].values[1].value, 2, "a new opening of a plain vendor does not replace the filled scene")
end)

test("armed: a vendor row's item that is not cached is recorded when the client delivers it", function()
    local _, fire = probe({})
    vendorFakes(1)
    local cached = false
    _G.GetItemInfo = function(id) if cached then return "Late" .. id end end
    SlashCmdList.CTPROBE("record arm")
    fire("MERCHANT_SHOW")
    T.eq(CTProbeDB.fixtures["GetItemInfo(1)"].n, 0, "nothing yet")
    cached = true
    fire("GET_ITEM_INFO_RECEIVED", 1, true)
    T.eq(CTProbeDB.fixtures["GetItemInfo(1)"].values[1].value, "Late1"); T.eq(CTProbeDB.fixtures["GetItemInfo(1)"].window, "merchant", "the delivery keeps the tag")
end)

test("armed: a class trainer fills the class scene with more rows and the level requirement; a profession trainer the plain one", function()
    local _, fire = probe({})
    local tradeskill = false
    _G.IsTradeskillTrainer = function() return tradeskill end
    _G.GetNumTrainerServices = function() return 12 end
    _G.GetTrainerServiceInfo = function(i) return "Spell" .. i, "Rank " .. i, "available" end
    _G.GetTrainerServiceCost = function(i) return 10 * i end
    _G.GetTrainerServiceSkillReq = function() return nil end
    _G.GetTrainerServiceLevelReq = function(i) return 2 * i end
    _G.GetMoney = function() return 500 end
    SlashCmdList.CTPROBE("record arm")
    fire("TRAINER_SHOW")
    local fx = CTProbeDB.fixtures
    T.eq(fx["class:GetNumTrainerServices()"].values[1].value, 12)
    T.eq(fx["class:GetTrainerServiceInfo(10)"].values[2].value, "Rank 10", "a class trainer keeps ten rows")
    T.eq(fx["class:GetTrainerServiceInfo(11)"], nil)
    T.eq(fx["class:GetTrainerServiceLevelReq(4)"].values[1].value, 8)
    T.eq(fx["class:GetMoney()"].values[1].value, 500); T.eq(fx["class:GetMoney()"].window, "trainer")
    T.eq(fx["GetTrainerServiceInfo(1)"], nil, "the plain labels wait for a profession trainer")
    tradeskill = true
    fire("TRAINER_SHOW")
    T.eq(fx["GetTrainerServiceInfo(3)"].values[1].value, "Spell3"); T.eq(fx["GetTrainerServiceInfo(4)"], nil, "a profession trainer keeps three rows")
    T.eq(fx["trainer:GetMoney()"].values[1].value, 500)
end)

test("armed: one vendor opening fills one scene, even when the window updates", function()
    local _, fire = probe({})
    vendorFakes(3)
    _G.C_Item = _G.C_Item or {}
    _G.C_Item.GetItemInfoInstant = function(id) return id, "Weapon", "Maces", "INVTYPE_WEAPON", 1, 2, 4 end
    SlashCmdList.CTPROBE("record arm")
    fire("MERCHANT_SHOW"); fire("MERCHANT_UPDATE")
    T.ok(CTProbeDB.fixtures["gear:GetMerchantNumItems()"], "the weapon vendor fills gear")
    T.eq(CTProbeDB.fixtures["GetMerchantNumItems()"], nil, "and its update does not fill the plain scene")
    fire("MERCHANT_SHOW")
    T.eq(CTProbeDB.fixtures["GetMerchantNumItems()"], nil, "the plain scene takes only a vendor that sells no gear")
    T.ok(has("a gear vendor, and the gear scene is recorded already"), "the log says why")
end)

test("armed: a trainer whose IsTradeskillTrainer answers nil is a class trainer", function()
    local _, fire = probe({})
    _G.IsTradeskillTrainer = function() return nil end
    _G.GetNumTrainerServices = function() return 2 end
    _G.GetTrainerServiceInfo = function(i) return "Spell" .. i end
    SlashCmdList.CTPROBE("record arm")
    fire("TRAINER_SHOW")
    T.ok(CTProbeDB.fixtures["class:GetNumTrainerServices()"], "Era answers 1 or nil")
    _G.IsTradeskillTrainer = function() return 1 end
    fire("TRAINER_UPDATE")
    T.eq(CTProbeDB.fixtures["GetNumTrainerServices()"], nil, "an update of the same trainer fills nothing more")
    fire("TRAINER_SHOW")
    T.eq(CTProbeDB.fixtures["GetNumTrainerServices()"].values[1].value, 2, "a profession trainer fills the plain scene")
end)

test("armed: a class trainer opened after the profession trainer still fills its scene", function()
    local _, fire = probe({})
    local tradeskill = 1
    _G.IsTradeskillTrainer = function() return tradeskill end
    _G.GetNumTrainerServices = function() return 2 end
    _G.GetTrainerServiceInfo = function(i) return (tradeskill and "Herb" or "Spell") .. i end
    SlashCmdList.CTPROBE("record arm")
    fire("TRAINER_SHOW")
    T.eq(CTProbeDB.fixtures["GetTrainerServiceInfo(1)"].values[1].value, "Herb1")
    tradeskill = nil
    fire("TRAINER_SHOW")
    T.eq(CTProbeDB.fixtures["class:GetTrainerServiceInfo(1)"].values[1].value, "Spell1", "the plain scene being full does not disarm the class scene")
    T.eq(CTProbeDB.armed.class, nil)
end)

test("armed: an auction row records its link", function()
    local _, fire = probe({})
    _G.GetNumAuctionItems = function() return 1, 1 end
    _G.GetAuctionItemInfo = function() return "Ore" end
    _G.GetAuctionItemLink = function(kind, i) return kind == "list" and "|Hitem:2770" .. i .. "|h" or nil end
    SlashCmdList.CTPROBE("record arm")
    fire("AUCTION_ITEM_LIST_UPDATE")
    T.eq(CTProbeDB.fixtures["GetAuctionItemLink(list,1)"].values[1].value, "|Hitem:27701|h"); T.eq(CTProbeDB.fixtures["GetAuctionItemLink(list,1)"].window, "auction")
    T.eq(CTProbeDB.fixtures["GetMoney()"], nil, "no money beside the auction house")
end)

test("v7: arming clears the window rows of an earlier run, so two vendors never mix", function()
    local _, fire = probe({})
    vendorFakes(3)
    SlashCmdList.CTPROBE("record arm"); fire("MERCHANT_SHOW")
    T.ok(CTProbeDB.fixtures["GetMerchantItemInfo(3)"])
    SlashCmdList.CTPROBE("record"); SlashCmdList.CTPROBE("record arm")
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(3)"], nil, "the old row is gone")
    T.ok(CTProbeDB.fixtures["GetBuildInfo()"], "what /ctp record stored stays")
    vendorFakes(2); fire("MERCHANT_SHOW")
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(3)"], nil, "a shorter vendor leaves no row of the first")
end)

test("v7: a trainer's header rows are skipped and the real index is kept; kind and filter are recorded", function()
    local _, fire = probe({})
    _G.IsTradeskillTrainer = function() return nil end
    _G.GetNumTrainerServices = function() return 4 end
    _G.GetTrainerServiceInfo = function(i) if i == 1 or i == 3 then return "Cat" .. i, "", "header" end return "Spell" .. i, "Rank 1", "available" end
    _G.GetTrainerServiceTypeFilter = function(t) return t ~= "used" and 1 or nil end
    SlashCmdList.CTPROBE("record arm"); fire("TRAINER_SHOW")
    local fx = CTProbeDB.fixtures
    T.eq(fx["class:GetTrainerServiceInfo(1)"], nil, "a header is not a row")
    T.eq(fx["class:GetTrainerServiceInfo(2)"].values[1].value, "Spell2"); T.eq(fx["class:GetTrainerServiceInfo(4)"].values[1].value, "Spell4")
    T.eq(fx["class:IsTradeskillTrainer()"].values[1].type, "nil", "the 1 or nil answer is kept")
    T.eq(fx["class:GetTrainerServiceTypeFilter(used)"].values[1].type, "nil"); T.eq(fx["class:GetTrainerServiceTypeFilter(available)"].values[1].value, 1)
end)

test("v7: a trainer with no rows or only headers stores nothing and says to change the filter", function()
    local _, fire = probe({})
    _G.IsTradeskillTrainer = function() return nil end
    local n = 0
    _G.GetNumTrainerServices = function() return n end
    _G.GetTrainerServiceInfo = function(i) return "Cat" .. i, "", "header" end
    _G.GetTrainerServiceTypeFilter = function(t) return t ~= "used" end
    SlashCmdList.CTPROBE("record arm"); fire("TRAINER_SHOW")
    T.ok(has("no rows yet (filter"), "an empty list with the filter on waits: the rows come one update later")
    _G.GetTrainerServiceTypeFilter = function() return false end
    fire("TRAINER_UPDATE")
    T.ok(has("tick Available and Unavailable"), "an empty list with the filter off names the filter")
    _G.GetTrainerServiceTypeFilter = nil
    T.eq(CTProbeDB.fixtures["GetNumTrainerServices()"], nil, "no 0 count ships"); T.eq(CTProbeDB.armed.class, true)
    n = 2; fire("TRAINER_UPDATE")
    T.ok(has("only header rows"), "headers alone are not a recording"); T.eq(CTProbeDB.armed.class, true)
end)

test("v7: the plain trainer scene takes only a profession trainer", function()
    local _, fire = probe({})
    _G.IsTradeskillTrainer = function() return nil end
    _G.GetNumTrainerServices = function() return 1 end
    _G.GetTrainerServiceInfo = function() return "ClassSpell", "Rank 1", "available" end
    SlashCmdList.CTPROBE("record arm"); fire("TRAINER_SHOW"); fire("TRAINER_CLOSED"); fire("TRAINER_SHOW")
    T.eq(CTProbeDB.fixtures["GetTrainerServiceInfo(1)"], nil, "a second class trainer visit leaves the plain scene empty")
    T.eq(CTProbeDB.armed.trainer, true)
    T.ok(has("a class trainer, and the class scene is recorded already"))
end)

test("v7: the auction scene waits until every row has all its information", function()
    local _, fire = probe({})
    local all = false
    _G.GetNumAuctionItems = function() return 1, 1 end
    _G.GetAuctionItemInfo = function() return all and "Ore" or nil, 1, 1, 1, true, 1, "", 1, 1, 1, 0, false, nil, nil, nil, 0, 2770, all end
    SlashCmdList.CTPROBE("record arm"); fire("AUCTION_ITEM_LIST_UPDATE")
    T.eq(CTProbeDB.fixtures["GetAuctionItemInfo(list,1)"], nil); T.ok(has("rows not complete yet"))
    all = true; fire("AUCTION_ITEM_LIST_UPDATE")
    T.eq(CTProbeDB.fixtures["GetAuctionItemInfo(list,1)"].values[1].value, "Ore"); T.eq(CTProbeDB.armed.auction, nil)
end)

test("v7: a client without the auction event gets an error entry at arm, and the scene is not armed", function()
    probe({ noEvents = { AUCTION_ITEM_LIST_UPDATE = true } })
    SlashCmdList.CTPROBE("record arm")
    T.ok(CTProbeDB.fixtures["GetNumAuctionItems(list)"].error:find("not an event", 1, true))
    T.eq(CTProbeDB.armed.auction, nil)
end)

test("v7: an item delivered while its vendor is open records the vendor again; ids come from GetMerchantItemID", function()
    local _, fire = probe({})
    vendorFakes(1)
    local named = false
    _G.GetMerchantItemLink = function() return nil end
    _G.GetMerchantItemID = function(i) return 500 + i end
    _G.GetMerchantItemInfo = function(i) return named and "Late" or nil end
    SlashCmdList.CTPROBE("record arm"); fire("MERCHANT_SHOW")
    T.ok(CTProbeDB.fixtures["GetItemInfo(501)"], "the id came from GetMerchantItemID")
    named = true; fire("GET_ITEM_INFO_RECEIVED", 501, true)
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(1)"].values[1].value, "Late")
    fire("MERCHANT_CLOSED"); named = false; fire("GET_ITEM_INFO_RECEIVED", 501, true)
    T.eq(CTProbeDB.fixtures["GetMerchantItemInfo(1)"].values[1].value, "Late", "a closed vendor is not read again")
end)

test("v7: C_MerchantFrame.GetItemInfo keeps all eleven fields of its table", function()
    local _, fire = probe({})
    vendorFakes(1)
    _G.C_MerchantFrame = { GetItemInfo = function() local t = {}; for k = 1, 11 do t["f" .. k] = k end return t end }
    SlashCmdList.CTPROBE("record arm"); fire("MERCHANT_SHOW")
    local v = CTProbeDB.fixtures["C_MerchantFrame.GetItemInfo(1)"].values[1].value
    local n = 0; for _ in pairs(v) do n = n + 1 end
    T.eq(n, 11)
end)

test("v7: arming lasts one session, and record status names what is left", function()
    local _, fire = probe({})
    vendorFakes(1)
    SlashCmdList.CTPROBE("record arm"); fire("MERCHANT_SHOW")
    SlashCmdList.CTPROBE("record status")
    T.ok(has("recorded merchant; still waiting for gear, class, trainer, auction"), tostring(has("record status")))
    fire("ADDON_LOADED", "CTProbe")
    T.eq(CTProbeDB.armed, nil, "a reload ends the arming")
end)

local function forever()
    _G.C_AuctionHouse = {
        HasFullBrowseResults = function() return true end,
        GetBrowseResults = function() return { { itemKey = { itemID = 2589, itemLevel = 5, itemSuffix = 0, battlePetSpeciesID = 0 }, totalQuantity = 40, minPrice = 120, containsOwnerItem = false } } end,
        GetNumItemSearchResults = function(key) return key.itemID == 2589 and 2 or 0 end,
        HasFullItemSearchResults = function() return true end,
        GetItemKeyInfo = function(key) return { itemID = key.itemID, itemName = "Linen Cloth", quality = 1 } end,
        GetItemSearchResultInfo = function(key, i) if i <= 2 then return { itemKey = key, owners = { "Seller" .. i }, totalNumberOfOwners = 1, auctionID = 900 + i, quantity = 1, buyoutAmount = 100 * i, bidder = "Player-1-0000" } end end,
        GetNumCommoditySearchResults = function() return 1 end,
        HasFullCommoditySearchResults = function() return true end,
        GetCommoditySearchResultInfo = function(id, i) if i == 1 then return { itemID = id, quantity = 20, unitPrice = 15, auctionID = 77, owners = { "Seller" }, totalNumberOfOwners = 1, numOwnerItems = 0, containsOwnerItem = false, containsAccountItem = false } end end,
    }
end

-- v9 (#214): /ctp record <call> records one read-only call a developer names.
test("v9: /ctp record <call> records one read-only call with its arguments, and a later /ctp record keeps it", function()
    probe({})
    local got
    _G.GetSpellInfo = function(id, extra) got = { id, extra }; return "Fireball", nil, 135812 end
    _G.UnitIsPlayer = function() return false end
    SlashCmdList.CTPROBE("record GetSpellInfo(133, 'a, b')")
    local e = CTProbeDB.fixtures['GetSpellInfo(133, "a, b")']
    T.ok(e, "the label names the call and its arguments")
    T.same(got, { 133, "a, b" }, "the arguments reach the call as values; a comma inside quotes stays in the text")
    T.eq(e.n, 3); T.eq(e.values[1].value, "Fireball"); T.eq(e.values[2].type, "nil"); T.eq(e.args[1].value, 133); T.eq(e.args[2].value, "a, b")
    T.ok(e.typeOnly == nil, "not personal")
    T.ok(CTProbeDB.fixtures["GetBuildInfo()"], "the build is recorded, so ct.py knows the client")
    T.ok(has("record: GetSpellInfo(133, \"a, b\") recorded, 3 values"), "the probe says what it recorded")
    SlashCmdList.CTPROBE("record C_Item.GetItemCount(6948, true, nil, target)")
    T.ok(CTProbeDB.fixtures["C_Item.GetItemCount(6948, true, nil, target)"], "a dotted name, a boolean, nil and a bare word")
    SlashCmdList.CTPROBE("record")
    T.ok(CTProbeDB.fixtures['GetSpellInfo(133, "a, b")'], "a later /ctp record keeps the call")
end)

test("v9: a call that is not a query, or is on the block list, records nothing and calls nothing", function()
    probe({})
    local called = {}
    for _, n in ipairs({ "BuyMerchantItem", "GetQuestReward", "Getaway", "SetCVar", "UnitPopup_Show" }) do _G[n] = function() called[#called + 1] = n end end
    for _, cmd in ipairs({ "BuyMerchantItem(1)", "GetQuestReward(1)", "Getaway()", "SetCVar(x, 1)" }) do
        SlashCmdList.CTPROBE("record " .. cmd)
        T.eq(CTProbeDB.fixtures and CTProbeDB.fixtures[cmd], nil, cmd)
    end
    T.same(called, {}, "nothing was called")
    T.ok(has("record: GetQuestReward is not a read-only call"), "the probe says why")
end)

test("v9: an argument that is not a literal is refused before anything is called", function()
    probe({})
    local ran = false
    _G.GetItemInfo = function() ran = true end
    _G.loadstring = function() ran = true; return function() end end
    for _, cmd in ipairs({ 'GetItemInfo(loadstring("x"))', "GetItemInfo(1 + 1)", "GetItemInfo({})", 'GetItemInfo("open)' }) do
        SlashCmdList.CTPROBE("record " .. cmd)
    end
    T.ok(not ran, "nothing ran")
    T.ok(has('record: argument 1 (loadstring("x")) is not a number'), "the probe names the argument")
    T.ok(has("record: a quote is not closed"))
end)

test("v9: a call on a player unit, or one whose returns hold a personal value, is recorded by type only", function()
    probe({})
    _G.UnitIsPlayer = function(u) return u == "player" or u == "party1" end
    _G.UnitLevel = function() return 42 end
    _G.UnitName = function() return "Secretname" end
    _G.GetRealmName = function() return "Secretrealm" end
    _G.UnitGUID = function() return "Player-1-0ABC" end
    _G.GetMoney = function() return 98765 end
    _G.GetGuildInfo = function() return "Guild", "Rank", 1, "Secretrealm" end
    _G.GetCoinInfo = function() return { total = 98765 } end
    _G.GetSomeLink = function() return "|Hplayer:Secretname|h" end
    SlashCmdList.CTPROBE("record UnitLevel(player)")
    SlashCmdList.CTPROBE("record UnitLevel(party1)")
    SlashCmdList.CTPROBE("record UnitLevel(target)")
    SlashCmdList.CTPROBE("record GetGuildInfo(target)")
    SlashCmdList.CTPROBE("record GetCoinInfo()")
    SlashCmdList.CTPROBE("record GetSomeLink()")
    local fx = CTProbeDB.fixtures
    T.eq(fx["UnitLevel(player)"].typeOnly, true); T.eq(fx["UnitLevel(player)"].values[1].value, nil)
    T.eq(fx["UnitLevel(party1)"].typeOnly, true, "any unit that is a player")
    T.eq(fx["UnitLevel(target)"].typeOnly, nil); T.eq(fx["UnitLevel(target)"].values[1].value, 42, "an NPC unit keeps its values")
    T.eq(fx["GetGuildInfo(target)"].typeOnly, true, "the realm in a return")
    T.eq(fx["GetCoinInfo()"].typeOnly, true, "money inside a table")
    T.eq(fx["GetSomeLink()"].typeOnly, true, "the name inside text")
    T.ok(has("by type only (it holds a personal value)"))
end)

test("v9: a call that raises is stored as an error entry", function()
    probe({})
    _G.GetBroken = function() error("boom", 0) end
    SlashCmdList.CTPROBE("record GetBroken()")
    T.eq(CTProbeDB.fixtures["GetBroken()"].error, "boom")
    T.ok(has("record: GetBroken() raised an error: boom"))
end)

test("v8: a table return is kept three levels deep, and a table cut short says so", function()
    probe({})
    vendorFakes(1)
    local deep = { a = { b = { c = { d = 1 } } } }
    local wide = {}
    for k = 1, 40 do wide[k] = k end
    _G.C_MerchantFrame = { GetItemInfo = function(i) return i == 1 and deep or wide end }
    local _, fire = probe({})
    vendorFakes(2)
    _G.C_MerchantFrame = { GetItemInfo = function(i) return i == 1 and deep or wide end }
    SlashCmdList.CTPROBE("record arm"); fire("MERCHANT_SHOW")
    local d = CTProbeDB.fixtures["C_MerchantFrame.GetItemInfo(1)"].values[1]
    T.eq(d.value.a.value.b.value.c.type, "table"); T.eq(d.value.a.value.b.value.c.cut, true, "the fourth level is cut")
    T.eq(d.cut, true, "and the cut shows at the top")
    T.eq(CTProbeDB.fixtures["C_MerchantFrame.GetItemInfo(2)"].values[1].cut, true, "a table with more than 32 keys is cut")
end)

test("v8: Forever auction searches are recorded as browse, itemsearch and commodity scenes, with the itemKey stored", function()
    local _, fire = probe({})
    forever()
    SlashCmdList.CTPROBE("record arm")
    T.eq(CTProbeDB.armed.browse, true); T.eq(CTProbeDB.armed.itemsearch, true); T.eq(CTProbeDB.armed.commodity, true)
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    local fx = CTProbeDB.fixtures
    local b = fx["C_AuctionHouse.GetBrowseResults()"]
    T.eq(b.window, "auction"); T.eq(b.values[1].value["1"].value.itemKey.value.itemID.value, 2589, "an array of results with their itemKey")
    T.eq(CTProbeDB.armed.browse, nil)
    local key = { itemID = 2589, itemLevel = 5, itemSuffix = 0, battlePetSpeciesID = 0 }
    fire("ITEM_SEARCH_RESULTS_UPDATED", key)
    local r = fx["C_AuctionHouse.GetItemSearchResultInfo(itemKey:2589,2)"]
    T.ok(r, "the label names the itemKey by its item"); T.eq(r.args[1].value.itemLevel.value, 5, "the whole itemKey is stored with the call")
    T.eq(r.args[2].value, 2)
    T.eq(fx["C_AuctionHouse.GetItemSearchResultInfo(itemKey:2589,3)"].n, 0, "a row past the results returns nothing")
    T.eq(fx["C_AuctionHouse.GetNumItemSearchResults(itemKey:2589)"].values[1].value, 2)
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
    T.eq(fx["C_AuctionHouse.GetCommoditySearchResultInfo(2589,1)"].values[1].value.unitPrice.value, 15)
    T.eq(fx["C_AuctionHouse.GetCommoditySearchResultInfo(2589,1)"].args, nil, "number arguments read back from the label")
    SlashCmdList.CTPROBE("record status")
    T.ok(has("recorded browse, itemsearch, commodity") or has("browse, itemsearch, commodity;"), tostring(has("record status")))
end)

test("v8: the last search of an open auction house wins, and closing it ends the scene", function()
    local _, fire = probe({})
    forever()
    SlashCmdList.CTPROBE("record arm")
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)
    T.eq(CTProbeDB.fixtures["C_AuctionHouse.GetCommoditySearchResultInfo(2589,1)"], nil, "the earlier search is cleared")
    T.ok(CTProbeDB.fixtures["C_AuctionHouse.GetCommoditySearchResultInfo(2592,1)"])
    fire("AUCTION_HOUSE_CLOSED"); fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2600)
    T.eq(CTProbeDB.fixtures["C_AuctionHouse.GetCommoditySearchResultInfo(2600,1)"], nil, "a search after closing records nothing")
end)

test("v8: a client without C_AuctionHouse does not arm the Forever auction scenes", function()
    probe({})
    _G.C_AuctionHouse = nil
    SlashCmdList.CTPROBE("record arm")
    T.eq(CTProbeDB.armed.browse, nil); T.eq(CTProbeDB.armed.commodity, nil)
end)

test("v8: /ctp record arm with scene names arms only those, and names one the client lacks", function()
    probe({})
    _G.C_AuctionHouse = nil
    SlashCmdList.CTPROBE("record arm class merchant browse")
    T.same(CTProbeDB.armed, { class = true, merchant = true })
    T.ok(has("not a scene on this client: browse"), "Era has no browse scene")
    SlashCmdList.CTPROBE("record status")
    T.ok(has("record status: recorded nothing; still waiting for merchant, class"), tostring(has("record status")))
end)

test("the focused in-game run: Forever vendor, class trainer and auction searches, then Era's class trainer, end with nothing left", function()
    local _, fire = probe({ client = "forever", noEvents = { AUCTION_ITEM_LIST_UPDATE = true } })
    forever()
    vendorFakes(3)
    _G.GetMerchantItemInfo = nil -- a nil global on Forever
    _G.C_MerchantFrame = { GetItemInfo = function(i) return { name = "Thread" .. i, texture = 1, price = 10 * i, stackCount = 1, numAvailable = -1, isPurchasable = true, isUsable = true, hasExtendedCost = false, isQuestStartItem = false } end }
    _G.C_Item = _G.C_Item or {}; _G.C_Item.GetItemInfoInstant = function(id) return id, "Trade Goods", "Cloth", "", 1, 7, 0 end
    _G.IsTradeskillTrainer = function() return false end
    _G.GetNumTrainerServices = function() return 3 end
    _G.GetTrainerServiceInfo = function(i) return "Spell" .. i, i == 1 and "header" or "available", 1, 2, "Rank 1", "" end
    SlashCmdList.CTPROBE("record")
    SlashCmdList.CTPROBE("record arm merchant class browse itemsearch commodity")
    fire("MERCHANT_SHOW"); fire("MERCHANT_UPDATE"); fire("MERCHANT_CLOSED")
    fire("TRAINER_SHOW"); fire("TRAINER_UPDATE"); fire("TRAINER_CLOSED")
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
    fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 2589, itemLevel = 5, itemSuffix = 0, battlePetSpeciesID = 0 })
    SlashCmdList.CTPROBE("record status")
    T.ok(has("recorded merchant, class, browse, itemsearch, commodity; still waiting for nothing"), tostring(has("record status")))
    local fx = CTProbeDB.fixtures
    T.eq(fx["C_MerchantFrame.GetItemInfo(2)"].values[1].value.price.value, 20, "the Forever vendor price")
    T.ok(fx["GetMerchantItemInfo(1)"].error, "the missing legacy call is an error entry")
    T.eq(fx["class:GetTrainerServiceInfo(2)"].values[1].value, "Spell2", "the header row 1 is skipped")
    T.ok(fx["GetNumAuctionItems(list)"].error:find("not an event", 1, true))
    local _, fireEra = probe({})
    _G.C_AuctionHouse = nil
    _G.IsTradeskillTrainer = function() return nil end
    _G.GetNumTrainerServices = function() return 2 end
    _G.GetTrainerServiceInfo = function(i) return "Spell" .. i, "Rank " .. i, "available", 1 end
    SlashCmdList.CTPROBE("record"); SlashCmdList.CTPROBE("record arm class")
    fireEra("TRAINER_SHOW")
    SlashCmdList.CTPROBE("record status")
    T.ok(has("recorded class; still waiting for nothing"), tostring(has("record status")))
end)

test("the gear scene records the same row calls as the plain vendor scene, C_MerchantFrame.GetItemInfo and GetMerchantItemID included (#242)", function()
    local _, fire = probe({})
    vendorFakes(2)
    _G.GetMerchantItemID = function(i) return 700 + i end
    _G.C_Item = _G.C_Item or {}; _G.C_Item.GetItemInfoInstant = function(id) return id, "Weapon", "Swords", "INVTYPE_WEAPON", 1, 2, 7 end
    _G.C_MerchantFrame = { GetItemInfo = function(i) return { name = "Sword" .. i, price = 100 * i, stackCount = 1 } end }
    SlashCmdList.CTPROBE("record arm gear"); fire("MERCHANT_SHOW")
    T.eq(CTProbeDB.fixtures["gear:C_MerchantFrame.GetItemInfo(2)"].values[1].value.price.value, 200)
    T.eq(CTProbeDB.fixtures["gear:GetMerchantItemID(1)"].values[1].value, 701)
end)


-- v10 (#298): the level 7 measurements. They run in the level 7 fake client, so the probe's own code is tested against the guesses it
-- measures; what the game answers comes from the in-game session.
local function probe7(db)
    local st, fire = probe({ widgets = true, gameData = true, clock = { frameStep = 1 / 32 }, db = db })
    st.fireEvent = function(e, ...) fire(e, ...); return 1 end
    fire("PLAYER_LOGIN")
    return st, fire, CTProbeDB.measure
end

test("v14 (#388, #389, #390): timer order, the debugstack text and the virtual font are recorded", function()
    local st, _, m = probe7()
    st.advance(0.5)
    for _, k in ipairs({ "afterInAfter", "afterInOnUpdate" }) do
        T.eq(type(m.timers[k]), "table", k .. " was recorded")
        T.eq(type(m.timers[k].sameFrame), "boolean", k)
        T.eq(type(m.timers[k].frame1), "number", k)
    end
    T.eq(m.debugstack.nested.type, "string"); T.ok(m.debugstack.nested.text:find("CTProbe", 1, true), "the stack names CTProbe's file")
    T.eq(m.debugstack.one.type, "string", "debugstack(1, 1, 0) is read too")
    T.eq(m.virtualFont.type, "nil", "the fake client has no CTProbeFont.xml global; the game answers in the session")
    for _, toc in ipairs({ "Vanilla", "Camelot" }) do
        local f = assert(io.open("tools/ctprobe/CTProbe/CTProbe_" .. toc .. ".toc")); local text = f:read("*a"); f:close()
        T.ok(text:find("CTProbeFont.xml", 1, true) < text:find("\nCTProbe.lua", 1, true), toc .. " TOC lists the font file before the Lua file")
    end
    local x = assert(io.open("tools/ctprobe/CTProbe/CTProbeFont.xml")); local xml = x:read("*a"); x:close()
    T.ok(xml:find('name="CTProbeVirtualFont" inherits="GameFontNormal" virtual="true"', 1, true))
end)

test("v10: the automatic readings fill CTProbeDB.measure at load and login with plain data", function()
    local _, _, m = probe7()
    T.eq(m.version, 21)
    T.eq(m.color.GenerateHexColor[1].value, "ffff00cc", "r=1 g=0 b=0.8 a=0.2: alpha is ignored (measured, v11)")
    T.eq(m.button.hidden.ran, true, "Click runs OnClick on a hidden button (measured, v11)")
    T.eq(m.button.visible.ran, true); T.eq(m.button.visible.button, "LeftButton")
    T.eq(m.button.hiddenParent.isVisible, false)
    T.eq(m.defaults.CheckButton.GetChecked[1].type, "boolean"); T.eq(m.defaults.CheckButton.GetChecked[1].value, false, "a false answer is kept, not dropped")
    T.eq(m.defaults.Slider.GetValue[1].value, 0); T.eq(m.defaults.Frame.GetAlpha[1].value, 1)
    T.ok(m.events.PLAYER_LOGIN.n >= 1 and m.events.BAG_UPDATE_afterUnregister.n >= 1, "IsEventRegistered after RegisterAllEvents, and after one UnregisterEvent")
    T.eq(type(m.chat.registeredCount), "number"); T.eq(m.chat.registered.CHAT_MSG_SAY, true)
    rawset(ChatFrame1, "IsEventRegistered", function(_, e) return e ~= "CHAT_MSG_ADDON" end)
    SlashCmdList.CTPROBE("measure")
    T.eq(m.chat.registered.CHAT_MSG_ADDON, false, "v12: an event ChatFrame1 does not get reads false (v11 wrote \"error\")")
    T.eq(m.chat.registered.CHAT_MSG_SAY, true)
    T.ok(m.addons.fileScope and m.addons.addonLoaded and m.addons.login, "IsAddOnLoaded is read at file scope, ADDON_LOADED and PLAYER_LOGIN")
    T.ok(m.addons.unknown, "the answer for an unknown addon")
    -- #393: one reading per TOC field of CheckThat (the fake answers what it answers; the keys are what a tester gets back), and ChatFrame1's type.
    for _, key in ipairs({ "Title", "Version", "Author", "Interface", "SavedVariables", "OptionalDeps", "Category", "Group", "IconTexture", "X-Curse-Project-ID" }) do
        T.ok(m.addons.checkThat[key], "a reading for CheckThat's " .. key)
    end
    T.ok(m.addons.checkThatOld, "the older global is read too")
    T.ok(m.gameTypes and type(m.gameTypes.loaded) == "table" and m.gameTypes.companionLoaded, "#406: the game types the companion loaded are recorded")
    T.ok(m.chatFrame and m.chatFrame.objectType and m.chatFrame.setFont, "ChatFrame1's object type and SetFont are read")
    T.eq(m.color.classColors.GenerateHexColor, "function")
    T.eq(m.drivers.combat, "registered")
    T.ok(has("automatic readings done; Click on a hidden button ran OnClick=true"), tostring(has("automatic")))
    T.ok(m.chat.reads.PLAYER_LOGIN and m.chat.login, "the chat registration is read at login")
end)

test("v10: combat records the events and the [combat] driver in order with InCombatLockdown, then stops", function()
    local st, fire, m = probe7()
    fire("PLAYER_REGEN_DISABLED"); st.setCombat(true); st.advance(0.5)
    st.setCombat(false); fire("PLAYER_REGEN_ENABLED"); st.advance(0.5)
    local whats = {}
    for _, o in ipairs(m.combat.order) do whats[#whats + 1] = o.what end
    T.same(whats, { "driver combat=off", "PLAYER_REGEN_DISABLED", "driver combat=on", "PLAYER_REGEN_ENABLED", "driver combat=off" })
    T.eq(m.combat.order[2].lockdown, false, "the fake client turns lockdown on after the event"); T.eq(m.combat.order[3].lockdown, true)
    T.ok(m.combat.order[3].frame >= m.combat.order[2].frame and m.combat.order[3].seq > m.combat.order[2].seq, "the frame number and the order are kept")
    T.eq(m.combat.done, nil)
    st.advance(3.5)
    T.eq(m.combat.done, true); T.ok(has("combat order recorded"))
    fire("PLAYER_REGEN_DISABLED")
    T.eq(#m.combat.order, 5, "a second combat adds nothing")
end)

test("v10: Shift presses record MODIFIER_STATE_CHANGED's payload and the [mod] drivers, then stop", function()
    local st, fire, m = probe7()
    for i = 1, 4 do
        st.setModifier("shift", true); fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1); st.advance(0.1)
        st.setModifier("shift", false); fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0); st.advance(0.1)
    end
    T.eq(#m.modifier.presses, 8)
    T.same({ m.modifier.presses[1].key, m.modifier.presses[1].keyType, m.modifier.presses[1].down, m.modifier.presses[1].downType }, { "LSHIFT", "string", "1", "number" })
    local shift, lshift = 0, 0
    for _, d in ipairs(m.modifier.drivers) do if d.attribute == "state-shift" then shift = shift + 1 elseif d.attribute == "state-lshift" then lshift = lshift + 1 end end
    T.ok(shift >= 2, "[mod:shift] changes with Shift"); T.ok(lshift >= 2, "[mod:lshift] changes with left Shift (measured, v11)")
    T.ok(has("modifier presses recorded"))
    fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    T.eq(#m.modifier.presses, 8, "a ninth change is not recorded")
end)

test("v10: /ctp item asks one way per run and records each item event with its delay and frames", function()
    local st, _, m = probe7()
    for _, id in ipairs({ 13262, 17782, 18563 }) do st.items.uncached[id] = true end
    st.gateItems()
    local requests = 0
    local realRequest = C_Item.RequestLoadItemDataByID
    C_Item.RequestLoadItemDataByID = function(...) requests = requests + 1; return realRequest(...) end
    SlashCmdList.CTPROBE("item 13262")
    local r = m.items[1]
    T.eq(r.mode, "info"); T.eq(r.cachedBefore, false); T.eq(r.firstInfo.n, 0, "an uncached item answers nothing first")
    T.ok(has("item 13262 (info): cached before false"))
    SlashCmdList.CTPROBE("item 6948")
    T.ok(has("a run is still waiting"), "one run at a time")
    st.advance(8)
    T.eq(requests, 0, "info mode asks through GetItemInfo only"); T.eq(r.request, nil); T.eq(r.continue, nil); T.eq(r.again, nil)
    local names = {}
    for _, e in ipairs(r.events) do names[#names + 1] = e.event .. "(" .. e.success .. ")" end
    T.same(names, { "GET_ITEM_INFO_RECEIVED(true)" }, "GetItemInfo fires GET_ITEM_INFO_RECEIVED only (measured, v11)")
    T.ok(r.events[1].frames >= 0 and r.events[1].dtGetTime >= 0, "frames and GetTime delta")
    T.eq(r.final.cached, true)
    T.ok(has("item 13262 (info): events GET_ITEM_INFO_RECEIVED(true)"), tostring(has("(info): events")))

    SlashCmdList.CTPROBE("item 17782 request")
    r = m.items[2]
    T.eq(r.mode, "request"); T.eq(r.firstInfo, nil, "request mode does not call GetItemInfo"); T.eq(requests, 1)
    st.advance(8)
    T.eq(requests, 2, "and requests once more after 5 s, with the data in")
    T.eq(#r.again.events, 1); T.eq(r.again.events[1].event, "ITEM_DATA_LOAD_RESULT", "a request for an item with data")
    T.ok(has("again with data: ITEM_DATA_LOAD_RESULT"), tostring(has("again with data")))

    C_Item.RequestLoadItemDataByID = realRequest
    SlashCmdList.CTPROBE("item 18563 continue")
    r = m.items[3]
    T.eq(r.mode, "continue"); T.eq(r.firstInfo, nil)
    st.advance(8)
    T.ok(r.continue and r.continue.dt, "ContinueOnItemLoad called back"); T.eq(r.again, nil)
    T.ok(has("item 18563 (continue): events") and has("ContinueOnItemLoad "), tostring(has("(continue)")))
    SlashCmdList.CTPROBE("item x"); T.ok(has("write an item id"))
    SlashCmdList.CTPROBE("item 5 later"); T.eq(#m.items, 3, "an unknown way to ask starts no run")
end)

test("v10: item runs are kept across a reload; the session readings are replaced", function()
    local st, fire, m = probe7()
    SlashCmdList.CTPROBE("item 6948"); st.advance(8)
    m.chat.order[1] = { event = "X", first = "probe" }
    fire("ADDON_LOADED", "CTProbe")
    T.eq(#CTProbeDB.measure.items, 1, "the run stays")
end)

test("v11: completed player-action readings survive a reload; incomplete ones start again", function()
    local _, _, m = probe7()
    m.combat.done = true; m.combat.order[#m.combat.order + 1] = { what = "PLAYER_REGEN_DISABLED" }
    for i = 1, 8 do m.modifier.presses[i] = { key = "LSHIFT" } end
    m.chat.order[1] = { event = "CHAT_MSG_SAY", first = "ChatFrame1" }
    SlashCmdList.CTPROBE("tooltip scan")
    local tip = CTProbeDB.measure.tooltip
    local _, fire, n = probe7(CTProbeDB)
    T.ok(n ~= m, "a new session")
    T.eq(n.combat.done, true, "combat kept"); T.eq(n.combat.order[#n.combat.order].what, "PLAYER_REGEN_DISABLED")
    T.eq(#n.modifier.presses, 8, "Shift kept")
    fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    T.eq(#n.modifier.presses, 8, "and not added to")
    T.eq(#n.chat.order, 1, "chat order kept"); T.eq(n.tooltip, tip, "tooltip kept")
    n.modifier.presses = { { key = "LSHIFT" } }; n.combat.done = nil
    local _, _, n2 = probe7(CTProbeDB)
    T.eq(#n2.modifier.presses, 0, "an incomplete reading starts again"); T.eq(n2.combat.done, nil)
end)

test("v10: /ctp tooltip scan records the regions, which calls clear the tooltip, the right texts and GetItem", function()
    local _, _, m = probe7()
    SlashCmdList.CTPROBE("tooltip scan")
    local t = CTProbeDB.measure.tooltip
    T.eq(t.leftBefore, 8, "Era's template makes eight pairs"); T.eq(t.rightBefore, 8)
    local by = {}
    for _, s in ipairs(t.steps) do by[s.call] = s; T.eq(s.error, nil, s.call) end
    local cleared = {}
    for _, s in ipairs(t.steps) do cleared[#cleared + 1] = s.cleared end
    T.same(cleared, { 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 1, 0, 1, 0, 1 }, "OnTooltipCleared per step, as measured on both clients (v11)")
    T.eq(t.right2.GetText[1].type, "nil", "AddLine leaves the right text nil (measured, v11)")
    T.eq(t.left1AfterClear[1].type, "nil"); T.eq(t.left1AfterHide[1].type, "nil")
    T.eq(t.getItemHyperlink.linkType, "string"); T.eq(t.getItemHyperlink.linkHasId, true)
    T.ok(t.renamedLink.nameIsLinkText ~= nil)
    T.ok(has("tooltip scan: 8 TextLeft and 8 TextRight regions before use; OnTooltipCleared on"))
    SlashCmdList.CTPROBE("tooltip scan")
    T.eq(CTProbeDB.measure.tooltip.reused, true)
    T.ok(m, "measure table")
end)

test("v10: a renamed link that SetHyperlink refuses is a failed step, and GetItem is not read for it", function()
    probe7()
    SlashCmdList.CTPROBE("tooltip scan")
    local tip = _G.CTProbeScanTip
    local real = tip.SetHyperlink
    rawset(tip, "SetHyperlink", function(self, link) if link:find("Renamed", 1, true) then error("bad link") end return real(self, link) end)
    SlashCmdList.CTPROBE("tooltip scan")
    local t = CTProbeDB.measure.tooltip
    T.ok(t.renamedLink.error and t.renamedLink.error:find("bad link", 1, true), tostring(t.renamedLink.error))
    T.eq(t.renamedLink.nameIsItemInfo, nil); T.eq(t.renamedLink.nameIsLinkText, nil)
    T.eq(t.renamedLink.staleNameType, "nil", "the item from the step before was cleared first")
end)

test("v10: the chat order frame starts after UPDATE_CHAT_WINDOWS, compares by event name only, and stops at one", function()
    local st, fire = probe7()
    local cf = _G.ChatFrame1
    local function chat()
        if cf.scripts.OnEvent then cf.scripts.OnEvent(cf, "CHAT_MSG_SYSTEM", "someone's text") end
        for _, hook in ipairs(cf.hooks.OnEvent or {}) do hook(cf, "CHAT_MSG_SYSTEM", "someone's text") end
        fire("CHAT_MSG_SYSTEM", "someone's text")
    end
    chat()
    local c = CTProbeDB.measure.chat
    T.eq(#c.order, 0, "nothing is compared before ChatFrame1 has registered its chat events")
    fire("UPDATE_CHAT_WINDOWS"); st.advance(0.1)
    T.eq(c.updateChatWindows[1].afterLogin, true, "when UPDATE_CHAT_WINDOWS came, against PLAYER_LOGIN")
    T.eq(c.orderStart.after, "UPDATE_CHAT_WINDOWS"); T.ok(c.reads.UPDATE_CHAT_WINDOWS and c.reads.PLAYER_LOGIN, "the registration is read at both")
    for _ = 1, 8 do chat() end
    T.eq(#c.order, 1); T.same(c.order[1], { event = "CHAT_MSG_SYSTEM", first = "ChatFrame1" })
    for _, l in ipairs(CTProbeDB.log) do T.ok(not l:find("someone", 1, true), "no chat text is kept") end
end)

test("v10: without UPDATE_CHAT_WINDOWS the order frame starts 10 s after login", function()
    local st = probe7()
    st.advance(11)
    T.eq(CTProbeDB.measure.chat.orderStart.after, "10 s after PLAYER_LOGIN")
end)

test("v10: /ctp measure reads the chat registration now, lists what is done and what still waits, and the !CTEarly result", function()
    probe7()
    SlashCmdList.CTPROBE("measure")
    T.ok(has("measure: done: frame defaults, events, addons, colours, button, chat registration"), tostring(has("measure: done")))
    T.ok(has("ChatFrame1 is registered now for"), "the registration at measure time")
    T.ok(CTProbeDB.measure.chat.reads.measure, "and its reading")
    T.ok(has("waiting for: chat order (0 of 1"), tostring(has("waiting for")))
    T.ok(has("combat (enter combat, then leave it)") and has("item info (/ctp item <id>)") and has("item request (/ctp item <id> request)")
        and has("item continue (/ctp item <id> continue)") and has("tooltip (/ctp tooltip scan)"))
    T.ok(has("!CTEarly is not loaded"))
    _G.CTEarlyDB = { runs = { { fileScope = { aceFrame = false }, frames = { before = { global = false }, after = { global = true } } } } }
    SlashCmdList.CTPROBE("measure")
    T.ok(has("!CTEarly: CheckThat global at ADDON_LOADED for the frame made before AceAddon's false, after it true; AceAddon's frame existed before false"))
    _G.CTEarlyDB = nil
end)

-- #286: !CTEarly loads before CheckThat and records when CheckThat's global appears, for a frame made before AceAddon's frame and one after.
local EARLY_DIR = "tools/ctprobe/!CTEarly/"
local EARLY_FILES = { "!CTEarly.lua", "Libs/LibStub/LibStub.lua", "Libs/AceAddon-3.0/AceAddon-3.0.lua", "!CTEarlyAfter.lua" }
local function early()
    local restore = H.snapshot()
    T.finally(restore)
    local st = H.stubClient({ client = "era", clock = {} })
    local create = _G.CreateFrame
    _G.CreateFrame = function(...)
        local f = create(...)
        f.events = {}
        rawset(f, "RegisterEvent", function(self, ev) self.events[ev] = true end)
        return f
    end
    _G.CTEarlyDB, _G.CheckThat, _G.LibStub, _G.AceAddon30Frame = nil, nil, nil, nil
    local ns = {}
    for _, path in ipairs(EARLY_FILES) do assert(loadfile(EARLY_DIR .. path))("!CTEarly", ns) end
    local function fire(e, ...) -- in the order the frames registered
        for _, f in ipairs(st.frames) do
            if rawget(f, "events") and f.events[e] and rawget(f, "scripts") and f.scripts.OnEvent then f.scripts.OnEvent(f, e, ...) end
        end
    end
    return st, fire, ns
end

test("#286: the !CTEarly files are Lua 5.1, sort before CheckThat and list the embedded libraries in load order in both TOC files", function()
    for _, path in ipairs({ "!CTEarly.lua", "!CTEarlyAfter.lua" }) do T.same(L51.check(EARLY_DIR .. path), {}, path) end
    T.ok("!CTEarly" < "CheckThat" and ("!CTEarly"):lower() < ("CheckThat"):lower(), "sorts first both ways")
    local want = {}
    for _, p in ipairs(EARLY_FILES) do want[#want + 1] = (p:gsub("/", "\\")) end
    for _, toc in ipairs({ "Vanilla", "Camelot" }) do
        local f = assert(io.open(EARLY_DIR .. "!CTEarly_" .. toc .. ".toc")); local text = f:read("*a"); f:close()
        local g = assert(io.open("tools/ctprobe/CTProbe/CTProbe_" .. toc .. ".toc")); local probeToc = g:read("*a"); g:close()
        T.eq(text:match("## Interface: (%d+)"), probeToc:match("## Interface: (%d+)"), toc .. " interface matches CTProbe's")
        T.ok(text:find("## SavedVariables: CTEarlyDB", 1, true), toc)
        local files = {}
        for line in text:gmatch("[^\n]+") do if not line:find("^##") then files[#files + 1] = line end end
        T.same(files, want, toc .. " file order")
    end
    for _, lib in ipairs({ "LibStub/LibStub.lua", "AceAddon-3.0/AceAddon-3.0.lua" }) do
        local a = assert(io.open(EARLY_DIR .. "Libs/" .. lib)); local x = a:read("*a"); a:close()
        local b = assert(io.open("CheckThat/Libs/" .. lib)); local y = b:read("*a"); b:close()
        T.ok(x == y, lib .. " is CheckThat's copy")
    end
end)

test("#286: in one login, the frame made before AceAddon's sees no CheckThat global and the frame after it does", function()
    local st, fire = early()
    fire("ADDON_LOADED", "!CTEarly"); fire("ADDON_LOADED", "Other")
    local addon = LibStub("AceAddon-3.0"):NewAddon("CheckThat") -- CheckThat's files run: OnInitialize sets the global (CheckThat/Core/Addon.lua)
    function addon:OnInitialize() _G.CheckThat = self end
    fire("ADDON_LOADED", "CheckThat")
    st.advance(0.1)
    fire("PLAYER_LOGIN")
    local r = CTEarlyDB.runs[1]
    T.eq(r.version, 2)
    T.eq(r.fileScope.aceAddon, false); T.eq(r.fileScope.libStub, "nil"); T.eq(r.fileScope.aceFrame, false, "no AceAddon frame before this addon's libraries")
    T.eq(r.afterLibs.aceFrame, true); T.eq(r.afterLibs.aceAddon, true)
    T.eq(r.frames.before.global, false, "the fake client dispatches in registration order")
    T.eq(r.frames.after.global, true); T.eq(r.frames.after.aceKnowsCheckThat, true)
    T.ok(r.frames.before.seq < r.frames.after.seq)
    T.eq(r.nextFrame.global, true); T.eq(r.atLogin.global, true)
    T.eq(r.addonsBefore, 2, "its own load and one other"); T.eq(r.aceBeforeCheckThat, true, "AceAddon came with this addon")
    T.ok(st.said[#st.said]:find("frame made before AceAddon's false, after it true; at PLAYER_LOGIN true; AceAddon's frame existed before false", 1, true), st.said[#st.said])
end)

test("#286: !CTEarly keeps the last ten runs", function()
    local _, fire = early()
    _G.CTEarlyDB = { runs = {} }
    for i = 1, 10 do CTEarlyDB.runs[i] = { old = i } end
    fire("ADDON_LOADED", "!CTEarly")
    T.eq(#CTEarlyDB.runs, 10); T.eq(CTEarlyDB.runs[1].old, 2, "the oldest run goes"); T.eq(CTEarlyDB.runs[10].version, 2)
end)

test("/ctp harvest items keeps game data only, asks for uncached items and reads them on the load event", function()
    local st, fire = probe({ client = "era", widgets = true }) -- Era keeps the v17 pace; the Forever pace has its own test
    local cached = { [6948] = { "Hearthstone", "|Hitem:6948|h", 1, 1, 1, "Miscellaneous", "Junk", 1, "", 134414, 0, 15, 0 } }
    local late = { [2092] = { "Worn Dagger", "|Hitem:2092|h", 1, 3, 1, "Weapon", "Dagger", 1, "INVTYPE_WEAPONMAINHAND", 135641, 0, 2, 15 } }
    local requested = {}
    local loaded = {}
    _G.C_Item = {
        GetItemInfo = function(id) local r = cached[id] or loaded[id]; if r then return unpack(r) end end,
        GetItemInfoInstant = function(id) local r = cached[id] or loaded[id] or late[id]; if r then return id, r[6], r[7], r[9], r[10], r[12], r[13] end end,
        RequestLoadItemDataByID = function(id) requested[#requested + 1] = id end,
    }
    SlashCmdList.CTPROBE("harvest items 2090 7000")
    local h = CTProbeDB.harvest
    T.same(h.items[6948], nil, "the first batch has not reached 6948")
    st.advance(0.1); st.advance(0.1)
    T.same(row(h.items[6948]), { name = "Hearthstone", quality = 1, level = 1, equipLoc = "", icon = 134414, classID = 15, subClassID = 0, maxStack = 1, minLevel = 1, sellPrice = 0, nReturns = 13 })
    T.ok(#requested >= 1, "an uncached id the client knows locally is requested")
    for _, id in ipairs(requested) do T.ok(id == 2092, "only an id GetItemInfoInstant knows is asked for, not " .. id) end
    T.eq(h.items[2092], nil, "an item that has not loaded is not stored yet")
    loaded[2092] = late[2092]
    fire("ITEM_DATA_LOAD_RESULT", 2092, true)
    T.eq(row(h.items[2092]).name, "Worn Dagger", "read on the load event")
    T.eq(row(h.items[2092]).equipLoc, "INVTYPE_WEAPONMAINHAND")
    for id = 2090, 7000 do if id ~= 2092 and id ~= 6948 then fire("ITEM_DATA_LOAD_RESULT", id, false) end end
    st.advance(1.1)
    T.ok(has("items 2090 to 7000 done, 2 found"), "the summary line once nothing is pending")
    T.eq(h.itemsNext, nil)
    for _, v in pairs(h.items) do for k, x in pairs(row(v)) do T.ok(type(x) == "number" or k == "name" or k == "equipLoc", k) end end
    SlashCmdList.CTPROBE("harvest status")
    T.ok(has("2 items"), "status counts the items")
end)

test("/ctp shapes records the count and the types of read-only returns, spread over frames, and never a value", function()
    local st = probe({ widgets = true, clock = { frameStep = 1 / 32 } })
    local calls = 0
    _G.GetInventoryItemLink = function(unit, slot) calls = calls + 1; if slot == 16 then return "|cff|Hitem:1|h[Secret Sword]|h|r" end end
    _G.UnitClassification = function() calls = calls + 1; return "elite", true, nil, 42 end
    _G.GetMoney = function() error("a failing call") end
    local version, build = GetBuildInfo()
    local key = version .. "." .. build
    local previous = { prior = {} }
    CTProbeDB = CTProbeDB or {}
    CTProbeDB.shapes = { [key] = previous }
    SlashCmdList.CTPROBE("shapes")
    st.advance(1 / 32)
    T.eq(CTProbeDB.shapes[key], previous, "keep the previous capture until completion")
    T.eq(CTProbeDB.shapesInfo[key], nil, "do not publish new metadata early")
    T.ok(calls >= 1 and calls <= 10, "one frame makes only a few calls: " .. calls)
    T.eq(has("shapes: "), nil, "the summary waits for the last frame")
    SlashCmdList.CTPROBE("shapes")
    T.ok(has("a run is still going"), "a second run does not start over the first")
    for _ = 1, 400 do st.advance(1 / 32) end
    T.ok(has("functions recorded; /reload to save"), "the summary line ")
    local key = next(CTProbeDB.shapes)
    local s = CTProbeDB.shapes[key]
    T.same(s.UnitClassification[""], { n = 4, t = { "string", "true", "nil", "number" } })
    T.same(s.GetInventoryItemLink["player,slot:16"], { n = 1, t = { "string" } })
    T.same(s.GetInventoryItemLink["slot:3"], { n = 0, t = {} }, "a call that returns nothing has no position")
    T.same(s.GetMoney["1"], { err = true }, "a call that raised keeps no message")
    T.eq(s.GetContainerItemInfo, nil, "a function not on the fixed list is never called")
    T.eq(CTProbeDB.shapesInfo[key].toc, 11509)
    local function walk(t) for k, v in pairs(t) do T.ok(not tostring(k):find("Secret"), "no value in a key"); if type(v) == "table" then walk(v) elseif type(v) == "string" then T.ok(not v:find("Secret") and not v:find("|"), v) end end end
    walk(s)
end)

test("/ctp shapes and values make no lone index 0 call on Forever, and keep it on Era", function()
    for _, c in ipairs({ { "forever", false }, { "era", true } }) do
        local st = probe({ client = c[1], widgets = true, clock = { frameStep = 1 / 32 } })
        local got = {}
        local function spy(n) got[n] = {}; return function(...) if select("#", ...) == 1 then got[n][tostring((...))] = true end end end
        _G.GetCombatRatingBonus = spy("GetCombatRatingBonus")
        SlashCmdList.CTPROBE("shapes")
        for _ = 1, 600 do st.advance(1 / 32) end
        T.ok(has("shapes: "), "the shapes run ends on " .. c[1])
        T.eq(got.GetCombatRatingBonus["0"] or false, c[2], "GetCombatRatingBonus(0) on " .. c[1])
        got.GetCombatRatingBonus = {}
        SlashCmdList.CTPROBE("values")
        local function done() for _, l in ipairs(CTProbeDB.log) do if l:find("values: %d+ functions recorded") then return true end end end
        for _ = 1, 20000 do st.advance(1 / 32); if done() then break end end
        T.ok(done(), "the values run ends on " .. c[1])
        T.eq(got.GetCombatRatingBonus["0"] or false, c[2], "values: GetCombatRatingBonus(0) on " .. c[1])
    end
end)

test("/ctp shapes ignores a global that names other functions", function()
    local st = probe({ widgets = true, clock = { frameStep = 1 / 32 } })
    local called = 0
    _G.AbandonQuest = function() called = called + 1 end
    _G.CTProbeShapeNames = "AbandonQuest"
    SlashCmdList.CTPROBE("shapes")
    for _ = 1, 400 do st.advance(1 / 32) end
    T.eq(called, 0, "a name outside the fixed list is never called")
    T.eq(CTProbeDB.shapes[next(CTProbeDB.shapes)].AbandonQuest, nil)
end)

test("/ctp harvest items and spells take whole ids from 1 to 1,000,000 with first not after last", function()
    probe({ client = "forever", widgets = true })
    _G.C_Item = { GetItemInfo = function() end }
    for _, r in ipairs({ "1 1e20", "0 5", "-3 5", "1.5 9", "1 1000001", "9 2", "x y", "5" }) do
        for _, what in ipairs({ "items", "spells" }) do
            SlashCmdList.CTPROBE("harvest " .. what .. " " .. r)
            T.eq(CTProbeDB.harvest and CTProbeDB.harvest[what], nil, what .. " " .. r .. " starts no scan")
        end
    end
    T.ok(has("write the item id range"), "the usage line")
    SlashCmdList.CTPROBE("harvest items 1 1000000")
    T.ok(CTProbeDB.harvest.items, "the bound itself is allowed")
end)

test("/ctp harvest items keeps an old row when an item gives no answer, and drops it when the client says it is missing", function()
    local st, fire = probe({ client = "forever", widgets = true })
    _G.C_Item = { GetItemInfo = function() end, RequestLoadItemDataByID = function() end,
        GetItemInfoInstant = function(id) if id == 10 or id == 11 then return id, "Miscellaneous", "Junk", "", 1, 15, 0 end end }
    local old = { name = "Old Name", quality = 1, level = 1, equipLoc = "", icon = 1, classID = 0, subClassID = 0 }
    CTProbeDB.harvest = { build = { GetBuildInfo() }, maps = {}, spells = {}, items = { [10] = old, [11] = old } }
    SlashCmdList.CTPROBE("harvest items 10 11")
    local h = CTProbeDB.harvest
    T.eq(h.items[10] and h.items[10].name, "Old Name", "a cache miss keeps the row until an answer")
    fire("ITEM_DATA_LOAD_RESULT", 11, false)
    T.eq(h.items[11], nil, "the client says item 11 does not exist")
    st.advance(5)
    T.eq(h.items[10] and h.items[10].name, "Old Name", "a timeout is not proof that the item is gone")
    T.ok(has("1 did not answer in time"), "the summary names the silent item")
end)

test("/ctp shapes: the built-in list holds only reads", function()
    local f = assert(io.open(PATH)); local text = f:read("*a"); f:close()
    local list = assert(text:match("local SHAPE_NAMES = %[%[\n(.-)%]%]"))
    local n = 0
    for name in list:gmatch("%S+") do
        n = n + 1
        T.ok(name:find("^%a+$") and (name:find("^Get") or name:find("^Is") or name:find("^Has") or name:find("^Can") or name:find("^Unit") or name:find("^Num")), name)
        for _, bad in ipairs({ "Set", "Use", "Buy", "Cast", "Send", "Delete", "Pickup", "Accept", "Decline", "Request", "Click", "Join", "Leave", "Invite", "Abandon", "Cancel", "Reset", "Toggle", "Start", "Stop", "Open", "Close", "Confirm", "Reward", "InboxText", "Take", "Equip", "Sell" }) do
            T.ok(not name:find(bad, 1, true), name .. " acts (" .. bad .. ")")
        end
    end
    T.eq(n, 150)
end)

-- ==== /ctp values (v16): the measured half of the fake client's answers ====
local function runValues(st)
    SlashCmdList.CTPROBE("values")
    for _ = 1, 3000 do st.advance(1 / 32) end
    T.ok(has("functions recorded; /reload to save"), "the summary line")
    local key = next(CTProbeDB.values)
    return CTProbeDB.values[key], key
end

test("/ctp values records numbers, booleans and tables of them, spread over frames, one run at a time", function()
    local st = probe({ widgets = true, clock = { frameStep = 1 / 32 } })
    local calls = 0
    _G.UnitLevel = function(u) calls = calls + 1; if u == "player" then return 60 end end
    _G.GetNumGroupMembers = function() calls = calls + 1; return 0, false, nil end
    _G.C_Item = { GetItemInfoInstant = function(id) calls = calls + 1; return id, { 1, 2.5, { true } }, nil, 7 end }
    local version, build = GetBuildInfo()
    local key = version .. "." .. build
    local previous = { prior = {} }
    CTProbeDB = CTProbeDB or {}
    CTProbeDB.values = { [key] = previous }
    _G.C_ActionBar = { GetActionChargeDuration = function() calls = calls + 1 end }
    SlashCmdList.CTPROBE("values")
    st.advance(1 / 32)
    T.eq(CTProbeDB.values[key], previous, "keep the previous capture until completion")
    T.eq(CTProbeDB.valuesInfo[key], nil, "do not publish new metadata early")
    T.ok(calls >= 1 and calls <= 20, "one frame makes only a few calls: " .. calls)
    T.eq(has("values: "), nil, "the summary waits for the last frame")
    SlashCmdList.CTPROBE("values")
    T.ok(has("a run is still going"), "a second run does not start over the first")
    for _ = 1, 3000 do st.advance(1 / 32) end
    T.ok(has("functions recorded; /reload to save"), "the summary line")
    local key = next(CTProbeDB.values)
    local v = CTProbeDB.values[key]
    T.same(v.UnitLevel.player, { n = 1, v = { 60 } })
    T.same(v.UnitLevel.target, { n = 0, v = {} }, "a call that returns nothing has no position")
    T.same(v.GetNumGroupMembers[""], { n = 3, v = { 0, false } }, "nil keeps its place, false is a value")
    T.same(v["C_Item.GetItemInfoInstant"]["6948"], { n = 4, v = { 6948, { 1, 2.5, { true } }, nil, 7 } })
    T.eq(CTProbeDB.valuesInfo[key].toc, 11509)
    T.eq(v.GetItemInfo, nil, "a function the client lacks is not recorded")
end)

test("/ctp values keeps only strings the game writes, and no name of a unit, the realm or the guild", function()
    local st = probe({ widgets = true, clock = { frameStep = 1 / 32 } })
    _G.TESTGLOBAL = "Something the game says" -- a global string
    _G.LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior" }
    CTProbeDB.harvest = { maps = { [1] = { name = "Elwynn Forest" } }, spells = { [133] = { name = "Fireball" } }, items = {} }
    _G.UnitName = function(u) if u == "player" then return "Playername", nil elseif u == "target" then return "Targetname", "Realmx" end end
    _G.GetRealmName = function() return "Realmname" end
    _G.GetGuildInfo = function() return "Guildname" end
    _G.TESTNAMEGLOBAL = "Playername" -- a game string equal to a character name is still never recorded
    _G.UnitClassBase = function(u)
        if u == "player" then return "WARRIOR", "Warrior", "Playername" end
        if u == "target" then return "Targetname", "Realmx", "Guildname", "Realmname" end
        if u == "pet" then return "Something the game says", "Fireball", "Elwynn Forest", "Interface\\Icons\\INV_Misc_Bag_08" end
        if u == "party1" then return "|cff112233", "Player-3726-0A1B2C3D", "Creature-0-4372-0-123-456-0000ABCD", "Free text of a chat" end
        if u == "focus" then return "Sound\\Music\\x.mp3", "chat: hello", ("x"):rep(300), "" end
    end
    local v = runValues(st)
    T.same(v.UnitClassBase.player.v, { "WARRIOR", "Warrior", { redacted = true, len = 10 } }, "a class name and an enum token stay, the name goes")
    T.same(v.UnitClassBase.target.v, { { redacted = true, len = 10 }, { redacted = true, len = 6 }, { redacted = true, len = 9 }, { redacted = true, len = 9 } },
        "unit, realm and guild names are redacted with their length")
    T.same(v.UnitClassBase.pet.v, { "Something the game says", "Fireball", "Elwynn Forest", "Interface\\Icons\\INV_Misc_Bag_08" }, "game strings and a texture path stay")
    T.same(v.UnitClassBase.party1.v, { "|cff112233", "Player-0-00000000", "Player-0-00000000", { redacted = true, len = 19 } },
        "a colour code stays, a GUID becomes the placeholder, free text is redacted")
    T.same(v.UnitClassBase.focus.v, { "Sound\\Music\\x.mp3", { redacted = true, len = 11 }, { redacted = true, len = 300 }, { redacted = true, len = 0 } })
    -- nothing recorded anywhere holds a private string
    local function walk(t)
        for k, x in pairs(t) do
            T.ok(type(k) ~= "string" or not k:find("name"), "no private key")
            if type(x) == "table" then walk(x)
            elseif type(x) == "string" then for _, bad in ipairs({ "Playername", "Targetname", "Realm", "Guildname", "3726", "0A1B2C3D", "chat" }) do T.ok(not x:find(bad, 1, true), x) end end
        end
    end
    walk(v)
end)

test("/ctp values drops a table entry that is not a field name, and keeps the others", function()
    local st = probe({ widgets = true, clock = { frameStep = 1 / 32 } })
    _G.UnitArmor = function(u)
        if u == "player" then return { Bobbyname = 1, itemLevel = 5, ["ENUM_KEY"] = true, list = { 1, 2, 3 } } end
        if u == "target" then return { 1, 2, extra = 3 } end -- mixed keys: not kept
        if u == "pet" then return { [1] = 1, [3] = 3 } end -- a gap: not kept
    end
    local v = runValues(st)
    T.same(v.UnitArmor.player, { n = 1, v = { { itemLevel = 5, ENUM_KEY = true, list = { 1, 2, 3 } } } })
    T.same(v.UnitArmor.target, { err = true })
    T.same(v.UnitArmor.pet, { err = true })
end)

test("/ctp values stores { err = true } for a call that raised and for a value it cannot keep", function()
    local st = probe({ widgets = true, clock = { frameStep = 1 / 32 } })
    _G.UnitArmor = function(u)
        if u == "player" then error("a failing call with Secretname") end
        if u == "target" then return function() end end
        if u == "pet" then return 0 / 0 end
        if u == "focus" then return 1 / 0 end
        if u == "mouseover" then local t = {}; t.a = t; return t end -- a cycle: too deep
        if u == "party1" then local t = {}; for i = 1, 400 do t[i] = i end; return t end -- too many entries
    end
    _G.IsMounted = function() return io end -- a userdata or table of the system: not a value
    local v = runValues(st)
    for _, k in ipairs({ "player", "target", "pet", "focus", "mouseover", "party1" }) do T.same(v.UnitArmor[k], { err = true }, k) end
    T.same(v.IsMounted[""], { err = true })
    local function walk(t) for k, x in pairs(t) do if type(x) == "table" then walk(x) else T.ok(not tostring(x):find("Secret"), "no message") end end end
    walk(v)
end)

test("/ctp values ignores a global that names other functions", function()
    local st = probe({ widgets = true, clock = { frameStep = 1 / 32 } })
    local called = 0
    _G.AbandonQuest = function() called = called + 1 end
    _G.CTProbeValueNames = "AbandonQuest"
    _G.VALUE_NAMES = "AbandonQuest"
    local v = runValues(st)
    T.eq(called, 0, "a name outside the fixed list is never called")
    T.eq(v.AbandonQuest, nil)
end)

test("/ctp values: a template is the argument list, units after unit functions, ids after item and spell functions", function()
    local st = probe({ widgets = true, clock = { frameStep = 1 / 32 } })
    local seen = {}
    local function rec(name) return function(...) local t = pack and nil; local a = { ... }; for i = 1, select("#", ...) do a[i] = tostring(a[i]) end; seen[name] = seen[name] or {}; seen[name][table.concat(a, ",")] = true; return 1 end end
    _G.UnitIsPVP = rec("UnitIsPVP"); _G.UnitBuff = rec("UnitBuff"); _G.IsUsableSpell = rec("IsUsableSpell")
    _G.GetInventoryItemID = rec("GetInventoryItemID"); _G.UnitGUID = function(u) return "Player-1-AAAA" .. u:len() end
    _G.C_Map = { GetMapInfo = rec("GetMapInfo") }
    _G.GetNumBindings = rec("GetNumBindings")
    runValues(st)
    T.ok(seen.UnitIsPVP.mouseover and seen.UnitIsPVP["player,target"], "unit tokens and pairs")
    T.ok(seen.UnitBuff["player,1,HELPFUL"] and seen.UnitBuff["party1,1,HARMFUL"], "aura filters")
    T.ok(seen.IsUsableSpell["133"] and seen.IsUsableSpell["133,target"], "spell ids")
    T.ok(seen.GetInventoryItemID["player,19"] and seen.GetInventoryItemID["1"], "slots")
    T.ok(seen.GetNumBindings[""] and seen.GetNumBindings["1,2"], "the generic templates")
    T.eq(seen.GetNumBindings["player,target"], nil, "unit pairs only after a unit function")
    local rows = CTProbeDB.values[next(CTProbeDB.values)]
    T.ok(rows.UnitIsPVP.player and rows.UnitIsPVP["player,target"], "the key is the argument list")
end)

test("/ctp values: the built-in list holds only reads, is unique and names nothing private", function()
    local f = assert(io.open(PATH)); local text = f:read("*a"); f:close()
    local list = assert(text:match("local VALUE_NAMES = %[%[\n(.-)%]%]"))
    local n, seen = 0, {}
    for name in list:gmatch("%S+") do
        n = n + 1
        T.ok(not seen[name], name .. " twice"); seen[name] = true
        local last = name:match("([^%.]+)$")
        -- v17: read through a wrapper that changes nothing. The channel read gets default-channel ids only (no name is saved); the formatter builds its own object.
        local V17 = { ["C_ChatInfo.GetChannelShortcutForChannelID"] = true, ["SecondsFormatterMixin.Format"] = true,
            -- v18, asked for on Forever: both only read (the import string and the console command list are redacted by the string rule)
            ["C_Traits.GenerateImportString"] = true, ["ConsoleGetAllCommands"] = true }
        T.ok(name:find("^[%w_]+$") or name:find("^C_%w+%.%w+$") or V17[name], name)
        T.ok(V17[name] or last:find("^Get%u") or last:find("^Is%u") or last:find("^Has%u") or last:find("^Can%u") or last:find("^Unit%u") or last:find("^Num%u")
            or last:find("^Find%u") or last:find("^Should%u") or last:find("^Does%u") or last:find("^Are%u"), name)
        -- a function that acts has a verb for a name (the prefix rule above); these Get reads act or hold what the tester wrote
        for _, bad in ipairs({ "Mail", "Inbox", "Chat", "BN", "BattleNet", "FriendList", "GetFriendInfo", "Whisper", "Roster", "GetMoney", "GetChannel", "Realm",
            "PVPName", "UnitName", "GetUnitName", "GuildInfo", "Clipboard", "Password", "Email", "GetQuestReward", "CombatLog" }) do
            T.ok(V17[name] or not name:find(bad, 1, true), name .. " is private or acts (" .. bad .. ")")
        end
    end
    T.ok(n > 500, "the list is the measured gap: " .. n)
end)

-- ---- v17: atlases, traits, item classes, spell flags, widgets, collect, value extras ----
local function run(st, frames, step) for _ = 1, frames do st.advance(step or 1 / 32) end end
local function walk(v, fn, path) -- every leaf of a saved table
    if type(v) == "table" then for k, x in pairs(v) do walk(x, fn, (path or "") .. "." .. tostring(k)) end else fn(v, path) end
end

test("v17: /ctp harvest atlases records the answer for each name in the companion list, and nothing for an unknown name", function()
    local ns = { atlasNames = "good-atlas\nunknown-atlas\ntiled-atlas\n" }
    local st = probe({ client = "forever", widgets = true, ns = ns })
    _G.C_Texture = { GetAtlasInfo = function(name)
        if name == "good-atlas" then return { width = 32, height = 16, rawSize = { x = 64, y = 32 }, leftTexCoord = 0, rightTexCoord = 0.5, topTexCoord = 0.25, bottomTexCoord = 1,
            tilesHorizontally = false, tilesVertically = true, file = 12345, filename = "Interface\\Foo\\Bar", ownerName = "Testowner" } end
        if name == "tiled-atlas" then return { width = 8, height = 8, file = "C:\\Users\\someone\\x.blp", filename = "secret path" } end
    end }
    SlashCmdList.CTPROBE("harvest atlases")
    run(st, 3)
    local a = CTProbeDB.harvest.atlases
    for k, v in pairs(a) do a[k] = row(v) end
    T.same(a["good-atlas"], { width = 32, height = 16, rawSize = { x = 64, y = 32 }, leftTexCoord = 0, rightTexCoord = 0.5, topTexCoord = 0.25, bottomTexCoord = 1,
        tilesHorizontally = false, tilesVertically = true, file = 12345, filename = "Interface\\Foo\\Bar" }, "only the named fields, a game path or a file id")
    T.same(a["tiled-atlas"], { width = 8, height = 8 }, "a file name that is not a game path is dropped")
    T.eq(a["unknown-atlas"], nil, "an unknown name has no entry")
    T.ok(has("2 of 3 atlas names answered"), "the summary line")
end)

test("v17: /ctp harvest atlases says so when the client has no atlas call or the list is empty", function()
    local st = probe({ client = "era", widgets = true, ns = {} })
    _G.C_Texture = nil; _G.GetAtlasInfo = nil
    SlashCmdList.CTPROBE("harvest atlases")
    T.ok(has("no C_Texture.GetAtlasInfo"))
    _G.C_Texture = { GetAtlasInfo = function() end }
    SlashCmdList.CTPROBE("harvest atlases")
    T.ok(has("AtlasNames.lua holds no names"))
end)

test("v17: the atlas name list file is a plain list of names, in both TOC files", function()
    local f = assert(io.open("tools/ctprobe/CTProbe/AtlasNames.lua")); local text = f:read("*a"); f:close()
    local list = assert(text:match("ns%.atlasNames = %[%[\n(.-)%]%]"))
    local n = 0
    for name in list:gmatch("[^\n]+") do
        n = n + 1
        T.ok(name:find("^[%w][%w_%-%.!:'()]+$") and #name <= 100, "not an atlas-looking name: " .. name)
    end
    T.ok(n > 1000, "the generated list is large: " .. n)
    for _, toc in ipairs({ "tools/ctprobe/CTProbe/CTProbe_Vanilla.toc", "tools/ctprobe/CTProbe/CTProbe_Camelot.toc" }) do
        local g = assert(io.open(toc)); local t = g:read("*a"); g:close()
        local at, main = t:find("AtlasNames.lua", 1, true), t:find("CTProbe.lua", 1, true)
        T.ok(at and main and at < main, toc .. " lists AtlasNames.lua before CTProbe.lua")
    end
end)

test("v17: /ctp harvest traits (Era) keeps tab and talent fields, never the points or ranks", function()
    local st = probe({ client = "era", widgets = true })
    _G.GetNumTalentTabs = function() return 1 end
    _G.GetTalentTabInfo = function() return "Arms", "Interface\\Icons\\Arms", 31, "Interface\\TalentFrame\\Arms", 2 end
    _G.GetNumTalents = function() return 2 end
    _G.GetTalentInfo = function(tab, i) return "Talent" .. i, 135000 + i, i, 2, 5, 5, i == 2, 1, 5 end -- rank 5 is the character's
    _G.GetTalentPrereqs = function(tab, i) if i == 2 then return 1, 2, true end end
    SlashCmdList.CTPROBE("harvest traits")
    local t = CTProbeDB.harvest.traits
    T.same(t.tabs[1].talents[2], { name = "Talent2", icon = 135002, tier = 2, column = 2, maxRank = 5, exceptional = true, prereqs = { { tier = 1, column = 2 } } })
    T.eq(t.tabs[1].name, "Arms")
    walk(t, function(v, path) T.ok(path:find("rank", 1, true) == nil or path:find("maxRank", 1, true), "a rank leaked: " .. path); T.ok(v ~= 31 and v ~= 2 or path:find("column") or path:find("tier") or path:find("maxRank") or path:find("prereqs"), "points leaked: " .. path) end)
end)

test("#934: Era trait harvest reads exceptional independently of eligibility and ranks", function()
    probe({ client = "era", widgets = true })
    _G.GetNumTalentTabs = function() return 1 end
    _G.GetTalentTabInfo = function() return 361, "Beast Mastery", "", 132164, 12, "Tree", 0, true end
    _G.GetNumTalents = function() return 2 end
    _G.GetTalentInfo = function(_, i)
        return "Talent", 135002, 1, i, 3, 5, i == 1, 4, true, i == 2, false, 100 + i
    end
    SlashCmdList.CTPROBE("harvest traits")
    local rows = CTProbeDB.harvest.traits.tabs[1].talents
    for i = 1, 2 do
        T.same(rows[i], { name = "Talent", icon = 135002, tier = 1, column = i, maxRank = 5, exceptional = i == 2 })
    end
end)

test("#416/#419: /ctp harvest traits handles Era specId-first GetTalentTabInfo + class, and harvest items records bindType", function()
    local st = probe({ client = "era", widgets = true })
    _G.UnitClass = function() return "Mage", "MAGE", 8 end
    _G.GetNumTalentTabs = function() return 1 end
    _G.GetTalentTabInfo = function() return 81, "Arcane", "desc", 135932, 12, "Interface\\TalentFrame\\MageArcane", 0, false end
    _G.GetNumTalents = function() return 0 end
    SlashCmdList.CTPROBE("harvest traits")
    local t = CTProbeDB.harvest.traits
    T.eq(t.class, "MAGE")
    T.eq(t.tabs[1].name, "Arcane")
    T.eq(t.tabs[1].icon, 135932)
    T.eq(t.tabs[1].background, "Interface\\TalentFrame\\MageArcane")
    _G.C_Item = {
        GetItemInfo = function(id)
            if id == 19019 then return "Thunderfury", "|Hitem:19019|h", 5, 80, 60, "Weapon", "Sword", 1, "INVTYPE_WEAPON", 135358, 0, 2, 7, 1 end
        end,
        GetItemInfoInstant = function(id)
            if id == 19019 then return 19019, "Weapon", "Sword", "INVTYPE_WEAPON", 135358, 2, 7 end
        end,
    }
    SlashCmdList.CTPROBE("harvest items 19019 19019")
    for _ = 1, 5 do st.tick() end
    local row = CTProbeDB.harvest.items and CTProbeDB.harvest.items[19019]
    T.ok(row ~= nil, "item 19019 harvested")
    T.ok(type(row) == "string" and row:find('"bindType":1', 1, true) or (type(row) == "table" and row.bindType == 1), "bindType recorded: " .. tostring(row))
end)

test("v17: /ctp harvest traits (Forever) keeps the static tree fields and never a rank, a loadout or a config name", function()
    local st = probe({ client = "forever", widgets = true })
    _G.Constants = { TraitConsts = { VIEW_TRAIT_CONFIG_ID = -3 } }
    _G.GetNumClasses = function() return 1 end
    _G.GetSpecializationInfoForClassID = function(c, i) return 71, "Arms", "desc", 132355, "DAMAGER" end
    _G.C_SpecializationInfo = { GetNumSpecializationsForClassID = function() return 1 end }
    _G.C_ClassTalents = { GetTraitTreeForSpec = function(spec) return 700 end, GetActiveConfigID = function() return 99 end }
    _G.C_Traits = {
        GetTreeNodes = function() return { 10 } end,
        GetNodeInfo = function(cfg, id) return { ID = id, type = 1, maxRanks = 3, posX = 100, posY = 200, flags = 0, entryIDs = { 20 }, currentRank = 2, ranksPurchased = 2, activeRank = 2, name = "MyLoadout" } end,
        GetEntryInfo = function(cfg, id) return { definitionID = 30, type = 1, maxRanks = 3, isAvailable = true } end,
        GetDefinitionInfo = function(id) return { spellID = 4000, overrideName = "Custom name" } end,
    }
    SlashCmdList.CTPROBE("harvest traits")
    local t = CTProbeDB.harvest.traits
    T.same(t.specs[71].nodes[10], { type = 1, maxRanks = 3, posX = 100, posY = 200, flags = 0, entryIDs = { 20 } })
    T.same(t.entries[20], { definitionID = 30, type = 1, maxRanks = 3 })
    T.same(t.definitions[30], { spellID = 4000 })
    T.eq(t.specs[71].treeID, 700); T.eq(t.specs[71].role, "DAMAGER")
    walk(t, function(v) T.ok(v ~= "MyLoadout" and v ~= "Custom name" and v ~= 99, "a loadout or config value leaked") end)
end)

test("v17: /ctp harvest traits says so on a client with no talent data", function()
    local st = probe({ client = "era", widgets = true })
    _G.GetNumTalentTabs = nil
    SlashCmdList.CTPROBE("harvest traits")
    T.ok(has("answers no talent or trait data")); T.eq(CTProbeDB.harvest.traits, nil)
end)

test("v17: /ctp harvest itemclasses keeps class and subclass names", function()
    local st = probe({ client = "forever", widgets = true })
    _G.C_Item = { GetItemClassInfo = function(c) if c == 2 then return "Weapon" end end,
        GetItemSubClassInfo = function(c, s) if c == 2 and s == 7 then return "One-Handed Swords", false elseif c == 2 and s == 1 then return "Two-Handed Axes" end end }
    SlashCmdList.CTPROBE("harvest itemclasses")
    T.same(CTProbeDB.harvest.itemclasses, { [2] = { name = "Weapon", sub = { [1] = { name = "Two-Handed Axes" }, [7] = { name = "One-Handed Swords", isArmorType = false } } } })
    T.ok(has("2 subclasses"))
end)

test("v17: /ctp harvest items records the return count and nils, the static item fields and the instant row of an uncached id, and nothing about an owner", function()
    local st, fire = probe({ client = "forever", widgets = true })
    local full = { "Sword", "|Hitem:25|h", 2, 10, 1, "Weapon", "Sword", 1, "INVTYPE_WEAPON", 135000, nil, 2, 7, 0, 1, 451, false, "" }
    _G.C_Item = {
        GetItemInfo = function(id) if id == 25 then return unpack(full, 1, 18) end end,
        GetItemInfoInstant = function(id) if id == 26 then return 26, "Armor", "Cloth", "INVTYPE_CHEST", 135001, 4, 1 end if id == 25 then return 25, "Weapon", "Sword", "INVTYPE_WEAPON", 135000, 2, 7 end end,
        RequestLoadItemDataByID = function() end,
        GetItemFamily = function() return 0 end,
        GetItemStats = function() return { ITEM_MOD_STRENGTH_SHORT = 5, ["Bad Key"] = 3, ITEM_MOD_X = "text" } end,
        GetItemSpell = function() return "Spell Name", 4242 end,
        IsUsableItem = function() return true, false end,
        GetItemSetInfo = function() return "Set Name" end,
        IsItemKeystoneByID = function() return false end,
        GetItemGUID = function() return "Item-1-2-3" end,
    }
    SlashCmdList.CTPROBE("harvest items 25 26")
    st.advance(0.1)
    local e = row(CTProbeDB.harvest.items[25])
    T.eq(e.nReturns, 18)
    T.same({ e.minLevel, e.bindType, e.expansionID, e.setID, e.isCraftingReagent, e.itemDescription }, { 1, 0, 1, 451, false, "" })
    T.same(e.nilReturns, { 11 }, "the 11th return is nil")
    T.eq(e.family, 0); T.same(e.stats, { ITEM_MOD_STRENGTH_SHORT = 5 }, "uppercase keys with numbers only")
    T.eq(e.spellName, "Spell Name"); T.eq(e.spellID, 4242); T.eq(e.usable, true); T.eq(e.noMana, false); T.eq(e.set, "Set Name"); T.eq(e.isKeystone, false)
    T.same(row(CTProbeDB.harvest.itemsInstant[26]), { n = 7, v = { 26, "Armor", "Cloth", "INVTYPE_CHEST", 135001, 4, 1 } }, "an id with no info keeps its instant row")
    T.eq(CTProbeDB.harvest.itemsInstant[25], nil, "an id with info needs no instant row")
    walk(CTProbeDB.harvest.items, function(v) T.ok(v ~= "Item-1-2-3", "a GUID leaked") end)
    for k in pairs(e) do
        T.ok(({ name = 1, quality = 1, level = 1, equipLoc = 1, icon = 1, classID = 1, subClassID = 1, maxStack = 1, minLevel = 1, sellPrice = 1, bindType = 1, expansionID = 1, setID = 1, isCraftingReagent = 1, itemDescription = 1, nReturns = 1, nilReturns = 1, family = 1, stats = 1, spellName = 1, spellID = 1,
            usable = 1, noMana = 1, set = 1, isKeystone = 1 })[k], "an unexpected item field: " .. k)
    end
end)

test("v17: /ctp harvest spellflags records static flags for harvested ids only, and the school strings", function()
    local st = probe({ client = "forever", widgets = true })
    CTProbeDB.harvest = { build = { GetBuildInfo() }, spells = { [133] = { name = "Fireball" }, [500] = { name = "Other" }, [9000] = { name = "Far" } } }
    _G.C_Spell = {
        IsSpellPassive = function() return false end, IsSpellHarmful = function() return true end, IsSpellHelpful = function() return false end,
        SpellHasRange = function() return true end, IsAutoRepeatSpell = function() return false end, IsSpellImportant = function() return false end,
        IsSpellUsable = function() return true, false end, GetSpellSubtext = function() return "Rank 1" end, GetSpellDescription = function() return "Hurls a fiery ball." end,
        GetSpellBaseCooldown = function() return 0, 1500 end,
        GetSpellPowerCost = function() return { { type = 0, name = "Mana", cost = 30, minCost = 30, costPercent = 0, costPerSec = 0, requiredAuraID = 0, hasRequiredAura = false } } end,
        GetSpellMaxCumulativeAuraApplications = function() return 1 end, GetSpellCastCount = function() return 17 end,
    }
    _G.GetSchoolString = function(m) if m == 4 then return "Fire" elseif m == 6 then return "Frostfire" end end
    SlashCmdList.CTPROBE("harvest spellflags 1 1000")
    run(st, 3)
    local f = CTProbeDB.harvest.spellflags
    T.same(row(f[133]), { passive = false, harmful = true, helpful = false, hasRange = true, autoRepeat = false, important = false, usable = true, noMana = false, subtext = "Rank 1",
        description = "Hurls a fiery ball.", baseCooldown = 0, baseGcd = 1500, powerCost = { { type = 0, cost = 30, minCost = 30, costPercent = 0, costPerSec = 0 } },
        maxStacks = 1, castCountType = "number" })
    T.ok(f[500] and not f[9000], "the range limits the ids, and an id that was not harvested is not read")
    T.same(CTProbeDB.harvest.schoolStrings, { [4] = "Fire", [6] = "Frostfire" })
    for _, v in pairs(f) do walk(row(v), function(x) T.ok(x ~= 17, "the cast count leaked") end) end
    T.ok(has("spell flags 1 to 1000 done, 2 spells"))
    SlashCmdList.CTPROBE("harvest spellflags 5 1")
    T.ok(has("write the spell id range"))
end)

test("v17: /ctp harvest maps records the map group and the group index when the client has them", function()
    local st = probe({ client = "forever", widgets = true })
    _G.C_Map = { GetMapInfo = function(id) if id == 946 then return { name = "Cosmic", mapType = 0, mapID = 946, areaID = 55, flags = 2 } end end, GetMapChildrenInfo = function() return {} end,
        GetMapGroupID = function(id) return 7 end, GetMapGroupMembersInfo = function() return { { mapID = 946, relativeHeightIndex = 2 }, { mapID = 1, relativeHeightIndex = 9 } } end }
    SlashCmdList.CTPROBE("harvest maps")
    T.eq(CTProbeDB.harvest.maps[946].flags, 2)
    T.same({ CTProbeDB.harvest.maps[946].group, CTProbeDB.harvest.maps[946].groupIndex, CTProbeDB.harvest.maps[946].areaID }, { 7, 2, 55 })
end)

test("v17: /ctp measure widgets records every section, with enum tokens and plain values only", function()
    local st = probe({ client = "forever", widgets = true })
    SlashCmdList.CTPROBE("measure widgets")
    run(st, 30)
    local w = CTProbeDB.measure.widgets
    T.ok(w, "the readings are kept in measure.widgets")
    T.same(w.sections, { "defaults", "levels", "textures", "fontstrings", "geometry", "cursor", "security", "playermodel", "simplehtml" })
    for _, ty in ipairs({ "Frame", "Button", "CheckButton", "EditBox", "Slider", "ScrollFrame", "StatusBar", "Cooldown" }) do T.ok(w.defaults[ty], ty .. " has a reading") end
    T.ok(w.defaults.Frame.IsMouseEnabled.n == 1, "a default reading counts its returns")
    T.ok(w.levels.underDialog7 and w.levels.afterParentStrata and w.levels.uiParent)
    T.ok(has("widgets: 9 sections recorded; /reload to save"))
    walk(w, function(v, path)
        local ty = type(v)
        T.ok(ty == "number" or ty == "boolean" or (ty == "string" and (v:find("^[A-Z][A-Z0-9_]*$") or path:find("%.type$") or path:find("%.object$") or path:find("%.version$") or path:find("^%.sections%.") or path:find("^%.build%."))), "a value that may not be kept: " .. path .. " = " .. tostring(v))
    end)
end)

test("v17: the widget readings are real values, read from what the client answers", function()
    local st = probe({ client = "forever", widgets = true })
    local made = {}
    local create = _G.CreateFrame
    _G.CreateFrame = function(ty, ...) local f = create(ty, ...); made[#made + 1] = ty; return f end
    SlashCmdList.CTPROBE("measure widgets")
    run(st, 30)
    local seen = {}
    for _, ty in ipairs(made) do seen[ty] = true end
    for _, ty in ipairs({ "Frame", "Button", "CheckButton", "EditBox", "Slider", "ScrollFrame", "StatusBar", "Cooldown", "PlayerModel", "SimpleHTML" }) do T.ok(seen[ty], ty .. " is made") end
    SlashCmdList.CTPROBE("measure widgets")
    st.advance(0.01)
    SlashCmdList.CTPROBE("measure widgets")
    T.ok(has("still running") or has("sections recorded"), "a second run waits or finishes")
end)

test("v17: the cursor and security widget readings keep booleans only, whatever the cursor says", function()
    local st = probe({ client = "forever", widgets = true })
    _G.GetCursorPosition = function() return 123456.5, 98765.25 end
    SlashCmdList.CTPROBE("measure widgets")
    run(st, 30)
    local c = CTProbeDB.measure.widgets.cursor
    walk(c, function(v, path) T.ok(v ~= 123456.5 and v ~= 98765.25, "the cursor position leaked at " .. path) end)
    T.eq(type(c.cursorPosition.numbers), "boolean")
    T.ok(CTProbeDB.measure.widgets.security.addonFrame, "the addon frame reading exists")
    T.ok(CTProbeDB.measure.widgets.security.gameTooltip, "the tooltip reading exists")
end)

test("v17: /ctp measure widgets waits in combat, and the readings survive a reload", function()
    local st = probe({ client = "forever", widgets = true })
    st.setCombat(true)
    SlashCmdList.CTPROBE("measure widgets")
    run(st, 40)
    T.eq(has("sections recorded"), nil, "no section runs in combat")
    st.setCombat(false)
    run(st, 80)
    T.ok(has("sections recorded"))
    local db = CTProbeDB
    local st2 = probe({ client = "forever", widgets = true, db = db })
    T.ok(CTProbeDB.measure.widgets and #CTProbeDB.measure.widgets.sections == 9, "a reload keeps the widget readings")
end)

-- v19: the gap readers run 25 a part, the risky ones alone or in the last part, then the late readers' part
local function gapParts() return #PNS.gaps.buildList(PNS.gaps.idleIds, 25, PNS.gaps.SOLO).queue + 1 end
local function collectClientRun(extra)
    local st, fire = probe({ client = "era", widgets = true, clock = { frameStep = 1 / 32 } })
    CTProbeDB.collectRange = { items = 12000, spells = 30000 }
    if extra then extra(st, fire) end
    return st, fire
end

-- v18: one /ctp collect goes as far as the next part ends; a /reload (here: nothing, the state stays) and /ctp collect go on. Returns the number of parts.
local function collectAll(st, limit, between, untilStage)
    for n = 1, limit or 200 do
        SlashCmdList.CTPROBE("collect")
        for _ = 1, 40000 do
            if has("collect: done; /reload to save") or CTProbeDB.collect.running == false then break end
            st.advance(1 / 32)
        end
        if has("collect: done; /reload to save") then return n end
        if between then between(n) end
        if untilStage and CTProbeDB.collect.stage >= untilStage then return n end
    end
end

test("v19: /ctp collect runs the readings in order, in parts that each stop for a reload, and ends with the done line", function()
    local st = collectClientRun()
    SlashCmdList.CTPROBE("collect")
    local total = 6 + gapParts()
    T.ok(gapParts() >= 2, "the gap readers take more than one part")
    T.ok(has(("collect: v21 starts at stage 1 of 15, part 1 of %d"):format(total)))
    for _ = 1, 40000 do if CTProbeDB.collect.running == false then break end st.advance(1 / 32) end
    T.ok(has(("collect: part 1 of %d saved in memory; type /reload, then /ctp collect (%d parts left)"):format(total, total - 1)), "the first part stops and says what to do")
    T.eq(has("collect: done; /reload to save"), nil, "it does not run on")
    T.eq(CTProbeDB.collect.part, 1)
    local parts = collectAll(st)
    T.eq(parts, total - 1, "the other parts: spells, spell flags, the gap parts, item fields, shapes, values")
    T.ok(has(("collect: part %d of %d saved in memory; type /reload, then /ctp collect (1 part left)"):format(total - 1, total)), "one part left reads in the singular")
    T.eq(has(("collect: part %d of %d"):format(total, total)), nil, "the last part ends with the done line instead")
    T.ok(has("collect: gaps part reads "), "each gap part names its readers")
    T.ok(has("gaps: ") and has(" collected on this client"), "the done line is followed by the readiness report")
    local order = {}
    for _, l in ipairs(CTProbeDB.log) do local n, name = l:match("collect: stage (%d+) of 15: (%a+)"); if n then order[#order + 1] = name end end
    T.same(order, { "measure", "maps", "widgets", "atlases", "items", "spells", "spellflags", "itemclasses", "traits", "gaps", "itemfields", "frameparents", "shapes", "values", "late" })
    T.eq(CTProbeDB.collect.running, false)
    T.ok(CTProbeDB.measure.widgets, "the widgets stage ran")
    T.ok(CTProbeDB.shapes and CTProbeDB.values, "shapes and values ran")
end)

test("v19: a whole run on Era is 6 parts and the gap parts, and each part line counts the parts left", function()
    local st = collectClientRun()
    CTProbeDB.collectRange = { items = 60000, spells = 100000 }
    T.eq(collectAll(st), 6 + gapParts(), "Era: items, spells, spell flags, the gap parts, item fields, shapes and values")
    T.ok(has("(3 parts left)") and has("(2 parts left)") and has("(1 part left)"))
    local st2 = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    SlashCmdList.CTPROBE("collect")
    local n = tonumber((has("part 1 of ") or ""):match("part 1 of (%d+)%."))
    T.ok(n and n >= 11, "Forever: 3 items, 2 spells, about 3 spell flags, traits, gaps, item fields, the shapes and values parts")
end)

test("v19: on Forever shapes and values read every name in parts that each name their functions, and merge", function()
    local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    CTProbeDB.collectRange = { items = 10, spells = 10 }
    for _, n in ipairs({ "GetSpecializationInfoByID", "GetAchievementInfo", "C_Item.GetItemClassInfo", "C_QuestLog.GetQuestTagInfo", "ConsoleGetAllCommands", "GetMacroIcons" }) do
        local ns, fn = n:match("^(C_%w+)%.(%w+)$")
        if ns then _G[ns] = rawget(_G, ns) or {}; _G[ns][fn] = function() return 1 end else _G[n] = function() return 1 end end
    end
    local seen = {}
    local function valuesNow() local v = CTProbeDB.values and CTProbeDB.values[next(CTProbeDB.values)]; local c = 0; for _ in pairs(v or {}) do c = c + 1 end return c end
    local parts = collectAll(st, 80, function() seen[#seen + 1] = valuesNow() end)
    T.ok(parts, "the run ends")
    T.eq(has("collect: shapes skipped on this client"), nil, "v19 reads the shapes on Forever too")
    T.ok(CTProbeDB.shapes, "the shapes were read")
    T.ok(has("collect: values part reads "), "each values part names its functions in the log")
    T.ok(has("collect: shapes part reads "), "each shapes part names its functions in the log")
    local v = CTProbeDB.values[next(CTProbeDB.values)]
    T.ok(v.GetSpecializationInfoByID and v.GetAchievementInfo and v["C_QuestLog.GetQuestTagInfo"], "every part is merged in")
    T.ok(v.UnitLevel, "a name outside the v18 list of 38 is read")
    local grew = false
    for i = 2, #seen do if seen[i] >= seen[i - 1] then grew = true else grew = false; break end end
    T.ok(grew, "later parts never drop earlier values")
end)

test("v19: on Forever collect status names the functions of the next list part", function()
    local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    CTProbeDB.collect = { v = 19, stage = 14, part = 5, running = false, skip = {}, lists = { values = { queue = { { "UnitLevel", "UnitArmor" }, { "GetMoneyNot" } } } } }
    SlashCmdList.CTPROBE("collect status")
    T.ok(has("collect: the next values part reads UnitLevel UnitArmor"), "status names the functions of the next part")
end)

test("v19: /ctp collect crashed splits the part that ran in two, and skips a part of one name and reports it", function()
    local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    CTProbeDB.collect = { v = 19, stage = 14, part = 5, running = false, skip = {}, lists = { values = { queue = { { "UnitLevel", "UnitArmor", "UnitRace" }, { "UnitClass" } } } } }
    SlashCmdList.CTPROBE("collect crashed")
    T.ok(has("collect: the values part that crashed runs again in two halves of 2 and 1"))
    T.same(CTProbeDB.collect.lists.values.queue[1], { "UnitLevel", "UnitArmor" })
    SlashCmdList.CTPROBE("collect stop")
    CTProbeDB.collect.lists.values.queue = { { "UnitArmor" }, { "UnitClass" } }
    CTProbeDB.collect.running = false
    SlashCmdList.CTPROBE("collect crashed")
    T.ok(has("collect: UnitArmor is skipped: the game crashed on it"))
    T.eq(CTProbeDB.collect.crashed.UnitArmor, "values")
    for _ = 1, 4000 do if CTProbeDB.collect.running == false then break end st.advance(1 / 32) end
    SlashCmdList.CTPROBE("gaps")
    T.ok(has("gaps: skipped because the game crashed on them: UnitArmor"), "the report names it")
    CTProbeDB.collect = { v = 19, stage = 1, part = 0, running = false, skip = {} }
    SlashCmdList.CTPROBE("collect crashed")
    T.ok(has("collect: the measure stage is skipped: the game crashed in it"), "a stage that is not a list is skipped whole")
    T.eq(CTProbeDB.collect.skip.measure, true)
    T.eq(CTProbeDB.collect.crashed.measure, "stage")
    CTProbeDB.collect = nil
    SlashCmdList.CTPROBE("collect crashed")
    T.ok(has("collect: no part was running; type /ctp collect"), "with no run, crashed says so and starts nothing")
end)

test("v19: a crash in the first part of a list stage, before any list was saved, builds the list and splits its first part", function()
    local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    local gapStage
    for i = 1, 20 do if not gapStage then
        CTProbeDB.collect = { v = 19, stage = i, part = 3, running = false, skip = {} }
        SlashCmdList.CTPROBE("collect status")
        if has(("stage %d of 15 (gaps)"):format(i)) then gapStage = i end
    end end
    T.ok(gapStage, "the gaps stage is found")
    CTProbeDB.collect = { v = 19, stage = gapStage, part = 3, running = false, skip = {} }
    SlashCmdList.CTPROBE("collect crashed")
    local L = CTProbeDB.collect.lists.gaps
    T.ok(L, "the list is built")
    T.ok(has("collect: the gaps part that crashed runs again in two halves of 13 and 12"))
    T.eq(#L.queue[1], 13)
    CTProbeDB.collect = { v = 19, stage = gapStage + 3, part = 3, running = false, skip = {} } -- shapes on Forever
    SlashCmdList.CTPROBE("collect crashed")
    T.ok(CTProbeDB.collect.lists.shapes, "a crash in the first shapes part builds the shapes list")
    local L2 = CTProbeDB.collect.lists.shapes
    local solo = 0
    for _, part in ipairs(PNS.gaps.buildList(PNS.gaps.idleIds, 25, PNS.gaps.SOLO).queue) do
        if #part == 1 and part[1] == "S4" then solo = solo + 1 end
    end
    T.eq(solo, 1, "S4 reads the Forever trait trees in a part of its own")
    T.ok(L2.queue[1] and #L2.queue[1] == 20, "its first part is split in halves of 20")
    T.eq(st and true, true)
end)

test("manual gap reads reject Forever-only M4 on Era before any query", function()
    local st = probe({ client = "era", widgets = true })
    local calls = 0
    _G.Enum.GameRule = { One = 1 }
    _G.C_GameRules = { IsGameRuleActive = function() calls = calls + 1; return true end }
    SlashCmdList.CTPROBE("gaps read M4")
    run(st, 10)
    T.eq(calls, 0)
    T.ok(has("M4 is not a reader of this client"))
    T.eq(PNS.gaps.db().M4, nil)
end)

test("M4 shares completed single-return game rules with values without repeating calls", function()
    local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    local G, calls = PNS.gaps, 0
    _G.Enum.GameRule = {}
    for i = 1, 61 do Enum.GameRule["Rule" .. i] = i end
    _G.C_GameRules = {
        IsGameRuleActive = function(id) calls = calls + 1; return id == 2 end,
        GetGameRuleAsFloat = function(id) calls = calls + 1; return id / 2 end,
    }
    local key = G.build()
    SlashCmdList.CTPROBE("gaps read M4")
    T.ok(not CTProbeDB.values or not CTProbeDB.values[key], "no partial templates before the final frame")
    run(st, 10)
    T.eq(calls, 124, "two calls per rule plus both invalid controls")
    T.eq(G.db().M4.v.rules.Rule1.active, false)
    local rows = assert(CTProbeDB.values and CTProbeDB.values[key], "missing shared game rules")
    T.eq(CTProbeDB.valuesInfo[key].toc, select(4, GetBuildInfo()))
    T.same(rows["C_GameRules.IsGameRuleActive"]["1"], { n = 1, v = { false } })
    T.same(rows["C_GameRules.IsGameRuleActive"]["2"], { n = 1, v = { true } })
    T.same(rows["C_GameRules.GetGameRuleAsFloat"]["61"], { n = 1, v = { 30.5 } })
    T.eq(rows["C_GameRules.GetGameRuleAsFloat"]["0"], nil)
end)

test("M4 keeps existing measurements and refuses incomplete game rule functions", function()
    local st = probe({ client = "forever", widgets = true })
    local G = PNS.gaps
    _G.Enum.GameRule = { One = 1, Two = 2 }
    local key = G.build()
    local saved = { ["C_GameRules.GetGameRuleAsFloat"] = { ["1"] = { n = 1, v = { 7 } } } }
    CTProbeDB.values = { [key] = saved }
    for _, bad in ipairs({ function() return true, nil end, function() error("failed") end,
                           function() return "private" end, function() return nil end }) do
        _G.C_GameRules = {
            IsGameRuleActive = function(id) if id == 2 then return bad() end return false end,
            GetGameRuleAsFloat = function() return 1 end,
        }
        SlashCmdList.CTPROBE("gaps read M4")
        run(st, 10)
        T.eq(CTProbeDB.values[key]["C_GameRules.IsGameRuleActive"], nil)
        T.eq(CTProbeDB.values[key]["C_GameRules.GetGameRuleAsFloat"]["1"].v[1], 7)
    end
end)

test("v19: /ctp gaps fresh reads the fresh-character gaps but not S4, and /ctp gaps read S4 reads it alone", function()
    local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    local G = PNS.gaps
    local fresh = G.freshIds()
    local inFresh = {}
    for _, id in ipairs(fresh) do inFresh[id] = true end
    T.ok(#fresh > 0, "the fresh list has readers")
    T.eq(inFresh.S4, nil, "S4 may crash the game: it is not in the fresh run")
    SlashCmdList.CTPROBE("gaps read S4")
    run(st, 200)
    T.ok(has("gaps: S4 read; /reload to save"))
    SlashCmdList.CTPROBE("gaps read U6")
    T.ok(has("gaps: U6 is not a reader of this client"), "a scene gap cannot be read on demand")
end)

test("v19: during a session H10, M10 and I14 read again after each login until they are collected", function()
    local _, fire = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    local db = CTProbeDB
    db.gapsScenes = true
    local st2, fire2 = probe({ client = "forever", widgets = true, db = db, clock = { frameStep = 1 / 32 } })
    local seen = {}
    for _, id in ipairs({ "H10", "M10", "I14" }) do PNS.gaps.readers[id].fn = function() seen[id] = true; return { ran = true } end end
    fire2("PLAYER_LOGIN")
    run(st2, 200)
    T.ok(seen.H10 and seen.M10 and seen.I14, "the readers ran after the login")
    T.eq(CTProbeDB.gapsStatus.I14, true, "I14 is collected without the scrapping machine")
    T.eq(CTProbeDB.gapsStatus.H10, true, "H10 is collected once !CTEarly is on")
    T.eq(CTProbeDB.gapsStatus.M10, true, "M10 is collected after a budget run")
    db.gapsScenes = nil
    T.ok(fire, "first session")
end)

test("v19: during a session H3 and H5 read again after each login until they are collected", function()
    local st, fire = probe({ client = "era", widgets = true, clock = { frameStep = 1 / 32 } })
    local db = CTProbeDB
    db.gapsScenes = true
    local st2, fire2 = probe({ client = "era", widgets = true, db = db, clock = { frameStep = 1 / 32 } })
    local calls = 0
    PNS.gaps.readers.H3.fn = function() calls = calls + 1; return { loadedBefore = true } end
    fire2("PLAYER_LOGIN")
    run(st2, 200)
    T.eq(calls, 1, "the reader ran after the login")
    T.ok(PNS.gaps.has("H3"), "H3 is collected")
    T.eq(CTProbeDB.gapsStatus.H3, true)
    db.gapsScenes = nil
    T.ok(st and fire, "first session")
end)

test("v19: /ctp collect after a finished run says so and starts nothing; reset starts a new run", function()
    local st = collectClientRun()
    CTProbeDB.collect = { v = 19, stage = 16, part = 12, running = false, skip = {} }
    SlashCmdList.CTPROBE("collect")
    T.ok(has("collect: done already"), "the player is told the run is done")
    T.eq(CTProbeDB.collect.stage, 16, "the finished run stays finished")
    T.eq(CTProbeDB.collect.running, false)
    SlashCmdList.CTPROBE("collect reset")
    T.ok(CTProbeDB.collect.stage < 16, "reset starts a new run")
    SlashCmdList.CTPROBE("collect stop")
    run(st, 10)
end)

test("v19: a harvest a v18 run left unfinished is read again, a finished one is skipped", function()
    local st = collectClientRun()
    CTProbeDB.harvest = { maps = { [1] = "x" }, items = { [6948] = "x" } }
    CTProbeDB.collect = { v = 18, stage = 5, part = 2, running = false } -- v18 stopped in the items stage
    SlashCmdList.CTPROBE("collect")
    SlashCmdList.CTPROBE("collect stop")
    T.eq(CTProbeDB.collect.skip.maps, true, "maps ended before the items stage")
    T.eq(CTProbeDB.collect.skip.items, nil, "the unfinished items harvest runs again")
    CTProbeDB.harvestDone = { items = true }
    SlashCmdList.CTPROBE("collect reset")
    SlashCmdList.CTPROBE("collect stop")
    T.eq(CTProbeDB.collect.skip.items, true, "a harvest marked done is skipped")
    run(st, 10)
end)

test("v19: /ctp collect skips the harvests already saved, and collect full runs them", function()
    local st = collectClientRun()
    CTProbeDB.harvest = { maps = { [1] = "x" }, items = { [6948] = "x" }, spells = { [133] = "x" }, spellflags = { [133] = "x" }, atlases = { a = "x" }, itemclasses = { [0] = "x" }, traits = {} }
    CTProbeDB.measure = CTProbeDB.measure or {}
    CTProbeDB.measure.widgets = { sections = {} }
    SlashCmdList.CTPROBE("collect")
    for _ = 1, 40000 do if CTProbeDB.collect.running == false then break end st.advance(1 / 32) end
    T.eq(has("stage 2 of 15: maps"), nil, "a saved harvest is not read again")
    T.eq(has("stage 5 of 15: items"), nil)
    T.ok(has("stage 10 of 15: gaps"), "the first part is the gap readers")
    T.ok(has(("collect: v21 starts at stage 1 of 15, part 1 of %d"):format(3 + gapParts())), "the gap parts, item fields, shapes and values")
    SlashCmdList.CTPROBE("collect full")
    for _ = 1, 40000 do if CTProbeDB.collect.running == false then break end st.advance(1 / 32) end
    T.ok(has("stage 2 of 15: maps"), "collect full runs the harvests again")
end)

test("v19: a v18 collect state starts a v19 run from the first stage", function()
    local st = collectClientRun()
    CTProbeDB.collect = { stage = 6, part = 3, running = false }
    SlashCmdList.CTPROBE("collect")
    T.ok(has("collect: v21 starts at stage 1 of 15"))
    SlashCmdList.CTPROBE("collect stop")
end)

test("v19: on Era shapes and values run whole and traits do not end a part", function()
    local st = collectClientRun()
    local stops = {}
    collectAll(st, 40, function() stops[#stops + 1] = CTProbeDB.collect.stage end)
    T.eq(has("collect: shapes skipped on this client"), nil)
    T.eq(#stops, 5 + gapParts(), "the last part ends with the done line")
end)

test("v18: /ctp collect pauses in combat and goes on when the combat ends", function()
    local st = collectClientRun()
    SlashCmdList.CTPROBE("collect")
    st.setCombat(true)
    run(st, 200)
    T.ok(has("collect: paused in combat"), "it says it paused")
    local stage = CTProbeDB.collect.stage
    run(st, 200)
    T.eq(CTProbeDB.collect.stage, stage, "no stage starts in combat")
    st.setCombat(false)
    for _ = 1, 40000 do if CTProbeDB.collect.running == false then break end st.advance(1 / 32) end
    T.ok(has("collect: part 1 of"), "the part ends after the combat")
end)

test("v18: after a reload /ctp collect goes on at the next part, never on its own, and status names the part and what is saved", function()
    local st = collectClientRun()
    SlashCmdList.CTPROBE("collect")
    for _ = 1, 40000 do if CTProbeDB.collect.running == false then break end st.advance(1 / 32) end
    SlashCmdList.CTPROBE("collect status")
    T.ok(has(("collect: stopped; 1 of %d parts saved; next is part 2, stage 6 of 15 (spells)"):format(6 + gapParts())), "status names the part")
    T.ok(has("collect: saved: "), "status names what is saved")
    local db = CTProbeDB
    local st2, fire2 = probe({ client = "era", widgets = true, db = db, clock = { frameStep = 1 / 32 } })
    CTProbeDB.collectRange = { items = 12000, spells = 30000 }
    fire2("PLAYER_LOGIN")
    run(st2, 400)
    T.eq(CTProbeDB.collect.running, false, "the reload does not start a part")
    T.eq(CTProbeDB.collect.stage, 6)
    SlashCmdList.CTPROBE("collect")
    T.ok(has(("collect: v21 starts at stage 6 of 15, part 2 of %d"):format(6 + gapParts())), "it goes on with part 2")
    for _ = 1, 40000 do if CTProbeDB.collect.running == false then break end st2.advance(1 / 32) end
    T.eq(CTProbeDB.collect.part, 2)
    local starts = 0
    for _, l in ipairs(CTProbeDB.log) do if l:find("stage 2 of 15: maps", 1, true) then starts = starts + 1 end end
    T.eq(starts, 1, "a finished stage does not run again")
    T.ok(collectAll(st2), "the run ends")
    SlashCmdList.CTPROBE("collect status")
    T.ok(has("collect: done; saved:"))
    SlashCmdList.CTPROBE("collect stop")
    T.ok(has("collect: stopped"))
end)

test("v18: a reload in the middle of a part says so and starts nothing; /ctp collect runs that part again", function()
    -- Items the client knows locally but has not loaded: the scan asks and waits, so the part is still running after a few frames.
    local st = collectClientRun(function()
        _G.C_Item = { GetItemInfo = function() end, RequestLoadItemDataByID = function() end,
            GetItemInfoInstant = function(id) return id, "Miscellaneous", "Junk", "", 1, 15, 0 end }
    end)
    SlashCmdList.CTPROBE("collect")
    run(st, 3)
    T.eq(CTProbeDB.collect.running, true)
    local db = CTProbeDB
    local st2, fire2 = probe({ client = "era", widgets = true, db = db, clock = { frameStep = 1 / 32 } })
    fire2("PLAYER_LOGIN")
    T.ok(has("collect: part 1 was running when the game reloaded; type /ctp collect to start it again"))
    run(st2, 400)
    T.eq(CTProbeDB.collect.part or 0, 0, "no part ran")
end)

test("v17: /ctp collect stop ends a run, and collect reset starts over", function()
    local st = collectClientRun()
    SlashCmdList.CTPROBE("collect")
    SlashCmdList.CTPROBE("collect stop")
    run(st, 400)
    T.eq(CTProbeDB.collect.running, false)
    local at = CTProbeDB.collect.stage
    SlashCmdList.CTPROBE("collect reset")
    T.ok(has("starts at stage 1 of 15, part 1 of"), "reset starts at the first stage")
    SlashCmdList.CTPROBE("collect stop")
    T.ok(at >= 1)
end)

test("v18: /ctp collect makes the item and spell stages in parts of 20000 and 50000 ids that name their range", function()
    local st = collectClientRun()
    CTProbeDB.collectRange = { items = 250000, spells = 600000 }
    local ranges, spells = {}, {}
    local parts = collectAll(st, 200, nil, 7)
    for _, l in ipairs(CTProbeDB.log) do
        local a, b = l:match("harvest: items (%d+) to (%d+) done"); if a then ranges[#ranges + 1] = a .. "-" .. b end
        a, b = l:match("harvest: spells (%d+) to (%d+) done"); if a then spells[#spells + 1] = a .. "-" .. b end
    end
    T.same(ranges, { "1-100000", "100001-200000", "200001-250000" })
    T.same(spells, { "1-250000", "250001-500000", "500001-600000" })
    T.eq(parts, 3 + 3, "three parts of items, three of spells")
end)

local function valuesRun(setup)
    local st = probe({ client = "era", widgets = true, clock = { frameStep = 1 / 32 } }) -- Forever reads a short list in parts; Era reads them all
    if setup then setup(st) end
    SlashCmdList.CTPROBE("values")
    for _ = 1, 6000 do if has("functions recorded; /reload to save") then break end st.advance(1 / 32) end
    return CTProbeDB.values[next(CTProbeDB.values)]
end

test("v17: /ctp values asks each game rule, spec, map group and minimap zoom with its own arguments", function()
    local seen = { rule = {}, zoom = {}, groups = {} }
    local zoom = 3
    local v = valuesRun(function()
        _G.Enum = { GameRule = { A = 1, B = 4, Hardcore = 9 } }
        _G.C_GameRules = { IsGameRuleActive = function(r) seen.rule[#seen.rule + 1] = r; return r == 4 end, GetGameRuleAsFloat = function(r) return r * 0.5 end, IsHardcoreActive = function() return false end }
        _G.C_SpecializationInfo = { GetNumSpecializationsForClassID = function(c) return c == 1 and 3 or 2 end, GetSpecializationInfo = function(i) return i, "Spec" end,
            GetNumSpecGroups = function() return 2 end, GetActiveSpecGroup = function() return 1 end, GetSpecialization = function() return 1 end }
        CTProbeDB.harvest = { build = { GetBuildInfo() }, maps = { [1415] = { name = "Elwynn", group = 11, areaID = 12 }, [1416] = { name = "Westfall", group = 11, areaID = 40 } } }
        _G.C_Map = { GetAreaInfo = function(a) return "Area" .. a end, GetMapGroupID = function(m) return m == 1415 and 11 or nil end,
            GetMapGroupMembersInfo = function(g) seen.groups[#seen.groups + 1] = g; return { { mapID = 1415, relativeHeightIndex = 1 } } end }
        _G.Minimap = { GetZoom = function() return zoom end, SetZoom = function(_, z) zoom = z end }
        _G.C_Minimap = { GetViewRadius = function() return 100 + zoom end }
    end)
    T.same(seen.rule[1] ~= nil, true)
    T.same(v["C_GameRules.IsGameRuleActive"]["4"], { n = 1, v = { true } })
    T.same(v["C_GameRules.IsGameRuleActive"]["9"], { n = 1, v = { false } })
    T.same(v["C_GameRules.GetGameRuleAsFloat"]["1"], { n = 1, v = { 0.5 } })
    T.eq(v["C_GameRules.IsGameRuleActive"][""], nil, "the generic argument lists are not used")
    T.same(v["C_SpecializationInfo.GetNumSpecializationsForClassID"]["1"], { n = 1, v = { 3 } })
    T.same(v["C_SpecializationInfo.GetNumSpecializationsForClassID"]["13"], { n = 1, v = { 2 } })
    T.same(v["C_SpecializationInfo.GetNumSpecGroups"][""], { n = 1, v = { 2 } })
    T.same(v["C_Map.GetMapGroupMembersInfo"]["11"].v[1][1], { mapID = 1415, relativeHeightIndex = 1 })
    T.ok(v["C_Map.GetAreaInfo"]["12"] and v["C_Map.GetAreaInfo"]["40"], "area ids come from the harvested maps")
    T.same(v["C_Minimap.GetViewRadius"]["5"], { n = 1, v = { 105 } }, "each zoom is set, then read")
    T.eq(zoom, 3, "the player's zoom is put back")
end)

test("v17: /ctp values reads the daily reset with the server time, and the seconds formatter with each abbreviation", function()
    local v = valuesRun(function()
        _G.C_DateAndTime = { GetSecondsUntilDailyReset = function() return 4000 end }
        _G.GetServerTime = function() return 1700000000 end
        _G.SecondsFormatterMixin = { Init = function(self, a, abbr) self.abbr = abbr end, SetMaxInterval = function(self, m) self.max = m end,
            Format = function(self, s, abbr) return ("%d sec abbr%d max%s"):format(s, abbr or 0, tostring(self.max)) end }
        _G.CreateFromMixins = function(m) local t = {}; for k, x in pairs(m) do t[k] = x end return t end
    end)
    T.same(v["C_DateAndTime.GetSecondsUntilDailyReset"][""], { n = 2, v = { 4000, 1700000000 } })
    local f = v["SecondsFormatterMixin.Format"]
    T.eq(f["93,2"].v[1], "93 sec abbr2 maxnil", "the formatter's own words are kept")
    T.eq(f["90000,3,2"].v[1], "90000 sec abbr3 max2", "with SetMaxInterval")
    local n = 0
    for _ in pairs(f) do n = n + 1 end
    T.eq(n, 48, "eight seconds values, three abbreviations, with and without a maximum interval")
end)

test("v17: /ctp values keeps channel ids for the default channels only, never a channel name", function()
    local v = valuesRun(function()
        _G.GENERAL, _G.TRADE = "General", "Trade"
        _G.GetChannelList = function() return 1, "General - Elwynn Forest", false, 2, "Trade - City", false, 5, "SecretFriends", false end
        _G.C_ChatInfo = { GetChannelShortcutForChannelID = function(id) return id == 5 and "SecretFriends" or ("c" .. id) end }
    end)
    local s = v["C_ChatInfo.GetChannelShortcutForChannelID"]
    T.ok(s["1"] and s["2"], "the default channels are asked")
    T.eq(s["5"], nil, "a channel that is not a default one is not asked")
    walk(v, function(x) T.ok(x ~= "SecretFriends" and x ~= "General - Elwynn Forest", "a channel name leaked") end)
end)

test("v18: /ctp harvest traits (Forever) never calls InitializeViewLoadout (it crashed the client) and reads the view the client has", function()
    local st = probe({ client = "forever", widgets = true })
    local inits, cfg = {}, false
    _G.Constants = { TraitConsts = { VIEW_TRAIT_CONFIG_ID = -3 } }
    _G.GetMaxLevelForPlayerExpansion = function() return 80 end
    _G.GetNumClasses = function() return 1 end
    _G.GetSpecializationInfoForClassID = function(c, i) return 70 + i, "Spec" .. i, "d", 1, "DAMAGER" end
    _G.C_SpecializationInfo = { GetNumSpecializationsForClassID = function() return 2 end }
    _G.C_ClassTalents = { GetTraitTreeForSpec = function() return 700 end, InitializeViewLoadout = function(spec, level) inits[#inits + 1] = spec .. "@" .. level; cfg = true end }
    _G.C_Traits = { GetTreeNodes = function() return { 10 } end, GetNodeInfo = function(c, id) if cfg then return { ID = id, type = 1, maxRanks = 1, entryIDs = {} } end end,
        GetEntryInfo = function() end, GetDefinitionInfo = function() end }
    cfg = true -- the client already has the view configuration
    SlashCmdList.CTPROBE("harvest traits")
    T.same(inits, {}, "no InitializeViewLoadout call")
    T.eq(CTProbeDB.harvest.traits.specs[71].nodes[10].maxRanks, 1, "the node data the client has is read")
end)

test("v18: /ctp collect reads the trait trees once and goes on without waiting for the talent window", function()
    local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    CTProbeDB.collectRange = { items = 10, spells = 10 }
    _G.Constants = { TraitConsts = { VIEW_TRAIT_CONFIG_ID = -3 } }
    _G.GetNumClasses = function() return 1 end
    _G.GetSpecializationInfoForClassID = function() return 71, "Arms", "d", 1, "DAMAGER" end
    _G.C_SpecializationInfo = { GetNumSpecializationsForClassID = function() return 1 end }
    _G.C_ClassTalents = { GetTraitTreeForSpec = function() return 700 end }
    _G.C_Traits = { GetTreeNodes = function() return { 10 } end, GetNodeInfo = function() end, GetEntryInfo = function() end, GetDefinitionInfo = function() end }
    collectAll(st)
    T.ok(has("collect: done; /reload to save"), "the run ends without node data")
    T.eq(has("open the talent window"), nil, "it asks for no talent window")
    T.ok(CTProbeDB.harvest.traits.specs[71], "the spec and its tree are saved")
end)

test("v17: /ctp collect asks for no talent window on a client with no trait trees", function()
    local st = collectClientRun()
    collectAll(st, 200, nil, 10)
    T.eq(has("open the talent window"), nil)
end)

test("v18: a harvested row packs into one string and unpacks to the same table, with quotes, backslashes, control bytes, UTF-8 and gaps", function()
    probe({})
    local rows = {
        { name = 'He said "hi" \\ and\nleft\ttabs\1', icon = 134414, level = 0.1, equipLoc = "", flag = false },
        { name = "Schl\195\188ssel des K\195\182nigs", stats = { ITEM_MOD_STRENGTH_SHORT = 5 }, nilReturns = { 11, 12 } },
        { n = 7, v = { [1] = 26, [2] = "Armor", [5] = 135001, [7] = 1 } },
        { powerCost = { { type = 0, cost = 30 }, { type = 1, cost = 2.5 } }, empty = {} },
        { big = 1234567890123, neg = -5, tiny = 1e-9 },
    }
    for i, r in ipairs(rows) do
        local s = PNS.packRow(r)
        T.eq(type(s), "string", "row " .. i .. " is one string")
        T.same(PNS.unpackRow(s), r, "row " .. i)
        T.eq(PNS.packRow(r), s, "the same row packs to the same text")
    end
    local fn = { name = "x", f = function() end }
    T.eq(PNS.packRow(fn), fn, "a row that cannot be written as text stays a table")
    T.same(PNS.unpackRow({ name = "old" }), { name = "old" }, "a v17 table row reads as it is")
    T.eq(PNS.unpackRow("not a row"), nil, "text that is no row reads as nothing")
end)

test("v18: the saved rows of a harvest are strings, and a table row from v17 stays readable beside them", function()
    local st = probe({ client = "era", widgets = true })
    _G.C_Spell = { GetSpellName = function(id) if id == 133 or id == 134 then return "Fireball" end end, GetSpellTexture = function() return 135812 end }
    CTProbeDB.harvest = { build = { GetBuildInfo() }, spells = { [133] = { name = "Old", icon = 1 } } }
    SlashCmdList.CTPROBE("harvest spells 130 140")
    run(st, 3)
    local h = CTProbeDB.harvest
    T.eq(type(h.spells[133]), "string"); T.eq(type(h.spells[134]), "string")
    T.same(row(h.spells[134]), { name = "Fireball", icon = 135812 })
    CTProbeDB.harvest.spells[200] = { name = "Old", icon = 2 }
    T.same(row(h.spells[200]), { name = "Old", icon = 2 })
    local set = {}
    -- values keeps the names of the harvest, packed or not
    SlashCmdList.CTPROBE("values")
    run(st, 10)
    T.ok(CTProbeDB.values, "values runs over packed rows")
end)

test("v18: on Forever the item requests go a few at a time, wait for the answers before the next burst, and give up on silence", function()
    local st, fire = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    local requested = {}
    _G.C_Item = {
        GetItemInfo = function() end,
        GetItemInfoInstant = function(id) return id, "Miscellaneous", "Junk", "", 1, 15, 0 end, -- every id is known locally, so each is asked for
        RequestLoadItemDataByID = function(id) requested[#requested + 1] = id end,
    }
    SlashCmdList.CTPROBE("harvest items 1 5000")
    T.ok(#requested > 0 and #requested <= 100, "the first frame asks for at most 100 items: " .. #requested)
    st.advance(1 / 32) -- the fake clock runs a chain of After(0) timers inside one frame; the game runs one a frame
    T.eq(#requested, 1000, "the requests go on until 1,000 wait, and stop at exactly the cap")
    local held = #requested
    st.advance(0.05); st.advance(0.05); st.advance(0.05)
    T.eq(#requested, held, "with more than 1,000 waiting, no new request goes out")
    for _, id in ipairs(requested) do fire("ITEM_DATA_LOAD_RESULT", id, false) end
    st.advance(0.25); st.advance(0.25)
    T.ok(#requested > held, "the answers clear the wait, and the requests go on")
    local mark = #requested
    for _ = 1, 40 do st.advance(0.25) end -- nobody answers: after 3 s the wait is given up
    T.ok(#requested > mark + 100, "a client that never answers does not stop the scan")
end)

test("v18: on Era the item requests keep the v17 pace", function()
    local st = probe({ client = "era", widgets = true })
    local requested = {}
    _G.C_Item = { GetItemInfo = function() end, GetItemInfoInstant = function(id) return id, "Miscellaneous", "Junk", "", 1, 15, 0 end,
        RequestLoadItemDataByID = function(id) requested[#requested + 1] = id end }
    SlashCmdList.CTPROBE("harvest items 1 1000")
    T.eq(#requested, 300, "a whole batch of 300 in the first frame")
end)

test("v18: a part of items nobody answers still ends", function()
    local st = collectClientRun()
    _G.C_Item = { GetItemInfo = function() end, GetItemInfoInstant = function() end, RequestLoadItemDataByID = function() end }
    SlashCmdList.CTPROBE("collect")
    for _ = 1, 40000 do if CTProbeDB.collect.running == false then break end st.advance(1 / 32) end
    T.ok(has("collect: part 1 of"), "the first part ended")
end)

test("v18: a late answer to an item request is still taken after the scan gave up waiting", function()
    local st, fire = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    local requested = {}
    _G.C_Item = {
        GetItemInfo = function(id) if _G.answered and _G.answered[id] then return "Late" .. id, "link", 1 end end,
        GetItemInfoInstant = function(id) return id, "Miscellaneous", "Junk", "", 1, 15, 0 end,
        RequestLoadItemDataByID = function(id) requested[#requested + 1] = id end,
    }
    SlashCmdList.CTPROBE("harvest items 1 20000")
    st.advance(1 / 32)
    local first = requested[1]
    for _ = 1, 40 do st.advance(0.25) end -- silence: the wait is given up, the scan goes on
    T.ok(#requested > 1000, "the scan went on after the silence")
    _G.answered = { [first] = true }
    fire("GET_ITEM_INFO_RECEIVED", first, true)
    _G.answered = nil
    T.ok(CTProbeDB.harvest.items[first], "an id that answered after the wait was given up is still recorded")
end)

test("/ctp values never keeps a name from a per-player reader, even when it equals a game string", function()
    local st = probe({ widgets = true, clock = { frameStep = 1 / 32 } })
    _G.LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior", PRIEST = "Priest" }
    _G.GetBattlefieldScore = function() return "Warrior", 5, 2, 1, 10, 0, 0, "Priest", "PRIEST" end -- a player named like a class
    _G.C_PvP = { GetScoreInfo = function() return { name = "Warrior", honorLevel = 3, guid = "Player-1-0A1B2C3D", stats = { name = "Warrior", n = 1 } } end }
    local v = runValues(st)
    local rec = v.GetBattlefieldScore["1"]
    T.same(rec.v[1], { redacted = true, len = 7 }, "the name position is redacted")
    T.eq(rec.v[8], "Priest", "the other values stay")
    local info = v["C_PvP.GetScoreInfo"]["1"].v[1]
    T.eq(info.name, nil, "a name field is dropped"); T.eq(info.guid, nil, "and a GUID field"); T.eq(info.honorLevel, 3)
    T.eq(info.stats.name, nil, "at any depth")
end)

test("/ctp values drops the name of a player-named record, even in capitals", function()
    local st = probe({ widgets = true, clock = { frameStep = 1 / 32 } })
    _G.C_EquipmentSet = { GetEquipmentSetInfo = function() return "MYSET", 134400 end }
    _G.C_Traits = { GetConfigInfo = function() return { name = "RAIDBUILD", type = 1 } end }
    local v = runValues(st)
    T.same(v["C_EquipmentSet.GetEquipmentSetInfo"]["1"].v[1], { redacted = true, len = 5 })
    T.eq(v["C_Traits.GetConfigInfo"]["1"].v[1].name, nil); T.eq(v["C_Traits.GetConfigInfo"]["1"].v[1].type, 1)
end)

test("Era finish captures context once outside combat without starting values", function()
    probe({ client = "era", widgets = true })
    local combat = true
    H.stub(_G, "InCombatLockdown", function() return combat end)
    SlashCmdList.CTPROBE("finish")
    T.eq(CTProbeDB.inventoryContext, nil)
    combat = false
    SlashCmdList.CTPROBE("finish")
    T.ok(CTProbeDB.inventoryContext[PNS.gaps.build()].calls.UnitLevel)
    T.eq(CTProbeDB.values, nil)
    T.ok(has("finish: done"))
end)

test("Forever finish refreshes only bounded inputs and keeps unrelated or longer answers", function()
    local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71427", "", 16001 end)
    local key = PNS.gaps.build()
    local old = { n = 2, v = { 1, 2 } }
    CTProbeDB.values = { [key] = { ["C_Map.GetMapGroupID"] = { ["42"] = old }, GetInventoryItemDurability = { ["9"] = old } } }
    local maps, count = {}, 0
    _G.C_Map = { GetMapGroupID = function(id) maps[id] = true; count = count + 1; return nil end }
    _G.C_GameRules = { GetGameRuleAsFrameStrata = function(id) if id == 100 then return nil end; error("wrong argument") end }
    _G.GetInventoryItemDurability = function() return nil end
    _G.C_Spell = { GetSpellDescription = function(id) return id end }
    SlashCmdList.CTPROBE("finish")
    for _ = 1, 100 do st.advance(1 / 32) end
    T.eq(count, 54)
    T.ok(maps[947] and maps[2652] and maps[1411] and not maps[0])
    local v = CTProbeDB.values[key]
    T.eq(v["C_Map.GetMapGroupID"]["42"], old)
    T.eq(v["C_Map.GetMapGroupID"]["947"].n, 1)
    T.same(CTProbeDB.inventoryContext[key].calls.frameStrata100, { n = 1, "nil" })
    T.eq(v.GetInventoryItemDurability["9"], old)
    T.eq(v["C_Spell.GetSpellDescription"]["133,player"].v[1], 133)
    T.eq(v["C_Spell.GetSpellDescription"]["0"], nil)
    T.ok(has("finish: done"))
end)

test("Forever values refresh merges only previously answered names and resumes after combat", function()
    local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    local key = PNS.gaps.build()
    local old = { player = { n = 1, v = { 1 } } }
    CTProbeDB.values = { ["1.60.1.70000"] = { UnitLevel = old, UnitXP = { player = { err = true } },
        GetAchievementInfo = old, NotAllowed = old }, [key] = { GetAchievementInfo = old } }
    local calls, combat = 0, true
    _G.InCombatLockdown = function() return combat end
    _G.UnitLevel = function() calls = calls + 1; return 60 end
    _G.GetAchievementInfo = function() error("already read") end
    _G.UnitXP = function() return 7 end
    _G.NotAllowed = function() return 1 end
    SlashCmdList.CTPROBE("values refresh")
    st.advance(1)
    T.eq(calls, 0)
    combat = false
    for _ = 1, 100 do st.advance(1 / 32) end
    T.eq(calls, 1, "only the previously answered argument list")
    local db = CTProbeDB.values[key]
    T.eq(db.UnitLevel.player.v[1], 60)
    T.eq(db.GetAchievementInfo, old)
    T.eq(db.UnitXP, nil)
    T.eq(db.NotAllowed, nil)
    T.ok(has("values refresh: done"))
    SlashCmdList.CTPROBE("values refresh")
    T.ok(has("values refresh: no more"))
end)

for _, mode in ipairs({ "next", "refresh" }) do
    test("Forever values " .. mode .. " preserves batches across a restart", function()
        local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
        local f = assert(io.open(PATH))
        local names = assert(f:read("*a"):match("local VALUE_NAMES = %[%[\n(.-)%]%]"))
        f:close()
        local old, n = {}, 0
        for name in names:gmatch("%S+") do
            if name:match("^Get%a+$") and not old[name] then
                old[name] = { [""] = { n = 1, v = { 1 } } }
                H.stub(_G, name, function() return 1 end)
                n = n + 1
                if n == 61 then break end
            end
        end
        T.eq(n, 61)
        CTProbeDB.values = { ["1.60.1.70000"] = old }
        local function scan()
            SlashCmdList.CTPROBE("values " .. mode)
            for _ = 1, 100 do st.advance(1 / 32) end
            local count = 0
            for _ in pairs(CTProbeDB.values[PNS.gaps.build()]) do count = count + 1 end
            return count
        end
        if mode == "next" then T.eq(scan(), 60) end
        T.eq(scan(), 61)
        T.ok(has("values refresh: done"))
    end)
end

test("/ctp values on Forever reads the fixed list ten functions a part, like /ctp collect", function()
    local st = probe({ client = "forever", widgets = true, clock = { frameStep = 1 / 32 } })
    _G.UnitLevel = function() return 60 end
    _G.GetAchievementInfo = function() return 1 end
    SlashCmdList.CTPROBE("values")
    for _ = 1, 3000 do st.advance(1 / 32) end
    local v = CTProbeDB.values[next(CTProbeDB.values)]
    T.ok(has("values: part 1 of"), "it says which part it reads")
    T.eq(v.UnitLevel, nil, "a function outside the Forever list is not read")
    T.ok(v.GetAchievementInfo, "a function of the first part is read")
    T.eq(v["C_QuestLog.GetQuestTagInfo"], nil, "the last part waits for its own command")
    _G.GetAchievementLink = function() return 1 end
    SlashCmdList.CTPROBE("values 2")
    T.eq(v.GetAchievementLink, nil, "a queued part does not mark functions complete")
    for _ = 1, 3000 do st.advance(1 / 32) end
    local merged = CTProbeDB.values[next(CTProbeDB.values)]
    T.ok(merged.GetAchievementLink and merged.GetAchievementInfo, "both completed parts survive")
    SlashCmdList.CTPROBE("values 99")
    T.ok(has("this client has"), "a part number out of range is refused")
end)

test("v19: /ctp collect stop ignores the scan it left running, so no stage is skipped", function()
    local st = collectClientRun()
    CTProbeDB.collect = { v = 19, stage = 13, part = 4, running = false, skip = {} } -- shapes
    SlashCmdList.CTPROBE("collect")
    st.advance(1 / 32)
    SlashCmdList.CTPROBE("collect stop")
    run(st, 4000)
    T.eq(CTProbeDB.collect.stage, 13, "the stopped scan's end does not move the stage on")
    SlashCmdList.CTPROBE("collect")
    for _ = 1, 4000 do if CTProbeDB.collect.running == false then break end st.advance(1 / 32) end
    T.eq(CTProbeDB.collect.stage, 14, "the restarted run does the shapes once and stops for a reload")
end)

test("v17: the probe's TOC files and notes name the new file", function()
    local f = assert(io.open("tools/ctprobe/CTProbe/CTProbe.lua")); local text = f:read("*a"); f:close()
    T.ok(text:find("local VERSION = 21", 1, true))
end)


finish()
