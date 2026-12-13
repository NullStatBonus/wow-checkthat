-- Classic/InviteConfirmationDialog.lua and Mainline/LFGUtil.lua.
local st,installed,era=...
local function bind(key,fn)
    if st.generated[key] and _G[key]==st.generated[key] then
        _G[key]=fn
        st.generated[key],st.installedFrom[key]=nil,"fake_socialdialogs.lua"
        installed[#installed+1]=key
    end
end
bind("CreatePendingInviteConfirmationText_GetWarnings",function(id,name,guid,invalid,convert)
    local rows={}
    local queues=C_PartyInfo.GetInviteConfirmationInvalidQueues(id)
    if queues and #queues>0 then
        if not era and invalid then rows[1]=INSTANCE_UNAVAILABLE_OTHER_NO_VALID_ROLES:format(name) end
        rows[#rows+1]=INVITE_CONFIRMATION_QUEUE_WARNING:format(name)
        for _,q in ipairs(queues) do
            rows[#rows+1]=NORMAL_FONT_COLOR:WrapTextInColorCode(SocialQueueUtil_GetQueueName(q))
        end
    end
    if not era and convert then rows[#rows+1]=RED_FONT_COLOR:WrapTextInColorCode(LFG_LIST_CONVERT_TO_RAID_WARNING) end
    return table.concat(rows,"\n")
end)
local popup="GROUP_INVITE_CONFIRMATION"
if era then
    bind("UpdateInviteConfirmationDialogs",function()
        if StaticPopup_FindVisible(popup) then return end
        local id=GetNextPendingInviteConfirmation()
        if not id then return end
        local kind,name,guid,_,convert=GetInviteConfirmationInfo(id)
        local text=""
        if kind==LE_INVITE_CONFIRMATION_REQUEST then
            local _,_,_,quick=GetInviteReferralInfo(id)
            local link=GetPlayerLink(name,name)
            local label=link and "["..link.."]" or name
            text=quick and INVITE_CONFIRMATION_REQUEST_GROUPFINDER:format(FRIENDS_WOW_NAME_COLOR_CODE..label..FONT_COLOR_CODE_CLOSE)
                or INVITE_CONFIRMATION_REQUEST:format(name)
        elseif kind==LE_INVITE_CONFIRMATION_SUGGEST then
            local _,from=GetInviteReferralInfo(id)
            text=INVITE_CONFIRMATION_SUGGEST:format(from,name)
        elseif kind==LE_INVITE_CONFIRMATION_QUEUE_WARNING then
            text=CreatePendingInviteConfirmationText_GetWarnings(id,name,guid)
        end
        if convert then text=text.."\n\n"..RED_FONT_COLOR_CODE..LFG_LIST_CONVERT_TO_RAID_WARNING..FONT_COLOR_CODE_CLOSE end
        StaticPopup_Show(popup,text,nil,id)
    end)
    return
end
local relation=Enum.PartyRequestJoinRelation
local function colorName(guid,name)
    local _,color,related=SocialQueueUtil_GetRelationshipInfo(guid)
    return related and color..name..FONT_COLOR_CODE_CLOSE or name
end
bind("CreatePendingInviteConfirmationNames",function(id,name,guid)
    local from,by,kind,quick,club=C_PartyInfo.GetInviteReferralInfo(id)
    local _,color,related,link=SocialQueueUtil_GetRelationshipInfo(guid,name,club)
    if link and quick then name="["..link.."]" end
    if related or quick then name=color..name..FONT_COLOR_CODE_CLOSE end
    if not related and from and (kind==relation.Friend or kind==relation.Guild or kind==relation.Club) then
        return name,colorName(from,by)
    end
    return name
end)
bind("CreatePendingInviteConfirmationText_AppendWarnings",function(text,...)
    local warnings=CreatePendingInviteConfirmationText_GetWarnings(...)
    if warnings=="" then return text end
    return text=="" and warnings or text.."\n\n"..warnings
end)
bind("CreatePendingInviteConfirmationText_Request",function(id,name,guid,invalid,convert,cross,_,faction)
    local label,by=CreatePendingInviteConfirmationNames(id,name,guid,invalid,convert)
    if cross then label=CROSS_FACTION_PLAYER_NAME:format(label,faction) end
    local from,_,kind,quick,club=C_PartyInfo.GetInviteReferralInfo(id)
    local _,_,related=SocialQueueUtil_GetRelationshipInfo(guid,name,club)
    local text
    if related then
        local link=club and GetCommunityLink(club)
        if link and related=="club" then
            text=(quick and INVITE_CONFIRMATION_REQUEST_FROM_COMMUNITY_QUICKJOIN or INVITE_CONFIRMATION_REQUEST_FROM_COMMUNITY):format(label,link)
        end
    elseif from then
        local fmt
        if kind==relation.Friend then fmt=quick and INVITE_CONFIRMATION_REQUEST_FRIEND_QUICKJOIN or INVITE_CONFIRMATION_REQUEST_FRIEND
        elseif kind==relation.Guild then fmt=quick and INVITE_CONFIRMATION_REQUEST_GUILD_QUICKJOIN or INVITE_CONFIRMATION_REQUEST_GUILD
        elseif kind==relation.Club then fmt=quick and INVITE_CONFIRMATION_REQUEST_COMMUNITY_QUICKJOIN or INVITE_CONFIRMATION_REQUEST_COMMUNITY end
        text=fmt and fmt:format(by,label) or INVITE_CONFIRMATION_REQUEST:format(label)
    end
    text=text or (quick and INVITE_CONFIRMATION_REQUEST_QUICKJOIN or INVITE_CONFIRMATION_REQUEST):format(label)
    return CreatePendingInviteConfirmationText_AppendWarnings(text,id,name,guid,invalid,convert)
end)
bind("CreatePendingInviteConfirmationText_Suggest",function(id,name,guid,invalid,convert,cross,_,faction)
    local from,by=C_PartyInfo.GetInviteReferralInfo(id)
    by=colorName(from,by)
    name=colorName(guid,name)
    if cross then name=CROSS_FACTION_PLAYER_NAME:format(name,faction) end
    return CreatePendingInviteConfirmationText_AppendWarnings(INVITE_CONFIRMATION_SUGGEST:format(by,name),id,name,guid,invalid,convert)
end)
bind("CreatePendingInviteConfirmationText",function(id)
    local kind,name,guid,invalid,convert,_,_,_,cross,group,faction=GetInviteConfirmationInfo(id)
    if kind==LE_INVITE_CONFIRMATION_REQUEST then
        return CreatePendingInviteConfirmationText_Request(id,name,guid,invalid,convert,cross,group,faction)
    elseif kind==LE_INVITE_CONFIRMATION_SUGGEST then
        return CreatePendingInviteConfirmationText_Suggest(id,name,guid,invalid,convert,cross,group,faction)
    end
    return CreatePendingInviteConfirmationText_AppendWarnings("",id,name,guid,invalid,convert)
end)
bind("HandlePendingInviteConfirmation_StaticPopup",function(id)
    if StaticPopup_FindVisible(popup) then return end
    local _,name,guid=GetInviteConfirmationInfo(id)
    local _,_,_,quick,club=C_PartyInfo.GetInviteReferralInfo(id)
    local _,_,related=SocialQueueUtil_GetRelationshipInfo(guid,name,club)
    if quick and related and GetCVarBool("autoAcceptQuickJoinRequests") and not C_QuestSession.Exists() then
        RespondToInviteConfirmation(id,true)
    else
        local text=CreatePendingInviteConfirmationText(id)
        StaticPopup_Show(popup,text,nil,id)
    end
end)
bind("HandlePendingInviteConfirmation_QuestSession",function(id)
    local text=CreatePendingInviteConfirmationText(id)
    ShowQuestSessionGroupInviteConfirmation(id,text)
end)
bind("HandlePendingInviteConfirmation",function(id)
    if C_QuestSession.HasJoined() then HandlePendingInviteConfirmation_QuestSession(id)
    else HandlePendingInviteConfirmation_StaticPopup(id) end
end)
bind("UpdateInviteConfirmationDialogs",function()
    local id=GetNextPendingInviteConfirmation()
    if id then HandlePendingInviteConfirmation(id) end
end)
