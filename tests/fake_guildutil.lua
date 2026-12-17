-- Shared GuildUtil news rows and Blizzard_Communities/GuildInfo text editor.
local st,installed,era=...
local api={}
function api.GuildNewsButton_SetIcon(row,kind,texture)
    local icon=row.icon
    if icon.type~=kind then
        icon.type=kind
        if kind=="motd" then
            icon:SetSize(16,11)
            icon:SetTexture("Interface\\GuildFrame\\GuildExtra")
            icon:SetTexCoord(0.56640625,0.59765625,0.8671875,0.953125)
        elseif kind=="news" then
            icon:SetSize(13,11)
            icon:SetTexture("Interface\\GuildFrame\\GuildFrame")
            icon:SetTexCoord(0.4140625,0.42675781,0.96875,0.99023438)
        elseif kind=="event" or GUILD_EVENT_TEXTURES[kind] then
            icon:SetSize(14,14)
            icon:SetTexture(GUILD_EVENT_TEXTURES[kind] or texture)
            icon:SetTexCoord(0,1,0,1)
        end
    end
    icon:Show()
end
function api.GuildNewsButton_SetText(row,color,pattern,...)
    row.text:SetFormattedText(pattern,...)
    row.text:SetTextColor(color.r,color.g,color.b)
end
function api.GuildNewsButton_SetMOTD(row,text)
    row.text:SetPoint("LEFT",24,0)
    GuildNewsButton_SetIcon(row,"motd")
    GuildNewsButton_SetText(row,HIGHLIGHT_FONT_COLOR,GUILD_NEWS_MOTD,text)
    row.index,row.newsType=nil,NEWS_MOTD
end
function api.GuildNewsButton_SetNews(row,id)
    local info=C_GuildInfo.GetGuildNewsInfo(id)
    row.isEvent=false
    if not info then return end
    row.newsInfo=info
    row.text:SetPoint("LEFT",info.isHeader and 14 or 24,0)
    if info.isHeader then
        GuildNewsButton_SetText(row,NORMAL_FONT_COLOR,GUILD_NEWS_DATE,CALENDAR_WEEKDAY_NAMES[info.weekday+1],info.day+1,info.month+1)
        row.header:Show()
        row:Disable()
        return
    end
    if info.isSticky then GuildNewsButton_SetIcon(row,"news") else row.dash:Show() end
    local kind,who,what=info.newsType,info.whoText or UNKNOWN,info.whatText
    row.index,row.newsType,row.id,row.data2=id,kind,info.newsDataID,info.data and info.data[2]
    if not what and kind~=NEWS_GUILD_CREATE then
        row.index,row.newsType,what=nil,nil,UNKNOWN
    elseif kind==NEWS_PLAYER_ACHIEVEMENT or kind==NEWS_GUILD_ACHIEVEMENT then
        what=ACHIEVEMENT_COLOR_CODE.."["..what.."]|r"
        if kind==NEWS_GUILD_ACHIEVEMENT then who,what=what,nil end
    elseif kind==NEWS_DUNGEON_ENCOUNTER then
        local heroic,mythic=select(5,GetDifficultyInfo(info.data[3]))
        local pattern=heroic and GUILD_NEWS_DUNGEON_ENCOUNTER_HEROIC or mythic and GUILD_NEWS_DUNGEON_ENCOUNTER_MYTHIC or GUILD_NEWS_DUNGEON_ENCOUNTER_NORMAL
        what=pattern:format(what)
    end
    GuildNewsButton_SetText(row,HIGHLIGHT_FONT_COLOR,_G["GUILD_NEWS_FORMAT"..kind],who,what)
end

function api.TextEditButton_OnClick(button)
    local f=CommunitiesGuildTextEditFrame
    CommunitiesGuildTextEditFrame_SetType(f,button.editType,button:GetParent())
    if not f:IsShown() and not CallMethodOnNearestAncestor(button,"ToggleSubPanel",f) then ToggleFrame(f) end
end
function api.CommunitiesGuildTextEditFrame_OnLoad(f)
    local box=f.Container.ScrollFrame.EditBox
    box:SetTextInsets(4,0,4,4)
    box:SetSpacing(2)
end
function api.CommunitiesGuildTextEditFrame_SetType(f,kind,parent)
    local box=f.Container.ScrollFrame.EditBox
    if kind=="motd" or kind=="info" then
        local motd=kind=="motd"
        f:SetHeight(motd and 200 or 295)
        box:SetMaxLetters(motd and 255 or 499)
        box:SetText(motd and C_GuildInfo.GetMOTD() or C_GuildInfo.GetInfoText())
        f.Title:SetText(motd and GUILD_MOTD_EDITLABEL or GUILD_INFO_EDITLABEL)
        box:SetScript("OnEnterPressed",motd and CommunitiesGuildTextEditFrame_OnAccept or nil)
    end
    f.type,f.guildInfoFrame=kind,parent
    box:SetCursorPosition(0)
    box:SetFocus()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end
function api.CommunitiesGuildTextEditFrame_OnAccept()
    local f=CommunitiesGuildTextEditFrame
    local text=f.Container.ScrollFrame.EditBox:GetText()
    if f.type=="motd" then C_GuildInfo.SetMOTD(text)
    elseif f.type=="info" then
        C_GuildInfo.SetInfoText(text)
        CommunitiesGuildInfoFrame_UpdateText(f.guildInfoFrame,text)
    end
    HideUIPanel(f)
end
for name,fn in pairs(api) do
    if st.generated[name] and _G[name]==st.generated[name] then
        _G[name],st.generated[name],st.installedFrom[name]=fn,nil,"fake_guildutil.lua"
        installed[#installed+1]=name
    end
end
function st.setupCommunitiesGuildTextEditFrame(f)
    f:Hide()
    CommunitiesGuildTextEditFrame_OnLoad(f)
    CommunitiesGuildTextEditFrameAcceptButton:SetScript("OnClick",CommunitiesGuildTextEditFrame_OnAccept)
    CommunitiesGuildTextEditFrameCloseButton:SetScript("OnClick",function() HideUIPanel(f) end)
    f:SetScript("OnHide",function() PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) end)
end
