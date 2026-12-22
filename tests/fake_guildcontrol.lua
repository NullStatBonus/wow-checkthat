-- Blizzard_GuildControlUI and the Classic FriendsFrame guild control popup.
local st,installed,era=...
if not rawget(_G,"GuildControlUI_OnLoad") then return end
local function empty() end
local function bind(methods)
    for key,fn in pairs(methods) do
        if fn==empty then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[key]=true
        end
        if st.generated[key] and _G[key]==st.generated[key] then
            _G[key]=fn
            st.generated[key],st.installedFrom[key]=nil,"fake_guildcontrol.lua"
            installed[#installed+1]=key
        end
    end
end

-- Inline scripts from Blizzard_GuildControlUI.xml.
local function editBox(box,field,save)
    box:SetScript("OnEditFocusGained",function(self)
        self[field]=self:GetText()
        GuildControlUI.activeEditBox=self
    end)
    box:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed",function(self)
        self:SetText(self[field])
        self:ClearFocus()
    end)
    box:SetScript("OnTextChanged",function(self)
        if self[field] and self[field]~=self:GetText() then self:SetTextColor(0,1,0,1) end
    end)
    box:SetScript("OnEditFocusLost",function(self)
        GuildControlUI.activeEditBox=nil
        local text=self:GetText()
        if self[field]~=text and text~="" then save(self,text) else self:SetText(self[field]) end
        self[field]=nil
        self:SetTextColor(1,1,1,1)
    end)
end
function st.setupGuildControlTemplate(f,template)
    if template=="RankChangeTemplate" then
        editBox(f.nameBox,"startName",function(box,text)
            GuildControlSetRank(box:GetParent():GetID())
            GuildControlSaveRank(text)
        end)
    elseif template=="BankTabPermissionTemplate" then
        SmallMoneyFrame_OnLoad(f.buy.money)
        MoneyFrame_SetType(f.buy.money,"STATIC")
        f.buy.button:SetScript("OnClick",function()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
            StaticPopup_Show("CONFIRM_BUY_GUILDBANK_TAB")
        end)
        local owned=f.owned
        owned.viewCB.text:SetText(GUILDCONTROL_VIEW_TAB)
        owned.depositCB.text:SetText(GUILDCONTROL_DEPOSIT_ITEMS)
        owned.viewCB:SetScript("OnClick",GuildControlUI_SetBankTabChange)
        owned.depositCB:SetScript("OnClick",GuildControlUI_SetBankTabChange)
        editBox(owned.editBox,"startValue",GuildControlUI_SetBankTabWithdrawChange)
    end
end
local function dropdown(f,key)
    return CreateFrame("DropdownButton",key,f,"WowStyle1DropdownTemplate")
end
local function setupOrder(f)
    f:Hide()
    local first=CreateFrame("Frame","GuildControlUIRankOrderFrameRank1",f,"RankChangeTemplate")
    first:SetID(1)
    first.deleteButton:Disable()
    first.upButton:Disable()
    first.downButton:Disable()
    f.newButton=GuildControlUIRankOrderFrameNewButton
    f.dupButton=GuildControlUIRankOrderFrameDupButton
    f.dupButton:Hide()
    f.newButton:SetScript("OnClick",GuildControlUI_AddRankButton_OnClick)
    f:SetScript("OnShow",GuildControlUI_RankOrder_Update)
end
local function permissionClicked(self)
    local rank=GuildControlUI.currentRank
    if self:GetID()==18 and not self:GetChecked() and GetNumMembersInRank(rank)>0 then
        self:SetChecked(true)
        StaticPopup_Show("CONFIRM_RANK_AUTHENTICATOR_REMOVE",REMOVE_AUTHENTICATOR_FROM_RANK:format(GuildControlGetRankName(rank)),nil,self)
    else GuildControlUI_CheckClicked(self) end
end
local function setupPermissions(f)
    f:Hide()
    f.dropdown=dropdown(f,"GuildControlUIRankSettingsFrameRankDropdown")
    f.OfficerCheckbox=GuildControlUIRankSettingsFrameOfficerCheckbox
    f.InviteCheckbox=GuildControlUIRankSettingsFrameCheckbox5
    for i=1,22 do
        local b=i==22 and f.OfficerCheckbox or _G["GuildControlUIRankSettingsFrameCheckbox"..i]
        if b then
            b:SetID(i)
            b:SetScript("OnClick",permissionClicked)
            if i~=22 then b.text=_G[b:GetName().."Text"] or b.text end
        end
    end
    f.goldBox=GuildControlUIRankSettingsFrameGoldBox
    editBox(f.goldBox,"startValue",function(_,text)
        SetGuildBankWithdrawGoldLimit(text)
        GuildControlSaveRank()
    end)
    GuildControlRankSettings_OnLoad(f)
