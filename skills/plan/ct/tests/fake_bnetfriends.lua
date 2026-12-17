-- Classic and Camelot FriendsFrame, UnitPopup, LinkUtil and BattleNet deprecations.
local st,installed,era=...
local function bind(name,fn)
    if st.generated[name] and _G[name]==st.generated[name] then
        _G[name]=fn
        st.generated[name],st.installedFrom[name]=nil,"fake_bnetfriends.lua"
        installed[#installed+1]=name
    end
end
local function social()
    local s=st.character.state()
    s.social=s.social or {}
    return s.social
end
local function friend(i) return (social().bnet or {})[i] end
bind("BNFeaturesEnabledAndConnected",function() return BNFeaturesEnabled() and BNConnected() end)
bind("BNIsFriend",function(id) return BNGetFriendIndex(id)~=nil end)
bind("BNGetDisplayName",function(id)
    local a=friend(BNGetFriendIndex(id))
    return a and (a.accountName or a.battleTag)
end)
bind("BNSetSelectedFriend",function(i)
    local a=friend(i)
    social().selectedBnetID=a and a.bnetAccountID
end)
bind("BNGetSelectedFriend",function() return BNGetFriendIndex(social().selectedBnetID) or 0 end)
bind("BNSetFriendFavoriteFlag",function(id,value)
    local i=BNGetFriendIndex(id)
    local a=friend(i)
    if a and (a.isFavorite or a.favorite or false)~=value then
        a.isFavorite,a.favorite=value,nil
        st.fireEvent("BN_FRIEND_INFO_CHANGED",i)
    end
end)
bind("BNSetCustomMessage",function(text) C_BattleNet.SetCustomMessage(text) end)
bind("BNSummonFriendByIndex",function(i)
    local a=friend(i)
    for _,g in ipairs(a and a.games or {}) do
        local target=era and g.characterName or g.playerGuid
        if target and C_RecruitAFriend.CanSummonFriend(target) then
            C_RecruitAFriend.SummonFriend(target,g.characterName)
            return
        end
    end
end)
local function resolve(id,accept)
    local s=social()
    for i,r in ipairs(s.invites or {}) do
        if id and r.inviteID==id then
            table.remove(s.invites,i)
            st.fireEvent("BN_FRIEND_INVITE_REMOVED")
            if accept and r.bnetAccountID and not BNIsFriend(r.bnetAccountID) then
                s.bnet=s.bnet or {}
                table.insert(s.bnet,{bnetAccountID=r.bnetAccountID,accountName=r.accountName,
                    battleTag=r.battleTag,friendLevel=r.friendLevel})
                st.fireEvent("BN_FRIEND_LIST_SIZE_CHANGED")
            end
            return
        end
    end
end
bind("BNAcceptFriendInvite",function(id) resolve(id,true) end)
bind("BNDeclineFriendInvite",function(id) resolve(id,false) end)
local function send(row)
    if not row or not BNConnected() then return end
    local s=social()
    s.sentInvites=s.sentInvites or {}
    table.insert(s.sentInvites,row)
end
bind("BNSendFriendInvite",function(name,note)
    if name and name~="" then send({name=name,note=note,friendLevel=name:find("@",1,true) and 2 or 1}) end
end)
bind("BNSendFriendInviteByID",function(id)
    if id and not BNIsFriend(id) and not BNIsSelf(id) then send({bnetAccountID=id,friendLevel=1}) end
end)
bind("BNCheckBattleTagInviteToGuildMember",function(name)
    social().pendingInvite=name and name~="" and {name=name,friendLevel=1} or nil
end)
bind("BNCheckBattleTagInviteToUnit",function(unit)
    local guid=UnitGUID(unit)
    social().pendingInvite=guid and {guid=guid,friendLevel=1} or nil
end)
bind("BNSendVerifiedBattleTagInvite",function()
    local s=social()
    if s.pendingInvite and s.pendingInvite.friendLevel==1 and BNConnected() then
        send(s.pendingInvite)
        s.pendingInvite=nil
    end
end)
