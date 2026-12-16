-- Blizzard_ChatFrame/Shared/TextToSpeechFrame and Blizzard_Channels/VoiceUtils.
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=t==_G and key or name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_speechcontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local F={}
bind("TTSSettingsSliderMixin",{
    GetBaseSliderSize=function() return 200,17 end,
    OnTextScaleUpdated=function(self,scale)
        self.Slider:SetWidth(self:GetBaseSliderSize()*scale)
        self:MarkDirty()
    end,
})
local function bounds(key)
    local prefix="TEXTTOSPEECH_"..key:upper()
    return _G[prefix.."_MIN"],_G[prefix.."_MAX"]
end
local sliders={"Rate","Volume"}
for _,key in ipairs(sliders) do
    local control="Adjust"..key.."Slider"
    F["TextToSpeech_Set"..key]=function(self,value)
        local lo,hi=bounds(key)
        value=tonumber(value)
        if not (value and value>=lo and value<=hi) then return false end
        self.PanelContainer[control].Slider:SetValue(value)
        return true
    end
    F["TextToSpeechFrame"..control.."_OnLoad"]=function(self)
        local slider,value=self.Slider,C_TTSSettings["GetSpeech"..key]()
        self.Low:SetText(key=="Rate" and SLOW or "")
        self.High:SetText(key=="Rate" and FAST or FormatPercentage(value/100,true))
        self.Text:SetText(_G["TEXT_TO_SPEECH_ADJUST_"..key:upper()])
        slider:SetSize(self:GetBaseSliderSize())
        slider:SetMinMaxValues(bounds(key))
        slider:SetValueStep(1)
        slider:SetObeyStepOnDrag(true)
        slider:SetValue(value)
        slider:SetScript("OnValueChanged",function(_,v)
            C_TTSSettings["SetSpeech"..key](v)
            if key=="Volume" then self.High:SetText(FormatPercentage(v/100,true)) end
        end)
        self:MarkDirty()
    end
end
function F.TextToSpeechFrame_UpdateSliders(self)
    for _,key in ipairs(sliders) do
        self.PanelContainer["Adjust"..key.."Slider"].Slider:SetValue(C_TTSSettings["GetSpeech"..key]())
    end
end
local options={
    {"PlaySoundSeparatingChatLinesCheckButton","PlaySoundSeparatingChatLineBreaks","PLAY_LINE_BREAK_SOUND"},
    {"PlayActivitySoundWhenNotFocusedCheckButton","PlayActivitySoundWhenNotFocused","PLAY_ACTIVITY_SOUND"},
    {"AddCharacterNameToSpeechCheckButton","AddCharacterNameToSpeech","ADD_CHARACTER_NAME"},
    {"NarrateMyMessagesCheckButton","NarrateMyMessages","NARRATE_MY_MESSAGES"},
}
local function checkSound() PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
for _,o in ipairs(options) do
    F[o[1].."_OnLoad"]=function(self) self.text:SetText(_G["TEXT_TO_SPEECH_"..o[3]]) end
    F[o[1].."_OnClick"]=function(self)
        checkSound()
        C_TTSSettings.SetSetting(Enum.TtsBoolSetting[o[2]],self:GetChecked())
    end
end
function F.TextToSpeechChatTypeCheckButton_OnClick(self)
    checkSound()
    TextToSpeechFrame_SetChatTypeEnabled(self.type,self:GetChecked())
    if self.type=="SYSTEM" then TextToSpeechFrame_Update(TextToSpeechFrame) end
end
function F.TextToSpeechFrame_UpdateMessageCheckboxes(frame)
    for i,kind in ipairs(frame.checkBoxTable or {}) do
        local b=_G[frame:GetName().."Checkbox"..i]
        if b then b:SetChecked(TextToSpeechFrame_GetChatTypeEnabled(kind)) end
    end
end
function F.TextToSpeechFrame_UpdateCheckboxLayout(frame,scale)
    local top,height=frame:GetTop(),0
    scale=scale or TextSizeManager:GetScale()
    for i,b in ipairs(frame.checkBoxes) do
        b:ClearAllPoints()
        if i==15 and scale<=1 then
            b:SetPoint("TOP",frame.SubTitle,"BOTTOM",0,-8)
            b:SetPoint("LEFT",frame,"CENTER",0,0)
        else
            b:SetPoint("TOPLEFT",frame.checkBoxes[i-1] or frame.SubTitle,"BOTTOMLEFT",0,i==1 and -8 or 4)
        end
        height=math.max(height,top-b:GetBottom())
    end
    frame:SetHeight(height)
