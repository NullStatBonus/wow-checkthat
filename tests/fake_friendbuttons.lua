-- Blizzard_ChatFrameBase ChannelFrameButtonMixin and Blizzard_Channels ChannelFrame.
local st,installed,era=...
local function bind(name,methods,live)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path]
            or live and live[key] and st.installedFrom[path]=="blizzard-ui" then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_friendbuttons.lua"
            installed[#installed+1]=path
        end
    end
end
local channel={}
function channel:Toggle() ToggleFrame(self) end
function channel:ShouldShowTutorial()
    return not era and UnitLevel("player")>=10 and not GetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_CHAT_CHANNELS)
end
function channel:MarkDirty(mask) self.DirtyFlags:MarkDirty(self.DirtyFlags[mask]) end
bind("ChannelFrameMixin",channel)
for key in pairs(channel) do
    if not rawget(ChannelFrame,key) then ChannelFrame[key]=ChannelFrameMixin[key] end
end
local api={}
function api.ToggleChannelFrame()
    if era then
        PlaySound(SOUNDKIT.IG_CHAT_EMOTE_BUTTON)
        ChannelFrame:Toggle()
    else
        local shown=ChannelFrame:IsShown()
        ChannelFrame:Toggle()
        if shown~=ChannelFrame:IsShown() then PlaySound(SOUNDKIT.IG_CHAT_EMOTE_BUTTON) end
    end
end
-- The source sandbox captures PlaySound, bypassing the fixture sound hook.
local live={ToggleChannelFrame=true}
if not era then bind(nil,api,live) return end

-- Blizzard_UIPanels_Game/Classic/FriendsFrame.lua
function api.WhoFrameColumn_SetWidth(frame,width)
    frame:SetWidth(width)
    local middle=_G[frame:GetName().."Middle"]
    if middle then middle:SetWidth(width-9) end
end
function api.FriendsFrameAddFriendButton_OnClick()
    local name=GetUnitName("target",true)
    if UnitIsPlayer("target") and UnitCanCooperate("player","target") and not C_FriendList.GetFriendInfo(name) then
        C_FriendList.AddFriend(name)
        PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
        return
    end
    local _,tag,_,_,_,_,rid=BNGetInfo()
    if (tag or rid) and BNFeaturesEnabledAndConnected() then
        AddFriendEntryFrame_Collapse(true)
        AddFriendFrame.editFocus=AddFriendNameEditBox
        StaticPopupSpecial_Show(AddFriendFrame)
        if GetCVarBool("addFriendInfoShown") then AddFriendFrame_ShowEntry() else AddFriendFrame_ShowInfo() end
    else StaticPopup_Show("ADD_FRIEND") end
end
function api.FriendsFrameBroadcastInput_UpdateDisplay(self,text)
    self=self or FriendsFrameBroadcastInput
    text=text or select(4,BNGetInfo()) or ""
    self:ClearFocus()
    self:SetText(text)
    self.icon:SetAlpha(text~="" and 1 or .35)
    if text~="" then self:SetCursorPosition(0) end
    self.clear:SetShown(text~="")
    self:SetTextInsets(0,text~="" and 18 or 10,0,0)
end
function api.FriendsFrameBroadcastInput_OnEnterPressed(self)
    local text=self:GetText()
    C_BattleNet.SetCustomMessage(text)
    FriendsFrameBroadcastInput_UpdateDisplay(self,text)
end
function api.FriendsFrameBroadcastInput_OnEscapePressed(self) FriendsFrameBroadcastInput_UpdateDisplay(self) end
function api.FriendsFrameBroadcastInput_OnClearPressed()
    C_BattleNet.SetCustomMessage("")
    FriendsFrameBroadcastInput_UpdateDisplay(nil,"")
end
local year=360*86400
local intervals={{year,"YEARS"},{30*86400,"MONTHS"},{86400,"DAYS"},{3600,"HOURS"},{60,"MINUTES"}}
function api.FriendsFrame_GetLastOnline(value,absolute)
    if not absolute then value=time()-value end
    for _,unit in ipairs(intervals) do
        if value>=unit[1] then return _G["LASTONLINE_"..unit[2]]:format(math.floor(value/unit[1])) end
    end
    return LASTONLINE_SECS
