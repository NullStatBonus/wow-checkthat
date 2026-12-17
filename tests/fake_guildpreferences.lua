-- Forever Blizzard_Communities/GuildPreferredPlaySettings.lua and .xml.
local st,installed,era=...
local name="CommunitiesGuildPreferredPlaySettingsFrame"
if era or not rawget(_G,name.."Mixin") then return end
local function bind(target,methods)
    local t=target and _G[target] or _G
    for key,fn in pairs(methods) do
        local path=target and target.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_guildpreferences.lua"
            installed[#installed+1]=path
        end
    end
end
function st.setupGuildPreferences(frame)
    local f=frame.GuildPreferredPlaySettingsFrame
    f:Hide()
    f:SetPoint("TOPLEFT",frame.CommunitiesList,"TOPRIGHT",24,-40)
    f:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-12,30)
    st.applyTemplate(f,name.."Template")
end

local settings={}
function settings:OnLoad()
    self.state={loaded=false,preferredLocaleID=0,preferredDatacenterLocalityID=0,
        lastPreferredLocaleChangeDate=0,lastPreferredDatacenterLocalityChangeDate=0,changeCooldownDays=0}
    self.stagedLocaleID,self.stagedDatacenterLocalityID=0,0
    self.Title:SetText(PREFERRED_PLAY_SETTINGS)
    self.LocaleLabel:SetText(PREFERRED_LOCALE_LABEL)
    self.DatacenterLabel:SetText(PREFERRED_GUILD_DATACENTER_LOCALITY_LABEL)
    self.LocaleApplyButton:SetMotionScriptsWhileDisabled(true)
    self.DatacenterApplyButton:SetMotionScriptsWhileDisabled(true)
    self.LocaleDropdown:SetWidth(180)
    self.DatacenterDropdown:SetWidth(180)
    self:InitializeLocaleDropdown()
    self:InitializeDatacenterDropdown()
    self:RegisterEvent("GUILD_PREFERRED_PLAY_SETTINGS_UPDATED")
end
function settings:OnShow()
    self:RefreshState()
    if not C_GuildInfo.RequestPreferredPlaySettings() then self:RefreshState() end
end
function settings:OnHide() end
st.clientHooks[name.."Mixin.OnHide"]=true
function settings:OnEvent(event)
    if event=="GUILD_PREFERRED_PLAY_SETTINGS_UPDATED" then self:RefreshState() end
end
local function refresh(self,kind,visible,leader,staged,current,last)
    local dropdown,button=self[kind.."Dropdown"],self[kind.."ApplyButton"]
    dropdown:SetShown(visible)
    button:SetShown(visible)
    self[kind.."Label"]:SetShown(visible)
    if not visible then return end
    self["Initialize"..kind.."Dropdown"](self)
    dropdown:SetEnabled(leader)
    local remaining=last and last>0 and math.max(0,last+self.state.changeCooldownDays*86400-time()) or 0
    button:SetEnabled(leader and self.state.loaded and remaining==0 and staged~=current)
    button.lockoutTooltipText=remaining>0 and PREFERRED_PLAY_SETTINGS_LOCKED_REASON_FORMAT:format(SecondsToTime(remaining)) or nil
end
function settings:RefreshState()
    local s=self.state
    s.loaded,s.preferredLocaleID,s.preferredDatacenterLocalityID,s.lastPreferredLocaleChangeDate,
        s.lastPreferredDatacenterLocalityChangeDate,s.changeCooldownDays=C_GuildInfo.GetPreferredPlaySettings()
    if self.stagedLocaleID==0 then self.stagedLocaleID=s.preferredLocaleID end
    if self.stagedDatacenterLocalityID==0 then self.stagedDatacenterLocalityID=s.preferredDatacenterLocalityID end
    local leader=IsGuildLeader()
    self.NotGuildMasterNotice:SetShown(not leader)
    self.NotGuildMasterNotice:SetText(GUILD_PREFERRED_PLAY_SETTINGS_NO_PERMISSION)
    local locale,region=C_GuildInfo.GetPreferredPlaySettingsFeatures()
    refresh(self,"Locale",locale,leader,self.stagedLocaleID,s.preferredLocaleID,s.lastPreferredLocaleChangeDate)
    refresh(self,"Datacenter",region,leader,self.stagedDatacenterLocalityID,s.preferredDatacenterLocalityID,s.lastPreferredDatacenterLocalityChangeDate)
end
local function menu(self,dropdown,field,options)
    local function selected(id) return self[field]==id end
    local function choose(id) self[field]=id; self:RefreshState() end
    dropdown:SetupMenu(function(_,root)
        local ids,labels=options()
        for i,id in ipairs(ids or {}) do
            local radio=root:CreateButton(labels and labels[i] or tostring(id),nop,id)
            radio:SetIsSelected(selected)
            radio:SetResponder(choose)
        end
    end)
end
function settings:InitializeLocaleDropdown()
    menu(self,self.LocaleDropdown,"stagedLocaleID",C_AccountServices.GetPreferredLocales)
end
function settings:InitializeDatacenterDropdown()
    menu(self,self.DatacenterDropdown,"stagedDatacenterLocalityID",C_AccountServices.GetPreferredDatacenterLocalities)
end
function settings:ApplyLocaleSelection()
    if self.stagedLocaleID~=self.state.preferredLocaleID then C_GuildInfo.SetPreferredPlaySettings(self.stagedLocaleID,0) end
end
function settings:ApplyDatacenterLocalitySelection()
    if self.stagedDatacenterLocalityID~=self.state.preferredDatacenterLocalityID then C_GuildInfo.SetPreferredPlaySettings(0,self.stagedDatacenterLocalityID) end
end
bind(name.."Mixin",settings)

local function enter(button)
    if button.lockoutTooltipText then
        GameTooltip:SetOwner(button,"ANCHOR_RIGHT")
        GameTooltip:SetText(button.lockoutTooltipText)
        GameTooltip:Show()
    end
end
local function leave() GameTooltip:Hide() end
bind(nil,{
    CommunitiesGuildPreferredPlaySettingsFrame_OnLocaleApplyButtonClick=function(button) button:GetParent():ApplyLocaleSelection() end,
    CommunitiesGuildPreferredPlaySettingsFrame_OnDatacenterApplyButtonClick=function(button) button:GetParent():ApplyDatacenterLocalitySelection() end,
    CommunitiesGuildPreferredPlaySettingsFrame_OnLocaleApplyButtonEnter=enter,
    CommunitiesGuildPreferredPlaySettingsFrame_OnDatacenterApplyButtonEnter=enter,
    CommunitiesGuildPreferredPlaySettingsFrame_OnLocaleApplyButtonLeave=leave,
    CommunitiesGuildPreferredPlaySettingsFrame_OnDatacenterApplyButtonLeave=leave,
})