end
function F.TextToSpeechFrame_CreateCheckboxes(frame,types,template)
    frame.checkBoxTable,frame.checkBoxes=types,{}
    for i,kind in ipairs(types) do
        local name=frame:GetName().."Checkbox"..i
        local b=_G[name]
        if not b then
            b=CreateFrame("CheckButton",name,frame,template)
            b:SetID(i)
            frame.checkBoxes[#frame.checkBoxes+1]=b
        end
        b.type=kind
        b:SetChecked(TextToSpeechFrame_GetChatTypeEnabled(kind))
        b.text=b.text or b:CreateFontString(nil,"ARTWORK","UserScaledFontGameHighlight")
        b.text:SetWidth(0)
        b.text:SetText((kind=="LOOT" or kind=="MONEY") and _G[kind.."_TTS_LABEL"] or _G[kind] or kind)
        b.text:SetVertexColor(GetMessageTypeColor(kind))
        b.text:SetMaxLines(1)
    end
    TextToSpeechFrame_UpdateCheckboxLayout(frame)
end
local channels=Enum.ChatChannelType
function F.IsPublicVoiceChannel(channel) return channel and channel.channelType==channels.PublicParty end
function F.Voice_GetChatChannelType(kind)
    return kind==channels.DiscordParty and channels.PrivateParty or kind
end
local function group(channel)
    local kind=channel.channelType
    if not era then kind=Voice_GetChatChannelType(kind) end
    if kind==channels.PublicParty then return "INSTANCE" end
    if kind==channels.PrivateParty then return IsChatChannelRaid(kind) and "RAID" or "PARTY" end
end
function F.Voice_GetChatInfoForChannelType(channel)
    local kind=group(channel)
    if kind then return ChatTypeInfo[kind=="INSTANCE" and "INSTANCE_CHAT" or kind] end
end
function F.Voice_GetChannelActivatePrompt(channel)
    local kind=group(channel)
    if kind then return _G["VOICE_CHAT_PROMPT_CHANNEL_ACTIVATE_"..kind] end
end
function F.Voice_GetChannelActivatedNotification(channel)
    if channel.channelType==channels.Communities then
        return VOICE_CHAT_NOTIFICATION_CHANNEL_ACTIVATED_CUSTOM_NAME:format(ChatFrameUtil.GetCommunityAndStreamName(channel.clubId,channel.streamId))
    end
    local kind=group(channel)
    if kind then return _G["VOICE_CHAT_NOTIFICATION_CHANNEL_ACTIVATED_"..kind] end
end
local function color(channel)
    if channel then
        local info=Voice_GetChatInfoForChannelType(channel)
        if info then return ChatFrameUtil.GetChannelColor(info) end
        if channel.channelType==channels.Communities then
            return ChatFrameUtil.GetCommunitiesChannelColor(channel.clubId,channel.streamId)
        end
    end
    return DEFAULT_CHAT_CHANNEL_COLOR:GetRGB()
end
local function hex(r,g,b) return CreateColor(r,g,b,1):GenerateHexColor() end
function F.Voice_FormatTextForChannel(channel,text) return WrapTextInColorCode(text,hex(color(channel))) end
function F.Voice_FormatTextForChannelID(id,text) return Voice_FormatTextForChannel(C_VoiceChat.GetChannel(id),text) end
function F.Voice_FormatChannelNotification(channel,format)
    return format:format(hex(Voice_GetVoiceChannelNotificationColor(channel.channelID)))
end
function F.Voice_GetCommunicationModeNotification()
    local mode=C_VoiceChat.GetCommunicationMode()
    if mode==Enum.CommunicationMode.OpenMic then return VOICE_CHAT_NOTIFICATION_COMMS_MODE_VOICE_ACTIVATED end
    if mode~=Enum.CommunicationMode.PushToTalk then return "" end
    local keys=C_VoiceChat.GetPushToTalkBinding()
    if not keys then return VOICE_CHAT_NOTIFICATION_COMMS_MODE_PTT_UNBOUND end
    return VOICE_CHAT_NOTIFICATION_COMMS_MODE_PTT:format(GetBindingText(CreateKeyChordStringFromTable(keys)))
end
local codes=Enum.VoiceChatStatusCode
local errors={
    TooManyRequests="TOO_MANY_REQUESTS", ChannelNameTooShort="CHANNEL_NAME_TOO_SHORT",
    ChannelNameTooLong="CHANNEL_NAME_TOO_LONG", ChannelAlreadyExists="CHANNEL_ALREADY_EXISTS",
    TargetNotFound="TARGET_NOT_FOUND", ProxyConnectionTimeOut="SERVICE_LOST",
    ProxyConnectionUnexpectedDisconnect="SERVICE_LOST", UnableToLaunchProxy="GENERIC_UNABLE_TO_CONNECT",
    ProxyConnectionUnableToConnect="GENERIC_UNABLE_TO_CONNECT", PlayerSilenced="PLAYER_SILENCED",
    PlayerVoiceChatParentalDisabled="PARENTAL_DISABLE_ALL", Disabled="DISABLED",
}
function F.Voice_GetGameErrorFromStatusCode(code)
    if code==codes.OperationPending or code==codes.ClientAlreadyLoggedIn or code==codes.AlreadyInChannel then return false end
    for key,suffix in pairs(errors) do
        if codes[key]==code then return _G["LE_GAME_ERR_VOICE_CHAT_"..suffix] end
    end
    return nil
end
function F.Voice_GetGameErrorStringFromStatusCode(code)
    local id=Voice_GetGameErrorFromStatusCode(code)
    if id==false then return VOICE_CHAT_ERROR_CODE_FORMATTER:format(code) end
    if id then
        local text=GetGameMessageInfo(id)
        if text then return _G[text]..VOICE_CHAT_ERROR_CODE_FORMATTER:format(code) end
    end
end
function F.Voice_GetGameAlertStringFromStatusCode(code)
    if code==codes.Disabled or code==codes.PlayerVoiceChatParentalDisabled then return nil end
    return Voice_GetGameErrorStringFromStatusCode(code)
end

local events={"PLAYER_ENTERING_WORLD","VARIABLES_LOADED","ADDON_LOADED"}
local scaleEvent="TextSizeManager.OnTextScaleUpdated"
local function watchScale(frame,callback)
    EventRegistry:RegisterCallback(scaleEvent,function(_,scale) callback(frame,scale) end,frame)
    callback(frame,TextSizeManager:GetScale())
end
function F.TextToSpeechFrame_OnHide(self) EventRegistry:UnregisterCallback(scaleEvent,self) end
function F.TextToSpeechFrame_OnShow(self)
    EventRegistry:RegisterCallback(scaleEvent,function(_,scale) TextToSpeechFrame_UpdateElementsForTextScale(self,scale) end,self)
    TextToSpeechFrame_Update(self)
    TextToSpeechFrame_UpdateElementsForTextScale(self,TextSizeManager:GetScale())
end
function F.TextToSpeechFrame_Show() TextToSpeechFrame:SetShown(not TextToSpeechFrame:IsShown()) end
function F.ToggleTextToSpeechFrame()
    if ChatConfigFrame:IsShown() then HideUIPanel(ChatConfigFrame) return false end
    ShowUIPanel(ChatConfigFrame)
    ChatConfigFrameChatTabManager:UpdateSelection(VOICE_WINDOW_ID)
    return true
end
function F.TextToSpeechFrame_SetToDefaults()
    C_TTSSettings.SetDefaultSettings()
    TextToSpeechFrame_Update(TextToSpeechFrame)
end
function F.TextToSpeechFrameDefaults_OnClick() StaticPopup_Show("CONFIRM_RESET_TEXTTOSPEECH_SETTINGS") end
function F.TextToSpeechFrame_OnLoad(self)
    self.loaded,self.loadedEvents=false,{}
    FrameUtil.RegisterFrameForEvents(self,events)
    local p=self.PanelContainer
    p.TtsVoiceDropdown:SetWidth(200)
    p.TtsVoiceAlternateDropdown:SetWidth(200)
    local b=p.UseAlternateVoiceForSystemMessagesCheckButton
    b.text:SetText(TEXT_TO_SPEECH_ALTERNATE_SYSTEM_VOICE)
    b:SetScript("OnClick",function(button)
        checkSound()
        C_TTSSettings.SetSetting(Enum.TtsBoolSetting.AlternateSystemVoice,button:GetChecked())
        TextToSpeechFrame_UpdateAlternate(self)
    end)
    p.PlaySampleButton:SetScript("OnClick",function() TextToSpeech_PlaySample(Enum.TtsVoiceType.Standard) end)
    p.PlaySampleAlternateButton:SetScript("OnClick",function() TextToSpeech_PlaySample(Enum.TtsVoiceType.Alternate) end)
    for _,key in ipairs(sliders) do
        local cmd=key=="Rate" and "SPEED" or "VOLUME"
        TextToSpeechCommands:AddCommand(_G["SLASH_TEXTTOSPEECH_"..cmd],function(command,value)
            if not _G["TextToSpeech_Set"..key](self,value) then return false end
            local label=_G["TEXT_TO_SPEECH_ADJUST_"..key:upper()]
            command:GetCommands():SpeakConfirmation(SLASH_TEXTTOSPEECH_CONFIRMATION:format(label,value))
            return true
        end,nil,_G["SLASH_TEXTTOSPEECH_HELP_"..cmd],nil,bounds(key))
    end
    self:RegisterEvent("VOICE_CHAT_TTS_PLAYBACK_FAILED")
    self:RegisterEvent("VOICE_CHAT_TTS_PLAYBACK_FINISHED")
end
local function setup(dropdown,kind)
    dropdown:SetupMenu(function(_,root)
        for _,voice in ipairs(C_VoiceChat.GetTtsVoices()) do
            local radio=root:CreateRadio(voice.name,function(v) return TextToSpeech_IsSelectedVoice(v,kind) end,
                function(v) TextToSpeech_SetSelectedVoice(v,kind) end,voice)
            radio:AddInitializer(function(b)
                b.fontString:SetFontObject(UserScaledFontGameHighlight)
                b.fontString:SetText(voice.name)
                b:SetHeight(b.fontString:GetStringHeight()+2*TextSizeManager:GetScale())
            end)
        end
        root:SetScrollMode(200)
    end)
end
function F.TextToSpeechFrame_SetupVoiceDropdown(self)
    setup(self.PanelContainer.TtsVoiceDropdown,Enum.TtsVoiceType.Standard)
end
function F.TextToSpeechFrame_SetupAlternateVoiceDropdown(self)
    setup(self.PanelContainer.TtsVoiceAlternateDropdown,Enum.TtsVoiceType.Alternate)
end
local defaults={playSoundSeparatingChatLineBreaks=true,addCharacterNameToSpeech=true,playActivitySoundWhenNotFocused=true,
    ttsVoiceOptionStandardDefault=0,ttsVoiceOptionAlternateDefault=1,alternateSystemVoice=true,narrateMyMessages=false,
    speechRate=0,speechVolume=100,enabledChatTypes={},enabledChannelTypes={}}
for kind in ("EMOTE SYSTEM WHISPER SAY YELL PARTY_LEADER PARTY OFFICER GUILD GUILD_ACHIEVEMENT ACHIEVEMENT RAID_LEADER RAID RAID_WARNING INSTANCE_CHAT_LEADER INSTANCE_CHAT BN_WHISPER PING"):gmatch("%S+") do
    defaults.enabledChatTypes["CHAT_MSG_"..kind]=true
end
function F.TextToSpeechFrame_LoadLegacySettings()
    local cfg=TEXTTOSPEECH_CONFIG
    if not cfg then return end
    local old=GetCVarBool("TTSUseCharacterSettings")
    SetCVar("TTSUseCharacterSettings",true)
    C_TTSSettings.SetDefaultSettings()
    for _,name in ipairs({"PlayActivitySoundWhenNotFocused","AlternateSystemVoice","AddCharacterNameToSpeech",
        "NarrateMyMessages","PlaySoundSeparatingChatLineBreaks"}) do
        C_TTSSettings.SetSetting(Enum.TtsBoolSetting[name],cfg[name:gsub("^.",string.lower)] or false)
    end
    -- Both clients route numeric legacy selections through the name setter too.
    for _,kind in ipairs({"Standard","Alternate"}) do
        local key="ttsVoiceOption"..kind
        C_TTSSettings.SetVoiceOptionName(Enum.TtsVoiceType[kind],cfg[key] or cfg[key.."Default"] or defaults[key.."Default"])
    end
    C_TTSSettings.SetSpeechRate(cfg.speechRate or 0)
    C_TTSSettings.SetSpeechVolume(cfg.speechVolume or 100)
    for _,kind in ipairs(TEXT_TO_SPEECH_CHAT_TYPES) do
        C_TTSSettings.SetChatTypeEnabled(kind,cfg.enabledChatTypes and cfg.enabledChatTypes["CHAT_MSG_"..kind])
    end
    for key,on in pairs(cfg.enabledChannelTypes or {}) do
        if on then C_TTSSettings.SetChannelKeyEnabled(key,on) end
    end
    SetCVar("TTSUseCharacterSettings",old)
end
function F.TextToSpeechFrame_CheckLoad(self)
    if self.loaded then return end
    for _,event in ipairs(events) do if not self.loadedEvents[event] then return end end
    self.loaded=true
    C_VoiceChat.GetTtsVoices()
    TextToSpeechFrame_SetupVoiceDropdown(self)
    TextToSpeechFrame_SetupAlternateVoiceDropdown(self)
    TextToSpeechFrame_CreateCheckboxes(ChatConfigTextToSpeechMessageSettings,TEXT_TO_SPEECH_CHAT_TYPES,"TextToSpeechChatTypeCheckButtonTemplate")
    if TEXTTOSPEECH_CONFIG and not tCompare(TEXTTOSPEECH_CONFIG,defaults,2) then
        if C_TTSSettings.GetCharacterSettingsSaved() then StaticPopup_Show("TTS_CONFIRM_SAVE_SETTINGS")
        else TextToSpeechFrame_LoadLegacySettings() end
    end
    C_TTSSettings.MarkCharacterSettingsSaved()
    TextToSpeechFrame_Update(self)
end
function F.TextToSpeechFrame_UpdateAlternate(self)
    local p=self.PanelContainer
    p.TtsVoiceAlternateDropdown:GenerateMenu()
    local on=TextToSpeechFrame_GetChatTypeEnabled("SYSTEM")
    local button=p.UseAlternateVoiceForSystemMessagesCheckButton
    button:SetEnabled(on)
    button.text:SetTextColor((on and WHITE_FONT_COLOR or GRAY_FONT_COLOR):GetRGB())
    local enabled=on and C_TTSSettings.GetSetting(Enum.TtsBoolSetting.AlternateSystemVoice)
    p.TtsVoiceAlternateDropdown:SetEnabled(enabled)
    p.PlaySampleAlternateButton:SetEnabled(enabled)
end
function F.TextToSpeechFrame_Update(self)
    local p=self.PanelContainer
    for _,o in ipairs(options) do p[o[1]]:SetChecked(C_TTSSettings.GetSetting(Enum.TtsBoolSetting[o[2]])) end
    p.UseAlternateVoiceForSystemMessagesCheckButton:SetChecked(C_TTSSettings.GetSetting(Enum.TtsBoolSetting.AlternateSystemVoice))
    local m=ChatConfigTextToSpeechMessageSettings
    if m then
        TextToSpeechFrame_UpdateMessageCheckboxes(m)
        m:SetScript("OnShow",function() watchScale(m,TextToSpeechFrame_UpdateCheckboxLayout) end)
        m:SetScript("OnHide",TextToSpeechFrame_OnHide)
    end
    p.TtsVoiceDropdown:GenerateMenu()
    TextToSpeechFrame_UpdateAlternate(self)
    TextToSpeechFrame_UpdateSliders(self)
    ChatConfigTextToSpeechChannelSettings_UpdateCheckboxes()
end
function F.TextToSpeechFrame_UpdateElementsForTextScale(self,scale)
    scale=scale or TextSizeManager:GetScale()
    local p=self.PanelContainer
    local width=scale>1 and 485 or 235
    local last
    for i,o in ipairs(options) do
        local b=p[o[1]]
        b:ClearAllPoints()
        b.text:SetSize(width,0)
        if i==1 then b:SetPoint("TOPLEFT",p,"TOPLEFT",16,-32)
        elseif scale<=1 and i%2==0 then b:SetPoint("LEFT",last.text,"RIGHT",16,0)
        else b:SetPoint("TOPLEFT",scale<=1 and p[options[1][1]] or last,"BOTTOMLEFT",0,-4) end
        last=b
    end
    local alt,sep=p.UseAlternateVoiceForSystemMessagesCheckButton,p.TextToSpeechFrameSeparator
    alt:ClearAllPoints()
    alt.text:SetSize(485,0)
    alt:SetPoint("TOPLEFT",p.PlaySampleButton,"BOTTOMLEFT",0,-20)
    p.MoreVoicesURLContainer.Text:SetWidth(width)
    p.AdjustRateSlider:ClearAllPoints()
    if scale<=1 then p.AdjustRateSlider:SetPoint("TOPRIGHT",sep,"BOTTOMRIGHT",-36,-45)
    else p.AdjustRateSlider:SetPoint("TOPLEFT",p.PlaySampleAlternateButton,"BOTTOMLEFT",-36*scale,-26) end
    sep:ClearAllPoints()
    sep:SetPoint("TOP",p,"TOP",0,last:GetBottom()-p:GetTop()-16)
    sep:SetPoint("LEFT",p,"LEFT",16,0)
    sep:SetPoint("RIGHT",p,"RIGHT",-16,0)
    p.AdjustRateSlider:OnTextScaleUpdated(scale)
    p.AdjustVolumeSlider:OnTextScaleUpdated(scale)
    p.TtsVoiceDropdown:SetScale(scale)
    p.TtsVoiceAlternateDropdown:SetScale(scale)
end
local character={}
function character:OnLoad()
    self.Text:SetText(HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(CHARACTER_SPECIFIC_SETTINGS))
    self.Text:SetFontObject(GameFontNormal)
end
function character:OnShow() self:SetChecked(GetCVarBool("TTSUseCharacterSettings")) end
function character:OnClick()
    local on=self:GetChecked()
    PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    SetCVar("TTSUseCharacterSettings",on)
    TextToSpeechFrame_Update(TextToSpeechFrame)
end
function character:OnEnter()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetText(CHARACTER_SPECIFIC_SETTINGS_TOOLTIP,nil,nil,nil,nil,true)
end
function character:OnHide() GameTooltip_Hide() end
bind("TextToSpeechCharacterSpecificButtonMixin",character)

-- Blizzard_ChatFrame/Shared/TextToSpeech.
bind("SpeechToTextMixin",{OnLoad=function(self)
    SettingsCheckboxControlMixin.OnLoad(self)
    local sub=self.SubTextContainer
    sub:SetPoint("TOPLEFT",self.Checkbox,"TOPRIGHT",0,0)
    sub.SubText:ClearAllPoints()
    sub.SubText:SetPoint("LEFT",self.Checkbox,"RIGHT",8,0)
end})
function F.TextToSpeechButtonFrame_OnLoad(self)
    local system=ChatAlertFrame:AddAutoAnchoredSubSystem(self)
    ChatAlertFrame:SetSubSystemAnchorPriority(system,0)
end
local button={}
function button:OnLoad()
    self:RegisterStateUpdateEvent("VARIABLES_LOADED")
    self:RegisterStateUpdateEvent("CVAR_UPDATE")
    self:AddStateAtlasFallback("chatframe-button-icon-TTS")
    self:SetAccessorFunction(function() return true end)
    self:SetMutatorFunction(self.OnClick)
    self:SetVisibilityQueryFunction(self.IsTextToSpeechEnabled)
    VoiceToggleButtonMixin.OnLoad(self)
    self:UpdateVisibleState()
end
function button:IsTextToSpeechEnabled() return GetCVarBool("textToSpeech") end
function button:ShowHint()
    if not (self.cvarsLoaded and self:IsTextToSpeechEnabled() and HelpTip) then return end
    if GetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_TEXT_TO_SPEECH) then return end
    HelpTip:Show(self,{text=TEXT_TO_SPEECH_TUTORIAL,buttonStyle=HelpTip.ButtonStyle.Close,
        cvarBitfield="closedInfoFrames",bitfieldFlag=LE_FRAME_TUTORIAL_TEXT_TO_SPEECH,
        targetPoint=HelpTip.Point.RightEdgeCenter,offsetX=-2,system="Chat",systemPriority=20})
end
function button:OnEvent(event,...)
    PropertyBindingMixin.OnEvent(self,event,...)
    local key=...
    if event=="VARIABLES_LOADED" then self.cvarsLoaded=true end
    if event=="VARIABLES_LOADED" or event=="CVAR_UPDATE" and (key=="ENABLE_TEXT_TO_SPEECH" or key=="speechToText") then
        TextToSpeechButton:ShowHint()
    end
end
function button:OnClick()
    SetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_TEXT_TO_SPEECH,true)
    if HelpTip then HelpTip:Hide(self,TEXT_TO_SPEECH_TUTORIAL) end
    ToggleTextToSpeechFrame()
    checkSound()
end
function button:OnEnter()
    if self:IsEnabled() then
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip,TEXT_TO_SPEECH_CONFIG)
    elseif self.disabledTooltip then
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:AddLine(self.disabledTooltip,ERROR_COLOR.r,ERROR_COLOR.g,ERROR_COLOR.b)
    else return end
    GameTooltip:Show()
end
function button:OnLeave() GameTooltip:Hide() end
bind("TextToSpeechButtonMixin",button)
bind("_G",F)
