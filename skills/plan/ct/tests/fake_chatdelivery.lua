-- Deprecated_ChatFrame.lua binds the legacy globals directly to the current
-- edit box methods. In source mode these were captured before fake_chat.lua.
local st,installed,era=...
local function bind(name,key,fn)
    local object=name and _G[name] or _G
    local path=name and name.."."..key or key
    if st.generated[path] and object[key]==st.generated[path]
        or not name and key:match("^ChatEdit_") and st.installedFrom[path]=="blizzard-ui" then
        object[key]=fn
        st.installedFrom[path],st.generated[path]="fake_chatdelivery.lua",nil
        installed[#installed+1]=path
    end
end
if era then
    for _,key in ipairs({"AddHistory","ClearChat","DoesCurrentChannelTargetMatch","ExtractChannel","ExtractTellTarget",
        "GetChannelTarget","HandleChatType","ParseText","ResetChatType","ResetChatTypeToSticky","SendText",
        "SetDeactivated","UpdateHeader"}) do
        local method=key=="SetDeactivated" and "Deactivate" or key
        local fn=ChatFrameEditBoxMixin[method]
        if fn and st.installedFrom["ChatFrameEditBoxMixin."..method] then bind(nil,"ChatEdit_"..key,fn) end
    end
end

-- Classic RaidWarning.lua uses distinct frames. Forever uses typed messages.
local function notice(frame,text,color,seconds,kind)
    if era then RaidNotice_AddMessage(frame,text,color,seconds)
    else frame:AddMessage(text,color,seconds,kind) end
end
local function warning(frame,event,text)
    if event=="CHAT_MSG_RAID_WARNING" then
        notice(frame,C_ChatInfo.ReplaceIconAndGroupExpressions(text),ChatTypeInfo.RAID_WARNING)
        PlaySound(SOUNDKIT.RAID_WARNING)
    elseif event=="HARDCORE_DEATHS" then
        notice(frame,text,era and {r=255,g=50,b=50} or {r=1,g=.2,b=.2})
    end
end
local function boss(frame,event,text,name,seconds,sound)
    local kind=not era and RaidWarningUtil.MessageType.BossEmote
    if event=="CLEAR_BOSS_EMOTES" then
        if era then RaidNotice_Clear(frame) else frame:ClearMessages(kind) end
    elseif event=="RAID_BOSS_EMOTE" or event=="RAID_BOSS_WHISPER" then
        notice(frame,string.format(text,name,name),ChatTypeInfo[event],seconds,kind)
        if sound then
            PlaySound(event=="RAID_BOSS_WHISPER" and SOUNDKIT.UI_RAID_BOSS_WHISPER_WARNING or SOUNDKIT.RAID_BOSS_EMOTE_WARNING)
        end
    end
end
local warnings={"CHAT_MSG_RAID_WARNING","HARDCORE_DEATHS"}
local emotes={"RAID_BOSS_EMOTE","RAID_BOSS_WHISPER","CLEAR_BOSS_EMOTES"}
local battleground={"CHAT_MSG_BG_SYSTEM_ALLIANCE","CHAT_MSG_BG_SYSTEM_HORDE"}
local function register(frame,events)
    for _,event in ipairs(events) do frame:RegisterEvent(event) end
end
if era then
    local function load(frame,events)
        register(frame,events)
        RaidNotice_FadeInit(frame.slot1)
        RaidNotice_FadeInit(frame.slot2)
        frame.timings={RAID_NOTICE_MIN_HEIGHT=20,RAID_NOTICE_MAX_HEIGHT=30,
            RAID_NOTICE_SCALE_UP_TIME=.2,RAID_NOTICE_SCALE_DOWN_TIME=.4}
    end
    bind(nil,"RaidBossEmoteFrame_OnLoad",function(frame) load(frame,emotes) end)
    bind(nil,"RaidWarningFrame_OnLoad",function(frame)
        frame.slot1,frame.slot2=RaidWarningFrameSlot1,RaidWarningFrameSlot2
        load(frame,warnings)
    end)
    bind(nil,"RaidWarningFrame_OnEvent",warning)
    bind(nil,"RaidBossEmoteFrame_OnEvent",boss)
    for _,name in ipairs({"RaidWarningFrame","RaidBossEmoteFrame"}) do
        local frame=_G[name]
        if frame and frame.slot1 and frame.slot2 then
            register(frame,name=="RaidWarningFrame" and warnings or emotes)
            frame:SetScript("OnEvent",_G[name.."_OnEvent"])
        end
    end
    return
end
local util=RaidWarningUtil
local kind=util.MessageType
local lists=util.MessageTypes
lists.Standard=lists.Standard or {kind.RaidWarning,kind.BossEmote}
lists.BossEmote=lists.BossEmote or {kind.BossEmote}
lists.BGSystem=lists.BGSystem or {kind.BGSystem}
for id,events in pairs({[kind.RaidWarning]=warnings,[kind.BossEmote]=emotes,[kind.BGSystem]=battleground}) do
    util.MessageTypeEvents[id]=util.MessageTypeEvents[id] or events
end
local m={}
function m:RegisterMessageEvents()
    for _,id in ipairs(self.messageTypes) do register(self,util.MessageTypeEvents[id]) end
end
function m:UpdateShownState(skip)
    local was=self:IsShown()
    self:SetShown(self.isInEditMode or self.fontStringPool:GetNumActive()>0)
    if not skip and was~=self:IsShown() then self:OnLayoutUpdated() end
end
function m:SetIsInEditMode(value)
    self.isInEditMode=value
    self:UpdateShownState()
end
function m:OnLoad()
    self.fontStringPool=CreateFontStringPool(self,"ARTWORK",0,"GameFontNormalHuge",function(_,slot)
        FadingFrame_StopTextScaling(slot)
        slot:Hide()
        slot:ClearText()
        slot:ClearAllPoints()
        slot:SetMaxLines(0)
        slot.messageType,slot.messageOrder=nil,nil
    end)
    self.messageCounter=0
    self.maxMessageSlots=self.maxMessageSlots or 4
    self.minReservedSlots=self.minReservedSlots or 2
    self.maxTotalLines=self.maxTotalLines or 5
    self.maxTextHeight=self.maxTextHeight or 30
    self:SetHeight(20*self.maxTotalLines)
    self.messageTypes=self.messageTypes or lists.Standard
    assertsafe(self.maxTotalLines>=self.maxMessageSlots,"Insufficient lines for warning slots")
    assertsafe(self.maxMessageSlots>=self.minReservedSlots*#self.messageTypes,"Insufficient reserved warning slots")
    self:RegisterMessageEvents()
end
function m:OnEvent(event,text,...)
    if event==battleground[1] or event==battleground[2] then
        self:AddMessage(text,ChatTypeInfo[event:sub(10)],self.defaultDisplayTime,kind.BGSystem)
    elseif event==warnings[1] or event==warnings[2] then warning(self,event,text)
    else boss(self,event,text,...) end
end
for key,fn in pairs(m) do bind("RaidWarningFrameMixin",key,fn) end
local frame=RaidWarningFrame
if frame and frame.fontStringPool then
    for key in pairs(m) do frame[key]=RaidWarningFrameMixin[key] end
    frame.messageTypes=lists.Standard
    frame:RegisterMessageEvents()
    frame:SetScript("OnEvent",frame.OnEvent)
end
