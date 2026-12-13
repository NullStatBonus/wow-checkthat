-- Blizzard_StaticPopup_Game/GameDialogDefs.lua and Classic/Mainline overrides.
-- Keep installed UI scripts and fill only missing definition data and census callbacks.
local st,installed,era=...
if not rawget(_G,"StaticPopupDialogs") then return end
local function define(key,fields)
    local row=StaticPopupDialogs[key]
    if not row then return end
    for field,value in pairs(fields) do
        if type(value)=="function" then
            local path="StaticPopupDialogs."..key.."."..field
            if st.generated[path] and row[field]==st.generated[path] then
                row[field]=value
                st.generated[path],st.installedFrom[path]=nil,"fake_dialogactions.lua"
                installed[#installed+1]=path
            end
        elseif row[field]==nil then row[field]=value end
    end
end
if st.genericConfirmation then define("GENERIC_CONFIRMATION",st.genericConfirmation()) end
local function clear(d)
    ChatFrameUtil.FocusActiveWindow()
    d:GetEditBox():SetText("")
end
local function focus(d) d:GetEditBox():SetFocus() end
local function preset(d,text)
    if text then d:GetEditBox():SetText(text) end
    focus(d)
end
local function input(key,label,limit,save,show,options)
    local fields=options or {}
    fields.text,fields.hasEditBox,fields.maxLetters=label,1,limit
    fields.button1,fields.button2=fields.button1 or ACCEPT,CANCEL
    fields.timeout,fields.hideOnEscape=fields.timeout or 0,1
    if key~="GOSSIP_ENTER_CODE" then fields.whileDead=1 end
    if not fields.channel then
        fields.exclusive=1
        fields.OnHide=fields.OnHide or clear
    end
    fields.channel=nil
    fields.OnShow=show
    fields.OnAccept=function(d,data) save(d:GetEditBox(),data,false) end
    fields.EditBoxOnEnterPressed=fields.EditBoxOnEnterPressed or function(box,data)
        local dialog=box:GetParent()
        save(box,data,true)
        dialog:Hide()
    end
    if key~="RENAME_GUILD" then
        fields.EditBoxOnEscapePressed=fields.EditBoxOnEscapePressed or function(box) StaticPopup_StandardEditBoxOnEscapePressed(box) end
    end
    define(key,fields)
end
local function autocomplete(kind,options)
    local filter=AUTOCOMPLETE_LIST and AUTOCOMPLETE_LIST[kind]
    options=options or {}
    options.autoCompleteSource=C_AutoComplete.GetAutoCompleteResults
    options.autoCompleteArgs=filter and {filter.include,filter.exclude} or {}
    return options
end
-- Guild and community invitations share the capacity warning on Forever.
local function warning(button)
    if not button:IsEnabled() then
        GameTooltip:SetOwner(button,"ANCHOR_BOTTOMRIGHT")
        GameTooltip_AddColoredLine(GameTooltip,CLUB_FINDER_MAX_MEMBER_COUNT_HIT,RED_FONT_COLOR,true)
        GameTooltip:Show()
    end
end
local function capacity(d,club)
    if era then return end
    local full=club and club.memberCount and club.memberCount>=C_Club.GetClubCapacity()
    for _,b in ipairs({d:GetButton1(),d.ExtraButton}) do
        b:SetMotionScriptsWhileDisabled(true)
        b:SetScript("OnEnter",warning)
        b:SetScript("OnLeave",GameTooltip_Hide)
        b:SetEnabled(not full)
    end
end
local function closeInvite(d)
    clear(d)
    if not era then
        for _,b in ipairs({d:GetButton1(),d.ExtraButton}) do
            b:SetScript("OnEnter",nil)
            b:SetScript("OnLeave",nil)
        end
    end
end
local function escape(box) box:GetParent():Hide() end
local function inviteGuild(box) C_GuildInfo.Invite(box:GetText()) end
local function guild(key)
    local options=autocomplete("GUILD_INVITE",{OnHide=closeInvite})
    if era then options.EditBoxOnEscapePressed=escape
    else
        options.EditBoxOnEnterPressed=function(box)
            if box:GetText()=="" then ChatFrameUtil.OpenChat(""); return end
            inviteGuild(box)
            box:GetParent():Hide()
        end
    end
    input(key,ADD_GUILDMEMBER_LABEL,48,inviteGuild,function(d,data)
        focus(d)
        if not era then capacity(d,C_Club.GetClubInfo(data.clubId)) end
    end,options)
end
guild("ADD_GUILDMEMBER")
if era then
    input("ADD_RAIDMEMBER",ADD_RAIDMEMBER_LABEL,77,function(box) InviteToGroup(box:GetText()) end,
        focus,autocomplete("INVITE",{EditBoxOnEscapePressed=escape}))
else
    guild("ADD_GUILDMEMBER_WITH_FINDER_LINK")
end
local function inviteClub(box,data)
    local id,name=data.clubId,box:GetText()
    if not era and C_Club.GetClubInfo(id).clubType~=Enum.ClubType.BattleNet then
        C_Club.SendCharacterInvitation(id,name)
        return
    end
    for _,candidate in ipairs(C_Club.GetInvitationCandidates(nil,nil,nil,nil,id)) do
        if candidate.name==name then C_Club.SendInvitation(id,candidate.memberId); return end
    end
    UIErrorsFrame:AddMessage(ERROR_CLUB_ACTION_INVITE_MEMBER:format(ERROR_CLUB_MUST_BE_BNET_FRIEND),RED_FONT_COLOR:GetRGB())
end
local function showClub(d,data)
    local box=d:GetEditBox()
    box:SetFocus()
    local club=not era and C_Club.GetClubInfo(data.clubId)
    if era or club.clubType==Enum.ClubType.BattleNet then
        AutoCompleteEditBox_SetAutoCompleteSource(box,C_Club.GetInvitationCandidates,data.clubId)
        d.SubText:SetText(INVITE_COMMUNITY_MEMBER_POPUP_INVITE_SUB_TEXT_BNET_FRIEND)
        box.Instructions:SetText(INVITE_COMMUNITY_MEMBER_POPUP_INVITE_EDITBOX_INSTRUCTIONS)
    else
        local filter=AUTOCOMPLETE_LIST.COMMUNITY
        AutoCompleteEditBox_SetAutoCompleteSource(box,C_AutoComplete.GetAutoCompleteResults,filter.include,filter.exclude)
        d.SubText:SetText(RegionalUniqueNamesEnabled() and CHARACTER_FRIEND_LABEL or INVITE_COMMUNITY_MEMBER_POPUP_INVITE_SUB_TEXT_CHARACTER)
        box.Instructions:SetText("")
    end
    capacity(d,club)
end
for _,key in ipairs({"INVITE_COMMUNITY_MEMBER","INVITE_COMMUNITY_MEMBER_WITH_INVITE_LINK"}) do
    input(key,INVITE_COMMUNITY_MEMBER_POPUP_INVITE_TEXT,32,inviteClub,showClub,{
        autoCompleteSource=C_Club.GetInvitationCandidates,autoCompleteArgs={},editBoxSecureText=true,editBoxWidth=250,button1=INVITE_COMMUNITY_MEMBER_POPUP_SEND_INVITE,
        subText=INVITE_COMMUNITY_MEMBER_POPUP_INVITE_SUB_TEXT_BTAG,OnHide=closeInvite,
        EditBoxOnEnterPressed=function(box) box:GetParent():GetButton1():Click() end,
        EditBoxOnEscapePressed=function(box)
            if era then escape(box) else StaticPopup_StandardEditBoxOnEscapePressed(box) end
            ClearCursor()
        end,
    })
end
define("INVITE_COMMUNITY_MEMBER_WITH_INVITE_LINK",{extraButton=INVITE_COMMUNITY_MEMBER_POPUP_OPEN_INVITE_MANAGER,
    OnExtraButton=function(_,data) CommunitiesTicketManagerDialog_Open(data.clubId,data.streamId) end})

input("ADD_FRIEND",ADD_FRIEND_LABEL,77,function(box) C_FriendList.AddFriend(box:GetText()) end,
    focus,autocomplete("ADDFRIEND"))
input("ADD_IGNORE",ADD_IGNORE_LABEL,77,function(box) C_FriendList.AddIgnore(box:GetText()) end,
    focus,autocomplete("IGNORE"))
local function note(key,limit,save,show,hide)
    input(key,SET_FRIENDNOTE_LABEL,limit,save,show,{countInvisibleLetters=true,editBoxWidth=350,OnHide=hide})
end
note("SET_FRIENDNOTE",48,function(box)
    if not C_FriendList.SetFriendNotes(FriendsFrame.NotesID,box:GetText()) then
        UIErrorsFrame:AddExternalErrorMessage(ERR_FRIEND_NOT_FOUND)
    end
end,function(d)
    local row=C_FriendList.GetFriendInfo(FriendsFrame.NotesID)
    preset(d,row and row.notes)
end)
note("SET_BNFRIENDNOTE",127,function(box) BNSetFriendNote(FriendsFrame.NotesID,box:GetText()) end,function(d)
    local row=C_BattleNet.GetAccountInfoByID(FriendsFrame.NotesID)
    preset(d,row and row.note~="" and row.note)
end)
note("SET_COMMUNITY_MEMBER_NOTE",200,function(box,data)
    C_Club.SetClubMemberNote(data.clubId,data.memberId,box:GetText())
end,function(d,data)
    local m=C_Club.GetMemberInfo(data.clubId,data.memberId)
    preset(d,m and m.memberNote)
end)
note("SET_RECENT_ALLY_NOTE",127,function(box,data)
    C_RecentAllies.SetRecentAllyNote(data.characterData.guid,box:GetText())
end,function(d,data) preset(d,data.interactionData.note or "") end,era and function(d)
    ChatEdit_FocusActiveWindow()
    d:GetEditBox():SetText("")
end or clear)
for _,key in ipairs({"SET_GUILDPLAYERNOTE","SET_GUILDOFFICERNOTE","SET_GUILD_COMMUNITIY_NOTE"}) do
    local dynamic=key=="SET_GUILD_COMMUNITIY_NOTE"
    input(key,key=="SET_GUILDOFFICERNOTE" and SET_GUILDOFFICERNOTE_LABEL or SET_GUILDPLAYERNOTE_LABEL,31,
        function(box,data)
            local public=key=="SET_GUILDPLAYERNOTE"
            if dynamic then public=data.isPublic end
            C_GuildInfo.SetNote(data.guid,box:GetText(),public)
        end,function(d,data)
            if dynamic then d:SetText(data.isPublic and SET_GUILDPLAYERNOTE_LABEL or SET_GUILDOFFICERNOTE_LABEL) end
            preset(d,data.currentNote)
        end)
end
input("RENAME_GUILD",RENAME_GUILD_LABEL,24,function(box) RenamePetition(box:GetText()) end,focus)
input("GOSSIP_ENTER_CODE",ENTER_CODE,nil,function(box,id,enter)
    if enter then C_GossipInfo.SelectOption(id,box:GetText())
    else C_GossipInfo.SelectOption(id,box:GetText(),true) end
end,focus)

input("CHANNEL_INVITE",CHANNEL_INVITE,31,function(box,id)
    ChannelInvite(id,box:GetText())
    box:SetText("")
end,nil,autocomplete("CHANINVITE",{channel=true,button1=ACCEPT_ALT,OnHide=clear}))
input("CHANNEL_PASSWORD",CHANNEL_PASSWORD,31,function(box,id)
    SetChannelPassword(id,box:GetText())
    box:SetText("")
end,nil,{channel=true,button1=ACCEPT_ALT,OnHide=clear})
input("JOIN_CHANNEL",ADD_CHANNEL,31,function(box)
    local name=box:GetText()
    JoinPermanentChannel(name,nil,FCF_GetCurrentChatFrameID(),1)
    FCF_GetCurrentChatFrame():AddChannel(name)
    box:SetText("")
end,nil,{channel=true})
input("NAME_CHAT",NAME_CHAT_WINDOW,31,function(box,id)
    local name=box:GetText()
    if id then FCF_SetWindowName(_G["ChatFrame"..id],name)
    else FCF_CopyChatSettings(FCF_OpenNewWindow(name),DEFAULT_CHAT_FRAME) end
    box:SetText("")
    FCF_DockUpdate()
end,nil,{channel=true})
local sound=SOUNDKIT and SOUNDKIT.IG_PLAYER_INVITE
local function join(name,password,mark)
    local f=DEFAULT_CHAT_FRAME
    local zone,channel=JoinPermanentChannel(name,password,f:GetID(),1)
    if not zone then return end
    local i=1
    while f.channelList[i] do i=i+1 end
    f.channelList[i],f.zoneChannelList[i]=channel or name,zone
    if mark then StaticPopupDialogs.CHAT_CHANNEL_INVITE.inviteAccepted=1 end
    return true
end
local skip
if not era then skip=1 end
define("CHAT_CHANNEL_INVITE",{text=CHAT_INVITE_NOTICE_POPUP,button1=ACCEPT,button2=DECLINE,sound=sound,
    timeout=CHANNEL_INVITE_TIMEOUT or 60,whileDead=1,hideOnEscape=1,skipGamepadAutoFocus=skip,
    OnShow=function() StaticPopupDialogs.CHAT_CHANNEL_INVITE.inviteAccepted=nil end,
    OnAccept=function(_,name) join(name) end,OnCancel=function(_,name) DeclineChannelInvite(name) end,
    EditBoxOnEnterPressed=function(box,name) if join(name,nil,true) then box:GetParent():Hide() end end,
    EditBoxOnEscapePressed=function(box) StaticPopup_StandardEditBoxOnEscapePressed(box) end})
input("CHAT_CHANNEL_PASSWORD",CHAT_PASSWORD_NOTICE_POPUP,31,function(box,name)
    join(name,box:GetText(),true)
end,nil,{channel=true,button1=OKAY,timeout=60,sound=SOUNDKIT and SOUNDKIT.IG_PLAYER_INVITE})

local function confirm(key,accept,yesNo,show,sub)
    define(key,{text=_G[key.."_LABEL"] or _G[key],subText=sub,button1=yesNo and YES or ACCEPT,
        button2=yesNo and NO or CANCEL,exclusive=show and 1 or nil,timeout=0,whileDead=1,hideOnEscape=1,
        OnShow=show,OnAccept=accept})
end
confirm("CONFIRM_GUILD_DISBAND",function() C_GuildInfo.Disband() end,true)
confirm("CONFIRM_GUILD_LEAVE",function() C_GuildInfo.Leave() end)
confirm("CONFIRM_GUILD_PROMOTE",function(_,name) C_GuildInfo.SetLeader(name) end)
local function character(data) return not era and data.clubType==Enum.ClubType.Character end
confirm("CONFIRM_REMOVE_COMMUNITY_MEMBER",function(_,data)
    C_Club.KickMember(data.clubId,data.memberId)
end,true,function(d,data)
    local label=character(data) and CONFIRM_REMOVE_CHARACTER_COMMUNITY_MEMBER_LABEL or CONFIRM_REMOVE_COMMUNITY_MEMBER_LABEL
    d:SetText(label:format(data.name))
end)
confirm("CONFIRM_DESTROY_COMMUNITY_STREAM",function(_,data)
    C_Club.DestroyStream(data.clubId,data.streamId)
end,true,function(d,data)
    local stream=C_Club.GetStreamInfo(data.clubId,data.streamId)
    if stream then d:SetText(CONFIRM_DESTROY_COMMUNITY_STREAM_LABEL:format(stream.name)) end
end)
confirm("CONFIRM_LEAVE_COMMUNITY",function(_,club) C_Club.LeaveClub(club.clubId) end,false,function(d,club)
    local char=character(club)
    d:SetText(char and CONFIRM_LEAVE_CHARACTER_COMMUNITY or CONFIRM_LEAVE_COMMUNITY)
    d.SubText:SetFormattedText(char and CONFIRM_LEAVE_CHARACTER_COMMUNITY_SUBTEXT or CONFIRM_LEAVE_COMMUNITY_SUBTEXT,club.name)
end,CONFIRM_LEAVE_COMMUNITY_SUBTEXT)
confirm("CONFIRM_LEAVE_AND_DESTROY_COMMUNITY",function(_,club) C_Club.DestroyClub(club.clubId) end,false,function(d,club)
    local char=character(club)
    d:SetText(char and CONFIRM_LEAVE_AND_DESTROY_CHARACTER_COMMUNITY or CONFIRM_LEAVE_AND_DESTROY_COMMUNITY)
    d.SubText:SetText(char and CONFIRM_LEAVE_AND_DESTROY_CHARACTER_COMMUNITY_SUBTEXT or CONFIRM_LEAVE_AND_DESTROY_COMMUNITY_SUBTEXT)
end,CONFIRM_LEAVE_AND_DESTROY_COMMUNITY_SUBTEXT)
confirm("CONFIRM_REMOVE_WOW_FRIEND",function(_,context)
    if not C_FriendList.RemoveFriend(UnitPopupSharedUtil.GetFullPlayerName(context)) then
        UIErrorsFrame:AddExternalErrorMessage(ERR_FRIEND_NOT_FOUND)
    end
end)
define("CONFIRM_REMOVE_BN_FRIEND",{text="%s",button1=ACCEPT,button2=CANCEL,timeout=0,whileDead=1,hideOnEscape=1,
    OnAccept=function(_,id) BNRemoveFriend(id) end})
for key,method in pairs({GUILD_PROMOTE_CONFIRM="Promote",GUILD_DEMOTE_CONFIRM="Demote"}) do
    define(key,{text="%s",button1=YES,button2=NO,timeout=0,exclusive=1,hideOnEscape=1,
        OnAccept=function(_,name) C_GuildInfo[method](name) end})
end
define("PARTY_INVITE",{text="%s",button1=ACCEPT,button2=DECLINE,sound=sound,timeout=60,whileDead=1,
    skipGamepadAutoFocus=not era and 1 or nil})
define("DUEL_REQUESTED",{text=DUEL_REQUESTED,button1=ACCEPT,button2=DECLINE,sound=sound,timeout=60,hideOnEscape=1,
    skipGamepadAutoFocus=not era and 1 or nil,OnAccept=function() AcceptDuel() end,OnCancel=function() CancelDuel() end})
define("VOTE_BOOT_REASON_REQUIRED",{text=VOTE_BOOT_REASON_REQUIRED,button1=OKAY,button2=CANCEL,timeout=0,whileDead=1,
    hasEditBox=1,maxLetters=64,interruptCinematic=1,
    OnShow=function(d) d:GetButton1():Disable() end,
    EditBoxOnTextChanged=function(...) StaticPopup_StandardNonEmptyTextHandler(...) end,
    OnAccept=function(d,unit) C_PartyInfo.UninviteUnit(unit,d:GetEditBox():GetText()) end,
    EditBoxOnEnterPressed=function(box,unit)
        C_PartyInfo.UninviteUnit(unit,box:GetText())
        box:GetParent():Hide()
    end})

-- Merchant and mail confirmations read the current frame when the player responds.
local function transaction(key,fields)
    fields.text=fields.text or _G[key]
    fields.button1,fields.button2=fields.button1 or YES,fields.button2 or NO
    fields.timeout=fields.timeout or 0
    if key~="CONFIRM_MAIL_ITEM_UNREFUNDABLE" then fields.hideOnEscape=1 end
    define(key,fields)
end
local function buy() BuyMerchantItem(MerchantFrame.itemIndex,MerchantFrame.count) end
for _,key in ipairs({"CONFIRM_PURCHASE_TOKEN_ITEM","CONFIRM_PURCHASE_NONREFUNDABLE_ITEM"}) do
    transaction(key,{hasItemFrame=1,OnAccept=buy})
end
transaction("CONFIRM_HIGH_COST_ITEM",{hasMoneyFrame=1,OnAccept=buy,OnShow=function(d)
    MoneyFrame_Update(d.MoneyFrame,MerchantFrame.price*MerchantFrame.count)
end})
for _,key in ipairs({"CONFIRM_REFUND_TOKEN_ITEM","CONFIRM_REFUND_MAX_HONOR","CONFIRM_REFUND_MAX_ARENA_POINTS",
    "CONFIRM_REFUND_MAX_HONOR_AND_ARENA"}) do
    local token=key=="CONFIRM_REFUND_TOKEN_ITEM"
    transaction(key,{hasItemFrame=token and 1 or nil,
        OnAccept=function()
            local m=MerchantFrame
            if token then C_Container.ContainerRefundItemPurchase(m.refundBag,m.refundSlot,m.refundItemEquipped)
            else C_Container.ContainerRefundItemPurchase(m.refundBag,m.refundSlot) end
            StackSplitFrame:Hide()
        end,
        OnShow=token and function(d)
            if MerchantFrame.price~=0 then MoneyFrame_Update(d.MoneyFrame,MerchantFrame.price) end
        end or nil,
        OnCancel=function() ClearCursor() end,OnHide=function() MerchantFrame_ResetRefundItem() end})
end
transaction("CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL",{button1=OKAY,button2=CANCEL,showAlert=1,
    OnAccept=function() SellCursorItem() end,OnCancel=function() ClearCursor() end,
    OnUpdate=function(d) if not CursorHasItem() then d:Hide() end end})
transaction("CONFIRM_BUY_BANK_SLOT",{hasMoneyFrame=1,OnAccept=function() PurchaseSlot() end,
    OnShow=function(d) MoneyFrame_Update(d.MoneyFrame,BankFrame.nextSlotCost) end})
transaction("CONFIRM_BUY_GUILDBANK_TAB",{hasMoneyFrame=1,OnAccept=function() BuyGuildBankTab() end,
    OnShow=function(d) MoneyFrame_Update(d.MoneyFrame,GetGuildBankTabCost()) end})
transaction("USE_GUILDBANK_REPAIR",{button1=USE_PERSONAL_FUNDS,button2=OKAY,
    OnAccept=function() RepairAllItems() PlaySound(SOUNDKIT.ITEM_REPAIR) end,
    OnCancel=function() RepairAllItems(true) PlaySound(SOUNDKIT.ITEM_REPAIR) end})
local function moneyInput(key,submit)
    local function commit(d) submit(d.MoneyInputFrame) end
    transaction(key,{button1=ACCEPT,button2=CANCEL,hasMoneyInputFrame=1,
        OnAccept=commit,OnHide=function(d) MoneyInputFrame_ResetMoney(d.MoneyInputFrame) end,
        EditBoxOnEnterPressed=function(box)
            local d=box:GetParent():GetParent()
            commit(d)
            d:Hide()
        end})
end
moneyInput("GUILDBANK_DEPOSIT",function(f) DepositGuildBankMoney(MoneyInputFrame_GetCopper(f)) end)
moneyInput("GUILDBANK_WITHDRAW",function(f) WithdrawGuildBankMoney(MoneyInputFrame_GetCopper(f)) end)
moneyInput("PICKUP_MONEY",function(f) MoneyInputFrame_PickupPlayerMoney(f) end)

local function cod(d) MoneyFrame_Update(d.MoneyFrame,OpenMailFrame.cod) end
transaction("COD_CONFIRMATION",{button1=ACCEPT,button2=CANCEL,hasMoneyFrame=1,OnShow=cod,
    OnAccept=function() TakeInboxItem(InboxFrame.openMailID,OpenMailFrame.lastTakeAttachment) end})
transaction("COD_CONFIRMATION_AUTO_LOOT",{text=COD_CONFIRMATION,button1=ACCEPT,button2=CANCEL,hasMoneyFrame=1,
    OnShow=cod,OnAccept=function(_,index) AutoLootMailItem(index) end})
local function deleteMail()
    DeleteInboxItem(InboxFrame.openMailID)
    InboxFrame.openMailID=nil
    HideUIPanel(OpenMailFrame)
end
transaction("DELETE_MAIL",{text=DELETE_MAIL_CONFIRMATION,button1=ACCEPT,button2=CANCEL,showAlert=1,OnAccept=deleteMail})
transaction("DELETE_MONEY",{text=DELETE_MONEY_CONFIRMATION,button1=ACCEPT,button2=CANCEL,showAlert=1,OnAccept=deleteMail,
    hasMoneyFrame=1,OnShow=function(d) MoneyFrame_Update(d.MoneyFrame,OpenMailFrame.money) end})
transaction("CONFIRM_MAIL_ITEM_UNREFUNDABLE",{text=END_REFUND,button1=OKAY,button2=CANCEL,hasItemFrame=1,
    OnAccept=function(_,data) RespondMailLockSendItem(data.slot,true) end,
    OnCancel=function(_,data) RespondMailLockSendItem(data.slot,false) end})
transaction("CONFIRM_REPORT_SPAM_MAIL",{text=REPORT_SPAM_CONFIRMATION,button1=ACCEPT,button2=CANCEL,whileDead=1,
    OnAccept=function(_,index) ComplainInboxItem(index) end,OnCancel=function() OpenMailReportSpamButton:Enable() end})

transaction("TRADE",{text=TRADE_WITH_QUESTION,timeout=60,skipGamepadAutoFocus=not era and 1 or nil,
    OnAccept=function() BeginTrade() end,OnCancel=function() CancelTrade() end})
transaction("TRADE_POTENTIAL_BIND_ENCHANT",{button1=OKAY,button2=CANCEL,showAlert=1,noCancelOnReuse=1,
    OnShow=function() TradeFrameTradeButton:Disable() end,OnHide=function() TradeFrameTradeButton_SetToEnabledState() end,
    OnCancel=function() ClickTradeButton(TRADE_ENCHANT_SLOT,true) end})
local function equipSlot(data)
    if era then return data end
    return data.slot
end
local function cancelEquip(_,data) CancelPendingEquip(equipSlot(data)) end
local function equip(key,label)
    transaction(key,{text=label,button1=OKAY,button2=CANCEL,exclusive=1,whileDead=1,
        OnAccept=function(_,data) EquipPendingItem(equipSlot(data)) end,OnCancel=cancelEquip,OnHide=cancelEquip,
        OnShow=not era and function(d,data)
            local msg=GetBindWarning(data.itemLocation)
            if msg then d:SetText(label.."|n|n"..msg) end
        end or nil})
end
equip("EQUIP_BIND",EQUIP_NO_DROP)
equip("EQUIP_BIND_REFUNDABLE",END_REFUND)
equip("EQUIP_BIND_TRADEABLE",END_BOUND_TRADEABLE)
local function bindItem(key,label,accept,alert,yesNo)
    transaction(key,{text=label,button1=yesNo and YES or OKAY,button2=yesNo and NO or CANCEL,
        exclusive=1,showAlert=alert,OnAccept=accept})
end
bindItem("LOOT_BIND",LOOT_NO_DROP,function(_,slot) ConfirmLootSlot(slot) end)
bindItem("USE_BIND",USE_NO_DROP,function() C_Item.ConfirmBindOnUse() end)
bindItem("USE_NO_REFUND_CONFIRM",END_REFUND,function() C_Item.ConfirmNoRefundOnUse() end)
bindItem("END_BOUND_TRADEABLE",END_BOUND_TRADEABLE,function(_,data) C_Item.EndBoundTradeable(data) end,1)
bindItem("BIND_ENCHANT",BIND_ENCHANT,function() C_Item.BindEnchant() end,1)
bindItem("ACTION_WILL_BIND_ITEM",ACTION_WILL_BIND_ITEM,function() C_Item.ActionBindsItem() end,1)
bindItem("REPLACE_ENCHANT",REPLACE_ENCHANT,function() C_Item.ReplaceEnchant() end,1,true)
bindItem("TRADE_REPLACE_ENCHANT",REPLACE_ENCHANT,function() C_Item.ReplaceTradeEnchant() end,1,true)
bindItem("REFUNDABLE_SOCKET",END_REFUND,function() C_ItemSocketInfo.CompleteSocketing() end,1)
transaction("CONFIRM_ACCEPT_SOCKETS",{showAlert=1,OnAccept=function()
    C_ItemSocketInfo.AcceptSockets()
    PlaySound(SOUNDKIT.JEWEL_CRAFTING_FINALIZE)
end})

local function declineQuest()
    DeclineQuest()
    PlaySound(SOUNDKIT.IG_QUEST_CANCEL)
end
define("CONFIRM_COMPLETE_EXPENSIVE_QUEST",{text=CONFIRM_COMPLETE_EXPENSIVE_QUEST,button1=COMPLETE_QUEST,button2=CANCEL,
    timeout=0,hideOnEscape=1,hasMoneyFrame=1,OnShow=function() QuestInfoFrame.acceptButton:Disable() end,
    OnAccept=function() GetQuestReward(QuestInfoFrame.itemChoice) PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE) end,
    OnCancel=declineQuest})
