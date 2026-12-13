-- Forever Blizzard_Game/{Shared,Mainline,Camelot}/EventImplementation.lua.
local methods = ...

function methods.HandleGMChatWhisper(_, event, ...) GMChatFrame_OnWhisperFromGM(event, ...) end
function methods.HandleGossipConfirm(_, _, a, b, c) GossipConfirmDialog_Show(a, b, c) end
function methods.HandleGroupInviteConfirmation() UpdateInviteConfirmationDialogs() end
function methods.HandleNotchedDisplayModeChanged() UpdateUIParentPosition() end
function methods.HandleInstanceBootStart() ShowInstanceBootDialog() end
function methods.HandleInstanceBootStop() HideInstanceBootDialog() end
function methods.HandleInstanceLockStart() ShowInstanceLockDialog(true) end
function methods.HandleInstanceLockStop() HideInstanceLockDialog() end
function methods.HandleInstanceLockWarning() ShowInstanceLockDialog(false) end
function methods.HandleGroupRosterUpdate()
    UpdateRaidAndPartyFrames()
    if not IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then StaticPopup_Hide("CONFIRM_LEAVE_INSTANCE_PARTY") end
end
function methods.HandlePartyInviteCancel()
    StaticPopup_Hide("PARTY_INVITE")
    StaticPopupSpecial_Hide(LFGInvitePopup)
end

function methods.HandleGarrisonMissionNpcOpened(_, _, kind) ShowGarrisonMissionFrameForFollowerType(kind) end
function methods.HandleGarrisonMissionNpcClosed() HideGarrisonMissionFrames() end
function methods.HandleGarrisonRecruitmentNpcOpened() ShowGarrisonRecruiterFrame() end
function methods.HandleGarrisonShipyardNpcOpened(_, _, ...) ShowGarrisonShipyardFrame(...) end
function methods.HandleGarrisonShipyardNpcClosed() HideGarrisonShipyardFrame() end
function methods.HandleGarrisonTalentNpcOpened(_, _, ...) OpenOrderHallTalentUI(...) end
local function landingPage(kind, tab)
    ShowGarrisonLandingPage(kind)
    if PanelTemplates_GetSelectedTab(GarrisonLandingPage) ~= tab then
        GarrisonLandingPageTab_SetTab(_G["GarrisonLandingPageTab"..tab])
    end
end
function methods.HandleGarrisonFollowerTargetSpell()
    if SpellCanTargetGarrisonFollower(0) or SpellCanTargetGarrisonFollowerAbility(0, 0) then
        local follower = GetFollowerTypeIDFromSpell()
        local options = GarrisonFollowerOptions[follower]
        local frame = _G[options.missionFrame]
        if frame and frame:IsShown() then
            if (not C_Garrison.TargetSpellHasFollowerTemporaryAbility() or not frame:HasMission())
                and PanelTemplates_GetSelectedTab(frame) ~= 2 then frame:SelectTab(2) end
        elseif options.garrisonType == C_Garrison.GetLandingPageGarrisonType() and C_Garrison.HasGarrison(options.garrisonType) then
            landingPage(options.garrisonType, follower == Enum.GarrisonFollowerType.FollowerType_6_0_Boat and 3 or 2)
        end
    end
    if not SpellCanTargetGarrisonMission() or not Garrison_LoadUI() then return end
    if GarrisonMissionFrame:IsShown() then
        if PanelTemplates_GetSelectedTab(GarrisonMissionFrame) ~= 1 then GarrisonMissionFrame_SelectTab(1) end
        local list = GarrisonMissionFrame.MissionTab.MissionList
        if PanelTemplates_GetSelectedTab(list) ~= 2 then GarrisonMissionListTab_SetTab(list.Tab2) end
    elseif C_Garrison.HasGarrison(Enum.GarrisonType.Type_6_0_Garrison) then
        landingPage(Enum.GarrisonType.Type_6_0_Garrison, 1)
        local progress = GarrisonLandingPageReport.InProgress
        if PanelTemplates_GetSelectedTab(GarrisonLandingPageReport) ~= progress then GarrisonLandingPageReport_SetTab(progress) end
    end
end

