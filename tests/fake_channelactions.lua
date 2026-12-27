-- SlashCommands.lua, ChatFrameOverrides.lua and Blizzard_Channels/ChannelFrame.lua.
-- Local custom channel state only. Invitations do not create remote members.
local st,installed,era=...
local SERVER={ChannelKick=true,ChannelBan=true,ChannelUnban=true,ChannelInvite=true,SetChannelOwner=true,ChannelModerator=true,
    ChannelUnmoderator=true,ChannelToggleAnnouncements=true,SetChannelPassword=true}
local function bind(key,fn)
    if SERVER[key] then -- with the server option the request goes to the shared server (tests/fake_chatserver.lua)
        local alone=fn
        fn=function(...)
            if st.server and st.server.on then return st.channelRequest(key,...) end
            return alone(...)
        end
    end
    if st.generated[key] and _G[key]==st.generated[key] then
        _G[key]=fn
        st.generated[key],st.installedFrom[key]=nil,"fake_channelactions.lua"
        installed[#installed+1]=key
    end
end
local function channel(name)
    local id=GetChannelName(name)
    return (st.character.state().channels or {})[id],id
end
local function moderator(c) return c and (c.owner or c.moderator) or false end
bind("IsChannelOwner",function(name) local c=channel(name);return c and c.owner==true or false end)
bind("IsChannelModerator",function(name) return moderator(channel(name)) end)
bind("IsChatChannelRaid",function(kind)
    if kind==Enum.ChatChannelType.PrivateParty then return IsInRaid(LE_PARTY_CATEGORY_HOME) end
    return kind==Enum.ChatChannelType.PublicParty and IsInRaid(LE_PARTY_CATEGORY_INSTANCE)
end)
bind("LeaveChannelByLocalID",function(id)
    if type(id)=="number" and GetChannelName(id)>0 then LeaveChannelByName(id) end
end)
local function message(event,text,c,id,who)
    if not st.fireEvent then return end
    local actor=text=="PLAYER_KICKED" or text=="PLAYER_BANNED" or text=="PLAYER_UNBANNED"
    local args={text,who or "","",c.name or "",actor and UnitName("player") or "","",c.zoneChannelID or 0,id,c.name or "",
        0,c.lineID or 0,"",0,false,false,false,false}
    if not era then args[18]=c.discordInfo or {} end
    st.fireEvent(event,unpack(args))
end
bind("ListChannels",function()
    local names={}
    for i,c in ipairs(st.character.state().channels or {}) do names[i]=i..". "..c.name end
    message("CHAT_MSG_CHANNEL_LIST",table.concat(names,", "),{},0)
end)
bind("DisplayChannelOwner",function(name)
    local c,id=channel(name)
    if not c then return end
    local owner=c.owner and UnitName("player")
    for _,r in ipairs(c.roster or {}) do if r.owner then owner=r.name end end
    if owner then message("CHAT_MSG_CHANNEL_NOTICE_USER","CHANNEL_OWNER",c,id,owner) end
end)
bind("SetChannelPassword",function(name,password)
    local c,id=channel(name)
    if c and c.owner and type(password)=="string" then
        c.password=password
        message("CHAT_MSG_CHANNEL_NOTICE_USER","PASSWORD_CHANGED",c,id,UnitName("player"))
    end
end)
bind("ChannelToggleAnnouncements",function(name)
    local c,id=channel(name)
    if moderator(c) then
        c.announcements=not c.announcements
        message("CHAT_MSG_CHANNEL_NOTICE_USER",c.announcements and "ANNOUNCEMENTS_ON" or "ANNOUNCEMENTS_OFF",c,id,UnitName("player"))
    end
end)
local function action(key,notice,apply)
    bind(key,function(name,target)
        local c,id=channel(name)
        if not moderator(c) or type(target)~="string" or not target:find("%S") then return end
        local who=target:lower()
        local index,member
        for i,r in ipairs(c.roster or {}) do
            if r.name:lower()==who then index,member=i,r;break end
        end
        if member and member.owner then return end
        if apply(c,who,member,index,target) then
            message("CHAT_MSG_CHANNEL_NOTICE_USER",notice,c,id,member and member.name or target)
        end
    end)
end
action("SetChannelOwner","OWNER_CHANGED",function(c,who,member)
    if not c.owner or not member then return end
    for _,r in ipairs(c.roster) do r.owner=r==member end
    c.owner=who==UnitName("player"):lower()
    return true
end)
for key,grant in pairs({ChannelModerator=true,ChannelUnmoderator=false}) do
    action(key,grant and "SET_MODERATOR" or "UNSET_MODERATOR",function(c,who,member)
        if not c.owner or not member then return end
        member.moderator=grant
        if who==UnitName("player"):lower() then c.moderator=grant end
        return true
    end)
end
action("ChannelInvite","PLAYER_INVITED",function(c,who,member,_,target)
    if member or c.banned and c.banned[who] then return end
    c.invited=c.invited or {}
    c.invited[who]=target
    return true
end)
local function kick(c,_,member,index)
    if not member then return end
    table.remove(c.roster,index)
    if c.count then c.count=math.max(0,c.count-1) end
    return true
end
action("ChannelKick","PLAYER_KICKED",kick)
action("ChannelBan","PLAYER_BANNED",function(c,who,member,index)
    c.banned=c.banned or {}
    c.banned[who]=true
    if c.invited then c.invited[who]=nil end
    kick(c,who,member,index)
    return true
end)
action("ChannelUnban","PLAYER_UNBANNED",function(c,who)
    if not c.banned or not c.banned[who] then return end
    c.banned[who]=nil
    return true
end)
bind("GetChatTypeIndex",function(name)
    local info=ChatTypeInfo[name]
    if info then return info.id end
end)
local colors={}
for name,info in pairs(rawget(_G,"ChatTypeInfo") or {}) do
    if type(info)=="table" and info.r then colors[name]={info.r,info.g,info.b} end
end
bind("ResetChatColors",function()
    for name,rgb in pairs(colors) do
        local info=ChatTypeInfo[name]
        if info and (info.r~=rgb[1] or info.g~=rgb[2] or info.b~=rgb[3]) then ChangeChatColor(name,unpack(rgb)) end
    end
end)
-- FloatingChatFrame.lua resets window preferences. Reuse character defaults.
bind("ResetChatWindows",function(size)
    st.character.state().chatWindows=nil
    if size then
        for id=1,NUM_CHAT_WINDOWS do SetChatWindowSize(id,size) end
    end
    if st.fireEvent then st.fireEvent("UPDATE_CHAT_WINDOWS") end
end)
bind("RedockChatWindows",function()
    local index=0
    for id=1,NUM_CHAT_WINDOWS do
        if select(7,GetChatWindowInfo(id)) then
            index=index+1
            SetChatWindowDocked(id,index)
        end
    end
    if st.fireEvent then st.fireEvent("UPDATE_FLOATING_CHAT_WINDOWS") end
end)