define("CONFIRM_ACCEPT_PVP_QUEST",{text=CONFIRM_ACCEPT_PVP_QUEST,button1=ACCEPT,button2=CANCEL,timeout=0,hideOnEscape=1,
    OnAccept=function() AcceptQuest() end,OnCancel=declineQuest,
    OnShow=function() QuestFrameAcceptButton:Disable() QuestFrameDeclineButton:Disable() end,
    OnHide=function() QuestFrameAcceptButton:Enable() QuestFrameDeclineButton:Enable() end})
local function acceptShared() ConfirmAcceptQuest() end
define("QUEST_ACCEPT",{text=QUEST_ACCEPT,button1=YES,button2=NO,timeout=0,exclusive=1,hideOnEscape=1,OnAccept=acceptShared})
define("QUEST_ACCEPT_LOG_FULL",{text=QUEST_ACCEPT_LOG_FULL,button1=YES,button2=NO,timeout=0,hideOnEscape=1,OnAccept=acceptShared,
    OnShow=function(d)
        if era then d:GetButton1():Disable() return end
        local count=C_QuestLog and C_QuestLog.GetNumQuestLogEntries or GetNumQuestLogEntries
        local _,quests=count()
        d:GetButton1():SetEnabled(quests<MAX_QUESTS)
    end})