end
local function setupBank(f)
    f:Hide()
    f.dropdown=dropdown(f,"GuildControlUIRankBankFrameRankDropdown")
    f.inset=GuildControlUIRankBankFrameInset
    local scroll=CreateFrame("ScrollFrame","GuildControlUIRankBankFrameInsetScrollFrame",f.inset,"ScrollFrameTemplate")
    scroll:SetSize(258,294)
    scroll:SetScrollChild(CreateFrame("Frame",nil,scroll))
    f.inset.scrollFrame=scroll
    GuildControlUI_BankFrame_OnLoad(f.inset)
    GuildControlRankBank_OnLoad(f)
end
local function onShow(self)
    self.numSkipUpdates=0
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    if not era and GuildControlUI.selectedTab==4 then ResetDiscordSettings() end
end
function st.setupGuildControlUI(f)
    f:Hide()
    f.dropdown=dropdown(f,"GuildControlUINavigationDropdown")
    f.orderFrame=GuildControlUIRankOrderFrame
    f.rankPermFrame=GuildControlUIRankSettingsFrame
    f.bankTabFrame=GuildControlUIRankBankFrame
    setupOrder(f.orderFrame)
    setupBank(f.bankTabFrame)
    setupPermissions(f.rankPermFrame)
    if not era then
        local discord=GuildControlUIRankDiscordFrame
        f.discordFrame=discord
        discord:Hide()
        discord.channelDropdown=dropdown(discord)
        discord.serverDropdown=dropdown(discord)
        GuildControlRankDiscord_OnLoad(discord)
    end
    f:SetScript("OnEvent",GuildControlUI_OnEvent)
    f:SetScript("OnShow",era and onShow or GuildControlUI_OnShow)
    f:SetScript("OnHide",function()
        StaticPopup_Hide("CONFIRM_RANK_AUTHENTICATOR_REMOVE")
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)
    GuildControlUI_OnLoad(f)
end

local function refresh()
    local f=GuildControlUI
    f.rankUpdate(f.currFrame)
end
local function clearFocus()
    local box=GuildControlUI.activeEditBox
    if box then box:ClearFocus() end
end
local function selectRank(index)
    clearFocus()
    StaticPopup_Hide("CONFIRM_RANK_AUTHENTICATOR_REMOVE")
    GuildControlUI.numSkipUpdates=0
    GuildControlUI.currentRank=index
    GuildControlSetRank(index)
    refresh()
end
local function rankMenu(_,root)
    root:SetTag("MENU_GUILD_RANK")
    local function selected(i) return GuildControlUI.currentRank==i end
    for i=2,GuildControlGetNumRanks() do root:CreateRadio(GuildControlGetRankName(i),selected,selectRank,i) end
end
local function rankDropdown(f)
    f.dropdown:SetWidth(180)
    f.dropdown:SetupMenu(rankMenu)
end
local function scrollFrame(f)
    f:GetParent().scrollFrame=f.scrollFrame
    f.scrollFrame.update=refresh
    f.scrollFrame.stepSize=8
end
local function selectPage(tab)
    local f=GuildControlUI
    f.selectedTab,f.numSkipUpdates=tab,0
    StaticPopup_Hide("CONFIRM_RANK_AUTHENTICATOR_REMOVE")
    GuildControlUIRankSettingsFrame:Hide()
    GuildControlUIRankOrderFrame:Hide()
    GuildControlUIRankBankFrame:Hide()
    if not era then GuildControlUIRankDiscordFrame:Hide() end
    if tab==1 then
        GuildControlUIRankOrderFrame:Show()
        f.currFrame,f.rankUpdate=f.orderFrame,GuildControlUI_RankOrder_Update
    elseif tab==2 then
        f.currFrame,f.rankUpdate=f.rankPermFrame,GuildControlUI_RankPermissions_Update
        GuildControlUIRankSettingsFrame:Show()
        refresh()
    elseif tab==3 then
        f.currFrame,f.rankUpdate=f.bankTabFrame,GuildControlUI_BankTabPermissions_Update
        GuildControlUIRankBankFrame:Show()
        refresh()
    elseif not era and tab==4 then
        f.currFrame,f.rankUpdate=f.discordFrame,GuildControlUI_Discord_Update
        GuildControlUIRankDiscordFrame:Show()
        refresh()
        ResetDiscordSettings()
    end
end
local function setupMenu(drop)
    drop:SetWidth(159)
    drop:SetupMenu(function(_,root)
        root:SetTag("MENU_GUILD_PERMISSIONS")
        local function selected(i) return GuildControlUI.selectedTab==i end
        if era or IsGuildLeader() then
            root:CreateRadio(GUILDCONTROL_GUILDRANKS,selected,selectPage,1)
            root:CreateRadio(GUILDCONTROL_RANK_PERMISSIONS,selected,selectPage,2)
            if C_GuildBank.IsGuildBankEnabled() then root:CreateRadio(GUILDCONTROL_BANK_PERMISSIONS,selected,selectPage,3) end
        end
        if not era and C_Discord.IsEnabled() then
            root:CreateRadio(GUILDCONTROL_DISCORD_SETTINGS:format(CreateAtlasMarkup("UI-ChatIcon-Discord")),selected,selectPage,4)
        end
    end)
