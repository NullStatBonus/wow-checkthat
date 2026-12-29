-- Deprecated_ChatFrame, ChatConfigFrame and FloatingChatFrame, both clients.
local st,installed,era=...
local api={}
local mixin=rawget(_G,"ChatFrameMixin")
if not mixin then return end
for method in ([[AddMessage AddPrivateMessageTarget AddSingleMessageType ContainsChannel ContainsMessageGroup
    ExcludePrivateMessageTarget GetDefaultChatTarget ReceiveAllPrivateMessages RegisterForChannels RegisterForMessages
    RemoveExcludePrivateMessageTarget RemovePrivateMessageTarget UnregisterAllMessageGroups UpdateColorByID UpdateDefaultChatTarget]]):gmatch("%S+") do
    api["ChatFrame_"..method]=mixin[method]
end

function api.ChatConfigFilter_OnClick(id)
    local rows=Blizzard_CombatLog_Filters.filters
    if #rows>0 then
        ChatConfigCombatSettingsFilters.selectedFilter=id
        CHATCONFIG_SELECTED_FILTER=rows[id]
    end
    ChatConfig_UpdateFilterList()
    ChatConfig_UpdateCombatSettings()
end
function api.CanCreateFilters()
    return #Blizzard_CombatLog_Filters.filters~=(MAX_COMBATLOG_FILTERS or 20)
end
local function scrollToStart()
    if era then ChatConfigCombatSettingsFiltersScrollFrameScrollBar:SetValue(0)
    else ChatConfigCombatSettingsFilters.ScrollBox:ScrollToBegin() end
