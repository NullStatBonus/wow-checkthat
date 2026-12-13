-- Level 9. Blizzard_CompactRaidFrames, Classic and Mainline managers.
local st,installed,era=...
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_raidmanager.lua"
            installed[#installed+1]=path
        end
    end
end

local filters={true,true,true,true,true,true,true,true}
local counts={totalCount=0,totalAlive=0}
for _,role in ipairs({"TANK","HEALER","DAMAGER","NONE"}) do
    filters["displayRole"..role]=true
    counts["totalRole"..role],counts["aliveRole"..role]=0,0
end
if st.generated.CRF_CountStuff then RaidInfoCounts=counts end
local function options()
    if not era then return filters end
    Blizzard_CompactRaidFrameManager_FilterOptions=Blizzard_CompactRaidFrameManager_FilterOptions or filters
    return Blizzard_CompactRaidFrameManager_FilterOptions
end
local function get(key) return options()[key] end
local function set(key,value) options()[key]=value end
local function manager(self) return era and self or CompactRaidFrameManager end
local function collapse(self,value)
    self.collapsed=value
    self:SetPoint("TOPLEFT",UIParent,"TOPLEFT",value and -182 or -7,-140)
    self.displayFrame:SetShown(not value)
    self.toggleButton:GetNormalTexture():SetTexCoord(value and 0 or .5,value and .5 or 1,0,1)
end
if era then
    bind(nil,{
        CompactRaidFrameManager_GetFilterOptions=get,
        CompactRaidFrameManager_SetFilterOptions=set,
        CompactRaidFrameManager_GetSetting=function(key)
            local state=st.character and st.character.state()
            local settings=state and state.raidFrameSettings
            if settings and settings[key]~=nil then return settings[key] end
            return CompactRaidFrameManager_GetSettingBeforeLoad(key)
        end,
        CompactRaidFrameManager_Collapse=function(self) collapse(self,true) end,
        CompactRaidFrameManager_Expand=function(self) collapse(self,false) end,
        CompactRaidFrameManager_Toggle=function(self)
            if self.collapsed then CompactRaidFrameManager_Expand(self) else CompactRaidFrameManager_Collapse(self) end
        end,
    })
end
local function checkButton(b,enabled,checked,small)
    b:SetEnabled(enabled)
    if era then
        b.selectedHighlight:SetShown(enabled and checked)
        b:SetAlpha(enabled and 1 or .5)
    else
        b.checked=enabled and checked
        local state=b.checked and "selected" or b.hovered and "hover" or "normal"
        b:GetNormalTexture():SetAtlas("common-button-tertiary-"..state..(small and "-small" or ""),false)
    end
end
bind(nil,{
    CompactRaidFrameManager_GetSettingBeforeLoad=function(key)
        if key=="DisplayPets" or not era and key=="PvpDisplayPets" then return false end
        if key=="Managed" or key=="IsShown" or key=="DisplayMainTankAndAssist" or era and key=="Locked" then return true end
        GMError("Unknown setting "..tostring(key))
    end,
    CRF_GetFilterGroup=function(group) assert(type(group)=="number") return get(group) end,
    CRF_SetFilterGroup=function(group,value) assert(type(group)=="number") set(group,value) end,
    CRF_GetFilterRole=function(role) return get("displayRole"..role) end,
    CRF_SetFilterRole=function(role,value) set("displayRole"..role,value) end,
    CRFGroupFilterFunc=get,
    CRFFlowFilterFunc=function(unit)
        if not UnitExists(unit) then return false end
        if not IsInRaid() then return true end
        if not CRF_GetFilterRole(UnitGroupRolesAssigned(unit)) then return false end
        local id=UnitInRaid(unit)
        if id then
            local _,_,group,_,_,_,_,_,_,role=GetRaidRosterInfo(id)
            if not get(group) then return false end
            if role then
                if era then
                    local show=CompactRaidFrameManager_GetSetting("DisplayMainTankAndAssist")
                    if show and show~="0" then return false end
                elseif CompactRaidFrameManager.container:ShouldDisplayMainTankAndAssist() then return false end
            end
        end
        return true
    end,
    CRF_AddToCount=function(dead,role)
        counts.totalCount=counts.totalCount+1
        counts["totalRole"..role]=counts["totalRole"..role]+1
        if not dead then
            counts.totalAlive=counts.totalAlive+1
            counts["aliveRole"..role]=counts["aliveRole"..role]+1
        end
    end,
    CRF_CountStuff=function()
        for k in pairs(counts) do counts[k]=0 end
        if IsInRaid() then
            for i=1,GetNumGroupMembers() do
                local _,rank,_,_,_,_,_,_,dead,_,_,role=GetRaidRosterInfo(i)
                if rank then CRF_AddToCount(dead,role) end
            end
        else
            for i=0,GetNumSubgroupMembers() do
                local unit=i==0 and "player" or "party"..i
                local roles=not era or ClassicExpansionAtLeast(LE_EXPANSION_WRATH_OF_THE_LICH_KING)
                CRF_AddToCount(UnitIsDeadOrGhost(unit),roles and UnitGroupRolesAssigned(unit) or "NONE")
            end
        end
    end,
    CompactRaidFrameManager_UpdateHeaderInfo=function(self)
        manager(self).displayFrame.memberCountLabel:SetFormattedText("%d/%d",counts.totalAlive,counts.totalCount)
    end,
    CompactRaidFrameManager_UpdateDisplayCounts=function(self)
        CRF_CountStuff()
        CompactRaidFrameManager_UpdateHeaderInfo(self)
        CompactRaidFrameManager_UpdateFilterInfo()
    end,
    CompactRaidFrameManager_UpdateRoleFilterButton=function(b)
        local total=counts["totalRole"..b.role]
        b:SetFormattedText("%s %d/%d",b.roleTexture,counts["aliveRole"..b.role],total)
        local separate=EditModeManagerFrame:ShouldRaidFrameShowSeparateGroups()
        checkButton(b,total~=0 and not separate,CRF_GetFilterRole(b.role),true)
    end,
    CompactRaidFrameManager_UpdateGroupFilterButton=function(b,used,indicator)
        if not era then b.PlayerIndicator:SetShown(indicator) end
        checkButton(b,not not used[b:GetID()],CRF_GetFilterGroup(b:GetID()))
    end,
    CompactRaidFrameManager_UpdateFilterInfo=function()
        local opts=CompactRaidFrameManager.displayFrame.filterOptions
        for _,role in ipairs({"Tank","Healer","Damager"}) do
            CompactRaidFrameManager_UpdateRoleFilterButton(opts["filterRole"..role])
        end
        if not era and not opts.filterGroupButtons then return end
        local used,playerGroup={}
        RaidUtil_GetUsedGroups(used)
        if not era and ShouldShowRaidFrames() then
            local player=UnitName("player")
            for i=1,GetNumGroupMembers() do
                local name,_,group=GetRaidRosterInfo(i)
                if name==player then playerGroup=group break end
            end
        end
        for i=1,era and MAX_RAID_GROUPS or #opts.filterGroupButtons do
            local b=era and opts["filterGroup"..i] or opts.filterGroupButtons[i]
            CompactRaidFrameManager_UpdateGroupFilterButton(b,used,i==playerGroup)
        end
    end,
    CompactRaidFrameManager_ToggleRoleFilter=function(role)
        CRF_SetFilterRole(role,not CRF_GetFilterRole(role))
        CompactRaidFrameManager_UpdateFilterInfo()
        CompactRaidFrameContainer:TryUpdate()
    end,
    CompactRaidFrameManager_ToggleGroupFilter=function(group)
        CRF_SetFilterGroup(group,not CRF_GetFilterGroup(group))
        CompactRaidFrameManager_UpdateFilterInfo()
        CompactRaidFrameContainer:TryUpdate()
    end,
    CompactRaidFrameManager_UpdateLabel=function(self)
        local raid=IsInRaid()
        manager(self).displayFrame.label:SetText(era and (raid and RAID_MEMBERS or PARTY_MEMBERS) or (raid and RAID or PARTY))
    end,
    CompactRaidFrameManager_UpdateContainerBounds=function() CompactRaidFrameManager.container:Layout() end,
    CompactRaidFrameManager_UpdateContainerVisibility=function()
        local container=CompactRaidFrameManager.container
        container:SetShown(ShouldShowRaidFrames() and container.enabled)
        CompactPartyFrame:UpdateVisibility()
        if CompactArenaFrame then CompactArenaFrame:UpdateVisibility() end
    end,
    CompactRaidFrameManager_UpdateShown=function(self)
        local m=CompactRaidFrameManager
        if C_GameRules.IsGameRuleActive(Enum.GameRule.CompactRaidFrameManagerDisabled) then m:Hide() return end
        local show=IsInGroup() or EditModeManagerFrame:AreRaidFramesForcedShown() or EditModeManagerFrame:ArePartyFramesForcedShown()
        m:SetShown(show and not C_Commentator.IsSpectating())
        CompactRaidFrameManager_UpdateOptionsFlowContainer(self)
        CompactRaidFrameManager_UpdateContainerVisibility()
        if not era then CompactRaidFrameManager_RefreshOpenBinding(m) end
    end,
    CompactRaidFrameManager_OnEvent=function(self,event)
        if event=="DISPLAY_SIZE_CHANGED" or event=="UI_SCALE_CHANGED" then
            CompactRaidFrameManager_UpdateContainerBounds()
        elseif event=="GROUP_ROSTER_UPDATE" or event=="UPDATE_ACTIVE_BATTLEFIELD" then
            CompactRaidFrameManager_UpdateShown(self)
            CompactRaidFrameManager_UpdateDisplayCounts(self)
            CompactRaidFrameManager_UpdateLabel(self)
            if not era then CompactRaidFrameManager_RefreshSmartNavJumps() end
        elseif event=="UNIT_FLAGS" or event=="PLAYER_FLAGS_CHANGED" then
            CompactRaidFrameManager_UpdateDisplayCounts(self)
        elseif event=="PLAYER_ENTERING_WORLD" then
            CompactRaidFrameManager_UpdateShown(self)
            CompactRaidFrameManager_UpdateDisplayCounts(self)
            CompactRaidFrameManager_UpdateOptionsFlowContainer(self)
            CompactRaidFrameManager_UpdateRaidIcons()
        elseif event=="PARTY_LEADER_CHANGED" then CompactRaidFrameManager_UpdateOptionsFlowContainer(self)
        elseif event=="RAID_TARGET_UPDATE" or event=="PLAYER_TARGET_CHANGED" then CompactRaidFrameManager_UpdateRaidIcons()
        elseif not era and event=="PLAYER_DIFFICULTY_CHANGED" then CompactRaidFrameManager.displayFrame.difficulty:OnButtonStateChanged()
        elseif not era and event=="PLAYER_ROLES_ASSIGNED" then
            self.displayFrame.ModeControlDropdown:GenerateMenu()
            self.displayFrame.RestrictPingsDropdown:GenerateMenu()
        elseif not era and event=="CURRENT_SPELL_CAST_CHANGED" then CompactRaidFrameManager_RefreshGroundTargetingBinding(self) end
    end,
})
if not era then
    local function filterMethods(role)
        return {
            OnClick=function(b)
                PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
                if role then CompactRaidFrameManager_ToggleRoleFilter(b.role) else CompactRaidFrameManager_ToggleGroupFilter(b:GetID()) end
            end,
            OnEnter=function(b)
                b.hovered=true
                if not b.checked then b:GetNormalTexture():SetAtlas("common-button-tertiary-hover"..(role and "-small" or ""),false) end
            end,
            OnLeave=function(b) b.hovered=false CompactRaidFrameManager_UpdateFilterInfo() end,
        }
    end
    bind("CRFManagerFilterGroupButtonMixin",filterMethods(false))
    bind("CRFManagerFilterRoleButtonMixin",filterMethods(true))
    for role,icon in pairs({Tank="tank",Healer="healer",Damager="dps"}) do
        local methods=filterMethods(true)
        function methods.OnLoad(b)
            b.role=role:upper()
            b.roleTexture=CreateAtlasMarkup("GM-icon-role-"..icon,16,16,0,0)
        end
        bind("RaidFrameFilterRole"..role.."Mixin",methods)
    end
end

if era then
    bind(nil,{CompactRaidFrameManager_UpdateRaidIcons=function()
        local allowed=CanBeRaidTarget("target")
        for i=1,8 do
            local b=_G["CompactRaidFrameManagerDisplayFrameRaidMarkersRaidMarker"..i]
            local enabled=allowed and b:GetID()~=GetRaidTargetIndex("target")
            b:GetNormalTexture():SetDesaturated(not enabled)
            b:SetAlpha(enabled and 1 or .7)
            b:SetEnabled(enabled)
        end
        local remove=CompactRaidFrameManagerDisplayFrameRaidMarkersRaidMarkerRemove
        local marked=not not GetRaidTargetIndex("target")
        remove:GetNormalTexture():SetDesaturated(not marked)
        remove:SetEnabled(marked)
    end})
    return
end

local worldOrder={8,4,1,7,2,3,6,5}
local function markers() return CompactRaidFrameManager.displayFrame.raidMarkers end
local function enableMarker(b,enabled)
    b.markerTexture:SetDesaturated(not enabled)
    b:SetEnabled(enabled)
end
bind(nil,{CompactRaidFrameManager_UpdateRaidIcons=function()
    local frame=markers()
    local unit=frame.activeTab==frame.raidMarkerUnitTab
    for i=1,8 do frame["raidMarker"..i]:UpdateRaidIcon() end
    local marked=unit and not not GetRaidTargetIndex("target")
    if unit then enableMarker(frame.raidMarkerRemove,marked) end
    frame.raidMarkerRemove:SetShown(marked)
    enableMarker(frame.raidMarkerReset,not unit or marked)
end})
local function background(b,state) b.backgroundTexture:SetAtlas("GM-button-marker-"..state,false) end
bind("CRFManagerRaidIconButtonMixin",{
    GetMarker=function(b) return 9-b:GetID() end,
    OnShow=function(b) b.markerTexture:SetAtlas("GM-raidMarker"..b:GetMarker(),false) end,
    OnClick=function(b,button)
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        local frame,id=markers(),b:GetID()
        if frame.activeTab==frame.raidMarkerUnitTab then
            if id==-1 then RemoveRaidTargets() else SetRaidTarget("target",button=="RightButton" and 0 or id) end
        elseif id==-1 then ClearRaidMarker()
        else
            local marker=worldOrder[b:GetMarker()]
            if button=="RightButton" then
                if IsRaidMarkerActive(marker) then ClearRaidMarker(marker) end
            else
                ClearRaidMarker(marker)
                PlaceRaidMarker(marker)
            end
        end
        CompactRaidFrameManager_UpdateRaidIcons()
    end,
    UpdateRaidIcon=function(b)
        local frame=markers()
        if b==frame.raidMarkerRemove or b==frame.raidMarkerReset then return end
        if frame.activeTab==frame.raidMarkerUnitTab then
            local enabled=CanBeRaidTarget("target")
            enableMarker(b,enabled)
            background(b,not enabled and "disabled" or b:GetID()==GetRaidTargetIndex("target") and "selected" or "available")
        else
            enableMarker(b,true)
            if b:GetID()~=-1 then background(b,IsRaidMarkerActive(worldOrder[b:GetMarker()]) and "applied" or "available") end
        end
    end,
    OnMouseDown=function(b)
        if b:IsEnabled() then
            b.markerTexture:SetPoint("CENTER",b,"CENTER",-1,-1)
            background(b,"pressed")
        end
    end,
    OnMouseUp=function(b)
        b.markerTexture:SetPoint("CENTER",b,"CENTER",0,1)
        background(b,"available")
        b:UpdateRaidIcon()
    end,
    OnEnter=function(b) if b.backgroundTexture:GetAtlas()=="GM-button-marker-available" then background(b,"hover") end end,
    OnLeave=function(b) if b.backgroundTexture:GetAtlas()=="GM-button-marker-hover" then background(b,"available") end end,
})