end
local divider,bnet,wow,invite,header=1,2,3,4,5
local heights={16,34,34,34,31}
function api.FriendsFrame_ShouldShowSummonButton(self)
    local row=self:GetParent()
    if not row.id then return false,false end
    if row.buttonType==wow then
        local info=C_FriendList.GetFriendInfoByIndex(row.id)
        if info.isReferAFriend then return true,C_RecruitAFriend.CanSummonFriend(info.name) end
    elseif row.buttonType==bnet then
        local referred,canSummon=select(17,BNGetFriendInfo(row.id))
        if referred then return true,canSummon end
    end
    return false,false
end
function api.FriendsFrame_SummonButton_Update(self)
    local show,enabled=FriendsFrame_ShouldShowSummonButton(self)
    self:SetShown(show)
    local start,duration=C_RecruitAFriend.GetSummonFriendCooldown()
    self.duration,self.start=nil,nil
    if duration>0 then self.duration,self.start=duration,start end
    self.enabled=enabled
    local tint=enabled and 1 or .4
    self:GetNormalTexture():SetVertexColor(tint,tint,tint)
    self:GetPushedTexture():SetVertexColor(tint,tint,tint)
    CooldownFrame_Set(_G[self:GetName().."Cooldown"],start,duration,enabled and 0 or 1)
end
-- Resolve the row from current counts in FriendsList_Update order. Its private
-- FriendListEntries table is inaccessible to the harness and stale on fixture changes.
local function rowAt(i)
    local bt,bo=BNGetNumFriends()
    local wt,wo=C_FriendList.GetNumFriends(),C_FriendList.GetNumOnlineFriends()
    local invites=BNGetNumFriendInvites()
    if invites>0 then
        if i==1 then return header end
        i=i-1
        if not GetCVarBool("friendInvitesCollapsed") then
            if i<=invites then return invite,i end
            i=i-invites
            if wt+bt>0 then
                if i==1 then return divider end
                i=i-1
            end
        end
    end
    if i<=wo then return wow,i end
    if i<=wo+bo then return bnet,i-wo end
    if wo+bo>0 and wo+bo<wt+bt then
        if i==wo+bo+1 then return divider end
        i=i-1
    end
    if i<=wt+bo then return wow,i-bo end
    if i<=wt+bt then return bnet,i-wt end
    error("invalid friend row")
end
local function status(b,color,texture)
    b.background:SetColorTexture(color.r,color.g,color.b,color.a)
    if texture then b.status:SetTexture(texture) end
end
local function online(afk,dnd)
    return afk and FRIENDS_TEXTURE_AFK or dnd and FRIENDS_TEXTURE_DND or FRIENDS_TEXTURE_ONLINE
end
local function account(b)
    local _,name,tag,_,character,id,client,connected,last,afk,dnd=BNGetFriendInfo(b.id)
    if name and connected then character=BNet_GetValidatedCharacterName(character,tag,client) end
    name=name or UNKNOWN
    if character then
        local can=client==BNET_CLIENT_WOW and CanCooperateWithGameAccount(id)
        if not can and ENABLE_COLORBLIND_MODE=="1" then character=character..CANNOT_COOPERATE_LABEL end
        name=name.." "..(can and FRIENDS_WOW_NAME_COLOR_CODE or FRIENDS_OTHER_NAME_COLOR_CODE).."("..character..")"..FONT_COLOR_CODE_CLOSE
    end
    if not connected then
        status(b,FRIENDS_OFFLINE_BACKGROUND_COLOR,FRIENDS_TEXTURE_OFFLINE)
        b.gameIcon:Hide()
        local text=FRIENDS_LIST_OFFLINE
        if last and last~=0 and time()-last<year then text=BNET_LAST_ONLINE_TIME:format(FriendsFrame_GetLastOnline(last)) end
        return name,FRIENDS_GRAY_COLOR,text,false
    end
    local game=C_BattleNet.GetGameAccountInfoByID(id)
    status(b,FRIENDS_BNET_BACKGROUND_COLOR,game and online(afk or game.isGameAFK,dnd or game.isGameBusy))
    local text
    if game then
        if client~=BNET_CLIENT_WOW or game.wowProjectID~=WOW_PROJECT_ID or
            game.factionName~=UnitFactionGroup("player") or game.realmID~=GetNativeRealmID() then
            text=game.richPresence
        else text=game.areaName and game.areaName~="" and game.areaName or UNKNOWN end
    end
    C_Texture.SetTitleIconTexture(b.gameIcon,client,Enum.TitleIconVersion.Medium)
    b.gameIcon:SetAlpha(client==BNET_CLIENT_WOW and game.wowProjectID~=WOW_PROJECT_ID and .6 or 1)
    b.gameIcon:SetShown(not FriendsFrame_ShouldShowSummonButton(b.summonButton))
    b.travelPassButton:SetEnabled(FriendsFrame_GetInviteRestriction(b.id)==13)
    return name,FRIENDS_BNET_NAME_COLOR,text,true