end
local ui={GuildControlUI_SubmitChanges=empty,GuildControlUI_OnShow=onShow,GuildControlRankBank_OnLoad=rankDropdown,
    GuildControlUI_BankFrame_OnLoad=scrollFrame,GuildControlUI_DiscordFrame_OnLoad=scrollFrame}
function ui.GuildControlUI_SetupSelected(selected)
    selectPage(selected)
    setupMenu(GuildControlUI.dropdown)
end
function ui.GuildControlUI_Setup() GuildControlUI_SetupSelected(IsGuildLeader() and 1 or 4) end
function ui.GuildControlUI_OnLoad(self)
    local f=GuildControlUI
    self:RegisterEvent("GUILD_RANKS_UPDATE")
    f.numSkipUpdates=0
    if era then
        f.selectedTab,f.currFrame,f.rankUpdate=1,f.orderFrame,GuildControlUI_RankOrder_Update
        GuildControlUIRankOrderFrame:Show()
        setupMenu(self.dropdown)
    else
        f.selectedDiscordServer,f.selectedDiscordChannel=-1,-1
        GuildControlUI_Setup()
    end
    for i=1,NUM_RANK_FLAGS do
        local text=_G["GuildControlUIRankSettingsFrameCheckbox"..i.."Text"]
        if text then text:SetText(_G["GUILDCONTROL_OPTION"..i]) end
    end
    self.currentRank=2
    GuildControlSetRank(2)
    if not C_GuildBank.IsGuildBankEnabled() then GuildControlUIRankPermissions_HideGuildBankOptions(self) end
    self:RegisterEvent("GUILDBANK_UPDATE_TABS")
    if not era then self:RegisterEvent("GUILD_RANKS_UPDATE_ACTIVE_PLAYER") end
end
local function shouldRefresh(f)
    f.numSkipUpdates=math.max(f.numSkipUpdates-1,0)
    return f.numSkipUpdates==0
end
function ui.GuildControlUI_OnEvent(self,event)
    if not era and event=="GUILD_RANKS_UPDATE_ACTIVE_PLAYER" then GuildControlUI_Setup() return end
    if not C_CVar.GetCVarBool("useClassicGuildUI") and shouldRefresh(GuildControlUI) then refresh() end
end
function ui.GuildControlUIRankPermissions_HideGuildBankOptions()
    GuildControlUIRankSettingsFrameBankBg:Hide()
    GuildControlUIRankSettingsFrameBankLabel:Hide()
    GuildControlUIRankSettingsFrameCheckbox15:Hide()
    GuildControlUIRankSettingsFrameCheckbox16:Hide()
    GuildControlUIRankSettingsFrameCheckbox19:Hide()
    GuildControlUIRankSettingsFrameGoldBox:Hide()
end
function ui.GuildControlRankSettings_OnLoad(self)
    self.OfficerPermissions:SetText(table.concat(GUILD_OFFICER_PERMISSION_STRINGS,"|n"))
    self.OfficerCheckbox.text:SetFontObject("GameFontHighlightSmall")
    self.OfficerCheckbox.text:SetText(GUILD_CONTROL_RANK_PERMISSION_HAS_OFFICER_PRIVLEGES)
    self.OfficerCheckbox:Enable()
    rankDropdown(self)
end
local function chooseRank(self)
    local f=self:GetParent()
    if f.currentRank<2 or f.currentRank>GuildControlGetNumRanks() then f.currentRank=2 end
    GuildControlSetRank(f.currentRank)
    return f.currentRank
end
local function showLimit(box,canEdit,amount)
    box.mask:SetShown(not canEdit)
    if canEdit and box:HasFocus() then box.startValue=amount return end
    if box:HasFocus() then box:ClearFocus() end
    box:SetText(amount)
    box:SetTextColor((canEdit and HIGHLIGHT_FONT_COLOR or GRAY_FONT_COLOR):GetRGB())
end
function ui.GuildControlUI_RankPermissions_Update(self)
    local rank=chooseRank(self)
    local flags=C_GuildInfo.GuildControlGetRankFlags(rank)
    local prefix=self:GetName().."Checkbox"
    for i=1,NUM_RANK_FLAGS do
        local b=_G[prefix..i]
        if b then b:SetChecked(flags[i]) end
    end
    self.OfficerCheckbox:SetChecked(flags[self.OfficerCheckbox:GetID()])
    showLimit(self.goldBox,flags[15] or flags[16],GetGuildBankWithdrawGoldLimit())
    local b=_G[prefix.."18"]
    local tip
    if rank==GuildControlGetNumRanks() then tip=AUTHENTICATOR_GUILD_RANK_LAST
    elseif GetNumMembersInRank(rank)>0 and not b:GetChecked() then tip=AUTHENTICATOR_GUILD_RANK_IN_USE end
    b.text:SetFontObject(tip and "GameFontDisableSmall" or "GameFontHighlightSmall")
    b:SetEnabled(tip==nil)
    b.tooltipFrame.tooltip=tip
