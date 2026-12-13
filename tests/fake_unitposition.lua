-- Blizzard_UIPanels_Game/{Classic,Mainline}/UnitPositionFrameTemplates.lua.
-- Model pin arguments and tooltip state. Native hit testing and rendering stay external.
local st,installed,era=...
local M,secure,api={},{},{}
local timers={}
function api.SetPVPAFKQueryDelaySeconds(seconds) PVPAFK_QUERY_DELAY_SECONDS=seconds end
function api.GetIsPVPInactive(unit,now)
    if not UnitExists(unit) then return false end
    local row=timers[unit]
    if not row or now>=row.deadline then
        row={inactive=PlayerIsPVPInactive(unit),deadline=now+PVPAFK_QUERY_DELAY_SECONDS}
        timers[unit]=row
    end
    return row.inactive
end
function api.CheckColorOverrideForPVPInactive(unit,now,r,g,b)
    if GetIsPVPInactive(unit,now) then return .5,.2,.8 end
    return r,g,b
end

-- XML secureMixin methods share private appearance data with the visible mixin.
local appearances=setmetatable({},{__mode="k"})
local function appearance(f,kind)
    local rows=appearances[f]
    if not rows then rows={}; appearances[f]=rows end
    if not rows[kind] then
        rows[kind]=setmetatable({size=40,sublevel=7,texture="WhiteCircle-RaidBlips",shouldShow=not era,
            useClassColor=kind=="spectateda" or kind=="spectatedb" or (not era and kind~="player"),
            showRotation=kind=="player"},{__metatable=false})
    end
    return rows[kind]
end
function secure:SetupSecureData() self.unitAppearanceData={} end
function secure:UpdatePlayerPins()
    if self:NeedsFullUpdate() then self:UpdateFull(GetTime())
    elseif self:NeedsPeriodicUpdate() then self:UpdatePeriodic(GetTime()) end
end
function secure:SetAppearanceField(kind,key,value)
    local data=appearance(self,kind)
    if type(data[key])~=type(value) then return end
    data[key]=value
    self:SetNeedsFullUpdate()
end
function st.setupUnitPositionFrame(f)
    Mixin(f,st.unitPositionSecure or secure)
end
function M:OnLoad()
    self:ResetCurrentMouseOverUnits()
    self:SetupSecureData()
    self.excludedMouseOverUnits={}
    self:SetNeedsFullUpdate()
    self:SetNeedsPeriodicUpdate(true)
    self:UpdateAppearanceData()
end
function M:OnShow()
    self:RegisterEvent("GROUP_ROSTER_UPDATE")
    if era then self:RegisterEvent("COMMENTATOR_PLAYER_UPDATE") end
    self:SetNeedsFullUpdate()
end
function M:OnHide()
    self:UnregisterEvent("GROUP_ROSTER_UPDATE")
    if era then self:UnregisterEvent("COMMENTATOR_PLAYER_UPDATE") end
    self:ResetCurrentMouseOverUnits()
end
function M:OnEvent(event)
    if event=="GROUP_ROSTER_UPDATE" or (era and event=="COMMENTATOR_PLAYER_UPDATE") then self:UpdateAppearanceData() end
end
function M:UpdateAppearanceData()
    if era then
        self:SetPinTexture("party","Interface\\WorldMap\\WorldMapPartyIcon")
        self:SetPinTexture("raid","Interface\\WorldMap\\WorldMapPartyIcon")
        self:SetPinTexture("spectateda","PlayerPartyBlip")
        self:SetPinTexture("spectatedb","PlayerPartyBlip")
    else
        self:SetPinTexture("raid","WhiteCircle-RaidBlips")
        self:SetPinTexture("party",IsInRaid() and "WhiteDotCircle-RaidBlips" or "WhiteCircle-RaidBlips")
    end
end
for method,key in pairs({SetPinTexture="texture",SetPinSize="size",SetPinSubLevel="sublevel",
    SetShouldShowUnits="shouldShow",SetUseClassColor="useClassColor",SetUseCommentatorColor="useCommentatorColor"}) do
    M[method]=function(self,kind,value) self:SetAppearanceField(kind,key,value) end
end
function M:SetNeedsFullUpdate() self.needsFullUpdate=true end
function M:NeedsFullUpdate() return self.needsFullUpdate end
function M:SetNeedsPeriodicUpdate(value) self.needsPeriodicUpdate=value end
function M:NeedsPeriodicUpdate() return self.needsPeriodicUpdate end
function M:ResetCurrentMouseOverUnits()
    self.currentMouseOverUnits={}
    self.currentMouseOverUnitCount=0
