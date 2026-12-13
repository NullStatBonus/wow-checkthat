-- Offline level 9: the character state model (ctx.character), the item database, registries and the C_* functions that read the state.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local J, watch, charError, withState = W.J, W.watch, W.charError, W.withState

for _,client in ipairs({"era","forever"}) do
    local function areaTest(name,fn)
        test("area map gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client),clock={start=100}})
            st.onUIFailure=function(path) error(path) end
            local layer={pois={{areaPoiID=8,name="Pass",timerSeconds=3720,hideTimerInTooltip=true},
                {areaPoiID=9,name="Gate",isTimed=true},{areaPoiID=10,name="Road"}},
                banners={{areaPoiID=8,name="Pass",atlasName="Unknown"}}}
            st.character.set({location={maps={[4]=layer}}})
            fn(st)
        end)
    end
    areaTest("timer units, static flags and missing server readings",function(st)
        local a=C_AreaPoiInfo
        local left=client=="era" and a.GetAreaPOITimeLeft or a.GetAreaPOISecondsLeft
        T.eq(left(8),client=="era" and 62 or 3720)
        T.eq(a.IsAreaPOITimed(9),true)
        T.eq(left(9),nil)
        T.eq(a.IsAreaPOITimed(10),false)
        T.eq(left(123),nil)
        T.eq(select("#",a.IsAreaPOITimed(8)),client=="era" and 1 or 2)
        if client=="forever" then T.eq(select(2,a.IsAreaPOITimed(8)),true) end
        st.advance(60)
        T.eq(left(8),client=="era" and 61 or 3660)
        T.raises(function() st.character.set({location={maps={[1]={pois={{areaPoiID=2,timerSeconds=-1}}}}}}) end,"timerSeconds")
        T.eq(left(8),client=="era" and 61 or 3660)
    end)
    areaTest("provider removes stale pins and tracks the active map",function()
        local index,events,pins=4,{},{}
        local map={GetMapID=function() return index end}
        function map:RemoveAllPinsByTemplate(name) T.eq(name,"AreaPOIPinTemplate");pins={} end
        function map:AcquirePin(name,info) T.eq(name,"AreaPOIPinTemplate");pins[#pins+1]=info end
        local p=CreateFromMixins(AreaPOIDataProviderMixin)
        function p:GetMap() return map end
        function p:RegisterEvent(k) events[k]=true end
        function p:UnregisterEvent(k) events[k]=nil end
        p:OnShow()
        T.eq(events.AREA_POIS_UPDATED,true)
        p:OnEvent("AREA_POIS_UPDATED")
        T.eq(#pins,3)
        T.eq(pins[1].dataProvider,p)
        T.eq(pins[1].areaPoiID,8)
        index=5
        p:OnEvent("OTHER")
        T.eq(#pins,3)
        p:OnEvent("AREA_POIS_UPDATED")
        T.eq(#pins,0)
        if client=="forever" then
            index=4
            p:SetBounty(41,3,2)
            T.same({p:GetBountyInfo()},{41,3,2})
            T.eq(#pins,3)
        end
        p:OnHide()
        T.eq(events.AREA_POIS_UPDATED,nil)
    end)
    areaTest("banner clears first and observes client-specific timer updates",function(st)
        local calls={}
        local map={GetMapID=function() return 4 end,TriggerEvent=function(_,...) calls[#calls+1]={...} end}
        local p=CreateFromMixins(BannerDataProvider)
        function p:GetMap() return map end
        p:RefreshAllData()
        T.eq(calls[1][1],"ClearAreaLabel")
        local row=calls[2]
        T.eq(row[1],"SetAreaLabel")
        T.eq(row[3],"Pass")
        T.eq(row[7].atlas,"Unknown")
        if client=="era" then T.eq(row[4],INVASION_TIME_FORMAT:format(1,2))
        else
            T.eq(row[4](),SecondsToTime(3720,true))
            st.advance(3700)
            T.eq(row[4](),SecondsToTime(60,true))
            st.advance(20)
            T.eq(row[4](),"")
        end
    end)
    if client=="forever" then
        areaTest("independent quest, task and area cache invalidation",function(st)
            st.character.set({quests={{id=42,title="Scout",mapID=4,x=.4,y=.7,isMapIndicatorQuest=true}}})
            local ids=GetAreaPOIsForPlayerByMapIDCached(4)
            local quests=GetQuestsOnMapCached(4)
            local tasks=GetTasksOnMapCached(4)
            T.eq(tasks[1],quests[1])
            T.eq(tasks[1].isCombatAllyQuest,false)
            T.eq(GetTasksOnMapCached(4),tasks)
            T.eq(GetQuestsOnMapCached(4),quests)
            ClearCachedQuestsForPlayer()
            T.eq(GetTasksOnMapCached(4)==tasks,false)
            T.eq(GetAreaPOIsForPlayerByMapIDCached(4),ids)
            local fresh=GetQuestsOnMapCached(4)
            ClearCachedAreaPOIsForPlayer()
            T.eq(GetQuestsOnMapCached(4),fresh)
            T.eq(GetAreaPOIsForPlayerByMapIDCached(4)==ids,false)
            local before=GetAreaPOIsForPlayerByMapIDCached(4)
            ClearCachedActivitiesForPlayer()
            T.eq(GetAreaPOIsForPlayerByMapIDCached(4)==before,false)
            T.eq(GetQuestsOnMapCached(4)==fresh,false)
            st.character.set({location={maps={}}})
            T.eq(#GetAreaPOIsForPlayerByMapIDCached(4),0)
            st.character.set({quests={}})
            T.eq(#GetQuestsOnMapCached(4),0)
            T.eq(#GetTasksOnMapCached(4),0)
        end)
        areaTest("hidden timers, explicit time and custom tooltip lines",function()
            local region=CreateFrame("Frame")
            function region:HasDisplayName() return false end
            local function show(info,custom) return AreaPoiUtil.TryShowTooltip(region,"ANCHOR_RIGHT",info,custom) end
            T.eq(show({areaPoiID=8}),false)
            T.eq(show({areaPoiID=8,secondsLeft=12,forceHideTimer=true}),false)
            local tip
            T.eq(show({areaPoiID=8,description="Gate",secondsLeft=12},function(t) tip=t end),true)
            T.eq(tip:GetOwner(),region)
            T.eq(tip:IsShown(),true)
            T.eq(tip:NumLines(),2)
        end)
    end
end

test("game events: listener replacement and removal isolate addon frames", function()
    T.eq(ok(9, function(ctx)
        local n, saved, args = 0
        local f = CreateFrame("Frame")
        f:RegisterEvent("BAG_UPDATE")
        f:SetScript("OnEvent", function() n = n + 1 end)
        local valid, why = pcall(GameEvent.RegisterInternalEvent, "NOT_A_GAME_EVENT", function() end)
        GameEvent.RegisterInternalEvents({ BAG_UPDATE = function() error("replaced") end })
        GameEvent.RegisterInternalEvent("BAG_UPDATE", function(frame, event, ...)
            saved, args = frame, J(event, select("#", ...), ...)
            GameEvent.UnregisterInternalEvent(event)
        end)
        ctx.fire("BAG_UPDATE", 1)
        ctx.fire("BAG_UPDATE", 3)
        return J(valid, tostring(why):find("unknown event") ~= nil, n, saved ~= f, saved:IsEventRegistered("BAG_UPDATE"), args)
    end, FOREVER), "returned [false|true|2|true|false|BAG_UPDATE|1|1]")
end)

test("game events: explicit startup routes login, one settings callback and GM whispers", function()
    T.eq(ok(9, function(ctx)
        local log = {}
        local function record(_, event) log[#log+1] = event end
        GameEvent.InitEvents()
        GameEvent.RegisterHardcoreEvents()
        GameEvent.HandlePlayerLogin, GameEvent.HandlePlayerEnteringWorld = record, record
        GameEvent.HandleSettingsLoaded, GameEvent.HandleGMChatWhisper = record, record
        local npe = 0
        GameEvent.CheckNPETutorial = function() npe = npe + 1 end
        ctx.fire("PLAYER_LOGIN")
        ctx.fire("PLAYER_ENTERING_WORLD", true, false)
        ctx.fire("SETTINGS_LOADED")
        ctx.fire("SETTINGS_LOADED")
        local payload = { "ignored" }
        ctx.fire("CHAT_MSG_WHISPER", unpack(payload, 1, 18))
        payload[6] = "GM"
        ctx.fire("CHAT_MSG_WHISPER", unpack(payload, 1, 18))
        return J(npe, unpack(log))
    end, FOREVER), "returned [1|PLAYER_LOGIN|PLAYER_ENTERING_WORLD|SETTINGS_LOADED|SETTINGS_LOADED|CHAT_MSG_WHISPER]")
end)

test("game events: shared routes absent from the API docs deliver without guessing a payload", function()
    T.eq(ok(9, function(ctx)
        local log = {}
        local function record(_, event) log[#log+1] = event end
        GameEvent.InitEvents()
        GameEvent.HandleBillingNagDialog = record
        GameEvent.HandleIgrBillingNagDialog = record
        GameEvent.HandleExperimentalCVarConfirmationNeeded = record
        GameEvent.HandleTrialCapReached = record
        for _, event in ipairs({"BILLING_NAG_DIALOG", "IGR_BILLING_NAG_DIALOG",
                               "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED", "TRIAL_CAP_REACHED_LEVEL"}) do
            ctx.fire(event)
        end
        return table.concat(log, ",")
    end, FOREVER), "returned [BILLING_NAG_DIALOG,IGR_BILLING_NAG_DIALOG,EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED,TRIAL_CAP_REACHED_LEVEL]")
end)

for _, toc in ipairs({ERA,FOREVER}) do
    test("event dialogs: "..toc.." prompt snapshots detach and responses consume only the chosen spell", function()
        T.eq(ok(9,function(ctx)
            local kind = Enum.ConfirmationPromptUIType
            ctx.character({player={spellConfirmations={
                {spellID=11,confirmType=kind.StaticText,text="First",duration=9},
                {spellID=12,confirmType=kind.SimpleWarning,text="Second"},
                {spellID=13,confirmType=kind.StaticText,text="Expired",duration=1}}}})
            local old = GetSpellConfirmationPromptsInfo()
            old[1].text = "changed"
            ctx.advance(2)
            local active = GetSpellConfirmationPromptsInfo()
            DeclineSpellConfirmationPrompt(12)
            DeclineSpellConfirmationPrompt(12)
            AcceptSpellConfirmationPrompt(99)
            local count = #GetSpellConfirmationPromptsInfo()
            AcceptSpellConfirmationPrompt(11)
            return J(#active,active[1].text,active[1].duration,active[2].spellID,count,#GetSpellConfirmationPromptsInfo())
        end,toc), "returned [2|First|7|12|1|0]")
    end)
    test("event dialogs: "..toc.." summon timer, eligibility and acceptance stay in sync", function()
        T.eq(ok(9,function(ctx)
            ctx.character({player={summon={timeLeft=65,summoner="Guide",areaName="Hall",canTeleport=true}}})
            local d = StaticPopup_Show("CONFIRM_SUMMON")
            local before = J(d.timeleft,d:GetButton2():IsEnabled())
            ctx.advance(1)
            local ready = J(d:GetText():find("Guide",1,true)~=nil,d:GetText():find("Hall",1,true)~=nil,
                d:GetButton1():IsEnabled(),d:GetButton2():IsEnabled())
            d:GetButton1():Click()
            return J(before,ready,C_SummonInfo.GetSummonConfirmTimeLeft(),C_IncomingSummon.IncomingSummonStatus("player")==Enum.SummonStatus.Accepted)
        end,toc), "returned [65|false|true|true|true|true|0|true]")
    end)
    test("event dialogs: "..toc.." spell text is literal and warning clicks acknowledge the spell", function()
        T.eq(ok(9,function(ctx)
            ctx.character({player={spellConfirmations={{spellID=19,confirmType=Enum.ConfirmationPromptUIType.SimpleWarning,text="25% bonus"}}}})
            local d = StaticPopup_Show("SPELL_CONFIRMATION_WARNING","25% bonus",nil,19)
            local text = d:GetText()
            d:GetButton1():Click()
            return J(text,#GetSpellConfirmationPromptsInfo())
        end,toc), "returned [25% bonus|0]")
    end)
end
test("event dialogs: Forever restores a prompt at login and dismisses it through the dialog", function()
    T.eq(ok(9,function(ctx)
        ctx.character({player={spellConfirmations={{spellID=41,confirmType=Enum.ConfirmationPromptUIType.StaticText,text="Enter?",duration=12}}}})
        GameEvent.InitEvents()
        ctx.fire("PLAYER_ENTERING_WORLD",true,false)
        local d=StaticPopup_FindVisible("SPELL_CONFIRMATION_PROMPT")
        local shown = J(d:GetText(),d.timeleft,d.data)
        ctx.advance(1)
        local timer = d:GetText():find(TIME_REMAINING,1,true)~=nil
        d:GetButton2():Click()
        return J(shown,timer,#GetSpellConfirmationPromptsInfo(),not StaticPopup_Visible("SPELL_CONFIRMATION_PROMPT"))
    end,FOREVER),"returned [Enter?|12|41|true|0|true]")
end)
test("event dialogs: Forever summon variants, teleport restrictions and cancellation", function()
    T.eq(ok(9,function(ctx)
        GameEvent.InitEvents()
        ctx.character({player={summon={timeLeft=30,reason=Enum.SummonReason.Scenario,canTeleport=false}}})
        local d=StaticPopup_FindVisible("CONFIRM_SUMMON_SCENARIO")
        ctx.advance(.1)
        local blocked=not d:GetButton1():IsEnabled()
        d:GetButton2():Click()
        local declined=C_IncomingSummon.IncomingSummonStatus("player")==Enum.SummonStatus.Declined
        ShowSummonConfirmationDialog(Enum.SummonReason.Scenario,true)
        local which=IsSummonConfirmationDialogVisible()==StaticPopup_Visible("CONFIRM_SUMMON_STARTING_AREA")
        ctx.fire("CANCEL_SUMMON")
        return J(blocked,declined,which,not IsSummonConfirmationDialogVisible())
    end,FOREVER),"returned [true|true|true|true]")
end)
test("event dialogs: Forever loot roll waits for acceptance and preserves choice", function()
    T.eq(ok(9,function(ctx)
        ctx.character({lootRolls={{item={id=2592,name="Cloth",quality=2},timeLeft=99,confirmReason="bind"}}})
        GameEvent.InitEvents()
        RollOnLoot(1,2)
        local d = StaticPopup_FindVisible("CONFIRM_LOOT_ROLL")
        local before=J(d.data,d.data2,d:GetText():find("Cloth",1,true)~=nil,#GetActiveLootRollIDs())
        d:GetButton1():Click()
        return J(before,#GetActiveLootRollIDs())
    end,FOREVER),"returned [1|2|true|1|0]")
end)
test("event dialogs: incomplete and duplicate prompt fixtures fail validation",function()
    charError({player={spellConfirmations={{spellID=12}}}}, "spellConfirmations")
    local row={spellID=1,text="prompt",confirmType=0}
    charError({player={spellConfirmations={[2]=row}}},"dense list")
    charError({player={spellConfirmations={row,row}}},"spellConfirmations")
    charError({player={summon={timeLeft=5,canTeleport=1}}},"canTeleport")
end)

test("game events: startup and resize reach real frame callbacks and preserve nested gaps", function()
    local result, run = ok(9, function(ctx)
        GameEvent.InitEvents()
        ctx.fire("VARIABLES_LOADED")
        ctx.fire("PLAYER_LOGIN")
        ctx.fire("SETTINGS_LOADED")
        local frame = CreateFrame("Frame","EventScalePanel",UIParent)
        frame:Hide()
        frame:SetSize(GetScreenWidth()*2-20,100)
        RegisterUIPanel(frame,{area="left"})
        ShowUIPanel(frame)
        ctx.fire("UI_SCALE_CHANGED")
        GameEvent.HandleGMChatWhisper(nil, "CHAT_MSG_WHISPER", "fixture message", "fixture sender")
        local scale = frame:GetScale()
        ctx.fire("PLAYER_ENTERING_WORLD", true, false)
        return J(scale, frame:IsShown(), GetUIPanel("left")==nil, not StaticPopup_Visible("RESURRECT_NO_TIMER"))
    end, FOREVER)
    T.eq(result, "returned [0.5|false|true|true]")
    local empty = {}
    for _, row in ipairs(run.emptyCalls or {}) do empty[row.name]=row end
    T.eq(empty["GameEvent.HandlePlayerEnteringWorld"], nil)
    T.eq(empty["GameEvent.HandleUiScaleChanged"], nil)
    T.eq(empty.GetSpellConfirmationPromptsInfo, nil, "the pending prompt list is modeled")
    T.ok(empty.GMChatFrame_OnWhisperFromGM, "missing whisper destination remains visible")
    T.eq(empty.GMChatFrame_OnWhisperFromGM.args, nil, "internal event calls omit payloads")
end)

test("game events: dispatched camp cancellation and quest item confirmation", function()
    T.eq(ok(9, function(ctx)
        GameEvent.InitEvents()
        ctx.fire("PLAYER_CAMPING")
        local camp = StaticPopup_FindVisible("CAMP")
        ctx.fire("LOGOUT_CANCEL")
        ctx.fire("DELETE_ITEM_CONFIRM", "Relic", Enum.ItemQuality.Rare, nil, 1, "item-7")
        local d = StaticPopup_FindVisible("DELETE_GOOD_QUEST_ITEM")
        return J(camp ~= nil, StaticPopup_FindVisible("CAMP") == nil, d and d.data.itemGUID)
    end, FOREVER), "returned [true|true|item-7]")
end)

-- === feat/l9-charstate: the character state model (tests/fake_character.lua, ctx.character) ===
-- Each area: the idle answer, then the answer with a filled state, then the level 8 answer (ctx.character needs level 9).

for _, client in ipairs({ "era", "forever" }) do
    local function menuClient(strict)
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        if strict then st.onUIFailure = function(path) error("client callback failed: "..path) end end
        return st
    end
    if client == "forever" then
        test("game event start: one-shot callbacks preserve payloads and registration order", function()
            menuClient(true)
            local trace = {}
            local function mark(...) trace[#trace+1] = J(...) end
            local frame = { UnregisterEvent = function(_, event) mark("off", event) end }
            H.stub(_G, "BehavioralMessagingTray_OnNotification", mark)
            H.stub(_G, "ArcheologyDigsiteProgressBar_OnSurveyCast", mark)
            H.stub(_G, "ChallengeModeCompleteBanner_OnChallengeModeCompleted", mark)
            GameEvent.HandleBehavioralNotification(frame, "BEHAVIORAL_NOTIFICATION", 1, nil, 2)
            GameEvent.HandleArchaeologySurveyCast(frame, "ARCHAEOLOGY_SURVEY_CAST", 3)
            GameEvent.HandleChallengeModeCompleted(frame, "CHALLENGE_MODE_COMPLETED", 4)
            T.same(trace, {"off|BEHAVIORAL_NOTIFICATION", "BEHAVIORAL_NOTIFICATION|1|nil|2",
                "ARCHAEOLOGY_SURVEY_CAST|3", "off|ARCHAEOLOGY_SURVEY_CAST",
                "CHALLENGE_MODE_COMPLETED|4", "off|CHALLENGE_MODE_COMPLETED"})
        end)

        test("game event start: packaged UI delegates receive exactly the arguments their handlers select", function()
            -- Configured source can bind private UI delegates. Exercise the packaged boundary directly.
            local handlers = {}
            assert(loadfile("tests/fake_gameevent_start.lua"))(handlers)
            menuClient(true)
            local cases = {
                AdventureMapOpen={"ShowAdventureMapFrameForFollowerType",1}, AlliedRaceOpen={"AlliedRacesFrame_TryShow",1},
                AnimaDiversionOpen={"TryShowAnimaDiversionFrame",4}, ArchaeologyToggle={"ArchaeologyFrame_ToggleUI",0},
                ArtifactEndgameRefund={"ArtifactFrame_OnTraitsRefunded",2}, ArtifactRelicForgeUpdate={"ShowArtifactRelicForgeFrame",0},
                ArtifactUpdate={"ShowArtifactFrame",0}, AuctionHouseClosed={"HideAuctionHouseFrame",0},
                BarberShopOpen={"ShowBarberShopFrame",0}, BarberShopClose={"HideBarberShopFrame",0},
                CancelSummon={"HideSummonConfirmationDialogs",0}, ChallengeModeKeystoneReceptableOpen={"ShowChallengesKeystoneFrame",0},
                ConfirmDisenchantRoll={"ConfirmDisenchantRollDialog_Show",2}, ConfirmLootRoll={"ConfirmLootRollDialog_Show",2},
                ConfirmSummon={"ShowSummonConfirmationDialog",2}, CovenantPreviewOpen={"TryShowCovenantPreviewFrame",4},
                CraftingOrdersHideCustomer={"HideProfessionsCustomerOrdersFrame",0},
            }
            local expected = {[0]="", [1]="first", [2]="first|second", [4]="first|second|nil|fourth"}
            for suffix, spec in pairs(cases) do
                local calls = {}
                H.stub(_G, spec[1], function(...) calls[#calls+1] = J(...) end)
                handlers["Handle"..suffix]({}, "event", "first", "second", nil, "fourth")
                T.same(calls, {expected[spec[2]]}, suffix)
            end
        end)

        test("game event start: missing UI delegate remains visible", function()
            local st = menuClient()
            H.stub(_G, "ShowAdventureMapFrameForFollowerType", nil)
            local failure
            st.onUIFailure = function(path) failure = path end
            local success, why = pcall(GameEvent.HandleAdventureMapOpen, nil, nil, 4)
            if success then T.eq(failure, "GameEvent.HandleAdventureMapOpen")
            else T.ok(tostring(why):find("ShowAdventureMapFrameForFollowerType")) end
        end)

        test("game event start: restricted auction closes, crafting only reports restriction", function()
            menuClient(true)
            local limited, trace = true, {}
            H.stub(_G, "GameLimitedMode_IsActive", function() return limited end)
            H.stub(UIErrorsFrame, "AddExternalErrorMessage", function(_, message) trace[#trace+1] = message end)
            H.stub(C_AuctionHouse, "CloseAuctionHouse", function() trace[#trace+1] = "close" end)
            H.stub(_G, "ShowAuctionHouseFrame", function() trace[#trace+1] = "auction" end)
            H.stub(_G, "ShowProfessionsCustomerOrdersFrame", function() trace[#trace+1] = "orders" end)
            GameEvent.HandleAuctionHouseShow()
            GameEvent.HandleCraftingOrdersShowCustomer()
            limited = false
            GameEvent.HandleAuctionHouseShow()
            GameEvent.HandleCraftingOrdersShowCustomer()
            T.same(trace, {ERR_FEATURE_RESTRICTED_TRIAL, "close", ERR_FEATURE_RESTRICTED_TRIAL, "auction", "orders"})
        end)

        test("game event start: guild handoff takes precedence and sickness time is dialog data", function()
            menuClient(true)
            local leader, level, shown = true, 1, {}
            H.stub(_G, "CheckHardcoreGuildLeadStatus", function() return leader end)
            H.stub(_G, "UnitIsDead", function() return true end)
            H.stub(_G, "ShowHardcoreGuildHandoff", function() shown[#shown+1] = "handoff" end)
            H.stub(_G, "GetReleaseTimeRemaining", function() return -1 end)
            H.stub(_G, "GetDeathStaticPopup", function() return "DEATH" end)
            H.stub(_G, "GetResSicknessDuration", function() return 60 end)
            H.stub(_G, "UnitLevel", function() return level end)
            H.stub(_G, "StaticPopup_Show", function(...) shown[#shown+1] = J(...) end)
            GameEvent.CheckPlayerEnteringWorldDeath()
            leader = false
            GameEvent.CheckPlayerEnteringWorldDeath()
            GameEvent.HandleConfirmXpLoss()
            level = Constants.LevelConstsExposed.MIN_RES_SICKNESS_LEVEL
            GameEvent.HandleConfirmXpLoss()
            T.same(shown, {"handoff", "DEATH", "XP_LOSS_NO_SICKNESS_NO_DURABILITY|60|nil|60", "XP_LOSS|60|nil|60"})
        end)

        test("game event start: enchant selection distinguishes bags and character, casts clean up dialogs", function()
            menuClient(true)
            local frame, character, trace = {}, false, {}
            local function mark(s) trace[#trace+1] = s end
            H.stub(ItemButtonUtil, "ShouldOpenBagsForEnchantSelection", function() return true end)
            H.stub(ItemButtonUtil, "ShouldOpenCharacterFrameForEnchantSelection", function() return character end)
            H.stub(ItemButtonUtil, "OpenAndFilterBags", function(owner) if frame == owner then mark("bags") end end)
            H.stub(ItemButtonUtil, "OpenAndFilterCharacterFrame", function() mark("character") end)
            H.stub(ItemButtonUtil, "ConsumePendingItemSelectionSource", function() mark("consume") end)
            H.stub(ItemButtonUtil, "TriggerEvent", mark)
            H.stub(_G, "StaticPopup_IsAnyDialogShown", function() return true end)
            H.stub(_G, "StaticPopup_Hide", mark)
            H.stub(_G, "SpellCanTargetGarrisonFollower", function() return false end)
            GameEvent.HandleEnchantSpellSelected(frame)
            character = true
            GameEvent.HandleEnchantSpellSelected(frame)
            GameEvent.HandleCurrentSpellCastChanged(frame, nil, false)
            T.same(trace, {"bags", "bags", "character", "consume", "TRADE_REPLACE_ENCHANT",
                "END_BOUND_TRADEABLE", "REPLACE_TRADESKILL_ENCHANT", "CONFIRM_FOLLOWER_UPGRADE",
                "CONFIRM_FOLLOWER_TEMPORARY_ABILITY", ItemButtonUtil.Event.ItemContextChanged})
        end)

        test("game events: variables and login load dependencies in order", function()
            menuClient(true)
            local trace, cvars = {}, {timeMgrAlarmEnabled="1", showBattlefieldMinimap="0", lastTalkedToGM="X"}
            for k, v in pairs(cvars) do SetCVar(k, v) end
            H.stub(C_ChatInfo, "AreOutgoingAddonChatMessagesRestricted", function() return false end)
            H.stub(_G, "LoadAddOnWithErrorHandling", function(addon) trace[#trace+1] = addon end)
            for _, name in ipairs({"LocalizeFrames", "BattlefieldMap_LoadUI", "CooldownBroadcaster_LoadUI",
                "RestoreGMChatFrameSession", "CheckActiveStoreForFree", "CombatLog_LoadUI"}) do
                H.stub(_G, name, function(arg) trace[#trace+1] = name..(arg or "") end)
            end
            H.stub(EventUtil, "TriggerOnVariablesLoaded", function() trace[#trace+1] = "ready" end)
            GameEvent.HandleVariablesLoaded(nil, "VARIABLES_LOADED")
            GameEvent.HandlePlayerLogin(nil, "PLAYER_LOGIN")
            T.same(trace, {"LocalizeFrames","Blizzard_TimeManager","CooldownBroadcaster_LoadUI","RestoreGMChatFrameSessionX",
                "CheckActiveStoreForFreeVARIABLES_LOADED","ready","Blizzard_TimeManager","CombatLog_LoadUI"})
        end)

        test("game events: popup arguments, bind replacement and hardcore cleanup", function()
            menuClient(true)
            local active = {}
            H.stub(_G, "StaticPopup_Show", function(d, a, b, data) active[d] = {a, b, data} end)
            H.stub(_G, "StaticPopup_Hide", function(d) active[d] = nil end)
            GameEvent.HandleEquipBindConfirm(nil, nil, 1, "A")
            GameEvent.HandleEquipBindTradeableConfirm(nil, nil, 2, "B")
            T.eq(active.EQUIP_BIND, nil)
            T.same(active.EQUIP_BIND_TRADEABLE[3], {slot=2, itemLocation="B"})
            GameEvent.HandleChannelPasswordRequest(nil, nil, "channel")
            GameEvent.HandleReplaceEnchant(nil, nil, "old", "new")
            GameEvent.HandleGossipEnterCode(nil, nil, 10)
            T.same(active.CHAT_CHANNEL_PASSWORD, {"channel",nil,"channel"})
            T.same(active.REPLACE_ENCHANT, {"old","new"})
            T.eq(active.GOSSIP_ENTER_CODE[3], 10)
            GameEvent.HandleGossipConfirmCancel()
            T.eq(active.GOSSIP_ENTER_CODE, nil)
            H.stub(C_GameRules, "IsHardcoreActive", function() return true end)
            H.stub(_G, "IsGuildLeader", function() return false end)
            GameEvent.HandleCorpseInRange()
            T.ok(active.HARDCORE_RECOVER_CORPSE)
            GameEvent.HandleCorpseOutOfRange()
            T.eq(active.HARDCORE_RECOVER_CORPSE, nil)
        end)
    end
    test("action bar controls: " .. client .. " lookup follows override visibility and its six-button limit", function()
        menuClient(true)
        T.eq(GetActionButtonForID(1), ActionButton1)
        OverrideActionBar:Show()
        T.eq(GetActionButtonForID(1), OverrideActionBarButton1)
        T.eq(GetActionButtonForID(NUM_OVERRIDE_BUTTONS), _G["OverrideActionBarButton"..NUM_OVERRIDE_BUTTONS])
        T.eq(select("#", GetActionButtonForID(NUM_OVERRIDE_BUTTONS+1)), 0)
        OverrideActionBar:Hide()
        T.eq(GetActionButtonForID(7), ActionButton7)
    end)

    test("action bar controls: " .. client .. " only the range dot controls hotkey visibility", function()
        menuClient(true)
        local hotkey = ActionButton1.HotKey
        local function color(c)
            local r, g, b = hotkey:GetVertexColor()
            T.same({r,g,b}, {c:GetRGB()})
        end
        hotkey:SetText(RANGE_INDICATOR)
        ActionButton_UpdateRangeIndicator(ActionButton1, true, false)
        color(RED_FONT_COLOR)
        ActionButton_UpdateRangeIndicator(ActionButton1, false)
        T.ok(not hotkey:IsShown())
        color(RED_FONT_COLOR)
        ActionButton_UpdateRangeIndicator(ActionButton1, true, true)
        T.ok(hotkey:IsShown())
        color(ACTIONBAR_HOTKEY_FONT_COLOR)
        hotkey:SetText("F2")
        hotkey:Hide()
        ActionButton_UpdateRangeIndicator(ActionButton1, true, false)
        T.ok(not hotkey:IsShown())
        color(RED_FONT_COLOR)
        ActionButton_UpdateRangeIndicator(ActionButton1, false)
        color(ACTIONBAR_HOTKEY_FONT_COLOR)
    end)

    test("action bar controls: " .. client .. " sorted slot ranks replace marks without clearing new actions", function()
        T.eq(ok(9, function(ctx)
            ctx.character({actionbars = {
                [7]={type="spell",id=10}, [2]={type="spell",id=10},
                [3]={type="flyout",id=10}, [4]={type="petaction",id=9},
            }})
            for _, slot in ipairs({2,3,7}) do MarkNewActionHighlight(slot) end
            UpdateOnBarHighlightMarksBySpell(10)
            local spells = J(GetOnBarHighlightMark(7), GetOnBarHighlightMark(2))
            ClearNewActionHighlight(2, true)
            -- Era has the shared UI function but no native flyout finder.
            if not C_ActionBar.FindFlyoutActionButtons then
                C_ActionBar.FindFlyoutActionButtons = function(id) if id == 10 then return {3} end end
            end
            UpdateOnBarHighlightMarksByFlyout(10)
            local flyout = J(GetOnBarHighlightMark(7), GetOnBarHighlightMark(3), GetNewActionHighlightMark(7))
            MarkNewActionHighlight(2)
            ClearNewActionHighlight(7)
            UpdateOnBarHighlightMarksByPetAction(9)
            local pet = J(GetOnBarHighlightMark(4), GetNewActionHighlightMark(2), GetNewActionHighlightMark(3))
            UpdateOnBarHighlightMarksByPetAction(99)
            local absent = GetOnBarHighlightMark(4)
            UpdateOnBarHighlightMarksBySpell(10)
            ClearOnBarHighlightMarks()
            return J(spells, flyout, pet, absent, (GetOnBarHighlightMark(2)))
        end, client == "era" and ERA or FOREVER), "returned [2|1|nil|1|true|1|nil|true|nil|nil]")
    end)

    test("action bar controls: " .. client .. " forced extra action cleanup keeps active bars and other abilities", function()
        menuClient(true)
        local c, bar = ExtraAbilityContainer, ExtraActionBarFrame
        local other = CreateFrame("Frame")
        c:AddFrame(other, ZoneAbilityFramePriority)
        T.eq(other.layoutIndex, 1)
        T.eq(c.dirty, true)
        ExtraActionBar_ForceShowIfNeeded()
        if client == "forever" then
            T.ok(not bar:IsShown())
            c:AddFrame(bar, ExtraActionButtonPriority)
            ExtraActionBar_ForceEmpty()
        end
        T.ok(bar:IsShown() and not bar.button.style:IsShown())
        T.eq(bar.button.icon:GetAlpha(), 0)
        T.eq(other.layoutIndex, 2)
        c:AddFrame(bar, ZoneAbilityFramePriority + 1)
        T.eq(bar.layoutIndex, 2)
        local active = true
        H.stub(C_ActionBar, "HasExtraActionBar", function() return active end)
        ExtraActionBar_CancelForceShow()
        T.ok(bar:IsShown())
        active = false
        ExtraActionBar_CancelForceShow()
        T.ok(not bar:IsShown() and bar.button.style:IsShown())
        T.eq(bar:GetAlpha(), 0)
        T.eq(bar.button.icon:GetAlpha(), 1)
        T.eq(bar.layoutIndex, nil)
        T.eq(other.layoutIndex, 1)
        T.eq(#c.frames, 1)
        c:RemoveFrame(other)
        T.ok(not c:IsShown())
    end)

    test("tracker gaps: " .. client .. " compact mini frame uses half height, name and absorb overlays", function()
        menuClient(true)
        local f = CreateFrame("Button", nil, UIParent, "CompactUnitFrameTemplate")
        f.healthBar:SetStatusBarTexture(111)
        f.TempMaxHealthLoss:SetStatusBarTexture(112)
        EditModeManagerFrame.GetRaidFrameWidth = function() return 110 end
        EditModeManagerFrame.GetRaidFrameHeight = function() return 62 end
        DefaultCompactMiniFrameSetup(f)
        T.eq(f.optionTable, DefaultCompactMiniFrameOptions)
        T.eq(f.powerBarUsedHeight, 0)
        T.same({f:GetSize()}, {110,31})
        T.eq(f.name:GetHeight(), 12)
        T.eq(f.healthBar:GetStatusBarTexture():GetDrawLayer(), "BORDER")
        T.eq(f.totalAbsorb.overlay, f.totalAbsorbOverlay)
        T.eq(f.overHealAbsorbGlow:GetWidth(), 16)
    end)
    if client == "forever" then
        test("tracker gaps: Forever ordered modules, fonts, opacity and pool reuse", function()
            menuClient(true)
            local m, updates = ObjectiveTrackerManager, 0
            local frame = CreateFrame("Frame")
            function frame:OnAdded(alpha) self.alpha=alpha end
            function frame:AddModule(v) self.module=v end
            function frame:HasAnyModules() return self.module ~= nil end
            function frame:RemoveAllModules() self.module=nil end
            function frame:ForEachModule(fn) if self.module then fn(self.module) end end
            function frame:SetBackgroundAlpha(alpha) self.alpha=alpha end
            function frame:Update() updates=updates+1 end
            local module = { MatchesTag=function(_, tag) return tag == "quest" end,
                EnumerateActiveBlocks=function(_, fn) fn("block") end }
            m:AssignModulesOrder({{},module})
            T.eq(module.uiOrder, 2)
            m:SetModuleContainer(module, frame)
            T.eq(m:GetContainerForModule(module), nil)
            m:AddContainer(frame)
            m:SetModuleContainer(module, frame)
            T.ok(m:HasAnyModules())
            local seen
            m:EnumerateActiveBlocksByTag("quest", function(block) seen=block end)
            T.eq(seen, "block")
            m:SetOpacity(65)
            T.eq(frame.alpha, .65)
            m:SetTextSize(11)
            m:SetTextSize(19)
            T.eq(ObjectiveTrackerLineFont:GetFontObject(), "ObjectiveTrackerFont19")
            T.eq(ObjectiveTrackerHeaderFont:GetFontObject(), "ObjectiveTrackerFont21")
            T.eq(updates, 1)
            local row, new = m:AcquireFrame(frame,"QuestObjectiveLineTemplate")
            T.ok(new and row.template == "QuestObjectiveLineTemplate")
            m:ReleaseFrame(row)
            local reused, fresh = m:AcquireFrame(frame,row.template)
            T.ok(reused == row and not fresh)
            m:RemoveAllModules()
            T.eq(m:HasAnyModules(), false)
            T.eq(updates, 2)
        end)
        test("tracker gaps: Forever tracker initializes only after world and variables events", function()
            menuClient(true)
            local m = ObjectiveTrackerManager
            EventRegistry:TriggerEvent("PLAYER_ENTERING_WORLD")
            T.eq(m:HasAnyModules(), false)
            EventRegistry:TriggerEvent("VARIABLES_LOADED")
            T.ok(m:HasAnyModules())
            T.eq(QuestObjectiveTracker:GetParent(), ObjectiveTrackerFrame)
        end)
        test("tracker gaps: Forever manager initializes main tracker and updates POI listeners", function()
            menuClient(true)
            local m = ObjectiveTrackerManager
            m:SetCanAddModules(false)
            m:Init()
            T.eq(m:HasAnyModules(), false)
            m:SetCanAddModules(true)
            m:Init()
            T.eq(m:GetContainerForModule(QuestObjectiveTracker), ObjectiveTrackerFrame)
            T.eq(QuestObjectiveTracker.uiOrder, 4)
            T.eq(#ObjectiveTrackerFrame.modules, 11)
            m:UpdateModule(QuestObjectiveTracker)
            T.ok(QuestObjectiveTracker.isDirty)
            local count = 0
            local module = {MarkDirty=function() count=count+1 end}
            SetCVar("questPOI", "0")
            T.eq(m:CanShowPOIs(module), false)
            m:OnCVarChanged("other", "1")
            T.eq(count, 0)
            EventRegistry:TriggerEvent("CVAR_UPDATE", "questPOI", "1")
            T.ok(m:CanShowPOIs(module))
            T.eq(count, 1)
            m:RemoveAllModules()
            T.eq(#ObjectiveTrackerFrame.modules, 0)
        end)
        test("tracker gaps: Forever rewards toast anchors to block and releases after callback", function()
            menuClient(true)
            local m, module, block, count = ObjectiveTrackerManager, {}, CreateFrame("Frame"), 0
            local parent = {OnAdded=function() end, AddModule=function() end, IsCollapsed=function() return false end}
            m:AddContainer(parent)
            m:SetModuleContainer(module, parent)
            m:ShowRewardsToast({}, module, block)
            T.eq(m:HasRewardsToastForBlock(block), false)
            m:ShowRewardsToast({{label="Prize",count=2,texture=123,font=GameFontNormal}}, module, block, "Earned", function() count=count+1 end)
            T.ok(m:HasRewardsToastForBlock(block))
            local function first(pool) for f in pool:EnumerateActive() do return f end end
            local toast = first(m.rewardsToastPool)
            T.eq(toast.Header:GetText(), "Earned")
            T.eq(toast:GetFrameLevel(), 1010)
            T.eq(select(2,toast:GetPoint()), block)
            T.eq(first(toast.framePool).Label:GetText(), "Prize")
            toast:OnAnimateRewardsDone()
            T.eq(count, 1)
            T.eq(m:HasRewardsToastForBlock(block), false)
        end)
        test("tracker gaps: Forever honor setting and PvP queue type reset ready dialog", function()
            menuClient(true)
            SetCVar("showHonorAsExperience", "1")
            T.ok(IsWatchingHonorAsXP())
            SetCVar("showHonorAsExperience", "0")
            T.eq(IsWatchingHonorAsXP(), false)
            local d = PVPReadyDialog
            PVPReadyDialog_Display(d, 2, "Round", false, "BATTLEGROUND", "Game", "HEALER")
            T.eq(d.activeIndex, 2)
            T.ok(d:IsShown() and d.leaveButton:IsShown() and d.roleIcon:IsShown())
            T.eq(d.roleLabel:GetText(), HEALER)
            T.eq(d.instanceInfo.name:GetText(), "Round")
            T.eq(d:GetHeight(), 210)
            StaticPopupSpecial_Hide(d)
            PVPReadyDialog_Display(d, 3, "Arena", true, "ARENA", "Match")
            T.eq(d:GetHeight(), 150)
            T.eq(d.leaveButton:IsShown(), false)
            T.eq(d.roleIcon:IsShown(), false)
            T.eq(d.instanceInfo:IsShown(), false)
            T.eq(d.enterButton:GetPoint(), "BOTTOM")
        end)
        test("tracker gaps: Forever managed anchors and bar scale follow available space", function()
            menuClient(true)
            UIParent:SetSize(1000, 800)
            MainActionBar:SetWidth(900)
            MicroButtonAndBagsBar:SetWidth(350)
            MinimapCluster:SetHeight(160)
            MainActionBar:SetUserPlaced(false)
            MicroButtonAndBagsBar:SetUserPlaced(false)
            ManageFramePositions()
            T.eq(MainActionBar:GetScale(), .8)
            T.eq(BottomManagedFrameContainer.fixedWidth, 573)
            T.eq(BottomManagedFrameContainer:GetPoint(), "BOTTOM")
            T.eq(RightManagedFrameContainer.fixedHeight, 540)
            T.eq(RightManagedFrameContainer:GetPoint(), "TOPRIGHT")
            T.eq(select(5,RightManagedFrameContainer:GetPoint()), RIGHT_CONTAINER_OFFSET_Y)
            MainActionBar:SetUserPlaced(true)
            MainActionBar:SetScale(.55)
            MultiBarBottomLeft:SetHeight(40)
            MultiBarBottomLeft:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 8)
            MultiBarBottomLeft.IsInitialized = function() return true end
            MultiBarBottomLeft.IsInDefaultPosition = function() return true end
            ManageFramePositions()
            T.eq(MainActionBar:GetScale(), .55)
            T.eq(select(5,BottomManagedFrameContainer:GetPoint()), 63)
        end)
    end
    test("unit display: " .. client .. " name rules honor focus, simplified plates and game objects", function()
        local s = menuClient(true).character.state()
        s.target = {name="Marker", guid="Creature-0-1", showName=false, gameObject=true}
        local options = {displayName=false}
        local f = {unit="target", optionTable=options, forceShowUnitName=true}
        T.eq(ShouldShowName(f), false)
        options.displayName = true
        T.ok(ShouldShowName(f))
        options.displayNameByPlayerNameRules = true
        T.eq(ShouldShowName(f), client == "era")
        f.IsSimplified = function() return true end
        T.eq(ShouldShowName(f), false)
        options.displayNameWhenSelected = true
        SetCVar("UnitNameFocused", "1")
        T.ok(ShouldShowName(f))
        f.unit = "player"
        T.eq(ShouldShowName(f), false)
    end)
    test("unit display: " .. client .. " portrait and client-specific mana or class replacement", function()
        local s = menuClient(true).character.state()
        local portrait = UIParent:CreateTexture()
        local f = {unit="player", portrait=portrait, disablePortraitMask=true}
        SetCVar("ReplaceMyPlayerPortrait", "0")
        UnitFramePortrait_Update(f)
        T.eq(s.portraits[portrait].unit, "player")
        if client == "era" then
            s.target = { powerType=0, maxPower=30 }
            T.eq(UnitHasMana("target"), 1)
            s.target.maxPower = 0
            T.eq(UnitHasMana("target"), nil)
        else
            SetCVar("ReplaceMyPlayerPortrait", "1")
            T.ok(UnitFrame_ShouldReplacePortrait(f))
            UnitFramePortrait_Update(f)
            T.eq(portrait:GetAtlas(), GetClassAtlas(select(2, UnitClass("player"))))
            f.unit = "target"
            s.target = { player=true, ai=true, class="MAGE" }
            SetCVar("ReplaceOtherPlayerPortraits", "1")
            T.eq(UnitFrame_ShouldReplacePortrait(f), false)
            s.target.ai = false
            T.ok(UnitFrame_ShouldReplacePortrait(f))
        end
    end)
    test("unit display: " .. client .. " player status combat, rest, threat and idle priority", function()
        local s = menuClient(true).character.state()
        local era = client == "era"
        local c = not era and PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual
        local attack = era and PlayerAttackIcon or c.AttackIcon
        local rest = era and PlayerRestIcon or c.PlayerRestLoop
        local status = era and PlayerStatusTexture or PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.StatusTexture
        s.rest = {resting=true}
        PlayerFrame.inCombat, PlayerFrame.onHateList = true, false
        PlayerFrame_UpdateStatus()
        T.eq(attack:IsShown(), not era)
        T.eq(rest:IsShown(), era)
        PlayerFrame.inCombat = false
        PlayerFrame_UpdateStatus()
        T.ok(rest:IsShown() and status:IsShown())
        if not era then T.ok(rest.PlayerRestLoopAnim:IsPlaying()) end
        s.rest.resting = false
        PlayerFrame.onHateList = true
        PlayerFrame_UpdateStatus()
        T.ok(attack:IsShown())
        T.eq(rest:IsShown(), false)
        PlayerFrame.onHateList = false
        PlayerFrame_UpdateStatus()
        T.eq(attack:IsShown(), false)
        T.eq(status:IsShown(), false)
        if era then
            s.player.vehicle, PlayerFrame.inCombat = true, true
            PlayerFrame_UpdateStatus()
            T.eq(attack:IsShown(), false)
        else
            T.ok(c.PlayerPortraitCornerIcon:IsShown())
            T.eq(rest.PlayerRestLoopAnim:IsPlaying(), false)
        end
    end)
    test("unit display: " .. client .. " tooltip refresh, missing unit and player help", function()
        menuClient(true)
        local f = CreateFrame("Frame", nil, UIParent)
        f.unit = "player"
        SetCVar("showNewbieTips", "0")
        UnitFrame_OnEnter(f)
        T.eq(GameTooltip:GetOwner(), f)
        T.eq(GameTooltipTextLeft1:GetText(), UnitName("player"))
        T.eq(type(f.UpdateTooltip), "function")
        if client == "forever" then
            T.eq(_G["GameTooltipTextLeft"..GameTooltip:NumLines()]:GetText(), UNIT_POPUP_RIGHT_CLICK)
        end
        f.unit = "target"
        f:UpdateTooltip()
        T.eq(f.UpdateTooltip, nil)
        if client == "era" then
            SetCVar("showNewbieTips", "1")
            UnitFrame_OnEnter(PlayerFrame)
            T.eq(GameTooltip:GetOwner(), PlayerFrame)
            T.eq(GameTooltipTextLeft1:GetText(), PARTY_OPTIONS_LABEL)
            T.eq(GameTooltipTextLeft2:GetText(), NEWBIE_TOOLTIP_PARTYOPTIONS)
        end
    end)
    test("status helpers: " .. client .. " status value and range dispatch once per change", function()
        menuClient()
        local bar, log = CreateFrame("StatusBar"), {}
        bar:SetScript("OnMinMaxChanged", function(_, lo, hi) log[#log+1] = {lo,hi} end)
        bar:SetScript("OnValueChanged", function(_, v) log[#log+1] = {v} end)
        for i = 1, 2 do bar:SetMinMaxValues(0, 80); bar:SetValue(20) end
        T.same(log, {{0,80},{20}})
    end)
    test("status helpers: " .. client .. " text bar template routes value, hover, prefix and zero updates", function()
        menuClient()
        local bar = CreateFrame("StatusBar", nil, UIParent, "TextStatusBar")
        T.eq(bar.lockShow, 0)
        T.ok(bar:IsEventRegistered("CVAR_UPDATE"))
        bar:SetBarText(bar:CreateFontString())
        bar:SetBarTextPrefix("Power")
        bar:SetBarTextZeroText("Empty")
        bar.showNumeric = true
        bar:SetMinMaxValues(0, 30)
        bar:SetValue(10)
        T.eq(bar.TextString:IsShown(), false)
        bar:GetScript("OnEnter")(bar)
        T.eq(bar.TextString:GetText(), "Power 10 / 30")
        bar:SetValue(0)
        T.eq(bar.TextString:GetText(), "Empty")
        bar:SetValue(15)
        T.eq(bar.TextString:GetText(), "Power 15 / 30")
        bar:ShowStatusBarText()
        bar:GetScript("OnLeave")(bar)
        T.eq(bar.lockShow, 1)
        T.ok(bar.TextString:IsShown())
        bar:HideStatusBarText()
        T.eq(bar.TextString:IsShown(), false)
        bar:SetForceShow(true)
        bar.showNumeric, bar.showPercentage = false, true
        bar:SetValue(1)
        T.eq(bar.TextString:GetText(), "Power 4%")
        bar.pauseUpdates = true
        bar:UpdateTextString()
        T.eq(bar:IsShown(), false)
    end)
    test("status helpers: " .. client .. " split percentages, lock settings and numeric transform", function()
        menuClient()
        local bar = Mixin(CreateFrame("StatusBar"), TextStatusBarMixin)
        bar.controlsShownState, bar.cvar, bar.textLockable = false, "statusText", true
        bar:InitializeTextStatusBar()
        bar:SetBarText(bar:CreateFontString(), bar:CreateFontString(), bar:CreateFontString())
        bar:SetBarTextPrefix("Unit")
        bar:SetMinMaxValues(0, 20)
        bar:SetValue(3)
        SetCVar("statusText", "1")
        SetCVar("statusTextDisplay", "BOTH")
        bar:TextStatusBarOnEvent("CVAR_UPDATE", "statusText", "1")
        T.eq(bar.LeftText:GetText(), "15%")
        T.eq(tostring(bar.RightText:GetText()), "3")
        T.eq(bar.TextString:IsShown(), false)
        bar.powerToken = "RAGE"
        bar:UpdateTextString()
        T.eq(bar.LeftText:IsShown(), false)
        bar.disablePercentages, bar.showPercentage = true, true
        bar.numericDisplayTransformFunc = function(v, max) return "n"..v, "m"..max end
        bar:UpdateTextString()
        T.eq(bar.TextString:GetText(), "n3 / m20")
        bar.disableMaxValue, bar.alwaysPrefix = true, true
        bar:UpdateTextString()
        T.eq(bar.TextString:GetText(), "Unit n3")
        bar.pauseUpdates = true
        bar:UpdateTextString()
        T.ok(bar:IsShown())
        T.eq(bar:GetValue(), 0)
    end)
    test("status helpers: " .. client .. " spark and overlay track fill extent and layer", function()
        menuClient()
        local bar = CreateFrame("StatusBar", nil, UIParent, "TextStatusBar")
        bar:SetSize(240, 20)
        bar:SetMinMaxValues(0, 100)
        bar:SetStatusBarTexture(1234)
        local fill = bar:GetStatusBarTexture()
        fill:SetHeight(20)
        fill:SetDrawLayer("ARTWORK", 1)
        local spark = Mixin(bar:CreateTexture(), TextStatusBarSparkMixin)
        spark:Initialize(bar)
        bar.Spark = spark
        spark:SetVisuals({atlas="test", xOffset=2, barHeight=10})
        T.ok(spark:GetIsActive())
        T.eq(spark:GetScale(), 2)
        T.eq(spark:IsShown(), false)
        bar:SetValue(50)
        T.ok(spark:IsShown())
        bar:SetMinMaxValues(0, 50)
        T.eq(spark:IsShown(), false)
        spark:SetVisuals(nil)
        T.eq(spark:GetIsActive(), false)
        local f = Mixin(CreateFrame("Frame", nil, bar), StatusBarOverlaySegmentMixin)
        f.Fill, f.FillMask, f.TiledOverlay = f:CreateTexture(), f:CreateMaskTexture(), f:CreateTexture()
        f.fillTexture, f.fillOverlays, f.tiledOverlaySize = 99, {f.TiledOverlay}, 10
        f:OnLoad()
        T.eq(f.Fill:GetTexture(), 99)
        T.eq(f:UpdateFillPosition(fill, 5, -.1), f.FillMask)
        T.eq(f.FillMask:GetWidth(), 24)
        T.eq(select(4, f.FillMask:GetPoint()), -24)
        T.eq(select(2, f.Fill:GetDrawLayer()), 2)
        T.eq(select(2, f.TiledOverlay:GetDrawLayer()), 3)
        T.eq(f:UpdateFillPosition(fill, 0), fill)
        T.eq(f:IsShown(), false)
    end)
    test("status helpers: " .. client .. " smoothed values rescale targets, clamp and reset", function()
        T.eq(ok(9, function(ctx)
            local bar = Mixin(CreateFrame("StatusBar"), SmoothStatusBarMixin)
            bar:SetMinMaxSmoothedValue(0, 100)
            bar:SetValue(0)
            bar:SetSmoothedValue(80)
            ctx.advance(1/32)
            local partial = bar:GetValue()
            bar:SetMinMaxSmoothedValue(0, 200)
            bar:ResetSmoothedValue()
            local doubled = bar:GetValue()
            bar:SetSmoothedValue(500)
            ctx.advance(1)
            local clamped = bar:GetValue()
            bar:SetSmoothedValue(0)
            bar:ResetSmoothedValue(7)
            ctx.advance(.1)
            return J(partial, doubled, clamped, bar:GetValue())
        end, client == "era" and ERA or FOREVER), "returned [37.5|160|200|7]")
    end)
    if client == "era" then
        test("status helpers: Era deferred player movement fade and restoration", function()
            T.eq(ok(9, function(ctx)
                local frame, fade = CreateFrame("Frame"), PlayerMovementFrameFader
                ctx.character({player={moving=true}})
                fade.AddDeferredFrame(frame, 0, .75)
                ctx.advance(.1)
                local start = frame:GetAlpha()
                ctx.fire("PLAYER_STARTED_MOVING")
                ctx.advance(1/32)
                local faded = frame:GetAlpha()
                fade.RemoveFrame(frame)
                return J(start, math.abs(faded - .8125) < 1/255, math.abs(frame:GetAlpha() - .75) < 1/255)
            end, ERA), "returned [1|true|true]")
        end)
    end
    test("reward alerts: " .. client .. " rolls, currency and pooled loot visuals", function()
        local state = menuClient(true).character.state()
        state.currencies.list = {{ id=81, name="Marks", icon=1234, quality=3 }}
        local q = LootAlertSystem
        local name, link = C_Item.GetItemInfo(6948)
        local forever = client == "forever"
        T.ok(q:ShowAlert(link, 3, LOOT_ROLL_TYPE_NEED, 94, nil, false, false, 0, false, false, not forever, forever))
        local f
        for frame in q.alertFramePool:EnumerateActive() do f = frame end
        local icon = forever and f.lootItem or f
        T.eq(f.ItemName:GetText(), name)
        T.eq(f.Label:GetText(), YOU_WON_LABEL)
        T.eq(f.hyperlink, link)
        T.eq(icon.Icon:GetTexture(), 134414)
        T.eq(icon.IconBorder:GetAtlas(), forever and "loottoast-itemborder-white" or "loottoast-itemborder-gold")
        T.eq(tonumber(f.RollValue:GetText()), 94)
        T.ok(f.RollTypeIcon:IsShown())
        if forever then T.eq(tonumber(icon.Count:GetText()), 3) end
        f:Hide()
        T.ok(q:ShowAlert("currency:81", 2, nil, nil, nil, true, false, 0, true))
        T.eq(f.hyperlink, "currency:81")
        T.eq(f.ItemName:GetText(), CURRENCY_QUANTITY_TEMPLATE:format(2, "Marks"))
        T.eq(icon.Icon:GetTexture(), 1234)
        T.eq(icon.IconBorder:GetAtlas(), "loottoast-itemborder-blue")
        T.ok(f.isCurrency and f.glow.suppressGlow)
        T.eq(f.RollValue:IsShown(), false)
        T.eq(f.BGAtlas:GetAtlas(), "LootToast-LessAwesome")
        f:Hide()
        T.ok(q:ShowAlert(link, 1, nil, nil, nil, false, false, 0, false, true))
        T.eq(f.Label:GetText(), ITEM_UPGRADED_LABEL)
        T.eq(f.glow.suppressGlow, nil)
        if forever then T.eq(icon.Count:IsShown(), false) end
    end)
    test("reward alerts: " .. client .. " money, upgraded and legendary item details", function()
        menuClient(true)
        local name, link = C_Item.GetItemInfo(12640)
        local function display(queue, ...)
            T.ok(queue:ShowAlert(...))
            for frame in queue.alertFramePool:EnumerateActive() do return frame end
        end
        local upgrade = display(LootUpgradeAlertSystem, link, 1, nil, 1)
        T.eq(upgrade.TitleText:GetText(), LOOTUPGRADEFRAME_TITLE:format(ITEM_QUALITY4_DESC))
        T.eq(upgrade.BaseQualityItemName:GetText(), name)
        T.eq(upgrade.UpgradeQualityItemName:GetText(), name)
        T.eq(upgrade.BaseQualityBorder:GetAtlas(), "loottoast-itemborder-green")
        T.eq(upgrade.UpgradeQualityBorder:GetAtlas(), "loottoast-itemborder-purple")
        T.eq(upgrade.Arrow5:GetAtlas(), "loottoast-arrow-purple")
        T.eq(upgrade.hyperlink, link)
        local legendary = display(LegendaryItemAlertSystem, link)
        T.eq(legendary.ItemName:GetText(), name)
        T.eq(legendary.Icon:GetTexture(), 133138)
        T.eq(legendary.hyperlink, link)
        T.ok(legendary.Background2.animIn:IsPlaying())
        T.ok(legendary.Background3.animIn:IsPlaying())
        T.eq(display(MoneyWonAlertSystem, 10052).Amount:GetText(), GetMoneyString(10052))
    end)
    test("reward alerts: " .. client .. " recipe requires a skill line and spell and stays disabled on Era", function()
        local state = menuClient(true).character.state()
        local q = NewRecipeLearnedAlertSystem
        T.eq(q:ShowAlert(780001), false)
        state.tradeskill = {skillLine=71, parentSkillLine=70, icon=770, recipes={{recipeID=780001}}}
        T.eq(q:ShowAlert(780001), false)
        T.eq(q:GetNumVisibleAlerts(), 0)
        H.stub(C_Spell, "GetSpellName", function() return "Linen" end)
        H.stub(C_Spell, "GetSpellSkillLineAbilityRank", function() return 2 end)
        T.eq(q:ShowAlert(780001, 3), client == "forever")
        T.eq(q:GetNumVisibleAlerts(), client == "forever" and 1 or 0)
        for f in q.alertFramePool:EnumerateActive() do
            T.same({f.recipeID, f.tradeSkillID, f.skillLineID}, {780001,70,71})
            T.eq(f.Icon:GetTexture(), 770)
            T.eq(f.Title:GetText(), UPGRADED_RECIPE_LEARNED_TITLE)
            T.ok(f.Name:GetText():find(TRADESKILL_RECIPE_LEVEL_RECIPE_FORMAT:format("Linen", 3), 1, true))
            T.ok(f.Name:GetText():find("toast-star-2", 1, true))
        end
    end)
    test("shared helpers: " .. client .. " grid coordinates and localized elapsed clock", function()
        menuClient()
        T.same({GetTexCoordsByGrid(3, 2, 128, 256, 32, 16)}, {.5, .75, .0625, .125})
        T.same({GetTexCoordsByGrid(1, 1, 32, 16, 32, 16)}, {0, 1, 0, 1})
        T.eq(SecondsToClock(90061.75), string.format(HOURS_MINUTES_SECONDS, 1, 1, 1))
        T.eq(SecondsToClock(-3), string.format(MINUTES_SECONDS, 0, 0))
        T.eq(SecondsToClock(73, true), string.format(HOURS_MINUTES_SECONDS, 0, 1, 13))
    end)
    test("shared helpers: " .. client .. " numeric CVar fallback keeps zero and unknown values", function()
        menuClient()
        local key = "Sound_MasterVolume"
        SetCVar(key, "0")
        T.eq(GetCVarNumberOrDefault(key), 0)
        SetCVar(key, ".25")
        T.eq(GetCVarNumberOrDefault(key), .25)
        SetCVar(key, "off")
        T.eq(GetCVarNumberOrDefault(key), 1)
        T.eq(GetCVarNumberOrDefault("CTMissingCVar"), nil)
    end)
    test("shared helpers: " .. client .. " hybrid offsets and scrolling edit text changes", function()
        menuClient()
        T.same({HybridScrollFrame_GetOffset({})}, {0, 0})
        T.same({HybridScrollFrame_GetOffset({offset=-.5})}, {-1, -.5})
        local frame = CreateFrame("ScrollFrame", nil, UIParent)
        local edit = CreateFrame("EditBox", nil, frame)
        ScrollingEdit_OnLoad(edit)
        T.same({edit.cursorOffset, edit.cursorHeight}, {0, 0})
        frame:SetHeight(40)
        frame.GetVerticalScrollRange = function() return 0 end
        ScrollingEdit_OnTextChanged(edit)
        T.ok(edit.handleCursorChange)
        frame.GetVerticalScrollRange = function() return 65 end
        ScrollingEdit_SetCursorOffsets(edit, -80, 10)
        ScrollingEdit_OnTextChanged(edit, frame)
        T.eq(frame:GetVerticalScroll(), 60)
        T.eq(edit.handleCursorChange, false)
    end)
    if client == "era" then
        test("shared helpers: Era colored list pairs condition flags with each label", function()
            menuClient()
            T.eq(select("#", BuildColoredListString()), 1)
            T.eq(BuildColoredListString(), nil)
            local function red(s) return RED_FONT_COLOR_CODE .. s .. FONT_COLOR_CODE_CLOSE end
            T.eq(BuildColoredListString("a", false, "b", true, "c"), red("a") .. ", b, " .. red("c"))
        end)
    end
    if H.uiSourceDir(client) then
        test("preset gaps: " .. client .. " packaged anchors and settings match every source preset", function()
            local undo = H.snapshot()
            T.finally(undo)
            local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
                level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
            T.eq(st.installedFrom["EditModePresetLayoutManager.GetPresetLayoutMapByIndex"], "blizzard-ui")
            local expected = {}
            for _, layout in ipairs(EditModePresetLayoutManager:GetCopyOfPresetLayouts()) do
                expected[layout.layoutIndex] = EditModePresetLayoutManager:GetPresetLayoutMapByIndex(layout.layoutIndex)
            end
            undo()
            H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
                level8 = true, level9 = true, uiSource = false })
            for id, map in pairs(expected) do T.same(EditModePresetLayoutManager:GetPresetLayoutMapByIndex(id), map) end
        end)
    end
    test("preset gaps: " .. client .. " indexed and single systems, defaults and isolated layout copies", function()
        menuClient()
        local era, m, e = client == "era", EditModePresetLayoutManager, Enum.EditModePresetLayouts
        local bar, index = Enum.EditModeSystem.ActionBar, Enum.EditModeActionBarSystemIndices.MainBar
        local layouts = m:GetCopyOfPresetLayouts()
        T.eq(#layouts, era and 2 or 3)
        T.eq(#m:GetModernSystems(), era and 31 or 59)
        T.eq(m:GetModernSystemMap(), m:GetPresetLayoutMapByIndex(e.Modern))
        T.eq(layouts[1].layoutName, LAYOUT_STYLE_MODERN)
        layouts[1].systems[1].anchorInfo.offsetY = 123456
        T.ok(m:GetModernSystems()[1].anchorInfo.offsetY ~= 123456)
        local a = m:GetDefaultSystemAnchorInfo(bar, index)
        T.eq(a.relativeTo, era and "MainMenuBarArtFrame" or "MicroMenuContainer")
        a.offsetX = 999
        T.eq(m:GetPresetLayoutSystemAnchorInfo(e.Classic, bar, index).offsetX, era and 8 or -4.5)
        local setting = Enum.EditModeActionBarSetting.IconPadding
        local settings = m:GetAllDefaultSettingsForSystem(bar, index)
        T.eq(settings[setting], era and 6 or 2)
        settings[setting] = -1
        T.eq(m:GetDefaultSettingForSystem(bar, index, setting), era and 6 or 2)
        T.eq(m:GetDefaultSystemAnchorInfo(1).point, "CENTER")
        T.same(m:GetCopyOfOverrideLayouts(), {})
        T.eq(m:GetOverrideLayoutSystemAnchorInfo(999, bar, index), nil)
        if era then T.eq(m.GetGamepadSystems, nil)
        else
            T.eq(#m:GetGamepadSystems(), 52)
            T.eq(m:GetGamepadSystemMap()[bar][index], nil)
            T.eq(layouts[3].interfaceStyle, Enum.InputDeviceInterfaceType.Gamepad)
        end
    end)
    if client == "forever" then
        test("preset gaps: Forever filter cache, labels and invalidation", function()
            local st = menuClient()
            st.character.state().bags[1] = { size = 6, slots = {} }
            OpenBag(1)
            local b, flags = ContainerFrameSettingsManager, Enum.BagSlotFlags
            local equipment, junk = flags.ClassEquipment, flags.ClassJunk
            C_Container.SetBagSlotFlag(1, equipment, true)
            T.eq(b:GetFilterFlags(1), equipment)
            b:SetFilterFlag(1, junk, true)
            T.eq(ContainerFrameUtil_GetShownFrameForID(1).FilterIcon.Icon:GetAtlas(), "bags-icon-multiple")
            T.eq(b:GenerateFilterList(1), BAG_FILTER_EQUIPMENT .. LIST_DELIMITER .. BAG_FILTER_JUNK)
            b:SetFilterFlag(1, equipment, false)
            T.eq(b:GetFilterFlags(1), junk)
            b:ClearFilterFlag(1)
            T.eq(b:GetFilterFlags(1), equipment)
            for _, id in ipairs({0, 5, Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.AccountBankTab_1}) do
                T.eq(b:GetFilterFlags(id), nil)
            end
        end)
        test("preset gaps: Forever bags reopen after change and refresh cached visibility", function()
            local st = menuClient()
            st.character.state().bags[1] = { size = 6, slots = {} }
            local b = ContainerFrameSettingsManager
            OpenBag(1)
            T.eq(#b:GetBagsShown(), 1)
            local frame = b:GetBagsShown()[1]
            T.eq(frame:GetBagID(), 1)
            b:OnBagClosed(1, frame)
            T.eq(IsBagOpen(1), false)
            T.eq(#b:GetBagsShown(), 0)
            b:CheckReopenBags()
            T.ok(IsBagOpen(1))
            EventRegistry:TriggerEvent("USE_COMBINED_BAGS_CHANGED", true)
            T.ok(b:IsUsingCombinedBags())
            T.eq(b:GetBagsShown()[1], ContainerFrameCombinedBags)
            b:OnBagContainerUpdate(ContainerFrameCombinedBags)
            T.ok(IsBagOpen(1))
            b:OnCombinedBagSettingChanged(false)
            T.ok(IsBagOpen(1))
            T.eq(ContainerFrameCombinedBags:IsShown(), false)
            CloseAllBags()
            T.eq(#b:GetBagsShown(), 0)
        end)
        test("preset gaps: Forever token and money owners move with combined bag settings", function()
            menuClient()
            local b = ContainerFrameSettingsManager
            b:OnAddonLoaded("Blizzard_TokenUI")
            b:MarkBagSetupDirty()
            b:CheckBagSetup()
            T.eq(b:GetTokenTracker(ContainerFrame1), BackpackTokenFrame)
            T.eq(b.MoneyFrameOwner, ContainerFrame1)
            T.eq(BackpackTokenFrame:GetParent(), ContainerFrame1)
            T.ok(BackpackTokenFrame.dirty)
            b:OnCombinedBagSettingChanged(true)
            b:CheckBagSetup()
            OpenBag(0)
            BackpackTokenFrame.numWatchedTokens = 1
            T.eq(b:GetTokenTrackerIfShown(ContainerFrameCombinedBags), BackpackTokenFrame)
            T.eq(b:GetTokenTracker(ContainerFrame1), nil)
            T.eq(b.MoneyFrameOwner, ContainerFrameCombinedBags)
            T.eq(BackpackTokenFrame.isCombined, true)
        end)
    end
    test("frame utility: " .. client .. " creates and specializes frames with standard scripts", function()
        menuClient()
        local u, log = FrameUtil, ""
        local parent = CreateFrame("Frame", nil, UIParent)
        local frame = u.CreateFrame(nil, parent, "UIPanelButtonTemplate")
        T.ok(frame:IsObjectType("Button"))
        T.eq(u.GetRootParent(frame), UIParent)
        T.eq(u.GetRootParent(UIParent), nil)
        local old = function() end
        frame:SetScript("OnUpdate", old)
        u.SpecializeFrameWithMixins(frame, {
            OnLoad = function() log = log .. "L" end, OnShow = function() log = log .. "S" end,
            OnHide = function() log = log .. "H" end, OnUpdate = function() end,
        }, { OnClick = function() log = log .. "C" end })
        T.eq(log, "LS")
        T.eq(frame:GetScript("OnUpdate"), old)
        frame:Click()
        frame:Hide()
        T.eq(log, "LSCH")
    end)
    test("frame utility: " .. client .. " update throttling, event batches and callback fields", function()
        menuClient()
        local u, frame = FrameUtil, CreateFrame("Frame", nil, UIParent)
        local total, events = 0, {"PLAYER_LOGIN", "ZONE_CHANGED"}
        u.RegisterUpdateFunction(frame, 1, function(f, dt) assert(f == frame) total = total + dt end)
        local tick = frame:GetScript("OnUpdate")
        tick(frame, .75)
        T.eq(total, 0)
        tick(frame, .5)
        tick(frame, .75)
        u.UnregisterUpdateFunction(frame)
        tick(frame, 1)
        T.eq(total, .5)
        T.eq(frame:GetScript("OnUpdate"), nil)
        u.RegisterFrameForEvents(frame, events)
        T.ok(frame:IsEventRegistered(events[2]))
        u.UnregisterFrameForEvents(frame, events)
        T.eq(frame:IsEventRegistered(events[2]), false)
        u.RegisterFrameForUnitEvents(frame, {"UNIT_HEALTH"}, "player", "target")
        T.ok(frame:IsEventRegistered("UNIT_HEALTH"))
        local callbacks = {}
        function frame:RegisterEventCallback(key, fn) callbacks[key] = fn end
        function frame:UnregisterEventCallback(key) callbacks[key] = nil end
        frame.handler = function() end
        u.RegisterFrameForEventCallbackFields(frame, {first = "handler"})
        u.RegisterFrameForEventCallbacks(frame, {second = tick})
        T.same(callbacks, { first=frame.handler, second=tick })
        u.UnregisterFrameForEventCallbacks(frame, {first=true, second=true})
        T.same(callbacks, {})
    end)
    test("frame utility: " .. client .. " fit, render layering, loading and outside click", function()
        menuClient()
        local u, frame = FrameUtil, CreateFrame("Frame", nil, UIParent)
        local panel = CreateFrame("Frame", nil, UIParent)
        frame:SetFrameStrata("DIALOG")
        frame:SetFrameLevel(9)
        u.SetParentMaintainRenderLayering(frame, panel)
        T.eq(frame:GetParent(), panel)
        u.RegisterForTopLevelParentChanged(frame)
        EventRegistry:TriggerEvent("UI.AlternateTopLevelParentChanged")
        T.eq(frame:GetParent(), UIParent)
        T.eq(frame:GetFrameStrata(), "DIALOG")
        T.eq(frame:GetFrameLevel(), 9)
        UIParent:SetSize(1024, 768)
        frame:SetSize(UIParent:GetWidth(), UIParent:GetHeight())
        u.UpdateScaleForFit(frame, frame:GetWidth(), 0)
        T.eq(frame:GetScale(), .5)
        u.UpdateScaleForFitSpecific(frame, 1, 1)
        T.eq(frame:GetScale(), 1)
        if client == "forever" then
            frame.GetCenter = function() return 0, UIParent:GetHeight() end
            T.eq(u.GetScreenQuadrant(frame), 3)
        else T.eq(u.GetScreenQuadrant, nil) end
        local focus, loaded = CreateFrame("Frame", nil, panel)
        H.stub(_G, "GetMouseFoci", function() return {focus} end)
        u.DialogStyleGlobalMouseDown(frame, "LeftButton", panel)
        T.ok(frame:IsShown())
        u.DialogStyleGlobalMouseDown(frame, "LeftButton")
        T.eq(frame:IsShown(), false)
        H.stub(EventUtil, "ContinueOnVariablesLoaded", function(cb) cb() end)
        u.RegisterForVariablesLoaded(frame, function(f) loaded = f end)
        T.eq(loaded, frame)
        T.raises(function() u.RegisterForVariablesLoaded(frame, function() end) end, "Cannot re-register")
    end)
    test("frame utility: " .. client .. " transition config and direction belong to each frame", function()
        menuClient()
        local frame = CreateFrame("Frame", nil, UIParent)
        local config = {distanceX=13}
        FrameUtil.InitFrameAnimTransition(frame, config)
        config.distanceX = 99
        T.eq(frame.animTransitionConfig.duration, .3)
        T.eq(frame.animTransitionConfig.hideOnAnimOut, false)
        T.same({frame:GetTranslationDeltas(AnimTransitionMixinTransitionType.SlideRight, false)}, {-13,0})
        frame:SetHeight(41)
        T.same({frame:GetTranslationDeltas(AnimTransitionMixinTransitionType.SlideBottom, true)}, {0,-41})
    end)
    test("help gaps: " .. client .. " flags, priority, duplicate tips and system filters", function()
        menuClient()
        local h, owner = HelpTip, CreateFrame("Frame", nil, UIParent)
        h:SetHelpTipsEnabled("test", false)
        T.eq(h:Show(owner, { text = "blocked" }), false)
        h:SetHelpTipsEnabled("test", true)
        T.ok(h:IsPointVertical(h.Point.BottomEdgeCenter))
        T.eq(h:IsPointVertical(h.Point.LeftEdgeCenter), false)
        T.ok(h:Show(owner, { text = "one", system = "x", systemPriority = 1 }))
        T.eq(h:Show(owner, { text = "two", system = "x", systemPriority = 1 }), false)
        T.ok(h:Show(owner, { text = "two", system = "x", systemPriority = 2 }))
        T.eq(h:IsShowing(owner, "one"), false)
        for i = 1, 2 do T.ok(h:Show(owner, { text = "note", system = "x" })) end
        T.eq(h.framePool:GetNumActive(), 2)
        h:HideAllSystem("x", "two")
        T.ok(h:IsShowingAnyInSystem("x"))
        h:HideAll(owner)
        T.eq(h:IsShowingAny(owner), false)
    end)
    test("help gaps: " .. client .. " target hide and acknowledgement callbacks respect CVars", function()
        menuClient()
        local h, owner, target, calls = HelpTip, CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent), {}
        local info = { text = "hint", system = "y", callbackArg = "arg", autoHideWhenTargetHides = true,
            cvar = "alwaysCompareItems", cvarValue = "1", checkCVars = true,
            onHideCallback = function(ack, arg, reason) table.insert(calls, {ack, arg, reason}) end,
            onAcknowledgeCallback = function(arg) table.insert(calls, arg) end }
        SetCVar(info.cvar, "0")
        T.ok(h:Show(owner, info, target))
        target:Hide()
        T.same(calls, {{false, "arg", h.HideReason.TargetHidden}})
        T.ok(h:Show(owner, info))
        h:AcknowledgeSystem("y", "hint")
        T.same(calls[2], {true, "arg", h.HideReason.Acknowledged})
        T.eq(calls[3], "arg")
        T.eq(h:Show(owner, info), false)
        h:Show(owner, { text = "last" })
        h:ForceHideAll()
        T.eq(h:IsShowingAny(owner), false)
        T.ok(h:AreHelpTipsEnabled())
    end)
    test("help gaps: " .. client .. " plate tracks tutorial, canvas and hovered tile", function()
        menuClient()
        local h, button = HelpPlate, CreateFrame("Button", nil, UIParent)
        button.mainHelpPlateButtonTooltipText = "tutorial"
        local info = { FramePos = {x=1,y=2}, FrameSize = {width=300,height=200},
            {HighLightBox={width=52,height=33,x=0,y=0}, ButtonPos={x=5,y=6}, ToolTipText="tile", ToolTipDir="UP"} }
        h.ShowTutorialTooltip(info, button)
        T.ok(h.IsShowingTutorialTooltip(info))
        T.eq(HelpPlateTooltip.Text:GetText(), "tutorial")
        h.HideTooltip()
        T.eq(h.IsShowingTutorialTooltip(info), false)
        h.Show(info, UIParent, button)
        T.ok(h.IsShowingHelpInfo(info))
        T.eq(HelpPlateCanvas:GetWidth(), 300)
        T.eq(h.GetEffectiveScale(), HelpPlateCanvas:GetEffectiveScale())
        local tile = HelpPlateCanvas:GetChildren()
        tile:GetScript("OnEnter")(tile)
        T.eq(HelpPlateTooltip.Text:GetText(), "tile")
        T.eq(HelpPlateTooltip:GetPoint(), "BOTTOM")
        h.Hide(false)
        T.eq(h.IsShowingHelpInfo(info), false)
        T.eq(HelpPlateCanvas:IsShown(), false)
    end)
    test("menu gaps: " .. client .. " tagged menu callbacks, disabled choices and owner lifetime", function()
        menuClient()
        local owner, chosen = CreateFrame("Frame", nil, UIParent)
        local manage = Menu.GetManager()
        local handle = Menu.ModifyMenu("CT_TAG", function(region, root, data)
            assert(region == owner)
            root:CreateButton("Extra", function(value, input, proxy)
                chosen = { value, input.context, input.buttonName, proxy:GetOwnerRegion() == owner }
            end, data)
        end)
        local function generate(_, root) root:SetTag("CT_TAG", 91); root:CreateTitle("Title") end
        local menu = MenuUtil.CreateContextMenu(owner, generate)
        T.eq(manage:GetOpenMenu(), menu)
        T.same(Menu.GetOpenMenuTags(), { "CT_TAG" })
        if client == "forever" then T.ok(Menu.IsMenuProxy(menu)); T.eq(Menu.IsMenuProxy(owner), false) end
        local rows = {}
        menu:EnumerateElementDescriptions(function(i, row) rows[i] = row end)
        local row = rows[2]
        T.eq(row:GetData(), 91)
        row:SetEnabled(false)
        T.eq(row:Pick(MenuInputContext.MouseButton, "LeftButton"), false)
        T.eq(chosen, nil)
        row:SetEnabled(true)
        T.ok(row:Pick(MenuInputContext.MouseButton, "RightButton"))
        T.same(chosen, { 91, MenuInputContext.MouseButton, "RightButton", true })
        T.eq(manage:IsAnyMenuOpen(), false)
        handle:Unregister()
        menu = MenuUtil.CreateContextMenu(owner, generate)
        T.eq(#menu.description.elements, 1)
        owner:Hide()
        T.eq(manage:GetOpenMenu(), nil)
        T.same(Menu.GetOpenMenuTags(), {})
    end)
    test("menu gaps: " .. client .. " variadic and ordered enum choices regenerate and route data", function()
        menuClient()
        local dd, selected = CreateFrame("DropdownButton", nil, UIParent), 1
        local function read(v) return v == selected end
        local function set(v) selected = v end
        local function label(v) return "Choice " .. v end
        local enum = { A = 1, B = 3 }
        MenuUtil.CreateEnumRadioMenu(dd, enum, label, read, set, { [1] = 2, [3] = 1 })
        local root = dd:GetMenuDescription()
        T.eq(root.elements[1]:GetData(), 3)
        T.eq(MenuUtil.GetElementText(root.elements[2]), "Choice 1")
        T.ok(dd:Pick(1))
        T.eq(selected, 3)
        dd:GenerateMenu()
        T.ok(dd:GetMenuDescription().elements[1]:IsSelected())
        local menu = MenuUtil.CreateEnumRadioContextMenu(dd, enum, label, read, set)
        T.eq(menu.description.elements[1]:GetData(), 1)
        local check = MenuUtil.CreateCheckboxContextMenu(dd, read, set, { "Check", 1 })
        local box = check.description.elements[1]
        T.eq(box:IsSelected(), false)
        T.ok(box:Pick(MenuInputContext.MouseButton, "LeftButton"))
        T.ok(box:IsSelected())
        T.eq(Menu.GetManager():GetOpenMenu(), check)
        MenuUtil.CreateCheckboxMenu(dd, read, set, { "Box", 3 })
        T.ok(dd:Pick(1))
        T.eq(selected, 3)
        MenuUtil.CreateButtonMenu(dd, { "Reset", set, 4 })
        T.ok(dd:Pick("Reset"))
        T.eq(selected, 4)
        local first = MenuUtil.CreateButtonContextMenu(dd, { "Zero", set, 0 })
        T.ok(first.description.elements[1]:Pick(MenuInputContext.MouseButton))
        T.eq(selected, 0)
        T.eq(Menu.GetManager():HandleESC(), false)
    end)
    test("stock indicator gaps: "..client.." durability separates offhand, shield and full armor warnings",function()
        local st=menuClient(true)
        if VehicleSeatIndicator then VehicleSeatIndicator:Hide() end
        if CompactArenaFrame then CompactArenaFrame:Hide() end
        if client=="era" then
            H.stub(_G,"REPAIR_ARMOR_TOOLTIP_TITLE","Repair")
            H.stub(_G,"REPAIR_ARMOR_TOOLTIP_BROKEN","Broken")
            H.stub(_G,"REPAIR_ARMOR_TOOLTIP_BREAKING","Low")
        end
        local f=DurabilityFrame
        T.ok(f:IsEventRegistered("UPDATE_INVENTORY_ALERTS"))
        st.character.set({equipment={[1]={id=1,alertStatus=1},[16]={id=2,durability=0},
            [17]={id=3,durability=0,equipLoc="INVTYPE_WEAPONOFFHAND"}}})
        f:GetScript("OnEvent")(f,"UPDATE_INVENTORY_ALERTS")
        for _,key in ipairs(st.frames.guessedKeysList or {}) do
            T.ok(not key:match("%.Layout$"),key)
        end
        if client=="forever" then
            local container,calls=BottomManagedFrameContainer,0
            getmetatable(container).__index.Layout=function(self)
                T.eq(self,container)
                calls=calls+1
            end
            f:OnEvent("UPDATE_INVENTORY_ALERTS")
            T.eq(calls,1)
        end
        T.ok(f:IsShown() and f.anyItemBroken and f.anyItemBreaking)
        T.ok(DurabilityChest:IsShown() and DurabilityWeapon:IsShown() and DurabilityOffWeapon:IsShown())
        T.eq(DurabilityShield:IsShown(),false)
        T.eq(f:GetWidth(),92)
        T.eq(select(2,DurabilityHead:GetVertexColor()),.82)
        T.eq(select(4,DurabilityChest:GetVertexColor()),.5)
        f:GetScript("OnEnter")(f)
        T.eq(GameTooltip:GetOwner(),f)
        f:GetScript("OnLeave")(f)
        T.eq(GameTooltip:IsShown(),false)
        st.character.set({equipment={[17]={id=4,equipLoc="INVTYPE_SHIELD",alertStatus=1}}})
        f:SetAlerts()
        T.eq(f.anyItemBroken,false)
        T.ok(DurabilityShield:IsShown())
        T.eq(DurabilityOffWeapon:IsShown(),false)
        T.eq(DurabilityHead:IsShown(),false)
        T.eq(f:GetWidth(),78)
        st.capi.set({gameRules={[Enum.GameRule.RepairArmorDisabled]=true}})
        f:SetAlerts()
        T.eq(f:IsShown(),false)
    end)
    test("stock indicator gaps: "..client.." durability applies dirty edit size and restores ordinary visibility on exit",function()
        menuClient(true)
        local f,key=DurabilityFrame,Enum.EditModeDurabilityFrameSetting.Size
        f.systemInfo,f.settingDisplayInfoMap={},{}
        f.dirtySettings,f.settingMap={[key]=true},{[key]={value=125,displayValue=125}}
        f:UpdateSystemSetting(key,true)
        T.eq(f:GetScale(),1.25)
        T.eq(f:IsSettingDirty(key),nil)
        f.isInEditMode,f.shouldShow=true,false
        f:UpdateShownState()
        T.ok(f:IsShown())
        f:OnEditModeExit()
        T.eq(f:IsShown(),false)
    end)
    test("stock indicator gaps: "..client.." subtitle events follow playback, subtitle settings and letterbox mode",function()
        menuClient(true)
        local f,movie=SubtitlesFrame,CreateFrame("Frame")
        T.ok(f:IsEventRegistered("SHOW_SUBTITLE"))
        movie:SetFrameLevel(15)
        SetCVar("movieSubtitle","1")
        SetCVar("movieSubtitleBackground","2")
        SetCVar("movieSubtitleBackgroundAlpha","60")
        EventRegistry:TriggerEvent("Subtitles.OnMovieCinematicPlay",movie)
        T.eq(f:GetFrameLevel(),16)
        f:GetScript("OnEvent")(f,"SHOW_SUBTITLE","Ready","Guide")
        T.eq(f.Subtitle1:GetText(),SUBTITLE_FORMAT:format("Guide","Ready"))
        T.eq(f.SubtitleBackground:GetAlpha(),.6)
        T.eq(f.SubtitleBackground:GetWidth(),math.min(800,f.Subtitle1:GetStringWidth()+20))
        f:OnEvent("SHOW_SUBTITLE","Next")
        T.eq(f.Subtitle1:GetText(),"Next")
        f:OnEvent("HIDE_SUBTITLE")
        T.eq(f.Subtitle1:IsShown(),false)
        movie.forcedAspectRatio=Enum.CameraModeAspectRatio.Cinemascope_2_Dot_4_X_1
        EventRegistry:TriggerEvent("Subtitles.OnMovieCinematicPlay",movie)
        f:OnEvent("SHOW_SUBTITLE","Wide")
        T.ok(f.Subtitle1:IsShown())
        T.eq(f.SubtitleBackground:IsShown(),false)
        EventRegistry:TriggerEvent("Subtitles.OnMovieCinematicStop")
        T.eq(f:IsShown(),false)
        SetCVar("movieSubtitle","0")
        EventRegistry:TriggerEvent("Subtitles.OnMovieCinematicPlay",movie)
        f:OnEvent("SHOW_SUBTITLE","Hidden")
        T.eq(f.Subtitle1:IsShown(),false)
    end)
    test("stock indicator gaps: "..client.." settings preview respects opacity, enabled state and category",function()
        menuClient(true)
        SetCVar("movieSubtitle","1")
        SetCVar("movieSubtitleBackground","3")
        SetCVar("movieSubtitleBackgroundAlpha","80")
        local preview
        if client=="era" then
            preview=SettingsPanel.SubtitlePreview
            H.stub(SettingsPanel,"GetCurrentCategory",function() return {name=CINEMATIC_SUBTITLES_OPTIONS_HEADER} end)
        else preview=CreateFrame("Frame",nil,UIParent,"SubtitlePreviewTemplate").Preview end
        preview:OnShow()
        T.eq(preview.PreviewFontStringBackground:GetAlpha(),.8)
        T.eq(preview.NineSlice:IsShown(),false)
        preview:UpdatePreview({subtitleBackground=1})
        T.eq(preview.PreviewFontStringBackground:GetAlpha(),0)
        if client=="era" then
            EventRegistry:TriggerEvent("Settings.CategoryChanged",{name="Other"})
            T.eq(preview:IsShown(),false)
        end
        SetCVar("movieSubtitle","0")
        preview:UpdatePreview({})
        T.eq(preview:IsShown(),false)
    end)
    test("stock indicator gaps: "..client.." expanding button updates direction before invoking callbacks",function()
        menuClient(true)
        local b=CreateFrame("Button",nil,UIParent,"UIExpandingButtonTemplate")
        local calls={}
        b:RegisterCallback(function(self,expanded)
            T.eq(self,b)
            calls[#calls+1]={expanded,self.icon:GetTexCoord()}
        end)
        b:SetLabel("Details")
        T.eq(b.Label:GetText(),"Details")
        b:SetUp(false,"RIGHT")
        b:Click()
        T.ok(b:IsCurrentlyExpanded())
        b:Update(false)
        T.eq(b:IsCurrentlyExpanded(),false)
        T.eq(#calls,3)
        T.eq(calls[1][2],SQUARE_BUTTON_TEXCOORDS.RIGHT[1])
        T.eq(calls[2][2],SQUARE_BUTTON_TEXCOORDS.LEFT[1])
        T.eq(calls[3][1],false)
    end)
    test("combat log util gaps: "..client.." colors preserve fallbacks, masks and shared highlight scratch space",function()
        menuClient(true)
        local u=CombatLogUtil
        local blue,red=CreateColor(0,.5,1,.5),CreateColor(1,0,0,1)
        local settings={colors={eventColoring={SPELL_DAMAGE=blue},unitColoring={[17]=red},
            schoolColoring={[4]=red,default=blue},defaults={spell=red}}}
        T.eq(u.GetColorByEventType("SPELL_DAMAGE",settings),blue)
        T.eq(u.GetColorByUnitType(19,settings),red)
        T.eq(u.GetColorByUnitType(1,settings),u.GetColorByEventType("unknown",settings))
        T.eq(u.GetColorBySchool(nil,settings),blue)
        T.eq(u.GetColorBySchool(32,settings),red)
        T.eq(u.WrapTextInColor("Fire",blue),"|cff007fffFire|r")
        T.eq(CombatLog_Color_ColorStringByEventType("SPELL_DAMAGE",settings),"7f007fff")
        T.eq(CombatLog_Color_ColorStringBySchool(4,settings),"ffff0000")
        T.eq(CombatLog_Color_ColorStringByUnitType(17,settings),"ffff0000")
        local tmp=u.HighlightColor(blue)
        T.eq(tmp.g,.75)
        T.eq(tmp.b,1)
        T.eq(CombatLog_Color_HighlightColorArray(red),tmp)
        T.eq(tmp.g,0)
    end)
    test("combat log util gaps: "..client.." damage modifiers use source order and zero thresholds",function()
        menuClient(true)
        local u=CombatLogUtil
        T.eq(u.GenerateDamageResultString(nil,nil,0,false,false,false,0,nil,nil,-1,0),nil)
        local expected={TEXT_MODE_A_STRING_RESULT_VULNERABILITY:format("2"),TEXT_MODE_A_STRING_RESULT_BLOCK:format("0"),
            TEXT_MODE_A_STRING_RESULT_ABSORB:format("1"),TEXT_MODE_A_STRING_RESULT_GLANCING,TEXT_MODE_A_STRING_RESULT_CRUSHING,
            TEXT_MODE_A_STRING_RESULT_OVERHEALING:format("3"),TEXT_MODE_A_STRING_RESULT_OVERKILLING:format("4"),
            TEXT_MODE_A_STRING_RESULT_OVERENERGIZE:format("5"),TEXT_MODE_A_STRING_RESULT_CRITICAL_SPELL}
        T.eq(CombatLog_String_DamageResultString(-2,0,1,true,true,true,3,nil,77,4,5),table.concat(expected," "))
        T.eq(u.GenerateDamageResultString(0),TEXT_MODE_A_STRING_RESULT_RESIST:format("0"))
        T.eq(u.GetSpellSchoolString(0),STRING_SCHOOL_UNKNOWN)
        T.eq(CombatLog_String_SchoolString(4),C_Spell.GetSchoolString(4))
        T.eq(u.GetPowerTypeString(nil),"")
        T.eq(CombatLog_String_PowerType(0),COMBAT_LOG_POWER_TYPE_STRINGS[0])
        T.eq(u.GetPowerTypeString(999),nil)
        H.stub(_G,"GetUnitPowerBarStringsByID",function(id) return "name","tooltip","cost"..id end)
        T.eq(u.GetPowerTypeString(Enum.PowerType.Alternate,20,7),"cost7")
        local mask=Enum.CombatLogObjectTarget.Raidtarget8
        T.eq(u.GetRaidTargetIcon(mask),COMBATLOG_ICON_RAIDTARGET8)
        T.eq(Blizzard_CombatLog_BitToBraceCode(mask),"{"..RAID_TARGET_8:lower().."}")
        T.eq(u.GetUnitIcon(mask+256,"source"),TEXT_MODE_A_STRING_SOURCE_ICON:format(mask,COMBATLOG_ICON_RAIDTARGET8))
        T.eq(CombatLog_String_GetIcon(mask),TEXT_MODE_A_STRING_DEST_ICON:format(mask,COMBATLOG_ICON_RAIDTARGET8))
        T.eq(u.GetUnitIcon(3),"")
    end)
    test("combat log util gaps: "..client.." event lists and quick buttons select active source and destination filters",function()
        local st=menuClient(true)
        local cfg={name="By source",hasQuickButton=true,quickButtonDisplay={solo=true},settings={showHistory=client=="forever"}}
        Blizzard_CombatLog_InitializeFilters(cfg)
        cfg.filters[1].sourceFlags={["Player-1"]=true}
        cfg.filters[2]={destFlags={["Player-1"]=true}}
        Blizzard_CombatLog_EnableEvent(cfg,"SPELL_DAMAGE","SWING_DAMAGE")
        T.ok(Blizzard_CombatLog_HasEvent(cfg,"MISS","SPELL_DAMAGE"))
        T.eq(cfg.filters[2].eventList.SWING_DAMAGE,true)
        Blizzard_CombatLog_DisableEvent(cfg,"SWING_DAMAGE")
        T.eq(cfg.filters[1].eventList.SWING_DAMAGE,false)
        T.eq(Blizzard_CombatLog_HasEvent(cfg,"SWING_DAMAGE"),nil)
        T.eq(Blizzard_CombatLog_GenerateFullEventList().SPELL_DAMAGE,true)
        local mask=next(COMBATLOG_FLAG_LIST)
        T.eq(Blizzard_CombatLog_GenerateFullFlagList(false)[mask],false)
        st.capi.set({combatLog={entries={{1,"SPELL_DAMAGE",false,"Player-1"},{2,"SWING_DAMAGE",false,"Player-1"},
            {3,"SPELL_DAMAGE",false,"Other","Name",0,0,"Player-1"},{4,"SPELL_DAMAGE",false,"Other"}}}})
        H.stub(_G,"Blizzard_CombatLog_Filters",{currentFilter=1,filters={{},cfg}})
        ChatFrame2:SetWidth(400)
        Blizzard_CombatLog_QuickButton_OnClick(2)
        T.eq(Blizzard_CombatLog_CurrentSettings,cfg)
        if client=="era" then T.eq(C_CombatLog.GetEntryCount(),2)
        else T.eq(#st.capi.get().combatLog.visible,2) end
        T.ok(cfg.onQuickBar)
        T.eq(CombatLogQuickButtonFrameButton1:GetID(),2)
        ChatFrame2:SetWidth(32)
        Blizzard_CombatLog_Update_QuickButtons()
        T.eq(cfg.onQuickBar,false)
        T.ok(CombatLogQuickButtonFrame_CustomAdditionalFilterButton:IsShown())
        SlashCmdList.COMBATLOG()
        T.ok(LoggingCombat())
        SlashCmdList.COMBATLOG()
        T.eq(LoggingCombat(),false)
    end)
    test("combat log util gaps: "..client.." stock selections and temporary unit filters keep original events",function()
        menuClient(true)
        local defaults=Blizzard_CombatLog_Filters.filters
        T.eq(#defaults,2)
        T.eq(CombatLog_Color_ColorStringBySchool(4),"ffff7f00")
        T.eq(defaults[1].filters[1].eventList.SPELL_ENERGIZE,client=="era")
        ChatFrame2:SetWidth(640)
        Blizzard_CombatLog_Update_QuickButtons()
        CombatLogQuickButtonFrameButton2:Click()
        T.eq(Blizzard_CombatLog_CurrentSettings,defaults[2])
        Blizzard_CombatLog_UnitMenuClick("BOTH","Name","Player-2")
        local temp=Blizzard_CombatLog_CurrentSettings
        T.ok(temp.isTemp)
        T.ok(temp.filters[1].destFlags["Player-2"])
        T.ok(temp.filters[2].sourceFlags["Player-2"])
        Blizzard_CombatLog_SpellMenuClick("HIDE",nil,nil,"SPELL_DAMAGE")
        T.eq(temp.filters[1].eventList.SPELL_DAMAGE,false)
        T.eq(defaults[2].filters[1].eventList.SPELL_DAMAGE,true)
        Blizzard_CombatLog_QuickButtonRightClick("REVERT",2)
        T.eq(Blizzard_CombatLog_CurrentSettings,defaults[2])
    end)
    test("combat log util gaps: "..client.." quick frame binds the combat tab and follows visibility",function()
        menuClient(true)
        local bar=CombatLogQuickButtonFrame_Custom
        ChatFrame2:Hide()
        Blizzard_CombatLog_QuickButtonFrame_OnLoad(bar)
        T.eq(bar:GetParent(),ChatFrame2Tab)
        T.ok(bar:IsEventRegistered("ADDON_LOADED"))
        Blizzard_CombatLog_QuickButtonFrame_OnEvent(bar,"ADDON_LOADED","Blizzard_CombatLog")
        T.eq(Blizzard_CombatLog_CurrentSettings,Blizzard_CombatLog_Filters.filters[1])
        ChatFrame2:Show()
        T.ok(bar:IsShown())
        T.ok(C_CombatLog.AreFilteredEventsEnabled())
        ChatFrame2:Hide()
        T.eq(bar:IsShown(),false)
        T.eq(C_CombatLog.AreFilteredEventsEnabled(),false)
    end)
    test("combat log util gaps: "..client.." history callbacks backfill in chronological order and report progress",function()
        local st=menuClient(true)
        local bar=CombatLogQuickButtonFrame_CustomProgressBar
        T.eq(COMBATLOG,ChatFrame2)
        if client=="era" then
            H.stub(_G,"Blizzard_CombatLog_CurrentSettings",{settings={}})
            local function row(i) return {i,"SWING_DAMAGE",false,"src","Speaker",0,0,"dst","Target",0,0,i} end
            st.capi.set({combatLog={entries={row(1),row(2)},limit=3}})
            Blizzard_CombatLog_Refilter()
            T.eq(COMBATLOG:GetMaxLines(),3)
            T.ok(bar:IsShown())
            T.eq(bar:GetValue(),1)
            CombatLogUpdateFrame:GetScript("OnUpdate")(CombatLogUpdateFrame)
            T.eq(CombatLogUpdateFrame:GetScript("OnUpdate"),nil)
            T.eq(bar:IsShown(),false)
            CombatLog_AddEvent(unpack(row(3)))
            T.eq(COMBATLOG:GetNumMessages(),3)
            for i=1,3 do T.ok(COMBATLOG:GetMessageInfo(i):find(tostring(i),1,true)) end
        else
            local d=CombatLogDriverFrame
            T.ok(d:IsEventRegistered("COMBAT_LOG_MESSAGE"))
            EventRegistry:TriggerEvent("OnCombatLogRefilterStarted")
            T.ok(bar:IsShown())
            d:OnEvent("COMBAT_LOG_MESSAGE_LIMIT_CHANGED",4)
            T.eq(COMBATLOG:GetMaxLines(),4)
            d:OnEvent("COMBAT_LOG_MESSAGE","new",1,0,0,Enum.CombatLogMessageOrder.Newest)
            d:OnEvent("COMBAT_LOG_MESSAGE","old",0,0,1,Enum.CombatLogMessageOrder.Oldest)
            EventRegistry:TriggerEvent("OnCombatLogRefilterUpdate",.75)
            T.eq(bar:GetValue(),.75)
            EventRegistry:TriggerEvent("OnCombatLogRefilterFinished")
            T.eq(bar:IsShown(),false)
            T.eq(COMBATLOG:GetMessageInfo(1),"old")
            T.eq(COMBATLOG:GetMessageInfo(2),"new")
            d:OnEvent("COMBAT_LOG_ENTRIES_CLEARED")
            T.eq(COMBATLOG:GetNumMessages(),0)
        end
    end)
    local function activity()
        local st=menuClient(true)
        H.clock(st)
        local members={}
        for i=1,4 do members[i]={memberID=i,guid="Player-1-"..i,name="Speaker"..i,isLocalPlayer=i==4,portrait=100+i} end
        st.capi.set({voice={communicationMode=Enum.CommunicationMode.PushToTalk,channels={
            {channelType=2,channelID=21,isActive=true,members=members},
            {channelType=3,channelID=22,members={{memberID=1,guid="Player-1-5",name="Other"}}}}}})
        return VoiceActivityManager,st
    end
    test("voice activity gaps: "..client.." speech updates volume and resumes within the release delay",function()
        local m,st=activity()
        local event="VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED"
        T.ok(m:IsEventRegistered(event))
        m:GetScript("OnEvent")(m,event,1,21,true)
        local n=m:GetShowingInternalNotificationForGuid("Player-1-1")
        T.eq(n.Name:GetText(),"Speaker1")
        T.eq(n.Portrait:GetTexture(),101)
        T.eq(n.Volume.Level1:IsShown(),false)
        m:OnEvent("VOICE_CHAT_CHANNEL_MEMBER_ENERGY_CHANGED",1,21,.8)
        T.ok(n.Volume.Level2:IsShown())
        T.eq(n.Volume.Level3:IsShown(),false)
        m:OnEvent(event,1,21,false)
        st.advance(.5)
        m:OnEvent(event,1,21,true)
        st.advance(.6)
        T.eq(m:GetShowingInternalNotificationForGuid("Player-1-1"),n)
        T.eq(m.alertNotificationList.nodeCount,1)
        m:OnEvent(event,1,21,false)
        st.advance(1)
        T.eq(m:GetShowingInternalNotificationForGuid("Player-1-1"),nil)
        T.eq(n:IsShown(),false)
    end)
    test("voice activity gaps: "..client.." push to talk takes priority and releases on key up",function()
        local m,st=activity()
        for i=1,3 do m:ShowNotifications(i,21) end
        local third=m:GetShowingInternalNotificationForGuid("Player-1-3")
        T.ok(third:IsShown())
        m:OnEvent("VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED",21,true)
        local player=m:GetShowingInternalNotificationForGuid("Player-1-4")
        T.eq(m.alertNotificationList.front,player)
        T.eq(player:GetHeight(),43)
        T.eq(player:GetAlertSystem().anchorPriority,20)
        T.eq(third:IsShown(),false)
        m:OnVoiceChannelMemberSpeakingStateChanged(4,21,false)
        st.advance(2)
        T.ok(player:IsShown())
        m:OnEvent("VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED",21,false)
        T.eq(player:IsShown(),false)
        T.ok(third:IsShown())
        m:ShowNotifications(1,22)
        m:OnEvent("VOICE_CHAT_CHANNEL_DEACTIVATED",21)
        T.eq(m.alertNotificationList.nodeCount,1)
        T.ok(m:MemberHasExistingNotification(1,22))
        m:OnEvent("VOICE_CHAT_CHANNEL_REMOVED",22)
        T.eq(m.alertNotificationList.nodeCount,0)
    end)
    test("voice activity gaps: "..client.." roster subscriptions filter channels and detach recycled rows",function()
        local m=activity()
        local row=CreateFrame("Frame")
        local notices={}
        local function subscribe(channel)
            m:RegisterFrameForVoiceActivityNotifications(row,"Player-1-1",channel,"VoiceActivityNotificationRosterTemplate","Button",
                function(owner,n) T.eq(owner,row) n:SetParent(row) n:Show() notices[#notices+1]=n end)
        end
        subscribe(22)
        m:ShowNotifications(1,21)
        T.eq(#notices,0)
        subscribe(21)
        T.eq(#notices,1)
        local icon=notices[1]
        T.eq(icon:IsAnAlert(),false)
        m:OnVoiceChatChannelMemberEnergyChanged(1,21,.9)
        T.ok(icon.Volume.Level3:IsShown())
        m:UnregisterFrameForVoiceActivityNotifications(row)
        T.eq(icon:IsShown(),false)
        T.ok(m:MemberHasExistingNotification(1,21))
        m:OnEvent("VOICE_CHAT_CHANNEL_MEMBER_REMOVED",1,21)
        m:ShowNotifications(1,21)
        T.eq(#notices,1)
    end)
    test("voice button gaps: "..client.." headset follows matching streams, pending dots and connection failures",function()
        local st=menuClient(true)
        local kind,status=Enum.ChatChannelType.Communities,Enum.VoiceChatStatusCode
        st.capi.set({voice={channels={{channelType=kind,clubId=4,streamId=8,channelID=22}}}})
        local h=CreateFrame("Frame",nil,UIParent,"VoiceChatHeadsetTemplate")
        local b,dots=h.Button,h.PendingDots.PendingAnim
        T.ok(b:IsEventRegistered("VOICE_CHAT_CHANNEL_JOINED"))
        h:SetCommunityInfo(4,{streamId=7,name="Hall"})
        T.eq(b:GetChannelName(),"Hall")
        b:OnEvent("VOICE_CHAT_PENDING_CHANNEL_JOIN_STATE",kind,4,7,true)
        T.ok(dots:IsPlaying())
        b:OnEvent("VOICE_CHAT_CHANNEL_JOINED",status.Success,22,kind,4,8)
        T.eq(b:GetVoiceChannel(),nil)
        b:OnEvent("VOICE_CHAT_PENDING_CHANNEL_JOIN_STATE",Enum.ChatChannelType.None,nil,nil,false)
        T.eq(dots:IsPlaying(),false)
        h:SetCommunityInfo(4,{streamId=8,name="Lobby"})
        T.eq(h.Transcription.Button:GetVoiceChannelID(),22)
        local clicked
        h:SetOnClickCallback(function(self) clicked=self end)
        b:Click()
        T.eq(clicked,b)
        T.eq(C_VoiceChat.GetActiveChannelID(),22)
        b:OnEvent("VOICE_CHAT_CHANNEL_ACTIVATED",22)
        T.ok(b:IsVoiceActive())
        b:OnEvent("VOICE_CHAT_ERROR",0,status.Disabled)
        T.eq(b:GetVoiceChannelID(),22)
        b:OnEvent("VOICE_CHAT_ERROR",0,status.ProxyConnectionTimeOut)
        T.eq(b:GetVoiceChannelID(),nil)
        T.eq(h.Transcription.Button:GetVoiceChannelID(),nil)
    end)
    test("voice button gaps: "..client.." stock community headset routes events to its transcription button",function()
        local st=menuClient(true)
        local kind=Enum.ChatChannelType.Communities
        st.capi.set({voice={transcriptionAllowed=true,channels={{channelType=kind,channelID=91,clubId=1,streamId=3}}}})
        SetCVar("speechToText","1")
        local h=CommunitiesFrame.VoiceChatHeadset
        h.Button:SetCommunityInfo(1,{streamId=3,name="Battle"})
        local t=h.Transcription.Button
        T.eq(t:GetVoiceChannelID(),91)
        T.eq(t:IsShown(),false)
        t:GetScript("OnEvent")(t,"VOICE_CHAT_CHANNEL_ACTIVATED",91)
        T.ok(t:IsShown())
        h.Button:GetScript("OnEvent")(h.Button,"VOICE_CHAT_CHANNEL_REMOVED",91)
        T.eq(t:GetVoiceChannelID(),nil)
        T.eq(t:IsShown(),false)
    end)
    test("voice button gaps: "..client.." transcription waits for confirmation and stops when disabled",function()
        local st=menuClient(true)
        st.capi.set({voice={transcriptionAllowed=true,channels={{channelType=2,channelID=19,isActive=true}}}})
        SetCVar("speechToText","1")
        local t=CreateFrame("Frame",nil,UIParent,"VoiceChatTranscriptionTemplate")
        local b=t.Button
        t:SetVoiceChannel(C_VoiceChat.GetChannel(19))
        T.ok(b:IsShown())
        b:Click()
        T.ok(C_VoiceChat.GetChannel(19).isTranscribing)
        T.ok(t.PendingDots.PendingAnim:IsPlaying())
        b:OnEvent("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED",20,true)
        T.ok(t.PendingDots.PendingAnim:IsPlaying())
        b:OnEvent("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED",19,true)
        T.ok(b:IsTranscriptionActive())
        T.eq(t.PendingDots.PendingAnim:IsPlaying(),false)
        SetCVar("speechToText","0")
        b:OnEvent("CVAR_UPDATE","speechToText")
        T.eq(b:IsShown(),false)
        T.eq(C_VoiceChat.GetChannel(19).isTranscribing,false)
    end)
    test("voice button gaps: "..client.." join requests distinguish login from another pending channel",function()
        menuClient(true)
        local h=CreateFrame("Frame",nil,UIParent,"VoiceChatHeadsetTemplate")
        local calls=0
        H.stub(ChannelFrame,"TryJoinVoiceChannelByType",function(_,kind,activate)
            T.eq(kind,Enum.ChatChannelType.PrivateParty)
            T.ok(activate)
            calls=calls+1
            return false
        end)
        h:SetChannelType(Enum.ChatChannelType.PrivateParty)
        h.Button:Click()
        T.eq(calls,1)
        T.eq(h.PendingDots.PendingAnim:IsPlaying(),client=="forever")
        if client=="forever" then
            H.stub(ChannelFrame,"IsVoiceChannelRequestInProgress",function() return true end)
            h.Button:Click()
            T.eq(calls,1)
            EventRegistry:TriggerEvent("ChannelFrame.VoiceChannelRequestCompleted")
            T.eq(h.PendingDots.PendingAnim:IsPlaying(),false)
            H.stub(C_SocialRestrictions,"IsAgeVerificationRestricted",function() return true end)
            h.Button:Update()
            T.ok(h.Button:IsShown())
            T.eq(h.Button:IsEnabled(),false)
        end
    end)
    test("channel frame gaps: " .. client .. " stock list refresh keeps selection and renders text roster", function()
        local st = menuClient(true)
        st.character.set({ channels={{name="Blue"}, {name="Red", roster={{name="Scout",guid="Player-1-12",moderator=true}}}} })
        local f = ChannelFrame
        f:Hide()
        f:Show()
        T.eq(f:IsEventRegistered("CHANNEL_UI_UPDATE"),true)
        f:Update()
        local list, roster = f:GetList(), f:GetRoster()
        T.eq(list:GetSelectedChannelButton():GetChannelName(),"Blue")
        local red = list:GetButtonForName("Red")
        T.ok(red.Text:GetText():find("2. Red",1,true))
        red:Click()
        T.eq(list:GetSelectedChannelButton(),red)
        f:Update()
        T.eq(roster.ChannelName:GetText(),"Red")
        T.eq(roster.count,1)
        local row
        if client=="era" then
            row=roster.ScrollFrame.buttons[1]
        else
            row=CreateFrame("Button",nil,CreateFrame("Frame",nil,roster.ScrollBox),"ChannelRosterButtonTemplate")
            roster.updateChannelRosterEntryFn(roster.opaqueChannel,1,roster.voiceChannelID,row)
        end
        T.eq(row:GetMemberName(),"Scout")
        T.eq(row:IsMemberModerator(),true)
        f:OnEvent("CHANNEL_UI_UPDATE")
        f:Update()
        T.eq(list:GetSelectedChannelButton():GetChannelID(),2)
        f:Hide()
        T.eq(f:IsEventRegistered("CHANNEL_UI_UPDATE"),false)
        T.eq(roster:IsEventRegistered("UNIT_CONNECTION"),false)
    end)
    test("channel frame gaps: " .. client .. " community headers collapse and stream focus releases on hide", function()
        local st = menuClient(true)
        st.character.set({channels={{name="Trade"}}, social={clubsEnabled=true, clubs={
            {clubId=17, name="Guild", clubType=Enum.ClubType.Guild, streams={{streamId=4,name="General",memberIds={5}}},
                members={{memberId=5,role=Enum.ClubRoleIdentifier.Owner,name="Aria",guid="Player-1-1",presence=Enum.ClubMemberPresence.Online}}}
        }}})
        local f = ChannelFrame
        f:Hide()
        f:Show()
        f:Update()
        local list = f:GetList()
        T.eq(list.buttons[1]:IsHeader(),true)
        local stream = list:GetButtonForCommunityStream(17,4)
        T.eq(stream:GetChannelName(),"General")
        T.eq(stream:ChannelSupportsVoice(),true)
        stream:Click()
        f:GetRoster():Update()
        T.eq(f.focusedClubId,17)
        T.eq(f:GetRoster().count,1)
        list.buttons[1]:Click()
        T.eq(list:GetButtonForCommunityStream(17,4),nil)
        T.eq(list:GetSelectedChannelButton():GetChannelName(),"Trade")
        f:Hide()
        T.eq(f.focusedClubId,nil)
    end)
    test("channel frame gaps: " .. client .. " login queues voice commands and clears failed requests", function()
        menuClient(true)
        local f, calls = ChannelFrame, 0
        local status = Enum.VoiceChatStatusCode
        H.stub(C_VoiceChat,"IsLoggedIn",function() return false end)
        H.stub(C_VoiceChat,"Login",function() return status.OperationPending end)
        local function command() calls=calls+1 end
        f:TryExecuteCommand(command)
        f:TryExecuteCommand(command)
        T.eq(calls,0)
        T.eq(#f.queuedVoiceChannelCommands,client=="era" and 2 or 1)
        f:OnEvent("VOICE_CHAT_LOGIN",status.Success)
        T.eq(calls,client=="era" and 2 or 1)
        T.eq(f.queuedVoiceChannelCommands,nil)
        f:TryExecuteCommand(command)
        f:OnEvent("VOICE_CHAT_LOGIN",status.OperationPending)
        T.eq(f.queuedVoiceChannelCommands,nil)
        T.eq(calls,client=="era" and 2 or 1)
    end)
    test("chat config gaps: " .. client .. " subscriptions follow the selected window across every message panel", function()
        menuClient(true)
        CURRENT_CHAT_FRAME_ID = 4
        for _, list in ipairs({ CHAT_CONFIG_CHAT_LEFT, CHAT_CONFIG_CHAT_CREATURE_LEFT,
            CHAT_CONFIG_OTHER_COMBAT, CHAT_CONFIG_OTHER_PVP, CHAT_CONFIG_OTHER_SYSTEM }) do
            local row = list[1]
            local group = list == CHAT_CONFIG_OTHER_PVP and "BG_HORDE" or row.type
            T.eq(row.checked(), false)
            row.func(nil, true)
            T.eq(row.checked(), true)
            T.eq(GetChatWindowMessages(4), group)
            T.ok(ChatFrame4:IsEventRegistered(ChatTypeGroup[group][1]))
            CURRENT_CHAT_FRAME_ID = 5
            T.eq(row.checked(), false)
            CURRENT_CHAT_FRAME_ID = 4
            row.func(nil, false)
            T.eq(row.checked(), false)
            T.eq(select("#", GetChatWindowMessages(4)), 0)
        end
        local voice = CHAT_CONFIG_CHAT_LEFT[#CHAT_CONFIG_CHAT_LEFT]
        T.eq(voice.type, "VOICE_TEXT")
        voice.func(nil, true)
        T.ok(ChatFrame4:IsEventRegistered("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED"))
        voice.func(nil, false)
        T.eq(ChatFrame4:IsEventRegistered("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED"), false)
    end)
    test("chat config gaps: " .. client .. " stock chat checkbox, color and account restrictions", function()
        local st = menuClient(true)
        CURRENT_CHAT_FRAME_ID = 4
        local panel = ChatConfigFrame
        ChatConfigChatSettings_OnShow()
        local button = ChatConfigChatSettingsLeftCheckbox1Check
        T.eq(button:GetChecked(), false)
        button:SetChecked(true)
        button:Click()
        T.eq(GetChatWindowMessages(4), "SAY")
        CURRENT_CHAT_FRAME_ID = 5
        ChatConfigChatSettings_OnShow()
        T.eq(button:GetChecked(), false)
        local r, g, b, group = GetMessageTypeColor("SAY")
        T.eq(group, ChatTypeGroup.SAY)
        T.same({r,g,b}, {ChatTypeInfo.SAY.r, ChatTypeInfo.SAY.g, ChatTypeInfo.SAY.b})
        st.capi.set({social={canReceive=false}})
        T.eq(CHAT_CONFIG_CHAT_LEFT[1].disabled(), client=="forever")
        st.capi.set({social={disabled=true}})
        ChatConfigFrame_ReplaceChatConfigLeftTooltips(true)
        ChatConfigChatSettings_OnShow()
        T.eq(button:IsEnabled(), false)
        T.eq(button.tooltip, RESTRICT_CHAT_CONFIG_TOOLTIP:format(RESTRICT_CHAT_CONFIG_ENABLE))
        ChatConfigFrame_ReplaceChatConfigLeftTooltips(false)
        T.eq(CHAT_CONFIG_CHAT_LEFT[1].tooltip, nil)
        T.eq(panel.DefaultButton:IsShown(), true)
    end)
    test("chat config gaps: " .. client .. " channel holes, current subscriptions and separate speech settings", function()
        local st = menuClient(true)
        CURRENT_CHAT_FRAME_ID = 4
        st.character.set({channels={{name="Blue"},{name="Red"}}})
        CreateChatChannelList(ChatConfigChannelSettings, 1, "Blue", false, 3, "Red", false)
        local channels = CHAT_CONFIG_CHANNEL_LIST
        T.eq(channels[2].isBlank, true)
        T.eq(channels[3].type, "CHANNEL3")
        local button = CreateFrame("CheckButton")
        button:SetID(3)
        channels[3].func(button, true)
        T.ok(ChatFrame4:ContainsChannel("Red"))
        CreateChatTextToSpeechChannelList(ChatConfigTextToSpeechChannelSettings, 1, "Blue", false, 3, "Red", false)
        T.eq(CHAT_CONFIG_TEXT_TO_SPEECH_CHANNEL_LIST[2].isBlank, true)
        CHAT_CONFIG_TEXT_TO_SPEECH_CHANNEL_LIST[3].func(button, true)
        local info = C_ChatInfo.GetChannelInfoFromIdentifier("Red")
        T.eq(C_TTSSettings.GetChannelEnabled(info), true)
        channels[3].func(button, false)
        T.eq(ChatFrame4:ContainsChannel("Red"), false)
        T.eq(C_TTSSettings.GetChannelEnabled(info), true)
    end)
    test("chat config gaps: " .. client .. " channel moves refresh visible rows and preserve boundary order", function()
        local st = menuClient(true)
        CURRENT_CHAT_FRAME_ID = 4
        local panel = ChatConfigFrame
        st.character.set({channels={{name="Blue"},{name="Red"}}})
        ChatConfigChannelSettings_OnShow()
        T.eq(CHAT_CONFIG_CHANNEL_LIST[1].channelName, "Blue")
        ChatConfigChannelSettings_MoveChannelUp(1)
        T.eq(CHAT_CONFIG_CHANNEL_LIST[1].channelName, "Blue")
        ChatConfigChannelSettings_MoveChannelDown(1)
        T.eq(CHAT_CONFIG_CHANNEL_LIST[1].channelName, "Red")
        T.eq(ChatConfigChannelSettingsLeftCheckbox1CheckText:GetText(), "1.Red")
        ChatConfigChannelSettings_MoveChannelDown(2)
        T.eq(CHAT_CONFIG_CHANNEL_LIST[2].channelName, "Blue")
        ChatConfigChannelSettings_MoveChannelUp(2)
        T.eq(CHAT_CONFIG_CHANNEL_LIST[1].channelName, "Blue")
        ChatConfigTextToSpeechChannelSettings_OnShow()
        T.eq(panel.DefaultButton:IsShown(), false)
        T.eq(TextToSpeechDefaultButton:IsShown(), true)
        ChatConfigOtherSettings_OnShow()
        T.eq(panel.DefaultButton:IsShown(), true)
        if client=="forever" then
            T.eq(ChatConfigOtherSettingsAdditionalColorsSwatch1ColorSwatch.type, CHAT_CONFIG_ADDITIONAL_COLORS[1].type)
        end
    end)
    test("dropdown button gaps: " .. client .. " recursive navigation ignores disabled and excluded radios", function()
        menuClient(true)
        local d = CreateFrame("DropdownButton", nil, UIParent)
        local value, context, updates = 2, nil, 0
        local function read(id) return id == value end
        local function write(id, input) value, context = id, input.context end
        d:RegisterCallback(DropdownButtonMixin.Event.OnUpdate, function(_, prev, nextRow, selected)
            updates = updates + 1
            d.prev, d.nextRow, d.selected = prev, nextRow, selected
        end, d)
        d:SetupMenu(function(_, root)
            root:CreateRadio("One", read, write, 1)
            local group = root:CreateButton("Group")
            group:CreateRadio("Two", read, write, 2)
            group:CreateRadio("Disabled", read, write, 3):SetEnabled(false)
            group:CreateRadio("Ignored", read, write, 4):SetSelectionIgnored()
            root:CreateRadio("Five", read, write, 5)
        end)
        local prev, nextRow, selected = d:CollectSelectionData()
        T.eq(prev:GetData(), 1)
        T.eq(nextRow:GetData(), 5)
        T.eq(#selected, 1)
        T.eq(d.selected[1], selected[1])
        T.eq(d.prev, prev)
        T.eq(d.nextRow, nextRow)
        T.eq(d:HasAnyRadioDescriptions(), true)
        if client == "forever" then T.eq(d:HasOnlyRadioDescriptions(), true) end
        d:GetMenuDescription():CreateCheckbox("Check", function() return true end, function() end)
        T.eq(updates, 2)
        if client == "forever" then T.eq(d:HasOnlyRadioDescriptions(), false) end
        d:Rotate(true)
        T.eq(value, 5)
        T.eq(context, MenuInputContext.MouseWheel)
        d:Increment()
        T.eq(value, 5)
        d:Rotate(false)
        T.eq(value, 2)
    end)
    test("dropdown button gaps: " .. client .. " registration refreshes an open menu without closing it", function()
        menuClient(true)
        local d, calls = CreateFrame("DropdownButton", nil, UIParent), 0
        d:SetWidth(123)
        d:EnableRegenerateOnResponse()
        d:SetupMenu(function(_, root)
            calls = calls + 1
            root:CreateCheckbox("Toggle " .. calls, function() return false end, function() end)
        end)
        T.eq(d:GetMenuDescription():GetMinimumWidth(), 123)
        d:SetMenuOpen(true)
        local menu = Menu.GetManager():GetOpenMenu()
        T.eq(calls, 2)
        local oldRow = menu.rows[1]
        oldRow:Click()
        T.eq(calls, 3)
        T.eq(menu, Menu.GetManager():GetOpenMenu())
        T.eq(menu.description, d:GetMenuDescription())
        T.eq(menu.rows[1].description.text, "Toggle 3")
        T.eq(oldRow:IsShown(), false)
        d:ClearMenuState()
        T.eq(d:IsMenuOpen(), false)
        T.eq(d:HasElements(), false)
        T.eq(d:GetMenuDescription(), nil)
        T.eq(d.menuGenerator, nil)
    end)
    test("dropdown button gaps: " .. client .. " intrinsic mouse scripts, wheel throttle and sibling routing", function()
        menuClient(true)
        local parent = CreateFrame("Frame")
        local d, value = CreateFrame("DropdownButton", nil, parent), 1
        parent.Drop = d
        local proxy = Mixin(CreateFrame("Button", nil, parent), DropdownButtonProxyMixin)
        proxy.routeToSibling = "Drop"
        d:SetupMenu(function(_, root)
            for i = 1, 3 do
                root:CreateRadio(tostring(i), function(id) return id == value end, function(id) value = id end, i)
            end
        end)
        T.eq(proxy:GetRouteSibling(), d)
        T.eq(d:HandlesGlobalMouseEvent("RightButton", "GLOBAL_MOUSE_DOWN"), false)
        T.eq(proxy:HandlesGlobalMouseEvent("LeftButton", "GLOBAL_MOUSE_DOWN"), true)
        local wheel = d:GetScript("OnMouseWheel")
        wheel(d, -1)
        wheel(d, -1)
        T.eq(value, 2)
        d:GetScript("OnUpdate")(d)
        wheel(d, -1)
        T.eq(value, 3)
        d.canOpenOnEnter = true
        proxy:OnEnter()
        T.eq(d:IsMenuOpen(), true)
        proxy:OnMouseDown("LeftButton")
        T.eq(d:IsMenuOpen(), false)
        d:Disable()
        d:GetScript("OnMouseDown")(d, "LeftButton")
        T.eq(d:IsMenuOpen(), false)
    end)
    test("menu gaps: " .. client .. " dropdown regenerates tags and closes through manager", function()
        menuClient()
        local dd, manager = CreateFrame("DropdownButton", nil, UIParent), Menu.GetManager()
        local value = 1
        dd:SetupMenu(function(_, root)
            root:SetTag("CT_DROPDOWN", value)
            root:CreateButton("Value " .. value, function() end)
        end)
        local registration = Menu.ModifyMenu("CT_DROPDOWN", function(_, root, n) root:CreateTitle("Added " .. n) end)
        T.eq(dd:GetMenuDescription().elements[2].text, "Added 1")
        value = 2
        dd:OpenMenu()
        T.same(Menu.GetOpenMenuTags(), { "CT_DROPDOWN" })
        T.eq(manager:GetOpenMenu():GetOwnerRegion(), dd)
        T.eq(dd:GetMenuDescription().elements[2].text, "Added 2")
        T.ok(manager:HandleESC())
        T.eq(dd:IsMenuOpen(), false)
        registration:Unregister()
        dd:OpenMenu()
        T.eq(#dd:GetMenuDescription().elements, 1)
        dd:CloseMenu()
        T.eq(manager:IsAnyMenuOpen(), false)
    end)
    test("menu gaps: " .. client .. " utility controls preserve anchors, texture, click and initializers", function()
        menuClient()
        local owner = CreateFrame("Frame", nil, UIParent)
        local M, V = MenuTemplates, MenuVariants
        local clicked, initialized = 0
        local menu = MenuUtil.CreateContextMenu(owner, function(_, root)
            root:Insert(M.CreateFrame(function(frame, desc)
                initialized = desc:GetData()
                local gear = M.AttachAutoHideGearButton(frame)
                M.SetUtilityButtonClickHandler(gear, function() clicked = clicked + 1 end)
                M.SetUtilityButtonAnchor(gear, V.CancelButtonAnchor, frame, 5, -1)
                owner.gear, owner.row = gear, frame
            end, 17))
        end)
        T.eq(initialized, 17)
        local gear, row = owner.gear, owner.row
        T.eq(gear:IsShown(), false)
        row:OnEnter()
        T.ok(gear:IsShown())
        local point, relative, rp, x, y = gear:GetPoint()
        T.eq(relative, row)
        T.same({point, rp, x, y}, client == "era" and {"RIGHT", "LEFT", -3, 0} or {"RIGHT", "LEFT", 2, -1})
        gear:GetScript("OnClick")(gear, "RightButton")
        gear:GetScript("OnClick")(gear, "LeftButton")
        T.eq(clicked, 1)
        row:OnLeave()
        T.eq(gear:IsShown(), false)
        T.eq(V.GetCheckboxCheckSoundKit(), SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        T.eq(V.GetDropdownCloseSoundKit(), SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        menu:Close()
        T.eq(Menu.GetManager():IsAnyMenuOpen(), false)
    end)
    test("menu gaps: " .. client .. " templates render selection, hierarchy and optional search", function()
        local st = menuClient()
        local failures = {}
        st.onUIFailure = function(key) failures[#failures + 1] = key end
        local M, selected = MenuTemplates, true
        local menu = MenuUtil.CreateContextMenu(UIParent, function(_, root)
            root:CreateTitle("Title")
            root:CreateDivider()
            root:CreateSpacer(19)
            root:Insert(M.CreateCheckbox("Check", function() return selected end, function() selected = not selected end))
            root:CreateRadio("Choice", function() return true end, function() end)
            if client == "forever" then root:CreateSearchEntry("Find", function() end) end
        end)
        local rows = menu.rows
        T.eq(rows[1].fontString:GetText(), "Title")
        T.eq(rows[2].divider:GetHeight(), 13)
        T.eq(rows[3]:GetHeight(), 19)
        T.eq(rows[4].fontString:GetText(), "Check")
        if client == "forever" then
            T.ok(rows[4].leftTexture2)
            T.ok(rows[5].leftTexture2)
            T.eq(rows[6].fontString:GetText(), "Find")
        else
            T.eq(rows[4].leftTexture1:GetWidth(), 20)
        end
        rows[4]:GetScript("OnClick")(rows[4], "LeftButton")
        T.eq(selected, false)
        T.eq(rows[4].leftTexture2, nil)
        local frame = CreateFrame("Frame", nil, UIParent)
        local text = frame:CreateFontString()
        text:SetTextColor(.31, .32, .33, 1)
        M.RecurseSetupFontString(frame)
        M.SetHierarchyEnabled(frame, false)
        T.eq(text:GetTextColor(), DISABLED_FONT_COLOR:GetRGB())
        M.SetHierarchyEnabled(frame, true)
        T.eq(text:GetTextColor(), .31)
        T.same(failures, {})
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    local function linkClient()
        T.finally(H.snapshot())
        return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
    end
    test("item ref: " .. client .. " measured Hearthstone panel and client-specific repeat", function()
        local st = linkClient()
        local failures = {}
        st.onUIFailure = function(path) failures[#failures + 1] = path end
        st.character.state().player.bindLocation = "Example Inn"
        local tip, link = ItemRefTooltip, "item:6948::::::::1:::::::"
        local text = "|cffffffff|H" .. link .. "|h[Hearthstone]|h|r"
        T.eq(tip:IsShown(), false)
        SetItemRef(link, text, "LeftButton")
        T.ok(tip:IsShown())
        T.eq(tip:GetOwner(), UIParent)
        T.eq(tip:GetNumPoints(), 1)
        local point, _, _, x, y = tip:GetPoint()
        T.same({point, x, y}, {"BOTTOM", 0, 80})
        T.eq(tip:NumLines(), 4)
        T.eq(ItemRefTooltipTextLeft1:GetText(), "Hearthstone")
        T.ok(ItemRefTooltipTextLeft4:GetText():find("Example Inn", 1, true))
        T.eq(tip:GetItem(), "Hearthstone")
        if client == "forever" then
            tip:RefreshData()
            T.ok(tip:IsShown())
        end
        SetItemRef(link, text, "LeftButton")
        T.eq(tip:IsShown(), client == "era")
        st.character.state().bags[0].slots[2] = { id = 730001, name = "Other", tooltip = { "Fixture" } }
        SetItemRef("item:730001")
        T.ok(tip:IsShown())
        T.eq(tip:GetItem(), "Other")
        T.eq(tip:NumLines(), 2)
        T.eq(ItemRefTooltipTextLeft2:GetText(), "Fixture")
        tip:Hide()
        SetItemRef("item:730001")
        T.ok(tip:IsShown())
        T.ok(tip:IsOwned(UIParent))
        T.eq(tip:GetNumPoints(), 1)
        T.same(failures, {})
    end)
    test("item ref: " .. client .. " registered handlers and modified links suppress display", function()
        linkClient()
        local got
        LinkUtil.RegisterLinkHandler("ctprobe", function(link, text, info, context)
            got = { link, text, info.options, context.button, context.frame == ChatFrame1 }
        end)
        SetItemRef("ctprobe:42", "Example", "MiddleButton", ChatFrame1)
        T.same(got, { "ctprobe:42", "Example", "42", "MiddleButton", true })
        T.eq(ItemRefTooltip:IsShown(), false)
        H.stub(_G, "IsModifiedClick", function() return true end)
        H.stub(_G, "HandleModifiedItemClick", function(text) got = text end)
        local quest = "|Hquest:12|h[Quest]|h"
        SetItemRef("quest:12", quest, "LeftButton")
        T.eq(got, "|cffffff00" .. quest .. "|r")
        T.eq(GetFixedLink(got), got)
        T.eq(GetFixedLink(quest, 2), ITEM_QUALITY_COLORS[2].hex .. quest .. "|r")
        T.eq(ItemRefTooltip:IsShown(), false)
    end)
end

for _, toc in ipairs({ERA, FOREVER}) do
    test("settings options: " .. toc .. " slider bounds, rate and label formatters", function()
        T.eq(ok(9, function()
            local defaults = Settings.CreateSliderOptions()
            local options = Settings.CreateSliderOptions(-1, 2, 0.25)
            assert(options.steps == 12 and defaults.steps == 100)
            local double = function(v) return v * 2 end
            options:SetLabelFormatter(1, double)
            options:SetLabelFormatter(2, "end")
            options:SetLabelFormatter(3)
            assert(options.formatters[1] == double and defaults.formatters == nil)
            SettingsSliderOptionsMixin.SetLabelFormatter(options, 2, false)
            return J(defaults.minValue, defaults.maxValue, options.minValue, options.maxValue,
                options.formatters[1](3), options.formatters[2](3), options.formatters[3](3))
        end, toc), "returned [0|1|-1|2|6|false|3]")
    end)

    test("settings options: " .. toc .. " control rows preserve false values, identity and insertion order", function()
        T.eq(ok(9, function()
            local container = Settings.CreateControlTextContainer()
            local rows = container:GetData()
            local radio = container:Add(0, "Zero", "tip")
            assert(radio and radio == rows[1] and radio.controlType == Settings.ControlType.Radio)
            local check = container:AddCheckbox(false, "Off")
            assert(check == rows[2] and check.controlType == Settings.ControlType.Checkbox)
            container:Init()
            return J(radio.text, radio.label, radio.value, radio.tooltip, check.text, check.value, check.tooltip,
                #rows, #container:GetData())
        end, toc), "returned [Zero|Zero|0|tip|Off|false|nil|2|0]")
    end)

    test("macro picker census: " .. toc .. " character slots survive account deletion", function()
        T.eq(ok(9, function(ctx)
            ctx.character({macros = {
                {name = "First", icon = 12345}, {name = "Next"},
                {name = "Local", character = true, icon = 98765},
            }})
            local m = C_Macro
            local before = J(m.GetMacroName(1), m.GetSelectedMacroIcon(1), m.GetMacroName(121),
                m.GetSelectedMacroIcon(121), select("#", m.GetMacroName(99)))
            DeleteMacro(1)
            return J(before, m.GetMacroName(1), m.GetSelectedMacroIcon(1), m.GetMacroName(121), m.GetMacroName(2))
        end, toc), "returned [First|12345|Local|98765|1|Next|134400|Local|nil]")
    end)
    test("macro picker census: " .. toc .. " icon count follows the client catalog", function()
        T.eq(ok(9, function()
            if not C_Macro.GetNumIcons then return "absent" end
            local icons = GetMacroIcons({})
            local n = #icons
            icons[n] = nil
            return J(C_Macro.GetNumIcons(), n)
        end, toc), toc == ERA and "returned [1106|1106]" or "returned [absent]")
    end)

    test("frame scripts census: " .. toc .. " dispatch forwards self and nils and finds the nearest ancestor", function()
        T.eq(ok(9, function()
            local root = CreateFrame("Frame")
            local middle = CreateFrame("Frame", nil, root)
            local child = CreateFrame("Frame", nil, middle)
            function root:Read() return "root" end
            function middle:Read(value) return self == middle, value end
            local result
            child:SetScript("OnEvent", function(self, ...) result = J(self == child, select("#", ...), ...) end)
            ExecuteFrameScript(child, "OnHide")
            local ret = ExecuteFrameScript(child, "OnEvent", "EVENT", nil, 8)
            local found = J(CallMethodOnNearestAncestor(child, "Read", 7))
            return J(result, ret, found, CallMethodOnNearestAncestor(child, "MissingMethod"))
        end, toc), "returned [true|3|EVENT|nil|8|nil|true|true|7|false]")
    end)

    test("frame scripts census: " .. toc .. " tab direction, highlight and numeric callbacks", function()
        T.eq(ok(9, function(ctx)
            local a, b, c = CreateFrame("EditBox", "CTEditA"), CreateFrame("EditBox", "CTEditB"), CreateFrame("EditBox", "CTEditC")
            local focus, changed, final, highlight
            local function focused(self) focus = self:GetName() end
            a.SetFocus, b.SetFocus, c.SetFocus = focused, focused, focused
            a.previousEditBox, a.nextEditBox = c, b
            EditBox_OnTabPressed(a)
            local first = focus
            ctx.modifier("shift", true)
            EditBox_OnTabPressed(a)
            local back = focus
            EditBox_SetFocus(b)
            EditBox_HandleTabbing(a, {"CTEditA", "CTEditB", "CTEditC"})
            function a:HighlightText(...) highlight = J(select("#", ...), ...) end
            function a:GetNumber() return 47 end
            EditBox_HighlightText(a)
            local all = highlight
            NumericInputBoxMixin.SetOnValueChangedCallback(a, function(...) changed = J(...) end)
            NumericInputBoxMixin.SetOnValueFinalizedCallback(a, function(v) final = v end)
            NumericInputBoxMixin.OnTextChanged(a, true)
            NumericInputBoxMixin.OnEditFocusLost(a)
            return J(first, back, focus, all, changed, final, highlight)
        end, toc), "returned [CTEditB|CTEditC|CTEditC|0|47|true|47|2|0|0]")
    end)

    test("frame scripts census: " .. toc .. " instructions, search text and focus state", function()
        T.eq(ok(9, function()
            local box = CreateFrame("EditBox")
            box.searchIcon, box.clearButton = box:CreateTexture(), CreateFrame("Button")
            box.Instructions, box.instructionText = box:CreateFontString(), "Type"
            box.disabledColor = CreateColor(0, 0, 1, 1)
            function box:SetTextColor(...) self.tint = J(...) end
            InputBoxInstructions_OnDisable(box)
            InputBoxInstructions_OnEnable(box)
            SearchBoxTemplate_OnLoad(box)
            box:SetText("value")
            SearchBoxTemplate_OnTextChanged(box)
            local used = J(box.Instructions:IsShown(), box.clearButton:IsShown())
            SearchBoxTemplate_ClearText(box)
            InputBoxInstructions_OnTextChanged(box)
            SearchBoxTemplate_OnEditFocusLost(box)
            local empty = J(box.Instructions:IsShown(), box.clearButton:IsShown())
            SearchBoxTemplate_OnEditFocusGained(box)
            return J(box.tint, box.Instructions:GetText(), used, empty, box.clearButton:IsShown())
        end, toc), "returned [0|0|1|1|Type|false|true|true|false|true]")
    end)

    test("frame scripts census: " .. toc .. " portrait anchors and attic visibility", function()
        local expected = toc == ERA and "false|true|true|false" or "false|ButtonFrameTemplateNoPortrait|true|PortraitFrameTemplate"
        T.eq(ok(9, function()
            local f = CreateFrame("Frame")
            f.Inset, f.TopTileStreaks = CreateFrame("Frame"), f:CreateTexture()
            f.portrait, f.PortraitFrame, f.TopLeftCorner = f:CreateTexture(), f:CreateTexture(), f:CreateTexture()
            f.TopBorder, f.LeftBorder = f:CreateTexture(), f:CreateTexture()
            function f:SetBorder(border) self.border = border end
            function f:SetPortraitShown(show) self.portrait:SetShown(show) end
            ButtonFrameTemplate_HideAttic(f)
            local hidden = f.TopTileStreaks:IsShown()
            ButtonFrameTemplate_ShowAttic(f)
            local _, _, _, x, y = f.Inset:GetPointByName("TOPLEFT")
            ButtonFrameTemplate_HidePortrait(f)
            local off = J(f.portrait:IsShown(), f.border or f.TopLeftCorner:IsShown())
            ButtonFrameTemplate_ShowPortrait(f)
            return J(hidden, f.TopTileStreaks:IsShown(), x, y, off, f.portrait:IsShown(), f.border or f.TopLeftCorner:IsShown())
        end, toc), "returned [false|true|4|-60|" .. expected .. "]")
    end)
end

test("quest panel: Era refreshes visible rows and handles an empty log", function()
    T.eq(ok(9, function(ctx)
        assert(not QuestLogFrame:IsShown())
        ToggleQuestLog()
        assert(QuestLogFrame:IsVisible())
        QuestLog_Update()
        assert(EmptyQuestLogFrame:IsShown() and not QuestLogFrameAbandonButton:IsEnabled())
        assert(not QuestLogDetailScrollFrame:IsShown() and not QuestLogTitle1:IsShown())
        ctx.character({ quests = { { title = "Zone", header = true }, { id = 71, title = "First" }, { id = 72, title = "Second" } } })
        QuestLog_Update()
        assert(not EmptyQuestLogFrame:IsShown() and QuestLogFrameAbandonButton:IsEnabled())
        assert(QuestLogDetailScrollFrame:IsShown() and QuestLogTitle3:IsShown() and not QuestLogTitle4:IsShown())
        assert(QuestLogQuestCount:GetText() == string.format(QUEST_LOG_COUNT_TEMPLATE, 2, MAX_QUESTLOG_QUESTS))
        QuestLogListScrollFrame.offset = 1
        QuestLog_Update()
        ToggleQuestLog()
        return J(GetQuestLogSelection(), QuestLogQuestTitle:GetText(), QuestLogTitle1:GetText(), QuestLogFrame:IsShown())
    end, ERA), "returned [2|First|  71 - First|false]")
end)

test("quest panel: Era details use the selected quest and preserve scroll only on request", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 71, title = "First", failed = true }, { id = 72, title = "Second", description = "Story",
            objectiveText = "Gather", timeLeft = 90, requiredMoney = 50, rewardMoney = 10,
            objectives = { { text = "Found", done = true }, { text = "", type = "item" } } } } })
        QuestLog_SetSelection(2)
        assert(GetNumQuestLeaderBoards() == 2 and GetQuestLogLeaderBoard(1) == "Found")
        local bar = QuestLogDetailScrollFrameScrollBar
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(42)
        QuestLog_UpdateQuestDetails(true)
        assert(bar:GetValue() == 42 and QuestLogFrame.hasTimer == 1 and QuestLogTimerText:IsShown())
        assert(QuestLogTimerText:GetText() == TIME_REMAINING .. " " .. SecondsToTime(90))
        assert(QuestLogRequiredMoneyFrame:IsShown() and QuestLogRewardTitleText:IsShown())
        assert(QuestLogObjective1:GetText() == "Found (" .. COMPLETE .. ")" and QuestLogObjective2:GetText() == "item")
        local text = J(QuestLogQuestTitle:GetText(), QuestLogQuestDescription:GetText(), QuestLogObjectivesText:GetText())
        QuestLog_SetSelection(1)
        assert(not QuestLogObjective1:IsShown() and not QuestLogTimerText:IsShown() and not QuestLogFrame.hasTimer)
        assert(not QuestLogRequiredMoneyFrame:IsShown() and not QuestLogRewardTitleText:IsShown())
        return J(text, QuestLogQuestTitle:GetText(), bar:GetValue())
    end, ERA), "returned [Second|Story|Gather|First - (Failed)|0]")
end)

test("quest panel: Forever opens the side panel before closing the map and respects the map rule", function()
    T.eq(ok(9, function()
        local map = WorldMapFrame
        assert(not map:IsShown())
        map:Show()
        QuestMapFrame:Hide()
        ToggleQuestLog()
        assert(map:IsShown() and QuestMapFrame:IsVisible())
        ToggleQuestLog()
        assert(not map:IsShown() and not QuestMapFrame:IsVisible())
        local active = C_GameRules.IsGameRuleActive
        C_GameRules.IsGameRuleActive = function(rule) return rule == Enum.GameRule.WorldMapDisabled end
        ToggleQuestLog()
        OpenQuestLog(42)
        local blocked = not map:IsShown()
        C_GameRules.IsGameRuleActive = active
        ToggleQuestLog()
        OpenQuestLog(51)
        assert(map:GetMapID() == 51 and map.QuestLog == QuestMapFrame)
        return J(blocked, map:IsShown(), QuestMapFrame:IsVisible())
    end, FOREVER), "returned [true|true|true]")
end)

test("quest ui census: Era selects visible rows and toggles headers", function()
    T.eq(ok(9, function(ctx)
        local empty = QuestLog_GetFirstSelectableQuest()
        ctx.character({ quests = { { header = true, title = "A" }, { id = 71, title = "First", tag = { worldQuestType = 0 } },
            { id = 72, title = "Second" } } })
        QuestLog_SetSelection(1)
        local collapsed = GetNumQuestLogEntries()
        QuestLog_SetSelection(1)
        QuestLog_SetFirstValidSelection()
        local first = GetQuestLogSelection()
        QuestLog_SetSelection(3)
        QuestLog_SetSelection(0)
        return J(empty, collapsed, first, GetQuestLogSelection(), QuestUtils_GetQuestName(72),
            QuestUtils_IsQuestWorldQuest(71), QuestUtils_IsQuestWorldQuest(72))
    end, ERA), "returned [0|1|2|3|Second|true|false]")
end)

test("quest ui census: Era watch lines require watched objectives", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 71, title = "Blank", watched = true },
            { id = 72, title = "Work", watched = true, objectives = { { text = "Find" } } } } })
        QuestWatchFrame = CreateFrame("Frame")
        QuestWatchLine1 = QuestWatchFrame:CreateFontString()
        QuestWatchLine2 = QuestWatchFrame:CreateFontString()
        QuestWatch_Update()
        local lines = J(QuestWatchFrame:IsShown(), QuestWatchLine1:GetText(), QuestWatchLine2:GetText(), QuestWatchFrame:GetHeight())
        RemoveQuestWatch(2)
        QuestWatch_Update()
        return J(lines, QuestWatchFrame:IsShown())
    end, ERA), "returned [true|Work| - Find|39|false]")
end)

test("quest ui census: Forever details and log selection have separate lifetimes", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 71, title = "World", isWorldQuest = true, watched = true },
            { id = 72, title = "Task", isTask = true } } })
        QuestMapFrame_OpenToQuestDetails(71)
        local first = J(QuestMapFrame_GetDetailQuestID(), C_QuestLog.GetSelectedQuest(), QuestUtils_GetQuestName(71),
            QuestUtils_IsQuestWorldQuest(71), QuestUtils_IsQuestBonusObjective(71), QuestUtils_IsQuestWatched(71))
        QuestMapFrame_ShowQuestDetails(72)
        local nextID = QuestMapFrame_GetFocusedQuestID()
        QuestMapFrame_CloseQuestDetails()
        return J(first, nextID, QuestMapFrame_GetDetailQuestID(), C_QuestLog.GetSelectedQuest(),
            QuestUtils_IsQuestWorldQuest(72), QuestUtils_IsQuestBonusObjective(72), QuestUtils_IsQuestWatched(72))
    end, FOREVER), "returned [71|71|World|true|false|true|72|nil|72|false|true|false]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("button ui census: " .. toc .. " modified units inherit attributes and respect no-op", function()
        T.eq(ok(9, function(ctx)
            local bar = CreateFrame("Frame")
            local b = CreateFrame("Button", nil, bar)
            bar:SetAttribute("unit", "raid2")
            bar:SetAttribute("shift-unit2", "player")
            b:SetAttribute("useparent-unit", true)
            b:SetAttribute("*unitsuffix*", "pet")
            ctx.modifier("shift", true)
            local out = J(SecureButton_GetUnit(b), SecureButton_GetModifiedUnit(b, "RightButton"),
                SecureButton_GetModifierPrefix(b), SecureButton_GetButtonSuffix("Button31"), SecureButton_GetButtonSuffix("custom"))
            b:SetAttribute("shift-unit2", "")
            return J(out, SecureButton_GetModifiedAttribute(b, "unit", "RightButton"), SecureButton_GetEffectiveButton(b))
        end, toc), "returned [raidpet2|pet|shift-|31|-custom|nil|LeftButton]")
    end)

    test("button ui census: " .. toc .. " cooldowns switch between slot, spell charges and loss of control", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ actionbars = { [1] = { type = "spell", id = 78 } },
                cooldowns = { spells = { [78] = { start = 5, duration = 9, modRate = 2,
                    charges = { current = 1, max = 2, start = 3, duration = 4 } } } } })
            local function timer()
                return { SetCooldown = function(self, ...) self.value = J(...) end, Clear = function(self) self.value = "-" end }
            end
            local b = { action = 1, cooldown = timer(), chargeCooldown = timer(), lossOfControlCooldown = timer() }
            ActionButton_UpdateCooldown(b)
            local slot = J(b.cooldown.value, b.chargeCooldown.value)
            b.spellID = 78
            ActionButton_UpdateCooldown(b)
            local spell = J(b.cooldown.value, b.chargeCooldown.value)
            local active = { isActive = true, shouldReplaceNormalCooldown = true, startTime = 7, duration = 8, modRate = 1 }
            ActionButton_ApplyCooldown(b.cooldown, active, b.chargeCooldown, active, b.lossOfControlCooldown, active)
            return J(slot, spell, b.cooldown.value, b.chargeCooldown.value, b.lossOfControlCooldown.value)
        end, toc), "returned [5|9|2|-|5|9|2|3|4|1|-|-|7|8|1]")
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("party census: " .. toc .. " leader waits for session start and stop", function()
        T.eq(ok(9, function(ctx)
            local q = C_QuestSession
            ctx.state({ questSession = { canStart = true, maxLevel = 30 } })
            local got = watch("QUEST_SESSION_CREATED", "QUEST_SESSION_JOINED", "QUEST_SESSION_LEFT", "QUEST_SESSION_DESTROYED")
            local a = J(q.CanStart(), q.GetAvailableSessionCommand(), q.GetProposedMaxLevelForSession())
            q.RequestSessionStart()
            q.RequestSessionStart()
            local b = J(q.GetPendingCommand(), q.HasPendingCommand(), q.Exists(), q.GetSessionBeginDetails().guid == UnitGUID("player"))
            ctx.advance(0)
            q.SetQuestIsSuperTracked(70, true)
            q.SetQuestIsSuperTracked(80, false)
            local c = J(q.Exists(), q.HasJoined(), q.CanStop(), q.GetSuperTrackedQuest(), q.GetAvailableSessionCommand())
            q.RequestSessionStop()
            local pending = q.GetPendingCommand()
            ctx.advance(0)
            return J(a, b, c, pending, q.GetSuperTrackedQuest(), q.Exists(), q.HasJoined(), q.HasPendingCommand(), #got)
        end, toc), "returned [true|1|30|1|true|false|true|true|true|true|70|2|2|nil|false|false|false|4]")
    end)

    test("party census: " .. toc .. " remote invitation can be declined or joined only once", function()
        T.eq(ok(9, function(ctx)
            local q = C_QuestSession
            local invite = { questSession = { pending = 1, details = { guid = "Player-1-2", name = "Friend" } } }
            ctx.state(invite)
            q.GetSessionBeginDetails().name = "Changed"
            local name = q.GetSessionBeginDetails().name
            q.SendSessionBeginResponse(false)
            q.SendSessionBeginResponse(true)
            ctx.advance(0)
            local declined = J(q.GetPendingCommand(), q.HasJoined(), q.GetSessionBeginDetails() == nil)
            ctx.state(invite)
            q.SendSessionBeginResponse(true)
            ctx.advance(0)
            q.RequestSessionStop()
            return J(name, declined, q.Exists(), q.HasJoined(), q.CanStop(), q.GetAvailableSessionCommand())
        end, toc), "returned [Friend|0|false|true|true|true|false|3]")
    end)

    test("finder calibration: " .. toc .. " realm availability is independent of eligibility and explicit settings reset", function()
        T.eq(ok(9, function(ctx)
            local f, l = C_LFGInfo, C_LFGList
            local function read()
                return J(f.IsGroupFinderEnabled(), f.IsLFDEnabled(), f.IsLFREnabled(), l.IsPremadeGroupFinderEnabled())
            end
            local initial = read()
            ctx.character({ lfg = { eligibility = { GroupFinder = { canUse = false, failureReason = "Level" },
                PremadeGroup = { canUse = false } } } })
            local locked = J(read(), f.CanPlayerUseGroupFinder())
            ctx.character({ lfg = { style = Enum.PremadeGroupFinderStyle.Disabled, enabled = { LFR = true },
                eligibility = { GroupFinder = { canUse = true } } } })
            local disabled = J(read(), (f.CanPlayerUseGroupFinder()))
            ctx.character({ lfg = false })
            return J(initial, locked, disabled, read())
        end, toc), toc == ERA and "returned [true|false|false|true|true|false|false|true|false|Level|false|false|true|false|true|true|false|false|true]"
            or "returned [true|true|true|true|true|true|true|true|false|Level|false|false|true|false|true|true|true|true|true]")
    end)
    test("party census: " .. toc .. " finder eligibility, locks and dungeon lists remain distinct", function()
        T.eq(ok(9, function(ctx)
            local f = C_LFGInfo
            ctx.character({ lfg = { enabled = { GroupFinder = true, LFD = true }, eligibility = {
                GroupFinder = { failureReason = "Level" }, LFR = { canUse = true }, ScenarioFinder = { canUse = true } },
                locks = { { lfgID = 11, reason = 7, hideEntry = true } }, roleCheck = { maxLevel = 35, reduced = true },
                dungeons = { [11] = { minLevel = 30, category = 1, followerDungeon = true, hideName = true },
                    [12] = { minLevel = 30, category = 2, isRaid = true } } } })
            f.GetLFDLockStates()[1].reason = 2
            return J(f.IsGroupFinderEnabled(), f.IsLFDEnabled(), f.IsLFREnabled(), J(f.CanPlayerUseGroupFinder()),
                f.CanPlayerUseLFR(), f.CanPlayerUseScenarioFinder(), f.GetLFDLockStates()[1].reason, f.GetAllEntriesForCategory(2)[1],
                f.GetLevelUpInstances(30, false)[1], f.GetLevelUpInstances(30, true)[1], f.HideNameFromUI(11),
                f.IsLFGFollowerDungeon(11), f.GetRoleCheckDifficultyDetails())
        end, toc), "returned [true|true|false|false|Level|true|true|7|12|11|12|true|true|35|true]")
    end)
end

test("finder calibration: Forever raid list support and access do not grant raid membership", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        local function read() return J(p.IsRaidListSupported(), p.IsRaidListEnabled(), IsInRaid()) end
        local solo = read()
        ctx.character({ group = { type = "party", members = {{name="A"}}, raidListEnabled = false } })
        local limited = read()
        ctx.character({ group = { type = "raid", members = {{name="B"}}, raidListSupported = false, raidListEnabled = true } })
        return J(solo, limited, read())
    end, FOREVER), "returned [true|true|false|true|false|false|false|false|true]")
end)

test("party census: Forever cross faction queue and one expansion confirmation", function()
    T.eq(ok(9, function(ctx)
        local f = C_LFGInfo
        ctx.character({ lfg = { dungeons = { [11] = { name = "Hall", crossFaction = true, fullPremade = true, maxPlayers = 5 } },
            activeDungeonID = 11, queue = { id = 11, category = 1, expandPrompt = true },
            eligibility = { PVP = { canUse = true } }, matchmadeRaidWithoutRoles = true } })
        ctx.advance(0)
        local got = watch("LFG_QUEUE_STATUS_UPDATE")
        f.ConfirmLfgExpandSearch()
        f.ConfirmLfgExpandSearch()
        ctx.advance(0)
        return J(f.GetActiveLFGDungeonName(), f.AreCrossFactionGroupQueuesAllowed(11),
            f.DoesCrossFactionQueueRequireFullPremade(11), f.DoesActivePartyMeetPremadeLaunchCount(11),
            f.IsInMatchmadeRaidWithoutRoleRequirements(), f.CanPlayerUsePVP(), #got)
    end, FOREVER), "returned [Hall|true|true|false|true|true|1]")
end)

test("party census: Era finder alias follows premade style", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ lfg = { style = 1 } })
        return J(C_LFGInfo.IsPremadeGroupEnabled(), C_LFGList.IsPremadeGroupFinderEnabled())
    end, ERA), "returned [true|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    local client = toc == ERA and "Era" or "Forever"
    test("premade groups: " .. client .. " search filters preserve backing results and copies", function()
        T.eq(ok(9, function(ctx)
            local c = C_LFGList
            ctx.character({ lfg = { availableLanguages = { "enUS", "frFR" }, groups = { [3] = { name = "Run", categoryID = 2 } },
                activities = { [7] = { fullName = "Hall", categoryID = 2, groupFinderActivityGroupID = 3, questID = 76 },
                    [8] = { categoryID = 2, fullName = "Cave" } },
                results = { { searchResultID = 11, activityIDs = { 7 }, encounters = { "Boss" }, language = "enUS",
                    members = { { assignedRole = "TANK", classFilename = "DRUID", isLeader = true } } },
                    { searchResultID = 12, activityIDs = { 8 }, language = "frFR" } } } })
            local languages = { enUS = true }
            c.SaveLanguageSearchFilter(languages); languages.enUS = false
            c.SetSearchToQuestID(76)
            c.Search(2)
            local total, ids = c.GetFilteredSearchResults()
            local role = c.GetSearchResultMemberInfo and c.GetSearchResultMemberInfo(11, 1) or c.GetSearchResultPlayerInfo(11, 1).assignedRole
            local a = J(c.GetAvailableLanguageSearchFilter()[2], c.GetLanguageSearchFilter().enUS, c.HasActivityList(),
                c.GetActivityIDForQuestID(76), c.GetActivityFullName(7), c.GetAvailableActivityGroups(2)[1], total, ids[1], role,
                c.GetSearchResultEncounterInfo(11)[1])
            c.ClearSearchResults()
            local b = J(c.HasSearchResultInfo(11), c.GetSearchResultInfo(11) == nil, (c.GetSearchResults()))
            c.ClearSearchTextFields()
            c.SaveLanguageSearchFilter({})
            c.Search(2)
            c.ReportGroupAsAdvertisement(11)
            local n, hits = c.GetFilteredSearchResults()
            return J(a, b, n, hits[1], c.HasSearchResultInfo(12))
        end, toc), "returned [frFR|true|true|7|Hall|3|1|11|TANK|Boss|false|true|0|1|12|true]")
    end)
    test("premade groups: " .. client .. " applications reject invalid transitions and publish status", function()
        T.eq(ok(9, function(ctx)
            local c = C_LFGList
            ctx.character({ lfg = { results = { { searchResultID = 9, name = "Nine" }, { searchResultID = 10, isDelisted = true },
                { searchResultID = 11, application = { status = "invited" } }, { searchResultID = 12, application = { status = "invited" } } } } })
            local events = watch("LFG_LIST_APPLICATION_STATUS_UPDATED")
            c.ApplyToGroup(10, true, false, false); c.ApplyToGroup(9, false, true, false)
            c.ApplyToGroup(9, true, false, false); c.AcceptInvite(9)
            local a = J(c.GetApplications()[1], select(2, c.GetApplicationInfo(9)), c.GetNumApplications())
            c.CancelApplication(9); c.AcceptInvite(11); c.DeclineInvite(12)
            return J(a, select(2, c.GetApplicationInfo(9)), select(2, c.GetApplicationInfo(11)),
                select(2, c.GetApplicationInfo(12)), #events, events[1], c.GetNumApplications())
        end, toc), "returned [9|applied|3|3|cancelled|inviteaccepted|invitedeclined|4|LFG_LIST_APPLICATION_STATUS_UPDATED|9|applied|none|Nine|3|0]")
    end)
    test("premade groups: " .. client .. " listing activity, rating and privacy transitions", function()
        T.eq(ok(9, function(ctx)
            local c = C_LFGList
            ctx.character({ lfg = { style = 1, authenticated = true, dungeonScore = 700,
                activities = { [7] = { fullName = "Hall", categoryID = 2, groupFinderActivityGroupID = 5, questID = 42,
                    pvpRating = 1200, allowAutoAccept = true, isMythicPlusActivity = true } },
                keystone = { activityID = 7, level = 5 } } })
            c.SetEntryTitle(7, 5)
            local form = { activityIDs = { 7 }, requiredDungeonScore = 701, isPrivateGroup = true, isAutoAccept = true }
            local rejected = c.CreateListing(form)
            form.requiredDungeonScore = 700
            local created = c.CreateListing(form)
            local a = J(rejected, created, c.DoesEntryTitleMatchPrebuiltTitle(7, 5), c.CanActiveEntryUseAutoAccept(), c.GetActiveEntryInfo().privateGroup,
                c.ValidateRequiredPvpRatingForActivity(7, 1201), c.GetOwnedKeystoneActivityAndGroupAndLevel())
            c.ClearCreationTextFields(); c.CopyActiveEntryInfoToCreationFields()
            form.isPrivateGroup = false
            local updated = c.UpdateListing(form)
            form.activityIDs[1] = 99
            local row = c.GetActiveEntryInfo()
            c.RemoveListing()
            return J(a, updated, row.activityIDs[1], row.privateGroup, row.name, c.HasActiveEntryInfo(), c.IsPremadeGroupFinderEnabled(),
                c.IsPlayerAuthenticatedForLFG(2), c.CanCreateQuestGroup(42), c.GetKeystoneForActivity(7))
        end, toc), "returned [false|true|true|true|true|false|7|5|5|true|7|false|Hall|false|true|true|true|5]")
    end)
    test("premade groups: " .. client .. " applicants count groups and members separately", function()
        T.eq(ok(9, function(ctx)
            local c = C_LFGList
            ctx.character({ lfg = { activeEntry = { activityIDs = { 7 } }, applicants = {
                [4] = { applicationStatus = "applied", members = { { name = "One", healer = true, stats = { [17] = 5 },
                    dungeonScores = { [7] = { bestRunLevel = 8 } }, pvpRatings = { [7] = { rating = 100 } } }, { name = "Two" } } },
                [8] = { applicationStatus = "applied", members = { { name = "Three" } } },
            } } })
            c.SetApplicantMemberRole(4, 1, "HEALER")
            c.GetApplicantMemberStats(4, 1)[17] = 88
            local a = J(c.GetApplicants()[1], c.GetApplicantInfo(4).numMembers, select(10, c.GetApplicantMemberInfo(4, 1)),
                c.GetApplicantMemberStats(4, 1)[17], c.GetApplicantDungeonScoreForListing(4, 1, 7).bestRunLevel, c.GetApplicantPvpRatingInfoForListing(4, 1, 7).rating)
            c.InviteApplicant(4); c.DeclineApplicant(8); c.InviteApplicant(8)
            local b = J(c.GetNumInvitedApplicantMembers(), c.GetApplicantInfo(8).applicationStatus, c.GetNumApplicants())
            c.RemoveApplicant(8)
            return J(a, b, c.GetApplicantInfo(8) == nil, #c.GetApplicants())
        end, toc), "returned [4|2|HEALER|5|8|100|2|declined|2|1|true|1]")
    end)
end

test("premade groups: Forever scenario, advanced filters and censorship", function()
    T.eq(ok(9, function(ctx)
        local c = C_LFGList
        ctx.character({ lfg = { activities = { [7] = { categoryID = 2, scenarioID = 3, fullName = "Camp" } },
            results = { { searchResultID = 8, activityIDs = { 7 }, scenarioID = 3, leaderOverallDungeonScore = 30, censored = true },
                { searchResultID = 9, activityIDs = { 7 }, scenarioID = 3, leaderOverallDungeonScore = 10 } } } })
        c.SaveAdvancedFilter({ minimumRating = 20 })
        c.GetAdvancedFilter().minimumRating = 0
        c.SetSearchToScenarioID(3); c.Search(2)
        c.RevealCensoredSearchResult(8)
        local a = J(c.GetSearchResultInfo(8).censored, c.CanCreateScenarioGroup(3), c.CreateScenarioListing(7, 45, false, true, 3),
            c.GetActiveEntryInfo().requiredItemLevel, (c.GetFilteredSearchResults()))
        ctx.character({ lfg = { activeEntry = { name = "Title", comment = "Text", censored = true } } })
        local before = J(c.IsCensoredActiveEntryUnresolved(), c.DoesCensoredTextMatch("Title", "Text"))
        c.ConfirmCensoredActiveEntry(); c.RevealCensoredActiveEntry()
        return J(a, before, c.IsCensoredActiveEntryUnresolved(), c.GetActiveEntryInfo().censored)
    end, FOREVER), "returned [false|true|true|45|1|true|true|false|false]")
end)

test("social UI: LFG roles, languages, listing eligibility and category filters", function()
    local function f(ctx)
        local c = C_LFGList
        ctx.character({ player = { level = 20 }, lfg = { languages = { enUS = true }, activeEntry = { activityIDs = { 19 } },
            eligibility = { LFD = { canUse = false, failureReason = "level" }, PremadeGroup = { canUse = true } },
            results = { { searchResultID = 12, members = { { assignedRole = "TANK" }, { assignedRole = "DAMAGER" }, { assignedRole = "NONE" } } } },
            categories = { [5] = { name = "Find" } }, activities = { [19] = { categoryID = 5, minLevelSuggestion = 40 },
            [20] = { categoryID = 5, maxLevelSuggestion = 10 } } } })
        c.GetLanguageSearchFilter().enUS = false
        local counts = c.GetSearchResultMemberCounts(12)
        local owner, b = CreateFrame("Frame"), CreateFrame("Button")
        b.Icon = b:CreateTexture()
        owner.CategoryButtons = { b }
        local a = J(counts.TANK, counts.DAMAGER, counts.HEALER, counts.NOROLE, c.GetLanguageSearchFilter().enUS, c.HasActiveEntryInfo(),
            table.concat(LFGUtil_GetFilteredActivities(5), ","), LFGListingCategorySelection_AddButton(owner, 1, 5), b:GetText(),
            C_LFGInfo.CanPlayerUsePremadeGroup(), C_LFGInfo.CanPlayerUseLFD())
        ctx.character({ lfg = {} })
        return J(a, c.HasActiveEntryInfo(), c.GetSearchResultMemberCounts(12) == nil, LFGListingCategorySelection_AddButton(owner, 1, 5))
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [1|1|0|1|true|true|19|2|Find|true|false|level|false|true|1]") end
end)

test("social UI: chat color events, voice channel colors and mute override", function()
    local function f(ctx)
        local events = watch("UPDATE_CHAT_COLOR")
        local info = ChatTypeInfo.PARTY
        local r, g, b = info.r, info.g, info.b
        ChangeChatColor("PARTY", .1, .2, .3)
        ctx.advance(0)
        local v = { channels = { { channelID = 7, isActive = true, channelType = Enum.ChatChannelType.PrivateParty } },
            speakForMe = true, voices = { { voiceID = 1 }, { voiceID = 9 } }, voiceOptions = { [1] = 9 } }
        ctx.state({ voice = v })
        local frame = { Tab = ChatFrame3Tab, editBox = CreateFrame("EditBox") }
        frame.editBox.prompt = frame.editBox:CreateFontString()
        frame.editBox.SetChatType = function(self, value) self.selected = value end
        frame.editBox.SetStickyType = function(self, value) self.sticky = value end
        VoiceTranscriptionFrame_UpdateVoiceTab(frame)
        VoiceTranscriptionFrame_UpdateEditBox(frame)
        local a = J(#events, frame.editBox.disableActivate, frame.editBox.selected, frame.Tab.selectedColorTable.g, Voice_GetVoiceChannelNotificationColor(7))
        v.muted = true; ctx.state({ voice = v })
        VoiceTranscriptionFrame_UpdateEditBox(frame)
        ChangeChatColor("PARTY", r, g, b)
        return J(a, frame.editBox.disableActivate, frame.Tab.selectedColorTable.g)
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [1|false|VOICE_TEXT|0.2|0.1|0.2|0.3|true|0.2]") end
end)

test("social UI: Era voice selection falls back and ready listeners exclude the initiator", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ voice = { voices = { { voiceID = 1 }, { voiceID = 9 } }, voiceOptions = { [1] = 9 } } })
        ShowReadyCheck("player", 10)
        local self = ReadyCheckFrame:IsShown() and not ReadyCheckListenerFrame:IsShown()
        ShowReadyCheck("party1", 8)
        local a = J(self, ReadyCheckListenerFrame:IsShown(), ReadyCheckFrame.initiator, TextToSpeech_GetSelectedVoice(1).voiceID, TextToSpeech_GetSelectedVoice(2).voiceID)
        ctx.state({ voice = false })
        return J(a, TextToSpeech_GetSelectedVoice(1) == nil)
    end, ERA), "returned [true|true|party1|9|1|true]")
end)

test("social UI: Forever invitation route and restrictions follow the matching game account", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { faction = "Alliance" }, social = { connected = true, groups = { { groupGUID = "Team", members = { { guid = "Friend" } } } },
            bnet = { { games = { { clientProgram = "App" } } }, { games = {
                { clientProgram = "WoW", wowProjectID = WOW_PROJECT_ID, factionName = "Alliance", hasRealmInfo = false },
                { gameAccountID = 33, clientProgram = "WoW", wowProjectID = WOW_PROJECT_ID, factionName = "Alliance", hasRealmInfo = true, isOnline = true } } } } } })
        FriendsFrame_InviteOrRequestToJoin("Friend", 33)
        FriendsFrame_InviteOrRequestToJoin(nil, 33)
        local invites = ctx.character().social.gameInvites
        return J(invites[1].request, invites[2].request, FriendsFrame_GetInviteRestriction(1), FriendsFrame_GetInviteRestriction(2),
            FriendsFrame_GetInviteRestriction(3), FriendsFrame_GetFormattedCharacterName("", "Friend#1234", "WoW"))
    end, FOREVER), "returned [true|false|1|9|0|Friend]")
end)

test("social UI: Battle.net markup defaults, dropdown delegation and chat checkbox feedback", function()
    local function f()
        local old, play = UnitPopupManager, PlaySound
        local context, sounds = {}, {}
        UnitPopupManager = { OpenMenu = function(self, key, data) if data == context then return key end end }
        PlaySound = function(id) sounds[#sounds + 1] = id end
        local menu = UnitPopup_OpenMenu("PARTY", context)
        ChatConfigFrame_PlayCheckboxSound(true); ChatConfigFrame_PlayCheckboxSound(false)
        UnitPopupManager, PlaySound = old, play
        return J(menu, #sounds, sounds[1] ~= sounds[2], BNet_GetClientEmbeddedAtlas(nil, 16) == CreateAtlasMarkup("UI-ChatIcon-App", 16, 16, 0, 0),
            BNet_GetClientEmbeddedTexture(123, 64, 64, 14) == CreateTextureMarkup(123, 64, 64, 14, 14, 0, 1, 0, 1, 0, 0))
    end
    for _, c in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, c), "returned [PARTY|2|true|true|true]") end
end)

test("social UI: Forever channel display order and per-channel colors swap together", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ channels = { { name = "Blue" }, { name = "Red" } } })
        local a, b = ChatTypeInfo.CHANNEL1, ChatTypeInfo.CHANNEL2
        ChatConfigChannelSettings_SwapChannelsByIndex(1, 2)
        local name = select(2, GetChannelName(1))
        local changed = ChatTypeInfo.CHANNEL2 == a and ChatTypeInfo.CHANNEL1 == b
        ChatConfigChannelSettings_SwapChannelsByIndex(1, 2)
        return J(name, changed, ChatTypeInfo.CHANNEL1 == a)
    end, FOREVER), "returned [Red|true|true]")
end)

test("level 9 character: the idle character is the same as before (no gear, empty bags, no group, no target)", function()
    T.eq(ok(9, function()
        return J(GetInventoryItemLink("player", 1), C_Container.GetContainerNumSlots(0), J(C_Container.GetContainerNumFreeSlots(0)), C_Container.GetContainerNumSlots(1),
            GetNumGroupMembers(), IsInGroup(), UnitExists("target"), UnitExists("player"), GetMoney(), J(GetNumQuestLogEntries()), GetNumSpellTabs(),
            UnitName("target"), IsInGuild(), GetNumFactions(), HasNewMail(), GetInboxNumItems(), GetCursorInfo(), GetNumSkillLines(), IsInInstance(),
            UnitName("player"), UnitHealth("player"), UnitHealth("target"), GetCursorPosition())
    end, ERA), "returned [nil|20|20|0|0|0|false|false|true|0|0|0|1|nil|false|0|false|0|nil|0|false|Tester|100|0|960|540]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("death inventory: " .. toc .. " death release, corpse, selectable graveyards and detached map pins", function()
        T.eq(ok(9, function(ctx)
            local d = C_DeathInfo
            ctx.character({location = {mapID = 1411, corpse = {mapID=1411,x=.5,y=.6}, deathRelease = {mapID=1411,x=.3,y=.4},
                maps = {[1411] = {graveyards = {
                    {graveyardID=40,position={x=.1,y=.2},name="North",isGraveyardSelectable=true},
                    {graveyardID=41,position={x=.7,y=.8},name="South",isGraveyardSelectable=false}}}}}})
            local rows = d.GetGraveyardsForMap(1411)
            rows[1].position.x, rows[1].name = .9, "Changed"
            local first = d.GetGraveyardsForMap(1411)[1]
            local got = watch("CEMETERY_PREFERENCE_UPDATED")
            SetCemeteryPreference(40)
            SetCemeteryPreference(40)
            SetCemeteryPreference(41)
            return J(first.name, J(first.position:GetXY()), #d.GetGraveyardsForMap(1412), J(d.GetDeathReleasePosition(1411):GetXY()),
                J(d.GetCorpseMapPosition(1411):GetXY()), d.GetDeathReleasePosition(1412)==nil, IsCemeterySelectionAvailable(), GetCemeteryPreference(), #got)
        end, toc), "returned [North|0.1|0.2|0|0.3|0.4|0.5|0.6|true|true|40|1]")
    end)
    test("death inventory: " .. toc .. " absent offer is falsey and recovery clears the offer", function()
        T.eq(ok(9, function(ctx)
            local idle = ResurrectGetOfferer() == nil
            ctx.character({player={dead=true, health=0, resurrectOffer={name="Guide", timer=true},
                selfResurrectOptions={{id=4,optionType=0,canUse=true}}}})
            local offered = J(ResurrectGetOfferer(),ResurrectHasSickness(),ResurrectHasTimer())
            C_DeathInfo.UseSelfResurrectOption(0,4)
            local clear = J(ResurrectGetOfferer()==nil,ResurrectHasTimer())
            ctx.character({player={ghost=true,resurrectOffer={name="Friend",sickness=true}}})
            return J(idle,offered,clear,ResurrectGetOfferer(),ResurrectHasSickness(),ResurrectHasTimer())
        end, toc), "returned [true|Guide|false|true|true|false|Friend|true|false]")
    end)
    test("death inventory: " .. toc .. " resurrection rechecks type, id and usability and consumes a valid choice once", function()
        T.eq(ok(9, function(ctx)
            local d = C_DeathInfo
            local idle = select("#", d.GetSelfResurrectOptions())
            ctx.character({player = {dead=true,health=0,maxHealth=30,selfResurrectOptions={
                {id=12,optionType=1,name="Item",canUse=false,isLimited=false,priority=1},
                {id=12,optionType=0,name="Spell",canUse=true,isLimited=true,priority=2,health=20},
                {id=13,optionType=0,name="Other",canUse=true,isLimited=false,priority=3}}}})
            d.GetSelfResurrectOptions()[1].canUse = true
            local got = watch("PLAYER_ALIVE")
            d.UseSelfResurrectOption(1,12)
            d.UseSelfResurrectOption(0,99)
            local before = J(UnitIsDead("player"), #got, d.GetSelfResurrectOptions()[1].canUse)
            local choice = GameDialogDefsUtil.GetSelfResurrectDialogOptions()
            d.UseSelfResurrectOption(0,12)
            d.UseSelfResurrectOption(0,12)
            return J(idle, before, choice.id, UnitIsDead("player"), UnitHealth("player"), #got, d.GetSelfResurrectOptions()==nil)
        end, toc), "returned [0|true|0|false|13|false|20|1|true]")
    end)
    test("death inventory: " .. toc .. " summon prompt and unit status agree on acceptance, cancellation and expiry", function()
        T.eq(ok(9, function(ctx)
            local s, i = C_SummonInfo, C_IncomingSummon
            local got = watch("CONFIRM_SUMMON")
            local function read() return J(s.GetSummonConfirmTimeLeft(), i.HasIncomingSummon("player"), i.IncomingSummonStatus("player")) end
            local idle = read()
            local spec = {player={summon={timeLeft=5, reason=1, areaName="Hall", summoner="Friend", skippingStartExperience=true}}}
            ctx.character(spec)
            ctx.advance(2)
            local prompt = J(read(), s.GetSummonConfirmAreaName(), s.GetSummonConfirmSummoner(), s.GetSummonReason(),
                s.IsSummonSkippingStartExperience(), got[1])
            s.ConfirmSummon()
            s.CancelSummon()
            local accepted = read()
            ctx.character(spec)
            s.CancelSummon()
            local declined = read()
            ctx.character(spec)
            ctx.advance(6)
            s.ConfirmSummon()
            return J(idle, prompt, accepted, declined, read(), s.GetSummonConfirmSummoner()==nil, #got)
        end, toc), "returned [0|false|0|3|true|1|Hall|Friend|1|true|CONFIRM_SUMMON|1|true|0|true|2|0|true|3|0|false|0|true|3]")
    end)
end

test("death inventory: reject incomplete or mistyped offers", function()
    charError({player={resurrectOffer={name=""}}}, "resurrectOffer")
    charError({player={resurrectOffer={name="Guide",timer=1}}}, "resurrectOffer")
end)

test("encounter state: death recaps keep historical health and events separate from corpse recovery", function()
    local function f(ctx)
        ctx.character({ player = { maxHealth = 15, dead = true }, location = { corpse = { recoveryDelay = 4 } },
            encounters = { latestRecapID = 8, recaps = { [8] = { link = "death:8", maxHealth = 300, events = { { amount = 45 }, { amount = 10 } } },
            [9] = { maxHealth = 490, events = { { amount = 17 } } } } } })
        local c = C_DeathRecap
        c.GetRecapEvents()[1].amount = 0
        local a = J(c.GetRecapMaxHealth(), c.GetRecapMaxHealth(9), c.GetRecapLink(), #c.GetRecapEvents(), DeathRecap_GetEvents(8)[1].amount,
            c.GetRecapEvents(9)[1].amount, c.HasRecapEvents(), c.HasRecapEvents(99), #c.GetRecapEvents(99), GetCorpseRecoveryDelay())
        ctx.advance(2)
        local half = GetCorpseRecoveryDelay()
        ctx.advance(3)
        return J(a, half, GetCorpseRecoveryDelay())
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [300|490|death:8|2|45|17|true|false|0|4|2|0]") end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("journal census: " .. toc .. " boss pins and section ancestry exclude siblings and cycles", function()
        T.eq(ok(9, function(ctx)
            local c = C_EncounterJournal
            ctx.character({ journal = { tiers = { { instances = { { id = 12, mapID = 9, dungeonAreaMapID = 21, name = "Raid", encounters = {
                { id = 15, name = "First", rootSectionID = 4, mapX = 0.3, mapY = 0.5, complete = true },
                { id = 16, uiMapID = 22, mapX = 0, mapY = 1 },
            } } } } }, entrances = { [3] = { { areaPoiID = 10, journalInstanceID = 12, position = { x = 0.4, y = 0.2 } } } },
                sections = { [4] = { firstChildSectionID = 5 }, [5] = { siblingSectionID = 6 },
                    [6] = { firstChildSectionID = 7 }, [7] = { siblingSectionID = 6 } } } })
            local rows = c.GetEncountersOnMap(21)
            c.GetDungeonEntrancesForMap(3)[1].position.x = 0
            local a = J(#rows, rows[1].encounterID, c.GetEncountersOnMap(22)[1].mapX, #c.GetEncountersOnMap(9),
                c.GetDungeonEntrancesForMap(3)[1].position.x, c.IsEncounterComplete(15), c.IsEncounterComplete(16))
            return J(a, select(4, EJ_GetMapEncounter(21, 1)), select(6, EJ_GetMapEncounter(21, 1)), J(EJ_GetSectionPath(7)),
                select("#", EJ_GetSectionPath(99)), c.GetEncounterJournalLink(Enum.JournalLinkTypes.Encounter, 15, "First", 2))
        end, toc), "returned [1|15|0|0|0.4|true|false|First|15|7|6|4|0||cff66bbff|Hjournal:1:15:2|h[First]|h|r]")
    end)

    test("journal census: " .. toc .. " search indexes sections and loot independently of class filters", function()
        T.eq(ok(9, function(ctx)
            local c = C_EncounterJournal
            ctx.character({ journal = { tiers = { { instances = { { id = 1, name = "Cave", isRaid = true, contentTuningID = 8,
                encounters = { { id = 2, name = "Troll", rootSectionID = 3, creatures = { { id = 4, name = "Guard" } } } },
                loot = { { lootID = 5, itemID = 41, name = "Helm", link = "Link", classID = 2, encounterID = 2 } } } } } },
                sections = { [3] = { title = "Cry" } } } })
            EJ_SelectInstance(1)
            EJ_SetDifficulty(3)
            EJ_SetLootFilter(1, 0)
            EJ_SetSearch("hELM")
            local a = J(EJ_GetNumLoot(), c.InstanceHasLoot(), EJ_InstanceIsRaid(), EJ_GetContentTuningID(),
                EJ_GetSearchSize(), EJ_GetSearchProgress(), EJ_IsSearchFinished(), EJ_GetNumSearchResults(), EJ_GetSearchResult(1))
            c.GetLootInfo(5).name = "changed"
            EJ_ResetLootFilter()
            EJ_SetSearch("cry")
            local b = J(c.GetLootInfo(5).name, c.GetLootInfo(41) == nil, EJ_GetNumLoot(), EJ_GetNumSearchResults(), J(EJ_GetSearchResult(1)))
            EJ_ClearSearch()
            local n = EJ_GetNumSearchResults()
            EJ_SetSearch("Guard")
            local t = select(2, EJ_GetSearchResult(1))
            EJ_EndSearch()
            c.SetTab(3)
            return J(a, b, n, t, EJ_GetNumSearchResults(), EJ_GetSearchSize(), EJ_GetInvTypeSortOrder(18),
                EJ_GetInvTypeSortOrder(21), ctx.character().journal.tab)
        end, toc), "returned [0|true|true|8|5|5|true|1|5|0|3|1|2|Link|Helm|true|1|1|3|3|3|1|2|nil|0|2|0|0|1|14|3]")
    end)
end

test("journal census: Forever previews invalidate loot and close resets transient state", function()
    T.eq(ok(9, function(ctx)
        local c = C_EncounterJournal
        ctx.character({ journal = { tiers = { {}, { instances = { { id = 12, difficulties = { 3 } } } } }, defaultTier = 2,
            baseDifficulties = { [17] = 3 } } })
        c.OnOpen()
        c.InitalizeSelectedTier()
        EJ_SelectInstance(12)
        c.SetPreviewMythicPlusLevel(4)
        c.SetPreviewPvpTier(6)
        c.StartArathiRPE()
        local x = ctx.character().journal
        local a = J(x.open, EJ_GetCurrentTier(), c.GetBaseDifficultyID(17), c.InstanceHasDifficultyID(3),
            c.InstanceHasDifficultyID(4), x.previewMythicPlusLevel, x.previewPvpTier, x.arathiRPE, EJ_IsLootListOutOfDate())
        c.OnClose()
        x = ctx.character().journal
        return J(a, x.open, x.previewMythicPlusLevel, x.previewPvpTier, EJ_IsLootListOutOfDate())
    end, FOREVER), "returned [true|2|3|true|false|4|6|true|true|false|nil|nil|false]")
end)

test("encounter state: journal selections, shared loot, filters and section links use one catalog", function()
    local function f(ctx)
        local j = C_EncounterJournal
        ctx.character({ journal = { tiers = { { instances = {} }, { instances = { {
            id = 10, name = "Vault", mapID = 101, difficulties = { 1, 2 },
            encounters = { { id = 11, name = "Left", rootSectionID = 14, creatures = { { id = 33 } } }, { id = 12, name = "Right" } },
            loot = { { itemID = 90, encounterIDs = { 11, 12 }, name = "Ring", filterType = 12 },
                { itemID = 91, encounterID = 11, name = "Hat", filterType = 0, specID = 71, classID = 1 },
                { itemID = 92, encounterID = 12, name = "Glove", filterType = 6, difficultyID = 2 } }
        } } } }, sections = { [14] = { title = "Phase", firstChildSectionID = 15 }, [15] = { title = "Dance", iconFlags = { 3, 1 } } } } })
        EJ_SelectTier(2); EJ_SelectInstance(10); EJ_SetDifficulty(1)
        local first = j.GetLootInfoByIndex(1)
        first.name = "changed"
        local a = J(EJ_GetInstanceByIndex(1, false), EJ_GetInstanceInfo(), EJ_GetEncounterInfoByIndex(1), EJ_GetNumLoot(),
            EJ_GetNumEncountersForLootByIndex(1), j.GetLootInfoByIndex(1).name, j.GetLootInfoByIndex(1, 2).encounterID,
            j.GetLootInfoByIndex(1, 3) == nil, j.GetInstanceForGameMap(101), EJ_HandleLinkPath(Enum.JournalLinkTypes.Section, 15))
        EJ_SelectEncounter(11)
        j.SetSlotFilter(Enum.ItemSlotFilterType.Head)
        local hat = j.GetLootInfoByIndex(1).itemID
        EJ_SetLootFilter(1, 72)
        local b = J(hat, EJ_GetNumLoot(), EJ_GetCreatureInfo(1), EJ_GetLootFilter())
        j.ResetSlotFilter(); EJ_SetLootFilter(0, 0); EJ_SelectEncounter(12); EJ_SetDifficulty(2)
        local c = J(EJ_GetNumLoot(), j.GetLootInfoByIndex(2).itemID, table.concat(j.GetSectionIconFlags(15), ","))
        EJ_SelectTier(1)
        return J(a, b, c, EJ_GetNumLoot())
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [10|Vault|Left|2|2|Ring|12|true|10|10|11|15|2|91|0|33|1|72|2|92|3,1|0]") end
end)

test("encounter state: encounter controls round trip independently of warning visibility", function()
    local function f(ctx)
        ctx.state({ flags = { encounterInProgress = true, encounterSuppressingRelease = true, encounterLimitingResurrections = true,
            showTimelineForEncounter = true } })
        local c, w = C_InstanceEncounter, C_EncounterWarnings
        w.SetPlayCustomSoundsWhenHidden(true); w.SetWarningsShown(false)
        local a = J(IsEncounterInProgress(), IsEncounterSuppressingRelease(), IsEncounterLimitingResurrections(), c.ShouldShowTimelineForEncounter(),
            w.GetPlayCustomSoundsWhenHidden(), w.GetWarningsShown())
        w.SetWarningsShown(true); w.SetPlayCustomSoundsWhenHidden(false)
        ctx.state({ flags = {} })
        return J(a, c.IsEncounterInProgress(), c.IsEncounterSuppressingRelease(), c.IsEncounterLimitingResurrections(),
            c.ShouldShowTimelineForEncounter(), w.GetWarningsShown(), w.GetPlayCustomSoundsWhenHidden())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|true|true|true|true|false|false|false|false|false|true|false]")
    end
end)

test("encounter state: Forever opens only a loaded recap frame", function()
    T.eq(ok(9, function()
        local savedLoad, savedFrame = DeathRecap_LoadUI, DeathRecapFrame
        local opened = {}
        DeathRecapFrame = { OpenRecap = function(_, id) opened[#opened + 1] = id end }
        DeathRecap_LoadUI = function() return false end
        OpenDeathRecapUI(31)
        DeathRecap_LoadUI = function() return true end
        OpenDeathRecapUI(32)
        DeathRecap_LoadUI, DeathRecapFrame = savedLoad, savedFrame
        return table.concat(opened, ",")
    end, FOREVER), "returned [32]")
end)

test("encounter state: modified map and follower status track the active instance", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ instance = { instanceID = 45, type = "party", followerDungeon = true, modified = { normalItemLevel = 50 } } })
        local get = C_ModifiedInstance.GetModifiedInstanceInfoFromMapID
        get(45).normalItemLevel = 0
        local a = J(C_LFGInfo.IsInLFGFollowerDungeon(), get(45).normalItemLevel, get(99) == nil)
        ctx.character({ instance = false })
        return J(a, C_LFGInfo.IsInLFGFollowerDungeon(), get(45) == nil)
    end, FOREVER), "returned [true|50|true|false|true]")
end)

test("spell dispatch: targeting rejects invalid units, commits once and stops a player cast", function()
    local function f(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { { id = 99, name = "Bolt", harmful = true, castTime = 2000 },
            { id = 100, name = "Heal", helpful = true, castTime = 1500 }, { id = 101, passive = true } } } } },
            focus = { name = "Foe", hostile = true }, mouseover = { name = "Far", hostile = true, inRange = false } })
        local got = watch("UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP")
        CastSpell(1, "spell")
        local pending = J(SpellIsTargeting(), SpellCanTargetUnit("player"), SpellCanTargetUnit("focus"), SpellCanTargetUnit("mouseover"),
            IsSelectedSpellBookItem(1, "spell"), IsSelectedSpellBookItem(2, "spell"))
        SpellTargetUnit("player")
        local rejected = SpellIsTargeting()
        SpellTargetUnit("focus")
        local started = J(SpellIsTargeting(), UnitCastingInfo("player"), UnitSpellTargetName("player"), SpellStopCasting(), UnitCastingInfo("player") == nil)
        CastSpellByName("Heal", "player")
        local heal = UnitCastingInfo("player")
        SpellStopCasting()
        CastSpellByID(99)
        local cancel = SpellStopTargeting()
        CastSpellByID(101); CastSpellByID(999)
        return J(pending, rejected, started, heal, cancel, SpellIsTargeting(), #got)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|false|true|false|true|false|true|false|Bolt|Foe|true|true|Heal|true|false|4]")
    end
end)

test("spell dispatch: enabled range checks track changed targets and stop after unsubscribe", function()
    local function f(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { { id = 99, name = "Bolt", hasRange = true } } } } },
            actionbars = { [1] = { type = "spell", id = 99 } }, focus = { name = "Far", inRange = false } })
        local got = watch("SPELL_RANGE_CHECK_UPDATE")
        C_Spell.EnableSpellRangeCheck(99, true)
        ctx.character({ target = { name = "Near", inRange = true } })
        ctx.character({ target = { name = "Still near", inRange = true } })
        TargetUnit("focus"); ClearTarget()
        C_Spell.EnableSpellRangeCheck(99, false)
        TargetUnit("focus")
        return J(ActionHasRange(1), C_ActionBar.HasRangeRequirements(2), table.concat(got, ","))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|false|SPELL_RANGE_CHECK_UPDATE|99|true|true,SPELL_RANGE_CHECK_UPDATE|99|false|true,SPELL_RANGE_CHECK_UPDATE|99|false|false]")
    end
end)

test("spell dispatch: macro deletion preserves character slots and renumbers account actions", function()
    local function f(ctx)
        ctx.character({ macros = { { name = "Gone" }, { name = "Potion", body = "/use [help] Red" },
            { name = "Own", character = true, body = "/use item:951" } },
            bags = { [0] = { slots = { { id = 951, name = "Red", link = "item:951" } } } },
            actionbars = { [1] = { type = "macro", id = 1 }, [2] = { type = "macro", id = 2 }, [3] = { type = "macro", id = 121 } } })
        local got = watch("UPDATE_MACROS")
        DeleteMacro(1); DeleteMacro(99)
        local a = J(GetMacroIndexByName("Potion"), GetMacroIndexByName("Own"), J(GetMacroItem(1)), GetMacroItem("Own"),
            HasAction(1), (select(2, GetActionInfo(2))), (select(2, GetActionInfo(3))), GetNumMacros())
        DeleteMacro("Own")
        return J(a, GetMacroIndexByName("Own"), HasAction(3), #got, GetNumMacros())
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [1|121|Red|item:951|Red|false|1|121|1|1|0|false|2|1|0]") end
end)

test("spell dispatch: action outfits, profession quality and autocast consult their own slots", function()
    local function f(ctx)
        ctx.character({ player = { gearOutfitID = 13 }, actionbars = { [1] = { type = "outfit", id = 13 },
            [2] = { type = "item", id = 13, professionQuality = { quality = 2 } } },
            spellbook = { tabs = { { spells = { { id = 71, autoCastAllowed = true, autoCastEnabled = false, tradeSkillLink = "trade:71" } } } } } })
        local b = C_ActionBar
        local a = J(b.IsEquippedGearOutfitAction(1), b.IsEquippedGearOutfitAction(2))
        if GetSpellAutocast then return J(a, GetSpellTradeSkillLink(71), GetSpellAutocast(1, "spell")) end
        b.GetProfessionQualityInfo(2).quality = 3
        return J(a, b.GetProfessionQualityInfo(1) == nil, b.GetProfessionQualityInfo(2).quality)
    end
    T.eq(ok(9, f, ERA), "returned [true|false|trade:71|true|false]")
    T.eq(ok(9, f, FOREVER), "returned [true|false|true|2]")
end)

test("spell dispatch: assisted rotation is distinct from its action spell and cursor placement swaps slots", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { assistedCombat = { actionSpell = 70, rotation = { 99, 100 } }, nextCast = 100 },
            spellbook = { tabs = { { spells = { 99 } } } }, actionbars = { [4] = { type = "spell", id = 100, assisted = true } } })
        local a = C_AssistedCombat
        a.GetRotationSpells()[1] = 77
        C_ActionBar.PutActionInSlot(4)
        local before = J(a.GetActionSpell(), table.concat(a.GetRotationSpells(), ","), a.GetNextCastSpell(), C_ActionBar.IsAssistedCombatAction(4))
        C_SpellBook.PickupSpellBookItem(1, 0)
        C_ActionBar.PutActionInSlot(4)
        return J(before, C_ActionBar.GetSpell(4), C_ActionBar.IsAssistedCombatAction(4), CursorHasSpell())
    end, FOREVER), "returned [70|99,100|100|true|99|false|true]")
end)

test("level 9 character: Era cast fallbacks follow the player through a cast, channel and expiry", function()
    T.eq(ok(9, function(ctx)
        local idle = CastingInfo() == nil and ChannelInfo() == nil
        ctx.character({ casting = {
            player = { name = "Fireball", spellID = 133, castID = "Cast-1", duration = 3, delay = 150 },
            target = { name = "Other", spellID = 116, duration = 8 },
        } })
        local cast = J(CastingInfo("target")) == J(UnitCastingInfo("player"))
        local name, count, other = CastingInfo(), select("#", CastingInfo()), ChannelInfo()
        ctx.character({ casting = { player = { name = "Arcane Missiles", channel = true, spellID = 5143, duration = 2 } } })
        local channel = J(ChannelInfo()) == J(UnitChannelInfo("player"))
        local ch, n, missing = ChannelInfo(), select("#", ChannelInfo()), CastingInfo()
        ctx.advance(2)
        return J(idle, cast, name, count, other, channel, ch, n, missing, (ChannelInfo()))
    end, ERA), "returned [true|true|Fireball|11|nil|true|Arcane Missiles|11|nil|nil]")
    T.eq(ok(9, function() return type(CastingInfo), type(ChannelInfo) end, FOREVER), "returned [nil, nil]")
end)

test("level 9 character: Era cast fallbacks resolve overridden unit globals at call time", function()
    T.eq(ok(9, function()
        local enabled = GetCVarBool("loadDeprecationFallbacks")
        SetCVar("loadDeprecationFallbacks", "0")
        local cast, channel = UnitCastingInfo, UnitChannelInfo
        UnitCastingInfo = function(unit) return unit, nil, "cast" end
        UnitChannelInfo = function(unit) return unit, nil, "channel" end
        local result = J(enabled, J(CastingInfo()), J(ChannelInfo("target")))
        UnitCastingInfo, UnitChannelInfo = cast, channel
        return result
    end, ERA), "returned [true|player|nil|cast|player|nil|channel]")
end)

test("level 9 money cleanup reuses named tooltip rows with new labels and amounts", function()
    local function run()
        local t = GameTooltip
        SetTooltipMoney(t, 12345, "AUCTION_TOOLTIP", "Bid", "each")
        SetTooltipMoney(t, 200)
        local a, b = GameTooltipMoneyFrame1, GameTooltipMoneyFrame2
        if not (a and b) then return "no money rows" end
        local before = J(t:NumLines(), t.shownMoneyFrames, t.numMoneyFrames, t.hasMoney, a.moneyType, a.staticMoney, b.staticMoney,
            GameTooltipMoneyFrame1PrefixText:GetText(), GameTooltipMoneyFrame1SuffixText:GetText(), a.GoldButton:GetText(),
            a.SilverButton:GetText(), a.CopperButton:GetText())
        GameTooltip_ClearMoney(t)
        local hidden = not a:IsShown() and not b:IsShown()
        SetTooltipMoney(t, 50)
        return J(before, hidden, t.shownMoneyFrames, t.numMoneyFrames, a == GameTooltipMoneyFrame1, a.moneyType, a.staticMoney,
            a:IsShown(), b:IsShown(), a.CopperButton:GetText(), GameTooltipMoneyFrame1PrefixText:GetText() ~= "Bid")
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [2|2|2|1|AUCTION_TOOLTIP|12345|200|Bid|each|1|23|45|true|1|2|true|STATIC|50|true|false|50|true]")
    end
end)

test("level 9 money cleanup hides existing frame slots, resets pickup and clears alignment only on Era", function()
    local function run()
        local tip = { shownMoneyFrames = 3, GetName = function() return "ScanTip" end }
        local function button() return { EnableMouse = function(self, enabled) self.mouse = enabled end } end
        local function frame()
            return { Hide = function(self) self.hidden = true end, GoldButton = button(), SilverButton = button(), CopperButton = button(),
                staticMoney = 1001, alignPrefixWidth = 1, alignGoldWidth = 2, alignSilverWidth = 3, alignCopperWidth = 4, alignMoneyWidth = 5 }
        end
        local a, b, extra = frame(), frame(), frame()
        _G.ScanTipMoneyFrame1, _G.ScanTipMoneyFrame3, _G.ScanTipMoneyFrame4 = a, b, extra
        MoneyFrame_SetType(a, "PLAYER")
        local pickup = a.GoldButton.mouse
        GameTooltip_ClearMoney(tip)
        GameTooltip_ClearMoney(tip)
        local result = J(tip.shownMoneyFrames, a.hidden, b.hidden, extra.hidden, pickup, a.moneyType, b.moneyType, a.info == b.info,
            a.info and a.info.UpdateFunc(a), a.GoldButton.mouse, a.SilverButton.mouse, a.CopperButton.mouse,
            a.alignPrefixWidth, a.alignGoldWidth, a.alignSilverWidth, a.alignCopperWidth, a.alignMoneyWidth)
        if MoneyFrame_ResetAlignment then MoneyFrame_ResetAlignment("ScanTipMoneyFrame4") end
        _G.ScanTipMoneyFrame1, _G.ScanTipMoneyFrame3, _G.ScanTipMoneyFrame4 = nil, nil, nil
        return J(result, extra.alignMoneyWidth)
    end
    local prefix = "returned [nil|true|true|nil|true|STATIC|STATIC|true|1001|false|false|false|"
    T.eq(ok(9, run, ERA), prefix .. "nil|nil|nil|nil|nil|nil]")
    T.eq(ok(9, run, FOREVER), prefix .. "1|2|3|4|5|5]")
end)

test("level 9 money cleanup runs before inserted frames when the Era tooltip clears", function()
    T.eq(ok(9, function()
        local money, inserted = GameTooltip_ClearMoney, GameTooltip_ClearInsertedFrames
        local calls = {}
        GameTooltip_ClearMoney = function(tip) calls[#calls + 1] = tip == GameTooltip and "money" end
        GameTooltip_ClearInsertedFrames = function(tip) calls[#calls + 1] = tip == GameTooltip and "inserted" end
        GameTooltipMixin.OnTooltipCleared(GameTooltip)
        GameTooltip_ClearMoney, GameTooltip_ClearInsertedFrames = money, inserted
        return table.concat(calls, ",")
    end, ERA), "returned [money,inserted]")
end)

test("level 9 registered settings apply pending false values only on commit and can revert or force them", function()
    local function run()
        local category, db = Settings.RegisterVerticalLayoutCategory("CT"), { enabled = true }
        local s = Settings.RegisterAddOnSetting(category, "CT_APPLY", "enabled", db, "boolean", "Show", true)
        s:SetCommitFlags(Settings.CommitFlag.Apply, Settings.CommitFlag.Revertable)
        local log = ""
        s:SetValueChangedCallback(function(_, value) log = log .. (value and "Y" or "N") end)
        Settings.SetValue("CT_APPLY", false)
        assert(Settings.GetValue("CT_APPLY") == false and db.enabled and s:IsModified())
        s:NotifyUpdate()
        s:Revert()
        assert(s:GetValue() and not s:IsModified())
        s:SetValue(false)
        s:LockPendingValue()
        assert(s:Revert() == false)
        s:Commit()
        assert(db.enabled == false and not s:IsModified())
        Settings.SetValue("CT_APPLY", true, true)
        local n = Settings.RegisterAddOnSetting(category, "CT_COUNT", "count", db, "number", "Count", 1)
        n:AddCommitFlag(Settings.CommitFlag.Apply)
        n:SetValue(1.0000001)
        local old, warning = geterrorhandler
        geterrorhandler = function() return function(msg) warning = msg end end
        n:Commit()
        geterrorhandler = old
        assert(warning and warning:find("without a pending value", 1, true), "empty commit did not warn")
        return db.enabled, log, n:GetValue(), n:IsModified(), ApproximatelyEqual(0, 0.5, 0.5)
    end
    for _, client in ipairs({ERA, FOREVER}) do T.eq(ok(9, run, client), "returned [true, NYYNNY, 1, false, false]") end
end)

test("level 9 registered settings seed missing defaults once, keep false and resolve callbacks by variable", function()
    local function run()
        local cat = Settings.RegisterVerticalLayoutCategory("CT")
        local db, owner, log = { saved = false }, {}, {}
        local setting
        local handle = Settings.SetOnValueChangedCallback("CT_OPT", function(o, s, v)
            if o == owner and s == setting then log[#log + 1] = tostring(v) end
        end, owner)
        setting = Settings.RegisterAddOnSetting(cat, "CT_OPT", "opt", db, "boolean", "Opt", false)
        Settings.RegisterAddOnSetting(cat, "CT_SAVED", "saved", db, "boolean", "Saved", true)
        local initial = J(db.opt, Settings.GetValue("CT_SAVED"), Settings.GetSetting("CT_OPT") == setting)
        local direct = {}
        setting:SetValueChangedCallback(function(s, v) if s == setting then direct[#direct + 1] = tostring(v) end end)
        Settings.SetValue("CT_OPT", true)
        Settings.SetValue("CT_OPT", true)
        local reset = setting:SetValueToDefault()
        handle:Unregister()
        db.opt = nil
        Settings.NotifyUpdate("CT_OPT")
        local missing = Settings.GetValue("CT_OPT")
        return J(initial, reset, table.concat(log, "/"), table.concat(direct, "/"), missing)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [false|false|true|true|true/true/false|true/true/false/nil|nil]")
    end
end)

test("level 9 registered settings guard proxy writes and read live defaults and external updates", function()
    local function run()
        local cat = Settings.RegisterVerticalLayoutCategory("CT")
        local current, default, writes, seen = nil, false, 0, {}
        local s = Settings.RegisterProxySetting(cat, "CT_P", "boolean", "P", function() return default end,
            function() return current end, function(v)
                writes, current = writes + 1, v
                Settings.SetValue("CT_P", not v)
            end)
        local initial = J(Settings.GetValue("CT_P"), s:GetDefaultValue())
        Settings.SetOnValueChangedCallback("CT_P", function(_, setting, value)
            if setting == s then seen[#seen + 1] = tostring(value) end
        end)
        Settings.SetValue("CT_P", false)
        Settings.SetValue("CT_P", false, true)
        default = true
        s:SetValueToDefault()
        current = false
        Settings.NotifyUpdate("CT_P")
        return J(initial, writes, current, table.concat(seen, "/"))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [nil|false|2|false|false/false/true/false]")
    end
end)

test("level 9 registered settings reject unknown writes and type errors without changing stored data", function()
    local function run()
        local cat = Settings.RegisterVerticalLayoutCategory("CT")
        local db = { number = 0 }
        local s = Settings.RegisterAddOnSetting(cat, "CT_N", "number", db, "number", "Number")
        Settings.NotifyUpdate("MISSING")
        return J(select("#", Settings.GetValue("MISSING")), (pcall(Settings.SetValue, "MISSING", true)),
            (pcall(Settings.SetValue, "CT_N", false)), s:SetValueToDefault(), db.number)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [1|false|false|false|0]")
    end
end)

test("level 9 registered settings keep the original variable and replace a callback by owner", function()
    local function run()
        local cat = Settings.RegisterVerticalLayoutCategory("CT")
        local owner, calls = {}, 0
        local s = Settings.RegisterAddOnSetting(cat, "CT_S", "flag", {}, nil, "S", false)
        local duplicate = pcall(Settings.RegisterAddOnSetting, cat, "CT_S", "flag", {}, "boolean", "S", true)
        local invalid = pcall(Settings.RegisterProxySetting, cat, "CT_BAD", "string", "Wrong", false,
            function() return "" end, function() end)
        Settings.SetOnValueChangedCallback("CT_S", function() calls = calls + 10 end, owner)
        local handle = Settings.SetOnValueChangedCallback("CT_S", function() calls = calls + 1 end, owner)
        s:SetValue(true)
        handle:Unregister()
        s:SetValue(false)
        return J(duplicate, invalid, Settings.GetSetting("CT_S") == s, s:GetVariableType(), calls)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [false|false|true|boolean|1]")
    end
end)

test("level 9 character: every function the model answers is installed from character-state", function()
    local restore = H.snapshot()
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
        clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
    for _, name in ipairs({ "UnitExists", "UnitName", "UnitHealth", "GetInventoryItemLink", "C_Container.GetContainerItemInfo", "UnitAura", "GetQuestLogTitle",
        "GetSpellBookItemName", "GetActionInfo", "GetRaidRosterInfo", "GetFactionInfo", "GetSkillLineInfo", "GetInboxHeaderInfo", "GetGuildRosterInfo",
        "GetSpellCooldown", "GetCursorInfo", "GetInstanceInfo", "IsInGroup", "GetMoney" }) do
        T.eq(st.installedFrom[name], "character-state", name)
    end
    T.ok(st.character and st.character.set, "st.character")
    T.eq(st.installedFrom.GetCVar, "fake_defaults.lua (behavior)")
    restore()
end)

test("level 9 character: ctx.character needs level 9, and a bad area or item raises", function()
    local d8, s8 = at(8, function(ctx) ctx.character({ money = 1 }) end, ERA)
    T.eq(s8.ok, false)
    T.ok(tostring(s8.detail):find("needs offline level 9", 1, true), s8.detail)
    charError({ nonsense = 1 }, "unknown area nonsense")
    charError({ equipment = { [30] = 1 } }, "not an inventory slot")
    charError({ equipment = { [1] = "x" } }, "an item is an id")
    charError({ bags = { [0] = { slots = { [99] = 1 } } } }, "outside its 20 slots")
    charError({ group = { type = "guild", members = {} } }, "party")
    charError({ money = -1 }, "number of copper")
    charError({ auras = { player = { { spellId = 1 } } } }, "needs a name")
end)

test("level 9 character: equipment answers from the slots and fires its events", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED")
        ctx.character({ equipment = { [1] = { id = 12640, quality = 4, durability = 30, maxDurability = 60, texture = 133070 }, [16] = 19019 } })
        local dur, max = GetInventoryItemDurability(1)
        return J(GetInventoryItemLink("player", 1), GetInventoryItemID("player", 1), GetInventoryItemTexture("player", 1), GetInventoryItemQuality("player", 1),
            dur, max, GetInventoryItemID("player", 16), GetInventoryItemLink("player", 2), GetInventoryItemID("target", 1), (GetInventorySlotInfo("HEADSLOT")),
            (GetRepairAllCost()), table.concat(got, ","))
    end, ERA), "returned [|cffa335ee|Hitem:12640::::::::60::::::::::|h[Lionheart Helm]|h|r|12640|133070|4|30|60|19019|nil|nil|1|300|PLAYER_EQUIPMENT_CHANGED|1|false,PLAYER_EQUIPMENT_CHANGED|16|false,UNIT_INVENTORY_CHANGED|player]")
end)

-- gap I3: measured on Era 1.15.9 and Forever 1.60.1: one value away from a repair vendor, two at one, the second true only when something needs repair.
test("level 9 character: GetRepairAllCost answers one value without a repair vendor, and two at one with true only for a cost", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [1] = { id = 12640, durability = 30, maxDurability = 60 } } })
        local a = select("#", GetRepairAllCost())
        ctx.character({ merchant = { canRepair = true } })
        local b, c = GetRepairAllCost()
        ctx.character({ equipment = { [1] = { id = 12640, durability = 60, maxDurability = 60 } } })
        local d, e = GetRepairAllCost()
        return J(a, select("#", GetRepairAllCost()), b, c, d, e)
    end, ERA), "returned [1|2|300|true|0|false]")
end)

-- gap I4: measured on Era 1.15.9 and Forever 1.60.1: an id that does not exist answers no value (not nil); a nil argument is an error.
test("level 9 character: GetItemInfo and GetItemInfoInstant answer no value for an id that does not exist and fail on nil", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local function count(f, ...) return select("#", f(...)) end
            local a = J(count(C_Item.GetItemInfo, 999999999), count(C_Item.GetItemInfo, 0), count(C_Item.GetItemInfo, -1), count(C_Item.GetItemInfo, "notanitem"),
                count(C_Item.GetItemInfoInstant, 999999999), count(C_Item.GetItemInfoInstant, "item:999999999"))
            local e1, e2 = select(2, pcall(C_Item.GetItemInfo, nil)), select(2, pcall(C_Item.GetItemInfoInstant, nil))
            return J(a, tostring(e1):find("Usage", 1, true) ~= nil, tostring(e2):find("Usage", 1, true) ~= nil)
        end, client), "returned [0|0|0|0|0|0|true|true]")
    end
end)

-- gap I20: the link of a real item on Era 1.15.9 and Forever 1.60.1 (empty fields; Forever has a colour name and 1482 after the level).
test("level 9 character: an item the test names gets the link format measured on each client", function()
    local function link() return function(ctx)
        ctx.character({ equipment = { [1] = { id = 12640, quality = 3, name = "Helm" } } })
        return GetInventoryItemLink("player", 1)
    end end
    T.eq(ok(9, link(), ERA), "returned [|cff0070dd|Hitem:12640::::::::60::::::::::|h[Helm]|h|r]")
    T.eq(ok(9, link(), FOREVER), "returned [|cnIQ3:|Hitem:12640::::::::60:1482:::::::::|h[Helm]|h|r]")
end)

-- gap I9: GetLootSlotInfo of an item answers nine values on Era and ten on Forever, the quality fifth; LOOT_OPENED has one argument on Era and two on Forever.
test("level 9 character: a loot slot answers the measured values and LOOT_OPENED the measured arguments", function()
    local function f(ctx)
        local got = watch("LOOT_OPENED")
        ctx.character({ loot = { { id = 2592, count = 3, quality = 2, name = "Cloth" } } })
        return J(select("#", GetLootSlotInfo(1)), select(4, GetLootSlotInfo(1)), select(5, GetLootSlotInfo(1)), table.concat(got, ","))
    end
    T.eq(ok(9, f, ERA), "returned [9|nil|2|LOOT_OPENED|false]")
    T.eq(ok(9, f, FOREVER), "returned [10|nil|2|LOOT_OPENED|false|false]")
end)

test("artifact census: bag view, equipped and respec records stay distinct", function()
    T.eq(ok(9, function(ctx)
        local c = C_ArtifactUI
        local bag, main = { bagID = 0, slotIndex = 1 }, { equipmentSlotIndex = 16 }
        ctx.character({ bags = { [0] = { slots = { { id = 71, quality = 6, artifactDisabled = true,
            artifact = { tier = 3, art = { titleName = "Bag" } } } } } },
            equipment = { [16] = { id = 72, quality = 6, artifact = { art = { titleName = "Main" } } } } })
        ctx.state({ progression = { artifactUI = { location = bag, respecLocation = main, obtained = 2 } } })
        local before = J(c.IsArtifactItem(bag), c.GetArtifactItemID(), c.GetEquippedArtifactItemID(), (c.GetRespecArtifactInfo()),
            c.IsViewedArtifactEquipped(), c.IsArtifactDisabled(), c.GetArtifactTier(), c.GetNumObtainedArtifacts(),
            c.GetArtifactArtInfo().titleName, c.GetRespecArtifactArtInfo().titleName)
        c.Clear()
        return J(before, select("#", c.GetArtifactInfo()), c.GetEquippedArtifactItemID())
    end, FOREVER), "returned [true|71|72|72|false|true|3|2|Bag|Main|0|72]")
end)

test("artifact census: forge purchase consumes rank costs and rejects repeats", function()
    T.eq(ok(9, function(ctx)
        local c = C_ArtifactUI
        ctx.character({ equipment = { [16] = { id = 70, quality = 6, artifact = {
            tier = 1, xp = 15, powerIDs = { 7, 9 }, powers = { [7] = { maxRank = 1, currentRank = 0 },
            [9] = { prereqsMet = false, maxRank = 1 } }, links = { [7] = { 9 } } } } } })
        ctx.state({ progression = { artifactUI = { location = { equipmentSlotIndex = 16 }, atForge = true },
            artifactCosts = { [1] = { [0] = 10, [1] = 20 } } } })
        local before = J(c.GetTotalPowerCost(1, 2, 1), c.GetPowers()[1], c.GetPowerLinks(7)[1],
            c.AddPower(9), c.AddPower(7), c.AddPower(7), c.IsPowerKnown(7))
        local info = c.GetPowerInfo(7)
        info.currentRank = 8
        local _, _, _, _, xp = c.GetEquippedArtifactInfo()
        return J(before, c.GetPointsRemaining(), c.GetTotalPurchasedRanks(), c.GetPowerInfo(7).currentRank, xp)
    end, FOREVER), "returned [30|7|9|false|true|false|true|5|1|1|5]")
end)

test("artifact census: locked matching slots preserve cursor until accepted", function()
    T.eq(ok(9, function(ctx)
        local c = C_ArtifactUI
        ctx.character({ bags = { [0] = { slots = { { id = 73 } } } },
            equipment = { [16] = { id = 72, quality = 6, artifact = { relicSlots = {
                { slotTypeName = "Void", lockedReason = "Locked" }, { slotTypeName = "Void" } } } } } })
        ctx.state({ progression = { artifactUI = { location = { equipmentSlotIndex = 16 },
            relics = { [73] = { slotTypeName = "Void", name = "Stone", powerIDs = { 9, 2 }, itemLevelIncrease = 5 } } } } })
        C_Container.PickupContainerItem(0, 1)
        c.ApplyCursorRelicToSlot(1)
        local a = J(c.GetNumRelicSlots(true), c.GetEquippedArtifactNumRelicSlots(false),
            c.GetEquippedRelicLockedReason(1), CursorHasItem(), c.CanApplyCursorRelicToSlot(2),
            c.CanApplyRelicItemIDToSlot(73, 1), c.CanApplyArtifactRelic(73, true))
        c.ApplyCursorRelicToSlot(2)
        return J(a, CursorHasItem(), C_Container.GetContainerItemID(0, 1), c.DoesEquippedArtifactHaveAnyRelicsSlotted(),
            (c.GetRelicInfo(2)), c.GetItemLevelIncreaseProvidedByRelic("item:73"), c.GetPowersAffectedByRelic(2))
    end, FOREVER), "returned [1|2|Locked|true|true|false|true|false|nil|true|Stone|5|9|2]")
end)

test("artifact census: locked previews stay separate from applied appearances", function()
    T.eq(ok(9, function(ctx)
        local c = C_ArtifactUI
        ctx.character({ equipment = { [16] = { id = 70, quality = 6, artifact = { artifactAppearanceID = 1,
            appearanceSets = { { artifactAppearanceSetID = 30, appearances = {
                { artifactAppearanceID = 3 }, { artifactAppearanceID = 4, unlocked = true } } } } } } } })
        ctx.state({ progression = { artifactUI = { location = { equipmentSlotIndex = 16 }, atForge = true } } })
        c.SetPreviewAppearance(3)
        c.SetAppearance(3)
        local a = J(c.GetPreviewAppearance(), (select(8, c.GetArtifactInfo())), (c.GetAppearanceInfoByID(4)),
            (c.GetAppearanceInfo(1, 2)), select("#", c.GetAppearanceInfoByID(4)), select("#", c.GetAppearanceInfo(1, 2)))
        c.SetAppearance(4)
        c.SetPreviewAppearance(nil)
        c.SetForgeCamera()
        c.SetForgeRotation(1, 2, 3)
        return J(a, c.GetPreviewAppearance(), (select(8, c.GetEquippedArtifactInfo())), c.GetForgeRotation())
    end, FOREVER), "returned [3|1|30|4|14|13|nil|4|1|2|3]")
end)

test("paper doll: cursor moves real copies, rejects wrong slots and releases equipment locks", function()
    local function f(ctx)
        local b, p = C_Container, C_PaperDollInfo
        local fits = p.CursorCanGoInSlot or CursorCanGoInSlot
        ctx.character({ bags = { [0] = { slots = { { id = 991007, equipLoc = "INVTYPE_FINGER", link = "item:991007:42", isNew = true } } } },
            equipment = { [11] = { id = 991008, equipLoc = "INVTYPE_FINGER" }, [5] = { id = 991009, locked = true } } })
        PickupInventoryItem(5)
        local a = J(CursorHasItem(), IsInventoryItemLocked(5))
        b.PickupContainerItem(0, 1)
        EquipCursorItem(5)
        local x = J(fits(11), fits(5), p.CanAutoEquipCursorItem(), CursorHasItem(), b.GetContainerItemID(0, 1))
        AutoEquipCursorItem()
        local y = J(GetInventoryItemID("player", 11), GetInventoryItemLink("player", 12), CursorHasItem(), b.GetContainerItemID(0, 1))
        local loc = ItemLocation:CreateFromEquipmentSlot(12)
        PickupInventoryItem(12)
        local z = J(IsInventoryItemLocked(12), C_Item.IsLocked(loc), select(3, GetCursorInfo()))
        ClearCursor()
        local unlocked = not C_Item.IsLocked(loc)
        PickupInventoryItem(12); b.PickupContainerItem(0, 2)
        b.PickupContainerItem(0, 2); PickupInventoryItem(11)
        return J(a, x, y, z, unlocked, C_Item.GetItemID(loc), GetInventoryItemID("player", 11), b.GetContainerItemID(0, 2), CursorHasItem())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [false|true|true|false|true|true|991007|991008|item:991007:42|false|nil|true|true|item:991007:42|true|nil|991007|991008|false]")
    end
end)

test("paper doll: new item flags follow the copy and clear independently", function()
    local function f(ctx)
        local n, b = C_NewItems, C_Container
        ctx.character({ bags = { [0] = { slots = { { id = 25, isNew = true }, { id = 25, isNew = true } } } } })
        n.RemoveNewItem(0, 1)
        b.PickupContainerItem(0, 2); b.PickupContainerItem(0, 3)
        local a = J(n.IsNewItem(0, 1), n.IsNewItem(0, 2), n.IsNewItem(0, 3))
        n.RemoveNewItem(0, 2); n.ClearAll()
        return J(a, n.IsNewItem(0, 3))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [false|false|true|false]") end
end)

test("paper doll: alerts use display indices, bags use inventory ids and item use forwards its target", function()
    local function f(ctx)
        ctx.character({ bags = { [1] = { item = { id = 991004 }, bagType = 32, size = 6 } },
            equipment = { [18] = { id = 991003, classID = 2, subClassID = 19 }, [5] = { id = 991002, durability = 0, maxDurability = 50 } } })
        local a = J(GetInventoryAlertStatus(3), HasWandEquipped(), IsInventoryItemProfessionBag("player", 20), IsInventoryItemProfessionBag("player", 19))
        PickupBagFromSlot(20)
        local id = select(2, GetCursorInfo())
        ClearCursor()
        local use = UseItemByName or C_Item.UseItemByName
        use("item:991002", "target")
        local u = ctx.state().used[1]
        ctx.character({ equipment = {} })
        return J(a, id, u.id, u.target, HasWandEquipped(), GetInventoryAlertStatus(3))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [2|true|true|false|991004|991002|target|false|0]") end
end)

test("paper doll: equipped bags cannot contain themselves or discard contents", function()
    local function f(ctx)
        ctx.character({ bags = { [1] = { item = 991010, size = 6 }, [2] = { item = 991011, slots = { 25 } } } })
        PickupBagFromSlot(20)
        C_Container.PickupContainerItem(1, 1)
        local a = J(GetInventoryItemID("player", 20), C_Container.GetContainerNumSlots(1))
        ClearCursor(); PickupBagFromSlot(21); PutItemInBackpack()
        local b = J(C_Container.GetContainerItemID(2, 1), GetInventoryItemID("player", 21))
        ClearCursor(); PickupBagFromSlot(20); PutItemInBackpack()
        return J(a, b, C_Container.GetContainerItemID(0, 1), GetInventoryItemID("player", 20))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [991010|6|25|991011|991010|nil]") end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("appearance census: " .. toc .. " dye ownership, swatches and item variants", function()
        T.eq(ok(9, function(ctx)
            local c = C_DyeColor
            ctx.character({ bags = { [0] = { slots = { { id = 42 } } } } })
            ctx.state({ dyes = { categories = { { ID = 9, name = "Bright" }, { ID = 10, name = "Dark" } },
                colors = { { ID = 3, name = "Red", itemID = 42, dyeColorCategoryID = 9, numOwned = 0 },
                    { ID = 5, name = "Pink", itemID = 42, dyeColorCategoryID = 9, numOwned = 2, swatchColorStart = { r = 1, g = 0, b = 0.5 } },
                    { ID = 8, name = "Black", dyeColorCategoryID = 10, numOwned = 1 } } } })
            local loc = { bagID = 0, slotIndex = 1 }
            local info = c.GetDyeColorInfo(5)
            info.name = "updated"
            c.GetDyeColorCategoryInfo(9).name = "updated"
            if c.GetDyeColorsForItem then
                assert(table.concat(c.GetDyeColorsForItem("item:42"), ",") == "3,5")
                assert(#c.GetDyeColorsForItemLocation(loc) == 2)
            end
            return J(c.GetDyeColorCategoryInfo(9).name, c.GetAllDyeColorCategories()[2], c.GetDyeColorInfo(5).name,
                J(info.swatchColorStart:GetRGB()), #c.GetAllDyeColors(), #c.GetAllDyeColors(true), c.GetDyeColorsInCategory(9, true)[1],
                c.IsDyeColorOwned(5), c.IsDyeColorOwned(3), c.GetDyeColorForItem("item:42"), c.GetDyeColorForItemLocation(loc),
                c.GetDyeColorForItem(1) == nil, c.GetDyeColorInfo(99) == nil)
        end, toc), "returned [Bright|10|Pink|1|0|0.5|3|2|5|true|false|3|3|true|true]")
    end)

    test("appearance census: " .. toc .. " scene references, independent registration and metadata copies", function()
        T.eq(ok(9, function(ctx)
            local m = C_ModelInfo
            ctx.state({ modelInfo = { scenes = { [10] = { modelSceneType = 2, modelCameraIDs = { 3 }, modelActorsIDs = { 6 }, flags = 5 } },
                actors = { [6] = { modelActorID = 6, modelActorDisplayID = 8, position = { x = 7, y = 2, z = 1 } } },
                displays = { [8] = { scale = 2 } }, cameras = { [3] = { zoomDistance = 11 } } } })
            local scene, actor = {}, {}
            m.AddActiveModelScene(scene, 10)
            m.AddActiveModelSceneActor(actor, 6)
            local kind, cameras, actors, flags = m.GetModelSceneInfoByID(10)
            local info = m.GetModelSceneActorInfoByID(actors[1])
            info.position.x = 99
            actors[1] = 0
            local _, _, ids = m.GetModelSceneInfoByID(10)
            m.ClearActiveModelSceneActor(actor)
            local s = ctx.state().modelInfo
            local a = J(s.activeScenes[scene], s.activeActors[actor] == nil)
            m.ClearActiveModelScene(scene)
            return J(kind, flags, m.GetModelSceneCameraInfoByID(cameras[1]).zoomDistance, m.GetModelSceneActorInfoByID(ids[1]).position.x,
                m.GetModelSceneActorDisplayInfoByID(info.modelActorDisplayID).scale, select("#", m.GetModelSceneInfoByID(99)), a, s.activeScenes[scene] == nil)
        end, toc), "returned [2|5|11|7|2|0|10|true|true]")
    end)

    test("appearance census: " .. toc .. " offhand, slot enablement, armor and inspect data", function()
        T.eq(ok(9, function(ctx)
            local p = C_PaperDollInfo
            ctx.character({ equipment = { [17] = { id = 14, equipLoc = "INVTYPE_WEAPONOFFHAND" } },
                player = { disabledSlots = { [17] = true }, minItemLevel = 15 }, stats = { armorConstants = { [30] = 300 } },
                target = { name = "Scout", level = 30, guildName = "Group", guildMembers = 9, guildPoints = 61,
                    guildRealm = "Realm", ratedBG = { rating = 711, played = 5, won = 3 } } })
            NotifyInspect("target")
            p.GetInspectRatedBGData().rating = 0
            local a = J(p.OffhandHasWeapon(), p.IsInventorySlotEnabled("SecondaryHandSlot"), p.IsInventorySlotEnabled("HeadSlot"),
                p.GetMinItemLevel(), p.GetArmorEffectiveness(100, 30), p.GetArmorEffectivenessAgainstTarget(300),
                J(p.GetInspectGuildInfo("target")), p.GetInspectRatedBGData().rating)
            ClearInspectPlayer()
            ctx.character({ target = false, equipment = false })
            return J(a, p.GetInspectRatedBGData().rating, p.GetArmorEffectivenessAgainstTarget(300) == nil, p.OffhandHasWeapon())
        end, toc), "returned [true|false|true|15|0.25|0.5|61|9|Group|Realm|711|0|true|false]")
    end)
end

test("appearance census: Forever slot lookup, inspections and enchant cancellation", function()
    T.eq(ok(9, function(ctx)
        local p, types = C_PaperDollInfo, Enum.ItemEnchantType
        ctx.character({ player = { ammoNeeded = true, staggerPercentage = 6, staggerAgainstTarget = 5, weaponEnchants = { main = { enchants = {
            { hasEnchant = true, enchantID = 4, enchantType = types.Temporary }, { hasEnchant = true, enchantID = 7, enchantType = types.Imbue } } } } },
            target = { name = "Scout", ratedBGBlitz = { gamesWon = 9 }, ratedSoloShuffle = { roundsWon = 3 },
                azeriteChoices = { [5] = { 8, 12 } } } })
        NotifyInspect("target")
        local id, _, _, name = p.GetInventorySlotInfoForInvSlot(16)
        p.CancelTemporaryEnchantment(id)
        local left = p.GetTemporaryEnchantmentInfo(id)
        p.CancelTemporaryEnchantment(id)
        return J(id, name, p.GetInventorySlotInfo(name), select("#", p.GetInventorySlotInfoForInvSlot(999)), left.enchantID,
            p.GetTemporaryEnchantmentInfo(id) == nil, p.AmmoNeeded(), J(p.GetStaggerPercentage("player")),
            p.GetInspectRatedBGBlitzData().gamesWon, p.GetInspectRatedSoloShuffleData().roundsWon, p.GetInspectAzeriteItemEmpoweredChoices("target", 5)[2])
    end, FOREVER), "returned [16|MainHandSlot|16|0|4|true|true|6|5|9|3|12]")
end)

test("paper doll: Forever prioritizes imbues, uses inventory slot numbers and returns detached data", function()
    T.eq(ok(9, function(ctx)
        local p, types = C_PaperDollInfo, Enum.ItemEnchantType
        ctx.character({ player = { weaponEnchants = { main = { enchants = {
            { hasEnchant = true, enchantID = 4, timeLeft = 10, enchantType = types.Temporary },
            { hasEnchant = true, enchantID = 7, charges = 2, timeLeft = 6500, enchantType = types.Imbue } } } } } })
        local slot = p.GetInventorySlotInfo("mainhandslot")
        p.GetTemporaryEnchantmentInfo(slot).enchantID = 0
        local e = p.GetTemporaryEnchantmentInfo(slot)
        return J(slot, e.enchantID, e.chargesRemaining, e.remainingTimeMs, e.hasExpirationTime, p.GetTemporaryEnchantmentInfo(17) == nil)
    end, FOREVER), "returned [16|7|2|6500|true|true]")
end)

test("item instances: equip swaps exactly one carried copy and keeps its appearance and refund data", function()
    local function f(ctx)
        local c, b = C_Item, C_Container
        ctx.character({ bags = { [0] = { slots = {
            { id = 991001, link = "item:991001:1", equipLoc = "INVTYPE_CHEST", locked = true },
            { id = 991001, link = "item:991001:2", equipLoc = "INVTYPE_CHEST", transmog = { base = { appearanceID = 10 },
                applied = { appearanceID = 20, illusionID = 42 }, errorCode = 0 },
                purchase = { money = 99, refundSeconds = 120, items = { { hyperlink = "item:25", itemCount = 3 } },
                    currencies = { { name = "Marks", currencyCount = 2 } } } }
        } } }, equipment = { [5] = { id = 991002, name = "Old", equipLoc = "INVTYPE_CHEST" } } })
        local loc, slot = ItemLocation:CreateFromBagAndSlot(0, 2), ItemLocation:CreateFromEquipmentSlot(5)
        local changed = watch("PLAYER_EQUIPMENT_CHANGED")
        c.EquipItemByName("item:991001:1", 5); c.EquipItemByName("item:991001:2", 8)
        local before = J(c.GetItemID(slot), c.CanBeRefunded(loc), b.GetContainerItemPurchaseInfo(0, 2, false).refundSeconds)
        c.EquipItemByName("item:991001:2")
        ctx.advance(0)
        local info = b.GetContainerItemPurchaseInfo(0, 5, true)
        local base = c.GetBaseItemTransmogInfo(slot)
        base.appearanceID = 0
        local after = J(c.GetItemID(slot), c.GetItemID(loc), #changed, c.CanBeRefunded(loc), c.CanBeRefunded(slot), info.money,
            info.itemCount, info.currencyCount, b.GetContainerItemPurchaseItem(0, 5, 1, true).itemCount,
            b.GetContainerItemPurchaseCurrency(0, 5, 1, true).name, c.GetBaseItemTransmogInfo(slot).appearanceID,
            c.GetAppliedItemTransmogInfo(slot).illusionID, c.GetCurrentItemTransmogInfo(slot).appearanceID, c.CanItemTransmogAppearance(slot))
        c.EquipItemByName("Old", 5)
        return J(before, after, c.GetItemID(slot), c.GetItemID(loc), c.GetCurrentItemTransmogInfo(slot) == nil)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [991002|true|120|991001|991002|1|false|true|99|1|1|3|Marks|10|42|20|true|0|991002|991001|true]")
    end
end)

test("item instances: spells, children and gems distinguish links and slot filters", function()
    local function f(ctx)
        ctx.character({ bags = { [0] = { slots = {
            { id = 991010, link = "item:991010:0:12640", helpful = true, harmful = false, children = { { id = 41, slotID = 5 }, { id = 42, slotID = 6 } } },
            { id = 991010, link = "item:991010:1", helpful = false, harmful = true }
        } } } })
        local c, a, b = C_Item, "item:991010:0:12640", "item:991010:1"
        return J(c.IsHelpfulItem(a), c.IsHarmfulItem(a), c.IsHelpfulItem(b), c.IsHarmfulItem(b),
            table.concat(c.GetItemChildInfo(a), ","), table.concat(c.GetItemChildInfo(a, 6), ","), #c.GetItemChildInfo(a, 7),
            (GetItemGem or c.GetItemGem)(a, 1))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|false|false|true|41,42|42|0|Lionheart Helm|item:12640]")
    end
end)

test("item instances: weapon enchants, item spells, sets and limited currencies follow character state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { class = "WARRIOR", weaponEnchants = { main = { id = 123, expires = 45000, charges = 2, icon = 77 } } },
            currencies = { list = { { id = 81, name = "Marks", icon = 25, count = 6, max = 15, totalEarned = 8 } } },
            equipment = { [16] = { id = 991020, limitedCurrencyID = 81, class = "WARRIOR", triggeredSpells = { [3] = { 51, 52 } },
                transmog = { base = { appearanceID = 73 }, errorCode = 2 }, learnTransmogSet = 34, setBonuses = { [71] = { 3, 4 } },
                conversion = { icon = 93, valid = true } } } })
        local c, loc = C_Item, ItemLocation:CreateFromEquipmentSlot(16)
        local buffs = c.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand)
        buffs[1].timeLeft = 1
        local e = c.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand)[1]
        local before = J(e.hasEnchant, e.timeLeft, e.enchantID, e.enchantIconID, e.charges, #c.GetWeaponEnchantInfo(Enum.WeaponSlot.OffHand),
            c.GetFirstTriggeredSpellForItem(991020, 3), c.GetFirstTriggeredSpellForItem(991020, 4) == nil,
            c.IsItemSpecificToPlayerClass(991020), table.concat(c.GetSetBonusesForSpecializationByItemID(71, 991020), ","),
            #c.GetSetBonusesForSpecializationByItemID(72, 991020), c.GetItemLearnTransmogSet(991020), c.IsDressableItemByID(991020),
            c.GetItemConversionOutputIcon(loc), c.IsItemConvertibleAndValidForPlayer(loc), J(c.CanItemTransmogAppearance(loc)), c.GetLimitedCurrencyItemInfo(991020))
        ctx.character({ player = { class = "MAGE" }, currencies = { list = { { id = 81, count = 12 } } } })
        return J(before, #c.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand), c.IsItemSpecificToPlayerClass(991020), (select(3, c.GetLimitedCurrencyItemInfo(991020))))
    end, FOREVER), "returned [true|45000|123|77|2|0|51|true|true|3,4|0|34|true|93|true|false|2|Marks|25|6|15|8|0|false|12]")
end)

test("item metadata: inventory types resolve through the census, worn item and bag location", function()
    local function f(ctx)
        local c, types = C_Item, Enum.InventoryType
        ctx.character({ equipment = { [16] = { id = 990001, equipLoc = "INVTYPE_2HWEAPON", itemType = "Weapon", itemSubType = "Swords" } },
            bags = { [0] = { slots = { { id = 990002, equipLoc = "INVTYPE_PROFESSION_TOOL" } } } } })
        local a, b = ItemLocation:CreateFromEquipmentSlot(16), ItemLocation:CreateFromBagAndSlot(0, 1)
        local before = J(c.GetItemInventoryType(a), c.GetItemInventoryType(b), c.GetItemInventoryTypeByID("item:990001"),
            c.GetItemInventorySlotKey(types.Index2HweaponType), c.GetItemInventorySlotInfo(types.IndexChestType) == INVTYPE_CHEST,
            c.GetItemInventorySlotKey(types.IndexNonEquipType), c.IsEquippedItemType("Weapon"), c.IsEquippedItemType("Swords"),
            c.IsEquippedItemType("Armor"))
        ctx.character({ equipment = {} })
        return J(before, c.GetItemInventoryType(a), c.IsEquippedItemType("Weapon"), (c.GetItemInventoryTypeByID(987654)))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [17|29|17|INVTYPE_2HWEAPON|true|INVTYPE_NON_EQUIP|true|true|false|nil|false|nil]")
    end
end)

test("item metadata: recorded inventory types include class, subclass and localized slot", function()
    local function f(ctx)
        ctx.character({ equipment = { [16] = 90001 } })
        return J(C_Item.GetItemInventoryTypeByID("Test Blade"), C_Item.GetItemInventoryTypeByID(90002),
            C_Item.IsEquippedItemType("Two-Handed Swords"), C_Item.IsEquippedItemType("Bows"),
            C_Item.GetItemInventorySlotInfo(17) == INVTYPE_2HWEAPON)
    end
    T.eq(ok(9, f, ERA, { recordings = "tests/fixtures/Level9/rec" }), "returned [17|26|true|false|true]")
end)

test("item metadata: sockets, category limits and spec eligibility use the selected item, not an unrelated slot", function()
    local function f(ctx)
        local c = C_Item
        local link = "item:990010:0:42"
        ctx.character({ bags = { [0] = { slots = {
            { id = 990010, link = link, sockets = 2, addedSockets = 1, creationContext = "Raid",
                uniqueness = { isUnique = true, limitCategoryName = "Ring", limitCategoryCount = 2, limitCategoryID = 501 },
                specs = { { classID = 1, specID = 71 }, { classID = 1, specID = 72 }, { classID = 2, specID = 65 } } },
            { id = 990011, stats = { EMPTY_SOCKET_RED = 1, EMPTY_SOCKET_YELLOW = 2 }, specs = {} }
        } } } })
        local specs = c.GetItemSpecInfo(link)
        specs[1] = 999
        return J(c.GetItemNumSockets(link), c.GetItemNumAddedSockets(990010), c.GetItemNumSockets(990011),
            J(c.GetItemUniqueness(link)), J(c.GetItemUniquenessByID(990010)), select("#", c.GetItemUniqueness(990011)),
            J(c.GetItemCreationContext(link)), table.concat(c.GetItemSpecInfo(link), ","), c.DoesItemContainSpec(link, 1),
            c.DoesItemContainSpec(link, 2, 71), c.DoesItemContainSpec(link, 2, 65), #c.GetItemSpecInfo(990011))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [3|1|3|501|2|true|Ring|2|501|0|990010|Raid|71,72,65|true|false|true|0]")
    end
end)

test("item metadata: account-bound and until-equipped bind types are distinct", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 990020, bindType = 8 }, { id = 990021, bindType = 9 } } } },
            equipment = { [7] = { id = 990022, bindType = 9 } } })
        local c = C_Item
        return J(c.IsItemBindToAccountUntilEquip(990020), c.IsItemBindToAccountUntilEquip("item:990021"),
            c.IsBoundToAccountUntilEquip(ItemLocation:CreateFromBagAndSlot(0, 2)),
            c.IsBoundToAccountUntilEquip(ItemLocation:CreateFromEquipmentSlot(7)))
    end, FOREVER), "returned [false|true|true|false]")
end)

test("item factory: bag and equipment objects track current slots and explicit backing changes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { slots = { { id = 118, name = "Red", quality = 2, texture = 42, itemLevel = 6 } } } },
                equipment = { [7] = { id = 120, name = "Legs", equipLoc = "INVTYPE_LEGS" } } })
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            local obj, bag, worn = Item:CreateFromItemLocation(loc), Item:CreateFromBagAndSlot(0, 1), Item:CreateFromEquipmentSlot(7)
            assert(obj:GetItemLocation() == loc and obj:HasItemLocation() and not obj:GetStaticBackingItem())
            assert(obj:GetItemLink() == C_Item.GetItemLink(loc) and bag:GetItemGUID() == C_Item.GetItemGUID(loc))
            assert(obj:IsItemInPlayersControl() and obj:IsItemDataCached() and obj:GetItemQualityColor().hex == ITEM_QUALITY_COLORS[2].hex)
            obj:LockItem()
            assert(bag:IsItemLocked())
            bag:UnlockItem()
            local before = J(obj:GetItemName(), obj:GetItemQuality(), obj:GetItemIcon(), obj:GetCurrentItemLevel(),
                obj:IsItemLocked(), worn:GetItemID(), worn:GetInventoryType())
            loc:SetEquipmentSlot(7)
            assert(obj:GetItemName() == "Legs")
            ctx.character({ bags = { [0] = { slots = { { id = 121, name = "Blue" } } } }, equipment = {} })
            assert(obj:IsItemEmpty() and worn:IsItemEmpty() and worn:GetItemName() == nil and worn:IsItemDataCached())
            obj:SetItemLink("item:6948")
            assert(not obj:HasItemLocation() and obj:GetItemID() == 6948)
            obj:SetItemLocation(bag:GetItemLocation())
            assert(obj:GetItemID() == 121)
            obj:Clear()
            return J(before, bag:GetItemName(), obj:IsItemEmpty(), obj:HasItemLocation())
        end, client), "returned [Red|2|42|6|false|120|7|Blue|true|false]")
    end
end)

test("item factory: Forever GUID lookup is live and matches by ID or equivalent location", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 118, count = 3, maxStack = 5, quality = 2 }, 118 } } } })
        local slot, other = Item:CreateFromBagAndSlot(0, 1), Item:CreateFromBagAndSlot(0, 2)
        local guid = slot:GetItemGUID()
        local obj = Item:CreateFromItemGUID(guid)
        assert(obj:GetItemGUID() == guid and not obj:HasItemLocation() and obj:GetItemLocation():IsEqualTo(slot:GetItemLocation()))
        assert(Item:DoItemsMatch(obj, other) and Item:DoItemsMatch(slot, Item:CreateFromItemID(118)))
        assert(not Item:DoItemsMatch(obj, nil) and not Item:DoItemsMatch(nil, obj) and not obj:Matches(nil))
        assert(obj:IsRecordDataCached() and obj:IsStackable())
        local r, g, b = obj:GetItemQualityColorRGB()
        assert(r == ITEM_QUALITY_COLORS[2].r and g == ITEM_QUALITY_COLORS[2].g and b == ITEM_QUALITY_COLORS[2].b)
        local before = J(obj:GetItemID(), obj:GetStackCount(), obj:GetItemMaxStackSize())
        local cancel = obj:ContinueWithCancelOnRecordLoad(function() error("cancelled") end)
        assert(cancel())
        ctx.character({ bags = {} })
        assert(obj:IsItemEmpty() and obj:GetItemLocation() == nil and obj:GetItemGUID() == guid)
        assert(not obj:Matches(slot) and not slot:Matches(other))
        assert(Item:DoItemsMatch(slot, Item:CreateFromBagAndSlot(0, 1)))
        obj:SetItemID(118)
        return J(before, obj:GetItemGUID(), obj:GetItemID())
    end, FOREVER), "returned [118|3|5|nil|118]")
end)

test("item factory: empty slots are valid locations and malformed factory arguments raise Usage errors", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local function bad(fn, value)
                local success, msg = pcall(fn, Item, value)
                return not success and msg:find("Usage: Item:", 1, true) ~= nil
            end
            local loc = ItemLocation:CreateFromBagAndSlot(0, 2)
            assert(Item:CreateFromItemLocation(loc):IsItemEmpty())
            loc:Clear()
            return J(bad(Item.CreateFromItemLocation, loc), bad(Item.CreateFromItemLocation, {}),
                bad(Item.CreateFromBagAndSlot, "bag"), bad(Item.CreateFromEquipmentSlot, false),
                Item.CreateFromItemGUID == nil or bad(Item.CreateFromItemGUID, 7))
        end, client), "returned [true|true|true|true|true]")
    end
end)

test("item locations follow individual stacks, empty slots and equipment changes", function()
    local function f(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, name = "Red", quality = 0, count = 2, maxStack = 5, texture = 42 },
            [2] = { id = 118, count = 3 } } } }, equipment = { [7] = { id = 12, name = "Legs", quality = 3 } } })
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local first = J(C_Item.GetItemID(loc), C_Item.GetItemName(loc), C_Item.GetItemQuality(loc), C_Item.GetStackCount(loc),
            C_Item.GetItemMaxStackSize(loc), C_Item.GetItemIcon(loc), C_Item.GetStackCount({ bagID = 0, slotIndex = 2 }))
        ctx.character({ bags = { [0] = { slots = {} } } })
        local empty = J(loc:IsValid(), C_Item.GetItemID(loc), C_Item.GetStackCount(loc), C_Item.IsItemDataCached(loc))
        loc:SetEquipmentSlot(7)
        return J(first, empty, loc:IsValid(), C_Item.GetItemID(loc), C_Item.GetItemName(loc), C_Item.GetItemQuality(loc),
            C_Item.GetStackCount(loc), (C_Item.GetItemMaxStackSize(loc)))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [118|Red|0|2|5|42|3|false|nil|nil|false|true|12|Legs|3|1|nil]")
    end
end)

test("item locations defer cached data until the requested item loads", function()
    local function f(ctx)
        local got = watch("ITEM_DATA_LOAD_RESULT")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 987654, name = "Delayed", quality = 2, maxStack = 8 } } } } })
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local before = J(C_Item.GetItemID(loc), C_Item.IsItemDataCached(loc), C_Item.GetItemName(loc), C_Item.GetItemQuality(loc),
            C_Item.GetItemMaxStackSize(loc), C_Item.GetItemLink(loc), (C_Item.GetItemIcon(loc)))
        C_Item.RequestLoadItemData(loc)
        local n = #got
        ctx.advance(0)
        return J(before, n, table.concat(got, ","), C_Item.IsItemDataCached(loc), C_Item.GetItemName(loc), C_Item.GetItemQuality(loc),
            C_Item.GetItemMaxStackSize(loc), C_Item.GetItemMaxStackSizeByID(987654), C_Item.GetItemLink(loc) == C_Container.GetContainerItemLink(0, 1))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client, { uncachedItems = { 987654 } }),
            "returned [987654|false|nil|nil|nil|nil|nil|0|ITEM_DATA_LOAD_RESULT|987654|true|true|Delayed|2|8|8|true]")
    end
end)

test("item locations resolve recorded stack limits by ID and slot", function()
    local function f(ctx)
        ctx.character({ equipment = { [1] = 905003 } })
        local loc = ItemLocation:CreateFromEquipmentSlot(1)
        return J(C_Item.GetItemName(loc), C_Item.GetItemMaxStackSize(loc), C_Item.GetItemMaxStackSizeByID("item:905003"))
    end
    T.eq(ok(9, f, ERA, { recordings = "tests/fixtures/Level9Rec" }), "returned [Fixture Cloth|5|5]")
end)

test("level 9 character: bags answer item info, free slots and counts, and fire BAG_UPDATE", function()
    T.eq(ok(9, function(ctx)
        local got = watch("BAG_UPDATE", "BAG_UPDATE_DELAYED")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 20 }, [3] = { id = 2592, count = 5, quality = 1, bound = true } } },
            [1] = { size = 6, slots = { [2] = { id = 2589, count = 7, locked = true } } } }, equipment = { [15] = 2589 } })
        local info, one = C_Container.GetContainerItemInfo(0, 3), C_Container.GetContainerItemInfo(1, 2)
        return J(C_Container.GetContainerNumSlots(0), C_Container.GetContainerNumSlots(1), J(C_Container.GetContainerNumFreeSlots(0)),
            J(C_Container.GetContainerNumFreeSlots(1)), one.iconFileID, one.stackCount, one.isLocked, one.quality, one.itemID, one.isBound, info.stackCount, info.itemID,
            info.isBound, C_Container.GetContainerItemID(0, 1), C_Container.GetContainerItemLink(0, 2), C_Item.GetItemCount(2589), C_Item.GetItemCount("Wool Cloth"),
            table.concat(got, ","))
    end, ERA), "returned [20|6|18|0|5|0|132889|7|true|1|2589|false|5|2592|true|2589|nil|28|5|BAG_UPDATE|0,BAG_UPDATE|1,BAG_UPDATE_DELAYED]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("aura inventory: " .. toc .. " blocking signals private displays and leaves ordinary buffs intact", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ spellbook = {tabs = {{spells = {{id = 100, bigDefensive = true}}}}},
                auras = { player = {{name = "Guard", instanceID = 12, spellId = 100, expires = 20, duration = 10},
                    {name = "Stance", instanceID = 42}} } })
            local a = C_UnitAuras
            local seen = {}
            local f = CreateFrame("Frame")
            f:RegisterUnitEvent("UNIT_AURA_BLOCKED", "player")
            f:RegisterUnitEvent("UNIT_AURA_BLOCK_LIST_CLEARED", "player")
            f:SetScript("OnEvent", function(_, event, unit, id)
                seen[#seen + 1] = event == "UNIT_AURA_BLOCKED" and J(unit, issecretvalue and issecretvalue(id) or id) or unit
            end)
            a.AddBlockedAura("player", 12)
            local guard = a.GetAuraDataByAuraInstanceID("player", 12)
            a.ClearBlockedAuras("player")
            local dispel
            if a.TriggerPrivateAuraShowDispelType then
                a.TriggerPrivateAuraShowDispelType(true)
                dispel = ctx.character().privateAuras.showDispelType
            end
            return J(a.AuraIsBigDefensive(guard.spellId), a.AuraIsBigDefensive(0), a.DoesAuraHaveExpirationTime("player", 12),
                a.DoesAuraHaveExpirationTime("player", 42), table.concat(seen, ","), dispel)
        end, toc), toc == ERA and "returned [true|false|true|false|player|12,player|true]"
            or "returned [true|false|true|false|player|true,player|nil]")
    end)
end

test("aura inventory: Forever only removes the selected cancelable buff", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ target = {name = "Other"}, auras = {player = {
            {name = "Fixed", instanceID = 5, cancelable = false}, {name = "Guard", instanceID = 6},
            {name = "Curse", instanceID = 7, harmful = true}}, target = {{name = "Foreign", instanceID = 6}}} })
        local a, seen = C_UnitAuras, {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("UNIT_AURA")
        f:SetScript("OnEvent", function(_, _, u, update)
            seen[#seen + 1] = J(u, update.removedAuraInstanceIDs[1], a.GetAuraDataByAuraInstanceID(u, 6) == nil)
        end)
        local before = a.GetBuffDataByIndex("player", 1, "CANCELABLE").name
        a.CancelAuraByInstanceID("target", 6)
        for _, id in ipairs({5, 7, 6, 6}) do a.CancelAuraByInstanceID("player", id) end
        return J(before, table.concat(seen, ","), a.GetBuffDataByIndex("player", 1, "NOT_CANCELABLE").name,
            a.GetDebuffDataByIndex("player", 1).name, a.GetBuffDataByIndex("target", 1).name)
    end, FOREVER), "returned [Guard|player|6|true|Fixed|Curse|Foreign]")
end)

test("aura inventory: Forever caster, carry duration and restricted values", function()
    T.eq(ok(9, function(ctx)
        ctx.character({target = {name = "Helper", guid = "Unit-1"}, auras = {player = {
            {name = "Guard", source = "target", instanceID = 8, duration = 12, baseDuration = 10, refreshDuration = 13},
            {name = "Short", instanceID = 9, duration = 9, carryOverDuration = 1}}}})
        local a = C_UnitAuras
        local values = J(a.GetAuraCasterGUID("player", 8), a.GetRefreshCarryOverDuration("player", 8),
            a.GetRefreshCarryOverDuration("player", 9), a.GetAuraCasterGUID("player", 9))
        ctx.character({secrets = {auras = true}})
        return J(values, issecretvalue(a.DoesAuraHaveExpirationTime("player", 8)), issecretvalue(a.GetAuraCasterGUID("player", 8)),
            issecretvalue(a.GetRefreshCarryOverDuration("player", 8)), issecretvalue(a.GetAuraBaseDuration("player", 8)),
            issecretvalue(a.GetRefreshExtendedDuration("player", 8)))
    end, FOREVER), "returned [Unit-1|3|1|nil|true|true|true|true|true]")
end)

test("aura inventory: Forever group visibility and alerts include linked ranks and isolate copied rows", function()
    T.eq(ok(9, function(ctx)
        ctx.character({spellbook = {tabs = {{spells = {{id = 78, linkedSpellIDs = {79, 80}}}}}}})
        local a = C_UnitAuras
        local filters = CreateFromMixins(GroupBuffMixin)
        filters:OnLoad()
        local input = {{spellID = 78, visualValue = 2}}
        a.SetGroupBuffVisualAlerts(input)
        a.SetHiddenGroupBuffs({78, 79})
        input[1].visualValue = 0
        local rows = a.GetGroupBuffVisualAlerts()
        rows[1].visualValue = 0
        local before = J(table.concat(a.GetHiddenGroupBuffs(), ","), #rows, a.GetGroupBuffVisualAlerts()[1].visualValue,
            filters:IsGroupBuffHidden(79), filters:GetGroupBuffVisualAlert(80))
        filters:UnregisterHiddenGroupBuffsChangedEvent()
        a.SetHiddenGroupBuffs({})
        a.SetGroupBuffVisualAlerts({})
        return J(before, filters:IsGroupBuffHidden(79), #a.GetHiddenGroupBuffs(), filters:GetGroupBuffVisualAlert(80))
    end, FOREVER), "returned [78,79,80|3|2|true|2|true|0|nil]")
end)

test("level 9 character: auras answer UnitAura, UnitBuff, UnitDebuff and the C_UnitAuras forms with their filters", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UNIT_AURA")
        ctx.character({ target = { name = "Defias Thug", level = 12, hostile = true }, auras = { player = { { name = "Power Word: Fortitude", spellId = 1243, count = 1,
            duration = 1800, expires = 1900, source = "player" }, { name = "Weakened Soul", spellId = 6788, harmful = true, dispelName = "Magic", duration = 15, expires = 20 },
            { name = "Arcane Intellect", spellId = 1459, source = "party1" } }, target = { { name = "Rend", harmful = true, spellId = 772, source = "player" } } } })
        local n1, icon, count = UnitAura("player", 1)
        local data = C_UnitAuras.GetAuraDataByIndex("player", 2, "HELPFUL")
        local byName = C_UnitAuras.GetAuraDataBySpellName("player", "Weakened Soul", "HARMFUL")
        return J(n1, count, (UnitDebuff("player", 1)), (UnitBuff("player", 2)), data.name, data.isHelpful, byName.dispelName, byName.isHarmful, UnitAura("player", 4),
            (UnitDebuff("target", 1)), UnitBuff("target", 1), #C_UnitAuras.GetUnitAuras("player", "HELPFUL|PLAYER"), C_UnitAuras.GetPlayerAuraBySpellID(1459).auraInstanceID,
            table.concat(got, ","))
    end, ERA), "returned [Power Word: Fortitude|1|Weakened Soul|Arcane Intellect|Arcane Intellect|true|Magic|true|nil|Rend|nil|1|3|UNIT_AURA|player,UNIT_AURA|target]")
end)

test("level 9 character: quests answer the quest log, objectives and watch list", function()
    T.eq(ok(9, function(ctx)
        local got = watch("QUEST_LOG_UPDATE")
        ctx.character({ quests = { { title = "Elwynn Forest", header = true },
            { id = 7, title = "Kobold Camp Cleanup", level = 5, watched = true, objectives = { { text = "Kobold Vermin slain: 3/10", have = 3, need = 10 } } },
            { id = 33, title = "Wolves Across the Border", level = 3, objectives = { { text = "Wolves slain: 8/8", have = 8, need = 8, done = true } } },
            completed = { 62 } } })
        local title, lvl, _, header, _, complete, _, id = GetQuestLogTitle(3)
        return J(J(GetNumQuestLogEntries()), title, lvl, header, complete, id, GetQuestLogIndexByID(7), GetQuestLogIndexByID(99), GetNumQuestWatches(), GetQuestIndexForWatch(1),
            GetNumQuestLeaderBoards(2), J(GetQuestLogLeaderBoard(1, 2)), (GetQuestLogTitle(1)), IsQuestComplete(33), IsQuestComplete(7),
            C_QuestLog.IsQuestFlaggedCompleted(62), C_QuestLog.IsQuestFlaggedCompleted(7), C_QuestLog.IsOnQuest(7), #C_QuestLog.GetQuestObjectives(7), table.concat(got, ","))
    end, ERA), "returned [3|2|Wolves Across the Border|3|false|1|33|2|0|1|2|1|Kobold Vermin slain: 3/10|monster|false|Elwynn Forest|true|false|true|false|true|1|QUEST_LOG_UPDATE]")
end)

test("level 9 character: the spellbook, known spells and talents answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("SPELLS_CHANGED")
        ctx.character({ spellbook = { tabs = { { name = "General", spells = { 78, { id = 100, rank = "Rank 1" } } }, { name = "Arms", spells = { 772 } } } }, known = { 2457 },
            talents = { tabs = { { name = "Arms", talents = { { name = "Deflection", rank = 2, maxRank = 5, tier = 1, column = 2 } } } }, unspent = 3 } })
        local name, _, offset, num = GetSpellTabInfo(2)
        local tab1 = J(GetSpellTabInfo(1))
        return J(GetNumSpellTabs(), name, offset, num, tab1, J(GetSpellBookItemName(2, "spell")), J(GetSpellBookItemInfo(3, "spell")), IsSpellKnown(772), IsSpellKnown(2457), IsSpellKnown(1),
            GetNumTalentTabs(), J(GetTalentTabInfo(1)), J(GetTalentInfo(1, 1)), GetUnspentTalentPoints(), table.concat(got, ","))
    end, ERA), "returned [2|Arms|2|1|General|132219|0|2|false|0|false|nil|Charge|Rank 1|SPELL|772|true|true|false|1|Arms|134400|2|Arms|0|Deflection|134400|1|2|2|5|false|true|2|true|3|SPELLS_CHANGED,SPELLS_CHANGED]")
end)

test("level 9 character: action bar slots answer type, id, texture and count", function()
    T.eq(ok(9, function(ctx)
        local got = watch("ACTIONBAR_SLOT_CHANGED")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 4 } } } }, actionbars = { [1] = { type = "spell", id = 78 }, [2] = { type = "item", id = 118 }, [3] = { type = "macro", id = 1, text = "Sap" } } })
        return J(J(GetActionInfo(1)), J(GetActionInfo(2)), GetActionInfo(9), HasAction(1), HasAction(9), GetActionTexture(1), GetActionCount(2), GetActionText(3), table.concat(got, ","))
    end, ERA), "returned [spell|78||item|118||nil|true|false|132282|4|Sap|ACTIONBAR_SLOT_CHANGED|1,ACTIONBAR_SLOT_CHANGED|2,ACTIONBAR_SLOT_CHANGED|3]")
end)

test("group fixture: a ready check needs authority, ignores duplicates and expires on the clock", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("READY_CHECK", "READY_CHECK_FINISHED")
            DoReadyCheck()
            ctx.character({ group = { members = { { name = "Leader", leader = true } } } })
            C_PartyInfo.DoReadyCheck()
            ctx.character({ group = { type = "raid", player = { assist = true }, readyDuration = 6, members = { { name = "Leader", leader = true } } } })
            DoReadyCheck()
            C_PartyInfo.DoReadyCheck()
            ctx.advance(2)
            local a = J(GetReadyCheckTimeLeft(), GetReadyCheckStatus("player"), GetReadyCheckStatus("raid1"), #got)
            ctx.advance(4)
            return J(a, GetReadyCheckTimeLeft(), GetReadyCheckStatus("raid1"), got[1], got[2])
        end, client), "returned [4|ready|waiting|1|0|notready|READY_CHECK|Tester|6|READY_CHECK_FINISHED|false]")
    end
end)

test("group fixture: incoming checks accept one answer and cancel the old timeout", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("READY_CHECK_CONFIRM", "READY_CHECK_FINISHED")
            ctx.character({ group = { members = { { name = "Lead", leader = true } }, readyInitiator = "Lead", readyDuration = 3 } })
            C_PartyInfo.ConfirmReadyCheck(false)
            C_PartyInfo.ConfirmReadyCheck(true)
            ctx.advance(4)
            return J(GetReadyCheckStatus("player"), GetReadyCheckStatus("party1"), table.concat(got, ","))
        end, client), "returned [notready|ready|READY_CHECK_CONFIRM|player|false,READY_CHECK_FINISHED|false]")
    end
end)

test("group fixture: declining or accepting consumes the invitation once", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local events = watch("PARTY_INVITE_REQUEST", "GROUP_ROSTER_UPDATE")
            ctx.character({ invitation = { name = "A", guid = "Player-1-1" } })
            DeclineGroup()
            AcceptGroup()
            local a = IsInGroup()
            ctx.character({ invitation = { name = "B", guid = "Player-1-2" } })
            AcceptGroup()
            AcceptGroup()
            return J(a, GetNumGroupMembers(), UnitName("party1"), UnitIsGroupLeader("party1"), UnitGUID("party1"), #events, events[3])
        end, client), "returned [false|2|B|true|Player-1-2|3|GROUP_ROSTER_UPDATE]")
    end
    T.eq(ok(9, function(ctx)
        C_PartyInfo.RequestInviteFromUnit("Group", true, false, true)
        local r = ctx.character().inviteRequest
        ctx.character({ group = { type = "raid", members = { { name = "A" } }, raidMarkers = { [1] = true, [2] = true } } })
        ClearRaidMarker(2)
        local a = J(r.name, r.tank, r.healer, r.dps, IsRaidMarkerActive(1), IsRaidMarkerActive(2))
        ClearRaidMarker()
        return J(a, IsRaidMarkerActive(1))
    end, FOREVER), "returned [Group|true|false|true|true|false|false]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("availability inventory: " .. toc .. " permissions are independent of stored gear and guild membership", function()
        T.eq(ok(9, function(ctx)
            local e, g = C_EquipmentSet, C_GuildBank
            local idle = J(e.CanUseEquipmentSets(), g.IsGuildBankEnabled(), IsInGuild())
            ctx.character({ guild = { name = "Guild", bank = { money = 4, canRepair = true, tabs = {
                { name = "Goods", slots = { 2589 } }
            } } } })
            ctx.state({ flags = { canUseEquipmentSets = false, guildBankEnabled = false },
                equipmentSets = { { id = 5, name = "Raid" } } })
            e.PickupEquipmentSet(5)
            local hidden = J(g.IsGuildBankEnabled(), GetNumGuildBankTabs(), GetGuildBankMoney(), CanGuildBankRepair(),
                e.GetNumEquipmentSets(), e.CanUseEquipmentSets(), e.UseEquipmentSet(5), GetCursorInfo() == nil)
            local events = watch("GUILDBANKBAGSLOTS_CHANGED")
            QueryGuildBankTab(1)
            ctx.advance(0)
            local blocked = #events
            ctx.state({ flags = { canUseEquipmentSets = true, guildBankEnabled = true } })
            QueryGuildBankTab(1)
            ctx.advance(0)
            return J(idle, hidden, blocked, g.IsGuildBankEnabled(), GetNumGuildBankTabs(), GetGuildBankMoney(), CanGuildBankRepair(),
                e.CanUseEquipmentSets(), e.UseEquipmentSet(5), #events)
        end, toc), "returned [true|" .. tostring(toc == FOREVER) .. "|false|false|0|0|false|1|false|false|true|0|true|1|4|true|true|true|1]")
    end)

    test("availability inventory: " .. toc .. " shared lock difficulties and encounter expiry use saved rows", function()
        T.eq(ok(9, function(ctx)
            local r = C_RaidLocks
            ctx.character({ lockouts = { redirects = { [50] = { [3] = 4 } }, instances = {
                { name = "Other", mapID = 56, difficultyID = 4, reset = 10, encounters = { { id = 12, killed = true } } },
                { name = "Tower", mapID = 50, difficultyID = 3, reset = 2, encounters = { { id = 11, killed = true }, { id = 12 } } }
            } } })
            local a = J(r.GetRedirectedDifficultyID(50, 3), r.GetRedirectedDifficultyID(56, 3),
                r.IsEncounterComplete(50, 11), r.IsEncounterComplete(50, 11, 4), r.IsEncounterComplete(50, 11, 6),
                r.IsEncounterComplete(50, 12, 4), r.IsEncounterComplete(56, 12, 4))
            SetSavedInstanceExtend(2, true)
            ctx.advance(3)
            return J(a, r.IsRaidLockExtendFeatureEnabled(), GetNumSavedInstances(), r.IsEncounterComplete(50, 11))
        end, toc), "returned [4|3|true|true|false|false|true|false|1|false]")
    end)

    test("availability inventory: " .. toc .. " extension respects disabled saves and keeps completed encounters", function()
        T.eq(ok(9, function(ctx)
            local r = C_RaidLocks
            ctx.character({ lockouts = { extendEnabled = true, instances = {
                { mapID = 10, reset = 1, extendDisabled = true },
                { mapID = 20, reset = 1, encounters = { {id = 7, killed = true} } }
            } } })
            SetSavedInstanceExtend(1, true)
            SetSavedInstanceExtend(2, true)
            ctx.advance(2)
            local a = J(r.IsRaidLockExtendFeatureEnabled(), r.IsRaidLockExtendFeatureSupported and r.IsRaidLockExtendFeatureSupported(),
                GetNumSavedInstances(), (select(6, GetSavedInstanceInfo(1))), r.IsEncounterComplete(20, 7))
            SetSavedInstanceExtend(1, false)
            local left = GetNumSavedInstances()
            ctx.character({ lockouts = { extendEnabled = true, extendSupported = false } })
            return J(a, r.IsRaidLockExtendFeatureEnabled(), left)
        end, toc), "returned [true|" .. (toc == ERA and "nil" or "true") .. "|1|true|true|false|0]")
    end)
end

test("group fixture: saved instances and bosses report progress, reset time and refresh", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ lockouts = { instances = { { name = "Tower", instanceID = 8, reset = 10, difficultyID = 4, locked = true,
                isRaid = true, maxPlayers = 10, difficultyName = "Normal", mapID = 20, link = "raid", encounters = {
                    { name = "One", id = 22, killed = true }, { name = "Two", id = 23 } } } },
                bosses = { { name = "Wolf", id = 9, reset = 5 } } } })
            local got = watch("UPDATE_INSTANCE_INFO")
            RequestRaidInfo()
            ctx.advance(2)
            local a = J(GetNumSavedInstances(), J(GetSavedInstanceInfo(1)), J(GetSavedInstanceEncounterInfo(1, 2)), GetSavedInstanceChatLink(1),
                GetNumSavedWorldBosses(), J(GetSavedWorldBossInfo(1)), got[1])
            ctx.advance(4)
            local b = J(GetNumSavedWorldBosses(), GetNumSavedInstances())
            ctx.advance(5)
            return J(a, b, GetNumSavedInstances(), GetSavedInstanceInfo(1) == nil)
        end, client), "returned [1|Tower|8|8|4|true|false|0|true|10|Normal|2|1|false|20|Two|23|false|raid|1|Wolf|9|3|UPDATE_INSTANCE_INFO|0|1|0|true]")
    end
end)

test("group fixture: difficulty selection respects nonleaders and active instances", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("PLAYER_DIFFICULTY_CHANGED")
            SetDungeonDifficultyID(2)
            SetDungeonDifficultyID(2)
            SetRaidDifficultyID(4)
            ctx.character({ group = { members = { { name = "Lead", leader = true } } } })
            SetDungeonDifficultyID(1)
            local a = J(GetDungeonDifficultyID(), GetRaidDifficultyID(), #got)
            ctx.character({ instance = { type = "raid", difficultyID = 5, instanceID = 80, journalID = 25, difficulties = { 4, 5 } } })
            EJ_SelectInstance(25)
            EJ_SetDifficulty(4)
            return J(a, GetRaidDifficultyID(), EJ_GetDifficulty(), EJ_GetInstanceForMap(80), EJ_IsValidInstanceDifficulty(5), EJ_IsValidInstanceDifficulty(7))
        end, client), "returned [2|4|2|5|4|25|true|false]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("party controls: " .. toc .. " group loot honors available methods and transfer of authority", function()
        T.eq(ok(9, function(ctx)
            local a, m = C_PartyInfo, Enum.LootMethod
            ctx.character({ group = { lootMethod = "Personal", lootMethods = { m.Group, m.Masterlooter, m.Personal },
                members = { { name = "June", level = 3 }, { name = "Troy", level = 7 } } } })
            local methods = a.GetAvailableLootMethods()
            methods[1] = 0
            local before = J(a.GetLootMethod(), a.GetMinLevel(), a.IsLootMethodAvailable(m.Group), a.IsLootMethodAvailable(m.Roundrobin))
            a.SetLootMethod(m.Masterlooter, "Unknown")
            local invalid = a.GetLootMethod()
            a.SetLootMethod(m.Masterlooter, "June")
            a.PromoteToLeader("Troy")
            a.SetLootMethod(m.Group)
            return J(before, invalid, UnitIsGroupLeader("player"), UnitIsGroupLeader("party2"), a.GetLootMethod())
        end, toc), "returned [5|3|true|false|5|false|true|2|1|nil]")
    end)
    test("party controls: " .. toc .. " raid assignments and role counts follow group records", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ group = { type = "raid", player = { role = "HEALER" }, crossFaction = true,
                members = { { name = "Lee", role = "TANK" }, { name = "Sam" } } } })
            local a, counts = C_PartyInfo, GetGroupMemberCounts()
            SetPartyAssignment("MAINTANK", "Lee", true)
            SetPartyAssignment("MAINASSIST", "raid3")
            local was = J(GetPartyAssignment("MAINTANK", "raid2"), GetPartyAssignment("MAINASSIST", "raid3"),
                a.IsCrossFactionParty(1), a.IsCrossFactionParty(2), counts.HEALER, counts.TANK, counts.NOROLE)
            ClearPartyAssignment("MAINASSIST", "Sam", true)
            a.ConfirmLeaveParty(2)
            local after = J(GetPartyAssignment("MAINASSIST", "raid3"), IsInRaid())
            a.ConfirmLeaveParty(1)
            return J(was, after, IsInGroup())
        end, toc), "returned [true|true|true|false|1|1|1|false|true|false]")
    end)
    test("party controls: " .. toc .. " home membership, channel types and referral aliases", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ group = { members = { { name = "Someone" } }, confirmations = {
                { id = 9, name = "A", guid = "G", referredByGuid = "B", referredByName = "Guest", relationType = 2 } } } })
            local c = Enum.ChatChannelType
            local referral = C_PartyInfo.GetInviteReferralInfo or GetInviteReferralInfo
            local id, name = referral("G")
            local result = GetHomePartyInfo({ "stale", "stale" })
            return J(UnitInAnyGroup("party1"), id, name, #result, result[1],
                GetChannelTypeFromPartyCategory(1) == c.PrivateParty, GetPartyCategoryFromChannelType(c.PublicParty))
        end, toc), "returned [true|B|Guest|1|Someone|true|2]")
    end)
    test("party controls: " .. toc .. " pending confirmations retain identity until answered", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ group = { members = { { name = "Pat" } }, confirmations = {
                { id = 22, name = "Guest", guid = "G", confirmationType = 1, invalidQueues = { { queueID = 3 } } },
                { id = 25, name = "Wait", guid = "W" } } } })
            local id = GetNextPendingInviteConfirmation()
            local _, name, guid = GetInviteConfirmationInfo(id)
            local a = C_PartyInfo.GetInviteConfirmationInvalidQueues(guid)
            a[1].queueID = 19
            local before = J(id, name, guid, C_PartyInfo.GetInviteConfirmationInvalidQueues(guid)[1].queueID)
            RespondToInviteConfirmation(id, false)
            RespondToInviteConfirmation(id, true)
            return J(before, GetNextPendingInviteConfirmation(), GetInviteConfirmationInfo(id) == nil, GetNumGroupMembers())
        end, toc), "returned [22|Guest|G|3|25|true|2]")
    end)
end

test("party controls: Forever instance vote records no once and expires with a cooldown", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        ctx.character({ group = { members = { { name = "A" }, { name = "B" } },
            abandonVote = { duration = 4, cooldown = 10, votesRequired = 2, ownerWeight = 2 } } })
        local first = p.CanStartInstanceAbandonVote()
        p.StartInstanceAbandonVote()
        p.SetInstanceAbandonVoteResponse(false)
        p.SetInstanceAbandonVoteResponse(true)
        ctx.advance(1)
        local voted = J(p.CanStartInstanceAbandonVote(), p.GetInstanceAbandonVoteResponse(), p.GetNumInstanceAbandonGroupVoteResponses(),
            J(p.GetInstanceAbandonVoteTime()), p.GetInstanceAbandonVoteRequirements())
        ctx.advance(3)
        local expired = J(p.GetInstanceAbandonVoteResponse() == nil, p.GetInstanceAbandonVoteCooldownTime())
        ctx.advance(10)
        return J(first, voted, expired, p.CanStartInstanceAbandonVote())
    end, FOREVER), "returned [true|false|false|1|4|3|2|2|true|10|10|true]")
end)

test("party controls: Forever weighted vote, stale timeout and challenge ownership", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        ctx.state({ challengeMode = true })
        ctx.character({ group = { members = { { name = "A" } }, keystoneOwner = true,
            abandonVote = { duration = 5, votesRequired = 2, ownerWeight = 2, shutdown = 3 } } })
        p.StartInstanceAbandonVote()
        p.SetInstanceAbandonVoteResponse(true)
        local a = J(p.IsChallengeModeActive(), p.IsChallengeModeKeystoneOwner(), p.ChallengeModeRestrictionsActive(), p.GetInstanceAbandonShutdownTime())
        ctx.character({ group = { members = { { name = "B" } }, abandonVote = { duration = 12, votesRequired = 2 } } })
        p.StartInstanceAbandonVote()
        ctx.advance(6)
        return J(a, p.IsChallengeModeKeystoneOwner(), p.GetInstanceAbandonVoteTime())
    end, FOREVER), "returned [true|true|true|3|3|false|12|6]")
end)

test("party controls: Forever confirmation routes and item levels preserve groups", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        ctx.character({ group = { player = { itemLevel = 20 }, members = { { name = "A", itemLevel = 15 } } } })
        p.ConfirmInviteUnit("B")
        p.ConfirmRequestInviteFromUnit("C", true, false, false)
        local a = J(p.CanInvite(), ctx.state().invites[1], p.GetMinItemLevel())
        p.ConfirmConvertToRaid()
        p.PromoteToLeader("A")
        return J(a, IsInRaid(), p.CanInvite(), UnitIsGroupLeader("raid1"))
    end, FOREVER), "returned [true|B|15|A|true|false|true]")
end)

test("party state: GUID queries use the active category, aliases and roster capacity", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local p, id = C_PartyInfo, "Player-1-00000001"
            local idle = J(p.IsPartyFull(), p.IsGUIDInGroup(UnitGUID("player")), C_PlayerInfo.GUIDIsPlayer(id), C_PlayerInfo.GUIDIsPlayer("Creature-0-1"))
            ctx.character({ group = { lfg = true, members = { { name = "A", class = "MAGE", guid = id, otherParty = true },
                { name = "B" }, { name = "C" }, { name = "D" } } }, target = { guid = id, name = "A" } })
            local g = J(IsPartyLFG(), p.IsPartyWalkIn(), p.IsPartyFull(), p.IsPartyFull(LE_PARTY_CATEGORY_HOME),
                IsGUIDInGroup(id), p.IsGUIDInGroup(id, LE_PARTY_CATEGORY_INSTANCE), p.IsGUIDInGroup("Player-2-2"),
                UnitInParty("target"), UnitInOtherParty("party1"), UnitLeadsAnyGroup("player"), J(UnitClassFromGUID(id)))
            ctx.character({ group = false, target = false })
            return J(idle, g, p.IsGUIDInGroup(id), UnitClassFromGUID(id) == nil)
        end, client), "returned [false|false|true|false|true|false|true|false|true|true|false|true|true|true|Mage|MAGE|8|false|true]")
    end
end)

test("party state: raid permissions, subgroup moves and removal update the roster", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ group = { type = "raid", members = { { name = "A" }, { name = "B", subgroup = 2 } } } })
        local got = watch("GROUP_ROSTER_UPDATE")
        local a = J(UnitInSubgroup("raid2"), UnitInSubgroup("raid3"), UnitIsRaidOfficer("raid2"))
        PromoteToAssistant("A")
        SwapRaidSubgroup(2, 3)
        local b = J(UnitIsRaidOfficer("raid2"), UnitInSubgroup("raid3"), select(3, GetRaidRosterInfo(2)) == 2)
        DemoteAssistant("A")
        SetRaidSubgroup(2, 1)
        local c = J(UnitIsRaidOfficer("raid2"), GetNumSubgroupMembers())
        SetEveryoneIsAssistant(true)
        local d = J(IsEveryoneAssistant(), UnitIsGroupAssistant("raid3"))
        C_PartyInfo.UninviteUnit("A")
        return J(a, b, c, d, UnitName("raid2"), GetNumGroupMembers(), #got)
    end, ERA), "returned [true|false|false|true|true|true|false|2|true|true|B|2|6]")
end)

test("party state: conversion, pings and leaving require the correct party and authority", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        ctx.character({ group = { members = { { name = "A", leader = true } } } })
        p.ConvertToRaid()
        p.UninviteUnit("A")
        p.SetRestrictPings(Enum.RestrictPingsTo.Lead)
        local a = J(IsInRaid(), GetNumGroupMembers(), p.GetRestrictPings(), p.AllowedToDoPartyConversion(true))
        ctx.character({ group = { members = { { name = "B", role = "HEALER" } } }, pet = { name = "Pet" } })
        local b = J(p.AllowedToDoPartyConversion(true), UnitGroupRolesAssignedEnum("party1") == Enum.LFGRole.Healer,
            UnitIsPlayerControlledOrGroupMember("party1"), UnitIsPlayerControlledOrGroupMember("target"), UnitOwnerGUID("pet") == UnitGUID("player"))
        p.ConvertToRaid()
        p.SetRestrictPings(Enum.RestrictPingsTo.Lead)
        local c = J(IsInRaid(), UnitName("raid2"), p.GetRestrictPings(), p.AllowedToDoPartyConversion(false))
        p.ConvertToParty()
        p.LeaveParty(LE_PARTY_CATEGORY_INSTANCE)
        local d = J(IsInRaid(), (UnitName("party1")))
        p.LeaveParty()
        return J(a, b, c, d, IsInGroup())
    end, FOREVER), "returned [false|2|0|false|true|true|true|false|true|true|B|1|true|false|B|false]")
end)

test("party state: instance groups limit conversion, raid size limits conversion back", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        ctx.character({ group = { walkIn = true, members = { { name = "A" } } }, instance = { type = "scenario" } })
        local a = J(IsInScenarioGroup(), p.IsPartyWalkIn(), p.AllowedToDoPartyConversion(true))
        local members = {}
        for i = 1, 39 do members[i] = { name = "P" .. i } end
        ctx.character({ group = { type = "raid", members = members }, instance = false })
        p.ConvertToParty()
        return J(a, p.IsPartyFull(), IsInRaid(), IsInScenarioGroup(), p.AllowedToDoPartyConversion(false))
    end, FOREVER), "returned [true|true|false|true|true|false|false]")
end)

test("level 9 character: a party answers the roster, roles and unit tokens, and fires GROUP_ROSTER_UPDATE", function()
    T.eq(ok(9, function(ctx)
        local got = watch("GROUP_ROSTER_UPDATE")
        ctx.character({ group = { type = "party", members = { { name = "Anna", class = "PRIEST", role = "HEALER", level = 58, health = 40, maxHealth = 80 }, { name = "Bob", class = "MAGE" } } } })
        return J(IsInGroup(), IsInRaid(), GetNumGroupMembers(), GetNumSubgroupMembers(), UnitName("party1"), select(2, UnitClass("party1")), UnitGroupRolesAssigned("party1"),
            UnitGroupRolesAssigned("player"), UnitHealth("party1"), UnitHealthMax("party1"), UnitInParty("party2"), UnitInParty("target"), UnitInRaid("party1"), UnitExists("party3"),
            UnitIsUnit("party1", "party1"), UnitIsUnit("party1", "party2"), UnitIsGroupLeader("player"), UnitLevel("party1"), (got[1]))
    end, ERA), "returned [true|false|3|2|Anna|PRIEST|HEALER|NONE|40|80|true|false|nil|false|true|false|true|58|GROUP_ROSTER_UPDATE]")
end)

test("raid roster index: tokens round trip through the roster and role assignment sorting", function()
    for _,toc in ipairs({ERA,FOREVER}) do
        T.eq(ok(9,function(ctx)
            ctx.character({group={type="raid",members={{name="Zen",role="DAMAGER"},{name="Ada",role="HEALER"}}}})
            for i=1,3 do
                local token="raid"..i
                assert(UnitInRaid(token)==i and GetRaidRosterInfo(UnitInRaid(token))==UnitName(token),"raid index")
            end
            assert(UnitInRaid("player")==1 and UnitInRaid("raid4")==nil)
            assert(CRFSort_Role("raid3","raid2"))
            SetPartyAssignment("MAINTANK","Zen",true)
            assert(select(10,GetRaidRosterInfo(2))=="MAINTANK","assigned role")
            assert(CRFSort_Role("raid2","raid3"))
            ClearPartyAssignment("MAINTANK","Zen",true)
            return CRFSort_Role("raid3","raid2")
        end,toc),"returned [true]")
    end
end)

test("level 9 character: a raid answers GetRaidRosterInfo, raid tokens and ranks", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ group = { type = "raid", player = { subgroup = 2 }, members = { { name = "Lead", class = "WARRIOR", leader = true, subgroup = 1 },
            { name = "Asst", class = "PALADIN", assist = true, subgroup = 1, dead = true }, { name = "Zed", class = "ROGUE", subgroup = 2, connected = false } } } })
        return J(IsInRaid(), GetNumGroupMembers(), GetNumSubgroupMembers(), J(GetRaidRosterInfo(1)), J(GetRaidRosterInfo(2)), J(GetRaidRosterInfo(4)), GetRaidRosterInfo(5),
            UnitName("raid1"), UnitInRaid("player"), UnitInRaid("raid3"), UnitIsGroupLeader("raid1"), UnitIsGroupAssistant("raid2"), UnitIsUnit("raid4", "player"), UnitIsDeadOrGhost("raid2"),
            UnitIsConnected("raid3"), UnitName("party1"))
    end, ERA), "returned [true|4|1|Lead|2|1|60|Warrior|WARRIOR|Stormwind City|true|false|nil|false|nil|Tester|0|2|60|Warrior|WARRIOR|Stormwind City|true|false|nil|false|nil|Zed|0|2|60|Rogue|ROGUE|Stormwind City|false|false|nil|false|nil|nil|Lead|2|3|true|false|false|false|true|nil]")
end)

test("level 9 character: target, focus, mouseover and pet answer UnitName, UnitHealth, reaction and friendliness, and fire their events", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT", "UNIT_PET")
        ctx.character({ target = { name = "Defias Thug", level = 12, health = 30, maxHealth = 120, hostile = true, classification = "elite", creatureType = "Humanoid", combat = true },
            focus = { name = "Friend", class = "DRUID", level = 60 }, mouseover = { name = "Boar", npcID = 3098, level = 2, maxHealth = 50 }, pet = { name = "Rex", level = 40, health = 10 } })
        local r = J(UnitExists("target"), UnitName("target"), UnitLevel("target"), UnitHealth("target"), UnitHealthMax("target"), UnitIsPlayer("target"), UnitCanAttack("player", "target"),
            UnitIsFriend("player", "target"), UnitIsEnemy("player", "target"), UnitReaction("target", "player"), UnitClassification("target"), UnitCreatureType("target"),
            UnitAffectingCombat("target"), UnitIsUnit("target", "player"), UnitIsUnit("target", "target"), UnitName("focus"), select(2, UnitClass("focus")), UnitIsFriend("player", "focus"),
            UnitName("mouseover"), UnitGUID("mouseover"):match("^Creature%-0%-0%-0%-0%-3098"), UnitName("pet"), UnitHealth("pet"), UnitName("targettarget"), (UnitClass("target")), (UnitRace("target")),
            UnitTokenFromGUID(UnitGUID("target")))
        ctx.character({ target = false })
        return r .. "#" .. J(UnitExists("target"), UnitName("target"), UnitHealth("target"), table.concat(got, ","))
    end, ERA), "returned [true|Defias Thug|12|30|120|false|true|false|true|2|elite|Humanoid|true|false|true|Friend|DRUID|true|Boar|Creature-0-0-0-0-3098|Rex|10|nil|nil|nil|target#false|nil|0|PLAYER_TARGET_CHANGED,PLAYER_FOCUS_CHANGED,UPDATE_MOUSEOVER_UNIT,UNIT_PET|player,PLAYER_TARGET_CHANGED]")
end)

test("level 9 character: money, rest, instance, stats and the player's own health answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_MONEY", "UNIT_HEALTH")
        ctx.character({ money = 12345, rest = { resting = false, id = 2, name = "Normal", multiplier = 1 }, instance = { name = "Deadmines", type = "party", difficultyID = 1, maxPlayers = 5, instanceID = 36 },
            stats = { crit = 7.5, dodge = 5, meleeHaste = 3 }, player = { health = 40, maxHealth = 200, power = 10, level = 33 } })
        return J(GetMoney(), IsResting(), J(GetRestState()), J(IsInInstance()), J(GetInstanceInfo()), GetCritChance(), GetDodgeChance(), GetMeleeHaste(), UnitHealth("player"), UnitHealthMax("player"),
            UnitPower("player"), UnitLevel("player"), UnitIsDeadOrGhost("player"), table.concat(got, ","))
    end, ERA), "returned [12345|false|2|Normal|1|true|party|Deadmines|party|1|Normal|5|0|false|36|5|nil|7.5|5|3|40|200|10|33|false|UNIT_HEALTH|player,PLAYER_MONEY]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("reputation inventory: " .. toc .. " paragon preloads its quest only once", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ reputation = { factions = { { id = 71, accountWide = true, paragon = { rewardQuestID = 93 } } } },
                quests = { { id = 93, title = "Gift", rewardData = false } } })
            local r = C_Reputation
            local got = toc == FOREVER and watch("QUEST_DATA_LOAD_RESULT") or {}
            r.RequestFactionParagonPreloadRewardData(0)
            r.RequestFactionParagonPreloadRewardData(71)
            r.RequestFactionParagonPreloadRewardData(71)
            local pending = HaveQuestRewardData(93)
            ctx.advance(0)
            return J(r.IsAccountWideReputation(71), r.IsAccountWideReputation(72), pending, HaveQuestRewardData(93), #got, got[1])
        end, toc), toc == ERA and "returned [true|false|false|true|0|nil]" or "returned [true|false|false|true|1|QUEST_DATA_LOAD_RESULT|93|true]")
    end)
end

test("reputation inventory: Forever row filters keep selection and watching by identity", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { guildRepExpirationTime = 555, factions = {
            {id = 51, legacy = true}, {id = 52, accountWide = true, canSetInactive = true, canToggleAtWar = true}, {id = 53} } } })
        local r = C_Reputation
        r.SetSelectedFaction(2)
        r.SetWatchedFactionByID(52)
        local events = watch("UPDATE_FACTION")
        local first = J(r.AreLegacyReputationsShown(), r.GetNumFactions(), r.IsFactionActive(2))
        r.SetLegacyReputationsShown(false)
        r.SetLegacyReputationsShown(false)
        r.ToggleFactionAtWar(2)
        r.ToggleFactionAtWar(1)
        r.SetFactionActive(1, false)
        local inactive = J(r.GetSelectedFaction(), r.IsFactionActive(2), r.GetWatchedFactionData().atWarWith, r.GetFactionDataByID(53).atWarWith)
        r.SetReputationSortType(Enum.ReputationSortType.Account)
        local account = J(r.GetReputationSortType(), r.GetNumFactions(), r.GetSelectedFaction())
        r.SetReputationSortType(Enum.ReputationSortType.Character)
        return J(first, inactive, account, r.GetNumFactions(), r.GetSelectedFaction(), r.GetWatchedFactionData().factionID,
            r.GetGuildRepExpirationTime(), #events)
    end, FOREVER), "returned [true|3|true|2|false|true|false|1|1|1|1|0|52|555|5]")
end)

test("reputation inventory: Forever renown tracks return copies and filter by expansion", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { renownNPCFactionID = 20, factions = {
            { id = 10, major = { expansionID = 8, hiddenFromExpansionPage = true } },
            { id = 20, major = { expansionID = 9, renownLevel = 2, maxLevel = 3, weekNumber = 5,
                currentWeekProgressiveMaxLevel = 2, previousWeekProgressiveMaxLevel = 1,
                renownLevelThreshold = 100, renownReputationEarned = 18, displayAsJourney = true, useJourneyRewardTrack = true,
                levels = { {}, { isMilestone = true }, { isCapstone = true } }, totalReputation = {0, 100, 350},
                rewards = { [2] = { {renownRewardID = 222} } } } }, {id = 30} } } })
        local m = C_MajorFactions
        local a = J(table.concat(m.GetMajorFactionIDs(), ","), m.GetMajorFactionIDs(9)[1], m.GetRenownNPCFactionID(),
            m.IsMajorFactionHiddenFromExpansionPage(10), m.ShouldDisplayMajorFactionAsJourney(20), m.ShouldUseJourneyRewardTrack(20))
        local levels = m.GetRenownLevels(20)
        local b = J(#levels, levels[2].factionID, levels[2].level, levels[2].locked, levels[2].isMilestone, levels[3].locked)
        levels[2].level = 999
        m.GetRenownRewardsForLevel(20, 2)[1].renownRewardID = 0
        local c = J(m.GetRenownLevels(20)[2].level, m.GetRenownRewardsForLevel(20, 2)[1].renownRewardID,
            m.GetTotalReputationForRenownLevel(20, 3), m.GetMajorFactionRenownInfo(20).renownReputationEarned,
            m.GetMajorFactionProgressionInfo(20).weekNumber, m.IsWeeklyRenownCapped(20), m.HasMaximumRenown(20))
        return J(a, b, c, #m.GetRenownLevels(30), m.GetMajorFactionProgressionInfo(30) == nil)
    end, FOREVER), "returned [10,20|20|20|true|true|true|3|20|2|false|true|true|2|222|350|18|5|true|false|0|true]")
end)

test("progression batch: selection, watch and ID survive visible row changes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ reputation = { factions = { { name = "First", header = true }, { id = 72, name = "A" },
                { name = "Second", header = true }, { id = 73, name = "B" } } } })
            local r = C_Reputation
            local selectRow = r.SetSelectedFaction or SetSelectedFaction
            local selected = r.GetSelectedFaction or GetSelectedFaction
            local watchRow = r.SetWatchedFactionByIndex or SetWatchedFactionIndex
            local collapse = r.CollapseFactionHeader or CollapseFactionHeader
            local expand = r.ExpandFactionHeader or ExpandFactionHeader
            local count = r.GetNumFactions or GetNumFactions
            selectRow(4); watchRow(4); collapse(1)
            local a = J(count(), selected(), r.GetWatchedFactionData().factionID)
            collapse(2)
            local b = J(count(), selected(), r.GetWatchedFactionData().name)
            expand(1)
            if r.ExpandAllFactionHeaders then r.ExpandAllFactionHeaders() else expand(3) end
            if r.SetWatchedFactionByID then r.SetWatchedFactionByID(72) else watchRow(2) end
            local c = J(count(), selected(), r.GetWatchedFactionData().name)
            watchRow(0)
            return J(a, b, c, r.GetWatchedFactionData() == nil)
        end, client), "returned [3|3|73|2|0|B|4|4|A|true]")
    end
end)

test("progression batch: paragon eligibility, friendship rank and renown are independent", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local r = C_Reputation
            ctx.character({ reputation = { factions = { { id = 72, name = "A", paragon = { currentValue = 110, threshold = 100,
                rewardQuestID = 7, hasRewardPending = true, tooLowLevelForParagon = true, paragonStorageLevel = 2 },
                friendship = { currentLevel = 3, maxLevel = 6 } } } } })
            return J(r.IsFactionParagon(72), r.IsFactionParagonForCurrentPlayer(72), J(r.GetFactionParagonInfo(72)),
                r.IsMajorFaction(72), C_GossipInfo.GetFriendshipReputationRanks(72).currentLevel, r.IsFactionParagon(999))
        end, client), "returned [true|false|110|100|7|true|true|2|false|3|false]")
    end
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { factions = { { id = 72, name = "A", major = { renownLevel = 8, maxLevel = 8 } } } } })
        local m = C_MajorFactions
        m.GetMajorFactionData(72).renownLevel = 1
        return J(C_Reputation.IsMajorFaction(72), m.GetMajorFactionData(72).name, m.HasMaximumRenown(72), m.GetCurrentRenownLevel(72))
    end, FOREVER), "returned [true|A|true|8]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("currency ledger: " .. toc .. " container thresholds and cursor links", function()
        T.eq(ok(9, function(ctx)
            local c = C_CurrencyInfo
            ctx.character({ currencies = { list = { { name = "Coins", id = 99, count = 15, icon = 3, watched = true,
                containers = { [5] = { name = "Bag" }, [10] = { name = "Chest", icon = 8, displayAmount = 1 } } } } } })
            local r = c.GetCurrencyContainerInfo(99, 12)
            r.name = "copy"
            local link = (c.GetCurrencyLink or GetCurrencyLink)(99, 12)
            local a = J(c.IsCurrencyContainer(99, 4), c.IsCurrencyContainer(99, 5), c.GetCurrencyContainerInfo(99, 6).name,
                c.GetCurrencyContainerInfo(99, 12).name, r.icon, r.displayAmount, r.actualAmount, c.GetCurrencyInfoFromLink(link).quantity)
            local pickup = c.PickupCurrency or PickupCurrency
            pickup(99)
            return J(a, GetCursorInfo())
        end, toc), "returned [false|true|Bag|Chest|8|1|12|15|currency|99]")
    end)
end

test("currency ledger: Forever filtered indices, account flags, category and weekly caps", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ currencies = { categories = { [4] = { categoryName = "Old", currencyTypes = { 5, 6 } } }, list = {
            { id = 5, name = "First", discovered = false, isAccountWide = true },
            { id = 6, name = "Second", discovered = false, isAccountTransferable = true },
            { id = 7, name = "Third", description = "Honor", count = 4, max = 10, totalEarned = 10, useTotalEarnedForMaxQty = true,
                quantityEarnedThisWeek = 3, maxWeeklyQuantity = 3, factionID = 8, warModeApplies = true } } } })
        local c = C_CurrencyInfo
        c.SetCurrencyFilter(1)
        c.SetCurrencyUnused(1, true)
        local a = J(c.GetCurrencyListSize(), c.GetCurrencyInfo(7).isTypeUnused, c.PlayerHasMaxWeeklyQuantity(7),
            c.PlayerHasMaxQuantity(7), c.GetCurrencyDescription(7), c.GetFactionGrantedByCurrency(7), c.DoesWarModeBonusApply(7))
        c.SetCurrencyFilter(2)
        local b = J(c.DoesCurrentFilterRequireAccountCurrencyData(), c.GetCurrencyFilter(), c.GetCurrencyListSize(),
            c.GetCurrencyListInfo(1).currencyID, c.GetCurrencyIDFromLink(c.GetCurrencyLink(5)), c.IsAccountWideCurrency(5))
        c.SetCurrencyFilter(0)
        return J(a, b, c.GetCurrencyListSize(), c.GetPlayerCurrencyCategoryInfo(4, false).currencyTypes[1])
    end, FOREVER), "returned [1|true|true|true|Honor|8|true|false|true|2|2|6|5|true|3|6]")
end)

test("currency ledger: Forever transfer costs, caps, history and failed requests preserve balances", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ currencies = { list = { { id = 7, name = "Coins", count = 5, max = 10,
            isAccountTransferable = true, transferPercentage = 80 } },
            account = { { currencyID = 7, characterGUID = "Alt", characterName = "Other", quantity = 7 } } } })
        local c = C_CurrencyInfo
        local got = watch("CURRENCY_TRANSFER_SUCCESS", "CURRENCY_TRANSFER_FAILED")
        local a = J(c.IsAccountCharacterCurrencyDataReady(), c.GetMaxTransferableAmountFromQuantity(7, 7),
            c.GetCostToTransferCurrency(7, 5), c.IsAccountTransferableCurrency(7))
        c.RequestCurrencyDataForAccountCharacters()
        local source = c.FetchCurrencyDataFromAccountCharacters(7)[1]
        source.quantity = 100
        local b = J(c.IsAccountCharacterCurrencyDataReady(), c.CanTransferCurrency(7))
        c.RequestCurrencyFromAccountCharacter("Alt", 7, 6)
        c.RequestCurrencyFromAccountCharacter("Alt", 7, 5)
        c.RequestCurrencyFromAccountCharacter("Alt", 7, 1)
        local history = c.FetchCurrencyTransferTransactions()
        return J(a, b, c.GetCurrencyInfo(7).quantity, c.FetchCurrencyDataFromAccountCharacters(7)[1].quantity, #history,
            history[1].totalQuantityConsumed, c.IsCurrencyTransferInProgress(), #got, c.CanTransferCurrency(7))
    end, FOREVER), "returned [false|5|7|true|true|true|10|0|1|7|false|3|false|4]")
end)

test("progression batch: hidden currency links and backpack watches use stable IDs", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_CurrencyInfo
            ctx.character({ currencies = { list = { { name = "Group", header = true, expanded = true },
                { name = "Tokens", id = 9, icon = 22, count = 42, watched = true }, { name = "Other", header = true } } } })
            local link = c.GetCurrencyListLink(2)
            local info = c.GetBasicCurrencyInfo(9, 7)
            local expand = c.ExpandCurrencyList or ExpandCurrencyList
            local size = c.GetCurrencyListSize or GetCurrencyListSize
            if c.ExpandCurrencyList then expand(1, false) else expand(1, 0) end
            local backpack = c.GetBackpackCurrencyInfo and c.GetBackpackCurrencyInfo(1).currencyTypesID or select(4, GetBackpackCurrencyInfo(1))
            local a = J(size(), backpack, c.GetCurrencyInfoFromLink(link).quantity, info.icon, info.actualAmount,
                c.GetCurrencyInfoFromLink("item:9") == nil)
            if c.ExpandCurrencyList then expand(1, true) else expand(1, 1) end
            local off
            if c.SetCurrencyBackpackByID then
                c.SetCurrencyBackpackByID(9, false)
                off = c.GetBackpackCurrencyInfo(1) == nil
            else
                SetCurrencyBackpack(2, 0)
                off = GetBackpackCurrencyInfo(1) == nil
            end
            return J(a, size(), link == c.GetCurrencyListLink(2), off)
        end, client), "returned [2|9|42|22|7|true|3|true|true]")
    end
end)

test("UI records: layout deletion notification follows save without removing another layout", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local e = C_EditMode
            ctx.state({ editMode = { accountSettings = { { setting = 5, value = 1 } }, defaultLayout = 2 } })
            local old = e.GetAccountSettings()
            e.SetAccountSetting(5, 0)
            e.SetAccountSetting(6, 3)
            e.SaveLayouts({ activeLayout = 2, layouts = { { layoutName = "One" }, { layoutName = "Three" } } })
            e.OnLayoutDeleted(2)
            local current = e.GetAccountSettings()
            return J(old[1].value, current[1].value, current[2].value, e.GetLayouts().layouts[2].layoutName,
                ctx.state().editMode.deleted, e.GetEditModeDefaultLayout and e.GetEditModeDefaultLayout() or 2)
        end, toc), "returned [1|0|3|Three|2|2]")
    end
end)

test("UI records: cooldown categories share overrides and restore exact idle returns", function()
    withRealData()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_CooldownViewer
            ctx.state({ cooldownViewer = { [1] = { category = 0, isKnown = true, linkedSpellIDs = { 42 } },
                [3] = { category = 0, isKnown = false }, [2] = { category = 1, isKnown = true } } })
            c.SetLayoutData("ABC")
            c.GetCooldownViewerCooldownInfo(1).linkedSpellIDs[1] = 0
            local v = J(c.GetLayoutData(), table.concat(c.GetCooldownViewerCategorySet(0), ","),
                table.concat(c.GetCooldownViewerCategorySet(0, true), ","), c.GetCooldownViewerCooldownInfo(1).linkedSpellIDs[1])
            ctx.state({ cooldownViewer = false })
            return J(v, select("#", c.GetCooldownViewerCooldownInfo(1)))
        end, toc), "returned [ABC|1|1,3|42|0]")
    end
end)

test("UI records: toasts are inspected without consuming them", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ toasts = { { title = "One" }, { title = "Two" } } })
            local t = C_EventToastManager
            t.GetNextToastToDisplay().title = "changed"
            local a = t.GetNextToastToDisplay().title
            t.RemoveCurrentToast()
            local b = t.GetNextToastToDisplay().title
            t.RemoveCurrentToast()
            t.RemoveCurrentToast()
            return J(a, b, select("#", t.GetNextToastToDisplay()))
        end, toc), "returned [One|Two|0]")
    end
end)

test("UI records: nameplate reuse and map markers stay scoped to the current location", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ nameplates = { { name = "Cat" } }, location = { vignettes = {
            { vignetteGUID = "A", name = "Nest", mapID = 1, x = .5, y = .4, facing = 2 } } } })
        local v = C_VignetteInfo
        v.GetVignetteInfo("A").name = "changed"
        local pos, facing = v.GetVignettePosition("A", 1)
        C_NamePlateManager.SetNamePlateSimplified("nameplate1", true)
        local p = C_NamePlate.GetNamePlateForUnit("nameplate1")
        local first = J(v.GetVignetteInfo(v.GetVignettes()[1]).name, pos.x, facing, p.isSimplified)
        ctx.character({ nameplates = { { name = "Dog" } }, location = {} })
        return J(first, C_NamePlate.GetNamePlateForUnit("nameplate1").isSimplified, #v.GetVignettes(), v.GetVignetteInfo("A"))
    end, FOREVER), "returned [Nest|0.5|2|true|false|0|nil]")
end)

test("UI records: navigation target state, frame, inset and waypoint are independent", function()
    T.eq(W.final(function(ctx, st)
        ctx.character({ location = { navigation = { state = 1, clamped = true, valid = true, nearest = "party1", frameName = "UIParent" } } })
        local n = C_Navigation
        C_Minimap.SetMinimapInsetInfo(1, 2, .4)
        local s = st.character.state()
        local first = J(n.GetTargetState(), n.GetFrame() == UIParent, n.GetNearestPartyMemberToken(), n.HasValidScreenPosition(),
            n.WasClampedToScreen(), s.minimapInset.scalar)
        C_Minimap.ClearMinimapInsetInfo()
        ctx.character({ location = false })
        return J(first, s.minimapInset, n.GetTargetState(), n.GetFrame())
    end, FOREVER), "returned [1|true|party1|true|true|0.4|nil|0|nil]")
end)

test("UI records: smart navigation inheritance, direction overrides and cursor anchor", function()
    T.eq(ok(9, function()
        local a = CreateFrame("Frame", nil, UIParent)
        local b = CreateFrame("Button", nil, a)
        b:SetSize(30, 20)
        SmartNavigation_MarkFrameIgnored(a, true)
        local old = SmartNavigation_IsFrameIgnored(b)
        SmartNavigation_ClearIgnoreStatus(a)
        SmartNavigation_MarkFrameIgnored(a)
        local dir = { dirKey = "UP" }
        SmartNavigation_AddJumpNavigationOverride(b, dir, a)
        local jump = SmartNavigation_GetNavigationOverrideFrame(b, dir)
        SmartNavigation_AddIgnoreInputNavigationOverride(b, dir)
        SmartNavigation_SetCustomCursorAnchorPointForFrame(b, CreateAnchor("TOP", a, "BOTTOM", 5, 6))
        local point = SmartNavigation_GetCustomCursorAnchorPointForFrame(b):Get()
        return J(old, SmartNavigation_IsFrameIgnored(b), SmartNavigation_CanFocusFrame(b), jump == a,
            SmartNavigation_GetNavigationOverrideFrame(b, dir), point)
    end, FOREVER), "returned [false|true|true|true|true|TOP]")
end)

test("client environment: GUID, family and type queries share live units and detached records", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Fang", guid = "Creature-0-1-2-3-99-AB", familyID = 7, family = "Wolf",
                creatureTypeID = 2, creatureType = "Beast" }, location = { creatureFamilies = { [3] = { name = "Cat", iconFile = 5 } } } })
            local c = C_CreatureInfo
            local cat = c.GetCreatureFamilyInfo(3)
            cat.name = "Changed"
            local ids = table.concat(c.GetCreatureFamilyIDs(), ",")
            local first = J(c.GetCreatureID(UnitGUID("target")), c.GetCreatureID(UnitGUID("player")), ids,
                c.GetCreatureFamilyInfo(3).name, c.GetCreatureFamilyInfo(7).name, c.GetCreatureTypeInfo(c.GetCreatureTypeIDs()[1]).name)
            ctx.character({ target = false })
            return J(first, c.GetCreatureFamilyInfo(7), c.GetCreatureID("Creature-0-1-2-3-42-AB"), c.GetCreatureID("Item-0-1-2-3-42-AB"))
        end, toc), "returned [99|nil|3,7|Cat|Wolf|Beast|nil|42|nil]")
    end
end)

test("client environment: connection and input follow unit, GUID and active location", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Ally", guid = "Player-1-A", player = true, connected = false },
                input = { keys = { "K", "F2" } }, location = { indoors = true } })
            local connected = C_PlayerInfo.IsConnected
            local before = J(connected({ unit = "player" }), connected({ guid = "Player-1-A" }), IsKeyDown("K"), IsKeyDown("B"), IsIndoors(), IsOutdoors())
            ctx.character({ target = { name = "Ally", guid = "Player-1-A", player = true }, input = false, location = { indoors = false } })
            return J(before, connected({ guid = "Player-1-A" }), IsKeyDown("K"), IsOutdoors())
        end, toc), "returned [true|false|true|false|true|false|true|false|true]")
    end
end)

test("client environment: streaming fraction, connection types and build flags", function()
    charError({ player = { net = { downloaded = 75 } } }, "fraction from 0 to 1")
    charError({ input = { keys = { 1 } } }, "key names")
    charError({ location = { creatureTypes = { Bad = {} } } }, "numeric IDs")
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { debugBuild = true, publicTest = true,
                net = { ipHome = 1, ipWorld = 2, availableBandwidth = 13, downloaded = .75, streaming = 3, background = 2 } } })
            return J(J(GetNetIpTypes()), GetDownloadedPercentage(), GetAvailableBandwidth(), GetFileStreamingStatus(),
                GetBackgroundLoadingStatus(), IsDebugBuild(), IsPublicTestClient())
        end, toc), "returned [1|2|0.75|13|3|2|true|true]")
    end
end)

test("client environment: expansion limits and release records remain independent", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { expansion = 1, serverExpansion = 2, displayExpansion = 3, maximumExpansion = 4,
                expansions = { [1] = { logo = 8, features = { { text = "One" } } } } } })
            GetExpansionDisplayInfo(1).features[1].text = "Changed"
            assert(ClassicExpansionAtMost(1) and not ClassicExpansionAtMost(0))
            return J(GetExpansionLevel(), GetServerExpansionLevel(), GetClientDisplayExpansionLevel(), GetMaximumExpansionLevel(),
                GetExpansionDisplayInfo(1).features[1].text, GetExpansionDisplayInfo(2))
        end, toc), "returned [1|2|3|4|One|nil]")
    end
end)

test("client environment: coin text, glide and character display options", function()
    T.eq(ok(9, function()
        return J(GetCoinText(10003), C_CurrencyInfo.GetCoinText(205, " / "), GetCoinText(0))
    end, ERA), "returned [1 Gold, 3 Copper|2 Silver / 5 Copper|0 Copper]")
    T.eq(ok(9, function(ctx)
        ctx.character({ location = { gliding = true, forwardSpeed = 12 }, player = { displaySurname = true } })
        return J(C_PlayerInfo.ShouldDisplaySurname(), C_PlayerInfo.GetGlidingInfo())
    end, FOREVER), "returned [true|true|true|12]")
end)

test("skill rows: collapsed headers remap selection and protect hidden skill data", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ skills = { { name = "Trades", header = true }, { name = "Mining", id = 186, rank = 77, max = 150 },
                { name = "Other", header = true }, { name = "Cooking", id = 185 } } })
            local api = C_SkillInfo or _G
            api.SetSelectedSkill(4)
            api.CollapseSkillHeader(1)
            local row = api.GetSkillLineInfo(2)
            local hidden = J(api.GetNumSkillLines(), api.GetSelectedSkill(), type(row) == "table" and row.name or row)
            if C_SkillInfo then
                local info = api.GetSkillLineInfoByID(186)
                info.rank = 0
                assert(api.GetSkillLineInfoByID(186).rank == 77 and info.maxRank == 150 and api.GetSkillLineInfo(1).isCollapsed)
            end
            api.ExpandSkillHeader(1)
            row = api.GetSkillLineInfo(2)
            return J(hidden, api.GetNumSkillLines(), api.GetSelectedSkill(), type(row) == "table" and row.name or row)
        end, client), "returned [3|3|Other|4|4|Mining]")
    end
end)

test("level 9 character: reputation, skills and professions answer from the state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { factions = { { name = "Alliance", header = true }, { name = "Stormwind", id = 72, standingID = 6, min = 9000, max = 21000, value = 12000 } }, watched = 2 },
            skills = { { name = "Professions", header = true }, { name = "Mining", rank = 150, max = 225 } },
            professions = { prof1 = { name = "Mining", rank = 150, max = 225, skillLine = 186 }, cooking = { name = "Cooking", rank = 30, max = 75 } },
            tradeskill = { name = "Cooking", recipes = { { name = "Spiced Wolf Meat", reagents = { { id = 12208, count = 2 } } } } } })
        return J(GetNumFactions(), J(GetFactionInfo(2)), GetNumSkillLines(), J(GetSkillLineInfo(2)), J(GetProfessions()), J(GetProfessionInfo(1)),
            GetNumTradeSkills(), GetTradeSkillNumReagents(1), J(GetTradeSkillReagentInfo(1, 1)), J(GetTradeSkillLine()))
    end, ERA), "returned [2|Stormwind||6|9000|21000|12000|false|false|false|false|false|true|false|72|false|false|2|Mining|nil|nil|150|0|0|225|nil|0|0|0|0||1|nil|nil|nil|5|Mining|134400|150|225|0|0|186|0|0|0|1|1|Tender Wolf Meat|133970|2|0|Cooking|0|0]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("mail inventory: " .. toc .. " failed item ID, retry and closing with queued work", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ mail = { { items = {2589, 2592} } }, bags = { [0] = {size = 1, slots = {123}} } })
            local events = watch("MAIL_FAILED", "MAIL_SUCCESS")
            TakeInboxMoney(1)
            local noop = C_Mail.IsCommandPending()
            TakeInboxItem(1, 1)
            ctx.settle()
            local failed = J(events[1], C_Mail.IsCommandPending(), HasInboxItem(1, 1))
            ctx.character({ bags = { [0] = {size = 2} } })
            TakeInboxItem(1, 1)
            ctx.settle()
            TakeInboxItem(1, 2)
            CloseMail()
            ctx.settle()
            return J(noop, failed, events[2], #events, HasInboxItem(1, 2), C_Mail.IsCommandPending())
        end, toc, {delayedServer = true}), "returned [false|MAIL_FAILED|2589|false|true|MAIL_SUCCESS|2589|2|true|false]")
    end)

    test("mail inventory: " .. toc .. " pending claims, replacements and delayed drafts", function()
        T.eq(ok(9, function(ctx)
            local m = C_Mail
            ctx.character({ mail = { { money = 70 } } })
            TakeInboxMoney(1)
            local first = J(m.IsCommandPending(), m.HasInboxMoney(1), m.HasInboxMoney(2))
            ctx.character({ mail = { { money = 10 }, draft = {price = 3} } })
            local replaced = m.IsCommandPending()
            TakeInboxMoney(1)
            ctx.settle()
            SendMail("Friend", "test", "")
            local draft = J(m.HasInboxMoney(1), GetMoney(), m.IsCommandPending())
            ctx.settle()
            return J(first, replaced, draft, GetMoney(), m.IsCommandPending())
        end, toc, {delayedServer = true}), "returned [true|true|false|false|false|10|true|7|false]")
    end)
    test("mail inventory: " .. toc .. " bulk retrieval skips COD, handles sparse slots and checks capacity", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 20, mail = { { cod = 5, items = {2589} },
                { money = 10, items = { [2] = 2589, [5] = 2592 } } }, bags = { [0] = {size = 1} } })
            AutoLootMailItem(1)
            AutoLootMailItem(2)
            local first = J(HasInboxItem(1, 1), HasInboxItem(2, 2), HasInboxItem(2, 5), GetMoney())
            ctx.character({ bags = { [0] = {size = 2} } })
            AutoLootMailItem(2)
            AutoLootMailItem(2)
            return J(first, C_Mail.HasInboxMoney(2), GetMoney(), C_Item.GetItemCount(2589), C_Item.GetItemCount(2592))
        end, toc), "returned [true|true|true|20|false|30|1|1]")
    end)
    test("mail inventory: " .. toc .. " delete and return keep row identity across shifts", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ mail = { { sender = "Receipt", canDelete = true },
                { sender = "Return", canDelete = false, canComplain = true }, { sender = "Keep", money = 33 } } })
            local a = J(InboxItemCanDelete(1), InboxItemCanDelete(2), CanComplainInboxItem(2))
            DeleteInboxItem(2)
            DeleteInboxItem(1)
            ReturnInboxItem(2)
            ctx.settle()
            local b = J(GetInboxNumItems(), (select(3, GetInboxHeaderInfo(1))), C_Mail.IsCommandPending())
            ReturnInboxItem(1)
            ctx.settle()
            return J(a, b, GetInboxNumItems(), (select(3, GetInboxHeaderInfo(1))), C_Mail.HasInboxMoney(1))
        end, toc, {delayedServer = true}), "returned [true|false|true|2|Return|false|1|Keep|true]")
    end)
end

test("mail inventory: Forever refresh timer, order copy and cancellation", function()
    T.eq(ok(9, function(ctx)
        local m = C_Mail
        local idle = J(m.CanCheckInbox())
        ctx.character({ mail = { checkInterval = 5, codEnabled = true,
            { craftingOrder = { crafterName = "Smith" } } } })
        local order = m.GetCraftingOrderMailInfo(1)
        order.crafterName = "changed"
        local a = J(m.GetCraftingOrderMailInfo(1).crafterName, m.IsCODEnabled(), m.CanCheckInbox())
        local events = watch("MAIL_INBOX_UPDATE", "MAIL_OPEN_ALL_CANCELED", "MAIL_CLOSED")
        CheckInbox()
        CheckInbox()
        ctx.advance(2)
        local b = J(m.CanCheckInbox())
        ctx.advance(3)
        local c = m.CanCheckInbox()
        m.SetOpeningAll(true)
        CloseMail()
        CloseMail()
        return J(idle, a, b, c, table.concat(events, ","), m.CanCheckInbox())
    end, FOREVER), "returned [false|0|Smith|true|true|0|false|3|true|MAIL_INBOX_UPDATE,MAIL_OPEN_ALL_CANCELED,MAIL_CLOSED|false|0]")
end)

test("mail inventory: invalid fixture metadata", function()
    charError({mail={checkInterval=-1}}, "checkInterval")
    charError({mail={{craftingOrder=true}}}, "craftingOrder")
    charError({mail={{canDelete="yes"}}}, "canDelete")
end)

test("transfer batch: same-character reload keeps claims settled", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 10, mail = { { money = 40, items = { 2589 } } }, loot = { 2592 } })
            TakeInboxMoney(1); TakeInboxItem(1, 1); LootSlot(1)
            ctx.reload()
            TakeInboxMoney(1); TakeInboxItem(1, 1); LootSlot(1)
            local same = J(GetMoney(), C_Item.GetItemCount(2589), C_Item.GetItemCount(2592), HasInboxItem(1, 1), LootSlotHasItem(1))
            ctx.reload({ character = { name = "Other", realm = "Realm" } })
            return J(same, GetMoney(), C_Item.GetItemCount(2589), HasInboxItem(1, 1), LootSlotHasItem(1))
        end, client), "returned [50|1|1|false|false|10|0|true|true]")
    end
end)

test("transfer batch: mail text, invoice and sparse attachments keep their slots and charge COD once", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 90, mail = { { subject = "Sale", text = "Receipt", cod = 20,
                invoice = { invoiceType = "seller", itemName = "Cloth", bid = 70, count = 4 },
                items = { [1] = 2589, [3] = 2592 } } } })
            local text, _, _, _, invoice = GetInboxText(1)
            local kind, name, _, bid = GetInboxInvoiceInfo(1)
            local before = J(text, invoice, kind, name, bid, HasNewMail(), (select(8, GetInboxHeaderInfo(1))))
            TakeInboxItem(1, 1); TakeInboxItem(1, 1)
            local partial = J(GetMoney(), HasInboxItem(1, 1), HasInboxItem(1, 3), (select(8, GetInboxHeaderInfo(1))))
            TakeInboxItem(1, 3)
            return J(before, partial, GetMoney(), C_Item.GetItemCount(2589), C_Item.GetItemCount(2592), (select(8, GetInboxHeaderInfo(1))))
        end, client), "returned [Receipt|true|seller|Cloth|70|false|2|70|false|true|1|70|1|1|0]")
    end
end)

test("transfer batch: failed placement preserves partial stacks, inbox COD and loot for retry", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local stack = { id = 2589, count = 2, maxStack = 5 }
            ctx.character({ bags = { [0] = { size = 1, slots = { { id = 2589, count = 4, maxStack = 5 } } } },
                money = 80, mail = { { cod = 50, items = { stack } } }, loot = { stack } })
            LootSlot(1); TakeInboxItem(1, 1)
            local before = J(LootSlotHasItem(1), HasInboxItem(1, 1), GetMoney(), C_Item.GetItemCount(2589))
            ctx.character({ bags = { [0] = { size = 1 } }, money = 10 })
            TakeInboxItem(1, 1)
            local refused = HasInboxItem(1, 1)
            ctx.character({ money = 80 })
            LootSlot(1); LootSlot(1); TakeInboxItem(1, 1)
            return J(before, refused, LootSlotHasItem(1), HasInboxItem(1, 1), GetMoney(), C_Item.GetItemCount(2589))
        end, client), "returned [true|true|80|4|true|false|false|30|4]")
    end
end)

test("transfer batch: delayed claims cannot take replacement mail or duplicate money", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 10, mail = { { money = 60, items = { 2589 } } } })
            TakeInboxMoney(1); TakeInboxItem(1, 1)
            ctx.character({ mail = { { money = 50, items = { 2592 } } } })
            ctx.settle()
            local a = J(GetMoney(), HasInboxItem(1, 1), C_Item.GetItemCount(2589), C_Item.GetItemCount(2592))
            TakeInboxMoney(1); TakeInboxMoney(1)
            local pending = GetMoney()
            ctx.settle()
            return J(a, pending, GetMoney(), (select(5, GetInboxHeaderInfo(1))))
        end, client, { delayedServer = true }), "returned [10|true|0|0|10|60|0]")
    end
end)

test("transfer batch: a draft is local and repeated sends cannot spend its money twice", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 100, mail = { draft = { items = { [2] = 2589 }, price = 30 } } })
            SetSendMailMoney(80)
            SendMail("Recipient", "Subject", "Body")
            ctx.settle()
            local a = J(HasSendMailItem(2), GetMoney(), GetSendMailMoney(), (select(2, GetSendMailItem(2))))
            SetSendMailMoney(20)
            SendMail("Recipient", "Subject", "Body")
            SendMail("Recipient", "Subject", "Body")
            ctx.settle()
            local sent = ctx.character().mail.sent
            return J(a, HasSendMailItem(2), GetMoney(), #sent, sent[1].recipient, sent[1].items[2])
        end, client, { delayedServer = true }), "returned [true|100|80|2589|false|50|1|Recipient|2589]")
    end
end)

test("transfer batch: loot sources and active roll IDs survive sparse choices", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ loot = { fishing = true, { id = 2589, sources = { "Creature-1", 1 },
                candidates = { { name = "One", class = "MAGE", className = "Mage" } } } },
                lootRolls = { { item = 2589 }, { item = 2592 } } })
            SetLootThreshold(3)
            local a = J(IsFishingLoot(), GetLootThreshold(), J(GetLootSourceInfo(1)), J(GetMasterLootCandidate(1, 1)))
            RollOnLoot(1, 0)
            local ids = GetActiveLootRollIDs()
            GiveMasterLoot(1, 9)
            local before = LootSlotHasItem(1)
            GiveMasterLoot(1, 1)
            return J(a, #ids, ids[1], before, LootSlotHasItem(1), C_Item.GetItemCount(2589))
        end, client), "returned [true|3|Creature-1|1|One|MAGE|Mage|1|2|true|false|0]")
    end
end)

test("level 9 character: mail, guild, currencies, cooldowns and the cursor answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UPDATE_PENDING_MAIL", "PLAYER_GUILD_UPDATE", "SPELL_UPDATE_COOLDOWN", "CURSOR_CHANGED")
        ctx.character({ mail = { { sender = "Auctioneer", subject = "Auction won", money = 500, items = { 2589 } } },
            guild = { name = "The Few", rank = "Officer", rankIndex = 2, ranks = { "Master", "Co", "Officer" }, members = { { name = "Ann", class = "MAGE", online = true, level = 60 }, { name = "Bo", class = "ROGUE" } },
                bank = { tabs = { { name = "Tab1", slots = { [3] = { id = 2589, count = 20 } } } }, money = 9000 } },
            currencies = { list = { { name = "Honor", header = true }, { id = 1901, name = "Honor Points", count = 40, max = 4000 } } },
            cooldowns = { spells = { [133] = { start = 90, duration = 10 } }, items = { [6948] = { start = 100, duration = 30 } } }, cursor = { type = "item", id = 2589 } })
        return J(HasNewMail(), J(GetInboxNumItems()), J(GetInboxHeaderInfo(1)), J(GetInboxItem(1, 1)), IsInGuild(), J(GetGuildInfo("player")), J(GetNumGuildMembers()), J(GetGuildRosterInfo(1)),
            GuildControlGetNumRanks(), GetNumGuildBankTabs(), J(GetGuildBankItemInfo(1, 3)), GetGuildBankMoney(), GetCurrencyListSize(), J(GetCurrencyListInfo(2)),
            J(GetSpellCooldown(133)), J(C_Container.GetItemCooldown(6948)), J(GetSpellCooldown(1)), C_Spell.GetSpellCooldown(133).duration, J(GetCursorInfo()), table.concat(got, ","))
    end, ERA), "returned [true|1|1|nil|nil|Auctioneer|Auction won|500|0|30|1|false|false|true|true|false|Linen Cloth|2589|132889|1|1|true|true|The Few|Officer|2|2|1|1|Ann|Member|1|60|Mage||||true|0|MAGE|0|0|false|false|0|nil|3|1|132889|20|false|false|1|9000|2|Honor Points|false|false|false|false|40|134400|4000|90|10|1|1|100|30|1|0|0|1|1|10|item|2589||cffffffff|Hitem:2589::::::::60::::::::::|h[Linen Cloth]|h|r|UPDATE_PENDING_MAIL,PLAYER_GUILD_UPDATE|player,SPELL_UPDATE_COOLDOWN,CURSOR_CHANGED]")
end)

test("level 9 auction notifications use the client's six messages and return empty text for other kinds", function()
    local function messages()
        local kind, text = Enum.AuctionHouseNotification, ChatFrameUtil.GetAuctionHouseNotificationText
        return J(text(kind.BidPlaced), text(kind.AuctionRemoved, "ignored"), text(kind.AuctionWon, "Ore"),
            text(kind.AuctionOutbid, "Cloth"), text(kind.AuctionSold, "50%"), text(kind.AuctionExpired, "Dust"),
            text(-1) == "", text(nil) == "", (pcall(text, kind.AuctionSold)))
    end
    local won = "|You won an auction for Ore|You have been outbid on Cloth.|"
    local expired = "|Your auction of Dust has expired.|true|true|false]"
    T.eq(ok(9, messages, ERA), "returned [Bid accepted.|Auction cancelled." .. won .. "Your auction of 50% sold." .. expired)
    T.eq(ok(9, messages, FOREVER), "returned [Bid accepted.|Auction canceled." .. won .. "A buyer has been found for your auction of 50%." .. expired)
    T.eq(ok(8, function() return ChatFrameUtil.GetAuctionHouseNotificationText(0) end, ERA), "returned []")
end)

test("level 9 idle answers read from the clients (gap M15): no guild, no saved instances, an empty auction list on Era, and UnitArmor's count", function()
    local function f() return J(GetNumGuildMembers()), GetNumSavedInstances(), J(UnitArmor("player")), type(GetNumAuctionItems) == "function" and J(GetNumAuctionItems("list")) or "none" end
    T.eq(ok(9, f, ERA), "returned [0|0, 0, 0|0|0|0|0, 0|0]", "Era: two guild values, five armor values, two auction values")
    T.eq(ok(9, f, FOREVER), "returned [0|0, 0, 0|0|0|0, none]", "Forever: four armor values and no auction list")
end)

test("level 9 character: the state stays across ctx.reload, ctx.character() reads it and reset clears it, and the state option sets it up", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ money = 77, target = { name = "Thug" } })
        ctx.reload()
        local after = J(GetMoney(), UnitName("target"))
        local copyOf = ctx.character()
        ctx.character({ reset = true })
        return J(after, copyOf.money, GetMoney(), UnitExists("target"))
    end, ERA), "returned [77|Thug|nil|77|0|false]")
    T.eq(ok(9, function() return J(GetMoney(), UnitName("target"), IsInGroup()) end, ERA, { state = { money = 9, target = { name = "Boar" } } }), "returned [9|Boar|false]")
end)

test("level 9 character: Forever answers the same state through its own functions", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 3 } } } }, auras = { player = { { name = "Fortitude", spellId = 21562 } } },
            quests = { { id = 1, title = "A", objectives = {} } }, spellbook = { tabs = { { name = "General", spells = { 78 } } } }, group = { type = "party", members = { { name = "Anna" } } } })
        local b = C_Container.GetContainerItemInfo(0, 1)
        return J(b.stackCount, C_UnitAuras.GetAuraDataByIndex("player", 1).name, C_QuestLog.GetNumQuestLogEntries(), C_QuestLog.GetInfo(1).questID,
            C_SpellBook.GetNumSpellBookSkillLines(), C_SpellBook.GetSpellBookItemInfo(1, 0).spellID, C_SpellBook.IsSpellKnown(78), IsInGroup(), UnitName("party1"))
    end, FOREVER), "returned [3|Fortitude|1|1|1|78|true|true|Anna|nil]")
end)

test("level 9 character: loot, a trainer, inspect, movement, the platform and LearnTalent answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("LOOT_OPENED", "CHARACTER_POINTS_CHANGED")
        local idle = J(GetNumLootItems(), IsTradeskillTrainer(), IsFalling(), IsWindowsClient(), IsMacClient(), IsPlayerAtEffectiveMaxLevel())
        ctx.character({ loot = { 2589, { id = 2592, count = 3, quality = 2 }, { money = 150 } }, merchant = { tradeskillTrainer = true },
            player = { falling = true, platform = "mac", level = 60 }, talents = { tabs = { { name = "Arms", talents = { { name = "Deflection", rank = 0, maxRank = 2 } } } }, unspent = 1 } })
        LearnTalent(1, 1); LearnTalent(1, 1)
        NotifyInspect("target")
        return idle .. "#" .. J(GetNumLootItems(), LootSlotHasItem(1), LootSlotHasItem(3), J(GetLootSlotInfo(2)), IsTradeskillTrainer(), IsFalling(), IsWindowsClient(), IsMacClient(),
            IsPlayerAtEffectiveMaxLevel(), select(5, GetTalentInfo(1, 1)), GetUnspentTalentPoints(), ctx.character().inspecting, table.concat(got, ","))
    end, ERA), "returned [0|false|false|true|false|true#3|true|false|132911|Wool Cloth|3|nil|2|false|false|nil|nil|true|true|false|true|true|1|0|target|CHARACTER_POINTS_CHANGED|0,LOOT_OPENED|false,CHARACTER_POINTS_CHANGED|-1]")
end)

test("level 8 character: level 8 keeps its idle answers (a unit that is not there still answers the player's name, the lists answer nothing)", function()
    T.eq(ok(8, function()
        return J(UnitName("target"), select("#", GetInventoryItemLink("player", 1)), GetNumGroupMembers(), select("#", C_Container.GetContainerNumSlots(0)), GetMoney(), UnitHealth("target"))
    end, ERA), "returned [Tester|0|0|0|nil|0]")
end)

-- === end of feat/l9-charstate ===

-- === feat/bar-capi: item database, event list, game rules, specialization, registries, strings ===

test("bar-capi: a recorded item answers as recorded, a call without the data asks for it (level 8 keeps nothing)", function()
    local function f(ctx)
        local got = watch("GET_ITEM_INFO_RECEIVED")
        local name, link, quality = C_Item.GetItemInfo(12640)
        local id, itemType, subType, loc, icon, classID, subClassID = C_Item.GetItemInfoInstant(12640)
        local before = select("#", C_Item.GetItemInfo(424242))
        ctx.advance(0)
        return J(name, quality, id, itemType, subType, loc, icon, classID, subClassID, before, C_Item.GetItemInfo(424242), table.concat(got, ","))
    end
    T.eq(ok(9, f), "returned [Lionheart Helm|4|12640|Armor|Plate|INVTYPE_HEAD|133138|4|4|0|Item 424242|GET_ITEM_INFO_RECEIVED|424242|true]")
    T.eq(ok(8, function() return J(C_Item.GetItemInfo(12640)) end), "returned []")
end)

test("bar-capi: items a recordings folder holds answer equippable, ranged, consumable and by name", function()
    local spec = { recordings = "tests/fixtures/Level9/rec" }
    T.eq(ok(9, function()
        return J(C_Item.IsEquippableItem(90001), C_Item.IsEquippableItem(90003), C_Item.ItemHasRange(90002), C_Item.ItemHasRange(90001),
            C_Item.IsConsumableItem(90003), C_Item.IsConsumableItem(90001), C_Item.DoesItemExistByID(90001), C_Item.DoesItemExistByID(5),
            C_Item.GetItemIDForItemInfo("Test Bow"), C_Item.GetItemIDForItemInfo("item:90003"), C_Item.GetItemIDForItemInfo("|cff|Hitem:90001::::|h[x]|h|r"),
            C_Item.GetDetailedItemLevelInfo(90001), (C_Item.GetItemInfo("Test Blade")), select(7, C_Item.GetItemInfoInstant(90001)))
    end, ERA, spec), "returned [true|false|false|false|true|false|true|false|90002|90003|90001|40|Test Blade|8]") -- gap I19: ItemHasRange is false for a bow too
end)

test("bar-capi: IsEquippedItem answers from the worn items of the character state", function()
    T.eq(ok(9, function(ctx)
        local before = C_Item.IsEquippedItem(12640)
        ctx.character({ equipment = { [1] = 12640 } })
        local after, other = C_Item.IsEquippedItem(12640), C_Item.IsEquippedItem(12784)
        ctx.character({ equipment = false })
        return J(before, after, other, C_Item.IsEquippedItem(12640))
    end), "returned [false|true|false|false]")
end)

test("bar-capi: IsEventValid reads the client's event list and the report names it", function()
    T.eq(ok(9, function() return J(C_EventUtils.IsEventValid("BAG_UPDATE"), C_EventUtils.IsEventValid("NOT_AN_EVENT"), C_EventUtils.IsEventValid(5)) end),
        "returned [true|false|false]")
    T.eq(withState(9, function(_, st) return st.installedFrom["C_EventUtils.IsEventValid"] end), "returned [events-list]")
end)

test("bar-capi: game rules keep what the test sets, by number or by name, and hardcore reads its rule", function()
    T.eq(withState(9, function(ctx, st)
        local rule = Enum.GameRule.NoDebuffLimit
        local before = J(C_GameRules.IsGameRuleActive(rule), C_GameRules.IsHardcoreActive(), C_GameRules.GetGameRuleAsFloat(rule))
        st.capi.set({ gameRules = { [rule] = true, [Enum.GameRule.HardcoreRuleset] = true, [Enum.GameRule.MicrobarScale] = 0.5 } })
        return before .. "#" .. J(C_GameRules.IsGameRuleActive(rule), C_GameRules.IsGameRuleActive("NoDebuffLimit"), C_GameRules.IsHardcoreActive(),
            C_GameRules.GetGameRuleAsFloat(Enum.GameRule.MicrobarScale), C_GameRules.IsGameRuleActive(Enum.GameRule.MacrosDisabled))
    end, FOREVER), "returned [false|false|0#true|true|true|0.5|false]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("specialization inventory: " .. toc .. " readiness and spec access have separate state", function()
        T.eq(ok(9, function(ctx)
            local c = C_SpecializationInfo
            local ready = c.IsInitialized()
            ctx.character({ talents = { initialized = false, canUseSpecUI = false, specFailureReason = "Wait" } })
            local blocked = J(c.IsInitialized(), c.CanPlayerUseTalentSpecUI())
            ctx.character({ talents = { canUseSpecUI = true, canUseUI = false } })
            return J(ready, blocked, c.IsInitialized(), (c.CanPlayerUseTalentUI()), c.CanPlayerUseTalentSpecUI())
        end, toc), "returned [true|false|false|Wait|true|false|true|]")
    end)
end

test("specialization inventory: Forever class, set membership and display spells follow the selected tree", function()
    T.eq(ok(9, function(ctx)
        local c = C_SpecializationInfo
        local earned = c.HasPlayerEarnedATalentPoint()
        ctx.character({ player = { class = "WARRIOR" }, talents = { tabs = {
            { id = 71, talents = { { rank = 1 } } }, { id = 72, displaySpells = { 43, 42 } },
        } }, traits = { specSets = { [9] = { 72, 73 } } } })
        local ids, spells = c.GetSpecIDs(9), c.GetSpellsDisplay(72)
        ids[1], spells[1] = 0, 0
        local before = c.MatchesCurrentSpecSet(9)
        c.SetSpecialization(2)
        return J(earned, c.HasPlayerEarnedATalentPoint(), table.concat(c.GetAllClassIDs(), ","),
            c.GetClassIDFromSpecID(71), c.GetClassIDFromSpecID(500), before, c.MatchesCurrentSpecSet(9),
            c.MatchesCurrentSpecSet(3), table.concat(c.GetSpecIDs(9), ","), table.concat(c.GetSpellsDisplay(72), ","))
    end, FOREVER), "returned [false|true|1,2,3,4,5,7,8,9,11|1|nil|false|true|false|72,73|43,42]")
end)

test("specialization inventory: Forever observed PvP selections stay independent of unlock alerts", function()
    T.eq(ok(9, function(ctx)
        local c = C_SpecializationInfo
        ctx.character({ player = { level = 30 }, target = { name = "Other", pvpTalents = { 55 } },
            pvp = { talentLevel = 20 }, traits = { pvpTalents = { 80 }, pvpTalentSlots = { { level = 20 }, { level = 30 } },
                pvpTalentInfo = { [80] = { unlocked = true, requiredLevel = 22 } } } })
        local ids = c.GetAllSelectedPvpTalentIDs()
        ids[1] = 0
        c.SetPvpTalentLocked(80, true)
        local a = J(c.IsPvpTalentLocked(80), c.GetPvpTalentAlertStatus())
        c.SetPvpTalentLocked(80, false)
        local b = J(c.GetPvpTalentAlertStatus())
        return J(a, b, c.GetInspectSelectedPvpTalent("target", 1), c.GetInspectSelectedPvpTalent("player", 1),
            c.GetInspectSelectedPvpTalent("focus", 1), c.GetPvpTalentSlotUnlockLevel(2), c.GetPvpTalentUnlockLevel(80),
            c.GetPvpTalentUnlockLevel(999), c.CanPlayerUsePVPTalentUI())
    end, FOREVER), "returned [true|true|true|true|false|55|80|nil|30|22|nil|true|]")
end)

test("specialization inventory: Forever pet specialization is isolated and fires once", function()
    T.eq(ok(9, function(ctx)
        local c = C_SpecializationInfo
        ctx.character({ talents = { selectedSpec = 1, tabs = { { id = 71 } } },
            pet = { name = "Fox", petNumber = 7, specializations = { { id = 11 }, { id = 12 } }, selectedSpec = 1 } })
        local events = watch("PET_SPECIALIZATION_CHANGED")
        c.SetPetSpecialization(2, 8)
        local before = c.GetSpecialization(false, true)
        c.SetPetSpecialization(2, 7)
        c.SetPetSpecialization(2)
        c.SetPetSpecialization(99)
        return J(before, c.GetSpecialization(false, true), c.GetSpecialization(), GetInspectSpecialization("pet"), #events, events[1])
    end, FOREVER), "returned [1|2|1|12|1|PET_SPECIALIZATION_CHANGED]")
end)

test("bar-capi: the specialization is the talent tree with the most points, the group comes from the state", function()
    T.eq(withState(9, function(ctx, st)
        local idle = J(C_SpecializationInfo.GetSpecialization(), C_SpecializationInfo.GetSpecializationInfo(1))
        ctx.character({ talents = { tabs = { { name = "Arms", icon = 111, talents = { { name = "a", rank = 3, maxRank = 5 } } },
            { name = "Fury", icon = 222, talents = { { name = "b", rank = 3, maxRank = 5 } } } } } })
        local tie = C_SpecializationInfo.GetSpecialization() -- equal points: the first tree
        ctx.character({ talents = { tabs = { { name = "Arms", icon = 111, talents = { { name = "a", rank = 1, maxRank = 5 } } },
            { name = "Fury", icon = 222, talents = { { name = "b", rank = 3, maxRank = 5 } } } } } })
        local spec = C_SpecializationInfo.GetSpecialization()
        local id, name, _, icon = C_SpecializationInfo.GetSpecializationInfo(spec)
        local group = J(C_SpecializationInfo.GetActiveSpecGroup(), GetNumSpecGroups())
        local events = st.capi.set({ specGroup = 2, numSpecGroups = 2 })
        return idle .. "#" .. J(tie, spec, id, name, icon, group, C_SpecializationInfo.GetActiveSpecGroup(), GetNumSpecGroups(), events[1][1],
            C_SpecializationInfo.GetNumSpecializationsForClassID(1), C_SpecializationInfo.GetNumSpecializationsForClassID(11))
    end, FOREVER), "returned [nil|nil#1|2|2|Fury|222|1|1|2|2|ACTIVE_TALENT_GROUP_CHANGED|1|1]") -- gap S6: Forever 1.60.1 has one specialization for each class that exists
end)

test("bar-capi: aura sounds and private aura anchors keep what is added and answer ids", function()
    T.eq(withState(9, function(ctx, st)
        local a = C_UnitAuras.AddAuraSound({ unit = "player" }, { soundKitID = 1, throttleSeconds = 2 })
        local b = C_UnitAuras.AddAuraSound({ unit = "player" }, { soundKitID = 2 })
        local bad = C_UnitAuras.AddAuraSound({ unit = "player" }, { soundKitID = 3, throttleSeconds = 6 })
        local p1 = C_UnitAuras.AddPrivateAuraAnchor({ unitToken = "player", auraIndex = 1, parent = CreateFrame("Frame") })
        local p2 = C_UnitAuras.AddPrivateAuraAnchor({ unitToken = "player" })
        C_UnitAuras.RemoveAuraSound(a); C_UnitAuras.RemovePrivateAuraAnchor(p1)
        local s = st.capi.get()
        return J(a, b, bad, p1, p2, s.auraSounds[a], s.auraSounds[b] and s.auraSounds[b].sound.soundKitID, s.anchors[p1])
    end, FOREVER), "returned [1|2|nil|1|nil|nil|2|nil]")
end)

test("raid fixture: damage sessions aggregate sources and spells by ID, type and metric", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api, t, k = C_DamageMeter, Enum.DamageMeterType, Enum.DamageMeterSessionType
            local guid = UnitGUID("player")
            ctx.character({ encounters = { damageMeter = { currentID = 2, sessions = {
                { sessionID = 1, name = "First", durationSeconds = 10, metrics = { [t.DamageDone] = {
                    { sourceGUID = guid, name = "Tester", combatSpells = { { spellID = 5, totalAmount = 50 } } } } } },
                { sessionID = 2, name = "Second", durationSeconds = 5, metrics = { [t.DamageDone] = {
                    { sourceCreatureID = 99, name = "Ally", combatSpells = { { spellID = 7, totalAmount = 20 } } },
                    { sourceGUID = guid, name = "Tester", combatSpells = { { spellID = 5, totalAmount = 25 }, { spellID = 6, totalAmount = 5 } } } },
                    [t.HealingDone] = { { sourceGUID = guid, name = "Tester", totalAmount = 11 } } } },
            } } } })
            local ids = api.GetAvailableCombatSessions()
            local current = api.GetCombatSessionFromType(k.Current, t.Dps)
            local overall = api.GetCombatSessionFromType(k.Overall, t.DamageDone)
            local spells = api.GetCombatSessionSourceFromType(k.Overall, t.DamageDone, guid)
            local creature = api.GetCombatSessionSourceFromID(2, t.DamageDone, nil, 99)
            local a = J(#ids, ids[1].name, ids[2].durationSeconds, current.totalAmount, current.maxAmount, current.combatSources[1].amountPerSecond,
                current.combatSources[1].isLocalPlayer, overall.durationSeconds, overall.totalAmount, overall.maxAmount, #overall.combatSources,
                spells.totalAmount, spells.maxAmount, #spells.combatSpells, spells.combatSpells[1].spellID, creature.totalAmount)
            current.combatSources[1].totalAmount = 888
            return J(a, api.GetCombatSessionFromID(2, t.DamageDone).combatSources[1].totalAmount, api.GetCombatSessionFromType(k.Current, t.Hps).totalAmount,
                api.GetCombatSessionSourceFromID(1, t.DamageDone, nil, 99).totalAmount, #api.GetCombatSessionFromID(99, t.DamageDone).combatSources)
        end, client), "returned [2|First|5|50|30|6|true|15|100|80|2|80|75|2|5|20|30|11|0|0]")
    end
end)

test("raid fixture: active time advances and resetting clears sessions without disabling the meter", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api, t, k = C_DamageMeter, Enum.DamageMeterType, Enum.DamageMeterSessionType
            ctx.character({ encounters = { damageMeter = { available = false, failureReason = "Restricted" } } })
            local disabled = J(api.IsDamageMeterAvailable())
            local got = watch("DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_RESET")
            ctx.character({ encounters = { damageMeter = { currentID = 7, running = true, sessions = {
                { sessionID = 7, durationSeconds = 8, metrics = { [t.DamageDone] = { { sourceCreatureID = 4, totalAmount = 60 } } } },
            } } } })
            ctx.advance(2)
            local a = J(api.GetSessionDurationSeconds(k.Current), api.GetCombatSessionFromType(k.Current, t.DamageDone).combatSources[1].amountPerSecond)
            api.ResetAllCombatSessions()
            return J(disabled, a, api.IsDamageMeterAvailable(), #api.GetAvailableCombatSessions(), api.GetSessionDurationSeconds(k.Current) == nil,
                api.GetCombatSessionFromType(k.Overall, t.DamageDone).totalAmount, table.concat(got, ","))
        end, client), "returned [false|Restricted|10|6|true|0|true|0|DAMAGE_METER_CURRENT_SESSION_UPDATED,DAMAGE_METER_COMBAT_SESSION_UPDATED|0|7,DAMAGE_METER_RESET]")
    end
end)

test("raid fixture: encounter catalog, per-trigger overrides, sound handles and clearing", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api = C_EncounterEvents
            ctx.character({ encounters = { eventInfo = { { encounterEventID = 44, spellID = 80, enabled = false },
                { encounterEventID = 45, spellID = 81 } }, events = { { id = 2, duration = 8 } } } })
            local ids, info = api.GetEventList(), api.GetEventInfo(44)
            info.spellID = 1
            local a = J(#ids, ids[2], api.HasEventInfo(44), api.HasEventInfo(2), api.GetEventInfo(44).spellID, info.enabled, api.GetEventInfo(99) == nil)
            local text, bar = Enum.EncounterEventColorTrigger.TextWarning, Enum.EncounterEventColorTrigger.TimelineEvent
            api.SetEventColor(44, text, CreateColor(.5, 0, 1))
            api.SetEventColor(44, bar, CreateColor(.25, 0, 1))
            local sound = Enum.EncounterEventSoundTrigger.OnTextWarningShown
            api.SetEventSound(44, sound, { file = 77, channel = 0, volume = .4 })
            local copy = api.GetEventSound(44, sound)
            copy.file = 0
            local b = J(api.GetEventColor(44, text).r, api.GetEventColor(44, bar).r, api.GetEventSound(44, sound).file,
                api.GetEventSound(45, sound) == nil, api.PlayEventSound(44, sound) > 0)
            api.SetEventSound(44, sound, nil)
            api.SetEventColor(44, text, nil)
            return J(a, b, api.GetEventColor(44, text) == nil, api.GetEventColor(44, bar).r, api.GetEventSound(44, sound) == nil)
        end, client), "returned [2|45|true|false|80|false|true|0.5|0.25|77|true|true|true|0.25|true]")
    end
end)

test("encounter timeline: an existing duration follows pause, resume and expiry on both clients", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api = C_EncounterTimeline
            local changes = watch("ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED")
            local start = api.GetCurrentTime()
            local id = api.AddScriptEvent({ spellID = 1, iconFileID = 2, duration = 6 })
            local timer = api.GetEventTimer(id)
            ctx.advance(2)
            api.PauseScriptEvent(id)
            api.PauseScriptEvent(id)
            ctx.advance(8)
            local pause = J(timer:GetElapsedDuration(), timer:GetRemainingDuration(), timer:HasExpired(),
                api.HasPausedEvents(), api.GetEventTimeRemaining(id), api.GetEventCountBySource(1))
            api.ResumeScriptEvent(id)
            api.ResumeScriptEvent(id)
            ctx.advance(1)
            local resume = J(timer:GetElapsedDuration(), api.GetEventTimeElapsed(id), api.GetCurrentTime() - start, #changes)
            ctx.advance(4)
            api.PauseScriptEvent(id)
            return J(pause, resume, timer:HasExpired(), timer:GetRemainingDuration(), api.HasPausedEvents(), #api.GetSortedEventList())
        end, client), "returned [2|4|false|true|4|1|3|3|11|2|true|0|false|0]")
    end
end)

test("encounter timeline: filters, visible tracks, sort direction and copies follow remaining time", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api = C_EncounterTimeline
            ctx.character({ encounters = { highlightTime = 3, tracks = {
                { id = 1, type = 1, maximumDuration = 5, sortDirection = 0 },
                { id = 2, type = 0, maximumDuration = 30 },
            }, events = {
                { id = 9, duration = 8 }, { id = 2, duration = 4, blocked = true, color = { r = 0.5, g = 0, b = 1 } },
                { id = 7, duration = 20, elapsed = 18 }, { id = 5, duration = 1, elapsed = 1 },
            } } })
            local list = api.GetTrackList()
            list[1].maximumDuration = 99
            api.PauseScriptEvent(7)
            local a = J(api.HasVisibleEvents(), api.GetEventCountBySource(0), api.GetTrackMaxEventDuration(1),
                api.GetTrackType(2), api.GetTrackInfo(1).id, api.GetEventHighlightTime(), api.GetEventColor(2).r,
                api.IsEventBlocked(2), api.GetEventState(7), J(api.GetEventTrack(7)))
            local b = J(table.concat(api.GetSortedEventList(1), ","), table.concat(api.GetSortedEventList(nil, 3), ","),
                table.concat(api.GetSortedEventList(nil, nil, false, false), ","))
            ctx.advance(4)
            return J(a, b, J(api.GetEventTrack(9)), table.concat(api.GetSortedEventList(), ","), api.GetEventTimer(99) == nil)
        end, client), "returned [true|4|5|0|1|3|0.5|true|0|1|2|7|7|5,7,2,9|1|1|9|true]")
    end
end)

test("bar-capi: encounter timeline script events keep their state on the game's clock", function()
    T.eq(withState(9, function(ctx)
        local T = C_EncounterTimeline
        local none = J(T.HasAnyEvents(), T.HasActiveEvents(), #T.GetEventList())
        local id = T.AddScriptEvent({ spellID = 1, iconFileID = 2, duration = 5 })
        local id2 = T.AddScriptEvent({ spellID = 3, iconFileID = 4, duration = 1, paused = true })
        local live = J(id, id2, T.HasActiveEvents(), T.GetEventState(id), T.GetEventState(id2), T.GetEventInfo(id).spellID, #T.GetEventList())
        ctx.advance(2)
        local mid = J(T.GetEventTimeElapsed(id), T.GetEventTimeRemaining(id))
        ctx.advance(4) -- past the 5 seconds of the event: it has finished by itself
        mid = mid .. "|" .. J(T.GetEventState(id), T.HasActiveEvents(), T.GetEventTimeRemaining(id))
        T.FinishScriptEvent(id2); T.CancelScriptEvent(id)
        local after = J(#T.GetEventList(), T.GetEventState(id), T.GetEventState(id2), T.HasActiveEvents())
        T.CancelAllScriptEvents()
        local out = J(T.AddEditModeEvents(), #T.GetEventList())
        T.CancelEditModeEvents()
        local ok2 = pcall(T.AddScriptEvent, { spellID = 1 })
        return J(none, live, mid, after, out, #T.GetEventList(), ok2)
    end, FOREVER), "returned [false|false|0|1|2|true|0|1|1|2|2|3|2|false|0|1|nil|2|false|0|0|0|false]") -- gap I17: AddEditModeEvents adds nothing while Edit Mode is closed
end)

test("talent state: specializations, groups, tiers and loot selection share explicit state", function()
    local function f(ctx)
        ctx.character({ player = { level = 20 }, talents = { groups = 2, unspent = 3, tiers = { { level = 15, column = 2 }, { level = 30 } },
            tabs = { { id = 71, name = "Arms", talents = { { rank = 2 } } },
                { id = 72, name = "Fury", role = "DAMAGER", masterySpells = { 33, 44 }, talents = {} } } } })
        local c = C_SpecializationInfo
        local spells = c.GetSpecializationMasterySpells(2)
        spells[1] = 0
        local _, name, _, _, role = GetSpecializationInfoForSpecID(72)
        c.SetActiveSpecGroup(2); c.SetActiveSpecGroup(3)
        local set = c.SetSpecialization or SetSpecialization
        set(2); set(9)
        SetLootSpecialization(71)
        local first = J(c.GetActiveSpecGroup(), c.GetSpecialization(), name, role, table.concat(c.GetSpecializationMasterySpells(2), ","),
            GetSpecializationInfoForSpecID(999) == nil, GetLootSpecialization(), GetNumUnspentTalents(), J(GetTalentTierInfo(1)), GetTalentTierInfo(2))
        SetLootSpecialization(0)
        return J(first, GetLootSpecialization())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [2|2|Fury|DAMAGER|33,44|true|71|3|true|2|15|false|nil|30|0]")
    end
end)

test("talent state: preview enforces prerequisites and point budget before reset or learn", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ talents = { unspent = 2, tabs = { { name = "Arms", talents = {
            { tier = 1, column = 2, rank = 1, maxRank = 2 },
            { tier = 2, column = 1, maxRank = 3, prereqs = { { tier = 1, column = 2 } } } } } } } })
        AddPreviewTalentPoints(1, 2, 1)
        local before = J(GetGroupPreviewTalentPointsSpent(false, 1), GetTalentPrereqs(1, 2))
        AddPreviewTalentPoints(1, 1, 1); AddPreviewTalentPoints(1, 2, 1); AddPreviewTalentPoints(1, 2, 1)
        local preview = J(GetPreviewTalentPointsSpent(1), select(5, GetTalentInfo(1, 2)), select(9, GetTalentInfo(1, 2)), GetUnspentTalentPoints())
        ResetGroupPreviewTalentPoints(false, 1)
        local reset = GetPreviewTalentPointsSpent(1)
        AddPreviewTalentPoints(1, 1, 1); AddPreviewTalentPoints(1, 2, 1); LearnPreviewTalents(false)
        return J(before, preview, reset, GetPreviewTalentPointsSpent(1), select(5, GetTalentInfo(1, 2)), GetUnspentTalentPoints(), GetTalentPrereqs(1, 2))
    end, ERA), "returned [0|1|2|false|2|0|1|2|0|0|1|0|1|2|true]")
end)

test("talent state: trait lookups keep config and tree IDs distinct and isolate returned data", function()
    local function f(ctx)
        ctx.character({ traits = { configs = { [4] = { type = 3, systemID = 9, treeIDs = { 7 },
            subTrees = { [19] = { ID = 19, isActive = true } }, currencies = { [7] = { { quantity = 8 } } } },
            [2] = { type = 3, systemID = 8, treeIDs = { 6 } } }, trees = { [7] = { hash = { 51, 22 } } } } })
        local c = C_Traits
        c.GetTreeHash(7)[1] = 0
        c.GetTreeCurrencyInfo(4, 7, true)[1].quantity = 0
        return J(c.GetConfigIDBySystemID(9), c.GetConfigIDBySystemID(1) == nil, table.concat(c.GetConfigsByType(3), ","),
            #c.GetConfigsByType(1), c.GetTreeHash(7)[1], c.GetTreeCurrencyInfo(4, 7, true)[1].quantity,
            #c.GetTreeCurrencyInfo(2, 7, false), c.GetSubTreeInfo(4, 19).isActive, c.GetSubTreeInfo(2, 19) == nil, c.GetLoadoutSerializationVersion())
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [4|true|2,4|0|51|8|0|true|true|2]") end
end)

test("talent state: saved builds stage separately from the active combat config and support rollback", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ traits = { activeConfigID = 1, starterBuild = true, combatConfigs = { 1 }, configs = {
            [1] = { specID = 71, nodes = { [3] = { activeRank = 1 } }, currencies = { [9] = { { quantity = 3 } } } },
            [2] = { specID = 71, heroSpecID = 44, nodes = { [3] = { activeRank = 2 } }, currencies = { [9] = { { quantity = 2 } } } },
            [3] = { specID = 72 } } } })
        local t, c = C_Traits, C_ClassTalents
        local ready = c.LoadConfig(2, false)
        local first = J(ready, t.ConfigHasStagedChanges(1), t.GetNodeInfo(1, 3).activeRank, t.GetTreeCurrencyInfo(1, 9, false)[1].quantity,
            t.GetTreeCurrencyInfo(1, 9, true)[1].quantity, t.RollbackConfig(1), t.GetNodeInfo(1, 3).activeRank, c.LoadConfig(3, false))
        c.LoadConfig(2, false)
        t.CommitConfig(1)
        c.UpdateLastSelectedSavedConfigID(71, 2)
        local selected = c.GetLastSelectedSavedConfigID(71)
        c.UpdateLastSelectedSavedConfigID(71, nil)
        return J(first, t.GetNodeInfo(1, 3).activeRank, c.GetActiveConfigID(), c.GetActiveHeroTalentSpec(), c.GetHasStarterBuild(),
            c.GetStarterBuildActive(), selected, c.GetLastSelectedSavedConfigID(71) == nil, C_SpecializationInfo.GetCombatConfigIDForSpecGroup(1),
            (c.LoadConfig(2, false)))
    end, FOREVER), "returned [3|true|2|2|3|true|1|0|2|1|44|true|false|2|true|1|1]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("trait edits: " .. toc .. " bounded ranks, currencies and selection changes stage separately", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ traits = { configs = { [1] = { treeIDs = { 7 }, nodes = {
                [11] = { entryIDs = { 101 }, maxRanks = 3, costs = { { ID = 5, amount = 1 } } },
                [12] = { entryIDs = { 102, 103 }, activeEntry = { entryID = 102, rank = 1 }, ranksPurchased = 1 } },
                currencies = { [7] = { { traitCurrencyID = 5, quantity = 2, spent = 0 } } } } }, trees = { [7] = { nodes = { 11, 12 } } } } })
            local t = C_Traits
            local a = J(t.CanPurchaseRank(1, 11, 101), t.PurchaseRank(1, 11), t.PurchaseRank(1, 11), t.PurchaseRank(1, 11),
                t.SetSelection(1, 12, 199), t.SetSelection(1, 12, 103))
            local plus, minus, swaps = t.GetStagedChanges(1)
            local b = J(plus[1], #minus, swaps[1], t.GetStagedChangesCost(1)[1].amount, t.GetTreeCurrencyInfo(1, 7, true)[1].quantity,
                t.GetTreeCurrencyInfo(1, 7, false)[1].quantity, t.CommitConfig(1), t.GetNodeInfo(1, 12).activeEntry.entryID)
            return J(a, b, t.CanRefundRank(1, 11), t.RefundRank(1, 11), t.GetStagedChangesCost(1)[1].amount,
                t.RollbackConfig(1), t.GetNodeInfo(1, 11).ranksPurchased, t.GetStagedChanges(1) == nil)
        end, toc), "returned [true|true|true|false|false|true|11|0|12|2|2|0|true|103|true|true|-1|true|2|true]")
    end)
    test("trait edits: " .. toc .. " tree metadata, requirements and selective resets", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ traits = { configs = { [3] = { systemID = 8, variationID = 4, flags = 11, widgetSetID = 71,
                treeIDs = { 7 }, nodes = { [11] = { maxRanks = 2, entryIDs = { 20 } }, [12] = { requires = { 11 }, costs = { { ID = 4, amount = 1 } } } },
                currencies = { [7] = { { traitCurrencyID = 4, quantity = 2 } } } } }, trees = { [7] = { nodes = { 11, 12 } } },
                entries = { [20] = { descriptions = { "First", "Second" } } }, conditions = { [17] = { isMet = true } },
                traitCurrencies = { [4] = { flags = 1, type = 2, currencyTypesID = 3, icon = 4 } } } })
            local t = C_Traits
            local a = J(t.GetConfigIDByTreeID(7), t.GetSystemIDByTreeID(7), t.GetConfigVariationID(8), t.GetTraitSystemFlags(3),
                t.GetTraitSystemWidgetSetID(3), t.GetConditionInfo(3, 17).isMet, t.GetTraitDescription(20, 2), t.GetTraitCurrencyInfo(4))
            return J(a, t.PurchaseRank(3, 12), t.TryPurchaseToNode(3, 12), t.GetNodeInfo(3, 11).ranksPurchased, t.GetNodeCost(3, 12)[1].ID,
                t.ResetTreeByCurrency(3, 7, 4), t.GetNodeInfo(3, 12).ranksPurchased, t.GetNodeInfo(3, 11).ranksPurchased,
                t.ResetTree(3, 7), t.ConfigHasStagedChanges(3))
        end, toc), "returned [3|8|4|11|71|true|Second|1|2|3|4|false|true|2|4|true|0|2|true|false]")
    end)
end

test("trait edits: Forever saved loadouts stay independent from active and preview builds", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ traits = { activeConfigID = 1, configs = { [1] = { specID = 71, nodes = { [4] = { entryIDs = { 11 }, maxRanks = 2 } } } } } })
        local c, t = C_ClassTalents, C_Traits
        local a = J(c.CanCreateNewConfig(), c.RequestNewConfig("One"), c.CanChangeTalents())
        local id = c.GetConfigIDsBySpecID(71)[1]
        c.SetUsesSharedActionBars(id, true)
        local b = J(c.IsConfigPopulated(id), c.RenameConfig(id, "Two"), t.GetConfigInfo(id).usesSharedActionBars,
            t.PurchaseAllRanks(1, 4, false), (c.CanChangeTalents()), c.CommitConfig(id), t.GetNodeInfo(id, 4).ranksPurchased)
        local entries = { { nodeID = 4, selectionEntryID = 11, ranksPurchased = 1, ranksGranted = 0 } }
        c.InitializeViewLoadout(71, 40)
        local v = J(c.ViewLoadout(entries, "preview"), t.GetNodeInfo(-3, 4).activeRank, t.GetNodeInfo(1, 4).activeRank,
            (c.ImportLoadout(1, entries, "Third", "import")))
        c.SwitchToLoadoutByName("Third")
        c.UpdateLastSelectedSavedConfigID(71, id)
        return J(a, b, v, t.GetNodeInfo(1, 4).activeRank, c.DeleteConfig(1), c.DeleteConfig(id), c.GetLastSelectedSavedConfigID(71) == nil,
            #c.GetConfigIDsBySpecID(71))
    end, FOREVER), "returned [true|true|false|true|nil|true|true|true|true|true|true|2|true|1|2|true|1|false|true|true|1]")
end)

test("trait edits: Forever hero and starter data follow specialization, currency and inspect state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ talents = { tabs = { { id = 71, name = "A" }, { id = 72, name = "B" } } }, traits = { activeConfigID = 1,
            configs = { [1] = { specID = 71, currencies = { [3] = { { traitCurrencyID = 4, quantity = 2 }, { traitCurrencyID = 5, quantity = 1 } } } },
                [2] = { specID = 72 } }, combatConfigs = { 1, 2 }, starterBuild = true, starterPurchases = { { nodeID = 9, entryID = 10 } },
            heroSpecs = { [71] = { subTreeIDs = { 17, 18 }, requiredPlayerLevel = 40 } }, inspect = { target = "target", importString = "preview" },
            traitCurrencies = { [4] = { pool = "class", max = 12, sourcedMax = 10, achievements = { [15] = 3 } }, [5] = { pool = "hero" } } } })
        local c, t = C_ClassTalents, C_Traits
        local ids, level = c.GetHeroTalentSpecsForClassSpec()
        local a = J(ids[2], level, J(c.HasUnspentTalentPoints()), J(c.HasUnspentHeroTalentPoints()), t.GetMaxAvailableTraitCurrency(4, true),
            t.GetTraitCurrencyForAchievement(4, 15), t.HasValidInspectData(), t.GenerateInspectImportString("target"), c.GetNextStarterBuildPurchase())
        c.SetStarterBuildActive(true)
        local active = c.GetStarterBuildActive()
        c.SwitchToSpecializationByName("B")
        local second = c.GetActiveConfigID()
        c.SwitchToSpecializationByIndex(1)
        return J(a, active, second, c.GetActiveConfigID())
    end, FOREVER), "returned [18|40|true|2|0|true|1|10|3|true|preview|9|10|true|2|1]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("pet inventory: " .. toc .. " assist changes the selected mode without switching the attack slot", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ pet = { name = "Paws", actions = {
                {name="PET_MODE_ASSIST"}, {name="PET_MODE_PASSIVE", active=true}, {name="PET_ACTION_ATTACK", active=true}
            } } })
            local function active(i) return (select(4, GetPetActionInfo(i))) end
            local got = watch("PET_BAR_UPDATE")
            C_PetInfo.PetAssistMode()
            C_PetInfo.PetAssistMode()
            local before = J(active(1), active(2), active(3))
            PetPassiveMode()
            ctx.advance(0)
            return J(before, active(1), active(2), active(3), #got)
        end, toc), "returned [true|false|true|false|true|true|2]")
    end)
end

test("pet inventory: legacy pet lifetime and mode commands follow active state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ pet = { name="Old", canRename=true, canAbandon=true, actions = {
            {name="PET_MODE_AGGRESSIVE"}, {name="PET_MODE_DEFENSIVE"}, {name="PET_MODE_ASSIST"}, {name="PET_ACTION_WAIT"}
        } } })
        local function active(i) return (select(4, GetPetActionInfo(i))) end
        local before = J(PetCanBeDismissed(), PetCanBeRenamed(), PetCanBeAbandoned())
        PetRename("New")
        PetAggressiveMode()
        local one = active(1)
        PetDefensiveMode()
        local two = active(2)
        PetAssistMode()
        PetWait()
        local middle = J(UnitName("pet"), PetCanBeRenamed(), one, two, active(3), active(4))
        PetAbandon()
        return J(before, middle, UnitExists("pet"), PetCanBeDismissed())
    end, ERA), "returned [true|true|true|New|false|true|true|true|true|false|false]")
end)

test("pet inventory: move targeting, diet, action ids and map pins use separate state", function()
    T.eq(ok(9, function(ctx)
        local p = C_PetInfo
        local idle = J(p.IsPetOrderMoveToPending(), p.CanPetEatItem(9), p.GetPetUIModelSceneID())
        ctx.character({ pet = { name = "Rex", uiModelSceneID = 32, edibleItems = {[9]=true},
            actions = { [4] = { actionID=111, spellID=55, passive=true } } },
            location = {maps = {[4]={petTamers={{name="Tamer",areaPoiID=89,position={x=.1,y=.5}}}}}} })
        local got = watch("PET_ORDER_MOVE_TO_PENDING_CHANGED")
        PetMoveTo()
        PetMoveTo()
        local pending = p.IsPetOrderMoveToPending()
        PetFollow()
        ctx.advance(0)
        local pin = p.GetPetTamersForMap(4)[1]
        pin.position.x = 99
        return J(idle, pending, p.IsPetOrderMoveToPending(), table.concat(got, ";"), p.CanPetEatItem(9), p.CanPetEatItem(8),
            p.GetPetUIModelSceneID(), p.GetSpellForPetAction(111), p.GetSpellForPetAction(4), p.IsPetActionPassive(111),
            p.IsPetActionPassive(4), #p.GetPetTamersForMap(5), p.GetPetTamersForMap(4)[1].position:GetXY())
    end, FOREVER), "returned [false|false|0|true|false|PET_ORDER_MOVE_TO_PENDING_CHANGED|true;PET_ORDER_MOVE_TO_PENDING_CHANGED|false|true|false|32|55|nil|true|false|0|0.1|0.5]")
end)

test("pet inventory: numbered commands update only the selected pet, including a stable mirror", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ pet = { name="Active", petNumber=10, canRename=true, canAbandon=true } })
        ctx.state({ stable = { [1]={name="Active", petNumber=10}, [3]={name="Other", petNumber=20} } })
        local p, s = C_PetInfo, C_StableInfo
        p.PetAbandon(21)
        p.PetRename("Renamed", 20)
        local other = J(UnitName("pet"), s.GetStablePetInfo(3).name)
        p.PetRename("First")
        p.PetRename("Second")
        p.PetAbandon(20)
        local active = J(UnitName("pet"), s.GetStablePetInfo(1).name, s.GetStablePetInfo(3) == nil)
        p.PetAbandon()
        return J(other, active, UnitExists("pet"), s.GetStablePetInfo(1) == nil)
    end, FOREVER), "returned [Active|Renamed|First|First|true|false|true]")
end)

test("pet state: active unit and stable slots follow each client's food and info shapes", function()
    local function f(ctx)
        ctx.character({ pet = { name = "Paws", level = 42, icon = 99, spells = 2, familyName = "Cat", loyaltyName = "Best Friend",
            happiness = 3, damagePercentage = 125, loyaltyRate = 2, totalPoints = 50, usedPoints = 12, foodTypes = { "Meat", "Fish" } },
            target = { name = "Wild", battlePetType = 7 } })
        ctx.state({ stable = { [2] = { name = "Howl", level = 18, familyName = "Wolf", icon = 17, loyaltyName = "Faithful",
            foodTypes = { "Meat" }, callSpellID = 111 } } })
        local food, stored, active
        if C_StableInfo.GetStablePetInfo then
            local p = C_StableInfo.GetStablePetInfo(2)
            local items = C_PetInfo.GetPetFoodTypes()
            items[1], p.name = "bad", "bad"
            food = J(table.concat(C_PetInfo.GetPetFoodTypes(), ","), table.concat(C_StableInfo.GetStablePetFoodTypes(2), ","))
            stored = J(p.slotID, p.icon, C_StableInfo.GetStablePetInfo(2).name, p.level, p.familyName, p.loyaltyName)
            active = C_StableInfo.GetStablePetInfo(1).name
        else
            food = J(table.concat({ GetPetFoodTypes() }, ","), GetStablePetFoodTypes(2))
            stored = J(2, GetStablePetInfo(2))
            active = select(2, GetStablePetInfo(1))
        end
        local before = J(IsPetActive(), PetHasSpellbook(), GetPetIcon(), UnitBattlePetType("target"), active, food, stored,
            J((C_PetInfo.GetPetHappiness or GetPetHappiness)()), (C_PetInfo.GetPetLoyalty or GetPetLoyalty)(),
            J((C_PetInfo.GetPetTrainingPoints or GetPetTrainingPoints)()), GetCallPetSpellInfo(111))
        PetDismiss()
        return J(before, IsPetActive(), PetHasSpellbook(), UnitExists("pet"), (C_StableInfo.GetStablePetInfo or GetStablePetInfo)(99) == nil)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|true|99|7|Paws|Meat,Fish|Meat|2|17|Howl|18|Wolf|Faithful|3|125|2|Best Friend|50|12|2|Howl|false|false|false|true]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    local client = toc == ERA and "Era" or "Forever"
    test("journal collection: " .. client .. " filtered indices, unfiltered counts and pet identity", function()
        T.eq(ok(9, function(ctx)
            local j = C_PetJournal
            ctx.state({ petJournal = { pets = {
                { petID = "A", name = "Wolf", level = 2, speciesID = 7, creatureID = 40, itemID = 444, displayID = 19, maxXp = 55, link = "wolf" },
                { petID = "B", name = "Wolf", level = 9, speciesID = 7, creatureID = 40 },
                { name = "Fox", speciesID = 8, creatureID = 42, canBattle = false, link = "fox" },
            } } })
            j.SetPetSortParameter(LE_SORT_BY_LEVEL)
            local first = j.GetPetInfoByIndex(1)
            j.SetCustomName("A", "Scout")
            j.SetSearchFilter("scout")
            local _, guid = j.FindPetIDByName("Scout")
            local pet = j.GetPetInfoTableByPetID("A")
            pet.customName = "copy"
            local a = J(first, j.GetPetSortParameter(), guid, j.GetPetInfoByIndex(1), j.IsUsingDefaultFilters(),
                pet.petLevel, pet.maxXP, j.GetPetInfoTableByPetID("A").customName, #j.GetOwnedPetIDs(), j.GetNumCollectedInfo(7))
            j.SetDefaultFilters()
            local b = J(j.IsUsingDefaultFilters(), j.GetNumPetSources(), j.GetNumPetTypes(), j.GetNumPetsInJournal(40))
            j.SetSearchFilter("Fox")
            local species = j.GetPetInfoTableBySpeciesID and j.GetPetInfoTableBySpeciesID(8)
            return J(a, b, j.GetBattlePetLink("A"), j.GetNonBattlePetLinkByIndex(1), species and species.name, select(13, j.GetPetInfoByItemID(444)))
        end, toc), "returned [B|2|A|A|false|2|55|Scout|2|2|3|true|12|10|3|2|wolf|fox|" .. (toc == ERA and "nil" or "Fox") .. "|7]")
    end)
    test("journal collection: " .. client .. " slot swaps carry ability choices and respect locks", function()
        T.eq(ok(9, function(ctx)
            local j = C_PetJournal
            ctx.state({ petJournal = { pets = {
                { petID = "A", level = 7, speciesID = 7, abilities = {
                    { abilityID = 11, level = 1, icon = 888, name = "Rush", petType = 2 },
                    { abilityID = 12, level = 2 }, { abilityID = 13, level = 3 }, { abilityID = 14, level = 6 }, { abilityID = 15, level = 8 } } },
                { petID = "B", level = 3, speciesID = 8 }, { petID = "C", speciesID = 9, canBattle = false }
            }, team = { "A", "B" }, lockedSlots = { [3] = true } } })
            local ids, levels = {}, {}
            j.GetPetAbilityList(7, ids, levels)
            local list = j.GetPetAbilityListTable(7)
            list[1].level = 100
            local before = J(ids[4], levels[4], j.GetPetAbilityListTable(7)[1].level, j.GetPetAbilityInfo(11))
            j.SetAbility(1, 1, 14); j.SetAbility(1, 2, 15); j.SetAbility(1, 3, 11)
            j.SetPetLoadOutInfo(2, "A")
            j.SetPetLoadOutInfo(3, "A"); j.SetPetLoadOutInfo(1, "C")
            return J(before, j.GetPetLoadOutInfo(1), j.PetIsSlotted("B"), j.GetPetTeamAverageLevel(), select(5, j.GetPetLoadOutInfo(3)), j.GetPetLoadOutInfo(2))
        end, toc), "returned [14|6|1|Rush|888|2|B|true|5|true|A|14|0|0|false]")
    end)
    test("journal collection: " .. client .. " summoning, cursor, fanfares and removal guards", function()
        T.eq(ok(9, function(ctx)
            local j = C_PetJournal
            ctx.state({ petJournal = { pets = {
                { petID = "A", speciesID = 7, health = 0, maxHealth = 40, tradable = true, needsFanfare = true },
                { petID = "B", speciesID = 8, health = 30, maxHealth = 30, tradable = true, needsFanfare = true,
                    cooldown = { start = 2, duration = 5, enable = 1 } },
                { petID = "C", speciesID = 9, canRelease = true, tradable = true },
            }, team = { "C" }, randomFavoriteGUID = "Random" } })
            j.SetFavorite("B", 1)
            j.ClearFanfare("A")
            j.SummonRandomPet(true)
            j.DismissSummonedPet("A")
            local a = J(j.HasFavoritePets(), j.GetSummonedPetGUID(), j.GetNumPetsNeedingFanfare(), j.PetIsHurt("A"),
                select(2, j.GetPetSummonInfo("A")), j.GetPetCooldownByGUID("B"))
            j.ClearRecentFanfares()
            j.SetFavorite("B", 0)
            j.PickupPet("B")
            local b = J(j.HasFavoritePets(), j.PetNeedsFanfare("B"), GetCursorInfo())
            ClearCursor()
            j.PickupSummonRandomPet()
            j.ReleasePetByID("C"); j.CagePetByID("A"); j.CagePetByID("B")
            local c = J(j.GetSummonedPetGUID(), #j.GetOwnedPetIDs(), j.GetPetInfoByPetID("C"), ctx.state().petJournal.caged[1].petID, GetCursorInfo())
            ctx.state({ petJournal = { readOnly = true, pets = { { petID = "C", speciesID = 9, canRelease = true } } } })
            j.ReleasePetByID("C"); j.SetFavorite("C", 1)
            return J(a, b, c, j.IsJournalReadOnly(), j.PetIsFavorite("C"), #j.GetOwnedPetIDs())
        end, toc), "returned [true|B|1|true|1|2|5|1|false|false|battlepet|B|nil|2|9|B|battlepet|Random|true|false|1]")
    end)
    test("journal collection: " .. client .. " species displays and ability lookups survive filtering", function()
        T.eq(ok(9, function(ctx)
            local j = C_PetJournal
            ctx.state({ petJournal = { pets = { { petID = "A", speciesID = 7, isWild = true, displays = {
                { displayID = 77, probability = .3 }, { displayID = 78, probability = .7 } }, cardModelSceneID = 12, loadoutModelSceneID = 13 } } } })
            j.SetAllPetTypesChecked(false)
            j.SetHoveredBattlePet("A")
            j.SpellTargetBattlePet("A")
            local before = J(j.GetNumPets(), j.PetUsesRandomDisplay(7), j.GetNumDisplays(7), j.GetDisplayIDByIndex(7, 2),
                j.GetDisplayProbabilityByIndex(7, 2), j.GetDisplayIDByIndex(7, 3) == nil, ctx.state().petJournal.hovered)
            j.ClearHoveredBattlePet()
            return J(before, ctx.state().petJournal.hovered, ctx.state().petJournal.spellTarget, j.GetPetModelSceneInfoBySpeciesID(7))
        end, toc), "returned [0|true|2|78|0.7|true|A|nil|A|12|13]")
    end)
end

test("pet state: journal filters update indexed views but leave pet and species lookup intact", function()
    local function f(ctx)
        local j = C_PetJournal
        ctx.state({ petJournal = { pets = {
            { petID = "A", speciesID = 7, name = "Tiger", icon = 55, petType = 8, source = 1, customName = "Spot", level = 5, canBattle = true },
            { speciesID = 8, name = "Wolf", icon = 88, petType = 8, source = 2, canBattle = true },
            { petID = "B", speciesID = 9, name = "Cat", source = 2, petType = 7, level = 9, canBattle = false }
        }, team = { "A", "B" } } })
        local all = J(j.GetNumPets())
        j.SetFilterChecked(LE_PET_JOURNAL_FILTER_COLLECTED, false)
        local id, species, owned, _, _, _, _, name = j.GetPetInfoByIndex(1)
        local hidden = J(id, species, owned, name, j.GetPetInfoByIndex(2) == nil, j.GetPetInfoByPetID("A"), j.GetPetInfoBySpeciesID(7), j.GetPetTeamAverageLevel())
        j.SetDefaultFilters(); j.SetSearchFilter("sPo")
        local search = J(j.GetPetInfoByIndex(1), j.GetNumPets())
        j.ClearSearchFilter(); j.SetAllPetSourcesChecked(false); j.SetPetSourceChecked(2, true)
        local sources = J(j.GetNumPets())
        j.SetAllPetTypesChecked(false); j.SetPetTypeFilter(7, true)
        return J(all, hidden, search, sources, j.GetPetInfoByIndex(1), j.GetPetInfoBySpeciesID(91) == nil, j.GetNumPets())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [3|2|nil|8|false|Wolf|true|7|Tiger|7|A|1|1|2|1|B|true|1|1]")
    end
end)

test("pet turns: journal and battle share ability data and the old boolean battle flag blocks release", function()
    local function f(ctx)
        local j = C_PetJournal
        ctx.state({ petBattle = true, petBattleData = { abilities = { [7] = { name = "Roll", icon = 15, petType = 4 } } },
            petJournal = { pets = { { petID = "A", speciesID = 1, canRelease = true, petType = 2,
                abilities = { { abilityID = 9, name = "Wave" } } } } } })
        j.ReleasePetByID("A")
        local before = J(#j.GetOwnedPetIDs(), J(j.GetPetAbilityInfo(7)), select(7, C_PetBattles.GetAbilityInfoByID(9)) or "missing")
        ctx.state({ petBattle = false })
        j.ReleasePetByID("A")
        return J(before, #j.GetOwnedPetIDs())
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, toc), "returned [1|Roll|15|4|2|0]")
    end
end)

test("pet turns: ability definitions survive closing and per-slot cooldowns do not", function()
    local function f(ctx)
        local b = C_PetBattles
        ctx.state({ petBattleData = { abilities = { [88] = { name = "Bite", icon = 12, maxCooldown = 2, description = "Hit",
            numTurns = 1, petType = 3, noStrongWeakHints = false, procTurns = { [5] = 1 }, modifications = { [6] = -2 },
            effects = { { { damage = 7 } } } } }, states = { BURN = 6 }, effectNames = { "damage", "variance" }, modifiers = { [3] = { [4] = 1.5 } } },
            petBattle = { [1] = { active = 1, { xp = 5, maxXP = 50, abilities = { { id = 88, cooldown = 2 }, 88 } } },
                [0] = { [0] = { states = { [6] = 0 } } } } })
        ctx.state({ petJournal = { pets = { { speciesID = 3, abilities = { { abilityID = 71, name = "Rush" } } } } } })
        local env = { retain = true }
        b.GetAllStates(env)
        local first = J(J(b.GetAbilityInfo(1, 1, 2)), J(b.GetAbilityState(1, 1, 1)), J(b.GetAbilityState(1, 1, 2)),
            J(b.GetXP(1, 1)), env.BURN, env.retain, b.GetStateValue(0, 0, 6), J(b.GetAllEffectNames()),
            b.GetAttackModifier(3, 4), b.GetAbilityEffectInfo(88, 1, 1, "damage"), b.GetAbilityProcTurnIndex(88, 5), b.GetAbilityStateModification(88, 6))
        ctx.state({ petBattle = false })
        return J(first, b.GetAttackModifier(4, 3), select(2, b.GetAbilityInfoByID(71)), b.GetAbilityInfo(1, 1, 1) == nil, b.GetAbilityInfoByID(88), b.GetAbilityInfoByID(99) == nil)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, toc), "returned [88|Bite|12|2|Hit|1|3|false|false|2|0|true|0|0|5|50|6|true|0|damage|variance|1.5|7|1|-2|1|Rush|true|88|true]")
    end
end)

test("pet turns: action choice does not resolve a round or change the active pet", function()
    local function f(ctx)
        local b = C_PetBattles
        local team = { active = 1, { health = 10, abilities = { { id = 4, lockdown = 1 }, 5 } }, { health = 0 }, { health = 1 } }
        ctx.state({ petBattle = { [1] = team, [2] = { npc = true }, wild = true, state = 2, turnTime = 15, remaining = 9, skip = true } })
        b.UseAbility(1)
        local before = J(b.GetSelectedAction() == nil, b.CanPetSwapIn(1), b.CanPetSwapIn(2), b.CanPetSwapIn(3),
            b.IsPlayerNPC(2), b.IsWildBattle(), b.GetBattleState(), J(b.GetTurnTimeInfo()))
        b.UseAbility(2)
        local attack = J(b.GetSelectedAction())
        ctx.state({ petBattle = { [1] = team } })
        b.ChangePet(3)
        local swap = J(b.GetActivePet(1), b.GetSelectedAction())
        ctx.state({ petBattle = { trapAvailable = true, trapAbility = 90, wild = true } })
        b.UseTrap()
        local trap = J(b.GetPlayerTrapAbility(), (b.GetSelectedAction()))
        ctx.state({ petBattle = { skip = true } })
        b.SkipTurn()
        local skip = b.GetSelectedAction()
        b.ForfeitGame()
        return J(before, attack, swap, trap, skip, b.IsInBattle(), b.GetSelectedAction() == nil)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, toc), "returned [true|false|false|true|true|true|2|9|15|1|2|1|2|3|90|3|4|false|true]")
    end
end)

test("pet turns: duel requests and report targets stay local and never open a battle", function()
    local function f(ctx)
        local b = C_PetBattles
        local frame, requested = CreateFrame("Frame")
        frame:RegisterEvent("PET_BATTLE_PVP_DUEL_REQUESTED")
        frame:SetScript("OnEvent", function(_, _, name) requested = name end)
        b.StartPVPDuel("target", false)
        local sent = ctx.state().petBattleDuel
        b.AcceptPVPDuel()
        local first = J(sent.unit, sent.exactMatch, sent.accepted == true)
        b.CancelPVPDuel()
        local cleared = ctx.state().petBattleDuel == nil
        ctx.state({ petBattleDuel = { fullName = "Opponent" } })
        b.AcceptPVPDuel()
        local incoming = J(requested, ctx.state().petBattleDuel.accepted, b.IsInBattle())
        ctx.state({ petBattle = { [2] = { { customName = "Spot", speciesID = 3 } } } })
        b.SetPendingReportBattlePetTarget(1)
        local target = ctx.state().pendingPetReport
        b.SetPendingReportTargetFromUnit("target")
        return J(first, cleared, incoming, target.petIndex, target.speciesID, ctx.state().pendingPetReport.unit)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, toc), "returned [target|false|false|true|Opponent|true|false|1|3|target]")
    end
end)

test("pet turns: matchmaking waits for a proposal and never fabricates an opponent", function()
    local function f(ctx)
        local b = C_PetBattles
        b.StartPVPMatchmaking()
        local queued = J(b.GetPVPMatchmakingInfo(), b.CanAcceptQueuedPVPMatch())
        b.StopPVPMatchmaking()
        local stopped = b.GetPVPMatchmakingInfo() == nil
        ctx.state({ petBattleQueue = { status = "proposal", estimatedTime = 25, queuedTime = 9 } })
        local proposal = J(b.CanAcceptQueuedPVPMatch(), b.GetPVPMatchmakingInfo())
        b.AcceptQueuedPVPMatch()
        return J(queued, stopped, proposal, b.CanAcceptQueuedPVPMatch(), b.IsInBattle())
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, toc), "returned [queued|false|true|true|proposal|25|9|false|false]")
    end
end)

test("pet state: battle teams, pad auras and closing keep owners separate", function()
    local function f(ctx)
        local b = C_PetBattles
        ctx.state({ petBattle = { [1] = { { name = "Cat", customName = "Spot", icon = 25, displayID = 91, level = 3, quality = 2,
            health = 41, maxHealth = 50, power = 9, speed = 7, petType = 8, auras = { { auraID = 21, instanceID = 8, turnsRemaining = 2,
            isBuff = false, casterOwner = 2, casterIndex = 1 } } } }, [2] = { { health = 0 }, { health = 14 } },
            [0] = { [0] = { auras = { { auraID = 85 } } } } } })
        local first = J(b.IsInBattle(), b.GetNumPets(1), b.GetNumPets(2), J(b.GetName(1, 1)), b.GetIcon(1, 1), b.GetDisplayID(1, 1),
            b.GetLevel(1, 1), b.GetBreedQuality(1, 1), b.GetHealth(1, 1), b.GetMaxHealth(1, 1), b.GetPower(1, 1), b.GetSpeed(1, 1),
            b.GetPetType(1, 1), b.GetHealth(2, 1), b.GetHealth(1, 2) == nil, b.GetNumAuras(1, 1), b.GetAuraInfo(0, 0, 1), b.GetAuraInfo(1, 1, 1))
        ctx.state({ petBattle = false })
        return J(first, b.IsInBattle(), b.GetNumPets(1), b.GetNumAuras(1, 1), b.GetAuraInfo(1, 1, 1) == nil)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|1|2|Spot|Cat|25|91|3|2|41|50|9|7|8|0|true|1|85|21|8|2|false|2|1|false|0|0|true]")
    end
end)

test("bar-capi: gossip, friends and the flags answer from the state the test sets", function()
    T.eq(withState(9, function(ctx, st)
        local idle = J(C_GossipInfo.GetNumActiveQuests(), #C_GossipInfo.GetOptions(), C_FriendList.GetNumFriends(), C_FriendList.IsFriend("Player-1"), C_PvP.IsWarModeDesired(),
            C_PetBattles.IsInBattle(), C_ChallengeMode.IsChallengeModeActive())
        local ev = st.capi.set({ gossip = { options = { { gossipOptionID = 7, name = "Train" } }, activeQuests = { { questID = 1 } },
            availableQuests = { { questID = 2 }, { questID = 3 } } }, friends = { { guid = "Player-1", name = "Ann" } }, warMode = true, petBattle = true, challengeMode = true })
        C_GossipInfo.SelectOption(7, "x", true); C_GossipInfo.SelectAvailableQuest(3)
        local list = C_GossipInfo.GetOptions(); list[1].name = "changed"
        return idle .. "#" .. J(C_GossipInfo.GetNumActiveQuests(), C_GossipInfo.GetNumAvailableQuests(), C_GossipInfo.GetOptions()[1].name, C_FriendList.GetNumFriends(),
            C_FriendList.IsFriend("Player-1"), C_FriendList.IsFriend("Player-2"), C_PvP.IsWarModeDesired(), C_PetBattles.IsInBattle(), C_ChallengeMode.IsChallengeModeActive(),
            ctx.character().gossip.selected.id, ctx.character().gossip.selected.available, #ev)
    end, FOREVER), "returned [0|0|0|false|false|false|false#1|2|Train|1|true|false|true|true|true|7|3|5]")
end)

test("bar-capi: st.capi.set rejects an unknown area and changes nothing", function()
    T.eq(withState(9, function(ctx, st)
        local ok1, err = pcall(st.capi.set, { warMode = true, nope = 1 })
        return J(ok1, tostring(err):match("unknown area nope") ~= nil, C_PvP.IsWarModeDesired())
    end, FOREVER), "returned [false|true|false]")
end)

test("bar-capi: seasons, strings, coin text, school names and spell links compute from census data", function()
    T.eq(withState(9, function(ctx, st)
        local f = C_StringUtil.CreateSecondsFormatter()
        f:SetDesiredUnitCount(1)
        local f2 = C_StringUtil.CreateSecondsFormatter()
        return J(C_Seasons.HasActiveSeason(), C_StringUtil.TruncateWhenZero(0.9), C_StringUtil.TruncateWhenZero(12.9), C_StringUtil.WrapString("", "<", ">"),
            C_StringUtil.WrapString("a", "<", ">"), C_StringUtil.WrapString("a"), f2:Format(93), f2:Format(3700), f:Format(3700), f2:Format(0), f:GetDesiredUnitCount(),
            C_Spell.GetSchoolString(2), C_Spell.GetSchoolString(3), C_Spell.GetSchoolString(64),
            (C_CurrencyInfo.GetCoinTextureString(5):gsub("|T.-|t", "T")), (C_CurrencyInfo.GetCoinTextureString(10203):gsub("|T.-|t", "T")), (C_CurrencyInfo.GetCoinTextureString(0):gsub("|T.-|t", "T")))
    end, ERA), "returned [false||12||<a>|a|1m 33s|1h 1m|1h|0s|1|Holy|nil|Arcane|5T|1T 2T 3T|0T]")
end)

test("bar-capi: spell links and identifiers come from the harvested spells", function()
    T.eq(ok(9, function()
        return J(C_Spell.GetSpellLink(1), C_Spell.GetSpellLink("Charge"), C_Spell.GetSpellIDForSpellIdentifier("Blizzard"), C_Spell.GetSpellIDForSpellIdentifier(10),
            C_Spell.GetSpellIDForSpellIdentifier("|cff71d5ff|Hspell:100:0|h[Charge]|h|r"), C_Spell.GetSpellIDForSpellIdentifier("No Such Spell"),
            C_Spell.IsSpellDataCached(100), C_Spell.IsSpellDataCached(99999999), (C_Spell.GetSpellLink(99999999)))
    end, ERA), "returned [|cff71d5ff|Hspell:1:0|h[Word of Recall (OLD)]|h|r||cff71d5ff|Hspell:100:0|h[Charge]|h|r|10|10|100|nil|true|false|nil]")
end)

-- === end of feat/bar-capi ===

-- === feat/bar-capi (state): ctx.state and the C_* functions that keep a list, a flag or the character's slots ===
test("bar-capi state: ctx.state needs level 9, rejects a bad area, returns the state and survives ctx.reload", function()
    local d8, s8 = at(8, function(ctx) ctx.state({ warMode = true }) end, FOREVER)
    T.ok(not s8.ok and tostring(s8.detail):find("needs offline level 9"), tostring(s8.detail))
    T.eq(ok(9, function(ctx)
        local bad = select(2, pcall(ctx.state, { nope = 1 }))
        local badType = select(2, pcall(ctx.state, 5))
        ctx.state({ warMode = true, flags = { houseEditor = true } })
        ctx.reload()
        return J(tostring(bad):match("unknown area nope") ~= nil, tostring(badType):match("a table") ~= nil, C_PvP.IsWarModeDesired(), C_HouseEditor.IsHouseEditorActive(), ctx.state().warMode)
    end, FOREVER), "returned [true|true|true|true|true]")
end)

test("bar-capi state: ctx.state fires the events of an area at the addon's frames", function()
    T.eq(ok(9, function(ctx)
        local got = watch("MOUNT_JOURNAL_USABILITY_CHANGED", "NEW_MOUNT_ADDED", "FRIENDLIST_UPDATE")
        ctx.state({ mounts = { { mountID = 1, name = "Horse", spellID = 458 } }, friends = { { guid = "Player-1" } } })
        return table.concat(got, ",")
    end, FOREVER), "returned [FRIENDLIST_UPDATE,NEW_MOUNT_ADDED]")
end)

test("bag state: slot flags are independent and search updates both bag views without deleting items", function()
    local function f(ctx)
        local c = C_Container
        local got = watch("BAG_SLOT_FLAGS_UPDATED", "INVENTORY_SEARCH_UPDATE")
        ctx.character({ bags = { [0] = { size = 2, slots = { { id = 118, name = "Red Potion" } } },
            [1] = { name = "Pack", size = 4, slots = { { id = 2589, name = "Cloth" } } }, [-1] = { size = 20 } } })
        c.SetBagSlotFlag(1, 2, true)
        c.SetBagSlotFlag(1, 4, true)
        c.SetBagSlotFlag(1, 2, false)
        c.SetInsertItemsLeftToRight(true)
        c.SetItemSearch("POT")
        local flags = J(c.GetBagSlotFlag(1, 2), c.GetBagSlotFlag(1, 4), c.GetBagSlotFlag(2, 4), c.GetInsertItemsLeftToRight())
        local before = J(c.GetContainerItemInfo(0, 1).isFiltered, c.GetContainerItemInfo(1, 1).isFiltered, #got)
        c.SetItemSearch("")
        return J(flags, before, c.GetContainerItemInfo(1, 1).isFiltered, c.CalculateTotalNumberOfFreeBagSlots(), c.GetBagName(1), #got)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [false|true|false|true|false|true|4|false|4|Pack|5]")
    end
end)

test("bag state: Forever bag settings persist independently", function()
    T.eq(ok(9, function()
        local c = C_Container
        c.SetBackpackAutosortDisabled(true)
        c.SetBankAutosortDisabled(true)
        c.SetBackpackSellJunkDisabled(true)
        c.SetSortBagsRightToLeft(true)
        c.SetBankAutosortDisabled(false)
        return J(c.GetBackpackAutosortDisabled(), c.GetBankAutosortDisabled(), c.GetBackpackSellJunkDisabled(), c.GetSortBagsRightToLeft())
    end, FOREVER), "returned [true|false|true|true]")
end)

test("bag state: split stacks conserve items on placement, cancellation and deletion", function()
    local function f(ctx)
        local c = C_Container
        ctx.character({ bags = { [0] = { size = 4, slots = { { id = 2589, count = 10, quality = 3, bound = true } } } } })
        c.SplitContainerItem(0, 1, 0)
        c.SplitContainerItem(0, 1, 11)
        local rejected = not CursorHasItem()
        c.SplitContainerItem(0, 1, 2)
        local held = CursorHasItem()
        ClearCursor()
        local a = c.GetContainerItemInfo(0, 1).stackCount
        c.SplitContainerItem(0, 1, 3)
        c.PickupContainerItem(0, 2)
        local b = c.GetContainerItemInfo(0, 2)
        c.SplitContainerItem(0, 1, 2)
        PutItemInBackpack()
        c.SplitContainerItem(0, 1, 1)
        DeleteCursorItem()
        return J(rejected, held, a, b.stackCount, b.quality, b.isBound, c.GetContainerItemInfo(0, 3).stackCount,
            c.GetContainerItemInfo(0, 1).stackCount, C_Item.GetItemCount(2589), CursorHasItem())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|true|10|3|3|true|2|4|9|false]")
    end
end)

test("cursor location: bag and gear pickups identify the held instance without consuming it", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 3, slots = { { id = 2589, count = 4 }, { id = 2589 } } } },
                equipment = { [5] = { id = 10001 } } })
            local get = C_Cursor.GetCursorItem
            assert(select("#", get()) == 0, "empty cursor")
            local original = ItemLocation:CreateFromBagAndSlot(0, 1)
            local guid = C_Item.GetItemGUID(original)
            C_Container.PickupContainerItem(0, 1)
            local loc = get()
            assert(loc and loc:IsEqualTo(original) and C_Item.IsLocked(loc), "bag source")
            loc:SetBagAndSlot(0, 2)
            assert(C_Item.GetItemGUID(get()) == guid, "mutating a result changed the cursor")
            C_Container.PickupContainerItem(0, 3)
            assert(select("#", get()) == 0 and C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(0, 3)) == guid)
            C_Container.SplitContainerItem(0, 3, 2)
            assert(C_Item.GetItemGUID(get()) == guid and C_Item.GetStackCount(get()) == 4, "split source")
            ClearCursor()
            assert(select("#", get()) == 0)
            PickupInventoryItem(5)
            ctx.character({ bags = {} })
            local gear = get()
            assert(gear and gear:GetEquipmentSlot() == 5 and C_Item.GetItemID(gear) == 10001, "gear source")
            ctx.character({ equipment = { [5] = { id = 10001 } } })
            assert(not CursorHasItem(), "stale gear pickup")
            return select("#", get())
        end, client), "returned [0]")
    end
end)

test("cursor location: no invented slot for an ID, a spell or a stale source", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local function seed() ctx.character({ bags = { [0] = { slots = { { id = 2589 } } } } }) end
            seed()
            local get = C_Cursor.GetCursorItem
            C_Item.PickupItem(2589)
            assert(CursorHasItem() and select("#", get()) == 0)
            ClearCursor()
            ctx.character({ cursor = { type = "spell", id = 123 } })
            assert(GetCursorInfo() == "spell" and select("#", get()) == 0)
            ClearCursor()
            C_Container.PickupContainerItem(0, 1)
            local guid = C_Item.GetItemGUID(get())
            seed()
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            local fresh = C_Item.GetItemGUID(loc)
            assert(guid and guid ~= fresh and not CursorHasItem() and select("#", get()) == 0)
            DeleteCursorItem()
            ctx.advance(0)
            assert(C_Item.GetItemGUID(loc) == fresh, "stale cursor deleted replacement")
            return select("#", get())
        end, client), "returned [0]")
    end
end)

test("item identity: GUIDs follow moves and splits and expire on deletion or replacement", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c, b = C_Item, C_Container
            ctx.character({ bags = { [0] = { slots = { { id = 2589, count = 4 } } }, [1] = { slots = {} } } })
            local a, dest = ItemLocation:CreateFromBagAndSlot(0, 1), ItemLocation:CreateFromBagAndSlot(1, 2)
            local before = ctx.character().bags[0].slots[1]
            local guid = c.GetItemGUID(a)
            for k in pairs(ctx.character().bags[0].slots[1]) do assert(before[k] ~= nil, "private key leaked") end
            b.PickupContainerItem(0, 1)
            b.PickupContainerItem(1, 2)
            assert(c.GetItemGUID(a) == nil and c.GetItemGUID(dest) == guid)
            c.LockItemByGUID(guid)
            assert(c.IsLocked(dest))
            c.UnlockItemByGUID(guid)
            b.SplitContainerItem(1, 2, 1)
            b.PickupContainerItem(0, 1)
            local part = c.GetItemGUID(a)
            assert(part and guid ~= part and c.GetItemGUID(dest) == guid and c.GetStackCount(dest) == 3)
            b.PickupContainerItem(0, 1)
            DeleteCursorItem()
            ctx.advance(0)
            assert(not c.GetItemGUID(a))
            b.PickupContainerItem(1, 2)
            PutItemInBackpack()
            assert(c.GetItemGUID(a) == guid)
            if c.GetItemLocation then
                assert(c.GetItemLocation(guid):IsEqualTo(a) and not c.GetItemLocation(part))
                assert(c.GetItemLinkByGUID(guid) == c.GetItemLink(a) and c.GetItemIDByGUID(guid) == 2589)
            end
            ctx.character({ bags = { [0] = { slots = { { id = 2589, count = 3 } } } } })
            c.LockItemByGUID(guid)
            local fresh = c.GetItemGUID(a)
            if c.GetItemLocation then assert(not c.GetItemLocation(guid) and not c.GetItemIDByGUID(guid)) end
            return J(fresh ~= guid, fresh ~= part, c.IsLocked(a))
        end, client), "returned [true|true|false]")
    end
end)

test("item identity: a gear swap keeps both GUIDs through reload and separates a character switch", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { slots = { { id = 991001, equipLoc = "INVTYPE_CHEST" } } } },
                equipment = { [5] = { id = 991002, equipLoc = "INVTYPE_CHEST" } } })
            local bag = ItemLocation:CreateFromBagAndSlot(0, 1)
            local worn = ItemLocation:CreateFromEquipmentSlot(5)
            local first, second = C_Item.GetItemGUID(bag), C_Item.GetItemGUID(worn)
            C_Item.EquipItemByName(991001, 5)
            assert(C_Item.GetItemGUID(worn) == first and C_Item.GetItemGUID(bag) == second)
            ctx.reload()
            assert(C_Item.GetItemGUID(bag) == second and C_Item.GetItemGUID(worn) == first)
            assert(C_Item.GetItemID(bag) == 991002 and C_Item.GetItemID(worn) == 991001)
            if C_Item.GetItemLocation then
                assert(C_Item.GetItemLocation(first):IsEqualTo(worn) and C_Item.GetItemLocation(second):IsEqualTo(bag))
                assert(Item:CreateFromItemGUID(first):GetItemID() == 991001)
            end
            ctx.reload({ character = { name = "Other", realm = "Realm" } })
            local here = C_Item.GetItemGUID(bag)
            C_Item.LockItemByGUID(first)
            return J(here ~= first and here ~= second, C_Item.IsLocked(bag))
        end, client), "returned [true|false]")
    end
end)

test("item identity: bank container and worn slots do not share an identity", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [-1] = { slots = { 2589 } } }, equipment = { [1] = 2589 } })
            local bank, worn = ItemLocation:CreateFromBagAndSlot(-1, 1), ItemLocation:CreateFromEquipmentSlot(1)
            local a, b = C_Item.GetItemGUID(bank), C_Item.GetItemGUID(worn)
            assert(a and b and a ~= b)
            C_Item.LockItemByGUID(a)
            return J(C_Item.IsLocked(bank), C_Item.IsLocked(worn))
        end, client), "returned [true|false]")
    end
end)

test("item identity: an equipped empty bag retains its GUID when placed in the backpack", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [1] = { size = 6, item = { id = 4496, name = "Bag" }, slots = {} } } })
            local slot, first = ItemLocation:CreateFromEquipmentSlot(20), ItemLocation:CreateFromBagAndSlot(0, 1)
            local guid = C_Item.GetItemGUID(slot)
            assert(guid and C_Item.GetItemID(slot) == 4496)
            C_Item.LockItemByGUID(guid)
            assert(C_Item.IsLocked(slot))
            C_Item.UnlockItemByGUID(guid)
            PickupInventoryItem(20)
            PutItemInBackpack()
            return J(C_Item.GetItemGUID(first) == guid, C_Item.GetItemID(first), C_Item.GetItemGUID(slot))
        end, client), "returned [true|4496|nil]")
    end
end)

test("bag state: item locks work by slot and GUID, empty slots cannot be locked", function()
    local function f(ctx)
        ctx.character({ bags = { [0] = { slots = { 2589 } } } })
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local guid = C_Item.GetItemGUID(loc)
        C_Item.LockItem(loc)
        C_Container.PickupContainerItem(0, 1)
        local a = J(C_Item.IsLocked(loc), C_Container.GetContainerItemInfo(0, 1).isLocked, CursorHasItem())
        C_Item.UnlockItemByGUID(guid)
        local b = C_Item.IsLocked(loc)
        C_Item.LockItemByGUID(guid)
        local c = C_Item.IsLocked(loc)
        C_Item.UnlockItem(loc)
        local d = C_Item.IsLocked(loc)
        local e = C_Item.GetItemLocation and C_Item.GetItemLocation(guid):IsEqualTo(loc)
        ctx.character({ bags = {} })
        C_Item.LockItemByGUID(guid)
        return J(a, b, c, d, C_Item.IsLocked(loc), e, C_Item.IsItemGUIDInInventory and C_Item.IsItemGUIDInInventory(guid))
    end
    T.eq(ok(9, f, ERA), "returned [true|true|false|false|true|false|false|nil|nil]")
    T.eq(ok(9, f, FOREVER), "returned [true|true|false|false|true|false|false|true|false]")
end)

test("bag state: gem IDs skip empty sockets and never read the suffix", function()
    local function f()
        local item = "item:123:51:456::789:0:999:1"
        return J(C_Item.GetItemGemID(item, 1), C_Item.GetItemGemID(item, 2), C_Item.GetItemGemID(item, 3), (C_Item.GetItemGemID(item, 5)))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [456|nil|789|nil]") end
end)

test("bar-capi state: picking up and using a bag item locks it, fills the cursor and records the use; the events come next frame", function()
    -- Measured (CTProbe v20, Era 1.15.9 and Forever 1.60.1, gap I10): CURSOR_CHANGED(false, 1, 0, 0), then ITEM_LOCK_CHANGED and ITEM_LOCKED of the slot.
    T.eq(ok(9, function(ctx)
        local got = watch("ITEM_LOCK_CHANGED", "ITEM_LOCKED", "CURSOR_CHANGED")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 3, bound = true } } } } })
        local loc = { GetBagAndSlot = function() return 0, 1 end, IsBagAndSlot = function() return true end }
        local empty = { GetBagAndSlot = function() return 0, 2 end, IsBagAndSlot = function() return true end }
        local before = J(C_Item.DoesItemExist(loc), C_Item.DoesItemExist(empty), C_Item.IsLocked(loc), C_Item.IsBound(loc), C_Item.IsCurrentItem(2589), #got)
        C_Container.PickupContainerItem(0, 2) -- an empty slot with an empty cursor changes nothing
        C_Container.PickupContainerItem(0, 1)
        local mid = J(C_Item.IsLocked(loc), C_Item.IsCurrentItem(2589), ctx.character().cursor.id, #got)
        ctx.advance(0)
        C_Container.UseContainerItem(0, 1)
        return before .. "#" .. mid .. "#" .. J(table.concat(got, ","), #ctx.state().used, ctx.state().used[1].id, C_Container.ContainerIDToInventoryID(1), C_Container.ContainerIDToInventoryID(4))
    end), "returned [true|false|false|true|false|0#true|true|2589|0#CURSOR_CHANGED|false|1|0|0,ITEM_LOCK_CHANGED|0|1,ITEM_LOCKED|0|1|1|2589|20|23]")
end)

-- gap I10, issue #462: the put-down order follows target slot on both Era and Forever (empty slot: cursor first; same slot: cursor last).
test("bar-capi state: putting a bag item down moves it, clears the lock and the cursor, and fires the measured target-slot order", function()
    local function run(client, target)
        return ok(9, function(ctx)
            local got = watch("ITEM_LOCK_CHANGED", "ITEM_LOCKED", "ITEM_UNLOCKED", "CURSOR_CHANGED")
            ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 3 } } } } })
            local loc = { GetBagAndSlot = function() return 0, target end, IsBagAndSlot = function() return true end }
            C_Container.PickupContainerItem(0, 1)
            ctx.advance(0)
            for i = #got, 1, -1 do got[i] = nil end
            C_Container.PickupContainerItem(0, target)
            local mid = J(C_Item.IsLocked(loc), ctx.character().cursor, C_Item.DoesItemExist(loc), ctx.character().bags[0].slots[1] ~= nil)
            ctx.advance(0)
            return mid .. "#" .. table.concat(got, ",")
        end, client)
    end
    T.eq(run(FOREVER, 2), "returned [false|nil|true|false#CURSOR_CHANGED|true|0|1|0,ITEM_LOCK_CHANGED|0|2,ITEM_UNLOCKED|0|2]")
    T.eq(run(ERA, 2), "returned [false|nil|true|false#CURSOR_CHANGED|true|0|1|0,ITEM_LOCK_CHANGED|0|2,ITEM_UNLOCKED|0|2]")
    T.eq(run(ERA, 1), "returned [false|nil|true|true#ITEM_LOCK_CHANGED|0|1,ITEM_UNLOCKED|0|1,CURSOR_CHANGED|true|0|1|0]")
    T.eq(run(FOREVER, 1), "returned [false|nil|true|true#ITEM_LOCK_CHANGED|0|1,ITEM_UNLOCKED|0|1,CURSOR_CHANGED|true|0|1|0]")
end)

test("bar-capi state: a put-down keeps count and link of a cursor item from elsewhere, refuses a slot the bag lacks, and a full other slot keeps the old pick-up", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { size = 4, slots = { [1] = { id = 2589, count = 3 }, [2] = { id = 2592, count = 5 } } } },
            cursor = { type = "item", id = 2589, count = 7, link = "item:2589:x" } })
        C_Container.PickupContainerItem(0, 99) -- outside the 4 slots
        local a = J(ctx.character().bags[0].slots[99] ~= nil, ctx.character().cursor ~= nil)
        C_Container.PickupContainerItem(0, 3)
        local s = ctx.character().bags[0].slots[3]
        local b = J(s and s.count, s and s.link, ctx.character().cursor)
        C_Container.PickupContainerItem(0, 1)
        C_Container.PickupContainerItem(0, 2) -- a full other slot: swap is unmeasured, the pick-up replaces the cursor
        return a .. "#" .. b .. "#" .. J(ctx.character().cursor.id, C_Item.IsLocked({ GetBagAndSlot = function() return 0, 2 end, IsBagAndSlot = function() return true end }))
    end), "returned [false|true#7|item:2589:x|nil#2592|true]")
end)

test("bag transfers preserve stacks and deliver both updates after the move", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 2, slots = { { id = 2589, count = 7, link = "item:2589:x", bound = true } } },
                [1] = { size = 2, slots = { 118 } } } })
            C_Container.PickupContainerItem(0, 1)
            ctx.advance(0)
            local seen, listener = {}, CreateFrame("Frame")
            listener:RegisterEvent("BAG_UPDATE")
            listener:SetScript("OnEvent", function(_, _, bag)
                local info = C_Container.GetContainerItemInfo(1, 2)
                seen[#seen + 1] = J(bag, C_Container.GetContainerItemID(0, 1), info and info.stackCount, CursorHasItem())
            end)
            local delayed = watch("BAG_UPDATE_DELAYED")
            PutItemInBag(20)
            ctx.advance(0)
            local item = ctx.character().bags[1].slots[2]
            local moved = J(item.link, item.bound, #delayed)
            listener:UnregisterAllEvents()
            C_Container.PickupContainerItem(1, 2)
            PutItemInBackpack()
            local bags = ctx.character().bags
            return table.concat(seen, ",") .. "#" .. moved .. "#" .. J(bags[1].slots[2], bags[0].slots[1].count)
        end, client), "returned [0|nil|7|false,1|nil|7|false#item:2589:x|true|1#nil|7]")
    end
end)

test("bag transfers reject stale sources or full destinations and update the same bag once", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 2, slots = { 2589 } }, [1] = { size = 1, slots = { 118 } } } })
            C_Container.PickupContainerItem(0, 1)
            ctx.advance(0)
            local got = watch("BAG_UPDATE", "BAG_UPDATE_DELAYED")
            PutItemInBag(20)
            local full = CursorHasItem()
            PutItemInBackpack()
            ctx.advance(0)
            local moved = ctx.character().bags[0].slots[1] == nil
            ctx.character({ cursor = { type = "item", id = 2592, from = { bag = 1, slot = 1 } } })
            PutItemInBackpack()
            ctx.advance(0)
            return J(full, moved, CursorHasItem(), C_Container.GetContainerItemID(1, 1)) .. "#" .. table.concat(got, ",")
        end, client), "returned [true|true|true|118#BAG_UPDATE|0,BAG_UPDATE_DELAYED]")
    end
end)

test("bag transfers never move a replacement item or invent a destination", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [1] = { slots = { 118 } } },
                cursor = { type = "item", id = 2589, from = { bag = 1, slot = 1 } } })
            C_Container.PickupContainerItem(0, 1)
            DeleteCursorItem()
            local stale = J(CursorHasItem(), C_Container.GetContainerItemID(1, 1))
            ctx.character({ cursor = { type = "item", id = 2592, count = 4, link = "item:2592:x" } })
            PutItemInBag("bad")
            local held = CursorHasItem()
            PutItemInBackpack()
            local item = ctx.character().bags[0].slots[1]
            return stale .. "#" .. J(held, item.count, item.link)
        end, client), "returned [true|118#true|4|item:2592:x]")
    end
end)

test("bag transfers invalidate a delayed deletion when the cursor changes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { slots = { 118, 2589 } } } })
            C_Container.PickupContainerItem(0, 1)
            DeleteCursorItem()
            ClearCursor()
            C_Container.PickupContainerItem(0, 2)
            ctx.settle()
            return J(C_Container.GetContainerItemID(0, 1), CursorHasItem(), ctx.character().cursor and ctx.character().cursor.id)
        end, client, { delayedServer = true }), "returned [118|true|2589]")
    end
end)

test("bar-capi state: ClearCursor after a pick-up unlocks the source slot", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589 } } } } })
        local loc = { GetBagAndSlot = function() return 0, 1 end, IsBagAndSlot = function() return true end }
        C_Container.PickupContainerItem(0, 1)
        local a = C_Item.IsLocked(loc)
        ClearCursor()
        return J(a, C_Item.IsLocked(loc), ctx.character().cursor, C_Item.DoesItemExist(loc))
    end), "returned [true|false|nil|true]")
end)

test("level 9 character: a tooltip that is not a list of lines is refused with a message that says what it takes", function()
    T.eq(ok(9, function(ctx)
        local _, item = pcall(ctx.character, { equipment = { [16] = { id = 2589, tooltip = "Binds when picked up" } } })
        local _, aura = pcall(ctx.character, { auras = { player = { { name = "Fort", tooltip = 5 } } } })
        return item, aura
    end), "returned [ctx.character: equipment: an item's tooltip is a list of lines: text or { left =, right =, color = }, ctx.character: auras: an aura's tooltip is a list of lines: text or { left =, right =, color = }]")
end)

test("bar-capi state: C_Item.PickupItem fills the cursor, GetItemGem reads the link and the item data", function()
    T.eq(ok(9, function(ctx)
        local got = watch("CURSOR_CHANGED")
        C_Item.PickupItem(12640)
        local link = "|cffa335ee|Hitem:12784:0:12640:0:0:0:0:0:60|h[x]|h|r"
        local r = J(C_Item.IsCurrentItem(12640), C_Item.IsCurrentItem(12784), (C_Item.GetItemGem(link, 1)), C_Item.GetItemGem(link, 2))
        C_Item.PickupItem(12784) -- the cursor already holds an item: the old cursor type is 1
        ctx.advance(0)
        return r .. "#" .. table.concat(got, ",")
    end), "returned [true|false|Lionheart Helm|nil#CURSOR_CHANGED|false|1|0|0,CURSOR_CHANGED|false|1|1|0]")
end)

test("level 9 action slot queries follow bag changes, equipment, macro text and usable flags", function()
    local function run(ctx)
        local bar = C_ActionBar
        local before = J(select("#", bar.GetActionText(4)), bar.GetActionUseCount(4), bar.IsItemAction(4), bar.IsUsableAction(4))
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 4 } } } }, equipment = { [16] = 5001 },
            actionbars = { [1] = { type = "spell", id = 133, count = 2, usable = false, noMana = true },
                [2] = { type = "item", id = 118 }, [3] = { type = "item", id = 5001 }, [4] = { type = "macro", id = 1, text = "Jump" } } })
        local mid = J(bar.GetActionText(4), bar.GetActionUseCount(1), bar.GetActionUseCount(2), bar.IsItemAction(2),
            bar.IsEquippedAction(2), bar.IsEquippedAction(3), bar.IsUsableAction(1))
        ctx.character({ bags = false, equipment = false })
        return J(before, mid, bar.GetActionUseCount(2), bar.IsEquippedAction(3))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [0|0|false|false|false|Jump|2|4|true|false|true|false|true|0|false]")
    end
end)

test("level 9 action slot queries find spell and assisted buttons after bar replacement", function()
    local function run(ctx)
        local bar = C_ActionBar
        ctx.character({ actionbars = { [8] = { type = "spell", id = 133, assisted = true }, [2] = { type = "spell", id = 133 },
            [3] = { type = "item", id = 133 }, [6] = { type = "spell", id = 116, assisted = true } } })
        local result = J(bar.GetSpell(2), table.concat(bar.FindSpellActionButtons(133) or {}, ","),
            bar.HasAssistedCombatActionButtons(), table.concat(bar.FindAssistedCombatActionButtons() or {}, ","))
        ctx.character({ actionbars = { [2] = { type = "spell", id = 116 } } })
        return J(result, bar.GetSpell(2), bar.HasAssistedCombatActionButtons(),
            select("#", bar.FindSpellActionButtons(133)), select("#", bar.FindAssistedCombatActionButtons()))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [133|2,8|true|6,8|116|false|0|0]")
    end
end)

test("level 9 action slot queries resolve an item's recorded spell rather than its item ID", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ actionbars = { [3] = { type = "item", id = 5001 } } })
        return C_ActionBar.GetSpell(3)
    end, ERA, W.REC), "returned [1001]")
end)

test("bar-capi state: the action bar functions answer from the slots of the character", function()
    T.eq(ok(9, function(ctx)
        local empty = C_ActionBar.GetActionCooldown(1) -- gap S1: an empty slot answers a table, not enabled and not active (measured)
        local idle = J(C_ActionBar.HasAction(1), C_ActionBar.GetActionTexture(1), empty.isEnabled, C_ActionBar.GetActionCharges(1), (C_ActionBar.IsActionInRange(1)))
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 12 } } } }, actionbars = { [1] = { type = "spell", id = 78, charges = 2, maxCharges = 3, inRange = false, assisted = true },
            [2] = { type = "item", id = 118 }, [3] = { type = "macro", id = 1, lossOfControl = { startTime = 5, duration = 3, displayText = "Stun", displayType = 2 } } } })
        local range1 = C_ActionBar.IsActionInRange(1)
        C_ActionBar.EnableActionRangeCheck(1, true)
        local ch = C_ActionBar.GetActionCharges(1)
        local cd = C_ActionBar.GetActionCooldown(2)
        local loc = C_ActionBar.GetActionLossOfControlCooldownInfo(3)
        local out = J(C_ActionBar.HasAction(1), C_ActionBar.HasAction(9), range1, C_ActionBar.IsActionInRange(1), ch.currentCharges, ch.maxCharges, cd.duration, cd.isEnabled,
            C_ActionBar.IsAssistedCombatAction(1), C_ActionBar.IsAssistedCombatAction(2), C_ActionBar.GetActionDisplayCount(2, 9, "*"), C_ActionBar.GetActionDisplayCount(2, 99, "*"),
            C_ActionBar.GetActionDisplayCount(1, 9, "*"), loc.displayText, loc.duration, C_ActionBar.GetActionLossOfControlCooldownInfo(9))
        C_ActionBar.EnableActionRangeCheck(1, false)
        return idle .. "#" .. out .. "#" .. tostring((C_ActionBar.IsActionInRange(1)))
    end), "returned [false|nil|false|nil|nil#true|false|nil|false|2|3|0|true|true|false|*|12||Stun|3#nil]")
end)

test("quest payout survives reload before login callbacks and cannot be collected twice", function()
    for _, interface in ipairs({ 11509, 16001 }) do
        local r = Runner.run({ toc = "tests/fixtures/EventProbe/EventProbe.toc", level = 9, steps = { { hook = "t" } } },
            { interface = interface, hooks = { t = function(ctx)
                ctx.character({ player = { level = 10, xp = 20 }, money = 7, quests = { { id = 51, title = "Once" } },
                    questgiver = { active = { { id = 51, title = "Once", rewards = { 118 }, rewardMoney = 10, rewardXP = 40 } } } })
                SelectActiveQuest(1)
                GetQuestReward()
                ctx.reload()
                local login = table.concat(ctx.ns.login, "|")
                SelectActiveQuest(1)
                GetQuestReward()
                local after = J(GetMoney(), UnitXP("player"), C_Item.GetItemCount(118), ctx.character().quests.completed and ctx.character().quests.completed[51])
                ctx.reload({ character = { name = "Other", realm = "Realm" } })
                return login .. "#" .. after .. "#" .. table.concat(ctx.ns.login, "|")
            end } })
        T.eq(r.steps[1].detail, "returned [17|60|1|0#17|60|1|true#7|20|0|1]")
    end
end)

test("quest payout skips locked stacks and caps XP without crediting an offered quest", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 59, xp = 90, xpMax = 100, maxLevel = 60 },
                bags = { [0] = { size = 3, slots = { { id = 2589, count = 1, locked = true } } } },
                questgiver = { available = { { id = 81, title = "Offer", rewardMoney = 300 } },
                    active = { { id = 82, title = "Split", rewards = { { id = 2589, maxStack = 2, count = 3 } }, rewardXP = 20 },
                        { id = 83, title = "Cap", rewardXP = 100 } } } })
            SelectAvailableQuest(1)
            GetQuestReward()
            local events = watch("PLAYER_XP_UPDATE")
            SelectActiveQuest(1)
            GetQuestReward()
            SelectActiveQuest(1)
            GetQuestReward()
            local slots = ctx.character().bags[0].slots
            return J(GetMoney(), UnitLevel("player"), UnitXP("player"), #events, slots[1].count, slots[2].count, slots[3].count)
        end, client), "returned [0|60|0|1|1|2|1]")
    end
end)

test("quest payout commits fixed rewards, chosen item and XP before listeners run", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 10, xp = 100 }, money = 15,
                bags = { [0] = { size = 1, slots = { { id = 2589, count = 19 } } }, [1] = { size = 2 } },
                quests = { { id = 21, title = "Pick", rewardXP = 70, rewardMoney = 40,
                    rewards = { { id = 2589, count = 3, maxStack = 20 } }, choices = { 118, { id = 159, count = 2 } } } },
                questgiver = { active = { { id = 21, title = "Pick" } } } })
            local events = watch("BAG_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_XP_UPDATE", "QUEST_TURNED_IN")
            local seen, f = {}, CreateFrame("Frame")
            f:RegisterEvent("PLAYER_MONEY")
            f:SetScript("OnEvent", function()
                seen[#seen + 1] = J(GetMoney(), UnitXP("player"), C_Item.GetItemCount(2589), C_Item.GetItemCount(118),
                    C_Item.GetItemCount(159), GetNumActiveQuests(), #ctx.character().quests)
            end)
            SelectActiveQuest(1)
            GetQuestReward(2)
            GetQuestReward(2)
            ctx.advance(0)
            return table.concat(seen, ",") .. "#" .. J(C_Container.GetContainerItemInfo(0, 1).stackCount,
                C_Container.GetContainerItemInfo(1, 1) and C_Container.GetContainerItemInfo(1, 1).stackCount) .. "#" .. table.concat(events, ",")
        end, client), "returned [55|170|22|0|2|0|0#20|2#BAG_UPDATE|0,BAG_UPDATE|1,BAG_UPDATE_DELAYED,PLAYER_XP_UPDATE|player,QUEST_TURNED_IN|21|70|40]")
    end
end)

test("quest payout rolls back partial stacks on full bags and permits a retry", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 10, xp = 50 }, money = 10,
                bags = { [0] = { size = 1, slots = { { id = 2589, count = 19 } } }, [-1] = { size = 5 } },
                quests = { { id = 31, title = "Full" } },
                questgiver = { active = { { id = 31, title = "Full", rewardXP = 50, rewardMoney = 20,
                    rewards = { { id = 2589, maxStack = 20 }, 118 } } } } })
            local got = watch("UI_ERROR_MESSAGE", "QUEST_TURNED_IN", "PLAYER_MONEY", "PLAYER_XP_UPDATE", "BAG_UPDATE")
            SelectActiveQuest(1)
            GetQuestReward()
            ctx.advance(0)
            local before = J(#got, got[1] and got[1]:match("^UI_ERROR_MESSAGE") ~= nil, C_Item.GetItemCount(2589),
                GetQuestID(), #ctx.character().quests, UnitXP("player"), GetMoney(), ctx.character().quests.completed == nil)
            ctx.character({ bags = { [0] = { size = 2, slots = { { id = 2589, count = 19 } } } } })
            GetQuestReward()
            return before .. "#" .. J(C_Item.GetItemCount(2589), C_Item.GetItemCount(118), UnitXP("player"), GetMoney())
        end, client), "returned [1|true|19|31|1|50|10|true#20|1|100|30]")
    end
end)

test("quest payout settles once and carries XP into the next level", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 9, xp = 95, xpMax = 100 }, money = 5,
                questgiver = { active = { { id = 41, title = "Level", rewardXP = 25, rewardMoney = 8 } } } })
            local levels = watch("PLAYER_LEVEL_UP")
            SelectActiveQuest(1)
            GetQuestReward()
            GetQuestReward()
            local before = J(GetMoney(), UnitLevel("player"), UnitXP("player"))
            ctx.settle()
            return before .. "#" .. J(GetMoney(), UnitLevel("player"), UnitXP("player"), UnitXPMax("player"), #levels, levels[1])
        end, client, { delayedServer = true }), "returned [5|9|95#13|10|20|7600|1|PLAYER_LEVEL_UP|10|0|0|0|0|0|0|0|0|0]")
    end
end)

test("quest queries separate the selected log entry from an open quest offer and clear it on decline", function()
    local function run(ctx)
        ctx.character({ quests = { selected = 1, { id = 90, title = "Failed", failed = true } },
            questgiver = { available = { { id = 12, title = "Offer", description = "Find cloth", rewardText = "Thank you",
                rewardXP = 30, rewardMoney = 15, rewards = { 118 }, required = { { id = 2589, hidden = true }, 159 },
                requiredMoney = 7, daily = true, autoAccept = true, requiredCurrencies = { 9 } } } } })
        if C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(90) end
        local got = watch("QUEST_FINISHED")
        SelectAvailableQuest(1)
        local offered = J(GetTitleText(), GetQuestText(), GetRewardText(), GetRewardXP(), GetRewardMoney(), GetNumQuestItems(), GetNumQuestRewards(),
            GetQuestMoneyToGet(), GetNumQuestCurrencies(), IsQuestItemHidden(1), IsQuestItemHidden(2), QuestIsDaily(),
            IsCurrentQuestFailed(), HaveQuestData(12), HaveQuestRewardData(12), C_QuestLog.ShouldShowQuestRewards(12))
        DeclineQuest()
        CloseQuest()
        AcceptQuest()
        ctx.advance(0)
        return J(offered, GetQuestID(), GetNumAvailableQuests(), #ctx.character().quests, GetNumQuestRewards(),
            GetQuestMoneyToGet(), GetMoney(), HaveQuestData(999), table.concat(got, ","))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [Offer|Find cloth|Thank you|30|15|2|1|7|1|true|false|true|true|true|true|true|0|1|1|0|0|0|false|QUEST_FINISHED]")
    end
end)

test("quest queries resolve the log by ID across headers, objectives and withheld rewards", function()
    T.eq(ok(9, function(ctx)
        local log = C_QuestLog
        ctx.character({ quests = { selected = 2, { title = "First", header = true }, { title = "Work", id = 72, requiredMoney = 9 },
            { title = "Second", header = true }, { id = 45, title = "Hidden", level = 14, requiredMoney = 21, showRewards = false,
                rewardXP = 70, sequenced = true, elite = true, objectives = { { text = "Gather", type = "item", have = 1, need = 3 } } } } })
        local initial = log.GetRequiredMoney()
        log.SetSelectedQuest(45)
        local objective = J(GetQuestObjectiveInfo(45, 1, false))
        return J(initial, log.GetRequiredMoney(), log.GetRequiredMoney(72), log.GetRequiredMoney(404), log.GetHeaderIndexForQuest(45),
            log.GetHeaderIndexForQuest(72), log.GetHeaderIndexForQuest(404), log.GetQuestDifficultyLevel(45), log.IsEliteQuest(45),
            IsQuestSequenced(45), objective, GetQuestObjectiveInfo(45, 2) == nil, HaveQuestRewardData(45),
            log.ShouldShowQuestRewards(45), log.ShouldShowQuestRewards(404))
    end, FOREVER), "returned [9|21|9|0|3|1|nil|14|true|true|Gather|item|false|1|3|true|true|false|false]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    local label = "quest reward gaps: " .. (toc == ERA and "era " or "forever ")
    test(label .. "spell metadata uses quest and spell IDs and survives offer, log and turn-in", function()
        T.eq(ok(9, function(ctx)
            local q = C_QuestInfoSystem
            ctx.character({ quests = { selected = 1, { id = 21, title = "Other", rewardSpells = {}, choiceCurrencies = { { currencyID = 2 } } } },
                questgiver = { available = { { id = 44, title = "Find", rewardSpells = { 133, 116 },
                    rewardSpellInfo = { [133] = { name = "Spark", texture = 45, type = Enum.QuestCompleteSpellType.Spell,
                        isSpellLearned = true, hideSpellLearnText = true } }, rewardCurrencies = { { currencyID = 4 } },
                    hasShortExpirationWarning = true, shouldToastCompletion = true } }, active = { { id = 44, title = "Find" } } } })
            local before = J(q.HasQuestRewardSpells(), q.HasQuestRewardCurrencies(), q.HasQuestRewardSpells(44),
                q.HasQuestRewardCurrencies(44), q.GetQuestRewardSpellInfo(21, 133) == nil)
            SelectAvailableQuest(1)
            local info = q.GetQuestRewardSpellInfo(nil, 133)
            local offer = J(info.name, info.texture, info.type, info.isSpellLearned, info.hideSpellLearnText, info.isTradeskill,
                q.GetQuestRewardSpellInfo(44, 1) == nil, q.GetQuestRewardSpellInfo(44, 116) == nil)
            info.name, info.spellID = "changed", 133
            q.GetQuestRewardSpells(44)[1] = 77
            AcceptQuest()
            SelectActiveQuest(1)
            local active = q.GetQuestRewardSpellInfo(nil, 133)
            return J(before, offer, active.name, active.spellID == nil, q.GetQuestRewardSpells()[1], q.HasQuestRewardCurrencies(),
                q.GetQuestHasShortExpirationWarning(), q.GetQuestShouldToastCompletion(), q.GetQuestShouldToastCompletion(21))
        end, toc), "returned [false|false|true|true|true|Spark|45|5|true|true|false|true|true|Spark|true|133|true|true|true|false]")
    end)
    test(label .. "warning and toast flags are independent of timers and unknown quests", function()
        T.eq(ok(9, function(ctx)
            local q = C_QuestInfoSystem
            ctx.character({ quests = { selected = 1, { id = 55, title = "Offer", hasShortExpirationWarning = true },
                { id = 56, title = "Timer", timeLeft = 3, shouldToastCompletion = true } } })
            return J(q.GetQuestHasShortExpirationWarning(), q.GetQuestShouldToastCompletion(),
                q.GetQuestHasShortExpirationWarning(56), q.GetQuestShouldToastCompletion(56),
                q.HasQuestRewardCurrencies(999), q.HasQuestRewardSpells(999), q.GetQuestHasShortExpirationWarning(999),
                q.GetQuestShouldToastCompletion(999), q.GetQuestRewardSpellInfo(999, 133) == nil)
        end, toc), "returned [true|false|false|true|false|false|false|false|true]")
    end)
end

test("quest reward gaps: forever favor only clamps when requested, including a full cycle", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { selected = 1, { id = 1, title = "First", rewardFavor = 75, rewardFavorRemaining = 20 },
            { id = 2, title = "Second", rewardFavor = 5, rewardFavorRemaining = 0 },
            { id = 3, title = "Third", rewardFavor = 5 } } })
        local favor = C_QuestInfoSystem.GetQuestLogRewardFavor
        return J(favor(), favor(1, false), favor(1, true), favor(2, true), favor(3, true), favor(404, true))
    end, FOREVER), "returned [75|75|20|0|5|0]")
end)

test("quest reward gaps: malformed reward records are rejected at fixture intake", function()
    charError({quests={{title="Bad",rewardSpells={1},rewardSpellInfo={[1]={texture=1,name="Fire",type=5,isBoostSpell=1}}}}}, "isBoostSpell")
    charError({quests={{title="Bad",rewardSpells={2},rewardSpellInfo={[1]={texture=1,name="Fire",type=5}}}}}, "rewardSpells")
    charError({questgiver={available={{title="Bad",shouldToastCompletion=1}}}}, "shouldToastCompletion")
    charError({quests={{title="Bad",rewardFavorRemaining=-1}}}, "rewardFavorRemaining")
end)

test("quest queries keep active quest details after acceptance and close without paying", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ questgiver = { available = { { id = 44, title = "Find", rewardXP = 9, requiredMoney = 18,
            rewardText = "Done", autoAccept = true, weekly = true, rewardSpells = { 133, 116 }, required = { 2589 } } },
            active = { { id = 44, title = "Find", trivial = true } } } })
        SelectAvailableQuest(1)
        local before = J(QuestIsWeekly(), QuestGetAutoAccept())
        AcceptQuest()
        SelectActiveQuest(1)
        local spells = C_QuestInfoSystem.GetQuestRewardSpells(44)
        local data = J(GetRewardXP(), GetQuestMoneyToGet(), GetNumQuestItems(), GetRewardText(), IsActiveQuestTrivial(1),
            IsActiveQuestTrivial(2), table.concat(spells or {}, ","))
        CloseQuest()
        GetQuestReward()
        return J(before, data, GetQuestID(), C_QuestLog.IsOnQuest(44), GetNumActiveQuests())
    end, FOREVER), "returned [true|true|9|18|1|Done|true|false|133,116|0|true|1]")
end)

test("calendar fixture: relative months and day event indices survive year boundaries", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_Calendar
            local events = watch("CALENDAR_UPDATE_EVENT_LIST")
            ctx.state({ calendar = { days = { ["2025-12-31"] = {
                { event = { title = "Reset" }, raid = { name = "Temple" } },
                { event = { title = "Feast", eventID = 7 }, holiday = { name = "Festival", startTime = { year = 2025 } } },
            } } } })
            c.OpenCalendar(); c.OpenCalendar()
            local before = #events
            ctx.advance(0)
            c.SetAbsMonth(11, 2025); c.SetMonth(2)
            local jan = c.GetMonthInfo()
            local a = J(before, #events, jan.year, jan.month, c.GetNumDayEvents(-1, 31), c.GetNumDayEvents(0, 31))
            c.SetMonth(-1)
            c.GetDayEvent(0, 31, 2).title = "edited"
            c.GetHolidayInfo(0, 31, 2).startTime.year = 0
            local b = J(c.GetDayEvent(0, 31, 2).title, c.GetHolidayInfo(0, 31, 2).startTime.year,
                c.GetHolidayInfo(0, 31, 1) == nil, c.GetRaidInfo(0, 31, 1).name)
            ctx.state({ calendar = false })
            return J(a, b, c.GetNumDayEvents(0, 31))
        end, toc), "returned [0|1|2026|1|2|0|Feast|2025|true|Temple|0]")
    end
end)

test("calendar fixture: UTC arithmetic handles leap centuries, negative minutes and comparison direction", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local d = C_DateAndTime
            local epoch = d.GetCalendarTimeFromEpoch(0)
            local start = { year = 2000, month = 3, monthDay = 1, hour = 0, minute = 0 }
            local earlier = d.AdjustTimeByMinutes(start, -1)
            local nextDay = d.AdjustTimeByDays(earlier, 1)
            local century = d.AdjustTimeByDays({ year = 2100, month = 3, monthDay = 1, hour = 0, minute = 0 }, -1)
            local month = d.AdjustTimeByMonths and d.AdjustTimeByMonths({ year = 2024, month = 1, monthDay = 31 }, 1)
            return J(epoch.year, epoch.weekday, earlier.monthDay, earlier.hour, earlier.minute, nextDay.month, century.monthDay,
                d.CompareCalendarTime(start, earlier), d.CompareCalendarTime(earlier, start), d.CompareCalendarTime(start, start),
                start.monthDay, month and month.monthDay)
        end, toc), toc == ERA and "returned [1970|5|29|23|59|3|28|-1|1|0|1|nil]" or "returned [1970|5|29|23|59|3|28|-1|1|0|1|29]")
    end
end)

test("calendar fixture: reset and elapsed timers follow the clock and snapshot replacement", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local d = C_DateAndTime
            local start = GetServerTime()
            ctx.state({ flags = { weeklyResetDay = 3, weeklyResetHour = 0 }, worldTimers = {
                [4] = { name = "Race", elapsed = 8, type = 2 }, [9] = { name = "Round", elapsed = 15, paused = true } } })
            local ids, left = J(GetWorldElapsedTimers()), d.GetSecondsUntilWeeklyReset()
            ctx.advance(2)
            local a = J(ids, left, d.GetSecondsUntilWeeklyReset(), select(2, GetWorldElapsedTime(9)) == 15, GetWorldElapsedTime(4))
            ctx.state({ worldTimers = false })
            return J(a, select("#", GetWorldElapsedTimers()), GetWorldElapsedTime(4) == nil,
                not d.GetWeeklyResetStartTime or d.GetWeeklyResetStartTime() == start)
        end, toc), "returned [4|9|604800|604798|true|Race|10|2|0|true|true]")
    end
end)

test("calendar fixture: weekly start rolls over exactly at the configured boundary", function()
    T.eq(ok(9, function(ctx)
        local d = C_DateAndTime
        local start = GetServerTime()
        ctx.state({ flags = { weeklyResetDay = 3, weeklyResetHour = 1 / 3600 } })
        local before = J(d.GetWeeklyResetStartTime() - start, d.GetSecondsUntilWeeklyReset())
        ctx.advance(1)
        return J(before, d.GetWeeklyResetStartTime() - start, d.GetSecondsUntilWeeklyReset())
    end, FOREVER), "returned [-604799|1|1|604800]")
end)

test("player records: raid profile options and saved positions round trip independently", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ raidProfiles = { max = 2, { name = "A", options = { groups = true } } } })
            CreateNewRaidProfile("B")
            CreateNewRaidProfile("B")
            CreateNewRaidProfile("C")
            SetRaidProfileOption("B", "groups", false)
            SetRaidProfileSavedPosition("A", true, "TOP", 1, "BOTTOM", 2)
            SetRaidProfileSavedPosition("B", false, "TOP", 0, "BOTTOM", -4, "LEFT", 6)
            local t = GetRaidProfileFlattenedOptions("B")
            t.groups = true
            local before = J(GetMaxNumCUFProfiles(), GetNumRaidProfiles(), RaidProfileExists("C"), GetRaidProfileOption("B", "groups"),
                GetRaidProfileOption("A", "groups"), J(GetRaidProfileSavedPosition("A")), GetRaidProfileSavedPosition("B"))
            DeleteRaidProfile("A")
            return J(before, GetRaidProfileName(1), RaidProfileExists("A"), HasLoadedCUFProfiles())
        end, toc), "returned [2|2|false|false|true|true|TOP|1|BOTTOM|2|false|TOP|0|BOTTOM|-4|LEFT|6|B|false|true]")
    end
end)

test("player records: titles use sparse indices and reject unearned names", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ titles = { [3] = { name = "Scout", known = true }, [7] = { name = "Knight" } } })
            SetCurrentTitle(3)
            SetCurrentTitle(7)
            local before = J(GetNumTitles(), GetCurrentTitle(), IsTitleKnown(7), GetTitleName(3))
            SetCurrentTitle(-1)
            return J(before, GetCurrentTitle())
        end, toc), "returned [7|3|false|Scout|true|-1]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("achievement inventory: " .. toc .. " guild capability, catalog and earned points are separate", function()
        T.eq(ok(9, function(ctx)
            local a = C_AchievementInfo
            local idle = J(a.AreGuildAchievementsEnabled(), a.IsValidAchievement(1), HasCompletedAnyAchievement())
            ctx.character({ achievements = {
                [1] = { name = "Rank", points = 5, completed = true, rewardItemID = 2589, supercedingAchievements = {3, 2} },
                [2] = { name = "Higher", points = 20 }, [3] = { name = "Highest", points = 30 },
                [4] = { name = "Guild", isGuild = true, points = 10, completed = true } } })
            local chain = a.GetSupercedingAchievements(1)
            chain[1] = 99
            local active = J(a.IsValidAchievement(1), a.IsValidAchievement(99), a.IsGuildAchievement(4), a.IsGuildAchievement(99),
                a.AreGuildAchievementsEnabled(), table.concat(a.GetSupercedingAchievements(1), ","), #a.GetSupercedingAchievements(99),
                a.GetRewardItemID(1), a.GetRewardItemID(2) == nil, HasCompletedAnyAchievement(),
                GetTotalAchievementPoints(), GetTotalAchievementPoints(true))
            ctx.character({ achievements = { guildEnabled = true, [2] = { completed = true, points = 0 } } })
            return J(idle, active, a.AreGuildAchievementsEnabled(), a.IsValidAchievement(1), GetTotalAchievementPoints(), HasCompletedAnyAchievement())
        end, toc), "returned [false|false|false|true|false|true|false|false|3,2|0|2589|true|true|5|10|true|false|0|true]")
    end)
    test("achievement inventory: " .. toc .. " comparison points, dates and portrait follow selected unit", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Friend", player = true, guid = "Player-1-123" }, achievements = {
                [1] = { points = 5 }, [2] = { points = 10, completed = true },
                comparisons = { target = { [1] = {completed = true, month = 12, day = 7, year = 26} } } } })
            local t = UIParent:CreateTexture()
            t:SetTexCoord(.2, .8, .3, .7)
            local got = watch("INSPECT_ACHIEVEMENT_READY")
            local selected = SetAchievementComparisonUnit("target")
            ctx.advance(0)
            C_AchievementInfo.SetPortraitTexture(t)
            local read = J(selected, GetComparisonAchievementPoints(), J(GetAchievementComparisonInfo(1)),
                GetAchievementComparisonInfo(2), t:GetTexCoord() == 0)
            ClearAchievementComparisonUnit()
            t:SetTexCoord(.2, .8, .3, .7)
            C_AchievementInfo.SetPortraitTexture(t)
            SetAchievementComparisonUnit("target")
            ClearAchievementComparisonUnit()
            ctx.advance(0)
            return J(read, #got, got[1], GetComparisonAchievementPoints(), GetAchievementComparisonInfo(1) == nil,
                t:GetTexCoord() == .2, SetAchievementComparisonUnit("focus"))
        end, toc), "returned [true|5|true|12|7|26|false|true|1|INSPECT_ACHIEVEMENT_READY|Player-1-123|0|true|true|false]")
    end)
end

test("player records: category counts, criteria and search use the same IDs", function()
    withRealData()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ achievements = { categories = { { id = 11, name = "A" }, { id = 12, name = "B", parentID = 11 } },
                [1] = { name = "First", categoryID = 11, completed = true, link = "first", criteria = { { criteriaString = "Win" } } },
                [3] = { name = "Second", categoryID = 11 }, [4] = { name = "Third", categoryID = 12 } } })
            local cat = GetCategoryList()
            local a = J(#cat, cat[2], GetAchievementCategory(3), J(GetCategoryInfo(12)), GetCategoryNumAchievements(11))
            SetAchievementSearchString("eco")
            local b = J(GetNumFilteredAchievements(), GetFilteredAchievementID(1), GetAchievementInfo(11, 2), GetAchievementLink(1),
                GetAchievementNumCriteria(1), GetAchievementCriteriaInfo(1, 1) == "Win")
            ClearAchievementSearchString()
            return J(a, b, GetNumFilteredAchievements())
        end, toc), "returned [2|12|11|B|11|0|2|1|1|1|3|3|first|1|true|0]")
    end
end)

test("player records: Era tracks distinct achievement IDs in insertion order", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ achievements = { [5] = { name = "A" }, [3] = { name = "B" } } })
        AddTrackedAchievement(5); AddTrackedAchievement(3); AddTrackedAchievement(5); AddTrackedAchievement(99)
        local a = J(GetNumTrackedAchievements(), GetTrackedAchievements())
        RemoveTrackedAchievement(5)
        return J(a, IsTrackedAchievement(5), IsTrackedAchievement(3), GetTrackedAchievements())
    end, ERA), "returned [2|5|3|false|true|3]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("notch inventory: " .. toc .. " display presence, view overlap and shift preference are independent", function()
        T.eq(ok(9, function(ctx)
            local u = C_UI
            local before = J(u.DoesAnyDisplayHaveNotch(), u.ShouldUIParentAvoidNotch(), u.GetTopRightNotchSafeRegion())
            ctx.state({ video = { notchPresent = true } })
            local away = J(u.DoesAnyDisplayHaveNotch(), u.GetTopLeftNotchSafeRegion())
            local height = select(2, GetPhysicalScreenSize())
            UIParent:SetSize(1024, 768)
            ctx.state({ video = { notchPresent = true, notchLeft = {0, 600, 0, height/16}, notchRight = {680, 1280, 0, height/16} } })
            local got = watch("NOTCHED_DISPLAY_MODE_CHANGED")
            UpdateUIParentPosition()
            local function offset() return select(5, UIParent:GetPointByName("TOPLEFT")) + 0 end
            local pos = offset()
            SetCVar("NotchedDisplayMode", 0)
            SetCVar("NotchedDisplayMode", 0)
            local overlap = J(u.ShouldUIParentAvoidNotch(), offset(), #got)
            C_CVar.SetCVar("NotchedDisplayMode", 1)
            local roots = not u.GetUIParent or u.GetUIParent() == UIParent and u.GetWorldFrame() == WorldFrame
            return J(before, away, pos, overlap, offset(), #got, roots, select(2, u.GetTopRightNotchSafeRegion()) == 1280)
        end, toc), "returned [false|true|0|0|0|0|true|0|0|0|0|-48|false|0|1|-48|2|true|true]")
    end)
    test("notch inventory: " .. toc .. " bars sort above the world and share the UI offset", function()
        T.eq(ok(9, function()
            local function add(height, priority, above)
                local f = CreateFrame("Frame")
                f:SetHeight(height)
                f.GetDebugBarDisplayProperties = function(self) return self:IsShown(), above end
                DebugBarManager:AddBar(f, priority)
                return f
            end
            local low, high, top = add(10, 1, false), add(7, 2, false), add(5, 0, true)
            local function offset(f) return select(5, f:GetPointByName("TOPLEFT")) + 0 end
            local before = J(DebugBarManager:GetTotalHeight(), offset(top), offset(high), offset(low), offset(UIParent))
            high:Hide()
            DebugBarManager:UpdateAnchors()
            return J(before, offset(low), DebugBarManager:GetTotalHeight(), offset(UIParent))
        end, toc), "returned [22|0|-5|-12|-22|-5|15|-15]")
    end)

    test("graphics census: " .. toc .. " monitor and mode selection return isolated sizes", function()
        T.eq(ok(9, function(ctx)
            local v = C_VideoOptions
            ctx.state({ video = { current = { x = 900, y = 600 }, adapters = { { name = "GPU" } }, spellVisualDensity = true,
                monitors = { [2] = { default = { x = 1600, y = 900 }, fullscreen = { { x = 1280, y = 720 } },
                    windowed = { { x = 800, y = 600 } } } } } })
            v.GetGxAdapterInfo()[1].name = "changed"
            v.GetGameWindowSizes(2, true)[1].x = 3
            local got = watch("DISPLAY_SIZE_CHANGED")
            v.SetGameWindowSize(0, 2)
            local before = v.GetCurrentGameWindowSize()
            v.SetGameWindowSize(1280, 720)
            v.SetGameWindowSize(1280, 720)
            ctx.advance(0)
            return J(before.x, v.GetCurrentGameWindowSize().y, v.GetDefaultGameWindowSize(2).x, v.GetGameWindowSizes(2, true)[1].x,
                v.GetGameWindowSizes(2, false)[1].x, v.GetGxAdapterInfo()[1].name, v.IsSpellVisualDensitySystemSupported(), #got)
        end, toc), "returned [900|720|1600|1280|800|GPU|true|1]")
    end)
    test("graphics census: " .. toc .. " atlas identity is independent of texture file ID", function()
        T.eq(ok(9, function(ctx)
            local t = C_Texture
            ctx.state({ textures = { atlases = { ["Fixture-Graphics"] = { atlasID = 42, elementID = 91, file = 145, width = 11, height = 13 } },
                files = { [145] = "Fixture.blp" } } })
            local count = 0
            for _, name in ipairs(t.GetAtlasElements()) do if name == "Fixture-Graphics" then count = count + 1 end end
            t.GetAtlasInfo("Fixture-Graphics").width = 1
            return J(count, t.GetAtlasInfo("fixture-graphics").width, t.GetAtlasExists("Fixture-Graphics"), t.GetAtlasExists("Missing-Graphic"),
                t.GetAtlasID("Fixture-Graphics"), t.GetAtlasElementID("fixture-graphics"), t.GetFilenameFromFileDataID(145))
        end, toc), "returned [1|11|true|false|42|91|Fixture.blp]")
    end)
    test("graphics census: " .. toc .. " title icons and URL results use fixture assets only", function()
        T.eq(ok(9, function(ctx)
            local t, tex = C_Texture, CreateFrame("Frame"):CreateTexture()
            ctx.character({ titleIcons = { WOW = { [2] = { alt = 123 } } } })
            t.SetTitleIconTexture(tex, "WOW", 2, "alt")
            local icon = tex:GetTexture()
            t.ClearTitleIconTexture(tex)
            local cleared = tex:GetTexture() == nil
            ctx.state({ textures = { urls = { fixture = 345 } } })
            local events = {}
            local f = CreateFrame("Frame")
            f:RegisterEvent("URL_TEXTURE_REQUEST_RESULT")
            f:SetScript("OnEvent", function(_, _, target, code) if target == tex then events[#events + 1] = code end end)
            t.SetURLTexture(tex, "fixture")
            t.SetURLTexture(tex, "unknown")
            ctx.advance(0)
            return J(icon, cleared, tex:GetTexture(), events[1] == Enum.UrlTextureResult.Found, events[2] == Enum.UrlTextureResult.NotAllowed)
        end, toc), "returned [123|true|345|true|true]")
    end)
    test("graphics census: " .. toc .. " preview and local authorization require explicit outcomes", function()
        T.eq(ok(9, function(ctx)
            local p, tex = C_PhotoSharing, CreateFrame("Frame"):CreateTexture()
            local disabled = J(p.IsEnabled(), p.IsAuthorized())
            ctx.state({ photoSharing = { enabled = true, authURL = "fixture", authorizedOnComplete = true, preview = 234,
                cropRatio = 1.5, uploadStatus = Enum.PhotoSharingUploadStatus.Success } })
            local events = watch("PHOTO_SHARING_SCREENSHOT_READY", "PHOTO_SHARING_PHOTO_UPLOAD_STATUS")
            p.CompleteAuthorizationFlow("ignored")
            local early = p.IsAuthorized()
            p.TakePhoto()
            p.SetScreenshotPreviewTexture(tex)
            p.BeginAuthorizationFlow()
            p.CompleteAuthorizationFlow("callback")
            local configured = p.GetStatus() == Enum.PhotoSharingStatus.Configured
            p.UploadPhotoToService()
            p.ClearAuthorization()
            ctx.advance(0)
            return J(disabled, early, tex:GetTexture(), p.GetCropRatio(), p.GetPhotoSharingAuthURL(), configured, p.IsAuthorized(), unpack(events))
        end, toc), "returned [false|false|false|234|1.5|fixture|true|false|PHOTO_SHARING_SCREENSHOT_READY|PHOTO_SHARING_PHOTO_UPLOAD_STATUS|2]")
    end)
end

test("graphics census: recording has priority over colliding atlas metadata", function()
    T.eq(ok(9, function(ctx)
        local before = C_Texture.GetAtlasInfo("Fixture-Icon").width
        ctx.state({ textures = { atlases = { ["fixture-icon"] = { width = 12, height = 6 } } } })
        local count = 0
        for _, name in ipairs(C_Texture.GetAtlasElements()) do if name:lower() == "fixture-icon" then count = count + 1 end end
        return J(before, C_Texture.GetAtlasInfo("fixture-icon").width, C_Texture.GetAtlasExists("FIXTURE-ICON"), count)
    end, ERA, W.REC), "returned [24|24|true|1]")
end)

test("graphics census: Forever capability flags are independent", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ video = { highResTextures = true, linear = true, pbrWater = true } })
        local v = C_VideoOptions
        return J(v.AreHighResTexturesAvailable(), v.IsLinearEnabledOnStart(), v.IsOutlineModeSupported(), v.IsPBRWaterSupported(),
            v.IsSecondaryLightingSupported())
    end, FOREVER), "returned [true|true|false|true|false]")
end)

test("player records: program icons call back after the request and distinguish missing versions", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ titleIcons = { WOW = { [1] = 321, [2] = { alt = 123 } } } })
            local calls = {}
            local function done(success, id) calls[#calls + 1] = J(success, id) end
            C_Texture.GetTitleIconTexture("WOW", 1, done)
            C_Texture.GetTitleIconTexture("WOW", 2, done, "alt")
            C_Texture.GetTitleIconTexture("WOW", 3, done)
            local before = #calls
            ctx.advance(0)
            return J(before, C_Texture.IsTitleIconTextureReady("WOW", 1), C_Texture.IsTitleIconTextureReady("WOW", 3), unpack(calls))
        end, toc), "returned [0|true|false|true|321|true|123|false|0]")
    end
end)

test("quest views: Era actions keep the selected and pending quest across header changes", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { header = true, title = "A" }, { title = "First", id = 1, watched = true },
            { header = true, title = "B" }, { title = "Last", id = 2, abandonText = "Supplies", party = { party1 = true } }, selected = 4 } })
        SetAbandonQuest()
        CollapseQuestHeader(1)
        local n, total = GetNumQuestLogEntries()
        local a = J(n, total, GetQuestLogSelection(), GetQuestLogSelectedID(), GetQuestLogIndexByID(1),
            GetQuestLogTitle(3), GetAbandonQuestItems(), IsUnitOnQuest(3, "party1"))
        ExpandQuestHeader(0)
        SelectQuestLogEntry(2)
        AbandonQuest()
        return J(a, GetQuestLogSelectedID(), GetQuestLogIndexByID(2), GetQuestIndexForWatch(1))
    end, ERA), "returned [3|2|3|2|0|Last|Supplies|true|1|0|2]")
end)

test("quest views: Forever hidden quests stay active and watched without leaking adjacent rows", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { header = true, title = "A" }, { title = "First", id = 1, watched = true },
            { header = true, title = "B" }, { title = "Last", id = 2 } } })
        local q = C_QuestLog
        CollapseQuestHeader(0)
        local a = J(q.GetNumQuestLogEntries(), q.GetInfo(2).isCollapsed, q.IsOnQuest(1), q.GetLogIndexForQuestID(1),
            q.GetQuestIDForQuestWatchIndex(1), q.GetHeaderIndexForQuest(2))
        ExpandQuestHeader(2)
        return J(a, q.GetInfo(3).questID, q.GetInfo(4), q.GetLogIndexForQuestID(2))
    end, FOREVER), "returned [2|true|true|nil|1|2|2|nil|3]")
end)

test("quest views: popups deduplicate by ID and reset time follows the shared clock", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ flags = { dailyResetHour = 8 } })
            ctx.character({ quests = { dailyCompleted = 4 } })
            local added = AddAutoQuestPopUp(5, "OFFER")
            AddAutoQuestPopUp(5, "OFFER")
            AddAutoQuestPopUp(6, "COMPLETE")
            local n = GetNumAutoQuestPopUps()
            RemoveAutoQuestPopUp(5)
            return J(added, n, GetNumAutoQuestPopUps(), GetDailyQuestsCompleted(),
                GetQuestResetTime() == C_DateAndTime.GetSecondsUntilDailyReset(), GetAutoQuestPopUp(1))
        end, toc), "returned [true|2|1|4|true|6|COMPLETE]")
    end
end)

test("quest views: reward records are copied and account history stays separate", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 7, title = "Seven", calling = true, relatedUnits = { target = true },
            rewardCurrencies = { { currencyID = 4 } }, choiceCurrencies = { { currencyID = 5 } },
            reputationRewards = { { factionID = 12 } } }, accountCompleted = { 8 }, disabled = { 9 } } })
        local q = C_QuestLog
        C_QuestInfoSystem.GetQuestRewardCurrencies(7)[1].currencyID = 0
        return J(q.GetQuestRewardCurrencyInfo(7, 1, false).currencyID, q.GetQuestRewardCurrencyInfo(7, 1, true).currencyID,
            q.GetQuestLogMajorFactionReputationRewards(7)[1].factionID, q.IsQuestCalling(7), q.UnitIsRelatedToActiveQuest("target"),
            q.IsQuestDisabledForSession(9), q.IsQuestFlaggedCompletedOnAccount(8), q.IsQuestFlaggedCompleted(8))
    end, FOREVER), "returned [4|5|12|true|true|true|true|false]")
end)

test("quest views: daily turn-in increments once and tag fields preserve false", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { title = "Daily", id = 4, tag = { tagID = 1, tagName = "Group", isElite = false } } },
            questgiver = { active = { { title = "Daily", id = 4, daily = true } } } })
        local tag = J(GetQuestTagInfo(4))
        SelectActiveQuest(1)
        GetQuestReward()
        GetQuestReward()
        return J(tag, GetDailyQuestsCompleted())
    end, ERA), "returned [1|Group|nil|nil|false|nil|nil|1]")
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { title = "Choice", id = 2, choices = { 118, { lootType = 1 } } } } })
        C_QuestLog.SetSelectedQuest(2)
        return J(GetQuestLogChoiceInfoLootType(1), GetQuestLogChoiceInfoLootType(2))
    end, FOREVER), "returned [0|1]")
end)

test("quest queries abandon the confirmed quest even after the selection changes", function()
    T.eq(ok(9, function(ctx)
        local log = C_QuestLog
        ctx.character({ quests = { { id = 1, title = "One", abandonItems = { 118, 159 } }, { id = 2, title = "Two", canAbandon = false } } })
        log.SetSelectedQuest(1)
        log.SetAbandonQuest()
        log.SetSelectedQuest(2)
        local before = J(log.GetAbandonQuest(), table.concat(log.GetAbandonQuestItems() or {}, ","), log.CanAbandonQuest(1),
            log.CanAbandonQuest(2), log.CanAbandonQuest(99))
        log.AbandonQuest()
        log.AbandonQuest()
        return J(before, log.IsOnQuest(1), log.IsOnQuest(2), log.GetSelectedQuest(), (log.GetAbandonQuest()))
    end, FOREVER), "returned [1|118,159|true|false|false|false|true|2|0]")
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { selected = 1, { id = 11, title = "Requested" }, { id = 12, title = "Other" } } })
        SetAbandonQuest()
        SelectQuestLogEntry(2)
        local name = GetAbandonQuestName()
        AbandonQuest()
        return J(name, GetAbandonQuestName() == nil, GetQuestLogSelectedID())
    end, ERA), "returned [Requested|true|12]")
end)

test("quest log text uses log indices and reward helpers prefer the first top quality item", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ quests = { selected = 2, { title = "Area", header = true },
                { id = 20, title = "Work", description = "Find", objectiveText = "Wool", completionText = "Done",
                    requiredMoney = 15, pushable = true, rewards = { { id = 118, quality = 2 } },
                    choices = { { id = 159, quality = 2 }, { id = 2589, quality = 3 } } },
                { id = 30, title = "Tie", rewards = { { id = 118, quality = 2 } }, choices = { { id = 159, quality = 2 } } }
            } })
            local text = J(GetQuestLogQuestText()) .. "#" .. J(GetQuestLogCompletionText(2), GetQuestLogCompletionText(1) == nil)
            if GetQuestLogPushable then return text, GetQuestLogPushable() and GetQuestLogRequiredMoney() == 15 end
            local i, kind = QuestUtils_GetBestQualityItemRewardIndex(20)
            local _, _, _, _, _, id = QuestUtils_GetQuestLogRewardInfo(i, 20, kind)
            local tie, t = QuestUtils_GetBestQualityItemRewardIndex(30)
            return text, i == 2 and kind == "choice" and id == 2589 and tie == 1 and t == "reward"
        end, client), "returned [Find|Wool#Done|true, true]")
    end
end)

test("quest log rewards reject invalid choices before money or completion changes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ quests = { { id = 21, title = "Pick" } },
                questgiver = { active = { { id = 21, title = "Pick", choices = { 118, 159 }, rewardMoney = 50 } } } })
            SelectActiveQuest(1)
            GetQuestReward(3)
            local before = J(GetMoney(), #ctx.character().quests)
            GetQuestReward(1)
            return before .. "#" .. J(GetMoney(), #ctx.character().quests)
        end, client), "returned [0|1#50|0]")
    end
end)

test("quest log rewards use quest IDs, preserve selection and expose item details", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ quests = {
                { title = "Zone", header = true },
                { id = 90, title = "First", rewardMoney = 3, choices = { 118, 159 } },
                { id = 2, title = "Second", rewardMoney = 40, rewardXP = 75,
                    rewards = { { id = 2589, name = "Cloth", count = 4, texture = 9, quality = 2, usable = false, link = "cloth", itemLevel = 8 } },
                    choices = { { id = 2592, name = "Wool", texture = 12, quality = 1 } } }
            } })
            if SelectQuestLogEntry then SelectQuestLogEntry(2) else C_QuestLog.SetSelectedQuest(90) end
            local counts = J(GetNumQuestLogChoices(), GetNumQuestLogRewards(), GetNumQuestLogChoices(2), GetNumQuestLogRewards(2))
            local detail = J(GetQuestLogRewardInfo(1, 2)) .. "#" .. J(GetQuestLogChoiceInfo(1, 2))
            local values = J(GetQuestLogRewardMoney(2), GetQuestLogRewardXP(2), GetQuestLogItemLink("reward", 1, 2),
                GetQuestLogRewardMoney(), GetNumQuestLogChoices(404), GetQuestLogRewardInfo(2, 2) == nil)
            return counts .. "#" .. detail .. "#" .. values
        end, client), "returned [2|0|1|1#Cloth|9|4|2|false|2589|8#Wool|12|1|1|true|2592#40|75|cloth|3|0|true]")
    end
end)

test("quest log watches skip headers and report a single change for each transition", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ quests = { { title = "Area", header = true, watched = true },
                { title = "Collect", id = 91, objectives = { { text = "Cloth" }, { text = "Wool" } } } } })
            local events = watch("QUEST_WATCH_LIST_CHANGED")
            local state
            if AddQuestWatch then
                SelectQuestLogEntry(2)
                AddQuestWatch(1)
                AddQuestWatch(2)
                AddQuestWatch(2)
                state = J(GetNumQuestWatches(), GetQuestIndexForWatch(1), GetQuestLogSelectedID(), IsQuestWatched(1))
                RemoveQuestWatch(2)
                RemoveQuestWatch(2)
            else
                local log = C_QuestLog
                log.AddQuestWatch(91)
                log.AddQuestWatch(91)
                state = J(log.GetNumQuestWatches(), log.GetNumQuestObjectives(91), log.GetQuestIDForQuestWatchIndex(1),
                    log.GetQuestIDForLogIndex(1) ~= nil or log.GetQuestIDForLogIndex(2) ~= 91)
                log.RemoveQuestWatch(91)
                log.RemoveQuestWatch(91)
            end
            ctx.advance(0)
            return state .. "#" .. table.concat(events, ",")
        end, client), "returned [1|2|91|false#QUEST_WATCH_LIST_CHANGED|91|true,QUEST_WATCH_LIST_CHANGED|91|false]")
    end
end)

test("quest log rewards follow the selected entry when an earlier quest leaves", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ quests = { selected = 2, { id = 11, title = "First" }, { id = 22, title = "Second", rewardMoney = 70 } },
                questgiver = { active = { { id = 11, title = "First", completable = true } } } })
            SelectActiveQuest(1)
            GetQuestReward()
            return J(ctx.character().quests.selected, GetQuestLogRewardMoney())
        end, client), "returned [1|70]")
    end
end)

test("bar-capi state: the quest log answers watch, selection, failure and abandon from the quest model", function()
    T.eq(ok(9, function(ctx)
        local got = watch("QUEST_WATCH_LIST_CHANGED", "QUEST_REMOVED")
        local function q(name, ...) local f = C_QuestLog[name]; if f then return f(...) end end -- GetQuestInfo is Era's, IsFailed Forever's
        ctx.character({ quests = { { id = 11, title = "Wolves", objectives = {}, failed = true, pushable = true, waypointText = "Go east" }, { id = 12, title = "Bears", objectives = {} } } })
        local a = J(q("GetQuestInfo", 11), q("GetQuestInfo", 99), q("IsFailed", 11), q("IsFailed", 12), C_QuestLog.IsPushableQuest(11), C_QuestLog.IsPushableQuest(12),
            C_QuestLog.GetNextWaypointText(11), C_QuestLog.GetSelectedQuest(), C_QuestLog.GetQuestWatchType(12))
        local w = J(C_QuestLog.AddQuestWatch(12), C_QuestLog.AddQuestWatch(12), C_QuestLog.AddQuestWatch(99), C_QuestLog.GetQuestWatchType(12) ~= nil)
        C_QuestLog.RemoveQuestWatch(12)
        C_QuestLog.SetSelectedQuest(11)
        local sel = C_QuestLog.GetSelectedQuest()
        local before = ctx.character().quests and #ctx.character().quests
        C_QuestLog.AbandonQuest()
        local left = #ctx.character().quests
        ctx.advance(0)
        return a .. "#" .. w .. "#" .. J(before, left, sel, C_QuestLog.GetSelectedQuest(), q("GetQuestInfo", 11), q("GetQuestInfo", 12), q("GetMaxNumQuestsCanAccept") == MAX_QUESTLOG_QUESTS, table.concat(got, ","))
    end, FOREVER), "returned [nil|nil|true|false|true|false|Go east|0#true|true|false|true#2|1|11|0|nil|nil|true|QUEST_WATCH_LIST_CHANGED|12|true,QUEST_WATCH_LIST_CHANGED|12|false,QUEST_REMOVED|11|false]")
end)

-- gap U4: measured on Era 1.15.9 (CTProbe v16, 239 of 239 health), a full bar reads 1: UnitHealthPercent is a ratio, so half a bar reads 0.5.
test("level 9 character: UnitHealthPercent and UnitPowerPercent are ratios (measured: a full bar reads 1)", function()
    T.eq(ok(9, function(ctx)
        local idle = J(UnitHealthPercent("player"), UnitPowerPercent("player"))
        ctx.character({ player = { health = 50, maxHealth = 100, power = 25, maxPower = 100 } })
        return idle .. "#" .. J(UnitHealthPercent("player"), UnitPowerPercent("player"))
    end, ERA), "returned [1|0#0.5|0.25]") -- the idle Warrior has no rage (measured, gap U4), so its power bar reads 0
end)

-- gap U5: UnitIsBattlePet answers one nil for a unit that is no battle pet (measured, Era 1.15.9 CTProbe v16), true when the state says so.
test("level 9 character: UnitIsBattlePet answers nil for the player and true for a marked unit", function()
    T.eq(ok(9, function(ctx)
        local idle = J(select("#", UnitIsBattlePet("player")), UnitIsBattlePet("player"))
        ctx.character({ player = { battlePet = true } })
        return idle .. "#" .. J(UnitIsBattlePet("player"))
    end, ERA), "returned [1|nil#true]")
end)

-- gap I8: the census gives MAX_QUESTLOG_QUESTS 20 on Era and 40 on Forever (Forever 1.60.1); with the global missing the fallback is the same number.
test("level 9: GetMaxNumQuestsCanAccept falls back to the census number when the global is missing (Era 20, Forever 40)", function()
    local f = function(ctx) local keep = MAX_QUESTLOG_QUESTS; MAX_QUESTLOG_QUESTS = nil; local n = C_QuestLog.GetMaxNumQuestsCanAccept(); MAX_QUESTLOG_QUESTS = keep; return n, keep end
    T.eq(ok(9, f, ERA), "returned [20, 20]")
    T.eq(ok(9, f, FOREVER), "returned [40, 40]")
end)

-- gap I2/I7 (#412): the bank container (-1) holds 24 slots on Era and 32 on Forever for the idle character too.
test("level 9 character: the bank container has the measured generic slots on Era (24) and Forever (32)", function()
    T.eq(ok(9, function()
        return J(BANK_CONTAINER, C_Container.GetContainerNumSlots(-1), C_Container.GetContainerNumFreeSlots(-1), C_Container.GetContainerNumSlots(0))
    end, ERA), "returned [-1|24|24|20]")
    T.eq(ok(9, function()
        return J(BANK_CONTAINER, C_Container.GetContainerNumSlots(-1), C_Container.GetContainerNumFreeSlots(-1), C_Container.GetContainerNumSlots(0))
    end, FOREVER), "returned [-1|32|32|20]")
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [-1] = { slots = { [24] = 6948 } } } })
        return J(C_Container.GetContainerNumSlots(-1), NUM_BANKGENERIC_SLOTS, C_Container.GetContainerNumSlots(0))
    end, ERA), "returned [24|24|20]")
    charError({ bags = { [-1] = { slots = { [25] = 6948 } } } }, "outside its 24 slots")
end)

test("bar-capi state: Era's C_QuestLog.GetQuestInfo answers the title of a quest id, the maximum comes from the census", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 11, title = "Wolves", objectives = {} } } })
        return J(C_QuestLog.GetQuestInfo(11), (C_QuestLog.GetQuestInfo(12)), C_QuestLog.GetMaxNumQuestsCanAccept() == MAX_QUESTLOG_QUESTS)
    end, ERA), "returned [Wolves|nil|true]")
end)

test("equipment set batch: ignored slots survive edits and spec assignment moves between sets", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api = C_EquipmentSet
            ctx.character({ equipment = { [1] = 12640, [2] = 1001 } })
            api.IgnoreSlotForSave(2)
            api.CreateEquipmentSet("One", 42)
            local id = api.GetEquipmentSetID("One")
            api.ClearIgnoredSlotsForSave()
            local ignored = api.GetIgnoredSlots(id)
            ignored[2] = false
            local first = J(api.IsSlotIgnoredForSave(2), api.GetIgnoredSlots(id)[2], api.GetItemIDs(id)[2],
                api.GetItemLocations(id)[2], (select(9, api.GetEquipmentSetInfo(id))))
            api.ModifyEquipmentSet(id, "Plan", 77)
            api.CreateEquipmentSet("Two")
            local other = api.GetEquipmentSetID("Two")
            api.AssignSpecToEquipmentSet(id, 1)
            api.AssignSpecToEquipmentSet(other, 1)
            local moved = J(api.GetEquipmentSetAssignedSpec(id), api.GetEquipmentSetForSpec(1), api.GetEquipmentSetAssignedSpec(other))
            api.UnassignEquipmentSetSpec(other)
            api.IgnoreSlotForSave(1)
            api.UnignoreSlotForSave(1)
            api.SaveEquipmentSet(id)
            return J(first, api.GetNumEquipmentSets(), api.GetEquipmentSetID("Plan"), api.GetEquipmentSetID("One"),
                (select(2, api.GetEquipmentSetInfo(id))), api.GetItemIDs(id)[2], moved, (api.GetEquipmentSetForSpec(1)))
        end, client), "returned [false|true|nil|1|1|2|0|nil|77|1001|nil|1|1|nil]")
    end
end)

test("equipment set batch: locations consume duplicate items once and track locks across moves", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api = C_EquipmentSet
            ctx.character({ equipment = { [11] = 1234, [12] = 1234 } })
            api.CreateEquipmentSet("Rings")
            local id = api.GetEquipmentSetID("Rings")
            ctx.character({ equipment = false, bags = { [1] = { slots = { [3] = 1234 } } } })
            local loc = api.GetItemLocations(id)
            local one = J(loc[11] == 0x300103, loc[12], J(select(5, api.GetEquipmentSetInfo(id))), api.EquipmentSetContainsLockedItems(id))
            C_Item.LockItem(ItemLocation:CreateFromBagAndSlot(1, 3))
            local locked = api.EquipmentSetContainsLockedItems(id)
            ctx.character({ equipment = { [12] = 1234 }, bags = { [0] = { slots = { [2] = 1234 } } } })
            loc = api.GetItemLocations(id)
            return J(one, locked, loc[11] == 0x300002, loc[12] == 0x10000c, api.EquipmentSetContainsLockedItems(id),
                J(select(5, api.GetEquipmentSetInfo(id))), api.GetItemLocations(999) == nil)
        end, client), "returned [true|-1|2|0|1|1|0|false|true|true|true|false|2|1|1|0|0|true]")
    end
end)

test("bar-capi state: equipment sets are a store that compares its items with the worn ones and the bags", function()
    T.eq(ok(9, function(ctx)
        local got = watch("EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED")
        ctx.character({ equipment = { [1] = 12640, [16] = 19019 } })
        C_EquipmentSet.CreateEquipmentSet("Tank", 132345)
        local id = C_EquipmentSet.GetEquipmentSetID("Tank")
        local full = J(C_EquipmentSet.GetEquipmentSetInfo(id))
        ctx.character({ equipment = { [1] = 12640 }, bags = { [0] = { slots = { [1] = 19019 } } } })
        local part = J(C_EquipmentSet.GetEquipmentSetInfo(id))
        ctx.character({ equipment = false, bags = false })
        local lost = J(C_EquipmentSet.GetEquipmentSetInfo(id))
        C_EquipmentSet.CreateEquipmentSet("Spare")
        local emptyEquipped = select(4, C_EquipmentSet.GetEquipmentSetInfo(C_EquipmentSet.GetEquipmentSetID("Spare"))) -- a set of nothing is never equipped
        local ids = C_EquipmentSet.GetEquipmentSetIDs()
        local used = C_EquipmentSet.UseEquipmentSet(id)
        C_EquipmentSet.PickupEquipmentSet(id)
        local cursor = ctx.character().cursor.type
        C_EquipmentSet.DeleteEquipmentSet(id)
        ctx.advance(0)
        return J(full, part, lost) .. "#" .. J(emptyEquipped, #ids, ids[2], used, C_EquipmentSet.UseEquipmentSet(99), cursor, #C_EquipmentSet.GetEquipmentSetIDs(), C_EquipmentSet.GetEquipmentSetID("Tank"),
            C_EquipmentSet.GetItemIDs(ids[2])[1], (C_EquipmentSet.GetEquipmentSetInfo(99)), table.concat(got, ","))
    end, FOREVER), "returned [Tank|132345|0|true|2|2|0|0|0|Tank|132345|0|false|2|1|1|0|0|Tank|132345|0|false|2|0|0|2|0#false|2|1|true|false|equipmentset|1|nil|nil|nil|EQUIPMENT_SETS_CHANGED,EQUIPMENT_SETS_CHANGED,EQUIPMENT_SWAP_FINISHED|true|0,EQUIPMENT_SETS_CHANGED]")
end)

test("bar-capi state: a mount list the test fills answers the journal, and summoning marks one mount active", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ mounts = { { mountID = 7, name = "Brown Horse", spellID = 458, icon = 132261, isFavorite = true }, { mountID = 8, name = "Wolf", spellID = 459, isCollected = false } } })
        local n, ids = C_MountJournal.GetNumMounts(), C_MountJournal.GetMountIDs()
        local a = J(C_MountJournal.GetMountInfoByID(7))
        C_MountJournal.SummonByID(8) -- not collected: nothing happens
        local none = select(4, C_MountJournal.GetMountInfoByID(7))
        C_MountJournal.SummonByID(7)
        local on = select(4, C_MountJournal.GetMountInfoByID(7))
        C_MountJournal.SummonByID(7)
        return J(n, #ids, ids[2], a, none, on, select(4, C_MountJournal.GetMountInfoByID(7)), (C_MountJournal.GetMountInfoByID(99)), (select(5, C_MountJournal.GetMountInfoByID(8))))
    end, FOREVER), "returned [2|2|8|Brown Horse|458|132261|false|true|0|true|false|nil|false|true|7|false|false|true|false|nil|false]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("azerite census: " .. toc .. " heart location and inactive state", function()
        T.eq(ok(9, function(ctx)
            local a, p = C_AzeriteItem, C_AzeriteEmpoweredItem
            local neck, bag = { equipmentSlotIndex = 2 }, { bagID = 0, slotIndex = 2 }
            local idle = J(a.HasActiveAzeriteItem(), p.IsHeartOfAzerothEquipped())
            ctx.state({ azerite = { location = neck, itemID = 5 } })
            local here = J(a.HasActiveAzeriteItem(), a.IsAzeriteItem(neck), a.IsAzeriteItem(bag), p.IsHeartOfAzerothEquipped())
            ctx.state({ azerite = false })
            return J(idle, here, a.HasActiveAzeriteItem(), a.IsAzeriteItem(neck))
        end, toc), "returned [false|false|true|true|false|true|false|false]")
    end)

    test("azerite census: " .. toc .. " power tiers, spec restrictions and item copies", function()
        T.eq(ok(9, function(ctx)
            local p = C_AzeriteEmpoweredItem
            local loc, other = { equipmentSlotIndex = 1 }, { bagID = 0, slotIndex = 1 }
            ctx.character({ equipment = { [1] = 92 }, bags = { [0] = { slots = { 92 } } } })
            ctx.state({ azerite = { location = { equipmentSlotIndex = 2 }, level = 4, respecCost = 150, canRespec = true,
                empoweredItems = { [92] = { tiers = { { unlockLevel = 3, azeritePowerIDs = { 11, 12 } },
                    { unlockLevel = 6, azeritePowerIDs = { 13 } } } } },
                powers = { [11] = { spellID = 88, specs = { { classID = 1, specID = 2 } },
                    text = { [0] = { name = "Base" }, [1] = { name = "Upgrade" } } } } } })
            local events = watch("AZERITE_EMPOWERED_ITEM_SELECTION_UPDATED")
            local tiers = p.GetAllTierInfoByItemID("item:92")
            tiers[1].azeritePowerIDs[1] = 0
            local info = J(p.GetAllTierInfo(loc)[1].azeritePowerIDs[1], p.GetPowerInfo(11).spellID,
                p.GetPowerText(loc, 11, 1).name, p.GetSpecsForPower(11)[1].specID, p.IsPowerAvailableForSpec(11, 2),
                p.IsPowerAvailableForSpec(11, 3), p.IsAzeritePreviewSourceDisplayable(92), p.IsAzeriteEmpoweredItem(other))
            p.SetHasBeenViewed(loc)
            local selected = J(p.HasBeenViewed(loc), p.HasBeenViewed(other), p.CanSelectPower(loc, 13), p.SelectPower(loc, 11),
                p.IsPowerSelected(other, 11), p.SelectPower(loc, 12), p.HasAnyUnselectedPowers(loc), p.GetAzeriteEmpoweredItemRespecCost())
            p.ConfirmAzeriteEmpoweredItemRespec(loc)
            ctx.advance(0)
            return J(info, selected, p.IsPowerSelected(loc, 11), p.HasAnyUnselectedPowers(loc), #events)
        end, toc), "returned [11|88|Upgrade|2|true|false|true|true|true|false|false|true|false|false|false|150|false|true|2]")
    end)

    test("azerite census: " .. toc .. " milestones and pending activation are separate", function()
        T.eq(ok(9, function(ctx)
            local e = C_AzeriteEssence
            ctx.state({ azerite = { atForge = true, level = 3, essences = {
                { ID = 7, unlocked = true, valid = true }, { ID = 8, unlocked = true, valid = false }, { ID = 9, unlocked = false } },
                milestones = { { ID = 40, slot = 0, requiredLevel = 3, canUnlock = true }, { ID = 42, requiredLevel = 4, canUnlock = true } },
                milestoneSpells = { [42] = 90 }, essenceLinks = { [7] = { [2] = "Rank2" } } } })
            local events = watch("AZERITE_ESSENCE_ACTIVATED", "AZERITE_ESSENCE_MILESTONE_UNLOCKED", "AZERITE_ESSENCE_FORGE_CLOSE")
            e.SetPendingActivationEssence(7)
            local before = J(e.GetPendingActivationEssence(), e.HasPendingActivationEssence(), e.HasNeverActivatedAnyEssences(),
                e.CanActivateEssence(7, 40), e.GetNumUnlockedEssences(), e.GetNumUsableEssences(), e.GetEssenceHyperlink(7, 2))
            e.UnlockMilestone(42)
            e.UnlockMilestone(40)
            local a = J(e.GetMilestoneInfo(42).unlocked == true, e.GetMilestoneSpell(42), e.CanActivateEssence(8, 40), e.CanActivateEssence(7, 40))
            e.ActivateEssence(7, 40)
            local b = J(e.HasNeverActivatedAnyEssences(), e.CanDeactivateEssence(40), e.GetMilestoneEssence(40), e.HasPendingActivationEssence())
            e.CloseForge()
            ctx.advance(0)
            return J(before, a, b, e.IsAtForge(), #events, events[2])
        end, toc), "returned [7|true|true|false|2|1|Rank2|false|90|false|true|false|true|7|false|false|3|AZERITE_ESSENCE_ACTIVATED|0|7]")
    end)

    test("azerite census: " .. toc .. " unavailable changes preserve slots", function()
        T.eq(ok(9, function(ctx)
            local e = C_AzeriteEssence
            ctx.state({ azerite = { canActivate = false, essences = { { ID = 5, valid = true, unlocked = true } },
                milestones = { { ID = 2, slot = 1, unlocked = true } }, slotted = { [2] = 7 } } })
            e.SetPendingActivationEssence(5)
            e.ClearPendingActivationEssence()
            e.ActivateEssence(5, 2)
            return J(e.HasPendingActivationEssence(), e.HasNeverActivatedAnyEssences(), e.GetMilestoneEssence(2),
                e.GetMilestoneInfo(9) == nil, e.GetNumUsableEssences())
        end, toc), "returned [false|false|7|true|1]")
    end)
end

test("bar-capi state: loss of control, loot history, engraving, keystone, azerite and the scenario read their lists", function()
    T.eq(ok(9, function(ctx)
        local idle = J(C_LossOfControl.GetActiveLossOfControlDataCount(), C_LossOfControl.GetActiveLossOfControlData(1), C_LootHistory.GetNumItems(), C_LootHistory.GetItem(1),
            C_Engraving.GetRuneForEquipmentSlot(5), C_MythicPlus.GetOwnedKeystoneLevel(), C_MythicPlus.GetOwnedKeystoneChallengeMapID(), C_AzeriteItem.FindActiveAzeriteItem(),
            C_AzeriteItem.IsAzeriteItemAtMaxLevel(), C_Scenario.GetStepInfo(), C_ScenarioInfo.GetCriteriaInfo(1))
        ctx.state({ lossOfControl = { { locType = "STUN", displayText = "Stunned", duration = 4 } },
            lootHistory = { { rollID = 5, itemLink = "[Sword]", players = { { name = "Ann", class = "MAGE", rollType = 1, roll = 90, isWinner = true }, { name = "Me", isMe = true } }, winnerIdx = 1, isDone = true } },
            engravings = { enabled = true, [5] = { name = "Rune", equipmentSlot = 5 } }, keystone = { mapID = 375, level = 12 },
            azerite = { level = 50, xp = 10, totalLevelXP = 100 },
            scenario = { name = "Brawl", currentStage = 2, numStages = 3, criteria = { { description = "Kill", completed = false, quantity = 1, totalQuantity = 5 } } } })
        local loc, loot = C_LossOfControl.GetActiveLossOfControlData(1), J(C_LootHistory.GetItem(1))
        return idle .. "#" .. J(C_LossOfControl.GetActiveLossOfControlDataCount(), loc.locType, C_LootHistory.GetNumItems(), loot, J(C_LootHistory.GetPlayerInfo(1, 1)), J(C_LootHistory.GetPlayerInfo(1, 2)),
            C_Engraving.IsEngravingEnabled(), C_Engraving.GetRuneForEquipmentSlot(5).name, C_MythicPlus.GetOwnedKeystoneLevel(), C_MythicPlus.GetOwnedKeystoneChallengeMapID(),
            type(C_AzeriteItem.FindActiveAzeriteItem()), C_AzeriteItem.IsAzeriteItemAtMaxLevel(), J(C_AzeriteItem.GetAzeriteItemXPInfo()), C_AzeriteItem.GetPowerLevel(), C_AzeriteItem.IsAzeriteItemEnabled(),
            J(C_Scenario.GetStepInfo()), C_ScenarioInfo.GetCriteriaInfo(1).totalQuantity, C_ScenarioInfo.GetCriteriaInfo(2))
    end, ERA), "returned [0|nil|0|nil|nil|0|0|nil|false|nil|nil#1|STUN|1|5|[Sword]|2|true|1|false|Ann|MAGE|1|90|true|false|Me|nil|nil|nil|false|true|true|Rune|12|375|table|true|10|100|50|true|Brawl|2|3|0|false|false|false|0|0|5|nil]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("challenge seasons: " .. toc .. " week, season, rewards and score stay distinct", function()
        T.eq(ok(9, function(ctx)
            local p = C_MythicPlus
            ctx.state({ challenge = { season = 9, displaySeason = 3, milestoneSeason = 10, rewardSeason = 8,
                seasonScores = { [8] = 920, [9] = 400 }, history = {
                    { season = 9, thisWeek = true, completed = true, level = 6, mapChallengeModeID = 4, durationSec = 300 },
                    { season = 9, thisWeek = true, completed = true, level = 6, mapChallengeModeID = 4, durationSec = 250, affixIDs = { 9 } },
                    { season = 9, thisWeek = true, completed = false, level = 12, mapChallengeModeID = 4 },
                    { season = 8, thisWeek = true, completed = true, level = 10, mapChallengeModeID = 4 },
                    { season = 9, lastWeek = true, completed = true, level = 7, mapChallengeModeID = 5 },
                }, rewards = { [6] = { weekly = 100, endOfRun = 90, sequence = 2 }, [8] = { weekly = 110 } } } })
            local a = J(p.GetCurrentSeason(), p.GetCurrentUIDisplaySeason(), J(p.GetCurrentSeasonValues()),
                J(p.GetSeasonBestMythicRatingFromThisExpansion()), p.GetLastWeeklyBestInformation())
            local duration, level, _, affixes = p.GetWeeklyBestForMap(4)
            affixes[1] = 0
            local b = J(duration, level, (select(4, p.GetWeeklyBestForMap(4)))[1], p.GetEndOfRunGearSequenceLevel(6),
                p.GetRewardLevelForDifficultyLevel(6))
            p.RequestRewards()
            local c = J(p.GetRewardLevelFromKeystoneLevel(6), p.GetWeeklyChestRewardLevel())
            ctx.state({ challenge = false })
            return J(a, b, c, p.GetCurrentUIDisplaySeason(), p.GetLastWeeklyBestInformation() == nil)
        end, toc), "returned [9|3|3|10|8|920|8|5|7|250|6|9|2|100|90|100|6|100|110|8|nil|true]")
    end)
end

test("weekly rewards: read only preview never grants a claim", function()
    T.eq(ok(9, function(ctx)
        local w = C_WeeklyRewards
        ctx.state({ challenge = { weekly = { available = true, generated = true, activities = {
            { id = 7, claimID = 80, rewards = { { id = 12 } } } } } } })
        w.OnUIInteract()
        w.ClaimReward(80)
        return J(w.HasInteraction(), w.CanClaimRewards(), w.HasAvailableRewards(), w.HasGeneratedRewards(),
            w.GetActivities()[1].claimID)
    end, FOREVER), "returned [false|false|true|true|80]")
end)

test("weekly rewards: claim ID consumes the entire choice once", function()
    T.eq(ok(9, function(ctx)
        local w = C_WeeklyRewards
        ctx.state({ challenge = { weekly = { interaction = true, available = true, current = false,
            activities = { { id = 7, claimID = 80, rewards = { { id = 12 } } },
                { id = 8, claimID = 81, rewards = { { id = 13 } } } } } } })
        w.OnUIInteract()
        ctx.advance(0)
        local events = watch("WEEKLY_REWARDS_UPDATE")
        w.ClaimReward(7)
        local before = J(w.CanClaimRewards(), w.AreRewardsForCurrentRewardPeriod(), w.HasGeneratedRewards())
        w.ClaimReward(80)
        w.ClaimReward(81)
        ctx.advance(0)
        w.CloseInteraction()
        return J(before, #events, w.HasInteraction(), w.HasAvailableRewards(), w.CanClaimRewards(),
            w.GetActivities()[2].claimID, #w.GetActivities()[1].rewards)
    end, FOREVER), "returned [true|false|true|1|false|false|false|nil|0]")
end)

test("weekly rewards: independent tier, encounter, example and progress records", function()
    T.eq(ok(9, function(ctx)
        local w = C_WeeklyRewards
        ctx.state({ challenge = { weekly = { activities = { { type = 2, id = 3 }, { type = 1, id = 7 } },
            examples = { [7] = { "Example", "Upgrade" } }, items = { [45] = "Reward" },
            encounters = { [1] = { [2] = { { encounterID = 50 } } } }, difficulty = { [11] = 8 },
            progress = { [1] = { { numPoints = 3 }, { numPoints = 1 } } },
            combined = { [1] = { { numPoints = 4 } } }, conquest = { progress = 15 } } } })
        local row = w.GetActivities(1)[1]
        row.id = 9
        return J(w.GetActivities(1)[1].id, #w.GetActivities(), w.GetActivityEncounterInfo(1, 2)[1].encounterID,
            select("#", w.GetActivityEncounterInfo(2, 1)), w.GetDifficultyIDForActivityTier(11),
            w.GetItemHyperlink(45), J(w.GetExampleRewardItemHyperlinks(7)), w.GetSortedProgressForActivity(1, true)[1].numPoints,
            #w.GetSortedProgressForActivity(1, false), w.GetConquestWeeklyProgress().progress)
    end, FOREVER), "returned [7|2|50|0|8|Reward|Example|Upgrade|4|2|15]")
end)

test("weekly rewards: season caps, missing data and completed current runs", function()
    T.eq(ok(9, function(ctx)
        local w = C_WeeklyRewards
        ctx.state({ challenge = { season = 9, rewards = { [5] = { weekly = 50 }, [6] = { weekly = 50 }, [7] = { weekly = 55 } },
            history = { { completed = true, thisWeek = true, season = 9, level = 5 },
            { completed = true, thisWeek = true, season = 8 }, { completed = false, thisWeek = true }, { completed = true, lastWeek = true } },
            weekly = { heroic = 3, mythic = 2, increases = { [11] = { [2] = { tier = 13, level = 3, itemLevel = 50 } } },
                retired = true, retirementMessage = "final" } } })
        return J(J(w.GetNumCompletedDungeonRuns()), J(w.GetNextActivitiesIncrease(11, 2)),
            J(C_MythicPlus.GetWeeklyChestRewardLevel()), J(w.GetNextMythicPlusIncrease(5)),
            J(w.GetNextMythicPlusIncrease(7)), J(w.GetNextMythicPlusIncrease(99)),
            w.IsWeeklyChestRetired(), w.ShouldShowRetirementMessage(), w.ShouldShowFinalRetirementMessage())
    end, FOREVER), "returned [3|2|1|true|13|3|50|5|50|55|7|true|7|55|true|nil|nil|false|nil|nil|true|false|true]")
end)

test("soulbind census: covenant ownership, locks and activation", function()
    T.eq(ok(9, function(ctx)
        local s = C_Soulbinds
        ctx.state({ progression = { covenantID = 3, covenants = { { ID = 3 } }, soulbinds = {
            [4] = { covenantID = 2, unlocked = true }, [5] = { covenantID = 3, unlocked = false, playerConditionReason = "Locked" },
            [6] = { covenantID = 3, unlocked = true } }, soulbindSpecs = { [6] = { 12 } } } })
        local events = watch("SOULBIND_ACTIVATED")
        local can, reason = s.CanActivateSoulbind(5)
        s.ActivateSoulbind(4)
        local before = s.GetActiveSoulbindID()
        s.ActivateSoulbind(6)
        ctx.advance(0)
        return J(can, reason, before, s.GetActiveSoulbindID(), s.GetSpecsAssignedToSoulbind(6)[1], #events, events[1])
    end, FOREVER), "returned [false|Locked|0|6|12|1|SOULBIND_ACTIVATED|6]")
end)

test("soulbind census: collection filters, ranks, links and item cursor", function()
    T.eq(ok(9, function(ctx)
        local s = C_Soulbinds
        ctx.character({ cursor = { type = "item", id = 77 } })
        ctx.state({ progression = { conduits = { [3] = { conduitID = 3, conduitType = 0, conduitRank = 2, conduitItemID = 77 },
            [4] = { conduitID = 4, conduitType = 2 } }, conduitVirtualIDs = { [12] = 3 },
            conduitLinks = { [3] = { [2] = "conduit:3:2" } }, conduitQualities = { [3] = { [2] = 4 } } } })
        local rows = s.GetConduitCollection(0)
        rows[1].conduitRank = 99
        local a = J(s.GetConduitCollectionCount(), #rows, s.GetConduitRank(3), s.GetConduitHyperlink(3, 2),
            s.GetConduitQuality(3, 2), s.IsItemConduitByItemInfo("item:77:0"), s.IsItemConduitByItemInfo(1),
            s.GetConduitCollectionDataAtCursor().conduitID, s.GetConduitCollectionDataByVirtualID(12).conduitID)
        ClearCursor()
        return J(a, s.GetConduitCollectionDataAtCursor() == nil)
    end, FOREVER), "returned [2|1|2|conduit:3:2|4|true|false|3|3|true]")
end)

test("soulbind census: move a conduit, distinguish display from installed, commit one tree", function()
    T.eq(ok(9, function(ctx)
        local s, tx = C_Soulbinds, Enum.SoulbindConduitTransactionType
        ctx.state({ progression = { soulbindForge = true, conduits = { [2] = { conduitType = 0, conduitRank = 4 } },
            soulbinds = { [7] = { tree = { editable = true, nodes = {
                { ID = 11, conduitType = 0, state = 3, conduitID = 2 }, { ID = 12, conduitType = 0, state = 1 } } } },
                [8] = { tree = { editable = true, nodes = { { ID = 13, conduitType = 0, state = 3 } } } } } } })
        s.ModifyNode(12, 2, tx.Install)
        local duplicate = s.HasAnyPendingConduits()
        s.ModifyNode(11, 2, tx.Uninstall)
        s.ModifyNode(12, 2, tx.Install)
        s.ModifyNode(13, 2, tx.Install)
        local a = J(duplicate, s.FindNodeIDActuallyInstalled(7, 2), s.FindNodeIDAppearingInstalled(7, 2),
            s.FindNodeIDPendingUninstall(7, 2), s.FindNodeIDPendingInstall(7, 2), s.IsUnselectedConduitPendingInSoulbind(7),
            s.GetConduitDisplayed(11), s.GetInstalledConduitID(11), s.GetConduitIDPendingInstall(12))
        local events = watch("SOULBIND_CONDUIT_INSTALLED")
        s.CommitPendingConduitsInSoulbind(7)
        ctx.advance(0)
        return J(a, s.IsConduitInstalled(11), s.IsConduitInstalledInSoulbind(7, 2), s.GetNode(12).conduitRank,
            s.HasPendingConduitsInSoulbind(7), s.HasPendingConduitsInSoulbind(8), #events)
    end, FOREVER), "returned [false|11|12|11|12|true|0|2|2|false|true|4|false|true|1]")
end)

test("soulbind census: branch choice, undo, invalid sockets and closing forge", function()
    T.eq(ok(9, function(ctx)
        local s = C_Soulbinds
        ctx.state({ progression = { soulbindForge = true, conduits = { [2] = { conduitType = 0 }, [3] = { conduitType = 2 } },
            soulbinds = { [7] = { treeID = 55, tree = { editable = true, nodes = {
                { ID = 11, row = 2, state = 3 }, { ID = 12, row = 2, conduitType = 0, state = 2 } } } } } } })
        s.SelectNode(12)
        local tree = s.GetTree(55)
        tree.nodes[1].state = 99
        s.ModifyNode(12, 3, 0)
        local a = J(s.GetNode(11).state, s.GetNode(12).state, s.CanSwitchActiveSoulbindTreeBranch(), s.HasAnyPendingConduits())
        s.ModifyNode(12, 2, 0)
        local pending = s.IsNodePendingModify(12)
        s.UnmodifyNode(12)
        local undone = s.HasAnyPendingConduits()
        s.ModifyNode(12, 2, 0)
        s.CloseUI()
        s.CommitPendingConduitsInSoulbind(7)
        return J(a, pending, undone, s.CanModifySoulbind(), s.HasAnyPendingConduits(), s.HasAnyInstalledConduitInSoulbind(7),
            (s.CanResetConduitsInSoulbind(7)))
    end, FOREVER), "returned [1|3|true|false|true|false|false|false|false|false]")
end)

test("challenge seasons: Era zero-based rewards and map-specific leaderboards", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChallengeMode
        ctx.state({ challenge = { enabled = true, maps = { [12] = { guildBest = { durationMs = 45 }, realmBest = { durationMs = 30 },
            seasonTimes = { medal = 1, bestTime = 32 }, medalRewards = { { { itemID = 19, name = "Medal", iconID = 5, quantity = 3, isCurrency = true } } },
            leaderboards = { [8] = { [1] = { { rank = 2 } } } } } } } })
        local got = watch("CHALLENGE_MODE_LEADERBOARD_RESULT")
        c.RequestChallengeModeLeaderboard(12, 8, 1)
        ctx.advance(0)
        local row = c.GetChallengeGuildBestTimeInfo(12)
        row.durationMs = 0
        return J(c.IsChallengeModeEnabled(), J(c.GetChallengeBestTime(12)), c.GetChallengeRealmBestTimeInfo(12).durationMs,
            C_MythicPlus.GetSeasonTimesForMap(12).medal, #got, c.GetNumMedals(12), c.GetNumChallengeMapRewards(12, 1),
            c.GetChallengeMapRewardInfo(12, 1, 0))
    end, ERA), "returned [true|45|30|30|1|1|1|1|19|Medal|5|3|true]")
end)

test("challenge seasons: Forever warning clock resets with the active challenge", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChallengeMode
        ctx.state({ challenge = { active = { mapID = 17, startTime = 10, leaverWarningSeconds = 3 } } })
        ctx.advance(1)
        local a = J(c.GetStartTime(), c.GetLeaverPenaltyWarningTimeLeft())
        ctx.advance(3)
        ctx.state({ challenge = false })
        return J(a, c.GetStartTime(), c.GetLeaverPenaltyWarningTimeLeft())
    end, FOREVER), "returned [10|2|0|0]")
end)

test("bar-capi state: the keystone is slotted into the challenge mode frame, maps and affixes answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("CHALLENGE_MODE_KEYSTONE_SLOTTED")
        local idle = J(C_ChallengeMode.IsChallengeModeActive(), (C_ChallengeMode.GetActiveChallengeMapID()), C_ChallengeMode.HasSlottedKeystone(), C_ChallengeMode.GetOverallDungeonScore(), #C_ChallengeMode.GetMapTable(), (C_ChallengeMode.GetMapUIInfo(1)))
        ctx.state({ keystone = { mapID = 375, level = 12, affixes = { 9 } }, challenge = { maps = { [375] = { name = "Mists", timeLimit = 1800, texture = 5, backgroundTexture = 6 }, [376] = { name = "Wake" } },
            affixes = { [9] = { name = "Tyrannical", description = "More", fileDataID = 77 } }, score = 1234 } })
        C_ChallengeMode.SlotKeystone()
        ctx.advance(0)
        local mid = J(C_ChallengeMode.HasSlottedKeystone(), C_ChallengeMode.GetOverallDungeonScore(), #C_ChallengeMode.GetMapTable(), J(C_ChallengeMode.GetMapUIInfo(375)), J(C_ChallengeMode.GetAffixInfo(9)),
            (C_ChallengeMode.GetSlottedKeystoneInfo()), #select(2, C_ChallengeMode.GetSlottedKeystoneInfo()), select(3, C_ChallengeMode.GetSlottedKeystoneInfo()), table.concat(got, ","), C_ChallengeMode.IsChallengeModeActive())
        ctx.state({ challenge = { active = { mapID = 375, level = 12, affixes = { 9 }, wasEnergized = true } } })
        local level, affixes, energized = C_ChallengeMode.GetActiveKeystoneInfo()
        return idle .. "#" .. mid .. "#" .. J(C_ChallengeMode.IsChallengeModeActive(), C_ChallengeMode.GetActiveChallengeMapID(), level, affixes[1], energized, C_ChallengeMode.HasSlottedKeystone())
    end, FOREVER), "returned [false|nil|false|0|0|nil#true|1234|2|Mists|375|1800|5|6|0|Tyrannical|More|77|375|1|12|CHALLENGE_MODE_KEYSTONE_SLOTTED|375|false#true|375|12|9|true|false]")
end)

test("bar-capi state: Battle.net friends answer by index, id and guid, and a whisper needs a friend", function()
    T.eq(ok(9, function(ctx)
        local idle = J((C_BattleNet.GetFriendAccountInfo(1)), C_BattleNet.GetFriendNumGameAccounts(1), C_BattleNet.SendWhisper(1, "hi"))
        ctx.state({ bnet = { friends = { { account = { bnetAccountID = 5, accountName = "Ann#1", battleTag = "Ann#1" },
            gameAccounts = { { gameAccountID = 50, characterName = "Annchar", playerGuid = "Player-1" }, { gameAccountID = 51, characterName = "Alt", playerGuid = "Player-2" } } } } },
            friends = { { guid = "Player-9", name = "Bob", connected = true }, { guid = "Player-8", name = "Cy" } } })
        local a = C_BattleNet.GetFriendAccountInfo(1)
        a.battleTag = "changed"
        return idle .. "#" .. J(C_BattleNet.GetFriendAccountInfo(1).battleTag, C_BattleNet.GetFriendNumGameAccounts(1), C_BattleNet.GetFriendGameAccountInfo(1, 2).characterName, C_BattleNet.GetFriendGameAccountInfo(1, 3),
            C_BattleNet.GetAccountInfoByID(5).accountName, C_BattleNet.GetAccountInfoByID(6), C_BattleNet.GetGameAccountInfoByID(51).characterName, C_BattleNet.GetGameAccountInfoByGUID("Player-1").gameAccountID,
            C_BattleNet.GetGameAccountInfoByGUID("x"), C_BattleNet.SendWhisper(5, "hi"), C_BattleNet.SendWhisper(6, "hi"), ctx.state().whispers[1].text,
            C_FriendList.GetFriendInfoByIndex(1).name, C_FriendList.GetFriendInfoByIndex(1).connected, C_FriendList.GetFriendInfoByIndex(2).connected, (C_FriendList.GetFriendInfoByIndex(3)))
    end, FOREVER), "returned [nil|0|false#Ann#1|2|Alt|nil|Ann#1|nil|Alt|50|nil|true|false|hi|Bob|true|false|nil]")
end)

test("travel fixture: flight master slots, route legs and early landing use the same nodes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local state = Enum.FlightPathState
            local events = watch("TAXIMAP_OPENED", "TAXIMAP_CLOSED")
            ctx.character({ money = 19, location = { mapID = 1411, taxiMapID = 1414, flyable = true, maps = { [1414] = { taxiNodes = {
                { nodeID = 10, slotIndex = 1, name = "A", position = { x = .1, y = .2 }, state = state.Current },
                { nodeID = 20, slotIndex = 2, name = "B", position = { x = .4, y = .5 }, state = state.Reachable, cost = 10 },
                { nodeID = 30, slotIndex = 3, name = "C", position = { x = .7, y = .8 }, state = state.Reachable,
                    route = { 1, 2, 3 }, cost = 20, legSeconds = 3 },
                { nodeID = 40, slotIndex = 4, name = "D", state = state.Unreachable } } } } } })
            local a = J(GetTaxiMapID(), NumTaxiNodes(), TaxiNodeName(2), TaxiNodeGetType(1), TaxiNodeGetType(3), TaxiNodeGetType(4),
                J(TaxiNodePosition(2)), GetNumRoutes(3), TaxiGetNodeSlot(3, 2, true), TaxiGetNodeSlot(3, 2, false),
                TaxiGetDestX(3, 1), TaxiGetDestY(3, 2), TaxiNodeCost(3), TaxiIsDirectFlight(2), IsFlyableArea())
            TakeTaxiNode(4)
            TakeTaxiNode(3)
            local b = J(GetMoney(), UnitOnTaxi("player"), #events)
            ctx.character({ money = 30 })
            TakeTaxiNode(3)
            TakeTaxiNode(3)
            local c = J(GetMoney(), UnitOnTaxi("player"), NumTaxiNodes(), #C_TaxiMap.GetTaxiNodesForMap(1414))
            TaxiRequestEarlyLanding()
            ctx.advance(3)
            return J(a, b, c, UnitOnTaxi("player"), ctx.character().location.taxiNodeID, table.concat(events, ","))
        end, client), "returned [1414|4|B|CURRENT|REACHABLE|UNREACHABLE|0.4|0.5|2|2|3|0.4|0.8|20|true|true|19|false|1|10|true|0|4|false|20|TAXIMAP_OPENED|1,TAXIMAP_CLOSED]")
    end
end)

test("travel fixture: normal arrival, closing the taxi window and replacing a flight", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local spec = { mapID = 1411, taxiMapID = 1411, maps = { [1411] = { taxiNodes = {
                { nodeID = 5, state = 0 }, { nodeID = 6, state = 1, cost = 0, legSeconds = 2, position = { x = .6, y = .8 } } } } } }
            ctx.character({ location = spec })
            CloseTaxiMap()
            TakeTaxiNode(2)
            local a = J(UnitOnTaxi("player"), NumTaxiNodes(), GetNumRoutes(9))
            ctx.character({ location = spec })
            TakeTaxiNode(2)
            ctx.advance(2)
            local b = J(ctx.character().location.taxiNodeID, UnitOnTaxi("player"), C_Map.GetPlayerMapPosition(1411, "player").x)
            ctx.character({ location = spec })
            TakeTaxiNode(2)
            ctx.character({ location = { mapID = 1412 } })
            ctx.advance(3)
            return J(a, b, C_Map.GetBestMapForUnit("player"), ctx.character().location.taxiNodeID, IsFlyableArea())
        end, client), "returned [false|0|0|6|false|0.6|1412|nil|false]")
    end
end)

test("travel fixture: explored rectangles, minimap texture and regional map data", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ location = { mapID = 1411, poiTextureCoords = { [9] = { .1, .2, .3, .4 } }, maps = {
                [1411] = { explored = { { left = 0, right = .5, top = .2, bottom = .6, areaID = 4 },
                    { left = .25, right = .75, top = .3, bottom = .9, areaID = 5 } } } } } })
            local read = C_MapExplorationInfo.GetExploredAreaIDsAtPosition
            local here = { x = .3, y = .5 }
            return J(table.concat(read(1411, here), ","), read(1412, here) == nil, read(1411, { x = .8, y = .5 }) == nil,
                J(C_Minimap.GetPOITextureCoords(9)), C_Minimap.GetPOITextureCoords(99) == nil)
        end, client), "returned [4,5|true|true|0.1|0.2|0.3|0.4|true]")
    end
end)

test("travel fixture: waypoint links round trip and the map reads local data", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ location = { mapID = 1411, maps = { [1411] = { digSites = { { researchSiteID = 9, position = { x = .1, y = .2 } } },
            zoneAbilities = { { spellID = 42 } } } } } })
        C_Map.SetUserWaypoint({ uiMapID = 1411, position = { x = .125, y = .75 } })
        local link = C_Map.GetUserWaypointHyperlink()
        C_Map.ClearUserWaypoint()
        local p = C_Map.GetUserWaypointFromHyperlink(link)
        local site = C_ResearchInfo.GetDigSitesForMap(1411)[1]
        C_Map.OpenWorldMap(1411)
        local a = J(WorldMapFrame:IsShown(), WorldMapFrame:GetMapID(), p.uiMapID, J(p.position:GetXY()), site.researchSiteID, J(site.position:GetXY()))
        ToggleWorldMap()
        return J(a, WorldMapFrame:IsShown(), C_ZoneAbility.GetActiveAbilities()[1].spellID, C_Map.GetUserWaypointFromHyperlink("worldmap:bad") == nil,
            C_Map.GetUserWaypointHyperlink() == nil)
    end, FOREVER), "returned [true|1411|1411|0.125|0.75|9|0.1|0.2|false|42|true|true]")
end)

test("dialog fixture: gossip uses orderIndex and interactions honor the requested type", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local g, api, kinds = C_GossipInfo, C_PlayerInteractionManager, Enum.PlayerInteractionType
            local events = watch("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
            ctx.character({ gossip = { text = "Hello", options = { { gossipOptionID = 7, orderIndex = 4 }, { gossipOptionID = 8 } } },
                questgiver = { greeting = "Listen" }, interaction = { type = kinds.Binder, replacing = true } })
            g.SelectOptionByIndex(4, "Inn", true)
            g.SelectOptionByIndex(7)
            local picked = ctx.character().gossip.selected
            api.ClearInteraction(kinds.Gossip)
            local a = J(g.GetText(), GetGreetingText(), picked.id, picked.text, picked.confirmed, api.IsReplacingUnit(), api.IsInteractingWithNpcOfType(kinds.Binder))
            api.ConfirmationInteraction(kinds.Binder)
            g.SelectOptionByIndex(1)
            local b = J(ctx.character().interaction.confirmed, ctx.character().gossip.selected.id)
            GossipFrame.gossipOptions = g.GetOptions()
            GossipFrame:Show()
            SelectGossipOption(1)
            assert(ctx.character().gossip.selected.id == 7)
            GossipFrame:Hide()
            api.ClearInteraction()
            api.ClearInteraction()
            return J(a, b, api.IsReplacingUnit(), #events)
        end, client), "returned [Hello|Listen|7|Inn|true|true|true|true|8|false|2]")
    end
end)

test("dialog fixture: a player choice accepts enabled response IDs and respects keep-open", function()
    T.eq(ok(9, function(ctx)
        local api = C_PlayerChoice
        local events = watch("PLAYER_CHOICE_UPDATE", "PLAYER_CHOICE_CLOSE")
        local choice = { choiceID = 1, questionText = "Choose", keepOpenAfterChoice = true, options = {
            { id = 9, buttons = { { id = 21, disabled = true }, { id = 22 } } } } }
        ctx.character({ interaction = { type = Enum.PlayerInteractionType.PlayerChoice, choice = choice } })
        local info = api.GetCurrentPlayerChoiceInfo()
        info.options[1].buttons[1].disabled = false
        api.SendPlayerChoiceResponse(9)
        api.SendPlayerChoiceResponse(21)
        local a = J(api.GetCurrentPlayerChoiceInfo().questionText, ctx.character().interaction.responseID)
        api.SendPlayerChoiceResponse(22)
        local b = J(ctx.character().interaction.responseID, api.GetCurrentPlayerChoiceInfo().choiceID)
        api.OnUIClosed()
        api.OnUIClosed()
        choice.keepOpenAfterChoice = false
        ctx.character({ interaction = { type = Enum.PlayerInteractionType.PlayerChoice, choice = choice } })
        api.SendPlayerChoiceResponse(22)
        return J(a, b, api.GetCurrentPlayerChoiceInfo() == nil, table.concat(events, ","))
    end, FOREVER), "returned [Choose|nil|22|1|true|PLAYER_CHOICE_UPDATE,PLAYER_CHOICE_CLOSE,PLAYER_CHOICE_UPDATE,PLAYER_CHOICE_CLOSE]")
end)

test("dialog fixture: quest headers, sharing, reward preload and client completion identifiers", function()
    local function run(ctx)
        local events = watch("QUEST_COMPLETE")
        ctx.character({ player = { questTrivialRange = 8 }, group = { members = { { name = "A" } } }, quests = {
            { title = "Hidden", header = true, collapsed = true }, { title = "Old", id = 51 },
            { title = "Town", header = true }, { title = "Return", id = 77, pushable = true, complete = true, rewardData = false } } })
        QuestLogPushQuest(3)
        QuestLogPushQuest(9)
        local a = J(GetQuestSortIndex(3), ctx.character().quests.pushedID, HaveQuestRewardData(77))
        C_TaskQuest.RequestPreloadRewardData(77)
        ctx.advance(0)
        local range = GetQuestGreenRange and GetQuestGreenRange() or C_QuestLog.GetTrivialRange()
        ShowQuestComplete(GetQuestGreenRange and 3 or 77)
        return J(a, HaveQuestRewardData(77), range, GetQuestID(), #events)
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, run, client), "returned [2|77|false|true|8|77|1]") end
end)

test("adventure guides: map offers and zone choices track the quest giver and disappear on acceptance", function()
    T.eq(ok(9, function(ctx)
        local a = C_AdventureMap
        ctx.character({ questgiver = { available = {
            { id = 6, title = "Town" },
            { id = 7, adventure = true, title = "Scout", description = "Visit", frequency = 2, isTrivial = true,
                normalizedX = .2, normalizedY = .5, insetIndex = 1, portraitInfo = { name = "Captain", portraitDisplayID = 41 } },
            { id = 9, title = "North", adventure = true, zoneChoice = true, textureKit = "ice", name = "North", zoneDescription = "Cold",
                normalizedX = .1, normalizedY = .6 },
        } } })
        assert(a.GetNumQuestOffers() == 1 and a.GetNumZoneChoices() == 1)
        assert(J(a.GetQuestOfferInfo(1)) == "7|true|2|false|Scout|Visit|0.2|0.5|1")
        assert(J(a.GetZoneChoiceInfo(1)) == "9|ice|North|Cold|0.1|0.6")
        assert(not a.GetQuestOfferInfo(2) and not a.GetZoneChoiceInfo(0) and not a.GetQuestPortraitInfo(6))
        a.GetQuestPortraitInfo(7).name = "Changed"
        assert(a.GetQuestPortraitInfo(7).name == "Captain")
        a.StartQuest(7)
        assert(a.GetNumQuestOffers() == 0 and not a.GetQuestPortraitInfo(7) and a.GetNumZoneChoices() == 1)
        a.StartQuest(9)
        return J(a.GetNumZoneChoices(), C_QuestLog.IsOnQuest(7), C_QuestLog.IsOnQuest(9), GetNumAvailableQuests())
    end, FOREVER), "returned [0|true|true|1]")
end)

test("adventure guides: map insets use one-based detail tiles and close only once", function()
    T.eq(ok(9, function(ctx)
        local a = C_AdventureMap
        local got = watch("ADVENTURE_MAP_OPEN", "ADVENTURE_MAP_CLOSE")
        ctx.state({ adventureMap = { mapID = 91, textureKit = "snow", followerTypeID = 3, insets = {
            { mapID = 17, title = "Fort", description = "Go", collapsedIcon = 234, areaTableID = 6,
                detailTiles = { 71, 84 }, normalizedX = .5, normalizedY = .7 },
        } } })
        assert(a.GetMapID() == 91 and a.GetAdventureMapTextureKit() == "snow" and a.GetNumMapInsets() == 1)
        assert(J(a.GetMapInsetInfo(1)) == "17|Fort|Go|234|6|2|0.5|0.7")
        assert(a.GetMapInsetDetailTileInfo(1, 2) == 84 and not a.GetMapInsetDetailTileInfo(2, 1))
        assert(not a.GetMapInsetInfo(0) and not a.GetMapInsetDetailTileInfo(1, 3))
        a.Close()
        a.Close()
        return J(a.GetMapID(), a.GetNumMapInsets(), table.concat(got, ","))
    end, FOREVER), "returned [nil|0|ADVENTURE_MAP_OPEN|3,ADVENTURE_MAP_CLOSE]")
end)

test("adventure guides: three journal slots refresh in place and use zero-based primary offsets", function()
    T.eq(ok(9, function(ctx)
        local a, out = C_AdventureJournal, {}
        ctx.state({ adventureJournal = { canBeShown = true, newAdventureNotice = true, pages = {
            { { title = "One" }, { title = "Two" }, { title = "Main", reward = { itemIcon = 77 },
                action = "AJ_QUEST_LOG_OPEN", questID = 7, uiMapID = 9 } },
            { { title = "Dungeon", action = "AJ_DUNGEON_ACTION", lfgDungeonID = 24 } },
        } } })
        local got = watch("AJ_REFRESH_DISPLAY", "AJ_QUEST_LOG_OPEN", "AJ_DUNGEON_ACTION")
        assert(a.CanBeShown() and a.GetPrimaryOffset() == 0 and a.GetNumAvailableSuggestions() == 2)
        a.UpdateSuggestions()
        a.GetSuggestions(out)
        assert(#out == 3 and out[3].title == "Main" and not out[3].reward and not out[3].action)
        out[3].title = "Changed"
        a.GetReward(3).itemIcon = 66
        a.GetSuggestions(out)
        assert(out[3].title == "Main" and a.GetReward(3).itemIcon == 77)
        a.ActivateEntry(3)
        a.SetPrimaryOffset(1)
        a.SetPrimaryOffset(2)
        a.GetSuggestions(out)
        assert(a.GetPrimaryOffset() == 1 and #out == 1 and out[1].title == "Dungeon" and not a.GetReward(3))
        a.ActivateEntry(3)
        a.ActivateEntry(1)
        ctx.state({ adventureJournal = false })
        a.GetSuggestions(out)
        return J(#out, a.CanBeShown(), table.concat(got, ","))
    end, FOREVER), "returned [0|false|AJ_REFRESH_DISPLAY|true,AJ_QUEST_LOG_OPEN|7|9,AJ_REFRESH_DISPLAY|false,AJ_DUNGEON_ACTION|24]")
end)

test("adventure guides: missing evidence lowers confidence and invalid slot actions cannot dispatch", function()
    T.eq(withState(9, function(ctx, st)
        local a, chosen = C_AdventureJournal, {}
        st.onChosen = function(name) chosen[name] = true end
        local got = watch("AJ_PVP_ACTION", "AJ_OPEN_COLLECTIONS_ACTION", "AJ_RAID_ACTION", "PLAYER_LOGIN")
        assert(not a.CanBeShown() and chosen["C_AdventureJournal.CanBeShown"])
        assert(C_AdventureMap.GetNumMapInsets() == 0 and chosen["C_AdventureMap.GetNumMapInsets"])
        ctx.state({ adventureJournal = { pages = {
            { { action = "AJ_PVP_ACTION", battleMasterListID = 79 }, { action = "AJ_OPEN_COLLECTIONS_ACTION" },
                { action = "AJ_RAID_ACTION" }, { action = "AJ_RAID_ACTION", lfgDungeonID = 99, reward = { itemIcon = 4 } } },
            { { action = "PLAYER_LOGIN" }, { action = "AJ_RAID_ACTION", lfgDungeonID = 14 } },
        } } })
        for i = 1, 4 do a.ActivateEntry(i) end
        assert(not a.GetReward(4) and chosen["C_AdventureJournal.ActivateEntry"])
        a.SetPrimaryOffset(1)
        a.ActivateEntry(1)
        a.ActivateEntry(2)
        return table.concat(got, ",")
    end, FOREVER), "returned [AJ_PVP_ACTION|79,AJ_OPEN_COLLECTIONS_ACTION,AJ_RAID_ACTION|14]")
end)

test("dialog fixture: adventure map accepts a listed quest once and watches sort locally without changing log order", function()
    T.eq(ok(9, function(ctx)
        local api = C_AdventureMap
        ctx.character({ location = { mapID = 1411 }, quests = {
            { id = 70, title = "Far", watched = true, mapID = 1412, x = .5, y = .5 },
            { id = 71, title = "Near", watched = true, mapID = 1411, x = .2, y = .3 } },
            questgiver = { available = { { id = 99, title = "Explore", description = "Visit", objectiveText = "Scout", adventure = true } } } })
        local a = J(api.GetQuestInfo(99))
        api.StartQuest(999)
        api.StartQuest(99)
        api.StartQuest(99)
        C_QuestLog.SortQuestWatches()
        return J(a, C_QuestLog.GetNumQuestLogEntries(), C_QuestLog.IsOnQuest(99), C_QuestLog.GetQuestIDForQuestWatchIndex(1),
            C_QuestLog.GetQuestIDForLogIndex(1), GetQuestsOnMapCached(1411)[1].questID)
    end, FOREVER), "returned [Explore|Visit|Scout|3|true|71|70|71]")
end)

test("dialog fixture: deferred conversation is announced on release and cleared", function()
    T.eq(ok(9, function(ctx)
        local api = C_TalkingHead
        local got = watch("TALKINGHEAD_REQUESTED", "TALKINGHEAD_CLOSE")
        api.SetConversationsDeferred(true)
        ctx.character({ talkingHead = { displayInfo = 9, cameraID = 3, vo = 4, duration = 5, lineNumber = 1, numLines = 2,
            name = "Guard", text = "Halt", isNewTalkingHead = true, textureKit = "Stone" } })
        local a = #got
        api.SetConversationsDeferred(false)
        api.SetConversationsDeferred(false)
        local b = J(api.GetCurrentLineInfo())
        ctx.character({ talkingHead = false })
        return J(a, b, api.GetCurrentLineInfo() == nil, table.concat(got, ","))
    end, FOREVER), "returned [0|9|3|4|5|1|2|Guard|Halt|true|Stone|true|TALKINGHEAD_REQUESTED,TALKINGHEAD_CLOSE]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("map census: " .. toc .. " map art, levels and links are isolated by map", function()
        T.eq(ok(9, function(ctx)
            local m = C_Map
            ctx.character({ location = { fallbackMapID = 12, maps = { [9] = {
                backgroundAtlas = "Zone", helpTextPosition = 2, layerTextures = { { 123, 45 } }, hideIcons = false,
                levels = { playerMinLevel = 5, playerMaxLevel = 12 }, banners = { { name = "Banner" } },
                links = { { linkedUiMapID = 7, position = { x = 0.5, y = 0.75 } } } } } } })
            m.GetMapArtLayerTextures(9, 1)[1] = 99
            m.GetMapBannersForMap(9)[1].name = "edited"
            local link = m.GetMapLinksForMap(9)[1]
            m.RequestPreloadMap(9)
            return J(m.GetFallbackWorldMapID(), m.GetMapArtBackgroundAtlas(9), m.GetMapArtHelpTextPosition(9),
                m.GetMapArtLayerTextures(9, 1)[1], select("#", m.GetMapArtLayerTextures(9, 0)),
                m.GetMapBannersForMap(9)[1].name, link.linkedUiMapID, J(link.position:GetXY()), #m.GetMapLinksForMap(8),
                m.GetMapDisplayInfo(9), select("#", m.GetMapDisplayInfo(8)), J(m.GetMapLevels(9)),
                select("#", m.GetMapLevels(8)), ctx.character().location.preloaded[9])
        end, toc), "returned [12|Zone|2|123|0|Banner|7|0.5|0.75|0|false|0|5|12|0|0|0|true]")
    end)

    test("map census: " .. toc .. " hit regions preserve the complete texture tuple", function()
        T.eq(ok(9, function(ctx)
            local m = C_Map
            ctx.character({ location = { maps = { [8] = { highlights = { {
                left = 0.25, right = 0.5, top = 0, bottom = 1, fileDataID = 2, atlasID = "Zone",
                texturePercentageX = 3, texturePercentageY = 4, textureX = 5, textureY = 6, scrollChildX = 7, scrollChildY = 8,
            } } } } } })
            return J(select("#", m.GetMapHighlightInfoAtPosition(8, 0.51, 0.2)), m.GetMapHighlightInfoAtPosition(8, 0.25, 0.2))
        end, toc), "returned [0|2|Zone|3|4|5|6|7|8]")
    end)

    test("map census: " .. toc .. " tracking updates coalesce on clear and ignore invalid indices", function()
        T.eq(ok(9, function(ctx)
            local m = C_Minimap
            ctx.state({ tracking = { { name = "Herbs", active = true }, { name = "Ore", active = false } } })
            ctx.advance(0)
            local got = watch("MINIMAP_UPDATE_TRACKING")
            m.SetTracking(0, true)
            m.SetTracking(2, true)
            m.SetTracking(2, true)
            ctx.advance(0)
            local a = J(m.GetTrackingInfo(2).active, #got)
            m.ClearAllTracking()
            m.ClearAllTracking()
            ctx.advance(0)
            return J(a, m.GetTrackingInfo(1).active, m.GetTrackingInfo(2).active, #got)
        end, toc), "returned [true|1|false|false|2]")
    end)
end

test("map census: Era map bounty identifiers", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ location = { maps = { [8] = { bountySetID = 12 } } } })
        return J(C_Map.GetBountySetIDForMap(8), C_Map.GetBountySetIDForMap(7))
    end, ERA), "returned [12|0]")
end)

test("map census: Forever minimap and world map state are distinct", function()
    T.eq(ok(9, function(ctx)
        local m, mini = C_Map, C_Minimap
        ctx.character({ location = { mapID = 4, worldMapInteraction = true, minimap = {
            mapID = 9, questBlobs = { [7] = true }, worldEffectCount = 2, hybrid = true },
            maps = { [8] = { bountySetID = 7, city = true, navBar = false, zoneTextPosition = 3,
                pulse = { fileDataID = 8, atlasID = "Pulse", texturePercentageX = 1, texturePercentageY = 1,
                    textureX = 5, textureY = 5, scrollChildX = 0, scrollChildY = 0 } }, [5] = { bountySetID = 7 } } } })
        m.CloseWorldMapInteraction()
        mini.SetDrawGroundTextures(false)
        mini.SetIgnoreRotateMinimap(true)
        return J(mini.GetUiMapID(), mini.IsInsideQuestBlob(7), mini.IsInsideQuestBlob(9), mini.GetNumQuestPOIWorldEffects(),
            mini.GetDrawGroundTextures(), mini.IsRotateMinimapIgnored(), mini.ShouldUseHybridMinimap(),
            m.IsCityMap(8), m.IsMapValidForNavBarDropdown(8), m.GetMapArtZoneTextPosition(8),
            table.concat(m.GetBountySetMaps(7), ","), ctx.character().location.worldMapInteraction, m.GetMapHighlightPulseInfo(8))
    end, FOREVER), "returned [9|true|false|2|false|true|true|true|false|3|5,8|false|8|Pulse|1|1|5|5|0|0]")
end)

test("map census: Forever tracking filters retain defaults separately from active selections", function()
    T.eq(ok(9, function(ctx)
        local m, e = C_Minimap, Enum.MinimapTrackingFilter
        ctx.state({ tracking = { { filterID = e.TrivialQuests, default = true, active = false },
            { filterID = e.AccountCompletedQuests, active = true }, { spellID = 122026, active = true } } })
        local a = J(m.GetTrackingFilter(2).filterID == e.AccountCompletedQuests, m.GetTrackingInfo(2).filterID,
            m.GetDefaultTrackingValue(e.TrivialQuests), m.IsFilteredOut(e.TrivialQuests), m.IsTrackingAccountCompletedQuests(),
            m.CanTrackBattlePets(), m.IsTrackingBattlePets())
        m.SetTracking(1, true)
        m.SetTracking(3, false)
        return J(a, m.IsTrackingHiddenQuests(), m.IsFilteredOut(e.TrivialQuests), m.IsTrackingBattlePets(), m.CanTrackBattlePets())
    end, FOREVER), "returned [true|nil|true|true|true|true|true|true|false|false|true]")
end)

test("map fixture: world coordinates round trip across measured cities and reject the wrong continent", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local m = C_Map
            local inst, world = m.GetWorldPosFromMapPos(1453, { x = .25, y = .4 })
            local id, point = m.GetMapPosFromWorldPos(inst, world, 1453)
            local x, y = point:GetXY()
            return J(id, math.abs(x - .25) < .00001, math.abs(y - .4) < .00001, m.GetMapPosFromWorldPos(inst, world, 1454) == nil,
                m.GetMapPosFromWorldPos(inst, world, 1455) == nil, m.GetMapPosFromWorldPos(inst, world) ~= nil)
        end, client), "returned [1453|true|true|true|true|true]")
    end
end)

test("map fixture: POIs, taxi nodes, art and a corpse belong to the selected map", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ location = { mapID = 1411, corpse = { mapID = 1411, x = .3, y = .4 }, maps = {
                [1411] = { artID = 22, pois = { { areaPoiID = 41, name = "Gate", position = { x = .3, y = .4 } } },
                    taxiNodes = { { nodeID = 2, position = { x = .4, y = .6 } } } } } } })
            local a = C_AreaPoiInfo
            local id = a.GetAreaPOIForMap(1411)[1]
            local poi = a.GetAreaPOIInfo(1411, id)
            poi.name = "Changed"
            local node = C_TaxiMap.GetAllTaxiNodes(1411)[1]
            local corpse = C_DeathInfo.GetCorpseMapPosition(1411)
            return J(id, a.GetAreaPOIInfo(1411, id).name, a.GetAreaPOIInfo(1412, id) == nil, node.nodeID, J(node.position:GetXY()),
                J(corpse:GetXY()), C_DeathInfo.GetCorpseMapPosition(1415) == nil, C_Map.MapHasArt(1411), C_Map.GetMapArtID(1411), C_Map.MapHasArt(99999))
        end, client), "returned [41|Gate|true|2|0.4|0.6|0.3|0.4|true|true|22|false]")
    end
end)

test("client readings: Era tracked quest preserves 18 slots, nil holes and absent watch arity", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { title = "Area", header = true }, { id = 1, title = "First" }, { id = 2, title = "Second" },
            { id = 312, title = "Stash", watched = true, objectives = { { done = false } }, hasLocalPOI = true } } })
        local function capture(...) return J(select("#", ...), ...) end
        local a = capture(GetQuestWatchInfo(1))
        local b = select("#", GetQuestWatchInfo(999))
        RemoveQuestWatch(4)
        return J(a, b, select("#", GetQuestWatchInfo(1)))
    end, ERA), "returned [18|312|Stash|4|1|0|nil|false|false|nil|nil|0|false|false|false|true|false|false|false|0|0]")
end)

test("client readings: Forever empty faction pairs and selected quest records", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 11, title = "No reward" },
            { id = 12, title = "Reward", reputationRewards = { { factionID = 7, rewardAmount = 20 } } } } })
        C_QuestLog.SetSelectedQuest(11)
        local a = J(GetQuestLogRewardFactionInfo(1))
        C_QuestLog.SetSelectedQuest(12)
        return J(a, J(GetQuestLogRewardFactionInfo(999)), GetNumQuestLogRewardFactions(), GetQuestLogRewardFactionInfo(1))
    end, FOREVER), "returned [0|0|0|0|1|7|20]")
end)

test("client readings: world map rule returns one nil and combined controller ID is independent", function()
    withRealData()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ input = { gamepad = { combinedDeviceID = 5 } } })
            local function capture(...) return J(select("#", ...), ...) end
            return J(capture(C_GameRules.GetGameRuleAsFrameStrata(100)), C_GamePad.GetCombinedDeviceID())
        end, toc), "returned [1|nil|5]")
    end
end)

test("quest census: total capacity, selected portrait and collapsed log rows stay distinct", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local q = C_QuestLog
            ctx.character({ quests = { maxNumQuests = 81, selected = 4,
                { title = "Closed", header = true, collapsed = true }, { title = "Hidden", id = 11 },
                { title = "Open", header = true }, { title = "Letter", id = 15, fromContentPush = true, suggestedGroup = 4,
                    questType = 9, portraitGiver = 110, portraitGiverText = "Hi", portraitGiverName = "A", portraitGiverMount = 4,
                    portraitGiverModelSceneID = 19, rewardTitle = "Scout", rewardHonor = 3,
                    itemDrops = { { text = "Seal", type = "item", done = true } } } } })
            local portrait = q.GetQuestLogPortraitGiver or GetQuestLogPortraitGiver
            return J(q.GetMaxNumQuests(), q.GetMaxNumQuestsCanAccept() < 81, q.IsQuestFromContentPush(15),
                q.IsQuestFromContentPush(11), GetQuestLogQuestType(3), J(portrait()), GetQuestLogRewardTitle(),
                GetQuestLogRewardHonor(15), GetQuestLogItemDrop(1, 3))
        end, toc), "returned [81|true|true|false|9|110|Hi|A|4|19|Scout|3|Seal|item|true]")
    end
end)

test("quest census: Era selected reward currency, group size and special item use visible indices", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { selected = 1, { id = 7, title = "Seal", suggestedGroup = 3, watched = true,
            isAutoComplete = true, specialItem = { id = 333, inRange = false },
            rewardCurrencies = { { name = "Badge", texture = 24, totalRewardAmount = 5, currencyID = 41 } } } } })
        return J(GetQuestLogGroupNum(), GetQuestLogIsAutoComplete(1), GetQuestWatchIndex(1),
            IsQuestLogSpecialItemInRange(1), GetNumQuestLogRewardCurrencies(7), GetQuestLogRewardCurrencyInfo(1, 7))
    end, ERA), "returned [3|true|1|0|1|Badge|24|5|41]")
end)

test("quest census: Forever promotion and eviction keep ordinary watches independent", function()
    T.eq(ok(9, function(ctx)
        local q, w = C_QuestLog, Enum.QuestWatchType
        ctx.character({ quests = { { id = 10, title = "Regular", watched = true }, { id = 11, title = "One", isWorldQuest = true },
            { id = 12, title = "Two", isWorldQuest = true }, { id = 13, title = "Three", isWorldQuest = true } } })
        local events = watch("QUEST_WATCH_LIST_CHANGED")
        local a = J(q.AddWorldQuestWatch(10, w.Manual), q.AddWorldQuestWatch(11, w.Automatic), q.GetQuestWatchType(11) == w.Automatic)
        q.AddWorldQuestWatch(12, w.Automatic)
        local b = J(q.GetQuestWatchType(11) == nil, q.GetNumWorldQuestWatches(), q.GetQuestIDForWorldQuestWatchIndex(1))
        q.AddWorldQuestWatch(12, w.Manual)
        q.AddWorldQuestWatch(13, w.Automatic)
        local c = J(q.GetNumQuestWatches(), q.GetNumWorldQuestWatches(), q.GetQuestWatchType(12) == w.Manual,
            q.RemoveWorldQuestWatch(12), q.RemoveWorldQuestWatch(12))
        ctx.advance(0)
        return J(a, b, c, q.GetQuestIDForWorldQuestWatchIndex(1), events[1], events[#events])
    end, FOREVER), "returned [false|true|true|true|1|12|1|2|true|true|false|13|QUEST_WATCH_LIST_CHANGED|11|true|QUEST_WATCH_LIST_CHANGED|12|false]")
end)

test("quest census: Forever objective timers, threats and distance share map and clock", function()
    T.eq(ok(9, function(ctx)
        local q = C_QuestLog
        ctx.character({ location = { mapID = 1411, x = .25, y = .5 }, quests = {
            { id = 7, title = "Portal", mapID = 1411, x = .5, y = .5, isThreat = true, timeLeft = 7, totalTime = 10, isTask = true },
            { id = 8, title = "Hunt", mapID = 1411, isThreat = true, isPrey = true, timeLeft = 7 } } })
        ctx.advance(3)
        local distance, same = q.GetDistanceSqToQuest(7)
        local w = C_Map.GetMapWorldSize(1411)
        local a = J(q.IsQuestTask(7), q.GetTitleForLogIndex(1), J(q.IsOnMap(7)), math.abs(distance - (w / 4)^2) < .01, same,
            q.GetActivePreyQuest(), q.HasActiveThreats(), #q.GetActiveThreatMaps(), q.ShouldDisplayTimeRemaining(7), q.GetTimeAllowed(7))
        q.SetMapForQuestPOIs(1412)
        ctx.advance(4)
        return J(a, q.IsOnMap(7), q.GetActivePreyQuest() == nil, q.HasActiveThreats(), q.ShouldDisplayTimeRemaining(7), q.GetTimeAllowed(7))
    end, FOREVER), "returned [true|Portal|true|true|true|true|8|true|1|true|10|6|false|true|false|false|10|10]")
end)

test("quest census: Forever bounty and zone records are isolated and preserve false bonuses", function()
    T.eq(ok(9, function(ctx)
        local q = C_QuestLog
        ctx.character({ quests = { bountySets = { [21] = { displayLocation = 2, lockQuestID = 30, bountySetID = 4, isActivitySet = true } },
            zoneStories = { [21] = { achievementID = 17, storyMapID = 18 } },
            { id = 31, title = "Call", isBounty = true, mapID = 21, factionID = 8, icon = 11, criteriaQuestIDs = { 32 } },
            { id = 32, title = "Scout", isWorldQuest = true, isInvasion = true, party = { party1 = true },
                canHaveWarModeBonus = true, hasWarModeBonus = false, reputationRewards = { { factionID = 8 } },
                theme = { background = "Banner" }, highlights = { mapID = 21, worldQuests = true, treasures = true } } } })
        local b = q.GetBountiesForMapID(21)
        b[1].icon = 44
        q.GetQuestDetailsTheme(32).background = "Changed"
        return J(q.GetBountiesForMapID(21)[1].icon, q.IsQuestCriteriaForBounty(32, 31), q.GetInfo(1).isBounty,
            q.IsQuestInvasion(32), q.IsUnitOnQuest("party1", 32), q.DoesQuestAwardReputationWithFaction(32, 8),
            q.QuestCanHaveWarModeBonus(32), q.QuestHasWarModeBonus(32), q.GetQuestDetailsTheme(32).background,
            J(q.GetZoneStoryInfo(21)), J(q.GetBountySetInfoForMapID(21)), q.GetQuestAdditionalHighlights(32))
    end, FOREVER), "returned [11|true|true|true|true|true|true|false|Banner|17|18|2|30|4|true|21|true|false|false|true]")
end)

test("map fixture: task timers tick down and map selection separates tasks from regular quests", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local t, q = C_TaskQuest, C_QuestLog
            ctx.character({ quests = { selected = 1, { id = 5, title = "Gate", mapID = 1411, x = .2, y = .3, timeLeft = 120, isWorldQuest = true,
                factionID = 40, objectives = { { text = "Go" } }, waypoint = { mapID = 1414, x = .4, y = .5 } },
                { id = 6, title = "Road", mapID = 1411, x = .4, y = .6 } } })
            q.SetMapForQuestPOIs(1411)
            local poi = t.GetQuestsOnMap(1411)[1]
            local timer = q.GetQuestTimers and q.GetQuestTimers()[1].questTimer or GetQuestTimers()
            local a = J(q.GetMapForQuestPOIs(), t.IsActive(5), t.IsActive(6), poi.questID, poi.numObjectives,
                q.GetQuestsOnMap(1411)[1].questID, #t.GetQuestsOnMap(1412), GetQuestUiMapID(5), GetQuestUiMapID(5, true),
                J(t.GetQuestInfoByQuestID(5)), t.GetQuestTimeLeftMinutes(5), timer)
            ctx.advance(60)
            q.SetMapForQuestPOIs(1412)
            return J(a, q.GetMapForQuestPOIs(), GetQuestLogTimeLeft(), t.GetQuestTimeLeftMinutes(5), t.GetQuestTimeLeftMinutes(6) == nil)
        end, client), "returned [1411|true|false|5|1|6|0|1414|1411|Gate|40|false|false|2|120|1412|60|1|true]")
    end
end)

test("map fixture: a quest and a user waypoint switch navigation targets and clear tracking", function()
    T.eq(ok(9, function(ctx)
        local m, s, q = C_Map, C_SuperTrack, C_QuestLog
        ctx.character({ location = { mapID = 1411, x = .25, y = .5 }, quests = { { id = 5, title = "Gate", isWorldQuest = true,
            waypoint = { mapID = 1411, x = .5, y = .5 }, waypointText = "East" } } })
        local got = watch("SUPER_TRACKING_CHANGED")
        s.SetSuperTrackedQuestID(5)
        s.SetSuperTrackedQuestID(5)
        local w = m.GetMapWorldSize(1411)
        assert(J(C_Navigation.GetNextWaypointForMap(1411)) == "0.5|0.5|East")
        assert(select("#", C_Navigation.GetNextWaypointForMap(1412)) == 0)
        local a = J(q.IsWorldQuest(5), J(q.GetNextWaypoint(5)), s.GetSuperTrackedQuestID(), s.GetHighestPrioritySuperTrackingType() == Enum.SuperTrackingType.Quest,
            s.IsSuperTrackingAnything(), math.abs(C_Navigation.GetDistance() - w / 4) < .01)
        m.SetUserWaypoint({ uiMapID = 1411, position = { x = .75, y = .5 } })
        s.SetSuperTrackedUserWaypoint(true)
        local b = J(m.HasUserWaypoint(), m.GetUserWaypointPositionForMap(1414) ~= nil, m.GetUserWaypointPositionForMap(1415) == nil,
            s.GetHighestPrioritySuperTrackingType() == Enum.SuperTrackingType.UserWaypoint, math.abs(C_Navigation.GetDistance() - w / 2) < .01)
        m.ClearUserWaypoint()
        return J(a, b, m.HasUserWaypoint(), s.IsSuperTrackingAnything(), s.GetSuperTrackedQuestID(), #got)
    end, FOREVER), "returned [true|1411|0.5|0.5|5|true|true|true|true|true|true|true|true|false|false|nil|3]")
end)

test("bar-capi state: map areas, groups and waypoints read the harvested map tree and the state", function()
    T.eq(ok(9, function(ctx)
        local idle = J(C_Map.GetAreaInfo(14), C_Map.GetMapGroupID(1411), (C_Map.GetMapGroupMembersInfo(1)))
        ctx.state({ areas = { [14] = "Durotar" }, mapGroups = { [1411] = 5, [1412] = 5 } })
        local m = C_Map.GetMapGroupMembersInfo(5)
        local can = J(C_Map.CanSetUserWaypointOnMap(1411), C_Map.CanSetUserWaypointOnMap(1414), C_Map.CanSetUserWaypointOnMap(1), C_Map.CanSetUserWaypointOnMap(947))
        local set = J(C_Map.SetUserWaypoint({ uiMapID = 1411, position = { x = .5, y = .5 } }), C_Map.SetUserWaypoint({ uiMapID = 5 }), C_Map.GetUserWaypoint().uiMapID)
        C_Map.ClearUserWaypoint()
        local queued = #ctx.state().queue
        ctx.advance(0)
        return idle .. "#" .. J(C_Map.GetAreaInfo(14), C_Map.GetMapGroupID(1411), #m, m[1].mapID, m[1].name, m[2].mapID, can, set, C_Map.GetUserWaypoint(), queued, #ctx.state().queue)
    end, FOREVER), "returned [nil|nil|nil#Durotar|5|2|1411|Durotar|1412|true|true|false|true|true|false|1411|nil|2|0]") -- gap M3, measured: 947 (the world map, type 1) can hold a waypoint
end)

-- gap C4, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): closedInfoFrames answers false for every index while it is empty; a CVar that is no bit field and an unknown name answer nothing
test("bar-capi state: the bit field CVar closedInfoFrames answers false while it is empty", function()
    withRealData()
    local f = function()
        return J(C_CVar.GetCVarBitfield("closedInfoFrames", 0), C_CVar.GetCVarBitfield("closedInfoFrames", 1), C_CVar.GetCVarBitfield("closedInfoFrames", 33),
            tostring((C_CVar.GetCVarBitfield("ctprobeNoSuchCVar", 1))), select("#", C_CVar.GetCVarBitfield("ctprobeNoSuchCVar", 1)))
    end
    T.eq(ok(9, f, FOREVER), "returned [false|false|false|nil|0]")
    T.eq(ok(9, f, ERA), "returned [false|false|false|nil|0]")
end)

test("bar-capi state: CVar bit fields read and write the bits of a CVar, the daily reset counts down on the server clock", function()
    withRealData()
    T.eq(ok(9, function(ctx)
        SetCVar("closedInfoFrames", "5")
        local a = J(C_CVar.GetCVarBitfield("closedInfoFrames", 1), C_CVar.GetCVarBitfield("closedInfoFrames", 2), C_CVar.GetCVarBitfield("closedInfoFrames", 3), (C_CVar.GetCVarBitfield("noSuchCvar", 1)))
        local set = J(C_CVar.SetCVarBitfield("closedInfoFrames", 2, true), C_CVar.SetCVarBitfield("closedInfoFrames", 1, false), C_CVar.SetCVarBitfield("noSuchCvar", 1, true), GetCVar("closedInfoFrames"))
        local r = C_DateAndTime.GetSecondsUntilDailyReset()
        local real = GetServerTime
        GetServerTime = function() return 15 * 3600 end
        local atReset = C_DateAndTime.GetSecondsUntilDailyReset()
        GetServerTime = function() return 14 * 3600 + 86400 end
        local before = C_DateAndTime.GetSecondsUntilDailyReset()
        ctx.state({ flags = { dailyResetHour = 4 } })
        local custom = C_DateAndTime.GetSecondsUntilDailyReset()
        GetServerTime = real
        return J(a, set, r > 0 and r <= 86400, atReset, before, custom)
    end, ERA), "returned [true|false|true|nil|true|true|false|6|true|86399|3599|50400]") -- the reset moment is the measured Era one (one second before the hour)
end)

test("bar-capi state: calls that change the game record it, and flags answer from ctx.state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("START_PLAYER_COUNTDOWN", "GUILD_ROSTER_UPDATE", "EDIT_MODE_LAYOUTS_UPDATED")
        local idle = J(C_PartyInfo.DoCountdown(5), C_ChatInfo.InChatMessagingLockdown(), C_RestrictedActions.IsAddOnRestrictionActive(1), C_Secrets.ShouldUnitIdentityBeSecret("target"),
            C_Secrets.CanCompareUnitTokens("a", "b"), C_Secrets.ShouldCooldownsBeSecret(), J(C_CooldownViewer.IsCooldownViewerAvailable()), C_InstanceEncounter.IsEncounterInProgress(),
            C_StorePublic.IsEnabled(), C_SpellActivationOverlay.IsSpellOverlayed(5), C_IncomingSummon.HasIncomingSummon("player"), C_SpellBook.HasPetSpells(), C_PvP.GetZonePVPInfo(), C_Minimap.GetNumTrackingTypes())
        ctx.state({ flags = { chatLockdown = true, cooldownViewer = true, encounterInProgress = true, store = true }, restrictions = { [1] = true }, secrets = { unitIdentity = true, cooldowns = true },
            overlays = { 5 }, summons = { player = true }, petSpells = 3, zonePvP = { type = "contested", isFFA = false }, tracking = { { name = "Herbs", active = true } }, toyBox = { [100] = { name = "Ball" } } })
        ctx.character({ group = { type = "party", members = { { name = "Ann" } } } })
        local count = C_PartyInfo.DoCountdown(5)
        C_GuildInfo.GuildRoster(); C_UI.Reload(); C_SettingsUtil.OpenSettingsPanel(3, "x"); C_PartyInfo.InviteUnit("Bob"); C_EditMode.SetActiveLayout(2)
        ctx.advance(0)
        local s = ctx.state()
        return idle .. "#" .. J(count, C_ChatInfo.InChatMessagingLockdown(), C_RestrictedActions.IsAddOnRestrictionActive(1), C_RestrictedActions.IsAddOnRestrictionActive(2), C_Secrets.ShouldUnitIdentityBeSecret("target"),
            C_Secrets.CanCompareUnitTokens("a", "b"), C_Secrets.ShouldCooldownsBeSecret(), J(C_CooldownViewer.IsCooldownViewerAvailable()), C_InstanceEncounter.IsEncounterInProgress(), C_StorePublic.IsEnabled(),
            C_SpellActivationOverlay.IsSpellOverlayed(5), C_SpellActivationOverlay.IsSpellOverlayed(6), C_IncomingSummon.HasIncomingSummon("player"), J(C_SpellBook.HasPetSpells()), J(C_PvP.GetZonePVPInfo()),
            C_Minimap.GetNumTrackingTypes(), C_Minimap.GetTrackingInfo(1).name, J(C_ToyBox.GetToyInfo(100)), s.reloadRequested, s.settingsPanel.category, s.invites[1], C_EditMode.GetLayouts().activeLayout, table.concat(got, ","))
    end, FOREVER), "returned [false|false|false|false|true|false|false|nil|false|false|false|false|nil|nil|0#true|true|true|false|true|false|true|true||true|true|true|false|true|3|PET|contested|false|nil|1|Herbs|100|Ball|134400|false|false|1|true|3|Bob|2|START_PLAYER_COUNTDOWN|player|5|5,GUILD_ROSTER_UPDATE|false,EDIT_MODE_LAYOUTS_UPDATED]")
end)

test("bar-capi state: an aura is filtered out by its instance id against HELPFUL, HARMFUL and PLAYER", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ auras = { player = { { name = "Fort", spellId = 21562, isHelpful = true, source = "player" }, { name = "Curse", spellId = 1, harmful = true, isHarmful = true, source = "target" } } } })
        local f, id1, id2 = C_UnitAuras.IsAuraFilteredOutByInstanceID, C_UnitAuras.GetAuraDataByIndex("player", 1).auraInstanceID, C_UnitAuras.GetAuraDataByIndex("player", 1, "HARMFUL").auraInstanceID
        return J(f("player", id1, "HELPFUL"), f("player", id1, "HARMFUL"), f("player", id2, "HARMFUL"), f("player", id2, "HARMFUL|PLAYER"), f("player", id1, "HELPFUL|PLAYER"), f("player", 9999, "HELPFUL"))
    end, FOREVER), "returned [false|true|false|true|false|true]")
end)

test("vendor queries use current item and one-based extended costs on both clients", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ merchant = { items = {
                { id = 159, costs = { { texture = 4, count = 1, link = "token" }, { texture = 5, count = 7, currencyName = "Marks" } } },
                { itemID = 117 },
            } } })
            local info = C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(1)
            local first = J(GetMerchantItemID(1), GetMerchantItemCostInfo(1),
                info and info.hasExtendedCost or select(8, GetMerchantItemInfo(1)), J(GetMerchantItemCostItem(1, 2)), GetMerchantItemCostItem(1, 3), GetMerchantItemCostInfo(2), GetMerchantItemID(2))
            ctx.character({ merchant = { items = { { itemID = 2070 } } } })
            return J(first, GetMerchantItemID(1), GetMerchantItemCostInfo(1), GetMerchantItemCostItem(1, 1), GetMerchantItemID(2))
        end, client), "returned [159|2|true|5|7|nil|Marks|nil|0|117|2070|0|nil|nil]")
    end
end)

test("merchant fixture: sell, repurchase and reject stale or unaffordable buyback rows", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ merchant = {}, money = 5, bags = { [0] = { slots = {
                [1] = { id = 101, name = "Hide", texture = 31, count = 3, sellPrice = 10, bound = true },
                [2] = { id = 102, name = "Claw", sellPrice = 2 } } } } })
            local c = C_Container
            local link = c.GetContainerItemLink(0, 1)
            c.UseContainerItem(0, 1)
            c.UseContainerItem(0, 2)
            local name, icon, price, qty = GetBuybackItemInfo(1)
            local a = J(GetMoney(), GetNumBuybackItems(), name, icon, price, qty, GetBuybackItemLink(1) == link, C_MerchantFrame.GetBuybackItemID(2))
            ctx.character({ money = 29 })
            BuybackItem(1)
            local b = J(GetMoney(), GetNumBuybackItems())
            ctx.character({ money = 30 })
            BuybackItem(1)
            BuybackItem(2)
            return J(a, b, GetMoney(), GetNumBuybackItems(), C_MerchantFrame.GetBuybackItemID(1), c.GetContainerItemInfo(0, 1).stackCount,
                c.GetContainerItemLink(0, 1) == link, GetBuybackItemInfo(2) == nil)
        end, client), "returned [37|2|Hide|31|30|3|true|102|29|2|0|1|102|3|true|true]")
    end
end)

test("merchant fixture: junk sale excludes locked, worthless, bank and opted-out bags", function()
    T.eq(ok(9, function(ctx)
        local m, c = C_MerchantFrame, C_Container
        local poor = { id = 80, quality = 0, count = 3, sellPrice = 5 }
        ctx.character({ money = 5, bags = { [0] = { slots = { [1] = poor, [2] = { id = 82, quality = 0, locked = true, sellPrice = 1 },
            [3] = { id = 83, quality = 0, sellPrice = 0 }, [4] = { id = 84, quality = 1, sellPrice = 10 } } },
            [1] = { slots = { [1] = poor } }, [-1] = { slots = { [1] = poor } } } })
        m.SellAllJunkItems()
        ctx.character({ merchant = {} })
        c.SetBagSlotFlag(1, Enum.BagSlotFlags.ExcludeJunkSell, true)
        c.SetBackpackSellJunkDisabled(true)
        local off = J(GetMoney(), m.GetNumJunkItems())
        c.SetBackpackSellJunkDisabled(false)
        local count = m.GetNumJunkItems()
        m.SellAllJunkItems()
        m.SellAllJunkItems()
        return J(off, count, GetMoney(), m.GetNumJunkItems(), GetNumBuybackItems(), c.GetContainerItemID(0, 1), c.GetContainerItemID(0, 2),
            c.GetContainerItemID(0, 3), c.GetContainerItemID(0, 4), c.GetContainerItemID(1, 1), (c.GetContainerItemID(-1, 1)))
    end, FOREVER), "returned [5|0|1|20|0|1|nil|82|83|84|80|80]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("trade inventory: " .. toc .. " partner acceptance and the warning are independent", function()
        T.eq(ok(9, function(ctx)
            local got = watch("TRADE_UPDATE_WARNINGS", "TRADE_ACCEPT_UPDATE")
            ctx.character({ trade = { targetAccepted = true, playerItems = { 74 }, offerChanged = true } })
            local id = select(8, GetTradePlayerItemInfo(1))
            AcceptTrade()
            CancelTradeAccept()
            return J(id, C_TradeInfo.ShouldShowTradeOfferWarning(), table.concat(got, ";"))
        end, toc), "returned [74|true|TRADE_UPDATE_WARNINGS;TRADE_ACCEPT_UPDATE|1|1;TRADE_ACCEPT_UPDATE|0|1]")
    end)
    test("trade inventory: " .. toc .. " a replaced bag slot cannot be accepted as the old offer", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ trade = {}, bags = { [0] = { slots = { {id=74} } } } })
            local got = watch("TRADE_ACCEPT_UPDATE")
            C_Container.PickupContainerItem(0, 1)
            ClickTradeButton(1)
            ctx.character({ bags = { [0] = { slots = { {id=75} } } } })
            AcceptTrade()
            return J(#got, GetTradePlayerItemLink(1) == nil, C_Container.GetContainerItemID(0, 1))
        end, toc), "returned [0|true|75]")
    end)
    test("trade inventory: " .. toc .. " request, offer warning and numeric acceptance transitions", function()
        T.eq(ok(9, function(ctx)
            local t = C_TradeInfo
            local idle = t.ShouldShowTradeOfferWarning()
            local got = watch("TRADE_REQUEST", "TRADE_REQUEST_CANCEL", "TRADE_SHOW", "TRADE_ACCEPT_UPDATE", "TRADE_CLOSED")
            ctx.character({ money = 30, trade = { request = "Visitor" } })
            AcceptTrade()
            CancelTrade()
            ctx.character({ trade = { request = "Visitor", offerChanged = true } })
            BeginTrade()
            BeginTrade()
            local warn = t.ShouldShowTradeOfferWarning()
            AcceptTrade()
            AcceptTrade()
            CancelTradeAccept()
            AcceptTrade()
            t.SetTradeMoney(31)
            local rejected = #got
            t.SetTradeMoney(20)
            local reserved = GetPlayerTradeMoney()
            CloseTrade()
            CloseTrade()
            return J(idle, warn, rejected, reserved, GetPlayerTradeMoney(), GetMoney(), t.ShouldShowTradeOfferWarning(),
                table.concat(got, ";"))
        end, toc), "returned [false|true|7|20|0|30|false|TRADE_REQUEST|Visitor;TRADE_REQUEST_CANCEL;TRADE_REQUEST|Visitor;TRADE_SHOW;TRADE_ACCEPT_UPDATE|1|0;TRADE_ACCEPT_UPDATE|0|0;TRADE_ACCEPT_UPDATE|1|0;TRADE_ACCEPT_UPDATE|0|0;TRADE_CLOSED]")
    end)
    test("trade inventory: " .. toc .. " player slots reserve bag items once and retain exact item fields", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { slots = { { id = 74, name = "Thread", texture = 33, quality = 2,
                count = 3, link = "item:74" } } } }, trade = { playerItems = { [7] = {
                    id = 75, name = "Ring", texture = 22, quality = 3, enchantment = "Glow", isBound = true, canLoseTransmog = true } } } })
            local got = watch("TRADE_PLAYER_ITEM_CHANGED")
            local ring = J(GetTradePlayerItemInfo(7))
            C_Container.PickupContainerItem(0, 1)
            ClickTradeButton(0)
            ClickTradeButton(1)
            local a = J(GetTradePlayerItemInfo(1))
            local link = GetTradePlayerItemLink(1)
            C_Container.PickupContainerItem(0, 1)
            ClickTradeButton(2)
            local duplicate = GetTradePlayerItemLink(2)
            ClearCursor()
            ClickTradeButton(1, true)
            return J(ring, a, link, duplicate, GetTradePlayerItemLink(1), C_Container.GetContainerItemID(0, 1), table.concat(got, ";"))
        end, toc), "returned [Ring|22|1|3|Glow|true|true|75|Thread|33|3|2|nil|false|false|74|item:74|nil|nil|74|TRADE_PLAYER_ITEM_CHANGED|1;TRADE_PLAYER_ITEM_CHANGED|1]")
    end)
end

test("merchant fixture: trade offers reserve money, clear the cursor and reject overdrafts", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 100, trade = { targetMoney = 45 } })
            local t = C_TradeInfo
            t.SetTradeMoney(60)
            PickupPlayerMoney(41)
            local a = J(GetCursorMoney(), GetPlayerTradeMoney(), GetTargetTradeMoney())
            PickupPlayerMoney(40)
            local b = J(GetCursorInfo())
            t.AddTradeMoney()
            t.PickupTradeMoney(30)
            local c = J(GetPlayerTradeMoney(), GetCursorMoney())
            DropCursorMoney()
            t.SetTradeMoney(150)
            return J(a, b, c, GetPlayerTradeMoney(), GetCursorMoney(), GetMoney())
        end, client), "returned [0|60|45|money|40|70|30|70|0|100]")
    end
end)

test("merchant fixture: a merchant cursor buys into the selected empty slot only", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 9, merchant = { items = { { id = 88, price = 10, numAvailable = 1 } } } })
            PickupMerchantItem(1)
            local a = J(GetCursorInfo())
            C_Container.PickupContainerItem(0, 3)
            local b = J(GetMoney(), C_Container.GetContainerItemID(0, 3), (GetCursorInfo()))
            ctx.character({ money = 10 })
            C_Container.PickupContainerItem(0, 3)
            PickupMerchantItem(1)
            return J(a, b, GetMoney(), C_Container.GetContainerItemID(0, 3), GetCursorInfo() == nil)
        end, client), "returned [merchant|1|9|nil|merchant|0|88|true]")
    end
end)

test("merchant fixture: delayed sales recheck the source and purchases recheck stock", function()
    local r = Runner.run({ toc = FOREVER, level = 9, delayedServer = true, steps = { { hook = "t" } } }, { hooks = { t = function(ctx)
        ctx.character({ money = 100, merchant = { items = { { id = 12, numAvailable = 1, price = 10 } } },
            bags = { [0] = { slots = { [1] = { id = 11, sellPrice = 20 } } } } })
        C_Container.UseContainerItem(0, 1)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 99, sellPrice = 50 } } } } })
        BuyMerchantItem(1)
        BuyMerchantItem(1)
        ctx.settle()
        return J(GetMoney(), GetNumBuybackItems(), C_Container.GetContainerItemID(0, 1), C_Item.GetItemCount(12))
    end } })
    T.eq(r.steps[#r.steps].detail, "returned [90|0|99|1]")
end)

test("gameplay loops: BuyMerchantItem, UseContainerItem sell, PickupContainerItem move, and DeleteCursorItem validate transactions and propagate errors", function()
    T.eq(ok(9, function(ctx)
        ctx.character({
            money = 500,
            merchant = { items = {
                { id = 159, name = "Refreshing Spring Water", price = 100, sellPrice = 25, numAvailable = 3 },
                { id = 6948, name = "Sold Out", price = 50, numAvailable = 0 },
                { id = 2070, name = "Locked", price = 50, isPurchasable = false },
                { id = 117, name = "No Value", price = 10, sellPrice = 0 },
            } },
        })
        local evs = watch("PLAYER_MONEY", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "CURSOR_CHANGED")
        local mName, _, mPrice = GetMerchantItemInfo(1)
        local arity = select("#", GetMerchantItemInfo(1))
        -- Negative: sold out and non-purchasable items do not deduct money
        BuyMerchantItem(2, 1); BuyMerchantItem(3, 1)
        local afterRejectedMoney = GetMoney()
        -- Positive: buy 2, decrements numAvailable from 3 to 1 and populates hyperlink
        BuyMerchantItem(1, 2)
        ctx.advance(0)
        local afterBuyMoney = GetMoney()
        local slot1 = C_Container.GetContainerItemInfo(0, 1)
        local _, _, _, _, remStock = GetMerchantItemInfo(1)
        C_Container.PickupContainerItem(0, 1)
        local onCursor = CursorHasItem()
        C_Container.PickupContainerItem(0, 2)
        local moved = C_Container.GetContainerItemInfo(0, 2)
        local oldSlot = C_Container.GetContainerItemInfo(0, 1)
        C_Container.UseContainerItem(0, 2)
        ctx.advance(0)
        local afterSellMoney = GetMoney()
        local afterSellSlot = C_Container.GetContainerItemInfo(0, 2)
        -- Negative: noValue item (sellPrice=0) is NOT deleted when UseContainerItem is called at vendor
        BuyMerchantItem(4, 1)
        C_Container.UseContainerItem(0, 1)
        ctx.advance(0)
        local noValKept = C_Container.GetContainerItemInfo(0, 1) ~= nil
        -- DeleteCursorItem removes picked-up bag item
        C_Container.PickupContainerItem(0, 1)
        DeleteCursorItem()
        local afterDeleteSlot = C_Container.GetContainerItemInfo(0, 1)
        -- Negative: throwing BAG_UPDATE handler is captured by assertClean
        local badFrame = CreateFrame("Frame")
        badFrame:RegisterEvent("BAG_UPDATE")
        badFrame:SetScript("OnEvent", function() error("bag-handler-boom", 0) end)
        BuyMerchantItem(1, 1)
        local errCaught = not pcall(ctx.assertClean)
        return J(mName, mPrice, arity, afterRejectedMoney, afterBuyMoney, slot1 and slot1.itemID, slot1 and slot1.hyperlink ~= nil, remStock, onCursor, moved and moved.itemID, oldSlot == nil, afterSellMoney, afterSellSlot == nil, noValKept, afterDeleteSlot == nil, errCaught, #evs > 0)
    end, ERA), "returned [Refreshing Spring Water|100|9|500|300|159|true|1|true|159|true|350|true|true|true|true|true]")
end)

test("Phase 1: delayedServer queues merchant/bag mutations until ctx.settle(), emits UI_ERROR_MESSAGE, persists across reload, and supports Forever C_MerchantFrame", function()
    local r = Runner.run({
        toc = ERA, level = 9, delayedServer = true,
        steps = { { hook = "t" } },
    }, { hooks = { t = function(ctx)
        local errs = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("UI_ERROR_MESSAGE")
        f:SetScript("OnEvent", function(_, _, _, msg) errs[#errs + 1] = msg end)
        ctx.character({
            money = 150,
            merchant = { items = { { id = 159, name = "Water", price = 100, sellPrice = 25 } } },
        })
        BuyMerchantItem(1, 1)
        -- Delayed server: money has NOT changed yet synchronously!
        local syncMoney = GetMoney()
        ctx.settle()
        local settledMoney = GetMoney()
        -- Insufficient money fires UI_ERROR_MESSAGE
        BuyMerchantItem(1, 1)
        ctx.settle()
        local errMsg = errs[1]
        -- Reload preserves mutated money and bags
        ctx.reload()
        local afterReloadMoney = GetMoney()
        local afterReloadSlot = C_Container.GetContainerItemInfo(0, 1)
        return J(syncMoney, settledMoney, errMsg, afterReloadMoney, afterReloadSlot and afterReloadSlot.itemID)
    end } })
    local s = r.steps[#r.steps]
    T.ok(s.ok, tostring(s.detail))
    T.eq(s.detail, "returned [150|50|You don't have enough money.|50|159]")
    -- Forever C_MerchantFrame.GetItemInfo returns table shape
    T.eq(ok(9, function(ctx)
        ctx.character({ merchant = { items = { { id = 159, name = "Water", price = 100, quantity = 5 } } } })
        local info = C_MerchantFrame.GetItemInfo(1)
        return J(info and info.name, info and info.price, info and info.stackCount)
    end, FOREVER), "returned [Water|100|5]")
end)

-- === end of feat/bar-capi (state) ===
test("trade fixture: Era craft selection, recipe details, expiry, materials and close", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 123, count = 2 } } } },
            craft = { name = "Cooking", buttonToken = "CREATE", slots = { "Food", "Drink" }, recipes = {
                { name = "Soup", icon = 17, item = 222, minMade = 2, maxMade = 3, description = "Hot", recipeLink = "recipe",
                    tools = { "Fire", true }, cooldown = 2, reagents = { { id = 123, count = 2, qualityInfo = { quality = 2 } } } } } } })
        local events = watch("CRAFT_UPDATE", "CRAFT_CLOSE")
        SelectCraft(1)
        DoCraft(1)
        local a = J(GetCraftButtonToken(), J(GetCraftSlots()), GetCraftSelectionIndex(), GetCraftIcon(1), J(GetCraftNumMade(1)),
            GetCraftDescription(1), GetCraftRecipeLink(1), J(GetCraftSpellFocus(1)), GetCraftCooldown(1), GetItemCount(123),
            C_TradeSkillUI.GetItemReagentQualityInfo(123).quality)
        ctx.advance(2)
        DoCraft(1)
        DoCraft(1)
        CloseCraft()
        CloseCraft()
        return J(a, GetItemCount(123), GetItemCount(222), GetNumCrafts(), table.concat(events, ","))
    end, ERA), "returned [CREATE|Food|Drink|1|17|2|3|Hot|recipe|Fire|true|2|2|2|0|2|0|CRAFT_UPDATE,CRAFT_CLOSE]")
end)

test("trade fixture: craft batches reject missing items or storage and reuse a consumed slot", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { size = 1, slots = { [1] = { id = 101, count = 4 } } } },
            tradeskill = { recipes = { { name = "Thread", item = 202, reagents = { { 101, 2 } } } } } })
        DoTradeSkill(1, 3)
        DoTradeSkill(1, 1)
        local a = J(GetItemCount(101), GetItemCount(202))
        DoTradeSkill(1, 2)
        return J(a, GetItemCount(101), GetItemCount(202))
    end, ERA), "returned [4|0|0|2]")
end)

test("trade fixture: Forever recipe schematic, open and craft use one recipe ID", function()
    T.eq(ok(9, function(ctx)
        local api = C_TradeSkillUI
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 101, count = 3 } } } },
            tradeskill = { recipes = { { recipeID = 11, name = "Cloth", item = 202, minMade = 2, learned = true,
                reagents = { { id = 101, count = 1, qualityInfo = { quality = 2 } } } },
                { recipeID = 12, name = "Thread", item = 203, learned = false } } } })
        local events = watch("TRADE_SKILL_SHOW")
        api.OpenRecipe(11)
        api.OpenRecipe(999)
        local s = api.GetRecipeSchematic(11, false)
        local slot = s.reagentSlotSchematics[1]
        api.CraftRecipe(12, 1)
        api.CraftRecipe(11, 2)
        return J(s.recipeID, s.outputItemID, s.quantityMin, slot.quantityRequired, slot.reagents[1].itemID, api.GetRecipeSchematic(99, false) == nil,
            api.GetItemReagentQualityInfo("item:101").quality, C_Item.GetItemCount(101), C_Item.GetItemCount(202), C_Item.GetItemCount(203), #events)
    end, FOREVER), "returned [11|202|2|1|101|true|2|1|4|0|1]")
end)

test("trainer recordings: rank, expansion and optional profession flag keep exact positions", function()
    local json = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", json)
    for client, toc in pairs({ era = ERA, forever = FOREVER }) do
        local f = assert(io.open("tools/recordings/" .. client .. ".json"))
        local text = f:read("*a")
        f:close()
        local calls = assert(json.Json.Decode(text)).calls
        local function recorded(label)
            local call = calls[label]
            for _, i in ipairs(call.nils or {}) do call.returns[i] = nil end
            return J(unpack(call.returns, 1, call.n))
        end
        local expected = J(recorded("GetTrainerServiceInfo(2)"), recorded("GetTrainerServiceCost(2)"),
            recorded("class:GetTrainerServiceCost(2)"))
        T.eq(ok(9, function(ctx)
            local row = client == "era" and { name = "Apprentice Herbalist", category = "available", cost = 10, isProfession = true }
                or { name = "Journeyman Herbalism", category = "unavailable", icon = 136246, requiredLevel = 0, cost = 500, isProfession = false }
            ctx.character({ trainer = { services = { row, { name = "Class", category = "unavailable", cost = 600 } } } })
            return J(J(GetTrainerServiceInfo(1)), J(GetTrainerServiceCost(1)), J(GetTrainerServiceCost(2)))
        end, toc), "returned [" .. expected .. "]")
    end
end)

test("trade fixture: trainer rows, selection and purchases follow collapse and filtering", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ money = 50, professions = { prof1 = { name = "Alchemy" } },
            trainer = { greeting = "Hi", services = { { name = "Magic", category = "header" },
                { name = "Light", category = "available", cost = 40, icon = 9, description = "Glow", skillLine = "Magic",
                    learnSpell = true, step = true, abilities = { { name = "Spark", met = true } } } } } })
        SelectTrainerService(2)
        local a = J(GetNumPrimaryProfessions(), GetTrainerGreetingText(), GetTrainerSelectionIndex(), GetTrainerServiceIcon(2),
            GetTrainerServiceDescription(2), GetTrainerServiceSkillLine(2), GetTrainerServiceNumAbilityReq(2),
            J(GetTrainerServiceAbilityReq(2, 1)), J(IsTrainerServiceLearnSpell(2)), GetTrainerServiceStepIndex())
        CollapseTrainerSkillLine(1)
        BuyTrainerService(2)
        local b = J(GetNumTrainerServices(), GetMoney())
        ExpandTrainerSkillLine(1)
        BuyTrainerService(2)
        SetTrainerServiceTypeFilter("used", false)
        local c = J(GetMoney(), GetNumTrainerServices(), GetTrainerServiceIcon(2) == nil)
        CloseTrainer()
        return J(a, b, c, GetTrainerGreetingText() == nil)
    end, ERA), "returned [1|Hi|2|9|Glow|Magic|1|Spark|true|true|false|2|1|50|10|1|true|true]")
    T.eq(ok(9, function(ctx)
        ctx.character({ trainer = { trainerType = Enum.TrainerType.Tradeskills, services = { { name = "Step", step = true } } } })
        return J(C_Trainer.GetTrainerType() == Enum.TrainerType.Tradeskills, GetTrainerServiceStepIndex())
    end, FOREVER), "returned [true|1]")
end)

test("profession batch: Era filters and collapsed headers never redirect a selected recipe", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ tradeskill = { name = "Tailoring", subClasses = { "Cloth", "Thread" }, invSlots = { "Feet", "Chest" },
            recipes = { { name = "Gear", header = true, expanded = true }, { name = "Boots", subClass = 1, invSlot = 1 },
                { name = "Robe", subClass = 1, invSlot = 2 }, { name = "Spool", subClass = 2 } } } })
        SelectTradeSkill(3)
        local a = J(GetFirstTradeSkill(), GetTradeSkillSelectionIndex(), J(GetTradeSkillSubClasses()), J(GetTradeSkillInvSlots()))
        SetTradeSkillInvSlotFilter(2, 1, 1)
        local b = J(GetNumTradeSkills(), GetTradeSkillSelectionIndex(), GetTradeSkillInvSlotFilter(2), (GetTradeSkillInfo(2)))
        SetTradeSkillInvSlotFilter(0, 1, 1)
        SetTradeSkillSubClassFilter(2, 1, 1)
        local c = J(GetTradeSkillSubClassFilter(0), GetTradeSkillSubClassFilter(2), GetTradeSkillSelectionIndex(), (GetTradeSkillInfo(2)))
        CollapseTradeSkillSubClass(1)
        local n = GetNumTradeSkills()
        ExpandTradeSkillSubClass(0)
        return J(a, b, c, n, GetNumTradeSkills())
    end, ERA), "returned [2|3|Cloth|Thread|Feet|Chest|2|2|1|Robe|0|1|0|Spool|1|2]")
end)

test("profession batch: Era details and cooldown follow the recipe and close", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ tradeskill = { name = "Cooking", skillLine = 185, icon = 9, linked = true, listLink = "list", repeatCount = 3,
            recipes = { { name = "Soup", icon = 12, recipeLink = "recipe", description = "Hot", tools = { "Fire", false },
                minMade = 2, maxMade = 4, cooldown = 2 } } } })
        local a = J(GetTradeSkillIcon(1), GetTradeSkillRecipeLink(1), GetTradeSkillDescription(1), J(GetTradeSkillTools(1)),
            J(GetTradeSkillNumMade(1)), GetTradeSkillListLink(), IsTradeSkillLinked(), GetTradeskillRepeatCount(),
            GetTradeSkillCooldown(1) > 0, C_TradeSkillUI.GetTradeSkillDisplayName(185), C_TradeSkillUI.GetTradeSkillTexture(185))
        ctx.advance(3)
        local expired = GetTradeSkillCooldown(1) == nil
        CloseTradeSkill()
        return J(a, expired, GetTradeSkillRecipeLink(1), GetTradeSkillSelectionIndex(), GetNumTradeSkills())
    end, ERA), "returned [12|recipe|Hot|Fire|false|2|4|list|true|3|true|Cooking|9|true|nil|0|0]")
end)

test("profession batch: Forever recipe IDs and tracking distinguish normal from recraft", function()
    T.eq(ok(9, function(ctx)
        local api = C_TradeSkillUI
        ctx.character({ tradeskill = { name = "Cooking", skillLine = 185, parentSkillLine = 10, icon = 9,
            recipes = { { header = true }, { recipeID = 11, name = "Soup", recipeLink = "recipe", learned = false },
                { recipeID = 24, name = "Bread" } } } })
        local events = watch("TRACKED_RECIPE_UPDATE")
        local info = api.GetRecipeInfo(11)
        info.name = "Changed"
        local a = J(table.concat(api.GetAllRecipeIDs(), ","), api.GetRecipeInfo(11).name, api.GetRecipeInfo(11).learned,
            api.GetRecipeLink(11), api.GetRecipeInfo(2), api.IsRecipeProfessionLearned(11), J(api.GetTradeSkillLineForRecipe(11)))
        api.SetRecipeTracked(11, true, false)
        api.SetRecipeTracked(11, true, false)
        api.SetRecipeTracked(24, true, true)
        local b = J(api.GetRecipesTracked(false)[1], api.GetRecipesTracked(true)[1], api.IsRecipeTracked(11, true))
        api.SetRecipeTracked(11, false, false)
        return J(a, b, #api.GetRecipesTracked(false), #events, events[3])
    end, FOREVER), "returned [11,24|Soup|false|recipe|nil|true|185|Cooking|10|11|24|false|0|3|TRACKED_RECIPE_UPDATE|11|false]")
end)

test("trade inventory: guild skill toggle is shared by both clients", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ tradeskill = { guildEnabled = true } })
            return J(C_TradeSkillUI.IsGuildTradeSkillsEnabled())
        end, toc), "returned [true]")
    end
end)

test("trade inventory: mirrored inventory filters, cooldown and duplicate materials", function()
    T.eq(ok(9, function(ctx)
        local t = C_TradeSkillUI
        ctx.character({ bags = { [0] = { slots = { { id = 300, count = 7 }, { id = 300, count = 20, locked = true } } } },
            tradeskill = { name = "Sewing", skillLine = 1, invSlots = { "Feet", "Back" }, recipes = {
                { recipeID = 10, learned = true, name = "Red Boots", invSlot = 1, item = 310, reagents = { { 300, 2 }, { 300, 1 } }, info = { sourceType = 1, firstCraft = true } },
                { recipeID = 12, learned = false, name = "Red cape", invSlot = 2, item = 312 },
                { recipeID = 14, learned = true, name = "Red cap", cooldown = 9, item = 314 },
            } } })
        t.SetOnlyShowMakeableRecipes(true)
        local a = J(t.GetCraftableCount(10), t.GetRecipeCooldown(14), table.concat(t.GetFilteredRecipeIDs(), ","))
        t.CraftRecipe(10, 1)
        t.SetOnlyShowMakeableRecipes(false)
        t.SetRecipeItemNameFilter("RED")
        t.SetShowUnlearned(false)
        t.SetRecipeSourceTypeFilter(1, true)
        local b = J(t.GetCraftableCount(10), table.concat(t.GetFilteredRecipeIDs(), ","), t.GetRecipeInfo(10).name)
        t.ClearRecipeSourceTypeFilter()
        t.SetShowUnlearned(true)
        t.SetInventorySlotFilter(1, true)
        t.SetRecipeFavorite(12, true)
        return J(a, b, t.IsRecipeFavorite(12), t.GetFilterableInventorySlotName(1), table.concat(t.GetFilteredRecipeIDs(), ","))
    end, FOREVER), "returned [2|9|10|1|14|Red Boots|true|Feet|12,14]")
end)

test("trade inventory: quality metadata, skill line and order operation snapshots are independent", function()
    T.eq(ok(9, function(ctx)
        local t = C_TradeSkillUI
        ctx.character({ professions = { prof1 = { name = "Sewing", skillLine = 10, rank = 55, profession = 2, slots = { 20, 21 } } },
            tradeskill = { name = "Fancy Sewing", skillLine = 11, parentSkillLine = 10, rank = 2, learned = true, recipes = {
                { recipeID = 42, name = "Scarf", learned = true, item = 500, skillLineAbilityID = 15, operationInfo = { baseSkill = 32 },
                    orderOperations = { [73] = { baseSkill = 72 } }, qualityItems = { 501, 502 }, qualityInfo = { { quality = 1 }, { quality = 2 } },
                    reagents = { { id = 601, qualityInfo = { quality = 3 } } } } } } })
        local q = t.GetRecipeQualityItemIDs(42)
        q[1] = 3
        local state = t.GetCraftingOperationInfoForOrder(42, {}, 73)
        state.baseSkill = 0
        return J(t.GetBaseProfessionInfo().professionName, t.GetChildProfessionInfo().professionID,
            t.GetProfessionByInventorySlot(21), t.GetRecipeInfoForSkillLineAbility(15).recipeID,
            t.GetItemCraftedQualityByItemInfo("item:502"), t.GetItemReagentQualityByItemInfo(601),
            t.GetRecipeOutputItemData(42, nil, nil, 1).itemID, t.GetCraftingOperationInfo(42).baseSkill,
            t.GetCraftingOperationInfoForOrder(42, {}, 73).baseSkill, t.GetCraftingOperationInfoForOrder(42, {}, 74) == nil)
    end, FOREVER), "returned [Sewing|11|2|42|2|3|501|32|72|true]")
end)

test("trade inventory: live targets and original recipe GUIDs remain slot scoped", function()
    T.eq(ok(9, function(ctx)
        local t = C_TradeSkillUI
        ctx.character({ equipment = { [4] = { id = 444, originalRecipeID = 22, canStoreEnchant = true } },
            bags = { [0] = { slots = { { id = 555, count = 3 } } } },
            tradeskill = { name = "Enchant", recipes = { { recipeID = 22, learned = true, skillLineAbilityID = 8,
                enchantItems = { 444 }, recraftItems = { 444 }, salvageItems = { 555 } } } } })
        local it = t.GetCraftingTargetItems({ 555 })[1]
        local guid = t.GetRecraftItems(22)[1]
        local ok = t.IsEnchantTargetValid(22, guid)
        local recraft = t.RecraftRecipe(guid, {}, {})
        local a = J(it.itemID, it.quantity, C_Item.GetItemIDByGUID(it.itemGUID), t.IsRecraftItemEquipped(guid),
            t.CanStoreEnchantInItem(guid), ok, recraft, t.GetOriginalCraftRecipeID(guid))
        ctx.character({ equipment = {} })
        return J(a, #t.GetRecraftItems(22), t.IsRecraftItemEquipped(guid))
    end, FOREVER), "returned [555|3|555|true|true|true|true|22|8|0|false]")
end)

test("trade inventory: profession line selection, categories and repeat reset", function()
    T.eq(ok(9, function(ctx)
        local t = C_TradeSkillUI
        ctx.character({ tradeskill = { name = "Forge", skillLine = 11, remainingRecasts = 2,
            categories = { { categoryID = 1, name = "A" }, { categoryID = 3, parentCategoryID = 1, name = "B" } },
            recipes = { { recipeID = 5, info = { categoryID = 3 } } } } })
        t.SetRecipeCategoryFilter(3, true)
        local a = J(t.GetCategories(), t.GetSubCategories(1), t.GetCategoryInfo(3).name,
            #t.GetFilteredRecipeIDs(), t.GetRemainingRecasts(), t.IsRecipeRepeating())
        t.ClearRecipeCategoryFilter()
        t.StopRecipeRepeat()
        local n = #t.GetFilteredRecipeIDs()
        t.CloseTradeSkill()
        return J(a, n, t.IsRecipeRepeating(), t.IsTradeSkillReady())
    end, FOREVER), "returned [1|3|B|0|2|true|1|false|false]")
end)

test("social queries: guild roster permissions, guild party and bank follow membership", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ guild = { name = "Guild", motd = "Welcome", canSpeak = true, canInvite = false,
                members = { { name = "One", online = true }, { name = "Two" } },
                party = { present = 3, required = 3, xpMultiplier = 1.5 },
                bank = { money = 300, withdrawLimit = 50, canRepair = true, canWithdraw = true, tabs = { { name = "A" }, { name = "B" } } } } })
            SetGuildRosterShowOffline(true)
            SetCurrentGuildBankTab(2)
            local before = J(C_GuildInfo.GetMOTD(), GetGuildRosterMOTD(), C_GuildInfo.CanSpeakInGuildChat(), CanGuildInvite(),
                GetGuildRosterShowOffline(), GetCurrentGuildBankTab(), GetGuildBankWithdrawMoney(), CanGuildBankRepair(), CanWithdrawGuildBankMoney(), InGuildParty())
            SetGuildRosterShowOffline(false)
            local total, online = GetNumGuildMembers()
            local after = J(GetGuildRosterShowOffline(), total, online)
            ctx.character({ guild = false })
            return before, after, CanGuildBankRepair(), C_GuildInfo.CanSpeakInGuildChat(), GetGuildRosterMOTD()
        end, client), "returned [Welcome|Welcome|true|false|true|2|50|true|true|true|3|3|1.5, false|2|1, false, false, ]")
    end
end)

test("social queries: friend notes, who list snapshots and reset", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { friends = { { name = "One", guid = "Player-1" }, { name = "Two" } },
                who = { { fullName = "One", level = 42 } }, totalWho = 6 } })
            local row = C_FriendList.GetWhoInfo(1)
            row.level = 0
            local count, total = C_FriendList.GetNumWhoResults()
            local got = watch("FRIENDLIST_UPDATE")
            local changed = C_FriendList.SetFriendNotes("One", "note")
            local missing = C_FriendList.SetFriendNotes("Missing", "bad")
            local before = J(count, total, C_FriendList.GetWhoInfo(1).level, C_FriendList.GetWhoInfo(2), changed, missing,
                C_FriendList.GetFriendInfoByIndex(1).notes, C_FriendList.GetFriendInfo("Two").notes, #got)
            ctx.character({ social = false })
            return before, C_FriendList.GetNumWhoResults()
        end, client), "returned [1|6|42|nil|true|false|note|nil|1, 0, 0]")
    end
end)

test("social queries: Battle.net identity and account lookup stay separate from friend indices", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { connected = true, featuresEnabled = true, invites = { {}, {} },
                self = { bnetAccountID = 15, battleTag = "Tester#123", isAFK = true, customMessage = "hello" },
                bnet = { { bnetAccountID = 42 }, { bnetAccountID = 21, games = { { gameAccountID = 101 } } } } } })
            local _, tag, _, msg, afk = BNGetInfo()
            local before = J(BNConnected(), BNFeaturesEnabled(), BNIsSelf(15), BNIsSelf(42), tag, msg, afk,
                BNGetFriendIndex(21), BNGetFriendIndex(101), BNGetNumFriendInvites())
            ctx.character({ social = false })
            return before, BNConnected(), BNIsSelf(15), (BNGetFriendIndex(21))
        end, client), "returned [true|true|true|false|Tester#123|hello|true|2|nil|2, false, false, nil]")
    end
end)

test("social queries: Era legacy friend and game account tuples preserve IDs and nil holes", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ social = { bnet = { { bnetAccountID = 42, accountName = "Friend", note = "hello",
            games = { { gameAccountID = 88, characterName = "Mage", isOnline = true },
                { gameAccountID = 99, characterName = "Druid", playerGuid = "Player-1", wowProjectID = 2 } } } } } })
        local id, name, _, _, toon, game, _, online = BNGetFriendInfo(1)
        local _, second, client = BNGetFriendGameAccountInfo(1, 2)
        return J(id, name, toon, game, online, (select(13, BNGetFriendInfoByID(42))), BNGetNumFriendGameAccounts(1),
            second, client, (select(16, BNGetFriendGameAccountInfo(1, 2))), (select(20, BNGetGameAccountInfo(99))),
            (select(21, BNGetGameAccountInfo(99))), BNGetFriendInfoByID(1), (BNGetGameAccountInfo(42)))
    end, ERA), "returned [42|Friend|Mage|88|true|hello|2|Druid|WoW|99|Player-1|2|nil|nil]")
end)

test("action bar state: numbered pages notify synchronously without moving the slots", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ actionbars = { [1] = { type = "spell", id = 133 }, [13] = { type = "spell", id = 17 } } })
            local frame, seen = CreateFrame("Frame"), {}
            frame:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
            frame:SetScript("OnEvent", function(_, _, ...)
                seen[#seen + 1] = J(GetActionBarPage(), C_ActionBar.GetActionBarPage(), select("#", ...))
            end)
            local first = GetActionBarPage()
            C_ActionBar.SetActionBarPage(2)
            C_ActionBar.SetActionBarPage(2)
            C_ActionBar.SetActionBarPage(0)
            ChangeActionBarPage(NUM_ACTIONBAR_PAGES)
            return first, table.concat(seen, ","), C_ActionBar.GetSpell(1), C_ActionBar.GetSpell(13)
        end, client), "returned [1, 2|2|0,6|6|0, 133, 17]")
    end
end)

test("action bar state: special page indices and visibility follow the player", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local b = C_ActionBar
            ctx.character({ player = { vehicle = true, actionBar = { page = 3, bonusOffset = 2, bonusIndex = 8,
                extraIndex = 14, overrideIndex = 15, vehicleIndex = 16, tempShapeshiftIndex = 17, multiCastIndex = 18,
                override = true, extra = true, possess = true } } })
            local indices = J(b.GetActionBarPage(), GetBonusBarOffset(), b.GetBonusBarIndex(), GetExtraBarIndex(),
                b.GetOverrideBarIndex(), b.GetVehicleBarIndex(), b.GetTempShapeshiftBarIndex(), GetMultiCastBarIndex())
            local active = J(b.HasBonusActionBar(), b.HasExtraActionBar(), HasOverrideActionBar(), b.HasVehicleActionBar(),
                b.HasTempShapeshiftActionBar(), b.IsPossessBarVisible())
            ctx.character({ player = false })
            return indices, active, b.GetActionBarPage(), b.GetBonusBarOffset(), HasExtraActionBar(), b.HasOverrideActionBar(), b.HasVehicleActionBar()
        end, client), "returned [3|2|8|14|15|16|17|18, true|true|true|true|false|true, 1, 0, false, false, false]")
    end
end)

test("action bar state: slot flags and membership change with spell activity and equipment", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local b = C_ActionBar
            ctx.character({ active = { 78 }, equipment = { [16] = { id = 5001, maxStack = 1 } },
                actionbars = { [1] = { type = "spell", id = 78, attack = true }, [2] = { type = "spell", id = 75, autoRepeat = true },
                    [3] = { type = "item", id = 5001 }, [4] = { type = "item", id = 118, consumable = true, stackable = true } } })
            local before = J(b.IsAttackAction(1), IsCurrentAction(1), b.IsAutoRepeatAction(2), b.IsCurrentAction(2),
                b.IsOnBarOrSpecialBar(78), b.IsOnBarOrSpecialBar(5001), b.IsConsumableAction(3), IsStackableAction(3),
                b.IsConsumableAction(4), b.IsStackableAction(4))
            ctx.character({ active = false })
            local stopped = b.IsCurrentAction(1)
            ctx.character({ actionbars = false })
            return before, stopped, b.IsAttackAction(1), b.IsAutoRepeatAction(2), b.IsOnBarOrSpecialBar(78), b.IsStackableAction(4)
        end, client), "returned [true|true|true|false|true|false|false|false|true|true, false, false, false, false, false]")
    end
end)

test("action bar state: visibility changes wait for the server mirror", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { actionBar = { toggles = { true, false, true, false, true, false, true } } } })
            SetActionBarToggles(false, true, false, true, false, true, false)
            local before = J(GetActionBarToggles())
            ctx.settle()
            return before, J(GetActionBarToggles())
        end, client, { delayedServer = true }), "returned [true|false|true|false|true|false|true, false|true|false|true|false|true|false]")
    end
end)

test("action bar state: pet autocast follows its pet action even on a different bar slot", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ pet = { name = "Pet", actions = { { name = "Attack", attack = true, usable = false },
                { name = "Growl", autoCastAllowed = true, spellID = 2649 } } },
                actionbars = { [7] = { type = "spell", id = 2649, petSlot = 2 }, [8] = { type = "spell", id = 133 } } })
            local b = C_ActionBar
            local before = J(GetPetActionsUsable(), GetPetActionSlotUsable(1), GetPetActionSlotUsable(2), IsPetAttackAction(1),
                b.IsAutoCastPetAction(7), b.GetActionAutocast(7))
            b.ToggleAutoCastPetAction(7)
            b.ToggleAutoCastPetAction(8)
            local enabled = J(b.IsEnabledAutoCastPetAction(7), b.IsEnabledAutoCastPetAction(8), (select(6, GetPetActionInfo(2))), GetActionAutocast(7))
            ctx.character({ pet = false })
            return before, enabled, GetPetActionsUsable(), b.GetActionAutocast(7)
        end, client), "returned [true|false|true|true|true|true|false, true|false|true|true|true, false, false, false]")
    end
end)

test("challenge queries: history filters combine without mutating stored runs", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local m = C_MythicPlus
            ctx.character({ challenge = { season = 10, mythicPlusActive = true, currentAffixes = { { id = 9, seasonID = 10 } },
                history = { { level = 4, season = 10, thisWeek = true, completed = true },
                    { level = 5, season = 10, thisWeek = true, completed = false },
                    { level = 7, season = 10, thisWeek = false, completed = true },
                    { level = 8, season = 9, thisWeek = false, completed = true } } } })
            local runs = m.GetRunHistory()
            runs[1].level = 99
            m.GetCurrentAffixes()[1].id = 0
            local before = J(m.IsMythicPlusActive(), m.GetCurrentSeason(), m.GetCurrentAffixes()[1].id, #runs,
                m.GetRunHistory()[1].level, #m.GetRunHistory(false, true), #m.GetRunHistory(true), #m.GetRunHistory(true, true),
                #m.GetRunHistory(true, false, true), #m.GetRunHistory(true, true, true))
            ctx.state({ challenge = false })
            return before, m.IsMythicPlusActive(), #m.GetRunHistory(), select("#", m.GetCurrentAffixes())
        end, client), "returned [true|10|9|1|4|2|3|4|2|3, false, 0, 0]")
    end
end)

test("challenge queries: per-map ratings, completion, leaderboard updates and owned instance IDs", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local m, c = C_MythicPlus, C_ChallengeMode
            ctx.state({ keystone = { mapID = 375, level = 12 }, challenge = { maps = { [375] = { mapID = 2290,
                affixScores = { { name = "Tyrannical", score = 110 } }, bestOverallScore = 211,
                inTime = { level = 9 }, overtime = { level = 10 } } }, completion = { mapChallengeModeID = 375, level = 9 },
                mapScores = { { mapChallengeModeID = 375, dungeonScore = 211 } }, guildLeaders = { { name = "Tester", keystoneLevel = 12 } } } })
            local got = watch("CHALLENGE_MODE_MAPS_UPDATE", "CHALLENGE_MODE_LEADERS_UPDATE", "MYTHIC_PLUS_CURRENT_AFFIX_UPDATE")
            m.RequestMapInfo()
            c.RequestLeaders(375)
            m.RequestCurrentAffixes()
            ctx.advance(0)
            local a, b = m.GetSeasonBestForMap(375)
            local scores, overall = m.GetSeasonBestAffixScoreInfoForMap(375)
            a.level = 42
            c.GetGuildLeaders()[1].name = "changed"
            c.GetChallengeCompletionInfo().level = 42
            local before = J(m.GetOwnedKeystoneMapID(), m.GetOwnedKeystoneChallengeMapID(), c.GetChallengeCompletionInfo().level,
                m.GetSeasonBestForMap(375).level, b.level, scores[1].score, overall, c.GetGuildLeaders()[1].name,
                c.GetMapScoreInfo()[1].dungeonScore, select("#", m.GetSeasonBestForMap(379)), select("#", m.GetSeasonBestAffixScoreInfoForMap(379)))
            ctx.state({ keystone = false })
            return before, select("#", m.GetOwnedKeystoneMapID()), table.concat(got, ",")
        end, client), "returned [2290|375|9|9|10|110|211|Tester|211|2|0, 0, CHALLENGE_MODE_MAPS_UPDATE,CHALLENGE_MODE_LEADERS_UPDATE,MYTHIC_PLUS_CURRENT_AFFIX_UPDATE]")
    end
end)

test("challenge queries: Forever slot removal, map eligibility, launch and reset share state", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChallengeMode
        ctx.character({ instance = { instanceID = 2290 }, bags = { [0] = { slots = { [1] = 180653, [2] = 118 } } } })
        ctx.state({ keystone = { itemID = 180653, mapID = 375, level = 12, affixes = { 9 } },
            challenge = { maps = { [375] = { mapID = 2290 } }, modifiers = { [12] = { damage = 25, health = 20 } } } })
        local got = watch("CHALLENGE_MODE_START", "CHALLENGE_MODE_RESET")
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local before = J(c.CanUseKeystoneInCurrentMap(loc), c.CanUseKeystoneInCurrentMap(ItemLocation:CreateFromBagAndSlot(0, 2)),
            c.StartChallengeMode(), c.RemoveKeystone(), c.GetPowerLevelDamageHealthMod(12))
        c.SlotKeystone()
        local removed = c.RemoveKeystone()
        c.SlotKeystone()
        c.ClearKeystone()
        local cleared = not c.HasSlottedKeystone()
        c.SlotKeystone()
        local started = c.StartChallengeMode()
        ctx.advance(0)
        local mid = J(removed, cleared, started, c.StartChallengeMode(), c.HasSlottedKeystone(), c.GetActiveChallengeMapID(),
            c.CanUseKeystoneInCurrentMap(loc), c.GetDeathCount())
        c.Reset()
        c.Reset()
        ctx.advance(0)
        ctx.character({ instance = { instanceID = 1234 } })
        return before, mid, c.IsChallengeModeActive(), c.CanUseKeystoneInCurrentMap(loc), table.concat(got, ",")
    end, FOREVER), "returned [true|false|false|false|25|20, true|true|true|false|false|375|false|0|0, false, false, CHALLENGE_MODE_START|375,CHALLENGE_MODE_RESET|375]")
end)

test("challenge queries: replacing the owned key invalidates an old slot", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChallengeMode
        ctx.state({ keystone = { mapID = 375, level = 5 } })
        c.SlotKeystone()
        ctx.state({ keystone = { mapID = 376, level = 6 } })
        return c.HasSlottedKeystone(), c.StartChallengeMode(), C_MythicPlus.GetOwnedKeystoneChallengeMapID()
    end, FOREVER), "returned [false, false, 376]")
end)

test("challenge queries: separate score thresholds, power levels and map times", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ challenge = { active = { mapID = 375, deaths = 3, timeLost = 15 },
            scoreColors = { { 500, 0, 1, 0 } }, levelColors = { { 4, 0, 1, 0 }, { 2, 1, 0, 0 } }, dungeonColors = { { 100, 0, 0, 1 } } } })
        local c = C_ChallengeMode
        return J(c.GetDungeonScoreRarityColor(600).g, c.GetKeystoneLevelRarityColor(5).g, c.GetKeystoneLevelRarityColor(3).r,
            c.GetSpecificDungeonScoreRarityColor(100).b, select("#", c.GetPowerLevelDamageHealthMod(99)), c.GetDeathCount())
    end, FOREVER), "returned [1|1|1|1|0|3|15]")
    T.eq(ok(9, function(ctx)
        ctx.state({ challenge = { maps = { [2] = { times = { 30, 20, 10 } } } } })
        local times = C_ChallengeMode.GetChallengeModeMapTimes(2)
        times[1] = 0
        return table.concat(C_ChallengeMode.GetChallengeModeMapTimes(2), ",")
    end, ERA), "returned [30,20,10]")
end)

test("spell queries: filtered aura IDs and application counts track replacement", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ auras = { player = {
            { name = "Curse", instanceID = 4, harmful = true },
            { name = "Guard", instanceID = 8, source = "player", count = 1 },
            { name = "Ward", instanceID = 10, source = "player", count = 5 },
        } } })
        local a = C_UnitAuras
        local ids = a.GetUnitAuraInstanceIDs("player", "HELPFUL|PLAYER", 1)
        local before = J(#ids, ids[1], a.GetAuraApplicationDisplayCount("player", 8),
            a.GetAuraApplicationDisplayCount("player", 10, 2, 5), a.GetAuraApplicationDisplayCount("player", 10, 2, 4))
        ctx.character({ auras = false })
        return J(before, #a.GetUnitAuraInstanceIDs("player", "HELPFUL"), a.GetAuraDataByAuraInstanceID("player", 10) == nil)
    end, FOREVER), "returned [1|8||5|*|0|true]")
end)

test("spell queries: aura durations use the matching unit and explicit refresh prediction", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { wantsAlteredForm = true }, spellbook = { tabs = { { spells = {
            { id = 100, privateAura = true, cooldownAuraID = 101, baseDuration = 8 } } } } },
            auras = { player = { { name = "Guard", spellId = 100, instanceID = 12, duration = 9, refreshDuration = 10 } } } })
        local a = C_UnitAuras
        return J(a.AuraIsPrivate(100), a.AuraIsPrivate(101), a.GetCooldownAuraBySpellID(100), a.WantsAlteredForm("player"),
            a.GetAuraBaseDuration("player", 12), a.GetRefreshExtendedDuration("player", 12), a.GetAuraBaseDuration("target", 12) == nil)
    end, FOREVER), "returned [true|false|101|true|8|10|true]")
end)

test("spell queries: override lookup distinguishes no replacement from identity", function()
    charError({ spellbook = { tabs = {}, overrides = { [1] = 3, [2] = 3 } } }, "one base spell ID")
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = {}, overrides = { [78] = 100 } } })
        return J(FindBaseSpellByID(100), FindSpellOverrideByID(78))
    end, ERA), "returned [78|100]")
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { overrides = { [78] = 100 }, tabs = { { spells = { 78, 100 } } } } })
        local b = C_SpellBook
        local before = J(C_Spell.GetBaseSpell(100), C_Spell.GetOverrideSpell(78), b.FindBaseSpellByID(100), b.FindSpellOverrideByID(78))
        ctx.character({ spellbook = false })
        return J(before, C_Spell.GetBaseSpell(100), C_Spell.GetOverrideSpell(78), b.FindBaseSpellByID(100) == nil, b.FindSpellOverrideByID(78) == nil)
    end, FOREVER), "returned [78|100|78|100|100|78|true|true]")
end)

test("spell queries: book rank, passive and auto attack follow slot and bank", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { { id = 6603, autoAttack = true }, { id = 78, name = "Strike", rank = "Rank 1" } } },
            { spells = { { id = 284, name = "Strike", rank = "Rank 2" }, { id = 99, passive = true } } } } } })
        local b = C_SpellBook
        b.PickupSpellBookItem(2, 0)
        assert(CursorHasSpell())
        local before = J(b.IsSpellBookItemPassive(4, 0), b.IsAutoAttackSpellBookItem(1, 0), b.IsSpellBookItemLowRank(2, 0),
            b.IsSpellBookItemLowRank(3, 0), C_Spell.IsAutoAttackSpell(6603), J(GetCursorInfo()))
        ctx.character({ spellbook = { tabs = { { spells = { 6603, { id = 78, name = "Strike", rank = "Rank 1" } } } } } })
        return J(before, b.IsSpellBookItemLowRank(2, 0), b.IsSpellBookItemPassive(4, 0))
    end, FOREVER), "returned [true|true|true|false|true|spell|2|spell|78|false|false]")
end)

test("spell queries: display count, autocast and flags follow configured spells and charges", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = {
            { id = 78, name = "Strike", consumable = true, useCount = 7, autoCastAllowed = true },
            { id = 100, pressHoldRelease = true } } } } },
            cooldowns = { spells = { [100] = { charges = { current = 2, max = 3 } } } } })
        local s = C_Spell
        return J(s.GetSpellDisplayCount(78, 6, "+"), s.GetSpellDisplayCount(78, 7), s.GetSpellDisplayCount(100),
            s.IsConsumableSpell("Strike"), s.IsPressHoldReleaseSpell(100), s.IsPressHoldReleaseSpell(78), J(s.GetSpellAutoCast(78)))
    end, FOREVER), "returned [+|7|2|true|true|false|true|false]")
end)

test("spell queries: loss of control tuple and duration both reset", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ cooldowns = { spells = { [78] = { lossOfControl = { start = 2, duration = 6 } } } } })
        local s = C_Spell
        local before = J(J(s.GetSpellLossOfControlCooldown(78)), s.GetSpellLossOfControlCooldownDuration(78):GetTotalDuration())
        ctx.character({ cooldowns = false })
        return J(before, J(s.GetSpellLossOfControlCooldown(78)), s.GetSpellLossOfControlCooldownDuration(78):GetTotalDuration())
    end, ERA), "returned [2|6|6|0|0|0]")
end)

-- Forever exposes the garrison namespace. The landing page uses garrison type IDs,
-- whereas mission lists use follower type IDs and can overlap during completion.
test("garrison queries: sites and follower equipment keep identities separate", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { sites = { [2] = { buildings = { { buildingID = 15, plotID = 24 }, { plotID = 30 } } }, [3] = {} },
            followers = { { followerID = "0x100", garrFollowerID = 17, name = "Scout", level = 30 } },
            items = { ["0x100"] = { weaponItemID = 101, weaponItemLevel = 60, armorItemID = 202, armorItemLevel = 55 } } } })
        g.GetBuildings(2)[1].plotID = 99
        g.GetFollowerInfo(17).name = "changed"
        local before = J(g.HasGarrison(2), g.HasGarrison(3), g.HasGarrison(9), #g.GetBuildings(2), #g.GetBuildings(3), g.GetBuildings(2)[1].plotID,
            g.GetFollowerInfo("0x100").name, g.GetFollowerInfo(17).followerID, J(g.GetFollowerItems("0x100")))
        ctx.state({ garrison = false })
        return J(before, g.HasGarrison(2), #g.GetBuildings(2), g.GetFollowerInfo(17) == nil, g.GetFollowerItems("0x100") == nil)
    end, FOREVER), "returned [true|true|false|2|0|24|Scout|0x100|101|60|202|55|false|0|true|true]")
end)

test("garrison roster: follower and database identities, collection, caps, activation limits and healing", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { followerTypes = { [1] = { softCap = 0, garrisonType = 2 } },
            activationsRemaining = { [2] = 1 }, dailyActivations = 2, followers = {
                { followerID = "a", garrFollowerID = 3, followerTypeID = 1, name = "Scout", level = 12, xp = 50, levelXP = 80,
                    classSpec = 7, className = "Ranger", portraitIconID = 33, iLevel = 55, health = 4, maxHealth = 12 },
                { garrFollowerID = 4, followerTypeID = 1, name = "Unknown", isCollected = false },
                { followerID = "b", followerTypeID = 2, isAutoTroop = true },
            } } })
        local list = g.GetFollowers(1)
        list[1].name = "mutated"
        local before = J(#list, #g.GetAutoTroops(2), g.GetNumFollowers(1), g.IsFollowerCollected(4), g.IsAboveFollowerSoftCap(1),
            g.GetFollowerNameByID(3), g.GetFollowerClassSpec("a"), g.GetFollowerPortraitIconIDByID(3), g.GetFollowerItemLevelAverage("a"),
            g.GetFollowerLevel("a"), g.GetFollowerXP("a"), g.GetFollowerLevelXP("a"), g.SearchForFollower("a", "RANG"))
        g.SetFollowerInactive("a", true)
        local inactive = g.GetNumActiveFollowers(1)
        g.SetFollowerInactive("a", false)
        g.SetFollowerInactive("a", true)
        g.SetFollowerInactive("a", false)
        g.SetFollowerFavorite("a", true)
        g.RenameFollower("a", "Runner")
        g.RushHealFollower("a")
        local f = g.GetFollowerInfo(3)
        g.RemoveFollower("a", true)
        return J(before, inactive, g.GetNumFollowerActivationsRemaining(2), f.isInactive, f.isFavorite, f.name, f.health,
            g.IsFollowerCollected(3), g.GetNumFollowers(1))
    end, FOREVER), "returned [2|1|1|false|true|Scout|7|33|55|12|50|80|true|0|0|true|true|Runner|12|false|0]")
end)

test("garrison roster: indexed abilities, counters, spell targeting and detached results", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { abilities = {
            [11] = { name = "Ward", icon = 123, counter = { id = 2, name = "Curse", icon = 77, factor = 1 } },
            [12] = { name = "Gift", isTrait = true }, [13] = { name = "Tree", isSpecialization = true }, [14] = { name = "Block" },
        }, followers = { { followerID = "x", garrFollowerID = 1, followerTypeID = 3, abilities = { 11, 12, 13 },
            unlockables = { 14 }, recentTraits = { 12, 33 }, zoneSupportAbilities = { 55, 66 } } },
            followerSpell = { abilityID = 14, temporary = true, rerollAbilities = true } } })
        local a, future = g.GetFollowerAbilities("x")
        a[1].name = "changed"
        local before = J(#a, future[1].name, g.GetFollowerAbilityName(11), g.GetFollowerAbilityAtIndexByID(1, 1),
            g.GetFollowerTraitAtIndex("x", 1), g.GetFollowerSpecializationAtIndex("x", 1), g.GetNumFollowersForMechanic(3, 2),
            J(g.GetFollowerAbilityCounterMechanicInfo(11)), J(g.GetFollowerRecentlyGainedTraitIDs("x")), J(g.GetFollowerZoneSupportAbilities("x")),
            g.TargetSpellHasFollowerTemporaryAbility(), J(g.TargetSpellHasFollowerReroll()))
        g.CastSpellOnFollowerAbility("x", 99)
        local valid = g.CanSpellTargetFollowerIDWithAddAbility("x")
        g.CastSpellOnFollowerAbility("x", 11)
        return J(before, valid, g.GetFollowerAbilityAtIndex("x", 1), g.CanSpellTargetFollowerIDWithAddAbility("x"), g.GetNumFollowersForMechanic(3, 2))
    end, FOREVER), "returned [3|Block|Ward|11|12|13|1|2|Curse|77|1|12|33|55|66|true|true|true|false|true|14|false|0]")
end)

test("garrison roster: plot occupancy and mission reservations block conflicting assignments", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { sites = { [2] = { buildings = { { plotID = 5, buildingID = 9 } } } },
            followers = { { followerID = "x", garrFollowerID = 1, followerTypeID = 3, name = "Smith", level = 4, quality = 2 },
                { followerID = "y", followerTypeID = 3 }, { followerID = "z", followerTypeID = 3 } },
            missions = { { missionID = 3, followers = { "z" } } } } })
        g.RemoveFollower("z", true)
        g.AssignFollowerToBuilding(5, "z")
        local possible = g.GetPossibleFollowersForBuilding(3, 5)
        g.AssignFollowerToBuilding(5, "x")
        g.AssignFollowerToBuilding(5, "y")
        local name, level, quality, id, db = g.GetFollowerInfoForBuilding(5)
        local assigned = g.GetFollowerInfo("x").plotID
        g.RemoveFollowerFromBuilding(5)
        return J(#possible, g.GetNumFollowers(3), name, level, quality, id, db, assigned, g.GetFollowerInfoForBuilding(5) == nil)
    end, FOREVER), "returned [2|3|Smith|4|2|x|1|5|true]")
end)

test("garrison roster: recruitment preferences, indexed hire, events, categories and reset", function()
    T.eq(ok(9, function(ctx)
        local g, got = C_Garrison, watch("GARRISON_RECRUITMENT_FOLLOWERS_GENERATED", "GARRISON_RECRUIT_FOLLOWER_RESULT",
            "GARRISON_RECRUITMENT_NPC_CLOSED", "GARRISON_FOLLOWER_CATEGORIES_UPDATED")
        ctx.state({ garrison = { abilities = { [12] = { name = "Tracker", isTrait = true, icon = 7, description = "Trail" } },
            recruiter = { traits = { 12 }, candidates = { { followerID = "x", garrFollowerID = 8, name = "Scout",
                followerTypeID = 1, abilities = { 12 } } } }, classSpecCategories = { { name = "Scout" } }, shipDeath = { 1, 2, 3, 4, 5, 6 } } })
        local out = { 1, 2 }
        g.GetRecruiterAbilityList(true, out)
        g.SetRecruitmentPreferences(0, 12)
        local before = J(#out, out[1].name, J(g.GetRecruitmentPreferences()), g.CanGenerateRecruits())
        g.GenerateRecruits(0, 12)
        local ready = J(#g.GetAvailableRecruits(), g.GetRecruitAbilities(1)[1].name, g.CanGenerateRecruits())
        g.RecruitFollower(2)
        g.RecruitFollower(1)
        g.CloseRecruitmentNPC()
        g.RequestClassSpecCategoryInfo()
        ctx.advance(0)
        local after = J(#got, g.GetFollowerNameByID(8), #g.GetAvailableRecruits(), g.GetClassSpecCategoryInfo()[1].name, J(g.GetShipDeathAnimInfo()))
        ctx.state({ garrison = false })
        return J(before, ready, after, #g.GetFollowers(1), g.CanGenerateRecruits())
    end, FOREVER), "returned [1|Tracker|false|Tracker|Trail|7|12|true|1|Tracker|false|4|Scout|0|Scout|1|2|3|4|5|6|0|false]")
end)

test("delves census: party eligibility and entrance selection use tier numbers", function()
    T.eq(ok(9, function(ctx)
        local c = C_DelvesUI
        ctx.state({ delves = { entrance = { mapID = 5, type = Enum.TieredEntranceType.Delve,
            tiers = { { tier = 3, unlocked = true, rewards = { { id = 20 } } },
                { tier = 4, unlocked = false, lockedReason = "Locked" } } },
            party = { [5] = { { playerName = "Friend", maxEligibleLevel = 2 } } },
            eligible = { player = true } } })
        local events = watch("PARTY_ELIGIBILITY_FOR_DELVE_TIERS_CHANGED", "WALK_IN_DATA_UPDATE")
        c.RequestPartyEligibilityForDelveTiers(7)
        c.RequestPartyEligibilityForDelveTiers(c.GetDelveEntranceMapID())
        local enabled, reason = c.IsDelveEntranceTierEnabled(4)
        c.SelectDelveEntranceTier(4)
        local before = J(enabled, reason, c.HasActiveDelve(), c.IsEligibleForActiveDelveRewards("player"))
        c.GetDelveEntranceTiers()[1].rewards[1].id = 99
        c.SelectDelveEntranceTier(3)
        c.SelectDelveEntranceTier(1)
        ctx.advance(0)
        return J(before, c.HasActiveDelve(), c.GetActiveDelveTier().rewards[1].id, c.IsEligibleForActiveDelveRewards("player"),
            c.IsEligibleForActiveDelveRewards("party1"), #events, events[1], events[2])
    end, FOREVER), "returned [false|Locked|false|false|true|20|true|false|2|PARTY_ELIGIBILITY_FOR_DELVE_TIERS_CHANGED|Friend|2|WALK_IN_DATA_UPDATE]")
end)

test("delves census: active party, current lair and world difficulty remain distinct", function()
    T.eq(ok(9, function(ctx)
        local c = C_DelvesUI
        ctx.state({ scenario = { delve = true } })
        local before = J(c.HasActiveDelve(), c.GetActiveDelveTier() == nil)
        ctx.state({ scenario = false, delves = { entrance = { type = Enum.TieredEntranceType.Lairs,
            tiers = { { tier = 8, unlocked = true, queueAsLFG = true } } } } })
        c.SelectDelveEntranceTier(8)
        local lair = J(c.HasActiveDelve(), c.HasActiveLair(), c.HasActiveLFGLair(), c.IsInLair())
        ctx.state({ delves = { entrance = { type = Enum.TieredEntranceType.WorldTier,
            tiers = { { tier = 2, unlocked = true } } } } })
        c.SelectDelveEntranceTier(2)
        return J(before, lair, c.GetWorldTierDifficultyForActivePlayer(), c.HasActiveLair())
    end, FOREVER), "returned [true|true|false|true|true|false|2|false]")
end)

test("delves census: companion roles, trees and optional player data", function()
    T.eq(ok(9, function(ctx)
        local c = C_DelvesUI
        ctx.state({ delves = { companionID = 2, companions = {
            [2] = { treeID = 21, roleNodeID = 12, roleSubtrees = { [0] = 14 }, curioNodes = { [1] = 17 } },
            [4] = { treeID = 41, pdeID = 15, roleNodeID = 18, creatureDisplayInfoID = 77 } } } })
        return J(c.GetCompanionInfoForActivePlayer(), c.GetTraitTreeForCompanion(), c.GetRoleNodeForCompanion(),
            c.GetRoleNodeForCompanion(4), c.GetRoleSubtreeForCompanion(0), c.GetCurioNodeForCompanion(1),
            c.GetCreatureDisplayInfoForCompanion(4), c.IsTraitTreeForCompanion(41), c.IsTraitTreeForCompanion(14),
            select("#", c.GetPlayerCompanionPDEID()), c.GetPlayerCompanionPDEID(4))
    end, FOREVER), "returned [2|21|12|18|14|17|77|true|false|0|15]")
end)

test("delves census: curio acknowledgements are scoped to the slot", function()
    T.eq(ok(9, function(ctx)
        local c = C_DelvesUI
        ctx.state({ delves = { rarities = { [61] = 3 }, curioLinks = { [11] = { [3] = "Rare" } } } })
        c.SaveSeenCuriosBySlotType(1, { 10 })
        c.SaveSeenCuriosBySlotType(1, { 11 })
        local ids = c.GetUnseenCuriosBySlotType(1, { 10, 11, 12 })
        return J(#ids, ids[1], #c.GetUnseenCuriosBySlotType(2, { 10, 11 }),
            c.GetCurioLink(11, c.GetCurioRarityByTraitCondAccountElementID(61)))
    end, FOREVER), "returned [1|12|2|Rare]")
end)

test("delves census: map filters and reward context preserve item variants", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ location = { maps = { [5] = { pois = { { areaPoiID = 1 }, { areaPoiID = 7, delve = true } } } } } })
        ctx.state({ delves = { season = 3, factionID = 7, affixSpellIDs = { 45 },
            previews = { [21] = { [3] = { link = "Low", quality = 1 }, [4] = { link = "High", quality = 4 } } } } })
        local c, ids = C_DelvesUI, C_AreaPoiInfo.GetDelvesForMap(5)
        return J(#ids, ids[1], #C_AreaPoiInfo.GetDelvesForMap(6), c.GetCurrentDelvesSeasonNumber(), c.GetDelvesFactionForSeason(),
            c.GetDelvesAffixSpellsForSeason()[1], C_Item.GetDelvePreviewItemLink(21, 3), C_Item.GetDelvePreviewItemQuality(21, 4))
    end, FOREVER), "returned [1|7|0|3|7|45|Low|4]")
end)

test("housing editor census: leaving the house clears selection and enables exterior mode", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local e, mode, result = C_HouseEditor, Enum.HouseEditorMode, Enum.HousingResult
            ctx.state({ housing = { enabled = true, inside = true, editorMode = mode.Layout,
                layout = { selectedRoomGUID = "R", rooms = { R = { roomID = 1 } } } } })
            C_Housing.LeaveHouse()
            return J(C_Housing.IsInsidePlot(), e.IsHouseEditorActive(), C_HousingLayout.GetSelectedRoom() == nil,
                e.GetHouseEditorModeAvailability(mode.Layout) == result.NotInsideHouse,
                e.ActivateHouseEditorMode(mode.ExteriorCustomization) == result.Success)
        end, toc), "returned [true|false|true|true|true]")
    end
end)

test("housing editor census: disabled service, legacy flag and mode transitions", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local e, mode, result = C_HouseEditor, Enum.HouseEditorMode, Enum.HousingResult
            local off = J(e.EnterHouseEditor() == result.ServiceNotAvailable, e.IsHouseEditorActive(), e.IsHouseEditorStatusAvailable())
            ctx.state({ flags = { houseEditor = true } })
            local legacy = e.IsHouseEditorActive()
            e.LeaveHouseEditor()
            ctx.state({ housing = { enabled = true, inside = true, modeResults = { [mode.ExpertDecor] = result.PermissionDenied } } })
            ctx.advance(0) -- Deliver the legacy editor exit before watching the next session.
            local events = watch("HOUSE_EDITOR_MODE_CHANGED")
            local a = J(e.EnterHouseEditor() == result.Success, e.IsHouseEditorModeActive(mode.BasicDecor),
                e.ActivateHouseEditorMode(mode.Layout) == result.Success, e.GetActiveHouseEditorMode() == mode.Layout,
                e.ActivateHouseEditorMode(mode.ExpertDecor) == result.PermissionDenied, e.IsHouseEditorModeActive(mode.Layout))
            e.LeaveHouseEditor()
            ctx.advance(0)
            return J(off, legacy, a, e.IsHouseEditorActive(), #events, events[3])
        end, toc), "returned [true|false|false|true|true|true|true|true|true|true|false|3|HOUSE_EDITOR_MODE_CHANGED|0]")
    end
end)

test("housing editor census: layout tracks occupied floors, selection and room cost separately", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local l = C_HousingLayout
            ctx.state({ housing = { enabled = true, inside = true, editorMode = Enum.HouseEditorMode.Layout,
                layout = { baseRoomGUID = "Base", budget = 12, viewedFloor = 0, selectedRoomGUID = "Top",
                    rooms = { Base = { roomID = 5, floor = 0, cost = 1 }, Top = { roomID = 6, floor = 1, cost = 4, hasStairs = true } } },
                decor = { D = { roomGUID = "Top" } } } })
            l.SetViewedFloor(1)
            l.SetViewedFloor(99)
            local a = J(l.GetNumFloors(), l.GetViewedFloor(), l.GetRoomPlacementBudget(), l.GetSpentPlacementBudget(),
                l.IsBaseRoom("Base"), l.GetSelectedRoom(), l.HasStairs(6), l.HasAnySelections())
            l.RemoveRoom("Base")
            l.RemoveRoom("Top")
            local b = J(l.AnyRoomsOnFloor(1), l.GetNumActiveRooms(), l.GetSpentPlacementBudget(), l.HasAnySelections(), ctx.state().housing.decor.D.stored)
            l.SelectFloorplan(7)
            local c = l.GetSelectedFloorplan()
            l.CancelActiveLayoutEditing()
            return J(a, b, c, l.HasSelectedFloorplan())
        end, toc), "returned [2|1|12|5|true|Top|true|true|false|1|1|false|true|7|false]")
    end
end)

test("housing editor census: room drag validates target and leaves doors linked", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local l = C_HousingLayout
            ctx.state({ housing = { enabled = true, inside = true, editorMode = Enum.HouseEditorMode.Layout, layout = {
                selectedRoomGUID = "Side", rooms = { Base = { roomID = 1, components = { [3] = {} } },
                    Side = { roomID = 2, components = { [1] = {} } } } } } })
            l.StartDrag()
            local a = J(l.IsDraggingRoom(), l.HasValidConnection("Base", 3, 2))
            l.MoveDraggedRoom(1, "Base", 4)
            l.MoveDraggedRoom(1, "Base", 3)
            local rooms = ctx.state().housing.layout.rooms
            return J(a, l.IsDraggingRoom(), l.HasValidConnection("Base", 3, 2), rooms.Base.components[3].connectedRoomGUID,
                rooms.Side.components[1].connectedRoomGUID)
        end, toc), "returned [true|true|false|false|Side|Base]")
    end
end)

test("housing editor census: exterior rejects locked options and separates detach from storage", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local e, action = C_HouseExterior, Enum.HousingFixtureDecorAction
            ctx.state({ housing = { enabled = true, inside = true, onPlot = true, editorMode = Enum.HouseEditorMode.ExteriorCustomization,
                exterior = { selectedPoint = 19, size = 2, sizeOptions = { { size = 2 }, { size = 3, isLocked = true }, { size = 4 } },
                    points = { [19] = { selectedFixtureID = 7, canSelectionBeRemoved = true,
                        fixtureOptions = { { fixtureID = 7 }, { fixtureID = 8 } } } } },
                decor = { A = { ownerHash = 19 }, B = { coreFixtureType = Enum.HousingFixtureType.Door } } } })
            e.GetSelectedFixturePointInfo().fixtureOptions[1].fixtureID = 9
            e.SetHouseExteriorSize(3, action.Store)
            local a = J(e.GetCurrentHouseExteriorSize(), e.IsAnyDecorAttachedToSelectedFixturePoint(), e.GetSelectedFixturePointInfo().fixtureOptions[1].fixtureID)
            e.SelectFixtureOption(8, action.Detach)
            local b = J(e.GetSelectedFixturePointInfo().selectedFixtureID, e.IsAnyDecorAttachedToSelectedFixturePoint(), e.IsAnyDecorAttachedToDoor())
            e.SetHouseExteriorSize(4, action.Store)
            e.SetExteriorDecorHidden(true)
            local decor = ctx.state().housing.decor
            return J(a, b, e.GetHouseExteriorSizeOptions().selectedSize, e.IsExteriorDecorHidden(), decor.A.stored == true, decor.B.stored)
        end, toc), "returned [2|true|7|8|false|true|4|true|false|true]")
    end
end)

test("housing editor census: Forever blueprint requests replace stale context and select a floorplan", function()
    T.eq(ok(9, function(ctx)
        local b, l = C_HousingBlueprint, C_HousingLayout
        ctx.state({ housing = { enabled = true, inside = true, houseGUID = "H", layout = {},
            blueprints = { groups = { { name = "Rooms", entries = {
                { blueprintID = 9, shareCode = "abc", name = "Hall", blueprintType = Enum.HousingBlueprintType.Room, roomID = 8 }
            } } }, contents = { abc = { contentGroups = {}, blockingRequirementFlags = 0 } } } } })
        local got = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("HOUSING_BLUEPRINT_CONTENTS_RECEIVED")
        f:RegisterEvent("HOUSING_BLUEPRINT_CONTENTS_FAILURE")
        f:SetScript("OnEvent", function(_, event, data) got[#got + 1] = type(data) == "table" and data.targetHouseGUID or event end)
        b.RequestBlueprintContents("missing")
        b.RequestBlueprintContentsForContext("abc", "Other")
        ctx.advance(0)
        b.StartImportRoomBlueprint("abc")
        local a = J(#got, got[1], b.GetBlueprintTypeForCode("abc") == Enum.HousingBlueprintType.Room, l.GetSelectedBlueprintFloorplan())
        b.RenameBlueprint(9, "Study")
        local name = ctx.state().housing.blueprints.groups[1].entries[1].name
        b.DeleteBlueprint(9)
        return J(a, name, #ctx.state().housing.blueprints.groups[1].entries, b.IsShareCodeValid("unknown"))
    end, FOREVER), "returned [1|Other|true|8|abc|Study|0|false]")
end)

test("mission census: assignment validates slot, type, capacity and follower availability", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { atMissionNPC = true, followers = {
            { followerID = "a", garrFollowerID = 7, followerTypeID = 1 },
            { followerID = "b", followerTypeID = 1 }, { followerID = "c", followerTypeID = 2 },
            { followerID = "d", followerTypeID = 1, isInactive = true },
        }, missions = { { missionID = 8, followerTypeID = 1, numFollowers = 2, name = "Scout" },
            { missionID = 9, followerTypeID = 2 }, { missionID = 10, followerTypeID = 1, inProgress = true } } } })
        local rows = { {}, {}, {} }
        g.GetAvailableMissions(rows, 1)
        rows[1].name = "Other"
        local first = J(#rows, g.GetMissionName(8), g.GetFollowerTypeByMissionID(9), g.GetMissionMaxFollowers(8),
            g.AddFollowerToMission(8, "c"), g.AddFollowerToMission(8, "d"), g.AddFollowerToMission(10, "a"),
            g.AddFollowerToMission(8, "a", 0), g.AddFollowerToMission(8, "a", 1), g.AddFollowerToMission(8, "b", 0))
        g.RemoveFollowerFromMission(8, "a", 1)
        local second = J(g.GetNumFollowersOnMission(8), g.AreMissionFollowerRequirementsMet(8),
            g.AddFollowerToMission(8, "b", 1), g.AreMissionFollowerRequirementsMet(8), g.IsAtGarrisonMissionNPC())
        g.RemoveFollowerFromMission(8, "a", 0)
        g.CloseMissionNPC()
        return J(first, second, g.GetBasicMissionInfo(8).followers[1], g.IsAtGarrisonMissionNPC())
    end, FOREVER), "returned [1|Scout|2|2|false|false|false|true|false|false|1|false|true|true|true|b|false]")
end)

test("mission census: dispatch, expiry, completion and chest share one clock", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { followers = { { followerID = "a", followerTypeID = 1 } }, missions = {
            { missionID = 7, followerTypeID = 1, numFollowers = 1, durationSeconds = 5, success = true, bonusRollSuccess = true },
        } } })
        local got = watch("GARRISON_MISSION_STARTED", "GARRISON_MISSION_FINISHED", "GARRISON_MISSION_BONUS_ROLL_COMPLETE")
        g.StartMission(7)
        local empty = #g.GetInProgressMissions(1)
        g.AddFollowerToMission(7, "a")
        g.StartMission(7)
        g.StartMission(7)
        ctx.advance(2)
        local during = J(#g.GetAvailableMissions(1), #g.GetInProgressMissions(1), g.GetFollowerMissionTimeLeftSeconds("a"),
            g.GetFollowerInfo("a").missionID, g.IsFollowerOnCompletedMission("a"))
        ctx.advance(3)
        local finished = J(g.IsFollowerOnCompletedMission("a"), #g.GetCompleteMissions(1))
        g.MarkMissionComplete(7)
        local chest = g.CanOpenMissionChest(7)
        g.MissionBonusRoll(7)
        g.MissionBonusRoll(7)
        ctx.advance(0)
        return J(empty, during, finished, chest, g.CanOpenMissionChest(7), #g.GetCompleteMissions(1),
            g.GetFollowerInfo("a").missionID == nil, #got, got[1], got[2], got[3])
    end, FOREVER), "returned [0|0|1|3|7|false|true|1|true|false|0|true|3|GARRISON_MISSION_STARTED|1|7|GARRISON_MISSION_FINISHED|1|7|GARRISON_MISSION_BONUS_ROLL_COMPLETE|7|true]")
end)

test("mission census: party modifiers and rewards are isolated from callers", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { followers = { { followerID = "a", displayIDs = { { id = 55 } } } }, missions = {
            { missionID = 9, followerTypeID = 1, followers = { "a" }, durationSeconds = 45, baseCost = 20, cost = 10,
              successChance = 84, partyBuffs = { 2 }, xpBonus = 5, currencyMultipliers = { [3] = 2 }, goldMultiplier = 4,
              followerBias = { a = -1 }, rewards = { { itemID = 8 } }, environmentCountered = true,
              counters = { a = { [19] = 3 } }, deployment = { enemies = { { displayID = 88,
                  mechanics = { { mechanicID = 19 }, { mechanicID = 20 } } } } } },
        } } })
        local _, t, _, chance, buffs, _, xp, mult, gold = g.GetPartyMissionInfo(9)
        buffs[1], mult[3] = 5, 8
        g.GetMissionRewardInfo(9)[1].itemID = 2
        local allies, enemies = g.GetMissionDisplayIDs(9)
        return J(t, chance, xp, gold, g.GetPartyBuffs(9)[1], (select(8, g.GetPartyMissionInfo(9)))[3], g.GetMissionRewardInfo(9)[1].itemID,
            g.GetFollowerBiasForMission(9, "a"), g.IsEnvironmentCountered(9), g.IsMechanicFullyCountered(9, "a", 19, 3),
            g.IsMechanicFullyCountered(9, "a", 19, 4), g.GetMissionUncounteredMechanics(9)[1][1], allies[1][1].id, enemies[1], g.GetMissionCost(9))
    end, FOREVER), "returned [45|84|5|4|2|2|8|-1|true|true|false|20|55|88|20|10]")
end)

test("mission census: adventure targeting separates follower, spell and board indices", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { followers = { { followerID = "a", garrFollowerID = 41, autoCombatStats = { attack = 72 },
            autoCombatSpells = { { autoCombatSpellID = 42, name = "Heal" } }, autoCombatAutoAttack = { autoCombatSpellID = 4 } } },
            missions = { { missionID = 17, followerTypeID = 123, boardState = { { targetIndex = 6 } },
                targeting = { [41] = { [0] = { { targetIndex = 1 } } } }, spellTargeting = { [42] = { [0] = { { targetIndex = 3 } } } },
                autoCombatResult = { winner = true, combatLog = {} } } } } })
        local spells, attack = g.GetFollowerAutoCombatSpells("a", 2)
        spells[1].name = "Modified"
        g.SetAutoCombatSpellFastForward(true)
        return J(g.HasAdventures(), g.GetFollowerAutoCombatStats(41).attack, g.GetCombatLogSpellInfo(42).name, attack.autoCombatSpellID,
            g.GetAutoMissionBoardState(17)[1].targetIndex, g.GetAutoMissionTargetingInfo(17, 41, 0)[1].targetIndex,
            g.GetAutoMissionTargetingInfoForSpell(17, 42, 0)[1].targetIndex, #g.GetAutoMissionTargetingInfoForSpell(17, 42, 1),
            g.RegenerateCombatLog(17), g.RegenerateCombatLog(18), ctx.state().garrison.fastForward)
    end, FOREVER), "returned [true|72|Heal|4|6|1|3|0|true|false|true]")
end)

test("garrison queries: both mission list signatures preserve overlap and replace stale rows", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { missions = {
            { missionID = 1, followerTypeID = 1, inProgress = true },
            { missionID = 2, followerTypeID = 1, inProgress = true, canBeCompleted = true, followers = { "0x100" } },
            { missionID = 3, followerTypeID = 1, canBeCompleted = true },
            { missionID = 4, followerTypeID = 2, inProgress = true },
        } } })
        local active, complete = g.GetInProgressMissions(1), g.GetCompleteMissions(1)
        active[2].followers[1] = "changed"
        local before = J(#active, #complete, active[2].missionID, complete[1].missionID, complete[2].missionID, g.GetCompleteMissions(1)[1].followers[1])
        g.GetInProgressMissions(active, 2)
        local ship = J(#active, active[1].missionID)
        ctx.state({ garrison = false })
        g.GetInProgressMissions(active, 2)
        return J(before, ship, #active, #g.GetCompleteMissions(1))
    end, FOREVER), "returned [2|2|2|2|3|0x100|1|4|0|0]")
end)

test("site census: site and follower types stay distinct during upgrades", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.character({ location = { mapID = 1411, x = .2, y = .3 } })
        ctx.state({ garrison = { visitAvailable = true, landingPageType = 2, sites = { [2] = {
            mapID = 1411, level = 1, mapTextureKit = "Hall", townHallX = .5, townHallY = .4,
            upgradeCost = 40, upgradeGold = 200, canUpgrade = true, plots = { { id = 7, size = 3 } } } },
            missions = { { missionID = 8, followerTypeID = 1, inProgress = true }, { missionID = 9, followerTypeID = 4, inProgress = true } } } })
        local got = watch("GARRISON_UPGRADEABLE_RESULT")
        g.RequestGarrisonUpgradeable(1)
        local before = J(J(g.GetGarrisonInfo(2)), g.IsOnGarrisonMap(), g.IsPlayerInGarrison(2), g.GetPlots(1)[1].id,
            g.GetLandingPageItems(2)[1].missionID, g.GetGarrisonUpgradeCost(1))
        g.UpgradeGarrison(1)
        g.UpgradeGarrison(1)
        g.SetUsingPartyGarrison(true)
        ctx.advance(0)
        return J(before, g.GetGarrisonInfo(2), g.CanUpgradeGarrison(), g.IsUsingPartyGarrison(), got[1])
    end, FOREVER), "returned [1|Hall|0.5|0.4|true|true|7|8|40|200|2|false|true|GARRISON_UPGRADEABLE_RESULT|true]")
end)

test("site census: plot compatibility, activation, upgrades and rollback use the owned building", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { sites = { [2] = {
            plots = { { id = 1, size = 2 }, { id = 2, size = 2 }, { id = 3, size = 1 } },
            blueprints = { { buildingID = 11, size = 2, name = "Mill", rank = 1, buildTime = 4, upgrades = { 11, 12 } },
                { buildingID = 12, size = 2, name = "Mill II", rank = 2, buildTime = 8, currencyID = 10, currencyQty = 15 } }
        } } } })
        g.PlaceBuilding(3, 11)
        local invalid = #g.GetBuildings(2)
        g.PlaceBuilding(1, 11)
        ctx.advance(1)
        local before = J(invalid, #g.GetBuildingsForPlot(1), #g.GetPlotsForBuilding(11), g.GetBuildingTimeRemaining(1),
            select(6, g.GetOwnedBuildingInfoAbbrev(1)) == true, select(25, g.GetOwnedBuildingInfo(1)))
        ctx.advance(3)
        local ready = select(9, g.GetOwnedBuildingInfoAbbrev(1))
        g.SetBuildingActive(1)
        g.UpgradeBuilding(1)
        local upgrade = J(g.GetOwnedBuildingInfo(1), select(7, g.GetOwnedBuildingInfo(1)) == 10)
        g.CancelConstruction(1)
        g.SwapBuildings(1, 2)
        return J(before, ready, upgrade, g.GetOwnedBuildingInfo(1) == nil, g.GetOwnedBuildingInfo(2), g.GetBuildings(2)[1].plotID)
    end, FOREVER), "returned [0|2|2|3|true|false|true|12|true|true|11|2]")
end)

test("site census: shipments queue serially, consume fixture reagents and respect capacity", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { shipmentContainerID = 31, shipments = {
            { containerID = 30, garrisonType = 3 }, { containerID = 31, garrisonType = 2, shipmentCapacity = 2, duration = 5,
                itemName = "Boards", itemID = 50, reagents = { { itemID = 15, name = "Log", needed = 2, quantity = 5, link = "wood" } },
                currencies = { { currencyID = 2, needed = 3, quantity = 6 } } } } } })
        g.RequestShipmentCreation(3)
        local rejected = g.GetNumPendingShipments()
        g.RequestShipmentCreation(2)
        ctx.advance(2)
        local first = J(rejected, g.GetNumPendingShipments(), select(7, g.GetPendingShipmentInfo(1)) == 3,
            select(7, g.GetPendingShipmentInfo(2)) == 8, select(5, g.GetShipmentReagentInfo(1)) == 1, g.GetShipmentReagentItemLink(1),
            g.GetShipmentReagentCurrencyInfo(1))
        ctx.advance(3)
        local ready, total = select(4, g.GetLandingPageShipmentInfoByContainerID(31))
        g.CloseTradeskillCrafter()
        return J(first, ready, total, g.GetNumShipmentReagents(), g.GetNumPendingShipments())
    end, FOREVER), "returned [0|2|true|true|true|wood|2|3|1|2|0|0]")
end)

test("site census: research checks prerequisites, isolates cost tables and clears only the alert", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { currentTreeID = 40, sites = { [3] = {} }, trees = {
            { treeID = 40, garrisonType = 3, friendshipFactionID = 11, talents = {
                { id = 41, researchDuration = 5, researchGoldCost = 4, researchCurrencyCosts = { { currencyType = 6 } } },
                { id = 42, prerequisiteTalentID = 41, playerConditionReason = "First" } } } } } })
        local got = watch("GARRISON_TALENT_RESEARCH_STARTED", "GARRISON_TALENT_COMPLETE")
        g.ResearchTalent(42, 1)
        local gold, cost, delay = g.GetTalentTreeTalentPointResearchInfo(41, 1, 40, 1, false)
        cost[1].currencyType = 8
        g.ResearchTalent(41, 1)
        g.ResearchTalent(41, 1)
        ctx.advance(2)
        local first = J(gold, delay, g.GetTalentInfo(41).researchCurrencyCosts[1].currencyType, g.GetTalentInfo(41).timeRemaining,
            g.GetCurrentGarrTalentTreeFriendshipFactionID(), g.IsTalentConditionMet(42))
        ctx.advance(3)
        local id = g.GetCompleteTalent(3)
        g.ClearCompleteTalent(3)
        return J(first, id, g.GetCompleteTalent(3) == nil, g.IsTalentConditionMet(42), g.GetTalentTreeInfo(40).talents[1].talentRank,
            g.GetTalentPointsSpentInTalentTree(40), #got, got[1], got[2])
    end, FOREVER), "returned [4|5|6|3|11|false|First|41|true|true|1|1|2|GARRISON_TALENT_RESEARCH_STARTED|3|40|41|GARRISON_TALENT_COMPLETE|3|true]")
end)

test("garrison queries: shipment routes preserve tuple positions and coalesce requests", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        local got = watch("GARRISON_LANDINGPAGE_SHIPMENTS")
        ctx.state({ garrison = { shipments = {
            { garrisonType = 2, buildingID = 10, containerID = 11, name = "Mill", texture = 4, shipmentCapacity = 8,
              shipmentsReady = 1, shipmentsTotal = 3, creationTime = 12, duration = 30, timeleftString = "20s",
              itemName = "Wood", itemIcon = 44, itemQuality = 2, itemID = 88 },
            { garrisonType = 2, containerID = 12, name = "Training", followerID = 33 },
            { garrisonType = 2, containerID = 13, name = "Supplies" }, { garrisonType = 3, containerID = 14 },
        } } })
        g.RequestLandingPageShipmentInfo()
        g.RequestLandingPageShipmentInfo()
        local pending = #got
        ctx.advance(0)
        local delivered = #got
        g.RequestLandingPageShipmentInfo()
        ctx.advance(0)
        local f, l = g.GetFollowerShipments(2), g.GetLooseShipments(2)
        return J(pending, delivered, #got, #f, f[1], #l, l[1], g.GetLooseShipments(3)[1], g.GetLandingPageShipmentInfo(13) == nil,
            select(13, g.GetLandingPageShipmentInfoByContainerID(12)), select(12, g.GetLandingPageShipmentInfoByContainerID(11)),
            J(g.GetLandingPageShipmentInfo(10)))
    end, FOREVER), "returned [0|1|2|1|12|1|13|14|true|33|88|Mill|4|8|1|3|12|30|20s|Wood|44|2|88|nil]")
end)

test("garrison queries: talent trees filter by site and class and distinguish unseen completion", function()
    T.eq(ok(9, function(ctx)
        local g = C_Garrison
        ctx.state({ garrison = { sites = { [3] = { completeTalentID = 41 }, [9] = {} }, trees = {
            { garrisonType = 3, classID = 1, treeID = 21, talents = { { id = 41 }, { id = 42, isBeingResearched = true } } },
            { garrisonType = 3, classID = 2, treeID = 22, talents = {} },
            { garrisonType = 3, isClassAgnostic = true, treeID = 23, talents = {} },
            { garrisonType = 9, classID = 1, treeID = 24, talents = {} },
        } } })
        local ids = g.GetTalentTreeIDsByClassID(3, 1)
        g.GetTalentTreeInfo(ids[1]).talents[1].id = 99
        local tree = g.GetTalentTreeInfo(ids[1])
        return J(table.concat(ids, ","), g.GetTalentTreeIDsByClassID(3, 2)[1], g.GetTalentTreeIDsByClassID(9, 1)[1],
            g.GetTalentTreeIDsByClassID(2, 1) == nil, tree.talents[1].id, tree.talents[2].isBeingResearched, g.GetCompleteTalent(3), g.GetCompleteTalent(9) == nil)
    end, FOREVER), "returned [21,23|22|24|true|41|true|41|true]")
end)

test("auction snapshot: Era matches the recorded robe including false and nil positions", function()
    local json = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", json)
    local f = assert(io.open("tools/recordings/era.json"))
    local data = f:read("*a")
    f:close()
    local call = assert(json.Json.Decode(data)).calls["GetAuctionItemInfo(list,2)"]
    local expected = call.returns
    for _, i in ipairs(call.nils) do expected[i] = nil end
    T.eq(ok(9, function(ctx)
        ctx.state({ auctions = { rows = { { name = "Hibernal Robe", texture = 132642, count = 1, qualityID = 2, usable = false,
            level = 46, levelType = "REQ_LEVEL_ABBR", minBid = 24541, minIncrement = 0, buyoutPrice = 60000,
            bidAmount = 0, highBidder = false, saleStatus = 0, itemID = 8113, hasAllInfo = true } } } })
        QueryAuctionItems("robe")
        ctx.advance(0)
        return J(GetAuctionItemInfo("list", 1))
    end, ERA), "returned [" .. J(unpack(expected, 1, call.n)) .. "]")
end)

test("auction snapshot: Era filters before paging and keeps owner selection separate", function()
    T.eq(ok(9, function(ctx)
        local rows = { { name = "Ore", classID = 1 }, { name = "Ore dust", classID = 2 } }
        for i = 1, 51 do rows[#rows + 1] = { name = "Ore", itemID = i, classID = 2, usable = true, timeLeft = 34,
            level = 12, qualityID = 2, link = "ore:" .. i, buyoutPrice = 20 } end
        ctx.state({ auctions = { rows = rows, owner = { rows[1] }, sell = { name = "Dust", itemID = 72 } } })
        local events = watch("AUCTION_ITEM_LIST_UPDATE")
        SetSelectedAuctionItem("owner", 1)
        QueryAuctionItems("ore", 10, 13, 1, true, 2, false, true, { { classID = 2 } })
        QueryAuctionItems("dust")
        local ready = CanSendAuctionQuery()
        ctx.advance(0)
        local n, total = GetNumAuctionItems("list")
        local id = select(17, GetAuctionItemInfo("list", 1))
        local link = GetAuctionItemLink("list", 1) .. "/" .. GetAuctionItemTimeLeft("list", 1)
        SetSelectedAuctionItem("list", 1)
        QueryAuctionItems("Dust")
        ctx.advance(0)
        return J(ready, #events, n, total, id, link, GetSelectedAuctionItem("owner"), GetSelectedAuctionItem("list"),
            GetAuctionItemInfo("list", 1), select(10, GetAuctionSellItemInfo()), (CanSendAuctionQuery()))
    end, ERA), "returned [false|2|1|51|51|ore:51/34|1|0|Ore dust|72|true]")
end)

test("auction snapshot: Forever replication is throttled and clears stale rows", function()
    T.eq(ok(9, function(ctx)
        local a = C_AuctionHouse
        local events = watch("REPLICATE_ITEM_LIST_UPDATE")
        ctx.state({ auctions = { rows = { { name = "Dust", itemID = 72, link = "item:72", hasAllInfo = false, timeLeft = 27, creatureID = 7, displayID = 9 } } } })
        a.ReplicateItems()
        a.ReplicateItems()
        local ready, before = a.IsThrottledMessageSystemReady(), a.GetNumReplicateItems()
        ctx.advance(0)
        local id, complete = select(17, a.GetReplicateItemInfo(1))
        local link = J(a.GetReplicateItemLink(1), a.GetReplicateItemTimeLeft(1), a.GetReplicateItemBattlePetInfo(1))
        local k = a.MakeItemKey(72, 20, -1)
        ctx.state({ auctions = false })
        return J(ready, before, #events, id, complete, link, k.itemID, k.itemLevel, k.itemSuffix, k.battlePetSpeciesID,
            a.GetNumReplicateItems(), a.GetReplicateItemLink(1), a.IsThrottledMessageSystemReady())
    end, FOREVER), "returned [false|0|1|72|false|item:72|27|7|9|72|20|-1|0|0|nil|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("choice census: " .. toc .. " gossip state closes once and map pins survive", function()
        T.eq(ok(9, function(ctx)
            local g = C_GossipInfo
            ctx.character({ gossip = { force = true, completedDescription = "Done", customDescription = "Pick",
                options = { { gossipOptionID = 27 } } }, location = { maps = {
                    [17] = { gossipPoi = { id = 8, name = "Post", position = { x = 0.25, y = 0.5 } } } } } })
            ctx.advance(0)
            local events = watch("GOSSIP_CLOSED")
            local start = J(g.ForceGossip(), g.GetCompletedOptionDescriptionString(), g.GetCustomGossipDescriptionString())
            g.CloseGossip()
            g.CloseGossip()
            ctx.advance(0)
            g.GetPoiInfo(17, 8).position.x = 1
            local pin = g.GetPoiInfo(17, g.GetPoiForUiMapID(17))
            return J(start, #events, #g.GetOptions(), g.ForceGossip(), g.GetCustomGossipDescriptionString(),
                g.GetPoiInfo(18, 8) == nil, g.GetPoiInfo(17, 7) == nil, pin.name, pin.position:GetXY())
        end, toc), "returned [true|Done|Pick|1|0|false|nil|true|true|Post|0.25|0.5]")
    end)

    test("choice census: " .. toc .. " scenario bonuses index by step ID and clear on exit", function()
        T.eq(ok(9, function(ctx)
            local c = C_Scenario
            ctx.state({ scenario = { currentStage = 2, stepID = 15, showCriteria = true, asDungeon = true,
                supersededObjectives = { { 22, 8 } }, provingGrounds = { difficultyID = 4, wave = 3, maxWave = 10, duration = 40 },
                steps = { [15] = { title = "Hold" }, [22] = { title = "Search", description = "Items", isBonusStep = true,
                    rewardQuestID = 44, weightedProgress = 0, widgetSetID = 9, criteria = { { description = "North" } } } } } })
            c.GetSupersededObjectives()[1][2] = 0
            local id = c.GetBonusSteps()[1]
            local detail = { c.GetStepInfo(id) }
            detail[9] = type(detail[9])
            local before = J(id, c.GetBonusStepRewardQuestID(id), c.GetBonusStepRewardQuestID(15) == nil, c.GetStepInfo(),
                c.GetSupersededObjectives()[1][2], c.ShouldShowCriteria(), c.TreatScenarioAsDungeon(), J(c.GetProvingGroundsInfo()),
                select(5, c.GetInfo()), J(unpack(detail, 1, 12)))
            ctx.state({ scenario = false })
            return J(before, #c.GetBonusSteps(), #c.GetSupersededObjectives(), c.ShouldShowCriteria(), c.TreatScenarioAsDungeon())
        end, toc), "returned [22|44|true|Hold|8|true|true|4|3|10|40|true|Search|Items|1|false|true|false|false|0|table|0|44|9|0|0|false|false]")
    end)
end

test("choice census: Forever option widgets use option IDs and refresh only while open", function()
    T.eq(ok(9, function(ctx)
        local g = C_GossipInfo
        ctx.character({ gossip = { options = { { gossipOptionID = 32 } },
            widgets = { [32] = { { uiWidgetSetID = 17, widgetType = 1 } } } } })
        local events = watch("GOSSIP_OPTIONS_REFRESHED")
        local widgets = g.GetOptionUIWidgetSetsAndTypesByOptionID
        widgets(32)[1].uiWidgetSetID = 5
        g.RefreshOptions()
        local before = J(widgets(1) == nil, widgets(32)[1].uiWidgetSetID)
        g.CloseGossip()
        g.RefreshOptions()
        ctx.advance(0)
        return J(before, widgets(32) == nil, #events)
    end, FOREVER), "returned [true|17|true|1]")
end)

test("choice census: Era reward slots start at zero and responses use server IDs", function()
    T.eq(ok(9, function(ctx)
        local q = C_QuestChoice
        ctx.state({ questChoice = { choiceID = 6, questionText = "Which", options = {
            { responseID = 80, answer = "One", description = "First", iconID = 45, reward = {
                money = 91, xp = 20, items = { { itemID = 11, name = "Item", iconID = 100, quantity = 1 } },
                currencies = { { currencyID = 9, iconID = 22, quantity = 4 } }, factions = { { factionID = 17, quantity = 3 } } } },
            { responseID = 42, answer = "Two" } } } })
        local events = watch("QUEST_CHOICE_CLOSE")
        q.SendQuestChoiceResponse(1)
        local before = J(J(q.GetQuestChoiceInfo()), J(q.GetQuestChoiceOptionInfo(0)), select("#", q.GetQuestChoiceOptionInfo(2)),
            select("#", q.GetQuestChoiceRewardItem(1, 0)), J(q.GetQuestChoiceRewardItem(0, 0)),
            J(q.GetQuestChoiceRewardCurrency(0, 0)), J(q.GetQuestChoiceRewardFaction(0, 0)), select(4, q.GetQuestChoiceRewardInfo(0)))
        q.SendQuestChoiceResponse(42)
        q.CloseQuestChoice()
        ctx.advance(0)
        return J(before, #events, ctx.state().questChoiceResponse, select(3, q.GetQuestChoiceInfo()))
    end, ERA), "returned [6|Which|2|80|One|First|45|0|0|11|Item|100|1|9|22|4|17|3|91|20|1|1|0|1|1|42|0]")
end)

test("scenario and widgets: step IDs differ from stage numbers and bonus criteria stay independent", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ScenarioInfo
            ctx.state({ scenario = { name = "Trial", scenarioID = 55, currentStage = 2, numStages = 3, stepID = 90, steps = {
                [90] = { title = "Defend", widgetSetID = 4, weightedProgress = 0, criteria = { { description = "Hold", quantity = 2 } } },
                [92] = { title = "Scout", isBonusStep = true, criteria = { { description = "Explore", quantity = 1 } } },
            } } })
            local info, step = c.GetScenarioInfo(), c.GetScenarioStepInfo()
            c.GetCriteriaInfoByStep(90, 1).quantity = 99
            return J(info.name, info.scenarioID, info.currentStage, info.numStages, info.isComplete, step.stepID, step.title,
                step.numCriteria, step.weightedProgress, step.widgetSetID, c.GetCriteriaInfo(1).quantity, c.GetScenarioStepInfo(92).isBonusStep,
                c.GetCriteriaInfoByStep(92, 1).description, c.GetScenarioStepInfo(2) == nil, c.GetCriteriaInfoByStep(90, 2) == nil)
        end, toc), "returned [Trial|55|2|3|false|90|Defend|1|0|4|2|true|Explore|true|true]")
    end
end)

test("scenario and widgets: legacy criteria, progress tuples and scenario removal", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ScenarioInfo
            ctx.state({ scenario = { name = "Brawl", completed = true, currentStage = 3, numStages = 3, criteria = { { quantity = 4 } },
                unitProgress = { target = { actualValue = 4, percentValue = 12.5, percentValueString = "12.5%" } } } })
            local step = c.GetScenarioStepInfo()
            local before = J(c.GetScenarioInfo().isComplete, step.numCriteria, c.GetCriteriaInfoByStep(step.stepID, 1).quantity,
                J(c.GetUnitCriteriaProgressValues("target")), select("#", c.GetUnitCriteriaProgressValues("focus")))
            ctx.state({ scenario = false })
            return J(before, select("#", c.GetScenarioInfo()), select("#", c.GetScenarioStepInfo()), select("#", c.GetUnitCriteriaProgressValues("target")))
        end, toc), "returned [true|1|4|4|12.5|12.5%|0|0|0|0]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("idle inventory: widget anchors survive partial overrides and patches " .. toc, function()
        T.eq(ok(9, function(ctx)
            local w = C_UIWidgetManager
            local initial = J(w.GetBelowMinimapWidgetSetID(), w.GetObjectiveTrackerWidgetSetID(),
                w.GetPowerBarWidgetSetID(), w.GetTopCenterWidgetSetID())
            ctx.state({ uiWidgets = { setIDs = { BelowMinimap = 0, TopCenter = 22 } } })
            ctx.state({ uiWidgets = { widgetID = 51, widgetSetID = 22, widgetType = 2, visualization = {} } })
            local patched = J(w.GetBelowMinimapWidgetSetID(), w.GetPowerBarWidgetSetID(),
                w.GetAllWidgetsBySetID(w.GetTopCenterWidgetSetID())[1].widgetID)
            ctx.state({ uiWidgets = false })
            return J(initial, patched, w.GetTopCenterWidgetSetID(), #w.GetAllWidgetsBySetID(22))
        end, toc), "returned [2|240|283|1|0|283|51|1|0]")
    end)

    test("idle inventory: variable loading precedes login and releases callbacks once " .. toc, function()
        local events = {}
        local function probe()
            local loaded = toc == ERA and EventUtil.AreVariablesLoaded or C_CVar.AreCVarsLoaded
            local function record(stage)
                events[#events + 1] = J(stage, not not loaded(), IsLoggedIn())
            end
            record("before")
            EventUtil.ContinueOnVariablesLoaded(function() record("queued") end)
            local f = CreateFrame("Frame")
            f:RegisterEvent("VARIABLES_LOADED")
            f:SetScript("OnEvent", function() record("event") end)
        end
        local r = Runner.run({ toc = toc, level = 9, steps = { { hook = "t" } } }, {
            prepare = probe,
            hooks = { t = function()
                EventUtil.TriggerOnVariablesLoaded()
                EventUtil.ContinueOnVariablesLoaded(function() events[#events + 1] = J("after", IsLoggedIn()) end)
                return type(C_CVar.AreCVarsLoaded)
            end },
        })
        T.eq(r.steps[1].detail, toc == ERA and "returned [nil]" or "returned [function]")
        T.same(events, { "before|false|false", "queued|true|false", "event|true|false", "after|true" })
    end)

    test("widget catalog: all visualization types and set layouts " .. toc, function()
        T.eq(ok(9, function(ctx)
            local w = C_UIWidgetManager
            local rows = {
                setIDs = { BelowMinimap = 7, ObjectiveTracker = 8, PowerBar = 9, TopCenter = 10 },
                sets = { [7] = { layoutDirection = 1, verticalPadding = 4 } },
            }
            for _, kind in pairs(Enum.UIWidgetVisualizationType) do
                rows[#rows + 1] = { widgetID = kind + 1, widgetSetID = 7, widgetType = kind,
                    visualization = { data = { kind } } }
            end
            ctx.state({ uiWidgets = rows })
            for name, kind in pairs(Enum.UIWidgetVisualizationType) do
                local getter = w["Get" .. name .. "WidgetVisualizationInfo"] or w["Get" .. name .. "VisualizationInfo"]
                getter(kind + 1).data[1] = -1
                assert(getter(kind + 1).data[1] == kind and getter(kind + 2) == nil, name)
            end
            w.GetWidgetSetInfo(7).verticalPadding = 99
            local layout = w.GetWidgetSetInfo(7)
            local result = J(#w.GetAllWidgetsBySetID(7), w.GetBelowMinimapWidgetSetID(), w.GetObjectiveTrackerWidgetSetID(),
                w.GetPowerBarWidgetSetID(), w.GetTopCenterWidgetSetID(), layout.layoutDirection, layout.verticalPadding,
                w.GetWidgetSetInfo(500) == nil)
            ctx.state({ uiWidgets = false })
            return J(result, w.GetWidgetSetInfo(7) == nil, w.GetPowerBarWidgetSetID())
        end, toc), "returned [32|7|8|9|10|1|4|true|true|283]")
    end)

    test("widget catalog: attached token and GUID updates and processing " .. toc, function()
        T.eq(ok(9, function(ctx)
            local w, got = C_UIWidgetManager, watch("UPDATE_UI_WIDGET")
            local row = { widgetID = 1, widgetSetID = 7, widgetType = 1, unitToken = "target",
                visualization = { barValue = 0 }, unitVisualizations = { target = { barValue = 3 }, ["Creature-1"] = { barValue = 8 } } }
            ctx.state({ uiWidgets = row })
            local initial = #got
            w.RegisterUnitForWidgetUpdates("target")
            ctx.state({ uiWidgets = row })
            local registered = #got
            w.SetProcessingUnit("target")
            local target = w.GetCaptureBarWidgetVisualizationInfo(1).barValue
            w.UnregisterUnitForWidgetUpdates("target")
            ctx.state({ uiWidgets = row })
            local removed = #got
            row.unitToken, row.isGuid = "Creature-1", true
            w.RegisterUnitForWidgetUpdates("Creature-1", true)
            ctx.state({ uiWidgets = row })
            w.SetProcessingUnitGuid("Creature-1")
            local creature = w.GetCaptureBarWidgetVisualizationInfo(1).barValue
            w.UnregisterUnitForWidgetUpdates("Creature-1", true)
            ctx.state({ uiWidgets = row })
            w.SetProcessingUnitGuid(nil)
            return J(initial, registered, removed, #got, target, creature, w.GetCaptureBarWidgetVisualizationInfo(1).barValue)
        end, toc), "returned [0|1|1|2|3|8|0]")
    end)
end

test("scenario and widgets: widget set enumeration and typed payloads stay separate", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local w = C_UIWidgetManager
            ctx.state({ uiWidgets = {
                { widgetID = 11, widgetSetID = 7, widgetType = 0, visualization = { text = "Flag" } },
                { widgetID = 12, widgetSetID = 7, widgetType = 3, visualization = { leftBarValue = 2, rightBarValue = 5 } },
                { widgetID = 13, widgetSetID = 7, widgetType = 8, visualization = { enabledState = 0, text = "At rest" } },
                { widgetID = 14, widgetSetID = 7, widgetType = 14, visualization = { leftIcons = { { iconState = 1 } } } },
                { widgetID = 15, widgetSetID = 7, widgetType = 25, visualization = { subText = "Below" } },
                { widgetID = 16, widgetSetID = 8, widgetType = 29, visualization = { headerText = "Depths", tierText = "3" } },
            } })
            local list = w.GetAllWidgetsBySetID(7)
            w.GetDoubleStateIconRowVisualizationInfo(14).leftIcons[1].iconState = 0
            return J(#list, list[1].widgetID, list[1].widgetType, list[1].visualization == nil, #w.GetAllWidgetsBySetID(8),
                w.GetIconAndTextWidgetVisualizationInfo(11).text, w.GetDoubleStatusBarWidgetVisualizationInfo(12).rightBarValue,
                w.GetTextWithStateWidgetVisualizationInfo(13).enabledState, w.GetDoubleStateIconRowVisualizationInfo(14).leftIcons[1].iconState,
                w.GetTextWithSubtextWidgetVisualizationInfo(15).subText, w.GetScenarioHeaderDelvesWidgetVisualizationInfo(16).headerText,
                w.GetStatusBarWidgetVisualizationInfo(12) == nil)
        end, toc), "returned [5|11|0|true|1|Flag|5|0|1|Below|Depths|true]")
    end
end)

test("scenario and widgets: consumers see the new value during widget events and no stale rows after reset", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local w, got = C_UIWidgetManager, watch("UPDATE_ALL_UI_WIDGETS")
            local f, during = CreateFrame("Frame")
            f:RegisterEvent("UPDATE_UI_WIDGET")
            f:SetScript("OnEvent", function(_, _, row)
                during = J(row.widgetID, row.widgetSetID, row.widgetType, row.unitToken, w.GetStatusBarWidgetVisualizationInfo(row.widgetID).barValue)
                row.widgetID = 999
            end)
            ctx.state({ uiWidgets = { { widgetID = 5, widgetSetID = 2, widgetType = 2, visualization = { barValue = 10 } } } })
            ctx.state({ uiWidgets = { widgetID = 5, widgetSetID = 2, widgetType = 2, unitToken = "target", visualization = { barValue = 0 } } })
            local rows = w.GetAllWidgetsBySetID(2)
            ctx.state({ uiWidgets = false })
            return J(during, #rows, rows[1].widgetID, #got, #w.GetAllWidgetsBySetID(2), w.GetStatusBarWidgetVisualizationInfo(5) == nil)
        end, toc), "returned [5|2|2|target|0|1|5|2|0|true]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("storage census: " .. toc .. " sparse bags, broken items and whole bag search", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 4, slots = { [2] = { id = 81, name = "Blue", durability = 0, maxDurability = 35 },
                [4] = { id = 82, name = "Green" } } } } })
            local b = C_Container
            local a = J(table.concat(b.GetContainerFreeSlots(0), ","), b.HasContainerItem(0, 1), b.HasContainerItem(0, 4),
                select("#", b.GetContainerItemDurability(0, 4)), b.GetContainerItemDurability(0, 2))
            b.SetItemSearch("blue")
            local matched = b.IsContainerFiltered(0)
            b.SetItemSearch("yellow")
            local missed = b.IsContainerFiltered(0)
            b.SetItemSearch("")
            return J(a, matched, missed, b.IsContainerFiltered(0))
        end, toc), "returned [1,3|false|true|0|0|35|false|true|false]")
    end)
    test("storage census: " .. toc .. " refund removes the original once and rejects expired purchases", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 12, bags = { [0] = { size = 2, slots = {
                { id = 81, purchase = { money = 22, refundSeconds = 2 } }, { id = 82, purchase = { money = 10, refundSeconds = 0 } } } } } })
            local b = C_Container
            b.ContainerRefundItemPurchase(0, 1, false)
            b.ContainerRefundItemPurchase(0, 1, false)
            b.ContainerRefundItemPurchase(0, 2, false)
            return J(GetMoney(), b.HasContainerItem(0, 1), b.GetContainerItemID(0, 2))
        end, toc), "returned [34|false|82]")
    end)
end

test("storage census: account withdrawals conserve money and respect access and limits", function()
    T.eq(ok(9, function(ctx)
        local b = C_Bank
        ctx.character({ money = 100 })
        ctx.state({ bank = { open = true, [0] = { lockedReason = 2 }, [2] = { money = 50, maxMoney = 120 } } })
        local a = J(table.concat(b.FetchViewableBankTypes(), ","), b.AreAnyBankTypesViewable(), b.FetchBankLockedReason(0),
            b.CanUseBank(0), b.CanDepositMoney(0), b.CanWithdrawMoney(2), b.DoesBankTypeSupportMoneyTransfer(2))
        b.DepositMoney(2, 71)
        b.DepositMoney(2, -1)
        b.DepositMoney(2, 70)
        local cap = J(GetMoney(), b.FetchDepositedMoney(2), b.CanDepositMoney(2))
        b.WithdrawMoney(2, 121)
        b.WithdrawMoney(2, 60)
        b.CloseBankFrame()
        b.WithdrawMoney(2, 10)
        return J(a, cap, GetMoney(), b.FetchDepositedMoney(2), b.AreAnyBankTypesViewable(), b.CanWithdrawMoney(2))
    end, FOREVER), "returned [0,2|true|2|false|false|true|true|30|120|false|90|60|false|false]")
end)

test("storage census: bank tab purchase, settings and bag data share a stable tab ID", function()
    T.eq(ok(9, function(ctx)
        local b = C_Bank
        ctx.character({ money = 50 })
        ctx.state({ bank = { open = true, usePlayerBags = true, [2] = { bagSlots = { 92 }, maxTabs = 1, canPurchase = true,
            offers = { { tabCost = 40, tab = { ID = 15, name = "First" }, size = 3 } } } } })
        local a = J(b.FetchMaxNumBankTabs(2), b.FetchNextPurchasableBankTabData(2).canAfford, b.ShouldUsePlayerBagsInBank(),
            b.BankBagTypeAndIDToInvSlot(2, 1), b.DoesBankTypeSupportAutoDeposit(2))
        b.PurchaseBankTab(2)
        b.PurchaseBankTab(2)
        b.UpdateBankTabSettings(2, 15, "Food", "57", 3)
        local row = b.FetchPurchasedBankTabData(2)[1]
        return J(a, GetMoney(), row.ID, row.name, row.icon, row.depositFlags, b.HasMaxBankTabs(2),
            b.FetchNextPurchasableBankTabData(2) == nil, C_Container.GetContainerNumSlots(15))
    end, FOREVER), "returned [1|true|true|92|true|10|15|Food|57|3|true|true|3]")
end)

test("storage census: Era gems and other bank bag flags", function()
    T.eq(ok(9, function(ctx)
        local b = C_Container
        ctx.character({ bags = { [0] = { slots = { { id = 81, link = "item:81:0:20:21:0:0" } } } } })
        b.SetBagSlotFlag(5, 2, true)
        return J(table.concat(b.GetContainerItemGems(0, 1), ","), b.IsBagSlotFlagEnabledOnOtherBankBags(5, 2),
            b.IsBagSlotFlagEnabledOnOtherBankBags(6, 2))
    end, ERA), "returned [20,21|false|true]")
end)

test("storage census: Forever hearthstone availability and equipment membership", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 6948, battlePay = true }, { id = 88 } } } } })
        ctx.state({ equipmentSets = { { id = 7, name = "Raid", items = { [5] = 88 } } } })
        local b = C_Container
        return J(b.PlayerHasHearthstone(), b.UseHearthstone(), b.IsBattlePayItem(0, 1), b.GetContainerItemEquipmentSetInfo(0, 2))
    end, FOREVER), "returned [6948|true|true|true|Raid]")
end)

test("bank state: Forever account and character tabs have distinct access and balances", function()
    T.eq(ok(9, function(ctx)
        local b = C_Bank
        local events = watch("BANKFRAME_OPENED", "BANKFRAME_CLOSED")
        ctx.state({ bank = { open = true, [0] = { tabs = { { ID = 6, name = "Gear" } }, maxTabs = 1 },
            [2] = { money = 500, tabs = { { ID = 15, name = "Ore" } }, maxTabs = 3, canPurchase = true } } })
        local tabs = b.FetchPurchasedBankTabData(2)
        tabs[1].name = "edited"
        local before = J(b.CanViewBank(2), b.CanViewBank(1), b.CanPurchaseBankTab(2), b.CanPurchaseBankTab(0), b.FetchDepositedMoney(2),
            b.FetchNumPurchasedBankTabs(2), b.FetchPurchasedBankTabData(2)[1].name, tabs[1].bankType, b.FetchPurchasedBankTabIDs(0)[1])
        b.CloseBankFrame()
        b.CloseBankFrame()
        ctx.advance(0)
        return J(before, b.CanViewBank(2), b.CanPurchaseBankTab(2), table.concat(events, ","))
    end, FOREVER), "returned [true|false|true|false|500|1|Ore|2|6|false|false|BANKFRAME_OPENED,BANKFRAME_CLOSED]")
end)

test("bank state: auto deposit checks item location, ownership, free space and open bank", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 101, bound = true, autoDeposit = true }, { id = 102, count = 3, autoDeposit = true },
            { id = 103, autoDeposit = true }, { id = 104 } } }, [15] = { size = 1 }, [6] = { size = 2 } } })
        ctx.state({ bank = { open = true, [0] = { tabs = { { ID = 6 } } }, [2] = { tabs = { { ID = 15 } } } } })
        local b, get = C_Bank, C_Container.GetContainerItemID
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local before = J(b.IsItemAllowedInBankType(2, loc), b.IsItemAllowedInBankType(0, loc), b.IsItemAllowedInBankType(2, ItemLocation:CreateFromBagAndSlot(0, 2)))
        b.AutoDepositItemsIntoBank(2)
        b.CloseBankFrame()
        b.AutoDepositItemsIntoBank(0)
        return J(before, get(0, 1), get(0, 2), get(0, 3), get(0, 4), get(15, 1), C_Container.GetContainerItemInfo(15, 1).stackCount, get(6, 1))
    end, FOREVER), "returned [false|true|true|101|nil|103|104|102|3|nil]")
end)

test("bank state: guild tab permissions, split cancellation and moves conserve stacks", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ guild = { name = "Test", bank = { tabs = {
                { name = "Ore", slots = { { id = 100, count = 7 } } }, { name = "Blocked", canDeposit = false },
                { name = "Hidden", canView = false, slots = { 101 } },
            } } } })
            local got = watch("GUILDBANKBAGSLOTS_CHANGED")
            QueryGuildBankTab(1)
            QueryGuildBankTab(3)
            ctx.advance(0)
            local queries = #got
            local function count(t, i) local _, n = GetGuildBankItemInfo(t, i); return n end
            SplitGuildBankItem(1, 1, 9)
            PickupGuildBankItem(3, 1)
            local denied = not CursorHasItem()
            SplitGuildBankItem(1, 1, 2)
            ClearCursor()
            local before = count(1, 1)
            SplitGuildBankItem(1, 1, 3)
            PickupGuildBankItem(2, 1)
            local held = CursorHasItem()
            PickupGuildBankItem(1, 2)
            PickupGuildBankItem(1, 2)
            C_Container.PickupContainerItem(0, 1)
            return J(queries, denied, before, held, count(1, 1), count(1, 2), count(2, 1), C_Container.GetContainerItemInfo(0, 1).stackCount, CursorHasItem())
        end, toc), "returned [1|true|7|true|4|nil|nil|3|false]")
    end
end)

test("bank state: Era purchased bags and inventory mappings distinguish bag buttons", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ bank = { purchasedSlots = 2, maxSlots = 6, buttonSlots = { [5] = 44 }, bagSlots = { [5] = 68 } } })
        local before = J(J(GetNumBankSlots()), BankButtonIDToInvSlotID(5), BankButtonIDToInvSlotID(5, true))
        ctx.state({ bank = { purchasedSlots = 6, maxSlots = 6 } })
        return J(before, J(GetNumBankSlots()))
    end, ERA), "returned [2|false|44|68|6|true]")
end)

test("chat state: languages preserve measured idle values and use the configured default ID", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { languages = { { name = "Taur-ahe", id = 3 }, { name = "Orcish", id = 1 } }, defaultLanguageID = 1 } })
            local before = J(GetNumLanguages(), J(GetLanguageByIndex(1)), J(GetDefaultLanguage()), select("#", GetLanguageByIndex(3)))
            ctx.character({ player = {} })
            return J(before, GetNumLanguages(), J(GetDefaultLanguage()))
        end, toc), "returned [2|Taur-ahe|3|Orcish|1|0|2|Common|7]")
    end
end)

test("chat state: minimap sender tuple follows unread inbox entries", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ mail = { { sender = "First", text = "hello" }, { sender = "Old", read = true }, { sender = "Next" }, { sender = "Third" }, { sender = "Last" } } })
            local before = J(GetLatestThreeSenders())
            GetInboxText(1)
            local after = J(GetLatestThreeSenders())
            ctx.character({ mail = false })
            return J(before, after, select("#", GetLatestThreeSenders()))
        end, toc), "returned [First|Next|Third|Next|Third|Last|0]")
    end
end)

test("chat state: censorship and community metadata are tied to the current snapshot", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ChatInfo
            ctx.state({ chat = { lines = { [45] = { text = "Original", censored = true, censoredText = "Hidden" }, [46] = { text = "Other" } },
                timerunning = { ["Player-1"] = true },
                lastCommunity = { messageInfo = { content = "News" }, clubId = 44, streamId = 5, clubType = 1 } } })
            local before = J(c.IsChatLineCensored(45), c.GetChatLineText(45), c.GetChatLineText(46), c.IsTimerunningPlayer("Player-1"))
            c.UncensorChatLine(45)
            local after = J(c.IsChatLineCensored(45), c.GetChatLineText(45))
            local club = ""
            if toc == FOREVER then
                local m, id, stream, kind = C_Club.GetInfoFromLastCommunityChatLine()
                club = J(m.content, id, stream, kind)
            end
            ctx.state({ chat = false })
            return J(before, after, c.IsTimerunningPlayer("Player-1"), c.GetChatLineText(45), club)
        end, toc), "returned [true|Hidden|Other|true|false|Original|false||" .. (toc == FOREVER and "News|44|5|1" or "") .. "]")
    end
end)

test("chat state: server channels differ from joined channels and list responses follow local index", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ chat = { serverChannels = { "General", "Trade" } } })
        ctx.character({ channels = { { name = "Private", memberList = "One, Two", zoneChannelID = 0 }, { name = "General" } } })
        local f, got = CreateFrame("Frame"), {}
        f:RegisterEvent("CHAT_MSG_CHANNEL_LIST")
        f:SetScript("OnEvent", function(_, _, text, _, _, name, _, _, zone, index, base, ...) got[#got + 1] = J(text, name, zone, index, base, select("#", ...)) end)
        ListChannelByName("Private")
        ListChannelByName("Trade")
        ctx.advance(0)
        return J(J(EnumerateServerChannels()), #got, got[1])
    end, ERA), "returned [General|Trade|1|One, Two|Private|0|1|Private|8]")
end)

local function voiceTest(name, run, expected)
    test("voice fixture: " .. name, function()
        for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, run, toc), "returned [" .. expected .. "]") end
    end)
end

test("voice fixture: category range follows the client and resource settings respect limits", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local a = C_CombatAudioAlert
            local pulse = Enum.CombatAudioAlertCategory.PlayerHealthPulse
            return J(a.SetCategoryVolume(9, 50) == (pulse ~= nil), a.SetSpecSetting(3, 101), a.SetSpecSetting(8, 4),
                a.GetSpecSetting(1), a.GetSpecSetting(3), a.SetFormatSetting(0, 1, 5))
        end, toc), "returned [true|false|false|1|100|false]")
    end
end)

voiceTest("accessibility: channel and chat settings reset without replacing provider data", function(ctx)
    local t = C_TTSSettings
    ctx.state({ voice = { voices = { { voiceID = 9, name = "Local" } }, overrides = { [2] = { Test = true } } } })
    local info = { name = "Trade", localID = 4 }
    t.SetChannelKeyEnabled("Trade", true)
    local a = J(t.GetCharacterSettingsSaved(), t.GetChannelEnabled(info), t.ShouldOverrideMessage(2, "Test"), t.ShouldOverrideMessage(2, "Other"))
    t.SetChannelEnabled(info, false)
    t.SetChatTypeEnabled("SAY", true)
    t.SetSetting(1, true)
    t.MarkCharacterSettingsSaved()
    local b = J(t.GetChannelEnabled(info), t.GetChatTypeEnabled("SAY"), t.GetSetting(1), t.GetCharacterSettingsSaved())
    t.SetDefaultSettings()
    return J(a, b, t.GetSetting(1), #C_VoiceChat.GetTtsVoices(), t.GetSpeechRate(), t.GetSpeechVolume())
end, "false|true|true|false|false|true|true|true|false|1|0|100")

voiceTest("accessibility: resolve voices by name or ID and keep zero volume", function(ctx)
    local t = C_TTSSettings
    ctx.state({ voice = { voices = { { voiceID = 9, name = "Local" }, { voiceID = 5, name = "Other" } } } })
    t.SetVoiceOptionName(0, "Local")
    t.SetVoiceOption(1, 5)
    t.SetSpeechRate(-3)
    t.SetSpeechVolume(0)
    return J(t.GetVoiceOptionID(0), t.GetVoiceOptionName(1), t.GetSpeechRate(), t.GetSpeechVolume())
end, "9|Other|-3|0")

voiceTest("accessibility: combat categories and thresholds reject invalid updates", function(ctx)
    local a = C_CombatAudioAlert
    ctx.state({ voice = { combat = { enabled = true } } })
    local changed = J(a.IsEnabled(), a.SetSpeakerSpeed(4), a.SetCategoryVolume(0, 71), a.SetCategoryVolume(0, 101),
        a.SetThrottle(1, 2.5), a.SetThrottle(1, -1), a.SetFormatSetting(1, 0, 2), a.SetSpecSetting(0, 3), a.SetCategoryVoice(99, 7))
    return J(changed, a.GetSpeakerSpeed(), a.GetCategoryVolume(0), a.GetThrottle(1), a.GetFormatSetting(1, 0),
        a.GetFormatSetting(0, 0), a.GetSpecSetting(0))
end, "true|true|true|false|true|false|true|true|false|4|71|2.5|2|1|3")

voiceTest("accessibility: targeting set and shared speech queue", function(ctx)
    local a = C_CombatAudioAlert
    ctx.state({ voice = { voices = { { voiceID = 9 } }, combat = { enabled = true } } })
    local added = J(a.AddToKnownTargetingList("player"), a.AddToKnownTargetingList("player"),
        a.RemoveFromKnownTargetingList("player"), a.RemoveFromKnownTargetingList("player"))
    a.SetCategoryVoice(1, 9)
    local got = watch("VOICE_CHAT_TTS_SPEAK_TEXT_UPDATE")
    C_VoiceChat.SpeakText(9, "Ready", 1, 90, true)
    local id = a.SpeakText("Alert", 1, false)
    ctx.advance(0)
    return J(added, a.GetCategoryVoice(1), id, #got)
end, "true|false|true|false|9|2|2")

voiceTest("idle transport and speech permissions are independent of voice login", function(ctx)
    local v = C_VoiceChat
    local function read()
        return J(v.IsEnabled(), v.CanPlayerUseVoiceChat(), v.CanAccessSettings(), v.IsVoiceChatConnected(),
            v.IsLoggedIn(), v.IsTranscriptionAllowed(), v.IsSpeakForMeAllowed())
    end
    local idle = read()
    ctx.state({ voice = { enabled = true, connected = false, loggedIn = true, canAccessSettings = false } })
    local disconnected = read()
    ctx.state({ voice = { enabled = true, canUse = false, loggedIn = false } })
    local denied = read()
    ctx.state({ voice = { enabled = false } })
    local disabled = read()
    ctx.state({ voice = false })
    return J(idle, disconnected == "true|true|false|false|true|false|false",
        denied == "true|false|false|false|false|false|false", disabled == "false|false|false|false|false|false|false",
        idle == read())
end, "true|true|true|true|false|true|true|true|true|true|true")

voiceTest("idle connection does not log the player into voice channels", function(ctx)
    local v = C_VoiceChat
    local idle = J(v.IsVoiceChatConnected(), v.IsLoggedIn(), v.GetCurrentVoiceChatConnectionStatusCode())
    v.Login()
    local pending = J(v.IsVoiceChatConnected(), v.IsLoggedIn())
    ctx.advance(0)
    local joined = J(v.IsVoiceChatConnected(), v.IsLoggedIn())
    v.Logout()
    return J(idle, pending, joined, v.IsVoiceChatConnected(), v.IsLoggedIn())
end, "true|false|0|true|false|true|true|false|false")

voiceTest("login, channel join, activation and logout advance in order", function(ctx)
    local v = C_VoiceChat
    ctx.state({ voice = { enabled = true, availableChannels = { { channelType = 2, channelID = 71, name = "Team" } } } })
    local got = watch("VOICE_CHAT_LOGIN", "VOICE_CHAT_CHANNEL_ACTIVATED", "VOICE_CHAT_LOGOUT")
    local pending = J(v.Login(), v.IsLoggedIn(), v.GetCurrentVoiceChatConnectionStatusCode())
    ctx.advance(0)
    v.RequestJoinChannelByChannelType(2, true)
    v.RequestJoinChannelByChannelType(2, true)
    local joining = J(v.IsLoggedIn(), v.IsChannelJoinPending(2), v.GetActiveChannelID() == nil)
    ctx.advance(0)
    local joined = J(v.IsVoiceChatConnected(), v.IsChannelJoinPending(2), v.GetActiveChannelID(), v.GetChannel(71).name)
    v.Logout()
    ctx.advance(0)
    return J(pending, joining, joined, v.IsLoggedIn(), v.GetChannel(71) == nil, #got, got[1], got[2], got[3])
end, "1|false|1|true|true|true|true|false|71|Team|false|true|3|VOICE_CHAT_LOGIN|0|VOICE_CHAT_CHANNEL_ACTIVATED|71|VOICE_CHAT_LOGOUT|0")

voiceTest("community stream identity, custom channels, transcription and discovery", function(ctx)
    local v = C_VoiceChat
    ctx.state({ voice = { enabled = true, loggedIn = true, transcriptionAllowed = true, shouldDiscover = true,
        channels = { { channelID = 1, channelType = 2, isActive = true } },
        availableChannels = { { channelType = 4, channelID = 8, clubId = 91, streamId = 3, name = "Guild" } } } })
    local discover = v.ShouldDiscoverChannels()
    v.MarkChannelsDiscovered()
    v.RequestJoinAndActivateCommunityStreamChannel(91, 3)
    local pending = J(v.IsChannelJoinPending(4, 91, 3), v.IsChannelJoinPending(4, 91, 4))
    ctx.advance(0)
    local c = v.GetChannelForCommunityStream(91, 3)
    v.ActivateChannelTranscription(c.channelID)
    local active = J(v.GetActiveChannelID(), v.IsTranscribing(), v.GetChannel(1).isActive)
    v.DeactivateChannelTranscription(8)
    v.DeactivateChannel(8)
    v.ActivateChannel(1)
    v.LeaveChannel(8)
    v.CreateChannel("Party")
    ctx.advance(0)
    return J(discover, v.ShouldDiscoverChannels(), pending, active, v.GetActiveChannelID(), v.IsTranscribing(),
        v.GetChannelForCommunityStream(91, 3) == nil, v.GetChannelForChannelType(1).name, v.CreateChannel("Party"))
end, "true|false|true|false|8|true|false|1|false|true|Party|9")

voiceTest("location mute and volume separate channel-local IDs and moderator flags", function(ctx)
    local v = C_VoiceChat
    ctx.state({ voice = { channels = {
        { channelID = 1, members = { { memberID = 7, guid = "Other", volume = 18 } } },
        { channelID = 2, isActive = true, members = { { memberID = 7, guid = "Peer", isMutedForAll = true, isSilenced = true },
            { memberID = 9, guid = UnitGUID("player") } } },
    } } })
    local got = watch("VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED", "VOICE_CHAT_CHANNEL_MEMBER_VOLUME_CHANGED")
    local peer = { voiceMemberID = 7, voiceChannelID = 2 }
    v.SetMemberMuted(peer, true)
    v.SetMemberMuted(peer, true)
    v.SetMemberVolume({ guid = "Peer" }, 53)
    local before = J(v.IsPlayerUsingVoice(peer), v.IsMemberMuted(peer), v.GetMemberVolume(peer), v.GetMemberVolume({ guid = "Other" }))
    v.ToggleMemberMuted(peer)
    ctx.advance(0)
    return J(before, v.GetLocalPlayerMemberID(2), v.GetLocalPlayerActiveChannelMemberInfo().memberID, v.IsMemberLocalPlayer(9, 2),
        v.GetMemberID(2, "Peer"), v.IsMemberMuted(peer), v.IsMemberMutedForAll(7, 2), v.IsMemberSilenced(7, 2),
        v.IsMemberMuted({ guid = "missing" }) == nil, #got, got[2])
end, "true|true|53|18|9|9|true|7|false|true|true|true|3|VOICE_CHAT_CHANNEL_MEMBER_VOLUME_CHANGED|7|2|53")

voiceTest("device selection, bounded sliders, PTT, microphone test and personal mute", function(ctx)
    local v = C_VoiceChat
    ctx.state({ voice = { enabled = true, pttPressed = true, inputDevices = { { deviceID = "a", isActive = true }, { deviceID = "b" } },
        outputDevices = { { deviceID = "z" } } } })
    local got = watch("VOICE_CHAT_AUDIO_CAPTURE_STARTED", "VOICE_CHAT_AUDIO_CAPTURE_STOPPED")
    v.SetInputDevice("b")
    v.SetOutputDevice("z")
    v.SetInputDevice("bad")
    v.GetAvailableInputDevices()[2].isActive = false
    v.SetInputVolume(81)
    v.SetOutputVolume(105)
    v.SetMasterVolumeScale(.4)
    v.SetVADSensitivity(53)
    v.SetCommunicationMode(0)
    v.SetMuted(true)
    v.SetDeafened(true)
    local muted = J(v.IsMuted(), v.IsDeafened(), v.GetPTTButtonPressedState())
    v.ToggleDeafened()
    v.ToggleMuted()
    v.BeginLocalCapture(true)
    v.BeginLocalCapture(true)
    v.EndLocalCapture()
    ctx.advance(0)
    return J(v.GetAvailableInputDevices()[1].isActive, v.GetAvailableInputDevices()[2].isActive, v.GetAvailableOutputDevices()[1].isActive,
        v.GetInputVolume(), v.GetOutputVolume(), v.GetMasterVolumeScale(), v.GetVADSensitivity(), v.GetCommunicationMode(), muted,
        v.IsMuted(), v.IsDeafened(), #got)
end, "false|true|true|81|100|0.4|53|0|true|true|true|false|false|2")

voiceTest("parental restrictions prevent login and remote speech samples stop once", function(ctx)
    local v = C_VoiceChat
    ctx.state({ voice = { enabled = true, parentalDisabled = true, parentalMuted = true, silenced = true } })
    local blocked = J(v.IsEnabled(), v.IsParentalDisabled(), v.IsParentalMuted(), v.IsSilenced(), v.CanPlayerUseVoiceChat(), v.Login())
    ctx.state({ voice = { enabled = true, speakForMeAllowed = true, remoteVoices = { { voiceID = 4, name = "Remote" } },
        processes = { { name = "Service", channels = {} } } } })
    local got = watch("VOICE_CHAT_TTS_PLAYBACK_FINISHED")
    v.SpeakRemoteTextSample("Hello")
    v.StopSpeakingText()
    v.StopSpeakingText()
    ctx.advance(0)
    v.GetProcesses()[1].name = "edited"
    return J(blocked, v.CanAccessSettings(), v.IsSpeakForMeAllowed(), v.GetRemoteTtsVoices()[1].voiceID, v.GetProcesses()[1].name, #got, got[1])
end, "true|true|true|true|false|22|true|true|4|Service|1|VOICE_CHAT_TTS_PLAYBACK_FINISHED|1")

test("voice fixture: provider selection gates transcription and restores the previous provider", function()
    T.eq(ok(9, function(ctx)
        local v = C_VoiceChat
        ctx.state({ voice = { providerID = 0, transcriptionAllowed = true, speakForMeAllowed = true, clubErrors = { [14] = 1 } } })
        local switched = J(v.SetActiveVoiceProvider(1), v.GetActiveVoiceProviderID(), v.IsTranscriptionAllowed(), v.IsSpeakForMeAllowed())
        return J(switched, v.RestoreActiveVoiceProvider(), v.GetActiveVoiceProviderID(), v.IsTranscriptionAllowed(),
            v.RestoreActiveVoiceProvider(), v.SetActiveVoiceProvider(42), v.GetJoinClubVoiceChannelError(14))
    end, FOREVER), "returned [true|1|false|false|true|0|true|false|false|1]")
end)

test("chat state: active voice channel and member lookups respect channel identity", function()
    T.eq(ok(9, function(ctx)
        local v = C_VoiceChat
        ctx.state({ voice = { channels = {
            { channelID = 11, channelType = 2, members = { { memberID = 7, name = "First", guid = "Player-1" } } },
            { channelID = 12, channelType = 3, isActive = true, members = { { memberID = 7, name = "Second", guid = "Player-2", portrait = 100 } } },
        } } })
        local tex = CreateFrame("Frame"):CreateTexture()
        v.SetPortraitTexture(tex, 7, 12)
        v.GetChannel(12).members[1].name = "edit"
        assert(v.GetChannelForChannelType(3).channelID == 12 and v.GetMemberInfo(7, 12).memberID == 7)
        local before = J(v.GetActiveChannelType(), v.GetActiveChannelID(), v.GetMemberName(7, 11), v.GetMemberName(7, 12), v.GetMemberGUID(7, 12), tex:GetTexture())
        ctx.state({ voice = false })
        return J(before, v.GetActiveChannelType() == nil, v.GetMemberName(7, 11) == nil)
    end, FOREVER), "returned [3|12|First|Second|Player-2|100|true|true]")
end)

test("chat state: voice enumeration and push to talk return copies and speech requests receive IDs", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local v = C_VoiceChat
            ctx.state({ voice = { voices = { { voiceID = 12, name = "Local" } } } })
            v.GetTtsVoices()[1].name = "edit"
            local keys = { "CTRL", "Q" }
            v.SetPushToTalkBinding(keys)
            keys[1] = "ALT"
            v.GetPushToTalkBinding()[2] = "R"
            local got = watch("VOICE_CHAT_TTS_SPEAK_TEXT_UPDATE")
            v.SpeakText(12, "Ready", 1, 90)
            v.SpeakText(12, "Done", 1, 90, true)
            ctx.advance(0)
            return J(v.GetTtsVoices()[1].name, table.concat(v.GetPushToTalkBinding(), "-"), #got, got[1] ~= got[2])
        end, toc), "returned [Local|CTRL-Q|2|true]")
    end
end)

local function journalTest(name, run, expected)
    test("mount journal: " .. name, function()
        for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, run, toc), "returned [" .. expected .. "]") end
    end)
end

journalTest("search and collect filters change positions without changing IDs", function(ctx)
    local m = C_MountJournal
    ctx.state({ mounts = { { mountID = 30, name = "Dark Cat", isCollected = false }, { mountID = 5, name = "Dark Horse", isUsable = false },
        { mountID = 4, name = "Wolf" }, { mountID = 15, name = "Dark Wolf", displayed = false } } })
    local got = watch("MOUNT_JOURNAL_SEARCH_UPDATED")
    m.SetSearch("dARk")
    m.SetSearch("dARk")
    ctx.advance(0)
    local found = J(#got, m.GetNumDisplayedMounts(), m.GetDisplayedMountID(2), m.GetNumMounts())
    m.SetCollectedFilterSetting(LE_MOUNT_JOURNAL_FILTER_NOT_COLLECTED, false)
    local one = J(m.GetDisplayedMountID(1), m.GetCollectedFilterSetting(2), m.IsUsingDefaultFilters())
    m.SetCollectedFilterSetting(LE_MOUNT_JOURNAL_FILTER_UNUSABLE, false)
    local empty = m.GetNumDisplayedMounts()
    m.SetDefaultFilters()
    m.SetSearch("")
    return J(found, one, empty, m.GetNumDisplayedMounts(), m.IsUsingDefaultFilters())
end, "1|2|5|4|5|false|false|0|3|true")

journalTest("one-based type and source menus intersect and reject bad indices", function(ctx)
    local m = C_MountJournal
    ctx.state({ mounts = { { mountID = 9, name = "Lion", sourceType = 0, mountType = 0 },
        { mountID = 6, name = "Drake", sourceType = 2, mountType = 1 } } })
    m.SetAllTypeFilters(false)
    m.SetTypeFilter(0, true)
    local before = J(m.IsValidTypeFilter(0), m.IsValidTypeFilter(2), m.IsTypeChecked(1), m.GetNumDisplayedMounts())
    m.SetTypeFilter(2, true)
    m.SetAllSourceFilters(false)
    m.SetSourceFilter(1, true)
    local none = m.GetNumDisplayedMounts()
    m.SetSourceFilter(3, true)
    local after = J(m.IsValidSourceFilter(1), m.IsValidSourceFilter(99), m.IsSourceChecked(3), m.GetDisplayedMountID(1))
    m.SetAllTypeFilters(true)
    m.SetAllSourceFilters(true)
    return J(before, none, after, m.IsUsingDefaultFilters())
end, "false|true|false|0|0|true|false|true|6|true")

journalTest("favorite pickup, random favorite summon, dismiss and fanfare", function(ctx)
    local m = C_MountJournal
    ctx.state({ mounts = { { mountID = 2, name = "Rare", isCollected = false }, { mountID = 7, name = "Blue", needsFanfare = true },
        { mountID = 8, name = "Red", needsFanfare = true } } })
    m.SetIsFavorite(1, true)
    local denied = J(m.GetIsFavorite(1))
    m.SetSearch("blue")
    local count = m.GetNumMountsNeedingFanfare()
    m.ClearFanfare(7)
    m.SetIsFavorite(1, true)
    m.Pickup(1)
    local on = J(m.NeedsFanfare(7), m.NeedsFanfare(8), J(m.GetIsFavorite(1)), GetCursorInfo())
    ClearCursor()
    m.ClearRecentFanfares()
    m.SetSearch("red")
    m.SummonByID(0)
    local riding = J(IsMounted(), (select(4, m.GetMountInfoByID(7))))
    m.Dismiss()
    m.Pickup(0)
    return J(denied, count, on, m.GetNumMountsNeedingFanfare(), riding, IsMounted(), GetCursorInfo())
end, "false|false|2|false|true|true|true|mount|7|0|true|true|false|mount|0")

journalTest("display alternatives are copies and mount links use spell identifiers", function(ctx)
    local m = C_MountJournal
    ctx.state({ mounts = { { mountID = 3, creatureDisplayInfoID = 70, displayed = false },
        { mountID = 22, spellID = 99, itemID = 101, name = "Cat", creatureDisplayInfoID = 71, description = "Fast",
          displays = { { creatureDisplayID = 71, isVisible = false }, { creatureDisplayID = 72, isVisible = true } } } } })
    local rows = m.GetDisplayedMountAllCreatureDisplayInfo(1)
    rows[2].creatureDisplayID = 0
    local id, description = m.GetDisplayedMountInfoExtra(1)
    return J(id, description, rows[1].isVisible, m.GetMountAllCreatureDisplayInfoByID(22)[2].creatureDisplayID,
        m.GetAllCreatureDisplayIDsForMountID(3)[1], m.GetAllCreatureDisplayIDsForMountID(22)[2],
        m.GetMountFromItem(101), m.GetMountFromItem(99) == nil, m.GetMountLink(99), m.GetMountLink(22) == nil)
end, "71|Fast|false|72|70|72|22|true||Hmount:99|h[Cat]|h|true")

journalTest("dynamic flight uses its configured spell and requires unlock", function(ctx)
    local m = C_MountJournal
    ctx.state({ mounts = { dynamicFlightModeSpellID = 80 } })
    local got = watch("UNIT_SPELLCAST_SUCCEEDED")
    m.SwapDynamicFlightMode()
    ctx.state({ mounts = { dynamicFlightModeSpellID = 80, dragonridingUnlocked = true } })
    m.PickupDynamicFlightMode()
    m.SwapDynamicFlightMode()
    ctx.advance(0)
    return J(m.GetDynamicFlightModeSpellID(), #got, got[1]:match("80$"), GetCursorInfo())
end, "80|1|80|spell|1|spell|80")

test("mount journal: equipment respects unlock level, bag stack, pending result and replacement", function()
    T.eq(ok(9, function(ctx)
        local m, loc = C_MountJournal, { bagID = 0, slotIndex = 1 }
        ctx.state({ mounts = { equipmentUnlockLevel = 10, equipmentSuppressed = true, { mountID = 42, name = "Horse" } } })
        ctx.character({ player = { level = 9 }, bags = { [0] = { slots = { { id = 501, count = 2, mountEquipment = true },
            { id = 502, mountEquipment = true }, { id = 503 } } } } })
        local before = J(m.HasDisplayableMount(), m.GetMountEquipmentUnlockLevel(), m.IsItemMountEquipment(loc),
            m.MountEquipmentAvailable(), m.ApplyMountEquipment(loc), m.IsMountEquipmentApplied())
        ctx.character({ player = { level = 10 } })
        local events = watch("MOUNT_EQUIPMENT_APPLY_RESULT")
        local applied = J(m.ApplyMountEquipment(loc), m.ApplyMountEquipment(loc), m.GetAppliedMountEquipmentID(), C_Item.GetStackCount(loc))
        loc.slotIndex = 3
        local denied = m.ApplyMountEquipment(loc)
        loc.slotIndex = 2
        m.ApplyMountEquipment(loc)
        ctx.advance(0)
        return J(before, applied, denied, m.IsMountEquipmentApplied(), m.GetAppliedMountEquipmentID(), C_Item.DoesItemExist(loc),
            m.AreMountEquipmentEffectsSuppressed(), #events, events[1])
    end, FOREVER), "returned [true|10|true|false|false|false|true|false|501|1|false|true|502|false|true|2|MOUNT_EQUIPMENT_APPLY_RESULT|true]")
end)

test("mount and rune state: display indexes, collection and spell IDs are distinct", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local m = C_MountJournal
            ctx.state({ mounts = { dragonridingUnlocked = true,
                { mountID = 8, spellID = 200, displayed = false, dragonriding = true, isCollected = false },
                { mountID = 11, spellID = 210, name = "Drake", dragonriding = true, isActive = true },
                { mountID = 12, spellID = 220, name = "Wolf" },
            } })
            local ids = m.GetCollectedDragonridingMounts()
            local name, spell, _, _, _, _, _, _, _, _, _, id = m.GetDisplayedMountInfo(1)
            local before = J(IsMounted(), name, spell, id, m.GetNumDisplayedMounts(), #ids, ids[1], m.GetMountFromSpell(200), m.IsDragonridingUnlocked())
            ctx.state({ mounts = false })
            return J(before, IsMounted(), m.GetMountFromSpell(210) == nil, m.IsDragonridingUnlocked(), #m.GetCollectedDragonridingMounts())
        end, toc), "returned [true|Drake|210|11|2|1|11|8|true|false|true|false|0]")
    end
end)

test("mount and rune state: mount restrictions, cursor, summon and dismount agree", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local m = C_MountJournal
            ctx.state({ mounts = { { mountID = 9, name = "Wolf", indoorError = "Inside" }, { mountID = 10, name = "Horse" } } })
            local events = watch("PLAYER_MOUNT_DISPLAY_CHANGED")
            PickupCompanion("MOUNT", 2)
            local held = J(GetCursorInfo())
            ClearCursor()
            m.SummonByID(9)
            local blocked = J(IsMounted(), J(m.GetMountUsabilityByID(9, true)), J(m.GetMountUsabilityByID(9, false)))
            m.SummonByID(10)
            local active = IsMounted()
            Dismount()
            Dismount()
            ctx.advance(0)
            return J(held, blocked, active, IsMounted(), (select(4, m.GetMountInfoByID(10))), #events)
        end, toc), "returned [mount|10|false|false|Inside|true|nil|true|false|false|2]")
    end
end)

test("profession census: collapsed rune headers and exclusive categories stay independent", function()
    T.eq(ok(9, function(ctx)
        local e = C_Engraving
        ctx.state({ engravings = { enabled = true, runes = {
            { name = "Ice", equipmentSlot = 5, skillLineAbilityID = 10, learnedAbilitySpellIDs = { 120 } },
            { name = "Wind", equipmentSlot = 5, skillLineAbilityID = 20, learnedAbilitySpellIDs = { 130 }, owned = false },
            { name = "Rain", equipmentSlot = 7, skillLineAbilityID = 30 },
        } } })
        e.AddCategoryFilter(5)
        local a = J(e.HasCategoryFilter(5), #e.GetRuneCategories(true, true), #e.GetRunesForCategory(5, true))
        e.ClearCategoryFilter(5)
        e.AddCategoryFilter(7)
        e.AddExclusiveCategoryFilter(5)
        local b = J(e.GetExclusiveCategoryFilter(), #e.GetRuneCategories(true, true), #e.GetRuneCategories(false, true),
            #e.GetRunesForCategory(5, false), J(e.GetNumRunesKnown(5)))
        e.ClearAllCategoryFilters()
        e.ClearExclusiveCategoryFilter()
        return J(a, b, e.GetExclusiveCategoryFilter(), e.HasCategoryFilter(7), J(e.GetNumRunesKnown()),
            e.IsKnownRuneSpell(120), e.IsKnownRuneSpell(130), e.IsKnownRuneSpell(10))
    end, ERA), "returned [true|2|0|5|1|2|2|1|2|nil|false|2|3|true|false|false]")
end)

test("profession census: rune targeting validates ownership and item slot without changing gear", function()
    T.eq(ok(9, function(ctx)
        local e = C_Engraving
        ctx.state({ engravings = { enabled = true, runes = {
            { name = "Ice", equipmentSlot = 5, skillLineAbilityID = 10 },
            { name = "Rain", equipmentSlot = 7, skillLineAbilityID = 30, owned = false },
        } } })
        ctx.character({ bags = { [0] = { slots = { { id = 900, engravable = true, equipLoc = "INVTYPE_CHEST" },
            { id = 901, engravable = true, equipLoc = "INVTYPE_LEGS" } } } } })
        local events = watch("ENGRAVING_MODE_CHANGED", "ENGRAVING_TARGETING_MODE_CHANGED")
        e.SetEngravingModeEnabled(true)
        e.SetEngravingModeEnabled(true)
        e.CastRune(30)
        local rejected = e.GetCurrentRuneCast() == nil
        e.CastRune(10)
        e.GetCurrentRuneCast().name = "changed"
        local a = J(e.GetEngravingModeEnabled(), e.GetCurrentRuneCast().name, e.IsInventorySlotEngravableByCurrentRuneCast(0, 1),
            e.IsInventorySlotEngravableByCurrentRuneCast(0, 2), e.GetRuneForInventorySlot(0, 1) == nil)
        e.SetEngravingModeEnabled(false)
        ctx.advance(0)
        return J(rejected, a, e.GetCurrentRuneCast() == nil, e.GetEngravingModeEnabled(), #events)
    end, ERA), "returned [true|true|Ice|true|false|true|true|false|4]")
end)

test("profession census: disabled engraving cannot enter targeting mode", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ engravings = { enabled = false, runes = { { equipmentSlot = 5, skillLineAbilityID = 10 } } } })
        C_Engraving.SetEngravingModeEnabled(true)
        C_Engraving.CastRune(10)
        return J(C_Engraving.GetEngravingModeEnabled(), C_Engraving.GetCurrentRuneCast() == nil,
            C_Engraving.IsInventorySlotEngravableByCurrentRuneCast(0, 1))
    end, ERA), "returned [false|true|false]")
end)

test("profession census: profession tab, path and perk IDs use independent copied records", function()
    T.eq(ok(9, function(ctx)
        local p = C_ProfSpecs
        ctx.character({ traits = { profSpecs = { defaultSkillLine = 10, reminderName = "Craft",
            lines = { [10] = { configID = 5, tabIDs = { 3 }, currencyName = "Knowledge", enabled = false, errorReason = "Level" } },
            tabs = { [3] = { name = "Forge", rootNodeID = 7, highlights = {} } },
            paths = { [7] = { children = { 8 }, spendEntry = 13, unlockEntry = 14, currencyID = 6, description = "Tools",
                sourceText = "Trainer", perks = { { perkID = 41, isMajorPerk = true } } } },
            perks = { [41] = { entryID = 16, description = "Bonus", unlockRank = 2, pathID = 7 } } } } })
        p.GetTabInfo(3).name = "changed"
        p.GetChildrenForPath(7)[1] = 0
        p.GetPerksForPath(7)[1].perkID = 0
        return J(p.GetDefaultSpecSkillLine(), p.SkillLineHasSpecialization(10), p.GetConfigIDForSkillLine(10),
            p.GetSpecTabIDsForSkillLine(10)[1], p.GetTabInfo(3).name, p.GetRootPathForTab(3), p.GetChildrenForPath(7)[1],
            p.GetPerksForPath(7)[1].perkID, p.GetEntryIDForPerk(41), p.GetUnlockRankForPerk(41), p.GetSpendEntryForPath(7),
            p.GetUnlockEntryForPath(7), p.GetSpendCurrencyForPath(7), p.GetDescriptionForPath(7), p.GetDescriptionForPerk(41),
            p.GetSourceTextForPath(7, 5), p.GetNewSpecReminderProfName(), p.ShouldShowSpecTab(),
            p.GetSpecTabInfo().enabled, p.GetSpecTabInfo().errorReason)
    end, FOREVER), "returned [10|true|5|3|Forge|7|8|41|16|2|13|14|6|Tools|Bonus|Trainer|Craft|true|false|Level]")
end)

test("profession census: points and perk states follow staged ranks, rollback and commit", function()
    T.eq(ok(9, function(ctx)
        local p, t = C_ProfSpecs, C_Traits
        ctx.character({ traits = { profSpecs = { defaultSkillLine = 10,
            lines = { [10] = { configID = 5, tabIDs = { 3 }, currencyID = 6, currencyName = "Knowledge" } },
            tabs = { [3] = { rootNodeID = 7 } }, paths = { [7] = { unlockEntry = 14 } },
            perks = { [41] = { unlockRank = 1, pathID = 7 } } },
            configs = { [5] = { treeID = 3, currencies = { [3] = { { traitCurrencyID = 6, quantity = 1 } } },
                nodes = { [7] = { maxRanks = 1, entryIDs = { 14 }, costs = { { ID = 6, amount = 1 } } } } } } } })
        local a = J(p.GetStateForTab(3, 5), p.CanUnlockTab(3, 5), p.GetStateForPath(7, 5), p.GetStateForPerk(41, 5),
            p.ShouldShowPointsReminder(), p.GetCurrencyInfoForSkillLine(10).currencyName)
        t.PurchaseRank(5, 7)
        local b = J(p.GetStateForTab(3, 5), p.CanRefundPath(7, 5), p.GetStateForPath(7, 5), p.GetStateForPerk(41, 5),
            p.ShouldShowPointsReminderForSkillLine(10), p.GetCurrencyInfoForSkillLine(10).numAvailable)
        t.RollbackConfig(5)
        local rank = p.GetStateForPerk(41, 5)
        t.PurchaseRank(5, 7)
        t.CommitConfig(5)
        return J(a, b, rank, p.GetStateForPerk(41, 5), p.CanUnlockTab(3, 5), p.GetStateForTab(3, 99))
    end, FOREVER), "returned [2|true|0|0|true|Knowledge|1|true|2|1|false|0|0|2|false|0]")
end)

test("profession census: no specialization returns empty catalogs and locked states", function()
    T.eq(ok(9, function(ctx)
        local p = C_ProfSpecs
        return J(p.GetDefaultSpecSkillLine(), p.GetTabInfo(1), p.SkillLineHasSpecialization(10), p.ShouldShowSpecTab(),
            p.GetStateForPath(7, 1), p.GetStateForPerk(1, 1), #p.GetPerksForPath(7), #p.GetSpecTabIDsForSkillLine(10),
            p.GetCurrencyInfoForSkillLine(10).numAvailable, p.CanRefundPath(7, 1), p.CanUnlockTab(3, 1))
    end, FOREVER), "returned [nil|nil|false|false|0|0|0|0|0|false|false]")
end)

test("mount and rune state: Era engraving categories, ownership, search and equipped filtering", function()
    T.eq(ok(9, function(ctx)
        local e = C_Engraving
        local chest = { skillLineAbilityID = 31, equipmentSlot = 5, name = "Frost", learnedAbilitySpellIDs = { 400 } }
        ctx.state({ engravings = { enabled = true, [5] = chest, runes = {
            chest, { skillLineAbilityID = 32, equipmentSlot = 5, name = "Fire", owned = false },
            { skillLineAbilityID = 33, equipmentSlot = 10, name = "Light" },
            { skillLineAbilityID = 34, equipmentSlot = 7, name = "Shield", owned = false },
        } } })
        e.RefreshRunesList()
        e.GetRunesForCategory(5, true)[1].learnedAbilitySpellIDs[1] = 99
        local before = J(table.concat(e.GetRuneCategories(false, true), ","), #e.GetRuneCategories(false, false),
            #e.GetRunesForCategory(5, false), #e.GetRunesForCategory(5, true), e.GetRunesForCategory(5, true)[1].learnedAbilitySpellIDs[1],
            e.IsEquipmentSlotEngravable(5), e.IsRuneEquipped(31), e.IsRuneEquipped(400))
        e.SetSearchFilter("lig")
        local search = J(table.concat(e.GetRuneCategories(true, true), ","), #e.GetRuneCategories(false, true))
        e.SetSearchFilter("")
        e.EnableEquippedFilter(true)
        return J(before, search, table.concat(e.GetRuneCategories(true, true), ","))
    end, ERA), "returned [5,10|3|2|1|400|true|true|false|10|2|5]")
end)

test("mount and rune state: inventory engravings follow items and do not count as equipped", function()
    T.eq(ok(9, function(ctx)
        local e = C_Engraving
        ctx.state({ engravings = { enabled = true } })
        ctx.character({ bags = { [0] = { slots = { { id = 90, rune = { skillLineAbilityID = 81, name = "Guard" } }, { id = 91, engravable = true } } } } })
        local before = J(e.IsInventorySlotEngravable(0, 1), e.IsInventorySlotEngravable(0, 2), e.GetRuneForInventorySlot(0, 2) == nil, e.IsRuneEquipped(81))
        C_Container.PickupContainerItem(0, 1)
        C_Container.PickupContainerItem(0, 3)
        return J(before, e.IsInventorySlotEngravable(0, 1), e.GetRuneForInventorySlot(0, 3).name)
    end, ERA), "returned [true|true|true|false|false|Guard]")
end)

test("mount and rune state: sparse totem slots and multicast choices survive dismissal", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { totemSlots = 4, totems = { [3] = { name = "Air", start = 2, duration = 8 } },
                multiCastTotemSpells = { [3] = { 40, 41 } } } })
            local events = watch("PLAYER_TOTEM_UPDATE")
            local before = GetTotemInfo(3)
            DestroyTotem(3)
            DestroyTotem(3)
            return J(before, GetNumTotemSlots(), (GetTotemInfo(3)), J(GetMultiCastTotemSpells(3)), select("#", GetMultiCastTotemSpells(1)), #events, events[1])
        end, toc), "returned [true|4|false|40|41|0|1|PLAYER_TOTEM_UPDATE|3]")
    end
end)

test("mount and rune state: Forever rune counts retain zero and absent slots", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { runes = { { count = 2 }, { count = 0, ready = false } } } })
        return J(GetRuneCount(1), GetRuneCount(2), select("#", GetRuneCount(3)))
    end, FOREVER), "returned [2|0|0]")
end)

test("social requests: Era friends use numeric game account IDs for cooperation", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { faction = "Alliance" }, social = { bnet = { { bnetAccountID = 41, games = {
            { gameAccountID = 11, realmID = 8, factionName = "Alliance" },
            { gameAccountID = 12, realmID = 0, factionName = "Alliance" },
            { gameAccountID = 13, realmID = 7, factionName = "Horde" },
        } } } } })
        local can = CanCooperateWithGameAccount
        return J(can(11), can(12), can(13), can(41), can(nil))
    end, ERA), "returned [true|false|false|false|false]")
end)

test("social requests: Battle.net GUID selects the matching game and realm, not the first game", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { realmID = 7, faction = "Alliance" }, social = { bnet = { { bnetAccountID = 41, games = {
            { gameAccountID = 10, playerGuid = "Player-1", realmID = 8, hasRealmInfo = true, factionName = "Horde" },
            { gameAccountID = 11, playerGuid = "Player-2", realmID = 7, hasRealmInfo = true, factionName = "Alliance" },
        } } } } })
        local b = C_BattleNet
        local a = b.GetAccountInfoByGUID("Player-2")
        local before = J(a.bnetAccountID, a.gameAccountInfo.gameAccountID, b.IsGameAccountOnSameRealm(10), b.IsGameAccountOnSameRealm(11),
            CanCooperateWithGameAccount(a), CanCooperateWithGameAccount(b.GetAccountInfoByGUID("Player-1")))
        a.gameAccountInfo.realmID = 99
        ctx.character({ player = { realmID = 8 } })
        return J(before, b.IsGameAccountOnSameRealm(11), b.GetAccountInfoByGUID("Player-2").gameAccountInfo.realmID, b.GetAccountInfoByGUID("missing") == nil)
    end, FOREVER), "returned [41|11|false|true|true|false|false|7|true]")
end)

test("chat census: line IDs, channel roster and icons stay independent", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ChatInfo
            ctx.character({ channels = { { name = "Trade", roster = { { name = "Scout", moderator = true, guid = "Player-7" } } } } })
            ctx.state({ chat = { lines = { [91] = { name = "Scout", guid = "Player-7" } }, reservedWindows = 3 } })
            local icons = c.ReplaceIconAndGroupExpressions("{star} {rt8}")
            return J(c.IsValidChatLine(1), c.IsValidChatLine(91), c.GetChatLineSenderGUID(91), c.GetChatLineSenderName(91),
                c.GetNumReservedChatWindows(), c.GetChatTypeName(ChatTypeInfo.SAY.id), c.IsPartyChannelType(Enum.ChatChannelType.PrivateParty),
                c.IsPartyChannelType(Enum.ChatChannelType.Custom), icons:find("Icon_8", 1, true) ~= nil,
                c.ReplaceIconAndGroupExpressions("{star}", true), GetNumChannelMembers(1), c.GetChannelRosterInfo(1, 1))
        end, toc), "returned [false|true|Player-7|Scout|3|SAY|true|false|true|{star}|1|Scout|false|true|Player-7]")
    end
end)

test("chat census: caution decisions are single use and emote cancellation clears state", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_ChatInfo
            ctx.state({ chat = { cautionary = { [7] = { text = "keep" }, [8] = { text = "drop" } } }, flags = { chatLockdown = true } })
            c.DropCautionaryChatMessage(8)
            c.SendCautionaryChatMessage(8)
            c.SendCautionaryChatMessage(7)
            c.SendCautionaryChatMessage(7)
            local a = J(c.PerformEmote("WAVE", "Scout"), ctx.state().chat.emote.target)
            c.CancelEmote()
            local state = ctx.state().chat
            return J(a, state.emote == nil, #state.sent, state.sent[1].text, c.AreOutgoingAddonChatMessagesRestricted(), c.IsValidCombatFilterName(""))
        end, toc), "returned [true|Scout|true|1|keep|true|false]")
    end
end)

test("chat census: Forever regional service and mentor channel are overrideable", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChatInfo
        local idle = J(c.IsRegionalServiceAvailable(), c.GetMentorChannelID())
        ctx.state({ chat = { regionalService = false, mentorChannelID = 17 } })
        return J(idle, c.IsRegionalServiceAvailable(), c.GetMentorChannelID())
    end, FOREVER), "returned [true|0|false|17]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("channel display: " .. toc .. " headers and inactive rows are separate from local IDs", function()
        T.eq(ok(9, function(ctx)
            -- Synthetic names and rows exercise the recorded active/display counts.
            local c = C_ChatInfo
            local rows = { { name = "General", zoneChannelID = c.GetGeneralChannelID and c.GetGeneralChannelID() or 1,
                owner = true, roster = { {name = "Guest", moderator = true} } }, { name = "Other", moderator = true },
                { name = "Third" }, display = { {name = "Group", header = true, category = "CHANNEL_CATEGORY_GROUP"},
                    {name = "World", header = true}, "General", {name = "Inactive"}, "Other" } }
            if c.GetGeneralChannelLocalID then
                rows[4], rows[5] = {name = "Fourth"}, {name = "Fifth"}
                table.insert(rows.display, {name = "Custom", header = true})
            end
            ctx.character({ channels = rows })
            local snapshot = J(c.GetNumActiveChannels(), GetNumDisplayChannels(), GetNumGroupChannels(),
                select("#", GetChannelList()), c.GetGeneralChannelLocalID and c.GetGeneralChannelLocalID() or "-")
            local name, header, _, id, count, active, category = GetChannelDisplayInfo(3)
            local roster = c.GetChannelRosterInfo(3, 1)
            SetSelectedDisplayChannel(3)
            local rights = J(GetSelectedDisplayChannel(), IsDisplayChannelOwner(), IsDisplayChannelModerator())
            SetSelectedDisplayChannel(5)
            c.SwapChatChannelsByChannelIndex(1, 2)
            local updated = J((select(4, GetChannelDisplayInfo(3))), (select(6, GetChannelDisplayInfo(4))),
                IsDisplayChannelOwner(), IsDisplayChannelModerator())
            LeaveChannelByName("Other")
            return J(snapshot, name, header, id, count, active, category, roster, rights, updated,
                GetSelectedDisplayChannel(), IsDisplayChannelModerator(), GetChannelDisplayInfo(100) == nil)
        end, toc), "returned [" .. (toc == ERA and "3|6|1|9|-" or "5|9|1|15|1")
            .. "|General|false|1|1|true|CHANNEL_CATEGORY_WORLD|Guest|3|true|true|2|false|false|true|0|false|true]")
    end)
end

test("chat census: Forever General has one nullable local index", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChatInfo
        ctx.character({ channels = {} })
        local count = select("#", c.GetGeneralChannelLocalID())
        ctx.character({ channels = { { name = "General", zoneChannelID = c.GetGeneralChannelID() } } })
        local joined = c.GetGeneralChannelLocalID()
        LeaveChannelByName("General")
        return J(count, joined, c.GetGeneralChannelLocalID())
    end, FOREVER), "returned [1|1|nil]")
end)

test("chat census: Forever channel IDs and languages use current character", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChatInfo
        ctx.character({ player = { languages = { { name = "Common", id = 7 } } },
            channels = { { name = "Raid" }, { name = "General", zoneChannelID = 9 } } })
        ctx.state({ chat = { generalChannelID = 9, mentorChannelID = 17, whisperStatus = { ["Player-44"] = 3 },
            defaultZoneChannels = { { name = "General", zoneChannelID = 9 }, { name = "Trade", zoneChannelID = 2 } } } })
        local got = watch("CAN_LOCAL_WHISPER_TARGET_RESPONSE")
        c.RequestCanLocalWhisperTarget("Player-44")
        ctx.advance(0)
        c.ResetDefaultZoneChannels()
        return J(c.GetGeneralChannelID(), c.GetGeneralChannelLocalID(), c.GetMentorChannelID(), c.GetNumActiveChannels(),
            c.CanPlayerSpeakLanguage(7), c.CanPlayerSpeakLanguage(8), c.GetColorForChatType("SAY").r, got[1])
    end, FOREVER), "returned [9|2|17|3|true|false|1|CAN_LOCAL_WHISPER_TARGET_RESPONSE|Player-44|3]")
end)

test("chat census: Battle.net presence and game data distinguish parent and game IDs", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local b, r = C_BattleNet, Enum.SendAddonMessageResult
            ctx.state({ chat = { addonRestricted = false } })
            ctx.character({ social = { connected = true, self = { isRealIDEnabled = true }, bnet = {
                { bnetAccountID = 42, games = { { gameAccountID = 2, isOnline = true }, { gameAccountID = 3 } } } } } })
            b.SetAFK(true)
            local afk = select(5, BNGetInfo())
            b.SetDND(true)
            local _, _, _, _, away, busy = BNGetInfo()
            local first = b.AreHighResTexturesInstalled()
            b.InstallHighResTextures()
            return J(afk, away, busy, b.AreRealIDFriendsEnabled(), first, b.AreHighResTexturesInstalled(),
                b.SendGameData(42, "X", "x") == r.TargetOffline, b.SendGameData(3, "X", "x") == r.TargetOffline,
                b.SendGameData(2, "X", "x") == r.Success, #ctx.character().social.gameData)
        end, toc), "returned [true|false|true|true|false|true|true|true|true|1]")
    end
end)

test("chat census: Forever Battle.net search preserves friend indices and copied tags", function()
    T.eq(ok(9, function(ctx)
        local b = C_BattleNet
        ctx.character({ social = { connected = true, invites = { { inviteID = 77, accountName = "Test" } },
            bnet = { { bnetAccountID = 55, accountName = "Other" }, { bnetAccountID = 42, accountName = "Scout", online = true,
                friendLevel = Enum.BattleNetFriendLevel.Title, games = { { characterName = "Guide" } } } } } })
        local tags = { Enum.BattleNetFriendTag.HealerRole }
        b.SetFriendTags(42, tags)
        tags[1] = 0
        b.SetCustomTitleFriendName(42, "Alias")
        local found = b.SearchFriends({ searchText = "gui", isOnline = true, tags = { Enum.BattleNetFriendTag.HealerRole } })
        b.GetFriendInviteInfo(1).inviteID = 2
        b.SetBlocked(42, true)
        local blocked = J(BNIsBlocked(42), BNGetNumBlocked(), BNGetBlockedInfo(1))
        b.SetBlocked(42, false)
        b.BNCheckBattleTagInviteToRecentAlly("Player-7")
        b.SendVerifiedBattleNetFriendInvite()
        b.SendVerifiedBattleNetFriendInvite()
        return J(#found, found[1], #b.SearchFriends({ searchText = "guide", isOffline = true }), b.GetCustomTitleFriendName(42),
            b.GetFriendInviteInfo(1).inviteID, blocked, BNIsBlocked(42), #ctx.character().social.sentInvites,
            b.GetFriendLevelFromInviteText("user@example.com") == Enum.BattleNetFriendLevel.RealID)
    end, FOREVER), "returned [1|2|0|Alias|77|true|1|42|Scout|false|1|true]")
end)

test("social requests: legacy Battle.net forwarding keeps account whispers and game invitations separate", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { connected = true, self = { bnetAccountID = 1 }, bnet = { { bnetAccountID = 9, games = {
                { gameAccountID = 71, playerGuid = "Player-3", isOnline = true }, { gameAccountID = 72, isOnline = false },
            } } } } })
            local got = watch("BN_CUSTOM_MESSAGE_CHANGED")
            local success = C_BattleNet.SetCustomMessage("Ready")
            local sent = select("#", BNSendWhisper(9, "Hello"))
            BNSendWhisper(71, "wrong ID")
            BNInviteFriend(71)
            BNRequestInviteFriend(71)
            C_BattleNet.InviteFriend(72)
            C_BattleNet.InviteFriend(9)
            local requests = ctx.character().social.gameInvites
            local before = J(success, (select(4, BNGetInfo())), #got, sent, #ctx.state().whispers, ctx.state().whispers[1].id,
                #requests, requests[1].gameAccountID, requests[1].request, requests[2].request)
            ctx.character({ social = false })
            return J(before, C_BattleNet.SetCustomMessage("offline"))
        end, toc), "returned [true|Ready|1|0|1|9|2|71|false|true|false]")
    end
end)

test("social requests: quick join filters independently and returns fresh nested rows", function()
    T.eq(ok(9, function(ctx)
        local q = C_SocialQueue
        ctx.character({ social = { groups = {
            { groupGUID = "A", canJoin = true, members = { { guid = "Player-1" } }, queues = { { clientID = 20, queueData = { queueType = 3 } } } },
            { groupGUID = "B", canJoin = false, queues = { { clientID = 21 } } },
            { groupGUID = "C", canJoin = true }, { groupGUID = "D", canJoin = false },
        } } })
        q.GetGroupMembers("A")[1].guid = "changed"
        q.GetGroupQueues("A")[1].queueData.queueType = 99
        local before = J(table.concat(q.GetAllGroups()), table.concat(q.GetAllGroups(true)), table.concat(q.GetAllGroups(false, true)),
            table.concat(q.GetAllGroups(true, true)), q.GetGroupMembers("A")[1].guid, q.GetGroupQueues("A")[1].queueData.queueType,
            #q.GetGroupQueues("C"), (q.GetGroupForPlayer("Player-1")), (select(2, q.GetGroupInfo("A"))))
        ctx.character({ social = false })
        return J(before, #q.GetAllGroups(), select("#", q.GetGroupQueues("A")), select("#", q.GetGroupMembers("A")))
    end, FOREVER), "returned [A|AB|AC|ABCD|Player-1|3|0|A|1|0|0|0]")
end)

test("social requests: guild authority and party threshold gate requests without changing membership", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ guild = { name = "Guild", canInvite = true, party = { present = 3, required = 3, xpMultiplier = 1 } } })
            local got = watch("GUILD_PARTY_STATE_UPDATED")
            GuildInvite("First")
            C_GuildInfo.Invite("Second")
            RequestGuildPartyState()
            ctx.advance(0)
            local names = table.concat(ctx.character().guild.invites, ",")
            ctx.character({ guild = { name = "Guild", canInvite = false } })
            GuildInvite("Third")
            RequestGuildPartyState()
            ctx.advance(0)
            return J(names, ctx.character().guild.invites == nil, GetNumGuildMembers(), table.concat(got, ","))
        end, toc), "returned [First,Second|true|0|GUILD_PARTY_STATE_UPDATED|true,GUILD_PARTY_STATE_UPDATED|false]")
    end
end)

test("social requests: player restrictions, communities access and neighborhood decline state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { accountSecured = true, restricted = true, veteranTrial = true,
            restrictedAccount = { maxLevel = 20, maxMoney = 800, professionCap = 90 } } })
        SetAutoDeclineNeighborhoodInvites(true)
        local before = J(IsAccountSecured(), IsRestrictedAccount(), IsVeteranTrialAccount(), J(GetRestrictedAccountData()),
            IsCommunitiesUIDisabledByTrialAccount(), GetAutoDeclineNeighborhoodInvites())
        ctx.character({ guild = { name = "Guild" } })
        SetAutoDeclineNeighborhoodInvites(false)
        return J(before, IsCommunitiesUIDisabledByTrialAccount(), GetAutoDeclineNeighborhoodInvites())
    end, FOREVER), "returned [true|true|true|20|800|90|true|true|false|false]")
end)

test("club state: scoped members, role and note permissions, a detached roster and subscription changes", function()
    local function f(ctx)
        ctx.character({ social = { clubsEnabled = true, clubs = { { clubId = 12, clubType = 2, name = "Group",
            privileges = { canSetOtherMemberNote = true, kickableRoleIds = { 3 } },
            members = { { memberId = 7, name = "One", role = 1, isSelf = true }, { memberId = 9, role = 4,
                name = "Two", assignableRoles = { 3 } } }, streams = { { streamId = 5, memberIds = { 9 } } } } },
            clubInvites = { { invitationId = 20, club = { clubId = 13, name = "Other", clubType = 1 } } } } })
        local c = C_Club
        c.GetMemberInfo(12, 7).name = "Changed"
        local id = c.GetClubMembers(12, 5)[1]
        c.KickMember(12, id)
        c.SetClubMemberNote(12, id, "Ready")
        c.AssignMemberRole(12, id, 3)
        local m = c.GetMemberInfo(12, id)
        c.KickMember(12, id)
        c.AcceptInvitation(13)
        local count = #c.GetSubscribedClubs()
        c.LeaveClub(13)
        return J(c.GetGuildClubId(), c.GetMemberInfoForSelf(12).name, m.role, m.memberNote, #c.GetClubMembers(12),
            count, #c.GetInvitationsForSelf(), c.GetClubInfo(13) == nil)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, toc), "returned [12|One|3|Ready|1|2|0|true]") end
end)

test("club state: inclusive history filters ignores, unread advances and message edits preserve identifiers", function()
    local function f(ctx)
        local a, b = { epoch = 1, position = 1 }, { epoch = 1, position = 2 }
        ctx.character({ social = { clubsEnabled = true, ignores = { "Mute" }, clubs = { { clubId = 15, clubType = 1,
            members = { { memberId = 1, name = "Me", isSelf = true } },
            privileges = { canCreateMessage = true, canEditOwnMessage = true, canDestroyOwnMessage = true },
            streams = { { streamId = 2, name = "Chat", viewMarker = 0, messages = {
                { messageId = a, content = "Skip", author = { name = "Mute" } },
                { messageId = b, content = "Hello", author = { name = "Other" } } } } } } } } })
        local c = C_Club
        local before = c.GetMessagesBefore(15, 2, b, 2)
        local unread = c.DoesAnyCommunityHaveUnreadMessages()
        c.FocusStream(15, 2)
        c.SetAutoAdvanceStreamViewMarker(15, 2)
        c.SendMessage(15, 2, "Mine")
        local id = c.GetMessageRanges(15, 2)[1].newestMessageId
        c.EditMessage(15, 2, id, "Fix")
        local last = c.GetMessageInfo(15, 2, id)
        c.DestroyMessage(15, 2, id)
        return J(#before, before[1].content, c.IsBeginningOfStream(15, 2, b), unread, c.DoesAnyCommunityHaveUnreadMessages(),
            #c.GetMessagesInRange(15, 2, b, id), last.content, last.edited, c.GetMessageInfo(15, 2, id).destroyed)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, toc), "returned [1|Hello|true|true|false|2|Fix|true|true]") end
end)

test("club state: unfocused history can be paged back after cache eviction", function()
    local function f(ctx)
        local key = { epoch = 1, position = 1 }
        ctx.character({ social = { clubsEnabled = true, clubs = { { clubId = 1, streams = {
            { streamId = 2, messages = { { messageId = key, content = "Keep", author = { name = "Author" } } } }
        } } } } })
        local c = C_Club
        c.Flush()
        local empty = c.GetMessageInfo(1, 2, key) == nil
        local cached = c.RequestMoreMessagesBefore(1, 2, key, 1)
        return J(empty, cached, c.GetMessageInfo(1, 2, key).content, #c.GetMessagesInRange(1, 2, key, key))
    end
    for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, toc), "returned [true|false|Keep|1]") end
end)

test("club state: edit preserves omitted fields, limits streams, creates tickets and revokes invites", function()
    local function f(ctx)
        ctx.character({ social = { clubsEnabled = true, clubLimits = { [1] = { maximumNumberOfStreams = 1 } } } })
        local c = C_Club
        c.CreateClub("Team", "T", "First", 1, 88, true)
        local id = c.GetSubscribedClubs()[1].clubId
        c.EditClub(id, nil, nil, "New")
        c.CreateStream(id, "General", "", false)
        c.CreateStream(id, "Extra", "", false)
        local sid = c.GetStreams(id)[1].streamId
        c.EditStream(id, sid, nil, "Topic", true)
        c.CreateTicket(id, 2, 120, sid, false)
        local ticket = c.GetTickets(id)[1].ticketId
        c.DestroyTicket(id, ticket)
        c.SendCharacterInvitation(id, "Guest")
        local invite = c.GetInvitationsForClub(id)[1]
        c.RevokeInvitation(id, invite.invitee.memberId)
        local info, streams = c.GetClubInfo(id), c.GetStreams(id)
        c.DestroyClub(id)
        return J(info.name, info.description, #streams, streams[1].subject, #c.GetSubscribedClubs(), invite.invitee.name,
            info.crossFaction, c.GetStreamInfo(id, sid) == nil)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, toc), "returned [Team|New|1|Topic|0|Guest|true|true]") end
end)

test("social requests: club applications are pending without adding subscriptions", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { clubs = { { clubId = 1, name = "Old" } } } })
            C_Club.GetSubscribedClubs()[1].name = "edit"
            local f = C_ClubFinder
            local before = f.GetPlayerClubApplicationStatus("ClubFinder-1")
            f.RequestMembershipToClub("ClubFinder-1", "Interested", { 2 })
            return J(before, f.GetPlayerClubApplicationStatus("ClubFinder-1"), f.GetPlayerClubApplicationStatus("ClubFinder-2"),
                #C_Club.GetSubscribedClubs(), C_Club.GetSubscribedClubs()[1].name)
        end, toc), "returned [0|1|0|1|Old]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("club discovery: " .. toc .. " search separates guilds, paging, snapshots and cached results", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { clubsEnabled = true, finder = { pageSize = 1, postings = {
                { clubId = 100, clubFinderGUID = "A", name = "Raid", isGuild = true },
                { clubId = 101, clubFinderGUID = "B", name = "Raid", recruitingSpecIds = { 8 } },
                { clubId = 102, clubFinderGUID = "C", name = "Raid two", recruitingSpecIds = { 8 } },
                { clubId = 103, clubFinderGUID = "D", name = "Raid three", recruitingSpecIds = { 3 } },
                { clubId = 104, clubFinderGUID = "E", name = "Raid four", postingID = 5, postingFlags = { 5 } },
                { clubId = 105, clubFinderGUID = "F", name = "Other" },
            } } } })
            local f = C_ClubFinder
            f.RequestClubsList(false, "RAID", { 8 })
            f.RequestClubsList(true, "", {})
            local a = f.ReturnMatchingCommunityList()
            a[1].name = "changed"
            f.RequestNextCommunityPage(2, 1)
            local b = f.ReturnMatchingCommunityList()
            local results = J(f.IsEnabled(), #a, f.GetTotalMatchingCommunityListSize(), b[1].name, b[2].name,
                f.ReturnMatchingGuildList()[1].clubId, f.IsPostingBanned(5), f.GetPostingIDFromClubFinderGUID("E"))
            f.ClearClubFinderPostingsCache()
            f.RequestPostingInformationFromClubId(101)
            return J(results, #f.ReturnMatchingCommunityList(), f.GetRecruitingClubInfoFromFinderGUID("B").name)
        end, toc), "returned [true|1|2|Raid|Raid two|100|true|5|0|Raid]")
    end)

    test("club discovery: " .. toc .. " pending requests require an invitation and accepted clubs appear once", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { clubsEnabled = true, applications = { B = { status = 4 } },
                finder = { postings = { { clubId = 1, clubFinderGUID = "A", name = "First" },
                    { clubId = 2, clubFinderGUID = "B", name = "Second" } } } } })
            local f = C_ClubFinder
            f.RequestMembershipToClub("A", "Hi", {})
            f.ApplicantAcceptClubInvite("A")
            f.PlayerRequestPendingClubsList(3)
            local a = J(f.GetPlayerClubApplicationStatus("A"), f.HasAlreadyAppliedToLinkedPosting("A"),
                #f.PlayerReturnPendingCommunitiesList(), #f.PlayerGetClubInvitationList(), #C_Club.GetSubscribedClubs())
            f.CancelMembershipRequest("A")
            f.ApplicantAcceptClubInvite("B")
            f.ApplicantAcceptClubInvite("B")
            local clubs = C_Club.GetSubscribedClubs()
            return J(a, f.GetPlayerClubApplicationStatus("A"), f.GetPlayerClubApplicationStatus("B"),
                f.DoesPlayerBelongToClubFromClubGUID("B"), #clubs, clubs[1].name, C_Club.GetClubInfo(2).clubType, #f.PlayerGetClubInvitationList())
        end, toc), "returned [1|true|1|1|0|7|5|true|1|Second|1|0]")
    end)

    test("club discovery: " .. toc .. " a server snapshot announces only new invitations and retains both pending views", function()
        T.eq(ok(9, function(ctx)
            local f, events = C_ClubFinder, {}
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("CLUB_FINDER_APPLICANT_INVITE_RECIEVED")
            listener:SetScript("OnEvent", function(_, _, ids) events[#events + 1] = table.concat(ids, ",") end)
            local social = { clubsEnabled = true, applications = { A = { status = 1 }, B = { status = 1 }, C = { status = 1 } },
                finder = { postings = { { clubId = 1, clubFinderGUID = "A" }, { clubId = 2, clubFinderGUID = "B", isGuild = true },
                    { clubId = 3, clubFinderGUID = "C" } } } }
            ctx.character({ social = social })
            social.applications.C.status = 4
            ctx.character({ social = social })
            ctx.character({ social = social })
            f.PlayerRequestPendingClubsList(1)
            f.PlayerRequestPendingClubsList(2)
            return J(#events, events[1], #f.PlayerReturnPendingGuildsList(), #f.PlayerReturnPendingCommunitiesList())
        end, toc), "returned [1|C|1|1]")
    end)

    test("club discovery: " .. toc .. " posting flags, recruitment and applicant caches are independent", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ social = { clubsEnabled = true, clubs = { { clubId = 11, name = "Oaks" } },
                finder = { postings = { { clubId = 11, clubFinderGUID = "A", name = "Oaks" } },
                    applicants = { [11] = { { playerGUID = "P", name = "Applicant", requestStatus = 1 } } } } } })
            local f = C_ClubFinder
            f.SetPlayerApplicantSettings(1, true)
            f.SetPlayerApplicantSettings(3, true)
            f.SetPlayerApplicantLocaleFlags(8)
            f.SetRecruitmentSettings(5, true)
            f.SetRecruitmentSettings(12, true)
            f.SetRecruitmentLocale(3)
            local posted = f.PostClub(11, 7, "Oaks", "Hello", 12, { 3 }, 2, false)
            local row = f.GetRecruitingClubInfoFromClubID(11)
            local flags = row.recruitmentFlags
            f.SetAllRecruitmentSettings(0)
            local before = J(posted, row.comment, row.recruitmentLocale, f.IsListingEnabledFromFlags(flags),
                f.GetFocusIndexFromFlag(flags), f.GetClubRecruitmentSettings().enableListing,
                f.GetPlayerApplicantSettings().playStylePvp, f.GetPlayerSettingsFocusFlagsSelectedCount(), f.GetPlayerApplicantLocaleFlags())
            f.RequestApplicantList(2)
            local pending = #f.ReturnClubApplicantList(11)
            f.RespondToApplicant("A", "P", true, 2, "Applicant", false, false)
            local result = f.ReturnPendingClubApplicantList(11)[1].requestStatus
            f.ClearClubApplicantsCache()
            return J(before, pending, result, #f.ReturnPendingClubApplicantList(11))
        end, toc), "returned [true|Hello|3|true|5|false|true|2|8|1|4|0]")
    end)
end

test("social requests: friend refresh and duplicate ignore notifications", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ social = { ignores = { "One" } } })
        local f, got = C_FriendList, watch("IGNORELIST_UPDATE", "FRIENDLIST_UPDATE")
        local added, duplicate = f.AddIgnore("Two"), f.AddIgnore("two")
        f.ShowFriends()
        ctx.advance(0)
        return J(added, duplicate, f.GetNumIgnores(), f.GetIgnoreName(2), table.concat(got, ","))
    end, ERA), "returned [true|false|2|Two|IGNORELIST_UPDATE,FRIENDLIST_UPDATE]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("rule inventory: " .. toc .. " measured current mode and displayed count do not invent a list", function()
        T.eq(ok(9, function(ctx)
            local g = C_GameRules
            local before = J(g.GetCurrentGameModeRecordID(), g.GetNumDisplayedGameModes(), g.GetDisplayedGameModeRecordIDAtIndex(1) == nil,
                g.IsStandard(), g.IsSDHDToggleEnabled and g.IsSDHDToggleEnabled() or false)
            ctx.state({ gameRules = { modes = {}, sdHDToggleEnabled = false } })
            local empty = J(g.GetCurrentGameModeRecordID(), g.GetNumDisplayedGameModes(), g.IsSDHDToggleEnabled and g.IsSDHDToggleEnabled() or false)
            ctx.state({ gameRules = false })
            return J(before, empty, g.GetCurrentGameModeRecordID(), g.GetNumDisplayedGameModes())
        end, toc), toc == ERA and "returned [2|3|true|true|false|0|0|false|0|0]" or "returned [15|6|true|true|true|0|0|false|0|0]")
    end)

    test("rule inventory: " .. toc .. " personal display requires both a visible self nameplate and permission", function()
        T.eq(ok(9, function(ctx)
            local show = C_GameRules.IsPersonalResourceDisplayEnabled
            local idle = show()
            SetCVar("nameplateShowSelf", 1)
            local enabled = show()
            ctx.state({ gameRules = { [Enum.GameRule.PersonalResourceDisplayDisabled] = 1 } })
            local disabled = show()
            ctx.state({ gameRules = false })
            local cleared = show()
            C_CVar.SetCVar("nameplateShowSelf", 0)
            return J(idle, enabled, disabled, cleared, show())
        end, toc), "returned [false|true|false|true|false]")
    end)

    test("client settings: " .. toc .. " named and numeric rules share flags and decimal places", function()
        withRealData()
        T.eq(ok(9, function(ctx)
            local g, r = C_GameRules, Enum.GameRule
            SetCVar("nameplateShowSelf", 1) -- isolate the rule from the visibility CVar
            ctx.state({ gameRules = { MicrobarScale = 75, SelfFoundAllowed = true, HardcoreRuleset = true, CharacterlessLogin = 1,
                [r.ForcedMultiActionBarSetting] = 3, PersonalResourceDisplayDisabled = true, WorldMapFrameStrata = "DIALOG" } })
            local before = J(g.GetGameRuleAsFloat(r.MicrobarScale, 2), g.IsMultiActionBarVisibilityForced(), g.IsPersonalResourceDisplayEnabled(),
                g.IsSelfFoundAllowed(), g.IsHardcoreActive(), g.IsCharacterlessLoginActive(), g.GetGameRuleAsFrameStrata(r.WorldMapFrameStrata))
            ctx.state({ gameRules = false })
            return J(before, g.IsSelfFoundAllowed(), g.IsPersonalResourceDisplayEnabled(), g.GetGameRuleAsFrameStrata(r.WorldMapFrameStrata))
        end, toc), "returned [0.75|true|false|true|true|true|DIALOG|false|true|nil]")
    end)

    test("client settings: " .. toc .. " displayed modes distinguish record IDs, active modes and connection requests", function()
        T.eq(ok(9, function(ctx)
            local g, m = C_GameRules, Enum.GameMode
            local idle = g.IsStandard()
            ctx.state({ gameRules = { currentRecordID = 19, eventRealmQueues = 5, modes = {
                { recordID = 17, mode = m.Standard, enabled = false },
                { recordID = 18, mode = m.WoWHack, hidden = true },
                { recordID = 19, mode = m.Plunderstorm, classes = { [3] = true }, screen = "Lobby", promo = "PROMO", display = { logo = 77 } },
            } } })
            local display = g.GetCurrentGameModeDisplayInfo()
            display.logo = 10
            g.AutoConnectToGameModeRealm(17)
            local a = J(idle, g.GetNumDisplayedGameModes(), g.GetDisplayedGameModeRecordIDAtIndex(2), g.GetCurrentGameModeRecordID(),
                g.GetGameModeDisplayInfoByRecordID(19).logo, g.IsGameModeEnabled(17), g.IsGameModeEnabled(19), g.GetGameModeGlueScreenName())
            local b = J(g.IsClassAllowedForGameMode(3), g.IsClassAllowedForGameMode(4), g.IsPlunderstorm(), g.IsWoWHack(),
                g.GetActiveGameMode() == m.Plunderstorm, g.GetCurrentEventRealmQueues(), g.DoesGameModeHavePromo(19), g.GetGameModePromoGlobalString(19))
            g.AutoConnectToGameModeRealm(18)
            return J(a, b, ctx.state().gameRules.requestedRecordID, g.GetCurrentGameModeRecordID())
        end, toc), "returned [true|2|19|19|77|false|true|Lobby|true|false|true|false|true|5|true|PROMO|18|19]")
    end)

    test("client settings: " .. toc .. " raw gamepads map only after apply and configs are copied by vendor and product", function()
        T.eq(ok(9, function(ctx)
            local p = C_GamePad
            ctx.character({ input = { gamepad = { enabled = true, activeDeviceID = 7, combinedDeviceID = 12,
                buttonNames = { [0] = "Face" }, axisNames = { [0] = "LeftX" }, stickNames = { [0] = "Left" },
                devices = { [9] = { name = "Other" }, [7] = { name = "Pad", powerLevel = 2,
                    raw = { vendorID = 4, productID = 8, rawButtons = { false, true }, rawAxes = { -0.5 } } } } } } })
            local id = { vendorID = 4, productID = 8 }
            local raw = p.GetDeviceRawState(7)
            raw.rawAxes[1] = 1
            local got = watch("GAME_PAD_CONFIGS_CHANGED")
            p.SetConfig({ configID = id, labelStyle = "One" })
            p.SetConfig({ configID = id, labelStyle = "Two", rawButtonMappings = { { rawIndex = 1, button = "Face" } },
                rawAxisMappings = { { rawIndex = 0, axis = "LeftX" } } })
            local cfg = p.GetConfig({ vendorID = 4, productID = 8 })
            cfg.labelStyle = "mutated"
            local a = J(table.concat(p.GetAllDeviceIDs(), ","), p.GetCombinedDeviceID(), p.GetPowerLevel(), raw.rawButtonCount,
                p.GetDeviceRawState(7).rawAxes[1], p.GetDeviceRawState(33) == nil, #p.GetAllConfigIDs(), p.GetConfig(id).labelStyle,
                p.GetDeviceMappedState(7).buttonCount)
            p.ApplyConfigs()
            local r = p.GetDeviceMappedState(7)
            local b = J(r.buttons[1], r.axes[1], r.labelStyle, p.ButtonIndexToConfigName(0), p.AxisIndexToConfigName(0), p.StickIndexToConfigName(0))
            p.DeleteConfig(id)
            p.ApplyConfigs()
            return J(a, b, #got, p.GetConfig(id) == nil, p.GetDeviceMappedState(7).buttonCount)
        end, toc), "returned [7,9|12|2|2|-0.5|true|1|Two|0|true|-0.5|Two|Face|LeftX|Left|2|true|0]")
    end)

    test("client settings: " .. toc .. " gamepad colors and SDL mappings are isolated", function()
        T.eq(ok(9, function(ctx)
            local p = C_GamePad
            ctx.character({ input = { gamepad = { enabled = true, defaultLedColor = { r = 0, g = 1, b = 0 } } } })
            p.SetLedColor(CreateColor(1, 0, 0))
            local r = p.GetLedColor()
            r.r = 0
            local a = J(p.GetLedColor():GetRGB())
            p.ClearLedColor()
            return J(a, J(p.GetLedColor():GetRGB()), p.AddSDLMapping(1, ""), p.AddSDLMapping(1, "03000000000000000000000000000000,Device,a:b0,"))
        end, toc), "returned [1|0|0|0|1|0|false|true]")
    end)
end

test("client settings: Forever presets, display toggle and hover notifications", function()
    T.eq(ok(9, function(ctx)
        local g, p = C_GameRules, C_GamePad
        ctx.state({ gameRules = { sdHDToggleEnabled = true } })
        g.SetForeverExperiencePresetPreLogin(0)
        local a = g.GetForeverExperiencePreset()
        g.SetForeverExperiencePresetPostLogin(1)
        g.SetSDHDToggleValue(true, 3)
        local got = watch("GAME_PAD_ALLOW_HOVER_EVENTS_WITH_FREE_LOOK_CHANGED")
        p.SetAllowHoverEventsWithFreeLook(true)
        p.SetAllowHoverEventsWithFreeLook(true)
        return J(a, g.GetForeverExperiencePreset(), g.IsSDHDToggleEnabled(), g.AccountHasSDEnabled(), p.GetAllowHoverEventsWithFreeLook(), #got)
    end, FOREVER), "returned [0|1|true|true|true|1]")
end)

test("input devices: active gamepad snapshots, binding conversion, vibration and disconnect", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local p = C_GamePad
            ctx.character({ input = { gamepad = { enabled = true, activeDeviceID = 7, bindings = { [0] = "PAD1", [1] = "PAD2" },
                devices = { [7] = { name = "One", labelStyle = "Generic", buttons = { false, true }, axes = { 0.5 }, sticks = {} },
                    [9] = { name = "Two", sticks = { { x = 1, y = 0 } } } } } } })
            local mapped = p.GetDeviceMappedState()
            mapped.buttons[2] = false
            p.SetVibration("Low", 0.5)
            local before = J(p.IsEnabled(), p.GetActiveDeviceID(), mapped.buttonCount, mapped.axisCount, p.GetDeviceMappedState(7).buttons[2],
                p.GetDeviceMappedState(9).stickCount, p.GetDeviceMappedState(8) == nil, p.ButtonIndexToBinding(0), p.ButtonBindingToIndex("PAD2"),
                IsBindingForGamePad("CTRL-PAD1"), IsBindingForGamePad("NUMPAD1"), ctx.character().input.gamepad.vibration.Low)
            p.StopVibration()
            local stopped = next(ctx.character().input.gamepad.vibration) == nil
            ctx.character({ input = false })
            return J(before, stopped, p.IsEnabled(), p.GetDeviceMappedState() == nil)
        end, toc), "returned [true|7|2|1|true|1|true|PAD1|1|true|false|0.5|true|false|true]")
    end
end)

test("input devices: click profiles reset independently from ordinary bindings and window mode", function()
    T.eq(ok(9, function(ctx)
        local c = C_ClickBindings
        local frame = CreateFrame("Frame", "ClickBindingFrame")
        frame:Hide()
        ctx.character({ input = { gamepad = { firstStorageSlot = 200 } }, bindings = { list = { { command = "JUMP", key1 = "SPACE" } } } })
        c.SetProfileByInfo({ { button = "BUTTON4", modifiers = 1, type = 2, actionID = 7 } })
        c.GetProfileInfo()[1].actionID = 90
        local before = J(InClickBindingMode(), c.GetBindingType("BUTTON4", 1), c.GetBindingType("BUTTON4", 0), c.GetProfileInfo()[1].actionID)
        frame:Show()
        c.ResetCurrentProfile()
        return J(before, InClickBindingMode(), #c.GetProfileInfo(), GetBindingAction("SPACE"), C_GamepadUI.GetFirstGamepadActionStorageSlotIndex())
    end, FOREVER), "returned [false|2|0|7|true|0|JUMP|200]")
end)

test("input devices: camera and cursor are independent from held mouse buttons", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ input = { zoom = 14.5, clickedButton = "RightButton", buttons = { "LeftButton" } } })
        return J(GetCameraZoom(), GetMouseButtonClicked(), IsMouseButtonDown("RightButton"), IsMouseButtonDown("LeftButton"))
    end, ERA), "returned [14.5|RightButton|false|true]")
    T.eq(ok(9, function(ctx)
        ctx.character({ target = { name = "Vendor", cursorTexture = 111, gamepadCursorTexture = 222 } })
        local tex = CreateFrame("Frame"):CreateTexture()
        MouselookStart()
        local before = J(IsMouselooking(), SetUnitCursorTexture(tex, "target"), tex:GetTexture(), SetUnitCursorTexture(tex, "target", nil, nil, true), tex:GetTexture())
        MouselookStop()
        return J(before, IsMouselooking(), SetUnitCursorTexture(tex, "focus"))
    end, FOREVER), "returned [true|true|111|true|222|false|false]")
end)

test("input devices: cinematic opening and stop preserve scene state", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ cinematic = { scene = true, canBeCancelled = false, forcedAspectRatio = 2 } })
            local got = watch("CINEMATIC_START", "CINEMATIC_STOP")
            OpeningCinematic()
            local before = InCinematic()
            StopCinematic()
            StopCinematic()
            return J(before, InCinematic(), IsInCinematicScene(), table.concat(got, ","))
        end, toc), "returned [true|false|true|CINEMATIC_START|false|2,CINEMATIC_STOP]")
    end
end)

test("input devices: world visibility follows new plates separately from UIParent", function()
    T.eq(ok(9, function(ctx)
        SetInWorldUIVisibility(false)
        ctx.character({ nameplates = { { name = "Wolf" } } })
        local plate = C_NamePlate.GetNamePlates()[1]
        local before = J(plate:IsShown(), UIParent:IsShown())
        SetInWorldUIVisibility(true)
        SetUIVisibility(false)
        local after = J(plate:IsShown(), UIParent:IsShown())
        SetUIVisibility(true)
        return J(before, after, UIParent:IsShown())
    end, FOREVER), "returned [false|true|true|false|true]")
end)

test("input devices: model custom camera is local and clears when replaced", function()
    T.eq(ok(9, function()
        local a, b = CreateFrame("PlayerModel"), CreateFrame("PlayerModel")
        a:SetCustomCamera(0)
        local before = J(a:HasCustomCamera(), b:HasCustomCamera())
        a:SetCamera(1)
        return J(before, a:HasCustomCamera())
    end, FOREVER), "returned [true|false|false]")
end)

test("item interactions: prompts gate use, ignore the wrong reply and reject stale slot replacements", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c, b = C_Item, C_Container
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            ctx.character({ bags = { [0] = { slots = {
                { id = 91, confirmEvent = "USE_BIND_CONFIRM" },
                { id = 92, confirmEvent = "USE_NO_REFUND_CONFIRM", purchase = { refundSeconds = 100, money = 45 } },
                { id = 93, confirmEvent = "CONFIRM_BEFORE_USE" },
            } } } })
            local got = watch("USE_BIND_CONFIRM", "USE_NO_REFUND_CONFIRM", "CONFIRM_BEFORE_USE")
            b.UseContainerItem(0, 1, "target")
            ctx.advance(0)
            c.ConfirmOnUse()
            local before = J(#ctx.state().used, c.IsBound(loc))
            c.ConfirmBindOnUse()
            c.ConfirmBindOnUse()
            local bound = c.IsBound(loc)
            b.UseContainerItem(0, 2)
            ctx.advance(0)
            c.ConfirmNoRefundOnUse()
            local refunded = c.CanBeRefunded(ItemLocation:CreateFromBagAndSlot(0, 2))
            b.UseContainerItem(0, 3)
            ctx.advance(0)
            ctx.character({ bags = { [0] = { slots = { [3] = { id = 93 } } } } })
            c.ConfirmOnUse()
            local used = ctx.state().used
            return J(before, bound, refunded, #used, used[1].unit, table.concat(got, ","))
        end, toc), "returned [0|false|true|false|2|target|USE_BIND_CONFIRM,USE_NO_REFUND_CONFIRM,CONFIRM_BEFORE_USE]")
    end
end)

test("item interactions: enchant and trade prompts require the matching callback and reason", function()
    T.eq(ok(9, function(ctx)
        local c = C_Item
        ctx.character({ equipment = { [5] = { id = 920, tradeable = true, purchase = { refundSeconds = 10, money = 1 } } } })
        local loc = ItemLocation:CreateFromEquipmentSlot(5)
        local got = watch("TRADE_REPLACE_ENCHANT")
        ctx.state({ itemPrompt = { location = loc, event = "TRADE_REPLACE_ENCHANT", existing = "Old", replacement = "New", enchantID = 82 } })
        c.ReplaceEnchant()
        local wrong = ctx.character().equipment[5].enchantID == nil
        ReplaceTradeEnchant()
        ctx.state({ itemPrompt = { location = loc, event = "ACTION_WILL_BIND_ITEM" } })
        c.ActionBindsItem()
        ctx.state({ itemPrompt = { location = loc, event = "END_BOUND_TRADEABLE", reason = "gem" } })
        c.EndBoundTradeable("other")
        local before = ctx.character().equipment[5].tradeable
        c.EndBoundTradeable("gem")
        ctx.state({ itemPrompt = { location = loc, event = "USE_NO_REFUND_CONFIRM", reason = 2 } })
        c.EndRefund(1)
        local refundable = c.CanBeRefunded(loc)
        c.EndRefund(2)
        return J(wrong, got[1], ctx.character().equipment[5].enchantID, c.IsBound(loc), before, ctx.character().equipment[5].tradeable, refundable, c.CanBeRefunded(loc))
    end, ERA), "returned [true|TRADE_REPLACE_ENCHANT|Old|New|82|true|true|false|true|false]")
end)

test("item interactions: inventory flags distinguish item links from live locations", function()
    T.eq(ok(9, function(ctx)
        local c, b = C_Item, C_Container
        ctx.character({ bags = { [0] = { slots = {
            { id = 91101, link = "item:91101:1", corrupted = true, corruptionRelated = true, artifactPower = true, matchesTrackJump = true,
                matchesTargetEnchantingSpell = true, viewablePowers = true, statDeltas = { ["item:91102:2"] = { HASTE = -5 } } },
            { id = 91102, link = "item:91102:2", corruptionResistant = true, conduit = true, anima = true, curio = true, matchesBonusTreeReplacement = true },
        } } } })
        local a, d = ItemLocation:CreateFromBagAndSlot(0, 1), ItemLocation:CreateFromBagAndSlot(0, 2)
        local first = J(c.IsCorruptedItem("item:91101:1"), c.IsArtifactPowerItem(91101), c.IsAnimaItemByID(91102), c.IsCurioItem(91102),
            c.IsItemCorruptionRelated(a), c.IsItemCorruptionResistant(d), c.IsItemConduit(d), c.CanViewItemPowers(a),
            c.DoesItemMatchTrackJump(a), c.DoesItemMatchTargetEnchantingSpell(a), c.DoesItemMatchBonusTreeReplacement(d))
        b.PickupContainerItem(0, 1)
        b.PickupContainerItem(0, 3)
        return J(first, c.IsItemCorrupted(a), c.IsItemCorrupted(ItemLocation:CreateFromBagAndSlot(0, 3)),
            c.GetItemStatDelta("item:91101:1", "item:91102:2").HASTE, select("#", c.GetItemStatDelta("item:91102:2", "item:91101:1")))
    end, FOREVER), "returned [true|true|true|true|true|true|true|true|true|true|true|false|true|-5|0]")
end)

test("item interactions: cursor drops need an existing unit and record the target once", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ target = { name = "Other" }, bags = { [0] = { slots = { 1111 } } } })
        C_Container.PickupContainerItem(0, 1)
        C_Item.DropItemOnUnit("focus")
        local held = CursorHasItem()
        DropItemOnUnit("target")
        C_Item.DropItemOnUnit("target")
        local used = ctx.state().used
        return J(held, CursorHasItem(), #used, used[1].id, used[1].unit)
    end, ERA), "returned [true|false|1|1111|target]")
end)

test("item interactions: item text pages stop at boundaries and close once", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("ITEM_TEXT_BEGIN", "ITEM_TEXT_READY", "ITEM_TEXT_CLOSED")
            ctx.state({ itemText = { title = "Book", creator = "Author", material = "Parchment", pages = { "A", "B" } } })
            local first = J(ItemTextGetItem(), ItemTextGetCreator(), ItemTextGetMaterial(), ItemTextGetPage(), ItemTextGetText(), ItemTextHasNextPage())
            ItemTextNextPage()
            ItemTextNextPage()
            local last = J(ItemTextGetPage(), ItemTextGetText(), ItemTextHasNextPage())
            ItemTextPrevPage()
            local back = ItemTextGetPage()
            CloseItemText()
            CloseItemText()
            ctx.advance(0)
            return J(first, last, back, ItemTextGetPage(), table.concat(got, ","))
        end, toc), "returned [Book|Author|Parchment|1|A|true|2|B|false|1|0|ITEM_TEXT_BEGIN,ITEM_TEXT_READY,ITEM_TEXT_READY,ITEM_TEXT_READY,ITEM_TEXT_CLOSED]")
    end
end)

test("sorting and loot: bag sort conserves copies and skips locked, held and excluded slots", function()
    T.eq(ok(9, function(ctx)
        local b = C_Container
        ctx.character({ bags = {
            [0] = { size = 4, slots = { [2] = { id = 8, count = 3, link = "held" }, [3] = { id = 7, locked = true }, [4] = { id = 5, count = 2, link = "first" } } },
            [1] = { size = 3, slots = { { id = 5, count = 4, link = "second" }, 2 } },
            [2] = { size = 2, slots = { [2] = 1 } }, [3] = { size = 2, bagType = 32, slots = { [2] = 4 } },
        } })
        b.SetBagSlotFlag(2, Enum.BagSlotFlags.DisableAutoSort, true)
        b.PickupContainerItem(0, 2)
        ctx.advance(0)
        local got = watch("BAG_UPDATE", "BAG_UPDATE_DELAYED")
        b.SortBags()
        b.SortBags()
        ctx.advance(0)
        local function row(id)
            local out = {}
            for slot = 1, b.GetContainerNumSlots(id) do
                local it = b.GetContainerItemInfo(id, slot)
                out[slot] = it and (it.itemID .. ":" .. it.stackCount) or "-"
            end
            return table.concat(out, ",")
        end
        local before = J(row(0), row(1), row(2), row(3), b.GetContainerItemLink(0, 4), b.GetContainerItemLink(1, 1), table.concat(got, ","))
        b.PickupContainerItem(1, 3)
        return J(before, b.GetContainerItemLink(1, 3), b.GetContainerItemID(0, 2))
    end, FOREVER), "returned [2:1,8:3,7:1,5:2|5:4,-,-|-,1:1|-,4:1|first|second|BAG_UPDATE|0,BAG_UPDATE|1,BAG_UPDATE_DELAYED|held|nil]")
end)

test("sorting and loot: bank types stay isolated and direction does not bypass disabled bags", function()
    T.eq(ok(9, function(ctx)
        local b = C_Container
        ctx.character({ bags = { [0] = { size = 2, slots = { 3 } }, [1] = { size = 2, slots = { 4 } },
            [6] = { size = 2, slots = { 9 } }, [15] = { size = 2, slots = { 7 } }, [16] = { size = 2, slots = { 1 } } } })
        b.SetSortBagsRightToLeft(true)
        b.SetBackpackAutosortDisabled(true)
        b.SortBags()
        b.SortBankBags()
        local get = b.GetContainerItemID
        local closed = J(get(0, 1), get(1, 2), get(6, 1))
        ctx.state({ bank = { open = true, [0] = { tabs = { { ID = 6 } } }, [2] = { tabs = { { ID = 15 }, { ID = 15 } } } } })
        b.SetBankAutosortDisabled(true)
        b.SortBankBags()
        local skipped = get(6, 1)
        b.SetBankAutosortDisabled(false)
        b.SortBankBags()
        local separate = J(get(6, 2), get(15, 1))
        b.SortAccountBankBags()
        return J(closed, skipped, separate, get(15, 1), get(15, 2), get(16, 1))
    end, FOREVER), "returned [3|4|9|9|9|7|nil|7|1]")
end)

test("sorting and loot: keyring rounds a sparse row differently from a full one and clamps capacity", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local keyring = Enum.BagIndex.Keyring
            local enabled = IsKeyRingEnabled or C_ActionBar.ShouldShowKeyring
            ctx.character({ bags = { [keyring] = { size = 10, slots = { [4] = 9 } } } })
            local sparse = J(GetKeyRingSize(), enabled())
            ctx.character({ bags = { [keyring] = { size = 10, slots = { 1, 2, 3, 4 } } } })
            local full = GetKeyRingSize()
            ctx.character({ bags = { [keyring] = { size = 10, slots = { [10] = 8 } } } })
            local capped = GetKeyRingSize()
            ctx.character({ bags = false })
            return J(sparse, full, capped, enabled())
        end, toc), "returned [4|true|8|10|false]")
    end
end)

test("sorting and loot: matching confirmation consumes exactly one slot or roll", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ loot = { { id = 2589, bindConfirm = true } }, lootRolls = { { item = 2592, timeLeft = 99, confirmReason = "bind" } } })
            local got = watch("LOOT_BIND_CONFIRM", "CONFIRM_LOOT_ROLL", "CANCEL_LOOT_ROLL")
            ConfirmLootSlot(1)
            LootSlot(1)
            RollOnLoot(1, 1)
            ConfirmLootRoll(1, 2)
            local before = J(LootSlotHasItem(1), GetLootRollTimeLeft(1))
            ConfirmLootSlot(1)
            ConfirmLootSlot(1)
            ConfirmLootRoll(1, 1)
            ConfirmLootRoll(1, 1)
            return J(before, LootSlotHasItem(1), C_Item.GetItemCount(2589), #GetActiveLootRollIDs(), table.concat(got, ","))
        end, toc), "returned [true|99|false|1|0|LOOT_BIND_CONFIRM|1,CONFIRM_LOOT_ROLL|1|1|bind,CANCEL_LOOT_ROLL|1]")
    end
end)

test("sorting and loot: master requests and encounter keys preserve distinct roll histories", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { legacyLoot = true }, loot = { { id = 2589, masterRoll = { rollID = 7, timeLeft = 90 } } } })
        ctx.state({ lootHistory = { encounters = {
            [99] = { { lootListKey = 2, itemHyperlink = "A", rollInfos = { { state = 3, roll = 90 }, { state = 0, roll = 20, isWinner = true } } } },
            [98] = { { lootListKey = 2, itemHyperlink = "B" } },
        } } })
        local h = C_LootHistory
        local got = watch("START_LOOT_ROLL")
        DoMasterLootRoll(1)
        DoMasterLootRoll(1)
        local drop = h.GetSortedInfoForDrop(99, 2)
        drop.rollInfos[1].roll = 1
        return J(C_Loot.IsLegacyLootModeEnabled(), #got, got[1], GetLootRollTimeLeft(7), LootSlotHasItem(1),
            h.GetSortedInfoForDrop(99, 2).rollInfos[1].roll, h.GetSortedInfoForDrop(98, 2).itemHyperlink, h.GetSortedInfoForDrop(98, 1) == nil)
    end, FOREVER), "returned [true|1|START_LOOT_ROLL|7|90|90|true|20|B|true]")
end)

test("sorting and loot: slash roll numeric strings obey bounds and use the configured result", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { randomRoll = 17 } })
            RandomRoll("1", "20")
            RandomRoll(20, 1)
            local r = ctx.character().player.lastRoll
            return J(r.min, r.max, r.result)
        end, toc), "returned [1|20|17]")
    end
end)

test("reverse bag sorting preserves order of equal IDs on repeat", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { size = 3, slots = { { id = 9, count = 3 }, { id = 9, count = 5 } } } } })
        local b = C_Container
        b.SetSortBagsRightToLeft(true)
        b.SortBags()
        local count = b.GetContainerItemInfo(0, 2).stackCount
        b.SortBags()
        return J(count, b.GetContainerItemInfo(0, 2).stackCount, b.GetContainerItemInfo(0, 3).stackCount)
    end, FOREVER), "returned [3|3|5]")
end)

test("collection state: Era hand capability, equipped weapons, shield and ranged display differ", function()
    T.eq(ok(9, function(ctx)
        local p = C_PaperDollInfo
        ctx.character({ player = { dualWield = true, rangedSlotShown = true }, equipment = {
            [16] = { id = 11, equipLoc = "INVTYPE_WEAPONMAINHAND" }, [17] = { id = 12, equipLoc = "INVTYPE_SHIELD" },
            [18] = { id = 13, equipLoc = "INVTYPE_RELIC" } } })
        local before = J(CanDualWield(), IsDualWielding(), p.OffhandHasShield(), p.IsRangedSlotShown(), IsRangedWeapon())
        ctx.character({ equipment = { [16] = { id = 11, equipLoc = "INVTYPE_WEAPON" }, [17] = { id = 14, equipLoc = "INVTYPE_WEAPONOFFHAND" },
            [18] = { id = 15, equipLoc = "INVTYPE_RANGEDRIGHT" } } })
        return J(before, IsDualWielding(), p.OffhandHasShield(), IsRangedWeapon())
    end, ERA), "returned [true|false|true|true|false|true|false|true]")
    T.eq(ok(9, function(ctx)
        ctx.character({ target = { name = "Scout", inspectItemLevel = 37 }, equipment = { [16] = { id = 11, equipLoc = "INVTYPE_WEAPON" },
            [17] = { id = 14, equipLoc = "INVTYPE_WEAPONOFFHAND" } } })
        local before = J(IsDualWielding(), C_PaperDollInfo.GetInspectItemLevel("target"))
        ctx.character({ target = false, equipment = false })
        return J(before, IsDualWielding(), C_PaperDollInfo.GetInspectItemLevel("target"))
    end, FOREVER), "returned [true|37|false|0]")
end)

test("collection state: appearance, source ownership and outfit lock are distinct", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local t, o = C_TransmogCollection, C_TransmogOutfitInfo
            ctx.state({ transmog = { sources = {
                [21] = { visualID = 5, itemID = 458, isCollected = true, name = "First" },
                [22] = { visualID = 5, itemID = 459, isCollected = false } },
                lockedOutfits = { [3] = true }, equippedOutfitID = 3 } })
            t.GetSourceInfo(21).name = "edited"
            local before = J(J(t.GetItemInfo(458)), J(t.GetItemInfo("item:459")), t.GetSourceInfo(21).name,
                t.PlayerHasTransmogItemModifiedAppearance(21), t.PlayerHasTransmogItemModifiedAppearance(22),
                o.IsLockedOutfit(4), o.IsEquippedGearOutfitLocked())
            ctx.state({ transmog = false })
            return J(before, select("#", t.GetSourceInfo(21)), o.IsEquippedGearOutfitLocked())
        end, toc), "returned [5|21|5|22|First|true|false|false|true|0|false]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("item changes census: " .. toc .. " socket preview, bound confirmation and commit", function()
        T.eq(ok(9, function(ctx)
            local s, b = C_ItemSocketInfo, C_Container
            ctx.character({ bags = { [0] = { slots = {
                { id = 80, name = "Helm", quality = 3, texture = 12, socketTypes = { "Red" }, gems = { { id = 81, name = "Old", link = "item:81" } } },
                { id = 82, name = "New", texture = 13, count = 2, link = "item:82", gemType = "Blue", bound = true } } } } })
            local before = J(b.SocketContainerItem(0, 1), s.GetNumSockets(), J(s.GetSocketItemInfo()), s.GetExistingSocketLink(1))
            b.PickupContainerItem(0, 2)
            s.ClickSocketButton(2)
            local held = CursorHasItem()
            s.ClickSocketButton(1)
            local preview = J(held, CursorHasItem(), J(s.GetNewSocketInfo(1)), s.HasBoundGemProposed(), s.GetNewSocketLink(1))
            s.AcceptSockets()
            local old = s.GetExistingSocketInfo(1)
            s.CompleteSocketing()
            s.CompleteSocketing()
            return J(before, preview, old, s.GetExistingSocketInfo(1), s.GetNewSocketLink(1) == nil,
                C_Item.GetItemGemID(b.GetContainerItemLink(0, 1), 1), b.GetContainerItemInfo(0, 2).stackCount)
        end, toc), "returned [true|1|Helm|12|3|item:81|true|false|New|13|false|true|item:82|Old|New|true|82|1]")
    end)

    test("item changes census: " .. toc .. " closing cancels a proposal without consuming inventory", function()
        T.eq(ok(9, function(ctx)
            local s, b = C_ItemSocketInfo, C_Container
            ctx.character({ equipment = { [5] = { id = 80, socketTypes = { "Red" }, refundable = true, boundTradeable = true } },
                bags = { [0] = { slots = { { id = 82, gemType = "Red" } } } } })
            SocketInventoryItem(5)
            b.PickupContainerItem(0, 1)
            s.ClickSocketButton(1)
            local before = J(s.GetSocketItemRefundable(), s.GetSocketItemBoundTradeable(), s.GetNewSocketLink(1) ~= nil)
            s.CloseSocketInfo()
            SocketInventoryItem(5)
            s.AcceptSockets()
            return J(before, s.GetNewSocketLink(1) == nil, s.GetExistingSocketLink(1) == nil, b.GetContainerItemID(0, 1))
        end, toc), "returned [true|true|true|true|true|82]")
    end)

    test("item changes census: " .. toc .. " upgrade costs accumulate and stale selections expire", function()
        T.eq(ok(9, function(ctx)
            local u = C_ItemUpgrade
            ctx.character({ money = 8, bags = { [0] = { slots = { { id = 97, name = "Ring", link = "item:97", itemLevel = 10,
                upgrade = { currUpgrade = 1, maxUpgrade = 3, upgradeLevelInfos = {
                    { upgradeLevel = 1, effects = { "A" } }, { upgradeLevel = 2, moneyCost = 3, itemLevelIncrement = 2, effects = { "B" } },
                    { upgradeLevel = 3, moneyCost = 6, itemLevelIncrement = 5, effects = { "C" } } } } } } } } })
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            C_Container.PickupContainerItem(0, 1)
            u.SetItemUpgradeFromCursorItem()
            local before = J(CursorHasItem(), u.CanUpgradeItem(loc), u.GetItemHyperlink(), u.GetNumItemUpgradeEffects(), J(u.GetItemUpgradeEffect(1, 2)))
            u.GetItemUpgradeItemInfo().upgradeLevelInfos[2].moneyCost = 1
            u.UpgradeItem(2)
            local unchanged = GetMoney()
            u.UpgradeItem(1)
            local info = u.GetItemUpgradeItemInfo()
            local after = J(GetMoney(), info.currUpgrade, info.upgradeLevelInfos[2].itemLevelIncrement)
            ctx.character({ bags = { [0] = { slots = { 97 } } } })
            return J(before, unchanged, after, select("#", u.GetItemUpgradeItemInfo()))
        end, toc), "returned [false|true|item:97|1|A|C|8|5|2|3|0]")
    end)
end

test("item changes census: Era socket globals use the same selection", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [1] = { id = 1, socketTypes = { "Red" } } } })
        SocketInventoryItem(1)
        local before = J(GetNumSockets(), GetSocketTypes(1), HasBoundGemProposed())
        CloseSocketInfo()
        return J(before, C_ItemSocketInfo.GetNumSockets())
    end, ERA), "returned [1|Red|false|0]")
end)

test("item changes census: Forever location selection, PvP levels and watermarks", function()
    T.eq(ok(9, function(ctx)
        local u = C_ItemUpgrade
        ctx.state({ itemUpgrade = { watermarks = { [3] = { character = 22, account = 29 } } } })
        ctx.character({ equipment = { [1] = { id = 17, bound = true, itemLevel = 15, upgrade = { highWatermarkSlot = 3,
            upgradeLevelInfos = { { pvpItemLevel = 18 }, { pvpItemLevel = 24, itemLevelIncrement = 4 } } } } } })
        u.SetItemUpgradeFromLocation(ItemLocation:CreateFromEquipmentSlot(1))
        local before = J(u.IsItemBound(), J(u.GetItemUpgradeCurrentLevel()), J(u.GetItemUpgradePvpItemLevelDeltaValues(1)),
            u.GetHighWatermarkSlotForItem(17), J(u.GetHighWatermarkForItem("item:17")), J(u.GetHighWatermarkForSlot(3)))
        u.ClearItemUpgrade()
        return J(before, select("#", u.GetItemHyperlink()))
    end, FOREVER), "returned [true|15|false|18|24|3|22|29|22|29|0]")
end)

test("collection state: socket indexes belong to the selected item and close is idempotent", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local s = C_ItemSocketInfo
            ctx.character({ equipment = { [5] = { id = 91, socketTypes = { "Red", "Blue" } } } })
            local events = watch("SOCKET_INFO_UPDATE", "SOCKET_INFO_CLOSE")
            SocketInventoryItem(5)
            local before = J(s.GetSocketTypes(1), s.GetSocketTypes(2), s.GetSocketTypes(3) == nil)
            s.CloseSocketInfo()
            s.CloseSocketInfo()
            ctx.advance(0)
            local closed = J(s.GetSocketTypes(1) == nil, table.concat(events, ","))
            SocketInventoryItem(5)
            ctx.character({ equipment = { [5] = { id = 91, socketTypes = { "Yellow" } } } })
            return J(before, closed, s.GetSocketTypes(1) == nil)
        end, toc), "returned [Red|Blue|true|true|SOCKET_INFO_UPDATE,SOCKET_INFO_CLOSE|true]")
    end
end)

test("collection state: reforge uses the live cursor location without consuming it", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 90, name = "Belt", quality = 3,
            reforge = { index = 8, soulbound = "Bound", cost = 250 } } } } } })
        C_Container.PickupContainerItem(0, 1)
        C_Reforge.SetReforgeFromCursorItem()
        local info = J(C_Reforge.GetReforgeItemInfo())
        C_Reforge.CloseReforge()
        return J(info, CursorHasItem(), C_Container.GetContainerItemID(0, 1), select("#", C_Reforge.GetReforgeItemInfo()))
    end, ERA), "returned [8|90|Belt|3|Bound|250|false|90|0]")
end)

test("collection state: scrap slots are zero based and never consume or duplicate inventory", function()
    T.eq(ok(9, function(ctx)
        local s, b = C_ScrappingMachineUI, C_Container
        ctx.character({ bags = { [0] = { slots = { { id = 90, scrappable = true }, { id = 91, scrappable = true } } } } })
        local events = watch("SCRAPPING_MACHINE_ITEM_ADDED", "SCRAPPING_MACHINE_ITEM_REMOVED")
        b.PickupContainerItem(0, 1)
        s.DropPendingScrapItemFromCursor(9)
        local held = CursorHasItem()
        s.DropPendingScrapItemFromCursor(0)
        local loc = s.GetCurrentPendingScrapItemLocationByIndex(0)
        local before = J(held, CursorHasItem(), s.HasScrappableItems(), J(loc:GetBagAndSlot()), C_Item.GetItemID(loc))
        s.RemoveAllScrapItems()
        s.RemoveAllScrapItems()
        ctx.advance(0)
        local cleared = J(b.GetContainerItemID(0, 1), s.HasScrappableItems(), table.concat(events, ","))
        b.PickupContainerItem(0, 2)
        s.DropPendingScrapItemFromCursor(8)
        ctx.character({ bags = { [0] = { slots = { [2] = 91 } } } })
        return J(before, cleared, s.GetCurrentPendingScrapItemLocationByIndex(8) == nil)
    end, FOREVER), "returned [true|false|true|0|1|90|90|false|SCRAPPING_MACHINE_ITEM_ADDED|0,SCRAPPING_MACHINE_ITEM_REMOVED|0|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("account collections: " .. toc .. " toy filters preserve progress, direct lookup and ownership", function()
        T.eq(ok(9, function(ctx)
            local t = C_ToyBox
            ctx.character({ player = { toys = { [1] = true, [2] = true } } })
            ctx.state({ toyBox = {
                [1] = { name = "Boat", source = 1, expansion = 0, usable = false },
                [2] = { name = "Kite", source = 2, expansion = 1, link = "item:2" },
                [3] = { name = "Paper Kite", source = 1, expansion = 1 },
                [4] = { name = "Secret", source = 1, expansion = 1, hideUntilLearned = true },
            } })
            local a = J(t.GetNumToys(), t.GetNumTotalDisplayedToys(), t.GetNumLearnedDisplayedToys(), t.GetNumFilteredToys())
            t.SetFilterString("KITE")
            t.SetAllSourceTypeFilters(false)
            t.SetSourceTypeFilter(1, true)
            local b = J(t.GetNumFilteredToys(), t.GetToyFromIndex(1), t.GetToyLink(2), t.GetToyInfo(2), t.GetNumLearnedDisplayedToys())
            t.SetAllSourceTypeFilters(true)
            t.SetFilterString("")
            t.SetUncollectedShown(false)
            t.SetUnusableShown(false)
            local c = J(t.GetToyFromIndex(1), t.GetNumFilteredToys(), t.GetUncollectedShown(), t.GetUnusableShown())
            t.SetAllExpansionTypeFilters(false)
            t.SetExpansionTypeFilter(1, true)
            t.SetUnusableShown(true)
            t.ForceToyRefilter()
            local d = J(t.GetToyFromIndex(1), t.IsExpansionTypeFilterChecked(2), t.IsSourceTypeFilterChecked(1))
            t.SetCollectedShown(false)
            return J(a, b, c, d, t.GetNumFilteredToys(), t.GetNumTotalDisplayedToys(), t.GetCollectedShown())
        end, toc), "returned [4|3|2|3|1|3|item:2|2|2|2|1|false|false|1|false|true|0|3|false]")
    end)

    test("account collections: " .. toc .. " favorites and fanfare update the same toy and reset with a new snapshot", function()
        T.eq(ok(9, function(ctx)
            local t, ti = C_ToyBox, C_ToyBoxInfo
            ctx.character({ player = { toys = { [11] = true } } })
            ctx.state({ toyBox = { [10] = { name = "Other" }, [11] = { name = "Top", hasFanfare = true } } })
            ctx.advance(0)
            local events = watch("TOYS_UPDATED")
            t.SetIsFavorite(10, true); t.SetIsFavorite(11, true); t.SetIsFavorite(11, true)
            local a = J(t.HasFavorites(), t.GetIsFavorite(10), t.GetIsFavorite(11), ti.NeedsFanfare(11))
            ti.ClearFanfare(11)
            ctx.advance(0)
            local b = J(select(4, t.GetToyInfo(11)), ti.NeedsFanfare(11), #events)
            ctx.state({ toyBox = false })
            return J(a, b, t.HasFavorites(), t.GetNumToys(), t.GetToyFromIndex(1) == nil)
        end, toc), "returned [true|false|true|true|true|false|2|false|0|true]")
    end)

    test("account collections: " .. toc .. " heirlooms retain boolean ownership, class filters and hidden rows", function()
        T.eq(ok(9, function(ctx)
            local h = C_Heirloom
            ctx.state({ account = { heirlooms = { [10] = true, [12] = true }, heirloomCatalog = {
                [10] = { name = "Helm", equipLoc = "INVTYPE_HEAD", texture = 9, source = 1, classID = 1, specID = 5, link = "item:10" },
                [11] = { name = "Robe", source = 2, classID = 5 }, [13] = { name = "Ring", hideUntilLearned = true } } } })
            local ids = h.GetHeirloomItemIDs()
            ids[1] = 1
            local a = J(h.GetNumKnownHeirlooms(), h.GetNumHeirlooms(), h.GetNumDisplayedHeirlooms(), h.GetHeirloomItemIDs()[1],
                h.PlayerHasHeirloom(12), h.IsItemHeirloom(11), h.PlayerHasHeirloom(11))
            h.SetClassAndSpecFilters(5, 0)
            h.SetCollectedHeirloomFilter(false)
            local b = J(h.GetHeirloomItemIDFromDisplayedIndex(1), h.GetClassAndSpecFilters())
            h.SetHeirloomSourceFilter(2, false)
            local c = J(h.GetNumDisplayedHeirlooms(), h.GetHeirloomSourceFilter(2))
            h.SetClassAndSpecFilters(0, 0)
            h.SetCollectedHeirloomFilter(true); h.SetUncollectedHeirloomFilter(false)
            h.SetSearch("HELM")
            return J(a, b, c, h.GetNumDisplayedHeirlooms(), h.GetHeirloomLink(10), h.GetHeirloomInfo(10))
        end, toc), "returned [2|4|3|10|true|true|false|11|5|0|0|false|1|item:10|Helm|INVTYPE_HEAD|false|9|0|1|false|nil|nil|nil]")
    end)

    test("account collections: " .. toc .. " upgrades consume one pending choice and creation requires bag space", function()
        T.eq(ok(9, function(ctx)
            local h = C_Heirloom
            ctx.character({ bags = { [0] = { size = 1 } } })
            ctx.state({ account = { heirlooms = { [11] = true }, pendingHeirloomUpgrade = { [11] = true },
                heirloomCatalog = { [10] = { name = "Other", maxUpgradeLevel = 1 },
                    [11] = { name = "Helm", upgradeLevel = 1, maxUpgradeLevel = 3, upgrades = { [2] = { maxLevel = 60, link = "item:11:2" } } } } } })
            local events = watch("HEIRLOOMS_UPDATED")
            h.UpgradeHeirloom(10); h.CreateHeirloom(10)
            local a = J(h.IsPendingHeirloomUpgrade(), h.CanHeirloomUpgradeFromPending(11), h.CanHeirloomUpgradeFromPending(10),
                C_Container.GetContainerItemID(0, 1) == nil)
            h.UpgradeHeirloom(11); h.UpgradeHeirloom(11)
            h.CreateHeirloom(11); h.CreateHeirloom(11)
            ctx.advance(0)
            return J(a, h.IsPendingHeirloomUpgrade(), select(5, h.GetHeirloomInfo(11)), select(10, h.GetHeirloomInfo(11)),
                h.GetHeirloomMaxUpgradeLevel(11), C_Container.GetContainerItemID(0, 1), C_Container.GetContainerItemLink(0, 1), #events)
        end, toc), "returned [true|true|false|true|false|2|60|3|11|item:11:2|1]")
    end)
end

test("account collections: indexed scans refresh after favorite changes and a new owner", function()
    T.eq(ok(9, function(ctx)
        local t = C_ToyBox
        ctx.character({ player = { toys = { [12] = true } } })
        ctx.state({ toyBox = { [11] = { name = "One" }, [12] = { name = "Two", hideUntilLearned = true } } })
        local a = t.GetToyFromIndex(1)
        t.SetIsFavorite(12, true)
        local b = t.GetToyFromIndex(1)
        ctx.character({ player = { toys = { [11] = true } } })
        return J(a, b, t.GetToyFromIndex(1), t.GetNumFilteredToys())
    end, FOREVER), "returned [11|12|11|1]")
end)

test("account collections: Forever filter resets restore all sources and leave search independent", function()
    T.eq(ok(9, function(ctx)
        local h, hi, t, ti = C_Heirloom, C_HeirloomInfo, C_ToyBox, C_ToyBoxInfo
        ctx.character({ player = { toys = { [4] = true } } })
        ctx.state({ toyBox = { [4] = { name = "Tree" } }, account = { heirlooms = { [3] = true } } })
        h.SetSearch("absent")
        hi.SetAllCollectionFilters(false); hi.SetAllSourceFilters(false)
        t.SetAllSourceTypeFilters(false)
        local a = J(hi.HeirloomsAvailable(), hi.AreAllCollectionFiltersChecked(), hi.AreAllSourceFiltersChecked(),
            hi.IsUsingDefaultFilters(), ti.HasAnyToy(), ti.IsUsingDefaultFilters(), ti.IsToySourceValid(0))
        hi.SetDefaultFilters(); ti.SetDefaultFilters()
        return J(a, h.GetCollectedHeirloomFilter(), h.GetUncollectedHeirloomFilter(), hi.IsHeirloomSourceValid(1),
            hi.IsUsingDefaultFilters(), h.GetNumDisplayedHeirlooms(), ti.IsUsingDefaultFilters(), t.GetNumFilteredToys())
    end, FOREVER), "returned [true|false|false|false|true|false|false|true|true|true|true|0|true|1]")
end)

test("collection state: toys require ownership and store availability requires products", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { toys = { [10] = true, [11] = true } } })
        ctx.state({ toyBox = { [10] = { name = "Kite" }, [11] = { name = "Boat", usable = false }, [12] = { name = "Hat" } },
            flags = { store = true, storeProducts = { 81 } } })
        C_ToyBox.PickupToyBoxItem(12)
        local before = J(GetCursorInfo() == nil, C_ToyBox.IsToyUsable(10), C_ToyBox.IsToyUsable(11), C_ToyBox.IsToyUsable(12), C_StorePublic.HasPurchaseableProducts())
        C_ToyBox.PickupToyBoxItem(10)
        ctx.state({ flags = { store = true, storeProducts = {} } })
        return J(before, J(GetCursorInfo()), C_StorePublic.HasPurchaseableProducts())
    end, ERA), "returned [true|true|false|false|true|toy|10|false]")
end)

test("collection state: token update publishes a price with a result and keeps failure distinct", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local w, f, got = C_WowTokenPublic, CreateFrame("Frame"), {}
            f:RegisterEvent("TOKEN_MARKET_PRICE_UPDATED")
            f:SetScript("OnEvent", function(_, _, code) got[#got + 1] = J(code, w.GetCurrentMarketPrice()) end)
            ctx.state({ tokenMarket = { price = 100, result = 1 } })
            w.UpdateMarketPrice()
            ctx.advance(0)
            ctx.state({ tokenMarket = { result = 4 } })
            w.UpdateMarketPrice()
            ctx.advance(0)
            return table.concat(got, ",")
        end, toc), "returned [1|100,4|nil]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    local client = toc == ERA and "Era" or "Forever"
    test("display queries: " .. client .. " view movement and input are independent", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ input = { zoom = 9, composing = true, draggingThumb = "CTScaleSlider" } })
            local slider = CreateFrame("Slider", "CTScaleSlider")
            local box = CreateFrame("EditBox")
            box:SetFocus()
            MoveViewLeftStart(0.25)
            local left = ctx.character().input.viewLeft
            MoveViewRightStart(0.75)
            MoveViewLeftStop()
            local mid = ctx.character().input
            MoveViewRightStop()
            return J(left, mid.viewRight, mid.viewLeft, ctx.character().input.viewRight,
                GetCameraZoom(), box:IsInIMECompositionMode(), slider:IsDraggingThumb())
        end, toc), "returned [0.25|0.75|nil|nil|9|true|true]")
    end)
    test("display queries: " .. client .. " scale and graphics restart reflect display state", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ screen = { width = 2048, height = 1024, uiScale = 0.75 } })
            SetupFullscreenScale()
            RestartGx()
            RestartGx()
            local screen = ctx.character().screen
            local before = J(UIParent:GetScale(), screen.gxRestarts, screen.gx.width, screen.gx.height)
            ctx.character({ screen = { width = 1920, height = 1080, uiScale = 0.9 } })
            SetupFullscreenScale()
            return J(before, UIParent:GetScale(), ctx.character().screen.gx)
        end, toc), "returned [0.75|2|2048|1024|0.9|nil]")
    end)
    test("display queries: " .. client .. " client error identifiers and optional sounds", function()
        T.eq(ok(9, function(ctx)
            local id = LE_GAME_ERR_NOT_ENOUGH_MONEY
            local before = GetGameMessageInfo(id)
            ctx.character({ channels = { gameMessages = { [id] = { soundKitID = 28, voiceID = 32 } } } })
            local name, sound, voice = GetGameMessageInfo(id)
            return J(before, name, sound, voice, select("#", GetGameMessageInfo(9999999)))
        end, toc), "returned [ERR_NOT_ENOUGH_MONEY|ERR_NOT_ENOUGH_MONEY|28|32|0]")
    end)
    test("display queries: " .. client .. " coin icon tiers use copper thresholds", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ currencies = { coinIcons = { [0] = 11, [100] = 22, [10000] = 33 } } })
            local coin = C_CurrencyInfo.GetCoinIcon
            local before = J(coin(0), coin(99), coin(100), coin(9999), coin(10000))
            ctx.character({ currencies = { coinIcons = { [1] = 44 } } })
            return J(before, coin(15), GetCoinIcon and GetCoinIcon(15))
        end, toc), "returned [11|11|22|22|33|44|" .. (toc == ERA and "44" or "nil") .. "]")
    end)
end

test("display queries: Forever paper doll color follows equipped item level", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ stats = { itemLevelColors = { [0] = { 1, 1, 1 }, [10] = { 0.25, 0.5, 0.75 } } } })
        local before = J(GetItemLevelColor())
        ctx.character({ equipment = { [1] = { id = 501, itemLevel = 160 } } })
        return J(before, GetItemLevelColor())
    end, FOREVER), "returned [1|1|1|0.25|0.5|0.75]")
end)

test("combat log census: deprecated text alias and floating chat frame identity", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            CombatTextSetActiveUnit("vehicle")
            local other = CreateFrame("Frame")
            return J(C_CombatText.GetActiveUnit(), IsCombatLog(other))
        end, toc), "returned [vehicle|false]")
    end
end)

test("combat log census: shared controls, aliases and synchronous events", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_CombatLog
            ctx.state({ combatLog = { entries = { { 1, "SWING_DAMAGE" } } } })
            local events = watch("COMBAT_LOG_MESSAGE_LIMIT_CHANGED", "COMBAT_LOG_ENTRIES_CLEARED")
            local initial = J(c.GetMessageLimit(), c.AreFilteredEventsEnabled(), c.IsCombatLogRestricted())
            c.SetMessageLimit(12)
            c.SetMessageLimit(12)
            CombatLogSetRetentionTime(25)
            c.SetFilteredEventsEnabled(true)
            CombatLogClearEntries()
            return J(initial, c.GetMessageLimit(), CombatLogGetRetentionTime(), c.GetEntryRetentionTime(),
                c.AreFilteredEventsEnabled(), #ctx.state().combatLog.entries, #events, events[1], events[2])
        end, toc), "returned [300|false|false|12|25|25|true|0|2|COMBAT_LOG_MESSAGE_LIMIT_CHANGED|12|COMBAT_LOG_ENTRIES_CLEARED]")
    end
end)

test("combat log census: Era seeks through source masks and destination GUIDs", function()
    T.eq(ok(9, function(ctx)
        local c = C_CombatLog
        ctx.state({ combatLog = { entries = {
            { 1, "SPELL_DAMAGE", false, "A", "Mage", 17 },
            { 2, "SPELL_HEAL", false, "B", "Priest", 2, 0, "C" },
            { 3, "SPELL_DAMAGE", false, "B", "Priest", 2 },
        } } })
        CombatLogResetFilter()
        CombatLogAddFilter("SPELL_DAMAGE,SWING_DAMAGE", 17, nil)
        c.AddEventFilter("SPELL_HEAL", nil, "C")
        local raw = J(CombatLogGetNumEntries(), c.GetEntryCount(true), c.SeekToNewestEntry(true), CombatLogShowCurrentEntry())
        local first = J(c.SeekToNewestEntry(), CombatLogGetCurrentEntry())
        local nextEntry = J(c.SeekToPreviousEntry(), c.ShouldShowCurrentEntry(), c.GetCurrentEntryInfo())
        return J(raw, first, nextEntry, c.SeekToPreviousEntry(), select("#", c.GetCurrentEntryInfo()))
    end, ERA), "returned [2|3|true|false|true|2|SPELL_HEAL|false|B|Priest|2|0|C|true|true|1|SPELL_DAMAGE|false|A|Mage|17|false|0]")
end)

test("combat log census: Era injected entries retain nil slots and expire by arrival", function()
    T.eq(ok(9, function(ctx)
        local c = C_CombatLog
        c.SetEntryRetentionTime(3)
        ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", 401, "A", false, nil, "Caster", nil)
        ctx.advance(2)
        ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", 402, "B")
        local both = J(c.GetEntryCount(true), c.SeekToNewestEntry(true), c.SeekToPreviousEntry(true),
            select("#", CombatLogGetCurrentEntry()), c.GetCurrentEntryInfo())
        ctx.advance(2)
        return J(both, c.GetEntryCount(true), c.ShouldShowCurrentEntry(), c.SeekToNewestEntry(true), c.GetCurrentEntryInfo())
    end, ERA), "returned [2|true|true|6|401|A|false|nil|Caster|nil|1|false|true|402|B]")
end)

test("combat log census: restricted history stays unavailable even with ignoreFilter", function()
    T.eq(ok(9, function(ctx)
        local c = C_CombatLog
        ctx.state({ combatLog = { restricted = true, entries = { { 1, "A" } } } })
        return J(c.IsCombatLogRestricted(), c.GetEntryCount(true), c.SeekToNewestEntry(true), c.ShouldShowCurrentEntry(),
            select("#", c.GetCurrentEntryInfo()))
    end, ERA), "returned [true|0|false|false|0]")
end)

test("combat log census: Forever settings are snapshots and refilter respects the display limit", function()
    T.eq(ok(9, function(ctx)
        local c = C_CombatLog
        ctx.state({ combatLog = { entries = { { 1, "A" }, { 2, "B" }, { 3, "A" } } } })
        local conf = { filters = { { eventList = { A = true, B = false } } } }
        c.ApplyFilterSettings(conf)
        conf.filters[1].eventList.A = false
        c.SetMessageLimit(1)
        c.RefilterEntries()
        local shown = ctx.state().combatLog.visible
        local snapshot = J(#shown, shown[1][1], #ctx.state().combatLog.entries)
        c.ClearEntries()
        return J(snapshot, #ctx.state().combatLog.visible, c.GetEntryCount == nil)
    end, FOREVER), "returned [1|3|3|0|true]")
end)

test("display queries: Era combat log hides auras and links player deaths", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ encounters = { recaps = { [42] = { link = "recap42" } } } })
        local settings = { fullText = true, hideBuffs = true }
        local function line(event, ...)
            return CombatLog_OnEvent({ settings = settings }, 3, event, false, nil, nil, 0, 0, UnitGUID("player"), "Owner", 0, 0, ...)
        end
        local hidden = select("#", line("SPELL_AURA_APPLIED", 15, "Shield", 1, "BUFF"))
        settings.hideBuffs = false
        local text = line("SPELL_AURA_APPLIED", 15, "Shield", 1, "BUFF")
        return J(hidden, text, line("UNIT_DIED", 42))
    end, ERA), "returned [0|Owner gains Shield.|recap42|0.7|0.7|0.7]")
end)

test("help gaps: Forever tooltip changes primary data with spell, unit and reset", function()
    T.finally(H.snapshot())
    H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
    local u, t = TooltipUtil, GameTooltip
    H.stub(C_Spell, "GetSpellName", function(id) if id == 133 then return "Fireball" end end)
    t:SetOwner(UIParent, "ANCHOR_NONE")
    t:SetSpellByID(133)
    T.same({u.GetDisplayedSpell(t)}, {"Fireball", 133})
    t:SetUnit("player")
    T.same({u.GetDisplayedUnit(t)}, {UnitName("player"), "player", UnitGUID("player")})
    T.eq(select("#", u.GetDisplayedSpell(t)), 0)
    t:ClearLines()
    T.eq(t:GetPrimaryTooltipData(), nil)
end)

test("help gaps: Forever tooltip reads primary item, filters getter lines and respects suppression", function()
    T.finally(H.snapshot())
    H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir("forever") })
    local u, t = TooltipUtil, GameTooltip
    t:SetOwner(UIParent, "ANCHOR_NONE")
    t:SetHyperlink("item:6948")
    local name, link, id = u.GetDisplayedItem(t)
    T.eq(name, "Hearthstone")
    T.eq(id, 6948)
    T.eq(link, t:GetPrimaryTooltipData().hyperlink)
    T.eq(select("#", u.GetDisplayedSpell(t)), 0)
    local a, b = {type=1}, {type=3}
    T.same(u.FindLinesFromData({3,1}, {lines={a,{type=2},b}}), {a,b})
    H.stub(C_TooltipInfo, "GetHyperlink", function(arg) assert(arg == link) return {lines={a,b}} end)
    T.same(u.FindLinesFromGetter({3}, "GetHyperlink", link), {b})
    SetCVar("alwaysCompareItems", "1")
    T.ok(u.ShouldDoItemComparison(t))
    t.suppressAutomaticCompareItem = true
    T.eq(u.ShouldDoItemComparison(t), false)
end)

for _, client in ipairs({"era", "forever"}) do
    local function moneyClient()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        st.onUIFailure = function(path) error("client callback failed: "..path) end
    end

    test("money controls: " .. client .. " amounts count changed fields and keep hidden denominations", function()
        moneyClient()
        local m = CreateFrame("Frame", "CTMoney", UIParent, "MoneyInputFrameTemplate")
        T.eq(MoneyInputFrame_GetCopper(m), 0)
        MoneyInputFrame_SetCopper(m, 12345)
        T.eq(J(m.gold:GetText(), m.silver:GetText(), m.copper:GetText(), m.expectChanges), "1|23|45|3")
        MoneyInputFrame_SetCopper(m, 12345)
        T.eq(m.expectChanges, 0)
        MoneyInputFrame_SetCopper(m, 12346)
        T.eq(m.expectChanges, 1)
        MoneyInputFrame_SetGoldOnly(m, true)
        MoneyInputFrame_SetCopper(m, 30000)
        T.ok(not m.copper:IsShown() and not m.silver:IsShown())
        T.eq(MoneyInputFrame_GetCopper(m), 32346)
        MoneyInputFrame_SetGoldOnly(m, false)
        T.eq(m.goldOnly, nil)
        MoneyInputFrame_ResetMoney(m)
        T.eq(MoneyInputFrame_GetCopper(m), 0)
        T.eq(m.gold:GetText(), "")
        local alt = CreateFrame("EditBox", nil, m)
        alt:SetText("7")
        m.gold = alt
        T.eq(MoneyInputFrame_GetCopper(m), client == "era" and 0 or 70000)
    end)

    test("money controls: " .. client .. " focus links can be replaced and cleared", function()
        moneyClient()
        local m = CreateFrame("Frame", "CTMoney", UIParent, "MoneyInputFrameTemplate")
        local a, b = CreateFrame("EditBox"), CreateFrame("EditBox")
        MoneyInputFrame_SetPreviousFocus(m, a)
        MoneyInputFrame_SetNextFocus(m, b)
        T.ok(m.previousFocus == a and m.nextFocus == b)
        if client == "forever" then
            local shift = true
            H.stub(_G, "IsShiftKeyDown", function() return shift end)
            MoneyFrameEditBoxGold_OnTabPressed(m.gold)
            T.ok(a:HasFocus())
            MoneyFrameEditBoxGold_OnEnterPressed(m.gold)
            T.ok(m.silver:HasFocus())
            MoneyFrameEditBoxSilver_OnTabPressed(m.silver)
            T.ok(m.gold:HasFocus())
            shift = false
            MoneyFrameEditBoxSilver_OnTabPressed(m.silver)
            T.ok(m.copper:HasFocus())
            MoneyInputFrame_SetNextFocus(m, nil)
            MoneyFrameEditBoxCopper_OnTabPressed(m.copper)
            T.ok(not m.copper:HasFocus())
            MoneyInputFrame_SetNextFocus(m, b)
            MoneyFrameEditBoxCopper_OnEnterPressed(m.copper)
            T.ok(b:HasFocus())
            MoneyInputFrame_SetCopperShown(m, false)
            MoneyFrameEditBoxSilver_OnEnterPressed(m.silver)
            T.ok(m.gold:HasFocus())
            T.eq(m:GetWidth(), 126)
        end
        MoneyInputFrame_SetNextFocus(m, a)
        MoneyInputFrame_SetPreviousFocus(m, nil)
        T.ok(m.previousFocus == nil and m.nextFocus == a)
        MoneyInputFrame_SetEnabled(m, false)
        T.ok(not m.gold:IsEnabled() and not m.silver:IsEnabled() and not m.copper:IsEnabled())
        MoneyInputFrame_ClearFocus(m)
        T.ok(not m.gold:HasFocus())
    end)

    test("money controls: " .. client .. " refresh skips nil, accepts zero and reports missing type", function()
        moneyClient()
        local m = CreateFrame("Frame", "CTMoneyDisplay", UIParent, "MoneyFrameTemplate")
        local amount, called = 10007, 0
        m.info = {UpdateFunc=function(f) assert(f == m); called = called + 1; return amount end}
        MoneyFrame_UpdateMoney(m)
        T.eq(m.staticMoney, 10007)
        amount = nil
        MoneyFrame_UpdateMoney(m)
        T.eq(m.staticMoney, 10007)
        amount = 0
        MoneyFrame_UpdateMoney(m)
        T.eq(m.staticMoney, 0)
        T.eq(called, 3)
        m.info = nil
        BasicMessageDialog:Hide()
        MoneyFrame_UpdateMoney(m)
        T.ok(BasicMessageDialog:IsShown())
        T.eq(BasicMessageDialog.Text:GetText(), "Error moneyType not set")
    end)
end

for _, client in ipairs({ERA, FOREVER}) do
    local era = client == ERA
    local title = "party invite gaps: "..(era and "era " or "forever ")
    test(title.."raid conversion defers invite until the popup is accepted", function()
        T.eq(ok(9, function(ctx)
            ctx.character({group={player={leader=true},members={{name="A"},{name="B"},{name="C"},{name="D"}}}})
            local sent
            if InviteToGroup then
                C_PartyInfo.InviteUnit = function(name) sent = name end
                InviteToGroup("Pat")
            else
                C_PartyInfo.ConfirmInviteUnit = function(name) sent = name end
                OnInviteToPartyConfirmation("Pat", true, false)
            end
            local before = sent
            StaticPopup_FindVisible("CONVERT_TO_RAID"):GetButton1():Click()
            local converted = IsInRaid()
            StaticPopup_Show("LFG_LIST_AUTO_ACCEPT_CONVERT_TO_RAID"):GetButton1():Click()
            return J(before, sent, converted, IsInRaid())
        end, client), era and "returned [nil|Pat|true|true]" or "returned [nil|Pat|false|true]")
    end)
    test(title.."cancel retains the group, accepting on another map leaves without teleport", function()
        T.eq(ok(9, function(ctx)
            ctx.character({group={lfg=true,members={{name="A"}}}, instance={instanceID=101,lfgDungeonID=19},
                lfg={dungeons={[19]={name="Training",mapID=100,subtypeID=8}},queue={id=19,category=LE_LFG_CATEGORY_BATTLEFIELD}}})
            ConfirmOrLeaveParty()
            local popup = StaticPopup_FindVisible("CONFIRM_LEAVE_INSTANCE_PARTY")
            local text = popup:GetText() == CONFIRM_LEAVE_INSTANCE_PARTY
            popup:GetButton2():Click()
            local retained = IsInGroup()
            ConfirmOrLeaveParty()
            StaticPopup_FindVisible("CONFIRM_LEAVE_INSTANCE_PARTY"):GetButton1():Click()
            return J(text, retained, IsInGroup())
        end, client), "returned [true|true|false]")
    end)
    test(title.."LFG preferences distinguish active, completed and unrelated instances", function()
        T.eq(ok(9, function(ctx)
            local spec = {dungeons={[11]={name="Vault", mapID=40, subtypeID=7}, [22]={name="Elsewhere"}},
                queue={category=LE_LFG_CATEGORY_BATTLEFIELD, id=11, mode="lfgparty"}, completion={id=22}}
            ctx.character({lfg=spec, instance={instanceID=40, lfgDungeonID=11}})
            local solo = J(GetPartyLFGID(), LFD_IsEmpowered(), IsInLFDBattlefield())
            ctx.character({group={lfg=true, members={{name="Lee"}}}})
            local live = J(GetPartyLFGID(), IsLFGComplete(), IsLFGModeActive(LE_LFG_CATEGORY_BATTLEFIELD),
                IsInLFDBattlefield(), WillAcceptInviteRemoveQueues())
            local seen, teleported
            StaticPopup_Show = function(key, text) seen = key == "CONFIRM_LEAVE_INSTANCE_PARTY" and text == CONFIRM_LEAVE_INSTANCE_PARTY end
            LFGTeleport = function(out) teleported = out end
            ConfirmOrLeaveParty()
            spec.completion = {id=11}
            ctx.character({lfg=spec})
            local done = IsLFGComplete()
            ConfirmOrLeaveLFGParty()
            return J(solo, live, seen, done, teleported, IsInGroup())
        end, client), era and "returned [nil|true|false|11|false|true|false|false|true|true|nil|false]"
            or "returned [nil|true|false|11|false|true|true|false|true|true|true|true]")
    end)
    test(title.."world PvP confirmation and completed dungeon leave honor the instance category", function()
        T.eq(ok(9, function(ctx)
            local calls = 0
            StaticPopup_Show = function(key, text)
                if key == "CONFIRM_LEAVE_INSTANCE_PARTY" and text == CONFIRM_LEAVE_BATTLEFIELD then calls = calls + 1 end
            end
            ctx.character({group={members={{name="A"}}}})
            ConfirmOrLeaveLFGParty()
            local home = IsInGroup()
            local spec = {dungeons={[12]={name="Field"}},queue={id=12,category=LE_LFG_CATEGORY_WORLDPVP}}
            ctx.character({lfg=spec,group={lfg=true,members={{name="B"}}},instance={lfgDungeonID=12}})
            ConfirmOrLeaveLFGParty()
            spec.completion = {id=12}
            ctx.character({lfg=spec})
            ConfirmOrLeaveLFGParty()
            return J(home, calls, IsInGroup(), WillAcceptInviteRemoveQueues())
        end, client), "returned [true|1|false|true]")
    end)
    test(title.."queued and confirmed PvP use the client-specific group flag", function()
        T.eq(ok(9, function()
            GetMaxBattlefieldID = function() return 1 end
            local status, solo, asGroup = "queued", true, false
            GetBattlefieldStatus = function() return status,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,solo,asGroup end
            local first = WillAcceptInviteRemoveQueues()
            status, solo, asGroup = "confirmed", false, true
            local second = WillAcceptInviteRemoveQueues()
            status = "active"
            return J(first, second, WillAcceptInviteRemoveQueues())
        end, client), "returned [false|true|false]")
    end)
    test(title.."full parties ask for raid conversion and friend invites use the selected name", function()
        T.eq(ok(9, function(ctx)
            local log = {}
            C_PartyInfo.InviteUnit = function(name) log[#log+1] = name end
            C_PartyInfo.ConfirmInviteUnit = C_PartyInfo.InviteUnit
            StaticPopup_Show = function(key, _, _, name) log[#log+1] = key..name end
            FriendsFrame.selectedFriend = 3
            C_FriendList.GetFriendInfoByIndex = function(i) return {name="Friend"..i} end
            if C_FriendList.IsLegacyFriendSystemEnabled then C_FriendList.IsLegacyFriendSystemEnabled = function() return true end end
            FriendsFrame_GroupInvite()
            ctx.character({group={player={leader=true},members={{name="A"},{name="B"},{name="C"},{name="D"}}}})
            if InviteToGroup then
                InviteToGroup("Pat")
                ctx.character({group={members={{name="A", leader=true}}}})
                log[#log+1] = tostring(CanGroupInvite())
            else
                OnInviteToPartyConfirmation("Pat", true, false)
                OnInviteToPartyConfirmation("Jo", false, false)
            end
            return J(unpack(log))
        end, client), era and "returned [Friend3|CONVERT_TO_RAIDPat|false]" or "returned [Friend3|CONVERT_TO_RAIDPat|Jo]")
    end)
end

for _, client in ipairs({ERA, FOREVER}) do
    local title = "social queue gaps: "..(client == ERA and "era " or "forever ")
    test(title.."formatted dungeon lists skip missing entries and keep random, holiday and timewalking labels", function()
        T.eq(ok(9, function(ctx)
            ctx.character({lfg={dungeons={
                [1]={name="Crypt",subtypeID=LFG_SUBTYPEID_DUNGEON},
                [2]={name="Random",typeID=TYPEID_RANDOM_DUNGEON,subtypeID=LFG_SUBTYPEID_HEROIC},
                [3]={name="Festival",isHoliday=true,subtypeID=LFG_SUBTYPEID_DUNGEON},
                [4]={name="Past",isRandomTimewalker=true,subtypeID=LFG_SUBTYPEID_RAID},
                [5]={name="Temple",subtypeID=LFG_SUBTYPEID_FLEXRAID},
            }}})
            local name = SocialQueueUtil_GetQueueName
            local list = name({queueType="lfg", lfgIDs={1,6,2,3,4,5}}, "- %s")
            return J(list == "- "..SOCIAL_QUEUE_FORMAT_DUNGEON:format("Crypt").."\n- Random\n- Festival\n- Past\n- "
                ..SOCIAL_QUEUE_FORMAT_RAID:format("Temple"), name({queueType="unknown"}) == UNKNOWNOBJECT)
        end, client), "returned [true|true]")
    end)
    test(title.."PvP and premade labels use the selected queue, with no fallback for a delisted result", function()
        T.eq(ok(9, function()
            C_PvP.GetAvailableBrawlInfo = function() return {active=true,name="Brawl"} end
            C_LFGList.GetSearchResultInfo = function(id) if id == 4 then return {name="Event"} end end
            C_LFGList.GetActivityFullName = function(id) return "Run "..id end
            local name = SocialQueueUtil_GetQueueName
            return J(name({queueType="pvp",battlefieldType="ARENA",teamSize=3}) == SOCIAL_QUEUE_FORMAT_ARENA:format(3),
                name({queueType="pvp",mapName="Field",isBrawl=true}),
                name({queueType="lfglist",lfgListID=4}), name({queueType="lfglist",activityID=10}),
                name({queueType="lfglist",lfgListID=5,activityID=10}) == UNKNOWNOBJECT)
        end, client), "returned [true|Brawl|Event|Run 10|true]")
    end)
    test(title.."Battle.net takes priority in quick join and the leader is checked separately", function()
        T.eq(ok(9, function(ctx)
            ctx.character({social={bnet={{accountName="Friend",bnetAccountID=41,games={{gameAccountID=9,playerGuid="Player-1"}}}},
                groups={{groupGUID="A",leaderGUID="Player-2",members={{guid="Player-2"},{guid="Player-1"}}}}}})
            -- Era ships the shared UI helpers without C_SocialQueue.
            if not C_SocialQueue then
                C_SocialQueue = {
                    GetGroupMembers=function(id) if id=="A" then return {{guid="Player-2"},{guid="Player-1"}} end end,
                    GetGroupInfo=function() return nil,nil,nil,nil,nil,nil,nil,"Player-2" end,
                }
            end
            local name,color,relation,link = SocialQueueUtil_GetRelationshipInfo("Player-1")
            local members = SocialQueueUtil_SortGroupMembers(C_SocialQueue.GetGroupMembers("A"))
            local header = SocialQueueUtil_GetHeaderName("A")
            return J(name,color==FRIENDS_BNET_NAME_COLOR_CODE,relation,link=="|HBNplayer:Friend:41:0:0:0|hFriend|h",members[1].guid,
                header == color..QUICK_JOIN_TOAST_EXTRA_PLAYERS:format("Friend",1)..FONT_COLOR_CODE_CLOSE,
                SocialQueueUtil_HasRelationshipWithLeader("A"), SocialQueueUtil_GetHeaderName("missing"))
        end, client), "returned [Friend|true|bnfriend|true|Player-1|true|false|]")
    end)
    test(title.."realm links and friend, guild and club priority", function()
        T.eq(ok(9, function()
            local friend, guild = true, true
            C_FriendList.IsFriend = function() return friend end
            if C_FriendList.IsLegacyFriendSystemEnabled then C_FriendList.IsLegacyFriendSystemEnabled = function() return true end end
            IsGuildMember = function() return guild end
            C_Club.GetClubInfo = function(id) if id == 4 then return {name="Team"} end end
            GetPlayerInfoByGUID = function(guid) if guid=="G" then return nil,nil,nil,nil,nil,"Name","Realm" end end
            local get = SocialQueueUtil_GetRelationshipInfo
            local name, _, relation, link = get("G",nil,4)
            friend = false
            local second = select(3,get("G",nil,4))
            guild = false
            local third = select(3,get("G",nil,4))
            local unknown, _, missing, emptyLink = get("missing",nil,5)
            return J(name==FULL_PLAYER_NAME:format("Name","Realm"),link~=nil,relation,second,third,
                unknown==UNKNOWNOBJECT,missing,emptyLink)
        end, client), "returned [true|true|wowfriend|guild|club|true|nil|nil]")
    end)
end
test("social queue gaps: era invite restriction ranks accounts until a compatible one is found", function()
    T.eq(ok(9, function(ctx)
        local function game(realm, faction, project)
            return {realmID=realm,clientProgram=BNET_CLIENT_WOW, factionName=faction or "Alliance",wowProjectID=project or WOW_PROJECT_ID}
        end
        ctx.character({player={realmID=7,faction="Alliance"},social={bnet={
            {games={game(8),game(7,"Horde")}}, {games={game(0),game(7,nil,WOW_PROJECT_MISTS_CLASSIC)}},
            {games={game(0),game(7),game(8)}}, {games={{clientProgram="Other"}}},
        }}})
        local get, text = FriendsFrame_GetInviteRestriction, FriendsFrame_GetInviteRestrictionText
        return J(get(1),get(2),get(3),get(4),get(5),text(4)==ERR_TRAVEL_PASS_DIFFERENT_REALM,
            text(12)==ERR_TRAVEL_PASS_WRONG_PROJECT,text(13))
    end, ERA), "returned [4|12|13|1|0|true|true|]")
end)
test("social queue gaps: era invites, requests and full party suggestions", function()
    T.eq(ok(9, function()
        local sent = {}
        GetDisplayedInviteType = function(guid) return guid end
        C_PartyInfo.IsPartyFull = function() return true end
        C_BattleNet.InviteFriend = function(id) sent[#sent+1] = "invite"..id end
        BNRequestInviteFriend = function(id) sent[#sent+1] = "request"..id end
        ChatFrameUtil.DisplaySystemMessageInPrimary = function(text) sent[#sent+1] = text==ERR_GROUP_FULL end
        FriendsFrame_InviteOrRequestToJoin("INVITE",1)
        FriendsFrame_InviteOrRequestToJoin("REQUEST_INVITE",2)
        FriendsFrame_InviteOrRequestToJoin("SUGGEST_INVITE",3)
        return J(unpack(sent))
    end, ERA), "returned [invite1|request2|true]")
end)
test("social queue gaps: forever prefers same-faction GUID and labels cross-faction invites", function()
    T.eq(ok(9, function(ctx)
        local a,b = {playerGuid="A", factionName="Alliance"}, {playerGuid="B",factionName="Horde"}
        ctx.character({player={faction="Alliance"},social={bnet={{games={b,a,b}},{games={b}}}}})
        local get = FriendsFrame_GetDisplayedInviteTypeAndGuid
        return J(J(get(1)), J(get(2)), FriendsFrame_GetInviteRestrictionText(11)==ERR_TRAVEL_PASS_DIFFERENT_REGION)
    end, FOREVER), "returned [INVITE|A|Alliance|INVITE_CROSS_FACTION|B|Horde|true]")
end)

for _, client in ipairs({ERA, FOREVER}) do
    local title = "report and stream gaps: "..(client == ERA and "era " or "forever ")
    test(title.."typed reports reject mismatches and mail indices are zero based", function()
        T.eq(ok(9, function()
            local kind = Enum.ReportType
            local reports = {
                Mail = "mailIndex", CraftingOrder = "craftingOrderID",
                GroupFinderPosting = "groupFinderSearchResultID", GroupFinderApplicant = "groupFinderApplicantID",
            }
            for name, field in pairs(reports) do
                local create = ReportInfo["Create"..name.."ReportInfo"]
                assert(select("#", create(ReportInfo, kind.Chat, 1)) == 1 and create(ReportInfo, kind.Chat, 1) == nil, name)
                local report = create(ReportInfo, kind[name], 1)
                assert(report.reportType == kind[name] and report[field] == (name=="Mail" and 0 or 1), field)
            end
            local mail = ReportInfo:CreateMailReportInfo(kind.Mail, 7)
            local other = ReportInfo:CreateMailReportInfo(kind.Mail, 1)
            return J(mail.mailIndex, other.mailIndex, mail ~= other)
        end, client), "returned [6|0|true]")
    end)
    test(title.."unrestricted targets, category setters and the exact fields cleared", function()
        T.eq(ok(9, function()
            local kind = Enum.ReportType
            local club = ReportInfo:CreateClubFinderReportInfo(kind.ClubFinderPosting, "C")
            local pet = ReportInfo:CreatePetReportInfo(kind.BattlePet, "P")
            local neighborhood = ReportInfo:CreateNeighborhoodReportInfo(kind.NeighborhoodRoster, "N")
            local r = ReportInfo:CreateDecorReportInfo(kind.HousingDecor, 8, "D")
            local before = J(club.clubFinderGUID, pet.petGUID, neighborhood.neighborhoodGUID, r.plotIndex, r.neighborhoodGUID)
            r:SetReportedChatInline()
            r:SetCraftingOrderID(44)
            r:SetReportTarget("T")
            r:SetComment("description")
            r:SetReportMajorCategory(5)
            r:SetMinorCategoryFlags(3)
            local fields = J(r.reportTarget, r.comment, r.majorCategory, r.minorCategoryFlags)
            r:SetBasicReportInfo(kind.Chat, 1, 2)
            local basic = J(r.reportType == kind.HousingDecor, r.majorCategory, r.minorCategoryFlags)
            if r.SetBlueprintShareCode then r:SetBlueprintShareCode("code"); assert(r.blueprintShareCode == "code") end
            r:Clear()
            for k,v in pairs(r) do
                if type(v) ~= "function" then assert(k == "reportedChatInline" or k == "craftingOrderID", k) end
            end
            return J(before, fields, basic, r.reportedChatInline, r.craftingOrderID)
        end, client), "returned [C|P|N|8|D|T|description|5|3|true|1|2|true|44]")
    end)
    test(title.."stream filters require both IDs and update both notification choices", function()
        T.eq(ok(9, function()
            local row = CreateFrame("Button",nil,UIParent,"CommunitiesNotificationSettingsStreamEntryTemplate")
            local filters = Enum.ClubStreamNotificationFilter
            local function apply(value)
                row:SetFilter(value)
                return J(row:GetFilter(), not not row.ShowNotificationsButton:GetChecked(), not not row.HideNotificationsButton:GetChecked())
            end
            row:SetStream(nil, 11)
            row:SetFilter(filters.All)
            local unset = row:GetFilter()
            row:SetStream(1, 12)
            local id = row:GetStreamId()
            local all, none, mention = apply(filters.All), apply(filters.None), apply(filters.Mention)
            row:SetStream(2, nil)
            row:SetFilter(filters.None)
            return J(unset,id,all,none,mention,row.clubId,row:GetStreamId(),row:GetFilter())
        end, client), "returned [nil|12|2|true|false|0|false|true|1|false|false|2|nil|1]")
    end)
end

for _, client in ipairs({ERA, FOREVER}) do
    local title = "role frame gaps: "..(client == ERA and "era " or "forever ")
    test(title.."role and background grids use different dimensions and reject invalid cells", function()
        T.eq(ok(9, function()
            local function matches(fn, role, x,y, size, height)
                local l,r,t,b = fn(role)
                return l==x*size/256 and r==(x+1)*size/256 and t==y*size/height and b==(y+1)*size/height
            end
            local icon, bg = GetTexCoordsForRole, GetBackgroundTexCoordsForRole
            local _, bad = pcall(icon, "NONE")
            local _, guide = pcall(bg, "GUIDE")
            return J(matches(icon,"GUIDE",0,0,67,256), matches(icon,"TANK",0,1,67,256),
                matches(icon,"HEALER",1,0,67,256), matches(icon,"DAMAGER",1,1,67,256),
                matches(bg,"TANK",1,0,75,128), matches(bg,"HEALER",0,0,75,128), matches(bg,"DAMAGER",2,0,75,128),
                tostring(bad):find("Unknown role: NONE",1,true)~=nil,
                tostring(guide):find("Role does not have background: GUIDE",1,true)~=nil)
        end, client), "returned [true|true|true|true|true|true|true|true|true]")
    end)
    test(title.."waiting becomes AFK, delay precedes fade and completion runs once", function()
        T.eq(ok(9, function()
            local f = CreateFrame("Frame")
            f.Texture, f.useRaidIcons = f:CreateTexture(), true
            local function icon(expected, raid)
                if ReadyCheckListenerFrameMixin then return f.Texture:GetAtlas()==raid end
                return f.Texture:GetTexture()==expected
            end
            local log = {}
            local function done(arg) log[#log+1] = arg end
            ReadyCheck_Start(f)
            local waiting = J(f.state, icon(READY_CHECK_WAITING_TEXTURE, READY_CHECK_WAITING_TEXTURE_RAID))
            ReadyCheck_Finish(f, .5, nil, done, "late")
            local afk = f.state
            ReadyCheck_OnUpdate(f,.5)
            ReadyCheck_OnUpdate(f,.75)
            local alpha = math.floor(255*f:GetAlpha()+.5)
            ReadyCheck_OnUpdate(f,.75)
            ReadyCheck_OnUpdate(f,1)
            local finished = J(f.state, f:IsShown(), f:GetScript("OnUpdate"))
            ReadyCheck_Confirm(f, 1)
            local ready = J(f.state, icon(READY_CHECK_READY_TEXTURE, READY_CHECK_READY_TEXTURE_RAID))
            ReadyCheck_Confirm(f, true)
            local declined = f.state
            ReadyCheck_Finish(f, 0, nil, done, "now")
            return J(waiting,afk,alpha,finished,ready,declined,table.concat(log,","))
        end, client), "returned [waiting|true|afk|128|nil|false|nil|ready|true|notready|late,now]")
    end)
    test(title.."compact waiting icon declines until the ready check decay ends", function()
        T.eq(ok(9, function()
            local f = CreateFrame("Frame")
            f.unit, f.optionTable = "party1", {}
            local icon = CreateFrame("Frame", nil, f)
            icon.Icon, f.readyCheckIcon = icon:CreateTexture(), icon
            Mixin(icon, CompactUnitFrameReadyCheckMixin)
            GetReadyCheckStatus = function() return "waiting" end
            CompactUnitFrame_UpdateReadyCheck(f)
            local waiting = J(f.readyCheckStatus,icon.Icon:GetAtlas()==READY_CHECK_WAITING_TEXTURE_RAID)
            CompactUnitFrame_FinishReadyCheck(f)
            GetReadyCheckStatus = function() return nil end
            CompactUnitFrame_UpdateReadyCheck(f)
            local finish = J(f.readyCheckDecay, icon.Icon:GetAtlas()==READY_CHECK_NOT_READY_TEXTURE_RAID)
            CompactUnitFrame_CheckReadyCheckDecay(f,11)
            CompactUnitFrame_CheckReadyCheckDecay(f,.1)
            return J(waiting,finish,f.readyCheckDecay,icon:IsShown())
        end, client), "returned [waiting|true|11|true|nil|false]")
    end)
    test(title.."player names only resolve within the group and respect explicit realms", function()
        T.eq(ok(9, function(ctx)
            ctx.character({player={name="Lee",realm="Test Realm"}})
            local solo = UnitIsUnit("player","Lee")
            ctx.character({group={members={{name="Lee",realm="Away"}}}})
            return J(solo,UnitIsUnit("player","Lee"),UnitIsUnit("lee-TestRealm","player"),
                UnitIsUnit("player","Lee-Away"),UnitIsUnit("player","Pat"),UnitIsUnit("player","party1"))
        end, client), "returned [false|true|true|false|false|false]")
    end)
    test(title.."the initiating player receives no prompt and a preempted check produces no warning", function()
        T.eq(ok(9, function(ctx)
            local warnings = 0
            DEFAULT_CHAT_FRAME.AddMessage = function(_, text) if text == READY_CHECK_YOU_WERE_AFK then warnings = warnings+1 end end
            ctx.character({player={name="Lee"},group={player={leader=true},members={{name="Pat"}}}})
            DoReadyCheck()
            local own = J(ReadyCheckFrame.initiator,ReadyCheckListenerFrame:IsVisible())
            ctx.fire("READY_CHECK", "party1", 10)
            ctx.fire("READY_CHECK_FINISHED", true)
            return J(own,ReadyCheckFrame:IsShown(),warnings)
        end, client), "returned [Lee|false|false|0]")
    end)
    test(title.."registered incoming check shows difficulty, a click confirms and timeout alone warns", function()
        T.eq(ok(9, function(ctx)
            local warned = 0
            DEFAULT_CHAT_FRAME.AddMessage = function(_, text) if text == READY_CHECK_YOU_WERE_AFK then warned = warned+1 end end
            GetDifficultyInfo = function() return "Heroic",nil,nil,nil,nil,nil,3 end
            local spec = {members={{name="Lead",leader=true}},readyInitiator="Lead",readyDuration=2}
            ctx.character({instance={difficultyID=2},group=spec})
            local shown = J(ReadyCheckFrame:IsShown(), ReadyCheckListenerFrame:IsVisible(),
                ReadyCheckFrameText:GetText():find("Heroic",1,true)~=nil, ReadyCheckFrame.initiator)
            ReadyCheckFrameYesButton:Click()
            local accepted = J(GetReadyCheckStatus("player"),ReadyCheckFrame:IsShown(),ReadyCheckFrame.initiator,warned)
            ctx.character({group=spec})
            ctx.advance(3)
            local timeout = J(warned,ReadyCheckFrame:IsShown(),ReadyCheckFrame.initiator)
            ShowReadyCheck("player")
            return J(shown,accepted,timeout,ReadyCheckFrame:IsShown(),ReadyCheckListenerFrame:IsShown())
        end, client), "returned [true|true|true|Lead|ready|false|nil|0|1|false|nil|true|false]")
    end)
end

test("role frame gaps: forever gamepad transitions install ready bindings once and release focus", function()
    T.eq(ok(9, function(ctx)
        local e, prompt = Enum.InputDeviceInterfaceType, ReadyCheckListenerFrame
        ctx.fire("INPUT_DEVICE_INTERFACE_TRANSITION", e.Gamepad, e.Mkb)
        local binding = prompt.binding
        prompt:FocusGamepad()
        local focus = J(prompt:IsMouseEnabled(), GamepadMode.IsBindingGroupActive(binding),
            prompt.yesIcon.gamepadShown,prompt.noIcon.gamepadShown)
        prompt:UnfocusGamepad()
        ctx.fire("INPUT_DEVICE_INTERFACE_TRANSITION", e.Mkb, e.Gamepad)
        local release = J(prompt:IsMouseEnabled(),GamepadMode.IsBindingGroupActive(binding),prompt.yesIcon.gamepadShown)
        ctx.fire("INPUT_DEVICE_INTERFACE_TRANSITION", e.Gamepad, e.Mkb)
        return J(focus,release,binding==prompt.binding)
    end, FOREVER), "returned [true|true|true|true|false|false|false|true]")
end)

for _, client in ipairs({ERA, FOREVER}) do
    local title = "loot frame gaps: "..(client == ERA and "era " or "forever ")
    test(title.."legacy candidate class tuple supports colors and dynamically added recipients", function()
        T.eq(ok(9, function(ctx)
            local m,l = MasterLooterFrame,LootFrame
            ctx.character({loot={{id=2589,candidates={
                {name="One",class="MAGE",className="Mage"}, {name="Two",class="MAGE",className="Mage"},
            }}}})
            l:Show()
            l.selectedSlot,l.selectedQuality,l.selectedLootFrame,l.selectedItemName = 1,2,l,"Token"
            MasterLooterFrame_Show(l)
            local r,g,b = m.player11.Name:GetTextColor()
            local color = RAID_CLASS_COLORS.MAGE
            m.player11:Click()
            return J(r==color.r,g==color.g,b==color.b,m.candidateId,LootSlotHasItem(1))
        end, client), "returned [true|true|true|2|false]")
    end)
    test(title.."item placement and class sorting keep original IDs across a shrinking roster", function()
        T.eq(ok(9, function(ctx)
            local m,l = MasterLooterFrame,LootFrame
            local owner = CreateFrame("Button",nil,l)
            local roster = {
                [2]={name="A",class="Warrior",className="WARRIOR"},
                [4]={name="Z",class="Mage",className="MAGE"},
                [7]={name="B",class="Mage",className="MAGE"},
            }
            ctx.character({loot={{id=2589,candidates=roster}}})
            l.selectedSlot,l.selectedQuality,l.selectedLootFrame = 1,3,owner
            l.selectedTexture,l.selectedItemName = 123,"Token"
            l:Show()
            MasterLooterFrame_Show(owner)
            local point, relative, other = m:GetPoint()
            local item = J(m.Item.ItemName:GetText(),m.Item.Icon:GetTexture(),point,relative==owner,other)
            local rows = J(m:GetWidth(),m:GetHeight(),m.player1.id,m.player2.id,m.player11.id,m.player1.Name:GetText())
            local old = m.player1
            ctx.character({loot={{id=2589,candidates={roster[2]}}}})
            MasterLooterFrame_UpdatePlayers()
            local nextRow = J(m:GetHeight(),old==m.player1,m.player1.id,m.player1.Name:GetText(),m.player2:IsShown(),m.player11:IsShown())
            MasterLooterFrame_OnHide(m)
            return J(item,rows,nextRow,m.player1:IsShown())
        end, client), "returned [Token|123|TOPLEFT|true|"..(client==ERA and "BOTTOMLEFT" or "TOPLEFT")
            .."|216|109|7|4|2|B|86|true|1|A|false|false|false]")
    end)
    test(title.."epic confirmation defers transfer, cancel preserves loot, lower quality assigns directly", function()
        T.eq(ok(9, function(ctx)
            local m,l = MasterLooterFrame,LootFrame
            local roster = {{name="Pat",class="Mage",className="MAGE"}}
            ctx.character({loot={{id=2589,candidates=roster},{id=2592,candidates=roster}}})
            l:Show()
            l.selectedSlot,l.selectedQuality,l.selectedLootFrame,l.selectedItemName = 1,4,l,"Token"
            MasterLooterFrame_Show(l)
            m.player1:Click()
            local d = StaticPopup_FindVisible("CONFIRM_LOOT_DISTRIBUTION")
            local before = J(d.data, m.slot, m.candidateId, LootSlotHasItem(1))
            d:GetButton2():Click()
            local cancel = LootSlotHasItem(1)
            m.player1:Click()
            StaticPopup_FindVisible("CONFIRM_LOOT_DISTRIBUTION"):GetButton1():Click()
            local after = J(LootSlotHasItem(1),m:IsShown())
            l.selectedSlot,l.selectedQuality = 2,3
            MasterLooterFrame_Show(l)
            m.player1:Click()
            return J(before,cancel,after,LootSlotHasItem(2),m:IsShown())
        end, client), "returned [LootWindow|1|1|true|true|false|false|false|false]")
    end)
    test(title.."new columns start on fixed ten-button boundaries and surplus rows are hidden", function()
        T.eq(ok(9, function(ctx)
            local candidates = {}
            for i=1,21 do candidates[i] = {name=string.format("N%02d", i),class="Mage",className="MAGE"} end
            ctx.character({loot={{id=2589,candidates=candidates}}})
            local m = MasterLooterFrame
            LootFrame.selectedSlot = 1
            MasterLooterFrame_UpdatePlayers()
            local rows = J(m:GetWidth(),m:GetHeight(),m.player7.id,m.player11.id,m.player21.id,m.player27.id)
            LootFrame.selectedSlot = 2
            MasterLooterFrame_UpdatePlayers()
            return J(rows,m:GetHeight(),m.player27:IsShown(),m.player1:IsShown())
        end, client), "returned [318|224|7|8|15|21|63|false|false]")
    end)
end
test("loot frame gaps: era loot click captures selection and hide cancels automatic loot and dialogs", function()
    T.eq(ok(9, function(ctx)
        ctx.character({loot={{money=17},{id=2589}}})
        local l,b,m = LootFrame,LootButton1,MasterLooterFrame
        l:Show()
        b.slot,b.quality = 1,2
        LootButton1Text:SetText("Coins")
        LootButton1IconTexture:SetTexture(42)
        m:Show()
        b:Click()
        local click = J(l.selectedLootButton,l.selectedSlot,l.selectedQuality,l.selectedItemName,l.selectedTexture,m:IsShown(),GetLootSlotType(1))
        l.AutoLootTable, l.timeSinceUpdate = {}, 1
        l:SetScript("OnUpdate", function() end)
        StaticPopup_Show("CONFIRM_LOOT_DISTRIBUTION","Token","Pat","LootWindow")
        m:Show()
        l:Hide()
        local cleared = J(GetNumLootItems(),l.AutoLootTable,l.timeSinceUpdate,l:GetScript("OnUpdate"),m:IsShown(),
            StaticPopup_FindVisible("CONFIRM_LOOT_DISTRIBUTION")==nil)
        l:Show()
        local manual = function() end
        l:SetScript("OnUpdate",manual)
        l:Hide()
        return J(click,cleared,l:GetScript("OnUpdate")==manual)
    end, ERA), "returned [LootButton1|1|2|Coins|42|false|0|0|nil|nil|nil|false|true|true]")
end)
test("loot frame gaps: era list events rescan sparse candidates and history confirmation stays separate", function()
    T.eq(ok(9, function(ctx)
        local l,m = LootFrame,MasterLooterFrame
        l.selectedSlot,l.selectedLootButton,l.selectedItemName,l.selectedQuality = 1,"LootButton1","Token",3
        ctx.character({loot={{id=2589,candidates={[3]={name="Lee",class="Mage",className="MAGE"}}}}})
        ctx.fire("OPEN_MASTER_LOOT_LIST")
        local initial = J(m:IsShown(),m.player1.id)
        l.selectedSlot=2
        ctx.fire("UPDATE_MASTER_LOOT_LIST")
        local passed
        C_LootHistory.GiveMasterLoot = function(item, player) passed = J(item, player) end
        LootHistoryDropdown = {itemIdx=5,playerIdx=9}
        StaticPopup_Show("CONFIRM_LOOT_DISTRIBUTION", "Token", "Lee", "LootHistory"):GetButton1():Click()
        return J(initial, m.player1:IsShown(), passed, LootSlotHasItem(1))
    end, ERA), "returned [true|3|false|5|9|true]")
end)
test("loot frame gaps: forever frame reacts to loot callbacks and hover ownership", function()
    T.eq(ok(9, function()
        local m = MasterLooterFrame
        LootFrame:Show()
        m:Show()
        local b=m.player1
        b.tooltip="Full name"
        MasterLooterPlayerButton_OnEnter(b)
        local hover = J(GameTooltip:IsOwned(b),b.Highlight:IsShown())
        MasterLooterPlayerButton_OnLeave(b)
        EventRegistry:TriggerEvent("LootFrame.ItemLooted")
        local taken = m:IsShown()
        m:Show()
        EventRegistry:TriggerEvent("LootFrame.Hide")
        return J(hover,b.Highlight:IsShown(),GameTooltip:IsShown(),taken,m:IsShown(),m.TitleContainer.TitleText:GetText()==ASSIGN_LOOT)
    end, FOREVER), "returned [true|true|false|false|false|false|true]")
end)

for _, client in ipairs({ERA, FOREVER}) do
    local title = "world quest gaps: "..(client == ERA and "era " or "forever ")
    test(title.."spell effect consumes a click and is reused until disabled", function()
        T.eq(ok(9, function()
            local provider = CreateFromMixins(WorldQuestDataProviderMixin)
            local map, count, cast, removed = {},0,0,0
            function provider:GetMap() return map end
            function map:AcquirePin(template)
                assert(template=="WorldQuestSpellEffectPinTemplate")
                count = count + 1
                return {TryCastSpell=function(self,id) assert(self.dataProvider==provider and id==77); cast=cast+1; return true end}
            end
            function map:RemoveAllPinsByTemplate(template) removed=removed+1 end
            provider:SetUsesSpellEffect(true)
            local before = count
            local pin = CreateFromMixins(WorldQuestPinMixin)
            pin.questID,pin.dataProvider = 77,provider
            local click = pin.OnClick or pin.OnMouseClickAction
            click(pin)
            click(pin)
            provider:SetUsesSpellEffect(false)
            return J(before,count,cast,removed,provider.spellEffectPin==nil,provider:IsUsingSpellEffect(),provider:GetPinTemplate())
        end, client), "returned ["..(client==ERA and 1 or 0).."|1|2|1|true|false|WorldQuestPinTemplate]")
    end)
end
test("world quest gaps: era active and common icons, press state and supertracked quest event", function()
    T.eq(ok(9, function(ctx)
        local log=watch("SUPER_TRACKED_QUEST_CHANGED")
        ctx.character({quests={{id=77,title="Trial",tag={rarity=LE_WORLD_QUEST_QUALITY_COMMON}}}})
        local p = CreateFrame("Button",nil,UIParent,"WorldQuestPinTemplate")
        p.questID,p.dataProvider = 77,CreateFromMixins(WorldQuestDataProviderMixin)
        p.worldQuestType = LE_QUEST_TAG_TYPE_PET_BATTLE
        p:OnLoad()
        SetSuperTrackedQuestID(77)
        p:RefreshVisuals()
        local icon = J(p.UpdateTooltip==p.OnMouseEnter,p.Glow:IsShown(),p.SelectedGlow:IsShown(),p.Texture:GetAtlas(),p.Texture:GetWidth())
        p:OnMouseDown()
        local pressed = not p.Background:IsShown() and p.PushedBackground:IsShown()
        p:OnMouseUp()
        SetSuperTrackedQuestID(0)
        p.dataProvider:SetMarkActiveQuests(true)
        p:RefreshVisuals()
        return J(icon,pressed,p.Background:IsShown(),p.Glow:IsShown(),p.Texture:GetAtlas(),GetSuperTrackedQuestID(),table.concat(log,","))
    end, ERA), "returned [true|true|false|worldquest-icon-petbattle|26|true|true|false|worldquest-questmarker-questionmark|0|SUPER_TRACKED_QUEST_CHANGED|77,SUPER_TRACKED_QUEST_CHANGED|0]")
end)
test("world quest gaps: forever clicks select, deselect, promote automatic watches and remove manual ones", function()
    T.eq(ok(9, function(ctx)
        ctx.character({quests={{id=11,title="A",isWorldQuest=true},{id=12,title="B",isWorldQuest=true}}})
        local p = CreateFromMixins(WorldQuestPinMixin)
        p.questID,p.dataProvider = 11,CreateFromMixins(WorldQuestDataProviderMixin)
        local shift, link = false,true
        IsShiftKeyDown = function() return shift end
        ChatFrameUtil.TryInsertQuestLinkForQuestID = function() return link end
        local function click()
            p:OnMouseClickAction("LeftButton")
            return J(C_QuestLog.GetQuestWatchType(p.questID), (C_SuperTrack.GetSuperTrackedQuestID()))
        end
        local ignored = click()
        link = false
        local first = click()
        local second = click()
        shift,p.questID = true,12
        local manual = click()
        local promoted = C_QuestLog.GetQuestWatchType(11)
        return J(ignored,first,second,manual,promoted,click())
    end, FOREVER), "returned [nil|nil|0|11|0|nil|1|nil|1|nil|nil]")
end)
test("world quest gaps: forever highlight precedence, map-scoped elites, title and expiration cutoffs", function()
    T.eq(ok(9, function(ctx)
        ctx.character({quests={{id=11,title="Scout",isWorldQuest=true,timeLeft=901,reputationRewards={{factionID=33}}},
            {id=12,title="Bounty",criteriaQuestIDs={11},highlights={mapID=20,worldQuestsElite=true}}}})
        local p,d = CreateFromMixins(WorldQuestPinMixin),CreateFromMixins(WorldQuestDataProviderMixin)
        p.questID,p.dataProvider = 11,d
        local map = {GetMapID=function() return 20 end}
        function d:GetMap() return map end
        function d:RefreshAllData() end
        local highlight = MapPinHighlightType.SupertrackedHighlight
        d:SetBounty(12,nil,BountyFrameType.BountyBoard)
        local bounty = p:GetHighlightType()==highlight
        d:SetBounty(13,33,BountyFrameType.ActivityTracker)
        local faction = p:GetHighlightType()==highlight
        d:SetBounty(nil)
        C_SuperTrack.SetSuperTrackedQuestID(12)
        p.tagInfo={quality=Enum.WorldQuestQuality.Rare,isElite=true}
        local elite = p:GetHighlightType()==highlight
        d.forcedPinHighlightType=99
        local short = false
        C_QuestInfoSystem.GetQuestHasShortExpirationWarning=function() return short end
        C_QuestLog.GetQuestTagInfo=function() return {displayExpiration=true} end
        local low = d:ShouldShowExpirationIcon(11)
        short=true
        local critical = d:ShouldShowExpirationIcon(11)
        ctx.advance(1)
        local info=p:GetDebugReportInfo()
        return J(bounty,faction,elite,p:GetHighlightType(),p:GetDisplayName(),info.debugType,info.questID,low,critical,d:ShouldShowExpirationIcon(11))
    end, FOREVER), "returned [true|true|true|99|Scout|WorldQuestPin|11|true|false|true]")
end)
test("world quest gaps: forever calling caches activity, handles locked slots and uses turn-in markers", function()
    T.eq(ok(9, function(ctx)
        ctx.character({quests={{id=11,title="Scout",complete=true}}})
        local active=CovenantCalling_Create({questID=11,icon=25})
        local locked=CovenantCalling_Create()
        local offer=CovenantCalling_Create({questID=12,icon=0})
        local states=Enum.CallingStates
        active:SetIndex(3)
        local kit={textureKit="Test"}
        local current=J(active:GetIndex(),active:GetState()==states.QuestActive,active:GetIcon(kit),active:GetBang())
        ctx.character({quests={}})
        return J(current,active:IsActive(),locked:GetState()==states.QuestCompleted,locked:GetIcon(kit),
            offer:GetState()==states.QuestOffer,offer:GetIcon(kit)==locked:GetIcon(kit),offer:GetBang())
    end, FOREVER), "returned [3|true|25|Callings-Turnin|true|true|Interface/Pictures/Callings-Test-Head-Disable|true|true|Callings-Available]")
end)

for _, client in ipairs({ERA, FOREVER}) do
    test("world quest gaps: suppression expires after 60 seconds "..client, function()
        T.eq(ok(9, function(ctx)
            local d = CreateFromMixins(WorldQuestDataProviderMixin)
            d.suppressedQuests = {}
            local refreshed = 0
            function d:RefreshAllData() refreshed = refreshed+1 end
            d:SuppressQuest(11)
            ctx.advance(MinutesToSeconds(1)-1)
            local before = d:IsQuestSuppressed(11)
            ctx.advance(1)
            return J(refreshed,before,d:IsQuestSuppressed(11),d.suppressedQuests[11],SecondsToMinutes(90))
        end, client),"returned [1|true|false|nil|1.5]")
    end)
    test("world quest gaps: callbacks clear bounties and refresh only on changes "..client, function()
        T.eq(ok(9, function()
            local d = CreateFromMixins(WorldQuestDataProviderMixin)
            local map, refreshed, callback, event = {},0
            function d:RefreshAllData() refreshed=refreshed+1 end
            function d:GetMap() return map end
            function map:GetMapID() return 20 end
            function map:RegisterCallback(name,fn,owner)
                assert(owner==d)
                event,callback = name,fn
            end
            function map:UnregisterCallback(name,owner)
                assert(owner==d and name==event)
                callback = nil
            end
            d:SetMatchWorldMapFilters(true)
            d:SetMatchWorldMapFilters(true)
            d:SetCheckBounties(true)
            callback(d,42,12,1)
            callback(d,42,12,1)
            local id=d.bountyQuestID
            d:SetCheckBounties(false)
            return J(event,id,refreshed,d.bountyQuestID,callback,d:IsCheckingBounties())
        end,client),"returned ["..(client==ERA and "SetBountyQuestID" or "SetBounty").."|42|3|nil|nil|false]")
    end)
end

for _, client in ipairs({ERA, FOREVER}) do
    local label = "quest info gaps: "..(client==ERA and "era " or "forever ")
    test(label.."display respects skipped sections, alternate bottoms and reward frame switches",function()
        T.eq(ok(9,function()
            local parent, first, bottom, last = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
            local order = ""
            local template = {questLog=true,chooseItems=true,elements={
                function(p) assert(p==parent); order=order.."a"; return first,bottom end,4,-3,
                function() order=order.."b" end,2,-1,
                function() order=order.."c"; return last end,9,-7}}
            first:SetPoint("CENTER")
            QuestInfoRewardsFrame:Show()
            QuestInfo_Display(template,parent,last,"Default",true)
            local info=QuestInfoFrame
            local start,ref,point,x,y=first:GetPoint()
            local _,anchor,edge,dx,dy=last:GetPoint()
            local layout=J(order,start,ref==parent,point,x,y,first:GetNumPoints(),anchor==bottom,edge,dx,dy,last:GetParent()==parent)
            local state=J(info.chooseItems,info.acceptButton==last,info.questLog,info.rewardsFrame==MapQuestInfoRewardsFrame,
                not QuestInfoRewardsFrame:IsShown(),parent.questInfoHyperlinksInstalled)
            MapQuestInfoRewardsFrame:Show()
            QuestInfo_Display({elements={}},parent,nil,"Default")
            return J(layout,state,not MapQuestInfoRewardsFrame:IsShown(),info.rewardsFrame==QuestInfoRewardsFrame,info.chooseItems)
        end,client),"returned [abc|TOPLEFT|true|TOPLEFT|4|-3|1|true|BOTTOMLEFT|9|-7|true|true|true|true|true|true|"..
            (client==ERA and "nil" or "true").."|true|true|nil]")
    end)
    test(label.."log text, visible objectives, bottom row and stale section cleanup",function()
        T.eq(ok(9,function(ctx)
            ctx.character({quests={selected=2,{id=14,title="First"},{id=15,title="Scout",description="Trail",objectiveText="Go",
                objectives={{type="log"},{text="Travel",done=true},{type="spell"},{text="",type="item"}}}}})
            if C_QuestLog.SetSelectedQuest then
                C_QuestLog.SetSelectedQuest(15)
                assert(C_QuestLog.GetTitleForQuestID(C_QuestLog.GetSelectedQuest())=="Scout")
            end
            local parent=CreateFrame("Frame")
            local t={questLog=true,contentWidth=231,elements={QuestInfo_ShowTitle,0,0,QuestInfo_ShowDescriptionText,0,-5,
                QuestInfo_ShowObjectivesText,0,-5,QuestInfo_ShowObjectives,0,-10,QuestInfo_ShowSpacer,0,-5}}
            QuestInfo_Display(t,parent)
            local rows=QuestInfoObjectivesFrame.Objectives
            local _,bottom=QuestInfoSpacerFrame:GetPoint()
            local text=J(QuestInfoTitleHeader:GetText(),QuestInfoTitleHeader:GetWidth(),QuestInfoDescriptionText:GetText(),
                QuestInfoObjectivesText:GetText(),QuestInfoObjectivesText:GetWidth())
            local first=J(rows[1]==QuestInfoObjective1,rows[1]:GetText()=="Travel ("..COMPLETE..")",rows[2]:GetText(),
                rows[2]:GetWidth(),rows[2]==bottom)
            ctx.character({quests={selected=1,{id=16,title="Next"}}})
            if C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(16) end
            QuestInfo_Display(t,parent)
            local _,after=QuestInfoSpacerFrame:GetPoint()
            return J(text,first,rows[1]:IsShown(),rows[2]:IsShown(),QuestInfoObjectivesFrame:IsShown(),after==QuestInfoObjectivesText)
        end,client),"returned [Scout|231|Trail|Go|"..(client==ERA and 270 or 231).."|true|true|item|231|true|false|false|false|true]")
    end)
    test(label.."map details render timers and hide absent special objectives",function()
        T.eq(ok(9,function(ctx)
            ctx.character({quests={selected=1,{id=15,title="Scout",timeLeft=18,description="Find",objectiveText="Tracks"}}})
            if C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(15) end
            local outer=CreateFrame("Frame")
            outer.questID=15
            outer.SealMaterialBG=outer:CreateTexture()
            local parent=CreateFrame("Frame",nil,CreateFrame("Frame",nil,outer))
            QuestInfoSpecialObjectivesFrame:Show()
            QuestInfoRequiredMoneyFrame:Show()
            QuestInfo_Display(QUEST_TEMPLATE_MAP_DETAILS,parent,nil,"Parchment",true)
            local timer=QuestInfoTimerFrame
            local before=timer.timeLeft
            QuestInfoTimerFrame_OnUpdate(timer,19)
            return J(before,timer.timeLeft,timer:IsShown(),QuestInfoTimerText:GetWidth(),QuestInfoSpecialObjectivesFrame:IsShown(),
                QuestInfoRequiredMoneyFrame:IsShown(),QuestInfoDescriptionText:GetText(),QuestInfoSealFrame:IsShown())
        end,client),"returned [18|0|true|"..(client==ERA and 244 or 289).."|false|false|Find|false]")
    end)
    test(label.."built-in reward template and choice highlight use the active frame",function()
        T.eq(ok(9,function()
            local outer=CreateFrame("Frame")
            outer.SealMaterialBG=outer:CreateTexture()
            local parent=CreateFrame("Frame",nil,CreateFrame("Frame",nil,outer))
            local t=QUEST_TEMPLATE_REWARD
            local old=t.elements[7]
            local bound=old==QuestInfo_ShowRewards
            local shown=CreateFrame("Frame")
            t.elements[7]=function() return shown end
            QuestInfo_Display(t,parent)
            t.elements[7]=old
            local _,anchor=QuestInfoSpacerFrame:GetPoint()
            local b=CreateFrame("Button")
            b.type="choice"
            b:SetID(3)
            QuestInfoItem_OnClick(b)
            local _,choice=QuestInfoItemHighlight:GetPoint()
            return J(bound,anchor==shown,QuestInfoFrame.rewardsFrame==QuestInfoRewardsFrame,QuestInfoFrame.chooseItems,
                QuestInfoFrame.itemChoice,choice==b,QuestInfoItemHighlight:IsShown(),QuestInfoTitleHeader:GetWidth())
        end,client),"returned [true|true|true|true|3|true|true|285]")
    end)
end

local function selectionList(...)
    local box=CreateFrame("Frame",nil,UIParent,"WowScrollBoxList")
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer("Frame",function() end)
    view:SetElementExtent(20)
    box:SetSize(100,30)
    box:Init(view)
    local a,b,c={id=1},{id=2},{id=3}
    box:SetDataProvider(CreateDataProvider({a,b,c}))
    return ScrollUtil.AddSelectionBehavior(box,...),a,b,c,box
end
for _, client in ipairs({ERA, FOREVER}) do
    local label="scroll selection gaps: "..(client==ERA and "era " or "forever ")
    test(label.."single selection changes, duplicate deselection notices and blocked toggles",function()
        T.eq(ok(9,function()
            local s,a,b,c,box=selectionList()
            local log={}
            s:RegisterCallback(SelectionBehaviorMixin.Event.OnSelectionChanged,function(_,row,on)
                log[#log+1]=row.id..(on and "+" or "-")
            end,log)
            local frame={GetElementData=function() return a end}
            s:Select(frame)
            local before=J(s:IsSelected(frame),a.selected,s:ToggleSelect(frame)==nil)
            s:SelectElementData(b)
            s:SelectElementData(b)
            local chosen=s:GetFirstSelectedElementData()
            s:ClearSelections()
            return J(before,chosen==b,s:HasSelection(),table.concat(log,","))
        end,client),"returned [true|nil|true|true|false|1+,1-,1-,2+,2-,2-]")
    end)
    test(label.."offset navigation, bounds, reverse predicates and provider replacement",function()
        T.eq(ok(9,function()
            local s,a,b,c,box=selectionList(SelectionBehaviorFlags.Deselectable)
            local good,err=pcall(function() s:SelectNextElementData() end)
            s:SelectFirstElementData()
            local first=s:IsFirstElementDataSelected()
            local row,i=s:SelectNextElementData(function(d) return d~=b end)
            local last=s:IsLastElementDataSelected()
            local past=s:SelectNextElementData()
            s:SelectLastElementData(function(d) return d~=c end)
            local second=s:GetFirstSelectedElementData()
            local prev,j=s:SelectPreviousElementData()
            local toggled=s:ToggleSelectElementData(a)
            local match=s:SelectElementDataByPredicate(function(d) return d==b end)
            box:SetDataProvider(CreateDataProvider({b}))
            return J(not good and err:find("without an existing selection",1,true)~=nil,first,row==c,i,last,past,
                second==b,prev==a,j,toggled,match==b,s:HasSelection(),next(s.selections)==nil)
        end,client),"returned [true|true|true|3|true|nil|true|true|1|false|true|false|true]")
    end)
    test(label.."intrusive multiple selections follow provider order and stay on shared rows",function()
        T.eq(ok(9,function()
            local flags=SelectionBehaviorFlags
            local s,a,b,c,box=selectionList(flags.Intrusive,flags.MultiSelect)
            local frame={GetElementData=function() return c end}
            s:Select(frame)
            s:ToggleSelectElementData(a)
            local list=s:GetSelectedElementData()
            local selected=SelectionBehaviorMixin.IsIntrusiveSelected(frame)
            box:SetDataProvider(CreateDataProvider({c}))
            local kept=s:GetFirstSelectedElementData()
            s:Deselect(frame)
            local safe,result=pcall(SelectionBehaviorMixin.IsIntrusiveSelected,{})
            return J(#list,list[1]==a,list[2]==c,selected,kept==c,a.selected,c.selected,s:HasSelection(),safe and result==false)
        end,client),"returned [2|true|true|true|true|true|false|false|"..(client==ERA and "false" or "true").."]")
    end)
end

local function eventEditor()
    local box=Mixin(CreateFrame("EditBox"),EventEditBoxMixin)
    box.fontName,box.defaultFontName="GameFontHighlight","GameFontDisable"
    box:SetText("")
    box:OnLoad_Intrinsic()
    return box
end
for _, client in ipairs({ERA, FOREVER}) do
    local label="event edit gaps: "..(client==ERA and "era " or "forever ")
    test(label.."default text is distinct from user input, colors follow focus",function()
        T.eq(ok(9,function()
            local box=eventEditor()
            local font
            function box:SetFontObject(name) font=name end
            box:ApplyTextColor(CreateColor(1,0,0))
            box:ApplyDefaultText("Search")
            box:ApplyDefaultTextColor(CreateColor(0,1,0))
            box:ApplyTextColor(CreateColor(0,0,1))
            local before=J(box:GetText(),box:GetInputText(),box:IsDefaultTextDisplayed(),box:GetCursorPosition(),font,box:GetTextColor())
            box:SetFocus()
            box:OnEditFocusGained_Intrinsic()
            local focus=J(box:GetText(),box:ShouldDefault(""),box:IsDefaultTextDisplayed(),font,box:GetTextColor())
            box:SetText("Search")
            box:OnTextChanged_Intrinsic(true)
            box:ClearFocus()
            box:OnEditFocusLost_Intrinsic()
            local typed=J(box:GetInputText(),box:IsDefaultTextDisplayed())
            box:SetDefaultTextEnabled(false)
            box:ApplyText("")
            box:SetDefaultTextEnabled(true)
            local blank=box:GetText()
            box:TryApplyDefaultText()
            return J(before,focus,typed,blank,box:GetText(),box:IsDefaultTextDisplayed())
        end,client),"returned [Search||true|0|GameFontDisable|0|1|0|1||false|false|GameFontHighlight|0|0|1|1|Search|false||Search|true]")
    end)
    test(label.."focus transfer masks HasFocus only through the loss callback",function()
        T.eq(ok(9,function()
            local box=eventEditor()
            local log={}
            local function add(value) log[#log+1]=value end
            function box:ClearHighlightText() add("clear") end
            box:RegisterCallback(EventEditBoxMixin.Event.OnEditFocusGained,function(_,self)
                add(J(self==box,self:GetText(),self:ExpectedHasFocus()))
            end,log)
            box:RegisterCallback(EventEditBoxMixin.Event.OnEditFocusLost,function(_,self)
                add(J(self:GetText(),self:HasFocus(),self:ExpectedHasFocus(),self:GetInputText()))
            end,log)
            box:RegisterCallback(EventEditBoxMixin.Event.OnTextChanged,function(_,self,user)
                add(J(user,self.defaulted,self:GetInputText()))
            end,log)
            box:ApplyDefaultText("Hint")
            box:SetFocus()
            box:OnEditFocusGained_Intrinsic()
            box:SetText("text")
            box:OnTextChanged_Intrinsic(false)
            box:OnTextChanged_Intrinsic(true)
            box:SetText("")
            box:OnTextChanged_Intrinsic(true)
            box:OnEditFocusLost_Intrinsic()
            return J(table.concat(log,","),box:ExpectedHasFocus())
        end,client),"returned [true||true,false|true|,true|false|text,true|true|,clear,Hint|true|false||true]")
    end)
    test(label.."cursor caches unfocused metrics and key callbacks preserve arguments",function()
        T.eq(ok(9,function()
            local box=eventEditor()
            local log={}
            for _,key in ipairs({"MouseDown","CursorChanged","MouseUp","KeyDown","EnterPressed","TabPressed","EscapePressed"}) do
                local name="On"..key
                box:RegisterCallback(EventEditBoxMixin.Event[name],function(_,self,...)
                    assert(self==box)
                    log[#log+1]=J(key,self:HasFocus(),...)
                end,log)
            end
            box:SetFont("Fonts\\FRIZQT__.TTF",17,"OUTLINE")
            local initial=J(box:GetCursorOffset(),box:GetCursorHeight(),box:GetFontHeight())
            box:OnCursorChanged_Intrinsic(1,-2,3,4,"hidden")
            local cached=J(box:GetCursorOffset(),box:GetCursorHeight(),#log)
            box:OnMouseDown_Intrinsic("LeftButton")
            box:OnCursorChanged_Intrinsic(2,-6,4,7,"context")
            box:OnMouseUp_Intrinsic()
            box:OnKeyDown_Intrinsic("X")
            box:OnEnterPressed_Intrinsic()
            box:OnTabPressed_Intrinsic()
            box:OnEscapePressed_Intrinsic()
            return J(initial,cached,box:GetCursorOffset(),box:GetCursorHeight(),table.concat(log,","))
        end,client),"returned [0|0|17|OUTLINE|-2|4|0|-6|7|MouseDown|true,CursorChanged|true|2|-6|4|7|context,MouseUp|true,KeyDown|true|X,EnterPressed|true,TabPressed|true,EscapePressed|true]")
    end)
end

for _, client in ipairs({ERA, FOREVER}) do
    local label="buff frame gaps: "..(client==ERA and "era " or "forever ")
    test(label.."allocated buttons skip hidden rows and private anchors and clear stale state",function()
        T.eq(ok(9,function()
            local frame=Mixin(CreateFrame("Frame"),AuraFrameMixin)
            frame.maxAuras=2
            frame.AuraContainer=CreateFrame("Frame",nil,frame)
            function frame.AuraContainer:UpdateGridLayout(rows) self.rows=rows end
            local anchor={isAuraAnchor=true}
            frame.PrivateAuraAnchors={anchor}
            frame:AuraFrame_OnLoad()
            local first,second=unpack(frame.auraFrames)
            function frame:IsExpanded() return false end
            local row={auraType="Buff",index=1,texture=234,count=2,expirationTime=GetTime()+20,timeMod=2}
            frame.auraInfo={{hideUnlessExpanded=true},row}
            frame:UpdateAuraButtons()
            local before=J(#frame.AuraContainer.rows,first.hasValidInfo,first:GetFilter(),first.Icon:GetTexture(),
                first.Count:GetText(),first.timeLeft,second:IsShown(),anchor.hasValidInfo)
            row.expirationTime=0
            row.count=1
            frame:UpdateAuraButtons()
            local cleared=J(first:GetScript("OnUpdate")==nil,first.Count:IsShown(),first.timeLeft)
            frame:Update()
            return J(before,cleared,first:IsShown(),first.hasValidInfo)
        end,client),"returned [3|true|HELPFUL|234|2|10|false|nil|true|false|nil|false|false]")
    end)
    test(label.."unit events require a matching unit and nonempty change set",function()
        T.eq(ok(9,function()
            local f=Mixin(CreateFrame("Frame"),AuraFrameEventListenerMixin)
            local calls={}
            function f:Update(info) calls[#calls+1]=info and "delta" or "full" end
            function f:UpdateShownState() calls[#calls+1]="shown" end
            f:AuraFrameEventListener_OnLoad()
            f:AuraFrameEventListener_OnEvent("UNIT_AURA","vehicle",{isFullUpdate=true})
            f:AuraFrameEventListener_OnEvent("UNIT_AURA","player",{addedAuras={}})
            f:AuraFrameEventListener_OnEvent("UNIT_AURA","player",{updatedAuraInstanceIDs={2}})
            f:AuraFrameEventListener_OnEvent("PLAYER_ENTERING_WORLD")
            f:AuraFrameEventListener_OnEvent("PLAYER_IN_COMBAT_CHANGED")
            return J(PlayerFrame.unit,f:IsEventRegistered("UNIT_AURA"),table.concat(calls,","))
        end,client),"returned [player|true|"..(client==ERA and "full" or "delta")..",full,shown]")
    end)
    test(label.."packed player buffs and debuffs split and hidden buffs cross the warning threshold",function()
        T.eq(ok(9,function(ctx)
            ctx.character({auras={player={{instanceID=6,name="Shield",duration=120,expires=GetTime()+91,count=2,spellId=10},
                {instanceID=7,name="Curse",harmful=true,duration=10,expires=GetTime()+10,spellId=11}}}})
            local buff=Mixin(CreateFrame("Frame"),AuraFrameEditModeMixin,BuffFrameMixin)
            buff.maxAuras=5
            buff.CollapseAndExpandButton={IsEnabled=function() return true end}
            buff.ConsolidatedBuffs={IsEnabled=function() return false end}
            buff.isExpanded=false
            buff.hiddenBuffUpdatePeriod=.2
            local refreshed=0
            function buff:UpdateAuraButtons() refreshed=refreshed+1 end
            buff:UpdateAuras()
            local b=buff.auraInfo[1]
            local debuff=Mixin(CreateFrame("Frame"),AuraFrameEditModeMixin,DebuffFrameMixin)
            debuff.maxAuras=5
            debuff:UpdateAuras()
            local d=debuff.auraInfo[1]
            local initial=J(#buff.auraInfo,b.auraType,b.count,b.index,buff:HasHiddenBuffs(),#debuff.auraInfo,d.auraType,d.auraInstanceID)
            ctx.advance(1)
            buff:OnUpdate(.2)
            return J(initial,b.hideUnlessExpanded,refreshed,buff.numHideableBuffs,buff:GetScript("OnUpdate")==nil)
        end,client),"returned [1|Buff|2|1|true|1|Debuff|"..(client==ERA and "nil" or 7).."|false|1|0|true]")
    end)
    test(label.."collapse control moves the container and updates visible status",function()
        T.eq(ok(9,function()
            local f=Mixin(CreateFrame("Frame"),BuffFrameMixin)
            local c=CreateFrame("Frame",nil,f)
            f.AuraContainer=c
            c.isHorizontal,c.addIconsToRight=true,true
            local b=CreateFrame("CheckButton",nil,f)
            f.CollapseAndExpandButton=b
            function b:IsEnabled() return true end
            function b:UpdateOrientation() self.changed=true end
            f.ConsolidatedBuffs=CreateFrame("Frame",nil,f)
            function f.ConsolidatedBuffs:ShouldShow() return false end
            f.numHideableBuffs=2
            f.isExpanded=true
            f:UpdateAuraContainerAnchor()
            f:RefreshConsolidationFrameVisibility()
            local p,r,q=c:GetPoint()
            return J(p,r==b,q,b.orientation,b.expandDirection,b.changed,b:GetChecked(),f.ConsolidatedBuffs:IsShown())
        end,client),"returned [TOPLEFT|true|TOPRIGHT|0|1|true|true|false]")
    end)
    test(label.."layout caches anchors, scales the visible grid and reorients labels",function()
        T.eq(ok(9,function()
            local f=Mixin(CreateFrame("Frame"),AuraFrameMixin)
            local container=Mixin(CreateFrame("Frame",nil,f),AuraContainerMixin)
            f.ignoreDisabledAurasForSize=true
            container.isHorizontal,container.addIconsToRight=true,true
            container.iconScale,container.iconStride,container.iconPadding=2,3,2
            local rows={}
            for i=1,3 do
                rows[i]=CreateFrame("Button",nil,container,"AuraButtonTemplate")
                rows[i].hasValidInfo=i~=2
            end
            container:UpdateGridLayout(rows,true)
            local anchor=container.currentGridLayoutInfo.anchor
            local initial=J(f:GetWidth(),f:GetHeight(),rows[1]:GetWidth(),(rows[1].Duration:GetPoint()))
            container.isHorizontal=false
            container:UpdateGridLayout(rows,true)
            return J(initial,anchor==container.currentGridLayoutInfo.anchor,f:GetWidth(),f:GetHeight(),(rows[1].Duration:GetPoint()))
        end,client),"returned [128|84|30|TOP|true|124|128|LEFT]")
    end)
end

for _,client in ipairs({ERA,FOREVER}) do
    local label="plate preview gaps: "..(client==ERA and "era " or "forever ")
    test(label.."show and hide reuse the driver pool and detach preview overrides",function()
        T.eq(ok(9,function()
            local driver=NamePlateDriverFrame
            local token=NamePlateConstants.PREVIEW_UNIT_TOKEN
            local icon=100
            IconDataProviderMixin.GetRandomIcon=function() icon=icon+1; return icon end
            local panel=CreateFrame("Frame",nil,UIParent,"NamePlatePreviewTemplate")
            local plate=panel.NamePlate
            plate:OnShow()
            local unit=plate.UnitFrame
            plate:OnShow()
            local before=J(driver:GetNamePlateForUnit(token)==plate,driver.pools:GetNumActive(),unit.unit,plate.previewIconTexture,icon,
                unit.AurasFrame.explicitAuraList:Size(),unit.AurasFrame.explicitPlayerAurasSetting,unit.AurasFrame.explicitAurasFrameShown)
            plate:Hide()
            plate:OnHide()
            local after=J(driver:IsScriptNamePlateRegistered(token),driver.pools:GetNumActive(),plate.UnitFrame==nil,
                unit.AurasFrame.explicitAuraList==nil,unit.UpdateNameOverride==nil,plate:GetPreviewText()==PREVIEW)
            plate:Show()
            local reused=plate.UnitFrame==unit
            plate:Hide()
            return J(before,after,reused,driver.pools:GetNumActive())
        end,client),"returned [true|1|player|101|107|6|false|true|false|0|true|true|true|true|true|0]")
    end)
    test(label.."explicit classifications, friendly and hostile labels, threat and simulated cast",function()
        T.eq(ok(9,function()
            local panel=CreateFrame("Frame",nil,UIParent,"NamePlatePreviewTemplate")
            local p=panel.NamePlate
            p:OnShow()
            local u=p.UnitFrame
            p:OnNamePlateInfoChanged()
            local elite=u.ClassificationFrame.explicitClassification
            p:ToggleEnemyNPCAuraDisplay()
            local hostile=panel.Preview:GetText()==UNIT_NAMEPLATES_PREVIEW_ENEMY_NPC
            p:ToggleEnemyPlayerAuraDisplay()
            local enemy=panel.Preview:GetText()==UNIT_NAMEPLATES_PREVIEW_ENEMY_PLAYER
            p:ToggleFriendlyPlayerAuraDisplay()
            local friendly=panel.Preview:GetText()==UNIT_NAMEPLATES_PREVIEW_FRIENDLY_PLAYER
            p:ToggleSimplifiedType(Enum.NamePlateSimplifiedType.FriendlyNpc)
            local npc=panel.Preview:GetText()==UNIT_NAMEPLATES_PREVIEW_FRIENDLY_NPC
            p:ToggleSimplifiedType(Enum.NamePlateSimplifiedType.Minion)
            local minion=u.explicitIsMinion
            p:OnNamePlateThreatDisplayChanged()
            local threat=J(u.explicitIsMinion==nil,u.explicitThreatSituation,u.explicitAggroFlash,
                panel.Preview:GetText()==UNIT_NAMEPLATES_PREVIEW_ENEMY_NPC)
            local bar=u.CastBarsContainer.castBar
            p:ShowPreviewNamePlateCastBar()
            local cast=J(bar.casting,bar.maxValue,bar.Text:GetText()==UNIT_NAMEPLATES_SPELL_NAME_PREVIEW)
            p:HidePreviewNamePlateCastBar()
            local hidden=not bar:IsShown()
            p:OnHide()
            p:ShowPreviewNamePlateCastBar()
            return J(elite,hostile,enemy,friendly,npc,minion,threat,cast,hidden)
        end,client),"returned [elite|true|true|true|true|true|true|3|true|true|true|3|true|true]")
    end)
end

for _,client in ipairs({ERA,FOREVER}) do
    local label="icon provider gaps: "..(client==ERA and "era " or "forever ")
    test(label.."spellbook icons drive preview casts and auras without a supplied provider",function()
        T.eq(ok(9,function(ctx)
            ctx.character({spellbook={tabs={{spells={{id=71,icon=33221},{id=72,icon=33221}}}}}})
            local t=IconDataProviderIconType
            local p=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.Spellbook,true)
            local initial=J(p:GetNumIcons(),p:GetIconByIndex(2),p:GetIndexOfIcon(33221),p:GetRandomIcon())
            p:SetIconTypes({t.Item})
            local onlyItems=J(p:GetNumIcons(),p:ShouldShowExtraIcons())
            p:SetIconTypes()
            local panel=CreateFrame("Frame",nil,UIParent,"NamePlatePreviewTemplate")
            local plate=panel.NamePlate
            plate:OnShow()
            plate:ShowPreviewNamePlateCastBar()
            local unit=plate.UnitFrame
            local preview=J(plate.previewIconTexture,unit.CastBarsContainer.castBar.Icon:GetTexture(),
                unit.AurasFrame.explicitAuraList[6].icon)
            plate:OnHide()
            return J(initial,onlyItems,p:GetNumIcons(),preview)
        end,client),"returned [2|33221|2|33221|1|false|2|33221|33221|33221]")
    end)
    test(label.."measured macro icon lists feed the full picker",function()
        T.eq(ok(9,function()
            local spells,items={},{}
            GetLooseMacroIcons(spells)
            GetLooseMacroItemIcons(items)
            GetMacroIcons(spells)
            GetMacroItemIcons(items)
            local p=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.None,false)
            local check=J(p:GetNumIcons()==1+#spells+#items,p:GetIconByIndex(2)==tonumber(spells[1]),
                p:GetIconByIndex(#spells+2)==tonumber(items[1]))
            p:Release()
            return check
        end,client),"returned [true|true|true]")
    end)
    test(label.."flyout slots skip unknown spells and add talent icons",function()
        T.eq(ok(9,function()
            local function item(i) return i==1 and "FLYOUT" or "FUTURESPELL",14 end
            local function icon(i) return i+100 end
            if GetSpellTabInfo then
                GetNumSpellTabs=function() return 1 end
                GetSpellTabInfo=function() return "Test",1,0,2 end
                GetSpellBookItemInfo,GetSpellBookItemTexture=item,icon
                GetSpellTexture=function(id) return id+200 end
                GetNumTalents=function(i) return i==1 and 1 or 0 end
            else
                C_SpellBook.GetNumSpellBookSkillLines=function() return 1 end
                C_SpellBook.GetSpellBookSkillLineInfo=function() return {itemIndexOffset=0,numSpellBookItems=2} end
                C_SpellBook.GetSpellBookItemType,C_SpellBook.GetSpellBookItemTexture=item,icon
                C_Spell.GetSpellTexture=function(id) return id+200 end
            end
            C_SpecializationInfo.GetTalentInfo=function() return {icon=333} end
            GetFlyoutInfo=function() return "Test",nil,2,true end
            GetFlyoutSlotInfo=function(_,i) return i,nil,i==2 end
            local p=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.Spellbook,true)
            return J(p:GetNumIcons(),p:GetIndexOfIcon(101)~=nil,p:GetIndexOfIcon(102)==nil,
                p:GetIndexOfIcon(201)==nil,p:GetIndexOfIcon(202)~=nil,p:GetIndexOfIcon(333)~=nil)
        end,client),"returned [4|true|true|true|true|true]")
    end)
    test(label.."requested icon order, loose textures, file IDs and shared cache lifetime",function()
        T.eq(ok(9,function()
            local t=IconDataProviderIconType
            local loads=0
            GetLooseMacroIcons=function(list) list[#list+1]="SPELL_TEST" end
            GetLooseMacroItemIcons=function(list) list[#list+1]="123" end
            GetMacroIcons=function(list) loads=loads+1; list[#list+1]=789 end
            GetMacroItemIcons=function(list) list[#list+1]="ITEM_TEST" end
            local p=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.None,false,{t.Item,t.Spell})
            local q=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.None,false,{t.Spell})
            local initial=J(p:GetNumIcons(),p:GetIndexOfIcon(134400),p:GetIconForSaving(1),p:GetIconByIndex(2),
                p:GetIconForSaving(3),p:GetIconByIndex(4),p:GetIndexOfIcon(789),p:GetIconByIndex(6))
            p:Release()
            local retained=J(q:GetNumIcons(),q:GetIconForSaving(2),loads)
            q:Release()
            local cleared=q:GetNumIcons()
            q:Init(IconDataProviderExtraType.None,false)
            local refreshed=q:GetIconForSaving(2)
            q:Release()
            return J(initial,retained,cleared,refreshed,loads)
        end,client),"returned [5|1|INV_MISC_QUESTIONMARK|123|ITEM_TEST|INTERFACE\\ICONS\\SPELL_TEST|5|nil|3|SPELL_TEST|1|1|SPELL_TEST|2]")
    end)
    test(label.."equipment and visible transmog extras are unique, empty icon pools stay distinct",function()
        T.eq(ok(9,function(ctx)
            ctx.character({equipment={[1]={id=12640,texture=133070},[5]={id=12641,texture=133070}}})
            local types=IconDataProviderExtraType
            local p=CreateAndInitFromMixin(IconDataProviderMixin,types.Equipment,true)
            local equipped=J(p:GetNumIcons(),p:GetIconForSaving(2))
            p:SetIconTypes({IconDataProviderIconType.Spell})
            local hidden=p:GetNumIcons()
            TransmogFrame=CreateFrame("Frame")
            function TransmogFrame:GetViewedOutfitIcons() return {111,111} end
            TransmogFrame:Hide()
            local q=CreateAndInitFromMixin(IconDataProviderMixin,types.Transmog,true)
            local empty=J(q:GetNumIcons(),(q:GetRandomIcon())==q:GetIconByIndex(1))
            TransmogFrame:Show()
            q:Init(types.Transmog,true)
            return J(equipped,hidden,empty,q:GetNumIcons(),q:GetIconForSaving(2))
        end,client),"returned [2|133070|1|1|"..(client==ERA and "false" or "true").."|2|111]")
    end)
end
test("icon provider gaps: forever wrapping skips the placeholder in both directions",function()
    T.eq(ok(9,function()
        local p=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.None,true)
        local only=p:GetIconByWrappedIndex(5)==p:GetIconByIndex(1)
        p.extraIconType=IconDataProviderExtraType.Spellbook
        p.extraIcons={100,200,300}
        return J(only,p:GetIconByWrappedIndex(1),p:GetIconByWrappedIndex(5),p:GetIconByWrappedIndex(-1))
    end,FOREVER),"returned [true|300|100|100]")
end)

local function sceneCamera()
    local c={clicks=0,wheels=0,activated=0,deactivated=0}
    function c:SetOwningScene(scene) self.scene=scene end
    function c:OnActivated() self.activated=self.activated+1 end
    function c:OnDeactivated() self.deactivated=self.deactivated+1 end
    function c:OnMouseDown(button) self.clicks=self.clicks+1 end
    function c:OnMouseUp(button) self.clicks=self.clicks+1 end
    function c:OnMouseWheel(delta) self.wheels=self.wheels+delta end
    function c:AdjustYaw(a,b,inc) self.yaw=J(a,b,inc) end
    function c:OnUpdate(dt) self.elapsed=dt end
    function c:SynchronizeCamera() self.synced=true end
    function c:SetRightMouseButtonXMode(value,force) self.panX=force and value end
    function c:SetRightMouseButtonYMode(value,force) self.panY=force and value end
    function c:GetCameraType() return self.kind end
    function c:ApplyFromModelSceneCameraInfo(info,transition,modification)
        self.kind,self.transition,self.modification=info.cameraType,transition,modification
    end
    return c
end
for _,client in ipairs({ERA,FOREVER}) do
    local label="model scene gaps: "..(client==ERA and "era " or "forever ")
    test(label.."camera ownership, activation, yaw direction and input variants",function()
        T.eq(ok(9,function()
            local function run(template)
                local scene=CreateFrame("ModelScene",nil,UIParent,template)
                local cam=sceneCamera()
                scene:AddCamera(cam)
                scene:OnMouseDown("LeftButton")
                local down=scene:IsLeftMouseButtonDown()
                scene:OnMouseUp("LeftButton")
                scene:OnMouseWheel(2)
                return J(down,scene:IsLeftMouseButtonDown(),cam.clicks,cam.wheels)
            end
            local s=CreateFrame("ModelScene",nil,UIParent,"ModelSceneMixinTemplate")
            local a,b=sceneCamera(),sceneCamera()
            s:AddCamera(a)
            s:AddCamera(b)
            s:SetActiveCamera(b)
            s:SetActiveCamera(b)
            s:AdjustCameraYaw("left",.2)
            s:OnUpdate(.3)
            s:StopCameraYaw()
            s:SynchronizeActiveCamera()
            local before=J(a.scene==s,a.activated,a.deactivated,b.activated,b.yaw,b.elapsed,b.synced,s.yawDirection)
            s:ReleaseAllCameras()
            return J(before,b.deactivated,b.scene==nil,s:HasActiveCamera(),run("ModelSceneMixinTemplate"),
                run("NoZoomModelSceneMixinTemplate"),run("NoCameraControlModelSceneMixinTemplate"))
        end,client),"returned [true|1|1|1|-1|-1|0.2|0.3|true|nil|1|true|false|true|false|2|2|true|false|2|0|false|false|0|0]")
    end)
    test(label.."actor normalization waits for loading and releases callbacks",function()
        T.eq(ok(9,function()
            local actor=CreateFromMixins(ModelSceneActorMixin)
            local count=0
            function actor:IsLoaded() return self.loaded end
            function actor:GetActiveBoundingBox() return 0,0,0,.9984,1.121,4.236 end
            function actor:SetScale(scale) self.scale=scale end
            actor:SetRequestedScale(3)
            actor:SetNormalizedScaleAggressiveness(.5)
            actor:SetOnSizeChangedCallback(function(a) assert(a==actor); count=count+1 end)
            actor:SetOnModelLoadedCallback(function(a) assert(a==actor); count=count+10 end)
            actor:OnUpdate()
            local waiting=actor.scaleDirty
            actor.loaded=true
            actor:OnModelLoaded()
            actor:OnUpdate()
            actor:SetRequestedScale(3)
            actor:OnUpdate()
            actor:OnReleased()
            return J(waiting,actor.scale,count,actor.scaleDirty,actor:GetOnModelLoadedCallback()==nil,actor:GetOnSizeChangedCallback()==nil)
        end,client),"returned [true|2|11|nil|true|true]")
    end)
    test(label.."stock orbit camera accepts fixture coordinates and pooled releases clear actor records",function()
        T.eq(ok(9,function(ctx)
            ctx.state({modelInfo={scenes={{modelSceneType=1,modelCameraIDs={1},modelActorsIDs={1}}},
                actors={{modelActorID=1,position={x=1,y=1,z=1},yaw=0,pitch=0,roll=0,scriptTag="player"}},
                cameras={{cameraType="OrbitCamera",target={x=1,y=2,z=3},zoomedTargetOffset={x=0,y=0,z=2},
                    yaw=0,pitch=0,roll=0,zoomedYawOffset=0,zoomedPitchOffset=0,zoomedRollOffset=0,
                    minZoomDistance=4,maxZoomDistance=12,zoomDistance=8,flags=0}}}})
            local s=CreateFrame("ModelScene",nil,UIParent,"ModelSceneMixinTemplate")
            s:SetFromModelSceneID(1,nil,true)
            local c=s:GetActiveCamera()
            local prev=J(c:GetCameraType(),s:GetNumActiveActors(),c:GetTarget())
            local a=s:CreateActorFromScene(1)
            local before=ctx.state().modelInfo.activeActors[a]
            s:ReleaseActor(a)
            return J(prev,before,ctx.state().modelInfo.activeActors[a]==nil,s:GetActorByTag("player")==nil,s:GetNumActiveActors())
        end,client),"returned [OrbitCamera|0|1|2|3|1|true|true|0]")
    end)
    test(label.."player fallback, rider scaling, delayed animation and projected drop shadows",function()
        T.eq(ok(9,function(ctx)
            local s=CreateFrame("ModelScene",nil,UIParent,"ModelSceneMixinTemplate")
            local a,log={},{}
            function a:SetModelByUnit(unit) self.unit=unit end
            function a:SetRequestedScale(scale) self.scale=scale end
            function a:SetAnimation(_,_,speed) log[#log+1]=tostring(speed) end
            function a:GetPosition() return 2,4,6 end
            function a:GetScale() return self.scale end
            function s:Project3DPointTo2D(x,y,z) return x,y,1 end
            s.tagToActor["player-rider"]=a
            local mount={CalculateMountScale=function() return 2 end}
            function mount:AttachToMount(rider,id,kit) self.ok=rider==a and id==4 and kit==7 end
            local fallback=s:GetPlayerActor(nil,false,"Orc",2)==a
            s:AttachPlayerToMount(mount,4,false,false,7)
            s:AddOrUpdateDropShadow(a,2)
            local shadow=s:GetOrAcquireDropShadow(a)
            s:ShowAndAnimateActors({["player-rider"]={startDelay=1,duration=2,speed=3}},function() log[#log+1]="done" end)
            ctx.advance(1)
            ctx.advance(2)
            return J(fallback,a.unit,a.scale,mount.ok,shadow:IsShown(),shadow:GetScale(),table.concat(log,","))
        end,client),"returned [true|player|0.5|true|true|2|0,3,0,done]")
    end)
    test(label.."transition reuses tagged actors and cameras and removes unmatched actors",function()
        T.eq(ok(9,function(ctx)
            local function actor(id,tag)
                return {scriptTag=tag,modelActorID=id,modelActorDisplayID=9,position={x=1,y=2,z=3},yaw=0,pitch=0,roll=0}
            end
            ctx.state({modelInfo={scenes={
                [1]={modelSceneType=1,modelCameraIDs={1},modelActorsIDs={1,2}},
                [2]={modelSceneType=1,modelCameraIDs={2},modelActorsIDs={3}},
                [3]={modelSceneType=1,modelCameraIDs={},modelActorsIDs={}}},
                actors={actor(1,"player"),actor(2,"other"),actor(3,"player")},
                displays={[9]={scale=2,alpha=.5,animation=0,animationVariation=0,animSpeed=1}},
                cameras={{scriptTag="main",cameraType="TestCamera"},{scriptTag="main",cameraType="TestCamera"}}}})
            CameraRegistry:AddCameraFactory("TestCamera",sceneCamera)
            local s=CreateFrame("ModelScene",nil,UIParent,"PanningModelSceneMixinTemplate")
            s:SetFromModelSceneID(1)
            local p,c=s:GetActorByTag("player"),s:GetCameraByTag("main")
            local before=J(s:GetNumActiveActors(),p:GetRequestedScale(),math.floor(p:GetAlpha()*255+.5),s:GetActiveCamera()==c)
            s:TransitionToModelSceneID(2,5,6)
            s:TransitionToModelSceneID(3)
            local reset=false
            s:SetResetCallback(function(scene) reset=scene==s end)
            s:Reset()
            local after=J(s:GetNumActiveActors(),s:GetActorByTag("other")==nil,s:GetActorByTag("player")==p,
                s:GetCameraByTag("main")==c,c.transition,c.modification,c.panX==ORBIT_CAMERA_MOUSE_PAN_HORIZONTAL,
                c.panY==ORBIT_CAMERA_MOUSE_PAN_VERTICAL,ctx.state().modelInfo.activeScenes[s],reset)
            s:ClearScene()
            return J(before,after,s:GetNumActiveActors(),s:HasActiveCamera(),s:GetModelSceneID()==nil,ctx.state().modelInfo.activeScenes[s]==nil)
        end,client),"returned [2|2|128|true|1|true|true|true|5|6|true|true|2|true|0|false|true|true]")
    end)
end

local function talentButtonFixture(mixin,template)
    local node={type=Enum.TraitNodeType.Tiered,isVisible=true,isAvailable=true,meetsEdgeRequirements=true,
        canPurchaseRank=true,canRefundRank=true,ranksPurchased=1,activeRank=1,currentRank=1,maxRanks=2,
        activeEntry={entryID=11},entryIDs={11,12}}
    local owner={log={}}
    function owner:GetButtonAnimationStates() return {} end
    function owner:GetAndCacheNodeInfo() return node end
    function owner:GetAndCacheEntryInfo(id) return {type=Enum.TraitNodeEntryType.SpendCircle,definitionID=id+10,entryCost={{ID=1,amount=2}}} end
    function owner:GetAndCacheDefinitionInfo(id) return {overrideName="Def"..id,spellID=id,overrideIcon=100+id} end
    function owner:GetNodeCost() return {{ID=1,amount=3}} end
    function owner:CanAfford(cost) return cost[1].amount<=5 end
    function owner:IsInspecting() return not not self.inspect end
    function owner:IsLocked() return false end
    function owner:ShouldShowConfirmation() return self.confirm end
    function owner:ShouldHideSingleRankNumbers() return false end
    function owner:UpdateButtonFrameLevel(b) self.offset=b.frameLevelOffset end
    function owner:OnButtonNodeIDSet(_,old,id) self.from,self.to=old,id end
    function owner:OnButtonUpdateNodeInfo(id) self.updated=id end
    function owner:MarkEdgesDirty(b) self.dirty=b end
    function owner:PlaySelectSoundForButton() table.insert(self.log,"sound+") end
    function owner:PlayDeselectSoundForButton() table.insert(self.log,"sound-") end
    function owner:PurchaseRank(id) table.insert(self.log,"buy"..id) end
    function owner:RefundRank(id) table.insert(self.log,"sell"..id) end
    function owner:SetSelection(id,to,from) table.insert(self.log,J(id,to,from)) end
    function owner:UpdateSelections(_,allow,id) self.allowed,self.selection=allow,id end
    local b=CreateFrame("Button",nil,UIParent,template)
    if not template then
        Mixin(b,TalentDisplayMixin)
        b.Icon=b:CreateTexture()
        b.SpendText=b:CreateFontString()
    end
    Mixin(b,mixin)
    b.spendTextShadows={b:CreateFontString()}
    b:Init(owner)
    b:SetNodeID(42,true)
    return b,node,owner
end
for _,client in ipairs({ERA,FOREVER}) do
    local label="talent button gaps: "..(client==ERA and "era " or "forever ")
    test(label.."template precedence, icon and positioning helpers",function()
        T.eq(ok(9,function()
            local u,t,f=TalentButtonUtil,Enum.TraitNodeEntryType,Enum.TraitNodeFlag
            local n={type=Enum.TraitNodeType.Selection,flags=bit.bor(f.ShowMultipleIcons,f.ShowExpandedSelection)}
            local expanded=J(u.GetTemplateForTalentType(n,t.SpendSquare),u.GetSpecializedMixin(n)==TalentButtonSelectExpandedButtonMixin)
            n.flags=f.ShowMultipleIcons
            local split=J(u.GetTemplateForTalentType(n),u.GetSpecializedMixin(n)==TalentButtonSplitSelectMixin)
            n.type,n.flags=Enum.TraitNodeType.Tiered,f.ShowTierTrack
            local cap=u.GetTemplateForTalentType(n,t.SpendCapstoneSquare)
            local info={overrideIcon=123}
            local icons=J(J(u.CalculateIconTextureFromInfo(info,{iconElementID="atlas"})),J(u.CalculateIconTextureFromInfo(info)))
            local b=CreateFrame("Button")
            b:SetPoint("CENTER",UIParent,"CENTER")
            u.ApplyPosition(b,{GetPanOffset=function() return 3,5 end},150,270)
            local _,_,_,x,y=b:GetPoint()
            local state=u.BaseVisualState
            return J(expanded,split,cap,icons,x,y,u.GetHoverAlphaForVisualStyle(state.Locked),
                u.GetColorForBaseVisualState(state.Normal)==GREEN_FONT_COLOR)
        end,client),"returned [TalentButtonSelectExpandedTemplate|true|TalentButtonChoiceTemplate|true|TalentButtonCapstoneWithTrackSquareTemplate|atlas|true|123|false|12|-22|0.4|"..
            (client==ERA and "false" or "true").."]")
    end)
    test(label.."tiered costs and entry updates drive ranks, visual precedence and hidden hit targets",function()
        T.eq(ok(9,function()
            local b,n,f=talentButtonFixture(TalentButtonSpendMixin)
            b:FullUpdate()
            local start=J(b:GetNodeID(),b:GetEntryID(),b:GetDefinitionID(),b:GetName(),b:GetActiveIcon(),b:GetTraitCurrenciesCost()[1].amount,
                b.SpendText:GetText(),b.spendTextShadows[1]:GetText(),b:GetVisualState(),f.dirty==b,f.to,f.updated,f.offset)
            n.activeRank=2
            local maxed=b:CalculateVisualState()
            n.isDisplayError=true
            local err=b:CalculateVisualState()
            n.meetsEdgeRequirements=false
            local invalid=b:CalculateVisualState()
            n.subTreeID=5
            b:UpdateVisualState()
            local result=J(start,maxed,err,invalid,b:GetVisualState(),b:GetAlpha(),b:IsShown(),f.offset)
            b:OnRelease()
            return J(result,b:GetVisualState()==nil,b:GetEntryInfo()==nil)
        end,client),"returned [42|11|21|Def21|121|5|1|1|5|true|42|42|2|6|9|8|7|0|true|0|true|true]")
    end)
    test(label.."stock circle template receives the entry and updates its art",function()
        T.eq(ok(9,function()
            local b,n,f=talentButtonFixture(TalentButtonSpendMixin,"TalentButtonCircleTemplate")
            n.type=Enum.TraitNodeType.Single
            b:FullUpdate()
            return J(b:GetTalentFrame()==f,b:GetEntryID(),b:GetSpellID(),b:GetActiveIcon(),b:GetVisualState(),b.SpendText:GetText())
        end,client),"returned [true|11|21|121|5|1]")
    end)
    test(label.."tooltip ranks use copies and emit conditions before edge errors",function()
        T.eq(ok(9,function()
            local b,n,f=talentButtonFixture(TalentButtonSpendMixin)
            n.activeEntry.rank=1
            n.nextEntry={entryID=12,rank=2}
            n.ranksIncreased=2
            n.conditionIDs,n.groupIDs={20},{30}
            local log={}
            function f:AddConditionsToTooltip(_,conditions,spacer,groups)
                log[#log+1]=J(conditions[1],spacer,groups and groups[1])
            end
            function f:AddEdgeRequirementsToTooltip(_,id) log[#log+1]=tostring(id) end
            b:AddTooltipErrors(GameTooltip)
            local info=b:GetTooltipEntryInfo()
            return J(info.currEntryInfo.rank,info.nextEntryInfo.rank,n.activeEntry.rank,n.nextEntry.rank,table.concat(log,","))
        end,client),"returned [3|4|1|2|20|true|"..(client==ERA and "nil" or "30")..",42]")
    end)
    test(label.."spending respects confirmation, inspection and refund eligibility",function()
        T.eq(ok(9,function()
            local b,n,f=talentButtonFixture(TalentButtonSpendMixin)
            f.inspect=true
            b:OnClick("LeftButton")
            f.inspect=false
            b:OnClick("LeftButton")
            f.confirm=true
            b:OnClick("LeftButton")
            b:OnClick("RightButton")
            n.ranksPurchased=0
            b:OnClick("RightButton")
            return table.concat(f.log,",")
        end,client),"returned [sound+,buy42,buy42,sound-,sell42]")
    end)
    test(label.."choice changes update cached definitions and defer pending confirmations",function()
        T.eq(ok(9,function()
            local b,n,f=talentButtonFixture(TalentButtonSelectMixin)
            local initial=J(f.allowed,f.selection,b:GetSelectedEntryID(),b:GetSpellID())
            b:SetSelectedEntryID(12)
            b:SetSelectedEntryID(12)
            f.confirm=true
            b:SetSelectedEntryID(11)
            local changed=J(b:GetSelectedEntryID(),b:GetName())
            f.confirm=false
            b:OnClick("RightButton")
            return J(initial,changed,b:HasSelectedEntryID(),b:GetSelectedDefinitionInfo()==nil,table.concat(f.log,","))
        end,client),"returned [true|11|11|21|12|Def22|false|true|sound+,42|12|11,42|11|12,sound-,42|nil|12]")
    end)
end

local function talentChoiceFixture()
    local b,n,f=talentButtonFixture(TalentButtonSelectMixin)
    local get=f.GetAndCacheEntryInfo
    function f:GetAndCacheEntryInfo(id)
        local e=get(self,id)
        e.isAvailable,e.maxRanks=true,2
        return e
    end
    function f:GetSpecializedSelectionChoiceMixin(entry,kind) return TalentButtonUtil.GetSpecializedChoiceMixin(entry,kind) end
    function f:AcquireTalentDisplayFrame(kind,special,large)
        return Mixin(CreateFrame("Button",nil,UIParent,TalentButtonUtil.GetTemplateForTalentType(nil,kind,large)),special)
    end
    function f:ReleaseTalentDisplayFrame(button) button:Hide(); self.released=(self.released or 0)+1 end
    local frame=CreateFrame("Frame",nil,UIParent,"TalentSelectionChoiceFrameTemplate")
    frame:Hide()
    frame:SetTalentFrame(f)
    frame:SetSelectionOptions(b,n.entryIDs,true,11,f:GetNodeCost())
    frame:Show()
    return frame,b,n,f
end
for _,client in ipairs({ERA,FOREVER}) do
    local label="talent choice gaps: "..(client==ERA and "era " or "forever ")
    test(label.."template builds, refreshes and releases choices and handles outside clicks",function()
        T.eq(ok(9,function()
            local frame,b,n,f=talentChoiceFixture()
            local a,c=unpack(frame.selectionFrameArray)
            local start=J(frame:GetSelectionCount(),a:GetParent()==frame,c.layoutIndex,a:GetSpellID(),c:GetSpellID(),
                a.SpendText:GetText(),c.SpendText:GetText(),c:GetCombinedCost()[1].amount,c:CanAffordChoice())
            frame:UpdateSelectionOptions(false,12,{{ID=1,amount=4}})
            local update=J(a:CalculateSpendText(),c.isCurrentSelection,c:CanAffordChoice(),c:CanSelectChoice())
            frame:SetSelectionOptions(b,{11,12,13,14,15,16},true,11,f:GetNodeCost())
            local layout=J(f.released,frame:GetHorizontalSelectionPositionForIndex(1),frame:GetHorizontalSelectionPositionForIndex(3),
                frame:GetHorizontalSelectionPositionForIndex(5),frame:GetHorizontalSelectionPositionForIndex(6),frame:IsEventRegistered("GLOBAL_MOUSE_UP"))
            frame:OnEvent("GLOBAL_MOUSE_UP")
            return J(start,update,layout,frame:IsShown(),frame:IsEventRegistered("GLOBAL_MOUSE_UP"))
        end,client),"returned [2|true|2|21|22|1|0|5|true||true|false|false|2|1|2|3|3|true|false|false]")
    end)
    test(label.."buy current, block inspection, select alternate and refund",function()
        T.eq(ok(9,function()
            local frame,b,n,f=talentChoiceFixture()
            local a,c=unpack(frame.selectionFrameArray)
            a:OnClick("LeftButton")
            f.inspect=true
            c:OnClick("LeftButton")
            local before=J(frame:IsShown(),b:GetSelectedEntryID(),a:CanRefundRank(),c:CalculateVisualState()==TalentButtonUtil.BaseVisualState.Disabled)
            f.inspect=false
            c:OnClick("LeftButton")
            local after=J(frame:IsShown(),b:GetSelectedEntryID(),c:CanRefundRank())
            frame.dialogStyle=false
            frame:Show()
            c:OnClick("RightButton")
            return J(before,after,b:HasSelectedEntryID(),frame:IsShown(),table.concat(f.log,","))
        end,client),"returned [true|11|false|true|false|12|true|false|true|sound+,buy42,sound+,42|12|11,sound-,42|nil|12]")
    end)
    test(label.."alternate ranks are independent of active entry, gated and error states",function()
        T.eq(ok(9,function()
            local frame,b,n,f=talentChoiceFixture()
            local a,c=unpack(frame.selectionFrameArray)
            n.entryIDToRanksIncreased={[12]=2}
            n.activeEntry.rank=1
            local active=a:GetTooltipEntryInfoInternal()
            active.currEntryInfo.rank=4
            local alt,extra=c:GetTooltipEntryInfoInternal()
            a.entryInfo.isDisplayError=true
            b.visualState=TalentButtonUtil.BaseVisualState.Gated
            frame:UpdateVisualState()
            local shown=J(n.activeEntry.rank,alt.currEntryInfo.entryID,alt.currEntryInfo.rank,alt.ranksPurchased,extra,c.SpendText:GetText(),
                a:GetVisualState()==TalentButtonUtil.BaseVisualState.DisplayError,c:GetVisualState()==b.visualState)
            function f:AddCostToTooltip(_,cost) self.amount=cost[1].amount end
            c:AddTooltipCost(GameTooltip)
            return J(shown,f.amount)
        end,client),"returned [1|12|0|0|2|2|true|true|5]")
    end)
end

for _,client in ipairs({ERA,FOREVER}) do
    local label="action button gaps: "..(client==ERA and "era " or "forever ")
    test(label.."small button initializes icon, overlays, cooldown and grid flags",function()
        T.eq(ok(9,function()
            local b=CreateFrame("CheckButton","CTSmallAction",UIParent,"SmallActionButtonTemplate")
            b:SetAttribute("showgrid",2)
            local grid=b:GetShowGrid()
            b:SetAttribute("showgrid",0)
            local _,target,_,x,y=b.cooldown:GetPoint(1)
            return J(b.NormalTexture:GetWidth(),b.AutoCastOverlay:GetWidth(),b.IconMask:GetWidth(),grid,b:GetShowGrid(),
                b.cooldown:GetNumPoints(),target==b.icon,x,y)
        end,client),"returned [35|"..(client==ERA and "26" or "31").."|45|true|false|2|true|1.7|-1.7]")
    end)
    test(label.."template follows action page, clears stale icon and unregisters slot watchers",function()
        T.eq(ok(9,function(ctx)
            ctx.character({actionbars={[1]={type="spell",id=78,texture=12345,count=7,current=true}}})
            local b=CreateFrame("CheckButton","CTAction",UIParent,"ActionBarButtonTemplate")
            b:SetID(1)
            b:OnEvent("UPDATE_BINDINGS")
            local old=J(b:GetPagedID(),b:HasAction(),b:MatchesActiveButtonSpellID(78),b.icon:GetTexture(),b.Count:GetText(),
                b:GetChecked(),b.bindingAction,b:GetAttribute("typerelease"))
            local w=ActionBarButtonUsableWatcherFrame
            w:OnEvent("ACTION_USABLE_CHANGED",{{slot=1,usable=false,noMana=true}})
            local r,g,blue=b.icon:GetVertexColor()
            b:SetAttribute("actionpage",2)
            b:UpdateAction()
            local changed=J(b.action,b.icon:IsShown(),b:GetChecked(),b.Count:GetText(),w.actions[1][b]==nil,w.actions[13][b]==b)
            b:Hide()
            local hidden=w.actions[13][b]==nil
            b:Show()
            return J(old,r,g,blue,changed,hidden,w.actions[13][b]==b)
        end,client),"returned [1|true|true|12345|7|true|ACTIONBUTTON1|actionrelease|0.5|0.5|1|13|false|false||true|true|true|true]")
    end)
    test(label.."dirty state, range and flash update routing",function()
        T.eq(ok(9,function(ctx)
            ctx.character({actionbars={[2]={type="spell",id=78,texture=12345}}})
            local b=CreateFrame("CheckButton","CTFlash",UIParent,"ActionBarButtonTemplate")
            b:SetID(2)
            b:UpdateAction()
            b.HotKey:SetText(RANGE_INDICATOR)
            b.HotKey:Hide()
            ActionBarButtonRangeCheckFrame:OnEvent("ACTION_RANGE_CHECK_UPDATE",2,false,true)
            local tick=ActionBarButtonUpdateFrame
            b:StartFlash()
            b.Flash:Hide()
            tick:OnUpdate(0.01)
            local start=J(b:IsFlashing(),tick.frames[b]==b,b.Flash:IsShown(),b.HotKey:IsShown())
            b:StopFlash()
            b:OnEvent("PET_BAR_UPDATE")
            local dirty=b.flashDirty
            tick:OnUpdate(0.01)
            return J(start,dirty,b.flashDirty==nil,b.Flash:IsShown(),tick.frames[b]==nil)
        end,client),"returned [1|true|true|true|true|true|false|true]")
    end)
    test(label.."page lookup and active, disabled and stance status priority",function()
        T.eq(ok(9,function(ctx)
            ctx.character({actionbars={[25]={type="spell",id=78}}})
            local u=ActionButtonUtil
            local get=u.GetActionBarsForSpell or u.GetMkbActionBarsForSpell
            local status=u.GetActionBarStatusFromBars or u.GetActionBarStatusFromMkbBars
            local bars=get(78,true,true)
            local notify={stance={barType=u.ActionBarType.BonusBar,isActive=false}}
            local bonus=status(notify)
            notify[1]={barType=u.ActionBarType.MultiActionBar,isActive=false}
            local disabled=status(notify)
            notify[2]={isActive=true}
            return J(u.GetPageForSlot(12),u.GetPageForSlot(13),bars[3].barType,status(nil),bonus,disabled,status(notify),
                u.GetActionBarStatusForSpell(nil),u.GetActionButtonBySpellID("78")==nil)
        end,client),"returned [1|2|2|2|3|4|1|1|true]")
    end)
end

test("equipment manager gaps: packed locations preserve sentinel, player, bank and bag flags",function()
    T.eq(ok(9,function()
        local get=EquipmentManager_GetLocationData
        local worn,bag,bank,vault=get(0x10000b),get(0x300103),get(0x400007),get(0x600105)
        return J(next(get(-1))==nil,get(0).slot,get(1).slot,worn.slot,worn.isPlayer,worn.isBank,worn.isBags,
            bag.bag,bag.slot,bag.isPlayer,bag.isBags,bank.slot,bank.isBank,vault.bag,vault.slot,vault.isBags)
    end,FOREVER),"returned [true|0|1|11|true|false|false|1|3|true|true|7|true|6|5|true]")
end)

test("equipment manager gaps: locked set and casting block the swap, available set delegates once",function()
    T.eq(ok(9,function(ctx)
        local log=watch("EQUIPMENT_SWAP_FINISHED")
        local errors=0
        H.stub(UIErrorsFrame,"AddMessage",function(_,msg) if msg==ERR_CLIENT_LOCKED_OUT then errors=errors+1 end end)
        ctx.character({equipment={[11]={id=1234,locked=true}}})
        C_EquipmentSet.CreateEquipmentSet("Rings")
        local id=C_EquipmentSet.GetEquipmentSetID("Rings")
        EquipmentManager_EquipSet(id)
        ctx.character({equipment={[11]=1234}})
        local casting=true
        H.stub(_G,"UnitCastingInfo",function(unit) if casting and unit=="player" then return "Cast" end end)
        EquipmentManager_EquipSet(id)
        casting=false
        EquipmentManager_EquipSet(id)
        ctx.advance(0)
        return J(errors,table.concat(log,","))
    end,FOREVER),"returned [2|EQUIPMENT_SWAP_FINISHED|true|0]")
end)

test("equipment manager gaps: bag to empty slot, swap rings and unlock reservations",function()
    T.eq(ok(9,function(ctx)
        ctx.character({equipment={[11]={id=1234,equipLoc="INVTYPE_FINGER"}},bags={[0]={size=2,slots={
            [2]={id=1235,equipLoc="INVTYPE_FINGER",durability=5,maxDurability=10}}}}})
        local bag=EquipmentManager_EquipItemByLocation(0x300002,12)
        local id,_,_,count,d,max,_,_,_,_,_,tip=EquipmentManager_GetItemInfoByLocation(0x300002)
        local put=EquipmentManager_RunAction(bag)
        local first=J(id,count,d,max,type(tip),bag.type,put,bag.run,GetInventoryItemID("player",12),
            EQUIPMENTMANAGER_BAGSLOTS[0][2],EQUIPMENTMANAGER_INVENTORYSLOTS[12])
        local swap=EquipmentManager_EquipItemByLocation(0x10000c,11)
        local ok=EquipmentManager_RunAction(swap)
        local worn={EquipmentManager_GetItemInfoByLocation(0x10000b)}
        ctx.fire("ITEM_UNLOCKED",11)
        ctx.fire("ITEM_UNLOCKED",0,2)
        return J(first,swap.type,ok,worn[1],worn[15],GetInventoryItemID("player",12),
            EQUIPMENTMANAGER_INVENTORYSLOTS[11]==nil,EQUIPMENTMANAGER_BAGSLOTS[0][2]==nil,
            EquipmentManager_EquipItemByLocation(0x10000b,11)==nil)
    end,FOREVER),"returned [1235|1|5|10|function|1|true|true|1235|-2|-1|3|true|1235|true|1234|true|true|true]")
end)

test("equipment manager gaps: unequip skips full backpack and specialty bag, fails safely when full",function()
    T.eq(ok(9,function(ctx)
        ctx.character({equipment={[11]=1234,[12]=1235},bags={[0]={size=1,slots={[1]=118}},
            [1]={size=1,bagType=32},[2]={size=1}}})
        local errors=0
        H.stub(UIErrorsFrame,"AddMessage",function(_,msg) if msg==ERR_EQUIPMENT_MANAGER_BAGS_FULL then errors=errors+1 end end)
        local out=EquipmentManager_UnequipItemInSlot(11)
        local moved=EquipmentManager_RunAction(out)
        local full=EquipmentManager_RunAction(EquipmentManager_UnequipItemInSlot(12))
        return J(moved,out.type,out.bag,out.slot,C_Container.GetContainerItemID(2,1),
            EquipmentManager_UnequipItemInSlot(11)==nil,full==nil,errors,CursorHasItem(),GetInventoryItemID("player",12))
    end,FOREVER),"returned [true|2|2|1|1234|true|true|1|false|1235]")
end)

test("equipment manager gaps: combat defers gear removal and only open bank tabs accept overflow",function()
    T.eq(ok(9,function(ctx)
        ctx.state({bank={[0]={tabs={{ID=6,name="Gear"}}}}})
        ctx.character({equipment={[11]=1234,[12]=1235},bags={[0]={size=1,slots={[1]=118}},[6]={size=2}}})
        local combat=true
        H.stub(_G,"UnitAffectingCombat",function() return combat end)
        local action=EquipmentManager_UnequipItemInSlot(11)
        local deferred=J(EquipmentManager_RunAction(action),action.run==nil,GetInventoryItemID("player",11))
        combat=false
        ctx.fire("BANKFRAME_OPENED")
        local moved=EquipmentManager_RunAction(action)
        ctx.fire("BANKFRAME_CLOSED")
        local failed=EquipmentManager_RunAction(EquipmentManager_UnequipItemInSlot(12))
        return J(deferred,moved,action.bag,action.slot,C_Container.GetContainerItemID(6,1),failed==nil,
            GetInventoryItemID("player",12),CursorHasItem())
    end,FOREVER),"returned [true|true|1234|true|6|1|1234|true|1235|false]")
end)

for _,client in ipairs({ERA,FOREVER}) do
    local label="equipment manager gaps: "..(client==ERA and "era " or "forever ")
    test(label.."seeded set replaces worn gear and swaps rings without losing item identities",function()
        T.eq(ok(9,function(ctx)
            ctx.character({equipment={[1]={id=101,equipLoc="INVTYPE_HEAD"},[11]={id=201,equipLoc="INVTYPE_FINGER"},
                [12]={id=202,equipLoc="INVTYPE_FINGER"},[5]=305},
                bags={[0]={size=1,slots={[1]={id=102,equipLoc="INVTYPE_HEAD",durability=37,maxDurability=40}}}}})
            ctx.state({equipmentSets={{id=4,name="One",items={[1]=102,[11]=202,[12]=201,[5]=500},ignored={[5]=true}}}})
            local e=C_EquipmentSet
            local source=ItemLocation:CreateFromBagAndSlot(0,1)
            local dest=ItemLocation:CreateFromEquipmentSlot(1)
            local head,old=C_Item.GetItemGUID(source),C_Item.GetItemGUID(dest)
            local log=watch("EQUIPMENT_SWAP_FINISHED")
            local used=e.UseEquipmentSet(4)
            local _,_,_,equipped,n,worn=e.GetEquipmentSetInfo(4)
            ctx.advance(0)
            return J(used,equipped,n,worn,GetInventoryItemID("player",1),C_Container.GetContainerItemID(0,1),
                GetInventoryItemID("player",11),GetInventoryItemID("player",12),GetInventoryItemID("player",5),
                head~=nil and head==C_Item.GetItemGUID(dest),old==C_Item.GetItemGUID(source),
                e.GetItemLocations(4)[11]==0x10000b,table.concat(log,","))
        end,client),"returned [true|true|3|3|102|101|202|201|305|true|true|true|EQUIPMENT_SWAP_FINISHED|true|4]")
    end)
    test(label.."reject locked or incompatible gear before committing a partial swap",function()
        T.eq(ok(9,function(ctx)
            ctx.character({equipment={[1]=101,[11]=201},bags={[0]={size=3,slots={
                [1]={id=102,equipLoc="INVTYPE_HEAD"},[2]={id=202,equipLoc="INVTYPE_FINGER",locked=true},
                [3]={id=203,equipLoc="INVTYPE_TRINKET"}}}}})
            ctx.state({equipmentSets={{id=4,name="Locked",items={[1]=102,[11]=202}},
                {id=5,name="Wrong",items={[1]=102,[11]=203}}}})
            local log=watch("EQUIPMENT_SWAP_FINISHED")
            local locked=C_EquipmentSet.UseEquipmentSet(4)
            local incompatible=C_EquipmentSet.UseEquipmentSet(5)
            ctx.advance(0)
            return J(locked,incompatible,GetInventoryItemID("player",1),GetInventoryItemID("player",11),
                C_Container.GetContainerItemID(0,1),C_Container.GetContainerItemID(0,2),table.concat(log,","))
        end,client),"returned [false|false|101|201|102|202|EQUIPMENT_SWAP_FINISHED|false|4,EQUIPMENT_SWAP_FINISHED|false|5]")
    end)
end
test("equipment manager gaps: equip set moves worn ring into second slot and stows displaced ring",function()
    T.eq(ok(9,function(ctx)
        ctx.character({equipment={[11]={id=201,equipLoc="INVTYPE_FINGER"},[12]={id=202,equipLoc="INVTYPE_FINGER"}},
            bags={[0]={size=1,slots={[1]={id=203,equipLoc="INVTYPE_FINGER"}}}}})
        ctx.state({equipmentSets={{id=4,name="One",items={[11]=203,[12]=201}}}})
        EquipmentManager_EquipSet(4)
        return J(GetInventoryItemID("player",11),GetInventoryItemID("player",12),C_Container.GetContainerItemID(0,1))
    end,FOREVER),"returned [203|201|202]")
end)

test("multicast gaps: Era combo cap resets stale points and chains shine fades",function()
    T.eq(ok(9,function()
        local f=CreateFrame("Frame")
        f.ComboPoints={}
        for i=1,4 do
            local p=CreateFrame("Frame",nil,f)
            p.Highlight,p.Shine=p:CreateTexture(),p:CreateTexture()
            f.ComboPoints[i]=p
        end
        local points,max=2,3
        H.stub(_G,"GetComboPoints",function() return points end)
        H.stub(_G,"UnitPowerMax",function(_,power) if power==Enum.PowerType.ComboPoints then return max end end)
        H.stub(_G,"UnitIgnoresVehicleComboPoints",function() return false end)
        local fades={}
        H.stub(_G,"UIFrameFade",function(_,info) fades[#fades+1]=info.timeToFade; info.finishedFunc(info.finishedArg1) end)
        H.stub(_G,"UIFrameFadeOut",function(_,time) fades[#fades+1]=time end)
        ComboFrame_OnLoad(f)
        local before=J(f.maxComboPoints,f.ComboPoints[3]:IsShown(),f.ComboPoints[4]:IsShown(),table.concat(fades,","))
        max=2
        ComboFrame_OnEvent(f,"UNIT_ENTERED_VEHICLE","player")
        local change=J(f.unit,f.ComboPoints[3]:IsShown(),#fades)
        points=0
        ComboFrame_OnEvent(f,"UNIT_EXITED_VEHICLE","player")
        return J(before,change,f.unit,f:IsShown(),f.ComboPoints[1].Shine:GetAlpha())
    end,ERA),"returned [3|true|false|0.4,0.3,0.4,0.4,0.3,0.4|vehicle|false|6|player|false|0]")
end)
for _,client in ipairs({ERA,FOREVER}) do
    test("multicast gaps: "..(client==ERA and "era" or "forever").." assign and clear seeded totem actions only",function()
        T.eq(ok(9,function(ctx)
            ctx.character({player={actionBar={multiCastIndex=7},multiCastTotemSpells={[2]={40,41}}},
                actionbars={[1]={type="spell",id=78}}})
            local log=watch("ACTIONBAR_SLOT_CHANGED")
            SetMultiCastSpell(1,41)
            SetMultiCastSpell(78,41)
            SetMultiCastSpell(78,99)
            local assigned=J(GetActionInfo(78))
            SetMultiCastSpell(78,0)
            ctx.advance(0)
            return J(assigned,GetActionInfo(78)==nil,select(2,GetActionInfo(1))==78,table.concat(log,","))
        end,client),"returned [spell|41||true|true|ACTIONBAR_SLOT_CHANGED|78,ACTIONBAR_SLOT_CHANGED|78]")
    end)
end
test("multicast gaps: slot flyout reuses buttons and stays open until explicit dismissal",function()
    T.eq(ok(9,function(ctx)
        ctx.character({player={actionBar={multiCastIndex=7},multiCastTotemSpells={[2]={40,41}}}})
        local f=MultiCastFlyoutFrame
        local parent=MultiCastSlotButton1
        parent:SetID(2)
        parent.actionButton={CalculateAction=function() return 74 end}
        MultiCastFlyoutFrame_ToggleFlyout(f,"slot",parent)
        local b=f.buttons[3]
        local start=J(f:IsShown(),f.type,#f.buttons,f.buttons[1].spellId,b.spellId,f:GetHeight())
        MultiCastFlyoutButton_OnClick(b)
        local closed=J(f:IsShown(),f.parent==nil,select(2,GetActionInfo(74))==41)
        MultiCastFlyoutFrame_ToggleFlyout(f,"slot",parent)
        MultiCastFlyoutFrame_LoadSlotSpells(f,2,40)
        MultiCastFlyoutFrame_OnLeave(f)
        MultiCastFlyoutFrame_OnUpdate(f,4)
        local left=f:IsShown()
        MultiCastFlyoutFrameCloseButton_OnClick(MultiCastFlyoutFrameCloseButton)
        return J(start,closed,b==f.buttons[3],b:IsShown(),left,f.closeCountdownSec==nil,f:IsShown())
    end,FOREVER),"returned [true|slot|3|0|41|100|false|true|true|true|false|true|true|false]")
end)
test("multicast gaps: active totem slots compact in priority order across known pages",function()
    T.eq(ok(9,function(ctx)
        ctx.character({player={actionBar={multiCastIndex=7},multiCastTotemSpells={[1]={40},[3]={42}},
            totems={[1]={name="Fire"},[3]={name="Water"}}}})
        H.stub(C_SpellBook,"IsSpellInSpellBook",function(id) return id==66842 or id==66844 or id==36936 end)
        local f=MultiCastActionBarFrame
        MultiCastActionBarFrame_OnEvent(f,"PLAYER_ENTERING_WORLD")
        local start=J(HasMultiCastActionBar(),f.numActiveSlots,f.currentPage,MultiCastSlotButton1:GetID(),MultiCastSlotButton2:GetID(),
            MultiCastSlotButton3:IsShown(),MultiCastRecallSpellButton.spellId,HasMultiCastActionPage(3))
        ChangeMultiCastActionPage(2)
        local skipped=f.currentPage
        MultiCastFlyoutFrame_ToggleFlyout(MultiCastFlyoutFrame,"page",MultiCastSummonSpellButton)
        MultiCastFlyoutButton_OnClick(MultiCastFlyoutFrame.buttons[2])
        local b=MultiCastSlotButton2.actionButton
        local page=J(f.currentPage,MultiCastActionPage1:IsShown(),MultiCastActionPage3:IsShown(),b==MultiCastActionButton10,b:GetID(),b.buttonIndex)
        f:MainActionBarStateOverridden(true)
        local hidden=not f:IsShown()
        f:MainActionBarStateOverridden(false)
        return J(start,skipped,page,hidden,f:IsShown(),b:CalculateAction())
    end,FOREVER),"returned [true|2|1|1|3|false|36936|66844|1|3|false|true|true|11|10|true|true|83]")
end)

for _,client in ipairs({ERA,FOREVER}) do
    local label="glow emitter gaps: "..(client==ERA and "era " or "forever ")
    test(label.."pool attaches one glow per target, stops it on release and restores dimensions",function()
        T.eq(ok(9,function()
            local fac,anims=GlowEmitterFactory,GlowEmitterMixin.Anims
            local a,b=CreateFrame("Frame"),CreateFrame("Frame")
            fac:Show(a,anims.GreenGlow,0,0,54,32)
            local f=fac:GetExisting(a)
            fac:Show(a,anims.FadeAnim)
            local start=J(fac.pool:GetTemplate(),fac:HasExisting(a),f:GetParent()==a,f:GetWidth(),f:GetHeight(),
                f:GetPoint(1),f.GreenGlow:IsPlaying(),f.FadeAnim:IsPlaying(),fac.pool:GetNumActive())
            fac:SetShown(false,a)
            local released=J(fac:HasExisting(a),f:IsShown(),f.GreenGlow:IsPlaying())
            fac:SetShown(true,b,anims.FaintFadeAnim,nil,3)
            local other=fac:GetExisting(b)
            local left,target,_,x,y=other:GetPoint(1)
            local right,_,_,r=other:GetPoint(2)
            local result=J(start,released,other==f,other:GetParent()==b,other:GetWidth(),other:GetHeight(),left,target==b,x,y,right,r,
                other.FaintFadeAnim:IsPlaying())
            fac:Hide(b)
            return result
        end,client),"returned [GlowEmitterTemplate|true|true|54|32|CENTER|true|false|1|false|false|false|true|true|1|1|LEFT|true|-12|3|RIGHT|12|true]")
    end)
    test(label.."rejects missing animation and invalid playback without activating another group",function()
        T.eq(ok(9,function()
            local f=CreateFrame("Frame",nil,UIParent,"GlowEmitterTemplate")
            local ok1=pcall(GlowEmitterFactory.Show,GlowEmitterFactory,UIParent)
            local ok2=pcall(f.Play,f,99)
            f:Play(GlowEmitterMixin.Anims.NPE_RedButton_GreenGlow)
            return J(ok1,ok2,f.NPE_RedButton_GreenGlow:IsPlaying(),f.FadeAnim:IsPlaying())
        end,client),"returned [false|false|true|false]")
    end)
    test(label.."texture address modes independently wrap horizontal and vertical edges",function()
        T.eq(ok(9,function()
            local tex=CreateFrame("Frame"):CreateTexture()
            local k=TextureKitConstants
            SetTextureWithAddressModeOptions(tex,1248,false,k.AddressModeWrap,k.AddressModeClamp)
            local before=J(tex:GetTexture(),tex:GetHorizTile(),tex:GetVertTile())
            SetTextureWithAddressModeOptions(tex,1249,false,k.AddressModeClamp,k.AddressModeWrap)
            return J(before,tex:GetTexture(),tex:GetHorizTile(),tex:GetVertTile())
        end,client),"returned [1248|true|false|1249|false|true]")
    end)
end
test("glow emitter gaps: Era autocast sparkles travel the edges once per overlay and stop when disabled",function()
    T.eq(ok(9,function()
        local f=CreateFrame("Frame",nil,UIParent,"AutoCastOverlayTemplate")
        f:SetSize(40,40)
        local m=AutoCastOverlayManager
        f:ShowAutoCastEnabled(true)
        f:ShowAutoCastEnabled(true)
        m:OnUpdate(1)
        local _,target,edge,x,y=f.sparkles[1]:GetPoint()
        local start=J(#m.activeShines,#f.sparkles,f.sparkles[16]:IsShown(),target==f,edge,x,y,J(f.sparkles[1]:GetVertexColor()))
        m:OnUpdate(2)
        local _,_,nextEdge,x2,y2=f.sparkles[1]:GetPoint()
        m:OnUpdate(6)
        f:ShowAutoCastEnabled(false)
        m:OnUpdate(1)
        return J(start,nextEdge,x2,y2,#m.activeShines,m.autocastShineTimers[1],f.sparkles[16]:IsShown())
    end,ERA),"returned [1|16|true|true|TOPLEFT|20|0|0.95|0.95|0.32|1|TOPRIGHT|0|-20|0|1|false]")
end)
test("glow emitter gaps: Forever autocast animation follows visibility while remembering enable state",function()
    T.eq(ok(9,function()
        local f=CreateFrame("Frame",nil,UIParent,"AutoCastOverlayTemplate")
        f:ShowAutoCastEnabled(true)
        local active=J(f.Shine:IsShown(),f.Shine.Anim:IsPlaying())
        f:Hide()
        local hidden=J(f.autoCastEnabled,f.Shine:IsShown(),f.Shine.Anim:IsPlaying())
        f:Show()
        local resumed=f.Shine.Anim:IsPlaying()
        f:ShowAutoCastEnabled(false)
        return J(active,hidden,resumed,f.Shine:IsShown(),f.Shine.Anim:IsPlaying())
    end,FOREVER),"returned [true|true|true|false|false|true|false|false]")
end)
test("glow emitter gaps: Forever marching ants reuse parent keys, apply padding and refresh assets next frame",function()
    T.eq(ok(9,function(ctx)
        local p=CreateFrame("Frame")
        local f=MarchingAnts_CreateForTarget(p,nil,3,5,"Edges")
        local tl,target,_,x,y=f:GetPoint(1)
        local br,_,_,x2,y2=f:GetPoint(2)
        local anchors=J(p.Edges==f,MarchingAnts_CreateAsChildOf(p,nil,"Edges")==f,tl,target==p,x,y,br,x2,y2)
        f:Hide()
        f:Show()
        local played=J(f.MarchingAnim:IsPlaying(),f:IsEventRegistered("UI_SCALE_CHANGED"),f.Corners:IsShown())
        f:SetSpeed(-1)
        local paused=J(f:GetSpeed(),f.MarchingAnim:IsPaused())
        f:SetSpeed(2)
        f:SetLineThickness(4,6)
        f:SetCornersAsset("TestCorners")
        f:SetHorizontalAsset(1248)
        local dirty=f.dirty
        ctx.advance(0.1)
        local updates=J(dirty,f.dirty==nil,f.Top:GetTexture(),f.Corners:IsShown(),f.Left:GetWidth(),f.Bottom:GetHeight(),f.MarchingAnim:IsPlaying())
        f:Hide()
        return J(anchors,played,paused,updates,f:IsEventRegistered("DISPLAY_SIZE_CHANGED"),f.MarchingAnim:IsPlaying())
    end,FOREVER),"returned [true|true|TOPLEFT|true|-3|5|BOTTOMRIGHT|3|-5|true|true|false|0|true|true|true|1248|true|4|6|true|false|false]")
end)

for _,client in ipairs({ERA,FOREVER}) do
    test("world pin gaps: "..(client==ERA and "era" or "forever").." map check marks manual watches or the current automatic watch",function()
        T.eq(ok(9,function()
            local p=CreateFromMixins(WorldMap_WorldQuestPinMixin)
            p.questID,p.TrackedCheck=71,CreateFrame("Frame")
            local watch,tracked,refresh=1,72,0
            H.stub(WorldQuestPinMixin,"RefreshVisuals",function() refresh=refresh+1 end)
            if WorldMap_IsWorldQuestEffectivelyTracked then
                H.stub(C_QuestLog,"GetQuestWatchType",function() return watch==1 and Enum.QuestWatchType.Automatic or Enum.QuestWatchType.Manual end)
                H.stub(C_SuperTrack,"GetSuperTrackedQuestID",function() return tracked end)
            else
                H.stub(_G,"IsWorldQuestWatched",function() return true end)
                H.stub(_G,"IsWorldQuestHardWatched",function() return watch==2 end)
                H.stub(_G,"GetSuperTrackedQuestID",function() return tracked end)
            end
            p:RefreshVisuals()
            local old=p.TrackedCheck:IsShown()
            tracked=71
            p:RefreshVisuals()
            local selected=p.TrackedCheck:IsShown()
            watch,tracked=2,72
            p:RefreshVisuals()
            return J(old,selected,p.TrackedCheck:IsShown(),refresh)
        end,client),"returned [false|true|true|3]")
    end)
end
test("world pin gaps: Era world map scaling follows base pin setup",function()
    T.eq(ok(9,function()
        local p=CreateFromMixins(WorldMap_WorldQuestPinMixin)
        function p:SetScalingLimits(...) self.limits=J(...) end
        p:OnLoad()
        return J(p.limits,p.UpdateTooltip==p.OnMouseEnter)
    end,ERA),"returned [1|0.425|0.425|true]")
end)
test("world pin gaps: Forever quest classification, multiline account legend and empty data",function()
    T.eq(ok(9,function(ctx)
        ctx.character({quests={{id=71,title="Scout",classification=Enum.QuestClassification.Questline,isAccountQuest=true},
            {id=72,title="Simple"},questLines={{mapID=1,info={questID=71,questLineID=4,questLineName="Coast"}}}}})
        local q=QuestUtil
        local _,plain,atlas,size=q.GetQuestClassificationDetails(71,true)
        local _,text=q.GetQuestClassificationDetails(71)
        local lines=q.GetQuestLegendStrings(71)
        local label=CreateFrame("Frame"):CreateFontString()
        function label:GetNumLines() return 2 end
        local shown=q.SetQuestLegendToFontString(71,label)
        return J(plain==QUEST_CLASSIFICATION_QUESTLINE,atlas,size,text:find("Coast",1,true)~=nil,#lines,
            shown,label:GetText()==table.concat(lines,"|n"),q.IsQuestActiveButNotComplete(71),q.IsQuestActiveButNotComplete(73),
            q.SetQuestLegendToFontString(72,label),q.GetQuestLegendStrings(72)==nil)
    end,FOREVER),"returned [true|questlog-storylineicon|20|true|2|true|true|true|false|false|true]")
end)
test("world pin gaps: Forever atlas selection handles world bosses, missing texture data and threat themes",function()
    T.eq(ok(9,function()
        H.stub(C_Texture,"GetAtlasInfo",function(name) if name~="worldquest-icon-dungeon" then return {width=22,height=21} end end)
        H.stub(C_QuestLog,"GetQuestDetailsTheme",function(id) if id==71 then return {poiIcon="custom"} end end)
        local q,t=QuestUtil,Enum.QuestTagType
        return J(J(q.GetWorldQuestAtlasInfo(71,{worldQuestType=t.Threat})),
            J(q.GetWorldQuestAtlasInfo(72,{worldQuestType=t.Normal,quality=Enum.WorldQuestQuality.Epic,isElite=true})),
            J(q.GetWorldQuestAtlasInfo(73,{worldQuestType=t.Dungeon})),q.GetThreatPOIIcon(72))
    end,FOREVER),"returned [custom|22|21|worldquest-icon-boss|22|21|Worldquest-icon|32|32|worldquest-icon-nzoth]")
end)
test("world pin gaps: Forever details select and toggle the popup for the same quest",function()
    T.eq(ok(9,function(ctx)
        ctx.character({quests={{id=71,title="Scout"}}})
        QuestUtil.OpenQuestDetails(71)
        local before=J(C_QuestLog.GetSelectedQuest(),QuestUtil.IsShowingQuestDetails(71),QuestUtil.IsShowingQuestDetails(72))
        QuestUtil.OpenQuestDetails(71)
        return J(before,QuestUtil.IsShowingQuestDetails(71))
    end,FOREVER),"returned [71|true|false|false]")
end)
local function navFixture()
    local f=Mixin(CreateFrame("Frame"),SuperTrackedFrameMixin)
    f.Icon,f.IconBorder,f.Arrow=f:CreateTexture(),f:CreateTexture(),f:CreateTexture()
    f.DistanceText=f:CreateFontString()
    f:OnLoad()
    return f
end
test("world pin gaps: Forever navigation clamps to ellipse, restores distance and fades while switching",function()
    T.eq(ok(9,function(ctx)
        local target=CreateFrame("Frame","CTNavTarget")
        H.stub(WorldFrame,"GetCenter",function() return 0,0 end)
        H.stub(target,"GetCenter",function() return 600,0 end)
        H.stub(C_Navigation,"GetDistance",function() return 123.7 end)
        local nav={frameName="CTNavTarget",clamped=true,valid=true,state=Enum.NavigationState.Occluded}
        ctx.character({location={navigation=nav}})
        local f=navFixture()
        H.stub(f,"GetCenter",function() return 500,0 end)
        f:OnEvent("NAVIGATION_FRAME_CREATED")
        f:OnUpdate(0.1)
        local _,anchor,_,x,y=f:GetPoint()
        local clamped=J(f.navFrame==target,anchor==WorldFrame,x,y,f.Arrow:IsShown(),f.DistanceText:IsShown(),f:GetTargetAlphaBaseValue())
        nav.clamped=false
        ctx.character({location={navigation=nav}})
        f:OnUpdate(0.1)
        local straight=J(select(2,f:GetPoint())==target,f.Arrow:IsShown(),f.distance,f.DistanceText:IsShown(),f:GetTargetAlphaBaseValue())
        f:OnEvent("SUPER_TRACKING_CHANGED")
        local hidden=f:GetTargetAlpha()
        f:OnEvent("NAVIGATION_FRAME_DESTROYED")
        return J(clamped,straight,hidden,f.navFrame==nil,f:GetNumPoints())
    end,FOREVER),"returned [true|true|500|0|true|false|1|true|false|124|true|0.6|0|true|0]")
end)
test("world pin gaps: Forever destination ignores intermediate waypoints and clears final area pin once",function()
    T.eq(ok(9,function()
        local f=navFixture()
        local n,w=0,0
        H.stub(C_SuperTrack,"GetHighestPrioritySuperTrackingType",function() return Enum.SuperTrackingType.MapPin end)
        H.stub(C_SuperTrack,"GetSuperTrackedMapPin",function() return Enum.SuperTrackingMapPinType.AreaPOI,71 end)
        H.stub(C_SuperTrack,"ClearAllSuperTracked",function() n=n+1 end)
        H.stub(UIErrorsFrame,"AddExternalWarningMessage",function(_,msg) if msg==NAVIGATION_DESTINATION_REACHED_MESSAGE then w=w+1 end end)
        f:OnEvent("NAVIGATION_DESTINATION_REACHED",true)
        local before=n
        f:OnEvent("NAVIGATION_DESTINATION_REACHED",false)
        return J(before,n,w)
    end,FOREVER),"returned [0|1|1]")
end)

for _,template in ipairs({"ReputationEntryTemplate","ReputationSubHeaderTemplate"}) do
    test("reputation row gaps: "..template.." supports independent callbacks and unregister handles",function()
        T.eq(ok(9,function()
            local row=CreateFrame("Button",nil,UIParent,template)
            row:SetUndefinedEventsAllowed(true)
            local values={}
            local owner={}
            local handle=row:RegisterCallbackWithHandle("Changed",function(o,value)
                if o==owner then values[#values+1]=value end
            end,owner)
            local before=row:HasRegistrantsForEvent("Changed")
            row:TriggerEvent("Changed","A")
            handle:Unregister()
            row:TriggerEvent("Changed","B")
            return J(before,table.concat(values),row:HasRegistrantsForEvent("Changed"))
        end,FOREVER),"returned [true|A|false]")
    end)
end
test("reputation row gaps: friendship tooltip includes rank, account label, reaction progress and options",function()
    T.eq(ok(9,function(ctx)
        ctx.character({reputation={factions={{id=72,name="Town",accountWide=true,friendship={currentLevel=3,maxLevel=6}}}},
            gossip={friendship={friendshipFactionID=72,name="Town",standing=140,reactionThreshold=100,
                nextThreshold=200,text="Nearby",reaction="Pal"}}})
        local row=CreateFrame("Button",nil,UIParent,"ReputationEntryTemplate")
        GameTooltip:ClearLines()
        row:ShowFriendshipReputationTooltip(72,"ANCHOR_RIGHT",true)
        return J(GameTooltip:GetOwner()==row,GameTooltip:IsShown(),GameTooltipTextLeft1:GetText(),
            GameTooltipTextLeft2:GetText()==REPUTATION_TOOLTIP_ACCOUNT_WIDE_LABEL,GameTooltipTextLeft4:GetText(),
            GameTooltipTextLeft5:GetText(),GameTooltipTextLeft7:GetText()==REPUTATION_BUTTON_TOOLTIP_CLICK_INSTRUCTION)
    end,FOREVER),"returned [true|true|Town (3 / 6)|true|Nearby|Pal (40 / 100)|true]")
end)
test("reputation row gaps: faction friendship lookup separates gossip, current rank and unrelated factions",function()
    T.eq(ok(9,function(ctx)
        ctx.character({reputation={factions={{id=72,name="Town",friendship={standing=100,name="City",text="Area",
            reaction="Known",currentLevel=2,maxLevel=5}},{id=73,name="Other"}}},
            gossip={friendship={friendshipFactionID=74,standing=120,name="Port",text="Sea"}}})
        local g=C_GossipInfo
        local first=g.GetFriendshipReputation(72)
        first.standing=12
        local row=CreateFrame("Button",nil,UIParent,"ReputationSubHeaderTemplate")
        GameTooltip:ClearLines()
        row:ShowFriendshipReputationTooltip(72,"ANCHOR_LEFT",false)
        return J(first.friendshipFactionID,g.GetFriendshipReputation(72).standing,g.GetFriendshipReputation(73).friendshipFactionID,
            g.GetFriendshipReputation(74).standing,GameTooltipTextLeft1:GetText(),GameTooltipTextLeft4:GetText())
    end,FOREVER),"returned [72|100|0|120|City (2 / 5)|Known]")
end)
test("reputation row gaps: paragon tooltip wraps threshold and reuses a progress bar",function()
    T.eq(ok(9,function(ctx)
        ctx.character({reputation={factions={{id=72,name="Town",major={renownLevel=5,maxLevel=5},
            paragon={currentValue=245,threshold=100,rewardQuestID=777}}}}})
        GameTooltip:ClearLines()
        ReputationUtil.AddParagonRewardsToTooltip(GameTooltip,72)
        local pool=GameTooltip.progressBarPool
        local frame=pool:GetNextActive()
        local first=J(GameTooltipTextLeft1:GetText()==MAJOR_FACTION_MAX_RENOWN_REACHED,frame.Bar:GetValue(),
            frame.Bar.Label:GetText()==REPUTATION_PROGRESS_FORMAT:format(45,100))
        GameTooltip_ShowProgressBar(GameTooltip,0,80,25,"Next")
        local again=pool:GetNextActive()
        local after=J(pool:GetNumActive(),again==frame,again.Bar.Label:GetText(),again.Bar:GetValue())
        GameTooltip_ClearProgressBars(GameTooltip)
        return J(first,after,pool:GetNumActive())
    end,FOREVER),"returned [true|45|true|1|true|Next|25|0]")
end)
test("reputation row gaps: item, title and explicit reward text keep separate formats",function()
    T.eq(ok(9,function(ctx)
        ctx.character({titles={[3]={name="  Scout  ",known=true}}})
        local u=RenownRewardUtil
        local icon,name,fmt,desc=u.GetRenownRewardDisplayData({itemID=118},nop)
        local _,title=u.GetRenownRewardInfo({titleMaskID=3})
        local a,b,c=u.GetRenownRewardInfo({itemID=118,icon=31,name="Gift",description="Overrides"},nop)
        local _,raw=u.GetUnformattedRenownRewardInfo({titleMaskID=3})
        return J(icon,name,fmt==RENOWN_REWARD_ITEM_NAME_FORMAT,desc==RENOWN_REWARD_ITEM_DESCRIPTION,
            title==RENOWN_REWARD_TITLE_NAME_FORMAT:format("Scout"),raw,a,b,c,select("#",u.GetRenownRewardInfo(nil)))
    end,FOREVER),"returned [134829|Minor Healing Potion|true|true|true|Scout|31|Gift|Overrides|0]")
end)
test("reputation row gaps: landing summary includes next renown rewards until capped",function()
    T.eq(ok(9,function(ctx)
        ctx.character({reputation={factions={{id=72,name="Town",major={renownLevel=2,maxLevel=4,renownLevelThreshold=100,
            renownReputationEarned=18,rewards={[3]={{name="Map",icon=123}}}}},
            {id=73,name="Cap",major={renownLevel=4,maxLevel=4}}}}})
        local u=RenownRewardUtil
        GameTooltip:ClearLines()
        u.AddMajorFactionLandingPageSummaryToTooltip(GameTooltip,72)
        local start=J(GameTooltipTextLeft1:GetText(),GameTooltipTextLeft2:GetText()==MAJOR_FACTION_RENOWN_CURRENT_PROGRESS:format(18,100),
            GameTooltipTextLeft4:GetText()==MAJOR_FACTION_BUTTON_TOOLTIP_NEXT_REWARDS,
            GameTooltipTextLeft5:GetText()==CreateSimpleTextureMarkup(123,16,16).." Map")
        GameTooltip:ClearLines()
        u.AddMajorFactionLandingPageSummaryToTooltip(GameTooltip,73)
        local capped=J(GameTooltipTextLeft1:GetText(),GameTooltip:NumLines())
        GameTooltip:ClearLines()
        u.AddMajorFactionToTooltip(GameTooltip,72)
        return J(start,capped,GameTooltipTextLeft2:GetText()==RENOWN_LEVEL_LABEL:format(2))
    end,FOREVER),"returned [Town|true|true|true|Cap|1|true]")
end)

test("ping frame gaps: unit tokens and portrait versus resources",function()
    T.eq(ok(9,function()
        local f=Mixin(CreateFrame("Frame"),PingableType_UnitFrameMixin)
        f:SetAttribute("unit","player")
        local byAttr=f:GetTargetInfo().guid==UnitGUID("player")
        f.unit="missing"
        local missing=f:GetTargetInfo().guid==nil
        local over=false
        local p=CreateFromMixins(PingableType_PlayerUnitFrameMixin)
        p.unit="player"
        p.PlayerFrameContainer={PlayerPortrait={IsMouseOver=function() return over end}}
        local resource=p:GetTargetInfo()
        local wheel=p:GetAllowRadialWheel()
        over=true
        return J(byAttr,missing,f:GetIsPingable(),f:GetAllowRadialWheel(),resource.guid==UnitGUID("player"),
            resource.isPlayerResource,wheel,p:GetTargetInfo().isPlayerResource,p:GetAllowRadialWheel())
    end,FOREVER),"returned [true|true|true|true|true|true|false|false|true]")
end)

test("ping frame gaps: action receiver, macro validation and cooldown priority",function()
    T.eq(ok(9,function()
        local b=Mixin(CreateFrame("Button"),PingableType_ActionButtonMixin)
        local info={id=12,actionType="item"}
        function b:GetActionButtonInfo() return info end
        function b:HasAction() return info~=nil end
        b:UpdatePingAttributes()
        local attr,item=b:GetAttribute("ping-receiver"),b:GetTargetInfo().itemID
        info.actionType,info.subType="macro","spell"
        H.stub(C_ActionBar,"IsMacroActionWithShowTooltip",function(slot) return slot==3 end)
        local denied=b:GetIsPingable()
        b.action=3
        local macro=b:GetTargetInfo().spellID
        info=nil
        b:UpdatePingAttributes()
        local c=CreateFromMixins(PingableType_CooldownViewerItemMixin)
        function c:GetItemLocation() return self.location end
        function c:GetSpellCategory() return self.category end
        function c:GetSpellID() return 45 end
        c.category=32
        local category=c:GetTargetInfo().spellCategoryID
        c.category=nil
        return J(attr,item,denied,macro,b:GetAttribute("ping-receiver"),b:GetIsPingable(),b:GetAllowRadialWheel(),
            category,c:GetTargetInfo().spellID,c:GetAllowRadialWheel())
    end,FOREVER),"returned [true|12|false|12|nil|false|false|32|45|false]")
end)

test("ping frame gaps: macro data, toggles and disabled settings",function()
    T.eq(ok(9,function(ctx)
        local messages={}
        H.stub(ActionStatus,"DisplayMessage",function(_,v) messages[#messages+1]=v end)
        SetCVar("enablePings",1)
        SetCVar("pingTarget",0)
        PingUtil.SendMacroPing(2)
        PingUtil.TogglePingTarget()
        local mode=GetCVar("pingTarget")
        PingUtil.TogglePingTarget()
        SetCVar("enablePings",0)
        PingUtil.TogglePingTarget()
        return J(ctx.state().ping.lastPing.type,mode,GetCVar("pingTarget"),#messages,
            messages[1]==PING_TARGET_TOGGLED_ENVIRONMENT,messages[2]==PING_TARGET_TOGGLED_ALL)
    end,FOREVER),"returned [2|1|0|2|true|true]")
end)

test("ping frame gaps: protected template and existing raid and target icons",function()
    T.eq(ok(9,function(ctx)
        local allowed=pcall(CreateFrame,"Frame",nil,UIParent,"UnitPingIconFrameTemplate")
        local target=TargetFrame.TargetFrameContent.TargetFrameContentContextual.PingIconFrame
        TargetFrame.unit="player"
        local raid=CreateFrame("Button",nil,UIParent,"CompactUnitFrameTemplate").pingIconFrame
        local id=UnitGUID("player")
        raid:SetGUIDMatch(function(v) return v==id end)
        SetCVar("showPingsOnRaidFrames",0)
        ctx.fire("UNIT_PING_PIN_ADDED",id,"attack")
        local first=J(allowed,raid.IconFrame:IsShown(),target.IconFrame.Icon:GetAtlas())
        SetCVar("showPingsOnRaidFrames",1)
        ctx.fire("UNIT_PING_PIN_ADDED",id,"assist")
        ctx.fire("UNIT_PING_PIN_REMOVED","other")
        local second=J(raid.IconFrame:IsShown(),raid.IconFrame.BackgroundMarker:GetAtlas())
        ctx.fire("UNIT_PING_PIN_REMOVED",id)
        return J(first,second,target.IconFrame:IsShown(),raid.IconFrame:IsShown())
    end,FOREVER),"returned [false|false|Ping_Frame_attack|true|Ping_Frame_BG_assist|false|false]")
end)

test("ping frame gaps: raid restrictions and tutorial category lifecycle",function()
    T.eq(ok(9,function()
        local f=Mixin(CreateFrame("CheckButton"),RaidFrameManagerRestrictPingsButtonMixin)
        f.Text=f:CreateFontString()
        f:OnShow()
        f:UpdateLabel()
        local listening=f:IsEventRegistered("GROUP_ROSTER_UPDATE")
        f:OnHide()
        SetCVar("pingCategoryTutorialShown",0)
        local category={}
        local mouse=false
        H.stub(InputUtil,"IsMKBUIEnabled",function() return mouse end)
        PingSystemInitializer(category)
        EventRegistry:TriggerEvent("Settings.CategoryChanged",category)
        mouse=true
        EventRegistry:TriggerEvent("Settings.CategoryChanged",{})
        local before=GetCVar("pingCategoryTutorialShown")
        EventRegistry:TriggerEvent("Settings.CategoryChanged",category)
        local active=SettingsPanel.activeCategoryTutorial
        PingSystemTutorial:Hide()
        return J(listening,f:IsEventRegistered("GROUP_ROSTER_UPDATE"),f.Text:GetText()==RAID_MANAGER_RESTRICT_PINGS_PARTY,
            before,GetCVar("pingCategoryTutorialShown"),active,SettingsPanel.activeCategoryTutorial)
    end,FOREVER),"returned [true|false|true|0|1|true|false]")
end)

test("reward row gaps: follower swaps title, troop, item and normal level",function()
    T.eq(ok(9,function()
        local f=CreateFrame("Frame",nil,UIParent,"GarrisonFollowerPortraitTemplate")
        local data={quality=Enum.GarrFollowerQuality.Title,portraitIconID=0,level=44,iLevel=99,
            followerTypeID=Enum.GarrisonFollowerType.FollowerType_6_0_GarrisonFollower}
        f:SetupPortrait(data)
        local title=J(f.PortraitRing:GetAtlas(),f.PortraitRingQuality:IsShown(),f.Level:GetText())
        data.isTroop,data.quality,data.portraitIconID=true,2,321
        f:SetupPortrait(data,true)
        local troop=J(f.Level:IsShown(),f.LevelBorder:IsShown(),f.PortraitRingQuality:IsShown())
        data.isTroop=false
        f:SetupPortrait(data,true)
        local ilvl=J(f.Level:GetText()==GARRISON_FOLLOWER_ITEM_LEVEL:format(99),f.LevelBorder:GetWidth())
        f:SetupPortrait(data)
        return J(title,troop,ilvl,f.Level:GetText(),f.LevelBorder:GetWidth(),f.Portrait:GetTexture())
    end,FOREVER),"returned [legionmission-portraitring-epicplus|false|44|false|false|true|true|70|44|58|321]")
end)

test("reward row gaps: recruit months, claim color, item and dressup reset",function()
    T.eq(ok(9,function()
        local row=CreateFrame("Frame",nil,UIParent,"RecruitAFriendRewardTemplate")
        local b=row.Button
        local d={monthsRequired=2,monthCost=4,iconID=12,itemID=118,mountInfo={mountID=24},claimed=false}
        row:Setup(d,true,true)
        local locked=J(b.IconOverlay:IsShown(),b.IconBorder:IsDesaturated(),b.dressupReward,b.item:GetItemID(),
            row.Months.Text:GetText()==RAF_MONTHS:format(6),row.Months.Text:GetWidth())
        local mount
        H.stub(_G,"IsModifiedClick",function(key) return key=="DRESSUP" end)
        H.stub(_G,"DressUpMount",function(id) mount=id end)
        b:OnClick()
        b:OnEnter()
        local tip=GameTooltip:GetOwner()==b and type(b.UpdateTooltip)=="function"
        b:OnLeave()
        d.claimed,d.repeatable,d.itemID,d.mountInfo=true,true,0,nil
        row:Setup(d,false,false)
        return J(locked,mount,tip,b.UpdateTooltip==nil,b.IconOverlay:IsShown(),b.CheckMark:IsShown(),b.dressupReward,b.item,
            row.Months.Text:GetText()==RAF_REPEATABLE_MONTHS:format(4),b.tooltipRightAligned)
    end,FOREVER),"returned [true|true|true|118|true|220|24|true|true|false|true|false|nil|true|false]")
end)

test("reward row gaps: recruit fanfare waits for flash and completes",function()
    T.eq(ok(9,function(ctx)
        local f=CreateFromMixins(RecruitAFriendRewardButtonWithFanfareMixin)
        local seen={}
        local function mark(v) return function() seen[#seen+1]=v end end
        f.ClaimFlashAnim={Stop=mark("stop"),Play=mark("play")}
        f.owningRecruitAFriendFrame={OnUnwrapFlashBegun=mark("notify")}
        f.ModelScene={StartUnwrapAnimation=function(_,cb) cb() end, Hide=mark("hide")}
        f:PlayClaimRewardFanfare()
        ctx.advance(0.7)
        local before=J(f:WaitingForFlash(),#seen)
        ctx.advance(0.2)
        return J(before,f:WaitingForFlash(),table.concat(seen,","))
    end,FOREVER),"returned [true|1|false|hide,stop,play,notify]")
end)

test("reward row gaps: conquest cap, season, tooltip and clear",function()
    T.eq(ok(9,function()
        local f=CreateFrame("Button",nil,UIParent,"PVPConquestRewardButton")
        local currency={maxQuantity=20,totalEarned=21}
        H.stub(C_CurrencyInfo,"GetCurrencyInfo",function(id) if id==Constants.CurrencyConsts.CONQUEST_CURRENCY_ID then return currency end end)
        local line
        H.stub(_G,"GameTooltip_AddColoredLine",function(_,v) line=v end)
        f:TryShowTooltip()
        local inactive=line==CONQUEST_REQUIRES_PVP_SEASON and EmbeddedItemTooltip:IsShown()
        f:HideTooltip()
        H.stub(_G,"ConquestFrame_HasActiveSeason",function() return true end)
        f:Setup()
        f:OnEnter()
        local full=J(f.CheckMark:IsShown(),f.Ring:IsDesaturated(),f.Icon:GetAlpha(),line==CONQUEST_PVP_WEEK_CONQUEST_COMPLETE)
        f:OnLeave()
        currency.totalEarned=19
        f:Setup()
        f:TryShowTooltip()
        local partial=J(f.CheckMark:IsShown(),f.Ring:IsDesaturated(),line==CONQUEST_PVP_WEEK_NO_CONQUEST)
        f.questID=22
        f:SetTooltipAnchor("TOP")
        f:HideTooltip()
        f:Clear()
        return J(inactive,full,partial,f.questID,f.Icon:GetAlpha(),f.questTooltipAnchor,EmbeddedItemTooltip:IsShown())
    end,FOREVER),"returned [true|true|true|0.2|true|false|false|true|nil|1|TOP|false]")
end)

test("reward row gaps: banner queue exclusivity, stop and resume",function()
    T.eq(ok(9,function()
        local seen={}
        local f={PlayBanner=function(_,v) seen[#seen+1]=v end,StopBanner=function() seen[#seen+1]="stop" end,
            ResumeBanner=function(_,v) seen[#seen+1]="resume"..v end}
        TopBannerManager_Show(f,"A")
        TopBannerManager_Show(f,"B")
        TopBannerManager_Show(f,"B",function(a,b) return a.data==b.data end)
        TopBannerManager_LoadingScreenEnabled()
        TopBannerManager_LoadingScreenDisabled()
        TopBannerManager_BannerFinished()
        local busy=not TopBannerManager_IsIdle()
        TopBannerManager_BannerFinished()
        return J(table.concat(seen,","),busy,TopBannerManager_IsIdle())
    end,FOREVER),"returned [A,stop,resumeA,B|true|true]")
end)

test("reward row gaps: renown rewards clear missing icons and pause on hover",function()
    T.eq(ok(9,function()
        local f=Mixin(CreateFrame("Frame"),CovenantRenownToastMixin)
        local rewards={{name="One",icon=12,toastDescription="A"},{name="Two",toastDescription="B"}}
        H.stub(C_CovenantSanctumUI,"GetRenownRewardsForLevel",function() return rewards end)
        f.RewardIconMouseOver=CreateFrame("Frame",nil,f)
        f.RewardIcon,f.RewardIconRing,f.RewardDescription=f:CreateTexture(),f:CreateTexture(),f:CreateFontString()
        f:SetupRewardVisuals(2,3)
        local icon=J(f.RewardIcon:GetTexture(),f.RewardIcon:GetWidth(),f.RewardDescription:GetText())
        f.bannerData={covenantID=2,renownLevel=3}
        local paused=0
        f.ShowAnim={HoldAlpha={IsPlaying=function() return true end,Pause=function() paused=paused+1 end}}
        f:OnMouseEnter()
        f:OnHoldAnimStarted()
        local owner=GameTooltip:GetOwner()==f.RewardIconMouseOver
        rewards={}
        f:SetupRewardVisuals(2,4)
        return J(icon,paused,owner,f.RewardIcon:GetWidth(),f.RewardIconRing:IsShown(),f.RewardIconMouseOver:IsShown(),
            (f.RewardDescription:GetText() or "")=="")
    end,FOREVER),"returned [12|52|A|nB|2|true|1|false|false|true]")
end)

test("reward row gaps: renown milestone, swirl and cleanup",function()
    T.eq(ok(9,function()
        local f=Mixin(CreateFrame("Frame"),CovenantCelebrationBannerMixin,CovenantRenownToastMixin)
        f:OnLoad()
        local registered=f:IsEventRegistered("COVENANT_SANCTUM_RENOWN_LEVEL_CHANGED")
        H.stub(C_Covenants,"GetActiveCovenantID",function() return 3 end)
        H.stub(C_Covenants,"GetCovenantData",function(id) if id==3 then return {textureKit="NightFae",name="Fae"} end end)
        H.stub(C_CovenantSanctumUI,"GetRenownRewardsForLevel",function() return {} end)
        H.stub(C_CovenantSanctumUI,"GetRenownLevels",function() return {{},{isMilestone=true},{}} end)
        local sound,played,swirls
        H.stub(_G,"PlaySound",function(id) sound=id end)
        f.ShowAnim={Play=function() played=true end,Stop=function() played=false end}
        f.IconSwirlModelScene=CreateFrame("Frame",nil,f)
        function f.IconSwirlModelScene:ClearEffects() swirls={} end
        function f.IconSwirlModelScene:AddDynamicEffect(effect) swirls[#swirls+1]=effect.effectID end
        f.Icon=CreateFrame("Frame",nil,f)
        f.Icon.Tex=f.Icon:CreateTexture()
        for k in ("GlowLineTop GlowLineTopAdditive GlowLineTopBottom ToastBG Stars1 Stars2 RewardIcon RewardIconRing"):gmatch("%S+") do
            f[k]=f:CreateTexture()
        end
        f.RewardIconMouseOver=CreateFrame("Frame",nil,f)
        f.RewardDescription,f.RenownLabel=f:CreateFontString(),f:CreateFontString()
        f:SetScript("OnHide",f.OnHide)
        f:OnEvent("COVENANT_SANCTUM_RENOWN_LEVEL_CHANGED",1,0)
        local skipped=TopBannerManager_IsIdle()
        f:OnEvent("COVENANT_SANCTUM_RENOWN_LEVEL_CHANGED",2,1)
        local banner=J(f.bannerData.name,played,sound,table.concat(swirls,","))
        f:StopBanner()
        return J(registered,skipped,banner,played,#swirls,TopBannerManager_IsIdle())
    end,FOREVER),"returned [true|true|Fae|true|172646|93,96|false|0|true]")
end)

test("collection row gaps: linked shoulders, hands, lookup and detached transmog data",function()
    T.eq(ok(9,function(ctx)
        local u,t=TransmogUtil,Enum.TransmogType
        ctx.state({transmog={outfitSlots={[1]={slotName="SHOULDERSLOT",collectionType=12}}}})
        local first=u.GetTransmogLocation("SHOULDERSLOT",t.Appearance,false)
        local second=u.GetTransmogLocation(3,t.Appearance,true)
        local hand=u.GetTransmogLocation(16,t.Illusion)
        local off=u.GetTransmogLocation("SECONDARYHANDSLOT",t.Appearance)
        local data=second:GetData()
        data.slotID=7
        local category=first:GetArmorCategoryID()
        ctx.state({transmog={outfitSlots={[1]={slotName="SHOULDERSLOT",collectionType=13}}}})
        InitializeSlotLocationInfo()
        return J(first:GetSlot(),second:GetSlot(),category,first:GetArmorCategoryID(),first:IsEqual(second),second:IsSecondary(),
            second:GetSlotID(),second:GetType(),second:GetLookupKey(),hand:IsMainHand(),hand:IsIllusion(),hand:IsEitherHand(),
            u.GetCorrespondingHandTransmogLocation(hand):IsAppearance(),off:IsOffHand(),off:IsEqual(u.CreateTransmogLocation(17,t.Appearance)),
            u.IsValidTransmogSlotID(2),u.GetItemLocationFromTransmogLocation(off):GetEquipmentSlot())
    end,FOREVER),"returned [1|2|12|13|false|true|3|0|301|true|true|true|true|true|true|false|17]")
end)

test("collection row gaps: equipped source fallback and pending transmog override",function()
    T.eq(ok(9,function()
        local none=Constants.Transmog.NoTransmogID
        local info={baseSourceID=33,baseVisualID=11,appliedSourceID=none,pendingSourceID=none,itemSubclass=3}
        H.stub(C_Transmog,"GetSlotVisualInfo",function() return info end)
        local loc=TransmogUtil.CreateTransmogLocation(16,Enum.TransmogType.Appearance)
        local a=TransmogUtil.GetInfoForEquippedSlot(loc)
        info.pendingSourceID,info.pendingVisualID=44,22
        local b=TransmogUtil.GetInfoForEquippedSlot(loc)
        return J(a.appliedSourceID,a.selectedVisualID,b.appliedSourceID,b.selectedSourceID,b.selectedVisualID,b.itemSubclass)
    end,FOREVER),"returned [33|11|33|44|22|3]")
end)

test("collection row gaps: azerite equipment, bag and selected tier",function()
    T.eq(ok(9,function(ctx)
        local u=AzeriteUtil
        local tiers={{azeritePowerIDs={11,12}},{azeritePowerIDs={13}}}
        ctx.character({equipment={[1]=92,[2]=21,[3]=92},bags={[0]={slots={92}}}})
        ctx.state({azerite={level=5,empoweredItems={[92]={tiers=tiers}}}})
        local slots={}
        for id,loc in u.EnumerateEquipedAzeriteEmpoweredItems() do slots[id]=loc:GetEquipmentSlot() end
        local chosen
        local source={GetAllTierInfo=function() return tiers end,IsPowerSelected=function(_,id) return id==chosen end}
        local empty=u.HasSelectedAnyAzeritePower(source)
        chosen=13
        return J(slots[1],slots[2],slots[3],u.AreAnyAzeriteEmpoweredItemsEquipped(),u.DoEquippedItemsHaveUnselectedPowers(),
            u.GetEquippedItemsUnselectedPowersCount(),u.DoesBagContainAnyAzeriteEmpoweredItems(0),u.FindAzeritePowerTier(source,13),
            empty,u.HasSelectedAnyAzeritePower(source),u.GetSelectedAzeritePowerInTier(source,2),u.IsAzeriteItemLocationBankTab({bagID=5}))
    end,FOREVER),"returned [1|nil|3|true|true|2|true|2|nil|true|13|true]")
end)

test("collection row gaps: azerite requirements ignore other classes and matching specs",function()
    T.eq(ok(9,function()
        local specs={{classID=1,specID=11},{classID=2,specID=12},{classID=1,specID=13}}
        H.stub(C_AzeriteEmpoweredItem,"GetSpecsForPower",function() return specs end)
        H.stub(_G,"UnitClass",function() return "test","TEST",1 end)
        H.stub(C_SpecializationInfo,"GetSpecializationInfo",function() return 10 end)
        H.stub(_G,"GetSpecializationInfoByID",function(id) return id,"Spec"..id end)
        local line=AzeriteUtil.GenerateRequiredSpecTooltipLine(5)
        specs[3].specID=10
        return J(line==REQUIRES_OR_SPECIALIZATIONS:format("Spec11","Spec13"),AzeriteUtil.GenerateRequiredSpecTooltipLine(5)==nil)
    end,FOREVER),"returned [true|true]")
end)

test("collection row gaps: timerunning season defaults, expansion and icon spacing",function()
    T.eq(ok(9,function()
        local u=TimerunningUtil
        local season=Constants.TimerunningConsts.TIMERUNNING_SEASON_PANDARIA
        H.stub(C_TimerunningUI,"GetActiveTimerunningSeasonID",function() return season end)
        H.stub(_G,"PlayerIsTimerunning",function() return true end)
        local first=u.GetTimerunningExpansion()
        season=Constants.TimerunningConsts.TIMERUNNING_SEASON_LEGION
        local second=u.GetTimerunningExpansion()
        season=91
        return J(first,second,u.GetTimerunningExpansion(),u.GetTimerunningBannerHeaderText()=="",u.GetTimerunningChoiceDesc()=="",
            u.TimerunningEnabledForPlayer(),u.AddLargeIcon("A")==CreateAtlasMarkup("timerunning-glues-icon",12,12).." A",
            u.AddSmallIcon("A")==CreateAtlasMarkup("timerunning-glues-icon",12,12).."A",
            u.AddTinyIcon("A")==CreateAtlasMarkup("timerunning-glues-icon-small",9,12).."A")
    end,FOREVER),"returned [4|6|0|true|true|true|true|true|true]")
end)

test("collection row gaps: warband ownership, contextual favorites, filters and stale selection",function()
    T.eq(ok(9,function(ctx)
        local api=C_WarbandScene
        ctx.state({account={warbandScenes={available=true,randomEntryID=21,entries={
            [4]={name="Camp",quality=2,textureKit="camp",source="Find",description="Desc",owned=true},
            [5]={name="Tower",quality=2,textureKit="tower",source="Quest"},
            [21]={name="Random",quality=2,textureKit="random",owned=true},
        }}}})
        local f=CreateFrame("Button",nil,UIParent,"WarbandSceneTemplate")
        local log=watch("WARBAND_SCENE_FAVORITES_UPDATED")
        local click,count=nil,0
        H.stub(MenuUtil,"CreateContextMenu",function(owner,build)
            count=count+1
            build(owner,{SetTag=function() end,CreateButton=function(_,label,cb) click=cb end})
        end)
        f:Init({warbandSceneID=5})
        f:OnMouseUp("RightButton",true)
        f:OnEnter()
        local locked=J(f.Icon:IsDesaturated(),GetAppropriateTooltip():GetOwner()==f)
        f:OnLeave()
        f:Init({warbandSceneID=21})
        f:OnMouseUp("RightButton",true)
        f:Init({warbandSceneID=4})
        local row=api.GetWarbandSceneEntry(4)
        row.name="mutated"
        f:OnMouseUp("RightButton",false)
        f:OnMouseUp("RightButton",true)
        click()
        f:UpdateWarbandSceneData()
        local found=api.SearchWarbandSceneEntries({favoritesOnly=true,ownedOnly=true})
        local state=J(count,f.Name:GetText(),f.Icon:GetAtlas(),f.SlotFavorite:IsShown(),f:GetIsFavorite(),#found,found[1])
        f:Init({warbandSceneID=999})
        return J(locked,state,f:GetWarbandSceneID(),f:GetIsOwned(),api.WarbandScenesAvailable(),#log)
    end,FOREVER),"returned [true|true|1|Camp|camp|true|true|1|4|nil|nil|true|1]")
end)

test("class power gaps: Era has no class power bar mixin",function()
    T.eq(ok(9,function() return type(rawget(_G,"ClassPowerBar")) end,ERA),"returned [nil]")
end)

test("class power gaps: unit and token filtering preserve handled status",function()
    T.eq(ok(9,function()
        local owner=CreateFrame("Frame")
        local bar=Mixin(CreateFrame("Frame",nil,CreateFrame("Frame",nil,owner)),ClassPowerBar)
        local fallback=bar:GetUnit()
        owner.unit="party1"
        local inherited=bar:GetUnit()
        bar.unit="player"
        local n=0
        function bar:UpdatePower() n=n+1 end
        bar:SetPowerTokens("RAGE","MANA")
        local first=bar:OnEvent("UNIT_POWER_FREQUENT","player","MANA")
        bar:SetPowerTokens("ENERGY")
        local ignored=bar:OnEvent("UNIT_POWER_FREQUENT","player","MANA")
        local other=bar:OnEvent("UNIT_POWER_FREQUENT","party1","ENERGY")
        local valid=bar:OnEvent("UNIT_POWER_FREQUENT","player","ENERGY")
        bar:OnEvent("UNIT_DISPLAYPOWER","party1")
        bar:OnEvent("PLAYER_ENTERING_WORLD")
        return J(fallback,inherited,bar:GetUnit(),first,ignored,other,valid,n,bar:UsesPowerToken("RAGE"),bar:OnEvent("BAG_UPDATE"))
    end,FOREVER),"returned [player|party1|player|true|true|false|true|4|nil|false]")
end)

test("class power gaps: class and spec gate subscriptions through talent changes",function()
    T.eq(ok(9,function(ctx)
        ctx.character({player={class="WARRIOR"},talents={selectedSpec=1,tabs={{id=71},{id=72}}}})
        local bar=Mixin(CreateFrame("Frame"),ClassPowerBar)
        bar.unit,bar.class,bar.spec="player","MAGE",1
        local updates={}
        function bar:UpdatePower() updates[#updates+1]=tostring(self:IsShown()) end
        bar:SetPowerTokens("RAGE")
        bar:SetScript("OnEvent",bar.OnEvent)
        bar:OnLoad()
        local inactive=J(bar:IsShown(),bar:IsEventRegistered("PLAYER_TALENT_UPDATE"))
        bar.class="WARRIOR"
        local active=J(bar:Setup(),PlayerFrame.classPowerBar==bar,bar:IsEventRegistered("UNIT_POWER_FREQUENT"))
        ctx.fire("UNIT_POWER_FREQUENT","player","RAGE")
        bar.spec=2
        ctx.fire("PLAYER_TALENT_UPDATE")
        local hidden=J(bar:IsShown(),bar:IsEventRegistered("PLAYER_TALENT_UPDATE"),bar:IsEventRegistered("UNIT_POWER_FREQUENT"),
            bar:IsEventRegistered("PLAYER_ENTERING_WORLD"),bar:IsEventRegistered("UNIT_DISPLAYPOWER"))
        bar.spec=nil
        ctx.fire("PLAYER_TALENT_UPDATE")
        return J(inactive,active,hidden,table.concat(updates,","))
    end,FOREVER),"returned [false|false|true|true|true|player|false|true|false|false|false|true,false,true]")
end)

test("class power gaps: tooltip scripts require both title and text",function()
    T.eq(ok(9,function()
        local bar=Mixin(CreateFrame("Frame"),ClassPowerBar)
        bar:SetTooltip("Energy","Spend energy")
        bar:GetScript("OnEnter")(bar)
        local shown=J(GameTooltip:GetOwner()==bar,GameTooltip:IsShown(),GameTooltip:NumLines())
        bar:GetScript("OnLeave")(bar)
        bar:SetTooltip("Energy",nil)
        return J(shown,GameTooltip:IsShown(),bar:GetScript("OnEnter"),bar:GetScript("OnLeave"))
    end,FOREVER),"returned [true|true|2|false|nil|nil]")
end)

test("class power gaps: visible fades resume current alpha and hidden textures snap",function()
    T.eq(ok(9,function()
        local bar=Mixin(CreateFrame("Frame"),ClassPowerBar)
        local tex=bar:CreateTexture()
        local function group()
            return {AlphaAnim={SetFromAlpha=function(self,v) self.from=v end},
                Stop=function(self) self.playing=false tex:SetAlpha(0) end,
                Play=function(self) self.playing=true end}
        end
        local frame={Fadein=group(),Fadeout=group()}
        local function byte(v) return math.floor(v*255+.5) end
        tex:SetAlpha(.25)
        bar:TurnOn(frame,tex,1)
        local first=J(frame.on,frame.Fadein.playing,byte(frame.Fadein.AlphaAnim.from),byte(tex:GetAlpha()))
        bar:TurnOff(frame,tex,0)
        local second=J(frame.on,frame.Fadein.playing,frame.Fadeout.playing,byte(frame.Fadeout.AlphaAnim.from))
        tex:Hide()
        bar:TurnOn(frame,tex,.75)
        local third=J(frame.Fadein.playing,frame.Fadeout.playing,byte(tex:GetAlpha()))
        bar:TurnOff(frame,tex,1)
        local unchanged=tex:GetAlpha()
        bar:TurnOff(frame,tex,.5)
        return J(first,second,third,byte(unchanged),byte(tex:GetAlpha()))
    end,FOREVER),"returned [true|true|64|64|false|false|true|64|false|false|191|191|128]")
end)

for _,client in ipairs({"era","forever"}) do
    local label="message history gaps: "..client.." "
    local function messageClient()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return CreateFrame("ScrollingMessageFrame",nil,UIParent)
    end
    test(label.."circular writes, exhaustion, resizing and iteration order",function()
        messageClient()
        local b=CreateCircularBuffer(3)
        T.ok(b:IsEmpty())
        T.eq(b:RemoveIf(function() return true end),false)
        T.eq(b:PushFront(2),1)
        T.eq(b:PushBack(1),1)
        T.eq(b:PushFront(3),3)
        T.eq(b:PushBack(0),nil)
        T.eq(b:PushFront(4),1)
        T.eq(b:GetEntryAtIndex(0),nil)
        T.eq(b:GetEntryAtIndex(4),nil)
        local newest,oldest={},{}
        for _,v in b:EnumerateIndexedEntries() do newest[#newest+1]=v end
        for _,v in b:ReverseEnumerateIndexedEntries() do oldest[#oldest+1]=v end
        T.same(newest,{4,3,2})
        T.same(oldest,{2,3,4})
        b:SetMaxNumElements(2)
        T.eq(b:GetEntryAtIndex(2),3)
        b:SetMaxNumElements(5)
        T.eq(b:GetEntryAtIndex(1),4)
        T.ok(b:RemoveIf(function(v) return v==3 end))
        T.eq(b:GetNumElements(),1)
        b:Clear()
        T.eq(b:GetNumElements(),0)
    end)
    test(label.."backfill, sparse metadata, transforms and independent history",function()
        local f=messageClient()
        T.ok(IsScrollingMessageFrame(f))
        T.eq(f:GetMaxLines(),120)
        f:SetMaxLines(3)
        f:AddMessage("two",1,0,0,"tag",nil,8,nil)
        f:BackFillMessage("one")
        f:AddMessage("three")
        f:BackFillMessage("ignored")
        T.eq(f:GetNumMessages(),3)
        T.eq(select("#",f:GetMessageInfo(2)),8)
        T.eq(select(7,f:GetMessageInfo(2)),8)
        local visited={}
        f:ForEachMessage(function(entry) visited[#visited+1]=entry.message; return #visited==2 end)
        T.same(visited,{"three","two"})
        f:AdjustMessageColors(function(_,r) return r==1,0,1,0 end)
        f:TransformMessages(function(_,_,g) return g==1 end,function(msg,...) return msg.."!",... end)
        f:RemoveMessagesByPredicate(function(msg) return msg=="one" end)
        local lines={}
        f:ForEachMessageInfoText(function(msg) lines[#lines+1]=msg end)
        T.same(lines,{"two!","three"})
        T.eq(select(3,f:GetMessageInfo(1)),1)
        T.eq(select(7,f:GetMessageInfo(1)),8)
        T.eq(CreateFrame("ScrollingMessageFrame"):GetNumMessages(),0)
    end)
    test(label.."scroll callbacks, anchoring on insertion and clearing",function()
        local f=messageClient()
        for i=1,7 do f:AddMessage(tostring(i)) end
        local offsets={}
        f:SetOnScrollChangedCallback(function(owner,offset)
            T.eq(owner,f)
            offsets[#offsets+1]=offset
        end)
        f:ScrollUp()
        f:AddMessage("8")
        f:SetScrollAllowed(false)
        f:ScrollDown()
        T.eq(f:GetScrollOffset(),2)
        f:ScrollToTop()
        f:SetScrollOffset(100)
        T.ok(f:AtTop())
        f:SetScrollAllowed(true)
        f:PageDown()
        T.eq(f:GetScrollOffset(),6)
        f:Clear()
        T.ok(f:AtBottom())
        T.eq(f:GetNumMessages(),0)
        T.same(offsets,{1,2,7,6,0})
    end)
    test(label.."layout, refresh, fading and pooled lines",function()
        local f=messageClient()
        f:SetSize(160,40)
        f:SetFont("Fonts\\ARIALN.TTF",12,"")
        f:SetTextColor(.3,.5,.7)
        f:SetInsertMode(SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP)
        local refresh=0
        f:AddOnDisplayRefreshedCallback(function(frame) T.eq(frame,f); refresh=refresh+1 end)
        f:AddMessage("one",1,0,0)
        f:AddMessage("two")
        f:RefreshIfNecessary()
        f:RefreshIfNecessary()
        T.eq(refresh,1)
        T.eq(f:GetNumVisibleLines(),f:CalculateNumVisibleLines()-1)
        local line=f.visibleLines[1]
        T.eq(line:GetText(),"two")
        T.eq(line:GetPoint(),"TOPLEFT")
        T.eq(line:GetTextColor(),.3)
        T.eq(f.visibleLines[2]:GetTextColor(),1)
        T.eq(f:CalculateLineAlphaValueFromTimestamp(11.5,0),.5)
        line.messageInfo.timestamp=GetTime()-14
        f.overrideFadeTimestamp=line.messageInfo.timestamp
        f.oldestFadingLineTimestamp=line.messageInfo.timestamp
        f:UpdateFading()
        T.eq(line:IsShown(),false)
        f:ResetAllFadeTimes()
        f:RefreshIfNecessary()
        T.ok(line:IsShown())
        f:SetHeight(10)
        f:RefreshIfNecessary()
        T.eq(f:GetNumVisibleLines(),1)
    end)
    test(label.."text selection follows visual order and resets on hide",function()
        local f=messageClient()
        f:SetSize(120,45)
        f:AddMessage("first")
        f:AddMessage("next")
        f:RefreshIfNecessary()
        f:SetTextCopyable(true)
        f.selectingVisibleLineIndex,f.selectingCharacterIndex=2,3
        f.FindCharacterAndLineIndexAtCoordinate=function() return 3,1 end
        T.eq(f:GatherSelectedText(0,0),"rst\nne")
        f:SetInsertMode(SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP)
        T.eq(f:GatherSelectedText(0,0),"ext\nfir")
        f:Hide()
        T.eq(f:IsSelectingText(),false)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="account settings gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        local f=Mixin(CreateFrame("Frame"),EditModeAccountSettingsMixin)
        f.settingsCheckButtons={}
        return f
    end
    local function control(checked,enabled)
        local c=CreateFrame("Frame")
        c.checked=checked
        function c:IsControlChecked() return self.checked end
        function c:SetControlChecked(value) self.checked=value end
        function c:ShouldEnable() return enabled end
        function c:SetCallback(fn) self.changed=fn end
        function c:SetMouseOverCallback(fn) self.hover=fn end
        return c
    end
    local function widget(name)
        local frame=CreateFrame("Frame")
        function frame:HighlightSystem() self.highlight=true end
        function frame:ClearHighlight() self.highlight=false end
        function frame:ShowEditInstructions(...) self.instructions={...} end
        function frame:SetIsInEditMode(value) self.edit=value end
        function frame:SetIsEditing(value) self.edit=value end
        function frame:UpdateShownState() self.updates=(self.updates or 0)+1 end
        function frame:UpdateAuraButtons() self:UpdateShownState() end
        H.stub(_G,name,frame)
        return frame
    end
    test(label.."layout respects advanced groups, flavor and expansion state",function()
        local f=start()
        local manager=EditModeManagerFrame
        local count,advanced,record=0,false
        H.stub(manager,"Layout",function() count=count+1 end)
        H.stub(manager,"AreAdvancedOptionsEnabled",function() return advanced end)
        H.stub(manager,"OnAccountSettingChanged",function(_,key,val) record={key,val} end)
        local function frame() return CreateFrame("Frame") end
        local basic,detail=frame(),frame()
        detail.FramesContainer,detail.CombatContainer,detail.MiscContainer=frame(),frame(),frame()
        f.Expander={Label=f:CreateFontString()}
        local container=frame()
        f.SettingsContainer=container
        container.ScrollChild={BasicOptionsContainer=basic,AdvancedOptionsContainer=detail}
        for key in pairs(EditModeAccountSettingsMixin) do
            local name=key:match("^Set(.-)Shown$")
            if name then container[name]=control(false,true) end
        end
        local cast=container.CastBar
        cast.category,cast.isBasicOption,cast.basicLayoutIndex,cast.advancedLayoutIndex=2,true,6,2
        container.PetFrame.category=1
        f:OnLoad()
        T.eq(count,1)
        T.ok(cast:IsShown() and not container.PetFrame:IsShown())
        T.eq(cast:GetParent(),basic)
        T.eq(cast.layoutIndex,6)
        T.eq(container.EncounterBar.shouldHide,true)
        T.eq(container.TotemActionBar.shouldHide,client=="era")
        T.eq(container.PersonalResourceDisplay.hover,nil)
        local changed,hover
        f.SetCastBarShown=function(_,a,b) changed={a,b} end
        f.SetCastBarMouseOver=function(_,value) hover=value end
        cast.changed(true,false)
        cast.hover(true)
        T.same(changed,{true,false})
        T.eq(hover,true)
        advanced=true
        f:SetExpandedState(true,false)
        T.eq(record,nil)
        T.eq(cast:GetParent(),detail.CombatContainer)
        T.eq(container.PetFrame:GetParent(),detail.FramesContainer)
        T.eq(cast.layoutIndex,2)
        T.ok(detail:IsShown() and not basic:IsShown())
        f:ToggleExpandedState()
        T.same(record,{Enum.EditModeAccountSetting.SettingsExpanded,false})
        T.eq(count,3)
        T.eq(container:IsShown(),false)
    end)
    test(label.."temporary action bar visibility restores original state",function()
        local f=start()
        local bar=widget("StanceBar")
        bar.GetName=function() return "StanceBar" end
        local button=control(true)
        f.settingsCheckButtons.StanceBar=button
        f.oldActionBarSettings={}
        bar:Hide()
        f:SetupActionBar(bar)
        T.ok(bar:IsShown() and bar.highlight and bar.editModeForceShow)
        f:SetStanceBarShown(false,false)
        T.eq(button.checked,false)
        T.eq(bar:IsShown(),true)
        local record
        H.stub(EditModeManagerFrame,"OnAccountSettingChanged",function(_,key,val) record={key,val} end)
        f:SetStanceBarShown(false,true)
        T.same(record,{Enum.EditModeAccountSetting.ShowStanceBar,false})
        T.same({bar:IsShown(),bar.editModeForceShow,bar.highlight},{false,false,false})
        bar:Show()
        f:SetupActionBar(bar)
        T.eq(button.checked,true)
        f:ResetActionBarShown(bar)
        T.ok(bar:IsShown())
    end)
    test(label.."player controls refresh independently and aura highlights honor enablement",function()
        local f=start()
        local cast,pet=widget("PlayerCastingBarFrame"),widget("PetFrame")
        local buff,debuff,defense=widget("BuffFrame"),widget("DebuffFrame"),widget("ExternalDefensivesFrame")
        f.settingsCheckButtons.CastBar=control(false)
        f.settingsCheckButtons.PetFrame=control(false)
        f.settingsCheckButtons.BuffsAndDebuffs=control(true)
        f.settingsCheckButtons.ExternalDefensives=control(true,false)
        f:SetupPetFrame()
        f:RefreshPetFrame()
        T.ok(pet.highlight and pet.isInEditMode)
        f:SetCastBarShown(true,false)
        T.eq(cast.updates,nil)
        local record
        H.stub(EditModeManagerFrame,"OnAccountSettingChanged",function(_,key,value) record={key,value} end)
        f:SetCastBarShown(true,true)
        T.same(record,{Enum.EditModeAccountSetting.ShowCastBar,true})
        T.ok(cast.isInEditMode and cast.highlight)
        f:RefreshBuffsAndDebuffs()
        f:RefreshExternalDefensives()
        T.ok(buff.edit and debuff.highlight)
        T.same({buff.updates,debuff.updates,defense.updates},{1,1,1})
        T.same({defense.edit,defense.highlight},{false,false})
        f:SetBuffsAndDebuffsMouseOver(true,7)
        T.same(buff.instructions,{true,7})
        T.same(debuff.instructions,{true,7})
    end)
    test(label.."cooldowns and resource display use client refresh route",function()
        local f=start()
        local views={widget("EssentialCooldownViewer"),widget("UtilityCooldownViewer"),widget("BuffIconCooldownViewer"),widget("BuffBarCooldownViewer")}
        local personal=widget("PersonalResourceDisplayFrame")
        f.settingsCheckButtons.CooldownViewer=control(true,false)
        f.settingsCheckButtons.PersonalResourceDisplay=control(true)
        local events={}
        H.stub(EventRegistry,"TriggerEvent",function(_,name,value) events[name]=value end)
        f:RefreshCooldownViewer()
        f:RefreshPersonalResourceDisplay()
        f:SetCooldownViewerMouseOver(true)
        for _,view in ipairs(views) do T.same(view.instructions,{true}) end
        if client=="era" then
            T.eq(views[4].edit,false)
            T.ok(personal.edit and personal.highlight)
            T.eq(f.SetupSwingTimer,nil)
        else
            T.eq(events["EditMode.RefreshCooldownViewer"],false)
            T.eq(events["EditMode.RefreshPersonalResourceDisplay"],true)
            T.eq(views[1].edit,nil)
            local meter=widget("DamageMeter")
            f.settingsCheckButtons.DamageMeter=control(true,true)
            f:RefreshDamageMeter()
            T.ok(meter.edit and meter.highlight)
        end
    end)
    test(label.."each toggle writes only on input and delegates to its own refresh",function()
        local f=start()
        local record,refreshed
        H.stub(EditModeManagerFrame,"OnAccountSettingChanged",function(_,key,val) record={key,val} end)
        local count=0
        for key in pairs(EditModeAccountSettingsMixin) do
            local name=key:match("^Set(.-)Shown$")
            if name and name~="ActionBar" and name~="StanceBar" and name~="PossessActionBar" and name~="PetActionBar" then
                count=count+1
                local button=control(false,true)
                f.settingsCheckButtons[name]=button
                f["Refresh"..name]=function() refreshed=name end
                record,refreshed=nil,nil
                f[key](f,true,false)
                T.eq(button.checked,true,key)
                T.eq(record,nil,key)
                T.eq(refreshed,nil,key)
                f[key](f,false,true)
                T.eq(button.checked,true,key)
                T.same(record,{Enum.EditModeAccountSetting["Show"..name],false})
                T.eq(refreshed,name,key)
            end
        end
        T.eq(count,client=="era" and 25 or 29)
    end)
    test(label.."temporary unit changes restore target and clear a removed focus",function()
        local f=start()
        local target,focus=widget("TargetFrame"),widget("FocusFrame")
        target:Hide()
        f.settingsCheckButtons.TargetAndFocus=control(true)
        local units={target="First",focus="Second"}
        local changes={}
        H.stub(_G,"UnitName",function(unit) return units[unit] end)
        H.stub(_G,"TargetUnit",function(unit) changes[#changes+1]="target "..unit end)
        H.stub(_G,"FocusUnit",function(unit) changes[#changes+1]="focus "..unit end)
        H.stub(_G,"ClearFocus",function() changes[#changes+1]="clear focus" end)
        f:RefreshTargetAndFocus()
        T.ok(target.highlight and focus.highlight)
        T.ok(f:IsEventRegistered("PLAYER_TARGET_CHANGED"))
        T.same(changes,{"target player"})
        units.focus=nil
        f:OnEvent("PLAYER_FOCUS_CHANGED")
        T.ok(f:IsEventRegistered("PLAYER_FOCUS_CHANGED"))
        f:ResetTargetAndFocus()
        T.same(changes,{"target player","focus player","target First","clear focus"})
        T.eq(f.oldTargetName,nil)
        T.eq(f.oldFocusName,nil)
        T.eq(f:IsEventRegistered("PLAYER_TARGET_CHANGED"),false)
        T.eq(f:IsEventRegistered("PLAYER_FOCUS_CHANGED"),false)
    end)
    test(label.."mode entry and exit call client specific setup in order",function()
        local f=start()
        local calls={}
        for key in pairs(EditModeAccountSettingsMixin) do
            if key:match("^Setup") or key:match("^Refresh") or key:match("^Reset") then
                f[key]=function() calls[#calls+1]=key end
            end
        end
        f:OnEditModeEnter()
        T.eq(type(f.oldActionBarSettings),"table")
        T.eq(calls[1],"SetupActionBar")
        T.eq(calls[4],"SetupStatusTrackingBar2")
        T.eq(calls[#calls],client=="era" and "RefreshPetFrame" or "RefreshSwingTimer")
        calls={}
        f:OnEditModeExit()
        T.eq(calls[1],"ResetTargetAndFocus")
        T.eq(calls[#calls],"ResetActionBarShown")
        T.eq(#calls,client=="era" and 6 or 9)
    end)
    test(label.."inverted disabled checkboxes enable on shift release and dispatch hover",function()
        start()
        local f=Mixin(CreateFrame("Frame"),EditModeCheckButtonMixin)
        f.Label=f:CreateFontString()
        f.Button=CreateFrame("CheckButton",nil,f)
        local value,seen,click=true,{},0
        f.shouldEnableCVarName,f.shouldEnableCVarInverted,f.allowAutoEnableCVar="ctTest",true,true
        H.stub(CVarCallbackRegistry,"GetCVarValueBool",function() return value end)
        H.stub(_G,"SetCVar",function(key,v) if key=="ctTest" then value=v end end)
        H.stub(_G,"IsShiftKeyDown",function() return true end)
        f:SetMouseOverCallback(function(v) seen[#seen+1]=v end)
        function f:OnCheckButtonClick() click=click+1 end
        f:EditModeCheckButton_OnLoad()
        f:EditModeCheckButton_OnShow()
        T.eq(f.Button:IsEnabled(),false)
        f.Button:GetScript("OnMouseUp")(f.Button)
        T.eq(value,false)
        T.ok(f.Button:IsEnabled())
        f.Button:GetScript("OnClick")(f.Button)
        T.eq(click,1)
        f.Button:GetScript("OnEnter")(f.Button)
        f.Button:GetScript("OnLeave")(f.Button)
        T.same(seen,{true,false})
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="text size gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return TextSizeManager
    end
    test(label.."scale bounds, weighting and client settings",function()
        local m=start()
        T.eq(m:GetInitialUpdateEvents(),"VARIABLES_LOADED")
        T.eq(m:GetMinimumScale(),0.8)
        T.eq(m:GetScale(-1),0.8)
        m:SetMinimumScale()
        T.eq(m:GetMinimumScale(),0.5)
        T.eq(m:GetDefaultScaleWeight(),0.5)
        T.eq(m:GetWeightedScale(2,{scaleWeight=0.25}),2)
        T.eq(m:GetWeightedScale(2,{useScaleWeight=true}),1.5)
        T.eq(m:GetWeightedScale(2,{useScaleWeight=true,scaleWeight=0}),1)
        T.eq(m:GetWeightedScale(0.5,{useScaleWeight=true,scaleWeight=0.25}),0.875)
        if client=="era" then
            T.eq(m:GetCVarName(),"userFontScale")
            T.eq(m.GetCVarNames,nil)
            m:SetCVarName("ctScale")
        else
            T.same(m:GetCVarNames(),{"userFontScale","userFontScaleGlue"})
            T.eq(m:GetReadCVarName(),"userFontScale")
            T.eq(m:GetSettingDefaultValue(),1)
            m:SetCVarNames("ctScale","ctGlue")
        end
        m:SetSettingValue(1.5)
        T.eq(tonumber(GetCVar("ctScale")),1.5)
        T.eq(tonumber(GetCVar("ctGlue")),client=="forever" and 1.5 or nil)
        T.eq(m:GetScaledValue(20),30)
        T.eq(m:GetScaledValueWeighted(20,{useScaleWeight=true}),25)
    end)
    test(label.."font info and scalable font snapshots retain base heights",function()
        local m=start()
        local f=CreateFont("CTScaleFont")
        f:SetFont("Fonts/Fixture.ttf",16,"OUTLINE")
        f:SetTextColor(.2,.3,.4,.5)
        f:SetShadowOffset(2,-3)
        f:SetShadowColor(0,0,0,1)
        f.canBeUserScaled=true
        local fixed=CreateFont("CTFixedFont")
        local info=GetFontInfo(f)
        T.eq(info.outline,"OUTLINE")
        T.eq(select(4,info.color:GetRGBA()),.5)
        T.eq(info.shadow.x,2)
        T.eq(info.shadow.y,-3)
        T.eq(select(4,info.shadow.color:GetRGBA()),1)
        T.eq(GetFontInfo("CTScaleFont").fontObject,f)
        T.eq(GetFontInfo("CTMissingFont"),nil)
        m:BuildFonts()
        T.eq(m:GetFonts().CTFixedFont,nil)
        T.eq(m:GetFontBaseHeight("CTFixedFont"),0)
        T.eq(m:GetResizedFontHeight("CTScaleFont",1.5),24)
        m:SetTextScale(2)
        T.eq(GetFontInfo(f).height,32)
        m:UpdateFonts(1.5)
        T.eq(GetFontInfo(f).height,24)
        T.eq(info.height,16)
        T.eq(GetFontInfo(fixed).height,12)
    end)
    test(label.."registration timing, CVar and one-shot startup notifications",function()
        local m=start()
        local log,info={},{}
        local obj={OnTextScaleUpdated=function(self,scale,data)
            T.eq(data,info)
            log[#log+1]=scale
        end}
        EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated",function(_,scale)
            log[#log+1]="system "..scale
        end)
        m:RegisterObject(obj,info)
        T.same(log,client=="forever" and {1} or {})
        log={}
        EventRegistry:TriggerEvent("VARIABLES_LOADED")
        EventRegistry:TriggerEvent("VARIABLES_LOADED")
        T.same(log,{1,"system 1"})
        log={}
        EventRegistry:TriggerEvent("CVAR_UPDATE","userFontScaleGlue","2")
        EventRegistry:TriggerEvent("CVAR_UPDATE","userFontScale","1.5")
        T.same(log,{1.5,"system 1.5"})
        local other={OnTextScaleUpdated=function(self,scale,data)
            T.eq(data,self)
            self.scale=scale
        end}
        m:RegisterObject(other)
        m:UpdateObject(other)
        T.eq(other.scale,1)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="voice test gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
    end
    local function row(template)
        local f=CreateFrame("Frame",nil,UIParent,template)
        local initializer={data={},GetIndent=function() return 4 end,GetName=function() return "Test" end,
            GetTooltip=function() return "Tip" end,GetParentInitializer=function() end,
            GetEvaluateStateFrameEvents=function() end,GetEvaluateStateCVars=function() end,
            IsParentInitializerInLayout=function() return false end,IsNewTagShown=function() return false end,
            ShouldShow=function() return true end,EvaluateModifyPredicates=function() return true end}
        function f:GetElementData() return initializer end
        f:Init(initializer)
        return f,initializer
    end
    test(label.."capture restores the saved channel once and consumes client-specific stop events",function()
        start()
        local log={}
        H.stub(C_VoiceChat,"GetActiveChannelID",function() return 5 end)
        H.stub(C_VoiceChat,"BeginLocalCapture",function(listen) log[#log+1]=listen end)
        H.stub(C_VoiceChat,"EndLocalCapture",function() log[#log+1]="stop" end)
        H.stub(C_VoiceChat,"ActivateChannel",function(id) log[#log+1]=id end)
        local f,init=row("VoiceTestMicrophoneTemplate")
        T.eq(f.data,init.data)
        T.ok(f:IsEventRegistered("VOICE_CHAT_AUDIO_CAPTURE_ENERGY"))
        T.eq(f:IsEventRegistered("VOICE_CHAT_AUDIO_CAPTURE_STOPPED"),client=="forever")
        local status=f.VUMeter.Status
        f:UpdateVUMeter(false,.5)
        T.eq(status:GetValue(),0)
        f.ToggleTest:Click()
        f:BeginInputDeviceTest()
        T.same(log,{true})
        T.eq(f.ToggleTest.Texture:GetTexture(),"Interface\\OptionsFrame\\VoiceChat-Record")
        f:OnEvent("VOICE_CHAT_AUDIO_CAPTURE_ENERGY",true,.75)
        T.eq(status:GetValue(),.75)
        T.same({status:GetStatusBarColor()},{0,1,0,1})
        f:OnEvent("VOICE_CHAT_AUDIO_CAPTURE_STOPPED")
        T.eq(f.data.isTesting,client=="era")
        if client=="era" then f.ToggleTest:Click() end
        T.eq(f.ToggleTest.Texture:GetTexture(),"Interface\\OptionsFrame\\VoiceChat-Play")
        f:EndInputDeviceTest()
        T.same(log,{true,"stop",5})
        T.eq(status:GetValue(),0)
        T.eq(f.data.currentActiveChannel,5)
        f:BeginInputDeviceTest()
        f:OnEvent("ADDONS_UNLOADING")
        T.same(log,{true,"stop",5,true,"stop",5})
        f:Release()
        T.eq(f.data,nil)
        T.ok(not f:IsEventRegistered("VOICE_CHAT_AUDIO_CAPTURE_ENERGY"))
    end)
    test(label.."push to talk reuses one key button and applies changes through the manager",function()
        start()
        local log={}
        H.stub(_G,"SettingsPanel",{OnKeybindStartedListening=function(_,key,slot) log[#log+1]=key..slot end,
            OnKeybindStoppedListening=function() log[#log+1]="stop" end,
            OnKeybindRebindSuccess=function() log[#log+1]="bound" end})
        local f,init=row("VoicePushToTalkTemplate")
        local b=f.PushToTalkKeybindButton
        T.eq(b:GetWidth(),140)
        T.eq(b.selectedHighlight:GetWidth(),140)
        b:OnClick("LeftButton",false)
        b:OnKeyDown("LCTRL")
        T.ok(b:IsBindingModeActive())
        b:OnKeyDown("K")
        T.same(log,{"TOGGLE_VOICE_PUSH_TO_TALK1","stop","bound"})
        T.same(C_VoiceChat.GetPushToTalkBinding(),{"LCTRL","K"})
        T.eq(b:IsBindingModeActive(),false)
        b:OnKeyUp("K")
        f:Release()
        init.EvaluateModifyPredicates=function() return false end
        f:Init(init)
        T.eq(f.PushToTalkKeybindButton,b)
        T.eq(b:IsEnabled(),client=="era")
    end)
    test(label.."pending binds fan out by type and Forever locking drops partial changes",function()
        start()
        local m=CustomBindingManager
        local id=Enum.CustomBindingType.VoicePushToTalk
        local function button()
            local h=CustomBindingHandler:CreateHandler(id)
            return m:RegisterHandlerAndCreateButton(h,"CustomBindingButtonTemplate",UIParent)
        end
        local a,b=button(),button()
        C_VoiceChat.SetPushToTalkBinding({"K"})
        a:OnClick("RightButton",false)
        a:OnKeyDown("LALT")
        T.same(m:GetPendingBind(id).keys,{"LALT"})
        T.eq(a:GetText(),b:GetText())
        if client=="forever" then
            m:SetLockedPredicate(id,function() return true end)
            T.eq(a:IsEnabled(),false)
            T.eq(b:IsEnabled(),false)
            T.eq(m:GetPendingBind(id),nil)
            m:SetLockedPredicate(id,nil)
            T.ok(a:IsEnabled())
        else
            a:OnKeyDown("ESCAPE")
            m:OnDismissed(id,false)
        end
        T.eq(a:IsBindingModeActive(),false)
        T.same(C_VoiceChat.GetPushToTalkBinding(),{"K"})
        m:SetHandlerRegistered(b,false)
        b:SetText("detached")
        m:Unbind(id)
        T.eq(b:GetText(),"detached")
        m:OnDismissed(id,true)
        T.same(C_VoiceChat.GetPushToTalkBinding(),{})
    end)
    test(label.."microphone warning names the game and requests access only on click",function()
        start()
        local opened=0
        H.stub(_G,"C_MacOptions",{GetGameBundleName=function() return "Test" end,
            OpenMicrophoneRequestDialogue=function() opened=opened+1 end})
        H.stub(_G,"MAC_MIC_PREMISSIONS_NOTIFICATION","Access %s")
        local f=CreateFrame("Frame",nil,UIParent,"MacMicrophoneAccessWarningTemplate")
        T.eq(f.Label:GetText(),"Access Test")
        T.eq(opened,0)
        f.OpenAccessButton:Click()
        T.eq(opened,1)
    end)
end
for _,client in ipairs({"era","forever"}) do
    local label="panel spell gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return st
    end
    test(label.."stock template follows replacements, hover and cooldown events",function()
        start()
        local ids,sets,clears={},0,0
        H.stub(C_Spell,"GetSpellInfo",function(id) if id==7 then return {name="Spark",iconID=70} end end)
        H.stub(C_Spell,"GetSpellCooldown",function(id) if id==7 then return {startTime=4,duration=3,isEnabled=true} end end)
        H.stub(_G,"CooldownFrame_Set",function(c,start,duration,enabled)
            T.same({start,duration,enabled},{4,3,true})
            sets=sets+1
        end)
        H.stub(_G,"CooldownFrame_Clear",function() clears=clears+1 end)
        H.stub(GameTooltip,"SetSpellByID",function(_,id) ids[#ids+1]=id end)
        local f=CreateFrame("Frame",nil,UIParent,"UIPanelSpellButtonFrameTemplate")
        local b=f.Button
        f:SetSpellID(7)
        T.eq(b.Icon:GetTexture(),70)
        T.eq(f.Label:GetText(),"Spark")
        T.ok(sets>0)
        b:GetScript("OnEnter")(b)
        T.eq(GameTooltip:GetOwner(),b)
        f:OnEvent("SPELL_UPDATE_COOLDOWN")
        T.same(ids,{7,7})
        GameTooltip:SetOwner(UIParent,"ANCHOR_RIGHT")
        f:OnEvent("SPELL_UPDATE_COOLDOWN")
        T.eq(#ids,2)
        b:GetScript("OnLeave")(b)
        T.eq(GameTooltip:IsShown(),false)
        local previous=clears
        f:SetSpellID(9)
        T.eq(b.Icon:GetTexture(),nil)
        T.eq(f.Label:GetText() or "","")
        T.eq(clears,previous+1)
    end)
    test(label.."layout, lock overrides and extra events respect the show cycle",function()
        start()
        local f=CreateFrame("Frame",nil,UIParent,"UIPanelSpellButtonFrameTemplate")
        f:Hide()
        f:SetHeight(30)
        f.spellButtonJustifyLeft,f.resizeToText,f.labelText=true,true,"Caption"
        f.Label.GetWidth=function() return 45 end
        f:OnLoad()
        T.eq(f:GetWidth(),88)
        T.eq(f.Button:GetWidth(),30)
        T.eq(f.Button:GetPoint(),"LEFT")
        T.eq(f.Label:GetText(),"Caption")
        f:AddUsabilityUpdateEvent("PLAYER_REGEN_DISABLED")
        f.IsLocked=function() return true end
        f:Show()
        T.ok(f:IsEventRegistered("PLAYER_REGEN_DISABLED"))
        T.ok(f.Button.LockIcon:IsShown())
        T.ok(f.Button.Icon:IsDesaturated())
        f.IsAvailable=function() return false end
        f:OnEvent("SPELLS_CHANGED")
        T.eq(f.Button.LockIcon:IsShown(),false)
        T.ok(f.Button.BlackCover:IsShown())
        f.IsAvailable,f.IsLocked=UIPanelSpellButtonFrameMixin.IsAvailable,UIPanelSpellButtonFrameMixin.IsLocked
        f:OnEvent("PLAYER_REGEN_DISABLED")
        T.eq(f.Button.BlackCover:IsShown(),false)
        T.eq(f.Button.Icon:IsDesaturated(),false)
        f:Hide()
        T.eq(f:IsEventRegistered("PLAYER_REGEN_DISABLED"),false)
    end)
    if client=="forever" then
        test(label.."zone button shows the override and acts on the base spell",function()
            local st=start()
            st.character.set({location={mapID=1411,maps={[1411]={zoneAbilities={{spellID=42,iconID=777}}}}}})
            local row=CreateFrame("Frame")
            local calls={}
            function row:CheckShowZoneAbilityTutorial(f) calls[#calls+1]=f:GetSpellID() end
            local b=CreateFrame("Button",nil,CreateFrame("Frame",nil,row),"ZoneAbilityFrameSpellButtonTemplate")
            H.stub(C_SpellBook,"FindSpellOverrideByID",function(id) if id==40 then return 42 end end)
            H.stub(C_Spell,"GetSpellCharges",function(id) if id==42 then return {currentCharges=0} end end)
            H.stub(C_Spell,"GetSpellCooldown",function() return nil end)
            H.stub(C_Spell,"GetSpellCastCount",function() return 3 end)
            H.stub(_G,"CastSpellByID",function(id,unit,toggle) calls[#calls+1]={id,unit or false,toggle} end)
            b:SetContent({spellID=40,zoneAbilityID=1})
            T.eq(b:GetActionButtonInfo().id,42)
            T.eq(b.Icon:GetTexture(),777)
            T.eq(tonumber(b.Count:GetText()),0)
            b:OnClick()
            T.same(calls,{40,{40,false,true}})
            b:SetSpellID(44)
            T.eq(b.Icon:GetTexture(),nil)
            T.eq(tonumber(b.Count:GetText()),3)
        end)
        test(label.."zone template reuses the layout pool across display changes",function()
            local st=start()
            H.stub(ActionButtonUtil,"IsSpellOnAnyActiveMkbActionBar",function() return false end)
            local f=CreateFrame("Frame",nil,UIParent,"ZoneAbilityFrameTemplate")
            f:SetVariablesLoaded()
            local c=f.SpellButtonContainer
            T.raises(function() c:SetTemplate("Button","Other") end,"Cannot change the template")
            local function show(id)
                st.character.set({location={mapID=1411,maps={[1411]={zoneAbilities={{spellID=id,iconID=10,zoneAbilityID=1,uiPriority=1}}}}}})
                f:UpdateDisplayedZoneAbilities()
                T.eq(c.contentFramePool:GetNumActive(),1)
                local btn=c.contentFramePool:GetNextActive()
                T.eq(btn:GetSpellID(),id)
                T.eq(btn.layoutIndex,1)
                return btn
            end
            local first=show(42)
            T.eq(show(43),first)
        end)
        test(label.."priority and texture kit filter zone abilities without repeated layout",function()
            start()
            local shown,contents,dirty={},0,{}
            local f=Mixin(CreateFrame("Frame"),ZoneAbilityFrameMixin)
            f.Style=f:CreateTexture()
            f.SpellButtonContainer={SetContents=function(_,rows) contents=contents+1;shown=rows end}
            local pinned={}
            H.stub(ActionButtonUtil,"IsSpellOnAnyActiveMkbActionBar",function(id,a,b) T.ok(a and b);return pinned[id] end)
            H.stub(C_Texture,"GetAtlasInfo",function(name) if name=="a-2" then return {} end end)
            H.stub(C_ZoneAbility,"GetActiveAbilities",function()
                return {{spellID=4,uiPriority=4},{spellID=3,textureKit="a",uiPriority=3},
                    {spellID=2,textureKit="b",uiPriority=2},{spellID=1,textureKit="a",uiPriority=1}}
            end)
            H.stub(C_Timer,"After",function(delay,cb) T.eq(delay,0);dirty[#dirty+1]=cb end)
            f:MarkDirty()
            f:MarkDirty()
            T.eq(#dirty,1)
            dirty[1]()
            T.eq(f.Style:GetAtlas(),"a-2")
            T.eq(#shown,2)
            T.eq(shown[1].spellID,1)
            T.eq(shown[2].spellID,3)
            f:UpdateDisplayedZoneAbilities()
            T.eq(contents,1)
            pinned[1]=true
            f:UpdateDisplayedZoneAbilities()
            T.eq(#shown,1)
            T.eq(shown[1].spellID,2)
            pinned[2],pinned[3]=true,true
            f:UpdateDisplayedZoneAbilities()
            T.eq(f.Style:GetAtlas(),"revendreth-zone-ability")
            pinned[4]=true
            f:UpdateDisplayedZoneAbilities()
            T.eq(f:IsShown(),false)
        end)
        test(label.."scenario spell shades disabled cooldowns and restores normal color",function()
            start()
            local b=Mixin(CreateFrame("Button"),ScenarioSpellButtonMixin)
            b.Icon=b:CreateTexture()
            b.Cooldown=CreateFrame("Cooldown",nil,b)
            local info={startTime=1,duration=3,isEnabled=false}
            H.stub(C_Spell,"GetSpellCooldown",function() return info end)
            b:SetSpell({spellID=17,spellIcon=71})
            T.eq(b.Icon:GetTexture(),71)
            T.eq(b.Icon:GetVertexColor(),.4)
            info.isEnabled=true
            b:UpdateCooldown()
            T.eq(b.Icon:GetVertexColor(),1)
        end)
    end
end
for _,client in ipairs({"era","forever"}) do
    local label="panel transform gaps: "..client.." "
    local function start(kind,template)
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
            level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        local f=CreateFrame(kind,nil,UIParent,template)
        f.IsMouseMotionFocus=function() return false end
        return f
    end
    test(label.."rotation arrows report press and release and clear manipulation on hide",function()
        local f=start("Frame","RotateControlFrameTemplate")
        local key="HOUSING_DECOR_PRECISION_MANIPULATION_STATUS_CHANGED"
        local b,log=f.LeftButton,{}
        H.stub(C_HousingExpertMode,"SetPrecisionIncrementingActive",function(id,down)
            log[#log+1]={id,down}
        end)
        f:Hide()
        f:Show()
        T.ok(f:IsEventRegistered(key))
        T.eq(f:GetAlpha(),128/255)
        T.eq(b.Icon:GetAtlas(),"common-icon-backarrow")
        b:OnEnter()
        T.eq(f:GetAlpha(),1)
        T.ok(b.HoverIcon:IsShown())
        b:OnMouseDown()
        T.ok(b.PushedIcon:IsShown())
        T.eq(b.HoverIcon:IsShown(),false)
        b:OnMouseUp()
        T.ok(b.HoverIcon:IsShown())
        b:OnLeave()
        T.eq(f:GetAlpha(),128/255)
        T.same(log,{{Enum.HousingIncrementType.RotateLeft,true},{Enum.HousingIncrementType.RotateLeft,false}})
        f:OnEvent(key,true)
        T.eq(f:GetAlpha(),1)
        f:Hide()
        T.eq(f.isManipulating,nil)
        T.eq(f:IsEventRegistered(key),false)
    end)
    test(label.."slider formats the value and anchors the fill from the default scale",function()
        local f=start("Slider","ScaleControlFrameTemplate")
        local width=4
        f.FillMask.GetWidth=function() return width end
        f:SetWidth(200)
        f:SetMinMaxValues(.5,2.5)
        f:SetValue(1.25)
        f:OnShow()
        T.eq(f.defaultAnchorOffset,50)
        T.eq(f.AmountFrame.Text:GetText(),"125%")
        T.eq(f.FillMask:GetPoint(),"RIGHT")
        T.eq(select(4,f.FillMask:GetPoint(2)),50)
        T.ok(f.Fill:IsShown())
        f:SetValue(.75)
        T.eq(f.FillMask:GetPoint(),"LEFT")
        T.eq(f.lastDirectionUpdate,1)
        f:SetValue(1)
        T.eq(f.Fill:IsShown(),false)
        T.eq(f.FillMask:GetNumPoints(),0)
        f:SetValue(1.00001)
        T.eq(f.Fill:IsShown(),client=="era")
        f:SetValue(1.25)
        width=.5
        f:UpdateFill()
        T.eq(f.Fill:IsShown(),client=="era")
        f:Hide()
        f:SetValue(.75)
        T.eq(f.lastDirectionUpdate,client=="era" and 2 or 0)
    end)
    test(label.."scale arrow callbacks and thumb drag share active state",function()
        local f=start("Slider","ScaleControlFrameTemplate")
        local b=f.AmountFrame.RightButton
        local drag=false
        f.IsDraggingThumb=function() return drag end
        f:UpdateActiveState()
        T.eq(f.ThumbActive:IsShown(),false)
        T.eq(f.AmountFrame:GetAlpha(),128/255)
        b:OnEnter()
        T.ok(f.ThumbActive:IsShown())
        T.eq(f.ThumbActive:GetAlpha(),128/255)
        b:OnMouseDown()
        b:OnLeave()
        T.eq(f.ThumbActive:GetAlpha(),1)
        b:OnMouseUp()
        drag=true
        f:OnMouseDown()
        T.eq(f.ThumbActive:GetAlpha(),1)
        drag=false
        f:OnMouseUp()
        T.eq(f.ThumbActive:IsShown(),false)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local label="bags bar gaps: "..client.." "
    local function start()
        T.finally(H.snapshot())
        local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,level8=true,level9=true,uiSource=H.uiSourceDir(client)})
        st.onUIFailure=function(path) error(path) end
        return st
    end
    test(label.."hidden buttons reserve length but do not anchor the next bag",function()
        start()
        local bar=BagsBar
        T.eq(type(bar.Layout),"function")
        bar.isHorizontal,bar.direction,bar.bagPadding,bar.initialHeight,bar.hideExpandToggle=true,Enum.BagsDirection.Left,3,34,true
        local pack,hidden,last=CreateFrame("Button"),CreateFrame("Button"),CreateFrame("Button")
        H.stub(_G,"MainMenuBarBackpackButton",pack)
        H.stub(MainMenuBarBagManager,"allBagButtons",{pack,hidden,last})
        hidden:Hide()
        for _,btn in MainMenuBarBagManager:EnumerateBagButtons() do btn:SetSize(20,14) end
        bar:Layout()
        T.eq(bar:GetWidth(),66)
        T.eq(bar:GetHeight(),34)
        local point,relative,to,x,y=last:GetPoint()
        T.eq(point,"RIGHT"); T.eq(relative,pack); T.eq(to,"LEFT"); T.eq(x,-3); T.eq(y,0)
        bar.isHorizontal,bar.direction=false,Enum.BagsDirection.Up
        bar:Layout()
        T.eq(bar:GetWidth(),34); T.eq(bar:GetHeight(),48)
        point,relative,to,x,y=last:GetPoint()
        T.eq(point,"BOTTOM"); T.eq(relative,pack); T.eq(to,"TOP"); T.eq(x,0); T.eq(y,3)
    end)
    test(label.."backpack free count updates and tutorial thresholds",function()
        start()
        local pack=CreateFrame("Button")
        pack.FreeSlots=pack:CreateFontString()
        H.stub(_G,"MainMenuBarBackpackButton",pack)
        H.stub(_G,"MainMenuBarBackpackButtonCount",pack.FreeSlots)
        local tutorial,total=nil,3
        H.stub(C_Container,"CalculateTotalNumberOfFreeBagSlots",function() return total end)
        H.stub(_G,"TriggerTutorial",function(id) tutorial=id end)
        local update=client=="era" and MainMenuBarBackpackButton_UpdateFreeSlots or MainMenuBarBackpackMixin.UpdateFreeSlots
        update(pack)
        T.eq(pack.freeSlots,3); T.eq(pack.FreeSlots:GetText(),"(3)"); T.eq(tutorial,59)
        total=0
        update(pack)
        T.eq(pack.freeSlots,0); T.eq(pack.FreeSlots:GetText(),"(0)"); T.eq(tutorial,58)
    end)
    test(label.."keyring restores size and rotation after vertical layout",function()
        start()
        local b=Mixin(CreateFrame("Button"),client=="era" and KeyringMixin or KeyRingMixin)
        b.initialWidth,b.initialHeight=25,17
        b:SetNormalTexture(1); b:SetHighlightTexture(2); b:SetPushedTexture(3)
        b:UpdateOrientation(false)
        T.eq(b:GetWidth(),17); T.eq(b:GetHeight(),25)
        T.eq(b:GetNormalTexture():GetRotation(),math.pi/2)
        b:UpdateOrientation(true)
        T.eq(b:GetWidth(),25); T.eq(b:GetHeight(),17)
        T.eq(b:GetHighlightTexture():GetRotation(),0)
    end)
    if client=="forever" then
        test(label.."gamepad dropdown setup and completed tutorial suppression",function()
            start()
            local dropdown=CreateFrame("Button")
            local setup
            function dropdown:SetupMenu(fn) setup=fn end
            local button=CreateFrame("Button")
            button.BagDropdownButton=dropdown
            local bar=Mixin({BagButtonArray={[2]=button}},GamepadBagBarMixin)
            H.stub(_G,"GamepadBagBar",nil)
            H.stub(_G,"NUM_TOTAL_BAG_FRAMES",1)
            function bar:GetBagButton(id) return self.BagButtonArray[id+1] end
            bar:OnLoad()
            T.eq(type(setup),"function")
            T.eq(select(2,dropdown:GetPoint()),button)
            local seen
            H.stub(_G,"GetCVarBitfield",function(name) seen=name; return true end)
            MainMenuBarBackpackMixin.OnAzeriteEmpoweredItemLooted(button)
            T.eq(seen,"closedInfoFrames")
        end)
        test(label.."gamepad right click consumes empty slots and opens equipped menus",function()
            start()
            local opened,hasBag=0,false
            local b=Mixin({},GamepadBagSlotMixin)
            function b:HasBag() return hasBag end
            b.BagDropdownButton={OpenMenu=function() opened=opened+1 end}
            H.stub(_G,"CursorHasItem",function() return false end)
            T.eq(b:TryOpenBagMenu("RightButton"),true); T.eq(opened,0)
            hasBag=true
            T.eq(b:TryOpenBagMenu("LeftButton"),false)
            T.eq(b:TryOpenBagMenu("RightButton"),true); T.eq(opened,1)
        end)
    end
    if client=="era" then
        test(label.."empty bag tooltip asks for a container",function()
            start()
            local owner,title
            H.stub(_G,"GameTooltip",{
                SetOwner=function(_,button) owner=button end,
                SetInventoryItem=function() return false end,
                SetText=function(_,text) title=text end,
            })
            H.stub(_G,"EQUIP_CONTAINER","Equip a bag")
            local button=CreateFrame("Button")
            BagSlotButton_OnEnter(button)
            T.eq(owner,button); T.eq(title,EQUIP_CONTAINER)
        end)
    end
    test(label.."inventory slots translate to open containers",function()
        start()
        local first,slot,container=CreateFrame("Button"),CreateFrame("CheckButton"),CreateFrame("Frame")
        first:SetID(20); slot:SetID(22); container:SetID(3)
        H.stub(_G,"CharacterBag0Slot",first)
        if client=="era" then
            H.stub(_G,"NUM_CONTAINER_FRAMES",1); H.stub(_G,"ContainerFrame1",container)
            local placed
            H.stub(_G,"PutItemInBag",function(id) placed=id; return true end)
            BagSlotButton_OnClick(slot)
            T.eq(placed,22); T.eq(slot:GetChecked(),true)
            container:Hide()
            BagSlotButton_UpdateChecked(slot)
            T.eq(slot:GetChecked(),false)
        else
            Mixin(slot,BaseBagSlotButtonMixin)
            slot.SlotHighlightTexture=slot:CreateTexture()
            function container:MatchesBagID(id) return self:GetID()==id end
            T.eq(slot:GetBagID(),3)
            container:Hide()
            slot:UpdateBagButtonHighlight(container)
            T.eq(slot.SlotHighlightTexture:IsShown(),false)
            slot:SetID(0)
            T.eq(slot:GetBagID(),0)
            container:Show()
            slot:UpdateBagButtonHighlight(container)
            T.eq(slot.SlotHighlightTexture:IsShown(),false)
        end
    end)
end

do
    local function allies(name,fn)
        test("recent allies gaps: forever "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
            st.onUIFailure=function(path) error(path) end
            fn(st)
        end)
    end
    local function ally(name,online,pin,legacy)
        return {characterData={name=name,fullName=name.."-Realm",guid=name},
            stateData={isOnline=online,pinExpirationDate=pin,isConvertedLegacyFriend=legacy},
            interactionData={interactions={}}}
    end
    allies("list waits for data and inserts one divider only between pin groups",function(st)
        local list=Mixin(CreateFrame("Frame"),RecentAlliesListMixin)
        list.ScrollBox,list.ScrollBar,list.LoadingSpinner=CreateFrame("Frame"),CreateFrame("Frame"),CreateFrame("Frame")
        local selected,provider,retain=0
        list.selectionBehavior={SelectFirstElementData=function() selected=selected+1 end}
        function list.ScrollBox:SetDataProvider(p,r) provider,retain=p,r end
        list:Refresh(false)
        T.eq(list.ScrollBox:IsShown(),false); T.eq(provider,nil)
        st.capi.set({account={allies={enabled=true,rows={ally("One",true,8),ally("Two",false)}}}})
        list:OnEvent("RECENT_ALLIES_CACHE_UPDATE")
        T.eq(list.LoadingSpinner:IsShown(),false); T.eq(selected,0)
        T.eq(retain,ScrollBoxConstants.RetainScrollPosition)
        T.eq(provider:GetSize(),3); T.eq(provider:Find(2).isDivider,true)
        C_RecentAllies.SetRecentAllyPinned("One",false)
        list:Refresh(false)
        T.eq(provider:GetSize(),2); T.eq(selected,1)
    end)
    allies("social tree counts legacy, pinned and unpinned allies and filters search",function(st)
        local rows={ally("One",true,10),ally("Two",false,12,true),ally("Three",false,nil,true)}
        st.capi.set({account={allies={enabled=true,rows=rows,categories={One={[2]=true}}}}})
        local view=Mixin({FilterBar={SearchBar=CreateFrame("EditBox")}},RecentAlliesSocialViewMixin)
        local tree=view:GenerateDataProvider()
        T.eq(tree:GetSize(false),11)
        T.eq(tree:Find(1,false):GetData().headerText,SOCIAL_UI_RECENT_ALLIES_VIEW_HEADER_LEGACY_FRIENDS:format(0,1))
        T.eq(tree:Find(4,false):GetData().isSpacer,true)
        T.eq(tree:Find(5,false):GetData().headerText,SOCIAL_UI_RECENT_ALLIES_VIEW_HEADER_PINNED:format(1,1))
        T.eq(tree:Find(11,false):GetData().characterData.guid,"Three")
        view.FilterBar.SearchBar:SetText("ON")
        view.selectedSearchFilterOptions={[{searchInfo={isOnline=true}}]=true,
            [{searchInfo={isOffline=true}}]=false,[{searchInfo={interactionCategoryFilters={2}}}]=true}
        T.same(view:BuildActiveSearchInfo(),{searchText="ON",isOnline=true,isOffline=false,isAFK=false,isDND=false,interactionCategoryFilters={2}})
        tree=view:GenerateDataProvider()
        T.eq(tree:GetSize(false),3); T.eq(tree:Find(3,false):GetData().characterData.guid,"One")
    end)
    allies("recycled entry and card invite current ally and clear old activity",function()
        local invited
        H.stub(C_PartyInfo,"InviteUnit",function(name) invited=name end)
        for _,methods in ipairs({RecentAlliesEntryMixin,RecentAlliesSocialCardMixin}) do
            local b=Mixin(CreateFrame("Button"),methods)
            b.PartyButton=CreateFrame("Button")
            b:OnLoad()
            b.elementData=ally("One",true)
            local event={type=Enum.RolodexType.Trade,description="Trade",contextData={locationName="Town"}}
            b.elementData.interactionData.interactions={event}
            T.eq(b:GetMostRecentInteraction(),event)
            T.eq(b:ConvertInteractionToTooltipString(event),RECENT_ALLY_TOOLTIP_INTERACTION_WITH_CONTEXT_FORMAT:format("Trade","Town"))
            b.elementData=ally("Two",true)
            T.eq(b:HasInteractions(),false)
            invited=nil
            b.PartyButton:Click()
            T.eq(invited,"Two-Realm")
        end
    end)
    allies("presence precedence, expiration boundary and pending icon width",function()
        H.stub(_G,"GetServerTime",function() return 1000 end)
        local state={isOnline=true,isAFK=true,isDND=true,friendRequestSentThisSession=true,
            pinExpirationDate=GetServerTime()+Constants.RecentAlliesConsts.PIN_EXPIRATION_WARNING_DAYS*SECONDS_PER_DAY}
        local display=Mixin(CreateFrame("Frame"),RecentAlliesCardStateDisplayMixin)
        local pin=Mixin(CreateFrame("Frame"),RecentAlliesSocialCardPinDisplayMixin)
        local sent=Mixin(CreateFrame("Frame"),RecentAlliesSocialCardFriendRequestSentDisplayMixin)
        pin.Icon=pin:CreateTexture()
        pin.baseWidth,sent.baseWidth=10,13
        display.PinDisplay,display.FriendRequestSentDisplay=pin,sent
        function display:SetDesiredWidth(value) self.widthWanted=value end
        display:Initialize(state)
        T.eq(display.widthWanted,26); T.eq(pin.Icon:GetAtlas(),"friendslist-recentallies-pin")
        T.eq(RecentAlliesUtil.GetBestSocialUIPresenceTypeForStateData(state),Enum.SocialUIPresenceType.Away)
        state.isOnline,state.friendRequestSentThisSession=false,false
        display:Initialize(state)
        T.eq(display.widthWanted,10); T.eq(pin.Icon:GetAtlas(),"friends-icon-pinned-dis")
        state.pinExpirationDate=nil
        display:Initialize(state)
        T.eq(display.widthWanted,0); T.eq(display:IsShown(),false)
    end)
    allies("stock card wraps scaled text and clamps narrow widths",function()
        local b=CreateFrame("Button",nil,UIParent,"RecentAlliesSocialCardTemplate")
        local size=1
        H.stub(TextSizeManager,"GetSettingValue",function() return size end)
        H.stub(TextSizeManager,"GetSettingDefaultValue",function() return 1 end)
        b.TextHolder:SetWidth(20)
        b.Name:SetText("Long name"); b.Level:SetText("60"); b.Class:SetText("Warrior")
        b.StateDisplay:SetWidth(0)
        b:LayoutScaledContent()
        T.eq(b.GetActiveBaseHeight(),70)
        T.eq(select(2,b.MostRecentInteraction:GetPoint()),b.Name)
        size=2
        b:LayoutScaledContent()
        T.eq(b.GetActiveBaseHeight(),87)
        T.eq(select(2,b.MostRecentInteraction:GetPoint()),b.Level)
        T.eq(b.Level:GetWidth(),0)
    end)
    allies("social system requests toggle and hide for an active side window",function()
        local event,id
        local frame={GetActiveSideWindowType=function() return 2 end,TriggerEvent=function(_,e,i) event,id=e,i end}
        local view=Mixin({},SocialUISystemMixin)
        function view:GetSocialUI() return frame end
        view:SocialUIRequestToggleSideWindow(1)
        T.eq(id,1); T.eq(event,SocialUIFrameMixin.Event.SideWindowShowRequested)
        view:SocialUIRequestToggleSideWindow(2)
        T.eq(id,2); T.eq(event,SocialUIFrameMixin.Event.SideWindowHideRequested)
        view:SocialUIRequestHideSideWindow(3)
        T.eq(id,3); T.eq(event,SocialUIFrameMixin.Event.SideWindowHideRequested)
    end)
end

do
    local function ignore(name,fn)
        test("social ignore gaps: forever "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir("forever")})
            st.onUIFailure=function(path) error(path) end
            st.character.set({social={ignores={"Alpha","Beta"},blocked={{bnetAccountID=43,accountName="Gamma"}}}})
            fn(st)
        end)
    end
    ignore("grouped headers and recycled rows resolve the correct name",function()
        local list=CreateFrame("Frame",nil,UIParent,"SocialUIIgnoreListFrameTemplate")
        list:FullRefresh()
        local data=list.ScrollBox:GetDataProvider()
        T.eq(data:GetSize(),5)
        local header=CreateFrame("Frame",nil,list,"SocialUIIgnoreListHeaderTemplate")
        header:Initialize(data:Find(1))
        T.eq(header.Text:GetText(),SOCIAL_UI_IGNORE_LIST_IGNORE_HEADER)
        local row=CreateFrame("Button",nil,list,"SocialUIIgnoreListEntryTemplate")
        row:Initialize(data:Find(3))
        T.eq(row:GetBlockType(),Enum.SocialUIBlockType.Ignore)
        T.eq(row:GetBlockIndex(),2); T.eq(row.Name:GetText(),"Beta")
        header:Initialize(data:Find(4))
        T.eq(header.Text:GetText(),SOCIAL_UI_IGNORE_LIST_BATTLE_NET_BLOCK_HEADER)
        row:Initialize(data:Find(5))
        T.eq(row:GetBlockType(),Enum.SocialUIBlockType.BattleNetInviteBlock)
        T.eq(row:GetBlockIndex(),1); T.eq(row.Name:GetText(),"Gamma")
    end)
    for _,client in ipairs({"era","forever"}) do
        test("social ignore gaps: "..client.." Battle.net selection uses list indices independently of ignores",function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.character.set({social={ignores={"Alpha"},blocked={{bnetAccountID=43},{bnetAccountID=71}}}})
            T.eq(BNGetSelectedBlock(),0)
            C_FriendList.SetSelectedIgnore(1)
            BNSetSelectedBlock(71)
            T.eq(BNGetSelectedBlock(),0)
            BNSetSelectedBlock(2)
            T.eq(BNGetSelectedBlock(),2)
            T.eq(BNGetBlockedInfo(BNGetSelectedBlock()),71)
            BNSetBlocked(43,false)
            T.eq(BNGetSelectedBlock(),1)
            T.eq(BNGetBlockedInfo(BNGetSelectedBlock()),71)
            BNSetBlocked(71,false)
            T.eq(BNGetSelectedBlock(),0)
            T.eq(C_FriendList.GetSelectedIgnore(),1)
        end)
    end
    ignore("first selection skips headers and unblock routes by account type",function()
        local list=CreateFrame("Frame",nil,UIParent,"SocialUIIgnoreListFrameTemplate")
        list:FullRefresh()
        local data=list.ScrollBox:GetDataProvider()
        T.eq(list.selectionBehavior:GetFirstSelectedElementData(),data:Find(2))
        T.eq(list.UnblockButton:IsEnabled(),true)
        list.selectionBehavior:SelectElementData(data:Find(3))
        T.eq(C_FriendList.GetSelectedIgnore(),2)
        list.UnblockButton:Click()
        T.eq(C_FriendList.GetNumIgnores(),1)
        T.eq(C_FriendList.GetIgnoreName(1),"Alpha")
        list:OnEvent("IGNORELIST_UPDATE")
        data=list.ScrollBox:GetDataProvider()
        list.selectionBehavior:SelectElementData(data:Find(4))
        T.eq(BNGetSelectedBlock(),1)
        list.UnblockButton:Click()
        T.eq(BNGetNumBlocked(),0); T.eq(C_FriendList.GetNumIgnores(),1)
        list:OnEvent("BN_BLOCK_LIST_UPDATED")
        T.eq(list.ScrollBox:GetDataProvider():GetSize(),2)
    end)
    ignore("block button adds a cooperating player by full name",function()
        H.stub(_G,"UnitCanCooperate",function() return true end)
        H.stub(_G,"UnitIsHumanPlayer",function() return true end)
        H.stub(NameUtil,"GetUnmodifiedUnitFullName",function(unit) T.eq(unit,"target"); return "Delta-Realm" end)
        local list=CreateFrame("Frame",nil,UIParent,"SocialUIIgnoreListFrameTemplate")
        list.BlockButton:Click()
        T.eq(C_FriendList.GetIgnoreName(3),"Delta-Realm")
    end)
    ignore("empty list disables unblock and visibility controls event subscriptions",function(st)
        st.character.set({social={ignores={},blocked={}}})
        local list=CreateFrame("Frame",nil,UIParent,"SocialUIIgnoreListFrameTemplate")
        list:Hide(); list:Show()
        T.eq(list:IsEventRegistered("IGNORELIST_UPDATE"),true)
        T.eq(list:IsEventRegistered("BN_BLOCK_LIST_UPDATED"),true)
        T.eq(list.UnblockButton:IsEnabled(),false)
        list:Hide()
        T.eq(list:IsEventRegistered("IGNORELIST_UPDATE"),false)
        T.eq(list:IsEventRegistered("BN_BLOCK_LIST_UPDATED"),false)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function memberTest(name,fn)
        test("community member gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            local presence=Enum.ClubMemberPresence
            local club={clubId=12,clubType=Enum.ClubType.Guild,name="Guild",members={
                {memberId=3,name="Ada",presence=presence.Online,role=1,level=20,profession1ID=7,profession1Name="Alchemy",profession1Rank=50},
                {memberId=4,name="Ben",presence=presence.Offline,role=2,level=60},
                {memberId=5,name="Cora",presence=presence.Away,role=3,level=42,profession2ID=7,profession2Name="Alchemy",profession2Rank=95}},
                streams={{streamId=8,memberIds={4}}}}
            st.character.set({social={clubsEnabled=true,clubs={club}}})
            local frame=CreateFrame("Frame")
            function frame:GetSelectedClubId() return 12 end
            function frame:GetSelectedStreamId() return 8 end
            function frame:GetSelectedClubInfo() return club end
            local list=Mixin(CreateFrame("Frame",nil,frame),CommunitiesMemberListMixin)
            frame.MemberList=list
            list.MemberCount=list:CreateFontString()
            list.ScrollBox=CreateFrame("Frame",nil,list)
            function list.ScrollBox:SetDataProvider(p) self.data=p end
            function list.ScrollBox:ForEachFrame() end
            list.ColumnDisplay=CreateFrame("Frame",nil,list)
            function list.ColumnDisplay:LayoutColumns(columns,extra) self.extra=extra end
            list.invitations,list.professionDisplay={},{}
            list.expandedDisplay,list.showOfflinePlayers=true,false
            fn(list,club,presence)
        end)
    end
    memberTest("stream scope, offline filtering and deferred presence updates",function(list,club,p)
        list:UpdateMemberList()
        T.eq(#list.allMemberList,3); T.eq(#list.sortedMemberList,2)
        T.eq(list.sortedMemberLookup[4],nil)
        list:OnEvent("CLUB_MEMBER_PRESENCE_UPDATED",18,4,p.Online)
        T.ok(not list:IsSortDirty())
        list:OnEvent("CLUB_MEMBER_PRESENCE_UPDATED",12,4,p.Online)
        T.eq(list:IsSortDirty(),true); T.eq(#list.sortedMemberList,2)
        list:OnUpdate()
        T.eq(#list.sortedMemberList,3); T.ok(not list:IsSortDirty())
        list.expandedDisplay=false
        list:UpdateMemberList()
        T.eq(#list.sortedMemberList,1); T.eq(list.sortedMemberList[1].memberId,4)
    end)
    memberTest("column direction survives roster refresh and profession headers collapse",function(list)
        list:UpdateMemberList()
        list:SortByColumnIndex(1)
        T.eq(list.sortedMemberList[1].level,42)
        list:SortByColumnIndex(1)
        T.eq(list.sortedMemberList[1].level,20)
        list:UpdateMemberList()
        T.eq(list.sortedMemberList[1].level,20)
        list:SetGuildColumnIndex(2)
        T.eq(list.ColumnDisplay.extra.attribute,"profession")
        T.eq(list.ScrollBox.data:GetSize(),1)
        T.eq(list.ScrollBox.data:Find(1).memberInfo.professionHeaderId,7)
        list:SetProfessionCollapsed(7,false)
        T.eq(list.ScrollBox.data:GetSize(),3)
        list:SortByColumnIndex(7)
        T.eq(list.sortedProfessionList[2].memberId,5)
        list:SetProfessionCollapsed(7,true)
        T.eq(list.ScrollBox.data:GetSize(),1)
    end)
    memberTest("invitation removal and recycled member rank, status and header",function(list,club,p)
        list.invitations={{invitee={memberId=6,name="Join"}}}
        list:UpdateMemberList()
        T.eq(list.ScrollBox.data:Find(3).invitationHeaderCount,1)
        local row=CreateFrame("Button",nil,CreateFrame("Frame",nil,list.ScrollBox),"CommunitiesMemberListEntryTemplate")
        row:Init({memberInfo=club.members[1]},true)
        T.eq(row:GetMemberId(),3); T.eq(row.NameFrame.RankIcon:IsShown(),true)
        row:OnEvent("CLUB_MEMBER_ROLE_UPDATED",12,3,Enum.ClubRoleIdentifier.Member)
        T.eq(row.NameFrame.RankIcon:IsShown(),false)
        row:Init({memberInfo=club.members[2]},true)
        T.eq(row.Zone:GetText(),COMMUNITIES_PRESENCE_OFFLINE)
        row:Init(list.ScrollBox.data:Find(4),true)
        T.eq(row.CancelInvitationButton:IsShown(),true)
        row:Init(list.ScrollBox.data:Find(3),true)
        T.eq(row:GetMemberId(),nil); T.eq(row.CancelInvitationButton:IsShown(),false)
        list:OnEvent("CLUB_MEMBER_ADDED",12,6)
        T.eq(#list.invitations,0); T.eq(list.ScrollBox.data:GetSize(),2)
    end)
    memberTest("expanded roster hides channel controls without losing voice identity",function(list)
        list:SetVoiceChannel({channelID=17,isActive=true})
        T.eq(list:GetVoiceChannelID(),17); T.eq(list:GetVoiceChannel(),nil)
        list.expandedDisplay=false
        T.eq(list:GetVoiceChannel().isActive,true)
        local dropdown=Mixin(CreateFrame("Frame",nil,list:GetParent()),CommunityMemberListDropdownMixin)
        dropdown.NotificationOverlay=CreateFrame("Frame")
        dropdown.NotificationOverlay.UnreadNotificationIcon=dropdown:CreateTexture()
        dropdown.NotificationOverlay.Flash=dropdown:CreateTexture()
        dropdown:UpdateNotificationFlash(false)
        T.eq(dropdown.NotificationOverlay.Flash:IsShown(),false)
        dropdown:ResetCurrentIndex()
        T.eq(dropdown.currentIndex,1)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function ticketTest(name,fn)
        test("club ticket gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            local clock={now=1700000000}
            H.stub(_G,"GetServerTime",function() return clock.now end)
            st.character.set({social={clubsEnabled=true,clubs={{clubId=24,clubType=Enum.ClubType.Character,name="Group",crossFaction=true,
                privileges={canCreateTicket=true,canDestroyTicket=true,canGetTicket=true},
                members={{memberId=3,name="Host",isSelf=true}},streams={{streamId=5}}}}}})
            fn(clock,st)
        end)
    end
    local function dialog()
        local d=CommunitiesTicketManagerDialog
        d:SetClubId(24); d:SetStreamId(5)
        return d
    end
    ticketTest("duration in seconds produces microsecond timestamps and expires on request",function(clock)
        C_Club.CreateTicket(24,4,120,5,true)
        local ticket=C_Club.GetTickets(24)[1]
        T.eq(ticket.creationTime,clock.now*1e6)
        T.eq(ticket.expirationTime,(clock.now+120)*1e6)
        T.eq(ClubTicketUtil.GetSecondsRemaining(ticket.expirationTime),120)
        C_Club.RequestTicket(ticket.ticketId)
        T.eq(C_Club.GetLastTicketResponse(ticket.ticketId),0)
        clock.now=clock.now+120
        T.eq(ClubTicketUtil.IsTicketExpired(ticket),false)
        clock.now=clock.now+1
        T.eq(ClubTicketUtil.IsTicketExpired(ticket),true)
        C_Club.RequestTicket(ticket.ticketId)
        T.eq(C_Club.GetLastTicketResponse(ticket.ticketId),10)
    end)
    ticketTest("legacy ticket responses with Unix seconds remain usable",function(clock,st)
        st.character.set({social={clubTickets={legacy={club={clubId=32},ticket={expirationTime=clock.now+10}}}}})
        C_Club.RequestTicket("legacy")
        T.eq(C_Club.GetLastTicketResponse("legacy"),0)
        clock.now=clock.now+11
        C_Club.RequestTicket("legacy")
        T.eq(C_Club.GetLastTicketResponse("legacy"),10)
    end)
    ticketTest("dialog open and stream change stay scoped to the same club",function(_,st)
        H.clock(st)
        local d=CommunitiesTicketManagerDialog
        st.fireEvent=function(event,...)
            if d:IsEventRegistered(event) then d:GetScript("OnEvent")(d,event,...) end
            return 1
        end
        T.eq(d:IsShown(),false)
        T.eq(d:GetUses(),50); T.eq(d:GetExpirationTime(),1800)
        CommunitiesTicketManagerDialog_Open(24,5)
        T.eq(d:IsShown(),true); T.eq(d:GetClubId(),24); T.eq(d:GetStreamId(),5)
        T.eq(d:GetHeight(),282); T.eq(d:IsEventRegistered("CLUB_TICKET_CREATED"),true)
        T.eq(st.beforeAdvance(),nil) -- Ticket list response creates the default link.
        T.eq(st.beforeAdvance(),nil) -- Creation event inserts it into the dialog.
        T.eq(#d:GetTickets(),1)
        T.eq(d.LinkIDText:GetText(),d:GetFirstTicketInfo().ticketId)
        d.MaximizeButton:Click()
        T.eq(d:GetHeight(),584); T.eq(d.InviteManager:IsShown(),true)
        CommunitiesTicketManagerDialog_OnStreamChanged(25,9)
        T.eq(d:GetStreamId(),5)
        CommunitiesTicketManagerDialog_OnStreamChanged(24,9)
        T.eq(d:GetStreamId(),9)
        d.Close:Click()
        T.eq(d:IsShown(),false); T.eq(d:IsEventRegistered("CLUB_TICKET_CREATED"),false)
        T.eq(d.refreshTicker:IsCancelled(),true)
        T.eq(#d:GetTickets(),0)
    end)
    ticketTest("default and unlimited links sort newest first and expire independently",function(clock)
        local d=dialog()
        d.shouldGenerateDefaultLink=true
        d:UpdateTickets()
        d:UpdateTickets()
        local first=d:GetFirstTicketInfo()
        T.eq(first.allowedRedeemCount,50); T.eq(first.defaultStreamId,5)
        T.eq(ClubTicketUtil.GetSecondsRemaining(first.expirationTime),1800)
        clock.now=clock.now+1
        d:SetUses(0); d:SetExpirationTime(0)
        d:GenerateLink()
        d:UpdateTickets()
        local newest=d:GetFirstTicketInfo()
        T.eq(newest.expirationTime,0); T.eq(newest.allowedRedeemCount,0)
        T.eq(d.UsesText:GetText(),COMMUNITIES_INVITE_MANAGER_USES_UNLIMITED)
        T.eq(d.ExpiresText:GetText(),COMMUNITIES_INVITE_MANAGER_EXPIRES_NEVER)
        clock.now=clock.now+1800
        d:RemoveExpiredTickets()
        T.eq(#d:GetTickets(),1); T.eq(d.LinkIDText:GetText(),newest.ticketId)
        T.eq(d.InviteManager.ScrollBox:GetDataProvider():GetSize(),1)
    end)
    ticketTest("created tickets filter by club and row revocation clears controls",function()
        local d=dialog()
        C_Club.CreateTicket(24,5,nil,5,true)
        local ticket=C_Club.GetTickets(24)[1]
        ticket.currentRedeemCount=2
        d:OnEvent("CLUB_TICKET_CREATED",49,ticket)
        T.eq(#d:GetTickets(),0)
        d:OnEvent("CLUB_TICKET_CREATED",24,ticket)
        T.eq(tostring(d.UsesText:GetText()),"3")
        local row=CreateFrame("Button",nil,CreateFrame("Frame",nil,d.InviteManager.ScrollBox),"CommunitiesTicketEntryTemplate")
        row:SetClubId(24); row:SetTicket(ticket)
        T.eq(row.Creator:GetText(),"Host")
        T.eq(row.Uses:GetText(),COMMUNITIES_INVITE_MANAGER_USES_FORMAT:format(3,5))
        T.eq(row.Link:GetText(),COMMUNITIES_INVITE_MANAGER_TICKET_FORMAT_CHARACTER:format(ticket.ticketId,GetCurrentRegionName(),UnitFactionGroup("player")))
        row:RevokeTicket()
        T.eq(#C_Club.GetTickets(24),0)
        T.eq(d.LinkIDText:GetText(),""); T.eq(d.Copy:IsEnabled(),false); T.eq(d.LinkToChat:IsEnabled(),false)
    end)
end

for _,client in ipairs({"era","forever"}) do
    local function guildTest(name,fn)
        test("guild detail gaps: "..client.." "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface(client,".")),widgets=true,gameData=true,
                level8=true,level9=true,uiSource=H.uiSourceDir(client)})
            st.onUIFailure=function(path) error(path) end
            local member={memberId=2,name="Scout",guid="Player-0-2",guildRankOrder=3,guildRank="Member",zone="Town"}
            st.character.set({
                guild={name="Guild",rankIndex=0,ranks={"Master","Officer","Member"},members={{name="Scout",rankIndex=2,guid=member.guid}},
                    rewards={{achievementID=0,itemID=88,itemName="Cape",iconTexture=230,repLevel=6,moneyCost=0},
                        {itemID=89},{achievementID=0,itemID=90,itemName="Tabard",iconTexture=231,repLevel=4,moneyCost=0}},
                    perks={{name="Ride",spellID=42,iconTexture=232}}},
                social={clubsEnabled=true,clubs={{clubId=21,clubType=Enum.ClubType.Guild,name="Guild",members={
                    {memberId=1,name="Lead",guildRankOrder=1,isSelf=true},member}}}},
                reputation={factions={{factionID=1168,name="Guild",standingID=5,min=3000,max=9000,value=4500}}}
            })
            fn(st,member)
        end)
    end
    guildTest("open roster details, apply permissions and refresh the selected member",function(st,member)
        local frame=CommunitiesFrame
        local d=frame.GuildMemberDetailFrame
        T.eq(d:IsShown(),false)
        frame:OpenGuildMemberDetailFrame(21,member)
        T.eq(d:GetClubId(),21); T.eq(d:GetMemberInfo().memberId,2)
        T.eq(d:IsShown(),true); T.eq(d.Name:GetText(),"Scout")
        T.eq(d.NoteBackground.PersonalNoteText:GetText(),GUILD_NOTE_EDITLABEL)
        T.eq(d.OfficerNoteBackground.OfficerNoteText:GetText(),GUILD_OFFICERNOTE_EDITLABEL)
        T.eq(d.GroupInviteButton:IsEnabled(),true); T.eq(d.RemoveButton:IsEnabled(),true)
        T.eq(d.RankDropdown:IsShown(),true)
        local state=st.character.state()
        state.guild.rankIndex=2
        local selected=state.social.clubs[1].members[2]
        selected.isRemoteChat,selected.zone=true,"Dock"
        d:OnEvent("GUILD_ROSTER_UPDATE",false)
        T.eq(d.ZoneText:GetText(),"Dock")
        T.eq(d.GroupInviteButton:IsEnabled(),false); T.eq(d.RemoveButton:IsEnabled(),false)
        T.eq(d.OfficerNoteBackground:IsShown(),false); T.eq(d.RankDropdown:IsShown(),false)
        T.eq(d.RankText:GetText(),"Member")
        frame:OpenGuildMemberDetailFrame(21,{name="No rank"})
        T.eq(d:IsShown(),false)
    end)
    guildTest("detail buttons use the selected member for group invite, removal and notes",function(_,member)
        local frame=CommunitiesFrame
        frame:OpenGuildMemberDetailFrame(21,member)
        local d=frame.GuildMemberDetailFrame
        local invited,popup,data
        H.stub(C_PartyInfo,"InviteUnit",function(name) invited=name end)
        H.stub(_G,"StaticPopup_Show",function(which,_,_,payload) popup,data=which,payload end)
        d.GroupInviteButton:Click()
        T.eq(invited,"Scout")
        d.RemoveButton:Click()
        T.eq(popup,"REMOVE_GUILDMEMBER"); T.eq(data.guid,member.guid)
        d.NoteBackground:GetScript("OnMouseUp")(d.NoteBackground)
        T.eq(popup,"SET_GUILD_COMMUNITIY_NOTE"); T.eq(data.isPublic,true)
        d.OfficerNoteBackground:GetScript("OnMouseUp")(d.OfficerNoteBackground)
        T.eq(data.isPublic,false); T.eq(data.guid,member.guid)
    end)
    guildTest("guild standing thresholds and capped reputation",function(st)
        local bar=CommunitiesFrame.GuildBenefitsFrame.FactionFrame.Bar
        bar:SetWidth(184)
        bar:OnShow()
        T.eq(bar.Progress:GetWidth(),46)
        T.eq(bar.Shadow:IsShown(),true)
        T.eq(bar:IsEventRegistered("UPDATE_FACTION"),true)
        local r=st.character.state().reputation.factions[1]
        r.max=r.min
        bar:OnEvent("UPDATE_FACTION")
        T.eq(bar.Progress:GetWidth(),181)
        T.eq(bar.Shadow:IsShown(),false)
        bar:OnHide()
        T.eq(bar:IsEventRegistered("UPDATE_FACTION"),false)
    end)
    guildTest("reward provider skips unresolved entries and row reuse clears requirements",function()
        local rewards=CommunitiesFrame.GuildBenefitsFrame.Rewards
        rewards:OnShow()
        T.eq(rewards:IsEventRegistered("GUILD_REWARDS_LIST_UPDATE"),true)
        rewards:OnEvent("GUILD_REWARDS_LIST")
        local data=rewards.ScrollBox:GetDataProvider()
        T.eq(data:GetSize(),2); T.eq(data:Find(2).index,3)
        local row=CreateFrame("Button",nil,rewards,"CommunitiesGuildRewardsButtonTemplate")
        row:Init(data:Find(1))
        T.eq(row.itemID,88); T.eq(row.Name:GetText(),"Cape"); T.eq(row.SubText:IsShown(),true)
        row:Init(data:Find(2))
        T.eq(row.itemID,90); T.eq(row.Name:GetText(),"Tabard"); T.eq(row.SubText:IsShown(),false)
        T.eq(row.Money:IsShown(),false)
        rewards:OnHide()
        T.eq(rewards:IsEventRegistered("GUILD_REWARDS_LIST_UPDATE"),false)
    end)
    guildTest("perk display uses the guild spell and hides an empty list",function(st)
        local perks=CommunitiesFrame.GuildBenefitsFrame.Perks
        CommunitiesGuildPerks_Update(perks)
        local data=perks.ScrollBox:GetDataProvider()
        T.eq(data:GetSize(),1)
        local row=CreateFrame("Button",nil,perks,"CommunitiesGuildPerksButtonTemplate")
        row:Init(data:Find(1))
        T.eq(row.spellID,42); T.eq(row.Name:GetText(),"Ride"); T.eq(row.Icon:GetTexture(),232)
        st.character.state().guild.perks={}
        CommunitiesGuildPerks_Update(perks)
        T.eq(perks:IsShown(),false)
    end)
end

test("guild preference gaps: Forever account option lists are separate copies",function()
    T.eq(ok(9,function(ctx)
        ctx.state({account={preferredPlay={localeIDs={4,6},localeNames={"A","B"},datacenterLocalityIDs={9,12},datacenterLocalityNames={"West"}}}})
        local a=C_AccountServices
        local ids,names=a.GetPreferredLocales()
        local regions,labels=a.GetPreferredDatacenterLocalities()
        ids[1],names[2],regions[2],labels[1]=100,"changed",101,"changed"
        ids,names=a.GetPreferredLocales()
        regions,labels=a.GetPreferredDatacenterLocalities()
        return J(ids[1],names[2],regions[2],labels[1],labels[2])
    end,FOREVER),"returned [4|B|12|West|nil]")
end)

do
    local function preferences(name,fn)
        test("guild preference gaps: forever "..name,function()
            T.finally(H.snapshot())
            local st=H.stubClient({client=assert(H.clientSurface("forever",".")),widgets=true,gameData=true,
                level8=true,level9=true,clock=true,uiSource=H.uiSourceDir("forever")})
            st.onUIFailure=function(path) error(path) end
            st.capi.set({account={preferredPlay={localeIDs={4,6},localeNames={"A","B"},datacenterLocalityIDs={9,12},datacenterLocalityNames={"West"}}}})
            st.character.set({guild={name="Guild",rankIndex=0,preferred={loaded=true,canChangeLocale=true,canChangeDatacenterLocality=true,
                preferredLocaleID=4,preferredDatacenterLocalityID=9,changeCooldownDays=1}}})
            fn(st,st.character.state().guild.preferred)
        end)
    end
    preferences("zero skips the unchanged setting even when its feature is disabled",function(st,p)
        local _,_,_,localeTime,regionTime=C_GuildInfo.GetPreferredPlaySettings()
        T.eq(localeTime,0); T.eq(regionTime,0)
        p.canChangeDatacenterLocality=false
        T.eq(C_GuildInfo.SetPreferredPlaySettings(6,0),true)
        T.eq(p.preferredLocaleID,6); T.eq(p.preferredDatacenterLocalityID,9)
        T.eq(p.lastPreferredDatacenterLocalityChangeDate,nil)
        p.canChangeLocale,p.canChangeDatacenterLocality=false,true
        T.eq(C_GuildInfo.SetPreferredPlaySettings(0,12),true)
        T.eq(p.preferredLocaleID,6); T.eq(p.preferredDatacenterLocalityID,12)
    end)
    preferences("named frame stages locale and datacenter separately and respects cooldowns",function(st,p)
        local f=CommunitiesFrame.GuildPreferredPlaySettingsFrame
        T.eq(f,CommunitiesFrameGuildPreferredPlaySettingsFrame)
        T.eq(f:IsShown(),false)
        f:Show()
        T.eq(f:IsEventRegistered("GUILD_PREFERRED_PLAY_SETTINGS_UPDATED"),true)
        T.eq(f.LocaleApplyButton:IsEnabled(),false)
        T.eq(f.DatacenterDropdown:GetMenuDescription().elements[2].text,"12")
        T.ok(f.LocaleDropdown:Pick(2))
        T.eq(f.stagedLocaleID,6); T.eq(p.preferredLocaleID,4)
        T.eq(f.LocaleApplyButton:IsEnabled(),true)
        f.LocaleApplyButton:Click()
        T.eq(p.preferredLocaleID,6); T.eq(p.preferredDatacenterLocalityID,9)
        f:OnEvent("GUILD_PREFERRED_PLAY_SETTINGS_UPDATED")
        T.ok(f.LocaleDropdown:Pick(1))
        T.eq(f.LocaleApplyButton:IsEnabled(),false)
        T.ok(f.LocaleApplyButton.lockoutTooltipText)
        T.ok(f.DatacenterDropdown:Pick(2))
        T.eq(f.DatacenterApplyButton:IsEnabled(),true)
        f.DatacenterApplyButton:Click()
        T.eq(p.preferredLocaleID,6); T.eq(p.preferredDatacenterLocalityID,12)
        p.lastPreferredLocaleChangeDate=time()-86400
        f:RefreshState()
        T.eq(f.LocaleApplyButton:IsEnabled(),true)
        T.eq(f.LocaleApplyButton.lockoutTooltipText,nil)
    end)
    preferences("nonleaders see disabled settings and hidden unsupported fields",function(st,p)
        st.character.state().guild.rankIndex=2
        p.canChangeLocale=false
        local f=CommunitiesFrame.GuildPreferredPlaySettingsFrame
        f:Show()
        T.eq(f.NotGuildMasterNotice:IsShown(),true)
        T.eq(f.LocaleDropdown:IsShown(),false); T.eq(f.LocaleApplyButton:IsShown(),false)
        T.eq(f.DatacenterDropdown:IsEnabled(),false); T.eq(f.DatacenterApplyButton:IsEnabled(),false)
        f:Hide()
        T.eq(f:IsEventRegistered("GUILD_PREFERRED_PLAY_SETTINGS_UPDATED"),true)
    end)
end

for _,toc in ipairs({ERA,FOREVER}) do
    local label="guild achievement gaps: "..toc.." "
    test(label.."criteria IDs, chain ends and hyperlink completion are independent",function()
        T.eq(ok(9,function(ctx)
            ctx.character({achievements={
                [8]={name="One",nextAchievementID=12,eligible=false,criteria={{criteriaID=88,criteriaString="Run"},
                    {criteriaID=55,criteriaString="Win",quantity=3,reqQuantity=4,eligible=false}}},
                [12]={name="Two",previousAchievementID=8,completed=true}}})
            local text,_,_,quantity,required,_,_,_,_,id,eligible=GetAchievementCriteriaInfoByID(8,55)
            local link="|cffffff00|Hachievement:8:Player-1-1:1:1:1:25:0:0:0:0|h[One]|h|r"
            return J(text,quantity,required,id,eligible,GetAchievementCriteriaInfoByID(8,2)==nil,IsAchievementEligible(8),
                J(GetNextAchievement(8)),GetPreviousAchievement(12),GetNextAchievement(12)==nil,
                J(GetAchievementInfoFromHyperlink(link)),GetAchievementInfoFromHyperlink("|Hitem:8|h[Other]|h")==nil)
        end,toc),"returned [Win|3|4|55|false|true|false|12|true|8|true|8|true|true]")
    end)
    test(label.."category points, search progress and recent completions use the current catalog",function()
        T.eq(ok(9,function(ctx)
            ctx.character({achievements={categories={{id=11},{id=12,parentID=11},{id=14,isGuild=true}},
                [1]={name="Race",categoryID=11,points=5,completed=true,month=1,day=3,year=26},
                [2]={name="Rank",categoryID=12,points=10,completed=true,month=12,day=4,year=25},
                [3]={name="Group",categoryID=14,points=30,isGuild=true,completed=true},
                [4]={name="Win",categoryID=12,points=20}}})
            local guild=GetGuildCategoryList()
            local totals=J(J(GetNumCompletedAchievements()),J(GetNumCompletedAchievements(true)),guild[1],
                GetCategoryAchievementPoints(11),GetCategoryAchievementPoints(11,true),
                J(GetLatestCompletedAchievements()),GetLatestCompletedAchievements(true))
            SetAchievementSearchString("ra")
            local search=J(GetAchievementSearchSize(),GetAchievementSearchProgress(),GetNumFilteredAchievements())
            ClearAchievementSearchString()
            return J(totals,search,GetAchievementSearchProgress())
        end,toc),"returned [3|2|1|1|14|5|15|1|2|3|4|4|2|0]")
    end)
    test(label.."statistics and friend totals track the inspected unit",function()
        T.eq(ok(9,function(ctx)
            ctx.character({target={name="Other",player=true,guid="Player-1-10"},achievements={
                categories={{id=1},{id=2,isStatistic=true}},
                [7]={categoryID=1,completed=true},[8]={categoryID=1},[9]={categoryID=2,statistic="71"},
                comparisons={target={[8]={completed=true},[9]={statistic="16"}}}}})
            SetAchievementComparisonUnit("target")
            local stats=GetStatisticsCategoryList()
            local before=J(stats[1],J(GetStatistic(2,1)),GetStatistic(9),GetComparisonStatistic(9),
                J(GetNumComparisonCompletedAchievements()),GetComparisonCategoryNumAchievements(1),GetLatestCompletedComparisonAchievements())
            ClearAchievementComparisonUnit()
            return J(before,GetComparisonStatistic(9)==nil,GetComparisonCategoryNumAchievements(1))
        end,toc),"returned [2|71|false|9|71|16|2|1|1|8|true|0]")
    end)
end

test("guild achievement gaps: Forever contributor requests are deferred and scoped to the achievement",function()
    T.eq(ok(9,function(ctx)
        ctx.character({achievements={[9]={isGuild=true,completed=true,guildMembers={"One","Two"}},
            [10]={isGuild=true,completed=true,guildMembers={"Other"}}}})
        local events=watch("RECEIVED_ACHIEVEMENT_MEMBER_LIST")
        GetGuildAchievementMembers(9)
        local pending=J(#events,GetGuildAchievementNumMembers(9),GetGuildAchievementMemberInfo(9,1)==nil)
        ctx.advance(0)
        return J(pending,#events,events[1],GetGuildAchievementNumMembers(9),GetGuildAchievementMemberInfo(9,2),
            GetGuildAchievementMemberInfo(9,3)==nil,GetGuildAchievementNumMembers(10))
    end,FOREVER),"returned [0|0|true|1|RECEIVED_ACHIEVEMENT_MEMBER_LIST|9|2|Two|true|0]")
end)

test("guild achievement gaps: Forever reputation compares actual guild standing to the required reaction",function()
    T.eq(ok(9,function(ctx)
        ctx.character({guild={name="Guild"},reputation={factions={{factionID=1168,standingID=5}}},
            achievements={[2]={isGuild=true,guildRepLevel=6},[3]={isGuild=true}}})
        local before=J(GetAchievementGuildRep(2))
        ctx.character({reputation={factions={{factionID=1168,standingID=6}}}})
        return J(before,J(GetAchievementGuildRep(2)),GetAchievementGuildRep(3))
    end,FOREVER),"returned [true|false|6|true|true|6|false|false|0]")
end)
W.finish()
