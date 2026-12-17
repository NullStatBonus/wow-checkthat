-- Level 9. WorldMap/WM_WorldQuestDataProvider.lua and Mainline/WorldMapFrame.lua.
local st,installed,era=...
local function bind(name,methods,replace)
    local dest=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and dest[key]==st.generated[path] or replace and replace[key] and st.installedFrom[path]=="blizzard-ui" then
            installed[#installed+1]=path
            dest[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_worldpins.lua"
        end
    end
end
local pin={}
if era then
    function pin:OnLoad()
        WorldQuestPinMixin.OnLoad(self)
        self:SetScalingLimits(1,0.425,0.425)
    end
    function pin:RefreshVisuals()
        WorldQuestPinMixin.RefreshVisuals(self)
        -- The Era census lacks the two legacy watch predicates.
        local watched=IsWorldQuestHardWatched and IsWorldQuestHardWatched(self.questID)
            or IsWorldQuestWatched and IsWorldQuestWatched(self.questID) and GetSuperTrackedQuestID()==self.questID
        self.TrackedCheck:SetShown(watched)
    end
else
    bind(nil,{WorldMap_IsWorldQuestEffectivelyTracked=function(id)
        local watch=C_QuestLog.GetQuestWatchType(id)
        return watch==Enum.QuestWatchType.Manual or watch==Enum.QuestWatchType.Automatic and C_SuperTrack.GetSuperTrackedQuestID()==id
    end})
    function pin:RefreshVisuals()
        WorldQuestPinMixin.RefreshVisuals(self)
        self.TrackedCheck:SetShown(WorldMap_IsWorldQuestEffectivelyTracked(self.questID))
    end
end
-- The configured source closes over a different WorldQuestPinMixin.
bind("WorldMap_WorldQuestPinMixin",pin,{RefreshVisuals=true})
if era then return end

-- Blizzard_FrameXMLUtil/Mainline/QuestUtils.lua.
local q,kind,tag={},Enum.QuestClassification,Enum.QuestTagType
local classifications={}
for name,atlas in pairs({Campaign="CampaignAvailableQuestIcon",Calling="CampaignAvailableDailyQuestIcon",
    Important="importantavailablequesticon",Legendary="legendaryavailablequesticon",Meta="Wrapperavailablequesticon",
    Recurring="Recurringavailablequesticon",Questline="questlog-storylineicon"}) do
    if kind[name] then
        classifications[kind[name]]={atlas=atlas,text=_G["QUEST_CLASSIFICATION_"..name:upper()],size=name=="Questline" and 20 or 16}
    end
end
local formatter={}
function formatter:GetDesiredUnitCount(seconds) return seconds>SECONDS_PER_DAY and 2 or 1 end
function formatter:GetMinInterval() return SecondsFormatter.Interval.Minutes end
-- QuestUtils.lua initializes these before the generated inheritance pass.
for _,name in ipairs({"QuestTimeRemainingFormatter","WorldQuestsSecondsFormatter"}) do
    local t=_G[name]
    if t and st.generated[name..".Format"] and t.Format==st.generated[name..".Format"] then
        local short=name=="QuestTimeRemainingFormatter"
        t.approximationSeconds=SECONDS_PER_MIN
        t.defaultAbbreviation=short and SecondsFormatter.Abbreviation.OneLetter or SecondsFormatter.Abbreviation.None
        t.stripIntervalWhitespace=short
        formatter.Format=SecondsFormatterMixin.Format
    else formatter.Format=nil end
    bind(name,formatter)
end
function q.GetQuestClassificationInfo(class) return classifications[class] end
function q.GetQuestClassificationDetails(id,plain)
    local class=C_QuestInfoSystem.GetQuestClassification(id)
    local info=QuestUtil.GetQuestClassificationInfo(class)
    if not info then return nil,nil,nil,nil end
    local text=info.text
    if not plain and class==kind.Questline then
        local line=C_QuestLine.GetQuestLineInfo(id,nil,true)
        if line then text=QUEST_CLASSIFICATION_QUESTLINE_WITH_NAME:format(line.questLineName) end
    elseif not plain and class==kind.Recurring then
        local seconds=C_TaskQuest.GetQuestTimeLeftSeconds(id)
        if seconds then text=QUEST_CLASSIFICATION_RECURRING_WITH_TIME:format(QuestTimeRemainingFormatter:Format(seconds)) end
    end
    return class,text,info.atlas,info.size
end
function q.GetQuestClassificationString(id)
    local class,text,atlas,size=QuestUtil.GetQuestClassificationDetails(id)
    if class then return CreateAtlasMarkup(atlas,size,size).." "..text end
    return nil
end
local separator="    "
function q.GetAccountQuestText(id)
    if not C_QuestLog.IsAccountQuest(id) then return nil end
    local text=CreateAtlasMarkup("questlog-questtypeicon-account",18,18).." "..ACCOUNT_QUEST_LABEL
    local faction=GetQuestFactionGroup(id)
    if faction then
        local horde=faction==LE_QUEST_FACTION_HORDE
        local icon=horde and "questlog-questtypeicon-horde" or "questlog-questtypeicon-alliance"
        text=text..separator..CreateAtlasMarkup(icon,18,18).." "..(horde and FACTION_HORDE or FACTION_ALLIANCE)
    end
    return text
end
local function legend(...)
    local list={}
    for i=1,select("#",...) do
        local text=select(i,...)
        if text then list[#list+1]=text end
    end
    if #list>0 then return list end
end
function q.GetQuestLegendStrings(id)
    return legend(QuestUtil.GetQuestClassificationString(id),QuestUtils_GetQuestTypeIconMarkupString(id),QuestUtil.GetAccountQuestText(id))
end
function q.SetQuestLegendToFontString(id,label)
    local lines=QuestUtil.GetQuestLegendStrings(id)
    if not lines or #lines==0 then return false end
    label:SetText(table.concat(lines,separator))
    if label:GetNumLines()>1 then label:SetText(table.concat(lines,"|n")) end
    return true
end
function q.SetQuestLegendToTooltip(id,tip)
    local class,quest,account=QuestUtil.GetQuestClassificationString(id),QuestUtils_GetQuestTypeIconMarkupString(id),QuestUtil.GetAccountQuestText(id)
    if not class and not quest and not account then return false end
    if class and C_QuestInfoSystem.GetQuestClassification(id)==kind.Questline then
        GameTooltip_AddNormalLine(tip,class)
        class=nil
    end
    local line=legend(class,quest)
    GameTooltip_AddNormalLine(tip,line and table.concat(line,separator))
    if account then GameTooltip_AddNormalLine(tip,account) end
    return true
end
function q.IsQuestActiveButNotComplete(id)
    return not C_QuestLog.IsQuestFlaggedCompleted(id) and not C_QuestLog.ReadyForTurnIn(id) and C_QuestLog.GetLogIndexForQuestID(id)~=nil
end
function q.IsQuestTrackableTask(id) return C_QuestLog.IsQuestTask(id) and not C_QuestLog.IsQuestBounty(id) end
function q.QuestShowsItemByIndex(index,complete)
    if not index then return false end
    local _,item,_,show=GetQuestLogSpecialItemInfo(index)
    return item and (not complete or show)
end
local groupCache={}
function q.CanCreateQuestGroup(id)
    if groupCache[id]==nil then groupCache[id]=C_LFGList.CanCreateQuestGroup(id) end
    return groupCache[id]
end
function q.ShareQuest(id)
    local index=C_QuestLog.GetLogIndexForQuestID(id)
    QuestLogPushQuest(index)
end
function q.IsShowingQuestDetails(id) return QuestLogPopupDetailFrame:IsShowingQuest(id) end
function q.OpenQuestDetails(id) QuestLogPopupDetailFrame:ShowQuest(id) end
function q.GetThreatPOIIcon(id)
    local theme=C_QuestLog.GetQuestDetailsTheme(id)
    return theme and theme.poiIcon or "worldquest-icon-nzoth"
end
local icons={}
for name,asset in pairs({Capstone="worldquest-Capstone",PvP="worldquest-icon-pvp-ffa",PetBattle="worldquest-icon-petbattle",
    Dungeon="worldquest-icon-dungeon",Raid="worldquest-icon-raid",Invasion="worldquest-icon-burninglegion",Islands="poi-islands-table",
    DragonRiderRacing="worldquest-icon-race",Prey="worldquest-prey-crystal",WorldBoss="worldquest-icon-boss"}) do
    if tag[name] then icons[tag[name]]=asset end
end
local function getAtlas(id,info)
    local t=info.worldQuestType
    if icons[t] then return icons[t] end
    if t==tag.Profession and WORLD_QUEST_ICONS_BY_PROFESSION[info.tradeskillLineID] then return WORLD_QUEST_ICONS_BY_PROFESSION[info.tradeskillLineID] end
    if t==tag.FactionAssault then return UnitFactionGroup("player")=="Alliance" and "worldquest-icon-alliance" or "worldquest-icon-horde" end
    if t==tag.Threat then return QuestUtil.GetThreatPOIIcon(id) end
    if t==tag.Normal and info.isElite and info.quality==Enum.WorldQuestQuality.Epic then return "worldquest-icon-boss" end
    local theme=id and C_QuestLog.GetQuestDetailsTheme(id)
    if theme then return theme.poiIcon end
    return "Worldquest-icon"
end
function q.GetWorldQuestAtlasInfo(id,tagInfo)
    local atlas=getAtlas(id,tagInfo)
    local data=atlas and C_Texture.GetAtlasInfo(atlas)
    if data then return atlas,data.width,data.height end
    return "Worldquest-icon",32,32
end
local function center(tex,size)
    tex:SetTexCoord(0,1,0,1)
    tex:ClearAllPoints()
    tex:SetPoint("CENTER",tex:GetParent())
    tex:SetSize(size,size)
end
function q.SetupWorldQuestButton(b,info,progress,selected,criteria,target,tracked)
    local quality=Enum.WorldQuestQuality
    b.Glow:SetShown(selected)
    if info.quality==quality.Common then
        b:SetSize(20,20)
        local asset="Interface/WorldMap/UI-QuestPoi-NumberIcons"
        b:SetNormalTexture(asset)
        b:SetPushedTexture(asset)
        b:SetHighlightTexture(asset)
        local n,p,h=b:GetNormalTexture(),b:GetPushedTexture(),b:GetHighlightTexture()
        center(n,32); center(p,32); center(h,32)
        local x=selected and 0.5 or 0.875
        n:SetTexCoord(x,x+0.125,0.375,0.5)
        p:SetTexCoord(x-0.125,x,0.375,0.5)
        h:SetTexCoord(0.625,0.75,0.875,1)
    elseif info.quality==quality.Rare or info.quality==quality.Epic then
        local name="worldquest-questmarker-"..(info.quality==quality.Rare and "rare" or "epic")
        b:SetSize(20,20)
        b:SetNormalAtlas(name)
        b:SetPushedAtlas(name.."-down")
        b:SetHighlightAtlas(name)
        center(b:GetNormalTexture(),18); center(b:GetPushedTexture(),18); center(b:GetHighlightTexture(),18)
        if b.SelectedGlow then b.SelectedGlow:SetAtlas(name.."-down"); center(b.SelectedGlow,18) end
    end
    if b.SelectedGlow then b.SelectedGlow:SetShown(info.quality~=quality.Common and selected) end
    if info.isElite then b.Underlay:SetAtlas("worldquest-questmarker-dragon") end
    b.Underlay:SetShown(info.isElite)
    -- Retain the legacy caller's argument order even though newer callers pass a tag table.
    local atlas,w,h=QuestUtil.GetWorldQuestAtlasInfo(info.worldQuestType,progress,info.tradeskillLineID)
    b.Texture:SetAtlas(atlas)
    b.Texture:SetSize(w,h)
    if b.TimeLowFrame then b.TimeLowFrame:Hide() end
    if b.CriteriaMatchRing then b.CriteriaMatchRing:SetShown(criteria) end
    if b.TrackedCheck then b.TrackedCheck:SetShown(tracked) end
    if b.SpellTargetGlow then b.SpellTargetGlow:SetShown(target) end
end
bind("QuestUtil",q)

-- Blizzard_UIPanels_Game/Mainline/QuestMapFrame.lua.
local popup={}
function popup:IsShowingQuest(id) return self:IsShown() and self.questID==id or false end
function popup:Update(reset)
    QuestInfo_Display(QUEST_TEMPLATE_LOG,self.ScrollFrame.ScrollChild)
    if reset then self.ScrollFrame.ScrollBar:ScrollToBegin() end
end
function popup:ShowQuest(id)
    if self:IsShowingQuest(id) then HideUIPanel(self); return end
    self.questID=id
    C_QuestLog.SetSelectedQuest(id)
    StaticPopup_Hide("ABANDON_QUEST")
    StaticPopup_Hide("ABANDON_QUEST_WITH_ITEMS")
    C_QuestLog.SetAbandonQuest()
    QuestMapFrame_UpdateQuestDetailsButtons()
    self:Update(true)
    ShowUIPanel(self)
    PlaySound(SOUNDKIT.IG_QUEST_LOG_OPEN)
    self.Bg:SetAtlas(QuestTextContrast.GetDefaultBackgroundAtlas())
    local portrait,text,name,mount,scene=C_QuestLog.GetQuestLogPortraitGiver()
    if portrait and portrait~=0 and QuestLogShouldShowPortrait() then
        QuestFrame_ShowQuestPortrait(self,portrait,mount,scene,text,name,1,-42,true)
    else QuestFrame_HideQuestPortrait() end
end
bind("QuestLogPopupDetailMixin",popup)
if QuestLogPopupDetailFrame and QuestLogPopupDetailMixin then
    for key in pairs(popup) do QuestLogPopupDetailFrame[key]=QuestLogPopupDetailMixin[key] end
    QuestLogPopupDetailFrame:Hide()
end

-- Blizzard_QuestNavigation/SuperTrackedFrame.lua. PingNavFrame is disabled upstream.
local nav,ns,track,pinType={},Enum.NavigationState,Enum.SuperTrackingType,Enum.SuperTrackingMapPinType
local alpha={[ns.Invalid]=0,[ns.Occluded]=0.6,[ns.InRange]=1,[ns.Disabled]=0}
function nav:OnLoad()
    self.mouseToNavVec,self.indicatorVec,self.circularVec=CreateVector2D(0,0),CreateVector2D(0,0),CreateVector2D(0,0)
    for _,name in ipairs({"NAVIGATION_FRAME_CREATED","NAVIGATION_FRAME_DESTROYED","NAVIGATION_DESTINATION_REACHED","SUPER_TRACKING_CHANGED"}) do
        self:RegisterEvent(name)
    end
end
function nav:OnEvent(event,isWaypoint)
    if event=="NAVIGATION_FRAME_CREATED" then self:InitializeNavigationFrame()
    elseif event=="NAVIGATION_FRAME_DESTROYED" then self:ShutdownNavigationFrame()
    elseif event=="SUPER_TRACKING_CHANGED" then self:UpdateIcon(); self:ForceTransparentUntil(GetTime()+0.2)
    elseif event=="NAVIGATION_DESTINATION_REACHED" then self:OnDestinationReached(isWaypoint) end
end
function nav:OnUpdate(dt)
    self:CheckInitializeNavigationFrame(false)
    if self.navFrame then
        self:UpdateClampedState()
        self:UpdatePosition()
        self:UpdateArrow()
        self:UpdateDistanceText()
        self:UpdateAlpha()
    end
    self.timeSinceLastPartyMemberUpdate=(self.timeSinceLastPartyMemberUpdate or 0)+dt
    if self.timeSinceLastPartyMemberUpdate>1 then
        self.timeSinceLastPartyMemberUpdate=0
        if C_SuperTrack.GetHighestPrioritySuperTrackingType()==track.PartyMember then self:UpdateIcon() end
    end
end
function nav:UpdateClampedState()
    local clamped=C_Navigation.WasClampedToScreen()
    self.clampedChanged,self.isClamped=clamped~=self.isClamped,clamped
    if self.clampedChanged then self:PingNavFrame() end
end
function nav:GetTargetAlphaBaseValue()
    local value=alpha[C_Navigation.GetTargetState()]
    if value and value>0 and self.isClamped then return 1 end
    return value
end
function nav:GetTargetAlpha()
    if not C_Navigation.HasValidScreenPosition() or self.transparentUntil and self.transparentUntil>GetTime() then return 0 end
    self.transparentUntil=nil
    local fade=1
    if self:IsMouseOver() then
        local x,y=GetCursorPosition()
        local scale=UIParent:GetEffectiveScale()
        local cx,cy=self:GetCenter()
        self.mouseToNavVec:SetXY(x/scale-cx,y/scale-cy)
        fade=ClampedPercentageBetween(self.mouseToNavVec:GetLengthSquared(),0,self.navFrameRadiusSq*2)
    end
    return FrameDeltaLerp(self:GetAlpha(),self:GetTargetAlphaBaseValue()*fade,0.1)
end
function nav:SetTargetAlphaForState(state,value) alpha[state]=value end
function nav:UpdateAlpha() self:SetAlpha(self:GetTargetAlpha()) end
function nav:ForceTransparentUntil(time) self:SetAlpha(0); self.transparentUntil=time end
local function screen()
    local x,y=WorldFrame:GetCenter()
    local scale=UIParent:GetEffectiveScale() or 1
    return x/scale,y/scale
end
function nav:UpdateArrow()
    if self.isClamped then
        local cx,cy=screen()
        local x,y=self:GetCenter()
        x,y=x-cx,y-cy
        self.indicatorVec:SetXY(x,y)
        self.Arrow:SetRotation(-Vector2D_CalculateAngleBetween(x,y,0,1))
        local dx,dy=Vector2D_Normalize(x,y)
        self.Arrow:SetPoint("CENTER",self,"CENTER",dx*self.navFrameRadius,dy*self.navFrameRadius)
    end
    self.Arrow:SetShown(self.isClamped)
end
function nav:ClampElliptical()
    local cx,cy=screen()
    local x,y=self.navFrame:GetCenter()
    x,y=x-cx,y-cy
    local denominator=math.sqrt(self.majorAxisSquared*y*y+self.minorAxisSquared*x*x)
    if denominator~=0 then
        local scale=self.axesMultiplied/denominator
        self:SetPoint("CENTER",WorldFrame,"CENTER",x*scale,y*scale)
    end
end
function nav:UpdatePosition()
    if not self.isClamped and not self.clampedChanged then return end
    self:ClearAllPoints()
    if self.isClamped then self:ClampElliptical() else self:SetPoint("CENTER",self.navFrame,"CENTER") end
end
function nav:UpdateDistanceText()
    local distance
    if not self.isClamped then
        distance=C_Navigation.GetDistance()
        if distance then
            distance=Round(distance)
            if self.distance~=distance then
                self.DistanceText:SetText(IN_GAME_NAVIGATION_RANGE:format(distance<1000 and tostring(distance) or AbbreviateNumbers(distance)))
            end
        end
        self.distance=distance
    end
    self.DistanceText:SetShown(distance and not self.isClamped)
end
function nav:UpdateIconSize()
    self.navFrameRadius=math.max(self.Icon:GetSize())
    self.navFrameRadiusSq=self.navFrameRadius*self.navFrameRadius
end
function nav:UpdateIcon()
    local t=C_SuperTrack.GetHighestPrioritySuperTrackingType() or track.Quest
    local party=t==track.PartyMember
    local token=party and C_Navigation.GetNearestPartyMemberToken()
    if token then
        SetPortraitTexture(self.Icon,token)
        self.Icon:SetSize(40,40)
    else
        local atlas="Navigation-Tracked-Icon"
        if t==track.UserWaypoint or t==track.Content then atlas="Waypoint-MapPin-Tracked"
        elseif t==track.Corpse then atlas="Navigation-Tombstone-Icon" end
        self.Icon:SetAtlas(atlas,true)
    end
    self.IconBorder:SetShown(party)
    if party then self.IconBorder:SetAtlas("plunderstorm-waypoint-ring",TextureKitConstants.IgnoreAtlasSize) end
    self:UpdateIconSize()
end
local clearPin={[pinType.AreaPOI]=true,[pinType.TaxiNode]=true,[pinType.DigSite]=true}
function nav:ShouldClearSuperTrackWhenDestinationReached(waypoint)
    if waypoint then return false end
    local t=C_SuperTrack.GetHighestPrioritySuperTrackingType()
    if t==track.UserWaypoint or t==track.Vignette then return true end
    if t==track.PartyMember then return false end
    if t==track.MapPin then
        local k=C_SuperTrack.GetSuperTrackedMapPin()
        if k then return clearPin[k] end
        return false
    end
end
function nav:OnDestinationReached(waypoint)
    if self:ShouldClearSuperTrackWhenDestinationReached(waypoint) then
        UIErrorsFrame:AddExternalWarningMessage(NAVIGATION_DESTINATION_REACHED_MESSAGE)
        C_SuperTrack.ClearAllSuperTracked()
    end
end
function nav:InitializeNavigationFrame()
    assert(self.navFrame==nil)
    self.navFrame=C_Navigation.GetFrame()
    self:SetShown(self.navFrame~=nil)
    if self.navFrame then
        self:SetPoint("CENTER",self.navFrame)
        self:UpdateIcon()
        self:SetEllipticalRadii(500,200)
    end
end
function nav:SetEllipticalRadii(major,minor)
    self.majorAxis,self.minorAxis=major,minor
    self.majorAxisSquared,self.minorAxisSquared,self.axesMultiplied=major*major,minor*minor,major*minor
end
function nav:CheckInitializeNavigationFrame() if not self.navFrame then self:InitializeNavigationFrame() end end
function nav:ShutdownNavigationFrame() self:ClearAllPoints(); self.navFrame=nil end
bind("SuperTrackedFrameMixin",nav)