end
function api.CombatConfig_CreateCombatFilter(name,filter)
    local rows=Blizzard_CombatLog_Filters.filters
    local copy=CopyTable(filter or DEFAULT_COMBATLOG_FILTER_TEMPLATE)
    if not name or name=="" or not C_ChatInfo.IsValidCombatFilterName(name) then
        name=DEFAULT_COMBATLOG_FILTER_NAME:format(#rows)
    end
    copy.name,copy.tooltip=name,""
    table.insert(rows,copy)
    scrollToStart()
    ChatConfigFilter_OnClick(#rows)
    if #rows==1 then ChatConfig_UpdateCombatTabs(1) end
end
function api.CombatConfig_DeleteCurrentCombatFilter()
    local log=Blizzard_CombatLog_Filters
    if #log.filters<=1 then return end
    local i=ChatConfigCombatSettingsFilters.selectedFilter
    table.remove(log.filters,i)
    if i<=log.currentFilter then Blizzard_CombatLog_QuickButton_OnClick(1) end
    scrollToStart()
    ChatConfigFilter_OnClick(1)
end
function api.CombatConfig_SetCombatFiltersToDefault()
    Blizzard_CombatLog_Filters=CopyTable(Blizzard_CombatLog_Filter_Defaults)
    Blizzard_CombatLog_RefreshGlobalLinks()
    Blizzard_CombatLog_CurrentSettings=Blizzard_CombatLog_Filters.filters[1]
    ChatConfig_UpdateFilterList()
    ChatConfigFilter_OnClick(1)
    ChatConfig_UpdateCombatTabs(1)
end
function api.ChatConfigCancel_OnClick()
    Blizzard_CombatLog_Filters=CopyTable(CHATCONFIG_SELECTED_FILTER_OLD_SETTINGS)
    Blizzard_CombatLog_RefreshGlobalLinks()
    CHATCONFIG_SELECTED_FILTER=Blizzard_CombatLog_Filters.filters[ChatConfigCombatSettingsFilters.selectedFilter]
    if not CHATCONFIG_SELECTED_FILTER then ChatConfigFilter_OnClick(1) end
    HideUIPanel(ChatConfigFrame)
end

local function move(delta)
    local log=Blizzard_CombatLog_Filters
    local from=ChatConfigCombatSettingsFilters.selectedFilter
    local to=from+delta
    if to<1 or to>#log.filters then return end
    table.remove(log.filters,from)
    table.insert(log.filters,to,CHATCONFIG_SELECTED_FILTER)
    if log.currentFilter==from then log.currentFilter=to
    elseif log.currentFilter==to then log.currentFilter=from end
    Blizzard_CombatLog_CurrentSettings=log.filters[log.currentFilter]
    ChatConfigFilter_OnClick(to)
end
function api.ChatConfig_MoveFilterUp() move(-1) end
function api.ChatConfig_MoveFilterDown() move(1) end
local function tabs(show)
    for i in ipairs(COMBAT_CONFIG_TABS) do _G[CHAT_CONFIG_COMBAT_TAB_NAME..i]:SetShown(show) end
end
function api.ChatConfig_HideCombatTabs() tabs(false) end
function api.ChatConfig_ShowCombatTabs() tabs(true) end
function api.ChatConfig_UpdateCombatTabs(selected)
    local empty=not Blizzard_CombatLog_Filters or #Blizzard_CombatLog_Filters.filters==0
    for i,row in ipairs(COMBAT_CONFIG_TABS) do
        local name=CHAT_CONFIG_COMBAT_TAB_NAME..i
        local tab=_G[name]
        local text=era and _G[name.."Text"] or tab.Text
        local color=empty and GRAY_FONT_COLOR or i==selected and HIGHLIGHT_FONT_COLOR or NORMAL_FONT_COLOR
        tab:SetAlpha(not empty and i==selected and 1 or .75)
        text:SetVertexColor(color.r,color.g,color.b)
        if not empty then _G[row.frame]:SetShown(i==selected) end
    end
end
function api.ChatConfig_UpdateFilterList()
    local filters=Blizzard_CombatLog_Filters.filters
    if era then
        local scroll=ChatConfigCombatSettingsFiltersScrollFrame
        local offset=FauxScrollFrame_GetOffset(scroll)
        for i=1,COMBATLOG_FILTERS_TO_DISPLAY do
            local name="ChatConfigCombatSettingsFiltersButton"..i
            local button,filter=_G[name],filters[offset+i]
            button:SetShown(filter~=nil)
            if filter then
                button.name=filter.name
                _G[name.."NormalText"]:SetText(filter.name)
                if offset+i==ChatConfigCombatSettingsFilters.selectedFilter then button:LockHighlight() else button:UnlockHighlight() end
            end
        end
        local visible=FauxScrollFrame_Update(scroll,#filters,COMBATLOG_FILTERS_TO_DISPLAY,CHATCONFIG_FILTER_HEIGHT)
        ChatConfigCombatSettingsFiltersButton1:SetPoint("TOPRIGHT",ChatConfigCombatSettingsFilters,"TOPRIGHT",visible and -29 or -5,-7)
    else
        local provider=CreateDataProvider()
        for i,filter in ipairs(filters) do provider:Insert({index=i,filter=filter}) end
        ChatConfigCombatSettings.Filters.ScrollBox:SetDataProvider(provider,ScrollBoxConstants.RetainScrollPosition)
    end
    Blizzard_CombatLog_Update_QuickButtons()
end
function api.ChatConfig_UpdateCombatSettings()
    local n=#Blizzard_CombatLog_Filters.filters
    ChatConfigCombatSettingsFiltersDeleteButton:SetEnabled(n>1)
    if n~=1 then ChatConfigCombatSettingsFiltersCopyFilterButton:SetEnabled(n>1) end
    if n==0 then
        ChatConfig_UpdateCombatTabs(0)
        for _,row in ipairs(COMBAT_CONFIG_TABS) do _G[row.frame]:Hide() end
        return
    end
    ChatConfigCombatSettingsFiltersAddFilterButton:SetEnabled(CanCreateFilters())
    ChatConfig_UpdateCheckboxes(CombatConfigMessageSourcesDoneBy)
    ChatConfig_UpdateCheckboxes(CombatConfigMessageSourcesDoneTo)
    ChatConfig_UpdateTieredCheckboxFrame(CombatConfigMessageTypesLeft)
    ChatConfig_UpdateTieredCheckboxFrame(CombatConfigMessageTypesRight)
    ChatConfig_UpdateTieredCheckboxFrame(CombatConfigMessageTypesMisc)
    ChatConfig_UpdateSwatches(CombatConfigColorsUnitColors)
    CombatConfig_Colorize_Update()
    CombatConfig_Formatting_Update()
    CombatConfig_Settings_Update()
    CombatConfigSettingsNameEditBox:SetText(CHATCONFIG_SELECTED_FILTER.name)
end
function api.ChatConfig_UpdateChatSettings()
    ChatConfig_UpdateCheckboxes(ChatConfigChatSettingsLeft)
    if ChatConfigChannelSettingsLeft.checkBoxTable then ChatConfig_UpdateCheckboxes(ChatConfigChannelSettingsLeft) end
    ChatConfig_UpdateCheckboxes(ChatConfigOtherSettingsCombat)
    ChatConfig_UpdateCheckboxes(ChatConfigOtherSettingsPVP)
    ChatConfig_UpdateCheckboxes(ChatConfigOtherSettingsSystem)
    ChatConfig_UpdateCheckboxes(ChatConfigOtherSettingsCreature)
    if not era then
        ChatConfig_UpdateSwatches(ChatConfigOtherSettingsAdditionalColors)
        ChatConfigFrame.ChatTabManager:UpdateTabDisplay()
    end
end
function api.ChatConfig_RefreshCurrentChatCategory(preserve)
    for i,name in ipairs({"ChatSettings","Combat","ChannelSettings","OtherSettings"}) do
        if (era or i~=2) and _G[CHAT_CONFIG_CATEGORIES[i]]:IsShown() then
            _G["ChatConfig"..name..(era and "_OnShow" or "_UpdateCheckboxes")]()
            break
        end
    end
    ChatConfigCategoryFrame_Refresh(preserve)
end

local function tab(f) return _G[f:GetName().."Tab"] end
local function fade(obj,alpha,start)
    UIFrameFadeOut(obj,CHAT_FRAME_FADE_OUT_TIME,start or obj:GetAlpha(),alpha)
end
local function flashing(flash)
    if era then return UIFrameIsFlashing(flash) end
    return flash.FlashAnim:IsPlaying()
end
function api.FCF_FlashTab(f)
    local flash=_G[f:GetName().."TabFlash"]
    if not f.isDocked or f==SELECTED_DOCK_FRAME or flashing(flash) then return end
    if era then flash:Show(); UIFrameFlash(flash,.25,.25,60,nil,.5,.5)
    else ChatFrameUtil.StartFlash(flash,flash.FlashAnim) end
end
function api.FCF_FadeOutScrollbar(f)
    if not f.ScrollBar or not f.ScrollBar:IsShown() then return end
    fade(f.ScrollBar,0)
    local b=f.ScrollToBottomButton
    if b then
        if flashing(b.Flash) then UIFrameFadeRemoveFrame(b); b:SetAlpha(1) else fade(b,0) end
    end
end
function api.FCF_FadeOutChatFrame(f)
    f.hasBeenFaded=nil
    local alpha=f.oldAlpha or DEFAULT_CHATFRAME_ALPHA
    for _,suffix in pairs(CHAT_FRAME_TEXTURES) do
        local obj=_G[f:GetName()..suffix]
        if obj and obj:IsShown() then fade(obj,alpha,math.max(obj:GetAlpha(),alpha)) end
    end
    if f==FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK) then
        for _,other in pairs(FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)) do
            if other~=f then FCF_FadeOutChatFrame(other) end
        end
        local b=GENERAL_CHAT_DOCK.overflowButton
        if b:IsShown() then fade(b,CHAT_FRAME_TAB_SELECTED_NOMOUSE_ALPHA) end
    end
    local t=tab(f)
    local dim=t.noMouseAlpha
    if not era then dim=select(2,ChatFrameUtil.GetTabAlphas(t)) end
    fade(t,dim)
    if not f.isDocked and f.buttonFrame then fade(f.buttonFrame,CHAT_FRAME_BUTTON_FRAME_MIN_ALPHA) end
    FCF_FadeOutScrollbar(f)
end
local lastX,lastY
function api.FCF_OnUpdate(elapsed)
    local x,y=GetCursorPosition()
    for _,name in pairs(CHAT_FRAMES) do
        local f=_G[name]
        if f:IsShown() then
            local top=28+(IsCombatLog(f) and CombatLogQuickButtonFrame_Custom:GetHeight() or 0)
            local bar=f.ScrollBar
            if MOVING_CHATFRAME or (f.ResizeButton and f.ResizeButton:GetButtonState()=="PUSHED")
                or (f.isDocked and GENERAL_CHAT_DOCK.overflowButton.list:IsShown())
                or (bar and bar.IsThumbMouseDown and bar:IsThumbMouseDown())
                or (not era and ((f.HasGamepadFocus and f:HasGamepadFocus()==true) or (f.IsGamepadMenuOpen and f:IsGamepadMenuOpen()==true))) then
                f.mouseOutTime=0
                if not f.hasBeenFaded then FCF_FadeInChatFrame(f) end
            elseif f:IsMouseOver(top,-2,-2,2) or (not era and f.isDocked and QuickJoinToastButton and QuickJoinToastButton:IsMouseOver())
                or (bar and bar:IsMouseOver()) or (f.ScrollToBottomButton and f.ScrollToBottomButton:IsMouseOver())
                or (f.buttonFrame and f.buttonFrame:IsMouseOver()) then
                f.mouseOutTime=0
                f.mouseInTime=x==lastX and y==lastY and not f.hasBeenFaded and (f.mouseInTime or 0)+elapsed or 0
                if f.mouseInTime>CHAT_TAB_SHOW_DELAY then FCF_FadeInChatFrame(f) end
            elseif f.hasBeenFaded then
                f.mouseInTime=0
                f.mouseOutTime=(f.mouseOutTime or 0)+elapsed
                if f.mouseOutTime>CHAT_TAB_HIDE_DELAY then FCF_FadeOutChatFrame(f) end
            end
        end
    end
    lastX,lastY=x,y
end

local function whisper(kind) return kind=="WHISPER" or kind=="BN_WHISPER" end
local function setIcon(icon,f)
    local recent=not era and whisper(f.chatType) and C_RecentAllies.IsRecentAllyByFullName(f.chatTarget)
    local path=whisper(f.chatType) and "Interface\\ChatFrame\\UI-ChatWhisperIcon"
        or f.chatType=="PET_BATTLE_COMBAT_LOG" and "Interface\\Icons\\Tracking_WildPet"
        or "Interface\\ChatFrame\\UI-ChatConversationIcon"
    if recent then
        path="friendslist-recentallies-yellow"
        icon:SetAtlas(path)
    else icon:SetTexture(path) end
    if not era then
        local size=recent and 13 or 16
        icon.iconDisplayInfo={icon=path,width=size,height=size,xOffset=recent and -1 or 0,yOffset=recent and 0 or -2,allowColorOverride=not recent}
        icon:SetSize(size,size)
    end
end
function api.FCF_CreateMinimizedFrame(f)
    local b=CreateFrame("Button",f:GetName().."Minimized",era and UIParent or FullscreenFrame,"FloatingChatFrameMinimizedTemplate")
    b.maxFrame,b.selectedColorTable,b.resetPosition=f,tab(f).selectedColorTable,true
    b:SetText(f.name)
    b.conversationIcon=b.conversationIcon or b:CreateTexture()
    if f.isTemporary then
        setIcon(b.conversationIcon,f)
        b.Text=b.Text or b:CreateFontString(nil,"ARTWORK","GameFontNormalSmall")
        b.Text:SetJustifyH("LEFT")
        b.Text:SetPoint("LEFT",b,"LEFT",30,0)
    else b.conversationIcon:Hide() end
    if st.chatFlashAnim and b.glow then st.chatFlashAnim(b.glow) end
    FCFMin_UpdateColors(b)
    return b
end
function api.FCF_MinimizeFrame(f,side)
    f.minFrame=f.minFrame or FCF_CreateMinimizedFrame(f)
    local b=f.minFrame
    if b.resetPosition then
        b:ClearAllPoints()
        b:SetPoint("TOP"..side,f,"TOP"..side,0,0)
        b.resetPosition=false
    end
    f.minimized=true
    b:Show()
    f.editBox:Hide()
    f:Hide()
    tab(f):Hide()
end
function api.FCF_MaximizeFrame(f)
    f.minimized=false
    f.minFrame:UnlockHighlight()
    f.minFrame:Hide()
    FCF_CheckShowChatFrame(f)
    FCF_CheckShowChatFrame(tab(f))
    FCF_FadeInChatFrame(f)
    if GetCVar("chatStyle")=="im" then ChatFrameUtil.SetLastActiveWindow(f.editBox) end
end
function api.FCF_Set_NormalChat()
    ChatFrame2:StartMoving()
    ChatFrame2:StopMovingOrSizing()
    FCF_SetLocked(ChatFrame2,false)
    FCF_DockUpdate()
end
function api.FCF_Tab_OnClick(t,button)
    local f=FCF_GetChatFrameByID(t:GetID())
    if button=="RightButton" then
        f:StopMovingOrSizing()
        CURRENT_CHAT_FRAME_ID=t:GetID()
        FCF_Tab_SetupMenu(t)
    elseif button=="MiddleButton" then
        if not f or IsBuiltinChatWindow(f) then return end
        if not f.isTemporary or whisper(f.chatType) then FCF_PopInWindow(t,f)
        elseif f.chatType=="PET_BATTLE_COMBAT_LOG" then FCF_Close(f)
        else GMError(("Unhandled temporary window type. chatType: %s, chatTarget %s"):format(tostring(f.chatType),tostring(f.chatTarget))) end
    else
        local old=SELECTED_CHAT_FRAME
        SELECTED_CHAT_FRAME=f
        if f.isDocked and FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)~=f then FCF_SelectDockFrame(f) end
        if IsVoiceTranscription(old) or IsVoiceTranscription(f) or GetCVar("chatStyle")~="classic" then
            ChatFrameUtil.SetLastActiveWindow(f.editBox)
        end
        f:ResetAllFadeTimes()
        FCF_FadeInChatFrame(f)
    end
