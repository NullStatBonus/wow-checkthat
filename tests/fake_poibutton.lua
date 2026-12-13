-- Forever Blizzard_POIButton/{POIButton,POIButtonHighlightManager,POIButtonOwner}.lua.
local st,installed,era=...
if era or not rawget(_G,"POIButtonMixin") then return end
local style,kind=POIButtonUtil.Style,POIButtonUtil.Type
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        -- The late loader's private manager and the public table must not
        -- maintain separate highlights for the same button.
        local share=name=="POIButtonMixin" and (key=="OnEnter" or key=="OnLeave" or key=="EvaluateManagedHighlight")
        if st.generated[path] and target[key]==st.generated[path] then
            installed[#installed+1]=path
        elseif not (share and st.installedFrom[path]=="blizzard-ui") then fn=nil end
        if fn then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_poibutton.lua"
        end
    end
end

-- Blizzard_FrameXMLUtil/Mainline/Blizzard_QuestSuperTracking.lua.
for _,key in ipairs({"GetSuperTrackedQuestID","GetSuperTrackedContent","GetSuperTrackedMapPin","GetSuperTrackedVignette"}) do
    bind(nil,{["QuestSuperTracking_"..key]=function(tracker)
        if tracker then return tracker[key](tracker) end
        return C_SuperTrack[key]()
    end})
end

local manager={}
function manager:SetHighlight(id)
    if not id or self.questID==id then return end
    if self.questID then self:ClearHighlight() end
    self.questID=id
    EventRegistry:TriggerEvent("SetHighlightedQuestPOI",id)
end
function manager:ClearHighlight()
    local id=self.questID
    if not id then return end
    self.questID=nil
    EventRegistry:TriggerEvent("ClearHighlightedQuestPOI",id)
end
function manager:GetQuestID() return self.questID end
function manager:HasHighlight() return self.questID~=nil end
bind("POIButtonHighlightManager",manager)

local function size(t,w,h)
    if not t then return end
    local factor=t:GetParent():GetPinScale()
    t:SetSize(w*factor,h*factor)
end
local function atlas(t,name,w,h,scale)
    if not t then return end
    t:SetTexCoord(0,1,0,1)
    t:SetAtlas(name,not w and not h)
    t:SetScale(scale or 1)
    if w or h then size(t,w,h) end
end
local display={}
function display:SetOffset(x,y)
    self.offsetX,self.offsetY=x,y
    self:UpdatePoint(false)
end
function display:UpdatePoint(pushed)
    local parent=self:GetParent()
    if not parent:IsEnabled() then return end
    local x=(self.offsetX or 0)+(pushed and 1 or 0)
    local y=(self.offsetY or 0)-(pushed and 1 or 0)
    PixelUtil.SetPoint(self,"CENTER",parent,"CENTER",x,y,x,y)
end
function display:UpdateInProgress()
    self:SetAtlas(nil,nil,self:GetParent():GetInProgressDisplay())
    self:SetOffset(0,0)
end
function display:SetTextureSize(w,h) size(self.Icon,w,h) end
function display:SetAtlas(w,h,name,scale) atlas(self.Icon,name,w,h,scale) end
function display:SetIconShown(shown) self.Icon:SetShown(shown) end
function display:IsIconShow() return self.Icon:IsShown() end
function display:GetPinScale() return self:GetParent():GetPinScale() end
bind("POIButtonDisplayLayerMixin",display)

local button={}
function button:IsPOIButton() return true end
function button:OnShow() EventRegistry:RegisterCallback("Supertracking.OnChanged",self.OnSuperTrackingChanged,self) end
function button:OnHide() EventRegistry:UnregisterCallback("Supertracking.OnChanged",self) end
local function press(self,pushed)
    self.Display:UpdatePoint(pushed)
    local shift=pushed and not self.Display:IsIconShow()
    for _,t in ipairs({self.PushedTexture,self.HighlightTexture,self.Glow}) do
        if shift then t:SetPoint("CENTER",1,-1) else t:SetPoint("CENTER") end
    end
end
function button:OnMouseDown() press(self,true) end
function button:OnMouseUp() press(self,false) end
function button:OnClick(mouse)
    if mouse~="LeftButton" then return end
    if self:IsSelected() then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        C_SuperTrack.ClearAllSuperTracked()
        return
    end
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    local id=self:GetQuestID()
    if id then
        if ChatFrameUtil.TryInsertQuestLinkForQuestID(id) then return end
        if not QuestUtils_IsQuestWatched(id) then C_QuestLog.AddQuestWatch(id)
        elseif IsShiftKeyDown() then
            if QuestUtil.CanRemoveQuestWatch() then C_QuestLog.RemoveQuestWatch(id) end
            return
        end
        C_SuperTrack.SetSuperTrackedQuestID(id)
        if self:GetPingWorldMap() then EventRegistry:TriggerEvent("MapCanvas.PingQuestID",id) end
        return
    end
    local trackType,trackID=self:GetTrackable()
    if trackType and trackID then
        if ContentTrackingUtil.ProcessChatLink(trackType,trackID) then return end
        if not C_ContentTracking.IsTracking(trackType,trackID) then C_ContentTracking.StartTracking(trackType,trackID)
        elseif IsShiftKeyDown() then
            C_ContentTracking.StopTracking(trackType,trackID,Enum.ContentTrackingStopType.Manual)
            return
        end
        C_SuperTrack.SetSuperTrackedContent(trackType,trackID)
    elseif self:GetAreaPOIID() then C_SuperTrack.SetSuperTrackedMapPin(Enum.SuperTrackingMapPinType.AreaPOI,self:GetAreaPOIID())
    elseif self:GetVignette() then C_SuperTrack.SetSuperTrackedVignette(self:GetVignette()) end
end
function button:OnEnter()
    if self:GetStyle()==style.QuestComplete and not self:IsEnabled() then
        local tip=GetAppropriateTooltip()
        tip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip_SetTitle(tip,QUEST_SESSION_ON_HOLD_TOOLTIP_TITLE)
        GameTooltip_AddNormalLine(tip,QUEST_SESSION_ON_HOLD_TOOLTIP_TEXT)
        tip:Show()
    elseif self:GetQuestID() and self:GetParent().useHighlightManager then
        POIButtonHighlightManager:SetHighlight(self:GetQuestID())
    else
        self.HighlightTexture:Show()
        if self.UnderlayBannerAtlasHighlight and self:IsUnderlayBannerEnabled() then self.UnderlayBannerAtlasHighlight:Show() end
    end
end
function button:OnLeave()
    local tip=GetAppropriateTooltip()
    if tip:GetOwner()==self then tip:Hide() end
    if self:GetQuestID() and self:GetParent().useHighlightManager then POIButtonHighlightManager:ClearHighlight()
    else
        self.HighlightTexture:Hide()
        if self.UnderlayBannerAtlasHighlight then self.UnderlayBannerAtlasHighlight:Hide() end
    end
end
function button:EvaluateManagedHighlight()
    local id=self:GetQuestID()
    local disabled=self:GetStyle()==style.QuestDisabled
    if id and id==POIButtonHighlightManager:GetQuestID() then
        if not disabled then self.HighlightTexture:Show() end
    elseif disabled or not self:IsMouseOver() then self.HighlightTexture:Hide() end
end
function button:SetStyle(value)
    self.style=value
    self.type=POIButtonUtil.GetTypeFromStyle(value)
end
function button:GetStyle() return self.style end
function button:GetButtonType() return self.type end
function button:IsForWorldQuest() return self:GetStyle()==style.WorldQuest end
function button:GetCustomButtonData() return self.customButtonData end
function button:SetPinScale(value) self.pinScale=value end
function button:GetPinScale() return self.pinScale or 1 end
function button:SetMapPinScale(scale,factor,start,finish)
    self:SetScalingLimits(factor,start,finish)
    self:SetPinScale(scale)
end
function button:SetDefaultMapPinScale() self:SetMapPinScale(1,1,1,1) end
function button:SetPingWorldMap(value) self.pingWorldMap=value end
function button:GetPingWorldMap() return self.pingWorldMap end
function button:SetTrackable(t,id) self.trackableType,self.trackableID=t,id end
function button:GetTrackable() return self.trackableType,self.trackableID end
function button:SetAreaPOIInfo(info) self.areaPOIInfo=info; self:SetAreaPOIID(info.areaPoiID) end
function button:GetAreaPOIInfo() return self.areaPOIInfo end
function button:SetAreaPOIID(id) self.areaPOIID=id end
function button:GetAreaPOIID() return self.areaPOIID end
function button:SetVignette(value) self.vignette=value end
function button:GetVignette() return self.vignette end
function button:SetQuestID(id) self.questID=id; self:SetMapPinInfoFromQuestID() end
function button:GetQuestID() return self.questID end
function button:GetQuestClassification()
    if self:GetQuestID() then return QuestCache:Get(self:GetQuestID()):GetQuestClassification() end
end
function button:SetQuestTagInfo(info) self.questTagInfo=info end
function button:GetQuestTagInfo() return self.questTagInfo end
function button:ClearQuestTagInfo() self:SetQuestTagInfo(nil) end
function button:SetUnderlayBannerEnabled(value) self.underlayBannerEnabled=value end
function button:IsUnderlayBannerEnabled() return self.underlayBannerEnabled end
function button:SetSelected(value) self.selected=value end
function button:ClearSelected() self:SetSelected(nil) end
function button:IsSelected() return self.selected end
function button:IsSuperTracked() return self:IsSelected() end
function button:ChangeSelected(value)
    if self:IsSelected()~=value then self:SetSelected(value); self:UpdateButtonStyle() end
end
function button:OnSuperTrackingChanged(tracker)
    local t=self:GetButtonType()
    if t==kind.Quest then self:ChangeSelected(self:GetQuestID()==QuestSuperTracking_GetSuperTrackedQuestID(tracker))
    elseif t==kind.Content then
        local category,id=QuestSuperTracking_GetSuperTrackedContent(tracker)
        local current,tracked=self:GetTrackable()
        self:ChangeSelected(category==current and id==tracked)
    elseif t==kind.AreaPOI then
        local category,id=QuestSuperTracking_GetSuperTrackedMapPin(tracker)
        self:ChangeSelected(category==Enum.SuperTrackingMapPinType.AreaPOI and id==self:GetAreaPOIID())
    elseif t==kind.Vignette then self:ChangeSelected(QuestSuperTracking_GetSuperTrackedVignette(tracker)==self:GetVignette()) end
end
function button:UpdateSelected() self:OnSuperTrackingChanged() end
function button:Reset()
    self.pingWorldMap,self.pinScale,self.index,self.questID,self.mapPinInfo=nil,nil,nil,nil,nil
    self.areaPOIID,self.trackableType,self.trackableID,self.style,self.type,self.selected=nil,nil,nil,nil,nil,nil
end
function button:SetMapPinInfoFromQuestID()
    local theme=C_QuestLog.GetQuestDetailsTheme(self:GetQuestID())
    self:SetMapPinInfo(theme and theme.mapPinInfo or nil)
end
function button:SetMapPinInfo(info) self.mapPinInfo=info end
function button:GetMapPinInfo() return self.mapPinInfo end
function button:GetMapPinInfo_OuterGlow()
    local info=self:GetMapPinInfo()
    if info then return info.outerGlow end
    return "UI-QuestPoi-OuterGlow"
end
function button:GetMapPinInfoButtonField(key)
    local pin=self:GetMapPinInfo()
    if pin then
        if self:IsSelected() then return pin.buttonSelected[key] end
        return pin.button[key]
    end
end
function button:GetMapPinInfo_Display() return self:GetMapPinInfoButtonField("icon") end
function button:GetMapPinInfo_Normal() return self:GetMapPinInfoButtonField("normal") end
function button:GetMapPinInfo_Pressed() return self:GetMapPinInfoButtonField("pressed") end
function button:GetMapPinInfo_Highlight() return self:GetMapPinInfoButtonField("highlight") end
function button:GetInProgressDisplay()
    return self:GetMapPinInfo_Display() or (self:IsSelected() and "Quest-In-Progress-Icon-Brown" or "Quest-In-Progress-Icon-yellow")
end
function button:CheckUpdateFromMapPinInfo()
    if not self:GetMapPinInfo() then return false end
    atlas(self.Glow,self:GetMapPinInfo_OuterGlow())
    atlas(self.NormalTexture,self:GetMapPinInfo_Normal())
    atlas(self.PushedTexture,self:GetMapPinInfo_Pressed())
    atlas(self.HighlightTexture,self:GetMapPinInfo_Highlight())
    return true
end
function button:CalculateButtonAlpha() return self:GetStyle()==style.QuestDisabled and 0 or 1 end
function button:UpdateButtonAlpha()
    local alpha=self:CalculateButtonAlpha()
    self.NormalTexture:SetAlpha(alpha)
    self.PushedTexture:SetAlpha(alpha)
end
function button:UpdateInProgress() self.Display:UpdateInProgress() end

-- Extra textures are created once, then shown or hidden on reuse.
local function extra(parent,key,name,useSize,layer,sublevel)
    local t=parent[key]
    if name and not t then
        t=parent:CreateTexture(nil,layer,nil,sublevel)
        if layer=="BACKGROUND" then
            t:SetSize(34,34)
            t:SetPoint("TOP",parent,"TOP",0,5)
            if sublevel==-3 then t:SetBlendMode("ADD"); t:SetAlpha(.3) end
        elseif layer=="ARTWORK" then
            if key=="SubTypeIcon" then t:SetSize(32,32) end
            t:SetPoint("CENTER",parent,"CENTER",0,0)
        else t:SetPoint("CENTER") end
        t:SetAtlas(name,useSize)
        parent[key]=t
    end
    if t then t:SetShown(name~=nil) end
end
function button:UpdateUnderlay()
    local tag,pin=self:GetQuestTagInfo(),self:GetMapPinInfo()
    local name=tag and tag.isElite and "worldquest-questmarker-dragon" or pin and pin.underlay
    extra(self,"UnderlayAtlas",name,TextureKitConstants.UseAtlasSize,"BORDER")
    self:SetUnderlayBannerEnabled(tag and tag.worldQuestType==Enum.QuestTagType.Capstone)
    local banner=self:IsUnderlayBannerEnabled() and "worldquest-Capstone-Banner" or nil
    extra(self,"UnderlayBannerAtlas",banner,TextureKitConstants.IgnoreAtlasSize,"BACKGROUND",-4)
    extra(self,"UnderlayBannerAtlasHighlight",banner,TextureKitConstants.IgnoreAtlasSize,"BACKGROUND",-3)
end
function button:UpdateSubTypeIcon()
    local info=self:GetAreaPOIInfo()
    local icon=info and info.isCurrentEvent and "UI-EventPoi-Horn-small-corner" or nil
    extra(self.Display,"SubTypeIcon",icon,TextureKitConstants.IgnoreAtlasSize,"ARTWORK",2)
end
function button:UpdateLockIcon()
    local info=self:GetAreaPOIInfo()
    local icon=info and info.isLocked and "ui-eventpoi-lock" or nil
    extra(self.Display,"LockIcon",icon,TextureKitConstants.UseAtlasSize,"ARTWORK",2)
end
local function marker(self,prefix)
    local suffix=self:IsSelected() and "-SuperTracked" or ""
    atlas(self.Glow,prefix.."-OuterGlow")
    atlas(self.NormalTexture,prefix.."-QuestNumber"..suffix)
    atlas(self.PushedTexture,prefix.."-QuestNumber-Pressed"..suffix)
    atlas(self.HighlightTexture,prefix.."-InnerGlow")
end
local function questStyle(self,s)
    local class,types=self:GetQuestClassification(),Enum.QuestClassification
    local variant
    if class==types.Legendary then variant="Legendary"
    elseif class==types.Campaign or class==types.Calling then variant="Campaign"
    elseif class==types.Recurring then variant="Recurring"
    elseif class==types.Important then variant="Important"
    elseif class==types.Meta then variant="Wrapper" end
    local prefix="UI-QuestPoi"..(variant or "")
    if s==style.QuestInProgress then
        if class==types.Meta then self.Display:SetOffset(0,0) end
        marker(self,prefix)
        return
    end
    if not class or class==types.Normal or class==types.Questline then
        self.Display:SetAtlas(nil,nil,"UI-QuestIcon-TurnIn-Normal")
    else
        if variant then
            local turnIn=class==types.Calling and "UI-DailyQuestPoiCampaign" or prefix
            self.Display:SetAtlas(nil,nil,turnIn.."-QuestBangTurnIn")
        elseif class~=types.WorldQuest then prefix="UI-QuestPoiCampaign" end
        self.Display:SetOffset(0,0)
    end
    marker(self,prefix)
    self:UpdateButtonAlpha()
    self:ClearQuestTagInfo()
    if s==style.Waypoint then self.Display:SetAtlas(13,17,"poi-traveldirections-arrow")
    elseif s==style.QuestDisabled then self.Display:SetAtlas(24,29,"QuestSharing-QuestLog-Padlock")
    elseif s==style.QuestThreat then
        self.Display:SetAtlas(18,18,QuestUtil.GetThreatPOIIcon(self:GetQuestID()))
        self.Display:SetOffset(0,0)
    elseif s==style.WorldQuest then
        local id=self:GetQuestID()
        local info=C_QuestLog.GetQuestTagInfo(id)
        self:SetQuestTagInfo(info)
        if info then
            local icon,width,height=QuestUtil.GetWorldQuestAtlasInfo(id,info,false)
            self.Display:SetAtlas(width,height,icon)
            if info.isElite then atlas(self.Glow,"worldquest-questmarker-dragon-glow") end
        end
    end
end
local function normalStyle(self,s)
    self.Display:SetOffset(0,0)
    if s==style.ContentTracking then
        self.Display:SetAtlas(nil,nil,nil)
        local icon=self:IsSelected() and "waypoint-mappin-minimap-tracked" or "waypoint-mappin-minimap-untracked"
        for _,t in ipairs({self.Glow,self.NormalTexture,self.PushedTexture,self.HighlightTexture}) do atlas(t,icon,32,32) end
    elseif s==style.BonusObjective or s==style.AreaPOI then
        if s==style.AreaPOI then
            local info=self:GetAreaPOIInfo()
            local icon=info.isCurrentEvent and info.atlasName or "UI-EventPoi-Horn-big"
            if icon=="minimap-genericevent-hornicon" then icon="UI-EventPoi-Horn-big" end
            self.Display:SetAtlas(nil,nil,icon,.72)
        else self.Display:SetAtlas(nil,nil,"Bonus-Objective-Star") end
        local suffix=self:IsSelected() and "-supertracked" or ""
        atlas(self.Glow,"UI-QuestPoi-OuterGlow")
        atlas(self.NormalTexture,"worldquest-questmarker-epic"..suffix)
        atlas(self.PushedTexture,"worldquest-questmarker-epic-down"..suffix)
        atlas(self.HighlightTexture,"UI-QuestPoi-InnerGlow")
    elseif s==style.Vignette then
        self.Display:SetAtlas(nil,nil,self:GetMapPinInfo_Display())
        self:CheckUpdateFromMapPinInfo()
    else questStyle(self,s) end
end
function button:UpdateButtonStyle()
    local s=self:GetStyle()
    if s==style.QuestInProgress then
        if not self:CheckUpdateFromMapPinInfo() then questStyle(self,s) end
        self:UpdateButtonAlpha()
        self:ClearQuestTagInfo()
        self:UpdateInProgress()
        self:UpdateUnderlay()
    else
        normalStyle(self,s)
        self:UpdateUnderlay()
        self:UpdateSubTypeIcon()
        self:UpdateLockIcon()
    end
    if self.shouldShowGlow then self.Glow:SetShown(self:IsSelected()) end
end
bind("POIButtonMixin",button)
bind("VignettePinPOIButtonMixin",button)
st.clientHooks=st.clientHooks or {}
st.clientHooks["POIButtonMixin.UpdateFogOfWar"]=true
st.clientHooks["VignettePinPOIButtonMixin.UpdateFogOfWar"]=true

-- Blizzard_SharedMapDataProviders/VignetteDataProvider.lua.
local vignette={}
function vignette:DisableInheritedMotionScriptsWarning() return true end
function vignette:IsSuperTrackingExternallyHandled() return true end
function vignette:ApplyTextures()
    self:SetStyle(style.Vignette)
    self:UpdateButtonStyle()
    self:UpdateSelected()
end
function vignette:GetPinHighlightTexture() return self:GetNormalTexture() end
bind("VignettePinPOIButtonMixin",vignette)

local owner={}
function owner:Init(create,managed)
    self.buttonPool=CreateFramePool("Button",self,"POIButtonTemplate",function(pool,frame)
        Pool_HideAndClearAnchors(pool,frame)
        frame:Reset()
    end)
    self.poiOnCreateFunc,self.useHighlightManager=create,managed
end
function owner:ResetUsage() self.buttonPool:ReleaseAll(); self.poiSelectedButton=nil end
function owner:HideAllButtons() self.buttonPool:ReleaseAll() end
function owner:FindButtonByQuestID(id)
    for b in self.buttonPool:EnumerateActive() do if b:GetQuestID()==id then return b end end
    return nil
end
function owner:FindButtonByTrackable(t,id)
    for b in self.buttonPool:EnumerateActive() do
        local category,tracked=b:GetTrackable()
        if category==t and tracked==id then return b end
    end
    return nil
end
function owner:ClearSelection()
    local b=self.poiSelectedButton
    if b then
        self.poiSelectedButton=nil
        b:SetSelected(false)
        b:UpdateButtonStyle()
    end
end
function owner:SelectButton(b)
    self:ClearSelection()
    self.poiSelectedButton=b
    b:SetSelected(true)
    b:UpdateButtonStyle()
end
function owner:SelectButtonByQuestID(id)
    local b=id and self:FindButtonByQuestID(id)
    if b then self:SelectButton(b) else self:ClearSelection() end
end
function owner:SelectButtonByTrackable(t,id)
    local b=t and self:FindButtonByTrackable(t,id)
    if b then self:SelectButton(b) else self:ClearSelection() end
end
function owner:SelectSuperTrackedButton()
    local quest=C_SuperTrack.GetSuperTrackedQuestID()
    local t,id=C_SuperTrack.GetSuperTrackedContent()
    if quest then self:SelectButtonByQuestID(quest)
    elseif t and id then self:SelectButtonByTrackable(t,id)
    else self:ClearSelection() end
end
function owner:CallOnCreateFunction(b)
    if self.poiOnCreateFunc then self.poiOnCreateFunc(b) end
end
function owner:GetButtonForStyleInternal(s)
    local b,new=self.buttonPool:Acquire()
    b:SetStyle(s)
    if new then self:CallOnCreateFunction(b) end
    return b
end
function owner:PostInitButtonInternal(b)
    b:UpdateSelected()
    b:Show()
    return b
end
function owner:GetButtonForQuestInternal(id,s)
    local b=self:GetButtonForStyleInternal(s)
    b:SetEnabled(s~=style.QuestDisabled)
    b:SetQuestID(id)
    b:EvaluateManagedHighlight()
    return b
end
function owner:GetButtonForQuest(id,s)
    if not GetCVarBool("questPOI") or C_QuestLog.IsQuestCalling(id) then return nil end
    return self:PostInitButtonInternal(self:GetButtonForQuestInternal(id,s))
end
function owner:GetButtonForTrackable(t,id)
    local b=self:GetButtonForStyleInternal(style.ContentTracking)
    b:SetTrackable(t,id)
    return self:PostInitButtonInternal(b)
end
function owner:GetButtonForAreaPOI(id)
    local b=self:GetButtonForStyleInternal(style.AreaPOI)
    b:SetAreaPOIID(id)
    return self:PostInitButtonInternal(b)
end
bind("POIButtonOwnerMixin",owner)
