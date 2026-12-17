-- Blizzard_ChatFrameBase Shared/SlashCommands.lua and family overrides.
-- Direct callbacks only. Edit-box drafts never dispatch commands.
local st,installed,era=...
local list=rawget(_G,"SlashCmdList")
if not list then return end
local cmd={}
local function tooLong(name)
    if name and #name>Constants.ChatFrameConstants.MaxCharacterNameBytes then
        ChatFrameUtil.DisplayUsageError(ERR_NAME_TOO_LONG2)
        return true
    end
end
local function split(msg)
    local name=msg:gsub("%s*([^%s]+).*","%1")
    local rest=msg:gsub("%s*([^%s]+)%s*(.*)","%2")
    return name,rest
end
local function notice(text,kind)
    local c=ChatTypeInfo[kind]
    DEFAULT_CHAT_FRAME:AddMessage(text,c.r,c.g,c.b,c.id)
end
function cmd.JOIN(msg)
    local name,password=split(msg)
    if name=="" then notice(CHAT_JOIN_HELP,"SYSTEM");return end
    local frame=DEFAULT_CHAT_FRAME
    local zone,canonical=JoinPermanentChannel(name,password,frame:GetID(),1)
    if not zone then notice(CHAT_INVALID_NAME_NOTICE,"CHANNEL");return end
    local i=1
    while frame.channelList[i] do i=i+1 end
    frame.channelList[i],frame.zoneChannelList[i]=canonical or name,zone
end
function cmd.CHAT_PASSWORD(msg) SetChannelPassword(split(msg)) end
function cmd.CHAT_OWNER(msg)
    local name,owner=split(msg)
    if tooLong(owner) or name=="" then return end
    if owner=="" then DisplayChannelOwner(name) else SetChannelOwner(name,owner) end
end
for key,api in pairs({CHAT_MODERATOR="ChannelModerator",CHAT_UNMODERATOR="ChannelUnmoderator",
    CHAT_CINVITE="ChannelInvite",CHAT_KICK="ChannelKick",CHAT_BAN="ChannelBan",CHAT_UNBAN="ChannelUnban"}) do
    cmd[key]=function(msg)
        local channel,player=msg:match("%s*([^%s]+)%s*(.*)")
        if player and not tooLong(player) then _G[api](channel,player) end
    end
end
for key,api in pairs({LEAVE="LeaveChannelByName",LIST_CHANNEL="ListChannelByName",CHAT_ANNOUNCE="ChannelToggleAnnouncements"}) do
    cmd[key]=function(msg)
        local name=msg:match("%s*([^%s]+)")
        if name then _G[api](name) elseif key=="LIST_CHANNEL" then ListChannels() end
    end
end
for key,method in pairs({HELP="DisplayHelpText",MACROHELP="DisplayMacroHelpText",CHAT_HELP="DisplayChatHelp",TIME="DisplayGameTime"}) do
    cmd[key]=function() ChatFrameUtil[method](DEFAULT_CHAT_FRAME) end
end
function cmd.REPLY(msg,box)
    local target=ChatFrameUtil.GetLastTellTarget()
    if target then C_ChatInfo.SendChatMessage(ChatFrameUtil.SubstituteChatMessageBeforeSend(msg),"WHISPER",box.languageID,target) end
end
function cmd.CHANNEL(msg,box)
    C_ChatInfo.SendChatMessage(ChatFrameUtil.SubstituteChatMessageBeforeSend(msg),"CHANNEL",box.languageID,box:GetChannelTarget())
end
function cmd.CHAT_DND(msg) C_ChatInfo.SendChatMessage(msg,"DND") end
function cmd.CHAT_AFK(msg)
    if not era and C_PvP.IsInRatedMatchWithDeserterPenalty() then ConfirmOrLeaveBattlefield();return end
    C_ChatInfo.SendChatMessage(msg,"AFK")
end
function cmd.FRIENDS(msg)
    if C_GameRules.IsGameRuleActive(Enum.GameRule.IngameFriendsListDisabled) then return end
    if msg=="" and UnitIsHumanPlayer("target") then msg=GetUnitName("target",true) end
    if not msg or msg=="" then ToggleFriendsPanel();return end
    local name,note=msg:match("%s*([^%s]+)%s*(.*)")
    if name and (era or C_FriendList.IsLegacyFriendSystemEnabled()) then C_FriendList.AddOrRemoveFriend(name,note) end
end
function cmd.REMOVEFRIEND(msg)
    if era or C_FriendList.IsLegacyFriendSystemEnabled() then C_FriendList.RemoveFriend(msg) end
end
function cmd.WHO(msg)
    if C_GameRules.IsGameRuleActive(Enum.GameRule.IngameWhoListDisabled) or Kiosk.IsEnabled() then return end
    if msg=="" then msg=WhoFrame_GetDefaultWhoCommand();ShowWhoPanel() end
    WhoFrameEditBox:SetText(msg)
    C_FriendList.SendWho(msg,Enum.SocialWhoOrigin.Chat)