end
function ui.GuildControlUI_SetBankTabChange(self)
    SetGuildBankTabPermissions(self:GetParent():GetParent().tabIndex,self:GetID(),self:GetChecked())
end
function ui.GuildControlUI_SetBankTabWithdrawChange(self)
    local text=self:GetText()
    SetGuildBankTabItemWithdraw(self:GetParent():GetParent().tabIndex,tonumber(text) and text or 0)
end
function ui.GuildControlUI_BankTabPermissions_Update(self)
    chooseRank(self)
    local count=GetNumGuildBankTabs()
    local total=count+(count<MAX_BUY_GUILDBANK_TABS and 1 or 0)
    local scroll=self.scrollFrame
    scroll:SetPoint("BOTTOMRIGHT",-28,8)
    for i=1,total do
        local tab=_G["GuildControlBankTab"..i]
        if not tab then
            tab=CreateFrame("Frame","GuildControlBankTab"..i,scroll:GetScrollChild(),"BankTabPermissionTemplate")
            if GuildControlUI_LocalizeBankTab then GuildControlUI_LocalizeBankTab(tab) end
            if i==1 then tab:SetPoint("TOPLEFT",0,0)
            else tab:SetPoint("TOPLEFT",_G["GuildControlBankTab"..(i-1)],"BOTTOMLEFT",0,-BANK_TAB_OFFSET) end
        end
        tab:SetWidth(scroll:GetWidth())
        tab:Show()
        tab.buy:SetShown(i>count)
        tab.owned:SetShown(i<=count)
        if i>count then
            local cost=GetGuildBankTabCost()
            tab.buy.money:SetShown(cost~=nil)
            local enough=cost~=nil and GetMoney()+GetGuildBankMoney()>=cost
            tab.buy.button:SetEnabled(enough)
            if cost then
                SetMoneyFrameColor(tab.buy.money:GetName(),enough and "white" or "red")
                MoneyFrame_Update(tab.buy.money:GetName(),cost)
            end
        else
            tab.tabIndex=i
            local name,icon=GetGuildBankTabInfo(i)
            local view,deposit,_,amount=GetGuildBankTabPermissions(i)
            local owned=tab.owned
            owned.tabName:SetText(name)
            owned.tabIcon:SetTexture(icon)
            owned.viewCB:SetChecked(view)
            owned.depositCB:SetChecked(deposit)
            owned.depositCB:SetEnabled(view)
            owned.depositCB.text:SetTextColor((view and HIGHLIGHT_FONT_COLOR or GRAY_FONT_COLOR):GetRGB())
            showLimit(owned.editBox,view,amount)
        end
    end
    for i=total+1,MAX_GUILDBANK_TABS do
        local tab=_G["GuildControlBankTab"..i]
        if not tab then break end
        tab:Hide()
    end
end
local function shiftButton(b,allowed,boundary)
    b:SetEnabled(allowed)
    b.tooltip=not allowed and boundary and AUTHENTICATOR_GUILD_RANK_CHANGE or nil
end
function ui.GuildControlUI_RankOrder_Update(self)
    local count=GuildControlGetNumRanks()
    self.newButton:SetShown(count~=MAX_GUILDRANKS)
    if count==MAX_GUILDRANKS then self.dupButton:Hide() end
    local prefix=self:GetName().."Rank"
    for i=1,count do
        local f=_G[prefix..i]
        if not f then
            f=CreateFrame("FRAME",prefix..i,self,"RankChangeTemplate")
            f:SetPoint("TOP",_G[prefix..(i-1)],"BOTTOM",0,-7)
            f:SetID(i)
        end
        f:Show()
        f.rankLabel:SetText(RANK.." "..i..":")
        f.nameBox:SetText(GuildControlGetRankName(i))
        if count==2 then
            f.deleteButton:Disable()
            f.deleteButton.tooltip=nil
            f.upButton:Disable()
            f.downButton:Disable()
        elseif i>1 then
            local tip
            if GetNumMembersInRank(i)~=0 then tip=ERR_GUILD_RANK_IN_USE
            elseif i==count and C_GuildInfo.GuildControlGetRankFlags(i-1)[18] then tip=AUTHENTICATOR_GUILD_RANK_CHANGE end
            f.deleteButton:SetEnabled(tip==nil)
            f.deleteButton.tooltip=tip
            local up,down=GuildControlGetAllowedShifts(i)
            shiftButton(f.upButton,up,i==count)
            shiftButton(f.downButton,down,i==count-1)
        end
    end
    for i=count+1,MAX_GUILDRANKS do
        local f=_G[prefix..i]
        if f then f:Hide() end
    end