end
function api.FCF_SetTemporaryWindowType(f,kind,target)
    local t=tab(f)
    if f.isRegistered then
        FCFManager_UnregisterDedicatedFrame(f,f.chatType,f.chatTarget)
        f.isRegistered=false
    end
    f.chatType,f.chatTarget=kind,target
    local pet=kind=="PET_BATTLE_COMBAT_LOG"
    FCF_SetWindowName(f,whisper(kind) and target or pet and PET_BATTLE_COMBAT_LOG or nil)
    f:RemoveAllMessageGroups()
    f:RemoveAllChannels()
    f:ReceiveAllPrivateMessages()
    f:AddMessageGroup(kind)
    if kind=="BN_WHISPER" then
        f:AddSingleMessageType("CHAT_MSG_BN_INLINE_TOAST_ALERT")
        f:AddSingleMessageType("CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE")
    elseif kind=="WHISPER" then f:AddSingleMessageType("CHAT_MSG_SYSTEM")
    elseif pet then f:AddMessageGroup("PET_BATTLE_INFO") end
    f.editBox:SetChatType(pet and "SAY" or kind)
    f.editBox:SetStickyType(pet and "SAY" or kind)
    if whisper(kind) then
        f.editBox:SetTellTarget(target)
        f:AddPrivateMessageTarget(target)
    end
    setIcon(t.conversationIcon,f)
    if f.minFrame then setIcon(f.minFrame.conversationIcon,f) end
    local color=ChatTypeInfo[kind]
    if color then t.selectedColorTable={r=color.r,g=color.g,b=color.b} end
    FCFTab_UpdateColors(t,not f.isDocked or f==FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK))
    f:SetResizeBounds(CHAT_FRAME_MIN_WIDTH,CHAT_FRAME_NORMAL_MIN_HEIGHT)
    FCFManager_RegisterDedicatedFrame(f,kind,target)
    f.isRegistered=true
    FCF_DockUpdate()