local function abandon()
    if era then
        AbandonQuest()
        if ClassicExpansionAtLeast(LE_EXPANSION_WRATH_OF_THE_LICH_KING) and QuestLogDetailFrame:IsShown() then
            HideUIPanel(QuestLogDetailFrame)
        end
    else
        C_QuestLog.AbandonQuest()
        if QuestLogPopupDetailFrame:IsShown() then HideUIPanel(QuestLogPopupDetailFrame) end
    end
    PlaySound(SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST)
end
for _,key in ipairs({"ABANDON_QUEST","ABANDON_QUEST_WITH_ITEMS"}) do
    define(key,{text=key=="ABANDON_QUEST" and ABANDON_QUEST_CONFIRM or ABANDON_QUEST_CONFIRM_WITH_ITEMS,
        button1=YES,button2=NO,timeout=0,whileDead=1,exclusive=1,hideOnEscape=1,OnAccept=abandon})
end
define("CONFIRM_TALENT_WIPE",{text=era and CONFIRM_TALENT_WIPE or "%s",button1=ACCEPT,button2=CANCEL,hasMoneyFrame=1,
    exclusive=1,timeout=0,hideOnEscape=1,OnAccept=function() ConfirmTalentWipe() end,
    OnShow=not era and function(d,data) MoneyFrame_Update(d.MoneyFrame,data.cost) end or nil,
    OnUpdate=function(d) if not CheckTalentMasterDist() then d:Hide() end end,
    OnCancel=function() if PlayerTalentFrame then HideUIPanel(PlayerTalentFrame) end end})