end
local function checkSound(self)
    PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end
function ui.GuildControlUI_CheckClicked(self)
    checkSound(self)
    GuildControlUI.numSkipUpdates=GuildControlUI.numSkipUpdates+1
    GuildControlSetRankFlag(self:GetID(),self:GetChecked())
end
function ui.GuildControlUI_AddRankButton_OnClick()
    clearFocus()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
    GuildControlAddRank(GUILD_NEW_RANK)
end
function ui.GuildControlUI_RemoveRankButton_OnClick(self)
    clearFocus()
    GuildControlDelRank(self:GetParent():GetID())
end
local function shift(self,fn)
    clearFocus()
    self:SetButtonState("NORMAL")
    GuildControlUI_DisableRankButtons()
    fn(self:GetParent():GetID())
end
function ui.GuildControlUI_ShiftRankDownButton_OnClick(self) shift(self,GuildControlShiftRankDown) end
function ui.GuildControlUI_ShiftRankUpButton_OnClick(self) shift(self,GuildControlShiftRankUp) end
function ui.GuildControlUI_DisableRankButtons()
    for i=1,GuildControlGetNumRanks() do
        local f=_G["GuildControlUIRankOrderFrameRank"..i]
        f.downButton:Disable()
        f.upButton:Disable()
    end
end
function ui.GuildControlUIRankDropdown_OnClick(self) selectRank(self:GetID()+1) end
bind(ui)

local extras={}
function extras.GuildControlUI_LoadUI() return LoadAddOnWithErrorHandling("Blizzard_GuildControlUI") end
function extras.GuildControlUI_Show()
    if GuildControlUI_LoadUI() then ShowUIPanel(GuildControlUI) end
end
function extras.ResetDiscordSettings()
    GuildControlUI.selectedDiscordServer=-1
    GuildControlUI.selectedDiscordChannel=-1
    C_Discord.UpdateDiscordServers()
    C_Discord.UpdateGuildLobby()
end
function extras.GuildControlUI_SetupDiscord()
    C_Discord.Authorize()
    refresh()
end
function extras.GuildControlUI_UnlinkDiscord()
    C_Discord.GuildUnlink()
    refresh()
end
function extras.GuildControlRankDiscord_OnLoad(self)
    self:RegisterEvent("DISCORD_LINK_UPDATE")
    self:RegisterEvent("DISCORD_STATUS_UPDATE")
    self:RegisterEvent("DISCORD_SERVER_LIST_UPDATE")
    self:RegisterEvent("DISCORD_GUILD_LOBBY_UPDATE")
    self:SetScript("OnEvent",refresh)
    self.channelButton:SetScript("OnClick",function()
        local f=GuildControlUI
        if f.selectedDiscordChannel~=-1 then C_Discord.GuildLink(f.selectedDiscordServer,f.selectedDiscordChannel) end
    end)
end
function extras.GuildControlDiscord_Loaded_OnLoad(self)
    self:RegisterEvent("DISCORD_GUILD_SETTINGS_UPDATE")
end
function extras.GuildControlDiscord_SetGuildSettingsCheckboxes(self)
    self.SeparateStream.Button:SetChecked(C_Discord.IsGuildSettingSet(Enum.DiscordGuildSettings.SeparateStream))
end
function extras.GuildControlDiscord_Loaded_OnEvent(self,event)
    if event=="DISCORD_GUILD_SETTINGS_UPDATE" then GuildControlDiscord_SetGuildSettingsCheckboxes(self) end
end
bind(extras)
if not era then return end

