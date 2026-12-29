-- Level 9 Blizzard_ChatFrameBase. Deprecated names and live frames must see the
-- same focus, filter and whisper state, including with local UI source loaded.
local st, installed, era = ...
local g, u = _G, {}
if not g.ChatFrameUtil or not g.CHAT_FRAMES or not g.ChatFrame1EditBox then return end
-- ChatFrame.xml routes the transcription window's registered events through ChatFrameMixin.
if st.installedFrom.VoiceTranscriptionFrame_Init == "blizzard-ui" then
    local voice = g.ChatFrame3
    if voice and voice.customEventHandler and not voice:GetScript("OnEvent") then
        voice:SetScript("OnEvent",voice.OnEvent)
    end
end
-- The census can contain a window alias from the recording session.
g.ACTIVE_CHAT_EDIT_BOX, g.LAST_ACTIVE_CHAT_EDIT_BOX = nil,nil
g.CHAT_FOCUS_OVERRIDE, g.CHAT_SHOW_IME = nil,false
g.SELECTED_DOCK_FRAME = g.DEFAULT_CHAT_FRAME
g.GENERAL_CHAT_DOCK.selected = g.DEFAULT_CHAT_FRAME
local function pack(...) return {n=select("#",...), ...} end
local function find(list, fn)
    for i, v in ipairs(list) do if v == fn then return i end end
