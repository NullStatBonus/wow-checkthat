-- Level 9. Blizzard_SharedMapDataProviders/WorldQuestDataProvider.lua.
local st, installed, era = ...
local function bind(name, methods, replace)
    local target = _G
    if name then target = rawget(_G, name) end
    if not target then return end
    for key, fn in pairs(methods) do
        local path = name and name.."."..key or key
        if st.generated[path] and rawget(target,key) == st.generated[path]
            or replace and replace[key] and st.installedFrom[path] == "blizzard-ui" then
            installed[#installed+1] = path
            target[key] = fn
            st.generated[path], st.installedFrom[path] = nil, "fake_worldquest.lua"
        end
    end
end

local provider, pin, spell, globals = {}, {}, {}, {}
-- Blizzard_SharedXML/TimeUtil.lua.
function globals.MinutesToSeconds(minutes) return minutes * SECONDS_PER_MIN end
function globals.SecondsToMinutes(seconds) return seconds / SECONDS_PER_MIN end
function provider:GetPinTemplate() return "WorldQuestPinTemplate" end
function provider:IsMatchingWorldMapFilters() return not not self.matchWorldMapFilters end
function provider:SetMatchWorldMapFilters(value)
    local old = self:IsMatchingWorldMapFilters()
    self.matchWorldMapFilters = value
    if old ~= self:IsMatchingWorldMapFilters() and self:GetMap() and self:GetMap():GetMapID() then self:RefreshAllData() end
end
function provider:IsMarkingActiveQuests() return not not self.markActiveQuests end
function provider:SetMarkActiveQuests(value)
    self.markActiveQuests = value
    if self:GetMap() then self:RefreshAllData() end
end
function provider:SetFocusedQuestID(id)
    self.focusedQuestID = id
    self:RefreshAllData()
end
function provider:ClearFocusedQuestID()
    self.focusedQuestID = nil
    self:RefreshAllData()
end
function provider:OnSetFocusedQuestID(...) self:SetFocusedQuestID(...) end
function provider:OnClearFocusedQuestID(...) self:ClearFocusedQuestID(...) end
function provider:OnPingQuestID(...) self:PingQuestID(...) end
function provider:IsCheckingBounties() return not not self.checkBounties end
function provider:SetCheckBounties(value)
    local old = self:IsCheckingBounties()
    self.checkBounties = value
    if old ~= value then
        self:EvaluateCheckBounties()
        if era then self:SetBountyQuestID(nil) else self:SetBounty(nil) end
    end
end
function provider:EvaluateCheckBounties()
    local map = self:GetMap()
    if not map then return end
    local event = era and "SetBountyQuestID" or "SetBounty"
    if not self:IsCheckingBounties() then
        map:UnregisterCallback(event, self)
    elseif era then
        self.setBountyQuestIDCallback = self.setBountyQuestIDCallback or function(_, ...) self:SetBountyQuestID(...) end
        map:RegisterCallback(event, self.setBountyQuestIDCallback, self)
    else
        map:RegisterCallback(event, self.SetBounty, self)
    end
end
function provider:SetBounty(id, faction, kind)
    if id == self.bountyQuestID then return end
    self.bountyQuestID = id
    if not era then self.bountyFactionID, self.bountyFrameType = faction, kind end
    if self:GetMap() then self:RefreshAllData() end
end
provider.SetBountyQuestID = provider.SetBounty
function provider:GetBountyInfo() return self.bountyQuestID, self.bountyFactionID, self.bountyFrameType end
function provider:GetBountyQuestID() return self.bountyQuestID end
function provider:SuppressQuest(id)
    self.suppressedQuests[id] = GetTime()
    self:RefreshAllData()
end
function provider:IsQuestSuppressed(id)
    local start = self.suppressedQuests[id]
    if start and GetTime() - start < 60 then return true end
    self.suppressedQuests[id] = nil
    return false
end

local template = "WorldQuestSpellEffectPinTemplate"
local function acquire(d)
    if d.spellEffectPin then return end
    d.spellEffectPin = d:GetMap():AcquirePin(template)
    d.spellEffectPin.dataProvider = d
end
function provider:IsUsingSpellEffect() return not not self.usesSpellEffect end
function provider:SetUsesSpellEffect(value)
    local old = self:IsUsingSpellEffect()
    self.usesSpellEffect = value
    if old ~= value then self:EvaluateSpellEffectPin() end
end
function provider:EvaluateSpellEffectPin()
    if not self:GetMap() then return end
    if self:IsUsingSpellEffect() then
        if era then acquire(self) end
    elseif self.spellEffectPin then
        self:GetMap():RemoveAllPinsByTemplate(template)
        self.spellEffectPin = nil
    end
end
function provider:HandleClick(pin)
    if era then return self.spellEffectPin and self.spellEffectPin:TryCastSpell(pin.questID) end
    if self:IsUsingSpellEffect() then
        acquire(self)
        return self.spellEffectPin:TryCastSpell(pin.questID)
    end
end
function spell:OnLoad()
    self:SetDisplayInfo(11686)
    self:UseFrameLevelType("PIN_FRAME_LEVEL_TOPMOST")
end
function spell:TryCastSpell(id)
    if not SpellCanTargetQuest() then return false end
    if IsQuestIDValidSpellTarget(id) then
        self:CastSpell(id)
    else
        UIErrorsFrame:AddMessage(WORLD_QUEST_CANT_COMPLETE_BY_SPELL, RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b)
    end
    return true
end
function spell:CastSpell(id)
    UseWorldMapActionButtonSpellOnQuest(id)
    local x,y = C_TaskQuest.GetQuestLocation(id, self:GetMap():GetMapID())
    if x and y then
        self.dataProvider:SuppressQuest(id)
        local _, kit = GetWorldMapActionButtonSpellInfo()
        if kit then
            self:SetPosition(x,y)
            self:SetCameraTarget(0,0,0)
            self:SetCameraPosition(0,0,25)
            self:SetSpellVisualKit(kit)
        end
    end
end

function pin:OnLoad()
    if not era then
        self:SetDefaultMapPinScale()
        self.widgetAnimationTexture = self.NormalTexture
    end
    self.UpdateTooltip = self.OnMouseEnter
end
function pin:OnMouseEnter()
    TaskPOI_OnEnter(self)
    if not era then POIButtonMixin.OnEnter(self); self:OnLegendPinMouseEnter() end
end
function pin:OnMouseLeave()
    TaskPOI_OnLeave(self)
    if not era then POIButtonMixin.OnLeave(self); self:OnLegendPinMouseLeave() end
end
local function handled(pin)
    return pin.dataProvider:HandleClick(pin) or ChatFrameUtil.TryInsertQuestLinkForQuestID(pin.questID)
end
if era then
    local tracked = 0
    function globals.GetSuperTrackedQuestID() return tracked end
    function globals.SetSuperTrackedQuestID(id)
        if tracked == id then return end
        tracked = id
        if st.fireEvent then st.fireEvent("SUPER_TRACKED_QUEST_CHANGED", id) end
    end
    function pin:RefreshVisuals()
        local _,_,_,rarity,_,trade = GetQuestTagInfo(self.questID)
        local profession = trade and select(7, GetProfessionInfo(trade))
        local selected = self.questID == GetSuperTrackedQuestID()
        self.Glow:SetShown(selected)
        self.SelectedGlow:SetShown(selected and rarity ~= LE_WORLD_QUEST_QUALITY_COMMON)
        if rarity == LE_WORLD_QUEST_QUALITY_COMMON then
            local x = selected and .5 or .875
            self.Background:SetTexCoord(x,x+.125,.375,.5)
            self.PushedBackground:SetTexCoord(x-.125,x,.375,.5)
        end
        local bounty = self.dataProvider:GetBountyQuestID()
        self.BountyRing:SetShown(bounty and IsQuestCriteriaForBounty(self.questID,bounty))
        local kind, atlas, w, h = self.worldQuestType
        if self.dataProvider:IsMarkingActiveQuests() and C_QuestLog.IsOnQuest(self.questID) then
            atlas,w,h = "worldquest-questmarker-questionmark",20,30
        elseif kind == LE_QUEST_TAG_TYPE_PVP then atlas = "worldquest-icon-pvp-ffa"
        elseif kind == LE_QUEST_TAG_TYPE_PET_BATTLE then atlas,w,h = "worldquest-icon-petbattle",26,22
        elseif kind == LE_QUEST_TAG_TYPE_PROFESSION then atlas = WORLD_QUEST_ICONS_BY_PROFESSION[profession]
        elseif kind == LE_QUEST_TAG_TYPE_DUNGEON then atlas = "worldquest-icon-dungeon"
        elseif kind == LE_QUEST_TAG_TYPE_RAID then atlas = "worldquest-icon-raid"
        elseif kind == LE_QUEST_TAG_TYPE_INVASION then atlas = "worldquest-icon-burninglegion" end
        if not atlas then atlas,w,h = "worldquest-questmarker-questbang",12,30 end
        if not w then
            local info = C_Texture.GetAtlasInfo(atlas)
            w,h = info.width*2,info.height*2
        end
        self.Texture:SetAtlas(atlas)
        self.Texture:SetSize(w,h)
    end
    function pin:OnClick()
        if handled(self) then return end
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        local id = self.questID
        if IsShiftKeyDown() then
            if IsWorldQuestHardWatched(id) or (IsWorldQuestWatched(id) and GetSuperTrackedQuestID()==id) then
                BonusObjectiveTracker_UntrackWorldQuest(id)
            else BonusObjectiveTracker_TrackWorldQuest(id,true) end
        elseif IsWorldQuestHardWatched(id) then SetSuperTrackedQuestID(id)
        else BonusObjectiveTracker_TrackWorldQuest(id) end
    end
    function pin:OnMouseDown()
        self.Background:Hide()
        self.PushedBackground:Show()
        self.Texture:SetPoint("CENTER",2,-2)
    end
    function pin:OnMouseUp()
        self.Background:Show()
        self.PushedBackground:Hide()
        self.Texture:SetPoint("CENTER",0,0)
    end
else
    -- Blizzard_FrameXMLUtil/Mainline/{QuestUtils,Blizzard_QuestSuperTracking}.lua.
    local util, last = {}
    function util.AllowAutoSuperTrackQuest(id, force)
        if C_SuperTrack.IsSuperTrackingAnything() then return false end
        if force then return true end
        return not QuestUtils_IsQuestWorldQuest(id) and not QuestUtils_IsQuestBonusObjective(id)
    end
    function util.CheckAutoSuperTrackQuest(id, force)
        if QuestUtil.AllowAutoSuperTrackQuest(id,force) then C_SuperTrack.SetSuperTrackedQuestID(id) end
    end
    function util.TrackWorldQuest(id, kind)
        local manual = Enum.QuestWatchType.Manual
        if C_QuestLog.AddWorldQuestWatch(id,kind) then
            if last and last ~= id and kind == manual and C_QuestLog.GetQuestWatchType(last) ~= manual then
                C_QuestLog.AddWorldQuestWatch(last,manual)
            end
            last = id
        end
        if kind == Enum.QuestWatchType.Automatic then QuestUtil.CheckAutoSuperTrackQuest(id,true) end
    end
    function util.UntrackWorldQuest(id)
        if C_QuestLog.RemoveWorldQuestWatch(id) and last == id then last = nil end
        ObjectiveTrackerManager:UpdateAll()
    end
    bind("QuestUtil",util)
    function globals.QuestUtils_ShouldDisplayExpirationWarning(id)
        local tag = C_QuestLog.GetQuestTagInfo(id)
        return not tag or tag.displayExpiration
    end
    function globals.QuestUtils_IsQuestWithinTimeThreshold(id, limit)
        local remaining = C_TaskQuest.GetQuestTimeLeftSeconds(id)
        return remaining and remaining <= limit or false
    end
    function globals.QuestUtils_IsQuestWithinCriticalTimeThreshold(id)
        return QuestUtils_IsQuestWithinTimeThreshold(id,MinutesToSeconds(WORLD_QUESTS_TIME_CRITICAL_MINUTES))
    end
    function globals.QuestUtils_IsQuestWithinLowTimeThreshold(id)
        return QuestUtils_IsQuestWithinTimeThreshold(id,MinutesToSeconds(WORLD_QUESTS_TIME_LOW_MINUTES))
    end
    function globals.QuestUtils_GetQuestTimeColor(seconds)
        return seconds <= MinutesToSeconds(WORLD_QUESTS_TIME_CRITICAL_MINUTES) and RED_FONT_COLOR or HIGHLIGHT_FONT_COLOR
    end
    function provider:ShouldShowExpirationIcon(id)
        if not QuestUtils_ShouldDisplayExpirationWarning(id) then return false end
        if C_QuestInfoSystem.GetQuestHasShortExpirationWarning(id) then
            return QuestUtils_IsQuestWithinCriticalTimeThreshold(id)
        end
        return QuestUtils_IsQuestWithinLowTimeThreshold(id)
    end
    -- The configured UI's private event cache does not see simulated supertracking.
    local function highlights()
        local id = C_SuperTrack.GetSuperTrackedQuestID()
        if id then return C_QuestLog.GetQuestAdditionalHighlights(id) end
    end
    function globals.QuestSuperTracking_ShouldHighlightWorldQuests(mapID)
        local map, all = highlights()
        return map == mapID and all
    end
    function globals.QuestSuperTracking_ShouldHighlightWorldQuestsElite(mapID)
        local map, _, elite = highlights()
        return map == mapID and elite
    end
    function provider:ShouldSupertrackHighlightInfo(id,tag)
        local map = self:GetMap():GetMapID()
        if QuestSuperTracking_ShouldHighlightWorldQuests(map) then return true end
        if not QuestSuperTracking_ShouldHighlightWorldQuestsElite(map) then return false end
        tag = tag or C_QuestLog.GetQuestTagInfo(id)
        return tag and tag.quality == Enum.WorldQuestQuality.Rare and tag.isElite
    end
    function provider:ForceHighlightWorldQuestPins(kind)
        if self.forcedPinHighlightType ~= kind then
            self.forcedPinHighlightType = kind
            self:OnSuperTrackingChanged()
        end
    end
    function provider:OnSuperTrackingChanged()
        for pin in self:GetMap():EnumeratePinsByTemplate(self:GetPinTemplate()) do pin:UpdateSupertrackedHighlight() end
    end
    function pin:GetHighlightType()
        local d = self.dataProvider
        if d.forcedPinHighlightType then return d.forcedPinHighlightType end
        local bounty,faction,kind = d:GetBountyInfo()
        C_TaskQuest.GetQuestInfoByQuestID(self.questID)
        if kind == BountyFrameType.BountyBoard or kind == BountyFrameType.ActivityTracker then
            if (bounty and C_QuestLog.IsQuestCriteriaForBounty(self.questID,bounty))
                or (kind == BountyFrameType.ActivityTracker and C_QuestLog.DoesQuestAwardReputationWithFaction(self.questID,faction)) then
                return MapPinHighlightType.SupertrackedHighlight
            end
        end
        if d:ShouldSupertrackHighlightInfo(self.questID,self.tagInfo) then return MapPinHighlightType.SupertrackedHighlight end
        return MapPinHighlightType.None
    end
    function pin:UpdateSupertrackedHighlight()
        MapPinHighlight_CheckHighlightPin(self:GetHighlightType(),self,self.NormalTexture)
    end
    function pin:DisableInheritedMotionScriptsWarning() return true end
    function pin:InitializeVisuals()
        self:SetStyle(POIButtonUtil.Style.WorldQuest)
        self:ClearSelected()
        self:RefreshVisuals()
        self:SetHitRectInsets(0,0,0,0)
        if self.worldQuestType == Enum.QuestTagType.Capstone then self:SetHitRectInsets(0,0,0,-8) end
    end
    function pin:RefreshVisuals()
        self:UpdateSelected()
        MapPinHighlight_CheckHighlightPin(self:GetHighlightType(),self,self.NormalTexture)
        self.TimeLowFrame:SetShown(self.dataProvider:ShouldShowExpirationIcon(self.questID))
    end
    function pin:GetDebugReportInfo() return {debugType="WorldQuestPin",questID=self.questID} end
    function pin:GetDisplayName() return C_TaskQuest.GetQuestInfoByQuestID(self.questID) or "" end
    function pin:OnMouseDownAction() POIButtonMixin.OnMouseDown(self) end
    function pin:OnMouseUpAction() POIButtonMixin.OnMouseUp(self) end
    function pin:OnMouseClickAction()
        if handled(self) then return end
        local id,kind = self.questID, Enum.QuestWatchType
        local watch = C_QuestLog.GetQuestWatchType(id)
        local active = C_SuperTrack.GetSuperTrackedQuestID() == id
        if IsShiftKeyDown() then
            if watch == kind.Manual or (watch == kind.Automatic and active) then
                PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
                QuestUtil.UntrackWorldQuest(id)
            else
                PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
                QuestUtil.TrackWorldQuest(id,kind.Manual)
            end
        elseif active then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
            C_SuperTrack.SetSuperTrackedQuestID(0)
        else
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            if watch ~= kind.Manual then QuestUtil.TrackWorldQuest(id,kind.Automatic) end
            C_SuperTrack.SetSuperTrackedQuestID(id)
        end
    end

    -- Blizzard_ObjectAPI/Mainline/CovenantCalling.lua.
    local calling = {}
    function calling:Init(bounty)
        if bounty then
            Mixin(self,bounty)
            self.quest = QuestCache:Get(self.questID)
            self.isOnQuest = C_QuestLog.IsOnQuest(self.questID)
        end
        self.isLockedToday = bounty == nil
    end
    function calling:SetIndex(index) self.index = index end
    function calling:GetIndex() return self.index end
    function calling:IsLocked() return self.isLockedToday end
    function calling:IsActive() return self.isOnQuest end
    function calling:GetState()
        if self:IsLocked() then return Enum.CallingStates.QuestCompleted end
        if self:IsActive() then return Enum.CallingStates.QuestActive end
        return Enum.CallingStates.QuestOffer
    end
    function calling:GetIcon(data)
        if self:IsLocked() or self.icon == 0 then
            return ("Interface/Pictures/Callings-%s-Head-Disable"):format(data.textureKit)
        end
        return self.icon
    end
    function calling:GetBang()
        local state = self:GetState()
        if state == Enum.CallingStates.QuestActive and self.quest:IsComplete() then return "Callings-Turnin" end
        if state == Enum.CallingStates.QuestOffer then return "Callings-Available" end
        return nil
    end
    bind("CovenantCallingMixin", calling)
    function globals.CovenantCalling_Create(bounty) return CreateAndInitFromMixin(CovenantCallingMixin,bounty) end
end
bind(nil,globals,{QuestSuperTracking_ShouldHighlightWorldQuests=true,QuestSuperTracking_ShouldHighlightWorldQuestsElite=true})
bind("WorldQuestDataProviderMixin",provider,{ShouldSupertrackHighlightInfo=true})
bind("WorldQuestSpellEffectPinMixin",spell)
bind("WorldQuestPinMixin",pin,{OnMouseClickAction=true})