end
function cmd.GUILD_MOTD(msg) C_GuildInfo.SetMOTD(msg) end
function cmd.GUILD_INFO() GuildInfo() end
function cmd.GUILD_INVITE(msg)
    if msg=="" then msg=GetUnitName("target",true) end
    if not tooLong(msg) then C_GuildInfo.Invite(msg) end
end
if era then
    function cmd.GUILD_ROSTER() if IsInGuild() then ToggleFriendsFrame(FRIEND_TAB_GUILD) end end
end
for _,key in ipairs({"INVITE","REQUEST_INVITE","UNINVITE"}) do
    cmd[key]=function(msg)
        if msg=="" then
            if key=="INVITE" and not era and not UnitIsHumanPlayer("target") then return end
            msg=GetUnitName("target",true)
        end
        if not msg then ChatFrameUtil.DisplayUsageError(ERR_NO_TARGET_OR_NAME);return end
        if key=="UNINVITE" then C_PartyInfo.UninviteUnit(msg)
        elseif not tooLong(msg) then
            if key=="INVITE" then
                if era then InviteToGroup(msg) else C_PartyInfo.InviteUnit(msg) end
            elseif era then RequestInviteFromUnit(msg) else C_PartyInfo.RequestInviteFromUnit(msg) end
        end
    end
end
function cmd.PROMOTE(msg) C_PartyInfo.PromoteToLeader(msg) end
function cmd.READYCHECK()
    if UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") then C_PartyInfo.DoReadyCheck() end
end
function cmd.COUNTDOWN(msg)
    local n=tonumber((msg:gsub("(%s*)(%d+)","%2")))
    if n and n<=Constants.PartyCountdownConstants.MaxCountdownSeconds then C_PartyInfo.DoCountdown(n) end
end
function cmd.RANDOM(msg)
    local first=msg:gsub("(%s*)(%d+)(.*)","%2",1)
    local last,count=msg:gsub("(%s*)(%d+)([-%s]+)(%d+)(.*)","%4",1)
    if count>0 then RandomRoll(first,last) else RandomRoll("1",first=="" and "100" or first) end
end
function cmd.CHATLOG()
    local enable=not LoggingChat()
    LoggingChat(enable)
    notice(enable and CHATLOGENABLED or CHATLOGDISABLED,"SYSTEM")
end
function cmd.PLAYED() RequestTimePlayed() end
function cmd.FOLLOW(msg) FollowUnit(msg) end
function cmd.TRADE() InitiateTrade("target") end
function cmd.INSPECT() InspectUnit("target") end
function cmd.PVP() C_PvP.TogglePVP() end
function cmd.BENCHMARK(msg) SetTaxiBenchmarkMode(ValueToBoolean(msg),true) end
function cmd.DISMOUNT(msg) if SecureCmdOptionParse(msg) then Dismount() end end
function cmd.LEAVEVEHICLE(msg) if SecureCmdOptionParse(msg) then VehicleExit() end end
function cmd.TARGET_MARKER(msg)
    local marker,target=SecureCmdOptionParse(msg)
    target=target or "target"
    local prefix=marker and marker:sub(1,1)
    if prefix=="!" or prefix=="~" then
        marker=tonumber(marker:match("%d+"))
        local current=GetRaidTargetIndex(target)
        if prefix=="!" and current==marker or prefix=="~" and current~=nil then return end
    else marker=tonumber(marker) end
    if marker then SetRaidTarget(target,marker) end
end
local function preferCharacter(name)
    if C_Glue.IsOnGlueScreen() then return false end
    if UnitIsHumanPlayer("target") then
        local target=NameUtil.GetUnmodifiedUnitFullName("target")
        if target and strcmputf8i(name,target)==0 then return true end
    end
    local sep=Constants.CharacterNameSeparatorConsts
    if name:find(sep.CHARACTERNAME_SURNAME_SEPARATOR,1,true) and not RegionalUniqueNamesEnabled() then return false end
    local first,realm,extra=string.split(sep.CHARACTERNAME_REALMNAME_SEPARATOR,name)
    if first~="" and realm and realm~="" and not extra and not name:find("[%s#|]") then return true end
    return C_AutoComplete.IsRecognizedName(name,AUTOCOMPLETE_FLAG_ALL or 0xffffffff,Enum.AutoCompleteEntryFlag.Bnet)
end
function cmd.IGNORE(msg)
    if msg=="" then
        if not UnitIsHumanPlayer("target") then ToggleIgnorePanel();return end
        if not era then C_FriendList.AddOrDelIgnore(NameUtil.GetUnmodifiedUnitFullName("target"));return end
    elseif not era and preferCharacter(msg) then C_FriendList.AddOrDelIgnore(msg);return end
    local id=BNet_GetBNetIDAccount(msg)
    if not id then C_FriendList.AddOrDelIgnore(msg)
    elseif BNIsFriend(id) then SendSystemMessage(ERR_CANNOT_IGNORE_BN_FRIEND)
    elseif era then BNSetBlocked(id,not BNIsBlocked(id))
    else C_BattleNet.SetBlocked(id,not BNIsBlocked(id)) end
