-- Forever Blizzard_DamageMeter/{DamageMeterSessionWindow,DamageMeterSettingsDropdownButton}.lua
local st,installed,era=...
if era or not rawget(_G,"DamageMeterSessionWindowMixin") then return end
local function bind(name,methods)
    local target=_G[name]
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_metermenus.lua"
            installed[#installed+1]=path
        end
    end
end

local window,button={},{}
local metric=Enum.DamageMeterType
local categories={
    {DAMAGE_METER_CATEGORY_DAMAGE,metric.DamageDone,metric.Dps,metric.DamageTaken,metric.AvoidableDamageTaken,metric.EnemyDamageTaken},
    {DAMAGE_METER_CATEGORY_HEALING,metric.HealingDone,metric.Hps},
    {DAMAGE_METER_CATEGORY_ACTIONS,metric.Interrupts,metric.Dispels,metric.Deaths},
}
function window:InitializeDamageMeterTypeDropdown()
    local function selected(id) return self:GetDamageMeterType()==id end
    local function choose(id) self:GetDamageMeterOwner():SetSessionWindowDamageMeterType(self,id) end
    self:GetDamageMeterTypeDropdown():SetupMenu(function(_,root)
        root:SetTag("MENU_DAMAGE_METER_WINDOW_TRACKED_TYPE")
        for _,category in ipairs(categories) do
            local group=root:CreateButton(category[1])
            for i=2,#category do
                local id=category[i]
                group:CreateRadio(st.damageMeterTypeNames[id] or "Unknown",selected,choose,id)
            end
        end
    end)
end

function window:InitializeSessionDropdown()
    local d=self:GetSessionDropdown()
    local long=#(DAMAGE_METER_CURRENT_SESSION_SHORT or "")>1 or #(DAMAGE_METER_OVERALL_SESSION_SHORT or "")>1
    d:SetWidth(long and d.longShortNameWidth or d.shortShortNameWidth)
    local function selected(data) return self:GetSessionType()==data.type and self:GetSessionID()==data.sessionID end
    local function choose(data) self:GetDamageMeterOwner():SetSessionWindowSessionID(self,data.type,data.sessionID) end
    d:SetupMenu(function(_,root)
        root:SetTag("MENU_DAMAGE_METER_SESSIONS")
        for _,session in ipairs(C_DamageMeter.GetAvailableCombatSessions()) do
            local name=session.name
            if not name or name=="" then name=DAMAGE_METER_COMBAT_NUMBER:format(session.sessionID) end
            if session.durationSeconds then name=name.." ["..SecondsToClock(session.durationSeconds).."]" end
            root:CreateRadio(name,selected,choose,{sessionID=session.sessionID})
        end
        root:CreateDivider()
        root:CreateRadio(DAMAGE_METER_CURRENT_SESSION,selected,choose,{type=Enum.DamageMeterSessionType.Current})
        root:CreateRadio(DAMAGE_METER_OVERALL_SESSION,selected,choose,{type=Enum.DamageMeterSessionType.Overall})
    end)
end

function window:InitializeSettingsDropdown()
    self:GetSettingsDropdown():SetupMenu(function(_,root)
        root:SetTag("MENU_DAMAGE_METER_WINDOW_SETTINGS")
        root:CreateButton(DAMAGE_METER_OPEN_SETTINGS,function() Settings.OpenToCategory(Settings.ADVANCED_OPTIONS_CATEGORY_ID) end)
        root:CreateButton(DAMAGE_METER_OPEN_EDIT_MODE,function()
            SettingsPanel:Close(true)
            ShowUIPanel(EditModeManagerFrame)
        end)
        root:CreateSpacer()
        if self:GetDamageMeterOwner():CanMoveOrResizeSessionWindow(self) then
            local lock=not self:IsLocked()
            root:CreateButton(lock and DAMAGE_METER_LOCK_WINDOW or DAMAGE_METER_UNLOCK_WINDOW,function()
                self:GetDamageMeterOwner():SetSessionWindowLocked(self,lock)
            end)
        end
        local disable=not self:IsNonInteractive()
        root:CreateButton(disable and DAMAGE_METER_MAKE_UNINTERACTABLE or DAMAGE_METER_MAKE_INTERACTABLE,function()
            self:GetDamageMeterOwner():SetSessionWindowNonInteractive(self,disable)
        end)
        root:CreateButton(DAMAGE_METER_RESET_ALL_SESSIONS,function() C_DamageMeter.ResetAllCombatSessions() end)
        local hide=root:CreateButton(DAMAGE_METER_HIDE_WINDOW,function() self:GetDamageMeterOwner():HideSessionWindow(self) end)
        hide:SetEnabled(function() return self:GetDamageMeterOwner():CanHideSessionWindow(self) end)
        root:CreateSpacer()
        local add=root:CreateButton(DAMAGE_METER_SHOW_NEW_WINDOW,function() self:GetDamageMeterOwner():ShowNewSecondarySessionWindow() end)
        add:SetEnabled(function() return self:GetDamageMeterOwner():CanShowNewSecondarySessionWindow() end)
    end)
end

function button:GetIcon() return self.Icon end
function button:GetIconAtlas()
    if not self:IsEnabled() then return self.disabled end
    if self:IsDownOver() then return self.hoverPressed end
    if self:IsOver() then return self.hover end
    if self:IsDown() then return self.pressed end
    if self:IsMenuOpen() then return self.open end
    return self.normal
end
function button:OnButtonStateChanged() self:GetIcon():SetAtlas(self:GetIconAtlas(),TextureKitConstants.UseAtlasSize) end
function button:OnMenuOpened(menu)
    DropdownButtonMixin.OnMenuOpened(self,menu)
    self:OnButtonStateChanged()
end
function button:OnMenuClosed(menu,reason)
    DropdownButtonMixin.OnMenuClosed(self,menu,reason)
    self:OnButtonStateChanged()
end
bind("DamageMeterSessionWindowMixin",window)
bind("DamageMeterSettingsDropdownButton",button)