end
function api.FriendsFrame_UpdateFriendButton(b)
    local kind,id=rowAt(b.index)
    b.buttonType,b.id=kind,id
    local name,color,text,travel
    local scroll=FriendsFrameFriendsScrollFrame
    if kind==wow then
        local info=C_FriendList.GetFriendInfoByIndex(id)
        if info.connected then
            status(b,FRIENDS_WOW_BACKGROUND_COLOR,online(info.afk,info.dnd))
            name,color=info.name..", "..FRIENDS_LEVEL_TEMPLATE:format(info.level,info.className),FRIENDS_WOW_NAME_COLOR
        else
            status(b,FRIENDS_OFFLINE_BACKGROUND_COLOR,FRIENDS_TEXTURE_OFFLINE)
            name,color=info.name,FRIENDS_GRAY_COLOR
        end
        text=info.area
        b.gameIcon:Hide()
        b.summonButton:ClearAllPoints()
        b.summonButton:SetPoint("TOPRIGHT",b,"TOPRIGHT",1,-1)
        FriendsFrame_SummonButton_Update(b.summonButton)
    elseif kind==bnet then
        name,color,text,travel=account(b)
        b.summonButton:ClearAllPoints()
        b.summonButton:SetPoint("CENTER",b.gameIcon,"CENTER",1,0)
        FriendsFrame_SummonButton_Update(b.summonButton)
    elseif kind==header then
        local h=scroll.PendingInvitesHeaderButton
        h:SetPoint("TOPLEFT",b,1,0)
        h:Show()
        h:SetFormattedText(FRIEND_REQUESTS,BNGetNumFriendInvites())
        local collapsed=GetCVarBool("friendInvitesCollapsed")
        h.DownArrow:SetShown(not collapsed)
        h.RightArrow:SetShown(collapsed)
    else
        local key=kind==invite and "invitePool" or "dividerPool"
        local template=kind==invite and "FriendsFrameFriendInviteTemplate" or "FriendsFrameFriendDividerTemplate"
        scroll[key]=scroll[key] or CreateFramePool("FRAME",FriendsListFrame,template)
        local row=scroll[key]:Acquire()
        row:SetParent(scroll.ScrollChild)
        row:SetAllPoints(b)
        row:Show()
        if kind==invite then
            local inviteID,accountName=BNGetFriendInviteInfo(id)
            row.Name=row.Name or row:CreateFontString(nil,"ARTWORK","FriendsFont_Normal")
            row.Name:SetText(accountName)
            row.inviteID,row.inviteIndex=inviteID,id
        end
    end
    b.travelPassButton:SetShown(not not travel)
    if FriendsFrame.selectedFriendType==kind and FriendsFrame.selectedFriend==id then b:LockHighlight() else b:UnlockHighlight() end
    if name then
        b.name:SetText(name)
        b.name:SetTextColor(color.r,color.g,color.b)
        b.info:SetText(text)
        b:Show()
    else b:Hide() end
    if FriendsTooltip.button==b then FriendsFrameTooltip_Show(b) end
    if b:IsMouseMotionFocus() then FriendsFrameTooltip_Show(b) end
    return heights[kind]
end
live.FriendsFrameAddFriendButton_OnClick=true
live.FriendsFrame_UpdateFriendButton=true
bind(nil,api,live)