end
local nextID
local function temporary()
    for _,name in pairs(CHAT_FRAMES) do
        local f=_G[name]
        if f.isTemporary and not f.inUse and not f.isDocked then return f end
    end
    local id=nextID or Constants.ChatFrameConstants.MaxChatWindows+1
    nextID=id+1
    local name,parent="ChatFrame"..id,era and UIParent or FullscreenFrame
    local t=CreateFrame("Button",name.."Tab",parent,"ChatTabTemplate",id)
    t:SetID(id)
    t.Text=t.Text or t:CreateFontString(name.."TabText","ARTWORK","GameFontNormalSmall")
    t:SetFontString(t.Text)
    t.sizePadding=10
    t.conversationIcon=t:CreateTexture(name.."TabConversationIcon")
    t.conversationIcon:SetPoint("RIGHT",t.Text,"LEFT",0,-2)
    t.glow=t:CreateTexture()
    if st.chatFlashAnim then st.chatFlashAnim(t.glow) end
    for _,side in ipairs({"Left","Middle","Right"}) do
        t[era and side:lower().."SelectedTexture" or "Active"..side]=t:CreateTexture()
        t[era and side:lower().."HighlightTexture" or "Highlight"..side]=t:CreateTexture()
    end
    local f=Mixin(CreateFrame("ScrollingMessageFrame",name,parent,"FloatingChatFrameTemplate",id),ChatFrameMixin)
    function f:GetName() return name end
    f:SetID(id)
    f.channelList,f.messageTypeList,f.zoneChannelList={},{},{}
    f.editBox=Mixin(CreateFrame("EditBox",name.."EditBox",f),ChatFrameEditBoxBaseMixin,ChatFrameEditBoxMixin)
    f.editBox.chatFrame=f
    for _,key in ipairs({"header","NewcomerHint","prompt","languageHeader"}) do f.editBox[key]=f.editBox:CreateFontString(nil,"ARTWORK","ChatFontNormal") end
    for _,key in ipairs({"focusLeft","focusMid","focusRight"}) do f.editBox[key]=f.editBox:CreateTexture() end
    for _,suffix in pairs(CHAT_FRAME_TEXTURES) do f:CreateTexture(name..suffix) end
    if era and GetCVarBool("chatMouseScroll") then
        f:SetScript("OnMouseWheel",FloatingChatFrame_OnMouseScroll)
        f:EnableMouseWheel(true)
    end
    table.insert(CHAT_FRAMES,name)
    return f