end
local function add(list, fn)
    if not find(list,fn) then list[#list+1] = fn end
end
local function remove(list, fn)
    local i = find(list,fn)
    if i then table.remove(list,i) end
end
-- Shared/ChatFrameFilters.lua. Era always passes 14 arguments, Forever packs
-- the actual argument count including trailing nils.
function u.CreateMessageEventFilterRegistry()
    local byEvent, registry = {}, {}
    function registry:AddFilter(event, fn)
        byEvent[event] = byEvent[event] or {}
        add(byEvent[event],fn)
    end
    function registry:RemoveFilter(event, fn)
        if byEvent[event] then remove(byEvent[event],fn) end
    end
    function registry:ProcessFilters(frame,event,...)
        local args, discard = pack(...), false
        for _,fn in ipairs(byEvent[event] or {}) do
            local result = {}
            if g.canaccessvalue(args[1]) then
                result = pack(g.securecallfunction(fn,frame,event,unpack(args,1,era and 14 or args.n)))
            end
            discard = result[1]
            if discard then break end
            if result[2] then args = pack(unpack(result,2,result.n)) end
        end
        return discard, unpack(args,1,era and 14 or args.n)
    end
    return registry
end
function u.CreateSenderNameFilterRegistry()
    local filters, registry = {}, {}
    function registry:AddFilter(fn) add(filters,fn) end
    function registry:RemoveFilter(fn) remove(filters,fn) end
    function registry:ProcessFilters(event,name,...)
        for _,fn in ipairs(filters) do
            if g.canaccessvalue(name) then
                local value = g.securecallfunction(fn,event,name,...)
                if value ~= nil then name = value end
            end
        end
        return name
    end
    return registry
end
local messages, senders = u.CreateMessageEventFilterRegistry(), u.CreateSenderNameFilterRegistry()
function u.GetMessageEventFilters() return messages end
function u.AddMessageEventFilter(...) messages:AddFilter(...) end
function u.RemoveMessageEventFilter(...) messages:RemoveFilter(...) end
function u.ProcessMessageEventFilters(...) return messages:ProcessFilters(...) end
function u.GetSenderNameFilters() return senders end
function u.AddSenderNameFilter(...) senders:AddFilter(...) end
function u.RemoveSenderNameFilter(...) senders:RemoveFilter(...) end
function u.ProcessSenderNameFilters(...) return senders:ProcessFilters(...) end

-- Shared/ChatFrameEditBox.lua. The stock edit boxes predate template loading.
function u.GetChatFrame(i) return g["ChatFrame"..i] end
function u.ForEachChatFrame(fn)
    for _,name in pairs(g.CHAT_FRAMES) do fn(g[name]) end
end
local function applyDraft(box)
    if box:GetScript("OnUpdate") == applyDraft then box:SetScript("OnUpdate",nil) end
    box:OnUpdate()
end
local accessors = {}
for method, attr in pairs({ChatType="chatType",StickyType="stickyType",TellTarget="tellTarget",ChannelTarget="channelTarget"}) do
    accessors["Get"..method] = function(self) return self:GetAttribute(attr) end
    accessors["Set"..method] = function(self,v) self:SetAttribute(attr,v) end
end
function accessors:GetChannelTarget()
    local value = self:GetAttribute("channelTarget")
    if value == nil then return 0 end
    return (g.GetChannelName(value))
end
u.ForEachChatFrame(function(frame)
    local box = frame and frame.editBox
    if not box then return end
    for method,fn in pairs(accessors) do box[method] = fn end
    if not box:GetChatType() then box:SetChatType("SAY") end
    if not box:GetStickyType() then box:SetStickyType("SAY") end
end)

local sticky, targets, told, toldKind = {}, {}
function u.RegisterForStickyFocus(f) sticky[f] = true end
function u.UnregisterForStickyFocus(f) sticky[f] = nil end
function u.HasStickyFocus()
    for f in pairs(sticky) do if f:HasStickyFocus() then return true end end
    return false
end
function u.SetChatFocusOverride(box) g.CHAT_FOCUS_OVERRIDE = box end
function u.GetChatFocusOverride() return g.CHAT_FOCUS_OVERRIDE end
function u.ClearChatFocusOverride() g.CHAT_FOCUS_OVERRIDE = nil end
function u.SetIMEShown(shown) g.CHAT_SHOW_IME = shown end
function u.GetActiveWindow() return g.ACTIVE_CHAT_EDIT_BOX end
function u.GetLastActiveWindow() return g.LAST_ACTIVE_CHAT_EDIT_BOX end
function u.GetActiveChatType()
    local box = u.GetActiveWindow()
    return box and box:GetChatType() or nil
end
local function classic(box)
    return g.GetCVar("chatStyle") == "classic" and not (box and box.chatFrame and g.IsVoiceTranscription(box.chatFrame))
end
local function selectedBox()
    local frame = g.FCFDock_GetSelectedWindow(g.GENERAL_CHAT_DOCK)
    return frame and frame.editBox or g.SELECTED_CHAT_FRAME.editBox or g.DEFAULT_CHAT_FRAME.editBox
end
function u.ChooseBoxForSend(preferred)
    local last = u.GetLastActiveWindow()
    if classic(last) then return g.DEFAULT_CHAT_FRAME.editBox end
    if preferred and preferred:IsShown() then return preferred.editBox end
    if last and last:GetParent():IsShown() then return last end
    return selectedBox()
end
local function deactivate(box)
    if box.Deactivate then return box:Deactivate() end
    box:SetFrameStrata("LOW")
    box:ClearFocus()
    if box.disableActivate or (classic(box) and not box.isGM) then box:Hide()
    else
        box:SetText("")
        if not box.isGM then box:SetAlpha(.35) end
        box:SetChatType(box:GetStickyType())
    end
    local language = g[box:GetName().."Language"]
    if language then language:Hide() end
end
function u.SetLastActiveWindow(box)
    if box and box.disableActivate then return end
    local old = u.GetLastActiveWindow()
    if old and old ~= box and not old.isGM and not classic(old) then old:Hide() end
    g.LAST_ACTIVE_CHAT_EDIT_BOX = box
    if box and box ~= u.GetActiveWindow() and not classic(box) then box:Show(); deactivate(box) end
    local function refresh(b)
        local btn = b and b.chatFrame and b.chatFrame.clickAnywhereButton
        if btn and btn.UpdateState then btn:UpdateState() end
    end
    refresh(old)
    refresh(box)
end
function u.DeactivateChat(box)
    if g.ACTIVE_CHAT_EDIT_BOX == box then g.ACTIVE_CHAT_EDIT_BOX = nil end
    deactivate(box)
end
function u.CheckUpdateNewcomerEditBoxHint()
    local box = u.GetActiveWindow() or u.GetLastActiveWindow()
    if box and box.UpdateNewcomerEditBoxHint then box:UpdateNewcomerEditBoxHint() end
end
function u.ActivateChat(box)
    if box.disableActivate then return end
    u.ClearChatFocusOverride()
    local active = u.GetActiveWindow()
    if active and active ~= box then u.DeactivateChat(active) end
    g.ACTIVE_CHAT_EDIT_BOX = box
    u.SetLastActiveWindow(box)
    box:Show()
    box:SetFocus()
    box:SetFrameStrata("DIALOG")
    box:Raise()
    if box.header then box.header:Show() end
    if box.SetFocusRegionsShown then box:SetFocusRegionsShown(true) end
    box:SetAlpha(1)
    u.CheckUpdateNewcomerEditBoxHint()
    if box.UpdateHeader then box:UpdateHeader() end
    if g.CHAT_SHOW_IME then
        local language = g[box:GetName().."Language"]
        if language then language:Show() end
    end
end
function u.FocusActiveWindow()
    if u.GetActiveWindow() then u.ActivateChat(u.GetActiveWindow()) end
end
function u.OpenChat(text,frame,cursor)
    local override = u.GetChatFocusOverride()
    if not frame and override and (override.supportsSlashCommands or not text or text:sub(1,1) ~= "/") then
        override:SetFocus()
        if text then override:SetText(text) end
        return
    end
    local box = u.ChooseBoxForSend(frame)
    u.ActivateChat(box)
    box.desiredCursorPosition = cursor
    if text then
        box.text, box.setText = text, 1
        box:SetScript("OnUpdate",applyDraft)
    end
    local kind = box:GetStickyType()
    if box:GetChatType() == kind and ((kind == "PARTY" and not g.IsInGroup(g.LE_PARTY_CATEGORY_HOME))
        or (kind == "RAID" and not g.IsInRaid(g.LE_PARTY_CATEGORY_HOME))
        or (kind == "INSTANCE_CHAT" and not g.IsInGroup(g.LE_PARTY_CATEGORY_INSTANCE))) then box:SetChatType("SAY") end
    if box.UpdateHeader then box:UpdateHeader() end
    return box
end
function u.UpdateChatFrames()
    u.ForEachChatFrame(function(f) u.DeactivateChat(f.editBox) end)
    local box = selectedBox()
    u.ActivateChat(box)
    u.DeactivateChat(box)
end
local function indexOf(name,kind)
    for i,t in ipairs(targets) do
        if t[1]:upper() == name:upper() and t[2]:upper() == kind:upper() then return i end
    end
end
function u.SetLastTellTarget(name,kind)
    local i = indexOf(name,kind)
    if i then table.remove(targets,i) end
    table.insert(targets,1,{name,kind})
    targets[g.ChatFrameConstants.MaxRememberedWhisperTargets+1] = nil
end
function u.GetLastTellTarget()
    if targets[1] then return unpack(targets[1]) end
    return nil
end
function u.GetNextTellTarget(name,kind)
    local i = name and name ~= "" and indexOf(name,kind)
    return unpack((i and targets[i+1]) or targets[1] or {"",""})
end
function u.SetLastToldTarget(name,kind) told,toldKind = name,kind end
function u.GetLastToldTarget() return told,toldKind end
local function reply(frame,name,kind)
    if not name then return end
    local box = u.ChooseBoxForSend(frame)
    box:SetChatType(kind)
    box:SetTellTarget(name)
    if box.UpdateHeader then box:UpdateHeader() end
    if u.GetActiveWindow() ~= box then u.OpenChat("",frame) end
end
function u.ReplyTell(frame) reply(frame,u.GetLastTellTarget()) end
function u.ReplyTell2(frame) reply(frame,u.GetLastToldTarget()) end
function u.SendTellWithMessage(name,text,frame)
    local box = u.ChooseBoxForSend(frame)
    if box ~= u.GetActiveWindow() then u.OpenChat("",frame) end
    box.setText = 0
    box:SetChatType("WHISPER")
    box:SetTellTarget(name)
    box:SetText(text)
end
function u.SendTell(name,frame) u.SendTellWithMessage(name,"",frame) end
if not era then
    function u.GetCharacterWhisperTargetIfTitleFriend(name)
        local id = g.BNet_GetBNetIDAccount(name)
        if id then return g.C_BattleNet.GetDefaultTitleWhisperTarget(id) end
        return nil
    end
end
function u.SendBNetTell(name)
    local target = not era and name and u.GetCharacterWhisperTargetIfTitleFriend(name)
    if target then u.SendTell(target) else reply(nil,name,"BN_WHISPER") end
end

-- Classic and Mainline ChatFrameUtilOverrides. Link insertion never submits a message.
function u.InsertLink(text)
    if not text then return false end
    local active = u.GetActiveWindow()
    if active and era then active:Insert(text); return true end
    local function itemName()
        if text:find("item:",1,true) then return g.C_Item.GetItemInfo(text) end
        if text:find("battlepet:",1,true) then return text:match("%[(.+)%]") end
    end
    if era and g.BrowseName and g.BrowseName:IsVisible() then
        local item = itemName()
        if item then g.BrowseName:SetText('"'..item..'"'); return true end
    end
    local macro = g.MacroFrameText
    if macro and macro:HasFocus() then
        local index = macro:GetCursorPosition()
        local item = text:find("item:",1,true) and itemName()
        if index == 0 or macro:GetText():sub(index,index) == "\n" then
            local cmd = item and (g.C_Item.GetItemSpell(text) and g.SLASH_USE1 or g.SLASH_EQUIP1) or g.SLASH_CAST1
            macro:Insert(cmd.." "..(item or text).."\n")
        else macro:Insert(item or text) end
        return true
    end
    local page = not era and g.ProfessionsFrame and g.ProfessionsFrame.CraftingPage
    local search = page and page.RecipeList and page.RecipeList.SearchBox
    if search and search:HasFocus() then
        local item = itemName()
        if item then search:SetText(item); return true end
    end
    local community = g.CommunitiesFrame and g.CommunitiesFrame.ChatEditBox
    if community and community:HasFocus() then community:Insert(text); return true end
    if active then active:Insert(text); active:SetFocus(); return true end
    if (not era or not g.IsUsingLegacyAuctionClient()) and g.AuctionHouseFrame and g.AuctionHouseFrame:IsVisible() then
        local item = itemName()
        if item and g.AuctionHouseFrame:SetSearchText(item) then return true end
    end
    return false
end
function u.LinkItem(id,link)
    link = link or select(2,g.C_Item.GetItemInfo(id))
    if link then
        if u.GetActiveWindow() then u.InsertLink(link) else u.OpenChat(link) end
    end
end
function u.TryInsertChatLink(link)
    if g.IsModifiedClick("CHATLINK") and link then return u.InsertLink(link) end
end
function u.TryInsertQuestLinkForQuestID(id) return u.TryInsertChatLink(g.GetQuestLink(id)) end
function u.SubstituteChatMessageBeforeSend(msg)
    return (msg:gsub("%b{}", function(tag)
        local index = g.GROUP_TAG_LIST and g.GROUP_TAG_LIST[tag:sub(2,-2):lower()]
        if index then return "{"..g.GROUP_LANGUAGE_INDEPENDENT_STRINGS[index].."}" end
    end))
end
function u.GetChatCategory(kind) return g.CHAT_INVERTED_CATEGORY_LIST[kind] or kind end
function u.CanChatGroupPerformExpressionExpansion(kind)
    if kind == "INSTANCE_CHAT" then return g.IsInRaid(g.LE_PARTY_CATEGORY_INSTANCE) end
    return kind == "RAID"
end
function u.GetMobileEmbeddedTexture(r,green,b)
    return ("|TInterface\\ChatFrame\\UI-ChatIcon-ArmoryChat:14:14:0:0:16:16:0:16:0:16:%d:%d:%d|t"):format(
        math.floor(r*255),math.floor(green*255),math.floor(b*255))
end
function u.GetOutMessageFormatKey(kind) return g["CHAT_"..kind.."_GET"] or "" end
function u.GetTimestampFormat()
    -- The stock Social settings registrar owns the setting when it runs.
    local value = g.Settings.GetValue("showTimestamps") or g.GetCVar("showTimestamps")
    if value ~= "none" then return value end
    return nil
end
function u.ShouldColorChatByClass(info)
    local override = g.GetCVar("chatClassColorOverride")
    if override == "0" then return true end
    if override == "1" then return false end
    return info and info.colorNameByClass
end
local function colorName(name,guid)
    local _,class = g.GetPlayerInfoByGUID(guid)
    local color = class and g.RAID_CLASS_COLORS[class]
    if color then return color:WrapTextInColorCode(name) end
    return name
end
function u.GetDecoratedSenderName(event,...)
    local _,sender,_,_,_,_,_,channel,_,_,_,guid,_,_,discord = ...
    local kind = event:sub(10)
    if kind:find("^WHISPER") then kind = "WHISPER"
    elseif kind:find("^CHANNEL") then kind = "CHANNEL"..channel end
    local name = g.Ambiguate(sender,kind == "GUILD" and "guild" or "none")
    if not era and discord and discord.userID ~= 0 then
        if discord.globalName and discord.type == g.Enum.DiscordDisplayNameType.GlobalName then
            return u.DiscordNameColorize(discord.globalName)
        end
        guid,name = discord.lastOnlineGUID, discord.lastOnlineName
    end
    if guid and g.C_ChatInfo.IsTimerunningPlayer(guid) then name = g.TimerunningUtil.AddSmallIcon(name) end
    if guid and u.ShouldColorChatByClass(g.ChatTypeInfo[kind]) then name = colorName(name,guid) end
    return u.ProcessSenderNameFilters(event,name,...)
end
function u.GetPFlag(flag,zone)
    if flag == "GM" or flag == "DEV" then return "|TInterface\\ChatFrame\\UI-ChatIcon-Blizz:12:20:0:0:32:16:4:28:0:16|t " end
    if flag == "GUIDE" or flag == "NEWCOMER" then
        if era then return "" end
        local status = g.Enum.PlayerMentorshipStatus
        local wanted = flag == "GUIDE" and status.Mentor or status.Newcomer
        if u.GetMentorChannelStatus(wanted,g.C_ChatInfo.GetChannelRulesetForChannelID(zone)) == wanted then
            return flag == "GUIDE" and g.NPEV2_CHAT_USER_TAG_GUIDE.." " or g.NPEV2_CHAT_USER_TAG_NEWCOMER
        end
        return ""
    end
    if flag == "DISCORD" and not era then return g.CreateAtlasMarkup("UI-ChatIcon-Discord").." " end
    return g["CHAT_FLAG_"..flag] or ""
end

local function display(frame,text,kind)
    local info = g.ChatTypeInfo[kind or "SYSTEM"]
    frame:AddMessage(text,info.r,info.g,info.b,info.id)
end
function u.DisplayGMOTD(frame,msg)
    if msg and msg ~= "" then display(frame,g.GUILD_MOTD_TEMPLATE:format(msg),"GUILD") end
end
function u.DisplaySystemMessage(frame,text) display(frame,text) end
function u.DisplaySystemMessageInPrimary(text) display(g.DEFAULT_CHAT_FRAME,text) end
function u.DisplaySystemMessageInCurrent(text) display(g.SELECTED_CHAT_FRAME,text) end
u.DisplayUsageError, u.AddSystemMessage = u.DisplaySystemMessageInPrimary,u.DisplaySystemMessageInPrimary
function u.DisplayGameTime(frame) if frame then display(frame,g.GameTime_GetGameTime(true)) end end
function u.DisplayHelpTextSimple(frame) if frame then display(frame,g.HELP_TEXT_SIMPLE) end end
for key,prefix in pairs({DisplayChatHelp="CHAT_HELP", DisplayHelpText="HELP", DisplayMacroHelpText="MACRO_HELP"}) do
    u[key] = function(frame)
        if not frame then return end
        local i = 1
        while g[prefix.."_TEXT_LINE"..i] do
            local text = g[prefix.."_TEXT_LINE"..i]
            if text ~= "" or prefix ~= "CHAT_HELP" then display(frame,text) end
            i = i+1
        end
    end
end
function u.TimeBreakDown(time)
    return math.floor(time/86400),math.floor(time/3600)%24,math.floor(time/60)%60,time%60
end
function u.DisplayTimePlayed(frame,total,level)
    local function duration(t) return g.TIME_DAYHOURMINUTESECOND:format(u.TimeBreakDown(t)) end
    display(frame,g.TIME_PLAYED_TOTAL:format(duration(total)))
    display(frame,g.TIME_PLAYED_LEVEL:format(duration(level)))
end
function u.DisplayLevelUp(frame,level,health,mana,points,_,...)
    display(frame,g.LEVEL_UP:format(level,level))
    display(frame,(mana > 0 and g.LEVEL_UP_HEALTH_MANA or g.LEVEL_UP_HEALTH):format(health,mana))
    if points > 0 then display(frame,g.GetText("LEVEL_UP_CHAR_POINTS",nil,points):format(points)) end
    for i=1,5 do
        local stat = select(i,...)
        if stat and stat > 0 then display(frame,g.LEVEL_UP_STAT:format(g["SPELL_STAT"..i.."_NAME"],stat)) end
    end
end
function u.ChatPageUp() g.SELECTED_CHAT_FRAME:PageUp() end
function u.ChatPageDown() g.SELECTED_CHAT_FRAME:PageDown() end
for _,method in ipairs({"ScrollUp","ScrollDown","ScrollToBottom"}) do
    u[method] = function() g.SELECTED_DOCK_FRAME[method](g.SELECTED_DOCK_FRAME) end
end

function u.TruncateToMaxLength(text,limit)
    if g.strlenutf8(text) > limit then return text:sub(1,limit-2).."..." end
    return text
end
function u.GetChannelColor(info) return info.r,info.g,info.b end
function u.GetChannelShortcutName(id)
    if era then
        local _,name = g.GetChannelName(id)
        return g.strtrim(name:match("([^%-]+)"))
    end
    if type(id) == "string" and not tonumber(id) then id = g.GetChannelName(id) end
    return g.C_ChatInfo.GetChannelShortcut(id)
end
function u.GetCommunitiesChannelName(club,stream) return "Community:"..tostring(club)..":"..tostring(stream) end
function u.GetCommunityAndStreamFromChannel(channel)
    local club,stream = channel:match("(%d+):(%d+)")
    return tonumber(club),tonumber(stream)
end
function u.GetCommunitiesChannelLocalID(club,stream)
    return (g.GetChannelName(u.GetCommunitiesChannelName(club,stream)))
end
function u.GetCommunitiesChannel(club,stream)
    local wanted = u.GetCommunitiesChannelName(club,stream)
    for i=1,g.Constants.ChatFrameConstants.MaxChatChannels do
        local _,name = g.GetChannelName(i)
        if name == wanted then return "CHANNEL"..i,i end
    end
end
function u.CanAddChannel()
    return g.C_ChatInfo.GetNumActiveChannels() < g.Constants.ChatFrameConstants.MaxChatChannels
end
function u.GetCommunityAndStreamName(club,stream)
    local types,c = g.Enum.ClubStreamType,g.ChatFrameConstants
    local row = g.C_Club.GetStreamInfo(club,stream)
    local kind = row and row.streamType
    if row and (kind == types.Guild or kind == types.Officer or (not era and kind == types.Discord)) then return row.name end
    local info = g.C_Club.GetClubInfo(club)
    local title = info and (info.shortName or info.name) or ""
    if kind == types.General then return u.TruncateToMaxLength(title,c.TruncatedCommunityNameWithoutChannelLength) end
    return u.TruncateToMaxLength(title,c.TruncatedCommunityNameLength).." - "..u.TruncateToMaxLength(row and row.name or "",c.TruncatedCommunityNameLength)
end
function u.ResolveChannelName(name)
    local club,stream = u.GetCommunityAndStreamFromChannel(name)
    if club and stream then return u.GetCommunityAndStreamName(club,stream) end
    return name
end
function u.ResolvePrefixedChannelName(name)
    local prefix,channel = name:match("(%d+. )(.*)")
    return prefix..u.ResolveChannelName(channel)
end
function u.GetFullChannelInfo(id)
    local info = g.C_ChatInfo.GetChannelInfoFromIdentifier(id)
    if info then info.humanReadableName = u.ResolveChannelName(info.name) end
    return info
end
function u.GetSlashCommandForChannelOpenChat(id) return "/"..id end
function u.GetCommunitiesChannelColor(club,stream)
    local channel = u.GetCommunitiesChannel(club,stream)
    if channel and g.ChatTypeInfo[channel] then return u.GetChannelColor(g.ChatTypeInfo[channel]) end
    local info = g.C_Club.GetClubInfo(club)
    if info and info.clubType == g.Enum.ClubType.Guild then
        local row = g.C_Club.GetStreamInfo(club,stream)
        local key = row and row.streamType == g.Enum.ClubStreamType.Officer and "OFFICER" or "GUILD"
        if not era and row and row.streamType == g.Enum.ClubStreamType.Discord then key = "GUILD_DISCORD" end
        return u.GetChannelColor(g.ChatTypeInfo[key])
    end
    if info and info.clubType == g.Enum.ClubType.BattleNet then return g.BATTLENET_FONT_COLOR:GetRGB() end
    return g.DEFAULT_CHAT_CHANNEL_COLOR:GetRGB()
end
function u.AddCommunitiesChannel(frame,name,color,selectChannel)
    local id = frame:AddChannel(name)
    frame:AddMessage(g.COMMUNITIES_CHANNEL_ADDED_TO_CHAT_WINDOW:format(id,u.ResolveChannelName(name)), color:GetRGB())
    if selectChannel then
        local box = frame.editBox
        box:SetChannelTarget(id)
        box:SetChatType("CHANNEL")
        box:SetStickyType("CHANNEL")
        if box.UpdateHeader then box:UpdateHeader() end
    end
end
function u.AddNewCommunitiesChannel(index,club,stream,selectChannel)
    local info = g.C_Club.GetClubInfo(club)
    if not info then return end
    g.C_Club.AddClubStreamChatChannel(club,stream)
    local color = g.DEFAULT_CHAT_CHANNEL_COLOR
    if info.clubType == g.Enum.ClubType.BattleNet then
        color = g.BATTLENET_FONT_COLOR
        g.ChangeChatColor(u.GetCommunitiesChannel(club,stream),color:GetRGB())
    end
    u.AddCommunitiesChannel(u.GetChatFrame(index),u.GetCommunitiesChannelName(club,stream),color,selectChannel)
end
function u.RemoveCommunitiesChannel(frame,club,stream,omit)
    local name = u.GetCommunitiesChannelName(club,stream)
    local id = frame:RemoveChannel(name)
    if not omit then
        frame:AddMessage(g.COMMUNITIES_CHANNEL_REMOVED_FROM_CHAT_WINDOW:format(id,u.ResolveChannelName(name)),u.GetCommunitiesChannelColor(club,stream))
    end
end

function u.GetColoredChatName(kind,target)
    local info = g.ChatTypeInfo[kind == "CHANNEL" and "CHANNEL"..target or kind]
    local color = ("|cff%02x%02x%02x"):format(info.r*255,info.g*255,info.b*255)
    if kind == "CHANNEL" then
        local id,name = g.GetChannelName(target)
        return color.."|Hchannel:channel:"..id.."|h["..id..". "..name:gsub("%s%-%s.*","").."]|h|r"
    elseif kind == "WHISPER" then
        return color.."["..g.WHISPER.."] |Hplayer:"..target.."|h["..target.."]|h|r"
    elseif not era and kind == "GUILD_DISCORD" then
        return color.."|H:channel:GUILD_DISCORD|h["..g.CreateAtlasMarkup("UI-ChatIcon-Discord")..g.CHAT_MSG_GUILD_DISCORD.."]|h|r"
    end
    return color.."|Hchannel:"..kind.."|h["..g[kind].."]|h|r"
end
function u.ImportAllListsToHash()
    -- Keep the runner's slash command lookup intact. Client proxy tables retain
    -- the registered entries when their staging tables are cleared.
    for _,list in ipairs({g.SlashCmdList,g.ChatTypeInfo}) do
        for key,value in pairs(list) do
            local i = 1
            while g["SLASH_"..key..i] do
                local cmd = g["SLASH_"..key..i]:upper()
                g.hash_ChatTypeInfoList[cmd] = key
                if list == g.SlashCmdList then g.hash_SlashCmdList[cmd] = value end
                i = i+1
            end
        end
    end
end
function u.ImportEmoteTokensToHash()
    for i=1,g.MAXEMOTEINDEX do
        local token,j = g["EMOTE"..i.."_TOKEN"],1
        while token and g["EMOTE"..i.."_CMD"..j] do
            g.hash_EmoteTokenList[g["EMOTE"..i.."_CMD"..j]:upper()] = token
            j = j+1
        end
    end
end
function u.HandleCautionaryChatMessage(id,confirm)
    local function match(_,_,_,_,_,_,_,_,args)
        return args and args[11] == id and type(args[2]) == "string" or false
    end
    local function replace(_,r,green,b,info,access,kind,event,args,format,...)
        local target = args[2]
        local text = g.CENSORED_MESSAGE_SENDER:format(format(g.C_ChatInfo.GetChatLineText(id)),target,id,confirm,target,id,confirm,target)
        return text,r,green,b,info,access,kind,event,args,format,...
    end
    u.ForEachChatFrame(function(frame) frame:TransformMessages(match,replace) end)
end
function u.ShowChatChannelContextMenu(frame,kind,target,name)
    g.MenuUtil.CreateContextMenu(frame,function(_,menu)
        menu:SetTag("MENU_CHAT_FRAME_CHANNEL")
        menu:CreateTitle(u.ResolveChannelName(name))
        local club,stream = u.GetCommunityAndStreamFromChannel(name)
        if club and stream and g.C_Club.IsEnabled() then
            menu:CreateButton(g.CHAT_CHANNEL_DROP_DOWN_OPEN_COMMUNITIES_FRAME,function()
                if not g.CommunitiesFrame or not g.CommunitiesFrame:IsShown() then g.ToggleCommunitiesFrame() end
                g.CommunitiesFrame:SelectStream(club,stream)
                g.CommunitiesFrame:SelectClub(club)
            end)
        end
        local btn = menu:CreateButton(g.MOVE_TO_NEW_WINDOW,function() u.PopOutChat(frame,kind,target) end)
        if not g.FCF_CanOpenNewWindow() then btn:SetEnabled(false) end
    end)
end
function u.PopOutChat(source,kind,target)
    local name = g[kind]
    if kind == "CHANNEL" then name = u.GetChannelShortcutName(target)
    elseif kind == "GUILD_DISCORD" and not era then name = g.CreateAtlasMarkup("UI-ChatIcon-Discord")..name end
    local frame = g.FCF_OpenNewWindow(name)
    g.FCF_CopyChatSettings(frame,source)
    frame:RemoveAllMessageGroups()
    frame:RemoveAllChannels()
    frame:ReceiveAllPrivateMessages()
    local function move(group)
        frame:AddMessageGroup(group)
        if kind ~= "CHANNEL" then source:RemoveMessageGroup(group) end
    end
    move(kind)
    for _,group in pairs(g.CHAT_CATEGORY_LIST[kind] or {}) do move(group) end
    local editKind = (kind == "PET_BATTLE_COMBAT_LOG" or kind == "PET_BATTLE_INFO") and "SAY" or kind
    frame.editBox:SetChatType(editKind)
    frame.editBox:SetStickyType(editKind)
    if kind == "CHANNEL" then
        frame.editBox:SetChannelTarget(target)
        frame:AddChannel(name)
        source:RemoveChannel(name)
    end
    local wanted = g.ChatHistory_GetAccessID(kind,target)
    for i=1,source:GetNumMessages() do
        local text,r,green,b,id,access,line = source:GetMessageInfo(i)
        if access == wanted then frame:AddMessage(text,r,green,b,id,access,line) end
    end
    source:RemoveMessagesByPredicate(function(_,_,_,_,_,access) return access == wanted end)
end
function u.FlashTabIfNotShown(frame,info,kind,group,target)
    if frame:IsShown() or (kind ~= "WHISPER" and kind ~= "BN_WHISPER") then return end
    local primary = frame == g.DEFAULT_CHAT_FRAME
    if ((primary and info.flashTabOnGeneral) or (not primary and info.flashTab))
        and not g.FCFManager_ShouldSuppressMessageFlash(frame,group,target) then g.FCF_StartAlertFlash(frame) end
end
if era then
    function u.GetNewcomerChatTarget() end -- Classic has no newcomer channel.
else
    local alerting,alpha = {},{}
    function u.SetTabAlerting(tab,on) alerting[tab] = on and true or nil end
    function u.IsTabAlerting(tab) return alerting[tab] == true end
    function u.SetTabAlphas(tab,over,normal) alpha[tab] = {over,normal} end
    function u.GetTabAlphas(tab)
        local pair = alpha[tab] or {}
        return pair[1],pair[2]
    end
    local function start(region,anim,method)
        if anim:IsPlaying() then return end
        region:SetAlpha(0)
        region:Show()
        anim[method](anim)
    end
    function u.StartFlash(region,anim) start(region,anim,"Play") end
    function u.StartSyncedFlash(region,anim) start(region,anim,"PlaySynced") end
    function u.StopFlash(region,anim,show)
        anim:Stop()
        region:SetAlpha(1)
        region:SetShown(show == true)
    end
    function u.DiscordNameColorize(name)
        local c = g.C_ChatInfo.GetColorForChatType("DISCORD_PLAYER_NAME") or {r=224,g=227,b=255}
        return g.WrapTextInColorCode(name,g.CreateColor(c.r,c.g,c.b,1):GenerateHexColor())
    end
    function u.GetNameForDiscordMessage(info)
        if info.type ~= g.Enum.DiscordDisplayNameType.GlobalName and info.lastOnlineName and info.lastOnlineGUID then
            return colorName(info.lastOnlineName,info.lastOnlineGUID)
        end
        return u.DiscordNameColorize(info.globalName)
    end
    function u.FormatDiscordMessage(info,message)
        if not (info and info.fromDiscord) then return message end
        if info.hasError then return g.RED_FONT_COLOR:WrapTextInColorCode(g.DISCORD_MESSAGE_FAILED_TO_SEND) end
        if info.hasForwardedMessage then return g.YELLOW_FONT_COLOR:WrapTextInColorCode(g.DISCORD_MESSAGE_FORWARD).." "..info.forwardedMessage end
        for _,key in ipairs({"Attachment","Poll","Embed","Sticker","Emoji"}) do
            if info["has"..key] then message = g.YELLOW_FONT_COLOR:WrapTextInColorCode(g["DISCORD_MESSAGE_"..key:upper()]).." "..message end
        end
        return message
    end
    function u.GetFirstChannelIDOfChannelMatchingRuleset(ruleset,exclude)
        for i=1,g.GetNumDisplayChannels() do
            local _,_,_,id,_,active = g.GetChannelDisplayInfo(i)
            if active and id and id>0 and id ~= exclude and g.C_ChatInfo.GetChannelRuleset(id) == ruleset then return id end
        end
        return nil
    end
    function u.HasNewcomerChannelEnabled(frame)
        for _,id in ipairs(frame.zoneChannelList) do
            if g.C_ChatInfo.GetChannelRulesetForChannelID(id) == g.Enum.ChatChannelRuleset.Mentor then return true end
        end
        return false
    end
    function u.GetNewcomerChatTarget(frame)
        if g.IsActivePlayerNewcomer() and u.HasNewcomerChannelEnabled(frame) then
            local id = u.GetFirstChannelIDOfChannelMatchingRuleset(g.Enum.ChatChannelRuleset.Mentor)
            if id then return "CHANNEL",id end
        end
    end
    function u.GetMentorChannelStatus(status,ruleset)
        local m = g.Enum.PlayerMentorshipStatus
        if status == m.Mentor and (g.C_PlayerMentorship.IsActivePlayerConsideredNewcomer()
                or (g.IsActivePlayerGuide() and ruleset == g.Enum.ChatChannelRuleset.Mentor)) then return m.Mentor end
        if status == m.Newcomer and g.IsActivePlayerGuide() then return m.Newcomer end
        return m.None
    end
    function u.ShowNewcomerGraduation(text)
        local c = g.C_ChatInfo
        local id = c.GetGeneralChannelLocalID()
        local cmd = id and u.GetSlashCommandForChannelOpenChat(id) or g.SLASH_JOIN1.." "..c.GetChannelShortcutForChannelID(c.GetGeneralChannelID())
        u.DisplaySystemMessageInPrimary(text:format(cmd))
    end
    function u.CheckShowNewcomerGraduation(fromEvent)
        local key = g.LE_FRAME_TUTORIAL_NEWCOMER_GRADUATION
        local reminder = g.LE_FRAME_TUTORIAL_NEWCOMER_GRADUATION_REMINDER
        local seen = g.GetCVarBitfield("closedInfoFrames",key)
        if fromEvent and not seen then
            u.ShowNewcomerGraduation(g.NPEV2_CHAT_NEWCOMER_GRADUATION)
            g.SetCVarBitfield("closedInfoFrames",key,true)
        elseif seen and not fromEvent and not g.GetCVarBitfield("closedInfoFrames",reminder) then
            u.ShowNewcomerGraduation(g.NPEV2_CHAT_NEWCOMER_GRADUATION_REMINDER)
            g.SetCVarBitfield("closedInfoFrames",reminder,true)
        end
    end
end

-- Shared state is intentional. A late UI source file can otherwise retain
-- another registry or an edit box that was created while loading XML.
local function install(t,key,path,fn)
    rawset(t,key,fn)
    installed[#installed+1] = path
    st.generated[path],st.installedFrom[path] = nil,"fake_chat.lua"
end
-- Blizzard_ChatFrameBase/{Classic,Mainline}/FloatingChatFrame.lua. Save, tint and update
-- can use source directly. Docking, dragging and reset need the live window state:
-- the source loader has its own dock, movement globals and incomplete tab templates.
do
    local function bind(name, fn, independent)
        if independent and st.installedFrom[name] == "blizzard-ui" then return end
        if type(rawget(g,name)) == "function" then install(g,name,name,fn) end
    end
    local function tab(frame) return g[frame:GetName().."Tab"] end
    -- FloatingChatFrame.xml gives each ChatTabTemplate a window ID and a single ButtonText.
    for i=1,10 do
        local t = g["ChatFrame"..i.."Tab"]
        if t then
            t:SetID(i)
        end
    end
    local function position(frame)
        if g.FCF_SetTabPosition ~= st.generated.FCF_SetTabPosition then
            g.FCF_SetTabPosition(frame,0)
        else
            local t = tab(frame)
            t:ClearAllPoints()
            t:SetPoint("BOTTOMLEFT",frame:GetName().."Background","TOPLEFT",2,0)
        end
    end
    bind("FCF_SavePositionAndDimensions",function(frame)
        local x,y = frame:GetLeft(),frame:GetBottom()
        local w,h = frame:GetWidth(),frame:GetHeight()
        local sw,sh = g.GetScreenWidth(),g.GetScreenHeight()
        local right,top = x+w/2 > sw/2,y+h/2 > sh/2
        local point = (top and "TOP" or "BOTTOM")..(right and "RIGHT" or "LEFT")
        g.SetChatWindowSavedPosition(frame:GetID(),point,(right and frame:GetRight()-sw or x)/sw,(top and frame:GetTop()-sh or y)/sh)
        g.SetChatWindowSavedDimensions(frame:GetID(),w,h)
    end,true)
    bind("FCF_StopDragging",function(frame)
        local dock = g.GENERAL_CHAT_DOCK
        frame:StopMovingOrSizing()
        tab(frame):UnlockHighlight()
        if g.FCFDock_HideInsertHighlight == st.generated.FCFDock_HideInsertHighlight then dock.insertHighlight:Hide()
        else g.FCFDock_HideInsertHighlight(dock) end
        if dock:IsMouseOver(10,-10,0,10) then
            local x,y = g.GetCursorPosition()
            local scale = g.UIParent:GetScale()
            g.FCF_DockFrame(frame,g.FCFDock_GetInsertIndex(dock,frame,x/scale,y/scale),true)
        else position(frame) end
        g.FCF_SavePositionAndDimensions(frame)
        g.MOVING_CHATFRAME = nil
    end)
    bind("FCFTab_UpdateColors",function(t,selected)
        local color = t.selectedColorTable or g.DEFAULT_TAB_SELECTED_COLOR_TABLE
        local text = t.selectedColorTable or g.NORMAL_FONT_COLOR
        t:GetFontString():SetTextColor(text.r,text.g,text.b)
        local function tint(texture) texture:SetVertexColor(color.r,color.g,color.b) end
        for _,side in ipairs({"Left","Middle","Right"}) do
            local active = t[era and side:lower().."SelectedTexture" or "Active"..side]
            if selected then active:Show() else active:Hide() end
            tint(active)
            tint(t[era and side:lower().."HighlightTexture" or "Highlight"..side])
        end
        tint(t.glow)
        if t.conversationIcon then
            if era or t.conversationIcon.iconDisplayInfo.allowColorOverride then tint(t.conversationIcon)
            else t.conversationIcon:SetVertexColor(1,1,1) end
        end
        local mini = g["ChatFrame"..t:GetID().."Minimized"]
        if mini then mini.selectedColorTable = t.selectedColorTable; g.FCFMin_UpdateColors(mini) end
    end,true)
    local general = g.GENERAL_CHAT_DOCK
    if not general.overflowButton.list then
        general.overflowButton.list = g.CreateFrame("Frame",nil,general.overflowButton)
        general.overflowButton.list:Hide()
    end
    -- FloatingChatFrame.xml: the overflow button is 16 by 16 and its OnLoad stores the width, which the stock tab sizing reads.
    -- Read no size here: that would lay the dock out during setup.
    general.overflowButton.width = general.overflowButton.width or 16
    -- Deprecated_ChatFrame.lua aliases this getter directly to the edit box mixin.
    bind("ChatEdit_GetChannelTarget",accessors.GetChannelTarget,true)
    bind("FCF_GetButtonSide",function(frame) return frame.buttonSide end,true)
    bind("FCF_GetCurrentChatFrameID",function() return g.CURRENT_CHAT_FRAME_ID end,true)
    bind("IsBuiltinChatWindow",function(frame)
        return frame == g.DEFAULT_CHAT_FRAME or g.IsCombatLog(frame) or g.IsVoiceTranscription(frame)
    end,true)
    local dedicated = {}
    local function token(kind,target)
        return kind:lower()..(target and ";;"..string.lower(target) or "")
    end
    bind("FCFManager_RegisterDedicatedFrame",function(frame,kind,target)
        local key = token(kind,target)
        local frames = dedicated[key] or {}
        dedicated[key] = frames
        for _,f in ipairs(frames) do if f == frame then return end end
        frames[#frames+1] = frame
    end,true)
    bind("FCFManager_UnregisterDedicatedFrame",function(frame,kind,target)
        local frames = dedicated[token(kind,target)]
        for i,f in ipairs(frames or {}) do
            if f == frame then table.remove(frames,i); break end
        end
    end,true)
    bind("FCFManager_GetNumDedicatedFrames",function(kind,target)
        return #(dedicated[token(kind,target)] or {})
    end,true)
    bind("FCF_RestoreChatsToFrame",function(target,source)
        for _,kind in pairs(source.messageTypeList) do target:AddMessageGroup(kind) end
        for _,name in pairs(source.channelList) do target:AddChannel(name) end
        for name,enabled in pairs(source.privateMessageList or {}) do
            if enabled then target:RemoveExcludePrivateMessageTarget(name) end
        end
    end,true)
    bind("FCF_PopInWindow",function(frame,fallback)
        frame = fallback or frame or g.FCF_GetCurrentChatFrame()
        if frame == g.DEFAULT_CHAT_FRAME then return end
        g.FCF_RestoreChatsToFrame(g.DEFAULT_CHAT_FRAME,frame)
        g.FCF_Close(frame)
    end)
    bind("FloatingChatFrame_UpdateBackgroundAnchors",function(frame)
        local width = frame.ScrollBar and (era and frame.ScrollBar:GetWidth() or 8) or 0
        local top = 3 + (frame.CombatLogQuickButtonFrame and frame.CombatLogQuickButtonFrame:GetHeight() or 0)
        local right = (era and 2 or 7) + width
        local bg = frame.Background
        bg:SetPoint("TOPLEFT",frame,"TOPLEFT",-2,top)
        bg:SetPoint("TOPRIGHT",frame,"TOPRIGHT",right,top)
        bg:SetPoint("BOTTOMLEFT",frame,"BOTTOMLEFT",-2,-6)
        bg:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",right,-6)
        if era then frame:SetClampRectInsets(-35,35+width,38,-50) end
    end,true)
    -- Census lists XML children by name even when the parent keys were absent.
    for i=1,10 do
        local name = "ChatFrame"..i
        local frame = g[name]
        frame.Background = rawget(frame,"Background") or g[name.."Background"]
        frame.buttonFrame = rawget(frame,"buttonFrame") or g[name.."ButtonFrame"]
        frame.ScrollBar = rawget(frame,"ScrollBar") or g[name.."ScrollBar"]
        frame.ResizeButton = rawget(frame,"ResizeButton") or g[name.."ResizeButton"]
        -- MinimalScrollBar (FloatingChatFrame.xml). The census frame has no track or thumb, so no button holds it.
        if not era and frame.ScrollBar and not frame.ScrollBar.IsThumbMouseDown then
            frame.ScrollBar.IsThumbMouseDown = function() return false end
        end
    end
    local function docked()
        if general.DOCKED_CHAT_FRAMES then return general.DOCKED_CHAT_FRAMES end
        local frames = {}
        for _,name in ipairs(g.CHAT_FRAMES) do
            local f = g[name]
            if f.isDocked or select(9,g.GetChatWindowInfo(f:GetID())) then frames[#frames+1] = f end
        end
        return frames
    end
    local sourceTabs = st.installedFrom.FCFDock_UpdateTabs == "blizzard-ui" and g.FCFDock_UpdateTabs
    bind("FCF_DockUpdate",function()
        -- Source UpdateTabs assumes a populated XML scroll child and dock array.
        if g.FCFDock_UpdateTabs == st.generated.FCFDock_UpdateTabs or
            (not general.DOCKED_CHAT_FRAMES and g.FCFDock_UpdateTabs == sourceTabs) then
            for _,f in ipairs(docked()) do
                local selected = f == g.FCFDock_GetSelectedWindow(general)
                f:SetShown(selected)
                tab(f):Show()
                g.FCFTab_UpdateColors(tab(f),selected)
                g.FCFTab_UpdateAlpha(f)
            end
            general.isDirty = false
        else
            g.FCFDock_UpdateTabs(general,true)
        end
    end)
    local function alerting(t)
        if era then return t.alerting end
        return g.ChatFrameUtil.IsTabAlerting(t)
    end
    bind("FCFTab_UpdateAlpha",function(frame)
        local t = tab(frame)
        local selected = not frame.isDocked or frame == g.FCFDock_GetSelectedWindow(general)
        local key = "CHAT_FRAME_TAB_"..(selected and "SELECTED" or alerting(t) and "ALERTING" or "NORMAL")
        local over,normal = g[key.."_MOUSEOVER_ALPHA"],g[key.."_NOMOUSE_ALPHA"]
        if era then t.mouseOverAlpha,t.noMouseAlpha = over,normal
        else g.ChatFrameUtil.SetTabAlphas(t,over,normal) end
        g.UIFrameFadeRemoveFrame(t)
        t:SetAlpha(frame.hasBeenFaded and over or normal)
    end)
    -- Mainline/FloatingChatFrame.xml: each tab glow, minimized glow and the overflow highlight has this group from the start.
    -- Blizzard's own alert code reads it without a check.
    function st.chatFlashAnim(glow)
        local anim = rawget(glow,"FlashAnim")
        if era or anim then return anim end
        anim = glow:CreateAnimationGroup()
        glow.FlashAnim,anim.syncKey = anim,"ChatAlertFlash"
        anim:SetLooping("REPEAT")
        for order=1,2 do
            local fade = anim:CreateAnimation("Alpha")
            fade:SetOrder(order)
            fade:SetDuration(1)
            fade:SetFromAlpha(order-1)
            fade:SetToAlpha(2-order)
        end
        function anim:PlaySynced(...)
            local sync = g.SyncedAnimGroupMixin
            if sync then return sync.PlaySynced(self,...) end
            self:Play()
        end
        return anim
    end
    local function flash(glow,on,show)
        if era then
            if on then g.UIFrameFlash(glow,1,1,-1,show,0,0,"chat")
            else g.UIFrameFlashStop(glow); if show then glow:Show() end end
        else
            local anim = st.chatFlashAnim(glow)
            if on then g.ChatFrameUtil.StartSyncedFlash(glow,anim)
            else g.ChatFrameUtil.StopFlash(glow,anim,show) end
        end
    end
    bind("FCFDockOverflowButton_UpdatePulseState",function(button)
        local dock = button:GetParent()
        local scroll,pulse = dock.scrollFrame,false
        for _,f in pairs(dock.DOCKED_CHAT_FRAMES or docked()) do
            local t = tab(f)
            if not f.isStaticDocked and alerting(t) then
                if not t:GetRight() or not scroll:GetRight() then return false end
                if t:GetRight() < scroll:GetLeft()+3 or t:GetLeft() > scroll:GetRight()-3 then
                    pulse = true
                    break
                end
            end
        end
        flash(button:GetHighlightTexture(),pulse,true)
        if pulse then button:LockHighlight() else button:UnlockHighlight() end
        if era then button.alerting = pulse end
        if button.list:IsShown() then g.FCFDockOverflowList_Update(button.list,dock) end
        return true
    end)
    local function setAlert(frame,on)
        if frame.minFrame then
            flash(frame.minFrame.glow,on,false)
            if era then frame.minFrame.alerting = on end
        end
        local t = tab(frame)
        flash(t.glow,on,false)
        if era then t.alerting = on else g.ChatFrameUtil.SetTabAlerting(t,on) end
        g.FCFTab_UpdateAlpha(frame)
        g.FCFDockOverflowButton_UpdatePulseState(general.overflowButton)
    end
    bind("FCF_StartAlertFlash",function(frame) setAlert(frame,true) end)
    bind("FCF_StopAlertFlash",function(frame) setAlert(frame,false) end)
    if not era then
        for i=1,10 do
            local t = g["ChatFrame"..i.."Tab"]
            if t and t.glow then st.chatFlashAnim(t.glow) end
        end
        st.chatFlashAnim(general.overflowButton:GetHighlightTexture())
    end
    bind("FCF_FadeInScrollbar",function(frame)
        local bar,button = frame.ScrollBar,frame.ScrollToBottomButton
        if bar and bar:IsShown() then
            g.UIFrameFadeIn(bar,g.CHAT_FRAME_FADE_TIME,bar:GetAlpha(),.6)
            if button then g.UIFrameFadeIn(button,.1,button:GetAlpha(),era and 1 or .65) end
        end
    end,true)
    bind("FCF_FadeInChatFrame",function(frame)
        local function fade(obj,alpha) g.UIFrameFadeIn(obj,g.CHAT_FRAME_FADE_TIME,obj:GetAlpha(),alpha) end
        frame.hasBeenFaded = true
        for _,suffix in pairs(g.CHAT_FRAME_TEXTURES) do
            local obj = g[frame:GetName()..suffix]
            if obj and obj:IsShown() then fade(obj,math.max(frame.oldAlpha or 0,g.DEFAULT_CHATFRAME_ALPHA)) end
        end
        if frame == g.FCFDock_GetSelectedWindow(general) then
            for _,other in pairs(docked()) do
                if other ~= frame then g.FCF_FadeInChatFrame(other) end
            end
            if general.overflowButton:IsShown() then fade(general.overflowButton,g.CHAT_FRAME_TAB_SELECTED_MOUSEOVER_ALPHA) end
        end
        local t = tab(frame)
        local over = era and t.mouseOverAlpha or (not era and g.ChatFrameUtil.GetTabAlphas(t))
        if not over then
            g.FCFTab_UpdateAlpha(frame)
            over = era and t.mouseOverAlpha or g.ChatFrameUtil.GetTabAlphas(t)
        end
        fade(t,over)
        if not frame.isDocked and frame.buttonFrame then fade(frame.buttonFrame,1) end
        g.FCF_FadeInScrollbar(frame)
    end)
    bind("FCF_Tab_SetupMenu",function(t)
        local gamepad = not era and g.InputUtil.IsGamepadUIEnabled()
        local menu = g.MenuUtil.CreateContextMenu(t,function(_,root)
            root:SetTag("MENU_FCF_TAB")
            local current = g.FCF_GetCurrentChatFrame()
            local frame = g.FCF_GetChatFrameByID(t:GetID())
            local temporary,glue = current.isTemporary,g.C_Glue.IsOnGlueScreen()
            local function noRestore()
                if not era then
                    if type(current.DontRestoreGamepadFocusOnMenuClose) == "function" then current:DontRestoreGamepadFocusOnMenuClose()
                    else current.restoreGamepadFocusOnMenuClose = false end
                end
            end
            if not glue then
                if not gamepad then
                    if g.EditModeManagerFrame and frame == g.DEFAULT_CHAT_FRAME then
                        g.EditModeManagerFrame:CreateEnterEditModeMenuButton(root,g.HUD_EDIT_MODE_MENU)
                    else
                        local primary = frame == general.primary
                        local toggle = primary and g.FCF_ToggleLockOnDockedFrame or g.FCF_ToggleLock
                        local label = not primary and frame.isDocked and g.UNDOCK_WINDOW or frame.isLocked and g.UNLOCK_WINDOW or g.LOCK_WINDOW
                        root:CreateButton(label,function() toggle() end)
                    end
                    root:CreateButton(frame.isUninteractable and g.MAKE_INTERACTABLE or g.MAKE_UNINTERACTABLE,
                        function() g.FCF_ToggleUninteractable() end)
                end
                if not temporary then
                    root:CreateButton(g.RENAME_CHAT_WINDOW,function() g.FCF_RenameChatWindow_Popup(); noRestore() end)
                end
                if current == g.DEFAULT_CHAT_FRAME then
                    local button = root:CreateButton(g.NEW_CHAT_WINDOW,function() g.FCF_NewChatWindow(); noRestore() end)
                    if not g.FCF_CanOpenNewWindow() then button:SetEnabled(false) end
                end
                if not g.IsBuiltinChatWindow(current) then
                    local whisper = temporary and (current.chatType == "WHISPER" or current.chatType == "BN_WHISPER")
                    local dock = current.isDocked and current.dock
                    root:CreateButton(whisper and g.CLOSE_CHAT_WHISPER_WINDOW or g.CLOSE_CHAT_WINDOW,function()
                        if not temporary or whisper then g.FCF_PopInWindow(frame) else g.FCF_Close(frame) end
                        local nextFrame = not era and dock and g.FCFDock_GetSelectedWindow(dock)
                        if nextFrame then nextFrame:SetGamepadFocus() end
                        noRestore()
                    end)
                end
            end
            root:CreateTitle(g.DISPLAY)
            local sizes = root:CreateButton(g.FONT_SIZE)
            local selected = math.floor(select(2,current:GetFont()) + .5)
            local function matches(size) return size == selected end
            local function choose(size) g.FCF_SetChatWindowFontSize(nil,frame,size) end
            for _,size in ipairs(g.CHAT_FONT_HEIGHTS) do
                sizes:CreateRadio(string.format(g.FONT_SIZE_TEMPLATE,size),matches,choose,size)
            end
            if not glue then
                local _,_,r,green,b,a = g.FCF_GetChatWindowInfo(g.FCF_GetCurrentChatFrameID())
                local info = {r=r,g=green,b=b,opacity=era and a and 1-a or a,hasOpacity=1,
                    swatchFunc=g.FCF_SetChatWindowBackGroundColor,opacityFunc=g.FCF_SetChatWindowOpacity,
                    cancelFunc=g.FCF_CancelWindowColorSettings}
                root:CreateColorSwatch(g.BACKGROUND,function()
                    g.ColorPickerFrame:SetupColorPickerAndShow(info)
                    noRestore()
                end,info)
                if not temporary and not g.Kiosk.IsEnabled() then
                    root:CreateTitle(g.FILTERS)
                    root:CreateButton(g.CHAT_CONFIGURATION,function() g.ShowUIPanel(g.ChatConfigFrame); noRestore() end)
                end
            end
        end)
        if not era then return menu end
    end)

    bind("FCFDock_SelectWindow",function(dock,frame)
        assert(frame)
        local old = dock.selected
        local focused = not era and old and old.HasGamepadFocus and old:HasGamepadFocus() == true
        dock.isDirty,dock.selected = true,frame
        dock.overflowButton.list:Hide()
        if dock == general then
            -- The harness stores dock membership in the character's saved slots.
            for _,name in ipairs(g.CHAT_FRAMES) do
                local f = g[name]
                if f == frame or f.isDocked or select(9,g.GetChatWindowInfo(f:GetID())) then
                    f:SetShown(f == frame)
                    tab(f):Show()
                    g.FCFTab_UpdateColors(tab(f),f == frame)
                end
            end
        end
        g.FCFDock_UpdateTabs(dock)
        if focused and frame.SetGamepadFocus then frame:SetGamepadFocus() end
    end)
    local function appearance(frame,r,green,b,alpha,skipSave)
        -- Apply to the measured chat textures even when the XML helper is missing.
        local name = frame:GetName()
        for _,suffix in pairs(g.CHAT_FRAME_TEXTURES) do
            local texture = g[name..suffix]
            if texture then
                if texture:GetObjectType() == "Texture" then texture:SetVertexColor(r,green,b) end
                texture:SetAlpha(alpha)
            end
        end
        frame.oldAlpha = alpha or g.DEFAULT_CHATFRAME_ALPHA
        if not skipSave then
            g.SetChatWindowColor(frame:GetID(),r,green,b)
            g.SetChatWindowAlpha(frame:GetID(),alpha)
        end
    end
    local function defaults(frame)
        local color = g.DEFAULT_CHATFRAME_COLOR
        appearance(frame,color.r,color.g,color.b,g.DEFAULT_CHATFRAME_ALPHA)
    end
    local function clear(frame)
        frame:RemoveAllMessageGroups()
        frame:RemoveAllChannels()
        frame:ReceiveAllPrivateMessages()
    end
    bind("FCF_ResetChatWindow",function(frame,name)
        g.FCF_SetChatWindowFontSize(nil,frame,g.CHAT_FRAME_DEFAULT_FONT_SIZE)
        g.FCF_SetWindowName(frame,name)
        defaults(frame)
        clear(frame)
        g.FCF_UnDockFrame(frame)
        frame.isInitialized = 0
    end)
    bind("FCF_ResetChatWindows",function()
        local main,combat,voice = g.ChatFrame1,g.ChatFrame2,g.ChatFrame3
        g.FCF_SetButtonSide(main,"left")
        main.buttonSide = "left"
        g.FCF_ResetChatWindow(main,g.GENERAL)
        g.SELECTED_CHAT_FRAME = main
        g.DEFAULT_CHAT_FRAME.chatframe = g.DEFAULT_CHAT_FRAME
        g.FCF_ResetChatWindow(combat,g.COMBAT_LOG)
        local showVoice = (g.GetCVarBool("speechToText") and g.C_VoiceChat.IsTranscribing()) or g.C_VoiceChat.IsSpeakForMeActive()
        if showVoice then g.FCF_ResetChatWindow(voice,g.VOICE) end
        for _,name in ipairs(g.CHAT_FRAMES) do
            local frame = g[name]
            if frame ~= main then
                frame.isInitialized = 0
                position(frame)
                g.FCF_Close(frame)
                g.FCF_UnDockFrame(frame)
                g.FCF_SetWindowName(frame,"")
                clear(frame)
                g.FCF_SetChatWindowFontSize(nil,frame,g.CHAT_FRAME_DEFAULT_FONT_SIZE)
                defaults(frame)
            end
        end
        main.init = 0
        g.FCF_DockFrame(main,1,true)
        g.FCF_DockFrame(combat,2)
        if showVoice then g.FCF_DockFrame(voice,3) end
        g.ResetChatWindows(g.CHAT_FRAME_DEFAULT_FONT_SIZE)
        g.FCFDock_SelectWindow(g.GENERAL_CHAT_DOCK,main)
    end)
    bind("FloatingChatFrame_Update",function(id,onUpdateEvent)
        local frame = g.FCF_GetChatFrameByID(id)
        local t = tab(frame)
        local name,_,r,green,b,a,shown,locked,docked,mute = g.FCF_GetChatWindowInfo(id)
        g.FCF_SetWindowName(frame,name,true)
        if onUpdateEvent then
            appearance(frame,r,green,b,a,true)
            if era or frame ~= g.DEFAULT_CHAT_FRAME then g.FCF_SetLocked(frame,locked) end
            frame.isUninteractable = mute
            g.SetChatWindowUninteractable(id,mute)
            if not frame.overrideHyperlinksEnabled then frame:SetHyperlinksEnabled(not mute) end
        end
        if not era and id == 2 and g.C_Glue.IsOnGlueScreen() then shown,docked = false,false end
        if shown then
            if not frame.minimized then frame:Show() end
            position(frame)
        elseif not frame.isDocked then frame:Hide(); t:Hide() end
        if docked then
            g.FCF_DockFrame(frame,docked,id == 1)
        elseif shown then
            g.FCF_UnDockFrame(frame)
            if not frame.minimized then t:Show() end
        elseif not frame.isTemporary and frame ~= g.DEFAULT_CHAT_FRAME and not g.IsCombatLog(frame) and not g.IsVoiceTranscription(frame) then
            g.FCF_Close(frame)
        end
        if not frame.isTemporary and frame ~= g.DEFAULT_CHAT_FRAME and not frame.isDocked then
            local w,h = g.GetChatWindowSavedDimensions(id)
            if w and h then frame:SetSize(w,h) end
            local point,x,y = g.GetChatWindowSavedPosition(id)
            if point then
                frame:ClearAllPoints()
                frame:SetPoint(point,x*g.GetScreenWidth(),y*g.GetScreenHeight())
            end
            frame:SetUserPlaced(not not point)
        end
        local left,right = frame:GetLeft() or 0,g.GetScreenWidth()-(frame:GetRight() or 0)
        frame.buttonSide = ((left > 0 and left <= right) or right < 0) and "left" or "right"
    end,true)
end

-- SharedXML/AccountUtil.lua. Resolve the account against the same social
-- fixture that supplies the character whisper target.
local account = {}
function account.BNet_GetTruncatedBattleTag(tag) return tag and tag:match("^[^#]*") or "" end
function account.BNet_GetBNetAccountName(info)
    if info then
        if info.accountName == "" then return g.BNet_GetTruncatedBattleTag(info.battleTag) end
        return info.accountName
    end
end
function account.BNet_GetBNetIDAccount(name) return g.C_AutoComplete.GetAutoCompletePresenceID(name) end
if not era then
    local function status()
        if not g.C_Glue.IsOnGlueScreen() then return g.C_PlayerMentorship.GetMentorshipStatus(g.PlayerLocation:CreateFromUnit("player")) end
    end
    function account.IsActivePlayerGuide() return status() == g.Enum.PlayerMentorshipStatus.Mentor end
    function account.IsActivePlayerNewcomer() return status() == g.Enum.PlayerMentorshipStatus.Newcomer end
end
for name,fn in pairs(account) do
    if st.generated[name] then install(g,name,name,fn) end
end
-- Blizzard_ObjectAPI/{Classic,Mainline}/PlayerLocation.lua. The same location
-- object is used for chat, mentorship, voice, invitations and score entries.
local locations = {
    Unit={"unit"}, GUID={"guid"}, ChatLineID={"chatLineID"}, BattlefieldScoreIndex={"battlefieldScoreIndex"},
    VoiceID={"voiceMemberID","voiceChannelID"}, BattleNetID={"battleNetID"},
    CommunityData={"communityClubID","communityStreamID","communityEpoch","communityPosition"},
    CommunityInvitation={"communityClubID","communityClubInviterGUID"},
}
if era then locations.WhoIndex = {"whoIndex"} end
local loc, factory = {}, {}
function loc:Clear()
    for kind,fields in pairs(locations) do
        -- Classic Clear does not include whoIndex.
        if kind ~= "WhoIndex" then for _,key in ipairs(fields) do self[key] = nil end end
    end
end
function loc:ClearAndSetField(field,value) self:Clear(); self[field] = value end
for kind, fields in pairs(locations) do
    local suffix = kind == "CommunityData" and "CommunityChatData" or kind
    factory["CreateFrom"..suffix] = function(_,...)
        local p = g.CreateFromMixins(g.PlayerLocationMixin)
        p["Set"..kind](p,...)
        return p
    end
    loc["Set"..kind] = function(self,...)
        self:Clear()
        for i,key in ipairs(fields) do self[key] = select(i,...) end
    end
    loc["Is"..kind] = function(self)
        for _,key in ipairs(fields) do if self[key] == nil then return false end end
        return true
    end
    if #fields == 1 then loc["Get"..kind] = function(self) return self[fields[1]] end end
end
function loc:GetGUID() return self.guid or self.communityClubInviterGUID end
function loc:GetVoiceID() return self.voiceMemberID,self.voiceChannelID end
function loc:IsBattleNetGUID() return self.guid and g.C_AccountInfo.IsGUIDBattleNetAccountType(self.guid) end
function loc:IsValid()
    if not era and self:IsGUID() then return g.C_PlayerInfo.GUIDIsPlayer(self.guid) or self:IsBattleNetGUID() end
    if self:IsCommunityData() then
        return g.C_Club.CanResolvePlayerLocationFromClubMessageData(self.communityClubID,self.communityStreamID,self.communityEpoch,self.communityPosition)
    end
    if not era and self:IsUnit() then return g.UnitIsHumanPlayer(self.unit) end
    return true
end
for name,methods in pairs({PlayerLocation=factory, PlayerLocationMixin=loc}) do
    for key,fn in pairs(methods) do
        local path = name.."."..key
        if st.generated[path] and g[name][key] == st.generated[path] then install(g[name],key,path,fn) end
    end
end
-- Keep source helpers that do not depend on a separate registry, XML objects
-- or the loader's private copy of mutable chat globals.
local independent = {
    TimeBreakDown=true, GetMobileEmbeddedTexture=true, GetChatCategory=true, GetChannelColor=true,
    CanChatGroupPerformExpressionExpansion=true, GetCommunitiesChannelName=true, GetCommunityAndStreamFromChannel=true,
    GetSlashCommandForChannelOpenChat=true, GetOutMessageFormatKey=true, GetNewcomerChatTarget=era,
    GetChannelShortcutName=true, TruncateToMaxLength=true, ShouldColorChatByClass=true, GetFullChannelInfo=true,
    DisplayGMOTD=true, DisplayTimePlayed=true, DisplayLevelUp=true,
    DisplaySystemMessage=true, DisplayGameTime=true, DisplayHelpTextSimple=true,
}
for method,fn in pairs(u) do
    local path = "ChatFrameUtil."..method
    if independent[method] and st.installedFrom[path] == "blizzard-ui" then
        u[method] = g.ChatFrameUtil[method]
    elseif type(g.ChatFrameUtil[method]) == "function" then
        install(g.ChatFrameUtil,method,path,fn)
    end
end
for _,prefix in ipairs({"ChatEdit_", "ChatFrame_", "Chat_"}) do
    for method,fn in pairs(u) do
        local name = prefix..method
        if type(rawget(g,name)) == "function" and rawget(g,name) ~= fn then install(g,name,name,fn) end
    end
end
u = g.ChatFrameUtil
for name,fn in pairs({GetChatTimestampFormat=u.GetTimestampFormat, SubstituteChatMessageBeforeSend=u.SubstituteChatMessageBeforeSend}) do
    if type(rawget(g,name)) == "function" then install(g,name,name,fn) end
end
for _,name in ipairs({"ChatFrameEditBoxBaseMixin","ChatFrameEditBoxMixin"}) do
    for method,fn in pairs(accessors) do
        local path = name.."."..method
        if g[name] and st.generated[path] then install(g[name],method,path,fn) end
    end
end

-- Blizzard_AutoComplete/AutoComplete.lua. The result list gets Tab and
-- Escape before the chat box. Only the currently attached box can consume them.
local autocomplete = {}
local function attached(box)
    return g.AutoCompleteBox:IsShown() and g.AutoCompleteBox.parent == box
end
function autocomplete.AutoComplete_IncrementSelection(box,up)
    if not attached(box) then return false end
    local list = g.AutoCompleteBox
    local n = list.numResults
    if not n or n <= 0 then return false end
    local current = g.AutoComplete_GetSelectedIndex(list)
    g.AutoComplete_SetSelectedIndex(list, (current-1+(up and -1 or 1))%n+1)
    return true
end
function autocomplete.AutoCompleteEditBox_OnTabPressed(box)
    return g.AutoComplete_IncrementSelection(box,g.IsShiftKeyDown())
end
function autocomplete.AutoCompleteEditBox_OnEscapePressed(box)
    if not attached(box) then return false end
    g.AutoComplete_HideIfAttachedTo(box)
    return true
end
function autocomplete.AutoCompleteEditBox_OnEditFocusLost(box)
    box:HighlightText(0,0)
    g.AutoComplete_HideIfAttachedTo(box)
end
for name,fn in pairs(autocomplete) do
    if st.generated[name] and g[name] == st.generated[name] then install(g,name,name,fn) end
end

-- Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua and Classic, Mainline/ChatFrameEditBoxOverrides.lua.
-- The loader has private slash hashes and whisper targets. Resolve these against
-- the same registries as the addon and keep all sends in the harness.
local base, edit = {}, {}
local function extension() end
base.AddHistory,base.UpdateHeader,base.OnPreSendText = extension,extension,extension
function base:ResetChatTypeToSticky() self:SetChatType(self:GetStickyType()) end
function base:ClearChat()
    self:ResetChatTypeToSticky()
    self:SetText("")
    self:Hide()
end
local function whisperTarget(target)
    local friend = not era and u.GetCharacterWhisperTargetIfTitleFriend(target)
    if friend then return friend,"WHISPER" end
    return target,g.BNet_GetBNetIDAccount(target) and "BN_WHISPER" or "WHISPER"
end
function base:ExtractTellTarget(msg,kind)
    local filter = kind == "WHISPER" and g.AUTOCOMPLETE_LIST.WHISPER_EXTRACT or g.AUTOCOMPLETE_LIST.SMART_WHISPER_EXTRACT
    local pattern = not era and g.RegionalUniqueNamesEnabled() and "[%s-](%S+)%s" or "%s"
    local target = msg:match("^%s*(.*)")
    local function matches()
        return #g.C_AutoComplete.GetAutoCompleteResults(target,1,0,true,filter.include,filter.exclude) > 0
    end
    if not target:find(pattern) or target:sub(1,1) == "|" or matches() then return false end
    while target:find(pattern) do
        target = target:match("(.+)%s+[^%s]*")
        if not target then return false end
        if matches() then break end
    end
    local text = msg:sub(#target+2)
    if kind ~= "WHISPER" then target,kind = whisperTarget(target) end
    return true,target,kind,text
end
local function change(box,kind,text)
    box:SetChatType(kind)
    box:SetText(text)
    box:UpdateHeader()
end
function base:ExtractChannel(msg)
    local name = msg:match("%S+")
    if not name then return end
    local id = g.GetChannelName(name)
    if id <= 0 then return end
    self:SetChannelTarget(id)
    change(self,"CHANNEL",msg:sub(#name+2))
end
function base:ProcessChatType(msg,kind,send)
    local filter = g.AUTOCOMPLETE_LIST[kind]
    if filter then
        g.AutoCompleteEditBox_SetAutoCompleteSource(self,g.C_AutoComplete.GetAutoCompleteResults,filter.include,filter.exclude)
    else g.AutoCompleteEditBox_SetAutoCompleteSource(self,nil) end
    local info = g.ChatTypeInfo[kind]
    if not info or info.ignoreChatTypeProcessing then return false end
    if kind == "WHISPER" or kind == "SMART_WHISPER" then
        local found,target,resolved,text = self:ExtractTellTarget(msg,kind)
        if found then
            self:SetTellTarget(target)
            change(self,resolved,text)
        elseif send == 1 then self:ClearChat() end
    elseif kind == "REPLY" then
        local target,resolved = u.GetLastTellTarget()
        if target then
            self:SetTellTarget(target)
            change(self,resolved,msg)
        elseif send == 1 then self:ClearChat() end
    elseif kind == "CHANNEL" then self:ExtractChannel(msg)
    elseif not era and kind == "GUILD_DISCORD" and not g.C_Discord.IsUserOAuthed() then self:ClearChat()
    else change(self,kind,msg) end
    return true
end
function base:HandleChatType(msg,command,send)
    local channel = command:match("/(%d+)$")
    if channel then
        local index = tonumber(channel)
        if index > 0 and index <= g.Constants.ChatFrameConstants.MaxChatChannels then
            local id = g.GetChannelName(channel)
            if id > 0 then
                self:SetChannelTarget(id)
                change(self,"CHANNEL",msg)
                return true
            end
        end
    else
        u.ImportAllListsToHash()
        local kind = g.hash_ChatTypeInfoList[command]
        if kind then return self:ProcessChatType(msg,kind,send) end
    end
    g.AutoCompleteEditBox_SetAutoCompleteSource(self,nil)
    return false
end
function base:ParseText(send,parseIfNoSpaces)
    local text = self:GetText()
    if text:sub(1,1) ~= "/" or (send ~= 1 and not parseIfNoSpaces and not text:find("%s")) then return end
    local command = (text:match("^/%S+") or ""):upper()
    local msg = text:sub(#command+2):gsub("^%s+","")
    u.ImportAllListsToHash()
    if self:HandleChatType(msg,command,send) or send == 0 then return end
    -- Command execution belongs to the runner. Never evaluate pasted Lua, run
    -- macros, or invoke arbitrary slash handlers from an edit-box draft.
    local emote = g.hash_EmoteTokenList[command]
    if g.hash_SlashCmdList[command] or (emote and not g.C_ChatInfo.PerformEmote(emote,msg)) then
        self:AddHistoryLine(text)
    elseif self.chatFrame then u.DisplayHelpTextSimple(self.chatFrame) end
    self:ClearChat()
end
function base:SendText(history)
    self:ParseText(1)
    self:OnPreSendText()
    local kind,text = self:GetChatType(),self:GetText()
    if not text:find("%S") then return end
    text = u.SubstituteChatMessageBeforeSend(text)
    if kind == "BN_WHISPER" then
        local target = self:GetTellTarget()
        local id = g.BNet_GetBNetIDAccount(target)
        if id then
            u.SetLastToldTarget(target,kind)
            g.C_BattleNet.SendWhisper(id,text)
        else u.DisplaySystemMessageInPrimary(g.BN_UNABLE_TO_RESOLVE_NAME:format(target)) end
    elseif kind == "WHISPER" then
        local target = self:GetTellTarget()
        u.SetLastToldTarget(target,kind)
        g.C_ChatInfo.SendChatMessage(text,kind,self.languageID,target)
    elseif kind == "CHANNEL" then g.C_ChatInfo.SendChatMessage(text,kind,self.languageID,self:GetChannelTarget())
    else g.C_ChatInfo.SendChatMessage(text,kind,self.languageID) end
    if history then self:AddHistory() end
end
for key,fn in pairs(base) do edit[key] = fn end
local function completeTarget(box,_,info,name)
    if g.hash_ChatTypeInfoList[box.command:upper()] ~= "SMART_WHISPER" then return false end
    local bn = info.bnetID and info.bnetID ~= 0
    local friend = bn and not era and g.C_BattleNet.GetDefaultTitleWhisperTarget(info.bnetID)
    box:SetTellTarget(friend or (bn and info.name or name))
    change(box,bn and not friend and "BN_WHISPER" or "WHISPER","")
    return true
end
local function setupCompletion(box)
    box.addSpaceToAutoComplete,box.addHighlightedText = true,true
    g.AutoCompleteEditBox_SetCustomAutoCompleteFunction(box,completeTarget)
end
function edit:OnLoad()
    self:SetFrameLevel(self.chatFrame:GetFrameLevel()+1)
    self:SetChatType("SAY")
    self:SetStickyType("SAY")
    self.chatLanguage = g.GetDefaultLanguage()
    self:RegisterEvent("UPDATE_CHAT_COLOR")
    setupCompletion(self)
    self:SetParent(g.UIParent)
end
function edit:OnEvent(event)
    if event == "UPDATE_CHAT_COLOR" and self:IsShown() then self:UpdateHeader() end
end
function edit:OnUpdate()
    if self.setText ~= 1 then return end
    self:SetText(self.text)
    self.setText = 0
    self:ParseText(0,true)
    if self.desiredCursorPosition then
        self:SetCursorPosition(self.desiredCursorPosition)
        self.desiredCursorPosition = nil
    end
end
function edit:OnShow()
    g.EventRegistry:TriggerEvent("ChatFrame.OnEditBoxShow",self)
    self:ResetChatType()
end
function edit:OnHide()
    g.EventRegistry:TriggerEvent("ChatFrame.OnEditBoxHide",self)
    if g.ACTIVE_CHAT_EDIT_BOX == self then u.DeactivateChat(self) end
    if g.LAST_ACTIVE_CHAT_EDIT_BOX == self and (self.disableActivate or self:IsShown()) then
        u.SetLastActiveWindow(selectedBox())
    end
end
function edit:OnEditFocusGained()
    g.EventRegistry:TriggerEvent("ChatFrame.OnEditBoxFocusGained",self)
    u.ActivateChat(self)
    if not era and self.chatFrame.SetGamepadFocus then self.chatFrame:SetGamepadFocus() end
end
function edit:ShouldDeactivateChatOnEditFocusLost()
    return era or (self:GetText() == "" and not (self.chatFrame.IsGamepadMenuOpen and self.chatFrame:IsGamepadMenuOpen() == true))
end
function edit:OnEditFocusLost()
    g.EventRegistry:TriggerEvent("ChatFrame.OnEditBoxFocusLost",self)
    g.AutoCompleteEditBox_OnEditFocusLost(self)
    if self:ShouldDeactivateChatOnEditFocusLost() then u.DeactivateChat(self) end
    if not era and self.chatFrame.ClearGamepadFocus then self.chatFrame:ClearGamepadFocus() end
end
function edit:OnPreSendText() g.EventRegistry:TriggerEvent("ChatFrame.OnEditBoxPreSendText",self) end
local function sendMessage(box)
    box:SendText(1)
    if g.IsVoiceTranscription(g.SELECTED_CHAT_FRAME) then
        box:SetChatType("VOICE_TEXT")
        box:SetStickyType("VOICE_TEXT")
    else
        local frame = box:GetParent()
        local kind = box:GetChatType()
        if frame.isTemporary and frame.chatType ~= "PET_BATTLE_COMBAT_LOG" then
            box:SetStickyType(frame.chatType)
            if frame.chatType == "WHISPER" or frame.chatType == "BN_WHISPER" then box:SetTellTarget(frame.chatTarget) end
        elseif g.ChatTypeInfo[kind].sticky == 1 then box:SetStickyType(kind) end
    end
    box:ClearChat()
end
if not era then edit.SendMessage = sendMessage end
function edit:OnEnterPressed()
    if g.AutoCompleteEditBox_OnEnterPressed(self) then return end
    if era then sendMessage(self) else self:SendMessage() end
end
function edit:OnEscapePressed()
    if g.AutoCompleteEditBox_OnEscapePressed(self) then return end
    if not era and g.InputUtil.IsGamepadUIEnabled() and self:GetText() == "" then self:ClearFocus()
    else self:ClearChat() end
end
function edit:OnSpacePressed() self:ParseText(0) end
function edit:OnTabPressed()
    if not g.AutoCompleteEditBox_OnTabPressed(self) and not g.securecall("ChatEdit_CustomTabPressed",self) then self:SecureTabPressed() end
end
local function resetCompletion(box)
    box.lastTabComplete,box.tabCompleteText,box.tabCompleteTableIndex = nil,nil,1
end
function edit:OnTextChanged(userInput)
    self:ParseText(0)
    if not self.ignoreTextChange then resetCompletion(self) end
    self.ignoreTextChange = nil
    local command,target = self:GetText():match("^(/%S+)%s+(.+)")
    if not target or target:sub(1,1) == "|" or self.disallowAutoComplete then
        g.AutoComplete_HideIfAttachedTo(self)
    elseif userInput then
        self.autoCompleteXOffset = 35
        g.AutoComplete_Update(self,target,self:GetUTF8CursorPosition()-g.strlenutf8(command)-1)
    end
end
function edit:OnChar()
    local text = self:GetText()
    local command,spaces,target = text:match("^(/%S+)(%s+)(.+)$")
    self.command = command
    if not command or not self.autoCompleteSource or not self.autoCompleteParams then return end
    local position = self:GetUTF8CursorPosition()
    local first = self.autoCompleteSource(target,1,position,false,unpack(self.autoCompleteParams))[1]
    if not first or not first.name then return end
    local name = g.Ambiguate(first.name,"all") or first.name
    g.AutoComplete_Update(self,target,position-g.strlenutf8(command)-#spaces)
    if name:sub(1,1) ~= "|" then
        local replacement = command..spaces..name
        self:SetText(replacement)
        self:HighlightText(#text,#replacement)
    end
end
function edit:OnTextSet() self:ParseText(0) end
function edit:OnInputLanguageChanged()
    local button = g[self:GetName().."Language"]
    if button then button:SetText(g["INPUT_"..self:GetInputLanguage()]) end
end
function edit:ClearChat()
    self:ResetChatTypeToSticky()
    if not self.isGM and not g.IsVoiceTranscription(self.chatFrame) and g.GetCVar("chatStyle") ~= "im" then
        self:SetText("")
        self:Hide()
    elseif not era and g.InputUtil.IsGamepadUIEnabled() then self:SetText("")
    else u.DeactivateChat(self) end
end
function edit:Deactivate()
    self:SetFrameStrata("LOW")
    if self.disableActivate or (classic(self) and not self.isGM) then self:Hide()
    else
        self:SetText("")
        self.header:Hide()
        if not self.isGM then self:SetAlpha(.35) end
        self:UpdateNewcomerEditBoxHint()
        self:ClearFocus()
        self:SetFocusRegionsShown(false)
        self:ResetChatTypeToSticky()
        self:ResetChatType()
    end
    local language = g[self:GetName().."Language"]
    if language then language:Hide() end
end
function edit:ResetChatType()
    local kind,home = self:GetChatType(),g.LE_PARTY_CATEGORY_HOME
    if (kind == "PARTY" and not g.IsInGroup(home)) or (kind == "RAID" and not g.IsInRaid(home))
        or ((kind == "GUILD" or kind == "OFFICER") and not g.IsInGuild())
        or (kind == "INSTANCE_CHAT" and not g.IsInGroup(g.LE_PARTY_CATEGORY_INSTANCE)) then self:SetChatType("SAY") end
    if g.C_Glue.IsOnGlueScreen() and g.C_GameRules.GetActiveGameMode() == g.Enum.GameMode.Plunderstorm and g.IsInGroup(home) then
        self:SetChatType("PARTY")
    end
    resetCompletion(self)
    self:UpdateHeader()
    self:OnInputLanguageChanged()
end
function edit:UpdateHeader()
    g.ChatFrameEditBoxBaseMixin.UpdateHeader(self)
    local kind,target = self:GetChatType(),self:GetTellTarget()
    if not kind or not target and (kind == "WHISPER" or kind == "BN_WHISPER" or kind == "SMART_WHISPER") then return end
    local info = g.ChatTypeInfo[kind]
    if kind == "VOICE_TEXT" and g.VoiceTranscription_GetChatTypeAndInfo then kind,info = g.VoiceTranscription_GetChatTypeAndInfo() end
    local name = self:GetName()
    local header,suffix = name and g[name.."Header"],name and g[name.."HeaderSuffix"]
    if not header or not info then return end
    header:SetWidth(0)
    local home,instance = g.LE_PARTY_CATEGORY_HOME,g.LE_PARTY_CATEGORY_INSTANCE
    if kind == "SMART_WHISPER" then
        local player,resolved = whisperTarget(target)
        self:SetTellTarget(player)
        self:SetChatType(resolved)
        return self:UpdateHeader()
    elseif kind == "WHISPER" or kind == "BN_WHISPER" then
        header:SetFormattedText(g["CHAT_"..kind.."_SEND"],target)
    elseif kind == "EMOTE" then header:SetFormattedText(g.CHAT_EMOTE_SEND,g.UnitName("player"))
    elseif kind == "CHANNEL" then
        local id,channel,instanceID,community = g.GetChannelName(self:GetChannelTarget())
        if channel then
            if community then channel = u.ResolveChannelName(channel)
            elseif instanceID > 0 then channel = channel.." "..instanceID end
            info = g.ChatTypeInfo["CHANNEL"..id]
            self:SetChannelTarget(id)
            header:SetFormattedText(g.CHAT_CHANNEL_SEND,id,channel)
        end
    elseif (kind == "PARTY" and not g.IsInGroup(home) and g.IsInGroup(instance))
        or (kind == "RAID" and not g.IsInRaid(home) and g.IsInRaid(instance)) then
        self:SetChatType("INSTANCE_CHAT")
        return self:UpdateHeader()
    elseif kind == "INSTANCE_CHAT" and g.IsInGroup(home) and not g.IsInGroup(instance) then
        self:SetChatType(g.IsInRaid(home) and "RAID" or "PARTY")
        return self:UpdateHeader()
    elseif kind == "COMMUNITIES_CHANNEL" and info.channelName then
        header:SetFormattedText(g.CHAT_CHANNEL_SEND_NO_ID,info.channelName)
    else header:SetText(g["CHAT_"..kind.."_SEND"]) end
    local width = (header:GetRight() or 0)-(header:GetLeft() or 0)
    local limit = ((self:GetRight() or 0)-(self:GetLeft() or 0))/2
    if width > limit then header:SetWidth(limit) end
    suffix:SetShown(width > limit)
    header:SetTextColor(info.r,info.g,info.b)
    suffix:SetTextColor(info.r,info.g,info.b)
    self:SetTextInsets(15+header:GetWidth()+(suffix:IsShown() and suffix:GetWidth() or 0)+self:UpdateLanguageHeader(),13,0,0)
    self:SetTextColor(info.r,info.g,info.b)
    self:SetFocusRegionVertexColors(info)
end
function edit:UpdateLanguageHeader()
    -- Mainline's override compares the global type function with SAY/YELL,
    -- so the language tag stays hidden even when the language changes.
    if not era then self.languageHeader:Hide() end
    return 0
end
if era then
    edit.SetFocusRegionVertexColors,edit.SetFocusRegionsShown = extension,extension
else
    function edit:SetFocusRegionVertexColors(color)
        self.focusLeft:SetVertexColor(color.r,color.g,color.b)
        self.focusMid:SetVertexColor(color.r,color.g,color.b)
        self.focusRight:SetVertexColor(color.r,color.g,color.b)
    end
    function edit:SetFocusRegionsShown(shown)
        self.focusLeft:SetShown(shown)
        self.focusMid:SetShown(shown)
        self.focusRight:SetShown(shown)
    end
end
function edit:AddHistory()
    local kind = self:GetChatType()
    local line = g["SLASH_"..kind.."1"] or ""
    if kind == "WHISPER" then line = line.." "..self:GetTellTarget()
    elseif kind == "CHANNEL" then line = "/"..self:GetChannelTarget() end
    if self:GetText() ~= "" then line = line.." "..self:GetText() end
    if line ~= "" then self:AddHistoryLine(line) end
end
function edit:SecureTabPressed()
    local kind = self:GetChatType()
    if kind == "WHISPER" or kind == "BN_WHISPER" then
        local target,resolved = u.GetNextTellTarget(self:GetTellTarget(),kind)
        if target and target ~= "" then
            self:SetChatType(resolved)
            self:SetTellTarget(target)
            self:UpdateHeader()
        end
        return
    end
    self.tabCompleteText = self.tabCompleteText or self:GetText()
    if self.tabCompleteText:sub(1,1) ~= "/" then return end
    u.ImportAllListsToHash()
    local command = (self.tabCompleteText:match("^/%S+") or ""):upper()
    local lists = {g.hash_ChatTypeInfoList,g.hash_EmoteTokenList}
    local index,key = self.tabCompleteTableIndex or 1,self.lastTabComplete
    while index <= #lists do
        local list = lists[index]
        if key and not list[key] then key = nil end
        repeat key = next(list,key) until not key or key:find(command,1,true)
        if key then break end
        index = index+1
    end
    self.lastTabComplete = key
    if key then
        self.tabCompleteTableIndex,self.ignoreTextChange = index,1
        self:SetText(key:lower())
    else
        self.tabCompleteTableIndex = 1
        self:SetText(self.tabCompleteText)
    end
end
function edit:SetGameLanguage(language,id)
    self.language,self.languageID = language,id
    self:UpdateHeader()
end
function edit:HasStickyFocus() return u.HasStickyFocus() end

-- Keep independent source helpers. Parsing and tab completion need the live
-- registries, and the source loader cannot isolate the slash execution path.
local independentEdit = {ResetChatTypeToSticky=true,OnEvent=true,OnUpdate=true,OnSpacePressed=true,
    OnInputLanguageChanged=true,SetGameLanguage=true,AddHistory=true,UpdateLanguageHeader=true,
    SetFocusRegionVertexColors=true,SetFocusRegionsShown=true,ExtractChannel=true}
local function bindEdit(t,key,path,fn)
    if fn == extension then
        st.clientHooks = st.clientHooks or {}
        st.clientHooks[path] = true
    end
    if st.installedFrom[path] == "blizzard-ui" and (fn == extension or independentEdit[key]) then return end
    if type(t[key]) == "function" then install(t,key,path,fn) end
end
bindEdit(g,"ChatEdit_CustomTabPressed","ChatEdit_CustomTabPressed",extension)
for name,methods in pairs({ChatFrameEditBoxBaseMixin=base,ChatFrameEditBoxMixin=edit}) do
    for key,fn in pairs(methods) do bindEdit(g[name],key,name.."."..key,fn) end
end
-- XML supplies the named header and the focus textures. The harness creates
-- stock windows before these mixins exist, so bind the finalized methods here.
u.ForEachChatFrame(function(frame)
    local box = frame and frame.editBox
    if not box then return end
    for key in pairs(edit) do box[key] = g.ChatFrameEditBoxMixin[key] end
    local name = box:GetName()
    box.header = g[name.."Header"] or box.header
    if not era then
        box.languageHeader = box.languageHeader or box:CreateFontString(nil,"ARTWORK","ChatFontNormal")
        for _,side in ipairs({"Left","Mid","Right"}) do
            local texture = g[name.."Focus"..side] or box:CreateTexture()
            box["focus"..side] = texture
            texture:Hide()
        end
    end
    box:SetHistoryLines(32)
    setupCompletion(box)
    resetCompletion(box)
    box:HookScript("OnHide",box.OnHide)
end)
