-- Blizzard_ChatFrame/{Classic/ChatConfigFrame_Shared,Mainline/ChatConfigFrame}.lua.
-- The census provides each client's ordered checkboxes, labels and message IDs.
local st, installed, era = ...
if not rawget(_G, "CHAT_CONFIG_CHAT_LEFT") then return end
-- The late source environment writes its own channel lists and tooltips.
-- Keep the buttons and the public rows on the same tables in both modes.
local publicRows = {
    ChatConfigFrame_ReplaceChatConfigLeftTooltips=true, ChatConfigFrame_OnChatDisabledChanged=true,
    CreateChatChannelList=true, CreateChatTextToSpeechChannelList=true, CreateAvailableChatChannelList=true,
    ChatConfigTextToSpeechChannelSettings_UpdateCheckboxes=true, ChatConfigTextToSpeechChannelSettings_OnShow=true,
    ChatConfigChannelSettings_UpdateCheckboxes=true, ChatConfigChannelSettings_OnShow=true,
    ChatConfigChannelSettings_MoveChannelDown=true, ChatConfigChannelSettings_MoveChannelUp=true,
}
local function bind(target, key, path, fn)
    local generated = st.generated[path] and target[key] == st.generated[path]
    if generated or (publicRows[path] and st.installedFrom[path] == "blizzard-ui") then
        target[key] = fn
        st.generated[path], st.installedFrom[path] = nil, "fake_chatconfig.lua"
        if generated then installed[#installed + 1] = path end
    end
end
local function disabled()
    if era then return not C_SocialRestrictions.IsMuted() and C_SocialRestrictions.IsChatDisabled() end
    return not C_SocialRestrictions.CanReceiveChat()
end
local defs = {}
function defs.IsListeningForMessageType(group)
    return FCF_GetCurrentChatFrame():ContainsMessageGroup(group)
end
function defs.ToggleChatMessageGroup(checked, group)
    local frame = FCF_GetCurrentChatFrame()
    if checked then frame:AddMessageGroup(group) else frame:RemoveMessageGroup(group) end
end
local panels = {
    {"ChatConfigChatSettingsLeft", "CHAT_CONFIG_CHAT_LEFT", "PLAYER_MESSAGES"},
    {"ChatConfigOtherSettingsCombat", "CHAT_CONFIG_OTHER_COMBAT", "COMBAT"},
    {"ChatConfigOtherSettingsPVP", "CHAT_CONFIG_OTHER_PVP", "PVP"},
    {"ChatConfigOtherSettingsSystem", "CHAT_CONFIG_OTHER_SYSTEM", "OTHER"},
    {"ChatConfigOtherSettingsCreature", "CHAT_CONFIG_CHAT_CREATURE_LEFT", "CREATURE_MESSAGES"},
}
for _, panel in ipairs(panels) do
    for index, row in ipairs(_G[panel[2]]) do
        -- Battleground rows use BG_SYSTEM_* for colors and BG_* for subscriptions.
        local group, prefix = row.type:gsub("^BG_SYSTEM_", "BG_"), panel[2] .. ".#" .. index .. "."
        bind(row, "checked", prefix .. "checked", function() return IsListeningForMessageType(group) end)
        bind(row, "disabled", prefix .. "disabled", disabled)
        bind(row, "func", prefix .. "func", function(_, checked)
            ToggleChatMessageGroup(checked, group)
            if group == "VOICE_TEXT" then
                local frame = FCF_GetCurrentChatFrame()
                if checked then
                    frame:RegisterEvent("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED")
                    ChatFrameUtil.DisplaySystemMessage(frame, SPEECH_TO_TEXT_HEADER)
                else frame:UnregisterEvent("VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED") end
            end
        end)
    end
end
function defs.FCF_StripChatMsg(name)
    return name:sub(1, 8) == "CHAT_MSG" and name:sub(10) or name
end
function defs.IsTypeAdditionalChatColor(name) return ChatAdditionalColors[FCF_StripChatMsg(name)] ~= nil end
function defs.GetChatAdditionalColor(name)
    local info = ChatAdditionalColors[FCF_StripChatMsg(name)]
    return info.r, info.g, info.b
end
function defs.GetMessageTypeColor(name)
    local group = ChatTypeGroup[name]
    local key = FCF_StripChatMsg(group and group[1] or name)
    local info = ChatTypeInfo[key]
    if not info and not era then info = ChatAdditionalColors[key] end
    if info then return info.r, info.g, info.b, group end
end
local function byClass(info)
    if era then return info.colorNameByClass end
    return ChatFrameUtil.ShouldColorChatByClass(info)
end
function defs.IsClassColoringMessageType(name)
    local group = ChatTypeGroup[name]
    if not group then return ChatTypeInfo[name] and byClass(ChatTypeInfo[name]) end
    for _, event in pairs(group) do
        local info = ChatTypeInfo[event:sub(10)]
        if info and byClass(info) then return true end
    end
    return false
end
function defs.ColorClassesCheckbox_OnClick(self, checked) ToggleChatColorNamesByClassGroup(checked, self:GetParent().type) end
function defs.UpdateColorClassCheckboxes(name, value)
    local box = _G[name .. "ColorClasses"]
    if box then
        box:SetShown(not value.isBlank)
        box:SetChecked(IsClassColoringMessageType(value.type))
    end
end
function defs.HideClassColors(value, name)
    local box = _G[name .. "ColorClasses"]
    if box and (value.noClassColor or value.isBlank) then box:Hide() end
end

local function evaluate(value)
    if type(value) == "function" then return value() end
    return value
end
local function click(self)
    local checked = self:GetChecked()
    if self.func then self.func(self, checked) end
    ChatConfigFrame_PlayCheckboxSound(checked)
end
function defs.ChatConfigBaseCheckButton_MouseUp()
    if disabled() and IsShiftKeyDown() then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        Settings.OpenToCategory(Settings.SOCIAL_CATEGORY_ID)
    end
end
function defs.ChatConfig_CreateCheckboxes(frame, rows, template, title)
    local prefix = frame:GetName() .. "Checkbox"
    frame.checkBoxTable = rows
    if title then _G[frame:GetName() .. "Title"]:SetText(title) end
    for i, row in ipairs(rows) do
        local name = prefix .. i
        local base = _G[name] or CreateFrame("Frame", name, frame, template)
        base:SetID(i)
        base.type = row.type
        if i == 1 then base:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
        else base:SetPoint("TOPLEFT", prefix .. (i-1), "BOTTOMLEFT", 0, 0) end
        local text = evaluate(row.text) or _G[row.type]
        local label, check = _G[name .. "CheckText"], _G[name .. "Check"]
        label:SetText(text)
        label:SetMaxLines(1)
        check:SetID(i)
        check.func, check.tooltip = row.func, row.tooltip
        check:SetScript("OnClick", click)
        if era then
            HideClassColors(row, name)
            local color = _G[name .. "ColorClasses"]
            if color then color:SetScript("OnClick", function(self) ColorClassesCheckbox_OnClick(self, self:GetChecked()) end) end
        else
            base.BlankText:SetText(text)
            base.BlankText:SetMaxLines(1)
            check.onEnterCallback, check.onLeaveCallback = row.onEnterCallback, row.onLeaveCallback
            check:SetScript("OnMouseUp", ChatConfigBaseCheckButton_MouseUp)
        end
        if row.maxWidth then
            label:SetWidth(0)
            if label:GetWidth() > row.maxWidth then
                label:SetWidth(row.maxWidth)
                check.tooltip, check.tooltipStyle = text, 0
            end
        end
    end
    for i = #rows + 1, Constants.ChatFrameConstants.MaxChatChannels do
        local base = _G[prefix .. i]
        if base then base:Hide() end
    end
    local first = _G[prefix .. "1"]
    if #rows > 0 then frame:SetSize(first:GetWidth()+8, #rows*first:GetHeight()+8) end
    frame:SetShown(#rows > 0)
end
function defs.ChatConfig_UpdateCheckboxes(frame)
    if not FCF_GetCurrentChatFrame() then return end
    local prefix, rows = frame:GetName() .. "Checkbox", frame.checkBoxTable
    local count, height = 0, 0
    for i, row in ipairs(rows) do
        local name = prefix .. i
        local base, check = _G[name], _G[name .. "Check"]
        if check then
            if i == 1 then height = base:GetHeight() end
            check:SetShown(not row.isBlank)
            if not era then base.BlankText:SetShown(not not row.isBlank) end
            if not row.isBlank then check:SetChecked(evaluate(row.checked)) end
            check:SetEnabled(not evaluate(row.disabled))
            check.tooltip = row.tooltip
            local shown = not evaluate(row.hidden)
            base:SetShown(shown)
            if shown then count = i end
            if type(row.text) == "function" then _G[name .. "CheckText"]:SetText(row.text()) end
            if era then UpdateColorClassCheckboxes(name, row) end
            local swatch = _G[name .. "ColorSwatch"]
            if swatch then
                swatch:SetShown(not row.isBlank)
                if not row.isBlank then
                    local r,g,b = GetMessageTypeColor(row.type)
                    swatch.Color:SetVertexColor(r,g,b)
                    swatch.type = row.type
                end
            end
        end
    end
    frame:SetHeight(count*height+8)
    local i = #rows + 1
    while _G[prefix .. i] do _G[prefix .. i]:Hide(); i = i + 1 end
end
function defs.ChatConfigFrame_ReplaceChatConfigLeftTooltips(off)
    local tip = off and RESTRICT_CHAT_CONFIG_TOOLTIP:format(RESTRICT_CHAT_CONFIG_ENABLE)
    for _, row in pairs(CHAT_CONFIG_CHAT_LEFT) do
        if not off then row.tooltip = nil
        elseif row.disabled ~= nil then row.tooltip = tip end
    end
end
function defs.ChatConfigFrame_OnChatDisabledChanged(off)
    ChatConfigFrame_ReplaceChatConfigLeftTooltips(off)
    ChatConfig_UpdateCheckboxes(ChatConfigChatSettingsLeft)
    if off then C_Club.UnfocusAllStreams(true) else C_Club.FocusCommunityStreams() end
    EventRegistry:TriggerEvent("AccountInfo.ChatDisabled", off)
end
function defs.ChatConfigFrameToggleChatButton_OnClick()
    if not C_SocialRestrictions.IsChatDisabled() then StaticPopup_Show("CHAT_CONFIG_DISABLE_CHAT")
    else
        C_SocialRestrictions.SetChatDisabled(false)
        ChatConfigFrame_OnChatDisabledChanged(false)
    end
end
function defs.ChatConfigFrameToggleChatButton_UpdateAccountChatDisabled(off)
    local button = ChatConfigFrame.ToggleChatButton
    button:SetText(off and RESTRICT_CHAT_CONFIG_ENABLE or RESTRICT_CHAT_CONFIG_DISABLE)
    button:SetWidth(button:GetTextWidth()+31)
end
function defs.ChatConfigFrameDefaultButton_OnClick() FCF_ResetAllWindows() end
function defs.ChatConfigFrameRedockButton_OnClick() FCF_RedockAllWindows() end
function defs.ChatConfigFrameRedockButton_OnLoad(button) button:SetWidth(button:GetTextWidth()+31) end
local function defaults(tts)
    TextToSpeechDefaultButton:SetShown(tts)
    TextToSpeechDefaultButton:SetWidth(TextToSpeechDefaultButton.Text:GetWidth()+32)
    TextToSpeechCharacterSpecificButton:SetPoint("LEFT", TextToSpeechDefaultButton, "RIGHT", 5, 0)
    TextToSpeechCharacterSpecificButton:SetShown(tts)
    CombatLogDefaultButton:Hide()
    ChatConfigFrame.DefaultButton:SetShown(not tts)
    ChatConfigFrame.RedockButton:SetShown(not tts)
    if era then ChatConfigFrame.ToggleChatButton:SetShown(not tts and not C_SocialRestrictions.IsMuted()) end
end
function defs.ChatConfigChatSettings_UpdateCheckboxes() ChatConfig_UpdateCheckboxes(ChatConfigChatSettingsLeft) end
function defs.ChatConfigChatSettings_OnShow()
    defs.ChatConfigChatSettings_UpdateCheckboxes()
    defaults(false)
end
local function createRows(frame, rows, template, title, suffix)
    local prefix = frame:GetName() .. suffix
    if title then _G[frame:GetName() .. "Title"]:SetText(title) end
    for i, row in ipairs(rows) do
        local name = prefix .. i
        local base = _G[name] or CreateFrame("Frame", name, frame, template)
        if i == 1 then base:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
        else base:SetPoint("TOPLEFT", prefix .. (i-1), "BOTTOMLEFT", 0, 0) end
        local label = _G[name .. "Text"]
        label:SetText(row.text or _G[row.type])
        if suffix == "Box" then
            base:SetID(i)
            base.type = row.type
            if row.buttonText then base.Button:SetText(row.buttonText) end
            if row.buttonFunc then base.Button:SetScript("OnClick", row.buttonFunc) end
            label:SetMaxLines(1)
            if row.maxWidth and label:GetWidth() > row.maxWidth then label:SetWidth(row.maxWidth) end
            base:Show()
        end
    end
    local first = _G[prefix .. "1"]
    if #rows > 0 then frame:SetSize(first:GetWidth()+8, #rows*first:GetHeight()+8) end
end
function defs.ChatConfig_CreateBoxes(frame, rows, template, title)
    frame.boxTable = rows
    createRows(frame, rows, template, title, "Box")
    for i = #rows+1, Constants.ChatFrameConstants.MaxChatChannels do
        local base = _G[frame:GetName() .. "Box" .. i]
        if base then base:Hide() end
    end
    frame:SetShown(#rows > 0)
end
function defs.ChatConfig_CreateColorSwatches(frame, rows, template, title)
    frame.swatchTable = rows
    createRows(frame, rows, template, title, "Swatch")
end
function defs.GetChatUnitColor(name)
    local color = CHATCONFIG_SELECTED_FILTER.colors.unitColoring[_G[name]]
    return color.r, color.g, color.b
end
function defs.ChatConfig_UpdateSwatches(frame)
    if not FCF_GetCurrentChatFrame() then return end
    for i, row in ipairs(frame.swatchTable) do
        local name = frame:GetName() .. "Swatch" .. i .. "ColorSwatch"
        if _G[name] then
            local getColor = not era and IsTypeAdditionalChatColor(row.type) and GetChatAdditionalColor or GetChatUnitColor
            _G[name .. "NormalTexture"]:SetVertexColor(getColor(row.type))
            _G[name].type = row.type
        end
    end
end
function defs.ChatConfigOtherSettings_UpdateCheckboxes()
    for i = 2, #panels do ChatConfig_UpdateCheckboxes(_G[panels[i][1]]) end
    if not era then ChatConfig_UpdateSwatches(ChatConfigOtherSettingsAdditionalColors) end
end
function defs.ChatConfigOtherSettings_OnShow()
    defs.ChatConfigOtherSettings_UpdateCheckboxes()
    defaults(false)
end
function defs.ChatConfigTextToSpeechSettings_OnShow() defaults(true) end
function defs.GetTemplateForChatConfigFrame() return "ChatConfigCheckboxWithSwatchAndClassColorTemplate" end
function defs.GetChatConfigChannelInfo()
    return "MovableChatConfigWideCheckboxWithSwatchTemplate", CHAT_CONFIG_CHANNEL_SETTINGS_TITLE_WITH_DRAG_INSTRUCTIONS
end
function st.setupChatConfig()
    defs.ChatConfigFrame_ReplaceChatConfigLeftTooltips(disabled())
    for i, panel in ipairs(panels) do
        local template = "ChatConfigCheckboxWithSwatchTemplate"
        if i == 1 then template = era and defs.GetTemplateForChatConfigFrame() or "ChatConfigWideCheckboxWithSwatchTemplate" end
        defs.ChatConfig_CreateCheckboxes(_G[panel[1]], _G[panel[2]], template, _G[panel[3]])
    end
    if not era then
        defs.ChatConfig_CreateColorSwatches(ChatConfigOtherSettingsAdditionalColors, CHAT_CONFIG_ADDITIONAL_COLORS,
            "ChatConfigAdditionalColorSwatchTemplate", CHAT_SETTINGS_ADDITIONAL_COLORS)
    end
end
-- Channel rows are replaced on each refresh. Resolve the current row by
-- button ID at click time so reused controls follow the updated order.
local function toggleChannel(self, checked)
    local channel = CHAT_CONFIG_CHANNEL_LIST[self:GetID()].channelName
    if era then ToggleChatChannel(checked, channel)
    else FCF_GetCurrentChatFrame():SetChannelEnabled(channel, checked) end
end
local function toggleSpeech(self, checked)
    local channel = CHAT_CONFIG_TEXT_TO_SPEECH_CHANNEL_LIST[self:GetID()].channelName
    TextToSpeechFrame_SetChannelEnabled(C_ChatInfo.GetChannelInfoFromIdentifier(channel), checked)
end
local function available(self)
    SlashCmdList.JOIN(CHAT_CONFIG_AVAILABLE_CHANNEL_LIST[self:GetParent():GetID()].channelName)
end
for name, fn in pairs({CHAT_CONFIG_CHANNEL_LIST=toggleChannel, CHAT_CONFIG_TEXT_TO_SPEECH_CHANNEL_LIST=toggleSpeech,
    CHAT_CONFIG_AVAILABLE_CHANNEL_LIST=available}) do
    local key = fn == available and "buttonFunc" or "func"
    for i, row in ipairs(_G[name] or {}) do bind(row, key, name .. ".#" .. i .. "." .. key, fn) end
end
function defs.ToggleChatChannel(checked, channel)
    local frame = FCF_GetCurrentChatFrame()
    if checked then frame:AddChannel(channel) else frame:RemoveChannel(channel) end
end
function defs.TextToSpeechFrame_SetChannelEnabled(info, enabled)
    if info then
        C_TTSSettings.SetChannelEnabled(info, enabled)
        return enabled
    end
end
local function contains(list, channel)
    for _, name in pairs(list or {}) do if name == channel then return true end end
    return false
end
local function channels(speech, ...)
    local frame = FCF_GetCurrentChatFrame()
    if not frame then return end
    local rows = {}
    for i = 1, select("#", ...), 3 do
        local id, name, off = select(i, ...)
        if not era and C_ChatInfo.IsChannelRegional(id) then
            off = off or not C_ChatInfo.IsRegionalServiceAvailable()
        end
        local checked
        if speech then
            local info = C_ChatInfo.GetChannelInfoFromIdentifier(name)
            if info then checked = C_TTSSettings.GetChannelEnabled(info) end
        elseif era then
            if contains(frame.channelList, name) or contains(frame.zoneChannelList, name) then checked = 1 end
        else checked = contains(frame.channelList, name) end
        for j = #rows + 1, id - 1 do
            rows[j] = {channelID=j, isBlank=true, text=j.."."..(era and "" or EMPTY)}
        end
        rows[id] = {channelID=id, text=id.."."..ChatFrameUtil.ResolveChannelName(name), channelName=name,
            type="CHANNEL"..id, maxWidth=CHATCONFIG_CHANNELS_MAXWIDTH, checked=checked,
            disabled=off, func=speech and toggleSpeech or toggleChannel}
    end
    if speech then CHAT_CONFIG_TEXT_TO_SPEECH_CHANNEL_LIST = rows else CHAT_CONFIG_CHANNEL_LIST = rows end
end
function defs.CreateChatChannelList(_, ...) channels(false, ...) end
function defs.CreateChatTextToSpeechChannelList(_, ...) channels(true, ...) end
function defs.CreateAvailableChatChannelList(_, ...)
    local rows = {}
    for i = 1, select("#", ...) do
        local name = select(i, ...)
        if GetChannelName(name) == 0 then
            rows[#rows+1] = {text=name, channelName=name, type="CHANNEL_"..name, maxWidth=CHATCONFIG_CHANNELS_MAXWIDTH,
                buttonText=CHAT_JOIN, buttonFunc=available}
        end
    end
    CHAT_CONFIG_AVAILABLE_CHANNEL_LIST = rows
end
function defs.ChatConfigTextToSpeechChannelSettings_UpdateCheckboxes()
    CreateChatTextToSpeechChannelList(ChatConfigTextToSpeechChannelSettings, GetChannelList())
    local panel = ChatConfigTextToSpeechChannelSettingsLeft
    ChatConfig_CreateCheckboxes(panel, CHAT_CONFIG_TEXT_TO_SPEECH_CHANNEL_LIST, "ChatConfigCheckboxSmallTemplate", CHANNELS)
    ChatConfig_UpdateCheckboxes(panel)
end
function defs.ChatConfigTextToSpeechChannelSettings_OnShow()
    ChatConfigTextToSpeechChannelSettings_UpdateCheckboxes()
    defaults(true)
end
local function refreshChannels(template)
    CreateChatChannelList(ChatConfigChannelSettings, GetChannelList())
    local panel = ChatConfigChannelSettingsLeft
    ChatConfig_CreateCheckboxes(panel, CHAT_CONFIG_CHANNEL_LIST, template, CHAT_CONFIG_CHANNEL_SETTINGS_TITLE_WITH_DRAG_INSTRUCTIONS)
    ChatConfig_UpdateCheckboxes(panel)
    if not era then panel:UpdateStates() end
end
function defs.ChatConfigChannelSettings_UpdateCheckboxes() refreshChannels("MovableChatConfigWideCheckboxWithSwatchTemplate") end
function defs.ChatConfigChannelSettings_OnShow()
    defs.ChatConfigChannelSettings_UpdateCheckboxes()
    if era then
        CreateAvailableChatChannelList(ChatConfigChannelSettings, EnumerateServerChannels())
        ChatConfig_CreateBoxes(ChatConfigChannelSettingsAvailable, CHAT_CONFIG_AVAILABLE_CHANNEL_LIST,
            "ChatConfigTextBoxTemplateWithButton", AVAILABLE_CHANNELS)
    end
    defaults(false)
end
local function move(index, delta)
    if index == (delta == 1 and #CHAT_CONFIG_CHANNEL_LIST or 1) then return end
    if era then
        C_ChatInfo.SwapChatChannelsByChannelIndex(CHAT_CONFIG_CHANNEL_LIST[index].channelID, CHAT_CONFIG_CHANNEL_LIST[index+delta].channelID)
        refreshChannels("ChatConfigWideCheckboxWithSwatchTemplate")
    else ChatConfigChannelSettings_SwapChannelsByIndex(index, index+delta) end
end
function defs.ChatConfigChannelSettings_MoveChannelDown(i) move(i, 1) end
function defs.ChatConfigChannelSettings_MoveChannelUp(i) move(i, -1) end
function defs.ChatConfigCategory_UpdateEnabled() ChatConfigCategoryFrameButton3:SetEnabled(GetChannelList() ~= nil) end
for key, fn in pairs(defs) do bind(_G, key, key, fn) end
