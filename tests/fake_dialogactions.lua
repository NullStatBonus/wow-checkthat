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
        autoCompleteArgs={},editBoxSecureText=true,editBoxWidth=250,button1=INVITE_COMMUNITY_MEMBER_POPUP_SEND_INVITE,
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
input("CHAT_CHANNEL_PASSWORD",CHAT_PASSWORD_NOTICE_POPUP,31,function(box,name)
    local f=DEFAULT_CHAT_FRAME
    local zone,channel=JoinPermanentChannel(name,box:GetText(),f:GetID(),1)
    if not zone then return end
    local i=1
    while f.channelList[i] do i=i+1 end
    f.channelList[i],f.zoneChannelList[i]=channel or name,zone
    StaticPopupDialogs.CHAT_CHANNEL_INVITE.inviteAccepted=1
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
local sound=SOUNDKIT and SOUNDKIT.IG_PLAYER_INVITE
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