local function interaction(key,kind,again)
    local binder=kind=="Binder"
    local alert=not binder and 1 or nil
    local function clear() C_PlayerInteractionManager.ClearInteraction(Enum.PlayerInteractionType[kind]) end
    define(key,{text=binder and CONFIRM_BINDER or _G["CONFIRM_"..key],button1=ACCEPT,button2=CANCEL,
        timeout=0,hideOnEscape=1,exclusive=alert,whileDead=alert,showAlert=alert,
        OnAccept=function(d,data)
            if again and data then
                if key=="XP_LOSS_NO_SICKNESS" then d:SetText(again) else d:SetFormattedText(again,data) end
                d.data=nil
                return 1
            end
            if key~="XP_LOSS_NO_DURABILITY" then
                C_PlayerInteractionManager.ConfirmationInteraction(Enum.PlayerInteractionType[kind])
            end
            if key~="XP_LOSS_NO_SICKNESS" then clear() end
        end,
        OnUpdate=function(d)
            if C_PlayerInteractionManager.IsValidNPCInteraction(Enum.PlayerInteractionType[kind]) then return end
            if key=="XP_LOSS_NO_DURABILITY" then d:Hide() clear() return end
            clear()
            if era or key~="XP_LOSS" then d:Hide() end
        end,
        OnCancel=function(d)
            if key=="XP_LOSS_NO_DURABILITY" then C_PlayerInteractionManager.ClearInteraction()
            elseif key=="XP_LOSS_NO_SICKNESS" then C_GossipInfo.CloseGossip()
            else clear() end
            if binder then d:Hide() end
        end})
