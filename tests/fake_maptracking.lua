-- SharedMapPoiTemplates, WaypointLocationDataProvider, POIButtonUtil and
-- WorldMapTemplates. Only pins from the active client census are available.
local st, installed, era = ...
local g = _G
local function bind(name,methods,replace)
    local t = name == "_G" and g or rawget(g,name)
    if not t then return end
    for k,fn in pairs(methods) do
        local path = name == "_G" and k or name.."."..k
        if st.generated[path] and rawget(t,k) == st.generated[path]
            or replace and replace[k] and st.installedFrom[path] == "blizzard-ui" then
            t[k] = fn
            st.generated[path],st.installedFrom[path] = nil,"fake_maptracking.lua"
            installed[#installed+1] = path
        end
    end
end
local function pinHooks(name)
    -- SharedMapPoiTemplates and WaypointLocation inherit these empty
    -- MapCanvasPinMixin extension points. Direct calls retain default credit.
    local keys = {"OnCanvasPanChanged","OnCanvasSizeChanged","OnMapInsetMouseEnter",
        "OnMapInsetMouseLeave","OnMapInsetSizeChanged"}
    if era then
        for _,k in ipairs({"OnClick","OnMouseDown","OnMouseUp","OnReleased"}) do keys[#keys+1]=k end
    end
    local hooks = {}
    for _,k in ipairs(keys) do
        if st.clientHooks["MapCanvasPinMixin."..k] then
            st.clientHooks[name.."."..k] = true
            hooks[k] = g.MapCanvasPinMixin[k]
        end
    end
    bind(name,hooks)
end
local poi = {}
function poi:CreateSubPin(level)
    local p = g.CreateFromMixins(self)
    p.pinFrameLevel = level
    return p
end
function poi:OnLoad()
    self:SetScalingLimits(1,1,1.2)
    if self.pinFrameLevel then self:UseFrameLevelType(self.pinFrameLevel) end
end
function poi:GetTextureSizeInfo(info)
    if (info or self:GetPoiInfo()).atlasName then return true end
    return false,16,16
end
function poi:SetTexture(info)
    info = info or self:GetPoiInfo()
    local tex,hi,atlas = self.Texture,self.HighlightTexture,info.atlasName
    local auto,w,h = true,16,16
    if not era then auto,w,h = self:GetTextureSizeInfo(info) end
    local x1,x2,y1,y2 = 0,1,0,1
    if atlas then
        local kit = info[era and "textureKitPrefix" or "textureKit"]
        if kit then atlas = kit.."-"..atlas end
        tex:SetAtlas(atlas,auto)
        if not auto and w and h then tex:SetSize(w,h) end
        if hi then hi:SetAtlas(atlas,auto); hi:SetSize(tex:GetSize()) end
        self:SetSize(tex:GetSize())
    else
        self:SetSize(32,32)
        tex:SetSize(w,h)
        tex:SetTexture("Interface/Minimap/POIIcons")
        if hi then hi:SetTexture("Interface/Minimap/POIIcons") end
        x1,x2,y1,y2 = g.C_Minimap.GetPOITextureCoords(info.textureIndex)
    end
    tex:SetTexCoord(x1,x2,y1,y2)
    if hi then hi:SetTexCoord(x1,x2,y1,y2) end
end
function poi:OnAcquired(info)
    if not era then
        self.poiInfo,self.iconWidgetSet,self.textureKit = info,info.iconWidgetSet,info.uiTextureKit
    end
    self.name,self.description,self.tooltipWidgetSet = info.name,info.description,info.tooltipWidgetSet
    self:SetDataProvider(info.dataProvider)
    self:SetTexture(info)
    self:SetPosition(info.position:GetXY())
    if not era then
        if info.isSuppressible then self:AddTag(g.MapPinTags.IsSuppressible) end
        self:AddTag(g.MapPinTags.AreaPOI)
    end
end
function poi:GetPoiInfo() return self.poiInfo end
function poi:UseSetAreaLabel() return true end
function poi:UseMapLegend() return true end
function poi:UseTooltip() return false end
function poi:GetFallbackName() return nil end
function poi:GetTooltipInstructions() return nil end
function poi:GetBestNameAndDescription()
    local info = self:GetPoiInfo()
    if info.name and info.name ~= "" then return info.name,info.description end
    if info.description and info.description ~= "" then return info.description,nil end
    return self:GetFallbackName(),nil
end
function poi:CheckSetAreaLabel()
    if (era or self:UseSetAreaLabel()) and self.name then
        self:GetMap():TriggerEvent("SetAreaLabel",g.MAP_AREA_LABEL_TYPE.POI,self.name,self.description)
    end
end
function poi:CheckClearAreaLabel()
    if era or self:UseSetAreaLabel() then self:GetMap():TriggerEvent("ClearAreaLabel",g.MAP_AREA_LABEL_TYPE.POI) end
end
function poi:CheckMapLegendMouseEnter()
    if self:UseMapLegend() and self.OnLegendPinMouseEnter then self:OnLegendPinMouseEnter() end
end
function poi:CheckMapLegendMouseLeave()
    if self:UseMapLegend() and self.OnLegendPinMouseLeave then self:OnLegendPinMouseLeave() end
end
function poi:CheckShowTooltip()
    if not self:UseTooltip() then return end
    local t = g.GetAppropriateTooltip()
    t:SetOwner(self,"ANCHOR_RIGHT")
    local name,desc = self:GetBestNameAndDescription()
    g.GameTooltip_SetTitle(t,name)
    if desc then g.GameTooltip_AddNormalLine(t,desc) end
    local hint = self:GetTooltipInstructions()
    if hint then g.GameTooltip_AddInstructionLine(t,hint,false) end
    t:Show()
end
function poi:CheckHideTooltip() if self:UseTooltip() then g.GetAppropriateTooltip():Hide() end end
function poi:OnMouseEnter()
    if era then return poi.CheckSetAreaLabel(self) end
    self:CheckSetAreaLabel()
    self:CheckMapLegendMouseEnter()
    self:CheckShowTooltip()
end
function poi:OnMouseLeave()
    if era then return poi.CheckClearAreaLabel(self) end
    self:CheckClearAreaLabel()
    self:CheckMapLegendMouseLeave()
    self:CheckHideTooltip()
end
bind("BaseMapPoiPinMixin",poi)
pinHooks("BaseMapPoiPinMixin")
local cv = {}
function cv:Init(key) self.cvar = key end
function cv:IsCVarSet() return g.GetCVarBool(self.cvar) end
function cv:OnShow()
    self:RegisterEvent("CVAR_UPDATE")
    if era then self:RefreshAllData() end
end
function cv:OnHide() self:UnregisterEvent("CVAR_UPDATE") end
function cv:OnEvent(event,key)
    if event == "CVAR_UPDATE" and key == self.cvar then self:RefreshAllData() end
end
bind("CVarMapCanvasDataProviderMixin",cv)
-- AreaPOIDataProvider and BannerDataProvider share the map's current ID.
local area={}
function area:GetPinTemplate() return "AreaPOIPinTemplate" end
function area:OnShow() self:RegisterEvent("AREA_POIS_UPDATED") end
function area:OnHide() self:UnregisterEvent("AREA_POIS_UPDATED") end
function area:OnEvent(event)
    if event=="AREA_POIS_UPDATED" then self:RefreshAllData() end
end
function area:RemoveAllData() self:GetMap():RemoveAllPinsByTemplate(self:GetPinTemplate()) end
function area:RefreshAllData()
    self:RemoveAllData()
    local map=self:GetMap()
    local id=map:GetMapID()
    local ids=(era and g.C_AreaPoiInfo.GetAreaPOIForMap or g.GetAreaPOIsForPlayerByMapIDCached)(id)
    for _,key in ipairs(ids) do
        local row=g.C_AreaPoiInfo.GetAreaPOIInfo(id,key)
        if row then
            row.dataProvider=self
            map:AcquirePin(self:GetPinTemplate(),row)
        end
    end
end
if era then bind("AreaPOIDataProviderMixin",area) end

local banner={}
function banner:RemoveAllData()
    self:GetMap():TriggerEvent("ClearAreaLabel",g.MAP_AREA_LABEL_TYPE.AREA_POI_BANNER)
end
function banner:RefreshAllData()
    self:RemoveAllData()
    for _,row in ipairs(g.C_Map.GetMapBannersForMap(self:GetMap():GetMapID())) do self:AddBanner(row) end
end
function banner:AddBanner(row)
    local description
    if era then
        local minutes=g.C_AreaPoiInfo.GetAreaPOITimeLeft(row.areaPoiID)
        if minutes then description=g.INVASION_TIME_FORMAT:format(math.floor(minutes/60),minutes%60) end
    else
        description=function()
            local seconds=g.C_AreaPoiInfo.GetAreaPOISecondsLeft(row.areaPoiID)
            if seconds and seconds>0 then return g.SecondsToTime(math.max(60,seconds),true) end
            return ""
        end
    end
    local invasion=era or row.uiTextureKit=="LegionInvasion"
    local info=g.C_Texture.GetAtlasInfo(row.atlasName) or {}
    self:GetMap():TriggerEvent("SetAreaLabel",g.MAP_AREA_LABEL_TYPE.AREA_POI_BANNER,row.name,description,
        invasion and g.INVASION_FONT_COLOR or g.AREA_NAME_FONT_COLOR,
        invasion and g.INVASION_DESCRIPTION_FONT_COLOR or g.AREA_DESCRIPTION_FONT_COLOR,
        {atlas=row.atlasName,width=info.width or 0,height=info.height or 0})
end
bind("BannerDataProvider",banner)
if era then return end

-- SharedMapPoiTemplates keeps independent per-map caches until explicit invalidation.
local quests,tasks,areas={},{},{}
local function cached(cache,key,read)
    if not cache[key] then cache[key]=read(key) end
    return cache[key]
end
bind("_G",{
    GetAreaPOIsForPlayerByMapIDCached=function(id) return cached(areas,id,g.C_AreaPoiInfo.GetAreaPOIForMap) end,
    GetQuestsOnMapCached=function(id) return cached(quests,id,g.C_QuestLog.GetQuestsOnMap) end,
    GetTasksOnMapCached=function(id)
        if tasks[id] then return tasks[id] end
        local rows=g.C_TaskQuest.GetQuestsOnMap(id)
        for _,q in ipairs(g.GetQuestsOnMapCached(id) or {}) do
            if q.isMapIndicatorQuest and (q.type~=g.Enum.QuestTagType.Islands or g.ShouldShowIslandsWeeklyPOI()) then
                q.inProgress,q.numObjectives,q.mapID=true,g.C_QuestLog.GetNumQuestObjectives(q.questID),id
                q.isQuestStart,q.isDaily,q.isCombatAllyQuest,q.isMeta=false,false,false,false
                rows[#rows+1]=q
            end
        end
        tasks[id]=rows
        return rows
    end,
    ClearCachedAreaPOIsForPlayer=function() areas={} end,
    ClearCachedQuestsForPlayer=function() quests,tasks={},{} end,
    ClearCachedActivitiesForPlayer=function() g.ClearCachedQuestsForPlayer();g.ClearCachedAreaPOIsForPlayer() end,
})
local clearQuests,clearAreas=g.ClearCachedQuestsForPlayer,g.ClearCachedAreaPOIsForPlayer
function st.clearMapCaches(reset,changes)
    if reset or changes.quests then clearQuests() end
    if reset or changes.location then clearAreas() end
end

bind("AreaPoiUtil",{TryShowTooltip=function(region,anchor,row,custom)
    local timed,hidden=g.C_AreaPoiInfo.IsAreaPOITimed(row.areaPoiID)
    local timer=not row.forceHideTimer and (row.secondsLeft or timed and not hidden)
    local description=row.description and row.description~=""
    if not (description or timer or row.tooltipWidgetSet~=nil) then return false end
    local tip=g.GetAppropriateTooltip()
    tip:SetOwner(region,anchor)
    local lines=region:HasDisplayName()
    if lines then g.GameTooltip_SetTitle(tip,region:GetDisplayName(),g.HIGHLIGHT_FONT_COLOR) end
    if description then g.GameTooltip_AddNormalLine(tip,row.description);lines=true end
    if timer then
        local seconds=row.secondsLeft or g.C_AreaPoiInfo.GetAreaPOISecondsLeft(row.areaPoiID)
        if seconds and seconds>0 then
            local text=g.HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(g.SecondsToTime(seconds))
            g.GameTooltip_AddNormalLine(tip,g.MAP_TOOLTIP_TIME_LEFT:format(text))
            lines=true
        end
    end
    if row.textureKit=="OribosGreatVault" then
        g.GameTooltip_AddBlankLineToTooltip(tip)
        g.GameTooltip_AddInstructionLine(tip,g.ORIBOS_GREAT_VAULT_POI_TOOLTIP_INSTRUCTIONS,false)
        lines=true
    end
    local overflow
    if row.tooltipWidgetSet~=nil then
        overflow=g.GameTooltip_AddWidgetSet(tip,row.tooltipWidgetSet,lines and row.addPaddingAboveTooltipWidgets and 10)
    end
    local style=row.textureKit and g.GAME_TOOLTIP_TEXTUREKIT_BACKDROP_STYLES[row.textureKit]
    if style then g.SharedTooltip_SetBackdropStyle(tip,style) end
    if custom then custom(tip) end
    tip:Show()
    if overflow then tip:SetPadding(0,-overflow) end
    return true
end})

-- SharedMapPoiTemplates: a pin reuses one highlight frame across acquisitions.
local pulse={}
function pulse:SetPulseCount(n) self.pulseCount=n end
function pulse:SetMaxPulseCount(n) self.maxPulseCount=n end
function pulse:EndBackgroundPulses()
    self.pulseCount=self.maxPulseCount
    self.PulseBackground:Stop()
    self.BackHighlight:Hide()
    self.TopHighlight:Hide()
end
function pulse:CheckEndPulses(force)
    if not force and self.pulseCount<self.maxPulseCount then return false end
    local parent=self:GetParent()
    if parent.AcknowledgeGlow then parent:AcknowledgeGlow() else self:EndBackgroundPulses() end
    return true
end
function pulse:SetHighlightShown(show,texture,params)
    self:SetShown(show)
    self.BackHighlight:SetShown(show)
    self.TopHighlight:SetShown(show)
    if not show then return end
    local w,h=texture:GetSize()
    local padding=params and params.backgroundPadding or 10
    self.BackHighlight:SetSize(w+padding,h+padding)
    self.TopHighlight:SetSize(w+10,h+10)
    local mode=self:GetParent():GetHighlightAnimType()
    if mode==g.MapPinHighlightAnimType.ExpandAndFade then
        self.Expand:SetSize(w,h)
        self.Expand=self.BackHighlight
        local atlas=texture:GetAtlas()
        if atlas then
            self.Expand:SetTexCoord(0,1,0,1)
            self.Expand:SetAtlas(atlas,g.TextureKitConstants.IgnoreAtlasSize)
        else
            self.Expand:SetTexture(texture:GetTexture())
            self.Expand:SetTexCoord(texture:GetTexCoord())
        end
        self.ExpandAndFade:Play()
    elseif mode==g.MapPinHighlightAnimType.BackgroundPulse then
        self.pulseCount,self.maxPulseCount=1,5
        if not self:CheckEndPulses() then self.PulseBackground:Play() end
        self.PulseBackground:SetScript("OnLoop",function()
            if not self:CheckEndPulses() then self:SetPulseCount(self.pulseCount+1) end
        end)
    end
end
bind("MapPinAnimatedHighlightMixin",pulse)
local function highlightKit(kind)
    local types=g.MapPinHighlightType
    if kind==types.SupertrackedHighlight then return "callings" end
    if kind==types.DreamsurgeHighlight or kind==types.ImportantHubQuestHighlight then return "dreamsurge" end
end
local highlightRegions={BackHighlight="%s-backhighlight-full",TopHighlight="%s-tophighlight"}
bind("_G",{
    MapPinHighlight_CreateAnimatedHighlightIfNeeded=function(pin,kind)
        if not highlightKit(kind) or pin.AnimatedHighlight then return end
        local frame=g.CreateFrame("Frame",nil,pin,"MapPinAnimatedHighlightTemplate")
        pin.AnimatedHighlight=frame
        frame:SetPoint("CENTER")
        frame.BackHighlight:SetParent(pin)
        frame.BackHighlight:SetDrawLayer("BACKGROUND",-8)
        frame.TopHighlight:SetParent(pin)
        frame.TopHighlight:SetDrawLayer("OVERLAY",7)
    end,
    MapPinHighlight_UpdateAnimatedHighlight=function(kind,pin,icon,params)
        g.MapPinHighlight_CreateAnimatedHighlightIfNeeded(pin,kind)
        local frame=pin.AnimatedHighlight
        if not frame then return end
        local kit=highlightKit(kind)
        if kit and frame.textureKit~=kit then
            local constants=g.TextureKitConstants
            g.SetupTextureKitOnRegions(kit,frame,highlightRegions,constants.SetVisibility,constants.UseAtlasSize)
            frame.textureKit=kit
        end
        frame:SetHighlightShown(kit~=nil,icon,params)
    end,
    MapPinHighlight_CheckHighlightPin=function(kind,pin,icon,params)
        if not pin then return end
        if pin.BountyRing then pin.BountyRing:SetShown(kind==g.MapPinHighlightType.BountyRing) end
        g.MapPinHighlight_UpdateAnimatedHighlight(kind,pin,icon,params)
    end,
})

local function glow(pin)
    if not pin.LegendGlow then
        local t = pin:CreateTexture(nil,"BACKGROUND")
        local anchor,offset = pin.Glow or pin,pin.Glow and 0 or 18
        t:SetPoint("TOPLEFT",anchor,"TOPLEFT",-offset,offset)
        t:SetPoint("BOTTOMRIGHT",anchor,"BOTTOMRIGHT",offset,-offset)
        t:SetAtlas("UI-QuestPoi-OuterGlow")
        pin.LegendGlow = t
    end
    pin.LegendGlow:Show()
end
bind("LegendHighlightablePoiPinMixin",{
    ShowMapLegendGlow=glow,
    HideMapLegendGlow=function(p) if p.LegendGlow then p.LegendGlow:Hide() end end,
    OnLegendPinMouseEnter=function(p) g.EventRegistry:TriggerEvent("MapLegendPinOnEnter",p) end,
    OnLegendPinMouseLeave=function() g.EventRegistry:TriggerEvent("MapLegendPinOnLeave",nil) end,
})
local util = g.POIButtonUtil
if util then
    local s,t = util.Style,util.Type
    local kinds = {[s.AreaPOI]=t.AreaPOI,[s.Vignette]=t.Vignette,[s.ContentTracking]=t.Content}
    for _,k in ipairs({s.QuestInProgress,s.QuestComplete,s.QuestDisabled,s.QuestThreat,s.WorldQuest,s.BonusObjective}) do
        kinds[k] = t.Quest
    end
    bind("POIButtonUtil",{
        GetTypeFromStyle=function(style) return kinds[style] end,
        GetStyle=function(id)
            local quest = g.QuestCache:Get(id)
            if quest:IsComplete() then return s.QuestComplete end
            return quest:IsDisabledForSession() and s.QuestDisabled or s.QuestInProgress
        end,
        ShowLegendGlow=glow,HideLegendGlow=function(p) p.LegendGlow:Hide() end,
    })
end

-- ObjectAPI/Mainline. Listen on the active offline event queue. Source
-- listeners captured accessors before the simulated data APIs were installed.
local async = {}
function async:Init(kind)
    local types = g.AsyncCallbackAPIType
    self.callbacks = {}
    if kind == types.ASYNC_QUEST then
        self.api = {event="QUEST_DATA_LOAD_RESULT",accessor=g.C_QuestLog.RequestLoadQuestByID}
    elseif kind == types.ASYNC_ITEM then
        self.api = {event="ITEM_DATA_LOAD_RESULT",accessor=g.C_Item.RequestLoadItemDataByID}
    elseif kind == types.ASYNC_SPELL then
        self.api = {event="SPELL_DATA_LOAD_RESULT",accessor=g.C_Spell.RequestLoadSpellData}
    else error("unknown async callback type") end
    self:SetScript("OnEvent",function(f,event,id,ok)
        if event ~= f.api.event then return end
        if ok or kind == types.ASYNC_ITEM then f:FireCallbacks(id,ok) else f:ClearCallbacks(id) end
    end)
    self:RegisterEvent(self.api.event)
end
function async:GetCallbacks(id) return self.callbacks[id] end
function async:GetOrCreateCallbacks(id)
    self.callbacks[id] = self.callbacks[id] or {}
    return self.callbacks[id]
end
function async:ClearCallbacks(id) self.callbacks[id] = nil end
function async:AddCallback(id,fn)
    local list = self:GetOrCreateCallbacks(id)
    list[#list+1] = fn
    if #list == 1 then self.api.accessor(id) end
    return #list,list
end
function async:AddCancelableCallback(id,fn)
    local i,list = self:AddCallback(id,fn)
    return function()
        if #list == 0 or list[i] == -1 then return false end
        list[i] = -1
        return true
    end
end
function async:FireCallbacks(id,success)
    local list = self:GetCallbacks(id)
    if not list then return end
    self:ClearCallbacks(id)
    for _,fn in ipairs(list) do
        if fn ~= -1 then xpcall(fn,g.CallErrorHandler,id,success) end
    end
    for i=#list,1,-1 do list[i]=nil end
end
bind("AsyncCallbackSystemMixin",async,{Init=true})
local function createCache(mixin)
    return {objects={},Get=function(self,key)
        local object = self.objects[key]
        if object then
            if object.CheckRefresh then object:CheckRefresh() end
        else
            object = g.CreateFromMixins(mixin)
            object:Init(key)
            self.objects[key] = object
        end
        return object
    end}
end
bind("_G",{ObjectCache_Create=createCache})
local chapter,campaign,quest = {},{},{}
function chapter:Init(id)
    self.chapterID = id
    g.Mixin(self,g.C_CampaignInfo.GetCampaignChapterInfo(id) or {name="",description="",rewardQuestID=0})
end
function chapter:GetID() return self.chapterID end
function chapter:IsComplete()
    self.isComplete = self.isComplete or g.C_QuestLine.IsComplete(self.chapterID)
    return self.isComplete
end
function chapter:IsInProgress()
    for _,id in ipairs(g.C_QuestLine.GetQuestLineQuests(self:GetID())) do
        if g.C_QuestLog.IsOnQuest(id) or g.C_QuestLog.IsQuestFlaggedCompleted(id) then return true end
    end
    return false
end
function campaign:Init(id)
    self.campaignID,self.chapterIDs = id,g.C_CampaignInfo.GetChapterIDs(id) or {}
    g.Mixin(self,g.C_CampaignInfo.GetCampaignInfo(id) or {})
end
function campaign:GetID() return self.campaignID end
function campaign:GetState() return g.C_CampaignInfo.GetState(self:GetID()) end
function campaign:IsVisible() return self:GetState() ~= g.Enum.CampaignState.Invalid end
function campaign:IsComplete()
    self.isComplete = self.isComplete or self:GetState() == g.Enum.CampaignState.Complete
    return self.isComplete
end
function campaign:GetCurrentChapterID() return g.C_CampaignInfo.GetCurrentChapterID(self:GetID()) end
function campaign:GetChapterCount() return #self.chapterIDs end
function campaign:GetCompletedChapterCount()
    local n = 0
    for _,id in ipairs(self.chapterIDs) do
        if g.CampaignChapterCache:Get(id):IsComplete() then n = n+1 end
    end
    return n
end
function campaign:GetFailureReason() return g.C_CampaignInfo.GetFailureReason(self:GetID()) end
function campaign:UsesNormalQuestIcons() return self.usesNormalQuestIcons end
function campaign:IsContainerCampaign() return self.isContainerCampaign end
local listener
function quest:Init(id)
    self.questID = id
    self:CheckRefresh()
    self.title,self.requiredMoney,self.isRepeatable,self.isLegendary = "",0,false,false
    if not listener then
        listener = g.Mixin(g.CreateFrame("Frame"),g.AsyncCallbackSystemMixin)
        listener:Init(g.AsyncCallbackAPIType.ASYNC_QUEST)
    end
    listener:AddCallback(id,function()
        self.title = g.QuestUtils_GetQuestName(id)
        self.requiredMoney = g.C_QuestLog.GetRequiredMoney(id)
        self.isRepeatable = g.C_QuestLog.IsRepeatableQuest(id)
        self.isLegendary = self:GetQuestClassification() == g.Enum.QuestClassification.Legendary
    end)
end
function quest:CheckRefresh()
    if self.hasQuestLogInfo then return end
    local index = self:GetQuestLogIndex()
    local info = index and g.C_QuestLog.GetInfo(index)
    if info then
        self.hasQuestLogInfo = true
        g.Mixin(self,info)
        self.questLogIndex,self.isOnMap,self.isCollapsed,self.hasLocalPOI = nil,nil,nil,nil
    end
end
function quest:GetID() return self.questID end
function quest:GetQuestLogIndex() return g.C_QuestLog.GetLogIndexForQuestID(self:GetID()) end
function quest:IsComplete() return g.C_QuestLog.IsComplete(self:GetID()) end
function quest:IsDisabledForSession() return g.C_QuestLog.IsQuestDisabledForSession(self:GetID()) end
function quest:IsCampaign() return self:GetCampaignID() ~= 0 end
function quest:GetCampaignID()
    if self.campaignID == nil then self.campaignID = g.C_CampaignInfo.GetCampaignID(self:GetID()) end
    return self.campaignID
end
function quest:IsCalling()
    if self.isCalling == nil then self.isCalling = self:GetQuestClassification() == g.Enum.QuestClassification.Calling end
    return self.isCalling
end
function quest:IsImportant()
    if self.isImportant == nil then self.isImportant = g.C_QuestLog.IsImportantQuest(self:GetID()) end
    return self.isImportant
end
function quest:IsMeta()
    if self.isMeta == nil then self.isMeta = g.C_QuestLog.IsMetaQuest(self:GetID()) end
    return self.isMeta
end
function quest:IsRepeatableQuest() return self.isRepeatable end
function quest:IsLegendary() return self.isLegendary end
function quest:IsOnMap() return g.C_QuestLog.IsOnMap(self:GetID()) end
function quest:GetQuestClassification() return g.C_QuestInfoSystem.GetQuestClassification(self:GetID()) end
for name,mixin in pairs({QuestCache=quest,CampaignCache=campaign,CampaignChapterCache=chapter}) do
    bind(name,{Get=createCache(mixin).Get},name == "QuestCache" and {Get=true})
end

local track = {}
function track:IsSuperTrackingExternallyHandled() return false end
function track:IsSuperTrackAction(button,action)
    return button == "LeftButton" and action == g.MapCanvasMixin.MouseAction.Click
end
function track:DoesMapTypeAllowSuperTrack()
    local info = g.C_Map.GetMapInfo(self:GetMap():GetMapID())
    return info ~= nil and info.mapType >= g.Enum.UIMapType.Zone
end
function track:UpdateMousePropagation() self:SetPropagateMouseClicks(not self:DoesMapTypeAllowSuperTrack()) end
function track:OnAcquired()
    if not self:IsSuperTrackingExternallyHandled() then
        self:UpdateMousePropagation()
        self:UpdateSuperTrackedState(g.C_SuperTrack[self:GetSuperTrackAccessorAPIName()]())
    end
end
function track:OnMouseClickAction(button)
    if not self:IsSuperTrackAction(button,g.MapCanvasMixin.MouseAction.Click) or not self:DoesMapTypeAllowSuperTrack() then return end
    if self:IsSuperTracked() then
        g.C_SuperTrack.ClearAllSuperTracked()
        g.PlaySound(g.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    else
        g.PlaySound(g.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        g.C_SuperTrack[self:GetSuperTrackMutatorAPIName()](self:GetSuperTrackData())
    end
    return true
end
function track:OnMouseDownAction() if self:DoesMapTypeAllowSuperTrack() then self:AdjustPointsOffset(1,-1) end end
function track:OnMouseUpAction() if self:DoesMapTypeAllowSuperTrack() then self:AdjustPointsOffset(-1,1) end end
function track:SuperTrack_OnShow()
    g.EventRegistry:RegisterCallback("Supertracking.OnChanged",self.OnSuperTrackingChanged,self)
end
function track:SuperTrack_OnHide() g.EventRegistry:UnregisterCallback("Supertracking.OnChanged",self) end
function track:OnSuperTrackingChanged(manager)
    self:UpdateSuperTrackedState(manager[self:GetSuperTrackAccessorAPIName()](manager))
end
function track:UpdateSuperTrackedState(...) self:SetSuperTracked(self:DoesSuperTrackDataMatch(...)) end
function track:SetSuperTracked(active)
    if self.superTracked == active then return end
    self.superTracked = active
    self:UpdateSuperTrackTextureAnchors()
    self.SuperTrackGlow:SetShown(active)
    self.SuperTrackMarker:SetShown(active)
end
function track:IsSuperTracked() return self.superTracked end
function track:UpdateSuperTrackTextureAnchors()
    if self.isAnchored then return end
    self.isAnchored = true
    local parent = self.Texture or self
    self.SuperTrackGlow:ClearAllPoints()
    self.SuperTrackGlow:SetPoint("TOPLEFT",parent,"TOPLEFT",-18,18)
    self.SuperTrackGlow:SetPoint("BOTTOMRIGHT",parent,"BOTTOMRIGHT",18,-18)
    self.SuperTrackMarker:ClearAllPoints()
    self.SuperTrackMarker:SetPoint("CENTER",parent,"BOTTOMRIGHT",self:GetSuperTrackMarkerOffset())
end
function track:GetSuperTrackMarkerOffset() return -5,5 end
function track:GetSuperTrackData() return nil end
function track:GetSuperTrackAccessorAPIName() return "GetSuperTrackedMapPin" end
function track:GetSuperTrackMutatorAPIName() return "SetSuperTrackedMapPin" end
function track:DoesSuperTrackDataMatch(kind,id)
    local mine,key = self:GetSuperTrackData()
    return mine ~= nil and key ~= nil and mine == kind and key == id
end
-- Source scripts otherwise subscribe to a private registry.
bind("SuperTrackablePinMixin",track,{SuperTrack_OnShow=true,SuperTrack_OnHide=true})
bind("SuperTrackablePoiPinMixin",{
    OnAcquired=function(self,...)
        g.BaseMapPoiPinMixin.OnAcquired(self,...)
        g.SuperTrackablePinMixin.OnAcquired(self,...)
    end,
    GetSuperTrackData=function(self) return g.Enum.SuperTrackingMapPinType.AreaPOI,self.poiInfo.areaPoiID end,
})

local toggle = {}
function toggle:OnLoad() self:RegisterEvent("USER_WAYPOINT_UPDATED") end
function toggle:OnEvent() self:SetActive(false) end
toggle.OnHide = toggle.OnEvent
function toggle:OnMouseDown()
    if self:IsEnabled() then self.Icon:SetPoint("TOPLEFT",8,-8); self.IconOverlay:Show() end
end
function toggle:OnMouseUp()
    self.Icon:SetPoint("TOPLEFT",self,"TOPLEFT",7,-6)
    self.IconOverlay:Hide()
end
function toggle:OnClick()
    local on = not self.isActive
    self:SetActive(on)
    g.PlaySound(on and g.SOUNDKIT.UI_MAP_WAYPOINT_BUTTON_CLICK_ON or g.SOUNDKIT.UI_MAP_WAYPOINT_BUTTON_CLICK_OFF)
end
function toggle:OnEnter()
    local t = g.GameTooltip
    t:SetOwner(self,"ANCHOR_RIGHT")
    g.GameTooltip_SetTitle(t,g.MAP_PIN)
    if g.C_Map.CanSetUserWaypointOnMap(self:GetParent():GetMapID()) then
        g.GameTooltip_AddNormalLine(t,g.MAP_PIN_TOOLTIP)
        g.GameTooltip_AddBlankLineToTooltip(t)
        g.GameTooltip_AddInstructionLine(t,g.MAP_PIN_TOOLTIP_INSTRUCTIONS)
    else g.GameTooltip_AddErrorLine(t,g.MAP_PIN_INVALID_MAP) end
    t:Show()
end
function toggle:Refresh()
    if g.C_Map.CanSetUserWaypointOnMap(self:GetParent():GetMapID()) then
        self:Enable()
        self:DesaturateHierarchy(0)
    else
        self:Disable()
        self:DesaturateHierarchy(1)
    end
end
function toggle:SetActive(on)
    self.isActive = on
    self.ActiveTexture:SetShown(on)
    self:GetParent():TriggerEvent("WaypointLocationToggleUpdate",on)
end
bind("WorldMapTrackingPinButtonMixin",toggle)

local waypoint = {}
function waypoint:OnLoad() self:SetScalingLimits(1,1,1.2); self.index = 1 end
function waypoint:OnAcquired()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_WAYPOINT_LOCATION")
    self.Icon:SetAtlas(g.C_SuperTrack.IsSuperTrackingUserWaypoint() and "Waypoint-MapPin-Tracked" or "Waypoint-MapPin-Untracked")
end
function waypoint:OnMouseDownAction() self.Icon:SetPoint("CENTER",2,-2) end
function waypoint:OnMouseUpAction() self.Icon:SetPoint("CENTER",0,0) end
function waypoint:OnMouseClickAction(button)
    if g.IsModifiedClick("CHATLINK") then
        g.ChatFrameUtil.InsertLink(g.C_Map.GetUserWaypointHyperlink())
        self:CopySlashCommandToClipboard()
        g.PlaySound(g.SOUNDKIT.UI_MAP_WAYPOINT_CHAT_SHARE)
    elseif button == "LeftButton" then
        local on = not g.C_SuperTrack.IsSuperTrackingUserWaypoint()
        g.C_SuperTrack.SetSuperTrackedUserWaypoint(on)
        g.PlaySound(on and g.SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_ON or g.SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_OFF)
    end
end
function waypoint:OnMouseEnter()
    local t = g.GameTooltip
    t:SetOwner(self,"ANCHOR_RIGHT",-16,-4)
    g.GameTooltip_SetTitle(t,g.MAP_PIN_SHARING)
    if g.InputUtil.IsMKBUIEnabled() then
        g.GameTooltip_AddNormalLine(t,g.MAP_PIN_SHARING_TOOLTIP)
        g.GameTooltip_AddColoredLine(t,g.MAP_PIN_REMOVE,g.GREEN_FONT_COLOR)
    else
        g.GameTooltip_AddNormalLine(t,g.MAP_PIN_SHARING_TOOLTIP_GAMEPAD)
        g.GameTooltip_AddLineWithInputIcon(t,g.MAP_PIN_TOGGLE_FOCUS,g.GREEN_FONT_COLOR,g.GAMEPAD_FACE_BOTTOM)
        g.GameTooltip_AddLineWithInputIcon(t,g.SHARE_IN_CHAT,g.GREEN_FONT_COLOR,g.GAMEPAD_FACE_LEFT)
    end
    t:Show()
end
function waypoint:OnMouseLeave() g.GameTooltip:Hide() end
function waypoint:CopySlashCommandToClipboard()
    local p = g.C_Map.GetUserWaypoint()
    if p then g.CopyToClipboard(g.SLASH_MAPPIN1..string.format(" %d %.1f %.1f",p.uiMapID,p.position.x*100,p.position.y*100)) end
end
bind("WaypointLocationPinMixin",waypoint)
pinHooks("WaypointLocationPinMixin")

-- Blizzard_SharedMapDataProviders/QuestOfferDataProvider. Quest lines have
-- priority over task entries for the same quest, including forced entries.
local offers = {}
local kinds = g.Enum.QuestClassification
local pins = {
    [kinds.Normal]={1,"QuestNormal"},[kinds.Questline]={1,"QuestNormal"},
    [kinds.Recurring]={2,"UI-QuestPoiRecurring-QuestBang"},[kinds.Meta]={3,"quest-wrapper-available"},
    [kinds.Calling]={4,"Quest-DailyCampaign-Available"},[kinds.Campaign]={5,"Quest-Campaign-Available"},
    [kinds.Legendary]={6,"UI-QuestPoiLegendary-QuestBang"},[kinds.Important]={7,"importantavailablequesticon"},
}
local function addOffer(out,mapID,info,task)
    if not info or out[info.questID] then return end
    local id = info.questID
    local kind = g.C_QuestInfoSystem.GetQuestClassification(id)
    local data = pins[kind]
    if not data then return end
    info.questClassification,info.pinLevel,info.questIcon = kind,data[1],data[2]
    info.pinAlpha = info.isHidden and .5 or 1
    if task then
        info.questName = g.C_TaskQuest.GetQuestInfoByQuestID(id)
        info.questLineName,info.questLineID = nil,nil
        info.isHidden = g.C_QuestLog.IsQuestTrivial(id)
        info.isLegendary,info.isImportant = kind == kinds.Legendary,kind == kinds.Important
        info.isCampaign,info.isLocalStory = false,false
        info.isAccountCompleted = g.C_QuestLog.IsQuestFlaggedCompletedOnAccount(id)
        info.floorLocation = g.Enum.QuestLineFloorLocation.Same
    else
        info.isQuestStart,info.numObjectives,info.mapID,info.childDepth = true,0,mapID,nil
    end
    out[id] = info
end
function offers:AddQuestLinesToQuestOffers(out,id)
    for _,row in ipairs(g.C_QuestLine.GetAvailableQuestLines(id)) do addOffer(out,id,row) end
    for _,questID in ipairs(g.C_QuestLine.GetForceVisibleQuests(id)) do
        addOffer(out,id,g.C_QuestLine.GetQuestLineInfo(questID,id))
    end
end
function offers:AddTaskInfoToQuestOffers(out,id)
    for _,row in ipairs(g.GetTasksOnMapCached(id) or {}) do addOffer(out,id,row,true) end
end
function offers:GetAllQuestOffersForMap(id)
    local out = {}
    self:AddQuestLinesToQuestOffers(out,id)
    self:AddTaskInfoToQuestOffers(out,id)
    return out
end
function offers:BuildPinSubTypeData(kind,info) return {pinSubType=kind,info=info} end
function offers:RemoveAllData()
    self:GetMap():RemoveAllPinsByTemplate("QuestOfferPinTemplate")
    self:GetMap():RemoveAllPinsByTemplate("QuestHubPinTemplate")
    self:ResetQuestOffers()
    self:ResetQuestHubs()
    self:ResetSuppressor()
end
function offers:GetQuestOffers() return g.GetOrCreateTableEntry(self,"questOffers") end
function offers:GetQuestHubs() return g.GetOrCreateTableEntry(self,"questHubs") end
function offers:GetPinSuppressor() return g.GetOrCreateTableEntry(self,"pinSuppressor") end
function offers:ResetQuestOffers() self.questOffers = nil end
function offers:ResetQuestHubs() self.questHubs = nil end
function offers:ResetSuppressor() self.pinSuppressor = nil end
function offers:IsQuestOfferAccountIgnored(row)
    if not row.isAccountCompleted or g.C_Minimap.IsTrackingAccountCompletedQuests() then return false end
    if row.questLineID and g.C_QuestLine.QuestLineIgnoresAccountCompletedFiltering(self:GetMap():GetMapID(),row.questLineID) then return false end
    return not g.C_QuestLog.QuestIgnoresAccountCompletedFiltering(row.questID)
end
function offers:ShouldAddQuestOffer(row,id)
    if not row or row.inProgress then return false end
    if row.startMapID and row.startMapID ~= id and not g.MapUtil.IsChildMapCached(row.startMapID,id) then return false end
    if row.isHidden and not g.C_Minimap.IsTrackingHiddenQuests() then return false end
    if row.isLocalStory and not self:ShouldShowLocalStories() then return false end
    return not self:IsQuestOfferAccountIgnored(row)
end
function offers:CheckAddQuestOffer(row,id)
    if self:ShouldAddQuestOffer(row,id) then
        row.dataProvider = self
        self:GetQuestOffers()[row.questID] = row
    end
end
function offers:AddAllRelevantQuestOffers(id)
    for _,row in pairs(self:GetAllQuestOffersForMap(id)) do self:CheckAddQuestOffer(row,id) end
end
function offers:AddAllRelevantQuestHubs(id)
    for _,hubID in ipairs(g.C_AreaPoiInfo.GetQuestHubsForMap(id)) do
        local row = g.C_AreaPoiInfo.GetAreaPOIInfo(id,hubID)
        if row then row.dataProvider = self; self:GetQuestHubs()[hubID] = row end
    end
end
function offers:IsCityMap(id)
    id = id or self:GetMap():GetMapID()
    self.cityMaps = self.cityMaps or {}
    if self.cityMaps[id] == nil then self.cityMaps[id] = g.C_Map.IsCityMap(id) end
    return self.cityMaps[id]
end
function offers:IsQuestHubForCityMap(hub)
    local id = hub:GetLinkedUIMapID()
    return id and self:IsCityMap(id)
end
function offers:IsSuppressionDisabled(id,hub)
    if self:IsCityMap(id) then return true end
    return self:GetMap():IsAtMaxZoom() and not (hub and self:IsQuestHubForCityMap(hub))
end
function offers:GetLinkedQuestHub(row) return self:GetPinSuppressor()[row.questID] end
function offers:CheckQuestIsLinkedToHub(id,hub)
    local links = self:GetPinSuppressor()
    if links[id] ~= hub and g.C_QuestHub.IsQuestCurrentlyRelatedToHub(id,hub:GetPoiInfo().areaPoiID) then links[id] = hub end
    -- The client file returns an unset global (isRelated), not its local isLinked.
    return rawget(g,"isRelated")
end
function offers:CheckAddQuestOfferPins()
    for _,row in pairs(self:GetQuestOffers()) do self:GetMap():AcquirePin("QuestOfferPinTemplate",row) end
end
function offers:CheckAddHubPins()
    for _,row in pairs(self:GetQuestHubs()) do self:GetMap():AcquirePin("QuestHubPinTemplate",row) end
end
function offers:CacheFilterSettings() self.showLocalStories = g.GetCVarBool("questPOILocalStory") end
function offers:ShouldShowLocalStories() return self.showLocalStories end
local function showQuests(id)
    local map = g.C_Map.GetMapInfo(id)
    return map and g.MapUtil.ShouldMapTypeShowQuests(map.mapType)
end
function offers:RefreshAllData()
    self:RemoveAllData()
    local id = self:GetMap():GetMapID()
    if not showQuests(id) then return end
    self:CacheFilterSettings()
    self:AddAllRelevantQuestOffers(id)
    self:AddAllRelevantQuestHubs(id)
    self:CheckAddHubPins(id)
    self:CheckAddQuestOfferPins(id)
end
function offers:RequestQuestLinesForMap()
    local id = self:GetMap():GetMapID()
    if showQuests(id) then g.C_QuestLine.RequestQuestLinesForMap(id) end
end
function offers:OnShow()
    g.CVarMapCanvasDataProviderMixin.OnShow(self)
    self:RegisterEvent("QUESTLINE_UPDATE")
    self:RegisterEvent("MINIMAP_UPDATE_TRACKING")
    self:RequestQuestLinesForMap()
end
function offers:OnHide()
    g.CVarMapCanvasDataProviderMixin.OnHide(self)
    self:UnregisterEvent("QUESTLINE_UPDATE")
    self:UnregisterEvent("MINIMAP_UPDATE_TRACKING")
end
function offers:OnMapChanged()
    self:RequestQuestLinesForMap()
    g.MapCanvasDataProviderMixin.OnMapChanged(self)
end
function offers:OnEvent(event,needed)
    g.CVarMapCanvasDataProviderMixin.OnEvent(self,event,needed)
    if event == "QUESTLINE_UPDATE" and needed then self:RequestQuestLinesForMap()
    elseif event == "QUESTLINE_UPDATE" or event == "MINIMAP_UPDATE_TRACKING" then self:RefreshAllData() end
end
function offers:OnAdded(map)
    g.MapCanvasDataProviderMixin.OnAdded(self,map)
    map:RegisterCallback("SetBounty",self.SetBounty,self)
end
function offers:OnRemoved(map)
    self:GetMap():UnregisterCallback("SetBounty",self)
    g.MapCanvasDataProviderMixin.OnRemoved(self,map)
end
function offers:SetBounty(id,faction,kind)
    if id == self.bountyQuestID then return end
    self.bountyQuestID,self.bountyFactionID,self.bountyFrameType = id,faction,kind
    if self:GetMap() then self:RefreshAllData() end
end
function offers:GetBountyInfo() return self.bountyQuestID,self.bountyFactionID,self.bountyFrameType end
for _,key in ipairs({"OnAdded","OnRemoved","SetBounty","GetBountyInfo"}) do area[key]=offers[key] end
bind("AreaPOIDataProviderMixin",area)
bind("QuestOfferDataProviderMixin",offers)
if g.QuestOfferDataProviderMixin then
    g.QuestOfferDataProviderMixin.cvar = "questPOILocalStory"
end
