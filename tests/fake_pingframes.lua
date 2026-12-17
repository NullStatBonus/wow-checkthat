-- Forever SharedXML/PingableType.lua, PingUI and SettingsDefinitions_Frame/PingSystem.lua.
local st,installed,era=...
if era or not rawget(_G,"PingSystemMixin") then return end

local function bind(name,methods)
    local dest=_G
    if name then dest=rawget(_G,name) end
    if not dest then return end
    for k,fn in pairs(methods) do
        local path=name and name.."."..k or k
        if st.generated[path] and dest[k]==st.generated[path] then
            dest[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_pingframes.lua"
            installed[#installed+1]=path
        end
    end
end

local function yes() return true end
local function no() return false end
local base={GetIsPingable=yes,GetAllowRadialWheel=yes,GetTargetInfo=function() return {} end}
-- Base UpdatePingAttributes is an empty extension hook.
function base:UpdatePingAttributes() end
st.clientHooks=st.clientHooks or {}
st.clientHooks["PingableTypeMixin.UpdatePingAttributes"]=true
bind("PingableTypeMixin",base)
local function pingable(kind,methods)
    local name="PingableType_"..kind.."Mixin"
    if not methods.UpdatePingAttributes then st.clientHooks[name..".UpdatePingAttributes"]=true end
    bind(name,methods)
    bind(name,base)
end
pingable("UnitFrame",{GetTargetInfo=function(self)
    return {guid=UnitGUID(self.unit or self:GetAttribute("unit"))}
end})
local function wheel(self)
    return self.unit~="player" or self.PlayerFrameContainer.PlayerPortrait:IsMouseOver()
end
pingable("PlayerUnitFrame",{GetAllowRadialWheel=wheel,GetTargetInfo=function(self)
    return {guid=UnitGUID("player"),isPlayerResource=not wheel(self)}
end})
local function actionTarget(self)
    local a=self:GetActionButtonInfo()
    if a and a.id then
        if a.actionType=="item" then return {itemID=a.id} end
        if not a.actionType or a.actionType=="spell" or (a.actionType=="macro" and a.subType=="spell"
            and C_ActionBar.IsMacroActionWithShowTooltip(self.action)) then return {spellID=a.id} end
    end
    return {}
end
pingable("ActionButton",{
    GetAllowRadialWheel=no, GetTargetInfo=actionTarget,
    GetIsPingable=function(self) return next(actionTarget(self))~=nil end,
    UpdatePingAttributes=function(self)
        if self:HasAction() then self:SetAttribute("ping-receiver",true) else self:ClearAttribute("ping-receiver") end
    end,
})
pingable("CooldownViewerItem",{GetAllowRadialWheel=no,GetTargetInfo=function(self)
    local location=self:GetItemLocation()
    local item=location and C_Item.GetItemID(location)
    if item then return {itemID=item} end
    local category=self:GetSpellCategory()
    if category then return {spellCategoryID=category} end
    return {spellID=self:GetSpellID()}
end})

bind("PingUtil",{
    SendMacroPing=function(kind) C_Ping.SendMacroPing({type=kind}) end,
    TogglePingTarget=function()
        -- Settings panel startup is lazy offline. Register only the two backing CVars used here.
        if not Settings.GetSetting("enablePings") then Settings.RegisterCVarSetting({},"enablePings","boolean",ENABLE_PINGS) end
        if not Settings.GetValue("enablePings") then return end
        if not Settings.GetSetting("pingTarget") then Settings.RegisterCVarSetting({},"pingTarget","number",PING_TARGET_OPTION) end
        local options=Enum.PingTargetOption
        local env=Settings.GetValue("pingTarget")==options.All
        Settings.SetValue("pingTarget",env and options.Environment or options.All)
        ActionStatus:DisplayMessage(env and PING_TARGET_TOGGLED_ENVIRONMENT or PING_TARGET_TOGGLED_ALL)
    end,
})

local events={"GROUP_ROSTER_UPDATE","PARTY_LEADER_CHANGED"}
bind("RaidFrameManagerRestrictPingsButtonMixin",{
    OnShow=function(self) FrameUtil.RegisterFrameForEvents(self,events) self:UpdateCheckedState() end,
    OnHide=function(self) FrameUtil.UnregisterFrameForEvents(self,events) end,
    OnEvent=function(self) self:UpdateCheckedState() end,
    OnClick=function(self)
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        C_PartyInfo.SetRestrictPings(self:GetChecked())
    end,
    UpdateLabel=function(self) self.Text:SetText(IsInRaid() and RAID_MANAGER_RESTRICT_PINGS or RAID_MANAGER_RESTRICT_PINGS_PARTY) end,
    UpdateCheckedState=function(self) self:SetChecked(C_PartyInfo.GetRestrictPings()) end,
    ShouldShow=function() return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") end,
})

local major,minor,revision=(GetBuildInfo() or ""):match("^(%d+)%.(%d+)%.(%d+)")
local showTutorial=major and major*10000+minor*100+revision<=100205
PingSystemMixin.TutorialCutoffVersion=PingSystemMixin.TutorialCutoffVersion or {Major=10,Minor=2,Revision=5}
bind("PingSystemMixin",{
    TutorialCutoffVersionCheck=function() return showTutorial end,
    Init=function(self,category)
        self.category=category
        EventRegistry:RegisterCallback("Settings.CategoryChanged",self.OnCategoryChanged,self)
    end,
    OnCategoryChanged=function(self,category)
        if category==self.category and InputUtil.IsMKBUIEnabled() and GetCVar("pingCategoryTutorialShown")=="0"
            and self:TutorialCutoffVersionCheck() then
            PingSystemTutorial:Show()
            SetCVar("pingCategoryTutorialShown","1")
        end
    end,
})
bind(nil,{PingSystemInitializer=function(category) CreateFromMixins(PingSystemMixin):Init(category) end})
bind("PingSystemTutorialMixin",{
    OnLoad=function(self)
        self:SetParent(UIParent)
        ButtonFrameTemplate_HidePortrait(self)
        ButtonFrameTemplate_HideAttic(self)
        ButtonFrameTemplate_HideButtonBar(self)
        self:SetTitle(PING_SYSTEM_TUTORIAL_LABEL)
        self.DragBar:Init(self)
    end,
    OnShow=function() SettingsPanel.activeCategoryTutorial=true end,
    OnHide=function() SettingsPanel.activeCategoryTutorial=false end,
})
local tutorial=PingSystemTutorial
if tutorial and not tutorial:GetScript("OnShow") and not tutorial:GetScript("OnHide") then
    tutorial:Hide()
    tutorial:SetScript("OnShow",PingSystemTutorialMixin.OnShow)
    tutorial:SetScript("OnHide",PingSystemTutorialMixin.OnHide)
end

-- CTProbe measured direct template creation as forbidden. Only furnish existing children.
local function setup(icon)
    if not icon or icon.SetGUIDMatch then return end
    local child=CreateFrame("Frame",nil,icon)
    icon.IconFrame=child
    child:SetAllPoints(icon)
    child:Hide()
    child.BackgroundMarker=child:CreateTexture(nil,"BACKGROUND")
    child.Icon=child:CreateTexture(nil,"ARTWORK")
    child.BackgroundMarker:SetPoint("CENTER")
    child.Icon:SetPoint("CENTER")
    icon:SetSize(30,30)
    function icon:SetGUIDMatch(match) self.isMatch=match end
    function icon:IsGUIDMatch(id) return self.isMatch and self.isMatch(id) end
    function icon:ClearPing() self.IconFrame:Hide() end
    function icon:ShowPing(kit)
        self.IconFrame.BackgroundMarker:SetAtlas("Ping_Frame_BG_"..kit,TextureKitConstants.UseAtlasSize)
        self.IconFrame.Icon:SetAtlas("Ping_Frame_"..kit,TextureKitConstants.UseAtlasSize)
        self.IconFrame:Show()
    end
    function icon:OnEvent(event,id,kit)
        if event=="UNIT_PING_PIN_ADDED" then
            if self.isRaidFrame and not GetCVarBool("showPingsOnRaidFrames") then return end
            if self:IsGUIDMatch(id) then self:ShowPing(kit) end
        elseif event=="UNIT_PING_PIN_REMOVED" and self:IsGUIDMatch(id) then self:ClearPing() end
    end
    icon:SetScript("OnEvent",icon.OnEvent)
    icon:RegisterEvent("UNIT_PING_PIN_ADDED")
    icon:RegisterEvent("UNIT_PING_PIN_REMOVED")
end
st.frames.setupUnitPingIcon=setup
for _,frame in ipairs({TargetFrame,FocusFrame}) do
    local content=frame.TargetFrameContent and frame.TargetFrameContent.TargetFrameContentContextual
    local icon=content and content.PingIconFrame
    if icon then
        setup(icon)
        icon:SetGUIDMatch(function(id) return not frame.isBossFrame and id==UnitGUID(frame.unit) end)
    end
end