-- Classic/FriendsFrame.xml
function st.setupGuildControlPopupFrame(f)
    f:Hide()
    f:SetSize(320,457)
    f.numSkipUpdates=0
    if not FriendsFrame.numTabs then PanelTemplates_SetNumTabs(FriendsFrame,FRIEND_TAB_COUNT) end
    FriendsFrame.playersInBotRank=FriendsFrame.playersInBotRank or 0
    UIPanelWindows.FriendsFrame=UIPanelWindows.FriendsFrame or {area="left",pushable=0,whileDead=1}
    GuildControlPopupFrameDropdown_OnLoad(dropdown(f,"GuildControlPopupFrameDropdown"))
    local group=GuildControlPopupFrameCheckboxes
    group.PermissionCheckboxes={}
    local function click(b)
        if b:GetID()<15 then f.numSkipUpdates=f.numSkipUpdates+1 end
        checkSound(b)
        GuildControlSetRankFlag(b:GetID(),b:GetChecked())
        GuildControlPopupAcceptButton:Enable()
    end
    for index,i in ipairs({1,3,5,7,9,11,13,2,4,6,8,10,12,16,15}) do
        local b=CreateFrame("CheckButton","GuildControlPopupFrameCheckbox"..i,group,"GuildControlPopupFrameCheckboxTemplate")
        b:SetID(i)
        group.PermissionCheckboxes[index]=b
        b:SetScript("OnClick",click)
    end
    local tabs=GuildControlPopupFrameTabPermissions
    local function tabCheck(b)
        SetPendingGuildBankTabPermissions(tabs.selectedTab,b:GetID(),b:GetChecked())
        GuildControlPopupAcceptButton:Enable()
        if b:GetID()==1 then GuildControlPopup_UpdateBankTabOptions(b:GetChecked()) end
    end
    for i,b in ipairs({GuildControlTabPermissionsViewTab,GuildControlTabPermissionsDepositItems,GuildControlTabPermissionsUpdateText}) do
        b:SetID(i)
        b:SetScript("OnClick",tabCheck)
    end
    local function enableAccept() GuildControlPopupAcceptButton:Enable() end
    for _,box in ipairs({GuildControlPopupFrameEditBox,GuildControlWithdrawGoldEditBox,GuildControlWithdrawItemsEditBox}) do
        box:SetScript("OnEditFocusGained",enableAccept)
        box:SetScript("OnEnterPressed",function(self) self:ClearFocus() enableAccept() end)
        box:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    end
    GuildControlWithdrawGoldEditBox:SetScript("OnTextChanged",function(self)
        if self:GetText()~=UNLIMITED then
            enableAccept()
            f.goldChanged=1
        end
    end)
    GuildControlWithdrawItemsEditBox:SetScript("OnTextChanged",function(self)
        local text=self:GetText()
        if text and text~="" and text~=UNLIMITED then SetPendingGuildBankTabWithdraw(tabs.selectedTab,tonumber(text)) end
    end)
    for i=1,MAX_GUILDBANK_TABS do
        local b=_G["GuildBankTabPermissionsTab"..i]
        if b then -- Era has none
            b:SetID(i)
            b:SetScript("OnClick",function(self) GuildBankTabPermissionsTab_OnClick(self:GetID()) end)
        end
    end
    GuildControlPopupAcceptButton:SetScript("OnClick",GuildControlPopupAcceptButton_OnClick)
    GuildControlPopupFrameRemoveRankButton:SetScript("OnClick",GuildControlPopupFrameRemoveRankButton_OnClick)
    GuildControlPopupFrameAddRankButton:SetScript("OnClick",function() StaticPopup_Show("ADD_GUILDRANK") end)
    GuildControlPopupFrameCancelButton:SetScript("OnClick",function() f:Hide() end)
    f:SetScript("OnShow",GuildControlPopupFrame_OnShow)
    f:SetScript("OnHide",GuildControlPopupFrame_OnHide)
    GuildControlPopupFrame_OnLoad()
end

-- Classic/FriendsFrame.lua
local popup={}
local function eachPermission(fn)
    for _,b in ipairs(GuildControlPopupFrameCheckboxes.PermissionCheckboxes) do fn(b) end
end
function popup.GuildControlPopupFrame_OnLoad()
    eachPermission(function(b) b.Text:SetText(_G["GUILDCONTROL_OPTION"..b:GetID()]) end)
    GuildControlTabPermissionsViewTabText:SetText(GUILDCONTROL_VIEW_TAB)
    GuildControlTabPermissionsDepositItemsText:SetText(GUILDCONTROL_DEPOSIT_ITEMS)
    GuildControlTabPermissionsUpdateTextText:SetText(GUILDCONTROL_OPTION19)
    ClearPendingGuildBankPermissions()
    if not C_GuildBank.IsGuildBankEnabled() then GuildControlPopupFrame_HideGuildBankOptions() end
end
function popup.GuildControlPopupFrame_SetAllCheckboxesEnabled(enabled)
    eachPermission(function(b) b:SetEnabled(enabled) end)
end
function popup.GuildControlCheckboxUpdate(flags)
    eachPermission(function(b) b:SetChecked(flags[b:GetID()]) end)
end
function popup.GuildControlPopupFrame_Initialize()
    local f=GuildControlPopupFrame
    if f.initialized then return end
    GuildControlSetRank(1)
    GuildBankTabPermissionsTab_OnClick(1)
    GuildControlPopupFrameDropdownButton_ClickedRank(1)
    f:SetScript("OnEvent",GuildControlPopupFrame_OnEvent)
    f.initialized=1
    f.rank=GuildControlGetRankName(1)
end
function popup.GuildControlPopupFrame_OnShow()
    local f=GuildControlPopupFrame
    FriendsFrame:SetAttribute("UIPanelLayout-defined",nil)
    FriendsFrame.guildControlShow=1
    GuildControlPopupAcceptButton:Disable()
    GuildControlPopupFrame_Initialize()
    GuildControlPopupframe_Update()
    UIPanelWindows.FriendsFrame.width=FriendsFrame:GetWidth()+f:GetWidth()
    UpdateUIPanelPositions(FriendsFrame)
    f:RegisterEvent("GUILD_RANKS_UPDATE")