end
function cmd.UNIGNORE(msg)
    if msg=="" then
        if not UnitIsHumanPlayer("target") then ToggleIgnorePanel();return end
        if not era then msg=NameUtil.GetUnmodifiedUnitFullName("target") end
    end
    C_FriendList.DelIgnore(msg)
end
function cmd.MACRO() if not Kiosk.IsEnabled() then ShowMacroFrame() end end
function cmd.ACHIEVEMENTUI() if not Kiosk.IsEnabled() then ToggleAchievementFrame() end end
function cmd.OPEN_LOOT_HISTORY() ToggleLootHistoryFrame() end
function cmd.RAIDFINDER() if C_LFGInfo.IsLFREnabled() then PVEFrame_ToggleFrame("GroupFinderFrame",RaidFinderFrame) end end
function cmd.RESETCHAT() FCF_ResetAllWindows() end
function cmd.UI_ERRORS_OFF()
    UIErrorsFrame:UnregisterEvent("UI_ERROR_MESSAGE")
    SetCVar("Sound_EnableSFX","0")
end
function cmd.UI_ERRORS_ON()
    UIErrorsFrame:RegisterEvent("UI_ERROR_MESSAGE")
    SetCVar("Sound_EnableSFX","1")
end
function cmd.EVENTTRACE(msg)
    UIParentLoadAddOn("Blizzard_EventTrace")
    EventTrace:ProcessChatCommand(msg)
end
function cmd.API(msg)
    APIDocumentation_LoadUI()
    APIDocumentation:HandleSlashCommand(msg)
end
if era then
    function cmd.LOOT_FFA() C_PartyInfo.SetLootMethod(Enum.LootMethod.Freeforall) end
    function cmd.LOOT_ROUNDROBIN() C_PartyInfo.SetLootMethod(Enum.LootMethod.Roundrobin) end
else
    function cmd.DUNGEONS() ToggleLFDParentFrame() end
    function cmd.CLICKCASTING() ToggleClickBindingFrame() end
    function cmd.EDITMODE()
        if EditModeManagerFrame:CanEnterEditMode() then ShowUIPanel(EditModeManagerFrame)
        else ChatFrameUtil.DisplaySystemMessageInPrimary(ERROR_SLASH_EDITMODE_CANNOT_ENTER) end
    end
end
local function speech(handler,msg,alerts)
    local action,ok,text,narrated=handler:EvaluateTextToSpeechCommand(msg)
    if action==nil then
        if alerts then handler:SpeakConfirmation(CAA_COMMAND_SYNTAX_ERROR,CAA_COMMAND_SYNTAX_ERROR_NARRATED)
        else handler:SpeakConfirmation(TEXTTOSPEECH_COMMAND_SYNTAX_ERROR) end
    elseif ok then
        if not alerts then TextToSpeechFrame_Update(TextToSpeechFrame)
        elseif not action.isMainToggle and not GetCVarBool("CAAEnabled") then
            handler:SpeakConfirmation(SLASH_CAA_DISABLED_WARNING,SLASH_CAA_DISABLED_WARNING_NARRATED)
        end
    else
        if not text then
            if alerts and not era then
                local help=handler:GetCommandHelpText(action)
                if not TableIsEmpty(help) then text,narrated=help[1].displayText,help[1].narratedText end
            else text,narrated=handler:GetCommandHelpText(action) end
        end
        if text then handler:SpeakConfirmation(text,narrated)
        else handler:SpeakConfirmation(CAA_COMMAND_SYNTAX_ERROR,CAA_COMMAND_SYNTAX_ERROR_NARRATED) end
    end
end
function cmd.TEXTTOSPEECH(msg) speech(TextToSpeechCommands,msg,false) end
function cmd.CAA(msg) speech(CAACommands,msg,true) end

local function bind(t,key,path,fn)
    if st.generated[path] and t[key]==st.generated[path] then
        t[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_socialcommands.lua"
        installed[#installed+1]=path
    end
end
-- Blizzard_SharedXML/TypeUtil.lua uses the third argument for unrecognized values.
bind(_G,"ValueToBoolean","ValueToBoolean",function(value,_,fallback)
    if value==nil then return false end
    if type(value)=="boolean" then return value end
    if type(value)=="number" then return value~=0 end
    if type(value)=="string" then return StringToBoolean(value,fallback) end
    return fallback
end)
for key,fn in pairs(cmd) do bind(list,key,"SlashCmdList."..key,fn) end

-- FriendsFrame.lua uses the LFG panel in Camelot.
bind(_G,"WhoFrame_GetDefaultWhoCommand","WhoFrame_GetDefaultWhoCommand",function()
    local level=UnitLevel("player")
    local zone=(era and GetRealZoneText or GetAreaText)()
    return WHO_TAG_ZONE..'"'..zone..'" '..math.max(1,level-3).."-"..math.min(level+3,GetMaxPlayerLevel())
end)
bind(_G,"ShowWhoPanel","ShowWhoPanel",function()
    local frame=era and FriendsFrame or LFGParentFrame
    PanelTemplates_SetTab(frame,era and 2 or 3)
    if not frame:IsShown() then ShowUIPanel(frame)
    elseif era then FriendsFrame_OnShow()
    else LFGVanilla_ShowFrame(frame) end
end)