end
function api.FCF_OpenTemporaryWindow(kind,target,source,selectWindow)
    local f=temporary()
    FCF_CopyChatSettings(f,source or DEFAULT_CHAT_FRAME)
    f:Clear()
    f.inUse,f.isTemporary=true,true
    FCF_SetTemporaryWindowType(f,kind,target)
    f.editBox:ClearHistory()
    if source then
        local id=ChatHistory_GetAccessID(kind,target)
        for i=1,source:GetNumMessages() do
            local text,r,g,b,typeID,access,line=source:GetMessageInfo(i)
            if access==id then f:AddMessage(text,r,g,b,typeID,access,line) end
        end
        if not whisper(kind) or GetCVar("whisperMode")~="popout_and_inline" then
            if whisper(kind) then source:ExcludePrivateMessageTarget(target) end
            source:RemoveMessagesByPredicate(function(_,_,_,_,_,access) return access==id end)
        end
    end
    ChatFrameUtil.DeactivateChat(f.editBox)
    FCF_CheckShowChatFrame(f)
    FCF_CheckShowChatFrame(tab(f))
    local frames=FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)
    FCF_DockFrame(f,frames and #frames+1,selectWindow)
    return f
end

for name,fn in pairs(api) do
    if st.generated[name] and _G[name]==st.generated[name] then
        _G[name]=fn
        st.generated[name],st.installedFrom[name]=nil,"fake_chatcontrols.lua"
        installed[#installed+1]=name
    end
end