local function handlesMouse(button, event)
    for _, region in ipairs(GetMouseFoci()) do
        if region and region.HandlesGlobalMouseEvent and region:HandlesGlobalMouseEvent(button, event) then return true end
    end
end
local function addFrame(request, frame)
    request.frames = request.frames or {}
    table.insert(request.frames, frame)
end
function methods.HandleGlobalMouseEvent(_, event, button)
    local down = event == "GLOBAL_MOUSE_DOWN"
    if IsMouseButton(button) and GetConvertedKeyOrButton(button) == GetBindingKey("TOGGLEPINGLISTENER") then
        C_Ping.TogglePingListener(down)
    end
    if not handlesMouse(button, event) then UIDropDownMenu_HandleGlobalMouseEvent(button, event) end
    if not down or button ~= "LeftButton" or IsModifierKeyDown() then return end
    local focus = GetCurrentKeyBoardFocus()
    if not focus or not focus.ClearFocus or (focus.HasStickyFocus and focus:HasStickyFocus()) then return end
    local request = { AddFrame = addFrame }
    EventRegistry:TriggerEvent("UI.QueryStickyFocusFrames", request)
    for _, mouse in ipairs(GetMouseFoci()) do
        if mouse == focus then return end
        for _, box in ipairs(request.frames or {}) do
            if box:IsShown() and DoesAncestryInclude(box, mouse) then return end
        end
    end
    focus:ClearFocus()
end

function methods.HandleHideHyperlinkTooltip() GameTooltip_HideEventHyperlink() end
function methods.HandleInviteToPartyConfirmation(_, _, ...) OnInviteToPartyConfirmation(...) end
function methods.HandleIslandCompleted(_, _, map, winner) IslandsPartyPoseFrame_TryShow(map, winner) end
function methods.HandleLoadingScreenEnabled() TopBannerManager_LoadingScreenEnabled() end
function methods.HandleLoadingScreenDisabled() TopBannerManager_LoadingScreenDisabled() end
function methods.HandleInstanceResetWarning(_, _, warning, seconds)
    ChatFrameUtil.AddSystemMessage(string.format(warning, SecondsToTime(seconds, nil, 1)))
end
function methods.HandleLootBindConfirm(_, _, slot)
    local _, item, _, _, quality = GetLootSlotInfo(slot)
    local color = ColorManager.GetColorDataForItemQuality(quality)
    StaticPopup_Show("LOOT_BIND", color and color.hex..item.."|r" or item, nil, slot)
end
function methods.HandleMacroActionForbidden(_, _, name)
    AddonTooltip_ActionBlocked(name)
    StaticPopup_Show("MACRO_ACTION_FORBIDDEN")
end
function methods.HandleHeirloomUpgradeTargetingChanged(_, _, pending)
    if pending and not DISALLOW_FRAME_TOGGLING then ShowHeirloomsJournalToClosestUpgradeablePage() end
end
function methods.HandleHeirloomsUpdated(dispatcher, _, item, reason)
    if not CollectionsJournal and item and reason == "NEW" then
        dispatcher.newHeirlooms = dispatcher.newHeirlooms or {}
        dispatcher.newHeirlooms[item] = true
    end
end
function methods.HandlePartyInviteRequest(_, _, name, tank, healer, damage, realm, shard, multiple, guid, quest)
    FlashClientIcon()
    local _, color, related = SocialQueueUtil_GetRelationshipInfo(guid)
    if related then name = color..name..FONT_COLOR_CODE_CLOSE end
    if tank or healer or damage then
        StaticPopupSpecial_Show(LFGInvitePopup)
        LFGInvitePopup_Update(name, tank, healer, damage, multiple, quest)
        return
    end
    local text = string.format(GetPartyInviteString(realm, shard), name)
    if WillAcceptInviteRemoveQueues() then text = text.."\n\n"..ACCEPTING_INVITE_WILL_REMOVE_QUEUE end
    if quest then ShowQuestSessionGroupInviteReceivedConfirmation(name, text)
    else StaticPopup_Show("PARTY_INVITE", text) end
end

-- Camelot
function methods.HandleLFGEnabledStateChanged()
    SetLookingForGroupUIAvailable(C_LFGInfo.IsGroupFinderEnabled())
end