end
interaction("CONFIRM_BINDER","Binder")
interaction("XP_LOSS","SpiritHealer",CONFIRM_XP_LOSS_AGAIN)
interaction("XP_LOSS_NO_DURABILITY","SpiritHealer",CONFIRM_XP_LOSS_AGAIN_NO_DURABILITY)
interaction("XP_LOSS_NO_SICKNESS","SpiritHealer",CONFIRM_XP_LOSS_AGAIN_NO_SICKNESS)
interaction("XP_LOSS_NO_SICKNESS_NO_DURABILITY","SpiritHealer")

local function countdown(format,withName)
    return function(d,_,seconds)
        local n,unit=seconds,SECONDS
        if seconds>=60 then n,unit=math.ceil(seconds/60),MINUTES end
        if withName then return format:format(d:GetTextFontString().text_arg1,n,unit) end
        return format:format(n,unit)
    end
end
local function delay() return GetCorpseRecoveryDelay() end
local function offer(d)
    d.timeleft=delay()+60
    local lock
    if d.which=="RESURRECT_NO_TIMER" then
        local options=C_DeathInfo.GetSelfResurrectOptions()
        lock=options and #options>0 and 1 or 5
    end
    st.lockDecline(d,lock)
end
local function decline(_,_,reason)
    if reason=="timeout" then TimeoutResurrect() else DeclineResurrect() end
    if UnitIsDead("player") and not UnitIsControlling("player") then StaticPopup_Show("DEATH") end
end
local offers={"RESURRECT","RESURRECT_NO_SICKNESS","RESURRECT_NO_TIMER"}
for i,key in ipairs(offers) do
    define(key,{text=i==1 and RESURRECT_REQUEST or RESURRECT_REQUEST_NO_SICKNESS,button1=ACCEPT,button2=DECLINE,
        StartDelay=i~=3 and delay or nil,button1Pulse=i==3 or nil,
        GetExpirationText=i~=3 and countdown(i==1 and RESURRECT_REQUEST_TIMER or RESURRECT_REQUEST_NO_SICKNESS_TIMER,true) or nil,
        OnShow=offer,OnAccept=function() AcceptResurrect() end,OnCancel=decline,
        timeout=60,whileDead=1,cancels="DEATH",interruptCinematic=1,notClosableByLogout=1,noCancelOnReuse=1,
        skipGamepadAutoFocus=not era and i==1 and 1 or nil})
end
define("SKINNED_REPOP",{text=DEATH_CORPSE_SKINNED,button1=DEATH_RELEASE,button2=DECLINE,OnShow=offer,
    timeout=0,whileDead=1,interruptCinematic=1,notClosableByLogout=1,OnAccept=function()
        for _,key in ipairs(offers) do StaticPopup_Hide(key) end
        RepopMe()
    end})
define("RECOVER_CORPSE",{text=RECOVER_CORPSE,button1=ACCEPT,StartDelay=delay,GetExpirationText=countdown(RECOVER_CORPSE_TIMER),
    OnAccept=function() RetrieveCorpse() return 1 end,timeout=0,whileDead=1,interruptCinematic=1,notClosableByLogout=1,
    skipGamepadAutoFocus=not era and 1 or nil})
define("AREA_SPIRIT_HEAL",{text=AREA_SPIRIT_HEAL,button1=CHOOSE_LOCATION,button2=CANCEL,timeout=0,whileDead=1,
    interruptCinematic=1,notClosableByLogout=1,hideOnEscape=1,timeoutInformationalOnly=1,noCancelOnReuse=1,
    skipGamepadAutoFocus=not era and 1 or nil,OnShow=function(d) d.timeleft=GetAreaSpiritHealerTime() end,
    OnAccept=function() OpenWorldMap() return true end,OnCancel=function() CancelAreaSpiritHeal() end,
    DisplayButton1=function() return IsCemeterySelectionAvailable() end})

