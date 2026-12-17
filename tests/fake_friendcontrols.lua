-- Classic and Camelot FriendsFrame, plus Forever AddFriendTemplates.
local st,installed,era=...
local api={}
local BNET,WOW,IGNORE,BLOCK=2,3,1,2
function api.FriendsList_CanWhisperFriend(kind,index)
    if kind==WOW then return C_FriendList.GetFriendInfoByIndex(index).connected end
    return kind==BNET
end
local function highlight(button,selected)
    if selected then button:LockHighlight() else button:UnlockHighlight() end
end
api.FriendsFrame_FriendButtonSetSelection=highlight
api.IgnoreList_SetButtonSelected=highlight
function api.IgnoreList_GetSelected()
    local kind=FriendsFrame.selectedSquelchType
    if kind==IGNORE then return kind,C_FriendList.GetSelectedIgnore() or 0 end
    if kind==BLOCK then return kind,BNGetSelectedBlock() end
    return kind,0
end
local function selectRow(scroll,kindKey,idKey,set,oldKind,oldId,kind,id)
    local function update(k,i,selected)
        local row=scroll:FindFrameByPredicate(function(_,data) return data[kindKey]==k and data[idKey]==i end)
        if row then set(row,selected) end
    end
    update(oldKind,oldId,false)
    update(kind,id,true)
end
function api.FriendsFrame_SelectFriend(kind,id)
    local oldKind,oldId=FriendsFrame.selectedFriendType,FriendsFrame.selectedFriend
    if kind==WOW then C_FriendList.SetSelectedFriend(id)
    elseif kind==BNET then BNSetSelectedFriend(id) end
    FriendsFrame.selectedFriendType=kind
    if era then return end
    FriendsFrame.selectedFriend=id
    selectRow(FriendsListFrame.ScrollBox,"buttonType","id",FriendsFrame_FriendButtonSetSelection,oldKind,oldId,kind,id)
    if FriendsFrameSendMessageButton then
        FriendsFrameSendMessageButton:SetEnabled(FriendsList_CanWhisperFriend(kind,id))
    end
end
function api.FriendsFrame_SelectSquelched(kind,index)
    local oldKind,oldIndex
    if not era then oldKind,oldIndex=IgnoreList_GetSelected() end
    if kind==IGNORE then C_FriendList.SetSelectedIgnore(index)
    elseif kind==BLOCK then BNSetSelectedBlock(index) end
    FriendsFrame.selectedSquelchType=kind
    if not era then
        selectRow(FriendsFrame.IgnoreListWindow.ScrollBox,"squelchType","index",IgnoreList_SetButtonSelected,oldKind,oldIndex,kind,index)
    end
end
function api.FriendsFrameMuteButton_OnClick(self)
    SetSelectedMute(self:GetID())
    MutedList_Update()
end
function api.FriendsFrame_UnIgnore(_,name)
    if not C_FriendList.DelIgnore(name) then UIErrorsFrame:AddExternalErrorMessage(ERR_IGNORE_NOT_FOUND) end
end
function api.FriendsFrame_UnBlock(_,id)
    if era then BNSetBlocked(id,false) else C_BattleNet.SetBlocked(id,false) end
end
function api.FriendsFrameUnsquelchButton_OnClick()
    local kind=FriendsFrame.selectedSquelchType
    if kind==IGNORE then C_FriendList.DelIgnoreByIndex(C_FriendList.GetSelectedIgnore())
    elseif kind==BLOCK then api.FriendsFrame_UnBlock(nil,BNGetBlockedInfo(BNGetSelectedBlock())) end
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end
function api.FriendsFrame_RemoveFriend()
    if FriendsFrame.selectedFriend then
        C_FriendList.RemoveFriendByIndex(FriendsFrame.selectedFriend)
        PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
    end
end
function api.FriendsFrame_SendMessage()
    if not era and not C_FriendList.IsLegacyFriendSystemEnabled() then return end
    ChatFrameUtil.SendTell(C_FriendList.GetFriendInfoByIndex(FriendsFrame.selectedFriend).name)
    PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
end
function api.FriendsFrameSendMessageButton_OnClick()
    local kind,index=FriendsFrame.selectedFriendType,FriendsFrame.selectedFriend
    if kind==WOW then
        local name=C_FriendList.GetFriendInfoByIndex(index).name
        ChatFrameUtil.SendTell(name)
        if name then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
    elseif kind==BNET then
        if era then
            local _,name=BNGetFriendInfo(index)
            ChatFrameUtil.SendBNetTell(name)
        else
            local account=C_BattleNet.GetFriendAccountInfo(index)
            if account then ChatFrameUtil.SendBNetTell(account.accountName) end
        end
    end
