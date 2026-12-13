-- Forever only. Era's census omits the damage meter despite its checkout.
local st,installed,era=...
if era then return end
local g=_G
local function hook() end
local function bind(name,methods)
    local t=g[name]
    for k,fn in pairs(methods) do
        local path=name.."."..k
        if fn==hook then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        -- Source closures see a different Item and their private line pool is uninitialized.
        local liveItem=name=="LootHistoryElementMixin" and (k=="Init" or k=="SetTooltip" or k=="OnLeave")
        if st.generated[path] and t[k]==st.generated[path] or liveItem and st.installedFrom[path]=="blizzard-ui" then
            t[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_trackingrows.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_ContentTracking/ContentTrackingManager.lua and ContentTrackingElement.lua.
local util,registered={},{}
local enabled
function util.IsContentTrackingEnabled()
    if enabled~=nil then return enabled end
    return C_ContentTracking.GetCollectableSourceTrackingEnabled()
end
function util.RegisterTrackableElement(frame,kind,id)
    registered[kind]=registered[kind] or {}
    local ids=registered[kind]
    ids[id]=ids[id] or {}
    ids[id][frame]=true
end
function util.UnregisterTrackableElement(frame,kind,id)
    local ids=registered[kind]
    if not ids or not ids[id] then return end
    ids[id][frame]=nil
    if not next(ids[id]) then ids[id]=nil end
end
local function changed(_,kind,id)
    if kind==Enum.ContentTrackingType.Achievement then
        if AchievementFrameAchievements_UpdateTrackedAchievements then AchievementFrameAchievements_UpdateTrackedAchievements() end
    else AdventureObjectiveTracker:MarkDirty() end
    local frames=registered[kind] and registered[kind][id]
    if frames then for frame in pairs(frames) do frame:UpdateTrackingCheckmark() end end
end
local function toggled(_,on) enabled=on; AdventureObjectiveTracker:MarkDirty() end
EventRegistry:RegisterFrameEventAndCallback("CONTENT_TRACKING_UPDATE",changed,registered)
EventRegistry:RegisterFrameEventAndCallback("CONTENT_TRACKING_IS_ENABLED_UPDATE",toggled,registered)
function util.IsTrackingModifierDown() return IsShiftKeyDown() end
function util.ProcessChatLink()
    if IsModifiedClick("CHATLINK") and ChatFrameUtil.GetActiveWindow() then
        UIErrorsFrame:AddExternalErrorMessage(CONTENT_TRACKING_CHAT_LINK_ERROR_TEXT)
        return true
    end
    return false
end
local function encounter(id,collect)
    local results={}
    for _,kind in ipairs(C_ContentTracking.GetCollectableSourceTypes()) do
        for _,key in ipairs(C_ContentTracking.GetTrackedIDs(kind)) do
            local target,n=C_ContentTracking.GetCurrentTrackingTarget(kind,key)
            if target==Enum.ContentTrackingTargetType.JournalEncounter and n then
                local data=C_ContentTracking.GetEncounterTrackingInfo(n)
                if data and data.journalEncounterID==id then
                    if not collect then return true end
                    results[#results+1]={trackableID=key,trackableType=kind,targetType=target,targetID=n,difficultyID=data.difficultyID}
                end
            end
        end
    end
    return collect and results or false
end
function util.IsContentTrackedInEncounter(id) return encounter(id,false) end
function util.GetTrackingMapInfoByEncounterID(id) return encounter(id,true) end
function util.OpenMapToTrackable(kind,id)
    local _,n=C_ContentTracking.GetCurrentTrackingTarget(kind,id)
    local info=n and C_ContentTracking.GetEncounterTrackingInfo(n)
    if info and AdventureGuideUtil.IsInInstance(info.journalInstanceID) then
        if WorldMapFrame:IsShown() then WorldMapFrame:SetMapID(MapUtil.GetDisplayableMapForPlayer())
        else OpenWorldMap() end
    else
        local _,map=C_ContentTracking.GetBestMapForTrackable(kind,id)
        if map then OpenWorldMap(map) end
    end
end
function util.DisplayTrackingError(code)
    local e=Enum.ContentTrackingError
    if code==e.Untrackable then UIErrorsFrame:AddExternalErrorMessage(CONTENT_TRACKING_UNTRACKABLE_ERROR_TEXT)
    elseif code==e.MaxTracked then UIErrorsFrame:AddExternalErrorMessage(CONTENT_TRACKING_MAXTRACKED_ERROR_TEXT)
    elseif code==e.AlreadyTracked then UIErrorsFrame:AddExternalErrorMessage(CONTENT_TRACKING_ALREADYTRACKED_ERROR_TEXT) end
end
function util.MakeCombinedID(kind,id) return id*1000+kind end
function util.SplitCombinedID(v) return v%1000,math.floor(v/1000) end
bind("ContentTrackingUtil",util)
bind("ContentTrackingCheckmarkMixin",{
    OnEnter=function(s)
        GameTooltip:SetOwner(s,"ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip,CONTENT_TRACKING_CHECKMARK_TOOLTIP_TITLE)
        GameTooltip:Show()
    end,
    OnLeave=function() GameTooltip_Hide() end,
})
local track={}
function track:OnHide() self:ClearTrackables() end
function track:SetTrackable(kind,id) self:ClearTrackables(); self:AddTrackable(kind,id) end
function track:AddTrackable(kind,id)
    if not ContentTrackingUtil.IsContentTrackingEnabled() then return end
    self.trackables=self.trackables or {}
    table.insert(self.trackables,{trackableType=kind,id=id})
    ContentTrackingUtil.RegisterTrackableElement(self,kind,id)
end
function track:ClearTrackables()
    for _,r in ipairs(self.trackables or {}) do ContentTrackingUtil.UnregisterTrackableElement(self,r.trackableType,r.id) end
    self.trackables={}
end
function track:CheckTrackableClick(button,kind,id)
    if button~="LeftButton" or not ContentTrackingUtil.IsTrackingModifierDown() then return false end
    local err=C_ContentTracking.ToggleTracking(kind,id,Enum.ContentTrackingStopType.Manual)
    if err then ContentTrackingUtil.DisplayTrackingError(err) end
    local on=C_ContentTracking.IsTracking(kind,id)
    if on then
        PlaySound(SOUNDKIT.CONTENT_TRACKING_START_TRACKING)
        PlaySound(SOUNDKIT.CONTENT_TRACKING_OBJECTIVE_TRACKING_START)
    else PlaySound(SOUNDKIT.CONTENT_TRACKING_STOP_TRACKING) end
    if #self.trackables==1 then self:SetTrackingCheckmarkShown(on) else self:UpdateTrackingCheckmark() end
    return not err
end
local function any(records,predicate)
    for _,r in ipairs(records or {}) do if predicate(r.trackableType,r.id) then return true end end
    return false
end
function track:UpdateTrackingCheckmark()
    if self.trackables then self:SetTrackingCheckmarkShown(any(self.trackables,C_ContentTracking.IsTracking)) end
end
function track:HasTrackableSource() return any(self.trackables,C_ContentTracking.IsTrackable) end
function track:SetTrackingCheckmarkShown(show)
    if not self.ContentTrackingCheckmark then
        if not show then return end
        local mark=self:CreateTexture(nil,"OVERLAY","ContentTrackingCheckmarkTemplate")
        self.ContentTrackingCheckmark=mark
        mark:ClearAllPoints()
        mark:SetPoint(self.checkMarkAnchor,self,self.checkMarkAnchor,self.checkMarkAnchorX,self.checkMarkAnchorY)
    end
    self.ContentTrackingCheckmark:SetShown(show)
end
bind("ContentTrackingElementMixin",track)

-- Blizzard_FrameXML/Mainline/LootHistory.lua.
local loot,line,anim={},{},{}
local pool
local function rollIcon(state,pass)
    local r=Enum.EncounterLootDropRollState
    if state==r.NeedMainSpec or state==r.NeedOffSpec then return "need" end
    if state==r.Transmog then return "transmog" end
    if state==r.Greed then return "greed" end
    if pass and state==r.Pass then return "pass" end
end
local function player(roll) return RAID_CLASS_COLORS[roll.playerClass]:WrapTextInColorCode(roll.playerName) end
local function formatLine(s,icon,name,numbered,won)
    s.RollIcon:SetAtlas(icon and "lootroll-icon-"..icon,TextureKitConstants.IgnoreAtlasSize)
    s.PlayerName:ClearAllPoints()
    s.PlayerName:SetPoint("LEFT",s.RollIcon,"RIGHT",numbered and 33 or 5,0)
    s.PlayerName:SetText(name)
    if won then
        s.Check:ClearAllPoints()
        s.Check:SetPoint("LEFT",s.PlayerName,"RIGHT",2,0)
    end
    s.Check:SetShown(won)
    s:Layout()
end
function line:Init(roll,numbered)
    self.RollText:SetShown(not not roll.roll)
    if roll.roll then self.RollText:SetText(roll.roll) end
    local name=player(roll)
    if roll.state==Enum.EncounterLootDropRollState.NeedOffSpec then name=LOOT_HISTORY_OFF_SPEC_FMT:format(name) end
    formatLine(self,rollIcon(roll.state,true),name,numbered,roll.isWinner)
end
function line:SetToAllPassed()
    self.RollText:Hide()
    formatLine(self,"pass",RED_FONT_COLOR:WrapTextInColorCode(LOOT_HISTORY_ALL_PASSED),false,true)
end
bind("LootHistoryRollTooltipLineMixin",line)
function loot:OnLoad()
    self.Item.IconBorder:SetSize(self.Item:GetWidth(),self.Item:GetHeight())
    SmartNavigation_MarkFrameFocusable(self)
end
function loot:OnShow() self:RegisterEvent("LOOT_HISTORY_UPDATE_DROP") end
function loot:OnHide() self:UnregisterEvent("LOOT_HISTORY_UPDATE_DROP") end
function loot:OnEvent(event,id,key)
    if event=="LOOT_HISTORY_UPDATE_DROP" and id==self.encounterID and key==self.lootListKey then
        self:Init(C_LootHistory.GetSortedInfoForDrop(id,key))
    end
end
function loot:SetDrop(id,key)
    self.encounterID,self.lootListKey=id,key
    self:Init(C_LootHistory.GetSortedInfoForDrop(id,key))
end
function loot:OnEnter()
    self:SetTooltip()
    if InputUtil.IsGamepadUIEnabled() then
        LootHistoryExtraTooltip:SetOwner(GameTooltip,"ANCHOR_RIGHT",12,0)
        LootHistoryExtraTooltip:SetHyperlink(self.dropInfo.itemHyperlink)
    end
end
function loot:OnLeave()
    GameTooltip:Hide()
    if pool then pool:ReleaseAll() end
    if InputUtil.IsGamepadUIEnabled() then LootHistoryExtraTooltip:Hide() end
end
function loot:SetTooltip()
    pool=pool or CreateFramePool("FRAME",nil,"LootHistoryRollTooltipLineTemplate")
    local drop=self.dropInfo
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT",-7,-6)
    local item=Item:CreateFromItemLink(drop.itemHyperlink)
    local color=ColorManager.GetColorDataForItemQuality(item:GetItemQuality())
    local name=item:GetItemName()
    GameTooltip_SetTitle(GameTooltip,color and color.color:WrapTextInColorCode(name) or name)
    if drop.allPassed then
        local row=pool:Acquire()
        row:SetToAllPassed()
        GameTooltip_InsertFrame(GameTooltip,row)
    else
        local top,numbered,shown=nil,false,false
        local waiting={}
        local none=Enum.EncounterLootDropRollState.NoRoll
        for _,r in ipairs(drop.rollInfos) do
            top=top or r.state
            if r.roll then numbered=true end
            local skip=drop.winner and not r.isWinner and r.roll and r.roll>drop.winner.roll
            if not skip and (r.state<=top and r.state<none or r.isSelf and r.state~=none) then
                local row=pool:Acquire()
                row:Init(r,numbered)
                GameTooltip_InsertFrame(GameTooltip,row)
                shown=true
            end
            if r.state==none then waiting[#waiting+1]=player(r) end
        end
        if #waiting>0 and not drop.winner then
            if shown then GameTooltip_AddBlankLineToTooltip(GameTooltip) end
            GameTooltip_AddNormalLine(GameTooltip,LOOT_HISTORY_WAITING_ON..table.concat(waiting,LOOT_HISTORY_PLAYER_DELIMITER),true)
        end
    end
    GameTooltip:Show()
end
function loot:Init(drop)
    if not drop then return end
    self.dropInfo=drop
    local item=Item:CreateFromItemLink(drop.itemHyperlink)
    self.ItemName:SetText(item:GetItemName())
    local quality=item:GetItemQuality()
    local color=ColorManager.GetColorDataForItemQuality(quality)
    if color then self.ItemName:SetVertexColor(color.color:GetRGB()) end
    SetItemButtonQuality(self.Item,quality,drop.itemHyperlink)
    self.Item.icon:SetTexture(item:GetItemIcon())
    local pending=self.PendingRollInfo
    local winner=not drop.allPassed and drop.winner
    self.AllPassedInfo:SetShown(not not drop.allPassed)
    self.WinningRollInfo:SetShown(not not winner)
    pending:SetShown(not drop.allPassed and not winner)
    if drop.allPassed or winner then
        pending.WaitAnim:Stop()
        if winner then self.WinningRollInfo.WinningRoll:SetText(player(winner)) end
    else
        pending.WaitAnim:Restart()
        local leader=drop.currentLeader
        local text
        if leader then text=LOOT_HISTORY_CURRENT_WINNER:format(drop.isTied and LOOT_HISTORY_ROLL_TIE or leader.playerName,leader.roll) end
        pending.CurrentWinnerText:SetText(text)
        pending.WaitDot1:SetPoint("RIGHT",pending.CurrentWinnerText,"LEFT",leader and -4 or -3,-1)
    end
    local icon=rollIcon(drop.playerRollState)
    self.PlayerRoll:SetShown(icon~=nil)
    if icon then self.PlayerRoll.PlayerRollIcon:SetAtlas("lootroll-rollicon-yourolled-"..icon,TextureKitConstants.IgnoreAtlasSize) end
    self.Item:SetScript("OnClick",function() if IsModifiedClick() then HandleModifiedItemClick(drop.itemHyperlink) end end)
    self.Item:SetScript("OnEnter",function()
        GameTooltip:SetOwner(self.Item,"ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(drop.itemHyperlink)
    end)
    self.Item:SetScript("OnLeave",function() GameTooltip:Hide() end)
    if self:IsMouseMotionFocus() then self:SetTooltip() end
end
bind("LootHistoryElementMixin",loot)
function anim:InitAndStartAnim(drop)
    self.Item.IconBorder:SetSize(self.Item:GetWidth(),self.Item:GetHeight())
    self:Init(drop)
    self:PlayPerfectRollAnim()
end
function anim:PlayPerfectRollAnim()
    self:Show()
    PlaySound(SOUNDKIT.UI_NEED_ROLL_ONE_HUNDRED)
    self.PerfectRollFrame.Anim:Play()
    self.PerfectRollTopFrame.Anim:Play()
end
function anim:StopPerfectRollAnim()
    self:Hide()
    self.PerfectRollFrame.Anim:Stop()
    self.PerfectRollTopFrame.Anim:Stop()
end
bind("LootHistoryElementAnimationMixin",anim)

-- Blizzard_DamageMeter/DamageMeterEntry.lua and Camelot overrides.
local bar={GetIconAtlasElement=hook,GetNameText=hook}
local style,display,sourceType=Enum.DamageMeterStyle,Enum.DamageMeterNumbers,Enum.DamageMeterSourceDisplayType
function bar:GetIcon() return self.Icon.Icon end
function bar:GetStatusBar() return self.StatusBar end
function bar:GetStatusBarTexture() return self:GetStatusBar():GetStatusBarTexture() end
function bar:GetName() return self:GetStatusBar().Name end
function bar:GetValue() return self:GetStatusBar().Value end
function bar:GetBackground() return self:GetStatusBar().Background end
function bar:GetBackgroundEdge() return self:GetStatusBar().BackgroundEdge end
function bar:GetBackgroundRegions() return self:GetStatusBar().BackgroundRegions end
function bar:GetIconTexture() if self.specIconID~=0 then return self.specIconID end end
function bar:UpdateIcon()
    local atlas=self:GetIconAtlasElement()
    if atlas then
        if self.iconAtlasElement~=atlas then
            self.iconAtlasElement,self.iconTexture=atlas,nil
            self:GetIcon():SetAtlas(atlas)
        end
        return
    end
    local tex=self:GetIconTexture()
    if not tex or issecretvalue(tex) or issecretvalue(self.iconTexture) or self.iconTexture~=tex then
        self.iconTexture,self.iconAtlasElement=tex,nil
        self:GetIcon():SetTexture(tex)
    end
end
function bar:ShouldShowClassification() return false end
function bar:GetClassificationAtlasElement()
    if not self:ShouldShowClassification() then return nil end
    if self.classification=="elite" or self.classification=="worldboss" then return "nameplates-icon-elite-gold" end
    if self.classification=="rare" then return "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star" end
    if self.classification=="rareelite" then return "nameplates-icon-elite-silver" end
    return nil
end
function bar:GetSourceTypeAtlasElement()
    if self.isClassColorDesired and self.sourceDisplayType==sourceType.Enemy then
        if self.factionGroup==PLAYER_FACTION_GROUP[0] then return "HordeSymbol" end
        if self.factionGroup==PLAYER_FACTION_GROUP[1] then return "AllianceSymbol" end
    end
    return nil
end
function bar:GetFormattedSourceNameText()
    local atlas=self:GetClassificationAtlasElement() or self:GetSourceTypeAtlasElement()
    if atlas then return ("%s %s"):format(CreateAtlasMarkup(atlas),self.sourceName) end
    return self.sourceName
end
function bar:UpdateName()
    local text=self:GetNameText()
    if self.nameText~=text then self.nameText=text; self:GetName():SetText(text) end
end
function bar:ShowsValuePerSecondAsPrimary() return self.showsValuePerSecondAsPrimary==true end
function bar:GetValueText()
    local mode=self:GetNumberDisplayType()
    local perSecond=self:ShowsValuePerSecondAsPrimary()
    local main=AbbreviateLargeNumbers(perSecond and self.valuePerSecond or self.value or 0)
    if mode==display.Minimal then return DAMAGE_METER_ENTRY_FORMAT_MINIMAL:format(main) end
    local extra
    if perSecond and self.value then extra=self.value
    elseif not self.suppressValuePerSecond then extra=self.valuePerSecond or 0 end
    if mode==display.Complete then
        local total=self.sessionTotalValue
        local ratio=self.value and total and total>0 and self.value/total or 0
        local pct=Round(ratio*100)
        if extra then return DAMAGE_METER_ENTRY_FORMAT_COMPLETE:format(main,AbbreviateLargeNumbers(extra),pct) end
        return DAMAGE_METER_ENTRY_FORMAT_COMPLETE_NO_PARENTHESIS:format(main,pct)
    end
    assert(mode==display.Compact,"invalid damage meter number display type")
    if extra then return DAMAGE_METER_ENTRY_FORMAT_COMPACT:format(main,AbbreviateLargeNumbers(extra)) end
    return DAMAGE_METER_ENTRY_FORMAT_MINIMAL:format(main)
end
function bar:UpdateValue() self:GetValue():SetText(self:GetValueText()) end
function bar:GetMaxStatusValue() return self.maxValue or 0 end
function bar:GetStatusValue() return self.value or 0 end
function bar:UpdateStatusBar()
    self:GetStatusBar():SetMinMaxValues(0,self:GetMaxStatusValue())
    self:GetStatusBar():SetValue(self:GetStatusValue())
end
function bar:SetupSharedStyleAnchors()
    self:GetStatusBar():ClearAllPoints()
    self:GetName():ClearAllPoints()
    self:GetValue():ClearAllPoints()
end
function bar:GetIconAttachmentAnchor()
    if not self:ShouldShowBarIcons() then return "LEFT",self,"LEFT",0,0 end
    local s=self:GetStyle()
    return "LEFT",self:GetIcon(),"RIGHT",(s==style.Bordered or s==style.Thin) and 5 or 0,0
end
function bar:GetBackgroundAtlasForStyle(s)
    return s==style.Bordered and "UI-HUD-CoolDownManager-Bar-BG" or "ui-damagemeters-bar-shadowbg"
end
function bar:GetBackgroundInsetsForStyle(s)
    if s==style.Bordered then return -2,2,6,-7 end
    return -2,2,2,-2
end
function bar:GetBackgroundEdgeVisibilityForStyle(s) return s~=style.Bordered end
function bar:SetupSharedStyleIconVisibility() self:GetIcon():SetShown(self:ShouldShowBarIcons()) end
function bar:SetupSharedStyleBackground()
    local s,b=self:GetStyle(),self:GetBackground()
    local l,t,r,bottom=self:GetBackgroundInsetsForStyle(s)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT",l,t)
    b:SetPoint("BOTTOMRIGHT",r,bottom)
    b:SetAtlas(self:GetBackgroundAtlasForStyle(s))
    self:GetBackgroundEdge():SetShown(self:GetBackgroundEdgeVisibilityForStyle(s))
end
local function setup(s)
    s:SetupSharedStyleAnchors()
    s:SetupSharedStyleBackground()
    s:SetupSharedStyleIconVisibility()
    local b=s:GetStatusBar()
    b:SetPoint(s:GetIconAttachmentAnchor())
    return b,s:GetName(),s:GetValue()
end
function bar:SetupDefaultStyle()
    local b,name,value=setup(self)
    b:SetPoint("TOP",0,-1)
    b:SetPoint("BOTTOMRIGHT",-4,1)
    name:SetPoint("LEFT",2,0)
    name:SetPoint("RIGHT",value,"LEFT",-25,0)
    value:SetPoint("RIGHT",-3,0)
end
function bar:SetupBorderedStyle() self:SetupDefaultStyle() end
function bar:SetupFullBackgroundStyle() self:SetupDefaultStyle() end
function bar:SetupThinStyle()
    local b,name,value=setup(self)
    b:SetPoint("TOP",name,"BOTTOM",0,0)
    b:SetPoint("BOTTOMRIGHT",0,1)
    name:SetPoint("TOP",self,"TOP",0,0)
    name:SetPoint(self:GetIconAttachmentAnchor())
    name:SetPoint("RIGHT",value,"LEFT",-25,0)
    value:SetPoint("TOP",self,"TOP",0,0)
    value:SetPoint("RIGHT",self,"RIGHT",-3,0)
end
function bar:UpdateStyle()
    local s=self:GetStyle()
    if s==style.Default then self:SetupDefaultStyle()
    elseif s==style.Bordered then self:SetupBorderedStyle()
    elseif s==style.FullBackground then self:SetupFullBackgroundStyle()
    elseif s==style.Thin then self:SetupThinStyle()
    else assertsafe(false,"unhandled damage meter style: %s",s) end
end
function bar:GetDefaultStatusBarColor() return DAMAGE_METER_STATUS_BAR_DEFAULT_COLOR end
function bar:GetCreatureStatusBarColor() return DAMAGE_METER_STATUS_BAR_CREATURE_COLOR end
function bar:GetAllyStatusBarColor() return DAMAGE_METER_STATUS_BAR_ALLY_COLOR end
function bar:GetEnemyStatusBarColor() return DAMAGE_METER_STATUS_BAR_ENEMY_COLOR end
function bar:GetStatusBarColor()
    local r,green,b=self:GetStatusBarTexture():GetVertexColor()
    return CreateColor(r,green,b)
end
function bar:SetStatusBarColor(color)
    if color~=self.statusBarColor then
        self.statusBarColor=color
        self:GetStatusBarTexture():SetVertexColor(color:GetRGB())
    end
end
function bar:GetDesiredBarColor()
    if self.isClassColorDesired then
        if self:IsCreature() then return self:GetCreatureStatusBarColor() end
        local key=self.classFilename or self.unitClassFilename
        if key then return RAID_CLASS_COLORS[key] or self:GetDefaultStatusBarColor() end
    elseif self.sourceDisplayType==sourceType.Ally then return self:GetAllyStatusBarColor()
    elseif self.sourceDisplayType==sourceType.Enemy then return self:GetEnemyStatusBarColor() end
    return self:GetDefaultStatusBarColor()
end
function bar:SetUseClassColor(v) self.isClassColorDesired=v; self:UpdateStatusBarColor() end
function bar:UpdateStatusBarColor() self:SetStatusBarColor(self:GetDesiredBarColor()) end
function bar:GetBarHeight() return self:GetHeight() end
function bar:SetBarHeight(v) self:SetHeight(v) end
function bar:GetTextScale() return self:GetName():GetTextScale() end
function bar:SetTextScale(v) self:GetName():SetTextScale(v); self:GetValue():SetTextScale(v) end
function bar:ShouldShowBarIcons() return self.showBarIcons end
function bar:SetShowBarIcons(v) self.showBarIcons=v==true; self:UpdateStyle() end
function bar:GetStyle() return self.style or style.Default end
function bar:SetStyle(v) self.style=v; self:UpdateBackground(); self:UpdateStyle() end
function bar:GetNumberDisplayType() return self.numberDisplayType or display.Minimal end
function bar:SetNumberDisplayType(v) self.numberDisplayType=v; self:UpdateValue() end
function bar:GetBackgroundAlpha() return self.backgroundAlpha or 1 end
function bar:SetBackgroundAlpha(v) self.backgroundAlpha=v; self:UpdateBackground() end
-- Current DamageMeterEntry.lua applies opacity on the container. The old
-- style-dependent implementation in the file is inside a block comment.
function bar:GetBackgroundRegionAlpha() return 1 end
function bar:UpdateBackground()
    local alpha=self:GetBackgroundRegionAlpha()
    for _,region in ipairs(self:GetBackgroundRegions()) do region:SetAlpha(alpha) end
end
function bar:Init(s)
    self.value,self.valuePerSecond,self.maxValue=s.totalAmount,s.amountPerSecond,s.maxAmount
    self.sessionTotalValue,self.index=s.sessionTotalAmount,s.index
    self.showsValuePerSecondAsPrimary=s.showsValuePerSecondAsPrimary
    self:UpdateIcon()
    self:UpdateName()
    self:UpdateValue()
    self:UpdateStatusBar()
    self:UpdateStatusBarColor()
end
function bar:IsCreature() return false end
bind("DamageMeterEntryMixin",bar)

local source,spell={},{}
function source:Init(s)
    self.sourceName,self.isLocalPlayer,self.classFilename=s.name,s.isLocalPlayer,s.classFilename
    self.specIconID,self.deathRecapID,self.deathTimeSeconds=s.specIconID,s.deathRecapID,s.deathTimeSeconds
    self.isCreature=s.sourceCreatureID~=nil and self.classFilename==""
    self.classification,self.suppressValuePerSecond=s.classification,s.suppressValuePerSecond
    self.sourceDisplayType,self.factionGroup=s.sourceDisplayType,s.factionGroup
    self:SetSuppressIcon(s.suppressIcon)
    DamageMeterEntryMixin.Init(self,s)
end
function source:SetSuppressIcon(v)
    if self.suppressIcon~=v then self.suppressIcon=v; self:UpdateStyle() end
end
function source:IsCreature() return self.isCreature end
local function classAtlas(s,class)
    if s.specIconID and s.specIconID~=0 or not class or class=="" then return nil end
    return GetClassAtlas(class)
end
function source:GetIconAtlasElement() return classAtlas(self,self.classFilename) end
local function death(s) return s.deathRecapID and s.deathRecapID~=0 end
function source:GetNameText()
    if death(self) then return self.sourceName end
    return DAMAGE_METER_SOURCE_NAME:format(self.index,self:GetFormattedSourceNameText())
end
function source:GetMaxStatusValue() return death(self) and 1 or DamageMeterEntryMixin.GetMaxStatusValue(self) end
function source:GetStatusValue() return death(self) and 1 or DamageMeterEntryMixin.GetStatusValue(self) end
local deathFormatter
function source:GetValueText()
    if not death(self) then return DamageMeterEntryMixin.GetValueText(self) end
    if self.deathTimeSeconds==-1 then return "" end
    if not deathFormatter then
        deathFormatter=CreateFromMixins(SecondsFormatterMixin)
        deathFormatter:Init(0,SecondsFormatter.Abbreviation.OneLetter,false,false)
        deathFormatter:SetDesiredUnitCount(2)
        deathFormatter:SetMinInterval(SecondsFormatter.Interval.Seconds)
    end
    return deathFormatter:Format(self.deathTimeSeconds or 0)
end
function source:ShouldShowBarIcons()
    if self.suppressIcon then return false end
    return DamageMeterEntryMixin.ShouldShowBarIcons(self)
end
bind("DamageMeterSourceEntryMixin",source)
function spell:Init(s)
    local details=s.combatSpellDetails
    self.spellID,self.creatureName,self.classFilename=s.spellID,s.creatureName,s.classFilename
    self.unitName,self.classification,self.unitClassFilename=details.unitName,details.classification,details.unitClassFilename
    self.isPet,self.isMob,self.specIconID=details.isPet,details.isMob,details.specIconID
    DamageMeterEntryMixin.Init(self,s)
    self:GetIcon():SetScript("OnEnter",function()
        if self.spellID then
            local tip=GetAppropriateTooltip()
            GameTooltip_SetDefaultAnchor(tip,self:GetIcon())
            tip:SetSpellByID(self.spellID,false)
            tip:Show()
        end
    end)
    self:GetIcon():SetScript("OnLeave",function() GetAppropriateTooltip():Hide() end)
end
function spell:IsCreature() return not self.isPet and self.isMob end
function spell:GetSpellID() return self.spellID end
function spell:GetIconAtlasElement() return classAtlas(self,self.unitClassFilename) end
function spell:GetIconTexture()
    if self.specIconID and self.specIconID~=0 then return self.specIconID end
    if not self.spellID then return nil end
    return C_Spell.GetSpellTexture(self.spellID)
end
function spell:GetUnitNameText()
    local color=self.unitClassFilename and RAID_CLASS_COLORS[self.unitClassFilename]
    if color then return color:WrapTextInColorCode(self.unitName) end
    return self.unitName
end
function spell:GetFormattedUnitNameText()
    local name=self:GetUnitNameText()
    local atlas=self:GetClassificationAtlasElement()
    if atlas then return ("%s %s"):format(CreateAtlasMarkup(atlas),name) end
    return name
end
function spell:GetNameText()
    if not self.spellID then return nil end
    local name=C_Spell.GetSpellName(self.spellID)
    if self.creatureName and self.creatureName~="" then
        return DAMAGE_METER_SPELL_ENTRY_CREATURE:format(name,self.creatureName)
    end
    if self.unitName and self.unitName~="" then
        local formatted=self:GetFormattedUnitNameText()
        if name and name~="" then return DAMAGE_METER_SPELL_ENTRY_UNIT:format(name,formatted) end
        return formatted
    end
    return name
end
function spell:GetNumberDisplayType() return display.Complete end
bind("DamageMeterSpellEntryMixin",spell)
