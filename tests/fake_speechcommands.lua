-- Level 9. Blizzard_ChatFrame/Shared/TextToSpeechCommands.lua and TextToSpeechFrame.lua.
local st,installed,era=...
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            installed[#installed+1]=path
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_speechcommands.lua"
        end
    end
end

local M={}
function M:Init() self.commands={} end
function M:AddCommand(name,callback,option,help,narrated,min,max,rangeFn,validate,extra)
    name=name:lower()
    self.commands[name]={cmdName=name,cmdNameNarrated=narrated or name,callback=callback,option=option,
        helpText=help,helpTextExtra=not era and extra or nil,rangeMin=min,rangeMax=max,rangeFn=rangeFn,
        validateRange=validate,GetCommands=function() return self end}
end
function M:GetCommands() return self.commands end
function M:GetCommand(name) return name and self.commands[name] end
function M:GetArguments(msg)
    if msg then return msg:lower():match("^([^ ]*) ?(.*)$") end
end
local function range(cmd)
    if cmd.rangeFn then return cmd.rangeFn() end
    return cmd.rangeMin,cmd.rangeMax
end
function M:EvaluateTextToSpeechCommand(msg)
    local name,arg=self:GetArguments(msg)
    local cmd=self:GetCommand(name)
    if not cmd then return nil,false end
    if cmd.validateRange then
        local min,max=range(cmd)
        local n=tonumber(arg)
        if not n or n<min or n>max then return cmd,false end
    end
    return cmd,cmd:callback(arg)
end
local function spoken(n)
    return n<0 and TEXTTOSPEECH_NEGATIVE_QUANTITY_FORMAT:format(-n) or tostring(n)
end
function M:GetCommandHelpText(cmd)
    local function formatHelp(help)
        local min,max=range(cmd)
        local fmt=SLASH_TEXTTOSPEECH_HELP_FORMATSTRING
        if min and max then
            fmt=SLASH_TEXTTOSPEECH_HELP_FORMATSTRING_RANGE
            return fmt:format(cmd.cmdName,help:format(min,max)),fmt:format(cmd.cmdNameNarrated,help:format(spoken(min),spoken(max)))
        end
        return fmt:format(cmd.cmdName,help),fmt:format(cmd.cmdNameNarrated,help)
    end
    if era then
        if cmd and cmd.helpText then return formatHelp(cmd.helpText) end
        return
    end
    local entries={}
    if cmd and cmd.helpText then
        for _,help in ipairs({cmd.helpText,cmd.helpTextExtra}) do
            local display,narrated=formatHelp(help)
            entries[#entries+1]={displayText=display,narratedText=narrated}
        end
    end
    return entries
end
local function helpEntries(self,cmd)
    local entries,narrated=self:GetCommandHelpText(cmd)
    if era then return entries and {{displayText=entries,narratedText=narrated}} or {} end
    return entries
end
function M:ShowCommandHelp(cmd)
    local entries=helpEntries(self,cmd)
    for _,entry in ipairs(entries) do self:SpeakConfirmation(entry.displayText,entry.narratedText) end
    return #entries>0
end
function M:ShowHelp(msg)
    if not self:ShowCommandHelp(self:GetCommand(self:GetArguments(msg))) then self:ShowUsage() end
end
function M:SetHelpOverviewText(display,narrated)
    self.helpOverviewText,self.helpOverviewNarratedText=display,narrated
end
function M:ShowUsage()
    self:SpeakConfirmation(self.helpOverviewText,self.helpOverviewNarratedText)
    local entries={}
    for _,cmd in pairs(self.commands) do
        for _,entry in ipairs(helpEntries(self,cmd)) do entries[#entries+1]={entry.displayText,entry.narratedText} end
    end
    self:SpeakConfirmationEntries(entries)
end
function M:SpeakConfirmationEntries(entries)
    table.sort(entries,function(a,b) return strcmputf8i(a[1],b[1])<0 end)
    for _,entry in ipairs(entries) do self:SpeakConfirmation(unpack(entry)) end
end
function M:PlayMessage(text) TextToSpeechFrame_PlayMessage(DEFAULT_CHAT_FRAME,text,nil,true) end
function M:SpeakConfirmation(display,narrated,skip)
    narrated=narrated or display
    if not era then narrated=narrated:gsub("([:;])([%(%)%[%]])","%1 %2") end
    if skip then self:PlayMessage(narrated)
    elseif self.queuedNarration then table.insert(self.queuedNarration,narrated)
    else
        self.queuedNarration={narrated}
        C_Timer.After(.25,function()
            self:PlayMessage(table.concat(self.queuedNarration,". "))
            self.queuedNarration=nil
        end)
    end
    TextToSpeechFrame_DisplaySilentSystemMessage(display)
end
function M:SpeakConfirmationSkipQueue(display,narrated) self:SpeakConfirmation(display,narrated,true) end

bind("TextToSpeechCommands",M)
bind("CAACommands",M)
if CAACommands.Init==M.Init then
    CAACommands:Init()
    CAACommands:SetHelpOverviewText(CAA_HELP_OVERVIEW,CAA_HELP_OVERVIEW_NARRATED)
end

local F={}
local types,settings=Enum.TtsVoiceType,Enum.TtsBoolSetting
function F.TextToSpeechFrame_SetChatTypeEnabled(kind,on)
    if kind then C_TTSSettings.SetChatTypeEnabled(kind,on); return on end
end
function F.TextToSpeechFrame_GetChatTypeEnabled(kind)
    return kind and C_TTSSettings.GetChatTypeEnabled(kind) or false
end
function F.TextToSpeechFrame_ToggleChatTypeEnabled(kind)
    return TextToSpeechFrame_SetChatTypeEnabled(kind,not TextToSpeechFrame_GetChatTypeEnabled(kind))
end
function F.TextToSpeechFrame_ToggleChannelEnabled(info)
    return TextToSpeechFrame_SetChannelEnabled(info,not C_TTSSettings.GetChannelEnabled(info))
end
function F.TextToSpeechFrame_DisplaySilentSystemMessage(text)
    local enabled=TextToSpeechFrame_GetChatTypeEnabled("SYSTEM")
    TextToSpeechFrame_SetChatTypeEnabled("SYSTEM",false)
    ChatFrameUtil.DisplaySystemMessageInPrimary(text)
    TextToSpeechFrame_SetChatTypeEnabled("SYSTEM",enabled)
end
function F.TextToSpeech_IsSelectedVoice(voice,kind)
    local selected=voice and TextToSpeech_GetSelectedVoice(kind)
    return selected and selected.voiceID==voice.voiceID or false
end
function F.TextToSpeech_SetSelectedVoice(voice,kind)
    C_TTSSettings.SetVoiceOption(kind,voice.voiceID)
end
function F.TextToSpeech_SetVoice(id,kind)
    local voices=C_VoiceChat.GetTtsVoices()
    local selected=TextToSpeech_GetSelectedVoice(kind)
    id=tonumber(id)
    local nextVoice
    for i,voice in ipairs(voices) do
        if id and voice.voiceID==id then nextVoice=voice; break end
        if not id and selected and voice.name==selected.name then nextVoice=voices[i+1]; break end
    end
    if not id then nextVoice=nextVoice or voices[1] end
    if nextVoice then
        TextToSpeech_SetSelectedVoice(nextVoice,kind)
        return TextToSpeech_GetSelectedVoice(kind)
    end
end
function F.TextToSpeech_PlaySample(kind)
    local voice=TextToSpeech_GetSelectedVoice(kind)
    if voice then TextToSpeech_Speak(TEXT_TO_SPEECH_SAMPLE_TEXT,voice) end
end
local last,time
function F.TextToSpeechFrame_PlayMessage(frame,text,id,ignoreType,ignoreSound)
    local kind=id and C_ChatInfo.GetChatTypeName(id) or "SYSTEM"
    if not ignoreType and kind~="CHANNEL" and kind~="COMMUNITIES_CHANNEL" and
        not TextToSpeechFrame_GetChatTypeEnabled(kind) and not TextToSpeechFrame_GetChatTypeEnabled(ChatTypeGroupInverted[kind]) then return end
    if not text or text=="" then return end
    local now=GetTime()
    if last and now==time and (text:sub(-#last)==last or last:sub(-#text)==text) then return end
    last,time=text,now
    local voice=TextToSpeech_GetSelectedVoice(types.Standard)
    if kind=="SYSTEM" and C_TTSSettings.GetSetting(settings.AlternateSystemVoice) then
        voice=TextToSpeech_GetSelectedVoice(types.Alternate) or voice
    end
    if not voice then return end
    if not ignoreSound and C_TTSSettings.GetSetting(settings.PlayActivitySoundWhenNotFocused) and not frame:IsShown() then
        PlaySound(SOUNDKIT.UI_VOICECHAT_TTSACTIVITY)
    end
    TextToSpeech_Speak(text,voice)
end
function F.TextToSpeechFrame_PlayCooldownAlertMessage(_,text,overlap)
    local voice=TextToSpeech_GetSelectedVoice(types.Standard)
    if voice then TextToSpeech_Speak(text,voice,true,overlap) end
end
function F.TextToSpeechFrame_AddMessageObserver(frame,text,_,_,_,id)
    if id and C_ChatInfo.GetChatTypeName(id)=="SYSTEM" and GetCVarBool("textToSpeech") then
        TextToSpeechFrame_PlayMessage(frame,text,id)
    end
end
bind(nil,F)

local c=TextToSpeechCommands
if c.Init~=M.Init then return end
c:Init()
c:SetHelpOverviewText(TEXTTOSPEECH_HELP_OVERVIEW)
local function register(key,fn,option,rangeFn)
    local name=rawget(_G,"SLASH_TEXTTOSPEECH_"..key)
    if name then c:AddCommand(name,fn,option,rawget(_G,"SLASH_TEXTTOSPEECH_HELP_"..key),nil,nil,nil,rangeFn) end
end
local function confirm(cmd,label,on)
    local fmt=on and SLASH_TEXTTOSPEECH_CONFIRMATION_ENABLED or SLASH_TEXTTOSPEECH_CONFIRMATION_DISABLED
    cmd:GetCommands():SpeakConfirmation(fmt:format(label))
    return true
end
c:AddCommand("",function(cmd)
    local on=not GetCVarBool("textToSpeech")
    SetCVar("textToSpeech",on)
    return confirm(cmd,TEXT_TO_SPEECH,on)
end)
local function toggleOption(cmd)
    local enabled=not C_TTSSettings.GetSetting(cmd.option)
    C_TTSSettings.SetSetting(cmd.option,enabled)
    return confirm(cmd,cmd.cmdName,enabled)
end
for key,option in pairs({PLAYLINE=settings.PlaySoundSeparatingChatLineBreaks,PLAYACTIVITY=settings.PlayActivitySoundWhenNotFocused,
    SAYNAME=settings.AddCharacterNameToSpeech,ALTSYSTEMVOICE=settings.AlternateSystemVoice,MYMESSAGES=settings.NarrateMyMessages}) do
    register(key,toggleOption,option)
end
local function toggleChat(cmd)
    return confirm(cmd,cmd.cmdName,TextToSpeechFrame_ToggleChatTypeEnabled(cmd.option))
end
for _,kind in ipairs({"SYSTEM","EMOTE","WHISPER","SAY","YELL","PARTY","GUILD","RAID","RAID_WARNING",
    "ACHIEVEMENT","LOOT","CURRENCY","MONEY","PING"}) do register(kind,toggleChat,kind) end
for key,kind in pairs({CREATURE_SAY="MONSTER_SAY",CREATURE_YELL="MONSTER_YELL",CREATURE_WHISPER="MONSTER_WHISPER",
    CREATURE_EMOTE="MONSTER_EMOTE",BOSS_WHISPER="RAID_BOSS_WHISPER",BOSS_EMOTE="RAID_BOSS_EMOTE",
    PARTYLEADER="PARTY_LEADER",GUILDLEADER="OFFICER",GUILD_ANNOUNCE="GUILD_ACHIEVEMENT",RAIDLEADER="RAID_LEADER",
    INSTANCELEADER="INSTANCE_CHAT_LEADER",INSTANCE="INSTANCE_CHAT",BLIZZARD="BN_WHISPER"}) do register(key,toggleChat,kind) end
register("CHANNEL",function(cmd,arg)
    local info=ChatFrameUtil.GetFullChannelInfo(arg)
    if not info then return false end
    return confirm(cmd,info.humanReadableName or info.name,TextToSpeechFrame_ToggleChannelEnabled(info))
end)
register("HELP",function(cmd,arg)
    local commands=cmd:GetCommands()
    local topic=arg~="" and commands:GetCommand(arg)
    if topic then commands:ShowCommandHelp(topic) else commands:ShowUsage() end
    return true
end)
-- Fixtures can supply the voice list after client construction.
local function voiceRange()
    local min,max=math.huge,-math.huge
    for _,v in pairs(C_VoiceChat.GetTtsVoices()) do min,max=math.min(min,v.voiceID),math.max(max,v.voiceID) end
    return min,max
end
for prefix,kind in pairs({[""]=types.Standard,ALT=types.Alternate}) do
    register(prefix.."VOICE",function(cmd,arg)
        local voice=TextToSpeech_SetVoice(arg,kind)
        if not voice then return false end
        cmd:GetCommands():SpeakConfirmation(_G["SLASH_TEXTTOSPEECH_"..prefix.."VOICE_CHANGED_CONFIRMATION"]:format(voice.name))
        return true
    end,nil,voiceRange)
    register(prefix.."SAMPLE",function() TextToSpeech_PlaySample(kind); return true end)
end
register("STOP",function() TextToSpeech_StopAll(); return true end)