local function spectator() return not era and IsActiveBattlefieldArena() and not C_PvP.IsInBrawl() end
local function recap(d)
    local b=d:GetButton4()
    if C_DeathRecap.HasRecapEvents() then
        b:Enable()
        b:SetScript("OnEnter",nil)
        b:SetScript("OnLeave",nil)
    else
        b:Disable()
        b:SetMotionScriptsWhileDisabled(true)
        b:SetScript("OnEnter",function(button)
            GameTooltip:SetOwner(button,"ANCHOR_BOTTOMRIGHT")
            GameTooltip:SetText(DEATH_RECAP_UNAVAILABLE)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave",GameTooltip_Hide)
    end
end
local function deathShow(d)
    d.timeleft=GetReleaseTimeRemaining()
    if spectator() then d:SetText(DEATH_RELEASE_SPECTATOR)
    elseif d.timeleft==-1 then d:SetText(DEATH_RELEASE_NOTIMER) end
    if era then d.resyncTime=0
    else
        d.UpdateRecapButton=d.UpdateRecapButton or recap
        d:UpdateRecapButton()
    end
end
local function deathHide(d)
    d:GetButton2().option,d:GetButton3().option=nil,nil
    if not era then
        local b=d:GetButton4()
        b:SetScript("OnEnter",nil)
        b:SetScript("OnLeave",nil)
        b:SetMotionScriptsWhileDisabled(false)
    end
end
local function release()
    if spectator() then
        local color=ChatTypeInfo.SYSTEM
        DEFAULT_CHAT_FRAME:AddMessage(ARENA_SPECTATOR,color.r,color.g,color.b,color.id)
    end
    RepopMe()
    if CannotBeResurrected() then return 1 end
end
local function setOption(button,choice)
    if not choice then return end
    if choice.name then button:SetText(choice.name) end
    button.option=choice
    button:SetEnabled(choice.canUse)
end
local function updateDeath(d,elapsed)
    if era then
        d.resyncTime=d.resyncTime-elapsed
        if d.resyncTime<=0 then d.timeleft,d.resyncTime=GetReleaseTimeRemaining(),5 end
    end
    if IsFalling() and not IsOutOfBounds() then
        for i=1,3 do d:GetButton(i):Disable() end
        return
    end
    local button=d:GetButton1()
    local enabled=button:IsEnabled()
    local suppressed=C_InstanceEncounter.IsEncounterSuppressingRelease()
    local aura,duration,indefinite
    if not suppressed then aura,duration,indefinite=HasNoReleaseAura() end
    button:SetEnabled(not suppressed and not aura)
    button:SetText(aura and (era or not indefinite) and math.floor(duration) or DEATH_RELEASE)
    if enabled~=button:IsEnabled() then
        if enabled then d:SetText(suppressed and CAN_NOT_RELEASE_IN_COMBAT or CAN_NOT_RELEASE_RIGHT_NOW)
        else
            d:SetText("")
            StaticPopupDialogs[d.which].OnShow(d)
        end
        d:Resize(d.which)
    end
    local a,b=GameDialogDefsUtil.GetSelfResurrectDialogOptions()
    setOption(d:GetButton2(),a)
    setOption(d:GetButton3(),b)
    if not era and d.UpdateRecapButton then d:UpdateRecapButton() end
end
define("DEATH",{text=DEATH_RELEASE_TIMER,button1=DEATH_RELEASE,button2=USE_SOULSTONE,button3=USE_SOULSTONE,
    button4=not era and DEATH_RECAP or nil,selectCallbackByIndex=true,cancelIfNotAllowedWhileDead=true,
    timeout=0,whileDead=1,interruptCinematic=1,notClosableByLogout=1,noCancelOnReuse=1,hideOnEscape=false,
    noCloseOnAlt=true,cancels="RECOVER_CORPSE",timeoutInformationalOnly=era and 1 or nil,skipGamepadAutoFocus=not era and 1 or nil,
    OnShow=deathShow,OnHide=deathHide,OnUpdate=updateDeath,OnButton1=release,
    OnButton2=function(d,_,reason) return GameDialogDefsUtil.OnResurrectButtonClick(d:GetButton2().option,reason) end,
    OnButton3=function(d,_,reason) return GameDialogDefsUtil.OnResurrectButtonClick(d:GetButton3().option,reason) end,
    OnButton4=not era and function() OpenDeathRecapUI() return true end or nil,
    DisplayButton2=function() local a=GameDialogDefsUtil.GetSelfResurrectDialogOptions() return a~=nil end,
    DisplayButton3=function() local _,b=GameDialogDefsUtil.GetSelfResurrectDialogOptions() return b~=nil end})

-- Blizzard_Settings_Shared/Blizzard_Dialogs.lua
define("GAME_SETTINGS_APPLY_DEFAULTS",{text=CONFIRM_RESET_INTERFACE_SETTINGS,button1=ALL_SETTINGS,
    button2=CANCEL,button3=CURRENT_SETTINGS,hideOnEscape=1,whileDead=1,fullScreenCover=true,
    OnAccept=function() SettingsPanel:SetAllSettingsToDefaults() end,
    OnAlt=function() SettingsPanel:SetCurrentCategorySettingsToDefaults() end})
define("GAME_SETTINGS_CONFIRM_DISCARD",{text=SETTINGS_CONFIRM_DISCARD,button1=SETTINGS_UNAPPLIED_EXIT,
    button2=SETTINGS_UNAPPLIED_APPLY_AND_EXIT,button3=SETTINGS_UNAPPLIED_CANCEL,selectCallbackByIndex=true,
    hideOnEscape=1,whileDead=1,fullScreenCover=true,
    OnButton1=function() SettingsPanel:ExitWithoutCommit() end,OnButton2=function() SettingsPanel:ExitWithCommit() end})
define("GAME_SETTINGS_TIMED_CONFIRMATION",{text="",button1=SETTINGS_CONFIRM_TIMEOUT_BUTTON,
    button2=SETTINGS_CANCEL_TIMEOUT_BUTTON,whileDead=1,fullScreenCover=true,
    OnAccept=function() SettingsPanel:DiscardRevertableSettings() end,OnCancel=function() SettingsPanel:RevertSettings() end,
    OnShow=function(d,duration) d.duration=duration end,OnHide=function(d) d.duration=nil end,
    OnUpdate=function(d,elapsed)
        d.duration=d.duration-elapsed
        d:SetText(SETTINGS_TIMED_CONFIRMATION:format(math.max(d.duration+1,1)))
        d:Resize("GAME_SETTINGS_TIMED_CONFIRMATION")
    end})
define("CONFIRM_RESET_TO_DEFAULT_KEYBINDINGS",{text=CONFIRM_RESET_KEYBINDINGS,button1=OKAY,button2=CANCEL,
    whileDead=1,fullScreenCover=true,showAlert=1,timeout=0,OnAccept=function() KeybindListener:ResetBindingsToDefault() end})

for _,key in ipairs({"CREATE_COMBAT_FILTER","COPY_COMBAT_FILTER"}) do
    input(key,ENTER_FILTER_NAME,32,function(box,data)
        if key=="COPY_COMBAT_FILTER" then CombatConfig_CreateCombatFilter(box:GetText(),data)
        else CombatConfig_CreateCombatFilter(box:GetText()) end
    end,nil,{channel=true,OnHide=function(d) d:GetEditBox():SetText("") end})
end
local function reset(key,label,action,button,onEscape)
    define(key,{text=label,button1=button or ACCEPT,button2=CANCEL,timeout=0,exclusive=1,
        hideOnEscape=1,whileDead=1,OnAccept=action,EditBoxOnEscapePressed=onEscape})
end
reset("CONFIRM_COMBAT_FILTER_DELETE",CONFIRM_COMBAT_FILTER_DELETE,function() CombatConfig_DeleteCurrentCombatFilter() end,OKAY)
reset("CONFIRM_COMBAT_FILTER_DEFAULTS",CONFIRM_COMBAT_FILTER_DEFAULTS,function() CombatConfig_SetCombatFiltersToDefault() end,OKAY)
reset("CONFIRM_RESET_TEXTTOSPEECH_SETTINGS",CONFIRM_TEXT_TO_SPEECH_RESET,function() TextToSpeechFrame_SetToDefaults() end)
reset("CONFIRM_REDOCK_CHAT",CONFIRM_REDOCK_CHAT,function() RedockChatWindows() end)
reset("RESET_CHAT",RESET_CHAT_WINDOW,function()
    FCF_ResetChatWindows()
    if ChatConfigFrame:IsShown() then
        if era then ChatConfig_UpdateChatSettings() else ChatConfig_ResetChatSettings() end
    end
end,nil,era and escape or function(box) StaticPopup_StandardEditBoxOnEscapePressed(box) end)
define("TTS_CONFIRM_SAVE_SETTINGS",{text=TTS_CONFIRM_SAVE_SETTINGS,button1=YES,button2=CANCEL,OnAccept=function()
    TextToSpeechFrame_LoadLegacySettings()
    TextToSpeechFrame_Update(TextToSpeechFrame)
end})
define("VOTE_BOOT_PLAYER",{text=VOTE_BOOT_PLAYER,button1=YES,button2=NO,showAlert=true,noCancelOnReuse=1,
    whileDead=1,interruptCinematic=1,timeout=0,skipGamepadAutoFocus=skip,
    StartDelay=function(_,data) return data and 0 or 3 end,
    OnAccept=function() SetLFGBootVote(true) end,OnCancel=function() SetLFGBootVote(false) end})
define("CONFIRM_BLOCK_INVITES",{text=BLOCK_INVITES_CONFIRMATION,button1=ACCEPT,button2=CANCEL,
    timeout=0,whileDead=1,hideOnEscape=1,OnAccept=function(_,id)
        if era then BNSetBlocked(id,true) else C_BattleNet.SetBlocked(id,true) end
        BNDeclineFriendInvite(id)
    end})
define("REGIONAL_CHAT_DISABLED",{text=REGIONAL_RESTRICT_CHAT_DIALOG_TITLE,subText=REGIONAL_RESTRICT_CHAT_DIALOG_MESSAGE,
    button1=REGIONAL_RESTRICT_CHAT_DIALOG_ENABLE,button2=REGIONAL_RESTRICT_CHAT_DIALOG_DISABLE,timeout=0,
    hideOnEscape=false,exclusive=1,OnAccept=function() Settings.OpenToCategory(Settings.SOCIAL_CATEGORY_ID) end,
    OnShow=function() C_SocialRestrictions.AcknowledgeRegionalChatDisabled() end})
define("CHAT_CONFIG_DISABLE_CHAT",{text=RESTRICT_CHAT_CONFIG_DIALOG_MESSAGE,button1=RESTRICT_CHAT_CONFIG_DIALOG_DISABLE,
    button2=RESTRICT_CHAT_CONFIG_DIALOG_CANCEL,timeout=0,exclusive=1,OnAccept=function()
        C_SocialRestrictions.SetChatDisabled(true)
        ChatConfigFrame_OnChatDisabledChanged(true)
    end})

for _,key in ipairs({"INSTANCE_BOOT","GARRISON_BOOT"}) do
    define(key,{text=_G[key.."_TIMER"],timeout=0,whileDead=1,interruptCinematic=1,notClosableByLogout=1})
end
define("INSTANCE_LOCK",{text=INSTANCE_LOCK_TIMER,button1=ACCEPT,button2=INSTANCE_LEAVE,timeout=0,
    showAlert=1,whileDead=1,interruptCinematic=1,notClosableByLogout=1,noCancelOnReuse=1})
define("PREMADE_GROUP_LEADER_CHANGE_DELIST_WARNING",{text=GROUP_FINDER_DELIST_WARNING_TITLE,
    subText=GROUP_FINDER_DELIST_WARNING_SUBTEXT,button1=LIST_MY_GROUP,button2=GROUP_FINDER_DESLIST_WARNING_EDIT_LISTING,
    button3=UNLIST_MY_GROUP,whileDead=1,showAlert=1,
    GetExpirationSubText=function(d,_,left) return d.dialogInfo.subText:format(SecondsToTime(left)) end,
    OnShow=function(d,data)
        d:SetText(GROUP_FINDER_DELIST_WARNING_TITLE:format(data.listingTitle))
        d.timeleft,d.delistOnHide=data.delistTime,true
    end,
    OnAccept=function(d) d.delistOnHide=false end,
    OnCancel=function(d,_,reason)
        if reason~="timeout" then
            LFGListUtil_OpenBestWindow(true)
            d.delistOnHide=false
        end
    end,
    OnHide=function(d)
        if C_LFGList.HasActiveEntryInfo() and d.delistOnHide then C_LFGList.RemoveListing() end
    end})
local function equipment(action,accept,hide)
    local key="CONFIRM_"..action.."_EQUIPMENT_SET"
    define(key,{text=_G[key],button1=YES,button2=NO,hideOnEscape=1,timeout=0,exclusive=1,whileDead=1,
        OnAccept=accept,OnHide=hide})
end
equipment("OVERWRITE",function(d,id)
    C_EquipmentSet.SaveEquipmentSet(id,d.selectedIcon)
    if era then GearManagerDialogPopup:Hide() else GearManagerPopupFrame:Hide() end
end,function(d) d.data,d.selectedIcon=nil,nil end)
equipment("SAVE",function(_,id) C_EquipmentSet.SaveEquipmentSet(id) end,function(d) d.data=nil end)
equipment("DELETE",function(_,id) C_EquipmentSet.DeleteEquipmentSet(id) end)

-- GameDialogDefs Classic and Mainline overrides.
if era then
    input("SET_GUILDMOTD",SET_GUILDMOTD_LABEL,128,function(box) C_GuildInfo.SetMOTD(box:GetText()) end,
        function(d) preset(d,C_GuildInfo.GetMOTD()) end,{wide=true,editBoxWidth=350,EditBoxOnEscapePressed=escape})
    input("ADD_GUILDRANK",ADD_GUILDRANK_LABEL,15,function(box)
        GuildControlAddRank(box:GetText())
        local rank=GuildControlGetRank()
        GuildControlSetRank(rank)
        GuildControlPopupFrameDropdown:GenerateMenu()
        GuildControlPopupFrameEditBox:SetText(GuildControlGetRankName(rank))
        GuildControlCheckboxUpdate(C_GuildInfo.GuildControlGetRankFlags(rank))
    end,focus,{EditBoxOnEscapePressed=escape})
    define("GUILD_INVITE",{text=GUILD_INVITATION,button1=ACCEPT,button2=DECLINE,timeout=60,whileDead=1,hideOnEscape=1,
        OnAccept=function() AcceptGuild() end,OnCancel=function() DeclineGuild() end})
    define("ARENA_TEAM_INVITE",{text=ARENA_TEAM_INVITATION,button1=ACCEPT,button2=DECLINE,timeout=StaticPopupTimeoutSec or 60,
        whileDead=1,hideOnEscape=1,OnAccept=function() AcceptArenaTeam() end,OnCancel=function() DeclineArenaTeam() end})
else
    input("SET_CUSTOM_TITLE_FRIEND_NAME",SET_CUSTOM_TITLE_FRIEND_NAME,20,function(box,data)
        C_BattleNet.SetCustomTitleFriendName(data.bnetIDAccount,box:GetText())
    end,function(d,data) preset(d,C_BattleNet.GetCustomTitleFriendName(data.bnetIDAccount)) end,
        {countInvisibleLetters=true,editBoxWidth=120})
    define("CONFIRM_BLOCK_FRIEND",{text="%s",button1=ACCEPT,button2=CANCEL,timeout=0,whileDead=1,hideOnEscape=1,
        OnAccept=function(_,id) C_BattleNet.SetBlocked(id,true) end})
    define("VOICE_CHAT_JOIN_GROUP",{text="",button1=VOICE_CHAT_JOIN_GROUP_BUTTON,button2=CANCEL,
        timeout=0,showAlert=1,hideOnEscape=1,whileDead=1,skipGamepadAutoFocus=1,
        OnShow=function(d)
            local text=VOICE_CHAT_JOIN_GROUP_TEXT
            if C_VoiceChat.GetActiveVoiceProviderID()==Enum.VoiceProviderID.Discord and
                (GetCVarBool("remoteTextToSpeech") or GetCVarBool("speechToText")) then
                text=text.."\n\n"..VOICE_CHAT_JOIN_GROUP_DISCORD_TEXT
            end
            d:SetText(text)
        end,OnAccept=function()
            local discord=C_VoiceChat.GetActiveVoiceProviderID()==Enum.VoiceProviderID.Discord
            ChannelFrame:TryJoinVoiceChannelByType(discord and Enum.ChatChannelType.DiscordParty or Enum.ChatChannelType.PrivateParty,true)
        end})
end
define("REMOVE_GUILDMEMBER",{text=REMOVE_GUILDMEMBER_LABEL:format("XXX"),button1=YES,button2=NO,
    timeout=0,exclusive=1,whileDead=1,hideOnEscape=1,
    OnAccept=function(_,data)
        if data and (not era or data.guid) then
            C_GuildInfo.RemoveFromGuild(data.guid)
            if CommunitiesFrame then CommunitiesFrame:CloseGuildMemberDetailFrame() end
        else
            C_GuildInfo.Uninvite(GuildFrame.selectedName)
            if GuildMemberDetailFrame then GuildMemberDetailFrame:Hide() end
        end
    end,
    OnShow=function(d,data)
        if data and (not era or data.name) then d:SetFormattedText(REMOVE_GUILDMEMBER_LABEL,data.name)
        elseif era then d:SetFormattedText(REMOVE_GUILDMEMBER_LABEL,GuildFrame.selectedName)
        else d:SetText(GuildFrame.selectedName) end
    end})
define("CONFIRM_RANK_AUTHENTICATOR_REMOVE",{text="%s",button1=YES,button2=NO,timeout=0,showAlert=1,hideOnEscape=1,
    whileDead=1,OnAccept=function(_,button) button:SetChecked(false) GuildControlUI_CheckClicked(button) end})
define("GUILD_IMPEACH",{text=GUILD_IMPEACH_POPUP_TEXT,button1=GUILD_IMPEACH_POPUP_CONFIRM,button2=CANCEL,
    timeout=0,exclusive=1,hideOnEscape=1,OnAccept=function() ReplaceGuildMaster() end,OnCancel=function() end})
for _,kind in ipairs({"SIGNATURE","PURCHASE"}) do
    define("CONFIRM_GUILD_CHARTER_"..kind,{text=GUILD_REPUTATION_WARNING_GENERIC.."\n"..CONFIRM_CONTINUE,
        button1=YES,button2=NO,timeout=0,hideOnEscape=1,OnAccept=function()
            if kind=="SIGNATURE" then SignPetition() else GuildRegistrar_PurchaseCharter(true) end
        end})
end
local destroy={text="",button1=ACCEPT,button2=CANCEL,timeout=0,exclusive=1,whileDead=1,hideOnEscape=1,maxLetters=32,
    OnAccept=function(_,club) C_Club.DestroyClub(club.clubId) CloseCommunitiesSettingsDialog() end,
    OnShow=function(d,club)
        local label=CONFIRM_DESTROY_COMMUNITY
        if not era then
            label=club.clubType==Enum.ClubType.BattleNet and CONFIRM_DESTROY_COMMUNITY_UNPROMPTED
                or CONFIRM_DESTROY_CHARACTER_COMMUNITY_UNPROMPTED
        end
        d:SetText(label:format(club.name))
        d:GetButton1():Disable()
        d:GetButton2():Enable()
        if era then focus(d) end
    end,
    OnHide=function(d)
        if era then clear(d) else ChatFrameUtil.FocusActiveWindow() end
        MerchantFrame_ResetRefundItem()
    end}
if era then
    destroy.hasEditBox=1
    function destroy.EditBoxOnEnterPressed(box)
        local d=box:GetParent()
        if d:GetButton1():IsEnabled() then d:GetButton1():Click() d:Hide() end
    end
    function destroy.EditBoxOnTextChanged(box)
        box:GetParent():GetButton1():SetEnabled(strupper(box:GetText())==DELETE_ITEM_CONFIRM_STRING)
    end
    function destroy.EditBoxOnEscapePressed(box) escape(box) ClearCursor() end
else
    destroy.requiresConfirmation=true
    destroy.confirmationString=COMMUNITIES_DELETE_CONFIRM_STRING
end
define("CONFIRM_DESTROY_COMMUNITY",destroy)

local function inviteTooltip(d)
    if not d.linkRegion or not d.nextUpdateTime or d.nextUpdateTime>GetTime() then return end
    -- Both UI scripts read the global data here, unlike the response callbacks.
    local _,_,guid,roles,_,level,spec,itemLevel=GetInviteConfirmationInfo(rawget(_G,"data"))
    local class,file,_,_,gender,name=GetPlayerInfoByGUID(guid)
    if era then GameTooltip:SetOwner(d.linkRegion,"ANCHOR_CURSOR_RIGHT") else GameTooltip:SetOwner(d.linkRegion) end
    if class then
        d.nextUpdateTime=nil
        local _,_,_,color=GetClassColor(file)
        GameTooltip:SetText(WrapTextInColorCode(name,color))
        if era then
            local text=CHARACTER_LINK_CLASS_LEVEL_TOOLTIP:format(level,class)
            if roles.TANK or roles.HEALER or roles.DAMAGER then
                text=text.." "
                for _,role in ipairs({"TANK","HEALER","DAMAGER"}) do
                    if roles[role] then text=text.." ".._G["INLINE_"..role.."_ICON_SMALL"] end
                end
            end
            GameTooltip:AddLine(text,HIGHLIGHT_FONT_COLOR:GetRGB())
        else
            local _,specName=GetSpecializationInfoByID(spec,gender)
            GameTooltip:AddLine(CHARACTER_LINK_CLASS_LEVEL_SPEC_TOOLTIP:format(level,class,specName),HIGHLIGHT_FONT_COLOR:GetRGB())
            GameTooltip:AddLine(CHARACTER_LINK_ITEM_LEVEL_TOOLTIP:format(itemLevel),HIGHLIGHT_FONT_COLOR:GetRGB())
        end
    else
        d.nextUpdateTime=GetTime()+.5
        GameTooltip:SetText(RETRIEVING_DATA,RED_FONT_COLOR:GetRGB())
    end
    if not era then GameTooltip_SetTooltipWaitingForData(GameTooltip,not class) end
    GameTooltip:Show()
end
define("GROUP_INVITE_CONFIRMATION",{text="%s",button1=ACCEPT,button2=DECLINE,sound=sound,
    timeout=StaticPopupTimeoutSec or 60,whileDead=1,skipGamepadAutoFocus=skip,
    OnAccept=function(_,id) RespondToInviteConfirmation(id,true) end,
    OnCancel=function(_,id) RespondToInviteConfirmation(id,false) end,
    OnHide=function() UpdateInviteConfirmationDialogs() end,
    OnUpdate=inviteTooltip,
    OnHyperlinkClick=function(_,link,text,button)
        if button=="LeftButton" then SetItemRef(link,text,button) end
    end,
    OnHyperlinkEnter=function(d,link,text,region)
        if not era and link:match("(.-):")~="player" then return end
        d.linkRegion,d.linkText,d.nextUpdateTime=region,text,GetTime()
        StaticPopupDialogs.GROUP_INVITE_CONFIRMATION.OnUpdate(d)
    end,
    OnHyperlinkLeave=function(d)
        d.linkRegion,d.linkText,d.nextUpdateTime=nil,nil,nil
        GameTooltip:Hide()
    end})