end
function popup.GuildControlPopupFrame_OnEvent()
    local f=GuildControlPopupFrame
    if not IsGuildLeader(UnitName("player")) then f:Hide() return end
    local rank=GuildControlGetRank()
    if rank>=1 and rank<=GuildControlGetNumRanks() then GuildControlPopupFrameDropdown:GenerateMenu() end
    GuildControlPopupframe_Update(false,not shouldRefresh(f))
end
function popup.GuildControlPopupFrame_OnHide()
    FriendsFrame:SetAttribute("UIPanelLayout-defined",nil)
    FriendsFrame.guildControlShow=0
    UIPanelWindows.FriendsFrame.width=FriendsFrame:GetWidth()
    UpdateUIPanelPositions()
    GuildControlPopupFrame.goldChanged=nil
    GuildControlPopupFrame:UnregisterEvent("GUILD_ROSTER_UPDATE")
end
function popup.GuildControlPopupframe_Update(loadPending,skip)
    local rank,f=GuildControlGetRank(),GuildControlPopupFrame
    GuildControlPopupFrameEditBox:SetText(GuildControlGetRankName(rank))
    if f.previousSelectedRank and rank~=f.previousSelectedRank then ClearPendingGuildBankPermissions() end
    f.previousSelectedRank=rank
    if not skip then GuildControlCheckboxUpdate(C_GuildInfo.GuildControlGetRankFlags(rank)) end
    GuildControlPopupFrame_SetAllCheckboxesEnabled(rank~=1)
    GuildControlPopupframe_UpdateGoldWithdrawalOptions(rank==1)
    GuildControlPopupframe_UpdateItemWithdrawalOptions(loadPending,rank==1)
end
local function showAmount(box,digits,amount)
    box:SetMaxLetters(amount<0 and 0 or digits)
    box:SetNumeric(amount>=0)
    box:SetText(amount<0 and UNLIMITED or amount)
end
local function paint(label,active)
    label:SetVertexColor((active and NORMAL_FONT_COLOR or GRAY_FONT_COLOR):GetRGB())
end
local function maskLimit(box,mask,active)
    box:SetTextColor((active and HIGHLIGHT_FONT_COLOR or GRAY_FONT_COLOR):GetRGB())
    mask:SetShown(not active)
    box:ClearFocus()
end
function popup.GuildControlPopupframe_UpdateGoldWithdrawalOptions(leader)
    local enabled=GuildControlPopupFrameCheckbox15:GetChecked() or GuildControlPopupFrameCheckbox16:GetChecked()
    showAmount(GuildControlWithdrawGoldEditBox,MAX_GOLD_WITHDRAW_DIGITS,GetGuildBankWithdrawGoldLimit())
    paint(GuildControlWithdrawGoldAmountText,leader or enabled)
    maskLimit(GuildControlWithdrawGoldEditBox,GuildControlWithdrawGoldEditBoxMask,not leader and enabled)
end
function popup.GuildControlPopupframe_UpdateItemWithdrawalOptions(loadPending,leader)
    local index=GuildControlPopupFrameTabPermissions.selectedTab
    local view,deposit,update,amount=GetGuildBankTabPermissions(index)
    if loadPending then
        local p=PENDING_GUILDBANK_PERMISSIONS[index]
        view=p[GuildControlTabPermissionsViewTab:GetID()] or view
        deposit=p[GuildControlTabPermissionsDepositItems:GetID()] or deposit
        update=p[GuildControlTabPermissionsUpdateText:GetID()] or update
        amount=p.withdraw or amount
    end
    showAmount(GuildControlWithdrawItemsEditBox,MAX_ITEM_WITHDRAW_DIGITS,amount)
    GuildControlTabPermissionsViewTab:SetChecked(view)
    GuildControlTabPermissionsDepositItems:SetChecked(deposit)
    GuildControlTabPermissionsUpdateText:SetChecked(update)
    GuildControlPopup_UpdateBankTabOptions(view,leader)
    local count=GetNumGuildBankTabs()
    for i=1,MAX_GUILDBANK_TABS do
        local prefix="GuildBankTabPermissionsTab"..i
        local tab=_G[prefix]
        tab:SetShown(i<=count)
        if i<=count then
            tab:Enable()
            tab.tooltip=GetGuildBankTabInfo(i)
            local bg,selected=_G[prefix.."Background"],index==i
            if selected then tab:LockHighlight() else tab:UnlockHighlight() end
            bg:SetTexCoord(0,1,0,selected and 1 or .875)
            bg:SetHeight(selected and 32 or 28)
            _G[prefix.."Text"]:SetPoint("CENTER",bg,"CENTER",0,selected and -3 or -5)
        end
    end