end
function M:GetCurrentMouseOverUnits() return self.currentMouseOverUnits end
function M:IsMouseOverUnitExcluded(unit) return self.excludedMouseOverUnits[unit] end
function M:SetMouseOverUnitExcluded(unit,value) self.excludedMouseOverUnits[unit]=value or nil end
local function updateMouse(self,...)
    local units,n=self.currentMouseOverUnits,select("#",...)
    local changed=n~=self.currentMouseOverUnitCount
    for i=1,n do if not units[select(i,...)] then changed=true; break end end
    if changed then
        wipe(units)
        self.currentMouseOverUnitCount=n
        for i=1,n do units[select(i,...)]=true end
    end
    return changed
end
function M:UpdateTooltips(tip)
    if updateMouse(self,self:GetMouseOverUnits()) or (self:GetMouseOverUnits() and tip:GetOwner()~=self) then
        self:UpdateUnitTooltips(tip)
    end
end
function M:UpdateUnitTooltips(tip)
    local text,now={},GetTime()
    for unit in pairs(self.currentMouseOverUnits) do
        local name
        if era then name=UnitName(unit) else name=NameUtil.FormatUnitNameForDisplay(unit) end
        if not self:IsMouseOverUnitExcluded(unit) then
            text[#text+1]=GetIsPVPInactive(unit,now) and format(PLAYER_IS_PVP_AFK,name) or name
        end
    end
    local lines=table.concat(text,"\n")
    if lines~="" then
        if not era then self.previousOwner=tip:GetOwner() end
        tip:SetOwner(self,"ANCHOR_CURSOR_RIGHT")
        tip:SetText(lines)
    elseif tip:GetOwner()==self then
        tip:ClearLines()
        tip:Hide()
        if not era then
            local owner=self.previousOwner
            if owner and owner~=self and owner:IsVisible() and owner:IsMouseOver() then
                local enter=owner:HasScript("OnEnter") and owner:GetScript("OnEnter")
                if enter then enter(owner) end
            end
            self.previousOwner=nil
        end
    end
end
function M:GetUnitColor(now,unit,data)
    if not data.shouldShow then return false end
    local r,g,b=1,1,1
    if era and data.useCommentatorColor and C_Commentator.IsSpectating() then
        local color=C_Commentator.GetTeamColorByUnit(unit)
        if color then r,g,b=color.r,color.g,color.b end
    elseif data.useClassColor then
        local _,class=UnitClass(unit)
        r,g,b=GetClassColor(class)
    end
    return true,CheckColorOverrideForPVPInactive(unit,now,r,g,b)
end
function M:AddUnitInternal(now,unit,data)
    local show,r,g,b=self:GetUnitColor(now,unit,data)
    if show then self:AddUnit(unit,data.texture,data.size,data.size,r,g,b,1,data.sublevel,data.showRotation) end
end
function M:SetUnitAppearanceInternal(now,unit,data)
    local show,r,g,b=self:GetUnitColor(now,unit,data)
    if show then self:SetUnitColor(unit,r,g,b,1) end
end
function M:GetMemberCountAndUnitTokenPrefix()
    if era and C_Commentator.IsSpectating() then return MAX_SPECTATED_PER_TEAM,{"spectateda","spectatedb"} end
    if IsInRaid() then return MAX_RAID_MEMBERS,era and {"raid"} or "raid" end
    if IsInGroup() then return MAX_PARTY_MEMBERS,era and {"party"} or "party" end
    return 0,""
end
local function update(self,now,full)
    local apply=full and self.AddUnitInternal or self.SetUnitAppearanceInternal
    apply(self,now,"player",appearance(self,"player"))
    local count,bases=self:GetMemberCountAndUnitTokenPrefix()
    local active=era and InActiveBattlefield or C_PvP.IsActiveBattlefield
    local category=active() and IsInRaid() and IsInGroup(LE_PARTY_CATEGORY_HOME) and LE_PARTY_CATEGORY_HOME or nil
    if not era then bases={bases} end
    for i=1,count do
        for _,base in pairs(bases) do
            local unit=base..i
            if (UnitExists(unit) or (era and full and C_Commentator.FindSpectatedUnit(unit))) and not UnitIsUnit(unit,"player") then
                local kind=base
                if base=="party" or base=="raid" then kind=UnitInSubgroup(unit,category) and "party" or "raid" end
                apply(self,now,unit,appearance(self,kind))
            end
        end
    end
end
function M:UpdateFull(now)
    assert(self:NeedsFullUpdate())
    self:ClearUnits()
    update(self,now,true)
    self:FinalizeUnits()
    self.needsFullUpdate=false
end
function M:UpdatePeriodic(now) update(self,now,false) end

local function bind(target,prefix,methods)
    for key,fn in pairs(methods) do
        local path=prefix..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_unitposition.lua"
            installed[#installed+1]=path
        end
    end
end
bind(_G,"",api)
bind(UnitPositionFrameMixin,"UnitPositionFrameMixin.",M)
