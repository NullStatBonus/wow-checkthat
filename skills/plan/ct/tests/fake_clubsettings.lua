-- Blizzard_Communities/CommunitiesSettings.lua, CommunitiesAvatarPickerDialog.lua
-- and the role and focus filters from ClubFinder.lua.
local st,installed,era=...
if not rawget(_G,"CommunitiesSettingsDialogMixin") then return end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_clubsettings.lua"
            installed[#installed+1]=path
        end
    end
end

-- The two dialogs are named frames, so their census children need XML scripts.
local function attach(f)
    for _,script in ipairs({"OnEvent","OnShow","OnHide"}) do f:SetScript(script,f[script]) end
    f:OnLoad()
end
function st.setupAvatarPickerDialog(f)
    f:Hide()
    Mixin(f,CommunitiesAvatarPickerDialogMixin)
    f:SetSize(510,480)
    f.ScrollBox=CreateFrame("Frame",nil,f,"WowScrollBoxList")
    f.ScrollBox:SetSize(443,371)
    f.ScrollBar=CreateFrame("EventFrame",nil,f,"MinimalScrollBar")
    f.Selector=CreateFrame("Frame",nil,f,"SelectionFrameTemplate")
    f:SetScript("OnAttributeChanged",f.OnAttributeChanged)
    attach(f)
end
function st.setupClubSettingsDialog(f)
    f:Hide()
    Mixin(f,CommunitiesSettingsDialogMixin)
    f:SetSize(432,740)
    f.ClubFocusDropdown=CreateFrame("DropdownButton",nil,f,"ClubFinderFocusDropdownTemplate")
    f.LookingForDropdown=CreateFrame("DropdownButton",nil,f,"ClubFinderLookingForDropdownTemplate")
    f.LanguageDropdown=CreateFrame("DropdownButton",nil,f,"CommunitiesLanguageDropdown")
    -- The client has a current locale, but an empty offline fixture has no
    -- default. Defer selection until a list or explicit posting locale arrives.
    local setup=f.LanguageDropdown.SetupMenu
    function f.LanguageDropdown:SetupMenu(id)
        if id or #GetAvailableLocaleInfo()>0 then setup(self,id) end
    end
    for _,key in ipairs({"NameEdit","ShortNameEdit"}) do
        local box=CreateFrame("EditBox",nil,f,"InputBoxTemplate")
        box:SetAutoFocus(false)
        box:SetScript("OnTextChanged",function() f:UpdateCreateButton() end)
        f[key]=box
    end
    for key,fn in pairs({ChangeAvatarButton=CommunitiesSettingsDialogChangeAvatarButton_OnClick,
        Accept=CommunitiesSettingsDialogAcceptButton_OnClick,Cancel=CommunitiesSettingsDialogCancelButton_OnClick,
        Delete=CommunitiesSettingsDialogDeleteButton_OnClick}) do
        local b=CreateFrame("Button",nil,f)
        b:SetScript("OnClick",fn)
        f[key]=b
    end
    f.Accept:SetScript("OnEnter",CommunitiesSettingsDialogAcceptButton_OnEnter)
    f.Accept:SetScript("OnLeave",CommunitiesSettingsDialogAcceptButton_OnLeave)
    f.CrossFactionToggle:SetScript("OnEnter",CommunitiesSettingsCrossFactionToggleMixin.OnEnter)
    f.ShouldListClub.Button:SetScript("OnClick",function(b) f:SetDisabledStateOnCommunityFinderOptions(not b:GetChecked()) end)
    f.MinIlvlOnly.Button:SetScript("OnClick",function(b)
        if not b:GetChecked() then
            f.MinIlvlOnly.EditBox:SetText("")
            f.MinIlvlOnly.EditBox.Text:Show()
        end
    end)
    attach(f)
end

-- SelectionFrameTemplate from Blizzard_SharedXML/SecureUIPanelTemplates.lua.
local function selectionButton(key)
    return function(self,...)
        PlaySound(SOUNDKIT.GS_TITLE_OPTION_OK)
        local callback=self:GetParent()[key]
        if callback then callback(self,...) end
    end
end
bind(nil,{
    SelectionFrameOkayButton_OnClick=selectionButton("OnOkay"),
    SelectionFrameCancelButton_OnClick=selectionButton("OnCancel"),
    CommunitiesAvatarPicker_OpenDialog=function(kind,id,okay,cancel)
        local f=CommunitiesAvatarPickerDialog
        f:SetClubType(kind)
        f:SetAvatarId(id)
        f.Selector.OnOkay,f.Selector.OnCancel=okay,cancel
        f:Show()
    end,
})
local picker={}
function picker:OnLoad()
    local view=CreateScrollBoxListGridView(6)
    view:SetElementInitializer("AvatarButtonTemplate",function(b,index) b:Init(index) end)
    view:SetPadding(9,0,0,0,9,9)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
end
function picker:SetupGamepad()
    GamepadBaseDialogMixin.SetupGamepad(self)
    SmartNavigation:SetSmartNavPanelInfoAddedCallback(self,function()
        SmartNavigation:SetScrollFrameForFrame(self,self.ScrollBox)
        local selected=self:ScrollSelectionIntoView()
        if selected then SmartNavigation:SetTargetButtonForFrame(self,selected) end
    end)
end
local function selectorButtons(f,shown)
    f.Selector.CancelButton:SetShown(shown)
    f.Selector.OkayButton:SetShown(shown)
    f.Selector.BottomRightCorner:SetAtlas(shown and "macropopup-bottomright" or "macropopup-bottomright-nobuttons",true)
end
function picker:InitGamepad()
    GamepadBaseDialogMixin.InitGamepad(self)
    selectorButtons(self,false)
end
function picker:UninitGamepad()
    GamepadBaseDialogMixin.UninitGamepad(self)
    selectorButtons(self,true)
end
function picker:SmartNavigationCloseHandler()
    self.Selector.CancelButton:Click()
    return true
end
function picker:ScrollSelectionIntoView()
    local index=table.indexof(self.avatarIdList,self.avatarId)
    if index then
        self.ScrollBox:ScrollToElementDataIndex(index)
        return self.ScrollBox:FindFrame(index)
    end
end
function picker:OnShow()
    self:SetAttribute("shown",true)
    self:RegisterEvent("AVATAR_LIST_UPDATED")
    self.ScrollBox:ScrollToBegin()
    self.avatarIdList=C_Club.GetAvatarIdList(self:GetClubType())
    self:Refresh()
end
function picker:OnHide()
    self:SetAttribute("shown",false)
    self:UnregisterEvent("AVATAR_LIST_UPDATED")
end
function picker:OnEvent(event,kind)
    if event=="AVATAR_LIST_UPDATED" and kind==self:GetClubType() then
        self.avatarIdList=C_Club.GetAvatarIdList(kind)
        self:Refresh()
    end
end
function picker:OnAttributeChanged(name) if name=="hide" then self:Hide() end end
function picker:SetAvatarId(id) self.avatarId=id end
function picker:GetAvatarId() return self.avatarId end
function picker:SetClubType(kind) self.clubType=kind end
function picker:GetClubType() return self.clubType end
function picker:Refresh()
    local provider=CreateIndexRangeDataProvider(self.avatarIdList and #self.avatarIdList or 0)
    self.ScrollBox:SetDataProvider(provider,ScrollBoxConstants.RetainScrollPosition)
end
bind("CommunitiesAvatarPickerDialogMixin",picker)
local avatar={}
function avatar:Init(index)
    local f=CommunitiesAvatarPickerDialog
    self.avatarId=f.avatarIdList[index]
    self.Selected:SetShown(f:GetAvatarId()==self.avatarId)
    C_Club.SetAvatarTexture(self.Icon,self.avatarId,f:GetClubType())
end
function avatar:OnClick()
    CommunitiesAvatarPickerDialog:SetAvatarId(self.avatarId)
    CommunitiesAvatarPickerDialog:Refresh()
end
function avatar:OnSmartNavSelect() self:OnClick() end
function avatar:OnSmartNavClick() CommunitiesAvatarPickerDialog.Selector.OkayButton:Click() end
bind("CommunitiesAvatarButtonMixin",avatar)

local flags=Enum.ClubFinderSettingFlags
local fields={[flags.Dungeons]="playStyleDungeon",[flags.Raids]="playStyleRaids",[flags.PvP]="playStylePvp",
    [flags.RP]="playStyleRP",[flags.Social]="playStyleSocial",[flags.MaxLevelOnly]="maxLevelOnly",
    [flags.EnableListing]="enableListing",[flags.AutoAccept]="autoAccept"}
local function setting(flag)
    local settings=C_ClubFinder.GetClubRecruitmentSettings()
    if fields[flag] then return settings[fields[flag]] end
end
bind(nil,{
    CommunitiesSettingsGetRecruitmentSettingByValue=setting,
    ClubFinderGetRecruitmentSettingByValue=function(flag)
        if flag~=flags.AutoAccept then return setting(flag) end
    end,
})
-- Hidden controls still run the inherited selection translator at load.
bind("ClubFinderDropdownMixin",{OnLoad=function(self)
    WowStyle1DropdownMixin.OnLoad(self)
    self.Label:SetText(self.labelText)
end})
bind("ClubFocusDropdownMixin",{SetupMenu=function(self)
    DropdownButtonMixin.SetupMenu(self,function(_,root)
        root:SetTag("MENU_CLUB_FOCUS")
        local function choose(value) C_ClubFinder.SetRecruitmentSettings(value,true) end
        for _,item in ipairs({{flags.Social,CLUB_FINDER_FOCUS_SOCIAL_LEVELING},{flags.Dungeons,GUILD_INTEREST_DUNGEON},
            {flags.Raids,GUILD_INTEREST_RAID},{flags.PvP,PVP_ENABLED},{flags.RP,GUILD_INTEREST_RP}}) do
            root:CreateRadio(item[2],ClubFinderGetRecruitmentSettingByValue,choose,item[1])
        end
    end)
end})
local specs={}
function specs:GetSpecsList()
    local list={}
    for _,spec in pairs(self.checkedList) do list[#list+1]=spec.specID end
    return list
end
function specs:IsSpecInList(id) return self.checkedList and self.checkedList[id] end
function specs:ModifyTrackedSpecList(name,class,id,add)
    if add and not self.checkedList[id] then self.checkedCount=self.checkedCount+1
    elseif not add and self.checkedList[id] then self.checkedCount=self.checkedCount-1 end
    self.checkedList[id]=add and {specID=id,specName=name,className=class} or nil
end
function specs:SetCheckedList(ids)
    for _,id in ipairs(ids) do
        local _,name,_,_,_,_,class=GetSpecializationInfoByID(id)
        self:ModifyTrackedSpecList(name,class,id,true)
    end
end
local function forRole(role,visit)
    local sex=UnitSex("player")
    local ids=not era and C_SpecializationInfo.GetAllClassIDs()
    for i=1,ids and #ids or GetNumClasses() do
        local class,file,id=GetClassInfo(ids and ids[i] or i)
        if ids then id=ids[i] end
        if id then
            for j=1,C_SpecializationInfo.GetNumSpecializationsForClassID(id) do
                local spec,name,_,_,kind=GetSpecializationInfoForClassID(id,j,sex)
                if role==kind and visit(spec,name,class,file)==false then return false end
            end
        end
    end
    return true
end
function specs:IsEverySpecCheckedForRole(role)
    return forRole(role,function(id) return not not self:IsSpecInList(id) end)
end
function specs:CheckOrUncheckAll(_,role,value)
    forRole(role,function(id,name,class) self:ModifyTrackedSpecList(name,class,id,value) end)
end
function specs:SetupMenu(ids)
    self.checkedCount,self.checkedList=0,{}
    if ids then self:SetCheckedList(ids) end
    self:SetSelectionText(function()
        if self.checkedCount>1 then return CLUB_FINDER_MULTIPLE_ROLES end
        if self.checkedCount==1 then
            local _,spec=next(self.checkedList)
            return TALENT_SPEC_AND_CLASS:format(spec.specName,spec.className)
        end
        return CLUB_FINDER_ANY_FLAG
    end)
    DropdownButtonMixin.SetupMenu(self,function(_,root)
        root:SetTag("MENU_CLUB_LOOKING_FOR")
        local function selected(role) return self:IsEverySpecCheckedForRole(role) end
        local function toggle(role) self:CheckOrUncheckAll(nil,role,not selected(role)) end
        local function checked(id) return self:IsSpecInList(id) end
        for _,entry in ipairs({{"TANK",CLUB_FINDER_TANK},{"HEALER",CLUB_FINDER_HEALER},{"DAMAGER",CLUB_FINDER_DAMAGE}}) do
            local role=entry[1]
            local menu=root:CreateCheckbox(entry[2],selected,toggle,role)
            menu:CreateButton(CHECK_ALL,function() self:CheckOrUncheckAll(nil,role,true) return MenuResponse.Refresh end)
            menu:CreateButton(UNCHECK_ALL,function() self:CheckOrUncheckAll(nil,role,false) return MenuResponse.Refresh end)
            forRole(role,function(id,name,class,file)
                if not class or not file then return end
                local text=GetClassColorObj(file):WrapTextInColorCode(TALENT_SPEC_AND_CLASS:format(name,class))
                menu:CreateCheckbox(text,checked,function(spec)
                    self:ModifyTrackedSpecList(name,class,spec,not self:IsSpecInList(spec))
                end,id)
            end)
        end
    end)
end
bind("ClubLookingForDropdownMixin",specs)

local dialog={}
local response="CLUB_FINDER_RECRUITMENT_POST_RETURNED"
local posted="CLUB_FINDER_POST_UPDATED"
function dialog:SmartNavigationCloseHandler() self.Cancel:Click() return true end
function dialog:UpdatedPostingInformationInit()
    self:RegisterEvent(response)
    if self.clubId and self:GetClubType()==Enum.ClubType.Character and C_ClubFinder.RequestPostingInformationFromClubId(self.clubId) then
        self.waitingForResponseToShow=true
    else self:OnUpdatedPostingInformationRecieved() end
end
function dialog:OnUpdatedPostingInformationRecieved()
    self:UnregisterEvent(response)
    self.waitingForResponseToShow=false
    if not self:IsShown() then self:Show() end
end
function dialog:InitDropdowns()
    self.ClubFocusDropdown:SetupMenu()
    self.LookingForDropdown:SetupMenu()
    self.LanguageDropdown:SetupMenu()
end
function dialog:OnLoad()
    self.ClubFocusDropdown:SetWidth(145)
    self.LookingForDropdown:SetWidth(145)
    self.LanguageDropdown:SetWidth(185)
    self:InitDropdowns()
end
function dialog:OnShow()
    local kind,id=self:GetClubType(),self:GetClubId()
    self.DialogLabel:SetText(kind==Enum.ClubType.BattleNet and COMMUNITIES_SETTINGS_LABEL or COMMUNITIES_SETTINGS_CHARACTER_LABEL)
    local member=C_Club.GetMemberInfoForSelf(id)
    local role=member and member.role
    local recruiter=role==Enum.ClubRoleIdentifier.Owner or role==Enum.ClubRoleIdentifier.Leader
    local character=kind==Enum.ClubType.Character
    self:HideOrShowCommunityFinderOptions(C_ClubFinder.IsEnabled() and character and recruiter
        and C_ClubFinder.GetClubFinderDisableReason()==nil and not C_ClubFinder.IsPostingBanned(id))
    self.CrossFactionToggle:SetShown(character)
    if character then self:UpdateSettingsInfoFromClubInfo() end
    self:SetDisabledStateOnCommunityFinderOptions(not self.ShouldListClub.Button:GetChecked())
    if not era and not GetBuildOption("CrossFactionCommunities") then
        self.CrossFactionToggle:SetShown(false)
        self.CrossFactionToggle.CheckButton:SetChecked(false)
        self.CrossFactionToggle.CheckButton:SetEnabled(false)
    end
    HelpTip:Acknowledge(CommunitiesFrame,CLUB_FINDER_TUTORIAL_POSTING)
    HelpTip:Acknowledge(CommunitiesFrame,CLUB_FINDER_TUTORIAL_LANGUAGE_FILTER)
    self:RegisterEvent(posted)
    CommunitiesFrame:RegisterDialogShown(self)
end
function dialog:OnHide()
    self:UnregisterEvent(posted)
    self:UnregisterEvent(response)
end
function dialog:OnEvent(event)
    if event==posted then self:Hide()
    elseif event==response and self.waitingForResponseToShow then self:OnUpdatedPostingInformationRecieved() end
end
function dialog:SetClubId(id)
    local club=C_Club.GetClubInfo(id)
    if not club then return end
    self.clubId,self.clubType=id,club.clubType
    local bnet=self.clubType==Enum.ClubType.BattleNet
    self.IconPreviewRing:SetAtlas(bnet and "communities-ring-blue" or "communities-ring-gold")
    self:SetAvatarId(club.avatarId)
    self.NameEdit:SetText(club.name)
    self.ShortNameEdit:SetText(club.shortName or "")
    self.Description.EditBox:SetText(club.description)
    self.Description.EditBox.Instructions:SetText(bnet and COMMUNITIES_CREATE_DIALOG_DESCRIPTION_INSTRUCTIONS_BATTLE_NET
        or COMMUNITIES_CREATE_DIALOG_DESCRIPTION_INSTRUCTIONS)
    self.MessageOfTheDay.EditBox:SetText(club.broadcast)
    local cross=self.CrossFactionToggle.CheckButton
    cross:SetChecked(club.crossFaction)
    cross:SetEnabled(not (club.crossFaction and C_Club.DoesCommunityHaveMembersOfTheOppositeFaction(id)))
    local info=C_ClubFinder.GetRecruitingClubInfoFromClubID(id)
    if info then self.clubPostingInfo=info end
end
function dialog:GetClubId() return self.clubId end
function dialog:GetClubType() return self.clubType end
function dialog:SetAvatarId(id)
    self.avatarId=id
    C_Club.SetAvatarTexture(self.IconPreview,id,self.clubType)
end
function dialog:GetAvatarId() return self.avatarId end
function dialog:GetName() return self.NameEdit:GetText() end
function dialog:GetShortName() return self.ShortNameEdit:GetText() end
function dialog:GetDescription() return self.Description.EditBox:GetText() end
function dialog:GetMessageOfTheDay() return self.MessageOfTheDay.EditBox:GetText() end
function dialog:GetCrossFaction() return self.CrossFactionToggle.CheckButton:GetChecked() end
local function validate(f)
    local kind=f:GetClubType()
    return C_Club.ValidateText(kind,f.NameEdit:GetText(),Enum.ClubFieldType.ClubName),
        C_Club.ValidateText(kind,f.ShortNameEdit:GetText(),Enum.ClubFieldType.ClubShortName)
end
function dialog:UpdateCreateButton()
    local name,short=validate(self)
    local ok=Enum.ValidateNameResult.Success
    self.Accept:SetEnabled(name==ok and short==ok)
    if self.Accept:IsMouseOver() then CommunitiesSettingsDialogAcceptButton_OnEnter(self.Accept) end
end
function dialog:PostClub(name)
    if not C_ClubFinder.IsEnabled() then return true end
    local club=C_Club.GetClubInfo(self.clubId)
    local ids=self.LookingForDropdown:GetSpecsList()
    C_ClubFinder.SetRecruitmentSettings(flags.MaxLevelOnly,self.MaxLevelOnly.Button:GetChecked())
    C_ClubFinder.SetRecruitmentSettings(flags.AutoAccept,self.AutoAcceptApplications.Button:GetChecked())
    C_ClubFinder.SetRecruitmentSettings(flags.EnableListing,self.ShouldListClub.Button:GetChecked())
    local level=self.MinIlvlOnly.EditBox:GetNumber()
    local description=self.Description.EditBox:GetText()
    if not club or club.clubType~=Enum.ClubType.Character then return true end
    local success=C_ClubFinder.PostClub(club.clubId,level,name,description,self:GetAvatarId(),ids,
        Enum.ClubFinderRequestType.Community,self:GetCrossFaction())
    return not self.ShouldListClub.Button:GetChecked() and not not success
end
function dialog:ResetClubFinderSettings()
    self.MinIlvlOnly.Button:SetChecked(false)
    self.MinIlvlOnly.EditBox:SetText("")
    self.MinIlvlOnly.EditBox.Text:Show()
    self.MaxLevelOnly.Button:SetChecked(false)
    self.AutoAcceptApplications.Button:SetChecked(false)
    self.ShouldListClub.Button:SetChecked(false)
    C_ClubFinder.SetRecruitmentSettings(flags.Social,true)
    self:InitDropdowns()
end
function dialog:UpdateSettingsInfoFromClubInfo()
    local club=C_Club.GetClubInfo(self.clubId)
    self:ResetClubFinderSettings()
    if not club then return end
    local info=C_ClubFinder.GetRecruitingClubInfoFromClubID(club.clubId)
    if not info then return end
    if info.comment~="" then self.Description.EditBox:SetText(info.comment) end
    self.LookingForDropdown:SetupMenu(info.recruitingSpecIds)
    C_ClubFinder.SetAllRecruitmentSettings(info.recruitmentFlags)
    C_ClubFinder.SetRecruitmentSettings(C_ClubFinder.GetFocusIndexFromFlag(info.recruitmentFlags),true)
    self.ClubFocusDropdown:SetupMenu()
    self.LanguageDropdown:SetupMenu(info.recruitmentLocale)
    local minimum=info.minILvl>0
    self.MinIlvlOnly.EditBox:SetText(minimum and info.minILvl or "")
    self.MinIlvlOnly.EditBox.Text:SetShown(not minimum)
    self.MinIlvlOnly.Button:SetChecked(minimum)
    self.MaxLevelOnly.Button:SetChecked(CommunitiesSettingsGetRecruitmentSettingByValue(flags.MaxLevelOnly))
    self.AutoAcceptApplications.Button:SetChecked(CommunitiesSettingsGetRecruitmentSettingByValue(flags.AutoAccept))
    local checked=CommunitiesSettingsGetRecruitmentSettingByValue(flags.EnableListing)
    if C_ClubFinder.IsPostingBanned(club.clubId) then
        self.ShouldListClub.Button:SetEnabled(false)
        self.ShouldListClub.Label:SetTextColor(LIGHTGRAY_FONT_COLOR:GetRGB())
        self:ResetClubFinderSettings()
    else
        self.ShouldListClub.Button:SetChecked(checked)
        self.ShouldListClub.Button:SetEnabled(true)
    end
end
local options={"AutoAcceptApplications","MaxLevelOnly","MinIlvlOnly"}
local menus={"ClubFocusDropdown","LookingForDropdown","LanguageDropdown"}
function dialog:SetDisabledStateOnCommunityFinderOptions(disable)
    local color=disable and LIGHTGRAY_FONT_COLOR or HIGHLIGHT_FONT_COLOR
    for _,key in ipairs(options) do
        self[key].Button:SetEnabled(not disable)
        self[key].Label:SetTextColor(color:GetRGB())
    end
    for _,key in ipairs(menus) do self[key]:SetEnabled(not disable) end
end
function dialog:HideOrShowCommunityFinderOptions(show)
    local banned=C_ClubFinder.IsPostingBanned(self:GetClubId())
    local warning=banned and C_ClubFinder.IsEnabled()
    show=show and not banned
    self:SetHeight(show and 740 or warning and 500 or 480)
    for _,key in ipairs(options) do
        self[key].Button:SetShown(show)
        self[key].Label:SetShown(show)
    end
    for _,key in ipairs(menus) do self[key]:SetShown(show) end
    self.MinIlvlOnly.EditBox:SetShown(show)
    self.ShouldListClub:SetShown(show)
    self.ClubFinderPostingBannedError:SetText(CLUB_FINDER_BANNED_POSTING_WARNING:format(CLUB_FINDER_COMMUNITY_TYPE))
    self.ClubFinderPostingBannedError:SetShown(warning)
end
bind("CommunitiesSettingsDialogMixin",dialog)
bind("CommunitiesSettingsCrossFactionToggleMixin",{OnEnter=function(self)
    GameTooltip:SetOwner(self.Label,"ANCHOR_TOPLEFT",90)
    GameTooltip_AddNormalLine(GameTooltip,COMMUNITIES_SETTING_CROSS_FACTION_TOOLTIP)
    if not self.CheckButton:IsEnabled() then GameTooltip_AddColoredLine(GameTooltip,COMMUNITIES_SETTING_CROSS_FACTION_TOOLTIP_ERROR,RED_FONT_COLOR) end
    GameTooltip:Show()
end})

local function returnFromPicker(save)
    CommunitiesAvatarPickerDialog:Hide()
    if save then CommunitiesSettingsDialog:SetAvatarId(CommunitiesAvatarPickerDialog:GetAvatarId()) end
    CommunitiesSettingsDialog:UpdatedPostingInformationInit()
    PlaySound(SOUNDKIT.GS_TITLE_OPTION_OK)
end
local function showNameError(button)
    local name,short=validate(button:GetParent())
    name,short=C_Club.GetCommunityNameResultText(name),C_Club.GetCommunityNameResultText(short)
    if not name and not short then GameTooltip:Hide() return end
    if name then name=RED_FONT_COLOR:WrapTextInColorCode(name) end
    if short then short=RED_FONT_COLOR:WrapTextInColorCode(short) end
    local text
    if name and short then text=COMMUNITIES_CREATE_DIALOG_NAME_AND_SHORT_NAME_ERROR:format(name,short)
    elseif name then text=COMMUNITIES_CREATE_DIALOG_NAME_ERROR:format(name)
    else text=COMMUNITIES_CREATE_DIALOG_SHORT_NAME_ERROR:format(short) end
    GameTooltip_SetBasicTooltip(GameTooltip,text,button:GetRight(),button:GetTop(),true)
end
bind(nil,{
    OpenCommunitiesSettingsDialog=function(id)
        CommunitiesSettingsDialog:SetClubId(id)
        CommunitiesSettingsDialog:UpdatedPostingInformationInit()
    end,
    CloseCommunitiesSettingsDialog=function() CommunitiesSettingsDialog:Hide() end,
    CommunitiesSettingsDialogChangeAvatarButton_OnClick=function(self)
        local f=self:GetParent()
        f:Hide()
        CommunitiesAvatarPicker_OpenDialog(f:GetClubType(),f:GetAvatarId(),function() returnFromPicker(true) end,
            function() returnFromPicker(false) end)
        PlaySound(SOUNDKIT.GS_TITLE_OPTION_OK)
    end,
    CommunitiesSettingsDialogAcceptButton_OnEnter=showNameError,
    CommunitiesSettingsDialogAcceptButton_OnLeave=function() GameTooltip:Hide() end,
    CommunitiesSettingsDialogAcceptButton_OnClick=function(self)
        local f=self:GetParent()
        C_Club.EditClub(f:GetClubId(),f:GetName(),f:GetShortName(),f:GetDescription(),f:GetAvatarId(),f:GetMessageOfTheDay(),f:GetCrossFaction())
        if f:PostClub(f:GetName()) then f:Hide() end
        PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
    end,
    CommunitiesSettingsDialogDeleteButton_OnClick=function(self)
        local id=self:GetParent():GetClubId()
        local club=id and C_Club.GetClubInfo(id)
        if club then StaticPopup_Show("CONFIRM_DESTROY_COMMUNITY",nil,nil,club) end
        PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
    end,
    CommunitiesSettingsDialogCancelButton_OnClick=function(self)
        PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
        self:GetParent():Hide()
    end,
    CommunitiesSettingsButton_OnClick=function(self)
        PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
        if CommunitiesSettingsDialog:IsShown() then CloseCommunitiesSettingsDialog()
        else
            local f=self:GetParent():GetParent()
            OpenCommunitiesSettingsDialog(f:GetSelectedClubId())
            HelpTip:Acknowledge(f,CLUB_FINDER_TUTORIAL_POSTING)
        end
    end,
})