end
function popup.GuildControlPopup_UpdateBankTabOptions(view,leader)
    local hasTabs=GetNumGuildBankTabs()>0
    local visible=hasTabs and view
    GuildControlTabPermissionsViewTab:SetEnabled(hasTabs and not leader)
    GuildControlTabPermissionsDepositItems:SetEnabled(visible and not leader)
    GuildControlTabPermissionsUpdateText:SetEnabled(visible and not leader)
    paint(GuildBankTabLabel,hasTabs)
    paint(GuildControlTabPermissionsViewTabText,hasTabs)
    paint(GuildControlTabPermissionsDepositItemsText,visible)
    paint(GuildControlTabPermissionsUpdateTextText,visible)
    paint(GuildControlTabPermissionsWithdrawItemsText,visible)
    maskLimit(GuildControlWithdrawItemsEditBox,GuildControlWithdrawItemsEditBoxMask,visible and not leader)
end
function popup.GuildControlPopupAcceptButton_OnClick()
    local text=GuildControlWithdrawGoldEditBox:GetText()
    SetGuildBankWithdrawGoldLimit((tonumber(text) or 0)>0 and text or 0)
    SavePendingGuildBankTabPermissions()
    GuildControlSaveRank(GuildControlPopupFrameEditBox:GetText())
    GuildStatus_Update()
    GuildControlPopupAcceptButton:Disable()
    GuildControlPopupFrameDropdown:GenerateMenu()
    ClearPendingGuildBankPermissions()
end
function popup.GuildControlPopupFrameDropdown_OnLoad(self)
    WowStyle1DropdownMixin.OnLoad(self)
    self:SetWidth(110)
    self.Text:SetJustifyH("LEFT")
    local function selected(i) return GuildControlGetRank()==i end
    local function choose(i)
        GuildControlPopupFrame.numSkipUpdates=0
        GuildControlPopupFrameDropdownButton_ClickedRank(i,true)
    end
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_FRIENDS_GUILD_CONTROL")
        for i=1,GuildControlGetNumRanks() do root:CreateRadio(GuildControlGetRankName(i),selected,choose,i) end
    end)
end
function popup.GuildControlPopupFrameDropdownButton_ClickedRank(rank,skip)
    GuildControlSetRank(rank)
    GuildControlPopupFrame.rank=GuildControlGetRankName(rank)
    GuildControlPopupFrame.goldChanged=nil
    GuildControlPopupframe_Update()
    GuildControlPopupFrameAddRankButton_OnUpdate()
    GuildControlPopupFrameRemoveRankButton_OnUpdate()
    GuildControlPopupAcceptButton:Disable()
    if not skip then GuildControlPopupFrameDropdown:GenerateMenu() end
end
function popup.GuildControlPopupFrameRemoveRankButton_OnClick()
    GuildControlDelRank(GuildControlGetRank())
    GuildControlPopupFrame.rank=GuildControlGetRankName(1)
    GuildControlSetRank(1)
    GuildStatus_Update()
    GuildControlPopupFrameEditBox:SetText(GuildControlGetRankName(1))
    GuildControlCheckboxUpdate(C_GuildInfo.GuildControlGetRankFlags(1))
    GuildControlPopupFrameDropdownButton_ClickedRank(1)
end
function popup.GuildControlPopupFrameRemoveRankButton_OnUpdate()
    local n=GuildControlGetNumRanks()
    local b=GuildControlPopupFrameRemoveRankButton
    b:SetShown(GuildControlGetRank()==n and n>5)
    if b:IsShown() then b:SetEnabled(FriendsFrame.playersInBotRank<=0) end
end
function popup.GuildControlPopupFrameAddRankButton_OnUpdate()
    GuildControlPopupFrameAddRankButton:SetEnabled(GuildControlGetNumRanks()<10)
end
function popup.GuildBankTabPermissionsTab_OnClick(index)
    GuildControlPopupFrameTabPermissions.selectedTab=index
    GuildControlPopupframe_Update(true,true)
end
function popup.ClearPendingGuildBankPermissions()
    for i=1,MAX_GUILDBANK_TABS do PENDING_GUILDBANK_PERMISSIONS[i]={} end
end
function popup.SetPendingGuildBankTabPermissions(tab,id,checked)
    PENDING_GUILDBANK_PERMISSIONS[tab][id]=checked or 0
end
function popup.SetPendingGuildBankTabWithdraw(tab,amount)
    PENDING_GUILDBANK_PERMISSIONS[tab].withdraw=amount
end
function popup.SavePendingGuildBankTabPermissions()
    for tab,p in pairs(PENDING_GUILDBANK_PERMISSIONS) do
        for i=1,3 do
            if p[i] then SetGuildBankTabPermissions(tab,i,p[i]~=0) end
        end
        if p.withdraw then SetGuildBankTabItemWithdraw(tab,p.withdraw) end
    end
end
function popup.GuildControlPopupFrame_HideGuildBankOptions()
    GuildControlPopupFrameTabPermissions:Hide()
    GuildControlWithdrawGold:Hide()
    GuildControlPopupFrameCheckbox15:Hide()
    GuildControlPopupFrameCheckbox16:Hide()
    GuildControlPopupFrame:SetSize(320,321)
end
bind(popup)