end
function api.FriendsFrame_SummonButton_OnShow(self) FriendsFrame_SummonButton_Update(self) end
function api.FriendsFrame_ClickSummonButton(self)
    local row=self:GetParent()
    if not row.id then return end
    if row.buttonType==WOW then
        local info=C_FriendList.GetFriendInfoByIndex(row.id)
        if era then C_RecruitAFriend.SummonFriend(info.name)
        else C_RecruitAFriend.SummonFriend(info.guid,info.name) end
    elseif row.buttonType==BNET then BNSummonFriendByIndex(row.id) end
end
function api.FriendsFrame_GetPlayerGUIDFromIndex(index)
    local count=era and BNGetNumFriendGameAccounts(index) or C_BattleNet.GetFriendNumGameAccounts(index)
    for i=1,count do
        local guid
        if era then guid=select(20,BNGetFriendGameAccountInfo(index,i))
        else guid=C_BattleNet.GetFriendGameAccountInfo(index,i).playerGuid end
        if guid then return guid end
    end
    return nil
end
function api.FriendsFrame_ShowBNDropdown(name,online,line,chat,frame,list,id,club,stream,epoch,position,tag)
    if not online and not list then return end
    local data={name=name,chatTarget=name,friendsList=list,lineID=line,chatType=chat,chatFrame=frame,
        bnetIDAccount=id,communityClubID=club,communityStreamID=stream,communityEpoch=epoch,communityPosition=position}
    local menu=online and "BN_FRIEND" or "BN_FRIEND_OFFLINE"
    if era then data.fromFriendFrame=true
    else
        data.battleTag,data.ownerFrame=tag,frame
        if online and C_Glue.IsOnGlueScreen() then menu="GLUE_FRIEND" end
    end
    UnitPopup_OpenMenu(menu,data)
end
function api.FriendsList_ClosePendingInviteDialogs()
    if StaticPopup_Hide then StaticPopup_Hide("CONFIRM_BLOCK_INVITES") end
    if era then StaticPopupSpecial_Hide(PlayerReportFrame) end
end
function api.FriendsListFrame_OnHide() FriendsList_ClosePendingInviteDialogs() end
function api.FriendsListFrame_OnShow(self)
    if era then ProductChoiceFrame_OnFriendsListShown(); return end
    local disabled=C_SocialRestrictions.IsFriendsDisabled()
    self.ScrollBox:SetShown(not disabled)
    self.ScrollBar:SetShown(not disabled)
    if disabled then self.FriendsDisabledText:SetText(SOCIAL_TAB_UNAVAILABLE:format(SOCIAL_UI_FRIENDS_TAB_NAME)) end
    self.FriendsDisabledText:SetShown(disabled)
    FriendsFrameAddFriendButton:SetEnabled(not disabled)
    FriendsFrameAddFriendButton.disableTooltip=disabled and ADDING_FRIENDS_DISABLED or nil
end
function api.FriendsFrameTooltip_SetLine(line,anchor,text,offset)
    local left=(FRIENDS_TOOLTIP_MAX_WIDTH or 200)-(FRIENDS_TOOLTIP_MARGIN_WIDTH or 12)-line:GetWidth()
    if text or not era then line:SetText(text or "") end
    local top=0
    if anchor then
        top=offset or 0
        line:SetPoint("TOP",anchor,"BOTTOM",0,top)
    else
        local point,_,_,_,y=line:GetPoint(1)
        if point=="TOP" or point=="TOPLEFT" then top=y end
    end
    line:Show()
    FriendsTooltip.height=FriendsTooltip.height+line:GetHeight()-top
    FriendsTooltip.maxWidth=math.max(FriendsTooltip.maxWidth,line:GetStringWidth()+left)
    return line
end
function api.AddFriendFrame_IsValidBattlenetName(text)
    local _,tag,_,_,_,_,realID=BNGetInfo()
    return (realID and text:find("@") or tag and text:find("#")) and true or false
end
function api.AddFriendFrame_Accept()
    local name=AddFriendNameEditBox:GetText()
    if AddFriendFrame_IsValidBattlenetName(name) and AddFriendFrame.BNconnected then
        BNSendFriendInvite(name,era and AddFriendNoteEditBox:GetText() or "")
    elseif not era and C_BattleNet.AreTitleFriendsEnabled() then C_BattleNet.SendTitleFriendInviteByName(name)
    elseif era or C_FriendList.IsLegacyFriendSystemEnabled() then C_FriendList.AddFriend(name)
    else UIErrorsFrame:AddExternalErrorMessage(ERR_SYSTEM_DISABLED) end
    StaticPopupSpecial_Hide(AddFriendFrame)
end
for path,fn in pairs(api) do
    if st.generated[path] and _G[path]==st.generated[path] then
        _G[path]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_friendcontrols.lua"
        installed[#installed+1]=path
    end
end
