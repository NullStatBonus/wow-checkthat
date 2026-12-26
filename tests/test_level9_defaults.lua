-- Offline level 9: the answers that came from defaults and now come from state, widget state part two, API answers that read the state, casts, nameplates, gossip, friends and the group finder.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local J, watch, charError = W.J, W.watch, W.charError

for _, toc in ipairs({ ERA, FOREVER }) do
    test("local clock: " .. toc .. " follows the simulated date", function()
        withRealData()
        T.eq(ok(9, function(ctx)
            local function matchesDate()
                local hour, minute = GetLocalGameTime()
                local current = date("*t")
                return hour == current.hour and minute == current.min
            end
            assert(matchesDate())
            local _, minute = GetLocalGameTime()
            ctx.advance(60)
            return J(matchesDate(), select(2, GetLocalGameTime()) == (minute + 1) % 60)
        end, toc), "returned [true|true]")
        T.eq(ok(8, function() return select("#", GetLocalGameTime()) end, toc), "returned [0]")
    end)

    test("area text: " .. toc .. " follows the current zone", function()
        T.eq(ok(9, function(ctx)
            local idle = GetAreaText()
            ctx.character({ location = { mapID = 1411, subzone = "Razor Hill" } })
            local mapped = GetAreaText()
            ctx.character({ location = { zone = "Valley", minimapZone = "Camp" } })
            local named = GetAreaText()
            ctx.character({ location = false })
            return J(idle, mapped, named, GetAreaText())
        end, toc), "returned [Stormwind City|Durotar|Valley|Stormwind City]")
        T.eq(ok(8, function() return select("#", GetAreaText()) end, toc), "returned [0]")
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("engine transitions: mouse edge state and cleanup " .. toc, function()
        T.eq(ok(9, function(ctx)
            local b, log = CreateFrame("Button", nil, UIParent), {}
            local function record(_, event, button)
                log[#log + 1] = J(event, button, IsMouseButtonDown(button))
            end
            b:RegisterEvent("GLOBAL_MOUSE_DOWN")
            b:RegisterEvent("GLOBAL_MOUSE_UP")
            b:SetScript("OnEvent", record)
            b:SetScript("OnMouseDown", function(self, button) record(self, "down", button) end)
            b:SetScript("OnMouseUp", function(self, button) record(self, "up", button) end)
            ctx.click(b, "RightButton")
            b:SetScript("OnMouseDown", function() error("stop") end)
            assert(not pcall(ctx.click, b))
            assert(not IsMouseButtonDown())
            return table.concat(log, ",")
        end, toc), "returned [GLOBAL_MOUSE_DOWN|RightButton|true,down|RightButton|true,GLOBAL_MOUSE_UP|RightButton|false,up|RightButton|false,GLOBAL_MOUSE_DOWN|LeftButton|true]")
    end)
    test("engine transitions: restrictions and summons " .. toc, function()
        T.eq(ok(9, function(ctx)
            local got = watch("ADDON_RESTRICTION_STATE_CHANGED", "INCOMING_SUMMON_CHANGED")
            local state = Enum.AddOnRestrictionState
            ctx.state({ restrictions = { [1] = state.Activating }, summons = { party1 = true } })
            ctx.state({ restrictions = { [1] = true }, summons = { party1 = true } })
            ctx.state({ restrictions = { [1] = state.Active } })
            ctx.state({ restrictions = false, summons = false })
            return table.concat(got, ",")
        end, toc), "returned [ADDON_RESTRICTION_STATE_CHANGED|1|1,INCOMING_SUMMON_CHANGED|party1,ADDON_RESTRICTION_STATE_CHANGED|1|2,ADDON_RESTRICTION_STATE_CHANGED|1|0,INCOMING_SUMMON_CHANGED|party1]")
    end)
    test("engine transitions: loss of control per unit " .. toc, function()
        T.eq(ok(9, function(ctx)
            local got = watch("LOSS_OF_CONTROL_ADDED", "LOSS_OF_CONTROL_UPDATE")
            local a, b = { spellID = 1 }, { spellID = 2 }
            ctx.state({ lossOfControl = { a, byUnit = { target = { b } } } })
            assert(not pcall(ctx.state, { lossOfControl = { byUnit = { target = { false } } } }))
            assert(C_LossOfControl.GetActiveLossOfControlDataCount() == 1)
            ctx.state({ lossOfControl = { a, b, byUnit = { target = { b } } } })
            ctx.state({ lossOfControl = { b } })
            ctx.state({ lossOfControl = false })
            return table.concat(got, ",")
        end, toc), "returned [LOSS_OF_CONTROL_ADDED|player|1,LOSS_OF_CONTROL_UPDATE|player,LOSS_OF_CONTROL_ADDED|target|1,LOSS_OF_CONTROL_UPDATE|target,LOSS_OF_CONTROL_ADDED|player|2,LOSS_OF_CONTROL_UPDATE|player,LOSS_OF_CONTROL_UPDATE|player,LOSS_OF_CONTROL_UPDATE|target,LOSS_OF_CONTROL_UPDATE|player]")
    end)
    test("engine transitions: action glows and screen overlays " .. toc, function()
        T.eq(ok(9, function(ctx)
            local got = watch("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",
                "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE")
            ctx.state({ overlays = { 5, 5 } })
            ctx.state({ overlays = { 5, { spellID = 9, overlayFileDataID = 8, locationType = 1, scale = 1, r = 1, g = 0, b = 0 } } })
            assert(C_SpellActivationOverlay.IsSpellOverlayed(9))
            ctx.state({ overlays = false })
            assert(not C_SpellActivationOverlay.IsSpellOverlayed(9))
            return table.concat(got, ",")
        end, toc), "returned [SPELL_ACTIVATION_OVERLAY_GLOW_SHOW|5,SPELL_ACTIVATION_OVERLAY_GLOW_SHOW|9,SPELL_ACTIVATION_OVERLAY_SHOW|9|8|1|1|1|0|0,SPELL_ACTIVATION_OVERLAY_GLOW_HIDE|5,SPELL_ACTIVATION_OVERLAY_GLOW_HIDE|9,SPELL_ACTIVATION_OVERLAY_HIDE|9]")
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("indoor transition: " .. toc .. " reports each known boundary", function()
        T.eq(ok(9, function(ctx)
            local events = {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("ZONE_CHANGED_INDOORS")
            frame:SetScript("OnEvent", function(_, _, ...)
                assert(select("#", ...) == 0)
                events[#events + 1] = J(IsIndoors(), IsOutdoors(), GetSubZoneText())
            end)
            ctx.character({ location = { indoors = false, zone = "Town" } })
            ctx.character({ location = { indoors = true, zone = "Town", subzone = "Inn" } })
            ctx.character({ location = { indoors = true, zone = "Town", subzone = "Cellar" } })
            ctx.character({ location = { indoors = false, zone = "Town", subzone = "Square" } })
            ctx.character({ location = false })
            return table.concat(events, ",")
        end, toc), "returned [true|false|Inn,false|true|Square]")
    end)

    test("ghost transition: " .. toc .. " reports return to life", function()
        T.eq(ok(9, function(ctx)
            local events = {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("PLAYER_UNGHOST")
            frame:SetScript("OnEvent", function(_, _, ...)
                assert(select("#", ...) == 0)
                events[#events + 1] = J(UnitIsGhost("player"), UnitIsDead("player"), UnitHealth("player"))
            end)
            ctx.character({ player = { ghost = true, health = 0 } })
            ctx.character({ player = { ghost = true, health = 0 } })
            ctx.character({ player = { ghost = false, health = 20 } })
            ctx.character({ player = { health = 30 } })
            ctx.character({ player = { dead = true, health = 0 } })
            ctx.character({ player = { health = 40 } })
            ctx.character({ player = { ghost = true, health = 0 } })
            ctx.character({ player = { health = 50 } })
            return table.concat(events, ",")
        end, toc), "returned [false|false|20,false|false|50]")
    end)

    test("player health events: " .. toc .. " report only changed state", function()
        T.eq(ok(9, function(ctx)
            local events = {}
            local frame = CreateFrame("Frame")
            local readers = {
                UNIT_ABSORB_AMOUNT_CHANGED = UnitGetTotalAbsorbs,
                UNIT_HEAL_ABSORB_AMOUNT_CHANGED = UnitGetTotalHealAbsorbs,
                UNIT_HEAL_PREDICTION = UnitGetIncomingHeals,
                PLAYER_DEAD = UnitIsDead,
            }
            for event in pairs(readers) do frame:RegisterEvent(event) end
            frame:SetScript("OnEvent", function(_, event, ...)
                assert(select("#", ...) == (event == "PLAYER_DEAD" and 0 or 1))
                if event ~= "PLAYER_DEAD" then assert((...) == "player") end
                events[#events + 1] = J(event, readers[event]("player"))
            end)
            ctx.character({ player = { absorb = 0, healAbsorb = 0, incomingHeal = 0, ghost = true, health = 0 } })
            ctx.character({ target = { name = "Target", absorb = 20, healAbsorb = 15, incomingHeal = 10, dead = true } })
            assert(#events == 0)
            ctx.character({ player = { absorb = 20 } })
            ctx.character({ player = { absorb = 20, healAbsorb = 15 } })
            ctx.character({ player = { absorb = 20, healAbsorb = 15, incomingHeal = 10 } })
            ctx.character({ player = { absorb = 20, healAbsorb = 15, incomingHeal = 10, dead = true } })
            ctx.character({ player = { absorb = 20, healAbsorb = 15, incomingHeal = 10, dead = true } })
            ctx.character({ player = { absorb = 20, healAbsorb = 15, incomingHeal = 10 } })
            assert(#events == 4, "expected one event per change, got " .. table.concat(events, ","))
            ctx.character({ player = { absorb = 20, healAbsorb = 15 } })
            ctx.character({ player = { absorb = 20 } })
            ctx.character({ player = false })
            ctx.character({ player = { dead = true } })
            return table.concat(events, ",")
        end, toc), "returned [UNIT_ABSORB_AMOUNT_CHANGED|20,UNIT_HEAL_ABSORB_AMOUNT_CHANGED|15,"
            .. "UNIT_HEAL_PREDICTION|10,PLAYER_DEAD|true,UNIT_HEAL_PREDICTION|0,"
            .. "UNIT_HEAL_ABSORB_AMOUNT_CHANGED|0,UNIT_ABSORB_AMOUNT_CHANGED|0,PLAYER_DEAD|true]")
    end)
end

for _, toc in ipairs({ERA, FOREVER}) do
    test("queue status: "..toc.." server rows, suspended players and proposals",function()
        T.eq(ok(9,function(ctx)
            local spec={dungeons={[11]={name="Cave"}},queue={category=1,id=11},queueRoles={tank=true}}
            ctx.character({lfg=spec})
            local out={stale=true}
            assert(GetLFGQueuedList(1,out)==out and out[11] and not out.stale)
            assert(not next(GetLFGQueuedList(2)))
            local party,joined,queued,_,_,_,count,category,leader,tank,healer,damage=GetLFGInfoServer(1,11)
            assert(not party and joined and queued and count==1 and category==1 and not leader and tank and not healer and not damage)
            assert(not select(2,GetLFGInfoServer(1,12)))
            SetLFGRoles(false,false,true,false)
            assert(select(11,GetLFGInfoServer(1,11)))
            spec.queue.mode="suspended"
            spec.queue.suspendedPlayers={"One","Two"}
            ctx.character({lfg=spec})
            local names=GetLFGSuspendedPlayers(1)
            assert(names[2]=="Two" and not select(3,GetLFGInfoServer(1)))
            names[2]="Changed"
            assert(GetLFGSuspendedPlayers(1)[2]=="Two" and #GetLFGSuspendedPlayers(2)==0)
            LeaveSingleLFG(1,12)
            assert(GetLFGQueuedList(1)[11])
            LeaveLFG(1)
            assert(not next(GetLFGQueuedList(1)))
            spec.queue=nil
            spec.proposal={category=1,id=11,members={{name="One"},{isPlayer=true}}}
            ctx.character({lfg=spec})
            local got=watch("LFG_PROPOSAL_UPDATE","LFG_PROPOSAL_DONE")
            assert(select(2,GetLFGMode(1))=="unaccepted")
            RejectProposal(2)
            AcceptProposal()
            AcceptProposal()
            assert(select(8,GetLFGProposal()) and select(2,GetLFGMode(1))=="accepted")
            assert(not select(4,GetLFGProposalMember(1)) and select(5,GetLFGProposalMember(2)))
            RejectProposal(1)
            assert(GetLFGProposal())
            ctx.character({lfg=false})
            ctx.character({lfg=spec})
            RejectProposal(1)
            RejectProposal(1)
            return J(GetLFGProposal(),table.concat(got,","))
        end,toc),"returned [false|LFG_PROPOSAL_UPDATE,LFG_PROPOSAL_DONE,LFG_PROPOSAL_DONE]")
    end)
    test("queue status: "..toc.." ready checks remain independent of roles",function()
        T.eq(ok(9,function(ctx)
            local got=watch("LFG_READY_CHECK_SHOW","LFG_READY_CHECK_UPDATE","LFG_READY_CHECK_HIDE")
            ctx.character({lfg={readyCheck={isRequeue=true,battlegroundName="Basin"}}})
            assert(not GetLFGRoleUpdate() and select(2,GetLFGReadyCheckUpdate()))
            assert(GetLFGReadyCheckUpdateBattlegroundInfo()=="Basin")
            ctx.character({lfg={readyCheck={}}})
            assert(GetLFGReadyCheckUpdate() and not select(2,GetLFGReadyCheckUpdate()))
            ctx.character({lfg=false})
            return J(GetLFGReadyCheckUpdate(),GetLFGReadyCheckUpdateBattlegroundInfo()==nil,table.concat(got,","))
        end,toc),"returned [false|true|LFG_READY_CHECK_SHOW|true,LFG_READY_CHECK_UPDATE,LFG_READY_CHECK_HIDE]")
    end)
    test("area healer: " .. toc .. " acceptance, cancellation and replacement", function()
        T.eq(ok(9, function(ctx)
            local events = watch("AREA_SPIRIT_HEALER_IN_RANGE", "PLAYER_UNGHOST", "AREA_SPIRIT_HEALER_OUT_OF_RANGE")
            local function ghost(seconds)
                ctx.character({player={ghost=true,health=0,areaSpiritHealTime=seconds,resSicknessDuration="5 minutes"}})
            end
            assert(select("#",GetResSicknessDuration())==0)
            ghost(2)
            assert(GetResSicknessDuration()=="5 minutes" and GetAreaSpiritHealerTime()==2)
            AcceptAreaSpiritHeal()
            ctx.advance(1)
            assert(GetAreaSpiritHealerTime()==1)
            CancelAreaSpiritHeal()
            ctx.advance(1)
            assert(UnitIsGhost("player"))
            -- The canceled callback has already run at this exact deadline.
            AcceptAreaSpiritHeal()
            ctx.advance(1)
            assert(UnitIsGhost("player"))
            ghost(1)
            AcceptAreaSpiritHeal()
            ghost(3)
            AcceptAreaSpiritHeal()
            AcceptAreaSpiritHeal()
            ctx.advance(1)
            assert(UnitIsGhost("player") and GetAreaSpiritHealerTime()==2)
            ctx.advance(2)
            return J(UnitIsGhost("player"),GetAreaSpiritHealerTime(),table.concat(events,","))
        end,toc),"returned [false|0|AREA_SPIRIT_HEALER_IN_RANGE,AREA_SPIRIT_HEALER_OUT_OF_RANGE,PLAYER_UNGHOST]")
    end)
    test("area healer: " .. toc .. " zone exit requires an allowed destination", function()
        T.eq(ok(9,function(ctx)
            ctx.character({player={ghost=true,cannotBeResurrected=true},location={zone="Field",hearthDestination={zone="Inn"}}})
            HearthAndResurrectFromArea()
            assert(not CanHearthAndResurrectFromArea() and UnitIsGhost("player") and GetRealZoneText()=="Field")
            ctx.character({player={ghost=true}})
            assert(CanHearthAndResurrectFromArea())
            HearthAndResurrectFromArea()
            HearthAndResurrectFromArea()
            return J(GetRealZoneText(),UnitIsGhost("player"),CanHearthAndResurrectFromArea())
        end,toc),"returned [Inn|false|false]")
    end)
end

test("finder queue: Forever choices reuse output tables without sharing state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({lfg={choiceOrder={-7,22,11},dungeons={
            [11]={category=1,groupID=-7},[22]={category=1,groupID=-7},[33]={category=3}}}})
        local order=GetLFDChoiceOrder()
        order[2]=0
        SetLFGHeaderCollapsed(-7,true)
        SetLFGDungeonEnabled(22,true)
        local out={stale=true}
        assert(GetLFDChoiceCollapseState(out)==out and out[-7] and out[11] and out[22] and not out.stale)
        assert(GetLFDChoiceEnabledState(out)==out and out[22] and not out[11] and not out[-7])
        out[22]=false
        assert(GetLFDChoiceEnabledState()[22])
        SetLFGHeaderCollapsed(-7,false)
        SetLFGDungeonEnabled(22,false)
        return table.concat(GetLFDChoiceOrder(),","),not GetLFDChoiceCollapseState()[22],not GetLFDChoiceEnabledState()[22]
    end,FOREVER),"returned [-7,22,11, true, true]")
end)

test("input activity: gamepad hotkeys refresh only on device transitions", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("GAME_PAD_ACTIVE_CHANGED")
            for _, device in ipairs({ "keyboard", "mouse", "gamepad", "gamepad", "keyboard" }) do
                ctx.character({ input = { device = device, gamepad = { enabled = true } } })
            end
            return table.concat(got, ",")
        end, toc), "returned [GAME_PAD_ACTIVE_CHANGED|true,GAME_PAD_ACTIVE_CHANGED|false]")
    end
end)

test("finder queue: reject invalid and contradictory server results", function()
    for _, row in ipairs({ { proposalResult = true }, { proposalResult = "failed",
        dungeons = { [11] = {} }, proposal = { id = 11, category = 1 } } }) do
        local _, step = at(9, function(ctx) ctx.character({ lfg = row }) end, FOREVER)
        T.eq(step.ok, false)
        T.ok(tostring(step.detail):find("lfg.proposalResult", 1, true), tostring(step.detail))
    end
end)

test("finder queue: Forever distinguishes server results from local responses", function()
    T.eq(ok(9, function(ctx)
        local got = watch("LFG_PROPOSAL_DONE", "LFG_PROPOSAL_FAILED", "LFG_PROPOSAL_SUCCEEDED", "LFG_UPDATE_RANDOM_INFO")
        local pool = { dungeons = { [11] = { category = 1 } }, random = { 11 } }
        local offer = { dungeons = pool.dungeons, random = pool.random, proposal = { category = 1, id = 11 } }
        ctx.character({ lfg = offer })
        AcceptProposal()
        assert(GetLFGProposal())
        for _, outcome in ipairs({ "failed", "succeeded" }) do
            pool.proposalResult = outcome
            ctx.character({ lfg = pool })
            assert(not GetLFGProposal())
            ctx.character({ lfg = pool })
            ctx.character({ lfg = offer })
            AcceptProposal()
        end
        ctx.character({ lfg = false })
        return table.concat(got, ",")
    end, FOREVER), "returned [LFG_UPDATE_RANDOM_INFO,LFG_PROPOSAL_FAILED,LFG_PROPOSAL_SUCCEEDED,LFG_PROPOSAL_DONE,LFG_UPDATE_RANDOM_INFO]")
end)

test("finder queue: Forever joins, clears choices and leaves without losing other categories", function()
    T.eq(ok(9,function(ctx)
        local got=watch("LFG_UPDATE","LFG_QUEUE_STATUS_UPDATE")
        ctx.character({lfg={dungeons={[11]={category=1,name="Cave"},[22]={category=1,name="Tower"},[33]={category=3,name="Raid"}}}})
        SetLFGDungeon(1,22)
        ClearAllLFGDungeons(1)
        JoinLFG(1)
        assert(not GetLFGMode(1))
        SetLFGDungeon(1,11)
        SetLFGDungeon(1,22)
        JoinLFG(1)
        ClearAllLFGDungeons(1)
        local out={stale=true}
        assert(GetLFGQueuedList(1,out)==out and out[11] and out[22] and not out.stale)
        assert(GetLFGMode(1,22)=="queued" and select(11,GetLFGQueueStats(1,22))=="Tower")
        JoinSingleLFG(3,33)
        JoinSingleLFG(3,33)
        assert(GetLFGCategoryForID(33)==3 and GetLFGQueuedList(3)[33])
        LeaveSingleLFG(1,11)
        assert(not GetLFGMode(1,11) and select(18,GetLFGQueueStats(1))==22)
        LeaveLFG(1)
        assert(not GetLFGMode(1) and GetLFGMode(3)=="queued")
        LeaveLFG()
        assert(not GetLFGMode(3) and not next(GetLFGQueuedList(3)))
        return #got,got[1],got[2]
    end,FOREVER),"returned [10, LFG_UPDATE, LFG_QUEUE_STATUS_UPDATE]")
end)

test("finder queue: Forever eligibility distinguishes player, group, lock and disabled queues", function()
    T.eq(ok(9,function(ctx)
        ctx.character({lfg={enabled={LFD=true},locks={{lfgID=1,reason=7}},dungeons={
            [1]={category=1,hideIfNotJoinable=true},[2]={category=1,groupEligible=false,minPlayers=2},
            [3]={category=3},[4]={category=1}}}})
        local locked=J(IsLFGDungeonJoinable(1))
        local group=J(IsLFGDungeonJoinable(2))
        for _,id in ipairs({1,2,3,4,5}) do JoinSingleLFG(1,id) end
        JoinSingleLFG(3,3)
        local ids=GetLFGQueuedList(1)
        assert(ids[4] and not ids[1] and not ids[2] and not ids[3] and not ids[5] and not GetLFGMode(3))
        return locked,group
    end,FOREVER),"returned [false|false|true|nil, false|true|false|2]")
end)

test("finder queue: Forever preserves old queue fixtures", function()
    T.eq(ok(9,function(ctx)
        ctx.character({lfg={queue={category=1,id=8,myWait=25},dungeons={[8]={name="Test"}}}})
        assert(GetLFGQueuedList(1)[8] and select(16,GetLFGQueueStats(1))==25)
        LeaveSingleLFG(1,8)
        return GetLFGQueueStats(1)
    end,FOREVER),"returned [false]")
end)

for _, client in ipairs({ERA,FOREVER}) do
    test("finder queue: "..client.." checks send show, update and hide once per transition", function()
        T.eq(ok(9,function(ctx)
            local got=watch("LFG_ROLE_CHECK_SHOW","LFG_ROLE_CHECK_UPDATE","LFG_ROLE_CHECK_HIDE")
            local spec={dungeons={[11]={}},roleCheck={slots={11},isRequeue=true}}
            ctx.character({lfg=spec})
            spec.roleCheck.members={{}}
            ctx.character({lfg=spec})
            ctx.character({lfg=false})
            ctx.character({lfg=false})
            return table.concat(got,",")
        end,client),"returned [LFG_ROLE_CHECK_SHOW|true,LFG_ROLE_CHECK_UPDATE,LFG_ROLE_CHECK_HIDE]")
    end)
end

test("finder queue: Forever rejects malformed references before changing the catalog", function()
    T.eq(ok(9,function(ctx)
        ctx.character({lfg={dungeons={[8]={name="Original"}}}})
        for _,fixture in ipairs({
            {bestChoice=3}, {choiceOrder={-1,9}}, {dungeons={[8]={pool={9}}}},
            {roleCheck={slots={8}}}, {queueRoles={leader=1}}, {dungeons={[8]={encounters={false}}}},
        }) do
            assert(not pcall(ctx.character,{lfg=fixture}))
        end
        return (GetLFGDungeonInfo(8))
    end,FOREVER),"returned [Original]")
end)

test("flyout catalog: Forever count is measured independently from supplied IDs", function()
    T.eq(ok(9, function(ctx)
        local f = C_Flyout
        local idle = J(f.GetNumFlyouts(), f.GetFlyoutID(1) == nil)
        ctx.character({ flyouts = { [7] = { name = "Travel", textureID = 123, slots = { 887745 } } } })
        local info, slot = f.GetFlyoutInfo(7), f.GetFlyoutSlotInfo(7, 1)
        info.name, slot.spellID = "changed", 2
        local read = J(f.GetNumFlyouts(), f.GetFlyoutID(1), f.GetFlyoutInfo(7).name, info.numSlots, info.isKnown,
            f.GetFlyoutTexture(7), f.GetFlyoutSlotInfo(7, 1).spellID, f.FlyoutHasSpell(7, 887745),
            f.GetFlyoutSlotInfo(7, 2) == nil, f.GetFlyoutInfo(99) == nil)
        ctx.character({ flyouts = false })
        return J(idle, read, f.GetNumFlyouts())
    end, FOREVER), "returned [19|true|1|7|Travel|1|false|123|887745|true|true|true|19]")
end)

test("invasion catalog: map pins and time left follow the simulated clock", function()
    T.eq(ok(9, function(ctx)
        local c = C_InvasionInfo
        local before = c.AreInvasionsAvailable()
        local got = watch("QUEST_LOG_UPDATE")
        ctx.state({ invasions = { [44] = { uiMapID = 9, name = "Siege", atlasName = "pin", x = .25, y = .75,
            rewardQuestID = 90, expires = GetTime() + 61 } } })
        local r = c.GetInvasionInfo(c.GetInvasionForUiMapID(9))
        r.position.x = 1
        local active = J(c.AreInvasionsAvailable(), r.invasionID, r.name, r.atlasName, r.rewardQuestID,
            c.GetInvasionInfo(44).position:GetXY(), r.position.y, c.GetInvasionTimeLeft(44), c.GetInvasionForUiMapID(8) == nil)
        ctx.advance(1)
        local last = c.GetInvasionTimeLeft(44)
        ctx.advance(60)
        return J(before, #got, active, last, c.AreInvasionsAvailable(), c.GetInvasionInfo(44) == nil,
            c.GetInvasionForUiMapID(9) == nil, c.GetInvasionTimeLeft(44) == nil)
    end, FOREVER), "returned [false|1|true|44|Siege|pin|90|0.25|0.75|2|true|1|false|true|true|true]")
end)
test("stable inventory: removing a picked pet leaves its slot unlocked and clears its cursor", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ stable = { atMaster = true, [3] = { name = "Wolf", petNumber = 22, canAbandon = true } } })
        local c = C_StableInfo
        local before = c.GetNumStableSlots()
        c.PickupStablePet(3)
        local picked = GetCursorInfo()
        C_PetInfo.PetAbandon(22)
        return J(before, picked, c.GetNumStableSlots(), c.GetNumStablePets(), GetCursorInfo() == nil)
    end, FOREVER), "returned [2|pet|2|0|true]")
end)

test("stable inventory: Forever snapshots, favorites and metadata stay distinct", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ stable = { bonusSlot = true, specs = { { specID = 9 } },
            [1] = { name = "Paws" }, [3] = { name = "Howl", foodTypes = { "Meat" }, petAbilities = { 8 } } } })
        local c = C_StableInfo
        local got = watch("PET_STABLE_FAVORITES_UPDATED")
        local list, specs = c.GetStabledPetList(), c.GetAvailablePetSpecInfos()
        list[1].petAbilities[1], specs[1].specID = 1, 1
        c.SetPetFavorite(3, true)
        c.SetPetFavorite(3, true)
        c.SetPetFavorite(2, true)
        ctx.advance(0)
        return J(c.GetActivePetList()[1].name, #list, list[1].slotID, list[1].foodTypes, c.GetNumStableSlots(),
            c.GetStabledPetList()[1].petAbilities[1], c.GetAvailablePetSpecInfos()[1].specID, c.IsBonusPetSlotAvailable(),
            c.IsPetFavorite(2), c.IsPetFavorite(3), c.GetStablePetInfo(3).isFavorite, #got)
    end, FOREVER), "returned [Paws|1|3|nil|2|8|9|true|false|true|true|1]")
end)

test("stable inventory: Era selection and drag share the paperdoll slot", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ stable = { atMaster = true, slots = 2, [2] = { name = "Cat", displayID = 77 } } })
        local clicked = ClickStablePet(2)
        local model = CreateFrame("PlayerModel")
        SetPetStablePaperdoll(model)
        PickupStablePet(2)
        local moved = ClickStablePet(3)
        return J(clicked, model:GetDisplayInfo(), moved, GetSelectedStablePet(), GetCursorInfo() == nil, (select(2, GetStablePetInfo(3))))
    end, ERA), "returned [true|77|true|3|true|Cat]")
end)

test("mentor inventory: status uses the player location and stays distinct from newcomer visibility", function()
    T.eq(ok(9, function(ctx)
        local m, status = C_PlayerMentorship, Enum.PlayerMentorshipStatus
        ctx.character({ target = { guid = "Player-2", name = "Guest" } })
        local got = watch("MENTORSHIP_STATUS_CHANGED")
        local function read()
            return J(m.IsActivePlayerConsideredNewcomer(), m.IsMentorRestricted(),
                m.GetMentorshipStatus({unit="player"}), m.GetMentorshipStatus({guid=UnitGUID("player")}))
        end
        local idle = read()
        local spec = { status = status.Mentor, restricted = true, byGUID = { ["Player-2"] = status.Newcomer } }
        ctx.state({ mentorship = spec })
        ctx.state({ mentorship = spec })
        local current = J(read(), m.GetMentorshipStatus({unit="target"}), m.GetMentorshipStatus({guid="missing"}), #got)
        ctx.state({ mentorship = false })
        return J(idle, current, read(), #got)
    end, FOREVER), "returned [true|false|0|0|false|true|2|2|1|0|1|true|false|0|0|2]")
end)

test("mentor inventory: eligibility lists are independent snapshots and level may be absent", function()
    T.eq(ok(9, function(ctx)
        local m = C_PlayerMentorship
        local none = m.GetMentorLevelRequirement() == nil
        ctx.state({ mentorship = { consideredNewcomer = false, level = 50, achievementIDs = { 12 },
            optionalAchievementIDs = { 45, 67 }, optionalCompleteAtLeastCount = 1 } })
        local a, b = m.GetMentorRequirements()
        a[1], b[2] = 0, 0
        local required, optional, count = m.GetMentorRequirements()
        return J(none, m.GetMentorLevelRequirement(), m.IsActivePlayerConsideredNewcomer(), required[1], optional[2], count)
    end, FOREVER), "returned [true|50|false|12|67|1]")
end)

test("mentor inventory: repeated-abandon flag persists independently of a challenge warning", function()
    T.eq(ok(9, function(ctx)
        local is = C_InstanceLeaver.IsPlayerLeaver
        local got = watch("INSTANCE_LEAVER_STATUS_CHANGED")
        ctx.state({ challenge = { active = { mapID = 33, leaverWarningSeconds = 5 } } })
        local before = J(is(), C_ChallengeMode.GetLeaverPenaltyWarningTimeLeft())
        ctx.state({ instanceLeaver = true })
        ctx.state({ instanceLeaver = true, challenge = false })
        local flagged = J(is(), C_ChallengeMode.GetLeaverPenaltyWarningTimeLeft(), #got, got[1])
        ctx.state({ instanceLeaver = false })
        return J(before, flagged, is(), #got, got[2])
    end, FOREVER), "returned [false|5|true|0|1|INSTANCE_LEAVER_STATUS_CHANGED|true|false|2|INSTANCE_LEAVER_STATUS_CHANGED|false]")
end)
for _, toc in ipairs({ ERA, FOREVER }) do
    test("ping inventory: " .. toc .. " availability and client surface", function()
        T.eq(ok(9, function(ctx)
            local initial = C_Ping.IsPingSystemEnabled()
            ctx.state({ ping = { available = not initial } })
            local flipped = C_Ping.IsPingSystemEnabled()
            ctx.state({ ping = false })
            return J(initial, flipped, C_Ping.IsPingSystemEnabled(), type(C_Ping.GetCooldownInfo))
        end, toc), toc == ERA and "returned [false|true|false|nil]" or "returned [true|false|true|function]")
    end)
end

test("ping inventory: detached wheel options, texture lookup and cooldown", function()
    T.eq(ok(9, function(ctx)
        local p = C_Ping
        local defaults = p.GetDefaultPingOptions()
        ctx.state({ ping = { options = { { orderIndex = 3, type = 2, uiTextureKitID = "green" } },
            cooldown = { startTimeMs = 500, endTimeMs = 750 } } })
        local options, cd = p.GetDefaultPingOptions(), p.GetCooldownInfo()
        options[1].uiTextureKitID, cd.endTimeMs = "other", 0
        return J(#defaults, #options, p.GetDefaultPingOptions()[1].orderIndex, p.GetTextureKitForType(2),
            p.GetCooldownInfo().startTimeMs, p.GetCooldownInfo().endTimeMs)
    end, FOREVER), "returned [4|1|3|green|500|750]")
end)

test("ping inventory: macro priority, cooldown, release and settings rejection", function()
    T.eq(ok(9, function(ctx)
        local p = C_Ping
        ctx.state({ ping = { cooldownMs = 500 } })
        local state = ctx.state().ping
        local got = watch("PING_SYSTEM_ERROR")
        local count = select("#", p.SendMacroPing({spellID = 42, itemID = 10, targetToken = "player"}))
        local a = J(count, state.lastPing.spellID, state.lastPing.itemID, state.lastPing.targetToken,
            p.GetCooldownInfo().endTimeMs - p.GetCooldownInfo().startTimeMs)
        p.SendMacroPing({type = 1})
        local b = J(#got, got[1] == J("PING_SYSTEM_ERROR", PING_FAILED_SPAMMING), state.lastPing.spellID)
        ctx.advance(0.6)
        SetCVar("pingMode", 0)
        p.TogglePingListener(true)
        p.TogglePingListener(true)
        local down = state.listening
        p.TogglePingListener(false)
        p.TogglePingListener(false)
        local c = J(down, state.listening, state.lastPing.spellID, #got)
        ctx.advance(0.6)
        SetCVar("enablePings", 0)
        p.SendMacroPing({type = 2})
        return J(a, b, c, #got, got[2] == J("PING_SYSTEM_ERROR", PING_FAILED_DISABLED_BY_SETTINGS), state.lastPing.type)
    end, FOREVER), "returned [0|42|nil|nil|500|1|true|42|true|false|nil|1|2|true|nil]")
end)

test("scheduler inventory: request coalescing, empty replies and replacement", function()
    T.eq(ok(9, function(ctx)
        local s = C_EventScheduler
        local got = watch("EVENT_SCHEDULER_UPDATE")
        ctx.state({ eventScheduler = { response = { scheduled = {} }, throttle = 5 } })
        local before = J(s.HasData(), s.CanShowEvents(), select("#", s.GetScheduledEvents()))
        s.RequestEvents()
        ctx.advance(0)
        local after = J(s.HasData(), s.CanShowEvents(), #s.GetScheduledEvents(), #s.GetOngoingEvents(), #got)
        s.RequestEvents()
        ctx.advance(1)
        local count = #got
        ctx.advance(5)
        s.RequestEvents()
        ctx.state({ eventScheduler = false })
        ctx.advance(0)
        return J(before, after, count, #got, s.HasData(), select("#", s.GetActiveContinentName()))
    end, FOREVER), "returned [false|false|0|true|false|0|0|1|1|1|false|0]")
end)

test("scheduler inventory: repeating event keys, detached records and area POI lookup", function()
    T.eq(ok(9, function(ctx)
        local s = C_EventScheduler
        ctx.character({ location = { mapID = 1411, maps = { [1411] = { pois = { {areaPoiID = 88} } } } } })
        ctx.state({ eventScheduler = { continentName = "Kalimdor", ongoing = { {areaPoiID = 88} }, scheduled = {
            {eventID = 4, eventKey = "4:100", areaPoiID = 88, hasReminder = true},
            {eventID = 4, eventKey = "4:200", areaPoiID = 88, displayInfo = { hideTimeLeft = true }},
        } } })
        local got = watch("EVENT_SCHEDULER_UPDATE")
        local rows = s.GetScheduledEvents()
        rows[2].displayInfo.hideTimeLeft = false
        local a = J(s.CanShowEvents(), s.HasSavedReminders(), s.GetOngoingEvents()[1].rewardsClaimed,
            s.GetActiveContinentName(), s.GetEventUiMapID(88), s.GetEventZoneName(88), s.GetEventUiMapID(999))
        s.SetReminder("4:200")
        s.SetReminder("4:200")
        s.ClearReminder("4:100")
        ctx.advance(0)
        rows = s.GetScheduledEvents()
        local b = J(rows[1].hasReminder, rows[2].hasReminder, rows[2].displayInfo.hideTimeLeft, s.HasSavedReminders(), #got)
        s.ClearReminder("4:200")
        ctx.advance(0)
        return J(a, b, s.HasSavedReminders(), #got)
    end, FOREVER), "returned [true|true|false|Kalimdor|1411|Durotar|nil|false|true|true|true|2|false|3]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("scheduler inventory: " .. toc .. " warning availability, preview and simulated sound", function()
        T.eq(ok(9, function(ctx)
            local w = C_EncounterWarnings
            local initial = J(w.IsFeatureAvailable(), w.IsFeatureEnabled())
            ctx.state({ encounterWarnings = { available = true, severities = {
                [2] = { color = { r = 1, g = 0.5, b = 0, a = 0.25 }, soundKitID = 856,
                    preview = { text = "Run", duration = 4, shouldPlaySound = false } },
            } } })
            local preview = w.GetEditModeWarningInfo(2)
            preview.text, preview.color.g = "changed", 0
            local again = w.GetEditModeWarningInfo(2)
            local a = J(w.IsFeatureAvailable(), w.IsFeatureEnabled(), w.GetSoundKitForSeverity(2),
                again.severity, again.text, again.duration, again.shouldPlaySound, w.GetColorForSeverity(2):GetRGBA())
            local handle = w.PlaySound(2)
            local played = C_Sound.IsPlaying(handle)
            StopSound(handle)
            SetCVar("combatWarningsEnabled", "0")
            return J(initial, a, played, C_Sound.IsPlaying(handle), w.IsFeatureEnabled(), select("#", w.PlaySound(2)))
        end, toc), "returned [false|false|true|true|856|2|Run|4|false|1|0.5|0|0.25|true|false|false|0]")
    end)
end

for _, toc in ipairs({ERA, FOREVER}) do
    test("mouse inventory: " .. toc .. " mouse phases and click registration are independent", function()
        T.eq(ok(9, function(ctx)
            local b = CreateFrame("Button", nil, UIParent)
            local log = ""
            b:SetScript("OnMouseDown", function() log = log .. "D" end)
            b:SetScript("OnMouseUp", function() log = log .. "U" end)
            b:SetScript("OnClick", function() log = log .. "C" end)
            b:RegisterForMouse("LeftButtonDown", "RightButtonUp")
            ctx.click(b, "LeftButton")
            ctx.click(b, "RightButton")
            b:RegisterForMouse("AnyUp")
            ctx.click(b, "LeftButton")
            b:RegisterForMouse()
            ctx.click(b, "LeftButton")
            return log
        end, toc), "returned [DCUUCC]")
    end)
    test("mouse inventory: " .. toc .. " reused pins replace and clear passthrough buttons", function()
        T.eq(ok(9, function(ctx)
            local b = CreateFrame("Button", nil, UIParent)
            local down, clicks = 0, 0
            b:SetScript("OnMouseDown", function() down = down + 1 end)
            b:SetScript("OnClick", function() clicks = clicks + 1 end)
            b:RegisterForClicks("AnyUp")
            local before = b:ShouldButtonPassThrough("RightButton")
            b:SetPassThroughButtons("RightButton", "MiddleButton")
            local during = J(before, b:ShouldButtonPassThrough("RightButton"), b:ShouldButtonPassThrough("MiddleButton"))
            ctx.click(b, "RightButton")
            b:SetPassThroughButtons("LeftButton")
            ctx.click(b, "RightButton")
            ctx.click(b, "LeftButton")
            b:SetPassThroughButtons()
            ctx.click(b, "LeftButton")
            return J(during, b:ShouldButtonPassThrough("LeftButton"), down, clicks)
        end, toc), "returned [false|true|true|false|2|2]")
    end)
    test("stacking inventory: " .. toc .. " raise and lower change mouse focus within one layer", function()
        T.eq(ok(9, function(ctx)
            local function make()
                local b = CreateFrame("Button", nil, UIParent)
                b:SetSize(60, 60)
                b:SetPoint("CENTER")
                return b
            end
            local a, b = make(), make()
            ctx.moveCursor(a)
            local initial = GetMouseFoci()[1] == b
            a:Raise()
            local raised = a:IsMouseMotionFocus()
            a:Lower()
            local lowered = GetMouseFoci()[1] == b
            b:Lower()
            local again = a:IsMouseMotionFocus()
            b:SetFrameLevel(a:GetFrameLevel() + 3)
            a:Raise()
            local higher = b:IsMouseMotionFocus()
            a:SetFrameStrata("DIALOG")
            a:Lower()
            return J(initial, raised, lowered, again, higher, a:IsMouseMotionFocus())
        end, toc), "returned [true|true|true|true|true|true]")
    end)
    test("mouse focus: " .. toc .. " a frame away from the cursor does not measure the other frames", function()
        T.eq(ok(9, function(ctx)
            local frames = {}
            for i = 1, 50 do
                frames[i] = CreateFrame("Button", nil, UIParent)
                frames[i]:SetSize(10, 10)
                frames[i]:SetPoint("TOPLEFT", UIParent, "TOPLEFT", (i - 1) * 12, 0)
            end
            ctx.moveCursor(frames[1])
            local work = package.loaded["checkthat.testWork"]
            local before = work.rectsComputed
            local away = frames[50]:IsMouseMotionFocus()
            local few = work.rectsComputed - before < 10
            return J(away, few, frames[1]:IsMouseMotionFocus())
        end, toc, {}), "returned [false|true|true]")
    end)
    test("stacking inventory: " .. toc .. " branches follow their parent and preserve sibling order", function()
        T.eq(ok(9, function(ctx)
            local function child(parent)
                local b = CreateFrame("Button", nil, parent)
                b:SetSize(60, 60)
                b:SetPoint("CENTER", UIParent)
                return b
            end
            local a, b = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
            local first, second, other = child(a), child(a), child(b)
            ctx.moveCursor(first)
            a:Raise()
            local raised = GetMouseFoci()[1] == second
            first:Raise()
            local sibling = first:IsMouseMotionFocus()
            a:Lower()
            local lowered = other:IsMouseMotionFocus()
            a:Raise()
            local restored = first:IsMouseMotionFocus()
            a:Hide()
            return J(raised, sibling, lowered, restored, other:IsMouseMotionFocus())
        end, toc), "returned [true|true|true|true|true]")
    end)
end

test("tracking inventory: quest, pin and vignette switch targets without duplicate events", function()
    T.eq(ok(9, function(ctx)
        local s = C_SuperTrack
        ctx.character({location = { mapID = 1411, x = .25, y = .5, maps = { [1411] = {
            pois = { { areaPoiID = 71, x = .4, y = .5, name = "Gate" } } } },
            vignettes = { { vignetteGUID = "Vignette-1", mapID = 1411, x = .8, y = .6, name = "Rare" } } } })
        local events = watch("SUPER_TRACKING_CHANGED")
        s.SetSuperTrackedQuestID(3)
        assert(s.IsSuperTrackingQuest())
        local pin = Enum.SuperTrackingMapPinType.AreaPOI
        s.SetSuperTrackedMapPin(pin, 71)
        s.SetSuperTrackedMapPin(pin, 71)
        s.ClearSuperTrackedContent()
        local a = J(s.IsSuperTrackingQuest(), s.IsSuperTrackingMapPin(), s.GetHighestPrioritySuperTrackingType(),
            J(s.GetSuperTrackedMapPin()), J(s.GetNextWaypointForMap(1411)))
        s.SetSuperTrackedVignette("Vignette-1")
        s.ClearSuperTrackedMapPin()
        local b = J(s.GetSuperTrackedVignette(), select("#", s.GetSuperTrackedMapPin()), s.GetHighestPrioritySuperTrackingType(),
            J(C_Navigation.GetNextWaypointForMap(1411)))
        s.ClearAllSuperTracked()
        s.ClearAllSuperTracked()
        return J(a, b, #events, s.IsSuperTrackingAnything(), s.GetSuperTrackedVignette())
    end, FOREVER), "returned [false|true|6|0|71|0.4|0.5|Gate|Vignette-1|0|7|0.8|0.6|Rare|4|false|nil]")
end)

test("tracking inventory: a ghost can navigate to the corpse", function()
    T.eq(ok(9, function(ctx)
        local s = C_SuperTrack
        ctx.character({ player = { ghost = true }, location = { mapID = 1411, x = .1, y = .2, corpse = { mapID = 1411, x = .25, y = .5 } } })
        local x, y = C_Navigation.GetNextWaypointForMap(1411)
        return J(s.IsSuperTrackingCorpse(), s.GetHighestPrioritySuperTrackingType(), s.IsSuperTrackingAnything(), x, y)
    end, FOREVER), "returned [true|2|true|0.25|0.5]")
end)

test("tracking inventory: content selection distinguishes target IDs from tracked IDs", function()
    T.eq(ok(9, function(ctx)
        local c, s = C_ContentTracking, C_SuperTrack
        local events = watch("CONTENT_TRACKING_UPDATE", "SUPER_TRACKING_CHANGED")
        local kind = Enum.ContentTrackingType.Appearance
        local first = c.StartTracking(kind, 17)
        local err = c.StartTracking(kind, 17)
        c.StartTracking(Enum.ContentTrackingType.Mount, 17)
        s.SetSuperTrackedContent(kind, 17)
        local a = J(first, err, #events, s.IsSuperTrackingContent(), s.GetHighestPrioritySuperTrackingType(), s.GetSuperTrackedContent())
        c.StopTracking(1, 17, Enum.ContentTrackingStopType.Manual)
        c.StopTracking(1, 17, Enum.ContentTrackingStopType.Manual)
        local b = J(s.IsSuperTrackingContent(), c.IsTracking(kind, 17), c.IsTracking(1, 17))
        local result = c.ToggleTracking(kind, 17, Enum.ContentTrackingStopType.Manual)
        return J(a, b, result, #events, events[1], s.IsSuperTrackingAnything(), select("#", s.GetSuperTrackedContent()))
    end, FOREVER), "returned [nil|2|3|true|4|0|17|true|true|false|nil|6|CONTENT_TRACKING_UPDATE|0|17|true|false|0]")
end)

test("tracking inventory: content routes, limits, pending data and returned copies", function()
    T.eq(ok(9, function(ctx)
        local c, s = C_ContentTracking, C_SuperTrack
        ctx.character({ location = { mapID = 1411, x = .1, y = .2 } })
        ctx.state({ contentTracking = { limit = 1, sourceTypes = { 1, 3 }, entries = { [1] = {
            [3] = { title = "Pony", targetType = 1, targetID = 41, mapID = 1412, x = .1, y = .8,
                waypoint = { mapID = 1411, x = .7, y = .2, waypointText = "Exit" } },
            [4] = { pending = true }, [5] = { trackable = false } } },
            targets = { [1] = { [41] = { text = "Buy", hyperlink = "Link" } } },
            vendors = { [3] = { creatureName = "Smith" } }, encounters = { [9] = { encounterName = "Boss" } } } })
        local types = c.GetCollectableSourceTypes()
        types[1] = 9
        local vendor = c.GetVendorTrackingInfo(3)
        vendor.creatureName = "Changed"
        local a = J(c.GetCollectableSourceTrackingEnabled(), c.GetCollectableSourceTypes()[1], c.GetVendorTrackingInfo(3).creatureName,
            c.GetEncounterTrackingInfo(9).encounterName, c.GetObjectiveText(1, 41), c.GetObjectiveText(1, 41, false), c.GetTitle(1, 3),
            c.GetCurrentTrackingTarget(1, 3))
        local b = J(c.IsTrackable(1, 5), c.StartTracking(1, 5), c.ToggleTracking(1, 3, 2), c.StartTracking(1, 4),
            J(c.IsNavigable(1, 3)), J(c.IsNavigable(1, 4)), J(c.GetBestMapForTrackable(1, 3)), c.GetBestMapForTrackable(1, 3, true))
        local result, rows = c.GetTrackablesOnMap(1, 1412)
        local r, nextPoint = c.GetNextWaypointForTrackable(1, 3, 1411)
        local route = J(result, #rows, rows[1].trackableID, rows[1].targetID, r, nextPoint.x, c.GetWaypointText(1, 3))
        nextPoint.x = 0
        s.SetSuperTrackedContent(1, 3)
        local nav = J(J(s.GetSuperTrackedItemName()), C_Navigation.GetNextWaypointForMap(1411))
        s.ClearSuperTrackedContent()
        return J(a, b, route, nav, s.IsSuperTrackingAnything(), c.IsTracking(1, 3), c.GetBestMapForTrackable(1, 66))
    end, FOREVER), "returned [true|1|Smith|Boss|Link|Buy|Pony|1|41|false|0|nil|1|0|true|1|false|0|1411|0|1412|0|1|3|41|0|0.7|Exit|Pony|Exit|0.7|0.2|Exit|false|true|2|nil]")
end)

test("item buttons census: overlay priority, quality override and clearing", function()
    T.eq(ok(9, function()
        local b = CreateFrame("ItemButton", "CTItemOverlay", UIParent)
        C_Item.IsCosmeticItem = function(id) return id == 123 end
        SetItemButtonOverlay(b, 123, 3)
        local initial = J(b.IconOverlay:GetAtlas(), b.IconOverlay:IsShown())
        b.isProfessionItem = true
        SetItemCraftingQualityOverlayOverride(b, { iconInventory = "CTQuality" })
        local overlay = b.ProfessionQualityOverlay
        local shown = J(overlay:GetAtlas(), overlay:IsShown())
        b.isCraftedItem = true
        b:UpdateCraftedProfessionsQualityShown()
        local hidden = overlay:IsShown()
        b.alwaysShowProfessionsQuality = true
        b:UpdateCraftedProfessionsQualityShown()
        local forced = overlay:IsShown()
        ClearItemButtonOverlay(b)
        return J(initial, shown, hidden, forced, overlay:IsShown(), b.IconOverlay:IsShown(), b.isProfessionItem)
    end, FOREVER), "returned [CosmeticIconFrame|true|CTQuality|true|false|true|false|false|false]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("item buttons census: " .. toc .. " count, bag threshold and stock", function()
        T.eq(ok(9, function()
            local b = CreateFrame("ItemButton", "CTItemStock", UIParent)
            b.minDisplayCount, b.maxDisplayCount = 2, 3
            SetItemButtonCount(b, 2)
            local first = b.Count:IsShown()
            SetItemButtonCount(b, 4)
            local high = J(b.count, b.Count:GetText(), b.Count:IsShown())
            SetItemButtonCount(b)
            local zero = J(b.count, b.Count:IsShown())
            b.isBag = true
            b:SetItemButtonCount(1)
            SetItemButtonStock(b, 5)
            local stock = J(b.numInStock, b.Stock:IsShown())
            SetItemButtonStock(b, 0)
            b:SetID(8)
            b:SetBagID(3)
            return J(first, high, zero, b.Count:GetText(), b.Count:IsShown(), stock, b.Stock:IsShown(), b:GetSlotAndBagID())
        end, toc), "returned [" .. tostring(toc == ERA) .. "|4|*|true|0|false|1|true|5|true|false|8|3]")
    end)
    test("item buttons census: " .. toc .. " empty background, coords and quality reset", function()
        T.eq(ok(9, function()
            local b = CreateFrame("ItemButton", "CTItemIcon", UIParent)
            b.icon:SetTexCoord(0.25, 0.75, 0.25, 0.75)
            SetItemButtonTexture(b, 134400)
            SetItemButtonDesaturated(b, true)
            local filled = J(GetItemButtonIconTexture(b) == b.icon, b.icon:GetTexture(), b.icon:IsDesaturated(), (b.icon:GetTexCoord()))
            b.emptyBackgroundTexture = 134401
            SetItemButtonTexture(b, nil)
            local empty = J(b.icon:IsShown(), b.icon:GetTexture())
            b.IconOverlay:Show()
            SetItemButtonQuality(b, 3)
            local quality = J(b.IconOverlay:IsShown(), b.IconBorder:IsShown())
            SetItemButtonQuality(b, nil)
            return J(filled, empty, quality, b.IconBorder:IsShown())
        end, toc), toc == ERA and "returned [true|134400|true|0.25|false|nil|false|false|false]"
            or "returned [true|134400|true|0|true|134401|false|true|false]")
    end)
    test("chat windows census: " .. toc .. " reserved slots and available windows are independent", function()
        T.eq(ok(9, function(ctx)
            local initial = J(C_ChatInfo.GetNumReservedChatWindows(), FCF_IsChatWindowIndexReserved(3),
                FCF_IsChatWindowIndexReserved(4), FCF_GetNextOpenChatWindowIndex())
            ctx.state({ chat = { reservedWindows = 5 } })
            local nextSlot = FCF_GetNextOpenChatWindowIndex()
            local f, slot = FCF_OpenNewWindow("Test")
            local seen = {}
            FCF_IterateActiveChatWindows(function(frame, index)
                seen[#seen + 1] = index
                return index == 2
            end)
            local active = FCF_IsChatWindowIndexActive(slot)
            FCF_Close(f)
            ctx.state({ chat = { reservedWindows = 10 } })
            return J(initial, nextSlot, slot, table.concat(seen, ","), active, FCF_CanOpenNewWindow(),
                select("#", FCF_GetNextOpenChatWindowIndex()))
        end, toc), "returned [3|true|false|4|6|" .. (toc == ERA and 4 or 6) .. "|1,2|true|false|1]")
    end)
    test("chat windows census: " .. toc .. " realm restrictions and temporary chat lockdown", function()
        T.eq(ok(9, function(ctx)
            local c, r = C_ChatInfo, Enum.SendAddonMessageResult
            local before = #ctx.addonSent()
            local idle = J(c.AreOutgoingAddonChatMessagesRestricted(), c.InChatMessagingLockdown(),
                c.SendAddonMessage("CT", "a", "PARTY") == r.AddOnMessageLockdown,
                C_BattleNet.SendGameData(42, "CT", "a") == r.AddOnMessageLockdown)
            ctx.state({ chat = { addonRestricted = false }, flags = { chatLockdown = true } })
            local temporary = J(c.AreOutgoingAddonChatMessagesRestricted(), c.InChatMessagingLockdown(),
                c.SendAddonMessageLogged("CT", "b", "PARTY") == r.AddOnMessageLockdown, #ctx.addonSent() - before)
            ctx.state({ flags = { chatLockdown = false } })
            local result = c.SendAddonMessage("CT", "c", "PARTY")
            return J(idle, temporary, result == r.Success, #ctx.addonSent() - before)
        end, toc), "returned [true|false|true|true|false|true|true|0|true|1]")
    end)
    test("incoming logged messages: " .. toc .. " respect prefix and event selection", function()
        T.eq(ok(9, function(ctx)
            local frame, got = CreateFrame("Frame"), {}
            frame:RegisterEvent("CHAT_MSG_ADDON")
            frame:RegisterEvent("CHAT_MSG_ADDON_LOGGED")
            frame:SetScript("OnEvent", function(_, event, ...)
                got[#got + 1] = event .. "/" .. table.concat({ ... }, "/")
            end)
            local msg = { prefix = "CTLogged", text = "Hello", distribution = "PARTY", sender = "Peer", logged = true }
            ctx.state({ incomingAddon = msg })
            C_ChatInfo.RegisterAddonMessagePrefix(msg.prefix)
            ctx.state({ incomingAddon = msg })
            msg.logged = 1
            assert(not pcall(ctx.state, { incomingAddon = msg }))
            return table.concat(got, ",")
        end, toc), "returned [CHAT_MSG_ADDON_LOGGED/CTLogged/Hello/PARTY/Peer//0/0//0]")
    end)
    test("incoming addon messages: " .. toc .. " delivery, registration and outbound isolation", function()
        T.eq(ok(9, function(ctx)
            local received, logged = {}, 0
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("CHAT_MSG_ADDON")
            frame:RegisterEvent("CHAT_MSG_ADDON_LOGGED")
            frame:SetScript("OnEvent", function(_, event, ...)
                if event == "CHAT_MSG_ADDON" then
                    received[#received + 1] = select("#", ...) .. ":" .. table.concat({ ... }, "/")
                else
                    logged = logged + 1
                end
            end)
            local message = { prefix = "CTReceive", text = "", distribution = "PARTY", sender = "Peer-Realm" }
            ctx.state({ incomingAddon = message })
            local beforeRegistration = #received
            C_ChatInfo.RegisterAddonMessagePrefix("CTReceive")
            ctx.state({ incomingAddon = message })
            ctx.state({ incomingAddon = {
                prefix = "CTReceive", text = "payload", distribution = "WHISPER", sender = "Peer-Realm",
                instanceID = 12,
            } })
            ctx.state({ incomingAddon = {
                prefix = "CTReceive", text = "reply", distribution = "WHISPER", sender = "Peer-Realm",
                target = "Explicit-Realm",
            } })
            local beforeSend = #ctx.addonSent()
            ctx.state({ chat = { addonRestricted = false } })
            C_ChatInfo.SendAddonMessage("CTReceive", "outbound", "PARTY")
            C_ChatInfo.SendAddonMessageLogged("CTReceive", "outbound", "PARTY")
            ctx.advance(0.1)
            frame:UnregisterEvent("CHAT_MSG_ADDON")
            ctx.state({ incomingAddon = message })
            return J(beforeRegistration, beforeSend, #ctx.addonSent(), logged, table.concat(received, ";"))
        end, toc), "returned [0|0|2|0|9:CTReceive//PARTY/Peer-Realm//0/0//0"
            .. ";9:CTReceive/payload/WHISPER/Peer-Realm/Peer-Realm/0/0//12"
            .. ";9:CTReceive/reply/WHISPER/Peer-Realm/Explicit-Realm/0/0//0]")
    end)
    test("incoming addon messages: " .. toc .. " invalid fields are rejected", function()
        T.eq(ok(9, function(ctx)
            local function rejects(message, field)
                local ok, err = pcall(ctx.state, { incomingAddon = message })
                return not ok and tostring(err):find("incomingAddon." .. field, 1, true) ~= nil
            end
            local function bad(field, value)
                local message = { prefix = "CTReceive", text = "", distribution = "PARTY", sender = "Peer-Realm" }
                message[field] = value
                return rejects(message, field)
            end
            return J(bad("prefix", {}), bad("prefix", string.rep("P", 17)), bad("text", nil),
                bad("text", string.rep("x", 256)), bad("text", "\0"), bad("distribution", "SYSTEM"), bad("sender", ""),
                bad("target", 2), bad("instanceID", math.huge), bad("event", "PLAYER_LOGIN"))
        end, toc), "returned [true|true|true|true|true|true|true|true|true|true]")
    end)
    test("chat windows census: " .. toc .. " allocation, defaults, dock order and close", function()
        local id = 4
        local font = toc == ERA and 14 or 18
        T.eq(ok(9, function()
            local f, i = FCF_OpenNewWindow("Loot")
            SetChatWindowSize(i, 0)
            local info = J(FCF_GetChatWindowInfo(i))
            local count = select("#", GetChatWindowMessages(i))
            FCF_UnDockFrame(f)
            local free = select(9, GetChatWindowInfo(i)) == nil
            FCF_DockFrame(f, 2)
            FCF_SetLocked(f, false)
            FCF_SelectDockFrame(f)
            local selected = SELECTED_CHAT_FRAME == f
            local pos = select(9, GetChatWindowInfo(i))
            local active = FCF_GetNumActiveChatFrames()
            FCF_Close(f)
            return J(i, f == FCF_GetChatFrameByID(i), info, count, free, selected, pos, f.isLocked, active,
                FCF_GetNumActiveChatFrames(), select("#", GetChatWindowMessages(i)), f:IsShown())
        end, toc), "returned [" .. id .. "|true|Loot|" .. font .. "|0|0|0|0.25|true|true|3|false|8|true|true|2|false|3|2|0|false]")
    end)

    test("chat windows census: " .. toc .. " subscriptions use the same channel and message state", function()
        T.eq(ok(9, function()
            local f, id = FCF_OpenNewWindow("Private", true)
            JoinPermanentChannel("RaidGroup", nil, id)
            f.channelList, f.zoneChannelList = { "RaidGroup" }, { 0 }
            local index = ChatFrame_RemoveChannel(f, "raidgroup")
            ChatFrame_AddMessageGroup(f, "SAY")
            ChatFrame_AddMessageGroup(f, "PARTY")
            ChatFrame_RemoveMessageGroup(f, "SAY")
            local left = J(GetChatWindowMessages(id))
            ChatFrame_RemoveAllMessageGroups(f)
            return J(index, f.channelList[1], f.zoneChannelList[1], select("#", GetChatWindowChannels(id)),
                left, select("#", GetChatWindowMessages(id)), GetChannelName("RaidGroup"))
        end, toc), "returned [1|nil|nil|0|PARTY|0|1|RaidGroup|0]")
    end)
    test("market census: " .. toc .. " token status, listed offsets and cached distributions", function()
        T.eq(ok(9, function(ctx)
            local w = C_WowTokenPublic
            ctx.state({ tokenMarket = { enabled = true, pollTimeSeconds = 45, balanceEnabled = true, price = 67,
                listings = { { itemID = 122270, buyoutPrice = 60, duration = 3 } }, distributionResult = 1 } })
            local got = watch("TOKEN_DISTRIBUTIONS_UPDATED")
            w.UpdateListedAuctionableTokens()
            w.UpdateTokenCount()
            ctx.advance(0)
            return J(J(w.GetCommerceSystemStatus()), w.GetNumListedAuctionableTokens(), J(w.GetListedAuctionableTokenInfo(1)),
                select("#", w.GetListedAuctionableTokenInfo(0)), w.IsAuctionableWowToken(122270), w.IsConsumableWowToken(122270),
                w.IsAuctionableWowToken(122284), w.IsConsumableWowToken(122284), ctx.state().tokenMarket.countRequested, #got, got[1])
        end, toc), "returned [true|45|true|1|122270|60|3|0|true|false|false|true|true|1|TOKEN_DISTRIBUTIONS_UPDATED|1]")
    end)

    if H.uiSourceDir(toc == ERA and "era" or "forever") then
        test("token sale: " .. toc .. " timed quote expires without a transaction", function()
            T.eq(ok(9, function(ctx)
                ctx.state({ tokenMarket = { enabled = true, price = 70000, priceLockDuration = 1 } })
                C_WowTokenUI.StartTokenSell("Item-1")
                ctx.advance(1.1)
                local shown = WowToken_IsWowTokenAuctionDialogShown()
                ctx.advance(1.1)
                return J(shown, WowToken_IsWowTokenAuctionDialogShown(), ctx.state().tokenMarket.pending)
            end, toc), "returned [true|false|nil]")
        end)
        test("token sale: " .. toc .. " stock dialog follows confirmation and auction close", function()
            T.eq(ok(9, function(ctx)
                ctx.state({ auctions = { open = true }, tokenMarket = { enabled = true, price = 70000, priceLockDuration = 10 } })
                C_WowTokenUI.StartTokenSell("Item-1")
                local shown = WowToken_IsWowTokenAuctionDialogShown()
                local close = CloseAuctionHouse or C_AuctionHouse.CloseAuctionHouse
                close()
                ctx.advance(0)
                return J(shown, WowToken_IsWowTokenAuctionDialogShown(), ctx.state().tokenMarket.pending)
            end, toc), "returned [true|false|nil]")
        end)
    end
    test("token sale: " .. toc .. " requests confirmation without posting or spending", function()
        T.eq(ok(9, function(ctx)
            local got = watch("TOKEN_SELL_CONFIRM_REQUIRED", "TOKEN_SELL_RESULT")
            local ui = C_WowTokenUI
            ctx.state({tokenMarket = { enabled = false }})
            ui.StartTokenSell("Item-1")
            ctx.state({tokenMarket = { enabled = true, displayInAH = true, price = 80, guaranteedPrice = 75 }})
            local money = GetMoney()
            ui.StartTokenSell("Item-1")
            ui.StartTokenSell("Item-2")
            local display = not ui.ShouldDisplayInAuctionHouse or ui.ShouldDisplayInAuctionHouse()
            return J(display, ctx.state().tokenMarket.sellGUID, C_WowTokenPublic.GetGuaranteedPrice(), GetMoney() == money,
                C_WowTokenPublic.GetNumListedAuctionableTokens(), table.concat(got, ","))
        end, toc), "returned [true|Item-1|75|true|0|TOKEN_SELL_RESULT|2,TOKEN_SELL_CONFIRM_REQUIRED,TOKEN_SELL_RESULT|7]")
    end)
    test("market census: " .. toc .. " token requests stop at confirmation and preserve the quoted price", function()
        T.eq(ok(9, function(ctx)
            local w = C_WowTokenPublic
            local got = watch("TOKEN_BUY_CONFIRM_REQUIRED", "TOKEN_BUY_RESULT")
            ctx.state({ tokenMarket = { enabled = false } })
            w.BuyToken()
            ctx.state({ tokenMarket = { enabled = true, price = 0 } })
            w.BuyToken()
            ctx.state({ tokenMarket = { enabled = true, price = 30, guaranteedPrice = 27 } })
            local money = GetMoney()
            w.BuyToken()
            w.BuyToken()
            ctx.advance(0)
            return J(w.GetCurrentMarketPrice(), w.GetGuaranteedPrice(), GetMoney() == money, #got, table.concat(got, ","))
        end, toc), "returned [30|27|true|4|TOKEN_BUY_RESULT|2,TOKEN_BUY_RESULT|4,TOKEN_BUY_CONFIRM_REQUIRED,TOKEN_BUY_RESULT|7]")
    end)

    test("market census: " .. toc .. " hot item identity, open and close", function()
        T.eq(ok(9, function(ctx)
            local b = C_BlackMarket
            ctx.state({ blackMarket = { open = true, hotID = 52, items = { { marketID = 71 }, { marketID = 52,
                name = "Crate", texture = 84, quantity = 2, itemType = "Box", usable = false, level = 5,
                sellerName = "Vendor", minBid = 10, minIncrement = 2, currBid = 20, numBids = 3, timeLeft = 4, link = "Loot", quality = 3 } } } })
            local got = watch("BLACK_MARKET_ITEM_UPDATE", "BLACK_MARKET_CLOSE")
            b.RequestItems()
            local hot = J(b.GetHotItem())
            local first = J(b.GetNumItems(), hot == J(b.GetItemInfoByIndex(2)), hot == J(b.GetItemInfoByID(52)),
                select("#", b.GetItemInfoByIndex(0)), select("#", b.GetItemInfoByID(2)))
            b.Close()
            b.Close()
            ctx.advance(0)
            return J(first, hot, b.GetNumItems(), select("#", b.GetHotItem()), table.concat(got, ","))
        end, toc), "returned [2|true|true|0|0|Crate|84|2|Box|false|5|nil|Vendor|10|2|20|false|3|4|Loot|52|3|0|0|BLACK_MARKET_ITEM_UPDATE,BLACK_MARKET_CLOSE]")
    end)

    test("market census: " .. toc .. " read-only, low, failed and accepted bids", function()
        T.eq(ok(9, function(ctx)
            local b = C_BlackMarket
            ctx.character({ money = 100 })
            local items = { { marketID = 7, minBid = 20, minIncrement = 3, bidResult = 0 },
                { marketID = 3, currBid = 11, minIncrement = 4, bidResult = 5 } }
            ctx.state({ blackMarket = { open = true, viewOnly = true, items = items } })
            local got = watch("BLACK_MARKET_BID_RESULT")
            b.ItemPlaceBid(7, 20)
            local blocked = J(b.IsViewOnly(), GetMoney())
            ctx.state({ blackMarket = { open = true, items = items } })
            b.ItemPlaceBid(7, 19)
            b.ItemPlaceBid(7, 101)
            b.ItemPlaceBid(3, 14)
            b.ItemPlaceBid(3, 15)
            b.ItemPlaceBid(7, 20)
            b.ItemPlaceBid(7, 23)
            ctx.advance(0)
            local price, high, bids = select(11, b.GetItemInfoByID(7))
            return J(blocked, GetMoney(), price, high, bids, table.concat(got, ","))
        end, toc), "returned [true|100|80|20|true|1|BLACK_MARKET_BID_RESULT|3|5,BLACK_MARKET_BID_RESULT|7|0]")
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("report census: " .. toc .. " player, chat line and language eligibility", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ chat = { lines = { [17] = { guid = "P" } }, reportable = { Q = false } },
                report = { language = { P = false } } })
            local r = C_ReportSystem
            return J(r.CanReportPlayer({ unit = "player" }), r.CanReportPlayer({ guid = "Q" }),
                r.CanReportPlayer({ chatLineID = 17 }), r.CanReportPlayerForLanguage({ chatLineID = 17 }),
                r.CanReportPlayerForLanguage({ guid = "R" }), r.CanReportPlayerForLanguage({ chatLineID = 19 }))
        end, toc), "returned [false|false|true|false|true|false]")
    end)

    test("report census: " .. toc .. " category order, labels and screenshot scope", function()
        T.eq(ok(9, function(ctx)
            local r, t = C_ReportSystem, Enum.ReportType
            ctx.state({ report = { categories = { [t.Chat] = { 0, 1 } },
                minors = { [t.Chat] = { [0] = { 4, 1 } } }, screenshots = { [t.HousingDecor] = { [4] = true } } } })
            local major = r.GetMajorCategoriesForReportType(t.Chat)
            local minor = r.GetMinorCategoriesForReportTypeAndMajorCategory(t.Chat, 0)
            major[1], minor[2] = 99, 99
            return J(table.concat(r.GetMajorCategoriesForReportType(t.Chat), ","),
                table.concat(r.GetMinorCategoriesForReportTypeAndMajorCategory(t.Chat, 0), ","),
                #r.GetMinorCategoriesForReportTypeAndMajorCategory(t.Chat, 1), r.GetMajorCategoryString(0),
                r.GetMinorCategoryString(1), r.GetMinorCategoryString(32), r.RequiresScreenshotForReportType(t.Chat, 4),
                r.RequiresScreenshotForReportType(t.HousingDecor, 4))
        end, toc), "returned [0,1|4,1|0|REPORTING_MAJOR_CATEGORY_INAPPROPRIATE_COMMUNICATION|REPORTING_MINOR_CATEGORY_TEXT_CHAT|REPORTING_MINOR_CATEGORY_BLOCKING_PROG|false|true]")
    end)

    test("report census: " .. toc .. " preview only after ready and no addon submissions", function()
        T.eq(ok(9, function(ctx)
            local r = C_ReportSystem
            ctx.state({ report = { texture = 12345 } })
            local events = watch("REPORT_SCREENSHOT_READY", "REPORT_PLAYER_RESULT")
            local tex = CreateFrame("Frame"):CreateTexture()
            tex:SetTexture(42)
            r.TakeReportScreenshot()
            r.SetScreenshotPreviewTexture(tex)
            local before = J(tex:GetTexture(), #events)
            ctx.advance(0)
            r.SetScreenshotPreviewTexture(tex)
            local allowed = pcall(r.SendReport, { reportType = 0 }, { guid = "P" })
            r.ReportServerLag()
            if C_ChatInfo.ReportServerLag then C_ChatInfo.ReportServerLag() else r.ReportServerLag() end
            r.ReportStuckInCombat()
            ctx.advance(0)
            return J(before, tex:GetTexture(), #events, events[1], allowed, ctx.state().chat.lagReports, ctx.state().report.stuckReports)
        end, toc), "returned [42|0|12345|1|REPORT_SCREENSHOT_READY|false|2|1]")
    end)

    test("report census: " .. toc .. " opt out and account restrictions remain separate", function()
        T.eq(ok(9, function(ctx)
            local s = C_SocialRestrictions
            local events = watch("CHAT_DISABLED_CHANGED", "CHAT_DISABLED_CHANGE_FAILED")
            local open = J(s.CanSendChat(), s.CanReceiveChat())
            s.SetChatDisabled(true)
            s.SetChatDisabled(true)
            ctx.advance(0)
            local opted = J(s.IsChatDisabled(), s.CanSendChat(), s.CanReceiveChat())
            ctx.state({ social = { muted = true } })
            s.SetChatDisabled(true)
            s.AcknowledgeRegionalChatDisabled()
            ctx.advance(0)
            return J(open, opted, s.IsMuted(), s.IsChatDisabled(), s.CanReceiveChat(), ctx.state().social.regionalAcknowledged,
                #events, events[1], events[2])
        end, toc), "returned [true|true|true|false|false|true|false|false|true|2|CHAT_DISABLED_CHANGED|true|CHAT_DISABLED_CHANGE_FAILED|false]")
    end)

    test("report census: " .. toc .. " outbound limits and fixture reset", function()
        T.eq(ok(9, function(ctx)
            local s = C_SocialRestrictions
            ctx.state({ social = { silenced = true, squelched = true } })
            local limited = J(s.IsSilenced(), s.IsSquelched(), s.CanReceiveChat(), s.CanSendChat())
            ctx.state({ social = false })
            return J(limited, s.IsSilenced(), s.IsSquelched(), s.CanSendChat())
        end, toc), "returned [true|true|true|false|false|false|true]")
    end)
end

test("report census: Forever age acknowledgement does not lift restrictions", function()
    T.eq(ok(9, function(ctx)
        local s = C_SocialRestrictions
        ctx.state({ social = { ageRestricted = true, minor = true, friendsDisabled = true } })
        s.AcknowledgeAgeVerificationRestriction()
        return J(ctx.state().social.ageAcknowledged, s.IsAgeVerificationRestricted(), s.IsAgeVerificationRestrictedMinor(),
            s.IsFriendsDisabled(), s.CanReceiveChat(), s.CanSendChat(), s.IsChatDisabled())
    end, FOREVER), "returned [true|true|true|true|false|false|false]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("action bindings census: " .. toc .. " pet commands differ from pet spell IDs", function()
        T.eq(ok(9, function(ctx)
            local c = C_ActionBar
            ctx.character({ actionbars = { [7] = { type = "petaction", id = 6 }, [3] = { type = "petaction", id = 6 },
                [4] = { type = "spell", id = 6 } }, pet = { name = "Cat", actions = { [2] = { actionID = 6, spellID = 9 } } } })
            local rows = c.FindPetActionButtons(6)
            rows[1] = 99
            return J(table.concat(c.FindPetActionButtons(6), ","), c.HasPetActionButtons(6), c.GetPetActionPetBarIndices(6)[1],
                c.HasPetActionPetBarIndices(9), c.HasSpellActionButtons(6), select("#", c.FindPetActionButtons(9)))
        end, toc), "returned [3,7|true|2|false|true|0]")
    end)
    test("action bindings census: " .. toc .. " action properties, cooldown and override bars", function()
        T.eq(ok(9, function(ctx)
            local c = C_ActionBar
            ctx.character({ player = { actionBar = { override = true, showHealth = true, showMana = false } },
                actionbars = { [1] = { type = "item", id = 118, professionQuality = 4, onEquipSpellID = 92, helpful = true },
                    [2] = { type = "spell", id = 133, harmful = true, lossOfControl = { startTime = 7, duration = 3 } },
                    [3] = { type = "macro", id = 1, text = "Test" } } })
            return J(c.GetProfessionQuality(1), c.GetItemActionOnEquipSpellID(1), c.IsHelpfulAction(1), c.IsHarmfulAction(2),
                c.IsHelpfulAction(55), c.UsesActionText(3), c.UsesActionText(2), c.ShouldOverrideBarShowHealthBar(),
                c.ShouldOverrideBarShowManaBar(), select("#", c.GetActionLossOfControlCooldown(55)), c.GetActionLossOfControlCooldown(2))
        end, toc), "returned [4|92|true|true|false|true|false|true|false|2|7|3]")
    end)
    test("action bindings census: " .. toc .. " contexts and search metadata are independent", function()
        T.eq(ok(9, function(ctx)
            local k = C_KeyBindings
            ctx.character({ bindings = { list = { { command = "BASE", key1 = "H" },
                { command = "EDIT", context = 1, key1 = "H", searchTags = { "Build" }, customBindingType = 0 } } } })
            local tags = k.GetSearchTagsForAction("EDIT")
            tags[1] = "changed"
            local info = J(k.GetBindingIndex("EDIT"), k.GetBindingContextForAction("EDIT"), k.GetCustomBindingType(2),
                k.GetSearchTagsForAction("EDIT")[1], k.GetBindingIndex("UNKNOWN"), GetBindingAction("H"))
            k.ActivateBindingContext(1)
            local active = J(k.IsBindingContextActive(1), GetBindingAction("H"), k.GetBindingByKey("H", 0))
            SetBinding("H", "MOVE", 1)
            local rebound = J(GetBindingAction("H"), GetBindingKey("MOVE", nil, 1))
            k.DeactivateBindingContext(1)
            return J(info, active, rebound, k.IsBindingContextActive(1), GetBindingAction("H"))
        end, toc), "returned [2|1|0|Build|nil|BASE|true|EDIT|BASE|MOVE|H|false|BASE]")
    end)
    test("action bindings census: " .. toc .. " only selectable movement styles update A and D", function()
        T.eq(ok(9, function(ctx)
            local k, e = C_KeyBindings, Enum.TurnStrafeStyle
            k.SetTurnStrafeStyle(e.Legacy)
            k.UpdateTurnStrafeBindingsForCharacter()
            local initial = J(GetBindingAction("A"), GetBindingAction("D"))
            k.SetTurnStrafeStyle(e.Modern)
            k.SetTurnStrafeStyle(e.Custom)
            k.UpdateTurnStrafeBindingsForCharacter()
            return J(initial, k.GetTurnStrafeStyle() == e.Modern, GetBindingAction("A"), GetBindingAction("D"))
        end, toc), "returned [TURNLEFT|TURNRIGHT|true|STRAFELEFT|STRAFERIGHT]")
    end)
end

test("action bindings census: Forever filters device sets and refreshes only requested slots", function()
    T.eq(ok(9, function(ctx)
        local c, set = C_ActionBar, Enum.ActionBarSet
        ctx.character({ actionbars = { [1] = { type = "flyout", id = 9 }, [2] = { type = "flyout", id = 9, barSet = set.Gamepad },
            [3] = { type = "spell", id = 133, interrupt = true, bonusBarIndex = 4, highestRank = false },
            [4] = { type = "macro", id = 1 }, [5] = { type = "macro", id = 2 } },
            macros = { { name = "Good", body = "#showtooltip Fireball\n/cast Fireball" },
                { name = "Other", body = "/say #showtooltip" } } })
        local got = watch("ACTIONBAR_SLOT_CHANGED")
        c.ForceUpdateAction(1, true)
        c.ForceUpdateAction(3, false)
        ctx.advance(0)
        return J(c.FindFlyoutActionButtons(9, set.Gamepad)[1], c.HasFlyoutActionButtons(9, set.None),
            c.HasSpellActionButtons(133, set.Gamepad), c.GetBonusBarIndexForSlot(3), c.IsInterruptAction(3),
            c.IsHighestSpellRank(133), c.IsMacroActionWithShowTooltip(4), c.IsMacroActionWithShowTooltip(5), #got, got[1])
    end, FOREVER), "returned [2|false|false|4|true|false|true|false|1|ACTIONBAR_SLOT_CHANGED|3]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("character services: " .. toc .. " display records and boost selection are independent", function()
        T.eq(ok(9, function(ctx)
            local c = C_CharacterServices
            ctx.state({ characterServices = { display = { { serviceID = 2, priority = 3 }, { serviceID = 1, priority = 1, isVAS = true } },
                boosts = { [2] = { flowTitle = "Up" } }, services = { [1] = { flowTitle = "Move" } }, activeBoost = 2 } })
            local rows = c.GetCharacterServiceDisplayInfo()
            rows[1].serviceID = 0
            c.SetAutomaticBoost(0)
            c.SetAutomaticBoostCharacter("G")
            local a = J(c.GetCharacterServiceDisplayInfo()[1].serviceID, c.GetCharacterServiceDisplayData(2).flowTitle,
                c.GetCharacterServiceDisplayDataByVASType(1).flowTitle, c.GetCharacterServiceDisplayData(1),
                c.GetActiveCharacterUpgradeBoostType(), c.GetAutomaticBoost(), c.GetAutomaticBoostCharacter())
            c.SetAutomaticBoost(nil)
            c.SetAutomaticBoostCharacter(nil)
            return J(a, c.GetAutomaticBoost(), c.GetAutomaticBoostCharacter(), c.CapitalizeCharName("mIXeD"))
        end, toc), "returned [2|Up|Move|nil|2|0|G|nil|nil|Mixed]")
    end)

    test("character services: " .. toc .. " class trial and unrevoke use remaining boost counts", function()
        T.eq(ok(9, function(ctx)
            local c, u = C_CharacterServices, C_SharedCharacterServices
            ctx.state({ characterServices = { trialBoost = 2, unrevokeBoost = 2, upgrades = { [2] = { amount = 1, purchaseID = 17 } } } })
            u.GetUpgradeDistributions()[2].amount = 0
            local before = J(c.GetActiveClassTrialBoostType(), c.HasRequiredBoostForClassTrial(), c.HasRequiredBoostForUnrevoke())
            c.AssignUpgradeDistribution("G", 0, 0, 0, 2, 0)
            c.AssignUpgradeDistribution("G", 0, 0, 0, 2, 0)
            return J(before, c.HasRequiredBoostForClassTrial(), c.HasRequiredBoostForUnrevoke(), u.GetUpgradeDistributions()[2].amount,
                u.IsPurchaseIDPendingUpgrade(17), u.IsPurchaseIDPendingUpgrade(18))
        end, toc), "returned [2|true|true|2|false|false|0|true|false]")
    end)

    test("character services: " .. toc .. " validation, rejection and confirmed assignment", function()
        T.eq(ok(9, function(ctx)
            local c = C_CharacterServices
            local offline = c.AssignNameChangeDistribution("G", "Target", "", true, 7)
            ctx.state({ characterServices = { distributions = { { serviceType = 7, amount = 1, storeError = 4 },
                { serviceType = 8, amount = 1 }, { serviceType = 9, amount = 1, inReview = true } } } })
            local events = watch("ASSIGN_VAS_RESPONSE")
            local a = J(offline, c.AssignNameChangeDistribution("G", "Target", "", false, 7),
                c.AssignRaceOrFactionChangeDistribution("G", "", "", true, 8),
                c.AssignRaceOrFactionChangeDistribution("G", "", "", true, 9), c.GetVASDistributions()[2].amount)
            c.AssignRaceOrFactionChangeDistribution("G", "Name", "", false, 8)
            local repeated = c.AssignRaceOrFactionChangeDistribution("G", "Name", "", false, 8)
            ctx.advance(0)
            return J(a, repeated, c.GetVASDistributions()[1].amount, c.GetVASDistributions()[2].amount, #events, events[1])
        end, toc), "returned [true|false|false|true|1|true|1|0|3|ASSIGN_VAS_RESPONSE|4|0]")
    end)

    test("character services: " .. toc .. " promotional and expansion notices stay separate", function()
        T.eq(ok(9, function(ctx)
            local u = C_SharedCharacterServices
            ctx.state({ characterServices = { promotional = true, controlPopup = true } })
            local before = J(u.HasFreePromotionalUpgrade(), u.HasSeenFreePromotionalUpgradePopup(), C_CharacterServicesPublic.ShouldSeeControlPopup())
            u.SetPromotionalPopupSeen(true)
            u.SetCharacterUpgradePopupSeen(6)
            u.SetExpansionTrialPopupSeen(8)
            local after = J(u.HasSeenFreePromotionalUpgradePopup(), u.GetLastSeenCharacterUpgradePopup(), u.GetLastSeenExpansionTrialPopup())
            ctx.state({ characterServices = false })
            return J(before, after, u.GetLastSeenCharacterUpgradePopup(), u.HasSeenFreePromotionalUpgradePopup())
        end, toc), "returned [true|false|true|true|6|8|0|false]")
    end)
end

test("character services: Forever transfer destinations and validation parameter positions", function()
    T.eq(ok(9, function(ctx)
        local c = C_CharacterServices
        ctx.state({ characterServices = { transfers = { PCT = 1, HCT = 2, FCM = 3 }, paidDestinations = { { superDistrictID = 40 } },
            hardcoreDestinations = { { superDistrictID = 41 } }, realmless = true, betweenAccounts = true,
            distributions = { { serviceType = 1, amount = 1 }, { serviceType = 2, amount = 1 }, { serviceType = 3, amount = 1 } } } })
        local a = J(c.IsRealmlessRealmSelectionEnabled(), c.ArePaidCharacterTransfersBetweenBnetAccountsEnabled(),
            c.GetPaidCharacterTransferSuperDistrictDestinations()[1].superDistrictID,
            c.GetHardcoreTransferSuperDistrictDestinations()[1].superDistrictID,
            c.AssignPCTDistribution(1, "G", 2, "A", "B", 40, true), c.AssignHCTDistribution(1, "G", 41, false),
            c.AssignFCMDistribution(1, "G", 2, "A", "B", false))
        local rows = c.GetVASDistributions()
        return J(a, rows[1].amount, rows[2].amount, rows[3].amount)
    end, FOREVER), "returned [true|true|40|41|false|false|false|1|0|0]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("account shop census: " .. toc .. " ordered storefront snapshots and unavailable items", function()
        T.eq(ok(9, function(ctx)
            local a = C_AccountStore
            ctx.state({ accountStore = { stores = { [3] = { state = 2, currencyID = 1, categoryIDs = { 4, 2 } } },
                categories = { [4] = { name = "A", itemIDs = { 8, 5 } } }, items = { [8] = { price = 5, currencyID = 1 } },
                currencies = { [1] = { amount = 12 } } } })
            local events = watch("ACCOUNT_STORE_FRONT_UPDATED")
            a.RequestStoreFrontInfoUpdate(3)
            ctx.advance(0)
            a.GetCategoryItems(4)[1] = 1
            a.GetCurrencyInfo(1).amount = 0
            return J(a.GetCategories(3)[1], a.GetCategoryItems(4)[1], a.GetCategoryInfo(4).name,
                a.GetCurrencyIDForStore(3), a.GetStoreFrontState(3), a.GetStoreFrontState(99),
                a.BeginPurchase(8), a.GetCurrencyAvailable(1), a.GetItemInfo(5) == nil, events[1])
        end, toc), "returned [4|8|A|1|2|1|false|12|true|ACCOUNT_STORE_FRONT_UPDATED|3]")
    end)
    test("account shop census: " .. toc .. " balance, duplicate purchase and refund expiry", function()
        T.eq(ok(9, function(ctx)
            local a = C_AccountStore
            ctx.state({ accountStore = { stores = { [3] = { state = 0, categoryIDs = { 4 } } },
                categories = { [4] = { itemIDs = { 8, 5 } } }, items = {
                    [8] = { price = 5, currencyID = 1 }, [5] = { price = 7, currencyID = 1 } },
                currencies = { [1] = { amount = 8 } }, refundSeconds = 5 } })
            local before = J(a.BeginPurchase(8), a.GetItemInfo(8).status, a.BeginPurchase(8), a.BeginPurchase(5),
                a.GetCurrencyAvailable(1), a.RefundItem(8), a.GetCurrencyAvailable(1), a.BeginPurchase(5))
            ctx.advance(2)
            local time = a.GetItemInfo(5).refundSecondsRemaining
            ctx.advance(4)
            return J(before, time, a.RefundItem(5), a.GetItemInfo(5).status, a.GetCurrencyInfo(1).amount)
        end, toc), "returned [true|2|false|false|3|true|8|true|3|false|3|1]")
    end)
end

test("account shop census: Forever hold, freeze and close preserve frozen item", function()
    T.eq(ok(9, function(ctx)
        local p = C_PerksProgram
        ctx.state({ perks = { open = true, categoryIDs = { 3 }, categories = { [3] = { displayName = "Pet" } },
            vendorItemIDs = { 9, 7 }, items = { [9] = { timeRemaining = 2 }, [7] = { isPurchasePending = true } } } })
        local before = J(select("#", p.GetFrozenPerksVendorItemInfo()), p.GetAvailableCategoryIDs()[1],
            p.GetCategoryInfo(3).displayName, p.GetAvailableVendorItemIDs()[2])
        p.PickupPerksVendorItem(9)
        p.SetFrozenPerksVendorItem()
        p.PickupPerksVendorItem(7)
        p.SetFrozenPerksVendorItem()
        ctx.advance(3)
        p.CloseInteraction()
        return J(before, p.GetDraggedPerksVendorItem(), p.GetTimeRemaining(9), p.GetFrozenPerksVendorItemInfo().perksVendorItemID,
            p.IsFrozenPerksVendorItem(9))
    end, FOREVER), "returned [0|3|Pet|7|0|0|9|true]")
end)

test("account shop census: Forever cart is atomic and a refund cannot be replayed", function()
    T.eq(ok(9, function(ctx)
        local p = C_PerksProgram
        ctx.state({ perks = { open = true, currency = 10, refundSeconds = 8, vendorItemIDs = { 1, 2, 3 },
            items = { [1] = { price = 4 }, [2] = { price = 6 }, [3] = { price = 9 } } } })
        local events = watch("PERKS_PROGRAM_RESULT_ERROR", "PERKS_PROGRAM_REFUND_SUCCESS")
        p.RequestCartCheckout({ 1, 3 })
        p.RequestCartCheckout({ 1, 1 })
        local before = J(p.GetCurrencyAmount(), p.GetVendorItemInfo(1).purchased)
        p.RequestCartCheckout({ 1, 2 })
        ctx.advance(3)
        local bought = J(p.GetCurrencyAmount(), p.GetVendorItemInfo(2).purchased, p.GetVendorItemInfoRefundTimeLeft(2))
        p.RequestRefund(2)
        p.RequestRefund(2)
        ctx.advance(0)
        return J(before, bought, p.GetCurrencyAmount(), #events, events[3])
    end, FOREVER), "returned [10|false|0|true|5|6|4|PERKS_PROGRAM_REFUND_SUCCESS|2]")
end)

test("account shop census: Forever previews and chest queries cannot change currency", function()
    T.eq(ok(9, function(ctx)
        local p = C_PerksProgram
        ctx.state({ perks = { open = true, currency = 10, attackAnim = true, displays = { [2] = { overrideModelSceneID = 12 } },
            pendingRewards = { { rewardAmount = 10 } }, vendorItemIDs = { 4 }, items = { [4] = { price = 5, timeRemaining = 2 } } } })
        local events = watch("CHEST_REWARDS_UPDATED_FROM_SERVER")
        p.RequestPendingChestRewards()
        p.GetPendingChestRewards()[1].rewardAmount = 99
        p.PickupPerksVendorItem(4)
        p.ResetHeldItemDragAndDrop()
        p.ItemSelectedTelemetry(4)
        ctx.advance(3)
        p.RequestPurchase(4)
        return J(p.GetPendingChestRewards()[1].rewardAmount, p.GetCurrencyAmount(), p.GetDraggedPerksVendorItem(),
            p.IsAttackAnimToggleEnabled(), p.IsMountSpecialAnimToggleEnabled(), p.GetPerksProgramItemDisplayInfo(2).overrideModelSceneID,
            ctx.state().perks.selected, #events)
    end, FOREVER), "returned [10|10|0|true|false|12|4|1]")
end)

test("character services: Era display order sorts by priority without mutating input", function()
    T.eq(ok(9, function(ctx)
        local c = C_CharacterServices
        ctx.state({ characterServices = { display = { { serviceID = 1, priority = 4 }, { serviceID = 2, priority = 1 } } } })
        return J(c.GetCharacterServiceDisplayOrder()[1].serviceID, c.GetCharacterServiceDisplayInfo()[1].serviceID)
    end, ERA), "returned [2|1]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("catalog shop: " .. toc .. " disabled services and fetch failure", function()
        T.eq(ok(9, function(ctx)
            local c = C_CatalogShop
            ctx.state({ catalogShop = { enabled = false, categories = { { ID = 4 } }, products = { [9] = {} } } })
            local off = J(c.IsShop2Enabled(), #c.GetAvailableCategoryIDs(), c.GetProductInfo(9) == nil, c.PurchaseProduct(9))
            ctx.state({ catalogShop = { enabled = true, sessionID = "s", failure = { 4, 87 } } })
            local events = watch("CATALOG_SHOP_FETCH_FAILURE")
            local id = c.OpenCatalogShopInteractionFromShop()
            ctx.advance(0)
            return J(off, id, events[1], c.GetFailureInfo())
        end, toc), "returned [false|0|true|false|s|CATALOG_SHOP_FETCH_FAILURE|s|4|87]")
    end)

    test("catalog shop: " .. toc .. " ordered categories, scoped sections and bundle copies", function()
        T.eq(ok(9, function(ctx)
            local c = C_CatalogShop
            ctx.state({ catalogShop = { enabled = true, categories = {
                { ID = 5, sections = { { ID = 6, productIDs = { 3, 7 }, sortOrder = { [7] = 0 } }, { ID = 8, productIDs = { 3 } } } },
                { ID = 4, productIDs = { 7 } } }, bundles = { [3] = { { childProductID = 7, quantityInBundle = 4 } } },
                products = { [7] = { name = "lamp" } }, displays = { [7] = { itemID = 9 } }, races = { { raceID = 2 } },
                spellVisuals = { [99] = { animID = 8 } }, newProducts = { 3 } } })
            c.GetProductInfo(7).name = "other"
            c.GetProductIDsForBundle(3)[1].childProductID = 1
            return J(c.GetAvailableCategoryIDs()[2], c.GetCategoryInfo(4).ID, c.GetSectionIDsForCategory(5)[1],
                c.GetCategorySectionInfo(4, 6) == nil, c.GetProductIDsForCategorySection(5, 6)[2],
                #c.GetProductIDsForCategory(5), c.GetFirstCategoryByProductID(7).ID, c.GetProductSortOrder(5, 6, 7),
                c.IsProductIncludedInAnyBundle(7), c.GetProductInfo(7).name, c.GetCatalogShopProductDisplayInfo(7).itemID,
                c.GetAvailableTransmogRaceInfos()[1].raceID, c.GetSpellVisualInfoForMount(99).animID, c.HasNewProducts(), c.GetNewProducts()[1])
        end, toc), "returned [4|4|6|true|7|2|5|0|true|lamp|9|2|8|true|3]")
    end)

    test("catalog shop: " .. toc .. " top up chooses smallest sufficient currency pack", function()
        T.eq(ok(9, function(ctx)
            local c = C_CatalogShop
            ctx.state({ catalogShop = { enabled = true, balances = { H = 0 }, vcProducts = { { vcProductID = 3 }, { vcProductID = 4 } },
                products = { [3] = { virtualCurrencies = { { amount = 200, currencyCode = "H" } } },
                    [4] = { virtualCurrencies = { { amount = 100, currencyCode = "H" } } } } } })
            local events = watch("CATALOG_SHOP_VIRTUAL_CURRENCY_BALANCE_UPDATE", "CATALOG_SHOP_VIRTUAL_CURRENCY_BALANCE_UPDATE_FAILURE")
            c.RefreshVirtualCurrencyBalance("H")
            c.RefreshVirtualCurrencyBalance("X")
            c.StartHousingVCPurchaseConfirmation(4)
            ctx.advance(0)
            return J(type(c.GetVirtualCurrencyBalance("H")), #c.GetVCProductInfos(), c.FindBestCurrencyProductForNeededAmount("H", 100),
                c.FindBestCurrencyProductForNeededAmount("X", 1) == nil, ctx.state().catalogShop.confirmVC, #events, events[1], events[2])
        end, toc), "returned [string|2|4|true|4|2|CATALOG_SHOP_VIRTUAL_CURRENCY_BALANCE_UPDATE|H|0|CATALOG_SHOP_VIRTUAL_CURRENCY_BALANCE_UPDATE_FAILURE|X]")
    end)

    test("catalog shop: " .. toc .. " confirmations and telemetry stay local to an open session", function()
        T.eq(ok(9, function(ctx)
            local c = C_CatalogShop
            ctx.state({ catalogShop = { enabled = true, housingWarning = true, sessionID = "house", products = { [1] = {} } } })
            local id = c.OpenCatalogShopInteractionFromHouse()
            c.ProductDisplayedTelemetry(3, 2, 1)
            c.ProductSelectedTelemetry(3, 2, 1, false)
            c.OnLegalDisclaimerClicked(1)
            c.OnLegalPersonalizedOptOutClicked()
            c.ConfirmHousingPurchase({ 1, 1 })
            local shop = ctx.state().catalogShop
            local a = J(id, c.ShouldShowHousingWarning(), shop.session.source, #shop.session.actions, #shop.confirmProducts,
                c.GetProductInfo(1).isPurchasePending == true)
            c.CloseCatalogShopInteraction()
            return J(a, ctx.state().catalogShop.session == nil, ctx.state().catalogShop.confirmProducts == nil)
        end, toc), "returned [house|true|house|4|2|false|true|true]")
    end)

    test("catalog shop: " .. toc .. " validate whole cart before queuing pending products", function()
        T.eq(ok(9, function(ctx)
            local c = C_CatalogShop
            ctx.state({ catalogShop = { enabled = true, products = { [1] = {}, [2] = { isFullyOwned = true }, [3] = {} },
                availability = { [3] = 2 } } })
            local got = watch("CATALOG_SHOP_ADD_PENDING_PRODUCT")
            local a = J(c.BulkPurchaseProducts({ 1, 2 }), c.PurchaseProduct(1), c.PurchaseProduct(1), c.PurchaseProduct(5))
            ctx.advance(3)
            return J(a, #got, got[1], c.GetProductInfo(1).isPurchasePending, c.GetProductAvailabilityTimeRemainingSecs(3), c.PurchaseProduct(3))
        end, toc), "returned [false|true|false|false|1|CATALOG_SHOP_ADD_PENDING_PRODUCT|1|true|0|false]")
    end)

    test("catalog shop: " .. toc .. " refundable decor filter respects expiry and server outcome", function()
        T.eq(ok(9, function(ctx)
            local c = C_CatalogShop
            ctx.state({ catalogShop = { enabled = true, refundResult = 0, refunds = {
                { productID = 7, decorGUID = "A", timeRemainingSeconds = 8 }, { productID = 8, decorGUID = "B", timeRemainingSeconds = 3 } } } })
            ctx.advance(1)
            local rows, left = c.GetRefundableDecors(7)
            local events = watch("BULK_REFUND_RESULT_RECEIVED", "CATALOG_SHOP_REFUNDABLE_DECORS_UPDATED")
            c.RefreshRefundableDecors()
            c.BulkRefundDecors({ "A", "missing" })
            local before = #c.GetRefundableDecors()
            c.BulkRefundDecors({ "A" })
            ctx.advance(3)
            return J(#rows, left, before, #c.GetRefundableDecors(), #events, events[2], events[3])
        end, toc), "returned [1|7|2|0|4|BULK_REFUND_RESULT_RECEIVED|2|BULK_REFUND_RESULT_RECEIVED|0]")
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("housing decor: " .. toc .. " disabled services hide injected stock and selected instances", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ housing = { inside = true, editorMode = 1, catalog = { entries = { { recordID = 11, name = "Lamp" } } },
                selectedDecorGUID = "L", decor = { L = { decorID = 11 } } } })
            local c, d = C_HousingCatalog, C_HousingDecor
            d.SetGridVisible(true)
            return J(c.GetCatalogEntryInfoByRecordID(1, 11) == nil, d.GetNumDecorPlaced(), d.IsDecorSelected(),
                d.IsGridVisible(), d.GetSpentPlacementBudget() == nil, #c.SearchCatalogCategories({}))
        end, toc), "returned [true|0|false|false|true|0]")
    end)
    test("housing decor: " .. toc .. " typed catalog variants, filters, copies and storage destruction", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ housing = { enabled = true, catalog = { categories = { [3] = { name = "Lights" } },
                subcategories = { [5] = { name = "Small", parentCategoryID = 3 } }, entries = {
                { recordID = 9, entryType = 2, name = "Room" },
                { recordID = 9, itemID = 22, name = "Lamp", categoryIDs = { 3 }, subcategoryIDs = { 5 },
                    variants = { { variantIdentifier = 7, numStored = 2 }, { variantIdentifier = 8, numStored = 1, exempt = true } } } } } } })
            local c = C_HousingCatalog
            local id = { recordID = 9, entryType = 1, variantIdentifier = 7 }
            c.GetCatalogEntryInfo(id).name = "Changed"
            local a = J(c.GetCatalogEntryInfoByItem("item:22").name, c.GetCatalogEntryInfoByRecordID(2, 9).name,
                c.GetCatalogEntryInfo(id).totalNumStored, #c.GetAllVariantInfosForEntry(id), c.GetDestroyableInstanceCount(id),
                J(c.GetCatalogCategoryAndSubcategoryNames(5)), c.GetDecorTotalOwnedCount())
            local search = c.CreateCatalogSearcher()
            search:SetSearchText("lam"); search:SetStoredOnly(true); search:RunSearch()
            local b = J(#search:GetCatalogSearchResults(), search:GetSearchCount(), c.SearchCatalogCategories({ withStoredEntriesOnly = true })[1])
            c.DestroyEntry(id, true)
            search:RunSearch()
            return J(a, b, c.CanDestroyEntry(id), search:GetSearchCount(), c.GetDecorTotalOwnedCount())
        end, toc), "returned [Lamp|Room|3|2|2|Lights|Small|3|1|2|3|3|false|1|1|1]")
    end)
    test("housing decor: " .. toc .. " basic placement checks budget and returns removed items to storage", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ housing = { enabled = true, inside = true, houseGUID = "H", editorMode = 1, currentRoomGUID = "R",
                maxBudgets = { interior = { [1] = 3 } }, catalog = { entries = { { recordID = 9, name = "Lamp", placementCost = 2, totalNumStored = 2 } } } } })
            local c, d, b, e = C_HousingCatalog, C_HousingDecor, C_HousingBasicMode, C_HousingExpertMode
            local id = { recordID = 9, entryType = 1, variantIdentifier = 0 }
            b.StartPlacingNewDecor(id)
            local placing = b.IsPlacingNewDecor()
            b.CancelActiveEditing()
            local before = J(placing, b.IsPlacingNewDecor(), c.GetCatalogEntryVariantInfo(id).numStored)
            b.StartPlacingNewDecor(id); b.FinishPlacingNewDecor()
            local guid = d.GetAllPlacedDecor()[1].decorGUID
            d.SetPlacedDecorEntrySelected(guid, true)
            d.SetPlacedDecorEntryHovered(guid, true)
            b.SetGridVisible(true)
            b.StartPlacingNewDecor(id)
            local after = J(d.GetNumDecorPlaced(), b.GetSelectedDecorInfo().name, b.IsHoveringDecor(), d.IsGridVisible(), b.IsPlacingNewDecor(),
                d.GetSpentPlacementBudget(), c.GetCatalogEntryInfo(id).totalNumStored, e.GetPrecisionSubmodeRestriction(2))
            b.RemoveSelectedDecor()
            return J(before, after, d.IsDecorSelected(), d.GetNumDecorPlaced(), d.GetSpentPlacementBudget(), c.GetCatalogEntryInfo(id).totalNumStored)
        end, toc), "returned [true|false|2|1|Lamp|true|true|false|2|1|1|false|0|0|2]")
    end)
    test("housing decor: " .. toc .. " preview cart, inspection and expert restrictions", function()
        T.eq(ok(9, function(ctx)
            local c, d, i, e = C_HousingCatalog, C_HousingDecor, C_HousingInspectMode, C_HousingExpertMode
            ctx.state({ housing = { enabled = true, inside = true, editorMode = 2, selectedDecorGUID = "L", hoveredDecorGUID = "L",
                decor = { L = { decorID = 9, isWMO = true }, P = { decorID = 9, preview = true } },
                catalog = { entries = { { recordID = 9, name = "Lamp" } }, previewCart = { P = { productID = 99 } } } } })
            i.EnterInspectMode()
            local a = J(i.IsInInspectMode(), i.GetHoveredDecorGUID(), d.GetNumPreviewDecor(), e.GetPrecisionSubmodeRestriction(2))
            i.ExitInspectMode()
            e.SetPrecisionSubmode(1); e.SetPrecisionSubmode(2)
            c.SetPreviewCartItemShown("P", false)
            c.DeletePreviewCartDecor("P")
            return J(a, i.IsInInspectMode(), e.GetPrecisionSubmode(), c.IsPreviewCartItemShown("P"), d.GetNumPreviewDecor(), d.GetNumDecorPlaced())
        end, toc), "returned [true|L|1|3|false|1|false|0|1]")
    end)
    test("housing decor: " .. toc .. " dye changes stage, clear or commit independently from wall selections", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ housing = { enabled = true, inside = true, editorMode = 4, selectedDecorGUID = "L", currentRoomGUID = "R",
                decor = { L = { decorID = 9, canBeCustomized = true, dyeSlots = { { ID = 1, dyeColorID = 42 }, { ID = 2 } } } },
                selectedComponentID = 4, layout = { rooms = { R = { components = { [4] = { type = 1, availableThemeSets = { 8 } } } } } } } })
            local m = C_HousingCustomizeMode
            m.ApplyDyeToSelectedDecor(1, nil); m.ApplyDyeToSelectedDecor(2, 12)
            local a = J(m.GetNumDyesToRemoveOnSelectedDecor(), m.GetNumDyesToSpendOnSelectedDecor(), #m.GetPreviewDyesOnSelectedDecor(),
                m.GetSelectedDecorInfo().dyeSlots[1].dyeColorID)
            m.ClearDyesForSelectedDecor()
            local empty = m.CommitDyesForSelectedDecor()
            m.ApplyDyeToSelectedDecor(2, 14)
            local changed = m.CommitDyesForSelectedDecor()
            m.ApplyThemeToSelectedRoomComponent(8); m.ApplyWallpaperToAllWalls(77)
            local w = m.GetSelectedRoomComponentInfo()
            m.ClearTargetRoomComponent()
            return J(a, empty, changed, m.GetSelectedDecorInfo().dyeSlots[2].dyeColorID, m.GetRecentlyUsedDyes()[1],
                w.currentThemeSet, w.currentRoomComponentTextureRecID, m.IsRoomComponentSelected())
        end, toc), "returned [1|1|2|42|false|true|14|14|8|77|false]")
    end)
end

test("housing decor: Forever separates pet and decor budgets by location", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ housing = { enabled = true, inside = true, editorMode = 4, houseGUID = "H", selectedDecorGUID = "L",
            maxBudgets = { interior = { [1] = 6, [2] = 1 }, exterior = { [1] = 8 } },
            catalog = { entries = { { recordID = 9, canAttachPet = true, placementCost = 2 } } }, pets = { P = "Kit" },
            decor = { L = { decorID = 9, roomGUID = "R" }, M = { decorID = 9, outdoors = true } } } })
        local d, m = C_HousingDecor, C_HousingCustomizeMode
        m.ApplyPetToSelectedDecor("P", 2)
        local inside, outside = d.GetAllSpentPlacementBudgets()
        return J(d.AnyDecorPlacedInRoom("R"), d.AnyDecorPlacedInRoom("X"), inside[1], outside[1], d.GetMaxPetPlacementBudget(),
            d.GetSpentPetPlacementBudget(), d.GetDecorAssignedPetName("L"), m.GetSelectedDecorPetInfo())
    end, FOREVER), "returned [true|false|2|2|1|1|Kit|P|2]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("commentator: " .. toc .. " selected match supplies player, pet and map lookups", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ commentator = { maps = { { teamSize = 3, minLevel = 40, maxLevel = 60, instances = {
                { mapID = 12, mapName = "Ring", status = 2, instanceIDLow = 7, instanceIDHigh = 1, duration = 300,
                  teams = { { color = { r = 1, g = 0, b = 0 }, players = {
                    { name = "Hero", unitToken = "arena1", unit = { health = 30 }, pet = { unitToken = "arenapet1", unit = { health = 10 } } } } } } } } } } } })
            local c = C_Commentator
            c.SetMapAndInstanceIndex(1, 2); c.EnterInstance()
            local a = J(c.IsSpectating(), c.GetNumMaps(), J(c.GetMapInfo(1)), c.GetInstanceInfo(1, 1))
            c.SetMapAndInstanceIndex(1, 1); c.EnterInstance()
            c.GetPlayerData(1, 1).name = "Bad"
            local b = J(c.IsSpectating(), c.GetMatchDuration(), c.GetCurrentMapID(), c.GetNumPlayers(1), c.GetPlayerData(1, 1).name,
                c.GetUnitData("arena1").health, c.GetUnitData("arenapet1").health, c.GetTeamColorByUnit("arena1").r, c.FindSpectatedUnit("arenapet1"))
            c.ExitInstance()
            return J(a, b, c.IsSpectating(), c.GetNumPlayers(1))
        end, toc), "returned [false|1|3|40|60|1|12|Ring|2|7|1|true|300|12|1|Hero|30|10|1|1|1|true|false|0]")
    end)
    test("commentator: " .. toc .. " history preserves team scores across side changes, renames and reloads", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ commentator = { teams = { { players = { { name = "A" }, { name = "B" } } }, { players = { { name = "C" } } } } } })
            local c = C_Commentator
            c.AssignPlayersToTeamInCurrentInstance(1, "Red")
            c.AssignPlayerToTeam("C", "Blue")
            c.SetSeriesScores("Red", "Blue", 3, 2)
            c.SetSeriesScore("Blue", "Red", "Blue", 4)
            c.AddPlayerOverrideName("A", "Alpha")
            c.SwapTeamSides()
            local h = c.GetCommentatorHistory()
            local a = J(c.AreTeamsSwapped(), c.FindTeamNameInDirectory({ "A", "B" }), #h.series, #h.teamDirectory, h.series[1].teams[2].score,
                c.GetAllPlayerOverrideNames()[1].overrideName)
            c.FlushCommentatorHistory()
            local b = J(#c.GetCommentatorHistory().series, #c.GetAllPlayerOverrideNames())
            c.SetCommentatorHistory(h)
            h.series[1].teams[1].score = 22
            local x = c.GetOrCreateSeries("Red", "Blue").teams[1].score
            c.ResetSeriesScores("Red", "Blue")
            return J(a, b, x, c.GetPlayerOverrideName("A"), c.GetOrCreateSeries("Red", "Blue").teams[1].score)
        end, toc), "returned [true|Red|1|3|4|Alpha|0|0|3|Alpha|0]")
    end)
    test("commentator: " .. toc .. " tracked categories, auras and cooldown tuples agree by slot and token", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ commentator = { indirectSpells = { [51] = 52 }, teams = { { players = { { unitToken = "arena1", specialization = 71, hasFlag = true,
                cooldowns = { [51] = { startTime = 3, duration = 7, enable = true } }, auras = { [52] = { startTime = 4, duration = 8 } },
                charges = { [51] = { charges = 1, maxCharges = 2, startTime = 4, duration = 5 } }, crowdControl = { spellID = 9, expiration = 13, duration = 3 } } } } } } })
            local c = C_Commentator
            c.SetRequestedOffensiveCooldowns(71, { 51, 53 })
            c.SetBlocklistedCooldowns(71, { 53 })
            c.AddTrackedOffensiveAuras({ 52 })
            local spells, result = c.GetTrackedSpellsByUnit("arena1", 1)
            local a = J(#spells, spells[1], result, c.IsTrackedSpell(1, 1, 53, 1), c.GetIndirectSpellID(51), c.GetTrackedSpellID(52),
                J(c.GetPlayerCooldownInfoByUnit("arena1", 51)), J(c.GetPlayerCrowdControlInfo(1, 1)), c.GetPlayerSpellChargesByUnit("arena1", 51))
            local b = J(c.GetPlayerFlagInfoByUnit("arena1"), c.GetPlayerAuraInfo(1, 1, 52), c.HasTrackedAuras("arena1"))
            c.ResetTrackedAuras()
            return J(a, b, c.IsTrackedOffensiveAura(52), (select(2, c.GetTrackedSpells(2, 1, 1))))
        end, toc), "returned [1|51|0|false|52|51|3|7|true|9|13|3|1|2|4|5|true|4|true|false|false|1]")
    end)
    test("commentator: " .. toc .. " camera controls preserve rotation and reset settings independently", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ commentator = { settings = { SpeedFactor = 2 }, teams = { { players = { { unitToken = "arena1" } } } } } })
            local c = C_Commentator
            c.SetCamera(1, 2, 3, 4, 5, 6, 7)
            c.SetCameraPosition(8, 9, 10, true)
            c.SetAdditionalCameraWeightByToken("arena1", 6)
            c.SetUseSmartCamera(true); c.SetCameraCollision(true); c.SetSmartCameraLocked(true); c.SetSpeedFactor(4)
            local a = J(J(c.GetCamera()), c.IsUsingSmartCamera(), c.GetCameraCollision(), c.IsSmartCameraLocked(), c.GetSpeedFactor(),
                c.GetAdditionalCameraWeightByToken("arena1"), c.GetAdditionalCameraWeight())
            c.ResetSettings()
            return J(a, c.GetSpeedFactor(), c.IsUsingSmartCamera(), c.GetNumPlayers(1))
        end, toc), "returned [8|9|10|4|5|6|7|true|true|true|4|6|1|1|2|false|1]")
    end)
end

test("commentator: Forever request progress and item cooldowns are per player", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ commentator = { teams = { { players = { { unitToken = "arena1", itemCooldowns = { [9] = { startTime = 8, duration = 12, enable = true } } } } } },
            itemChargeSpells = { 51 } } })
        local c = C_Commentator
        c.UpdatePlayerInfo()
        c.RequestPlayerCooldownInfo(1, 1); c.RequestPlayerCooldownInfo(1, 1); c.RequestPlayerCooldownInfo(1, 2)
        local s = c.GetCommentatorMatchDataState()
        local a = J(s.receivedPlayerInfo, s.requestedCooldownInfo, #s.requestedPlayerCooldowns, s.requestedPlayerCooldowns[1].playerIndex,
            c.SpellUsesItemCharges(51), c.GetPlayerItemCooldownInfoByUnit("arena1", 9))
        c.SetBlocklistedItemCooldowns({ 9 })
        return J(a, c.GetPlayerItemCooldownInfo(1, 1, 9) == nil)
    end, FOREVER), "returned [true|true|1|1|true|8|12|true|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("wardrobe catalog: " .. toc .. " appearance ownership spans sources but class, slot and item eligibility do not", function()
        T.eq(ok(9, function(ctx)
            local t = C_TransmogCollection
            ctx.state({ transmog = { sources = {
                [30] = { itemID = 500, visualID = 5, itemModID = 2, slot = 1, categoryID = 1, classID = 1, isCollected = true },
                [31] = { itemID = 500, visualID = 5, itemModID = 3, slot = 1, categoryID = 1, classID = 2, playerCanCollect = false,
                    accountCanCollect = true, itemLink = "item:500:3", icon = 777, sourceType = 4, drops = { { encounter = "Boss" } } },
            }, appearances = { [5] = { cameraIDs = { [2] = 9 } } } } })
            local a = t.GetAppearanceInfoBySource(31)
            local sources = t.GetValidAppearanceSourcesForClass(5, 2, 1, { slotID = 1 })
            sources[1].name = "copy"
            local rows = t.GetAppearanceSources(5, 1)
            local drops = t.GetAppearanceSourceDrops(31)
            drops[1].encounter = "copy"
            return J(a.appearanceID, a.appearanceIsCollected, a.sourceIsCollected, a.appearanceNumSources,
                t.GetAppearanceSourceInfo(31).itemAppearanceID, #sources, sources[1].sourceID, #rows, rows[2].name,
                #t.GetAppearanceSources(5, 1, { slotID = 2 }), table.concat(t.GetAllAppearanceSources(5), ","),
                t.GetAppearanceCameraIDBySource(31, 2), t.GetSourceIcon(31), t.GetAppearanceSourceDrops(31)[1].encounter,
                t.PlayerHasTransmog(500, 2), t.PlayerHasTransmog(500, 3), t.PlayerHasTransmogByItemInfo("item:500:3"),
                J(t.PlayerCanCollectSource(31)), J(t.AccountCanCollectSource(31)), t.PlayerCanCollectSource(99))
        end, toc), "returned [5|true|false|2|5|1|31|2|nil|0|30,31|9|777|Boss|true|false|false|true|false|true|true|false|false]")
    end)
    test("wardrobe catalog: " .. toc .. " source, search and ownership filters count unique visuals", function()
        T.eq(ok(9, function(ctx)
            local t = C_TransmogCollection
            ctx.state({ transmog = { sources = {
                [1] = { categoryID = 1, visualID = 3, name = "Gold", sourceType = 1, isCollected = true, isNew = true },
                [2] = { categoryID = 1, visualID = 3, name = "Silver", sourceType = 2 },
                [3] = { categoryID = 1, visualID = 7, name = "Blue", sourceType = 1 },
            }, latestSource = 1, categories = { [1] = { name = "Head" } } } })
            t.SetSearchAndFilterCategory(1)
            t.SetSourceTypeFilter(1, false)
            local a = J(t.GetCategoryInfo(1), t.GetCategoryTotal(1), t.GetCategoryCollectedCount(1),
                t.GetFilteredCategoryTotal(1), t.GetFilteredCategoryCollectedCount(1), t.IsUsingDefaultFilters(), t.GetLatestAppearance())
            t.SetDefaultFilters()
            t.SetCollectedShown(false)
            local b = J(t.GetCategoryAppearances(1)[1].visualID, t.GetFilteredCategoryCollectedCount(1), t.IsNewAppearance(3))
            t.SetAllCollectionTypeFilters(true)
            t.SetSearch(1, "silVER")
            t.SetIsAppearanceFavorite(3, true)
            t.ClearNewAppearance(3)
            local c = J(#t.GetCategoryAppearances(1), t.GetCategoryAppearances(1)[1].isFavorite, t.HasFavorites(), t.IsNewAppearance(3))
            t.ClearSearch(1)
            return J(a, b, c, t.GetFilteredCategoryTotal(1), t.AreAllSourceTypeFiltersChecked(), t.IsUsingDefaultFilters())
        end, toc), "returned [Head|2|1|1|1|false|3|1|7|0|true|1|true|true|false|2|true|true]")
    end)
    test("wardrobe catalog: " .. toc .. " custom sets round trip independently and respect capacity", function()
        T.eq(ok(9, function(ctx)
            local t = C_TransmogCollection
            ctx.state({ transmog = { maxCustomSets = 1, inspect = { [3] = { appearanceID = 4 } } } })
            local slots = t.GetInspectItemTransmogInfoList()
            local id = t.NewCustomSet("Gold", 32, slots)
            local link = t.GetCustomSetHyperlinkFromItemTransmogInfoList(slots)
            slots[3].appearanceID = 9
            t.RenameCustomSet(id, "Blue")
            local before = J(#t.GetCustomSets(), t.IsValidCustomSetName(" "), t.NewCustomSet("Red", 33, slots) == nil,
                t.GetCustomSetItemTransmogInfoList(id)[3].appearanceID, t.GetCustomSetInfo(id))
            t.ModifyCustomSet(id, slots)
            local changed = t.GetCustomSetItemTransmogInfoList(id)[3].appearanceID
            t.DeleteCustomSet(id)
            return J(before, changed, t.GetItemTransmogInfoListFromCustomSetHyperlink(link)[3].appearanceID,
                t.GetInspectItemTransmogInfoList()[3].appearanceID, #t.GetCustomSets(), t.GetCustomSetInfo(id) == nil)
        end, toc), "returned [1|false|true|4|Blue|32|9|4|4|0|true]")
    end)
    test("wardrobe catalog: " .. toc .. " illusion records, weapon categories and artifact pairs remain distinct", function()
        T.eq(ok(9, function(ctx)
            local t = C_TransmogCollection
            ctx.state({ transmog = { categories = { [13] = { name = "Axe", isWeapon = true, canHaveIllusions = true } },
                sources = { [81] = { visualID = 3, categoryID = 13, pairedSourceID = 82, itemID = 42 } },
                appearances = { [3] = { name = "Edge", hyperlink = "link" } },
                illusions = { [6] = { categoryID = 13, sourceID = 91, name = "Glow", isHideVisual = true, spellItemEnchantmentID = 44 } } } })
            return J(t.CanAppearanceHaveIllusion(3), t.GetCategoryForItem(81), t.IsCategoryValidForItem(13, 42),
                t.GetPairedArtifactAppearance(81), J(t.GetArtifactAppearanceStrings(3)), #t.GetIllusions(12),
                t.GetIllusions(13)[1].visualID, t.GetIllusionInfo(6).sourceID, t.GetIllusionStrings(6), t.IsSpellItemEnchantmentHiddenVisual(44))
        end, toc), "returned [true|13|true|82|Edge|link|0|6|91|Glow|true]")
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("wardrobe families: " .. toc .. " source alternatives, slot order, primary and visual identity", function()
        T.eq(ok(9, function(ctx)
            local t = C_TransmogSets
            ctx.state({ transmog = {
                sources = { [8] = { itemID = 98, visualID = 40 }, [9] = { itemID = 99, visualID = 41, isCollected = true },
                    [7] = { itemID = 97, visualID = 42 } }, appearances = { [42] = { isCollected = true } },
                sets = { [3] = { name = "Fox", slots = { [5] = { 7 }, [1] = { 8, 9 } } },
                    [4] = { name = "Fur", baseSetID = 3, slots = { [5] = { 7 } } } },
                detailsCameraID = 13, vendorCameraID = 14 } })
            local ids = t.GetSourceIDsForSlot(3, 1)
            local rows = t.GetSourcesForSlot(3, 1)
            ids[1], rows[1].itemID = 999, 888
            local parts = t.GetSetPrimaryAppearances(3)
            return J(table.concat(t.GetAllSourceIDs(3), ","), t.GetSourceIDsForSlot(3, 1)[1], t.GetSourcesForSlot(3, 1)[1].itemID,
                rows[2].sourceID, parts[1].appearanceID, parts[1].collected, parts[2].appearanceID, parts[2].collected,
                t.GetSetInfo(3).collected, table.concat(t.GetSetsContainingSourceID(7), ","), t.GetSetInfo(23) == nil, t.GetCameraIDs())
        end, toc), "returned [8,9,7|8|98|9|8|true|7|true|true|3,4|true|13|14]")
    end)

    test("wardrobe families: " .. toc .. " base progress, class eligibility and independent view filters", function()
        T.eq(ok(9, function(ctx)
            local t = C_TransmogSets
            ctx.state({ transmog = { sets = { [1] = { name = "One", classMask = 1 },
                [2] = { name = "Blue", classMask = 1, baseSetID = 1, collected = true },
                [3] = { name = "Two", classMask = 1, isPvP = true }, [4] = { name = "Three", classMask = 2, collected = true },
                [5] = { name = "Four", hiddenUntilCollected = true } } } })
            local first = J(#t.GetAllSets(), #t.GetBaseSets(), t.GetVariantSets(1)[1].setID, t.GetBaseSetID(2),
                t.GetBaseSetID(1), t.IsBaseSetCollected(1), J(t.GetFullBaseSetsCounts()), J(t.GetValidBaseSetsCountsForCharacter()),
                #t.GetAvailableSets(), #t.GetUsableSets(), t.GetValidClassForSet(4))
            t.SetBaseSetsFilter(1, false)
            t.SetSetsFilter(4, false)
            local second = J(J(t.GetFilteredBaseSetsCounts()), t.IsSetVisible(2), t.GetBaseSetsFilter(1), t.GetSetsFilter(1),
                t.IsUsingDefaultSetsFilters(), t.IsUsingDefaultBaseSetsFilters(), #t.GetAvailableSets(), t.HasUsableSets())
            t.SetDefaultBaseSetsFilters()
            t.SetDefaultSetsFilters()
            t.SetTransmogSetsClassFilter(2)
            return J(first, second, t.GetTransmogSetsClassFilter(), t.GetBaseSets()[1].setID, t.IsUsingDefaultSetsFilters(),
                t.IsUsingDefaultBaseSetsFilters(), t.HasAvailableSets(), t.GetSetInfo(4).validForCharacter)
        end, toc), "returned [5|2|2|1|1|true|2|3|1|2|3|1|2|0|1|false|false|true|false|false|2|true|2|4|true|true|true|false]")
    end)

    test("wardrobe families: " .. toc .. " favorite scope, new source acknowledgments and snapshot replacement", function()
        T.eq(ok(9, function(ctx)
            local t = C_TransmogSets
            ctx.state({ transmog = { sets = { [2] = { name = "A", slots = { [1] = { 9 }, [5] = { 8 } } },
                [3] = { name = "B", baseSetID = 2, slots = { [1] = { 9 } } } },
                sources = { [9] = { isNew = true }, [8] = { isNew = true } }, latestSource = 9 } })
            t.SetIsFavorite(3, true)
            local first = J(J(t.GetIsFavorite(2)), t.GetSetInfo(3).favorite, t.GetLatestSource(), #t.GetSetNewSources(2),
                t.SetHasNewSources(3), t.SetHasNewSourcesForSlot(2, 5))
            t.ClearLatestSource()
            t.ClearSetNewSourcesForSlot(2, 1)
            t.SetIsFavorite(3, false)
            local second = J(J(t.GetIsFavorite(2)), t.GetLatestSource(), t.IsNewSource(8), t.SetHasNewSources(3))
            t.ClearNewSource(8)
            local any = t.SetHasNewSources(2)
            ctx.state({ transmog = false })
            return J(first, second, any, #t.GetAllSets(), t.HasAvailableSets(), t.HasUsableSets(), J(t.GetFullBaseSetsCounts()))
        end, toc), "returned [false|true|true|9|2|true|true|false|false|0|true|false|false|0|false|false|0|0]")
    end)
end

test("transmog inventory: Forever availability and situation settings can be disabled", function()
    T.eq(ok(9, function(ctx)
        local o = C_TransmogOutfitInfo
        local enabled = o.IsTransmogEnabled()
        ctx.state({ transmog = { enabled = false, situationsEnabled = false } })
        return J(enabled, o.IsTransmogEnabled(), o.GetOutfitSituationsEnabled())
    end, FOREVER), "returned [true|false|false]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("transmog inventory: " .. toc .. " source and custom set limits include the final slot", function()
        T.eq(ok(9, function(ctx)
            local t = C_TransmogCollection
            local last
            for i = 1, 25 do last = t.NewCustomSet("Set" .. i, 331, {}) end
            local a = J(t.GetNumMaxCustomSets(), last, #t.GetCustomSets(), t.NewCustomSet("Full", 331, {}) == nil,
                t.GetNumTransmogSources(), t.IsValidTransmogSource(6), t.IsValidTransmogSource(7))
            t.DeleteCustomSet(1)
            local b = t.NewCustomSet("New", 332, {})
            ctx.state({ transmog = { numSources = 7, invalidSources = { [6] = true }, maxCustomSets = 0 } })
            return J(a, b, t.GetNumTransmogSources(), t.IsValidTransmogSource(6), t.IsValidTransmogSource(7),
                t.NewCustomSet("Blocked", 331, {}) == nil)
        end, toc), "returned [25|25|25|true|6|true|false|26|7|false|true|true]")
    end)
    test("transmog inventory: " .. toc .. " overall capacity and purchased source caps stay separate", function()
        T.eq(ok(9, function(ctx)
            local o = C_TransmogOutfitInfo
            local max = o.GetMaxNumberOfUsableOutfits()
            local initial = o.GetOutfitSituationsEnabled()
            o.SetOutfitSituationsEnabled(false)
            for i = 1, max + 1 do o.AddNewOutfit("Outfit" .. i, 331) end
            local a = J(max, #o.GetOutfitsInfo(), initial, o.GetOutfitSituationsEnabled())
            ctx.state({ transmog = { maxOutfits = 4, outfitLimits = { [2] = 1 }, outfits = { [4] = { name = "Gift", source = 1 } } } })
            o.AddNewOutfit("Saved", 331)
            o.AddNewOutfit("Extra", 332)
            return J(a, o.GetMaxNumberOfUsableOutfits(), #o.GetOutfitsInfo(), o.GetNumberOfOutfitsUnlockedForSource(2),
                o.GetOutfitInfoByName("Extra") == nil)
        end, toc), toc == ERA and "returned [0|0|true|false|4|2|1|true]" or "returned [50|50|true|false|4|2|1|true]")
    end)
    test("outfit records: " .. toc .. " names, player indices, display and preview are distinct", function()
        T.eq(ok(9, function(ctx)
            local o = C_TransmogOutfitInfo
            ctx.state({ transmog = { equippedOutfitID = 2, maxOutfits = 3, outfits = {
                [8] = { name = "Holiday", playerFacingOutfitIndex = 1 }, [2] = { name = "Gear", playerFacingOutfitIndex = 2 } } } })
            local list = o.GetOutfitsInfo()
            list[1].name = "Changed"
            o.ChangeToOutfit(1, false)
            o.ChangeViewedOutfit(2)
            local a = J(o.GetActiveOutfitID(), o.GetCurrentlyViewedOutfitID(), o.GetOutfitInfoByName("HOLIDAY").outfitID,
                o.GetOutfitInfoByPlayerFacingIndex(1).name, o.IsEquippedGearOutfitDisplayed())
            o.ClearDisplayedOutfit(0, false)
            o.AddNewOutfit("Travel", 331)
            o.AddNewOutfit("Extra", 332)
            o.CommitOutfitInfo(8, "Green", 334)
            o.PickupOutfit(8)
            return J(a, o.IsEquippedGearOutfitDisplayed(), #o.GetOutfitsInfo(), o.GetOutfitInfoByName("travel").icon,
                o.GetOutfitInfo(8).name, select(2, GetCursorInfo()))
        end, toc), "returned [8|2|8|Holiday|false|true|3|331|Green|8]")
    end)
    test("outfit records: " .. toc .. " slot changes are local, reversible and committed separately", function()
        T.eq(ok(9, function(ctx)
            local o = C_TransmogOutfitInfo
            ctx.state({ transmog = { equippedOutfitID = 1, outfits = { [1] = { name = "One" }, [2] = { name = "Two" } },
                sources = { [25] = { isCollected = true, cost = 5, categoryID = 11 } }, sets = { [7] = { slots = { [3] = { 25 } } } } } })
            o.ChangeViewedOutfit(2)
            o.SetOutfitToSet(7)
            local a = J(o.GetViewedOutfitSlotInfo(1, 0, 0).transmogID, o.GetSetSourcesForSlot(7, 1)[1].sourceID,
                o.GetSourceIDsForSlot(7, 1)[1], o.GetItemModifiedAppearanceEffectiveCategory(25), o.GetPendingTransmogCost())
            o.RevertPendingTransmog(1, 0, 0)
            local b = o.HasPendingOutfitTransmogs()
            o.SetPendingTransmog(1, 0, 0, 25, 1)
            o.SetPendingTransmog(1, 1, 0, 9, 1)
            o.RevertPendingTransmog(1, 1, 0)
            o.CommitAndApplyAllPending(false)
            o.ClearOutfit()
            o.ClearAllPendingTransmogs()
            local c = o.GetViewedOutfitSlotInfo(1, 0, 0)
            return J(a, b, o.GetActiveOutfitID(), c.transmogID, c.hasPending, c.isTransmogrified, o.GetViewedOutfitSlotInfo(1, 1, 0).transmogID)
        end, toc), "returned [25|25|25|11|5|0|false|2|25|false|true|0]")
    end)
    test("outfit records: " .. toc .. " situation choices compare by value and reset with the preview", function()
        T.eq(ok(9, function(ctx)
            local o = C_TransmogOutfitInfo
            ctx.state({ transmog = { equippedOutfitID = 1, outfits = { [1] = { name = "Main" }, [2] = { name = "Other" } } } })
            local function key() return { situationID = 2, specID = 3 } end
            o.SetOutfitSituationsEnabled(true)
            o.UpdatePendingSituation(key(), true)
            local a = J(o.GetOutfitSituationsEnabled(), o.GetOutfitSituation(key()), o.HasPendingOutfitSituations(), o.GetOutfitSituation({ situationID = 2 }))
            o.CommitPendingSituations()
            o.UpdatePendingSituation(key(), false)
            o.ClearAllPendingSituations()
            local b = o.GetOutfitSituation(key())
            o.ChangeViewedOutfit(2)
            return J(a, b, o.GetOutfitSituation(key()), o.HasPendingOutfitSituations())
        end, toc), "returned [true|true|true|false|true|false|false]")
    end)
    test("outfit records: " .. toc .. " weapon options, linked shoulders and limits", function()
        T.eq(ok(9, function(ctx)
            local o = C_TransmogOutfitInfo
            ctx.state({ transmog = { equippedOutfitID = 2, outfits = { [2] = { name = "Main", source = 2 } },
                outfitLimits = { [2] = 3 }, nextOutfitCost = 50, discountAvailable = true,
                outfitSlots = { [12] = { options = { { type = 3, name = "Bow" } }, equippedOption = 3 } } } })
            o.SetSecondarySlotState(1, true)
            local a = J(o.GetSecondarySlotState(1), o.GetLinkedSlotInfo(1).secondarySlotInfo.slot, o.GetTransmogOutfitSlotFromInventorySlot(15),
                o.IsSlotWeaponSlot(12), o.GetWeaponOptionsForSlot(12)[1].name, o.GetEquippedSlotOptionFromTransmogSlot(12))
            return J(a, o.GetMaxNumberOfTotalOutfitsForSource(2), o.GetNumberOfOutfitsUnlockedForSource(2), o.GetNextOutfitCost(), o.IsUsableDiscountAvailable())
        end, toc), "returned [true|2|12|true|Bow|3|3|1|50|true]")
    end)
end

test("auction market: keys isolate browse pages, favorites, filters and search caches", function()
    T.eq(ok(9, function(ctx)
        local a = C_AuctionHouse
        local x, y = a.MakeItemKey(70, 20, -1), a.MakeItemKey(70, 21, -1)
        ctx.state({ auctions = { pageSize = 1, maxFavorites = 1, rows = {
            { itemKey = x, name = "Blue", auctionID = 11, quantity = 2, buyoutAmount = 9, requiredLevel = 7, itemLink = "item:70" },
            { itemKey = x, name = "Blue", auctionID = 12, quantity = 1, buyoutAmount = 5 },
            { itemKey = y, name = "Blue", auctionID = 13, quantity = 1, buyoutAmount = 20 },
            { itemID = 71, name = "Red", unitPrice = 25, quantity = 3 },
        } } })
        a.SendBrowseQuery({ searchString = "blue", sorts = { { sortOrder = 0 } } })
        local busy = a.IsThrottledMessageSystemReady()
        ctx.advance(0)
        local b = a.GetBrowseResults()
        local first = J(busy, #b, b[1].totalQuantity, b[1].minPrice, a.HasFullBrowseResults())
        b[1].itemKey.itemLevel = 1
        a.RequestMoreBrowseResults(); ctx.advance(0)
        local nextPage = J(#a.GetBrowseResults(), a.GetBrowseResults()[1].itemKey.itemLevel, a.HasFullBrowseResults())
        a.SetFavoriteItem(y, true); a.SetFavoriteItem(x, true)
        a.SearchForFavorites({}); ctx.advance(0)
        local fav = J(a.HasMaxFavorites(), a.IsFavoriteItem(x), a.GetBrowseResults()[1].itemKey.itemLevel)
        a.SendSearchQuery(x, { { sortOrder = 4 } }, false); ctx.advance(0)
        local search = J(a.GetNumItemSearchResults(x), a.GetNumItemSearchResults(y), a.GetItemSearchResultInfo(x, 1).auctionID,
            a.HasFullItemSearchResults(x), a.GetItemKeyRequiredLevel(x), a.GetItemKeySampleLink(x))
        a.RequestMoreItemSearchResults(x); ctx.advance(0)
        return J(first, nextPage, fav, search, a.GetItemSearchResultsQuantity(x), a.GetMaxItemSearchResultBuyout(x), a.HasFullItemSearchResults(x))
    end, FOREVER), "returned [false|1|3|5|false|2|20|true|true|false|21|1|0|12|false|7|item:70|3|9|true]")
end)

test("auction market: quotes expire and only a matching confirmation consumes funds and available quantity", function()
    T.eq(ok(9, function(ctx)
        local a = C_AuctionHouse
        ctx.character({ money = 50 })
        ctx.state({ auctions = { quoteDuration = 3, rows = {
            { itemID = 71, unitPrice = 8, quantity = 3 },
            { itemID = 71, unitPrice = 1, quantity = 2, containsOwnerItem = true },
            { itemID = 71, unitPrice = 4, quantity = 2 },
        } } })
        a.SendSearchQuery(a.MakeItemKey(71), {}, true); ctx.advance(0)
        local before = J(a.GetNumCommoditySearchResults(71), a.GetCommoditySearchResultsQuantity(71), a.GetMaxCommoditySearchResultPrice(71))
        a.StartCommoditiesPurchase(71, 3)
        local time = a.GetQuoteDurationRemaining()
        ctx.advance(4)
        a.ConfirmCommoditiesPurchase(71, 3)
        a.StartCommoditiesPurchase(71, 3); a.ConfirmCommoditiesPurchase(71, 4)
        a.CancelCommoditiesPurchase()
        local funds = GetMoney()
        a.StartCommoditiesPurchase(71, 3); a.ConfirmCommoditiesPurchase(71, 3); a.ConfirmCommoditiesPurchase(71, 3)
        a.RefreshCommoditySearchResults(71); ctx.advance(0)
        return J(before, time, funds, GetMoney(), a.GetCommoditySearchResultsQuantity(71), a.GetCommoditySearchResultInfo(71, 2).quantity)
    end, FOREVER), "returned [3|7|8|3|50|34|4|2]")
end)

test("auction market: sell confirmation is one shot and checks location, item, deposit and remaining stack", function()
    T.eq(ok(9, function(ctx)
        local a = C_AuctionHouse
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        ctx.character({ money = 20, bags = { [0] = { slots = { { id = 81, count = 5, isCommodity = true } } } } })
        ctx.state({ auctions = { confirmPost = true, deposits = { [81] = { [1] = 2 } } } })
        local pending = a.PostCommodity(loc, 1, 3, 10)
        a.ConfirmPostCommodity(loc, 1, 3, 11); a.CancelSell(); a.ConfirmPostCommodity(loc, 1, 3, 10)
        local before = J(pending, GetMoney(), a.GetAvailablePostCount(loc), a.GetItemCommodityStatus(loc), a.GetItemKeyFromItem(loc).itemID)
        a.PostCommodity(loc, 1, 3, 10); a.ConfirmPostCommodity(loc, 1, 3, 10); a.ConfirmPostCommodity(loc, 1, 3, 10)
        a.PostCommodity(loc, 1, 4, 10)
        local sale = a.GetOwnedAuctionInfo(1)
        local after = J(GetMoney(), a.GetAvailablePostCount(loc), a.GetNumOwnedAuctions(), sale.quantity, sale.buyoutAmount)
        a.CancelAuction(sale.auctionID)
        return J(before, after, a.GetNumOwnedAuctions(), GetMoney(), a.GetAvailablePostCount(loc))
    end, FOREVER), "returned [true|20|5|2|81|14|2|1|3|30|0|14|2]")
end)

test("auction market: won bids debit only the difference and owned rows cannot be purchased", function()
    T.eq(ok(9, function(ctx)
        local a = C_AuctionHouse
        ctx.character({ money = 40 })
        ctx.state({ auctions = { rows = {
            { itemID = 91, auctionID = 1, minBid = 5, buyoutAmount = 30 },
            { itemID = 92, auctionID = 2, minBid = 5, buyoutAmount = 9, containsOwnerItem = true },
        }, owned = { { auctionID = 2, itemID = 92, bidder = "Buyer", cancelCost = 15, buyoutAmount = 9 } } } })
        a.PlaceBid(2, 9); a.PlaceBid(1, 1); a.PlaceBid(1, 50)
        local invalid = GetMoney()
        a.PlaceBid(1, 10)
        local before = J(GetMoney(), a.GetNumBidTypes(), a.GetBidInfo(1).auctionID, a.GetMaxBidItemBid(), a.GetBidType(1).itemID)
        a.PlaceBid(1, 30); a.PlaceBid(1, 30)
        a.CancelAuction(2)
        return J(invalid, before, GetMoney(), a.GetNumBids(), a.GetNumOwnedAuctionTypes(), a.GetMaxOwnedAuctionBuyout(),
            a.RequestOwnedAuctionBidderInfo(2), a.GetAuctionInfoByID(1) == nil)
    end, FOREVER), "returned [40|30|1|1|10|91|10|0|1|9|Buyer|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("guild records: " .. toc .. " rank orders, stable selection and note permissions", function()
        T.eq(ok(9, function(ctx)
            local g = C_GuildInfo
            ctx.character({ guild = { name = "Tree", rankIndex = 0, ranks = { "Master", "Officer", "Member" },
                members = { { name = "Zo-Realm", guid = "Z", rankIndex = 2, lastOnline = { 1, 2, 3, 4 } },
                    { name = "Amy", guid = "A", rankIndex = 1, online = true, achievementPoints = 50 } } } })
            SetGuildRosterSelection(1)
            SortGuildRoster("name")
            local idx = GetGuildRosterSelection()
            local before = J(idx, GetGuildRosterInfo(idx), g.GetGuildRankOrder("Z"), g.MemberExistsByName("zo"),
                g.IsGuildRankAssignmentAllowed("Z", 1), g.IsGuildRankAssignmentAllowed("Z", 2), J(GetGuildRosterLastOnline(idx)))
            g.Promote("Zo-Realm")
            g.SetNote("Z", "Hi", true)
            g.SetNote("Z", "Secret", false)
            local _, rank, rankIndex, _, _, _, note, officer = GetGuildRosterInfo(idx)
            g.Demote("Zo")
            local after = J(rank, rankIndex, note, officer, g.GetGuildRankOrder("Z"), GetGuildRosterLargestAchievementPoints())
            g.RemoveFromGuild("Z")
            return J(before, after, GetNumGuildMembers(), GetGuildRosterSelection(), g.MemberExistsByName("Zo"))
        end, toc), "returned [2|Zo-Realm|3|true|false|true|1|2|3|4|Officer|1|Hi|Secret|3|50|1|0|false]")
    end)
    test("guild records: " .. toc .. " authority and leave transitions never mutate another guild", function()
        T.eq(ok(9, function(ctx)
            local g = C_GuildInfo
            ctx.character({ guild = { name = "Tree", rankIndex = 1, canEditGuildInfo = true, canViewOfficerNote = false,
                members = { { guid = "A", name = "Amy", rankIndex = 2, note = "Old", officerNote = "Hidden" } } } })
            g.SetNote("A", "Changed", true)
            g.SetMOTD("Blocked")
            g.SetInfoText("Updated")
            g.Disband()
            g.Uninvite("Amy")
            local before = J(IsInGuild(), CanGuildRemove(), g.GetInfoText(), g.GetMOTD(), (select(7, GetGuildRosterInfo(1))),
                (select(8, GetGuildRosterInfo(1))), g.CanViewOfficerNote())
            g.Leave()
            local left = J(IsInGuild(), g.GetInfoText(), GetNumGuildMembers())
            ctx.character({ guild = { name = "Oak", rankIndex = 0, members = { { name = "Amy", guid = "A", rankIndex = 1 } } } })
            g.SetMOTD("Hello")
            g.SetLeader("Amy")
            return J(before, left, g.GetMOTD(), IsGuildLeader(), g.GetGuildRankOrder("A"))
        end, toc), "returned [true|false|Updated||Old||false|false||0|0|Hello|false|1]")
    end)
    test("guild records: " .. toc .. " rank edits and shifts preserve member associations", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ guild = { name = "Tree", rankIndex = 0, ranks = { "Master", "Officer", "Member" },
                members = { { name = "Zo", guid = "Z", rankIndex = 2 } } } })
            GuildControlSetRank(3)
            GuildControlSetRankFlag(4, true)
            GuildControlSaveRank("Scout")
            GuildControlShiftRankUp(3)
            local flags = C_GuildInfo.GuildControlGetRankFlags(2)
            flags[4] = false
            local before = J(GuildControlGetRankName(2), C_GuildInfo.GetGuildRankOrder("Z"),
                C_GuildInfo.GuildControlGetRankFlags(2)[4], GuildControlGetAllowedShifts(2))
            GuildControlAddRank("Guest")
            return J(before, GuildControlGetNumRanks(), GuildControlGetRankName(4), select(2, GetGuildRosterInfo(1)) == "Scout")
        end, toc), "returned [Scout|2|true|false|true|4|Guest|true]")
    end)
    test("guild records: " .. toc .. " news, events and recipe queries are isolated", function()
        T.eq(ok(9, function(ctx)
            local g = C_GuildInfo
            ctx.character({ guild = { name = "Tree", rankIndex = 0, news = { { newsType = 1, whoText = "A" }, { newsType = 2, whoText = "B" } },
                events = { { type = "join", player1 = "Ann" } }, rewards = { { achievementID = 7, itemID = 11 } },
                members = { { name = "Ann", guid = "A", class = "MAGE", online = true, recipes = { [4] = { [5] = true } } } } } })
            GuildNewsSetSticky(2, 1)
            GuildNewsSort(0)
            g.GetGuildNewsInfo(1).whoText = "edited"
            local first = J(g.GetGuildNewsInfo(1).whoText, GetNumGuildNews(), GetGuildEventInfo(1), GetNumGuildRewards(), GetGuildRewardInfo(1))
            SetGuildNewsFilter(1, false)
            g.QueryGuildMembersForRecipe(4, 5, 1)
            local result = J(GetNumGuildNews(), J(GetGuildRecipeInfoPostQuery()), GetGuildRecipeMember(1))
            g.QueryGuildMembersForRecipe(4, 6, 1)
            return J(first, result, GetGuildRecipeInfoPostQuery())
        end, toc), "returned [B|2|join|1|7|11|nil|nil|nil|nil|1|4|5|1|Ann|Ann|MAGE|true|4|6|0]")
    end)
end

test("guild records: Forever preferred settings and rename responses use guild permissions", function()
    T.eq(ok(9, function(ctx)
        local g = C_GuildInfo
        ctx.character({ guild = { name = "Oak", rankIndex = 0, preferred = { canChangeLocale = true,
            canChangeDatacenterLocality = false, preferredDatacenterLocalityID = 3 }, rename = { isNameChangeEnabled = true } } })
        local requested = g.RequestPreferredPlaySettings()
        local changed = g.SetPreferredPlaySettings(4, 3)
        local blocked = g.SetPreferredPlaySettings(5, 8)
        local loaded, locale, region = g.GetPreferredPlaySettings()
        local rename = g.RequestRenameStatus()
        g.RequestGuildRename("Ash")
        return J(requested, changed, blocked, loaded, locale, region, rename, GetGuildInfo("player"))
    end, FOREVER), "returned [true|true|false|true|4|3|true|Ash|Member|0]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("flyout catalog: " .. toc .. " ordered IDs, spellbook slot and legacy tuples", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ spellbook = { tabs = { { spells = { 887741, { id = 887742, flyoutID = 20 } } } },
                overrides = { [887743] = 887744 } }, known = { 887744 },
                flyouts = { [20] = { name = "Travel", description = "Places", slots = {
                    {spellID = 887743, name = "Port", specID = 3}, 887745 } }, [5] = {} } })
            local name, desc, n, known = GetFlyoutInfo(20)
            local slot = J(GetFlyoutSlotInfo(20, 1))
            local before = J(GetNumFlyouts(), GetFlyoutID(1), GetFlyoutID(2), GetFlyoutID(3) == nil,
                name, desc, n, known, slot, FlyoutHasSpell(20, 887745), FindFlyoutSlotBySpellID(887743))
            ctx.character({ flyouts = {} })
            return J(before, GetNumFlyouts(), GetFlyoutID(1) == nil, FindFlyoutSlotBySpellID(887743) == nil)
        end, toc), "returned [2|5|20|true|Travel|Places|2|true|887743|887744|true|Port|3|true|2|0|true|true]")
    end)
    test("spell banks: " .. toc .. " shared metadata, flyouts and visibility", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ spellbook = { tabs = { { spells = { { id = 777701, name = "Guard", levelLearned = 7, abilityRank = 2,
                externalDefensive = true, priorityAura = true, selfBuff = false, visibility = { [1] = { alwaysShowMine = true } } },
                { id = 777702, flyout = { 777703, 777704 } }, { id = 777705, crowdControl = true, rangedAutoAttack = true } } } } } })
            local s = C_Spell
            return J(s.GetSpellLevelLearned("Guard"), s.GetSpellSkillLineAbilityRank(777701), s.IsExternalDefensive(777701),
                s.IsPriorityAura(777701), s.IsSelfBuff(777701), s.IsSpellCrowdControl(777705), s.IsRangedAutoAttackSpell(777705),
                C_SpellBook.FindFlyoutSlotBySpellID(777704), C_SpellBook.FindFlyoutSlotBySpellID(777701) == nil, s.GetVisibilityInfo(777701, 1))
        end, toc), "returned [7|2|true|true|false|true|true|2|true|true|true|false]")
    end)
    test("aura actions: " .. toc .. " cancel only the selected cancelable buff", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ auras = { player = {
                { name = "Curse", instanceID = 1, harmful = true },
                { name = "Fixed", instanceID = 2, cancelable = false },
                { name = "Guard", instanceID = 3, source = "player" },
                { name = "Ward", instanceID = 4 },
            } } })
            local updates = watch("UNIT_AURA")
            CancelUnitBuff("player", 1, "HELPFUL")
            CancelUnitBuff("player", 1, "HARMFUL")
            assert(#updates == 0)
            CancelUnitBuff("player", 2, "HELPFUL")
            assert(C_UnitAuras.GetAuraDataByIndex("player", 2, "HELPFUL").name == "Ward")
            CancelSpellByName("Ward")
            CancelSpellByName("Curse")
            assert(C_UnitAuras.GetAuraDataByIndex("player", 1, "HARMFUL").name == "Curse")
            assert(C_UnitAuras.GetAuraDataByIndex("player", 2, "HELPFUL") == nil)
            return #updates
        end, toc), "returned [2]")
    end)
    test("form actions: " .. toc .. " update the form index and active row", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { form = 1, forms = {
                { formID = 10 },
                { formID = 20, active = true },
                { formID = 30, castable = false },
                { formID = 40, spellID = 768 },
            } }, cooldowns = { spells = { [768] = { duration = 10, remaining = 10 } } } })
            local updates = watch("UPDATE_SHAPESHIFT_FORM")
            CastShapeshiftForm(4)
            assert(GetShapeshiftFormID() == 10 and select(2, GetShapeshiftFormInfo(1)))
            CastShapeshiftForm(3)
            assert(GetShapeshiftForm() == 1 and #updates == 0)
            CastShapeshiftForm(2)
            assert(GetShapeshiftForm() == 2 and GetShapeshiftFormID() == 20)
            assert(not select(2, GetShapeshiftFormInfo(1)) and select(2, GetShapeshiftFormInfo(2)))
            CancelShapeshiftForm()
            CancelShapeshiftForm()
            assert(GetShapeshiftForm() == 0 and GetShapeshiftFormID() == nil)
            assert(not select(2, GetShapeshiftFormInfo(2)))
            return #updates
        end, toc), "returned [2]")
    end)
    test("spell banks: " .. toc .. " targeting flags and cancellation are spell-specific", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ spellbook = { tabs = { { spells = { { id = 777701, tradeEnchant = true, jumpsUpgradeTrack = true },
                { id = 777702 } } } } }, active = { 777702 } })
            local s = C_Spell
            CastSpellByID(777701)
            local first = J(s.TargetSpellIsEnchanting(), s.TargetSpellJumpsUpgradeTrack(), s.TargetSpellReplacesBonusTree())
            s.CancelSpellByID(777702)
            local active = J(SpellIsTargeting(), s.IsCurrentSpell(777702))
            s.CancelSpellByID(777701)
            return J(first, active, SpellIsTargeting(), s.TargetSpellIsEnchanting())
        end, toc), "returned [true|true|false|true|false|false|false]")
    end)
end

test("spell banks: Forever slot and spell autocasts share state, search distinguishes active class lines", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { name = "General", spells = { { id = 777710, levelLearned = 6 } } },
            { name = "Arts", skillLineID = 91, isClass = true, spells = {
                { id = 777711, name = "Bolt", autoCastAllowed = true, classTalent = true, levelLearned = 6, helpful = true,
                    useCount = 4, description = "Aid", tradeSkillLink = "trade:1", disenchant = true, hasRange = true },
                { id = 777712, offSpec = true, levelLearned = 6, pvpTalent = true } } } } } })
        local b, s = C_SpellBook, C_Spell
        b.SetSpellBookItemAutoCastEnabled(2, 0, true)
        local first = J(J(s.GetSpellAutoCast(777711)), b.GetClassSkillLineInfo().name, b.GetSkillLineIndexByID(91),
            b.GetSpellBookItemSkillLineIndex(2, 0), table.concat(b.GetCurrentLevelSpells(6), ","), b.IsSpellBookItemOffSpec(3, 0))
        s.ToggleSpellAutoCast("Bolt")
        local second = J(J(b.GetSpellBookItemAutoCast(2, 0)), b.GetSpellBookItemAutoCast(2, 1) == nil,
            b.GetSpellBookItemDescription(2, 0), b.GetSpellBookItemLevelLearned(2, 0), b.GetSpellBookItemCastCount(2, 0), b.GetSpellBookItemTradeSkillLink(2, 0))
        b.ToggleSpellBookItemAutoCast(2, 0)
        return J(first, second, b.IsClassTalentSpellBookItem(2, 0), b.IsPvPTalentSpellBookItem(3, 0), b.SpellBookItemHasRange(2, 0),
            b.IsSpellBookItemHelpful(2, 0), b.ContainsAnyDisenchantSpell(), s.GetSpellAutoCast(777711))
    end, FOREVER), "returned [true|true|Arts|2|2|777710,777711|true|true|false|true|Aid|6|4|trade:1|true|true|true|true|true|true|true]")
end)

test("spell banks: Forever charge, cooldown, lockout and category use the same snapshot", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { 777710 } } } }, player = { spellCosts = { [777710] = { { cost = 12 } } } },
            cooldowns = { items = { [19] = { start = 4, duration = 5, categoryID = 8, spellID = 777710 } },
                spells = { [777710] = { start = 3, duration = 9, categoryID = 8, charges = { current = 1, max = 2, start = 2, duration = 6 },
                    lossOfControl = { start = 2, duration = 7 } } } } })
        local b, s = C_SpellBook, C_Spell
        return J(b.GetSpellBookItemCharges(1, 0).currentCharges, b.GetSpellBookItemChargeDuration(1, 0):GetTotalDuration(),
            b.GetSpellBookItemCooldown(1, 0).startTime, b.GetSpellBookItemCooldownDuration(1, 0):GetTotalDuration(),
            J(b.GetSpellBookItemLossOfControlCooldown(1, 0)), b.GetSpellBookItemLossOfControlCooldownDuration(1, 0):GetTotalDuration(),
            b.GetSpellBookItemPowerCost(1, 0)[1].cost, b.GetSpellBookItemCooldown(2, 0) == nil, s.GetItemCooldown(19).duration,
            s.GetItemCooldown(18) == nil, s.GetLastCategoryCooldownSource(8))
    end, FOREVER), "returned [1|6|3|9|2|7|7|12|true|5|true|777710|19]")
end)

test("spell banks: Forever casts, introductions and weapon cancellation remain local", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { weaponEnchants = { main = { id = 19 }, off = { id = 20 } } }, active = { 777712 },
            spellbook = { tabs = { { spells = { { id = 777710, name = "Spark", tradeEnchant = true, checksItemCondition = true },
                { id = 777711, intro = true }, { id = 777712, autoRepeat = true } } } } } })
        local b, s = C_SpellBook, C_Spell
        b.CastSpellBookItem(1, 0, true)
        local first = J(s.GetTargetSpellID(), s.TargetSpellChecksItemCondition(), s.IsActiveSpell(777712), s.CancelAutoRepeatSpell(), s.CancelAutoRepeatSpell())
        b.SetBarSlotFromIntro(777711, 5)
        s.CancelItemTempEnchantment(0, 2)
        local main, _, _, _, off = GetWeaponEnchantInfo()
        return J(first, s.IsActiveSpell(777712), main, off, (select(2, GetActionInfo(5))))
    end, FOREVER), "returned [777710|true|true|true|false|false|false|true|777711]")
end)

test("spell banks: Forever aura, appearance and maw metadata return fresh arrays", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { { id = 777710, healthChange = 3,
            powerTypeChanges = { { powerType = 1, change = 5 } }, deadlyDebuffInfo = { priority = 7 }, modifiedAppearances = { 22 },
            mawPower = { rarityID = 4, rarityBorderAtlas = "Purple", link = "maw:1" } } } } } } })
        local s = C_Spell
        local h, powers = s.GetAuraStatChanges(777710)
        powers[1].change = 42
        s.GetItemModifiedAppearancesApplied(777710)[1] = 44
        return J(h, select(2, s.GetAuraStatChanges(777710))[1].change, s.GetItemModifiedAppearancesApplied(777710)[1],
            s.GetDeadlyDebuffInfo(777710).priority, s.GetMawPowerBorderAtlasBySpellID(777710), s.GetMawPowerLinkBySpellID(777710),
            s.GetMawPowerRarityInfoBySpellID(777710))
    end, FOREVER), "returned [3|5|22|7|Purple|maw:1|4|Purple]")
end)

test("chat state: window settings, saved geometry and filters are independent", function()
    local function f()
        SetChatWindowName(3, "Trade"); SetChatWindowSize(3, 16)
        SetChatWindowColor(3, .5, .25, 1); SetChatWindowAlpha(3, 0)
        SetChatWindowShown(3, true); SetChatWindowLocked(3, true); SetChatWindowUninteractable(3, true)
        SetChatWindowDocked(3, 2)
        SetChatWindowSavedPosition(3, "BOTTOMLEFT", -.5, .25); SetChatWindowSavedDimensions(3, 405, 120)
        AddChatWindowMessages(3, "SAY"); AddChatWindowMessages(3, "GUILD"); AddChatWindowMessages(3, "GUILD")
        RemoveChatWindowMessages(3, "SAY")
        local saved = J(GetChatWindowInfo(3))
        SetChatWindowDocked(3, nil); SetChatWindowShown(3, false)
        local shown, _, dock = select(7, GetChatWindowInfo(3))
        return J(saved, shown, dock, GetChatWindowInfo(1), J(GetChatWindowSavedPosition(3)),
            J(GetChatWindowSavedDimensions(3)), select("#", GetChatWindowMessages(4)), GetChatWindowMessages(3))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [Trade|16|0.5|0.25|1|0|true|true|2|true|false|nil|General|BOTTOMLEFT|-0.5|0.25|405|120|0|GUILD]")
    end
end)

test("chat state: a configured channel overrides only its own measured shortcut", function()
    withRealData()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local shortcut = C_ChatInfo.GetChannelShortcutForChannelID
            local before = shortcut(2)
            ctx.character({ channels = { { name = "Local", zoneChannelID = 2, shortcut = "Mine" } } })
            local configured = shortcut(2)
            ctx.character({ channels = {} })
            return J(before, configured, shortcut(2), shortcut(999) == nil)
        end, client), "returned [Trade|Mine|Trade|true]")
    end
end)

test("chat state: membership, subscriptions and swaps share channel identities", function()
    local function f(ctx)
        ctx.character({ channels = { { name = "General - Forest", shortcut = "General", instanceID = 27, zoneChannelID = 8 } } })
        local c = C_ChatInfo
        local events = watch("CHANNEL_UI_UPDATE")
        local _, name = JoinPermanentChannel("RaidGroup", nil, 3)
        JoinChannelByName("raidgroup", nil, 3)
        JoinTemporaryChannel("Other")
        AddChatWindowChannel(3, "General"); RemoveChatWindowChannel(3, "Other")
        local subscribed = J(GetChatWindowChannels(3))
        local info = c.GetChannelInfoFromIdentifier("1")
        info.shortcut = "changed"
        c.SwapChatChannelsByChannelIndex(1, 2); c.SwapChatChannelsByChannelIndex(2, 99)
        local zone = c.GetChannelInfoFromIdentifier("general")
        local count = c.GetNumActiveChannels()
        LeaveChannelByName("RaidGroup"); LeaveChannelByName("Missing")
        return J(name, count, subscribed, zone.name, zone.localID, zone.instanceID, zone.zoneChannelID, zone.channelType,
            c.GetChannelShortcutForChannelID(8), c.GetChannelShortcut(1), c.GetChannelInfoFromIdentifier("RaidGroup") == nil,
            c.GetNumActiveChannels(), GetNumDisplayChannels(), GetChannelName("Other"), #events, GetChatWindowChannels(3))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [RaidGroup|3|RaidGroup|0|General|8|General - Forest|2|27|8|1|General|General|true|2|2|2|4|General|8]")
    end
end)

test("chat state: channel invites can be declined or accepted without changing other invites", function()
    local function f(ctx)
        local events = watch("CHANNEL_INVITE_REQUEST", "CHANNEL_UI_UPDATE")
        ctx.character({ channels = {
            { name = "Joined" },
            invites = { { channel = "Declined", inviter = "Ada" }, { channel = "Accepted", inviter = "Bob" } },
        } })
        local requests = table.concat(events, ",")
        local n = #events
        DeclineChannelInvite("Missing")
        DeclineChannelInvite("Joined")
        local pending = #ctx.character().channels.invites
        DeclineChannelInvite("declined")
        DeclineChannelInvite("DECLINED")
        local afterDecline = ctx.character().channels.invites
        local unchanged = #events == n and C_ChatInfo.GetNumActiveChannels() == 1 and GetChannelName("Declined") == 0
        local zone, name = JoinPermanentChannel("Accepted", nil, 3, 1)
        return J(requests, pending, #afterDecline, afterDecline[1].channel, unchanged, zone, name,
            #ctx.character().channels.invites, C_ChatInfo.GetNumActiveChannels(), #events - n, GetChatWindowChannels(3))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [CHANNEL_UI_UPDATE,CHANNEL_INVITE_REQUEST|Declined|Ada,CHANNEL_INVITE_REQUEST|Accepted|Bob|2|1|Accepted|true|0|Accepted|0|2|1|Accepted|0]")
    end
end)

test("chat state: local rules follow swaps and zone IDs stay stable", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ channels = { { name = "Mentors", zoneChannelID = 17, ruleset = Enum.ChatChannelRuleset.Mentor, regional = true },
            { name = "Local" } } })
        local c = C_ChatInfo
        c.SwapChatChannelsByChannelIndex(1, 2)
        return J(c.GetChannelRuleset(1), c.GetChannelRuleset(2), c.GetChannelRulesetForChannelID(17),
            c.IsChannelRegional(1), c.IsChannelRegional(2), c.IsChannelRegionalForChannelID(17))
    end, FOREVER), "returned [0|1|1|false|true|true]")
    T.eq(ok(9, function() return C_ChatInfo.GetChannelRuleset == nil, C_ChatInfo.IsChannelRegional == nil end, ERA), "returned [true, true]")
end)

test("chat state: logging toggles are independent and presence follows player state", function()
    local function f(ctx)
        ctx.character({ player = { afk = true } })
        LoggingChat(true)
        local first = J(IsChatAFK(), IsChatDND(), C_ChatInfo.IsLoggingChat(), C_ChatInfo.IsLoggingCombat())
        ctx.character({ player = { dnd = true } })
        LoggingChat(false); LoggingCombat(true); SetCVar("advancedCombatLogging", "1")
        return J(first, IsChatAFK(), IsChatDND(), C_ChatInfo.IsLoggingChat(), C_ChatInfo.IsLoggingCombat())
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [true|false|true|false|false|false|true|false|true|true]") end
end)

-- === feat/bar-defaults: the fake_defaults answers the coverage report counted defaulted now come from state or data ===
-- The screen from the CVars and the screen area, the character's place from the map tree, the mouse and keyboard from the widget model, raid
-- markers, the season and the addon list's enable state. The idle answers stay what level 8 and the idle level 9 character answered.
do
    local function J(...) local o = {}; for i = 1, select("#", ...) do o[i] = tostring((select(i, ...))) end; return table.concat(o, "|") end
    local function watch(...)
        local got = {}
        local f = CreateFrame("Frame")
        for _, ev in ipairs({ ... }) do f:RegisterEvent(ev) end
        f:SetScript("OnEvent", function(_, ev, ...) got[#got + 1] = J(ev, ...) end)
        return got
    end

    test("level 9 bar: the idle character keeps its old answers for the screen, the place, the mouse and the season", function()
        T.eq(ok(9, function()
            return J(GetScreenWidth(), GetScreenHeight(), GetPhysicalScreenSize(), GetZoneText(), GetRealZoneText(), GetSubZoneText(), GetMinimapZoneText(),
                C_Map.GetBestMapForUnit("player"), UnitOnTaxi("player"), GetPlayerFacing(), UnitXP("player"), UnitXPMax("player"),
                IsMouseButtonDown("LeftButton"), #GetMouseFoci(), GetShapeshiftForm(), C_Seasons.GetActiveSeason(), GetFramerate(), IsModifiedClick("CHATLINK"),
                IsMetaKeyDown(), tostring(GetCurrentKeyBoardFocus()), tostring(GetRaidTargetIndex("player")), GetMaxPlayerLevel())
        end, ERA), "returned [1920|1080|1920|Stormwind City|Stormwind City||Stormwind City|1453|false|0|0|60000|false|0|0|nil|60|false|false|nil|nil|60]")
    end)

    test("level 9 bar: the screen follows the resolution CVar and the screen area, and the UI scale divides 768 into the height", function()
        T.eq(ok(9, function(ctx)
            local got = watch("DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED")
            SetCVar("gxWindowedResolution", "1280x720")
            local a = J(GetPhysicalScreenSize()) .. "/" .. J(GetScreenWidth(), GetScreenHeight())
            ctx.character({ screen = { width = 1024, height = 768, uiScale = 0.5, framerate = 144 } })
            local b = J(GetPhysicalScreenSize()) .. "/" .. J(GetScreenWidth(), GetScreenHeight(), GetFramerate())
            ctx.character({ screen = false })
            return a .. "#" .. b .. "#" .. table.concat(got, ",") .. "#" .. J(GetScreenHeight())
        end, ERA), "returned [1280|720/1280|720#1024|768/2048|1536|144#DISPLAY_SIZE_CHANGED,UI_SCALE_CHANGED,DISPLAY_SIZE_CHANGED,UI_SCALE_CHANGED#720]")
    end)

    test("level 9 bar: a UI scale CVar sets the screen height when the scale is in use", function()
        T.eq(ok(9, function()
            SetCVar("useUiScale", "1"); SetCVar("uiScale", "0.64")
            return J(GetScreenHeight(), GetScreenWidth())
        end, ERA), "returned [1200|2133.3333333333]")
    end)

    test("level 9 bar: the character's map names the zone, gives the position and the world position, and fires the zone events", function()
        T.eq(ok(9, function(ctx)
            local got = watch("ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED")
            ctx.character({ location = { mapID = 1411, subzone = "Razor Hill", x = 0.5, y = 0.5, facing = 1.5, taxi = true } })
            local x, y, z, instance = UnitPosition("player")
            local pos = C_Map.GetPlayerMapPosition(1411, "player")
            local kal = C_Map.GetPlayerMapPosition(1414, "player")
            local off = C_Map.GetPlayerMapPosition(1415, "player") -- another instance
            local outside = C_Map.GetPlayerMapPosition(1412, "player") -- Mulgore: the same instance, a place the character is not in
            return J(C_Map.GetBestMapForUnit("player"), GetZoneText(), GetRealZoneText(), GetSubZoneText(), GetMinimapZoneText(), GetPlayerFacing(), UnitOnTaxi("player"),
                ("%.2f"):format(x), ("%.2f"):format(y), z, instance, ("%.2f"):format(pos.x), ("%.2f"):format(pos.y), ("%.3f"):format(kal.x), ("%.3f"):format(kal.y),
                tostring(off), tostring(outside)) .. "#" .. table.concat(got, ",")
        end, ERA), "returned [1411|Durotar|Durotar|Razor Hill|Razor Hill|1.5|true|45.83|-4606.25|0|1|0.50|0.50|0.589|0.520|nil|nil#ZONE_CHANGED_NEW_AREA,ZONE_CHANGED]")
    end)

    test("level 9 bar: a zone text in the state wins over the map's name, and an unlocated character keeps the idle place", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ location = { zone = "Elwynn Forest", minimapZone = "Goldshire" } })
            return J(GetZoneText(), GetRealZoneText(), GetSubZoneText(), GetMinimapZoneText(), C_Map.GetBestMapForUnit("player"), UnitPosition("player") ~= nil)
        end, ERA), "returned [Elwynn Forest|Elwynn Forest||Goldshire|1453|true]")
        local _, s = at(9, function(ctx) ctx.character({ location = { mapID = "Durotar" } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(tostring(s.detail):find("location.mapID is a number", 1, true), tostring(s.detail))
    end)

    test("level 9 bar: the mouse buttons held, the frame under the pointer and the edit box with the keyboard come from the state", function()
        T.eq(ok(9, function(ctx)
            local low = CreateFrame("Button", nil, UIParent); low:SetSize(100, 100); low:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            local high = CreateFrame("Button", nil, UIParent); high:SetSize(40, 40); high:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 10)
            high:SetFrameLevel(low:GetFrameLevel() + 5)
            local plain = CreateFrame("Frame", nil, UIParent); plain:SetSize(400, 400); plain:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            local idle = J(IsMouseButtonDown("LeftButton"), #GetMouseFoci())
            ctx.character({ input = { buttons = { "LeftButton" }, pointer = { 20, 20 } } })
            local over = GetMouseFoci()[1]
            local a = J(IsMouseButtonDown("LeftButton"), IsMouseButtonDown(1), IsMouseButtonDown("RightButton"), IsMouseButtonDown(), over == high, GetCursorPosition())
            ctx.character({ input = { pointer = { 80, 80 } } })
            local b = J(GetMouseFoci()[1] == low, IsMouseButtonDown())
            ctx.character({ input = { pointer = { 300, 300 } } })
            local c = J(#GetMouseFoci())
            high:Hide()
            ctx.character({ input = { pointer = { 20, 20 } } })
            local d = J(GetMouseFoci()[1] == low)
            local eb = CreateFrame("EditBox", nil, UIParent)
            eb:SetFocus()
            local e = J(GetCurrentKeyBoardFocus() == eb)
            eb:ClearFocus()
            return idle .. "#" .. a .. "#" .. b .. "#" .. c .. "#" .. d .. "#" .. e .. "#" .. tostring(GetCurrentKeyBoardFocus())
        end, ERA), "returned [false|0#true|true|false|true|true|20|20#true|false#0#true#true#nil]")
    end)

    for _, toc in ipairs({ ERA, FOREVER }) do
        test("input devices: " .. toc .. " follows the seeded current device", function()
            T.eq(ok(9, function(ctx)
                local function active() return J(IsUsingMouse(), IsUsingGamepad()) end
                local idle = active()
                ctx.character({ input = { gamepad = { enabled = true, activeDeviceID = 7 } } })
                local enabled = active()
                ctx.character({ input = { device = "mouse" } })
                local mouse = active()
                ctx.character({ input = { device = "gamepad", gamepad = { enabled = true, activeDeviceID = 7 } } })
                local gamepad = active()
                ctx.character({ input = { device = "keyboard" } })
                local keyboard = active()
                ctx.character({ input = false })
                return table.concat({idle, enabled, mouse, gamepad, keyboard, active()}, "#")
            end, toc), "returned [false|false#false|false#true|false#false|true#false|false#false|false]")
            local _, step = at(9, function(ctx) ctx.character({ input = { device = "touch" } }) end, toc)
            T.eq(step.ok, false)
            T.ok(tostring(step.detail):find("input.device", 1, true), tostring(step.detail))
        end)
    end

    test("level 9 bar: a frame in a higher strata takes the mouse focus over a frame of a higher level", function()
        T.eq(ok(9, function(ctx)
            local a = CreateFrame("Button", nil, UIParent); a:SetSize(100, 100); a:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            local b = CreateFrame("Button", nil, UIParent); b:SetSize(100, 100); b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            a:SetFrameStrata("DIALOG"); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(a:GetFrameLevel() + 10)
            ctx.character({ input = { pointer = { 5, 5 } } })
            return J(GetMouseFoci()[1] == a, GetMouseFoci()[1] == b)
        end, ERA), "returned [true|false]")
    end)

    test("level 9 bar: a modified click is down when the modifier key it names is down, SetModifiedClick changes the key", function()
        T.eq(ok(9, function(ctx)
            local up = J(IsModifiedClick("CHATLINK"), IsModifiedClick("DRESSUP"), IsModifiedClick("FOCUSCAST"), IsModifiedClick(), GetModifiedClick("CHATLINK"), select("#", GetModifiedClick("NOSUCH")), select("#", GetModifiedClick("SOCKETITEM")))
            ctx.modifier("shift", true)
            local shift = J(IsModifiedClick("CHATLINK"), IsModifiedClick("DRESSUP"), IsModifiedClick())
            SetModifiedClick("CHATLINK", "CTRL")
            local moved = J(IsModifiedClick("CHATLINK"), GetModifiedClick("CHATLINK"))
            SetModifiedClick("FOCUSCAST", "SHIFT")
            return up .. "#" .. shift .. "#" .. moved .. "#" .. J(IsModifiedClick("FOCUSCAST"), IsMetaKeyDown())
        end, ERA), "returned [false|false|false|false|SHIFT-BUTTON1|1|1#true|false|true#false|CTRL#true|false]") -- C5 records one nil for each unknown action
    end)

    test("level 9 bar: a raid marker sits on one unit, SetRaidTarget moves it and fires RAID_TARGET_UPDATE", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Boar" }, markers = { target = 8 } })
            local got = watch("RAID_TARGET_UPDATE")
            local a = J(GetRaidTargetIndex("target"), tostring(GetRaidTargetIndex("player")), tostring(GetRaidTargetIndex("focus")))
            SetRaidTarget("player", 8)
            local b = J(tostring(GetRaidTargetIndex("target")), GetRaidTargetIndex("player"))
            SetRaidTarget("player", 0)
            return a .. "#" .. b .. "#" .. J(tostring(GetRaidTargetIndex("player")), #got)
        end, ERA), "returned [8|nil|nil#nil|8#nil|2]")
        local _, s = at(9, function(ctx) ctx.character({ markers = { target = 9 } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(tostring(s.detail):find("needs a symbol 1 to 8", 1, true), tostring(s.detail))
    end)

    test("level 9 bar: the player's xp, season, form, stats, range and item names come from the state", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 20, xp = 1234, season = "SeasonOfDiscovery", form = 1, forms = 3, maxLevel = 70 },
                stats = { attributes = { [1] = 77 }, defense = { 100, 5 } },
                target = { name = "Boar", inRange = true, incomingHeal = 12 },
                bags = { [0] = { slots = { [1] = { id = 2589, name = "Linen Cloth", quality = 1, texture = 132 } } } } })
            return J(UnitXP("player"), UnitXPMax("player"), C_Seasons.GetActiveSeason(), GetShapeshiftForm(), GetNumShapeshiftForms(), GetMaxPlayerLevel(),
                UnitStat("player", 1), tostring(UnitStat("player", 2) ~= nil), UnitDefense("player"), tostring((C_Spell.IsSpellInRange(1, "target"))),
                tostring((C_Item.IsItemInRange(2589, "target"))), UnitGetIncomingHeals("target"), C_Item.GetItemNameByID(2589), C_Item.GetItemIconByID(2589),
                C_Item.GetItemQualityByID(2589), tostring((C_Item.GetItemNameByID(999999))))
        end, ERA), "returned [1234|20000|2|1|3|70|77|true|100|true|true|12|Linen Cloth|132|1|nil]")
        local _, s = at(9, function(ctx) ctx.character({ player = { season = "NoSuchSeason" } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(tostring(s.detail):find("not in Enum.SeasonID", 1, true), tostring(s.detail))
    end)

    test("level 9 bar: DisableAddOn and EnableAddOn keep a flag per addon; level 8 keeps the old answers", function()
        local function f()
            local name = C_AddOns.GetAddOnInfo(1)
            local a = J(C_AddOns.GetAddOnEnableState(name), select(4, C_AddOns.GetAddOnInfo(name)), tostring(select(5, C_AddOns.GetAddOnInfo(name))))
            C_AddOns.DisableAddOn(name)
            local b = J(C_AddOns.GetAddOnEnableState(name), select(4, C_AddOns.GetAddOnInfo(name)), tostring(select(5, C_AddOns.GetAddOnInfo(name))))
            C_AddOns.EnableAddOn(name)
            return a .. "#" .. b .. "#" .. J(C_AddOns.GetAddOnEnableState(name), C_AddOns.IsAddOnLoadOnDemand(name))
        end
        T.eq(ok(9, f, ERA), "returned [2|true|#0|false|DISABLED#2|false]", "gap H9: a loadable addon has the reason \"\" at level 9")
        T.eq(ok(8, f, ERA), "returned [2|true|nil#2|true|nil#2|false]")
    end)

    -- gap H9, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): a name that is no addon answers the name, loadable false, "MISSING"; an index out of range raises
    test("level 9: GetAddOnInfo answers a missing name and an index out of range as the game does", function()
        local function f()
            local missing = { C_AddOns.GetAddOnInfo("CTProbeNoSuchAddon") }
            local ok0, err0 = pcall(C_AddOns.GetAddOnInfo, 0)
            local name = C_AddOns.GetAddOnInfo(1)
            return J(missing[1], tostring(missing[2]), tostring(missing[3]), tostring(missing[4]), missing[5], missing[6], select("#", C_AddOns.GetAddOnInfo("CTProbeNoSuchAddon")),
                tostring(ok0), (tostring(err0):gsub("%d+ %- Usage.*", "N")), (C_AddOns.GetAddOnInfo(name:upper())), tostring(C_AddOns.DoesAddOnExist("CTProbeNoSuchAddon")),
                C_AddOns.GetAddOnEnableState("CTProbeNoSuchAddon"))
        end
        T.eq(ok(9, f, ERA), "returned [CTProbeNoSuchAddon|nil|nil|false|MISSING|INSECURE|6|false|bad argument #1 to '?' (Invalid index 0. AddOn index must be in the range of 1 to N|MOCKADDON|false|0]")
        T.eq(ok(8, function() return tostring(C_AddOns.GetAddOnInfo("CTProbeNoSuchAddon")) end, ERA), "returned [nil]", "level 8 keeps nil")
    end)

    test("level 9 bar: GetBindingText joins the census's modifier and key strings, and the binding set follows SaveBindings", function()
        T.eq(ok(9, function()
            local text = GetBindingText("ALT-CTRL-ENTER")
            local want = (ALT_KEY_TEXT or "ALT") .. "-" .. (CTRL_KEY_TEXT or "CTRL") .. "-" .. (KEY_ENTER or "ENTER")
            local a = J(text == want, GetBindingText("F13") , GetBindingText("X", "NO_SUCH_"), GetBindingText(nil) == "", GetCurrentBindingSet())
            SaveBindings(2)
            return a .. "#" .. J(GetCurrentBindingSet())
        end, ERA), "returned [true|F13|X|true|1#2]")
    end)

    -- gap M12, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): "" and a folder are not known files, a TOC file is not, 134400 is known, 0 is not, no argument raises
    test("level 9: C_UIFileAsset.IsKnownFile answers a folder, a TOC file, an id and no argument as the game does", function()
        local f = function()
            local K = C_UIFileAsset.IsKnownFile
            local ok0, err0 = pcall(K, nil)
            return J(tostring(K("")), tostring(K("Interface\\Icons")), tostring(K("Interface\\Icons\\INV_Misc_QuestionMark")), tostring(K("interface/icons/inv_misc_questionmark")),
                tostring(K("Fonts\\FRIZQT__.TTF")), tostring(K("Interface\\AddOns\\MockAddon\\Hook.toc")), tostring(K("Interface\\AddOns\\MockAddon\\Hook.lua")), tostring(K(134400)), tostring(K(0)), tostring(ok0), err0)
        end
        T.eq(ok(9, f, ERA), "returned [false|false|true|true|true|false|true|true|false|false|bad argument #1 to '?' (Usage: local isValid = C_UIFileAsset.IsKnownFile(asset))]")
    end)

    -- gaps C8 and P7, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): a kit or file that plays answers true and a handle; 0, an id past the data and a missing addon file answer nothing
    test("level 9: PlaySound and PlaySoundFile answer true and a handle, or nothing, as the game does", function()
        local f = function()
            local function r(...) return select("#", ...) .. ":" .. tostring((...)) .. ":" .. type((select(2, ...))) end
            local ok0, err0 = pcall(PlaySound, "x", "SFX")
            return J(r(PlaySound(856, "SFX")), r(PlaySound(99999999, "SFX")), r(PlaySound(0, "SFX")), r(PlaySoundFile(567482, "SFX")), r(PlaySoundFile("Sound\\Interface\\iUiInterfaceButtonA.ogg", "SFX")),
                r(PlaySoundFile("Interface\\AddOns\\MockAddon\\nosuch.ogg", "SFX")), tostring(ok0), (tostring(err0):gsub("%-?%d+ to %-?%d+ %- Usage.*", "N")))
        end
        T.eq(ok(9, f, ERA), "returned [2:true:number|0:nil:nil|0:nil:nil|2:true:number|2:true:number|0:nil:nil|false|bad argument #1 to '?' (outside of expected range N]")
    end)

    -- gap C6, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): a second argument shortens the modifiers; Left and Right name the side keys
    test("level 9: GetBindingText shortens the modifiers with a second argument and names the side modifier keys", function()
        local f = function()
            return J(GetBindingText("ALT-CTRL-SHIFT-F1"), GetBindingText("ALT-CTRL-SHIFT-F1", "KEY_"), GetBindingText("ALT-F1", "KEY_", true), GetBindingText("ALT-"), GetBindingText("ALT-", "KEY_"),
                GetBindingText("SHIFT--", "KEY_"), GetBindingText("LSHIFT"), GetBindingText("RCTRL"), GetBindingText("NOSUCHKEY"), GetBindingText("SHIFT-NOSUCHKEY", true))
        end
        T.eq(ok(9, f, ERA), "returned [ALT-CTRL-SHIFT-F1|a-c-s-F1|a-F1|ALT-|a-|s--|Left SHIFT|Right CTRL|NOSUCHKEY|s-NOSUCHKEY]")
    end)

    test("level 9 bar: the coverage report counts the state-backed calls modeled and the harvest-backed ones measured", function()
        local restore = H.snapshot()
        T.finally(restore)
        local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
            clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
        for _, name in ipairs({ "GetScreenHeight", "GetScreenWidth", "GetPhysicalScreenSize", "GetRealZoneText", "GetMouseFoci", "IsMouseButtonDown",
            "C_Map.GetBestMapForUnit", "UnitOnTaxi", "UnitPosition", "GetRaidTargetIndex", "IsModifiedClick", "UnitXP", "C_Seasons.GetActiveSeason",
            "GetBindingKey", "GetBindingAction", "SetOverrideBindingClick", "SetBinding", "SaveBindings", "GetCurrentBindingSet", "C_KeyBindings.GetBindingByKey" }) do
            T.eq(st.installedFrom[name], "character-state", name)
        end
        for _, name in ipairs({ "C_AddOns.LoadAddOn", "C_AddOns.GetAddOnInfo", "C_ChatInfo.RegisterAddonMessagePrefix", "CombatLogGetCurrentEventInfo", "GetBindingText", "C_ClassColor.GetClassColor", "C_UIFileAsset.IsKnownFile" }) do
            T.eq(st.installedFrom[name], "fake_defaults.lua (behavior)", name)
        end
        for _, name in ipairs({ "C_Map.GetMapInfo", "C_Map.GetMapChildrenInfo", "C_Map.GetWorldPosFromMapPos" }) do
            T.eq(st.installedFrom[name], "harvest", name)
        end
    end)
end
-- === end of feat/bar-defaults ===

-- === feat/l9-widgetstate (second part): scale in the anchors, the cursor, object security, content height and the model ===
test("level 9 widget state: a scaled frame's rectangle is in its own units and moves the frames anchored to it", function()
    T.eq(ok(9, function()
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(100, 50); f:SetScale(2); f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 20)
        local g = CreateFrame("Frame", nil, UIParent)
        g:SetSize(10, 10); g:SetPoint("LEFT", f, "RIGHT", 0, 0)
        local kid = CreateFrame("Frame", nil, f)
        kid:SetSize(10, 10); kid:SetPoint("BOTTOMLEFT", 5, 5)
        return table.concat({ table.concat({ f:GetRect() }, "-"), f:GetRight(), g:GetLeft(), kid:GetLeft(), kid:GetBottom() }, ",")
    end, FOREVER), "returned [10-20-100-50,110,220,15,25]")
end)

test("level 9 widget state: the cursor is over the frame a test moved it to; IsMouseOver reads the rectangle and its offsets", function()
    T.eq(ok(9, function(ctx)
        local H = { moveCursor = ctx.moveCursor }
        local f = CreateFrame("Button", nil, UIParent) -- a plain Frame takes no mouse focus
        f:SetSize(100, 100); f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        local out = { tostring(f:IsMouseOver()), tostring(f:IsMouseMotionFocus()), #GetMouseFoci() }
        H.moveCursor(f)
        local x, y = GetCursorPosition()
        out[#out + 1] = tostring(f:IsMouseOver()); out[#out + 1] = tostring(f:IsMouseMotionFocus()); out[#out + 1] = tostring(GetMouseFoci()[1] == f)
        out[#out + 1] = x .. "-" .. y
        H.moveCursor(nil, 50, 120)
        out[#out + 1] = tostring(f:IsMouseOver()); out[#out + 1] = tostring(f:IsMouseOver(30, 0, 0, 0)); out[#out + 1] = tostring(f:IsMouseMotionFocus())
        H.moveCursor(f); f:Hide()
        out[#out + 1] = tostring(f:IsMouseOver())
        H.moveCursor()
        return table.concat(out, ",")
    end, FOREVER), "returned [false,false,0,true,true,true,50-50,false,true,false,false]")
end)

test("level 9 widget state: a forbidden frame restricts anchoring and tainted code cannot access it; secret values stay off", function()
    withRealData() -- the recorded security reading of an addon frame must not hide what the model says of a forbidden one
    T.eq(ok(9, function()
        local f = CreateFrame("Frame", nil, UIParent)
        local before = { f:IsForbidden(), f:IsAnchoringRestricted(), f:CanBeAccessedInContext(), f:HasSecretValues() }
        f:AddForbiddenAspects(1)
        local was = issecure
        issecure = function() return false end
        local tainted = f:CanBeAccessedInContext()
        issecure = function() return true end
        local clean = f:CanBeAccessedInContext()
        issecure = was
        return table.concat({ tostring(before[1]), tostring(before[2]), tostring(before[3]), tostring(before[4]), tostring(f:IsForbidden()),
            tostring(f:IsAnchoringRestricted()), tostring(tainted), tostring(clean), tostring(f:HasSecretValues()) }, ",")
    end, FOREVER), "returned [false,false,true,false,true,true,false,true,false]")
end)

test("level 9 widget state: content height follows the text, and a model keeps what it shows", function()
    T.eq(ok(9, function()
        local h = CreateFrame("SimpleHTML", nil, UIParent)
        local none = h:GetContentHeight()
        h:SetText("one\ntwo")
        local m = CreateFrame("PlayerModel", nil, UIParent)
        local out = { tostring(m:GetDisplayInfo()), tostring(m:GetModelFileID()) }
        m:SetDisplayInfo(5)
        out[#out + 1] = tostring(m:GetDisplayInfo()); m:SetModel(123)
        out[#out + 1] = tostring(m:GetDisplayInfo()); out[#out + 1] = tostring(m:GetModelFileID())
        m:SetModel("Creature\\x.m2"); out[#out + 1] = tostring(m:GetModelFileID())
        m:SetModel(77); m:ClearModel(); out[#out + 1] = tostring(m:GetModelFileID())
        return none .. "," .. h:GetContentHeight() .. "," .. table.concat(out, ",")
    end, FOREVER), "returned [0,24,nil,nil,5,nil,123,nil,nil]")
end)
test("level 9 widget state: ctx.moveCursor and ctx.character input drive one cursor and one mouse focus rule", function()
    T.eq(ok(9, function(ctx)
        local lo = CreateFrame("Button", nil, UIParent); lo:SetSize(100, 100); lo:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        local hi = CreateFrame("Button", nil, UIParent); hi:SetSize(40, 40); hi:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 10)
        hi:SetFrameLevel(lo:GetFrameLevel() + 5)
        ctx.character({ input = { buttons = { "LeftButton" }, pointer = { 20, 20 } } })
        local a = { tostring(hi:IsMouseOver()), tostring(GetMouseFoci()[1] == hi), tostring(hi:IsMouseMotionFocus()) }
        ctx.moveCursor(lo) -- the center of lo (50, 50) is under hi too: the topmost frame takes the focus, not the frame moved to
        local x, y = GetCursorPosition()
        local b = { x .. "-" .. y, tostring(GetMouseFoci()[1] == hi), tostring(lo:IsMouseOver()), tostring(lo:IsMouseMotionFocus()) }
        ctx.moveCursor(nil, 80, 80)
        local c = { tostring(GetMouseFoci()[1] == lo), tostring(IsMouseButtonDown("LeftButton")) }
        ctx.character({ input = { pointer = { 20, 20 } } })
        local d = { tostring(GetMouseFoci()[1] == hi), tostring(hi:IsMouseOver()) }
        ctx.moveCursor()
        local e = { tostring(#GetMouseFoci()), GetCursorPosition() }
        return table.concat(a, ",") .. "#" .. table.concat(b, ",") .. "#" .. table.concat(c, ",") .. "#" .. table.concat(d, ",") .. "#" .. table.concat(e, ",")
    end, FOREVER), "returned [true,true,true#50-50,true,true,false#true,true#true,true#0,960,540]")
end)

test("level 9 cursor center follows the physical screen in Forever", function()
    T.eq(ok(9, function(ctx)
        T.same({ GetCursorCenterPosition() }, { 960, 540 })
        ctx.character({ screen = { width = 2560, height = 1440, uiScale = 0.5 }, input = { pointer = { 20, 40 } } })
        T.same({ GetCursorPosition() }, { 20, 40 })
        return J(GetCursorCenterPosition())
    end, FOREVER), "returned [1280|720]")
    T.eq(ok(9, function()
        return J(type(GetCursorCenterPosition), type(IsCursorVisible))
    end, ERA), "returned [nil|nil]")
end)

test("level 9 cursor visibility follows mouse look and gamepad cursor control in Forever", function()
    T.eq(ok(9, function(ctx)
        local initial = IsCursorVisible()
        MouselookStart()
        local looking = IsCursorVisible()
        MouselookStop()
        local mouse = IsCursorVisible()
        ctx.character({ input = { device = "gamepad", gamepad = { enabled = true } } })
        local gamepad = IsCursorVisible()
        SetGamePadCursorControl(true)
        local cursor = IsCursorVisible()
        SetGamePadCursorControl(false)
        return J(initial, looking, mouse, gamepad, cursor, IsCursorVisible())
    end, FOREVER), "returned [true|false|true|false|true|false]")
end)

test("level 8: ctx.moveCursor needs level 9", function()
    local _, s = at(8, function(ctx) return ctx.moveCursor() end, FOREVER)
    T.ok(not s.ok and tostring(s.detail):find("needs offline level 9", 1, true), tostring(s.detail))
end)
-- === end of feat/l9-widgetstate (second part) ===
-- === feat/bar-api: API answers that read the state (casting, cursor, stats, quest giver, loot, pvp, bindings, census data) ===
-- Each test sets the state with ctx.character and reads the answer the function gives; level 8 keeps its old answer where one test shows it.
test("cast results deliver one outcome with the original IDs and preserve other units", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_STOP")
            local other = { name = "Other", spellID = 17 }
            for _, outcome in ipairs({ "succeeded", "interrupted", "failed", "failed_quiet" }) do
                ctx.character({ casting = { target = other, player = { name = "Test", spellID = 133, castID = "Cast-1",
                    castBarID = outcome ~= "failed" and 8 or nil } } })
                ctx.character({ castResult = { unit = "player", outcome = outcome,
                    interruptedBy = outcome == "interrupted" and "Creature-2" or nil } })
            end
            local state = J(UnitCastingInfo("player"), (UnitCastingInfo("target")))
            ctx.reload()
            return state .. "#" .. J(UnitCastingInfo("player"), (UnitCastingInfo("target"))) .. "#" .. table.concat(got, ",")
        end, client), "returned [nil|Other#nil|Other#UNIT_SPELLCAST_SUCCEEDED|player|Cast-1|133|8,UNIT_SPELLCAST_STOP|player|Cast-1|133|8," ..
            "UNIT_SPELLCAST_INTERRUPTED|player|Cast-1|133|Creature-2|8,UNIT_SPELLCAST_STOP|player|Cast-1|133|8," ..
            "UNIT_SPELLCAST_FAILED|player|Cast-1|133|nil,UNIT_SPELLCAST_STOP|player|Cast-1|133|nil," ..
            "UNIT_SPELLCAST_FAILED_QUIET|player|Cast-1|133|8,UNIT_SPELLCAST_STOP|player|Cast-1|133|8]")
    end
end)

test("unit phases notify matching party and raid subscriptions after a snapshot", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local phases = {}
            local f = CreateFrame("Frame")
            f:RegisterUnitEvent("UNIT_PHASE", "party1", "raid2")
            f:SetScript("OnEvent", function(_, _, unit)
                phases[#phases + 1] = J(unit, UnitPhaseReason(unit))
            end)
            for _, groupType in ipairs({ "party", "raid" }) do
                local member = { name = "Traveler", guid = "Player-1-5" }
                local snapshot = { type = groupType, members = { member } }
                ctx.character({ group = snapshot })
                member.phaseReason = Enum.PhaseReason.Sharding
                ctx.character({ group = snapshot })
                ctx.character({ group = snapshot })
                member.phaseReason = nil
                ctx.character({ group = snapshot })
            end
            return table.concat(phases, ",")
        end, client), "returned [party1|1,party1|nil,raid2|1,raid2|nil]")
    end
end)

test("pet action snapshots notify bar listeners when a continuing pet changes actions", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local changes = {}
            local f = CreateFrame("Frame")
            f:RegisterEvent("PET_BAR_UPDATE")
            f:SetScript("OnEvent", function(_, _, ...)
                changes[#changes + 1] = J(select("#", ...), GetPetActionInfo(1))
            end)
            local pet = { name = "Scout", guid = "Pet-1", actions = { { name = "Bite", spellID = 17253 } } }
            ctx.character({ pet = pet })
            pet.actions[1].name = "Claw"
            ctx.character({ pet = pet })
            ctx.character({ pet = pet })
            pet.actions = {}
            ctx.character({ pet = pet })
            return table.concat(changes, ",")
        end, client), "returned [0|Claw|134400|false|false|false|false|17253|false|false,0]")
    end
end)

test("cast stops retain the cast bar ID on clear and cancel", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local stops = watch("UNIT_SPELLCAST_STOP")
            local function start()
                ctx.character({ casting = { player = { name = "Test", spellID = 133, castID = "Cast-1", castBarID = 8 } } })
            end
            start()
            ctx.character({ casting = false })
            start()
            assert(SpellStopCasting())
            assert(not SpellStopCasting())
            assert(UnitCastingInfo("player") == nil)
            return table.concat(stops, ",")
        end, client), "returned [UNIT_SPELLCAST_STOP|player|Cast-1|133|8,UNIT_SPELLCAST_STOP|player|Cast-1|133|8]")
    end
end)

test("cast results reject invalid transitions without changing the active cast", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED")
            local function rejects(result)
                return not pcall(ctx.character, { castResult = result })
            end
            local done = { unit = "player", outcome = "succeeded" }
            local absent = rejects(done)
            ctx.character({ casting = { player = { name = "Test", spellID = 133, castID = "Cast-1" } } })
            local bad = rejects({ unit = "player", outcome = "typo" }) and rejects({ unit = "player", outcome = "interrupted" })
                and rejects({ unit = "player", outcome = "failed", castID = "Cast-old" })
            local name = UnitCastingInfo("player")
            ctx.character({ casting = { player = { name = "Channel", channel = true, spellID = 5143 } } })
            local channel = rejects(done) and UnitChannelInfo("player") == "Channel"
            ctx.character({ casting = false })
            local cleared = #got
            ctx.character({ casting = { player = { name = "Test", spellID = 133 } } })
            ctx.character({ castResult = done })
            return J(absent, bad, name, channel, cleared, rejects(done), #got, got[1])
        end, client), "returned [true|true|Test|true|0|true|1|UNIT_SPELLCAST_SUCCEEDED|player|Cast-3-0-0-0-133-0000000000|133|nil]")
    end
end)

test("level 9 bar-api: UnitCastingInfo and UnitChannelInfo answer from the casting state, and the cast events fire", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_STOP")
        local idle = J(UnitCastingInfo("target"), UnitChannelInfo("target"))
        ctx.character({ target = { name = "Mage", class = "MAGE", hostile = true },
            casting = { target = { name = "Fireball", spellID = 133, duration = 3, elapsed = 1, notInterruptible = true, targetName = "Tester", targetClass = "WARRIOR" },
                player = { name = "Arcane Missiles", spellID = 5143, duration = 5, channel = true } } })
        local n, _, _, s, e, trade, castID, noInt, id = UnitCastingInfo("target")
        local cn, _, _, cs, ce, _, cNoInt, cid = UnitChannelInfo("player")
        local now = math.floor(GetTime() * 1000 + 0.5)
        local mid = J(n, e - s, now - s, trade, castID ~= nil, noInt, id, UnitChannelInfo("target"), cn, ce - cs, cNoInt, cid, UnitCastingInfo("player"),
            UnitSpellTargetName("target"), UnitSpellTargetClass("target"))
        ctx.character({ casting = false })
        return idle .. "#" .. mid .. "#" .. J(UnitCastingInfo("target"), UnitChannelInfo("player")) .. "#" .. table.concat(got, ",")
    end, FOREVER), "returned [nil#Fireball|3000|1000|false|true|true|133|nil|Arcane Missiles|5000|false|5143|nil|Tester|WARRIOR#nil#UNIT_SPELLCAST_CHANNEL_START|player|nil|5143,UNIT_SPELLCAST_START|target|Cast-3-0-0-0-133-0000000000|133,UNIT_SPELLCAST_STOP|target|Cast-3-0-0-0-133-0000000000|133]")
end)

test("level 9 bar-api: an empowered cast answers its stages and hold time", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ casting = { player = { name = "Fire Breath", spellID = 357208, duration = 3.5, channel = true, empower = { stages = { 1, 0.75, 0.75 }, hold = 1 } } } })
        local _, _, _, _, _, _, _, _, empowered, stages = UnitChannelInfo("player")
        return J(empowered, stages, GetUnitEmpowerStageDuration("player", 0), GetUnitEmpowerStageDuration("player", 2), GetUnitEmpowerStageDuration("player", 5),
            GetUnitEmpowerHoldAtMaxTime("player"), GetUnitEmpowerHoldAtMaxTime("target"))
    end, FOREVER), "returned [true|3|1000|750|0|1000|0]")
    charError({ casting = { player = {} } }, "casting: player is")
end)

test("level 9 bar-api: the cursor keeps what is picked up, an action swap goes through the cursor, a bag takes the item", function()
    T.eq(ok(9, function(ctx)
        local got = watch("CURSOR_CHANGED", "ACTIONBAR_SLOT_CHANGED", "BAG_UPDATE")
        ctx.character({ known = { 78 }, bags = { [0] = { slots = {} } }, actionbars = { [3] = { type = "item", id = 118 } } })
        local a = J(CursorHasItem(), GetCursorInfo())
        PickupSpell(78)
        local b = J(CursorHasItem(), GetCursorInfo())
        PlaceAction(3) -- the spell goes in the slot, the item the slot held comes onto the cursor
        local c = J(GetActionInfo(3), CursorHasItem(), GetCursorInfo())
        PutItemInBackpack()
        local d = J(CursorHasItem(), C_Container.GetContainerNumFreeSlots(0), (C_Container.GetContainerItemInfo(0, 1) or {}).itemID)
        PickupAction(3)
        ClearCursor()
        return table.concat({ a, b, c, d, J(GetCursorInfo(), HasAction(3)), table.concat(got, ",") }, "#")
    end, ERA), "returned [false#false|spell|1|spell|78#spell|true|item|118||cffffffff|Hitem:118::::::::60::::::::::|h[Minor Healing Potion]|h|r#false|19|118#nil|false#BAG_UPDATE|0,ACTIONBAR_SLOT_CHANGED|3,CURSOR_CHANGED|false|3|0|0,ACTIONBAR_SLOT_CHANGED|3,CURSOR_CHANGED|false|1|3|0,BAG_UPDATE|0,CURSOR_CHANGED|true|0|1|0,ACTIONBAR_SLOT_CHANGED|3,CURSOR_CHANGED|false|3|0|0,CURSOR_CHANGED|true|0|3|0]")
end)

test("bag transfer cursor events carry the item-to-default payload", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 1, slots = { 118 } }, [1] = { size = 1 } } })
            ctx.advance(0)
            local got = watch("CURSOR_CHANGED")
            C_Container.PickupContainerItem(0, 1)
            ctx.advance(0)
            PutItemInBackpack() -- full destination leaves the cursor alone
            PutItemInBag(20)
            C_Container.PickupContainerItem(1, 1)
            ctx.advance(0)
            PutItemInBackpack()
            ctx.advance(0)
            return table.concat(got, ",")
        end, client), "returned [CURSOR_CHANGED|false|1|0|0,CURSOR_CHANGED|true|0|1|0,CURSOR_CHANGED|false|1|0|0,CURSOR_CHANGED|true|0|1|0]")
    end
end)

test("level 9 bar-api: unit flags, absorbs, range, interact distance, threat and the GUID registry answer from the unit state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { guid = nil, role = "TANK" },
            target = { name = "Defias", level = 12, hostile = true, tapDenied = true, feignDeath = true, absorb = 40, healAbsorb = 5, distance = 20,
                threatDetail = { tanking = true, status = 3, scaledPct = 100, rawPct = 90, value = 1234 }, family = "Wolf", familyID = 1 },
            group = { type = "party", members = { { name = "Anna", class = "PRIEST", outOfRange = true, readyCheck = "ready", mainTank = true, health = 30, maxHealth = 100, mana = nil, vehicle = true },
                { name = "Bob", class = "MAGE", guid = "Player-0000-0000BEEF" } } } })
        local _, _, _, _, _, name = GetPlayerInfoByGUID("Player-0000-0000BEEF")
        return table.concat({ J(UnitIsTapDenied("target"), UnitIsFeignDeath("target"), UnitIsTapDenied("party1"), UnitGetTotalAbsorbs("target"), UnitGetTotalHealAbsorbs("target")),
            J(issecretvalue(UnitInRange("party1")), issecretvalue(UnitInRange("party2")), issecretvalue(UnitInRange("player")), issecretvalue(UnitInRange("target"))),
            J(CheckInteractDistance("target", 1), CheckInteractDistance("target", 3), UnitDistanceSquared("target"), UnitDistanceSquared("focus")),
            J(UnitDetailedThreatSituation("target")), J(UnitDetailedThreatSituation("party1")), J(GetThreatStatusColor(3)),
            J(UnitCreatureFamily("target"), UnitPVPName("party1"), UnitHealthMissing("party1"), UnitInVehicle("party1"), UnitHasVehicleUI("party2")),
            J(GetPartyAssignment("MAINTANK", "party1"), GetPartyAssignment("MAINTANK", "party2"), GetPartyAssignment("MAINASSIST", "party1"), GetReadyCheckStatus("party1")),
            J(name, select(2, GetPlayerInfoByGUID("Player-0000-0000BEEF")), GetPlayerInfoByGUID("nope"), UnitNameFromGUID and UnitNameFromGUID("Player-0000-0000BEEF")) }, "#")
    end, FOREVER), "returned [true|true|false|40|5#true|true|true|true#true|false|400|0|false#true|3|100|90|1234#nil#1|0|0#Wolf|Anna|70|true|false#true|false|false|ready#Bob|MAGE|nil|Bob]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("unit threat: " .. toc .. " separate mobs and token aliases", function()
        T.eq(ok(9, function(ctx)
            local boar, wolf = "Creature-0-0-0-0-1-0000000001", "Creature-0-0-0-0-2-0000000002"
            ctx.character({
                target = { name = "Boar", guid = boar, hostile = true },
                nameplates = { { name = "Wolf", guid = wolf, hostile = true } },
                player = { threatByMob = {
                    [boar] = { status = 3, tanking = true, scaledPct = 100, rawPct = 100, value = 40, leadStatus = 0, percentageOfLead = 200 },
                    [wolf] = { status = 1, tanking = false, scaledPct = 60, rawPct = 65, value = 20, leading = false, percentageOfLead = 65 },
                } },
            })
            assert(UnitThreatLeadSituation("player", "target") == 0, "configured threat lead")
            assert(UnitThreatLeadSituation("player", "nameplate1") == 3)
            assert(UnitThreatLeadSituation("player", "boss1") == nil)
            assert(UnitThreatLeadSituation("target", "nameplate1") == nil)
            assert(UnitThreatPercentageOfLead("player", "nameplate1") == 65)
            assert(UnitThreatPercentageOfLead("player", "boss1") == nil)
            assert(UnitThreatSituation("player") == 3)
            assert(UnitThreatSituation("player", "nameplate1") == 1)
            assert(UnitThreatSituation("player", "boss1") == nil)
            assert(select("#", UnitDetailedThreatSituation("player", "boss1")) == 0)
            FocusUnit("target")
            assert(UnitThreatLeadSituation("player", "focus") == 0)
            return J(UnitDetailedThreatSituation("player", "nameplate1"))
        end, toc), "returned [false|1|60|65|20]")
    end)
end

test("unit threat: invalid threat states fail at fixture setup", function()
    charError({ player = { threatByMob = { boar = { leadStatus = 4 } } } }, "threatByMob.leadStatus")
end)

test("unit selection: focus, assist, history and markers track identities across target changes", function()
    local function f(ctx)
        ctx.character({ target = { name = "Boar", hostile = true, npcID = 47 }, targettarget = { name = "Guard" },
            group = { members = { { name = "Ann", target = "nameplate1" } } }, nameplates = { { name = "Wolf", hostile = true } } })
        local got = watch("PLAYER_FOCUS_CHANGED", "PLAYER_TARGET_CHANGED")
        ctx.character({ markers = { target = 8 } })
        FocusUnit(); FocusUnit("target")
        AssistUnit("focus")
        local first = J(UnitName("target"), UnitName("focus"), UnitExists("targettarget"), GetRaidTargetIndex("target"), GetRaidTargetIndex("focus"))
        TargetLastEnemy()
        local last = UnitName("target")
        TargetLastTarget()
        AssistUnit("party1")
        local wolf = J(UnitIsUnit("target", "nameplate1"), UnitIsUnit("party1target", "target"))
        ClearTarget(); ClearTarget(); TargetLastTarget()
        local restored = UnitName("target")
        RemoveRaidTargets()
        local marker = GetRaidTargetIndex("focus")
        ClearFocus(); ClearFocus()
        return J(first, last, wolf, restored, marker, UnitExists("focus"), #got)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [Guard|Boar|false|nil|8|Boar|true|true|Wolf|nil|false|8]")
    end
end)

test("unit selection API gaps: last friend follows shared history and resets", function()
    local function f(ctx)
        ctx.character({ target = { name = "Guard" }, nameplates = { { name = "Wolf", hostile = true } } })
        local events = watch("PLAYER_TARGET_CHANGED")
        TargetLastFriend()
        TargetUnit("nameplate1")
        TargetLastFriend()
        local restored = UnitName("target")
        ClearTarget()
        TargetLastFriend()
        local result = J(restored, UnitName("target"), #events)
        ctx.character({ reset = true })
        TargetLastFriend()
        return J(result, UnitExists("target"))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [Guard|Guard|4|false]") end
end)

test("unit selection API gaps: scan selects on release and self highlight toggles", function()
    local function f(ctx)
        ctx.character({ target = { name = "Guard" }, nameplates = {
            { name = "Far", hostile = true, distance = 20 },
            { name = "Hidden", hostile = true, distance = 1, visible = false },
            { name = "Near", hostile = true, distance = 5 },
        } })
        local events = watch("PLAYER_TARGET_CHANGED")
        TargetPriorityHighlightEnd()
        TargetPriorityHighlightStart(true)
        TargetPriorityHighlightEnd()
        local tap = UnitName("target")
        TargetPriorityHighlightStart(false)
        local held = UnitName("target")
        TargetPriorityHighlightEnd()
        local selected = UnitName("target")
        TargetUnit("nameplate1")
        TargetPriorityHighlightEnd()
        local result = J(tap, held, selected, UnitName("target"), #events, ToggleSelfHighlight(), ToggleSelfHighlight())
        TargetPriorityHighlightStart(false)
        ToggleSelfHighlight()
        ctx.character({ reset = true, nameplates = { { name = "Wolf", hostile = true } } })
        TargetPriorityHighlightEnd()
        return J(result, UnitExists("target"), ToggleSelfHighlight())
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [Guard|Guard|Near|Far|2|true|false|false|true]") end
end)

test("unit selection: TargetNearest cycles across factions and reverses through ties", function()
    local function f(ctx)
        ctx.character({ nameplates = { { name = "Wolf", hostile = true, distance = 3 },
            { name = "Guard", distance = 3 }, { name = "Hidden", visible = false, distance = 1 } },
            group = { members = { { name = "Scout", distance = 2 } } } })
        local function pick(reverse)
            TargetNearest(reverse)
            return (UnitName("target"))
        end
        return J(pick(), pick(), pick(), pick(), pick(true), pick(true))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [Scout|Wolf|Guard|Scout|Guard|Wolf]")
    end
end)

test("unit selection: nearest cycles by distance, skips invalid units and restricts party and raid searches", function()
    local function f(ctx)
        ctx.character({ nameplates = { { name = "Far", hostile = true, distance = 12, player = true },
            { name = "Dead", hostile = true, dead = true, distance = 1 }, { name = "Near", hostile = true, distance = 3 },
            { name = "Ally", distance = 2 }, { name = "Hidden", hostile = true, outOfPhase = true, distance = 1 } },
            group = { members = { { name = "A", distance = 7 }, { name = "B", distance = 4 } } } })
        local function pick(fn, reverse) fn(reverse); return (UnitName("target")) end
        local a = J(pick(TargetNearestEnemy), pick(TargetNearestEnemy), pick(TargetNearestEnemy, true), pick(TargetNearestEnemyPlayer),
            pick(TargetNearestFriend), pick(TargetNearestFriendPlayer), pick(TargetNearestPartyMember), pick(TargetNearestRaidMember))
        ctx.character({ group = { type = "raid", members = { { name = "Raid", distance = 4 } } } })
        return J(a, pick(TargetNearestRaidMember), UnitIsUnit("target", "raid2"), UnitTokenFromGUID(UnitGUID("nameplate1")))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [Near|Far|Near|Far|Ally|B|A|A|Raid|true|nameplate1]") end
end)

test("unit selection: pet ownership, computer-controlled teammates and display identity stay distinct", function()
    local function f(ctx)
        ctx.character({ pet = { name = "Pet", npcID = 18 }, group = { members = { { name = "Ann" }, { name = "Bot", ai = true } } },
            nameplates = { { name = "Totem", guid = "Creature-0-1-2-3-621-AB", owner = "party1" },
                { name = "Hostile", hostile = true, player = true }, { name = "NPC", npcAsPlayer = true, widgetSet = 27, interactable = true } } })
        TargetUnit("pet")
        local a = J(UnitIsOwnerOrControllerOfUnit("player", "target"), UnitIsMinion("target"), UnitCreatureID("target"),
            UnitIsHumanPlayer("party1"), UnitIsHumanPlayer(nil, 2), UnitIsHumanPlayer("nameplate2"),
            UnitCanCooperate("player", "party1"), UnitCanCooperate("player", "nameplate2"))
        TargetUnit("nameplate1")
        return J(a, UnitCreatureID("target"), UnitIsOwnerOrControllerOfUnit("party1", "target"), UnitIsOwnerOrControllerOfUnit("player", "target"),
            UnitIsMinion("target"), UnitIsNPCAsPlayer("nameplate3"), UnitTreatAsPlayerForDisplay("nameplate3"),
            UnitIsHumanPlayer("nameplate3"), UnitWidgetSet("nameplate3"), UnitIsInteractable("nameplate3"))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|true|18|true|false|true|true|false|621|true|false|true|true|true|false|27|true]")
    end
end)

for _,toc in ipairs({ERA,FOREVER}) do
    test("vehicle seats: "..toc.." occupancy changes are guarded and visible to listeners",function()
        T.eq(ok(9,function(ctx)
            local events={}
            local f=CreateFrame("Frame")
            f:RegisterEvent("VEHICLE_PASSENGERS_CHANGED")
            f:RegisterEvent("PLAYER_GAINS_VEHICLE_DATA")
            f:RegisterEvent("PLAYER_LOSES_VEHICLE_DATA")
            f:SetScript("OnEvent",function(_,event,unit,id)
                if event=="VEHICLE_PASSENGERS_CHANGED" then
                    events[#events+1]=select(2,UnitVehicleSeatInfo("player",2)) or "empty"
                else events[#events+1]=J(unit,id) end
            end)
            ctx.character({player={name="Driver",vehicle=true,seats={
                {occupantName="Driver",controlType="Root",canSwitchSeats=true,ejectable=true},
                {occupantName="Guest",serverName="Other",canSwitchSeats=true,ejectable=true,controlType="None"},
                {canSwitchSeats=false}},
                vehicleIndicator={id=8,texture=123,positions={{seat=2,x=.25,y=.5}}}}})
            local before=J(UnitInVehicleControlSeat(),UnitControllingVehicle("player"),
                CanSwitchVehicleSeat(),CanEjectPassengerFromSeat(1),CanEjectPassengerFromSeat(2))
            UnitSwitchToVehicleSeat("player",2)
            UnitSwitchToVehicleSeat("player",3)
            EjectPassengerFromSeat(1)
            EjectPassengerFromSeat(2)
            EjectPassengerFromSeat(2)
            UnitSwitchToVehicleSeat("target",2)
            UnitSwitchToVehicleSeat("player",2)
            local _,name,realm=UnitVehicleSeatInfo("player",2)
            local after=J(name,realm,UnitControllingVehicle("player"),CanEjectPassengerFromSeat(2))
            VehicleExit()
            return J(before,after,CanSwitchVehicleSeat(),UnitVehicleSeatCount("player"),table.concat(events,","))
        end,toc),"returned [true|true|true|false|true|Driver|nil|false|false|false|0|player|8,empty,Driver,player|nil]")
    end)
end

test("unit selection: cast targets expire and vehicle seats and partial power are unit-specific", function()
    local function f(ctx)
        ctx.character({ player = { powerType = 0, partialPower = 37, trialXP = 125, bankedLevels = 2, bankedLevelXP = 15, bankedLevelMaxXP = 110, vehicle = true, controllingVehicle = true, vehicleSkin = 43,
            seats = { { controlType = "Driver", occupantName = "Ann", serverName = "Realm", ejectable = false, canSwitchSeats = true }, {} } },
            target = { name = "Boar", cast = { name = "Charge", target = "player", duration = 2 }, trivial = true, possessed = true } })
        local a = J(PlayerIsSpellTarget("target"), UnitShouldDisplaySpellTargetName("target"), UnitIsPossessed("target"), UnitIsTrivial("target"),
            UnitPartialPower("player", 0), UnitPartialPower("player", 1), UnitControllingVehicle("player"), UnitVehicleSkin("player"),
            UnitVehicleSeatCount("player"), UnitVehicleSeatInfo("player", 1))
        ctx.advance(2)
        return J(a, PlayerIsSpellTarget("target"), UnitShouldDisplaySpellTargetName("target"), UnitVehicleSeatCount("target"),
            UnitVehicleSeatInfo("player", 3) == nil, UnitTrialXP("player"), UnitTrialBankedLevels("player"))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|true|true|true|37|0|true|43|2|Driver|Ann|Realm|false|true|false|false|0|true|125|2|15|110]")
    end
end)

test("level 9 bar-api: UnitSetRole, TargetUnit and SetRaidTarget change the state and fire their events", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_ROLES_ASSIGNED", "PLAYER_TARGET_CHANGED", "RAID_TARGET_UPDATE")
        ctx.character({ group = { type = "party", members = { { name = "Anna", class = "PRIEST" } } } })
        UnitSetRole("party1", "HEALER")
        TargetUnit("party1")
        SetRaidTarget("target", 8)
        local a = J(UnitGroupRolesAssigned("party1"), UnitName("target"), GetRaidTargetIndex("target"), GetRaidTargetIndex("player"))
        SetRaidTarget("target", 0)
        return a .. "#" .. J(GetRaidTargetIndex("target")) .. "#" .. table.concat(got, ",")
    end, ERA), "returned [HEALER|Anna|8|nil#nil#PLAYER_ROLES_ASSIGNED,PLAYER_TARGET_CHANGED,RAID_TARGET_UPDATE,RAID_TARGET_UPDATE]")
end)

test("combat stats: use exact stat and rating samples without extrapolation", function()
    local function f(ctx)
        ctx.character({ stats = { speed = 3.5, mastery = 12, masteryEffect = { 17, 2 }, resilienceReduction = 4,
            pvpPowerDamage = 8, pvpPowerHealing = 6, avoidance = 9, rangedHit = 5, rating = { [2] = 50 }, ratingBonus = { [2] = 4 },
            ratingBonusByValue = { [2] = { [20] = 1.5 } }, maxRatingBonus = { [2] = 19 },
            attackPowerByStat = { [1] = { [20] = 32, [30] = 0 } } }, player = { currentSpeed = 7 } })
        local base = J(GetSpeed and GetSpeed(), GetUnitSpeed("player"), GetMastery(), GetMasteryEffect(), GetModResilienceDamageReduction(),
            GetPvpPowerDamage(), GetPvpPowerHealing(), GetAttackPowerForStat(1, 20), GetAttackPowerForStat(1, 30),
            GetAttackPowerForStat(2, 20) == nil, GetAttackPowerForStat(1, 21) == nil)
        if GetMaxCombatRatingBonus then return J(base, GetMaxCombatRatingBonus(2), GetMaxCombatRatingBonus(3) == nil) end
        local bonus = GetCombatRatingBonusForCombatRatingValue
        return J(base, GetAvoidance(), GetRangedHitModifier(), bonus(2, 50), bonus(2, 20), bonus(2, 21) == nil)
    end
    T.eq(ok(9, f, ERA), "returned [nil|7|12|17|4|8|6|32|0|true|true|19|true]")
    T.eq(ok(9, f, FOREVER), "returned [3.5|7|12|17|4|8|6|32|0|true|true|9|5|4|1.5|true]")
end)

test("combat stats: Forever uses exact samples for ranged power, spell crit and glancing blows", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ stats = {
            rangedAttackPowerByStat = { [2] = { [40] = 61, [41] = 0 } },
            spellCritByStat = { [4] = { [40] = .125 } },
            mainHandWeaponSkill = 300,
            glancingChanceBySkill = { [300] = { [315] = .4, [310] = .2 }, [305] = { [315] = .3 } },
            glancingPenaltyBySkill = { [300] = { [315] = .35 }, [305] = { [315] = .15 } },
        } })
        local values = J(GetRangedAttackPowerForStat(2, 40), GetRangedAttackPowerForStat(2, 41),
            GetRangedAttackPowerForStat(4, 40) == nil, GetSpellCritChanceFromStat(4, 40),
            GetSpellCritChanceFromStat(4, 41) == nil, GetGlancingBlowChance(nil, 315),
            GetGlancingBlowChance(300, 310), GetGlancingBlowChance(305, 315), GetGlancingBlowChance(305, 310),
            GetGlancingBlowPenalty(nil, 315), GetGlancingBlowPenalty(305, 315))
        ctx.character({ secrets = { stats = true } })
        return J(values, issecretvalue(GetRangedAttackPowerForStat(2, 40)),
            issecretvalue(GetSpellCritChanceFromStat(4, 40)), issecretvalue(GetGlancingBlowChance(nil, 315)),
            issecretvalue(GetGlancingBlowPenalty(nil, 315)))
    end, FOREVER), "returned [61|0|true|0.125|true|0.4|0.2|0.3|0|0.35|0.15|true|true|true|true]")
end)

test("combat stats: regen follows active power, mana and per-unit attributes", function()
    local function f(ctx)
        ctx.character({ player = { powerType = 3 }, stats = { regenBase = 10, regenCombat = 8, manaRegen = { 5, 0 },
            powerRegen = { [19] = { 2, 1 } }, critFromAgility = 4, spellCritFromIntellect = 3,
            spiritHealthRegen = 6, spiritManaRegen = 7, maxHealthModifier = 1.25 },
            pet = { name = "Cat", stats = { critFromAgility = 2, maxHealthModifier = 1.5 } } })
        local regen = GetPowerRegenForPowerType
        local a = J(J(regen(3)), J(regen(0)), J(regen(19)), regen(9) == nil, GetUnitMaxHealthModifier("player"), GetUnitMaxHealthModifier("pet"))
        if GetCritChanceFromAgility then
            return J(a, GetCritChanceFromAgility("player"), GetCritChanceFromAgility("pet"), GetSpellCritChanceFromIntellect("player"),
                GetUnitHealthRegenRateFromSpirit("player"), GetUnitManaRegenRateFromSpirit("player"))
        end
        ctx.character({ player = { powerType = 19 } })
        return J(a, regen(3) == nil, GetPowerRegen())
    end
    T.eq(ok(9, f, ERA), "returned [10|8|5|0|2|1|true|1.25|1.5|4|2|3|6|7]")
    T.eq(ok(9, f, FOREVER), "returned [10|8|5|0|2|1|true|1.25|1.5|true|2|1]")
end)

test("combat stats: unit power bars resolve timer textures separately and never leak mutations", function()
    local function f(ctx)
        ctx.character({ player = { powerBarID = 1, timerBarIDs = { 2 } }, stats = { powerBars = {
            [1] = { info = { minPower = 3 }, name = "Heat", tooltip = "Hot", cost = "Cost", textures = { { 13, 1, 0, 0, .5 } } },
            [2] = { info = { minPower = 0 }, name = "Cold", textures = { { 17, 0, 0, 1, 1 } } }
        } } })
        local info = GetUnitPowerBarInfo("player")
        info.minPower = 99
        local a = J(info.ID, GetUnitPowerBarInfoByID(1).minPower, J(GetUnitPowerBarStrings("player")), GetUnitPowerBarStringsByID(2),
            J(GetUnitPowerBarTextureInfo("player", 1)), GetUnitPowerBarTextureInfo("player", 1, 1), GetUnitPowerBarTextureInfoByID(2, 1))
        ctx.character({ player = { powerBarID = 2 } })
        return J(a, GetUnitPowerBarStrings("player"), GetUnitPowerBarTextureInfo("player", 8) == nil, GetUnitPowerBarInfo("target") == nil)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [1|3|Heat|Hot|Cost|Cold|13|1|0|0|0.5|17|17|0|0|1|1|Cold|true|true]")
    end
end)

test("combat stats: removing a totem preserves its empty slot and spell choices", function()
    local function f(ctx)
        ctx.character({ player = { totems = { [3] = { name = "Ward" } }, multiCastTotemSpells = { [3] = { 101, 102 } },
            eclipseDirection = "sun", runes = { { count = 2 }, { count = 0, ready = false } } } })
        local got = watch("PLAYER_TOTEM_UPDATE")
        local before = GetTotemInfo(3)
        DestroyTotem(3); DestroyTotem(3)
        local a = J(before, GetTotemInfo(3), GetNumTotemSlots(), #got, GetMultiCastTotemSpells(3))
        if GetRuneCount then return J(a, GetRuneCount(1), GetRuneCount(2), GetRuneCount(3) == nil) end
        return J(a, GetEclipseDirection())
    end
    T.eq(ok(9, f, ERA), "returned [true|false|3|1|101|102|sun]")
    T.eq(ok(9, f, FOREVER), "returned [true|false|3|1|101|102|2|0|true]")
end)

test("combat stats: combat text follows the selected unit and dispatches only matching events", function()
    local function f(ctx)
        local c = C_CombatText
        local messages = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("COMBAT_TEXT_UPDATE")
        frame:SetScript("OnEvent", function(_, _, kind) messages[#messages + 1] = J(kind, c.GetCurrentEventInfo()) end)
        c.SetActiveUnit("player")
        ctx.character({ stats = { combatText = { unit = "player", kind = "HEAL", data = { "Ann", 12 } } } })
        c.SetActiveUnit("vehicle")
        ctx.character({ stats = { combatText = { unit = "player", kind = "DAMAGE", data = { 3 } } } })
        return J(c.GetActiveUnit(), table.concat(messages, ","), c.GetCurrentEventInfo() == nil)
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [vehicle|HEAL|Ann|12|true]") end
end)

test("level 9 bar-api: combat statistics, speed and the player's conditions answer from the state", function()
    T.eq(ok(9, function(ctx)
        local idle = J(GetSpellCritChance(2), GetCombatRating(1), GetHaste(), GetExpertise(), UnitAttackPower("player"), UnitArmor("player"), IsFlying(), GetComboPoints("player", "target"))
        ctx.character({ stats = { spellCrit = { [2] = 7.5, default = 1 }, rating = { [1] = 80 }, haste = 12, expertiseList = { 3, 4, 5 },
            attackPower = { 100, 20, -5 }, armorList = { 500, 900, 900, 0, 0 }, spellDamage = { [4] = 30 }, resistance = { [2] = { 0, 40, 40, 0 } } },
            player = { flying = true, mounted = true, comboPoints = 4, swimming = false, moving = true, currentSpeed = 14, runSpeed = 7 } })
        return idle .. "#" .. J(GetSpellCritChance(2), GetSpellCritChance(3), GetCombatRating(1), GetCombatRating(2), GetHaste(), GetExpertise()) ..
            "#" .. J(UnitAttackPower("player"), UnitArmor("player")) .. "#" .. J(GetSpellBonusDamage(4), UnitResistance("player", 2)) ..
            "#" .. J(IsFlying(), IsMounted(), IsSwimming(), IsPlayerMoving(), GetComboPoints("player", "target"), GetUnitSpeed("player"), select(2, GetUnitSpeed("player")), select(4, GetUnitSpeed("player")), GetUnitSpeed("target"))
    end, FOREVER), "returned [0|0|0|0|0|0|false|0#7.5|1|80|0|12|3|4|5#100|500|900|900|0#30|0|40|40|0#true|true|false|true|4|14|7|4.722222|0|0|0|0]", "Forever: UnitArmor answers four values (gap M15)")
end)

test("level 9 bar-api: forms, runes and totems answer from the player's lists", function()
    T.eq(ok(9, function(ctx)
        local idle = J(GetNumShapeshiftForms(), GetShapeshiftForm(), GetShapeshiftFormID(), GetTotemInfo(1))
        ctx.character({ player = { forms = { { name = "Bear Form", spellID = 5487, formID = 5, icon = 132276 }, { name = "Cat Form", spellID = 768, formID = 1, active = true } },
            runes = { { start = 10, duration = 10, ready = false, type = 1 } }, totems = { [1] = { name = "Searing Totem", start = 5, duration = 60 } } },
            cooldowns = { spells = { [768] = { start = 100, duration = 1.5 } } } })
        return idle .. "#" .. J(GetNumShapeshiftForms(), GetShapeshiftForm(), GetShapeshiftFormID(), GetShapeshiftFormInfo(2)) .. "#" .. J(GetShapeshiftFormCooldown(2)) ..
            "#" .. J(GetRuneCooldown(1), GetRuneType(1), GetRuneCooldown(2)) .. "#" .. J(GetTotemInfo(1)) .. "#" .. J(GetTotemInfo(2))
    end, ERA), "returned [0|0|nil|false||0|0|nil|0|0#2|2|1|134400|true|true|768#100|1.5|1#10|1#true|Searing Totem|5|60|134400|nil|nil#false||0|0|nil|0|0]")
end)

test("level 9 bar-api: the quest giver, the quest log and a turn in answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("QUEST_DETAIL", "QUEST_ACCEPTED", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_TURNED_IN", "QUEST_FINISHED", "PLAYER_MONEY")
        local idle = J(GetNumAvailableQuests(), GetNumActiveQuests(), GetQuestID(), IsQuestCompletable(), GetNumQuestChoices())
        ctx.character({ questgiver = { available = { { id = 100, title = "Wolves", level = 5, rewardMoney = 300, rewardXP = 450, choices = { 2589, 2592 } } },
            active = { { id = 200, title = "Sacks", completable = true, rewardMoney = 50 } } },
            quests = { { id = 200, title = "Sacks", level = 4, objectives = { { text = "Sack 1/1", done = true } } } } })
        local a = J(GetNumAvailableQuests(), GetNumActiveQuests(), GetAvailableTitle(1), GetActiveTitle(1), GetAvailableQuestInfo(1))
        SelectAvailableQuest(1)
        local b = J(GetQuestID(), GetNumQuestChoices(), GetQuestItemInfo("choice", 1), GetQuestItemLink("choice", 2))
        AcceptQuest()
        local c = J(GetNumAvailableQuests(), GetNumQuestLogEntries(), GetQuestID())
        SelectActiveQuest(1)
        local d = J(GetQuestID(), IsQuestCompletable(), GetActiveQuestID and GetActiveQuestID(1))
        CompleteQuest()
        GetQuestReward()
        local e = J(GetNumActiveQuests(), GetNumQuestLogEntries(), GetMoney(), C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(200))
        SelectQuestLogEntry(1)
        return table.concat({ idle, a, b, c, d, e, table.concat(got, ",") }, "#")
    end, ERA), "returned [0|0|0|false|0#1|1|Wolves|Sacks|false|0|false|false|100#100|2|Linen Cloth||cffffffff|Hitem:2592::::::::60::::::::::|h[Wool Cloth]|h|r#0|2|0#200|true|nil#0|1|50|true#QUEST_DETAIL,QUEST_ACCEPTED|2|100,QUEST_FINISHED,QUEST_PROGRESS,QUEST_COMPLETE,PLAYER_MONEY,QUEST_TURNED_IN|200|0|50,QUEST_FINISHED]")
end)

W.both("level 9 quest offer levels and completion follow the indexed quests", function(ctx)
    local idle = J(GetActiveLevel(1), GetAvailableLevel(1), GetActiveTitle(1))
    ctx.character({
        questgiver = {
            available = { { id = 10, title = "Offer", level = 13 } },
            active = { { id = 20, title = "Complete" }, { id = 30, title = "Pending", level = 8 } },
        },
        quests = { { id = 20, title = "Complete", level = 12, complete = true } },
    })
    return idle .. "#" .. J(GetAvailableLevel(1), GetActiveLevel(1), GetActiveTitle(1)) .. "#"
        .. J(GetActiveLevel(2), GetActiveTitle(2)) .. "#" .. J(GetAvailableLevel(2), GetActiveLevel(3))
end, "returned [nil|nil|nil|false#13|12|Complete|true#8|Pending|false#nil|nil]")

W.both("level 9 replacing a shared quest snapshot withdraws the offer", function(ctx)
    ctx.character({ quests = { sharedQuest = { id = 413, title = "Shared Errand", name = "Guide" } } })
    ctx.character({ quests = {} })
    ConfirmAcceptQuest()
    return J(C_QuestLog.IsOnQuest(413))
end, "returned [false]")

W.both("level 9 a shared quest fires confirmation and can be accepted", function(ctx)
    local got = watch("QUEST_ACCEPT_CONFIRM")
    local shared = { id = 413, title = "Shared Errand", name = "Guide", level = 20 }
    ctx.character({ quests = { sharedQuest = shared } })
    ctx.character({ quests = { sharedQuest = shared } })
    ConfirmAcceptQuest()
    ConfirmAcceptQuest()
    return J(table.concat(got, ","), C_QuestLog.IsOnQuest(413))
end, "returned [QUEST_ACCEPT_CONFIRM|Guide|Shared Errand|413|true]")

test("level 9 bar-api: a quest with a reward choice is not turned in without the choice; the quest log entry reads its rewards and XP", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ questgiver = { available = {}, active = { { id = 7, title = "Choose", completable = true, choices = { 2589, 2592 }, rewardMoney = 10 } } },
            quests = { { id = 7, title = "Choose", objectives = {}, rewardXP = 900, rewards = { { id = 2589, count = 2 } }, watched = true } } })
        SelectActiveQuest(1)
        GetQuestReward(nil)
        local kept = GetNumQuestLogEntries()
        GetQuestReward(2)
        local logged = J(GetNumQuestLogEntries(), GetMoney())
        ctx.character({ quests = { { id = 7, title = "Choose", objectives = {}, rewardXP = 900, rewards = { { id = 2589, count = 2 } }, watched = true } } })
        SelectQuestLogEntry(1)
        local a = J(GetQuestLogRewardXP(), GetQuestLogItemLink("reward", 1) ~= nil, GetQuestLogItemLink("reward", 2), IsQuestWatched(1))
        RemoveQuestWatch(1)
        return J(kept, logged, a, IsQuestWatched(1))
    end, ERA), "returned [1|0|10|900|true|nil|true]")
end)

test("level 9 bar-api: loot slots, loot rolls and a repair answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("LOOT_SLOT_CLEARED", "LOOT_CLOSED", "CANCEL_LOOT_ROLL", "START_LOOT_ROLL", "PLAYER_MONEY")
        ctx.character({ loot = { 2589, { money = 150 }, { id = 2592, count = 2 } }, money = 100,
            lootRolls = { { item = 2592, timeLeft = 30000, canNeed = false, bop = true } },
            equipment = { [1] = { id = 12640, durability = 20, maxDurability = 60, repairCost = 5 } }, merchant = { canRepair = true } })
        local a = J(GetLootSlotType(1), GetLootSlotType(2), GetLootSlotType(3), GetLootSlotType(4))
        LootSlot(1); LootSlot(2)
        local b = J(LootSlotHasItem(1), GetLootSlotLink(1), GetMoney(), C_Container.GetContainerNumFreeSlots(0), GetNumLootItems(), GetLootSlotType(1))
        local c = J(GetLootRollItemInfo(1)) .. "|" .. J(GetLootRollTimeLeft(1), GetLootRollItemLink(1) ~= nil, GetLootRollTimeLeft(2))
        RollOnLoot(1, 2)
        local d = J(GetLootRollTimeLeft(1), CanMerchantRepair())
        CloseLoot()
        local before = GetMoney()
        RepairAllItems()
        return table.concat({ a, b, c, d, J(GetNumLootItems(), before, GetMoney(), GetInventoryItemDurability(1)), table.concat(got, ",") }, "#")
    end, ERA), "returned [1|2|1|0#false|nil|250|19|3|0#132911|Wool Cloth|1|1|true|false|true|false|30000|true|0#0|true#0|250|50|60|60#PLAYER_MONEY,START_LOOT_ROLL|1|30000,LOOT_SLOT_CLEARED|1,PLAYER_MONEY,LOOT_SLOT_CLEARED|2,CANCEL_LOOT_ROLL|1,LOOT_CLOSED,PLAYER_MONEY]")
end)

test("progression fixture: Azerite location, essence snapshots and milestone slots", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ azerite = { itemID = 91, slotIndex = 4, unlimitedLevel = 71, unlimitedUnlocked = true,
                empoweredItems = { [92] = true }, canOpenUI = true, essences = { { ID = 7, rank = 2 } },
                milestones = { { ID = 4, slot = 3 } }, slotted = { [4] = 7 } } })
            local a, e = C_AzeriteItem, C_AzeriteEssence
            e.GetEssences()[1].rank = 0
            local result = J(a.IsUnlimitedLevelingUnlocked(), a.GetUnlimitedPowerLevel(a.FindActiveAzeriteItem()),
                a.GetUnlimitedPowerLevel({ bagID = 0, slotIndex = 3 }) == nil, e.CanOpenUI(), e.GetEssenceInfo(7).rank,
                e.GetMilestoneEssence(e.GetMilestones()[1].ID), e.GetMilestoneEssence(3) == nil)
            if a.IsAzeriteItemByID then
                assert(a.IsAzeriteItemByID(91) and not a.IsAzeriteItemByID(92) and C_AzeriteEmpoweredItem.IsAzeriteEmpoweredItemByID(92))
            end
            ctx.state({ azerite = false })
            return J(result, e.CanOpenUI(), e.GetEssenceInfo(7) == nil)
        end, client), "returned [true|71|true|true|2|7|true|false|true]")
    end
end)

test("progression fixture: scenario tuple, timerunning and leaving", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ progression = { timerunningSeasonID = 6 }, scenario = { name = "Hall", currentStage = 2, numStages = 3,
                hasBonusStep = true, xp = 17, type = 4, area = "West", uiTextureKit = "kit", scenarioID = 77, delve = true } })
            if PlayerGetTimerunningSeasonID then assert(PlayerGetTimerunningSeasonID() == 6 and C_DelvesUI.HasActiveDelve()) end
            local active = J(PlayerIsTimerunning(), C_Scenario.IsInScenario(), C_Scenario.GetInfo())
            ctx.state({ progression = false, scenario = false })
            return J(active, PlayerIsTimerunning(), C_Scenario.IsInScenario(), C_Scenario.GetInfo() == nil)
        end, client), "returned [true|true|Hall|2|3|0|true|false|false|17|0|4|West|kit|77|false|false|true]")
    end
end)

test("progression fixture: house requests deliver only known favor and owned houses", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ housing = { enabled = true, tracked = "H", inside = true, neighborhood = false,
                owned = { { houseGUID = "H" } }, favor = { H = { houseLevel = 2, houseFavor = 45 } }, levels = { [3] = 99 } } })
            local h, f, events = C_Housing, CreateFrame("Frame"), {}
            f:RegisterEvent("PLAYER_HOUSE_LIST_UPDATED")
            f:RegisterEvent("HOUSE_LEVEL_FAVOR_UPDATED")
            f:SetScript("OnEvent", function(_, _, data)
                events[#events + 1] = data[1] and data[1].houseGUID or J(data.houseGUID, data.houseLevel, data.houseFavor)
            end)
            if h.IsInsideHouseOrPlot then assert(h.IsInsideHouseOrPlot() and not h.IsOnNeighborhoodMap()) end
            h.GetPlayerOwnedHouses()
            h.GetCurrentHouseLevelFavor("missing")
            h.GetCurrentHouseLevelFavor(h.GetTrackedHouseGuid())
            ctx.advance(0)
            return J(h.IsHousingServiceEnabled(), h.GetHouseLevelFavorForLevel(3), #events, events[1], events[2])
        end, client), "returned [true|99|2|H|H|2|45]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("housing services: " .. toc .. " disabled actions, tracking and visit round trip", function()
        T.eq(ok(9, function(ctx)
            local h, n = C_Housing, C_HousingNeighborhood
            local got = watch("TRACKED_HOUSE_CHANGED", "CURRENT_HOUSE_INFO_RECIEVED", "RECEIVED_HOUSE_LEVEL_REWARDS")
            h.SetTrackedHouseGuid("A")
            h.VisitHouse("N", "B", 2)
            local off = J(h.IsInsideHouse(), h.GetCurrentHouseInfo() == nil, h.GetTrackedHouseGuid() == nil, n.CanReturnAfterVisitingHouse())
            ctx.state({ housing = { enabled = true, expansion = true, levels = { 20, 40 }, rewards = { [2] = { { asset = 12 } } },
                owned = { { houseGUID = "A", neighborhoodGUID = "N", plotID = 1, houseName = "Home" } },
                others = { Friend = { { houseGUID = "B", neighborhoodGUID = "N", plotID = 2, houseName = "Guest" } } } } })
            h.SetTrackedHouseGuid("A")
            h.SetTrackedHouseGuid("A")
            h.TeleportHome("N", "A", 1)
            h.SaveHouseSettings("player", 7)
            h.RequestCurrentHouseInfo()
            h.GetHouseLevelRewardsForLevel(2)
            h.GetCurrentHouseInfo().houseName = "mutated"
            local before = J(h.IsInsideOwnHouse(), h.GetCurrentHouseInfo().houseName, h.GetHousingAccessFlags(), h.GetMaxHouseLevel())
            h.VisitHouse("N", "B", 2)
            h.SaveHouseSettings("player", 1)
            local away = J(h.IsInsideOwnHouse(), h.IsInsideHouse(), n.CanReturnAfterVisitingHouse(), h.GetCurrentHouseInfo().plotID)
            h.ReturnAfterVisitingHouse()
            local back = J(h.IsInsideOwnHouse(), h.GetHousingAccessFlags(), n.CanReturnAfterVisitingHouse())
            h.LeaveHouse()
            local plot = J(h.IsInsidePlot(), h.IsInsideHouse(), h.IsInsideHouseOrPlot())
            h.RelinquishHouse("A")
            ctx.advance(0)
            return J(off, before, away, back, plot, h.GetTrackedHouseGuid() == nil, #got)
        end, toc), "returned [false|true|true|false|true|Home|7|2|false|true|true|2|true|7|false|true|false|true|true|4]")
    end)

    test("housing services: " .. toc .. " neighborhood lookup, reservations, purchase and authority", function()
        T.eq(ok(9, function(ctx)
            local h, n = C_Housing, C_HousingNeighborhood
            ctx.state({ housing = { enabled = true, expansion = true, playerGUID = "P", neighborhoodGUID = "N", plotID = 5,
                neighborhoods = { { neighborhoodGUID = "N", neighborhoodName = "Glen", ownerGUID = "P", textureSuffix = "Blue",
                    uiMapID = 10, plots = { { plotID = 5, plotName = "Hill", plotCost = 50, ownerType = 0, houseGUID = "H" } },
                    roster = { { playerGUID = "P", residentType = 2 }, { playerGUID = "Q", residentType = 0 } } } } } })
            local events = watch("PURCHASE_PLOT_RESULT", "NEIGHBORHOOD_INVITE_RESPONSE", "UPDATE_BULLETIN_BOARD_MEMBER_TYPE",
                "NEIGHBORHOOD_NAME_UPDATED", "HOUSE_RESERVATION_RESPONSE_RECIEVED")
            local pending, roster = nil, nil
            local f = CreateFrame("Frame")
            f:RegisterEvent("PENDING_NEIGHBORHOOD_INVITES_RECIEVED")
            f:RegisterEvent("UPDATE_BULLETIN_BOARD_ROSTER")
            f:SetScript("OnEvent", function(_, ev, _, data)
                if ev == "UPDATE_BULLETIN_BOARD_ROSTER" then roster = data[2].residentType else pending = data[1] end
            end)
            n.GetNeighborhoodMapData()[1].ownerType = 3
            local before = J(n.GetNeighborhoodPlotName(5), h.GetUIMapIDForNeighborhood("N"), n.GetCurrentNeighborhoodTextureSuffix(),
                n.IsPlotAvailableForPurchase(), n.IsNeighborhoodOwner(), n.HasPermissionToPurchase())
            h.HouseFinderRequestReservationAndPort("N", 5)
            n.TryPurchasePlot()
            n.InvitePlayerToNeighborhood("Friend")
            n.RequestPendingNeighborhoodInvites()
            n.CancelInviteToNeighborhood("Friend")
            n.PromoteToManager("Q")
            n.RequestNeighborhoodRoster()
            n.DemoteToResident("Q")
            h.TryRenameNeighborhood("Vale")
            ctx.advance(0)
            return J(before, n.IsPlotOwnedByPlayer(), n.IsPlotAvailableForPurchase(), n.GetNeighborhoodName(), pending, roster, #events)
        end, toc), "returned [Hill|10|Blue|true|true|0|true|false|Vale|Friend|1|6]")
    end)

    test("housing services: " .. toc .. " initiative view, tracking, snapshots and access", function()
        T.eq(ok(9, function(ctx)
            local i = C_NeighborhoodInitiative
            local got = watch("INITIATIVE_TASKS_TRACKED_LIST_CHANGED", "INITIATIVE_ACTIVITY_LOG_UPDATED")
            ctx.state({ housing = { enabled = true, initiative = { enabled = true, active = "N", level = 20, requiredLevel = 15,
                availableXP = 12, neighborhoods = {
                    N = { title = "Build", tasks = { { ID = 3, taskName = "Gather", link = "task", rewardScale = 2 } } },
                    M = { title = "Race", tasks = { { ID = 7, tracked = true } } },
                }, logs = { N = { taskActivity = { { taskID = 3 } } } } } } })
            i.AddTrackedInitiativeTask(3)
            i.AddTrackedInitiativeTask(3)
            i.AddTrackedInitiativeTask(9)
            i.RequestInitiativeActivityLog()
            local tracked = i.GetTrackedInitiativeTasks().trackedIDs
            i.GetInitiativeTaskInfo(3).tracked = false
            local a = J(i.PlayerHasInitiativeAccess(), i.GetAvailableHouseXP(), #tracked, tracked[1], i.GetInitiativeTaskInfo(3).tracked,
                i.GetInitiativeTaskChatLink(3), i.GetInitiativeActivityLogInfo().taskActivity[1].taskID)
            if i.GetInitiativeTaskRewardScaling then assert(i.GetInitiativeTaskRewardScaling(3, 5) == 10) end
            i.RemoveTrackedInitiativeTask(3)
            i.SetViewingNeighborhood("M")
            local b = J(i.IsViewingActiveNeighborhood(), i.GetNeighborhoodInitiativeInfo().title, i.GetInitiativeTaskInfo(3) == nil)
            i.SetActiveNeighborhood("M")
            ctx.advance(0)
            local c = J(i.GetActiveNeighborhood(), i.IsViewingActiveNeighborhood(), i.GetTrackedInitiativeTasks().trackedIDs[1], #got)
            ctx.state({ housing = false })
            return J(a, b, c, i.IsInitiativeEnabled(), i.PlayerHasInitiativeAccess(), #i.GetTrackedInitiativeTasks().trackedIDs)
        end, toc), "returned [true|12|1|3|true|task|3|false|Race|true|M|true|7|3|false|false|0]")
    end)

    test("housing services: " .. toc .. " charter validation and finder responses", function()
        T.eq(ok(9, function(ctx)
            local h, got = C_Housing, watch("NEIGHBORHOOD_NAME_VALIDATED", "NEIGHBORHOOD_GUILD_SIZE_VALIDATED",
                "CREATE_NEIGHBORHOOD_RESULT", "B_NET_NEIGHBORHOOD_LIST_UPDATED", "NEIGHBORHOOD_LIST_UPDATED")
            ctx.state({ housing = { enabled = true, guildSizeValid = false, playerGUID = "P", charter = { neighborhoodGUID = "N" },
                friends = { { bnetID = 12, name = "Friend", neighborhoods = { { neighborhoodGUID = "M" } } } } } })
            h.ValidateNeighborhoodName(" ")
            h.ValidateCreateGuildNeighborhoodSize()
            h.CreateNeighborhoodCharter("Garden")
            local canEdit = h.CanEditCharter()
            h.EditNeighborhoodCharter("Hill")
            h.OnCharterConfirmationAccepted()
            h.HouseFinderRequestNeighborhoods()
            local a, b, c = h.SearchBNetFriendNeighborhoods("Friend"), h.SearchBNetFriendNeighborhoodsByID(12), h.SearchBNetFriendNeighborhoods("none")
            ctx.advance(0)
            return J(canEdit, h.CanEditCharter(), a, b, c, #got, got[1], got[2])
        end, toc), "returned [true|false|true|true|false|6|NEIGHBORHOOD_NAME_VALIDATED|false|NEIGHBORHOOD_GUILD_SIZE_VALIDATED|false]")
    end)
end

test("progression fixture: artifact traits use rank, tier and equipped main hand", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [16] = { id = 90001, quality = 6, name = "Edge",
            artifact = { xp = 30, pointsSpent = 1, tier = 2, maxPoints = 1 } } } })
        ctx.state({ progression = { artifactCosts = { [2] = { 10, 15, 20 } } } })
        local id, _, name, _, xp, spent, _, _, _, _, _, _, tier = C_ArtifactUI.GetEquippedArtifactInfo()
        local before = J(id, name, C_ArtifactUI.IsEquippedArtifactMaxed(), ArtifactBarGetNumArtifactTraitsPurchasableFromXP(spent, xp, tier))
        ctx.character({ equipment = { [16] = { id = 90002, quality = 2 } } })
        return J(before, C_ArtifactUI.IsEquippedArtifactMaxed(), C_ArtifactUI.GetEquippedArtifactInfo() == nil)
    end, FOREVER), "returned [90001|Edge|true|2|5|20|false|true]")
end)

test("progression fixture: covenant, callings, active soulbind and conduit ranks", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ progression = { covenants = { { ID = 5, name = "Order", callingsUnlocked = true, activeSoulbindID = 9 } },
            covenantID = 5, soulbinds = { [9] = { ID = 9, covenantID = 5 } }, conduits = { [7] = { conduitID = 7, conduitRank = 2 } },
            conduitSpells = { [7] = { 81, 82 } } } })
        local c, s = C_Covenants, C_Soulbinds
        local data = c.GetCovenantData(c.GetActiveCovenantID())
        data.name = "changed"
        return J(c.GetCovenantData(c.GetCovenantIDs()[1]).name, C_CovenantCallings.AreCallingsUnlocked(),
            s.GetSoulbindData(s.GetActiveSoulbindID()).covenantID, s.GetConduitSpellID(7, s.GetConduitCollectionData(7).conduitRank),
            s.GetConduitSpellID(7, 1), s.GetSoulbindData(8) == nil)
    end, FOREVER), "returned [Order|true|5|82|81|true]")
end)

test("progression fixture: Chromie selection checks eligibility and option identity", function()
    T.eq(ok(9, function(ctx)
        local p, c = C_PlayerInfo, C_ChromieTime
        ctx.state({ progression = { chromieOptions = { { id = 2 } } } })
        c.SelectChromieTimeOption(2)
        local blocked = p.IsPlayerInChromieTime()
        ctx.state({ progression = { chromieOptions = { { id = 2 } }, canEnterChromieTime = true, islandsWeeklyQuestID = 42 } })
        c.SelectChromieTimeOption(99)
        local invalid = p.IsPlayerInChromieTime()
        c.SelectChromieTimeOption(2)
        return J(blocked, invalid, p.CanPlayerEnterChromieTime(), p.IsPlayerInChromieTime(),
            c.GetChromieTimeExpansionOptions()[1].alreadyOn, C_IslandsQueue.GetIslandsWeeklyQuestID())
    end, FOREVER), "returned [false|false|true|true|true|42]")
end)

test("progression fixture: Chromie phase reads the unit and selected expansion", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ progression = { chromieOptions = { { id = 2, name = "Past" }, { id = 3, name = "Older" } },
            canEnterChromieTime = true } })
        ctx.character({ target = { name = "Traveler", chromieTimeID = 3 } })
        local c = C_ChromieTime
        local first = UnitChromieTimeID("player")
        local location = c.GetChromieTimeExpansionOption(UnitChromieTimeID("target"))
        assert(location and location.name == "Older", "phase tooltip needs the target's expansion")
        location.name = "changed"
        c.SelectChromieTimeOption(2)
        return J(first, UnitChromieTimeID("player"), c.GetChromieTimeExpansionOption(3).name,
            c.GetChromieTimeExpansionOption(99), UnitChromieTimeID("focus"))
    end, FOREVER), "returned [0|2|Older|nil|0]")
    T.eq(ok(9, function()
        return J(type(UnitChromieTimeID), type(C_ChromieTime))
    end, ERA), "returned [nil|nil]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("appearance fixtures: " .. toc .. " set slots convert to outfit slots including split shoulders", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ transmog = { equippedOutfitID = 1, outfits = { [1] = { name = "Equipped" } },
                sets = { [2] = { slots = { [1] = { 41 }, [3] = { 43, 44 } } } } } })
            local o = C_TransmogOutfitInfo
            o.SetOutfitToSet(2)
            local function slot(n) return o.GetViewedOutfitSlotInfo(n, 0, 0).transmogID end
            local a = J(slot(0), slot(1), o.GetSourceIDsForSlot(2, 2)[2])
            local id = C_TransmogCollection.NewCustomSet("Both", 1, {
                [1] = { appearanceID = 11 }, [3] = { appearanceID = 13, secondaryAppearanceID = 14 } })
            o.SetOutfitToCustomSet(id)
            return J(a, slot(0), slot(1), slot(2))
        end, toc), "returned [41|43|44|11|13|14]")
    end)

    test("appearance fixtures: " .. toc .. " wardrobe slot identity agrees with outfits and equipped items", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ equipment = { [18] = { id = 78, subClassID = 2, transmog = { base = { appearanceID = 21 } } } } })
            ctx.state({ transmog = { sources = { [21] = { itemID = 78, visualID = 12, invType = 15, isCollected = true } },
                sets = { [93] = { slots = { [18] = { 21 } } } } } })
            local slot = C_Transmog.GetSlotForInventoryType(15)
            local view = C_Transmog.GetSlotVisualInfo({ slotID = slot, type = 0, modification = 0 })
            local o = C_TransmogOutfitInfo
            return J(slot, view.itemSubclass, view.baseVisualID, C_TransmogCollection.GetSourceItemID(view.baseSourceID),
                C_TransmogSets.GetSourceIDsForSlot(93, slot)[1], o.GetTransmogOutfitSlotForInventoryType(15),
                o.GetTransmogOutfitSlotFromInventorySlot(slot - 1))
        end, toc), "returned [18|2|12|78|21|14|14]")
    end)

    test("appearance fixtures: " .. toc .. " previews never charge and apply debits exactly once", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 21 })
            ctx.state({ barber = { character = { name = "Human", sex = 0 }, categories = {
                { options = { { id = 2, currentChoiceIndex = 1, choices = {
                    { id = 31 }, { id = 32, cost = 15 }, { id = 33, isLocked = true }, { id = 34, cost = 20 }
                } } } }
            } } })
            local b = C_BarberShop
            local function index() return b.GetAvailableCustomizations()[1].options[1].currentChoiceIndex end
            b.PreviewCustomizationChoice(2, 32)
            local preview = J(index(), b.HasAnyChanges(), b.GetCurrentCost())
            b.ClearPreviewChoices()
            b.SetCustomizationChoice(2, 33)
            local original = index()
            b.SetCustomizationChoice(2, 32)
            local paid = J(index(), b.GetCurrentCost(), b.ApplyCustomizationChoices(), GetMoney(), b.HasAnyChanges())
            b.SetCustomizationChoice(2, 34)
            local rejected = J(b.ApplyCustomizationChoices(), b.HasAnyChanges(), GetMoney())
            b.Cancel()
            return J(preview, original, paid, rejected, index(), b.GetCurrentCost())
        end, toc), "returned [2|false|0|1|2|15|true|6|false|false|true|6|2|0]")
    end)

    test("appearance fixtures: " .. toc .. " camera and form changes stay separate from selections", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ barber = { character = { sex = 1 }, hasAlteredForm = true, zoom = 4 } })
            local b = C_BarberShop
            b.SetViewingChrModel(30, 9)
            b.SetViewingAlteredForm(true)
            b.SetCameraZoomLevel(5)
            b.ZoomCamera(-2)
            b.RotateCamera(10)
            b.SetModelDressState(true)
            local a = J(b.GetViewingChrModel(), b.IsViewingAlteredForm(), b.GetCurrentCameraZoom(), ctx.state().barber.rotation, b.HasAnyChanges())
            b.SetSelectedSex(0)
            local row = b.GetCurrentCharacterData()
            row.sex = 1
            local draft = J(b.GetCurrentCharacterData().sex, b.HasAnyChanges())
            b.ResetCustomizationChoices()
            b.ResetCameraRotation()
            return J(a, draft, b.GetCurrentCharacterData().sex, b.HasAnyChanges(), ctx.state().barber.rotation)
        end, toc), "returned [30|true|3|10|false|0|true|1|false|0]")
    end)

    test("appearance fixtures: " .. toc .. " slot queries preserve base, applied and pending identity", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ equipment = { [3] = { id = 55, transmog = { base = { appearanceID = 7 },
                applied = { appearanceID = 8, secondaryAppearanceID = 9 } } } } })
            ctx.state({ transmog = { atNPC = true, pending = { [3] = { sourceID = 10 } }, sources = {
                [7] = { itemID = 55, visualID = 100 }, [8] = { itemID = 56, visualID = 101 },
                [9] = { itemID = 57, visualID = 101 }, [10] = { itemID = 58, visualID = 102 } } } })
            local t = C_Transmog
            local a = t.GetSlotVisualInfo({ slotID = 3, type = 0, modification = 0 })
            local b = t.GetSlotVisualInfo({ slotID = 3, type = 0, modification = 1 })
            return J(a.baseVisualID, a.appliedSourceID, a.pendingVisualID, b.appliedSourceID, b.pendingSourceID,
                t.GetItemIDForSource(9), t.IsAtTransmogNPC(), t.GetSlotForInventoryType(20), t.CanHaveSecondaryAppearanceForSlotID(3),
                table.concat(t.ExtractTransmogIDList("10,-1,0,12"), ","), #t.ExtractTransmogIDList("1,,3"))
        end, toc), "returned [100|8|102|9|0|57|true|5|true|10,-1,0,12|0]")
    end)
end

test("appearance fixtures: Era cycles eligible options and respects zero based sex", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ barber = { character = { sex = 0 }, categories = { { options = {
            { id = 22, customizationType = 2, name = "Hair", currentChoiceIndex = 1,
                choices = { { id = 1, name = "Short" }, { id = 2, isLocked = true }, { id = 3, name = "Long" } } }
        } } } } })
        local b = C_BarberShop
        b.CycleCharCustomization(2, true)
        local first = J(b.GetCustomizationTypeInfo(2))
        b.CycleCharCustomization(2, true)
        b.SetSelectedSex(1)
        return J(first, b.IsViewingNativeSex(), b.IsViewingVisibleSex(1), b.GetCustomizationTypeInfo(2))
    end, ERA), "returned [Hair|Long|false|false|true|Hair|Short|true]")
end)

test("appearance fixtures: Forever seen marks survive snapshot reads and set sources keep slot order", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ barber = { features = 4, categories = { { hasNewChoices = true, options = {
            { id = 2, hasNewChoices = true, choices = { { id = 1, isNew = true } } }
        } } } }, transmog = { sets = { [99] = { slots = { [5] = { 3 }, [1] = { 8, 9 } } } },
            sources = { [3] = { itemID = 33 }, [8] = { itemID = 88 }, [9] = { itemID = 99 } } } })
        local b = C_BarberShop
        b.MarkCustomizationChoiceAsSeen(1)
        b.SaveSeenChoices()
        local category = b.GetAvailableCustomizations()[1]
        local rows = C_Transmog.GetAllSetAppearancesByID(99)
        return J(b.HasCustomizationFeature(4), b.HasCustomizationFeature(8), category.hasNewChoices,
            category.options[1].choices[1].isNew, #rows, rows[1].invSlot, rows[2].itemID, rows[3].itemModifiedAppearanceID)
    end, FOREVER), "returned [true|false|false|false|3|1|99|3]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("stable inventory: " .. toc .. " sparse slots, active exchanges and unavailable destinations", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ pet = { name = "Paws", icon = 7, callSpellID = 99 } })
            ctx.state({ stable = { atMaster = true, [2] = { name = "Howl", icon = 18, callSpellID = 101 } } })
            local c = C_StableInfo
            local api = c.SetPetSlot and c or _G
            local got = watch("PET_STABLE_UPDATE", "UNIT_PET")
            local before = J(c.GetNumActivePets(), c.GetNumStablePets(), api.GetNumStableSlots())
            api.PickupStablePet(2)
            local cur = J(GetCursorInfo())
            api.SetPetSlot(2, 3)
            api.SetPetSlot(2, 1)
            ClearCursor()
            ctx.advance(0)
            local swapped = J(GetPetIcon(), J(GetCallPetSpellInfo(101)), J(GetCallPetSpellInfo(99)), #got)
            api.ClosePetStables()
            api.SetPetSlot(1, 2)
            return J(before, cur, swapped, api.IsAtStableMaster(), GetPetIcon())
        end, toc), "returned [1|1|1|pet|2|18|1|Howl|2|Paws|2|false|18]")
    end)

    test("stable inventory: " .. toc .. " purchase charges only for an affordable unlocked slot", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 20 })
            ctx.state({ stable = { atMaster = true, costs = { 15, 10 } } })
            local c = C_StableInfo.BuyStableSlot and C_StableInfo or _G
            local got = watch("PET_STABLE_UPDATE", "PET_STABLE_CLOSED", "PLAYER_MONEY")
            c.BuyStableSlot()
            c.BuyStableSlot()
            local nextCost = c.GetNextStableSlotCost()
            c.ClosePetStables()
            c.ClosePetStables()
            ctx.advance(0)
            return J(c.GetNumStableSlots(), nextCost, GetMoney(), #got)
        end, toc), "returned [1|10|5|3]")
    end)

    test("player identity: " .. toc .. " GUIDs, unit tokens, chat lines and stale targets", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { name = "Local", realm = "Home", class = "MAGE", sex = 2 },
                target = { name = "Away", guid = "Player-4", realm = "Other", class = "ROGUE", raceID = 3, sex = 3 } })
            ctx.state({ chat = { lines = { [8] = { guid = "Player-4" } } } })
            local p, unit, id = C_PlayerInfo, { unit = "target" }, { guid = "Player-4" }
            local a = J(p.GetName(unit), p.GetName({ chatLineID = 8 }), J(p.GetClass(id)), p.GetRace(unit),
                p.GetSex(id), p.IsConnected(unit), p.UnitIsSameServer(id), p.UnitIsSameServer({ unit = "player" }))
            ctx.character({ target = { name = "Pet", guid = "Creature-5" } })
            return J(a, p.GetName(unit) == nil, p.GetRace(id) == nil, p.IsConnected(id))
        end, toc), "returned [Away|Away|Rogue|ROGUE|4|3|1|true|false|true|true|true|false]")
    end)

    test("player identity: " .. toc .. " appearances, equipment, stable pets and character flags", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { race = "Human", raceFile = "Human", raceID = 1, sex = 3,
                displayID = 90, nativeDisplayID = 80, alternateFormRaceData = { name = "Form" }, inAlternateForm = true,
                mirrorImage = true, selfFound = true, hiddenSlots = { [3] = true } },
                equipment = { [3] = { id = 81, usable = false }, [5] = { id = 82, usable = true } } })
            ctx.state({ stable = { [2] = { name = "Cat", displayID = 19 } } })
            local p = C_PlayerInfo
            local r = p.GetPlayerCharacterData()
            r.alternateFormRaceData.name = "copy"
            return J(r.name, r.sex, p.GetPlayerCharacterData().alternateFormRaceData.name, J(p.GetAlternateFormInfo()),
                p.IsDisplayRaceNative(), p.IsMirrorImage(), p.GetDisplayID(), p.GetNativeDisplayID(), p.HasVisibleInvSlot(3),
                p.HasVisibleInvSlot(5), p.CanUseItem(81), p.CanUseItem(82), p.GetPetStableCreatureDisplayInfoID(2), p.IsSelfFoundActive())
        end, toc), "returned [Human|1|Form|true|true|false|true|90|80|false|true|false|true|19|true]")
    end)

    test("player identity: " .. toc .. " friend selection tracks rows across deletes and ignores match GUIDs", function()
        T.eq(ok(9, function(ctx)
            local f = C_FriendList
            ctx.character({ target = { name = "Other", class = "MAGE", guid = "Player-7" },
                social = { friends = { { name = "First" } }, ignores = { "Old" } } })
            f.AddFriend("Other", "note")
            f.AddFriend("OTHER")
            f.SetSelectedFriend(2)
            f.SetFriendNotesByIndex(2, "new")
            f.RemoveFriendByIndex(1)
            local row = f.GetFriendInfoByIndex(1)
            local a = J(f.GetNumFriends(), f.GetSelectedFriend(), row.name, row.notes, f.IsFriend("Player-7"))
            f.AddOrDelIgnore("Other")
            f.SetSelectedIgnore(2)
            f.DelIgnoreByIndex(1)
            local b = J(f.GetSelectedIgnore(), f.IsIgnored("target"), f.IsIgnoredByGuid("Player-7"), f.IsOnIgnoredList("OTHER"))
            f.AddOrRemoveFriend("other")
            f.AddOrDelIgnore("other")
            return J(a, b, f.GetNumFriends(), f.GetNumIgnores(), f.DelIgnore("missing"), f.RemoveFriend("missing"))
        end, toc), "returned [1|1|Other|new|true|1|true|true|true|0|0|false|false]")
    end)

    test("player identity: " .. toc .. " Who queries preserve the directory across sorting and replacement", function()
        T.eq(ok(9, function(ctx)
            local f = C_FriendList
            ctx.character({ social = { who = {
                { fullName = "Bee", classID = 4, level = 31, area = "Hill" },
                { fullName = "Ant", classID = 4, level = 44, area = "Hill" },
                { fullName = "Bird", classID = 8, level = 12, area = "City" },
            } } })
            local got = watch("WHO_LIST_UPDATE")
            f.SetWhoToUi(true)
            f.SendWho("z-Hill", nil, { classIDs = { 4 } })
            f.SortWho("level", false)
            local first = J(f.GetWhoInfo(1).fullName, f.GetNumWhoResults())
            f.SendWho("x-Bird")
            local second = J(f.GetWhoInfo(1).fullName, f.GetNumWhoResults())
            f.SendWho("")
            return J(first, second, f.GetNumWhoResults(), #got)
        end, toc), "returned [Ant|2|2|Bird|1|1|3|3]")
    end)
end

test("player identity: Forever social locations and same names on different realms", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { realm = "Home" }, target = { name = "Peer", realm = "Other", guid = "Player-9", class = "MAGE" },
            social = { ignores = { "Peer" }, clubs = { { clubId = 1, streams = { { streamId = 2,
                messages = { { messageId = { epoch = 1, position = 1 }, author = { guid = "Player-9" } } } } } } } } })
        ctx.state({ voice = { channels = { { channelID = 2, members = { { memberID = 7, guid = "Player-9" } } } } } })
        local f, p = C_FriendList, C_PlayerInfo
        f.AddOrRemoveFriend("Peer-Other", "away")
        local before = J(f.IsIgnored("target"), f.GetFriendInfoByIndex(1).notes, f.AddIgnore("Peer-Other"))
        return J(before, f.IsIgnoredByGuid("Player-9"), p.GetName({ voiceMemberID = 7, voiceChannelID = 2 }),
            p.GetName({ communityClubID = 1, communityStreamID = 2, communityEpoch = 1, communityPosition = 1 }))
    end, FOREVER), "returned [false|away|true|true|Peer|Peer]")
end)

test("player identity: Forever unlocks use player level, mount equipment and detached instance lists", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { level = 20, accountBank = true, accountInventoryLock = true, npeReason = "Veteran",
            unlockedInstances = { [20] = { dungeons = { 11, 12 }, raids = { 21 } } } } })
        ctx.state({ mounts = { equipmentUnlockLevel = 21, equipmentReason = "Level" } })
        local p = C_PlayerInfo
        local ids = p.GetInstancesUnlockedAtLevel(20, false)
        ids[1] = 77
        local before = J(p.IsAccountBankEnabled(), p.HasAccountInventoryLock(), J(p.IsPlayerEligibleForNPE()),
            p.GetInstancesUnlockedAtLevel(20, false)[1], p.GetInstancesUnlockedAtLevel(20, true)[1], p.CanPlayerUseMountEquipment())
        ctx.state({ mounts = { equipmentUnlockLevel = 20 } })
        return J(before, p.CanPlayerUseMountEquipment(), C_MountJournal.MountEquipmentAvailable())
    end, FOREVER), "returned [true|true|false|Veteran|11|21|false|Level|true|true]")
end)

test("frame controls: access masks and secret aspects stay independent", function()
    T.eq(ok(9, function()
        local f = CreateFrame("Frame")
        local initial = J(f:GetObjectTable() == f, f:HasAccessConstraints(), f:HasAnyAccessRestrictions())
        f:AddAccessRestrictions(1)
        f:AddAccessRestrictions(1)
        f:AddSecretAspect(8)
        local access = J(f:HasAccessConstraints(), f:HasAnyAccessRestrictions(1), f:HasAnyAccessRestrictions(2),
            f:GetAccessRestrictions(), f:IsForbidden(), f:HasSecretAspect(8), f:HasSecretAspect(4), f:HasAnySecretAspect())
        f:AddForbiddenAspects(46)
        return J(initial, access, f:GetInheritableForbiddenAspects(0), f:GetInheritableForbiddenAspects(1))
    end, FOREVER), "returned [true|false|false|true|true|false|1|false|true|false|true|44|8]")
end)

test("frame controls: draw layers are local and effective flattening follows the parent", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local p = CreateFrame("Frame")
            local f = CreateFrame("Frame", nil, p)
            f:DisableDrawLayer("ARTWORK")
            p:SetFlattensRenderLayers(true)
            local before = J(f:IsDrawLayerEnabled("ARTWORK"), f:IsDrawLayerEnabled("BACKGROUND"),
                p:IsDrawLayerEnabled("ARTWORK"), f:GetEffectivelyFlattensRenderLayers())
            f:EnableDrawLayer("ARTWORK")
            f:SetDrawLayerEnabled("BACKGROUND", false)
            p:SetFlattensRenderLayers(false)
            return J(before, f:IsDrawLayerEnabled("ARTWORK"), f:IsDrawLayerEnabled("BACKGROUND"), f:GetEffectivelyFlattensRenderLayers())
        end, toc), "returned [false|true|true|true|true|false|false]")
    end
end)

test("frame controls: rolesets filter visibility and use independent snapshots", function()
    T.eq(ok(9, function()
        local p = CreateFrame("Frame")
        local f = CreateFrame("Frame", nil, p)
        local roles = C_Roleset
        p:SetRolesets("chat, map")
        p:AddRoleset("map")
        p:RemoveRoleset("chat")
        local tags = p:GetRolesetNames()
        local blocked = { "map" }
        roles.ApplyRolesetFilters(blocked, {})
        blocked[1], tags[1] = "other", "other"
        local before = J(p:GetRolesetNames()[1], #p:GetRolesetNames(), roles.GetActiveBlockedRolesets()[1], p:IsRolesetFiltered(), f:IsVisible())
        roles.ApplyRolesetFilters({}, { "map" })
        local allowed = J(p:IsRolesetFiltered(), f:IsRolesetFiltered(), roles.GetActiveAllowedRolesets()[1])
        roles.ApplyRolesetFilters({}, {})
        p:SetRolesets(nil)
        return J(before, allowed, p:GetRolesetNames()[1], f:IsVisible())
    end, FOREVER), "returned [map|1|map|true|false|false|true|map|roleless|true]")
end)

test("client primitives: abbreviation defaults and formatter copies keep independent rule lists", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local s = C_StringUtil
            local f = s.CreateAbbreviatedNumberFormatter()
            local rows = s.GetDefaultAbbreviationBreakpoints()
            local initial = f:FormatNumber(1234)
            rows[#rows].breakpoint = 99999
            local old = f:Copy()
            f:ClearBreakpoints()
            local plain = f:FormatNumber(1234)
            f:AddBreakpoint({ breakpoint = 100, abbreviation = "h", abbreviationIsGlobal = false, significandDivisor = 100, fractionDivisor = 1 })
            local custom = f:FormatNumber(1234)
            f:ResetBreakpoints()
            return J(initial, plain, custom, old:FormatNumber(1234), f:FormatNumber(1234567), #f:GetBreakpoints() == #rows)
        end, toc), "returned [1.2K|1234|12h|1.2K|1.2M|true]")
    end
end)

test("client primitives: inspect and map every argument without losing nil or false",function()
    for _,toc in ipairs({ERA,FOREVER}) do
        T.eq(ok(9,function()
            local secret=secretwrap(false)
            assert(canaccessallvalues() and canaccessallvalues(false,nil,0,{}))
            assert(not canaccessallvalues("ok",nil,secret,false))
            assert(not canaccessallvalues(secret))
            local seen=0
            local function sanitize(...)
                assert(select("#",...)==1)
                seen=seen+1
                local v=...
                if type(v)=="function" then return nil end
                return v,"extra"
            end
            local function inspect(...)
                assert(select("#",...)==6)
                local a,b,c,d,e,f=...
                assert(a==false and b==nil and c==nil and d==42 and issecretvalue(e) and f==nil)
            end
            inspect(mapvalues(sanitize,false,nil,sanitize,42,secret,nil))
            assert(select("#",mapvalues(sanitize))==0 and seen==6)
            assert(not pcall(mapvalues,error,"bad"))
            local obj=setmetatable({n=9},{__dump=function(self) return self.n,false end})
            assert(select("#",dumpobject(obj))==1 and dumpobject(obj)==9)
            assert(select("#",dumpobject({}))==1 and dumpobject(2)==nil)
            return "ok"
        end,toc),"returned [ok]")
    end
end)

test("client primitives: table removal preserves order, defaults and removed returns",function()
    for _,toc in ipairs({ERA,FOREVER}) do
        T.eq(ok(9,function()
            local t={1,2,false,4,5,6}
            local a,b,c=table.removemulti(t,2,3)
            assert(a==2 and b==false and c==4 and #t==3 and t[2]==5)
            assert(table.removemulti(t)==6 and table.removemulti(t,1)==1 and t[1]==5)
            assert(select("#",table.removemulti(t,2,3))==0 and #t==1)
            assert(select("#",table.removemulti(t,1,0))==0 and #t==1)
            assert(table.removemulti(t,1,3)==5 and #t==0)
            assert(not pcall(table.setn,t,3))
            return "ok"
        end,toc),"returned [ok]")
    end
end)

test("client primitives: secure copies preserve the graph and reject unapproved frames",function()
    T.eq(ok(9,function()
        local secret=secretwrap(7)
        local child={n=2}
        local function f(x) return x,nil,false end
        local t={a=child,b=child,fn=f,other=f,opaque=secret,[child]=child}
        t.self=t
        local out=securecopy(t)
        assert(out~=t and out.self==out and out.a~=child and out.a==out.b and out[out.a]==out.a)
        assert(out.fn~=f and out.fn==out.other and select("#",out.fn(1))==3)
        assert(issecretvalue(out.opaque) and not canaccessvalue(out.opaque))
        out.a.n=3
        assert(child.n==2)
        assert(not pcall(securecopy,t,{maxTraversalDepth=0}))
        local frame=CreateFrame("Frame")
        assert(not pcall(securecopy,{frame}))
        local permitted=securecopy({frame,f},{permitScriptObjects=true,wrapUntrustedFunctions=false})
        assert(permitted[1]==frame and permitted[2]==f)
        return "ok"
    end,FOREVER),"returned [ok]")
end)

test("client primitives: wrapping and scrubbing preserve arity, nil holes and nonsecret false", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local a, b = secretwrap(17, false)
            local function inspect(...)
                return J(select("#", ...), ...)
            end
            return J(canaccesssecrets(), issecretvalue(a), issecretvalue(b), canaccessvalue(b), rawget(a, "_v"),
                select("#", secretwrap()), inspect(scrubsecretvalues(a, false, nil, "ok", b)))
        end, toc), "returned [false|true|true|false|nil|0|5|nil|false|nil|ok|nil]")
    end
end)

test("client primitives: secret condition keeps its color opaque and the public result detached", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local a, b = CreateColor(1, 0, 0), CreateColor(0, 1, 0)
            local eval = C_CurveUtil.EvaluateColorFromBoolean
            local plain = eval(false, a, b)
            local private = eval(secretwrap(false), a, b)
            return J(plain.g, plain ~= b, issecretvalue(private.r), issecretvalue(private.g), issecretvalue(private.a))
        end, toc), "returned [1|true|true|true|true]")
    end
end)

test("client primitives: activation differs from enforcement and clearing restores inactive", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api, state = C_RestrictedActions, Enum.AddOnRestrictionState
            ctx.state({ restrictions = { [1] = state.Activating, [2] = true, [3] = state.Inactive } })
            local before = J(api.GetAddOnRestrictionState(1), api.IsAddOnRestrictionActive(1), api.GetAddOnRestrictionState(2),
                api.IsAddOnRestrictionActive(2), api.IsAddOnRestrictionActive(3))
            ctx.state({ restrictions = { [1] = state.Active } })
            return J(before, api.IsAddOnRestrictionActive(1), api.GetAddOnRestrictionState(2))
        end, toc), "returned [1|false|2|true|false|true|0]")
    end
end)

test("client primitives: forbidden masks are idempotent and secret anchor state clears", function()
    T.eq(ok(9, function()
        local f = CreateFrame("Frame", nil, UIParent)
        f:AddForbiddenAspects(2)
        f:AddForbiddenAspects(2)
        local g = CreateFrame("Frame", nil, UIParent)
        g:SetPoint("TOP", UIParent, "TOP", secretwrap(3), 0)
        local before = J(f:GetForbiddenAspects(), f:HasAnyForbiddenAspects(), f:HasAnyForbiddenAspects(2), f:HasAnyForbiddenAspects(4),
            g:HasAnySecretAspect(), g:IsAnchoringSecret())
        g:ClearAllPoints()
        return J(before, g:HasAnySecretAspect(), g:IsAnchoringSecret())
    end, FOREVER), "returned [3|true|true|false|true|true|false|false]")
end)

for _, client in ipairs({ "era", "forever" }) do
    test("atlas member command records only the requested atlas " .. client, function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = H.clientSurface(client, "."), widgets = true, level8 = true, level9 = true,
            gameData = true, addonsRoot = ".", uiSource = H.uiSourceDir(client) })
        CopyToClipboard("original")
        T.eq(select("#", HandleAtlasMemberCommand("UI-HUD-ActionBar-IconFrame")), 0)
        HandleAtlasMemberCommand("")
        HandleAtlasMemberCommand(123)
        HandleAtlasMemberCommand("unexpected", true)
        T.eq(st.character.state().atlasMemberRequest, "UI-HUD-ActionBar-IconFrame")
        T.eq(st.character.state().clipboardText, "original")
        T.eq(st.character.forReload().atlasMemberRequest, nil)
        st.character.reset()
        T.eq(st.character.state().atlasMemberRequest, nil)
    end)
    test("client clipboard: copies text and reports its length " .. client, function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = H.clientSurface(client, "."), widgets = true, level8 = true, level9 = true,
            gameData = true, addonsRoot = ".", uiSource = H.uiSourceDir(client) })
        local text = "|cff112233|Hitem:1|h[Gem]|h|r"
        T.eq(st.character.state().clipboardText, nil)
        T.eq(CopyToClipboard(text), #text)
        T.eq(st.character.state().clipboardText, text)
        T.eq(CopyToClipboard(text, true), 5)
        T.eq(st.character.state().clipboardText, "[Gem]")
        T.eq(CopyToClipboard("", false), 0)
        T.eq(st.character.state().clipboardText, "")
        st.character.reset()
        T.eq(st.character.state().clipboardText, nil)
    end)
    local function strings()
        T.finally(H.snapshot())
        H.stubClient({ client = H.clientSurface(client, "."), widgets = true, level8 = true, level9 = true,
            gameData = true, addonsRoot = ".", uiSource = H.uiSourceDir(client) })
        return C_StringUtil
    end
    test("client primitives: text numbers and ASCII space runs "..client, function()
        local s = strings()
        T.eq(s.FloorToNearestString(-1.1), "-2")
        T.eq(s.FloorToNearestString(1.9), "1")
        T.eq(s.RoundToNearestString(-1.5), "-2")
        T.eq(s.RoundToNearestString(1.5), "2")
        T.eq(s.RoundToNearestString(-0.2), "0")
        T.eq(s.RemoveContiguousSpaces("    a  b   \t    é     ", 2), "  a  b  \t  é   ")
        T.eq(s.RemoveContiguousSpaces(" X \n Y ", 0), "X\nY")
    end)
    test("client primitives: text link display and retention flags "..client, function()
        local strip = strings().StripHyperlinks
        local text = "|cff112233|Hitem:1|h[Gem]|h|r|n|A:icon:1:1|a|T123:8|t"
        T.eq(strip(text), "Gem|n")
        T.eq(strip(text, true, false, true, true), "|cff112233Gem|r|A:icon:1:1|a")
        T.eq(strip(text, false, true, false, false, true), "[Gem]|n|T123:8|t")
        T.eq(strip("|cnIQ3:[Gem]|r ||n\n|Tunfinished", false, false, true), "Gem ||n\n|Tunfinished")
    end)
    test("client primitives: text file IDs use the client path resolver "..client, function()
        strings()
        local asset = C_UIFileAsset.GetFileID
        local path = "Interface/AddOns/CheckThat/Media/icon.tga"
        T.eq(asset(134400), 134400)
        T.eq(asset(path), GetFileIDFromPath(path))
        T.ok(asset(path) ~= nil)
        T.eq(asset("Interface/AddOns/CheckThat/Media/unknown.tga"), nil)
        T.eq(asset("Interface/AddOns/CheckThat/../CheckThat/Media/icon.tga"), nil)
        T.eq(asset("Interface/AddOns/CheckThat/.."), nil)
    end)
    test("client primitives: text strips only known local textures "..client, function()
        local s = strings()
        local path = "Interface\\AddOns\\CheckThat\\Media\\icon.tga"
        local keep = "|T134400:16|t|TInterface/Icons/INV_Misc_QuestionMark:12|t|A:icon:12:12|a"
        local missing = "|TInterface/AddOns/CheckThat/Media/unknown.tga:8|t"
        T.ok(C_UIFileAsset.IsLooseFile(path))
        T.eq(C_UIFileAsset.IsLooseFile(134400), false)
        T.eq(C_UIFileAsset.IsLooseFile("Interface/AddOns/CheckThat/../CheckThat/Media/icon.tga"), false)
        T.eq(s.StripTextureMarkupForLooseFiles("a|T"..path..":8|tb"..keep..missing), "ab"..keep..missing)
        T.eq(s.StripTextureMarkupForLooseFiles("||T"..path.."|t"), "||T"..path.."|t")
    end)
end

test("client primitives: text escapes preserve valid UTF-8 and reject malformed sequences byte by byte", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local s = C_StringUtil
            local text = "é狼🎲\t\r\n" .. string.char(0, 9, 31, 127, 192, 175, 237, 160, 128, 244, 144, 130, 130, 226)
            local pattern = "a^$().%[]*+-?b"
            return J(s.EscapeQuotedCodes("a|b||c") == "a||b||||c", s.EscapeLuaFormatString("%d") == "%%d",
                pattern:match("^" .. s.EscapeLuaPatterns(pattern) .. "$") == pattern, s.EscapeDecimalNonPrintables(text))
        end, toc), "returned [true|true|true|é狼🎲\t\r\n\\000\t\\031\\127\\192\\175\\237\\160\\128\\244\\144\\130\\130\\226]")
    end
end)

test("combat fixture: action bar skins, spell highlights and possession cancellation", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { actionBar = { override = true, overrideSkin = 7, possess = true,
                possessActions = { { texture = 51, spellID = 12, enabled = false } } } } })
            local marks = 0
            ActionBarButtonEventsFrame = { frames = { { UpdateSpellHighlightMark = function() marks = marks + 1 end } } }
            ActionBarController_UpdateAllSpellHighlights()
            local before = J(marks, ActionBarController_GetCurrentActionBarState(), GetPossessInfo(1))
            local events = watch("UPDATE_POSSESS_BAR")
            CancelPetPossess()
            CancelPetPossess()
            local after = J(#events, C_ActionBar.IsPossessBarVisible(), GetPossessInfo(1) == nil)
            ctx.character({ player = { actionBar = { override = true, overrideSkin = 0 } } })
            return J(before, after, ActionBarController_GetCurrentActionBarState())
        end, client), "returned [1|2|51|12|false|1|false|true|1]")
    end
end)

test("combat fixture: registered attack buttons track attackable targets until unregistered", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ actionbars = { [2] = { type = "spell", id = 6603, attack = true, current = false } },
                target = { name = "Friend" } })
            local button = CreateFrame("CheckButton")
            C_ActionBar.RegisterActionUIButton(button, 2, CreateFrame("Cooldown"))
            AttackTarget()
            local before = C_ActionBar.IsCurrentAction(2)
            ctx.character({ target = { name = "Enemy", hostile = true } })
            AttackTarget()
            local active = J(C_ActionBar.IsCurrentAction(2), button:GetChecked())
            C_ActionBar.UnregisterActionUIButton(button)
            button:SetChecked(false)
            AttackTarget()
            return J(before, active, button:GetChecked() == true)
        end, client), "returned [false|true|true|false]")
    end
end)

test("combat fixture: trainer distance gates one refund and assisted combat has a reason", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local t = { wipePending = true, unspent = 1, tabs = { { name = "Arms", talents = { { rank = 2, maxRank = 3 } } } } }
            ctx.character({ talents = t, player = { assistedCombat = { available = false, failureReason = "Blocked" } } })
            ConfirmTalentWipe()
            local before = J(CheckTalentMasterDist(), C_AssistedCombat.IsAvailable())
            t.masterInRange = true
            ctx.character({ talents = t })
            local got = watch("CHARACTER_POINTS_CHANGED")
            ConfirmTalentWipe()
            ConfirmTalentWipe()
            if GetUnspentTalentPoints then assert(GetUnspentTalentPoints() == 3 and select(5, GetTalentInfo(1, 1)) == 0) end
            return J(before, CheckTalentMasterDist(), #got, got[1])
        end, client), "returned [false|false|Blocked|true|1|CHARACTER_POINTS_CHANGED|2]")
    end
end)

test("combat fixture: loss of control duration respects unit and index", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ lossOfControl = { { startTime = 12, duration = 8 }, byUnit = { target = { { startTime = 21, duration = 4 } } } } })
            local l = C_LossOfControl
            return J(l.GetActiveLossOfControlDuration("player", 1):GetStartTime(), l.GetActiveLossOfControlDuration("target", 1):GetTotalDuration(),
                l.GetActiveLossOfControlDataCountByUnit("target"), l.GetActiveLossOfControlDuration("target", 2) == nil,
                l.GetActiveLossOfControlDuration("focus", 1) == nil)
        end, client), "returned [12|4|1|true|true]")
    end
end)

test("combat fixture: swing transitions separate unknown, false and disabled checks", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_SWING_RANGE_UPDATE")
        C_SwingTimer.EnableRangeCheck(0, true)
        ctx.character({ target = { name = "Enemy", hostile = true, swingRange = { [0] = false, [1] = true } },
            talents = { canUseUI = false, failureReason = "Locked" }, actionbars = { [4] = { type = "spell", id = 71, levelLinkLocked = true } } })
        local result = J(C_SwingTimer.IsTargetWithinSwingRange(0), C_SwingTimer.IsTargetWithinSwingRange(1),
            C_LevelLink.IsActionLocked(4), C_LevelLink.IsActionLocked(3), C_SpecializationInfo.CanPlayerUseTalentUI())
        ctx.character({ target = false })
        C_SwingTimer.EnableRangeCheck(0, false)
        ctx.character({ target = { name = "Enemy", hostile = true, swingRange = { [0] = true } } })
        return J(result, #got, got[1], got[2])
    end, FOREVER), "returned [false|true|true|false|false|Locked|2|PLAYER_SWING_RANGE_UPDATE|0|false|true|PLAYER_SWING_RANGE_UPDATE|0|false|false]")
end)

test("combat fixture: edit mode provider switches and duration option precedence", function()
    T.eq(ok(9, function(ctx)
        local got = watch("AURA_DATA_PROVIDER_SWITCH")
        C_UnitAuras.SwitchAuraDataProvider()
        C_UnitAuras.ResetAuraDataProvider()
        C_UnitAuras.ResetAuraDataProvider()
        local options = { textFormatter = {}, textFormat = { formatString = "%s" } }
        local result = C_AuraContainerUtil.ProcessCustomAuraButtonDurationTextOptions(options)
        result.textFormat.formatString = "changed"
        return J(#got, got[1], got[2], result.textFormatter == nil, options.textFormat.formatString)
    end, FOREVER), "returned [2|AURA_DATA_PROVIDER_SWITCH|false|AURA_DATA_PROVIDER_SWITCH|true|true|%s]")
end)

test("combat fixture: custom aura button options apply documented defaults", function()
    T.eq(ok(9, function()
        local util = C_AuraContainerUtil
        local applicationBar = util.ProcessCustomAuraButtonApplicationBarOptions({ maxApplications = 5, interpolation = 0 })
        assert(applicationBar.maxApplications == 5 and applicationBar.minApplications == 0 and applicationBar.interpolation == 0)
        assert(not pcall(util.ProcessCustomAuraButtonApplicationBarOptions, {}))
        local formatter = C_StringUtil.CreateNumericRuleFormatter()
        assert(util.ProcessCustomAuraButtonApplicationCountOptions({ formatter = formatter }).formatter:FormatNumber(2) == "2")
        assert(next(util.ProcessCustomAuraButtonApplicationCountOptions()) == nil)
        local caster = util.ProcessCustomAuraButtonCasterNameOptions({ showRealmName = true })
        assert(caster.showRealmName == true and caster.useClassColors == false)
        local texts = { Magic = "Arcane" }
        local text = util.ProcessCustomAuraButtonDispelTypeTextOptions({ showWhenHarmful = false, customDispelTextMap = texts })
        assert(text.showWhenHarmful == false and text.showWhenHelpful == false and text.showWithoutDispelType == false)
        assert(text.customDispelTextMap.Magic == "Arcane" and text.customDispelTextMap ~= texts)
        local styles = Enum.CustomAuraButtonDispelTypeTextureStyle
        local texture = util.ProcessCustomAuraButtonDispelTypeTextureOptions()
        assert(texture.style == styles.BorderWithIcon and texture.showAlways == false and texture.showWhenHarmful == true)
        assert(texture.showWhenHelpful == false and texture.showWithoutDispelType == false)
        local asset = { asset = 123, texCoords = { left = 0.25 } }
        texture = util.ProcessCustomAuraButtonDispelTypeTextureOptions({
            style = styles.CustomAsset, stealableFilter = 0, showWhenHarmful = false,
            customDispelAssetMap = { None = asset }, customDispelColorMap = { Magic = CreateColor(0, 0.5, 1) },
        })
        local result = texture.customDispelAssetMap.None
        assert(texture.style == styles.CustomAsset and texture.stealableFilter == 0 and texture.showWhenHarmful == false)
        assert(result.asset == 123 and result.useAtlasSize == false and result.texCoords.left == 0.25)
        assert(result.texCoords.right == 1 and result.texCoords.top == 0 and result.texCoords.bottom == 1)
        local _, green = texture.customDispelColorMap.Magic:GetRGBA()
        assert(asset.texCoords.right == nil and green == 0.5)
        local durationBar = util.ProcessCustomAuraButtonDurationBarOptions({ interpolation = 0, direction = 1 })
        assert(durationBar.interpolation == 0 and durationBar.direction == 1)
        assert(next(util.ProcessCustomAuraButtonDurationBarOptions()) == nil)
        return true
    end, FOREVER), "returned [true]")
end)

test("combat fixture: combat log filters require a match in each requested category", function()
    T.eq(ok(9, function()
        return J(CombatLog_Object_IsA(0x511, 0x511), CombatLog_Object_IsA(0x541, 0x511),
            C_CombatLog.DoesObjectMatchFilter(0x512, 0x513), CombatLog_Object_IsA(0x511, 0x911))
    end, ERA), "returned [true|false|true|false]")
end)

test("locale numbers: complete strings and style boundaries", function()
    T.eq(ok(9, function(ctx)
        local i, n = C_Intl, Enum.NumberStyle
        local text = i.FormatNumber(-1234567.125, n.Decimal)
        local a = J(text, i.ParseNumber(text, n.Decimal), i.FormatNumber(1201, n.Integer),
            i.FormatNumber(.25, n.Percent), i.ParseNumber("25%", n.Percent))
        local b = J(select("#", i.ParseNumber("1,00", n.Decimal)), select("#", i.ParseNumber("10x", n.Integer)),
            select("#", i.FormatNumber(3, n.Currency)), select("#", i.ParseNumber("$3", n.Currency)))
        ctx.state({locale={active="deDE"}})
        return J(a, b, i.FormatNumber(1245.25, n.Decimal), i.ParseNumber("1.245,25", n.Decimal),
            i.FormatNumber(.35, n.Percent), i.ParseNumber("35 %", n.Percent))
    end, FOREVER), "returned [-1,234,567.125|-1234567.125|1,201|25%|0.25|0|0|0|0|1.245,25|1245.25|35 %|0.35]")
end)

test("locale numbers: independent currency and plural contexts", function()
    T.eq(ok(9, function(ctx)
        local i, p = C_Intl, Enum.PluralType
        local c = i.CreateLocaleContext("de_DE")
        local text = c:FormatCurrency(-1500.75, "EUR")
        local row = c:ParseCurrency(text)
        local a = J(type(c), text, row.amount, row.currencyCode, c:GetLocale(), c:SetLocale("fr_FR"),
            c:SelectPlural(0,p.Cardinal), c:FormatCurrency(1234.5, "EUR"), i.GetCurrentLocale())
        return J(a, i.GetCurrencyFractionDigits("JPY"), i.FormatCurrency(1000,"USD"),
            i.ParseCurrency("$3.00").amount, i.SelectPlural(-1,p.Cardinal), i.SelectPlural(1.2,p.Cardinal),
            i.SelectPlural(11,p.Ordinal), i.SelectPlural(22,p.Ordinal), i.SelectPlural(103,p.Ordinal))
    end, FOREVER), "returned [userdata|-1.500,75 €|-1500.75|EUR|de_DE|true|one|1 234,50 €|en_US|0|$1,000.00|3|one|other|other|two|few]")
end)

test("locale numbers: context text methods and unknown locales do not borrow active number rules", function()
    T.eq(ok(9, function(ctx)
        local c = C_Intl.CreateLocaleContext("en_US")
        local word = c:ToUpper("café")
        ctx.state({locale={active="deDE"}})
        local en = c:FormatNumber(1000, Enum.NumberStyle.Decimal)
        c:SetLocale("ja_JP")
        return J(word, en, c:Length("café"), c:FoldCase("A"), select("#", c:FormatNumber(1, Enum.NumberStyle.Decimal)))
    end, FOREVER), "returned [CAFÉ|1,000|4|a|0]")
end)

test("locale fixture: declensions select by gender, name part and one-based page", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ locale = { declensions = {
                { name = "Vale", gender = 1, sets = { { "A", "B", "C" }, { "D", "E", "F" } } },
                { name = "Vale", gender = 0, sets = { { "G" } } },
                { name = "Vale", gender = 1, part = 1, sets = { { "Surname" } } },
            } } })
            if Enum.NamePartType then
                local part = Enum.NamePartType.Surname
                assert(GetNumDeclensionSets("Vale", 1, part) == 1 and DeclineName("Vale", 1, 1, part) == "Surname")
            end
            return J(GetNumDeclensionSets("Vale", 1), J(DeclineName("Vale", 1, 2)), DeclineName("Vale", 0, 1),
                select("#", DeclineName("Vale", 1, 0)), GetNumDeclensionSets("Vale"), GetNumDeclensionSets("Other", 1))
        end, client), "returned [2|D|E|F|G|0|0|0]")
    end
end)

test("locale fixture: localized class names preserve census and return independent maps", function()
    T.eq(ok(9, function(ctx)
        local original = LOCALIZED_CLASS_NAMES_MALE.WARRIOR
        ctx.state({ locale = { classes = { male = { WARRIOR = "Guerrier" }, female = { WARRIOR = "Guerrière" } } } })
        LocalizedClassList().WARRIOR = "Changed"
        local result = J(LocalizedClassList().WARRIOR, LocalizedClassList(true).WARRIOR)
        ctx.state({ locale = false })
        return J(result, LocalizedClassList().WARRIOR == original, LocalizedClassList() ~= LOCALIZED_CLASS_NAMES_MALE)
    end, FOREVER), "returned [Guerrier|Guerrière|true|true]")
end)

test("locale fixture: normalization distinguishes composition and compatibility", function()
    T.eq(ok(9, function()
        local i, f = C_Intl, Enum.NormalizationForm
        local decomposed = "Cafe" .. string.char(204, 129)
        return J(i.IsNormalized("Cafe", f.Nfd), i.IsNormalized("Café", f.Nfc), i.IsNormalized("Café", f.Nfd),
            i.IsNormalized(decomposed, f.Nfc), i.Normalize(decomposed, f.Nfc), i.Normalize("Café", f.Nfd) == decomposed,
            i.IsNormalized("ﬁ", f.Nfc), i.IsNormalized("ﬁ", f.Nfkc), i.Normalize("ﬁ", f.Nfkd))
    end, FOREVER), "returned [true|true|false|false|Café|true|true|false|fi]")
end)

test("locale fixture: Intl length counts supported character breaks", function()
    T.eq(ok(9, function()
        local length = C_Intl.Length
        return J(length(""), length("Café"), length("Cafe" .. string.char(204, 129)), length("a\r\nb"),
            length("👩‍👩‍👦") == nil, length(string.char(255)) == nil)
    end, FOREVER), "returned [0|4|4|3|true|true]")
end)

test("locale fixture: Intl case transforms preserve locale-independent folding", function()
    T.eq(ok(9, function(ctx)
        local i = C_Intl
        local mapped = J(i.ToLower("CAFÉ"), i.ToUpper("Straße"), i.FoldCase("STRAẞE"), i.ToTitle("hELLO wORLD"),
            i.ToTitle("mixed-case") == nil, i.ToLower("Σ") == nil)
        ctx.state({ locale = { intl = "tr_TR" } })
        return J(mapped, i.ToLower("I") == nil, i.ToUpper("i") == nil, i.ToTitle("istanbul") == nil, i.FoldCase("I"))
    end, FOREVER), "returned [café|STRASSE|strasse|Hello World|true|true|true|true|true|i]")
end)

test("locale fixture: Intl search returns one-based nonoverlapping byte offsets", function()
    T.eq(ok(9, function(ctx)
        local find, s = C_Intl.FindStringMatches, Enum.CollationStrength
        local hits = find("aAaAa", "aa", s.Primary)
        hits[1] = 9
        local result = J(J(unpack(find("aAaAa", "aa", s.Primary))), J(unpack(find("xAaAAa", "Aa", s.Tertiary))),
            #find("abc", "z", s.Secondary), find("abc", "", s.Identical) == nil, find("á", "a", s.Primary) == nil)
        ctx.state({ locale = { intl = "tr_TR" } })
        return J(result, find("I", "i", s.Primary) == nil)
    end, FOREVER), "returned [1|3|2|5|0|true|true|true]")
end)

test("locale fixture: collation compares whole base words before accent and case", function()
    T.eq(ok(9, function()
        local cmp, s = C_Intl.CompareStrings, Enum.CollationStrength
        return J(cmp("café", "CAFE", s.Primary), cmp("cafe", "CAFÉ", s.Secondary), cmp("a", "A", s.Secondary),
            cmp("a", "A", s.Tertiary), cmp("aZ", "Ab", s.Tertiary), cmp("a-b", "ab", s.Quaternary) ~= 0,
            cmp("é", "e" .. string.char(204, 129), s.Identical))
    end, FOREVER), "returned [0|-1|0|-1|1|true|0]")
end)

test("locale fixture: supplied transforms and collation override built-in subsets and reset", function()
    T.eq(ok(9, function(ctx)
        local i, f, s = C_Intl, Enum.NormalizationForm, Enum.CollationStrength
        ctx.state({ locale = { normalization = { [f.Nfc] = { ["界"] = "界" } },
            comparisons = { [s.Primary] = { ["ä"] = { z = 1 } } },
            transliterations = { ["Any-Latin"] = { ["界"] = "jiè" } } } })
        local result = J(i.IsNormalized("界", f.Nfc), i.CompareStrings("z", "ä", s.Primary), i.Transliterate("界", "Any-Latin"),
            i.Transliterate("Ångström", "Latin-ASCII"), i.Transliterate("abc", "Unknown") == nil)
        ctx.state({ locale = false })
        return J(result, i.CompareStrings("z", "ä", s.Primary), i.Transliterate("界", "Any-Latin") == nil)
    end, FOREVER), "returned [true|-1|jiè|Angstrom|true|1|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("auction name parsing: " .. toc .. " removes case and Latin accents", function()
        T.eq(ok(9, function()
            return J(CaseAccentInsensitiveParse("ÉcOle"), CaseAccentInsensitiveParse("ÉCOLE"),
                CaseAccentInsensitiveParse("«Ångström»"), CaseAccentInsensitiveParse(""))
        end, toc), 'returned [ecole|ecole|"angstrom"|]')
    end)
end

test("locale boundary and character properties preserve UTF-8 byte positions", function()
    T.eq(ok(9, function()
        local i, b = C_Intl, Enum.BreakType
        local c = i.CreateLocaleContext("de_DE")
        local letter = i.GetCharacterProperties("é9")
        local digit = i.GetCharacterProperties("9é")
        return J(table.concat(i.FindBreaks("Aé\r\n", b.Character), ","),
            table.concat(c:FindBreaks("a b", b.Word), ","), table.concat(c:FindBreaks("", b.Character), ","),
            letter.codePoint, letter.isAlphabetic, letter.generalCategory, letter.scriptCode, letter.blockCode,
            digit.isDigit, digit.isWhitespace, i.GetCharacterProperties(" ").isWhitespace)
    end, FOREVER), "returned [1,2,5,7|1,2,3,4|1|233|true|Ll|Latn|Latin_1_Sup|true|false|true]")
end)

test("locale metadata uses context currency names, display language and subtags", function()
    T.eq(ok(9, function()
        local i, n, t = C_Intl, Enum.CurrencyNameStyle, Enum.LocaleTransform
        local c = i.CreateLocaleContext("de_DE")
        return J(i.GetCurrencyName("USD", n.Long), c:GetCurrencyName("USD", n.Long),
            c:GetCurrencyName("JPY", n.NarrowSymbol), c:GetCurrencyName("ZZZ", n.Symbol),
            i.GetDisplayName("de_DE"), c:GetDisplayName("en_US"),
            c:TransformLocale(t.AddLikelySubtags), c:TransformLocale(t.RemoveLikelySubtags),
            c:TransformLocale(t.Region), c:TransformLocale(t.ParentLocale))
    end, FOREVER), "returned [US Dollar|US-Dollar|¥|ZZZ|Englisch (Vereinigte Staaten)|German (Germany)|de_Latn_DE|de|DE|de]")
end)

test("locale short UTC date and time formatting respects the locale context", function()
    T.eq(ok(9, function()
        local i, s = C_Intl, Enum.DateTimeStyle
        local c = i.CreateLocaleContext("fr_FR")
        return J(i.FormatDate(0, s.Short, "UTC"), c:FormatTime(-60, s.Short, "UTC"),
            c:FormatDateTime(0, s.Short, s.Short, "UTC"), c:FormatDateTime(0, s.None, s.Short, "UTC"),
            c:FormatDate(0, s.Full, "Unknown") == nil)
    end, FOREVER), "returned [1/1/70|23:59|01/01/1970 00:00|00:00|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("social census: " .. toc .. " cache loads once and changes persist only through setters", function()
        T.eq(ok(9, function(ctx)
            local a = C_RecentAllies
            ctx.state({ account = { allies = { enabled = true, ready = false, pinExpirationDate = 999,
                rows = { { characterData = { guid = "G", fullName = "One-East" }, stateData = {}, interactionData = {} } } } } })
            local got = watch("RECENT_ALLIES_DATA_READY", "RECENT_ALLY_DATA_UPDATED")
            local off = J(a.IsSystemSupported(), a.IsSystemEnabled(), a.IsRecentAllyDataReady(), #a.GetRecentAllies())
            a.TryRequestRecentAlliesData()
            a.TryRequestRecentAlliesData()
            a.GetRecentAllies()[1].characterData.guid = "Edit"
            a.SetRecentAllyNote("G", "Hello")
            a.SetRecentAllyPinned("G", true)
            a.SetRecentAllyPinned("G", true)
            local row = a.GetRecentAllyByFullName("one-east")
            local on = J(a.IsRecentAllyByGUID("G"), a.IsRecentAllyByFullName("One-East"), a.IsRecentAllyPinned("G"),
                row.interactionData.note, row.stateData.pinExpirationDate, a.GetRecentAllyByGUID("Edit"))
            a.SetRecentAllyPinned("G", false)
            ctx.advance(0)
            return J(off, on, a.IsRecentAllyPinned("G"), #got, got[2])
        end, toc), "returned [true|true|false|0|true|true|true|Hello|999|nil|false|4|RECENT_ALLY_DATA_UPDATED|G]")
    end)

    test("social census: " .. toc .. " disabled services decline requests and protect snapshots", function()
        T.eq(ok(9, function(ctx)
            local a, r = C_RecentAllies, C_RecruitAFriend
            ctx.state({ account = { allies = { supported = false, enabled = true }, raf = { enabled = true, supported = false } } })
            a.TryRequestRecentAlliesData()
            return J(a.IsSystemEnabled(), a.IsRecentAllyDataReady(), a.CanSetRecentAllyNote("none"), #r.GetRAFInfo().recruits,
                r.RequestUpdatedRecruitmentInfo(), r.GenerateRecruitmentLink(), r.ClaimNextReward(), r.RemoveRAFRecruit("none"))
        end, toc), "returned [false|false|false|0|false|false|false|false]")
    end)

    test("social census: " .. toc .. " activity and reward claims are scoped and single use", function()
        T.eq(ok(9, function(ctx)
            local r = C_RecruitAFriend
            ctx.state({ account = { raf = { enabled = true, recruiting = true, system = { maxRecruits = 5 },
                link = { recruitmentCode = "abc" }, requirements = { A = { [4] = { "Win" } } },
                info = { recruits = { { wowAccountGUID = "G", acceptanceID = "A", versionRecruited = 2,
                        activities = { { activityID = 4, state = 1 } } } },
                    versions = { { rafVersion = 2, numRecruits = 1, numAffordableRewards = 1,
                        monthCount = { availableMonths = 3, spentMonths = 0 }, rewards = { { rewardID = 1, canClaim = true, monthCost = 2 } } } } } } } })
            local first = J(r.IsRecruitingEnabled(), r.GetRAFSystemInfo().maxRecruits, r.GenerateRecruitmentLink(),
                r.GetRAFInfo().recruitmentInfo.recruitmentCode, r.GetRecruitActivityRequirementsText(4, "A")[1],
                r.ClaimActivityReward(4, "B"), r.ClaimActivityReward(4, "A"), r.ClaimActivityReward(4, "A"),
                r.ClaimNextReward(3), r.ClaimNextReward(2), r.ClaimNextReward(2))
            local info = r.GetRAFInfo()
            info.versions[1].numRecruits = 8
            return J(first, info.recruits[1].activities[1].state, info.versions[1].monthCount.availableMonths,
                info.versions[1].rewards[1].claimed, r.RemoveRAFRecruit("G"), r.RemoveRAFRecruit("G"),
                r.GetRAFInfo().versions[1].numRecruits, #r.GetRAFInfo().recruits)
        end, toc), "returned [true|5|true|abc|Win|false|true|false|false|true|false|2|1|true|true|false|0|0]")
    end)

    test("social census: " .. toc .. " summon result shape and cooldown", function()
        T.eq(ok(9, function(ctx)
            local r = C_RecruitAFriend
            ctx.state({ account = { raf = { enabled = true, linked = { G = true }, summonDuration = 10 } } })
            local first = J(r.IsRecruitAFriendLinked("G"), r.CanSummonFriend("G"))
            r.SummonFriend("G", "One")
            local _, duration, enabled = r.GetSummonFriendCooldown()
            local pending = J(duration, enabled, r.CanSummonFriend("G"))
            ctx.advance(11)
            return J(first, pending, r.CanSummonFriend("G"))
        end, toc), toc == ERA and "returned [true|true|10|true|false|true]" or "returned [true|true|0|10|true|false|6|true|0]")
    end)
end

test("social census: Forever combines status, category and literal name filters", function()
    T.eq(ok(9, function(ctx)
        local a = C_RecentAllies
        ctx.state({ account = { allies = { enabled = true, filters = { [2] = true }, categories = { G = { [2] = true } },
            rows = { { characterData = { guid = "G", fullName = "One-East" }, stateData = { isOnline = true, isAFK = true } },
                { characterData = { guid = "H", fullName = "Two-East" }, stateData = { isOnline = false } } } } } })
        local rows = a.SearchRecentAllies({ isAFK = true, searchText = "ONE-", interactionCategoryFilters = { 2 } })
        return J(a.IsInteractionCategoryFilterSupportedForCurrentGameType(2), #rows, rows[1].characterData.guid,
            #a.SearchRecentAllies({}), #a.SearchRecentAllies({ isOnline = true }), #a.SearchRecentAllies({ isOffline = true }))
    end, FOREVER), "returned [true|1|G|2|0|1]")
end)

test("gameplay fixture: account ownership, recent allies and connected realm snapshots", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ account = { heirlooms = { [37] = true }, recentAllies = { ["Player-0-7"] = true }, realms = { "East", "West" } } })
            GetAutoCompleteRealms()[1] = "Changed"
            local before = J(C_Heirloom.PlayerHasHeirloom(37), C_Heirloom.PlayerHasHeirloom(38),
                C_RecentAllies.IsRecentAllyByGUID("Player-0-7"), C_RecentAllies.IsRecentAllyByGUID("Player-0-8"), C_AutoComplete.GetAutoCompleteRealms()[1])
            ctx.state({ account = false })
            return J(before, #GetAutoCompleteRealms(), C_Heirloom.PlayerHasHeirloom(37))
        end, client), "returned [true|false|true|false|East|0|false]")
    end
end)

test("gameplay fixture: play preferences, allied race data and location privacy", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ account = { allowRecentAlliesSeeLocation = true, alliedRaces = { [21] = { maleName = "Scout", achievementIds = { 8 } } },
            preferredPlay = { loaded = true, preferredLocaleID = 7, preferredDatacenterLocalityID = 5, lastPreferredLocaleChangeDate = 10,
                lastPreferredDatacenterLocalityChangeDate = 20, changeCooldownDays = 3, canChangeLocale = true } } })
        local before = GetAllowRecentAlliesSeeLocation()
        SetAllowRecentAlliesSeeLocation(false)
        C_AlliedRaces.GetRaceInfoByID(21).achievementIds[1] = 0
        local race = C_AlliedRaces.GetRaceInfoByID(21)
        return J(before, GetAllowRecentAlliesSeeLocation(), race.raceID, race.achievementIds[1], C_AlliedRaces.GetRaceInfoByID(22) == nil,
            J(C_AccountServices.GetPreferredPlaySettingsFeatures()), C_AccountServices.GetPreferredPlaySettings())
    end, FOREVER), "returned [true|false|21|8|true|true|false|true|7|5|10|20|3]")
end)

test("gameplay fixture: petition capacity, authorship and quest progress text", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local p = { petitionType = "guild", title = "Order", bodyText = "Join", maxSignatures = 2, originatorName = "Founder",
                minSignatures = 1, signatures = { "One" } }
            ctx.state({ petition = p })
            ctx.character({ questgiver = { current = { description = "Start", progressText = "Ready?", rewardText = "Done" } } })
            local result = J(GetProgressText(), CanSignPetition(), GetPetitionInfo())
            p.isOriginator = true
            ctx.state({ petition = p })
            local own = CanSignPetition()
            p.isOriginator, p.signatures[2] = false, "Two"
            ctx.state({ petition = p })
            return J(result, own, CanSignPetition())
        end, client), "returned [Ready?|true|guild|Order|Join|2|Founder|false|1|false|false]")
    end
end)

test("gameplay fixture: guild petition signing, renaming and closing", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local p = { petitionType = "guild", title = "Order", maxSignatures = 3, signatures = { "First" } }
            ctx.state({ petition = p })
            RenamePetition("Other")
            SignPetition()
            SignPetition()
            local member = J(select(2, GetPetitionInfo()), GetNumPetitionNames(), GetPetitionNameInfo(1),
                GetPetitionNameInfo(2) == UnitName("player"), CanSignPetition())
            p.isOriginator = true
            ctx.state({ petition = p })
            RenamePetition("New Order")
            RenamePetition("   ")
            SignPetition()
            local owner = J(select(2, GetPetitionInfo()), GetNumPetitionNames())
            ClosePetition()
            SignPetition()
            RenamePetition("Closed")
            ClosePetition()
            return J(member, owner, GetPetitionInfo() == nil, GetNumPetitionNames(), CanSignPetition())
        end, client), "returned [Order|2|First|true|false|New Order|1|true|0|false]")
    end
end)

test("gameplay fixture: guild petition signing checks existing names, identity and guild", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local function attempt(names)
                ctx.state({ petition = { petitionType = "guild", maxSignatures = 3, signatures = names } })
                local allowed = CanSignPetition()
                SignPetition()
                return J(allowed, GetNumPetitionNames())
            end
            local duplicate = attempt({ (UnitName("player")) })
            local original = UnitName
            UnitName = function() return nil end
            local unknown = attempt()
            UnitName = original
            ctx.character({ guild = { name = "Tree" } })
            return J(duplicate, unknown, attempt())
        end, client), "returned [false|1|false|0|false|0]")
    end
end)

test("gameplay fixture: follow rejects distant targets and resolves exact party names", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Far", player = true, distance = 40, modelReady = false },
                group = { type = "party", members = { { name = "Near", realm = "East" } } } })
            local got = watch("AUTOFOLLOW_BEGIN", "AUTOFOLLOW_END")
            FollowUnit("target")
            FollowUnit("Ne", true)
            FollowUnit("Near-East", true)
            FollowUnit("party1")
            return J(IsUnitModelReadyForUI("target"), IsUnitModelReadyForUI("party1"), IsUnitModelReadyForUI("focus"), #got, got[1])
        end, client), "returned [false|true|false|1|AUTOFOLLOW_BEGIN|Near]")
    end
end)

test("gameplay fixture: binder commits one pending destination", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { bindLocation = "Old", pendingBindLocation = "Inn" } })
        local got = watch("HEARTHSTONE_BOUND")
        local old = GetBindLocation()
        ConfirmBinder()
        ConfirmBinder()
        return J(old, GetBindLocation(), #got)
    end, ERA), "returned [Old|Inn|1]")
end)

test("gameplay fixture: trade enchant targets only the recipient nontraded slot", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ trade = { targetItems = { [1] = { id = 12 }, [7] = { id = 11, name = "Ring", link = "item:11" } } },
                spellbook = { tabs = { { spells = { { id = 95, name = "Glow", tradeEnchant = true } } } } } })
            local got = watch("TRADE_TARGET_ITEM_CHANGED")
            local state = watch("CURRENT_SPELL_CAST_CHANGED")
            CastSpellByID(95)
            ClickTargetTradeButton(1)
            local pending = SpellIsTargeting()
            ClickTargetTradeButton(7)
            ClickTargetTradeButton(7)
            T.same(state, { "CURRENT_SPELL_CAST_CHANGED|false", "CURRENT_SPELL_CAST_CHANGED|false" })
            local name, _, _, _, _, enchant, id = GetTradeTargetItemInfo(7)
            return J(pending, SpellIsTargeting(), #got, got[1], name, enchant, id, GetTradeTargetItemLink(7))
        end, client), "returned [true|false|1|TRADE_TARGET_ITEM_CHANGED|7|Ring|Glow|11|item:11]")
    end
end)

test("gameplay fixture: arena dampening and wargame state follow match replacement", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ pvp = { match = { kind = "arena", state = 3, wargame = true, dampeningPercent = 17 } } })
            local active = J(IsWargame(), C_Commentator.GetDampeningPercent())
            ctx.character({ pvp = false })
            return J(active, IsWargame(), C_Commentator.GetDampeningPercent())
        end, client), "returned [true|17|false|0]")
    end
end)

test("gameplay fixture: specialization, player power, loose target and closed keystone frame", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ talents = { system = 1, selectionEnabled = { [1] = true, [2] = false } },
            player = { collapsingStarCost = 42 }, target = { name = "Unit", loose = true } })
        ctx.state({ keystone = { level = 5, mapID = 3 }, challenge = { maps = {}, affixes = {} } })
        local c = C_ChallengeMode
        c.SlotKeystone()
        c.CloseKeystoneFrame()
        local slotted = c.HasSlottedKeystone()
        c.ClearKeystone()
        c.SlotKeystone()
        return J(GetSpecializationSystem(), C_SpecializationInfo.IsSpecSelectionEnabled(1), C_SpecializationInfo.IsSpecSelectionEnabled(2),
            GetCollapsingStarCost(), IsTargetLoose(), slotted, c.HasSlottedKeystone())
    end, FOREVER), "returned [1|true|false|42|true|true|false]")
    T.eq(ok(9, function(ctx)
        ctx.character({ talents = { tabs = { { name = "Arms" } } } })
        return GetSpecializationSystem()
    end, ERA), "returned [0]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("battlefield catalog: " .. toc .. " eligibility, duplicate requests and full queues preserve occupied slots", function()
        T.eq(ok(9, function(ctx)
            local p = C_PvP
            ctx.character({ pvp = { queueLimit = 3, queues = { [2] = { status = "queued", mapName = "Keep" } },
                battlegrounds = { { battlegroundID = 90, name = "Blocked", canEnter = false },
                    { battlegroundID = 91, name = "First", canEnter = true, estimatedWaitMS = 5400, isRandom = true },
                    { battlegroundID = 92, name = "Last", canEnter = true }, { battlegroundID = 93, name = "Extra", canEnter = true } } } })
            local info = p.GetRandomBGInfo()
            p.JoinBattlefield(90); p.JoinBattlefield(91); p.JoinBattlefield(91)
            ctx.advance(1)
            p.JoinBattlefield(92); p.JoinBattlefield(93)
            return J(info.bgID, info.bgIndex, info.canQueue, select(2, GetBattlefieldStatus(1)), select(2, GetBattlefieldStatus(2)),
                select(2, GetBattlefieldStatus(3)), GetBattlefieldTimeWaited(1), GetBattlefieldTimeWaited(3), GetBattlefieldEstimatedWaitTime(1))
        end, toc), "returned [91|2|true|First|Keep|Last|1000|0|5400]")
    end)
    test("battlefield catalog: " .. toc .. " map-specific vehicles, crowd control, flags and reward copies", function()
        T.eq(ok(9, function(ctx)
            local p = C_PvP
            ctx.character({ pvp = { vehicles = { [41] = { { x = .5, name = "Cart" } } }, outdoorWait = { [41] = 12 },
                arena = { { crowdControl = { spellID = 44, startTime = 1000, duration = 7500 } } },
                rewards = { arena = { [2] = { honor = 12, experience = 9, itemRewards = { { id = 88 } } } } } } })
            p.GetBattlefieldVehicles(41)[1].name = "copy"
            local honor, xp, items = p.GetArenaRewards(2)
            items[1].id = 2
            p.SetPVP(true)
            local flags = J(UnitIsPVP("player"), GetPVPDesired())
            p.TogglePVP()
            return J(p.GetBattlefieldVehicleInfo(1, 41).name, #p.GetBattlefieldVehicles(42), p.GetOutdoorPvPWaitTime(41),
                p.GetArenaCrowdControlDuration("arena1"):GetTotalDuration(), honor, xp, select(3, p.GetArenaRewards(2))[1].id,
                flags, GetPVPDesired(), UnitIsPVP("player"))
        end, toc), "returned [Cart|0|12|7.5|12|9|88|true|true|false|false]")
    end)
end

test("battlefield catalog: Era lock list stores at most two map IDs and selection is separate", function()
    T.eq(ok(9, function(ctx)
        local p = C_PvP
        ctx.character({ pvp = { battlegrounds = { { mapID = 9, name = "Nine", isHoliday = true, battlegroundID = 4 } },
            worldAreas = { { name = "Lake", wait = 14 } }, rewards = { holidayBGLoss = { honor = 17 } } } })
        p.SetSelectedBattlefieldByIndex(3)
        p.SetLocklistMap(9); p.SetLocklistMap(9); p.SetLocklistMap(10); p.SetLocklistMap(11)
        local before = J(p.GetLocklistMapName(1), p.GetLocklistMap(2))
        p.ClearLocklistMap(9)
        return J(before, p.GetLocklistMap(1), p.GetSelectedBattlefieldIndex(), p.GetHolidayBGInfo().bgID,
            p.GetHolidayBGLossRewards(), p.GetWorldPVPAreaInfo(1).name, p.GetWorldPvPWaitTime(1))
    end, ERA), "returned [Nine|10|10|3|4|17|Lake|14]")
end)

test("battlefield catalog: Forever match queries distinguish preparation, in-progress and finished data", function()
    T.eq(ok(9, function(ctx)
        local p = C_PvP
        ctx.character({ pvp = { match = { state = 2, kind = "arena", rated = true, bracket = 3, registered = true,
            columns = { { pvpStatID = 7, name = "Flags" } }, deserterPenalty = { personalRatingChange = -5 } } } })
        local before = J(p.IsPVPMap(), p.IsBattleground(), p.IsRatedArena(), p.IsActiveMatchRegistered(), p.HasMatchStarted(),
            p.GetActiveMatchBracket(), p.GetMatchPVPStatColumn(7).name, p.GetPVPActiveRatedMatchDeserterPenalty().personalRatingChange)
        ctx.character({ pvp = { match = { state = 3, kind = "battleground", mapID = 55, displayDeaths = false },
            flags = { [55] = { { x = .25, y = .5, texture = 12 } } } } })
        local during = J(p.IsBattleground(), p.HasMatchStarted(), p.CanDisplayDeaths(), p.GetBattlefieldFlagPosition(1, 55))
        ctx.character({ pvp = false })
        return J(before, during, p.HasMatchStarted(), p.IsPVPMap())
    end, FOREVER), "returned [true|false|true|true|false|3|Flags|-5|true|true|false|0.25|0.5|12|false|false]")
end)

test("battlefield catalog: Forever training, rewards, tiers and eligibility share the same snapshot", function()
    T.eq(ok(9, function(ctx)
        local p = C_PvP
        ctx.character({ player = { level = 20 }, pvp = { talentLevel = 15, ratedAllowed = false, ratedReason = "Level", trainingEnabled = true,
            battlegrounds = { { name = "Lesson", isTrainingGround = true, lfgDungeonID = 31, canEnter = true, minLevel = 20, assignedSpecID = 3 } },
            tiers = { [45] = { pvpTierEnum = 7, bracket = 2, name = "Gold" } }, season = { tierID = 45, nextTierID = 50 },
            honor = { rewards = { [8] = { id = 2 }, [20] = { id = 3 } } }, rewards = { arenaSkirmish = { wonToday = true } } } })
        p.JoinTrainingGround(31)
        return J(p.IsTrainingGroundsBG(31), p.IsTrainingGroundsArena(31), #p.GetLevelUpBattlegrounds(20), p.GetAssignedSpecForBattlefieldQueue(1),
            p.ArePvpTalentsUnlocked(), J(p.CanPlayerUseRatedPVPUI()), p.GetPvpTierID(7, 2), p.GetPvpTierInfo(45).name,
            p.GetNextHonorLevelForReward(8), p.HasArenaSkirmishWinToday(), p.GetSeasonBestInfo())
    end, FOREVER), "returned [true|false|1|3|true|false|Level|45|Gold|20|true|45|50]")
end)

test("battlefield catalog: Forever war mode obeys zone permissions without changing active world state", function()
    T.eq(ok(9, function(ctx)
        local p = C_PvP
        ctx.state({ warMode = false, zonePvP = { canEnable = true, canDisable = false, defaultBonus = 8 } })
        p.SetWarModeDesired(true); p.ToggleWarMode()
        local first = J(p.IsWarModeDesired(), p.IsWarModeActive(), p.GetWarModeRewardBonusDefault())
        ctx.state({ zonePvP = { canDisable = true, warModeActive = true } })
        p.ToggleWarMode()
        return J(first, p.IsWarModeDesired(), p.IsWarModeActive())
    end, FOREVER), "returned [true|false|8|false|true]")
end)

test("PvP fixture: battlefield catalog, sparse queue slots and world PvP stay separate", function()
    local function run(ctx)
        ctx.character({ pvp = { queueLimit = 5, battlegrounds = {
            { name = "Gulch", canEnter = false, isHoliday = true, battlegroundID = 7, mapID = 42, maxPlayers = 10, gameType = "CTF", icon = 99 },
            { name = "Basin", canEnter = true, battlegroundID = 8 } },
            queues = { [4] = { status = "confirm", portSeconds = 4 } } }, player = { worldPVP = true } })
        ctx.advance(1)
        local a = J(GetMaxBattlefieldID(), GetBattlefieldStatus(1), GetBattlefieldStatus(4), GetBattlefieldPortExpiration(4),
            IsInActiveWorldPVP(), IsInActiveWorldPVP("target"))
        if C_PvP.GetBattlegroundInfo then
            local info = C_PvP.GetBattlegroundInfo(1)
            info.name = "Changed"
            return J(a, GetNumBattlegroundTypes(), C_PvP.GetBattlegroundInfo(1).name, info.canEnter, info.isHoliday, info.mapID, C_PvP.GetBattlegroundInfo(3) == nil)
        end
        local name, enter, holiday, random, id, _, map, max, game, icon = GetBattlegroundInfo(1)
        return J(a, name, enter, holiday, random, id, map, max, game, icon, GetBattlegroundInfo(3) == nil)
    end
    T.eq(ok(9, run, ERA), "returned [5|none|confirm|3|true|false|Gulch|false|true|false|7|42|10|CTF|99|true]")
    T.eq(ok(9, run, FOREVER), "returned [5|none|confirm|3|true|false|2|Gulch|false|true|42|true]")
end)

test("PvP fixture: bracket history, weekly honor and rank or level rewards", function()
    local function run(ctx)
        ctx.character({ pvp = { ratings = { [2] = { personalRating = 1200, seasonPlayed = 9, seasonWon = 6, ranking = 22, teamSize = 3,
                roundsSeasonPlayed = 16, roundsWeeklyWon = 4 } },
            honor = { thisWeek = { honorableKills = 18, contribution = 250 }, lifetime = { honorableKills = 111, dishonorableKills = 2, highestRank = 7 },
                ranks = { [7] = { name = "Scout", number = 1 } }, rewards = { [6] = { honorLevelName = "Six", badgeFileDataID = 222 } } } } })
        local rating, _, _, played, won, _, _, _, _, _, ranking, extra, _, _, rounds = GetPersonalRatedInfo(2)
        local a = J(rating, played, won, ranking, extra, GetPersonalRatedInfo(9) == nil)
        if C_PvP.GetHonorRewardInfo then
            local reward = C_PvP.GetHonorRewardInfo(6)
            reward.badgeFileDataID = 0
            return J(a, rounds, C_PvP.GetHonorRewardInfo(6).badgeFileDataID, C_PvP.GetHonorRewardInfo(7) == nil)
        end
        local hk, dk, rank = GetPVPLifetimeStats()
        return J(a, J(GetPVPThisWeekStats()), hk, dk, J(GetPVPRankInfo(rank)), GetPVPRankInfo(0) == nil)
    end
    T.eq(ok(9, run, ERA), "returned [1200|9|6|22|3|true|18|250|111|2|Scout|1|true]")
    T.eq(ok(9, run, FOREVER), "returned [1200|9|6|22|16|true|4|222|true]")
end)

test("PvP fixture: reject malformed inspect periods and rank progress", function()
    for _, fixture in ipairs({ { inspect = true }, { inspect = { lifetime = 4 } },
        { inspect = { progress = 1.01 } }, { honor = { progress = -1 } } }) do
        charError({ pvp = fixture }, "pvp.")
    end
end)

test("PvP fixture: Era inspect honor and rank progress use separate player and inspect data", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ pvp = { honor = { progress = 0.25 }, inspect = {
            session = { honorableKills = 1, dishonorableKills = 2 },
            yesterday = { honorableKills = 3, contribution = 4 },
            thisWeek = { honorableKills = 5, contribution = 6 },
            lastWeek = { honorableKills = 7, contribution = 8, standing = 9 },
            lifetime = { honorableKills = 10, dishonorableKills = 11, highestRank = 12 },
            progress = 0.75,
        } } })
        return J(J(GetInspectHonorData()), GetPVPRankProgress(), GetInspectPVPRankProgress())
    end, ERA), "returned [1|2|3|4|5|6|7|8|9|10|11|12|0.25|0.75]")
end)

test("PvP fixture: Era inspect honor requests publish once for the current unit", function()
    withRealData()
    T.eq(ok(9, function(ctx)
        local got = watch("INSPECT_HONOR_UPDATE")
        ctx.character({ target = { name = "Scout", player = true, guid = "Player-1-4" },
            pvp = { inspect = { session = { honorableKills = 7 } } } })
        local idle = HasInspectHonorData()
        RequestInspectHonorData()
        ctx.advance(0)
        assert(#got == 0)
        NotifyInspect("target")
        RequestInspectHonorData()
        local pending = HasInspectHonorData()
        ClearInspectPlayer()
        ctx.advance(0)
        assert(#got == 0)
        NotifyInspect("target")
        RequestInspectHonorData()
        ctx.character({ target = { name = "Peer", player = true, guid = "Player-1-5" } })
        ctx.advance(0)
        assert(#got == 0)
        NotifyInspect("target")
        RequestInspectHonorData()
        RequestInspectHonorData()
        ctx.advance(0)
        local ready = HasInspectHonorData()
        RequestInspectHonorData()
        ctx.advance(0)
        local kills = GetInspectHonorData()
        ClearInspectPlayer()
        return J(idle, pending, ready, kills, HasInspectHonorData(), table.concat(got, ","))
    end, ERA), "returned [false|false|true|7|false|INSPECT_HONOR_UPDATE]")
end)

test("PvP fixture: Forever inspect honor reports the Camelot honor fields", function()
    T.eq(ok(9, function(ctx)
        local idle = J(GetInspectHonorData())
        ctx.character({ pvp = { inspect = {
            session = { honorableKills = 1, contribution = 2 },
            yesterday = { honorableKills = 3, contribution = 4 },
            lifetime = { honorableKills = 5, highestRank = 6 },
            honorLevel = 7, honorCurrent = 8, honorNextLevel = 9,
        } } })
        return J(idle, J(GetInspectHonorData()))
    end, FOREVER), "returned [0|0|0|0|0|0|1|2|3|4|5|6|7|8|9]")
end)

test("PvP fixture: crowd-control requests notify only known opponents with the client payload", function()
    local function run(ctx)
        ctx.character({ pvp = { arena = { { crowdControl = { spellID = 77, itemID = 22 } } } } })
        local got = watch("ARENA_CROWD_CONTROL_SPELL_UPDATE")
        C_PvP.RequestCrowdControlSpell("arena2")
        C_PvP.RequestCrowdControlSpell("arena1")
        ctx.advance(0)
        return J(#got, got[1])
    end
    T.eq(ok(9, run, ERA), "returned [1|ARENA_CROWD_CONTROL_SPELL_UPDATE|arena1|77|22]")
    T.eq(ok(9, run, FOREVER), "returned [1|ARENA_CROWD_CONTROL_SPELL_UPDATE|arena1|77]")
end)

test("PvP fixture: leaving a battlefield clears only the active slot and score data", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ pvp = { match = { kind = "battleground", state = Enum.PvPMatchState.Complete, duration = 72, winner = 0, expiresMS = 8000 },
                scores = { { name = "Tester" } }, queues = { { status = "active" }, { status = "queued", waitedMS = 3000 } } } })
            local got = watch("UPDATE_BATTLEFIELD_STATUS")
            ctx.advance(2)
            local a = J(GetBattlefieldWinner(), GetBattlefieldInstanceRunTime(), GetBattlefieldInstanceExpiration())
            LeaveBattlefield()
            LeaveBattlefield()
            return J(a, GetBattlefieldStatus(1), GetBattlefieldStatus(2), GetBattlefieldTimeWaited(2), GetNumBattlefieldScores(),
                GetBattlefieldWinner() == nil, #got, got[1])
        end, client), "returned [0|72000|6000|none|queued|5000|0|true|1|UPDATE_BATTLEFIELD_STATUS|1]")
    end
end)

test("PvP fixture: permitted arena surrender freezes the winner and requeues a skirmish once", function()
    T.eq(ok(9, function(ctx)
        local p = C_PvP
        local m = { state = Enum.PvPMatchState.Engaged, kind = "arena", faction = 1, duration = 9, skirmish = true }
        ctx.character({ pvp = { match = m } })
        SurrenderArena()
        RequeueSkirmish()
        local a = J(p.IsMatchActive(), (GetBattlefieldStatus(1)))
        m.canSurrender = true
        ctx.character({ pvp = { match = m } })
        local got = watch("PVP_MATCH_COMPLETE")
        ctx.advance(2)
        SurrenderArena()
        SurrenderArena()
        RequeueSkirmish()
        RequeueSkirmish()
        ctx.advance(1)
        return J(a, p.IsMatchComplete(), GetBattlefieldWinner(), p.GetActiveMatchDuration(), IsArenaSkirmish(),
            GetBattlefieldStatus(1), GetBattlefieldTimeWaited(1), GetBattlefieldStatus(2), #got, got[1])
    end, FOREVER), "returned [true|none|true|0|11|true|queued|1000|none|1|PVP_MATCH_COMPLETE|0|11]")
end)

test("PvP fixture: match state drives the clock, scoreboard, winner and post-match rewards", function()
    T.eq(ok(9, function(ctx)
        local p, states = C_PvP, Enum.PvPMatchState
        local events = watch("PVP_MATCH_ACTIVE", "PVP_MATCH_COMPLETE", "PVP_MATCH_INACTIVE")
        local match = { state = states.Engaged, kind = "battleground", rated = true, faction = 0, duration = 8, factional = true,
            teams = { [0] = { name = "Red", size = 2 }, [1] = { name = "Blue", size = 3 } },
            columns = { { pvpStatID = 13, name = "Flags" } }, victoryStatID = 13,
            currencyRewards = { { currencyType = 17, quantityChanged = 5 } }, itemRewards = { { link = "item:118", quantity = 1 } } }
        local scores = { { guid = "Player-1", name = "Tester", stats = { { pvpStatID = 13, pvpStatValue = 3 } } } }
        ctx.character({ pvp = { match = match, scores = scores } })
        ctx.advance(2)
        local score = p.GetScoreInfoByPlayerGuid("Player-1")
        if not score then return "missing score" end
        score.stats[1].pvpStatValue = 9
        local during = J(p.GetActiveMatchState(), p.IsMatchActive(), p.IsMatchComplete(), p.GetActiveMatchDuration(),
            p.IsActiveBattlefield(), p.IsArena(), p.IsRatedBattleground(), p.IsMatchFactional(), GetBattlefieldArenaFaction(),
            p.GetTeamInfo(0).name, p.GetTeamInfo(1).size, p.GetTeamInfo(2) == nil, p.GetScoreInfoByPlayerGuid("Missing") == nil,
            GetBattlefieldStatData(1, 1), p.GetMatchPVPStatColumns()[1].name, p.GetCustomVictoryStatID(), #p.GetPostMatchItemRewards())
        match.state, match.duration, match.winner = states.Complete, 11, 0
        ctx.character({ pvp = { match = match, scores = scores } })
        ctx.advance(2)
        local after = J(p.IsMatchActive(), p.IsMatchComplete(), p.GetActiveMatchWinner(), p.GetActiveMatchDuration(),
            p.GetPostMatchItemRewards()[1].link, p.GetPostMatchCurrencyRewards()[1].quantityChanged)
        ctx.character({ pvp = false })
        return J(during, after, p.GetActiveMatchState(), p.IsMatchComplete(), #p.GetPostMatchCurrencyRewards(), table.concat(events, ","))
    end, FOREVER), "returned [3|true|false|10|true|false|true|true|0|Red|3|true|true|3|Flags|13|0|false|true|0|11|item:118|5|0|false|0|PVP_MATCH_ACTIVE,PVP_MATCH_COMPLETE|0|11,PVP_MATCH_INACTIVE]")
end)

test("PvP fixture: solo formats distinguish rated teams from brawls and clear after a match", function()
    local function run(ctx)
        local p = C_PvP
        ctx.character({ pvp = { match = { kind = "soloShuffle", state = 3, brawl = { brawlID = 130 }, canSurrender = true } } })
        local a = J(p.IsInBrawl(), p.IsBrawlSoloShuffle(), p.IsSoloShuffle(), p.IsRatedSoloShuffle(), p.CanSurrenderArena(), p.IsRatedMap())
        ctx.character({ pvp = { match = { kind = "soloRBG", state = 3, rated = true } } })
        local b = J(p.IsInBrawl(), p.IsBrawlSoloRBG(), p.IsSoloRBG(), p.IsRatedSoloRBG(), p.IsRatedMap(), p.CanSurrenderArena())
        ctx.character({ pvp = false })
        return J(a, b, p.IsSoloRBG(), p.IsRatedMap())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [true|true|true|false|true|false|false|false|true|true|true|false|false|false]")
    end
end)

test("PvP fixture: queue and flag timers use milliseconds, arena crowd control has client-specific returns", function()
    local function run(ctx)
        ctx.character({ pvp = { timerMS = 2500, queues = { { status = "queued", waitedMS = 1200 } },
            arena = { { specID = 71, crowdControl = { spellID = 21, itemID = 44, startTime = 300, duration = 9000 } } } } })
        ctx.advance(1)
        local a = J(GetBattlefieldTimeWaited(1), IsPVPTimerRunning(), GetPVPTimer(), C_PvP.GetArenaCrowdControlInfo("arena1"))
        ctx.advance(2)
        return J(a, IsPVPTimerRunning(), GetPVPTimer(), select("#", C_PvP.GetArenaCrowdControlInfo("arena2")))
    end
    T.eq(ok(9, run, ERA), "returned [2200|true|1500|21|44|300|9000|false|0|0]")
    T.eq(ok(9, run, FOREVER), "returned [2200|true|1500|21|300|9000|false|0|0]")
end)

test("PvP fixture: zone changes affect War Mode independently of the saved preference", function()
    T.eq(ok(9, function(ctx)
        local p = C_PvP
        ctx.state({ warMode = true, zonePvP = { warModeActive = false, canEnable = false, canDisable = true, rewardBonus = 15 } })
        local a = J(p.IsWarModeDesired(), p.IsWarModeActive(), p.CanToggleWarModeInArea(), p.CanToggleWarMode(true),
            p.CanToggleWarMode(false), p.GetWarModeRewardBonus())
        ctx.state({ zonePvP = { warModeActive = true, canEnable = true, canDisable = true, rewardBonus = 20 } })
        return J(a, p.IsWarModeDesired(), p.IsWarModeActive(), p.CanToggleWarModeInArea(), p.CanToggleWarMode(true), p.GetWarModeRewardBonus())
    end, FOREVER), "returned [true|false|false|false|true|15|true|true|true|true|20]")
end)

test("Era trade skill filters update visible recipes and keep selection on the same recipe", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ tradeskill = { name = "Tailoring", recipes = {
            { name = "Linen [Boots]", itemLevel = 8, available = 1, canSkillUp = false },
            { name = "Linen Belt", itemLevel = 12, available = 0, canSkillUp = true },
            { name = "Wool Boots", itemLevel = 18, available = 2, canSkillUp = true },
        } } })
        SelectTradeSkill(3)
        local initial = J(GetTradeSkillItemLevelFilter(), GetOnlyShowMakeable(), GetOnlyShowSkillUps(), GetTradeSkillItemNameFilter() == "")
        local updates = 0
        local f = CreateFrame("Frame")
        f:RegisterEvent("TRADE_SKILL_FILTER_UPDATE")
        f:SetScript("OnEvent", function() updates = updates + 1 end)
        SetTradeSkillItemNameFilter("[BOOTS]")
        local search = J(GetTradeSkillItemNameFilter(), GetNumTradeSkills(), (GetTradeSkillInfo(1)), GetTradeSkillSelectionIndex())
        SetTradeSkillItemNameFilter(nil)
        SetTradeSkillItemLevelFilter("12", "18")
        local lo, hi = GetTradeSkillItemLevelFilter()
        local range = J(lo == 12, hi == 18, GetNumTradeSkills(), GetTradeSkillSelectionIndex())
        TradeSkillOnlyShowMakeable(true)
        local count = J(GetOnlyShowMakeable(), GetNumTradeSkills(), GetTradeSkillSelectionIndex())
        SetTradeSkillItemLevelFilter(0, 0)
        TradeSkillOnlyShowSkillUps(true)
        local skill = J(GetOnlyShowSkillUps(), GetNumTradeSkills(), (GetTradeSkillInfo(1)))
        TradeSkillOnlyShowMakeable(false)
        TradeSkillOnlyShowSkillUps(false)
        return J(initial, search, range, count, skill, GetNumTradeSkills(), GetTradeSkillSelectionIndex(), updates)
    end, ERA), "returned [0|false|false|true|[BOOTS]|1|Linen [Boots]|0|true|true|2|2|true|1|1|true|1|Wool Boots|3|3|8]")
end)

test("level 9 bar-api: crafts, battlegrounds, arena opponents, bindings, channels, Battle.net friends, mirror timers and the Encounter Journal selection", function()
    T.eq(ok(9, function(ctx)
        local idle = J(GetNumCrafts(), GetBattlefieldStatus(1), GetNumBattlefieldScores(), GetNumBindings(), GetModifiedClick("AUTOLOOTTOGGLE"), GetChannelName(1), BNGetNumFriends(),
            GetMirrorTimerInfo(1), GetNumMacros())
        ctx.character({ craft = { name = "Enchanting", recipes = { { name = "Enchant Bracer", reagents = { { 2589, 2 } }, item = 2592 } } },
            tradeskill = { name = "Tailoring", rank = 5, max = 75, recipes = { { name = "Linen Bag", reagents = { { 2589, 6 } }, item = 4238 } } },
            pvp = { queues = { { status = "queued", mapName = "Warsong Gulch", instanceID = 0, teamSize = 0, expires = 5000 } },
                scores = { { name = "Anna", killingBlows = 2, honorableKills = 5, deaths = 1, faction = 1, class = "Priest", classToken = "PRIEST" } }, arena = { { specID = 62, gender = 3 } } },
            bindings = { list = { { command = "ACTIONBUTTON1", category = "ACTIONBAR", key1 = "1" } }, modifiedClick = { AUTOLOOTTOGGLE = "SHIFT" } },
            channels = { { name = "General - Elwynn Forest", instanceID = 1 }, { name = "Trade" } }, bnet = { friends = { { online = true, favorite = true }, {} } },
            mirror = { { timer = "BREATH", value = 30000, max = 60000, scale = -1, label = "Breath" } },
            macros = { { name = "Heal", body = "/cast Flash Heal" }, { name = "Mine", body = "#showtooltip\n/cast [@mouseover] Smite", character = true } }, known = { 2061, 585 },
            spellbook = { tabs = { { name = "General", spells = { 2061, 585 } } } } })
        SetModifiedClick("SELFCAST", "ALT")
        EJ_SelectTier(3); EJ_SelectInstance(63)
        return table.concat({ idle, J(GetNumCrafts(), GetCraftInfo(1)), J(GetCraftNumReagents(1), GetCraftReagentInfo(1, 1)), J(GetCraftItemLink(1) ~= nil, GetCraftReagentItemLink(1, 1) ~= nil, GetCraftDisplaySkillLine()),
            J(GetTradeSkillItemLink(1) ~= nil, GetTradeSkillReagentItemLink(1, 1) ~= nil), J(GetBattlefieldStatus(1)), J(GetBattlefieldPortExpiration(1), GetNumBattlefieldScores(), GetBattlefieldScore(1)),
            J(GetNumArenaOpponentSpecs(), GetArenaOpponentSpec(1)), J(GetNumBindings(), GetBinding(1), GetModifiedClick("AUTOLOOTTOGGLE"), GetModifiedClick("SELFCAST")),
            J(GetChannelName(2), GetChannelName("General - Elwynn Forest"), GetChannelName(3), GetChannelList()), J(BNGetNumFriends()), J(GetMirrorTimerInfo(2)),
            J(GetNumMacros(), GetMacroInfo(1), GetMacroInfo(121), GetMacroSpell(1), GetMacroSpell(121)), J(EJ_GetCurrentTier()) }, "#")
    end, ERA), "returned [0|none|0|0|SHIFT|0|0|UNKNOWN|0|0#1|Enchant Bracer||optimal|0|false|0|0#1|Linen Cloth|132889|2|0#true|true|Enchanting|0|0#true|true#queued|Warsong Gulch|0|0|0|0|false|false|false|nil|nil|nil|nil|nil|nil#5000|1|Anna|2|5|1|0|1|0|nil|Priest|PRIEST|0|0|0|0#1|62|3#1|ACTIONBUTTON1|SHIFT|ALT#2|1|0|1|General - Elwynn Forest|false|2|Trade|false#2|1|1|1#BREATH|30000|60000|-1|0|Breath|0#1|Heal|Mine|2061|585#3]")
end)

test("level 9 bar-api: macros and spells go on the cursor, a spell link and sub text answer from the spellbook", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ macros = { { name = "Heal", body = "/cast Flash Heal" } }, known = { 2061 },
            spellbook = { tabs = { { name = "General", spells = { 2061, { id = 585, rank = "Rank 2", passive = false }, { id = 20580, passive = true } } } } } })
        PickupMacro(1)
        local a = J(GetCursorInfo())
        PickupSpellBookItem(2, "spell")
        local b = J(GetCursorInfo())
        PickupSpell("Spell 20580")
        ClearCursor()
        local link, id = GetSpellLink(585)
        return table.concat({ a, b, J(link, id), J(GetSpellSubtext(585), IsPassiveSpell(20580), IsPassiveSpell(585), IsUsableSpell(2061), IsUsableSpell(9999), IsSpellKnownOrOverridesKnown(2061)) }, "#")
    end, ERA), "returned [macro|1#spell|2|spell|585#Smite|nil#Rank 2|true|false|true|true|true]")
end)

test("level 9 bar-api: the pet's actions, experience and spells answer from the pet state", function()
    T.eq(ok(9, function(ctx)
        local idle = J(PetHasActionBar(), GetPetActionInfo(1), HasPetSpells(), GetPetExperience())
        ctx.character({ pet = { name = "Rex", actions = { { name = "Attack", texture = 132152, active = true, autoCastAllowed = false, spellID = 1 } }, spells = 4, xp = 50, xpMax = 200 },
            cooldowns = { petactions = { [1] = { start = 10, duration = 5 } } } })
        PickupPetAction(1)
        return idle .. "#" .. J(PetHasActionBar(), GetPetActionInfo(1), GetPetActionInfo(2), HasPetSpells(), GetPetExperience(), GetPetActionCooldown(1), GetCursorInfo())
    end, ERA), "returned [false|nil|nil|0|0#true|Attack|nil|4|50|10|petaction|1]")
end)

test("level 9 bar-api: the census gives the classes, the expansion, number abbreviation, coin strings and GetText", function()
    T.eq(ok(9, function()
        return J(GetNumClasses(), GetClassInfo(1), GetClassInfo(11), GetClassInfo(6), GetClassInfo(99)) .. "#" .. J(AbbreviateNumbers(999), AbbreviateNumbers(1000), AbbreviateNumbers(1234), AbbreviateNumbers(15500), AbbreviateNumbers(1250000),
            AbbreviateNumbers(25000000), AbbreviateNumbers(123456789)) .. "#" .. (J(GetCoinTextureString(0), GetCoinTextureString(12345, 12), GetCoinTextureString(30000)):gsub("\\", "/")) .. "#" ..
            J(GetText("FACTION_STANDING_LABEL1", 2), GetText("FACTION_STANDING_LABEL1", 3), GetText("NOT_A_TOKEN"), GetExpansionLevel(), GetMaxLevelForPlayerExpansion(),
            ClassicExpansionAtLeast and ClassicExpansionAtLeast(0), DoesTemplateExist and DoesTemplateExist("NoSuchTemplate"))
    end, ERA), "returned [9|Warrior|Druid|nil#999|1K|1.2K|15K|1.2M|25M|12M#0|TInterface/MoneyFrame/UI-CopperIcon:14:14:2:0|t|1|TInterface/MoneyFrame/UI-GoldIcon:12:12:2:0|t 23|TInterface/MoneyFrame/UI-SilverIcon:12:12:2:0|t 45|TInterface/MoneyFrame/UI-CopperIcon:12:12:2:0|t|3|TInterface/MoneyFrame/UI-GoldIcon:14:14:2:0|t#Hated|Hated||0|60|true|false]")
    T.eq(ok(8, function() return J(UnitCastingInfo("player"), GetNumClasses(), AbbreviateNumbers(1234)) end, ERA), "returned [nil|nil]")
end)

test("level 9 bar-api: the spec groups, a title, the net stats, the time played and a screenshot answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("TIME_PLAYED_MSG", "SCREENSHOT_SUCCEEDED", "PLAYER_ALIVE")
        local idle = J(GetNumTalentGroups(), GetActiveTalentGroup(), GetNetStats(), IsTrialAccount(), LoggingCombat(), GetBindLocation())
        ctx.character({ player = { net = { bandwidthIn = 1.5, latencyHome = 30, latencyWorld = 45 }, timePlayed = { total = 1000, level = 60 }, trial = true, bindLocation = "Goldshire",
            dead = true }, talents = { groups = 2, activeGroup = 2, tabs = { { name = "Arms", talents = { { name = "Deflection", rank = 3, maxRank = 5, id = 9 } } }, { name = "Fury", talents = {} } } } })
        RequestTimePlayed(); Screenshot(); LoggingCombat(true); RepopMe(); ctx.advance(0)
        return idle .. "#" .. J(GetNumTalentGroups(), GetActiveTalentGroup(), GetNetStats(), IsTrialAccount(), LoggingCombat(), GetBindLocation(), GetPrimaryTalentTree(), UnitIsGhost("player"), UnitIsDead("player")) ..
            "#" .. table.concat(got, ",")
    end, ERA), "returned [1|1|0|false|false|#2|2|1.5|true|true|Goldshire|1|true|false#SCREENSHOT_SUCCEEDED,PLAYER_ALIVE,TIME_PLAYED_MSG|1000|60]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("screenshot: " .. toc .. " delivers exactly one result per attempt", function()
        T.eq(ok(9, function(ctx)
            local got = watch("SCREENSHOT_STARTED", "SCREENSHOT_SUCCEEDED", "SCREENSHOT_FAILED")
            Screenshot()
            ctx.character({ player = { screenshotFails = true } })
            Screenshot()
            ctx.character({ player = {} })
            Screenshot()
            ctx.advance(0)
            return table.concat(got, ",")
        end, toc), "returned [SCREENSHOT_STARTED,SCREENSHOT_SUCCEEDED,SCREENSHOT_STARTED,SCREENSHOT_FAILED,SCREENSHOT_STARTED,SCREENSHOT_SUCCEEDED]")
    end)
end

test("level 9 bar-api: a clean state gives the old idle answers and a bad area raises", function()
    charError({ questgiver = { available = { {} } } }, "needs a title")
    charError({ macros = { {} } }, "needs a name")
    charError({ lootRolls = { {} } }, "needs an item")
    T.eq(ok(9, function(ctx)
        ctx.character({ casting = { player = { name = "X", spellID = 1 } }, questgiver = { available = { { title = "A" } } }, cursor = { type = "item", id = 2589 } })
        ctx.character({ reset = true })
        return J(UnitCastingInfo("player"), GetNumAvailableQuests(), CursorHasItem(), GetCursorInfo())
    end, ERA), "returned [nil|0|false]")
end)
test("level 9 bar-api: abandoning a quest, weapon enchants, inspect range and the guild invite setting answer from the state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 1, title = "A", objectives = {} }, { id = 2, title = "B", objectives = {} } },
            player = { weaponEnchants = { main = { expires = 600000, charges = 0, id = 1 } } },
            target = { name = "Anna", class = "PRIEST", distance = 20 }, focus = { name = "Far", class = "MAGE", distance = 40 }, mouseover = { name = "Wolf", distance = 5 } })
        SelectQuestLogEntry(1); SetAbandonQuest(); AbandonQuest()
        local before = J(GetWeaponEnchantInfo())
        ctx.character({ player = { weaponEnchants = false } })
        SetAutoDeclineGuildInvites(true)
        return J((GetNumQuestLogEntries()), (GetQuestLogTitle(1))) .. "#" .. before .. "#" .. J(GetWeaponEnchantInfo()) .. "#" ..
            J(CanInspect("target"), CanInspect("focus"), CanInspect("mouseover"), CanInspect("nobody")) .. "#" .. J(GetAutoDeclineGuildInvites and GetAutoDeclineGuildInvites())
    end, ERA), "returned [1|B#true|600000|0|1|false|nil|nil|nil|false|nil|nil|nil#false|nil|nil|nil|false|nil|nil|nil|false|nil|nil|nil#true|false|false|false#true]")
end)
-- === end of feat/bar-api ===

-- === feat/bar-defaults2: casts, nameplates, gossip, the encounter timeline, friends, the group finder, challenge mode, secrets and traits ===
-- Each area is empty at first and a test fills it with ctx.character; the answers follow the documented shapes.
do
    local function J(...) local o = {}; for i = 1, select("#", ...) do o[i] = tostring((select(i, ...))) end; return table.concat(o, "|") end
    local function watch(...)
        local got = {}
        local f = CreateFrame("Frame")
        for _, ev in ipairs({ ... }) do f:RegisterEvent(ev) end
        f:SetScript("OnEvent", function(_, ev, ...) got[#got + 1] = J(ev, ...) end)
        return got
    end
    local function nz(...) return tostring((...)) end
    local function r1(x) return ("%.1f"):format(x) end

    test("level 9 bar2: a unit's cast answers the cast and channel info and the duration objects, and nothing without a cast", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(UnitCastingInfo("target")), nz(UnitChannelInfo("player")), select("#", UnitCastingDuration("player")), select("#", UnitChannelDuration("player")))
            ctx.character({ target = { name = "Boar", cast = { name = "Fireball", spellID = 133, duration = 2.5, elapsed = 0.5, notInterruptible = true } },
                player = { cast = { name = "Fire Breath", spellID = 357208, channel = true, duration = 3, stages = { 1, 1, 1 }, hold = 1 } } })
            local name, text, _, startMs, endMs, trade, castID, noInt, spellID = UnitCastingInfo("target")
            local d = UnitCastingDuration("target")
            local cname, _, _, _, _, _, cNoInt, cSpell, empowered, nStages = UnitChannelInfo("player")
            local p, ph = UnitEmpoweredStagePercentages("player"), UnitEmpoweredStagePercentages("player", true)
            return idle .. "#" .. J(name, text, endMs - startMs, trade, noInt, spellID, nz(UnitChannelInfo("target")), nz(UnitCastingInfo("player"))) .. "#" ..
                J(d:GetTotalDuration(), r1(d:GetRemainingDuration()), cname, cNoInt, cSpell, empowered, nStages, UnitChannelDuration("player"):GetTotalDuration(),
                UnitEmpoweredChannelDuration("player"):GetTotalDuration(), UnitEmpoweredChannelDuration("player", true):GetTotalDuration(), #p, r1(p[1] * 3), p[3],
                r1(ph[1] * 4), ph[3], J(unpack(UnitEmpoweredStageDurations("player"))))
        end, FOREVER), "returned [nil|nil|0|0#Fireball|Fireball|2500|false|true|133|nil|nil#2.5|2.0|Fire Breath|false|357208|true|3|3|3|4|3|1.0|1|1.0|0.75|1|1|1]")
    end)

    test("level 9 bar2: a bad cast raises with its shape", function()
        local _, s = at(9, function(ctx) ctx.character({ target = { name = "Boar", cast = { name = "Fireball" } } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(nz(s.detail):find("a cast is { name", 1, true), nz(s.detail))
    end)

    test("level 9 bar2: a nameplate per listed unit, the added and removed events, and the plate of a unit by token", function()
        T.eq(ok(9, function(ctx)
            local got = watch("NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED")
            local idle = J(#C_NamePlate.GetNamePlates(), nz(C_NamePlate.GetNamePlateForUnit("nameplate1")))
            ctx.character({ nameplates = { { name = "Boar", guid = "Creature-0-0-0-0-1-0000000001" }, { name = "Wolf" } },
                target = { name = "Boar", guid = "Creature-0-0-0-0-1-0000000001" } })
            local plates = C_NamePlate.GetNamePlates()
            local viaTarget = C_NamePlate.GetNamePlateForUnit("target")
            local a = J(#plates, plates[2].namePlateUnitToken, plates[2].UnitFrame.unit, UnitName("nameplate2"), viaTarget == plates[1], nz(C_NamePlate.GetNamePlateForUnit("focus")))
            C_NamePlate.SetNamePlateSize(120, 50)
            local size = J(C_NamePlate.GetNamePlateSize())
            ctx.character({ nameplates = {} })
            return idle .. "#" .. a .. "#" .. size .. "#" .. J(#C_NamePlate.GetNamePlates(), UnitExists("nameplate1")) .. "#" .. table.concat(got, ",")
        end, ERA), "returned [0|nil#2|nameplate2|nameplate2|Wolf|true|nil#120|50#0|false#NAME_PLATE_UNIT_ADDED|nameplate1,NAME_PLATE_UNIT_ADDED|nameplate2,NAME_PLATE_UNIT_REMOVED|nameplate1,NAME_PLATE_UNIT_REMOVED|nameplate2]")
    end)

    -- gap I18: the slot of a mirror timer is fixed (BREATH is 2) and the answer has seven values; an empty slot answers UNKNOWN and zeros.
    test("level 9 bar2: GetMirrorTimerInfo answers by slot with seven values", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ mirrors = { { timer = "BREATH", value = 60000, maxvalue = 60000, scale = -1, label = "Breath" } } })
            return J(J(GetMirrorTimerInfo(1)), J(GetMirrorTimerInfo(2)), J(GetMirrorTimerInfo(3)))
        end, ERA), "returned [UNKNOWN|0|0|0|0||0|BREATH|60000|60000|-1|0|Breath|0|UNKNOWN|0|0|0|0||0]")
    end)

    -- gap I13: the gossip option and available quest fields measured on each client.
    test("level 9 bar2: a gossip option has icon 132053 and rewards only on Forever; an available quest has no isComplete", function()
        local function f(ctx)
            ctx.character({ gossip = { options = { { name = "Train" } }, availableQuests = { { title = "Wolves", questID = 77 } }, activeQuests = { { title = "Boars", questID = 78 } } } })
            local o, a, c = C_GossipInfo.GetOptions()[1], C_GossipInfo.GetAvailableQuests()[1], C_GossipInfo.GetActiveQuests()[1]
            return J(o.icon, o.status, o.flags, o.selectOptionWhenOnlyOption, type(o.rewards), tostring(a.isComplete), tostring(c.isComplete))
        end
        T.eq(ok(9, f, ERA), "returned [132053|0|0|false|nil|nil|false]")
        T.eq(ok(9, f, FOREVER), "returned [132053|0|0|false|table|nil|false]")
    end)

    -- gap I15: the default name plate size measured on each client.
    test("level 9 bar2: the default name plate size is the measured one on each client", function()
        T.eq(ok(9, function() return J(C_NamePlate.GetNamePlateSize()) end, ERA), "returned [152|55]")
        T.eq(ok(9, function() return J(C_NamePlate.GetNamePlateSize()) end, FOREVER), "returned [237.5|85]")
    end)

    test("level 9 bar2: gossip options, quests and friendship answer the documented structs and are empty at first", function()
        T.eq(ok(9, function(ctx)
            local idle = J(#C_GossipInfo.GetOptions(), #C_GossipInfo.GetAvailableQuests(), #C_GossipInfo.GetActiveQuests(), GetNumAvailableQuests(), C_GossipInfo.GetFriendshipReputation(1).standing)
            ctx.character({ gossip = { options = { { gossipOptionID = 40, name = "Browse your goods", icon = 130 }, { name = "Train me" } },
                availableQuests = { { title = "Wolves", questID = 77 } }, activeQuests = { { title = "Boars", questID = 78, isComplete = true } },
                friendship = { friendshipFactionID = 9, standing = 4200, name = "Friend", text = "Pal" } } })
            local o = C_GossipInfo.GetOptions()
            C_GossipInfo.SelectOption(40, "x", true)
            return idle .. "#" .. J(#o, o[1].name, o[1].orderIndex, o[2].gossipOptionID, o[2].status, #o[1].rewards, C_GossipInfo.GetAvailableQuests()[1].title,
                C_GossipInfo.GetAvailableQuests()[1].isTrivial, C_GossipInfo.GetActiveQuests()[1].isComplete, GetNumAvailableQuests(), GetNumActiveQuests(),
                C_GossipInfo.GetNumActiveQuests(), C_GossipInfo.GetFriendshipReputation(9).standing, C_GossipInfo.GetFriendshipReputation(9).maxRep) .. "#" ..
                J(ctx.character().gossip.selected.id, ctx.character().gossip.selected.confirmed)
        end, FOREVER), "returned [0|0|0|0|0#2|Browse your goods|0|2|0|0|Wolves|false|true|0|0|1|4200|0#40|true]")
    end)

    test("level 9 bar2: the encounter timeline lists the events, their state and the time left, and fires the added event", function()
        T.eq(ok(9, function(ctx)
            local got = watch("ENCOUNTER_TIMELINE_EVENT_ADDED", "ENCOUNTER_TIMELINE_EVENT_REMOVED")
            local idle = J(#C_EncounterTimeline.GetEventList(), nz(C_EncounterTimeline.GetEventInfo(1)), C_EncounterTimeline.GetViewType())
            ctx.character({ encounters = { viewType = 1, events = { { id = 5, spellID = 99, spellName = "Cleave", duration = 30, elapsed = 10 },
                { id = 6, spellName = "Pause", duration = 20, elapsed = 5, state = 1 } } } })
            local info = C_EncounterTimeline.GetEventInfo(5)
            local out = J(#C_EncounterTimeline.GetEventList(), info.spellName, info.severity, nz(info.elapsed), C_EncounterTimeline.GetEventState(5), C_EncounterTimeline.GetEventState(6),
                r1(C_EncounterTimeline.GetEventTimeRemaining(5)), C_EncounterTimeline.GetEventTimeRemaining(6), C_EncounterTimeline.GetViewType(), nz(C_EncounterTimeline.GetEventState(9)))
            ctx.character({ encounters = { events = {} } })
            return idle .. "#" .. out .. "#" .. #got
        end, FOREVER), "returned [0|nil|0#2|Cleave|0|nil|0|1|20.0|15|1|nil#4]")
    end)

    test("level 9 bar2: friends and Battle.net accounts answer from the social state, empty at first", function()
        T.eq(ok(9, function(ctx)
            local idle = J(C_FriendList.GetNumFriends(), BNGetNumFriends(), nz(C_BattleNet.GetAccountInfoByID(1)), nz(C_FriendList.GetFriendInfo("Nobody")))
            ctx.character({ social = { friends = { { name = "Anna", level = 20, connected = true, className = "Mage" }, { name = "Bob", level = 5 } },
                bnet = { { bnetAccountID = 11, accountName = "Pal", battleTag = "Pal#0001", games = { { gameAccountID = 21, characterName = "Palchar", isOnline = true, playerGuid = "Player-1-2" } } },
                    { bnetAccountID = 12, games = {} } } } })
            local a = C_BattleNet.GetAccountInfoByID(11)
            return idle .. "#" .. J(C_FriendList.GetNumFriends(), C_FriendList.GetNumOnlineFriends(), C_FriendList.GetFriendInfo("Anna").className, C_FriendList.GetFriendInfo(2).name,
                C_FriendList.GetFriendInfo("Bob").connected, J(BNGetNumFriends()), a.battleTag, a.gameAccountInfo.characterName, a.gameAccountInfo.clientProgram,
                C_BattleNet.GetFriendAccountInfo(2).bnetAccountID, C_BattleNet.GetFriendNumGameAccounts(1), C_BattleNet.GetFriendGameAccountInfo(1, 1).gameAccountID,
                C_BattleNet.GetGameAccountInfoByID(21).isOnline, C_BattleNet.GetGameAccountInfoByGUID("Player-1-2").characterName, nz(C_BattleNet.GetGameAccountInfoByID(99)))
        end, FOREVER), "returned [0|0|nil|nil#2|1|Mage|Bob|false|2|1|0|0|Pal#0001|Palchar|WoW|12|1|21|true|Palchar|nil]")
    end)

    test("LFG fixture: random and raid lists share the dungeon catalog and separate shortage rewards", function()
        for _, client in ipairs({ ERA, FOREVER }) do
            T.eq(ok(9, function(ctx)
                local item = { name = "Mark", texture = 9, quantity = 2, rewardType = "currency", id = 77, quality = 3 }
                ctx.character({ lfg = { random = { 11 }, raids = { 22 }, dungeons = {
                    [11] = { name = "Cave", iconID = 6, typeID = 2, subtypeID = 1, minLevel = 20, maxLevel = 60, mapID = 40,
                        rewards = { doneToday = true, money = 55, items = { item } },
                        shortages = { { eligible = true, healer = true, items = { item }, xp = 11 } } },
                    [22] = { name = "Vault", iconID = 8 } } } })
                local id, name, t, sub, low, high = GetLFGRandomDungeonInfo(1)
                local raidID, raidName = GetRFDungeonInfo(1)
                local info = C_LFGInfo.GetDungeonInfo(11)
                local done, money, _, _, _, count = GetLFGDungeonRewards(id)
                return J(GetNumRandomDungeons(), id, name, t, sub, low, high, select(22, GetLFGDungeonInfo(id)) == 40, info.iconID,
                    GetNumRFDungeons(), raidID, raidName, C_LFGInfo.GetDungeonInfo(33) == nil, done, money, count,
                    J(GetLFGDungeonRewardInfo(id, 1)), J(GetLFGRoleShortageRewards(id, 1)), GetLFGDungeonShortageRewardInfo(id, 1, 1),
                    GetLFGDungeonRewardInfo(id, 2) == nil)
            end, client), "returned [1|11|Cave|2|1|20|60|true|6|1|22|Vault|true|true|55|1|Mark|9|2|false|currency|77|3|true|false|true|false|1|0|11|Mark|true]")
        end
    end)

    test("LFG fixture: queue, proposal and completion follow the selected dungeon and clear", function()
        for _, client in ipairs({ ERA, FOREVER }) do
            T.eq(ok(9, function(ctx)
                local got = watch("LFG_QUEUE_STATUS_UPDATE", "LFG_PROPOSAL_SHOW", "LFG_COMPLETION_REWARD")
                local spec = { dungeons = { [15] = { name = "Tower", iconID = 20, typeID = 1, subtypeID = 3 } },
                    queue = { category = 1, id = 15, myWait = 80, queuedTime = 5, tankNeeds = 1 } }
                ctx.character({ lfg = spec })
                local q = { GetLFGQueueStats(1) }
                local a = J(GetLFGMode(1), q[1], q[3], q[11], q[16], q[17], q[18], GetLFGQueueStats(2), GetLFGQueueStats(1, 16), GetLFGProposal())
                spec.queue = nil
                spec.proposal = { id = 15, category = 1, role = "TANK", encounters = { { name = "Boss", killed = true } },
                    members = { { name = "Pal", class = "MAGE", role = "DAMAGER", level = 60, responded = true, accepted = false } } }
                ctx.character({ lfg = spec })
                local b = J(J(GetLFGProposal()), J(GetLFGProposalMember(1)), select(3, GetLFGProposalEncounter(1)) == true, GetLFGProposalMember(2) == nil)
                spec.proposal = nil
                spec.completion = { id = 15, money = 50, strangers = 2, items = {
                    { name = "Gem", link = "item:42", texture = 8, id = 42, quantity = 1, quality = 2, rewardType = "item" } } }
                ctx.character({ lfg = spec })
                local c = J(J(GetLFGCompletionReward()), J(GetLFGCompletionRewardItem(1)), GetLFGCompletionRewardItemLink(1), GetLFGProposal())
                ctx.character({ lfg = false })
                return J(a, b, c, GetLFGCompletionRewardItemLink(1) == nil, table.concat(got, ","))
            end, client), "returned [queued|true|1|Tower|80|5|15|false|false|false|true|15|1|3|Tower|20|TANK|false|1|1|1|false|false|1|false|false|DAMAGER|60|true|false|Pal|MAGE|true|true|Tower|1|3|20|50|0|0|0|2|1|8|1|false|0|Gem|2|42|item|item:42|false|true|LFG_QUEUE_STATUS_UPDATE,LFG_PROPOSAL_SHOW,LFG_COMPLETION_REWARD]")
        end
    end)

    test("LFG fixture: search filters by category and reads a listing, members and application", function()
        T.eq(ok(9, function(ctx)
            local got = watch("LFG_LIST_SEARCH_RESULTS_RECEIVED")
            local l = C_LFGList
            ctx.character({ lfg = { roles = { tank = true, damage = true }, categories = { [2] = { name = "Dungeon" } },
                groups = { [8] = { name = "Wing", orderIndex = 4 } }, activities = { [5] = { categoryID = 2, groupFinderActivityGroupID = 8 }, [7] = { categoryID = 3 } },
                results = { { searchResultID = 9, activityIDs = { 5 }, members = { { name = "One", isLeader = true, assignedRole = "HEALER" } },
                    application = { status = "applied", duration = 45, role = "TANK" }, friends = { guild = { "One" } } },
                    { searchResultID = 10, activityIDs = { 7 } } } } })
            l.Search(2)
            local n, ids = l.GetSearchResults()
            local _, _, guild = l.GetSearchResultFriends(9)
            local m = l.GetSearchResultPlayerInfo(9, 1)
            m.name = "Changed"
            local a = J(n, ids[1], l.GetAvailableCategories()[1], l.GetLfgCategoryInfo(2).name, J(l.GetActivityGroupInfo(8)),
                l.GetAvailableActivities(2, 8)[1], l.GetSearchResultInfo(9).numMembers, l.GetSearchResultLeaderInfo(9).name,
                guild[1], J(l.GetAvailableRoles()), J(l.GetApplicationInfo(9)), l.GetSearchResultPlayerInfo(9, 2) == nil, got[1])
            ctx.character({ lfg = false })
            return J(a, l.GetSearchResultInfo(9) == nil, l.GetSearchResultPlayerInfo(9, 1) == nil)
        end, ERA), "returned [1|9|2|Dungeon|Wing|4|5|1|One|One|true|false|true|9|applied|nil|45|TANK|true|LFG_LIST_SEARCH_RESULTS_RECEIVED|true|true]")
    end)

    test("level 9 bar2: the group finder and challenge mode answer from their areas", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(C_LFGList.GetActivityInfoTable(5)), nz(C_LFGList.GetSearchResultInfo(1)), nz(C_ChallengeMode.GetActiveChallengeMapID()),
                C_ChallengeMode.IsChallengeModeActive(), #C_ChallengeMode.GetMapTable(), C_PlayerInfo.GetPlayerMythicPlusRatingSummary("player").currentSeasonScore) -- a score of 0 (measured)
            ctx.character({ lfg = { activities = { [5] = { fullName = "Dungeon", shortName = "Dg", categoryID = 2 } },
                results = { { searchResultID = 3, name = "Group", numMembers = 4, activityIDs = { 5 } } } },
                challenge = { active = 375, maps = { { id = 375, name = "Mists", timeLimit = 1800, texture = 5 }, { id = 376, name = "Necrotic" } }, rating = { currentSeasonScore = 1500 } } })
            local nm, id, limit, tex, bg, map = C_ChallengeMode.GetMapUIInfo(375)
            return idle .. "#" .. J(C_LFGList.GetActivityInfoTable(5).fullName, C_LFGList.GetActivityInfoTable(5).isPvpActivity, C_LFGList.GetSearchResultInfo(3).numMembers,
                C_LFGList.GetSearchResultInfo(3).isDelisted, nz(C_LFGList.GetSearchResultInfo(4)), C_ChallengeMode.GetActiveChallengeMapID(), C_ChallengeMode.IsChallengeModeActive(),
                table.concat(C_ChallengeMode.GetMapTable(), ","), nm, id, limit, tex, bg, map, C_PlayerInfo.GetPlayerMythicPlusRatingSummary("player").currentSeasonScore,
                #C_PlayerInfo.GetPlayerMythicPlusRatingSummary("player").runs)
        end, FOREVER), "returned [nil|nil|nil|false|0|0#Dungeon|false|4|false|nil|375|true|375,376|Mists|375|1800|5|0|0|1500|0]")
    end)

    test("level 9 bar2: secrets are never restricted on the classic client, and follow the secrets area on the other", function()
        local function f(ctx)
            local idle = J(C_Secrets.ShouldAurasBeSecret(), C_Secrets.HasSecretRestrictions(), C_Secrets.GetSpellAuraSecrecy(1))
            ctx.character({ secrets = { auras = true, spellAuras = { [7] = 1, [9] = 0 } } })
            local a = J(C_Secrets.ShouldAurasBeSecret(), C_Secrets.ShouldUnitAuraIndexBeSecret(), C_Secrets.ShouldUnitIdentityBeSecret(), C_Secrets.HasSecretRestrictions(),
                C_Secrets.GetSpellAuraSecrecy(7), C_Secrets.GetSpellAuraSecrecy(8), C_Secrets.GetSpellAuraSecrecy(9), issecretvalue(1))
            ctx.character({ secrets = { all = true } })
            return idle .. "#" .. a .. "#" .. J(C_Secrets.ShouldUnitIdentityBeSecret(), C_Secrets.CanCompareUnitTokens())
        end
        T.eq(ok(9, f, FOREVER), "returned [false|true|2#true|true|false|true|1|2|0|false#true|false]")
        T.eq(ok(9, f, ERA), "returned [false|false|0#false|false|false|false|0|0|0|false#false|true]")
    end)

    test("level 9 bar2: Forever secret proxies on UnitHealth and UnitPower raise on compare and satisfy issecretvalue (#476)", function()
        local function f(ctx)
            ctx.character({ secrets = { health = true, power = true } })
            local hp, pw = UnitHealth("player"), UnitPower("player")
            local okCmp = pcall(function() return hp > 0 end)
            return J(issecretvalue(hp), canaccessvalue(hp), issecretvalue(pw), okCmp)
        end
        T.eq(ok(9, f, FOREVER), "returned [true|false|true|false]")
        T.eq(ok(9, f, ERA), "returned [false|true|false|true]")
    end)

    test("level 9 bar2: ctx.slash resolves SlashCmdList metatable __index proxy (#476)", function()
        T.eq(ok(9, function(ctx)
            local ran = ""
            _G.SLASH_PROXYCMD1 = "/proxycmd"
            local backing = { PROXYCMD = function(msg) ran = "got:" .. msg end }
            local mt = getmetatable(SlashCmdList) or {}
            local oldIdx = mt.__index
            setmetatable(SlashCmdList, { __index = function(t, k) return backing[k] or (type(oldIdx) == "function" and oldIdx(t, k) or (type(oldIdx) == "table" and oldIdx[k])) end })
            ctx.slash("/proxycmd hello")
            return ran
        end, FOREVER), "returned [got:hello]")
    end)

    test("level 9 bar2: trait trees, configs and talents answer what a test fills, and nothing before", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(C_ClassTalents.GetActiveConfigID()), nz(C_Traits.GetConfigInfo(1)), #C_Traits.GetTreeNodes(2), #C_ClassTalents.GetConfigIDsBySpecID(71), #C_SpecializationInfo.GetAllSelectedPvpTalentIDs())
            ctx.character({ traits = { activeConfigID = 1, configs = { [1] = { ID = 1, name = "Build", treeIDs = { 2 } } }, nodes = { [10] = { ID = 10, ranksPurchased = 1 } },
                entries = { [20] = { definitionID = 30 } }, definitions = { [30] = { spellID = 99 } }, trees = { [2] = { nodes = { 10 }, info = { ID = 2 } } },
                bySpec = { [71] = { 1 } }, lastSelected = { [71] = 1 }, pvpTalents = { 5, 6 }, talents = { [8] = { talentID = 8, name = "Sprint" } } } })
            return idle .. "#" .. J(C_ClassTalents.GetActiveConfigID(), C_Traits.GetConfigInfo(1).name, C_Traits.GetNodeInfo(1, 10).ranksPurchased, C_Traits.GetEntryInfo(1, 20).definitionID,
                C_Traits.GetDefinitionInfo(30).spellID, C_Traits.GetTreeNodes(2)[1], C_Traits.GetTreeInfo(1, 2).ID, C_ClassTalents.GetConfigIDsBySpecID(71)[1],
                C_ClassTalents.GetLastSelectedSavedConfigID(71), #C_SpecializationInfo.GetAllSelectedPvpTalentIDs(), C_SpecializationInfo.GetTalentInfo({ talentID = 8 }).name,
                nz(C_Traits.GetNodeInfo(1, 11)))
        end, FOREVER), "returned [nil|nil|0|0|0#1|Build|1|30|99|10|2|1|1|2|Sprint|nil]")
    end)

    test("level 9 bar2: mirror timers, equipment sets, spell costs, loot method, summons, race and tooltip data come from the state", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(GetMirrorTimerProgress("BREATH")), RegionalUniqueNamesEnabled(), #C_EquipmentSet.GetEquipmentSetIDs(), #C_Spell.GetSpellPowerCost(1), C_PartyInfo.GetLootMethod() == Enum.LootMethod.Group, -- gap U14: solo answers Group on Forever 1.60.1 (measured)
                C_IncomingSummon.IncomingSummonStatus("player"), UnitRealmRelationship("player"), nz(UnitPvpClassification("player")), nz(UnitPhaseReason("player")))
            ctx.character({ mirrors = { { timer = "BREATH", value = 30000, maxvalue = 60000, scale = -1, label = "Breath" } }, equipmentSets = { [4] = { name = "Tank" }, [2] = { name = "Heal" } },
                player = { regionalNames = true, spellCosts = { [1] = { { name = "RAGE", cost = 10, type = 1 } } }, summonStatus = 1, realmRelation = 2, pvpClassification = "FlagCarrierHorde", phaseReason = 1, nextCast = 77 },
                group = { type = "party", members = { { name = "Anna" } } }, chatBubbles = { 1 }, cooldowns = { spells = { [9] = { charges = { current = 1, max = 2, start = 100, duration = 8 }, lossOfControl = { start = 5, duration = 3 } } } } })
            local c = C_Spell.GetSpellPowerCost(1)[1]
            local t = C_TooltipInfo.GetUnit("player")
            local d = C_Spell.GetSpellChargeDuration(9)
            return idle .. "#" .. J(GetMirrorTimerProgress("BREATH"), J(GetMirrorTimerInfo(2)), RegionalUniqueNamesEnabled(), table.concat(C_EquipmentSet.GetEquipmentSetIDs(), ","), c.name, c.cost, c.minCost,
                C_PartyInfo.GetLootMethod() == Enum.LootMethod.Group, C_IncomingSummon.IncomingSummonStatus("player"), UnitRealmRelationship("player"), UnitPvpClassification("player") == Enum.PvPUnitClassification.FlagCarrierHorde,
                UnitPhaseReason("player"), C_AssistedCombat.GetNextCastSpell(), #C_ChatBubbles.GetAllChatBubbles(), d:GetTotalDuration(), C_Spell.GetSpellLossOfControlCooldownInfo(9).duration,
                C_Spell.GetSpellLossOfControlCooldownInfo(10).duration, t.type, t.lines[1].leftText == UnitName("player"), nz(C_TooltipInfo.GetUnit("focus")))
        end, FOREVER), "returned [nil|false|0|0|true|0|1|nil|nil#30000|BREATH|30000|60000|-1|0|Breath|0|true|2,4|RAGE|10|10|true|1|2|true|1|77|1|8|3|0|2|true|nil]")
    end)
end
-- === end of feat/bar-defaults2 ===
for _, toc in ipairs({ ERA, FOREVER }) do
    local client = toc == ERA and "Era" or "Forever"
    test("model scenes: " .. client .. " axis vectors and Euler angles replace one another", function()
        T.eq(ok(9, function()
            local a, b = CreateFrame("ModelScene"), CreateFrame("ModelScene")
            a:SetCameraOrientationByAxisVectors(0, 0, 1, 0, -1, 0, -1, 0, 0)
            local start = J(J(a:GetCameraForward()), J(a:GetCameraRight()), J(a:GetCameraUp()))
            a:SetCameraOrientationByYawPitchRoll(math.pi / 2, 0, math.pi / 2)
            local x, y, z = a:GetCameraForward()
            local rx, ry, rz = a:GetCameraRight()
            local ux, uy, uz = a:GetCameraUp()
            return J(start, math.abs(x) < 1e-6, y, z == 0, math.abs(rz) > .99,
                math.abs(rx*ux + ry*uy + rz*uz) < 1e-6, (b:GetCameraForward()))
        end, toc), "returned [0|0|1|0|-1|0|-1|0|0|true|1|true|true|true|1]")
    end)
    test("model scenes: " .. client .. " recorded model setters update geometry state", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ screen = { models = { displays = { [77] = { animations = { [13] = true }, worldScale = 2 } },
                appearances = { [88] = { hasAttachmentPoints = true } } } } })
            local m = CreateFrame("PlayerModel")
            m:SetDisplayInfo(77)
            m:SetModelScale(3)
            m:SetTransform({}, {}, 0.5)
            m:SetModelDrawLayer("OVERLAY")
            m:UseModelCenterToTransform(true)
            local a = J(m:HasAnimation(13), m:HasAnimation(14), m:GetWorldScale(), m:IsUsingModelCenterToTransform(), m:GetModelDrawLayer())
            m:ClearTransform()
            local b = m:GetWorldScale()
            m:SetItemAppearance(88)
            local c = J(m:HasAnimation(13), m:HasAttachmentPoints())
            m:ClearModel()
            return J(a, b, c, m:HasAttachmentPoints(), m:GetDisplayInfo())
        end, toc, W.REC), "returned [true|false|3|true|OVERLAY|0|6|false|true|false|nil]")
    end)
    test("model scenes: " .. client .. " model loading and visibility are separate from eligibility", function()
        T.eq(ok(9, function(ctx)
            local m = CreateFrame("DressUpModel")
            ctx.character({ target = { name = "Visitor", modelReady = false } })
            local pending = J(m:CanSetUnit("target"), m:IsGeoReady())
            ctx.character({ target = { name = "Visitor", model = { allowed = { [4] = false }, visible = { [5] = false } } } })
            local ready = J(m:CanSetUnit("target"), m:SetUnit("target"), m:IsGeoReady())
            local slots = J(m:IsSlotAllowed(4), m:IsSlotAllowed(5), m:IsSlotVisible(5), m:IsSlotVisible(6), m:IsSlotAllowed(99))
            local denied = m:SetItemTransmogInfo({ appearanceID = 7 }, 4)
            m:ClearModel()
            return J(pending, ready, slots, denied, m:IsGeoReady())
        end, toc), "returned [false|false|true|true|true|false|true|false|true|false|2|false]")
    end)
    test("model scenes: " .. client .. " transmog snapshots, undress, equipment and actor isolation", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ equipment = { [1] = { id = 121, transmog = { base = { appearanceID = 11 }, applied = { appearanceID = 22 } } } } })
            local scene = CreateFrame("ModelScene")
            local actor = scene:CreateActor()
            actor:SetModelByUnit("player", true, true)
            local m = CreateFrame("DressUpModel")
            m:SetUnit("player")
            local info = { appearanceID = 45, secondaryAppearanceID = 55, illusionID = 65 }
            local result = m:SetItemTransmogInfo(info, 16)
            info.appearanceID = 99
            local list = m:GetItemTransmogInfoList()
            list[16].illusionID = 101
            local hit = m:GetItemTransmogInfo(16)
            local before = J(result, hit.appearanceID, hit.secondaryAppearanceID, hit.illusionID, actor:GetItemTransmogInfo(1).appearanceID)
            if m.GetItemModifiedAppearanceID then before = J(before, m:GetItemModifiedAppearanceID(16), m:GetSpellItemEnchantmentID(16)) end
            m:SetSheathed(true)
            m:UndressSlot(16)
            m:TryOn(71, "SecondaryHandSlot", 72)
            local mid = J(m:GetSheathed(), m:GetItemTransmogInfo(16) == nil, m:GetItemTransmogInfo(17).illusionID)
            m:Undress()
            m:SetSheathed(false)
            return J(before, mid, next(m:GetItemTransmogInfoList()) == nil, m:GetSheathed(), actor:GetItemTransmogInfo(1).appearanceID)
        end, toc), "returned [0|45|55|65|22" .. (toc == ERA and "|45|65" or "") .. "|true|true|72|true|false|22]")
    end)
end
for _, client in ipairs({ "era", "forever" }) do
    local function panelClient()
        T.finally(H.snapshot())
        H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
    end
    test("panel state: " .. client .. " lazy attributes stay local and do not notify handlers", function()
        panelClient()
        if H.uiSourceDir(client) then
            T.eq(UIPanelWindows.TaxiFrame.showFailedFunc, CloseTaxiMap)
        end
        local f = CreateFrame("Frame", "PanelStateTest", UIParent)
        f:Hide()
        local changes = 0
        f:SetScript("OnAttributeChanged", function() changes = changes + 1 end)
        SetUIPanelAttribute(f, "area", "left")
        T.eq(f:GetAttribute("UIPanelLayout-defined"), nil)
        local defaults = { area = "center", pushable = 2 }
        RegisterUIPanel(f, defaults)
        RegisterUIPanel(f, { area = "left" })
        ShowUIPanel(f)
        T.eq(GetUIPanel("center"), f)
        T.eq(CanOpenPanels(), false)
        SetUIPanelAttribute(f, "allowOtherPanels", 1)
        T.eq(CanOpenPanels(), true)
        T.eq(defaults.allowOtherPanels, nil)
        T.eq(f:GetAttribute("UIPanelLayout-pushable"), 2)
        HideUIPanel(f)
        T.eq(GetUIPanel("center"), nil)
        SetUIPanelAttribute(f, "area", "full")
        SetUIPanelAttribute(f, "allowOtherPanels", true)
        ShowUIPanel(f)
        T.eq(CanOpenPanels(), false)
        SetUIPanelAttribute(f, "allowOtherPanels", 1)
        T.eq(CanOpenPanels(), true)
        HideUIPanel(f)
        T.eq(GetUIPanel("fullscreen"), nil)
        T.eq(changes, 0)
    end)
    test("panel state: " .. client .. " option panels and message dialogs start closed", function()
        panelClient()
        T.eq(IsOptionFrameOpen(), nil)
        T.eq(BankFrame:IsShown(), false)
        SettingsPanel:Show()
        T.eq(IsOptionFrameOpen(), 1)
        SettingsPanel:Hide()
        T.eq(BasicMessageDialog:IsShown(), false)
        SetBasicMessageDialogText("first")
        SetBasicMessageDialogText("second")
        T.eq(BasicMessageDialog.Text:GetText(), "first")
        SetBasicMessageDialogText("forced", true)
        T.eq(BasicMessageDialog.Text:GetText(), "forced")
        BasicMessageDialog:Hide()
        local load = client == "era" and UIParentLoadAddOn or LoadAddOnWithErrorHandling
        H.stub(C_AddOns, "LoadAddOn", function(n) if n == "Good" then return true end return false, "MISSING" end)
        T.eq(load("Good"), true)
        T.eq(load("Bad"), false)
        T.ok(BasicMessageDialog:IsShown())
        T.ok(BasicMessageDialog.Text:GetText():find("Bad", 1, true))
        BasicMessageDialog:Hide()
        T.eq(load("Bad"), false)
        T.eq(BasicMessageDialog:IsShown(), false)
    end)
    test("panel state: " .. client .. " gossip uses the visible row order index", function()
        panelClient()
        local picked = {}
        H.stub(C_GossipInfo, "SelectOptionByIndex", function(i) picked[#picked + 1] = i end)
        GossipFrame.gossipOptions = { { orderIndex = 5 }, { orderIndex = 0 } }
        SelectGossipOption(1)
        GossipFrame:Show()
        SelectGossipOption(3)
        SelectGossipOption(2)
        SelectGossipOption(1)
        T.same(picked, { 0, 5 })
    end)
end
for _,toc in ipairs({ERA,FOREVER}) do
    test("plate dispatch: "..toc.." target changes reach the matching pooled unit",function()
        T.eq(ok(9,function(ctx)
            local wolf={name="Wolf",guid="Creature-0-0-0-0-1-0000000001",hostile=true}
            ctx.character({nameplates={wolf,{name="Boar",hostile=true}}})
            local a=C_NamePlate.GetNamePlateForUnit("nameplate1")
            local b=C_NamePlate.GetNamePlateForUnit("nameplate2")
            assert(a~=b and UnitGUID("nameplate1")~=UnitGUID("nameplate2"))
            ctx.character({target=wolf})
            local selected=a.UnitFrame:IsTarget() and not b.UnitFrame:IsTarget()
            ctx.character({target=false})
            local cleared=not a.UnitFrame:IsTarget()
            ctx.character({nameplates={}})
            return selected,cleared,NamePlateDriverFrame.pools:GetNumActive()
        end,toc),"returned [true, true, 0]")
    end)
end
for _,toc in ipairs({ERA,FOREVER}) do
    test("plate dispatch: "..toc.." style and size CVars refresh existing nameplates",function()
        T.eq(ok(9,function(ctx)
            ctx.character({nameplates={{name="Wolf",hostile=true}}})
            local f=C_NamePlate.GetNamePlateForUnit("nameplate1")
            local k=NamePlateConstants
            SetCVar(k.STYLE_CVAR,Enum.NamePlateStyle.Block)
            SetCVar(k.SIZE_CVAR,Enum.NamePlateSize.Huge)
            local w=C_NamePlate.GetNamePlateSize()
            local h=f.UnitFrame.CastBarsContainer.castBar:GetHeight()
            return w==(k.NAME_PLATE_WIDTH or k.NAMEPLATE_WIDTH)*1.6,h==k.LARGE_CAST_BAR_HEIGHT*1.6
        end,toc),"returned [true, true]")
    end)
end
for _,toc in ipairs({ERA,FOREVER}) do
    test("trait dispatch: "..toc.." purchase, failed purchase, rollback and commit reach frame consumers",function()
        T.eq(ok(9,function(ctx)
            ctx.character({traits={activeConfigID=4,configs={[4]={ID=4,treeIDs={7},nodes={
                [9]={ID=9,entryIDs={11},maxRanks=1,ranksPurchased=0,costs={{ID=2,amount=3}}}},
                currencies={[7]={{traitCurrencyID=2,quantity=5}}}}},
                trees={[7]={nodes={9},info={rootNodeID=9}}},entries={[11]={definitionID=12}}}})
            local events={}
            local watcher=CreateFrame("Frame")
            watcher:RegisterEvent("TRAIT_NODE_CHANGED")
            watcher:RegisterEvent("TRAIT_TREE_CURRENCY_INFO_UPDATED")
            watcher:SetScript("OnEvent",function(_,event,id)
                if event=="TRAIT_NODE_CHANGED" then
                    events[#events+1]="n"..id.."="..C_Traits.GetNodeInfo(4,id).ranksPurchased
                else
                    events[#events+1]="c"..id.."="..C_Traits.GetTreeCurrencyInfo(4,id)[1].quantity
                end
            end)
            local f=CreateFrame("Frame",nil,UIParent,"TalentFrameBaseTemplate")
            f.enableCommitCastBar=false
            f.enableCommitEndFlash=false
            f:SetConfigID(4)
            f:OnShow()
            f:GetAndCacheNodeInfo(9)
            assert(C_Traits.CanPurchaseRank(4,9))
            assert(f:PurchaseRank(9))
            assert(not C_Traits.PurchaseRank(4,9))
            assert(f:IsNodeInfoCacheDirty(9))
            f:OnUpdate()
            assert(f:GetAndCacheNodeInfo(9).ranksPurchased==1 and f:GetTreeCurrencyInfo(2).quantity==2)
            assert(f:RollbackConfig(true))
            f:OnUpdate()
            assert(f:GetAndCacheNodeInfo(9).ranksPurchased==0 and f:GetTreeCurrencyInfo(2).quantity==5)
            assert(f:PurchaseRank(9))
            assert(f:CommitConfig())
            return table.concat(events,","),f:IsCommitInProgress()
        end,toc),"returned [n9=1,c7=2,n9=0,c7=5,n9=1,c7=2, false]")
    end)
end
test("trait dispatch: Forever reports a failed class talent commit with the active config", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ traits = { activeConfigID = 4,
            configs = { [4] = { specID = 71, commitFails = true, nodes = {
                [9] = { entryIDs = { 11 }, maxRanks = 1, ranksPurchased = 0 },
            } } },
        } })
        local got = watch("CONFIG_COMMIT_FAILED", "TRAIT_CONFIG_UPDATED")
        assert(not C_ClassTalents.CommitConfig())
        assert(#got == 0)
        assert(C_Traits.PurchaseRank(4, 9))
        assert(not C_ClassTalents.CommitConfig(), "configured commit should fail")
        assert(C_Traits.ConfigHasStagedChanges(4))
        assert(C_Traits.RollbackConfig(4))
        assert(C_Traits.GetNodeInfo(4, 9).ranksPurchased == 0)
        return table.concat(got, ",")
    end, FOREVER), "returned [CONFIG_COMMIT_FAILED|4]")
end)

test("player choice panel exists only after the Forever addon loads", function()
    local source = H.uiSourceDir("forever")
    T.eq(W.withState(9, function(ctx)
        assert(not PlayerChoiceFrame and not PlayerChoiceFrameMixin and not PlayerChoiceBaseOptionTemplateMixin)
        assert(not StaticPopupDialogs.CONFIRM_PLAYER_CHOICE)
        assert(not ctx.uiSourceInstalled("PlayerChoiceFrameMixin.TryShow"))
        local name = "Blizzard_PlayerChoice"
        local observed
        local listener = CreateFrame("Frame")
        listener:RegisterEvent("ADDON_LOADED")
        listener:SetScript("OnEvent", function(_, _, addon)
            if addon == name then
                observed = PlayerChoiceFrame
                assert(type(PlayerChoiceBaseOptionTemplateMixin.Setup) == "function")
                assert(type(StaticPopupDialogs.CONFIRM_PLAYER_CHOICE.OnAccept) == "function")
            end
        end)
        C_AddOns.DisableAddOn(name)
        local loaded, reason = C_AddOns.LoadAddOn(name)
        assert(not loaded and reason == "DISABLED" and not PlayerChoiceFrame and not observed)
        assert(not PlayerChoiceBaseOptionTemplateMixin and not StaticPopupDialogs.CONFIRM_PLAYER_CHOICE)
        C_AddOns.EnableAddOn(name)
        assert(C_AddOns.LoadAddOn(name))
        local panel = assert(PlayerChoiceFrame)
        assert(observed == panel and panel:GetParent() == UIParent)
        local setup = PlayerChoiceBaseOptionTemplateMixin.Setup
        assert(type(setup) == "function" and type(StaticPopupDialogs.CONFIRM_PLAYER_CHOICE.OnAccept) == "function")
        if source then
            assert(ctx.uiSourceInstalled("PlayerChoiceBaseOptionTemplateMixin.Setup"))
            assert(PlayerChoiceFrameMixin and type(panel.TryShow) == "function" and panel.TryShow == PlayerChoiceFrameMixin.TryShow, "stock TryShow missing")
            assert(ctx.uiSourceInstalled("PlayerChoiceFrameMixin.TryShow"), "stock method attribution missing")
            panel:TryShow()
            assert(not panel:IsShown())
        end
        assert(C_AddOns.LoadAddOn(name) and PlayerChoiceFrame == panel)
        assert(PlayerChoiceBaseOptionTemplateMixin.Setup == setup)
        return panel:IsShown(), panel:GetWidth(), panel:GetHeight(), panel:GetFrameStrata(), panel:IsToplevel()
    end, FOREVER, nil, source), "returned [false, 600, 544, HIGH, true]")
    T.eq(ok(9, function()
        local loaded = C_AddOns.LoadAddOn("Blizzard_PlayerChoice")
        assert(not PlayerChoiceBaseOptionTemplateMixin and not StaticPopupDialogs.CONFIRM_PLAYER_CHOICE)
        return loaded, PlayerChoiceFrame
    end, ERA), "returned [false, nil]")
end)

test("trait dispatch: Era talent panel loads lazily, reports loaded and toggles in place",function()
    T.eq(ok(9,function(ctx)
        ctx.character({talents={canUseUI=false}})
        ToggleTalentFrame()
        assert(not PlayerTalentFrame)
        ctx.character({talents={canUseUI=true}})
        ToggleTalentFrame()
        local panel=PlayerTalentFrame
        local shown=panel:IsShown()
        ToggleTalentFrame()
        return shown,panel==PlayerTalentFrame,panel:IsShown(),C_AddOns.IsAddOnLoaded("Blizzard_TalentUI")
    end,ERA),"returned [true, true, false, true, true]")
end)
W.finish()
