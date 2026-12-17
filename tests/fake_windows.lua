-- Level 9 windows and timed effects. Preserve local client implementations
-- unless they close over private state instead of the active fixture.
local st, installed, era = ...
local function api(key, fn, replace)
    if st.generated[key] and rawget(_G,key) == st.generated[key] then
        installed[#installed+1] = key
    elseif not (replace and st.installedFrom[key] == "blizzard-ui") then return end
    _G[key] = fn
    st.generated[key], st.installedFrom[key] = nil, "fake_windows.lua"
end

-- FrameUtil.lua uses separate managers. A flash timer can be shared, but a
-- frame's own duration always starts when that frame joins the group.
local fading, flashing, groups = {}, {}, {}
local fadeDriver, flashDriver
if st.generated.UIFrameFade then FADEFRAMES = fading end
if st.generated.UIFrameFlash then FLASHFRAMES = flashing end
api("UIFrameIsFading", function(f) return tContains(fading, f) end)
api("UIFrameFadeRemoveFrame", function(f) tDeleteItem(fading, f) end)
api("UIFrameFade", function(f, info)
    if not f then return end
    info.mode = info.mode or "IN"
    info.startAlpha = info.startAlpha or (info.mode == "IN" and 0 or 1)
    info.endAlpha = info.endAlpha or (info.mode == "IN" and 1 or 0)
    f:SetAlpha(info.startAlpha)
    f.fadeInfo = info
    f:Show()
    if UIFrameIsFading(f) then return end
    fading[#fading+1] = f
    fadeDriver = fadeDriver or CreateFrame("Frame")
    fadeDriver:SetScript("OnUpdate", UIFrameFade_OnUpdate)
end)
local function fade(mode)
    return function(f, seconds, start, finish)
        UIFrameFade(f, {mode=mode, timeToFade=seconds, startAlpha=start, endAlpha=finish})
    end
end
api("UIFrameFadeIn", fade("IN"))
api("UIFrameFadeOut", fade("OUT"))
api("UIFrameFade_OnUpdate", function(driver, elapsed)
    local i = 1
    while fading[i] do
        local f = fading[i]
        local info = f.fadeInfo
        info.fadeTimer = (info.fadeTimer or 0) + elapsed
        if info.fadeTimer < info.timeToFade then
            f:SetAlpha(info.startAlpha + (info.endAlpha-info.startAlpha)*info.fadeTimer/info.timeToFade)
        else
            f:SetAlpha(info.endAlpha)
            if (info.fadeHoldTime or 0) > 0 then
                info.fadeHoldTime = info.fadeHoldTime - elapsed
            else
                UIFrameFadeRemoveFrame(f)
                if info.finishedFunc then
                    info.finishedFunc(info.finishedArg1, info.finishedArg2, info.finishedArg3, info.finishedArg4)
                    info.finishedFunc = nil
                end
            end
        end
        i = i+1
    end
    if #fading == 0 then driver:SetScript("OnUpdate", nil) end
end)

api("UIFrameIsFlashing", function(f) return tContains(flashing, f) end)
api("UIFrameFlash", function(f, up, down, duration, show, high, low, sync)
    if not f or UIFrameIsFlashing(f) then return end
    f.syncId = sync or nil
    if sync then
        local group = groups[sync] or {time=0, count=0}
        groups[sync], group.count = group, group.count+1
    end
    f.fadeInTime, f.fadeOutTime = up, down
    f.flashDuration, f.showWhenDone, f.flashTimer = duration, show, 0
    f.flashInHoldTime, f.flashOutHoldTime = high, low
    flashing[#flashing+1] = f
    flashDriver = flashDriver or CreateFrame("Frame")
    flashDriver:SetScript("OnUpdate", UIFrameFlash_OnUpdate)
end)
api("UIFrameFlashStop", function(f)
    tDeleteItem(flashing, f)
    f:SetAlpha(1)
    f.flashTimer = nil
    if f.syncId then
        local group = groups[f.syncId]
        group.count = group.count - 1
        if group.count == 0 then groups[f.syncId] = nil end
        f.syncId = nil
    end
    if f.showWhenDone then f:Show() else f:Hide() end
end)
api("UIFrameFlash_OnUpdate", function(driver, elapsed)
    for _, group in pairs(groups) do group.time = group.time + elapsed end
    for i=#flashing,1,-1 do
        local f = flashing[i]
        f.flashTimer = f.flashTimer + elapsed
        if f.flashDuration ~= -1 and f.flashTimer > f.flashDuration then
            UIFrameFlashStop(f)
        else
            local up, down = f.fadeInTime, f.fadeOutTime
            local start = up + (f.flashInHoldTime or 0)
            local time = f.syncId and groups[f.syncId].time or f.flashTimer
            time = time % (start + down + (f.flashOutHoldTime or 0))
            if time < up then f:SetAlpha(time/up)
            elseif time < start then f:SetAlpha(1)
            elseif time < start + down then f:SetAlpha(1-(time-start)/down)
            else f:SetAlpha(0) end
            f:Show()
        end
    end
    if #flashing == 0 then driver:SetScript("OnUpdate", nil) end
end)

-- MainMenuBarBagButtons.lua. GetKeyRingSize uses the configured bag capacity.
api("PutKeyInKeyRing", function()
    for slot=1,GetKeyRingSize() do
        if not C_Container.GetContainerItemInfo(KEYRING_CONTAINER, slot) then
            C_Container.PickupContainerItem(KEYRING_CONTAINER, slot)
            return
        end
    end
    UIErrorsFrame:AddMessage(NO_EMPTY_KEYRING_SLOTS, 1, .1, .1, 1)
end)

-- UIParentPanelManager/Shared. Era stores layout on UIParent, Forever uses
-- UIPanelLayoutFrame. Always use the slots owned by the active GetUIPanel.
local layout = era and UIParent or UIPanelLayoutFrame
local defaults = {DEFAULT_FRAME_WIDTH=384, TOP_OFFSET=-116, LEFT_OFFSET=16, CENTER_OFFSET=384,
    RIGHT_OFFSET=768, RIGHT_OFFSET_BUFFER=80, PANEl_SPACING_X=32}
for key, value in pairs(defaults) do
    if layout:GetAttribute(key) == nil then layout:SetAttributeNoHandler(key, value) end
end
local function get(key) return layout:GetAttribute(key) end
local function set(key, value) layout:SetAttribute(key, value) end
api("GetUIPanelLayoutFrame", function() return layout end)
api("GetUIPanelLayoutAttribute", get)
api("SetUIPanelLayoutAttribute", set)
local function attr(f, key)
    if not f:GetAttribute("UIPanelLayout-defined") then
        local data = UIPanelWindows[f:GetName()]
        if not data then return end
        for k,v in pairs(data) do f:SetAttributeNoHandler("UIPanelLayout-"..k,v) end
        f:SetAttributeNoHandler("UIPanelLayout-defined",true)
    end
    return f:GetAttribute("UIPanelLayout-"..key)
end
api("GetUIPanelWidthUnscaled", function(f, extra)
    local w = attr(f,"extraWidth")
    if not w then
        local fn = attr(f,"extraWidthFunc")
        if fn then w = fn(f) end
    end
    return (attr(f,"width") or f:GetWidth()) + (w or 0) + (extra or 0)
end)
api("GetUIPanelHeightUnscaled", function(f, extra)
    return (attr(f,"height") or f:GetHeight()) + (attr(f,"extraHeight") or 0) + (extra or 0)
end)
api("GetUIPanelWidth", function(f, extra) return GetUIPanelWidthUnscaled(f, extra) * f:GetScale() end)
api("GetUIPanelHeight", function(f, extra) return GetUIPanelHeightUnscaled(f, extra) * f:GetScale() end)
api("UIPanelUpdateScaleForFit", function(f,w,h)
    return FrameUtil.UpdateScaleForFitSpecific(f,GetUIPanelWidthUnscaled(f,w),GetUIPanelHeightUnscaled(f,h))
end)
api("GetMaxUIPanelsWidth", function() return UIParent:GetRight() - get("RIGHT_OFFSET_BUFFER") end,true)
api("ClampUIPanelY", function(f,y,minimum,bottom)
    return math.min(minimum or -10, math.max(y, (bottom or 140) + GetUIPanelHeight(f) - UIParent:GetTop()))
end)
api("CanShowCenterUIPanel", function(f)
    return get("CENTER_OFFSET") + (f and GetUIPanelWidth(f) or get("DEFAULT_FRAME_WIDTH")) < GetMaxUIPanelsWidth()
end,true)
api("CanShowRightUIPanel", function(f)
    return get("RIGHT_OFFSET") + (f and GetUIPanelWidth(f) or get("DEFAULT_FRAME_WIDTH")) <= GetMaxUIPanelsWidth()
end,true)
local function fit(f)
    UIPanelUpdateScaleForFit(f,attr(f,"checkFitExtraWidth") or 20,attr(f,"checkFitExtraHeight") or 20)
end
local slots = {"left","center","right","doublewide"}
local function other(f)
    for _, key in ipairs(slots) do
        local panel = GetUIPanel(key)
        if panel and panel ~= f then return true end
    end
    return false
end
local function minimize(f)
    local fn, rule = attr(f,"setMinimizedFunc"), attr(f,"autoMinimizeOnCondition")
    local multiple = attr(f,"autoMinimizeWithOtherPanels")
    if not fn or not multiple and rule == nil then return end
    local on = multiple and other(f) or false
    if not on and rule ~= nil then
        if type(rule) == "function" then on = rule(f) else on = rule end
    end
    fn(f,on)
    if attr(f,"checkFit") == 1 then fit(f) end
end
local function place(f,offset,slot)
    local x = attr(f,"xoffset") or 0
    local y = ClampUIPanelY(f,get("TOP_OFFSET")+(attr(f,"yoffset") or 0),attr(f,"minYOffset"),attr(f,"bottomClampOverride"))
    local scale, area = f:GetScale(), attr(f,"area")
    if slot == "center" and (area == "center" or area == "centerOrLeft" and not other(f)) then
        if not attr(f,"centerFrameSkipAnchoring") then
            f:ClearAllPoints()
            f:SetPoint("TOP",UIParent,"TOP",attr(f,"centerXOffset") or 0,y/scale)
        end
    else
        if slot then x = x + get("PANEl_SPACING_X") end
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT",UIParent,"TOPLEFT",(offset+x)/scale,y/scale)
    end
    f:Raise()
    return offset + x + GetUIPanelWidth(f)
end
local function position(current)
    if current and attr(current,"checkFit") == 1 then fit(current) end
    local left, wide = GetUIPanel("left"), GetUIPanel("doublewide")
    local center, right = GetUIPanel("center"), GetUIPanel("right")
    local x, width = get("LEFT_OFFSET"), get("DEFAULT_FRAME_WIDTH")
    local cx, rx = x, x+2*width
    if left then
        minimize(left)
        cx = place(left,x)
        rx = cx-x
    elseif wide then
        minimize(wide)
        rx = place(wide,x)
    end
    set("CENTER_OFFSET",cx)
    if center then
        minimize(center)
        if CanShowCenterUIPanel(center) then
            rx = place(center,cx,"center")
        elseif current == center and (left or wide) then
            HideUIPanel(left or wide)
            return true
        else
            HideUIPanel(center)
            rx = cx+width
        end
    end
    set("RIGHT_OFFSET",rx)
    if right then
        minimize(right)
        if CanShowRightUIPanel(right) then
            place(right,rx,"right")
        elseif current == right and (GetUIPanel("center") or left or wide) then
            HideUIPanel(GetUIPanel("center") or left or wide)
            return true
        else
            HideUIPanel(right)
        end
    end
end
-- Era's UIParent attribute callback can reenter the source delegate. Share
-- its guard as well as its slots so it cannot close the incoming panel.
local delegate = st.panelSlots or {}
api("UpdateUIPanelPositions", function(current)
    if rawget(delegate, "updatingPanels") then return end
    delegate.updatingPanels = true
    -- At most three competing slots can be displaced. A replaced HideUIPanel
    -- need not clear a slot, so stop even if a hook blocks removal.
    for i=1,4 do
        local ok, retry = pcall(position,current)
        if not ok then delegate.updatingPanels=nil; error(retry,0) end
        if not retry then break end
    end
    delegate.updatingPanels = nil
end, true)
api("UpdateScaleForFitForOpenPanels", function()
    for _, key in ipairs({"left","center","right","doublewide","fullscreen"}) do
        local panel = GetUIPanel(key)
        if panel then fit(panel) end
    end
    UpdateUIPanelPositions()
end, true)

api("CloseChildWindows", function()
    for _, name in pairs(UIChildWindows) do
        if _G[name] then _G[name]:Hide() end
    end
end,true)
api("CloseWindows", function(ignoreCenter, except, context)
    local left, center, right = GetUIPanel("left"), GetUIPanel("center"), GetUIPanel("right")
    local wide, full = GetUIPanel("doublewide"), GetUIPanel("fullscreen")
    local found = left or center or right or wide or full
    if not era then
        found = false
        for _, f in pairs({left,center,right,wide,full}) do
            if f:IsShown() then found=true; break end
        end
    end
    local function close(f, always)
        if not f then return end
        if not always and (f == except or context == "lossOfControl" and attr(f,"ignoreControlLost")) then return end
        if era then HideUIPanel(f,true) else HideUIPanel(f,true,true) end
    end
    close(left)
    close(full,true)
    close(wide,true)
    if center and not (ignoreCenter and attr(center,"area") == "center") then close(center) end
    close(right)
    found = securecall("CloseSpecialWindows") or found
    UpdateUIPanelPositions()
    return found
end,true)
api("CloseAllWindows", function(ignoreCenter, context)
    local bags = CloseAllBags()
    local windows = CloseWindows(ignoreCenter,nil,context)
    local found = bags or windows
    if found and CanAutoSetGamePadCursorControl(false) then SetGamePadCursorControl(false) end
    return found
end,true)
api("CloseAllWindows_WithExceptions", function()
    CloseAllWindows(IsOptionFrameOpen(),"lossOfControl")
end,true)

if not era then return end

-- Vanilla/UIParent.lua. The guild preference and tab callback belong to the
-- active UI, not the private environment used while loading UI source.
api("GetDisplayedInviteType", function() return "INVITE" end)
api("CommunitiesFrame_IsEnabled", function() return C_Club.IsEnabled() end)
api("ToggleCommunitiesFrame", function() ToggleFrame(CommunitiesFrame) end)
api("ToggleGuildFrame", function()
    if Kiosk.IsEnabled() then return end
    if C_CVar.GetCVarBool("useClassicGuildUI") then
        ToggleFriendsFrame(FRIEND_TAB_GUILD)
    elseif UnitFactionGroup("player") == "Neutral" then
        return
    elseif IsCommunitiesUIDisabledByTrialAccount() then
        UIErrorsFrame:AddMessage(ERR_RESTRICTED_ACCOUNT_TRIAL,1,.1,.1,1)
    elseif CommunitiesFrame_IsEnabled() then
        if not BNConnected() then
            UIErrorsFrame:AddMessage(ERR_GUILD_AND_COMMUNITIES_UNAVAILABLE,1,.1,.1,1)
        elseif C_Club.IsRestricted() == Enum.ClubRestrictionReason.None then
            ToggleCommunitiesFrame()
        end
    elseif IsInGuild() then
        GuildFrame_LoadUI()
        if GuildFrame_Toggle then GuildFrame_Toggle() end
    end
end, true)

-- Vanilla SpellBookFrame. Rebuild the live tabs when switching books.
local function updateBook(f)
    local count, token = HasPetSpells()
    for i=1,3 do _G["SpellBookFrameTabButton"..i]:Hide() end
    f.petTitle = nil
    if count and PetHasSpellbook() then
        f.petTitle = _G["PET_TYPE_"..token]
        for i, kind in ipairs({BOOKTYPE_SPELL,BOOKTYPE_PET}) do
            local tab = _G["SpellBookFrameTabButton"..i]
            tab.bookType = kind
            tab.binding = i == 1 and "TOGGLESPELLBOOK" or "TOGGLEPETBOOK"
            tab.Text:SetText(i == 1 and SPELLBOOK or f.petTitle)
            tab:SetEnabled(kind ~= f.bookType)
            if kind == f.bookType then f.currentTab = tab end
            tab:Show()
        end
    elseif f.bookType == BOOKTYPE_PET then
        HideUIPanel(f)
        f.bookType = BOOKTYPE_SPELL
    end
    SpellBookTitleText:SetText(f.bookType == BOOKTYPE_SPELL and SPELLBOOK or f.petTitle)
    SpellBookSpellIconsFrame:Show()
    SpellBookSideTabsFrame:SetShown(f.bookType == BOOKTYPE_SPELL)
    SpellBookPageNavigationFrame:Show()
end
api("ToggleSpellBook", function(kind)
    if kind == BOOKTYPE_PET and (not HasPetSpells() or not PetHasSpellbook()) then return end
    local f = SpellBookFrame
    if f:IsShown() and f.bookType == kind then
        HideUIPanel(f)
        return
    end
    if f:IsShown() then
        PlaySound(f.bookType == BOOKTYPE_PET and SOUNDKIT.IG_ABILITY_OPEN or SOUNDKIT.IG_SPELLBOOK_OPEN)
    else
        f.bookType = kind
        ShowUIPanel(f)
    end
    f.bookType = kind
    updateBook(f)
end, true)

-- Classic/FriendsFrame.lua reads the active account and XML controls.
api("FriendsFrame_CheckBattlenetStatus", function()
    local f = FriendsFrameBattlenetFrame
    if GetCurrentRegionName() == "CN" then
        f.BroadcastButton:Disable()
        f.BroadcastButton:SetAlpha(0)
    end
    if not BNFeaturesEnabled() then return end
    local online = BNConnected()
    if online then
        local _, tag, _, message = BNGetInfo()
        if tag then
            local box = f.BroadcastFrame.ScrollFrame.EditBox
            box:SetText(message or "")
            box.PromptText:SetShown(not message or message == "")
            f.Tag:SetText((tag:gsub("(#.*)$","|cff416380%1|r")))
            f.Tag:Show()
            f:Show()
            FriendsFrameBroadcastInput:Hide()
        else
            f:Hide()
        end
    else
        f:Show()
        f.BroadcastFrame:Hide()
        f.Tag:Hide()
        FriendsFrameBroadcastInput:Hide()
    end
    f.UnavailableInfoFrame:Hide()
    f.UnavailableLabel:SetShown(not online)
    f.BroadcastButton:SetShown(online)
    f.UnavailableInfoButton:SetShown(not online)
end, true)
