-- Classic and Mainline SharedUIPanelTemplates, with Camelot size overrides.
local st,installed,era=...
local function bind(name,methods,live)
    local target=_G[name]
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] or live and st.installedFrom[path]=="blizzard-ui" then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_queuecontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local size={}
function size:OnLoad() self:SetSize(28,28) end
function size:SetMinimizedCVar(cvar) self.cvar=cvar end
function size:SetOnMaximizedCallback(cb) self.maximizedCallback=cb end
function size:SetOnMinimizedCallback(cb) self.minimizedCallback=cb end
function size:SkipResetOnShow(skip) self.skipResetOnShow=skip end
function size:IsMinimized() return self.isMinimized end
function size:SetMinimizedLook() self.MaximizeButton:Hide(); self.MinimizeButton:Show() end
function size:SetMaximizedLook() self.MaximizeButton:Show(); self.MinimizeButton:Hide() end
function size:OnShow()
    if not era and self.isAutomaticAction then self.isAutomaticAction=false
    elseif self.cvar and (era or not self.skipResetOnShow) then
        if GetCVarBool(self.cvar) then self:Minimize() else self:Maximize() end
    end
end
function size:Maximize(automatic,skip)
    if self.maximizedCallback and (era or not skip) then self:maximizedCallback() end
    if self.cvar and (era or not automatic) then SetCVar(self.cvar,0) end
    if not era then self.isMinimized,self.isAutomaticAction=false,automatic end
    self:SetMinimizedLook()
end
function size:Minimize(automatic,skip)
    if self.minimizedCallback and (era or not skip) then self:minimizedCallback() end
    if self.cvar and (era or not automatic) then SetCVar(self.cvar,1) end
    if not era then self.isMinimized,self.isAutomaticAction=true,automatic end
    self:SetMaximizedLook()
end
bind("MaximizeMinimizeButtonFrameMixin",size)

-- QueueStatusFrame reads the native LobbyMatchmakerQueueInfo snapshot.
local capiState = st.capi.get()
local function enumValue(value, limits)
    return type(value) == "number" and value % 1 == 0 and value >= limits.MinValue and value <= limits.MaxValue
end
st.capi.areas.lobbyQueue = function(value)
    if value == false then
        capiState.lobbyQueue = nil
    elseif era then
        -- Era LobbyMatchmakerInfoDocumentation exposes only the membership query.
        assert(type(value) == "table" and type(value.isQueueActive) == "boolean",
            "lobbyQueue needs a boolean isQueueActive or false")
        capiState.lobbyQueue = { isQueueActive = value.isQueueActive }
    else
        assert(type(value) == "table" and type(value.isQueueActive) == "boolean"
            and (value.queueFromMainlineEnabled == nil or type(value.queueFromMainlineEnabled) == "boolean")
            and enumValue(value.playlistEntryID, Enum.PartyPlaylistEntryMeta)
            and enumValue(value.queueState, Enum.PlunderstormQueueStateMeta)
            and value.isQueueActive == (value.queueState ~= Enum.PlunderstormQueueState.None)
            and type(value.queueStartTime) == "number" and value.queueStartTime >= 0 and value.queueStartTime < math.huge,
            "lobbyQueue needs a consistent LobbyMatchmakerQueueInfo record or false")
        capiState.lobbyQueue = { isQueueActive = value.isQueueActive, playlistEntryID = value.playlistEntryID,
            queueState = value.queueState, queueStartTime = value.queueStartTime,
            queueFromMainlineEnabled = value.queueFromMainlineEnabled }
    end
    return {}
end
bind("C_LobbyMatchmakerInfo", {
    IsInQueue = function() return capiState.lobbyQueue ~= nil and capiState.lobbyQueue.isQueueActive end,
})
if era then return end
bind("C_LobbyMatchmakerInfo", {
    GetQueueFromMainlineEnabled = function()
        return capiState.lobbyQueue ~= nil and capiState.lobbyQueue.queueFromMainlineEnabled == true
    end,
    GetCurrQueuePlaylistEntry = function() return capiState.lobbyQueue and capiState.lobbyQueue.playlistEntryID end,
    GetCurrQueueState = function() return capiState.lobbyQueue and capiState.lobbyQueue.queueState end,
    GetQueueStartTime = function() return capiState.lobbyQueue and capiState.lobbyQueue.queueStartTime or 0 end,
    -- Record attempts only. The supplied queue snapshot owns membership.
    EnterQueue = function(playlistEntryID)
        local queue = capiState.lobbyQueue
        if queue and queue.queueFromMainlineEnabled and not queue.isQueueActive
            and not issecretvalue(playlistEntryID) and enumValue(playlistEntryID, Enum.PartyPlaylistEntryMeta) then
            capiState.lobbyQueueRequest = { kind = "enter", playlistEntryID = playlistEntryID }
        end
    end,
    AbandonQueue = function()
        if capiState.lobbyQueue and capiState.lobbyQueue.isQueueActive then
            capiState.lobbyQueueRequest = { kind = "abandon" }
        end
    end,
    RespondToQueuePop = function(accept)
        if type(accept) == "boolean" and capiState.lobbyQueue
            and capiState.lobbyQueue.queueState == Enum.PlunderstormQueueState.Proposed then
            capiState.lobbyQueueRequest = { kind = "respond", accept = accept }
        end
    end,
})

-- Camelot FriendsFrame converts row IDs to zero-based invite indices.
-- UnitPopupShared compares context GUIDs with the local player for party menus.
local function copyPartyRows(rows, copyRow, message)
    assert(type(rows) == "table", message)
    local result = {}
    for index, row in pairs(rows) do
        assert(type(index) == "number" and index % 1 == 0 and index >= 1 and index <= #rows
            and type(row) == "table", message)
        result[index] = copyRow(row)
    end
    for index = 1, #rows do assert(result[index], message) end
    return result
end
local function copyInvite(row)
    assert(type(row.playerName) == "string" and type(row.inviterGUID) == "string",
        "wowLabsParty.invites needs a list of names and GUIDs")
    return { playerName = row.playerName, inviterGUID = row.inviterGUID }
end
local function copyMember(row)
    assert(type(row.playerName) == "string" and type(row.partyMemberGUID) == "string"
        and (row.raceFilename == nil or type(row.raceFilename) == "string")
        and (row.gender == nil or type(row.gender) == "number"), "wowLabsParty.members needs valid member records")
    local member = { playerName = row.playerName, partyMemberGUID = row.partyMemberGUID,
        raceFilename = row.raceFilename, gender = row.gender }
    for _, key in ipairs({ "isLocalPlayer", "isPartyLeader", "isReady" }) do
        assert(row[key] == nil or type(row[key]) == "boolean", "wowLabsParty.members." .. key .. " needs a boolean")
        member[key] = row[key]
    end
    return member
end
st.capi.areas.wowLabsParty = function(value)
    if value == false then
        capiState.wowLabsParty = nil
        return {}
    end
    assert(type(value) == "table" and (value.playerGUID == nil or type(value.playerGUID) == "string"),
        "wowLabsParty needs a party record or false")
    local party = { playerGUID = value.playerGUID, invites = {} }
    for _, key in ipairs({ "isPartyFull", "isPartyLeader", "isAlone", "isPlayerReady", "autoQueue", "canEnterMatchmaking",
        "isFastLogin", "isFindingMatch", "isInPrematch" }) do
        assert(value[key] == nil or type(value[key]) == "boolean", "wowLabsParty." .. key .. " needs a boolean")
        party[key] = value[key]
    end
    for _, key in ipairs({ "playlistEntryID", "autoQueuePlaylistEntryID" }) do
        assert(value[key] == nil or enumValue(value[key], Enum.PartyPlaylistEntryMeta),
            "wowLabsParty." .. key .. " needs a PartyPlaylistEntry")
        party[key] = value[key]
    end
    for _, key in ipairs({ "partySize", "queueStartTimeMS" }) do
        local number = value[key]
        assert(number == nil or (type(number) == "number" and number >= 0 and number % 1 == 0),
            "wowLabsParty." .. key .. " needs a nonnegative integer")
        party[key] = number
    end
    if value.invites ~= nil then
        party.invites = copyPartyRows(value.invites, copyInvite, "wowLabsParty.invites needs a list of names and GUIDs")
    end
    if value.members ~= nil then
        party.members = copyPartyRows(value.members, copyMember, "wowLabsParty.members needs a list of member records")
        assert(party.partySize == nil or party.partySize == #party.members, "wowLabsParty.partySize must match members")
        party.partySize = #party.members
    end
    capiState.wowLabsParty = party
    return {}
end
local function wowLabsParty()
    return capiState.wowLabsParty
end
local function requestPartyInviteResponse(kind, guid)
    local party = wowLabsParty()
    if not party then return end
    for _, invite in ipairs(party.invites) do
        if invite.inviterGUID == guid then
            capiState.wowLabsPartyRequest = { kind = kind, guid = guid }
            return
        end
    end
end
-- PlunderstormLobby and the prematch map read separate flags. These
-- optional snapshots never start matchmaking or change the game mode.
local function partyFlag(path, key, clear)
    return function()
        local party = wowLabsParty()
        if not party or party[key] == nil then
            if st.onDefault then st.onDefault(path) end
            return
        end
        if clear then party[key] = false else return party[key] end
    end
end
bind("C_WowLabsDataManager", {
    IsInPrematch = partyFlag("C_WowLabsDataManager.IsInPrematch", "isInPrematch"),
})
bind("C_WoWLabsMatchmaking", {
    IsFastLogin = partyFlag("C_WoWLabsMatchmaking.IsFastLogin", "isFastLogin"),
    ClearFastLogin = partyFlag("C_WoWLabsMatchmaking.ClearFastLogin", "isFastLogin", true),
    IsFindingMatch = partyFlag("C_WoWLabsMatchmaking.IsFindingMatch", "isFindingMatch"),
    -- MatchmakingQueueDisplay reads a millisecond queue start, playlist and ready status.
    CanEnterMatchmaking = function()
        local party = wowLabsParty()
        return party and party.canEnterMatchmaking
    end,
    GetPartySize = function() local party = wowLabsParty(); return party and party.partySize end,
    GetPartyPlaylistEntry = function() local party = wowLabsParty(); return party and party.playlistEntryID end,
    GetInQueueTimeStart = function() local party = wowLabsParty(); return party and party.queueStartTimeMS end,
    IsPlayerReady = function() local party = wowLabsParty(); return party and party.isPlayerReady end,
    GetAutoQueueOnLogout = function()
        local party = wowLabsParty()
        if party then return party.autoQueue, party.autoQueuePlaylistEntryID end
    end,
    GetCurrentParty = function()
        local party = wowLabsParty()
        if party and party.members then
            local rows = {}
            for index, row in ipairs(party.members) do rows[index] = copyMember(row) end
            return rows
        end
    end,
    GetNumPartyInvites = function()
        local party = wowLabsParty()
        if party then return #party.invites end
    end,
    GetPartyInviteByIndex = function(index)
        local party = wowLabsParty()
        local row = party and type(index) == "number" and party.invites[index + 1]
        if row then return row.playerName, row.inviterGUID end
    end,
    IsPartyFull = function() local party = wowLabsParty(); return party and party.isPartyFull end,
    IsPartyLeader = function() local party = wowLabsParty(); return party and party.isPartyLeader end,
    IsAloneInWoWLabsParty = function() local party = wowLabsParty(); return party and party.isAlone end,
    IsPlayer = function(guid)
        local party = wowLabsParty()
        if party and party.playerGUID ~= nil then return guid == party.playerGUID end
    end,
    -- FriendsFrame invite buttons and UnitPopupShared Glue menu actions.
    AcceptPartyInvite = function(guid) requestPartyInviteResponse("accept", guid) end,
    DeclinePartyInvite = function(guid) requestPartyInviteResponse("decline", guid) end,
    SendPartyInvite = function(accountID)
        if wowLabsParty() and type(accountID) == "number" and accountID > 0 and accountID % 1 == 0 then
            capiState.wowLabsPartyRequest = { kind = "invite", bnetIDAccount = accountID }
        end
    end,
    RemovePlayerFromParty = function(guid)
        if wowLabsParty() and type(guid) == "string" and guid ~= "" then
            capiState.wowLabsPartyRequest = { kind = "remove", guid = guid }
        end
    end,
    LeaveParty = function()
        if wowLabsParty() then capiState.wowLabsPartyRequest = { kind = "leave" } end
    end,
    -- Queue display submits preferences; retain the explicit server snapshot.
    SetPartyPlaylistEntry = function(playlistEntryID)
        if wowLabsParty() and enumValue(playlistEntryID, Enum.PartyPlaylistEntryMeta) then
            capiState.wowLabsPartyRequest = { kind = "playlist", playlistEntryID = playlistEntryID }
        end
    end,
    SetPlayerReady = function(isReady)
        if wowLabsParty() and type(isReady) == "boolean" then
            capiState.wowLabsPartyRequest = { kind = "ready", isReady = isReady }
        end
    end,
    SetAutoQueueOnLogout = function(autoQueue, playlistEntryID)
        if wowLabsParty() and type(autoQueue) == "boolean"
            and (playlistEntryID == nil or enumValue(playlistEntryID, Enum.PartyPlaylistEntryMeta)) then
            capiState.wowLabsPartyRequest = { kind = "autoQueue", autoQueue = autoQueue, playlistEntryID = playlistEntryID }
        end
    end,
})

bind("UIPanelCloseButtonDefaultAnchorsMixin",{OnLoad=function(self)
    self:SetSize(28,28)
    self:ClearAllPoints()
    self:SetPoint("TOPRIGHT",0,3)
end})
local side={}
function side.CalculateTabSizeBasedOnTabArt()
    local art=C_Texture.GetAtlasInfo("common-sidetab")
    return art.width,art.height-5
end
function side:OnLoad() self:InitializeSizeForTabArt(); self:InitializeIconAnchoring() end
function side:InitializeSizeForTabArt() self:SetSize(SidePanelTabButtonMixin.CalculateTabSizeBasedOnTabArt()) end
function side:InitializeIconAnchoring()
    self.Icon:ClearAllPoints()
    self.Icon:SetPoint("CENTER",self:GetFinalIconAnchorOffsets())
end
function side:GetFinalIconAnchorOffsets() return self:GetIconAnchorOffsetsForTabArt() end
function side:GetIconAnchorOffsetsForTabArt() return -4,0 end
function side:GetPressedIconAnchorOffsets()
    local x,y=self:GetFinalIconAnchorOffsets()
    return x+1,y-1
end
function side:OnMouseDown(button)
    if button=="LeftButton" then self.Icon:SetPoint("CENTER",self:GetPressedIconAnchorOffsets()) end
end
function side:OnMouseUp(button,inside)
    if button=="LeftButton" then
        self.Icon:SetPoint("CENTER",self:GetFinalIconAnchorOffsets())
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
    end
    if self.customMouseUpHandler then self:customMouseUpHandler(button,inside) end
end
function side:SetCustomOnMouseUpHandler(handler) self.customMouseUpHandler=handler end
function side:SetFillToInterior(fill,extent)
    self.fillToInterior,self.interiorExtent=fill,extent
    self:UpdateIconInterior()
end
function side:UpdateIconInterior()
    if not self.fillToInterior then return end
    local extent=self.interiorExtent or 50
    self.Icon:SetTexCoord(.03125,.96875,.03125,.96875)
    self.Icon:SetSize(extent,extent)
end
function side:SetChecked(checked)
    if checked and self.activeAtlas then self.Icon:SetAtlas(self.activeAtlas,TextureKitConstants.UseAtlasSize)
    elseif not checked and self.inactiveAtlas then self.Icon:SetAtlas(self.inactiveAtlas,TextureKitConstants.UseAtlasSize) end
    if self.SelectedTexture then self.SelectedTexture:SetShown(checked) end
    self:UpdateIconInterior()
end
function side:GetTooltipTextSetupFunction() return nil end
function side:OnEnter()
    if not self.tooltipText then return end
    local tooltip=GetAppropriateTooltip()
    tooltip:SetOwner(self,"ANCHOR_RIGHT",-4,-4)
    local setup=self:GetTooltipTextSetupFunction()
    if not setup or not setup(tooltip) then tooltip:SetText(self.tooltipText) end
    tooltip:Show()
end
function side:OnLeave() GetAppropriateTooltip():Hide() end
function side:SetTabGlowAnimationPlaying(playing)
    self.TabGlowAnimation:SetPlaying(playing)
end
function side:IsTabGlowAnimationPlaying() return self.TabGlowAnimation:IsPlaying() end
st.clientHooks=st.clientHooks or {}
bind("SidePanelTabButtonMixin",side)
-- Blizzard_ActionBar/Shared/ActionButton.lua leaves this extension point empty.
st.clientHooks["SmallActionButtonMixin.ApplyOverrides"]=true
bind("SmallActionButtonMixin",{ApplyOverrides=function() end})

-- Blizzard_MatchmakingQueueDisplay.lua. All matchmaking state comes from
-- the current client's APIs, allowing fixture changes while the frame is open.
local pick,settings,ready,queue={},{},{},{}
local modes=Enum.PartyPlaylistEntry
local names={"Training","Solo","Duo","Trio"}
local function active(mask,name)
    local flag=Enum.EventRealmQueues["Plunderstorm"..name]
    return bit.band(mask,flag)==flag
end
local function buttonFor(container,id)
    for _,name in ipairs(names) do
        if id==modes[name.."GameMode"] then return container[name] end
    end
end
function pick:OnLoad()
    SelectableButtonMixin.OnLoad(self)
    self.ButtonName:SetText(self.queueTypeString)
    self.Icon:SetAtlas(self.queueTypeIcon)
end
function pick:OnClick()
    EventRegistry:TriggerEvent("MatchmakingQueueType.Selected",self,self.partyPlaylistEntry)
end
function pick:OnEnter()
    if C_Glue.IsOnGlueScreen() then return end
    if not self:IsEnabled() and not C_WoWLabsMatchmaking.IsPartyLeader() then
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:AddLine(ERR_NOT_LEADER,RED_FONT_COLOR:GetRGB())
        GameTooltip:Show()
    end
end
function pick:OnLeave() if not C_Glue.IsOnGlueScreen() then GameTooltip_Hide() end end
function pick:SetSelected(selected)
    SelectableButtonMixin.SetSelectedState(self,selected)
    self.Icon:SetAtlas(selected and self.queueTypeIconSelected or self.queueTypeIcon)
    self.ButtonName:SetTextColor((selected and WHITE_FONT_COLOR or NORMAL_FONT_COLOR):GetRGB())
end
function pick:SetEnabled(enabled)
    self:SetAlpha(enabled and 1 or .5)
    self.ButtonName:SetTextColor((enabled and NORMAL_FONT_COLOR or DISABLED_FONT_COLOR):GetRGB())
    if enabled then self:Enable() else self:Disable() end
end
bind("QueueTypeSelectionButtonMixin",pick)
function settings:OnLoad()
    self:AddDynamicEventMethod(EventRegistry,"MatchmakingQueueType.Selected",self.OnQueueTypeSelected)
    EventRegistry:RegisterCallback("MatchmakingQueue.LeaveQueue",self.OnLeaveQueue,self)
end
function settings:OnShow()
    CallbackRegistrantMixin.OnShow(self)
    self:RegisterEvent("CLIENT_FEATURE_STATUS_CHANGED")
    self:UpdateButtons()
end
function settings:OnHide()
    CallbackRegistrantMixin.OnHide(self)
    self:UnregisterEvent("CLIENT_FEATURE_STATUS_CHANGED")
end
function settings:OnEvent(event) if event=="CLIENT_FEATURE_STATUS_CHANGED" then self:UpdateButtons() end end
local function updateEntry(self,id)
    if self.useLocalPlayIndex then self.localPlayIndex=id; return true end
    return C_WoWLabsMatchmaking.SetPartyPlaylistEntry(id)
end
function settings:OnQueueTypeSelected(button,id)
    if C_WoWLabsMatchmaking.IsPartyLeader() then
        button:SetSelected(true)
        if updateEntry(self,id) and not self.useLocalPlayIndex then
            EventRegistry:TriggerEvent("MatchmakingQueueType.PlayerUpdatedPartyList")
        end
    end
    self:UpdateButtons()
end
function settings:GetQueueType()
    return self.useLocalPlayIndex and self.localPlayIndex or C_WoWLabsMatchmaking.GetPartyPlaylistEntry()
end
function settings:OnLeaveQueue() self:SetPlayerReady(false); self.GameReadyButton:Update() end
function settings:UpdateButtons()
    local c=self.QueueContainer
    local leader=C_WoWLabsMatchmaking.IsPartyLeader()
    local n=C_WoWLabsMatchmaking.GetPartySize()
    local alone=C_WoWLabsMatchmaking.IsAloneInWoWLabsParty()
    local mask=C_GameRules.GetCurrentEventRealmQueues()
    if alone or leader or not C_Glue.IsOnGlueScreen() then
        c.Training:SetShown(not self.isInTrainingMode)
        c.Trio:SetShown(active(mask,"Trio"))
        c.Duo:Show()
        c.Solo:Show()
        c.Training:SetEnabled(leader and active(mask,"Training"))
        c.Trio:SetEnabled(leader and n<=3 and active(mask,"Trio"))
        c.Duo:SetEnabled(leader and n<=2 and active(mask,"Duo"))
        c.Solo:SetEnabled(leader and n<=1 and active(mask,"Solo"))
    else
        for _,name in ipairs(names) do c[name]:Hide() end
    end
    self:UpdateQueueTypeSelection()
    local id=self:GetQueueType()
    for _,name in ipairs({"Trio","Duo","Solo","Training"}) do
        c[name]:SetSelected(leader and id==modes[name.."GameMode"])
    end
    c:Layout()
    if self.GameReadyButton then self.GameReadyButton:Update() end
end
function settings:IsSelectionActive()
    local mask=C_GameRules.GetCurrentEventRealmQueues()
    for _,name in ipairs(names) do
        if self.QueueContainer[name]:IsSelected() then return active(mask,name) end
    end
    return false
end
function settings:UpdateQueueTypeSelection()
    local c=self.QueueContainer
    local current=buttonFor(c,self:GetQueueType())
    if not current or current:IsEnabled() then return end
    for _,name in ipairs(names) do
        if c[name]:IsEnabled() then
            if updateEntry(self,modes[name.."GameMode"]) then
                EventRegistry:TriggerEvent("MatchmakingQueueType.PlayerUpdatedPartyList")
            end
            return
        end
    end
end
function settings:SetPlayerReady(value)
    PlaySound(SOUNDKIT.GS_CHARACTER_SELECTION_ENTER_WORLD)
    C_WoWLabsMatchmaking.SetPlayerReady(value)
    self:GetParent():Update()
end
bind("QueueTypeSettingsFrameMixin",settings)
local readyEvents={"GLUES_RESUMED","LOBBY_MATCHMAKER_PARTY_UPDATE"}
function ready:OnShow() FrameUtil.RegisterFrameForEvents(self,readyEvents); self:Update() end
function ready:OnHide() FrameUtil.UnregisterFrameForEvents(self,readyEvents) end
function ready:OnEvent(event)
    if event=="GLUES_RESUMED" then
        local auto,id=C_WoWLabsMatchmaking.GetAutoQueueOnLogout()
        if auto then
            C_WoWLabsMatchmaking.SetAutoQueueOnLogout(false)
            local parent=self:GetParent()
            local b=buttonFor(parent.QueueContainer,id) or parent.QueueContainer.Training
            if self:IsEnabled() then b:OnClick(); self:OnClick()
            else
                parent.useLocalPlayIndex=true
                parent.autoQueuePartySize=C_WoWLabsMatchmaking.GetPartySize()
                b:OnClick()
            end
        end
    elseif event=="LOBBY_MATCHMAKER_PARTY_UPDATE" then self:Update() end
end
function ready:OnClick() self:GetParent():SetPlayerReady(not C_WoWLabsMatchmaking.IsPlayerReady()) end
function ready:HasValidQueue()
    if not C_WoWLabsMatchmaking.IsPartyLeader() then return true end
    if not self:GetParent():IsSelectionActive() then return false end
    if C_WoWLabsMatchmaking.IsAloneInWoWLabsParty() then return true end
    local mask=C_GameRules.GetCurrentEventRealmQueues()
    local n=C_WoWLabsMatchmaking.GetPartySize()
    return n<=3 and active(mask,"Trio") or n<=2 and active(mask,"Duo")
end
function ready:Update()
    local was=self:IsEnabled()
    self:SetEnabled(C_WoWLabsMatchmaking.CanEnterMatchmaking() and self:HasValidQueue())
    if C_WoWLabsMatchmaking.IsPlayerReady() then
        GlowEmitterFactory:Hide(self)
        self:SetText(CANCEL)
    elseif C_WoWLabsMatchmaking.IsPartyLeader() or C_WoWLabsMatchmaking.IsAloneInWoWLabsParty() then
        self:SetText(WOWLABS_JOIN_GAME)
        GlowEmitterFactory:Hide(self)
    else
        self:SetText(WOWLABS_READY_GAME)
        GlowEmitterFactory:Show(self,GlowEmitterMixin.Anims.GreenGlow,24,0,nil,94)
    end
    if not was and self:IsEnabled() then
        local parent=self:GetParent()
        if C_Glue.IsOnGlueScreen() and parent.useLocalPlayIndex then
            parent.useLocalPlayIndex=false
            if parent.autoQueuePartySize~=C_WoWLabsMatchmaking.GetPartySize() then return end
            local b=buttonFor(parent.QueueContainer,parent.localPlayIndex) or parent.QueueContainer.Training
            b:OnClick()
            self:OnClick()
        end
    end
end
bind("QueueReadyButtonMixin",ready)
bind("LeaveQueueButtonMixin",{OnClick=function() EventRegistry:TriggerEvent("MatchmakingQueue.LeaveQueue") end})
local formatter
function queue:OnLoad() self.currentTimeInQueue=0; self:StartTimer() end
function queue:StartTimer() self.timer=C_Timer.NewTimer(1,GenerateClosure(self.OnTick,self)) end
function queue:ResetTimer()
    self.currentTimeInQueue,self.clientStartTime=0,GetTime()
    self:UpdateTimerText()
    self.timer:Cancel()
    self:StartTimer()
end
function queue:OnTick()
    if not self:IsShown() then return end
    local start=C_WoWLabsMatchmaking.GetInQueueTimeStart()
    self.clientStartTime=self.clientStartTime or GetTime()
    self.currentTimeInQueue=math.floor(GetTime()-(start>0 and start/1000 or self.clientStartTime))
    self:UpdateTimerText()
    self:StartTimer()
end
function queue:UpdateTimerText()
    if not formatter then
        formatter=CreateFromMixins(SecondsFormatterMixin)
        formatter:Init(0,SecondsFormatter.Abbreviation.Truncate,true,true)
    end
    self.TimerTimeText:SetText(formatter:Format(self.currentTimeInQueue))
end
function queue:SetWaiting(waiting)
    self.QueueSquadSize:SetText(WOWLABS_WAITING_ON_OTHER_PLAYERS)
    self.TimerTimeText:SetShown(not waiting)
end
function queue:SetSquadSize(id)
    local name=id==modes.DuoGameMode and "duo" or id==modes.TrioGameMode and "trio" or "solo"
    self.QueueSquadSize:SetText(_G["WOWLABS_FIND_GAME_"..string.upper(name)])
    self.QueueTimerSpinner.QueueSizeIcon:SetAtlas("plunderstorm-glues-queue-pending-spinner-front-"..name)
end
bind("MatchmakingQueueFrameMixin",queue)

-- Blizzard_LFGUtil/Mainline/PvpPopup.lua
local role,roleless,popup={},{},{}
function role:Setup(info)
    self.Texture:SetAtlas(GetIconForRole(info.role,false),TextureKitConstants.IgnoreAtlasSize)
    self.Count:SetFormattedText(PLAYERS_FOUND_OUT_OF_MAX,info.totalAccepted,info.totalRole)
    self:SetFrameLevel(self:GetParent():GetFrameLevel()+1)
    local status=info.totalDeclined>0 and READY_CHECK_NOT_READY_TEXTURE
        or info.totalAccepted==info.totalRole and READY_CHECK_READY_TEXTURE or READY_CHECK_WAITING_TEXTURE
    self.StatusIcon:SetAtlas(status,TextureKitConstants.IgnoreAtlasSize)
    self:Show()
end
function roleless:OnLoad()
    self.Texture:SetAtlas("UI-LFG-RoleIcon-Generic",TextureKitConstants.IgnoreAtlasSize)
    self.StatusIcon:SetAtlas(READY_CHECK_NOT_READY_TEXTURE,TextureKitConstants.IgnoreAtlasSize)
end
function roleless:Setup(info)
    self.Count:SetFormattedText(PLAYERS_FOUND_OUT_OF_MAX,info.numPlayersAccepted,info.totalNumPlayers)
    self.StatusIcon:SetShown(info.numPlayersDeclined>0)
    self:Show()
end
bind("PvpRoleButtonWithCountMixin",role)
bind("PvpRolelessButtonMixin",roleless)
function popup:OnLoad()
    self:RegisterEvent("PVP_ROLE_POPUP_SHOW")
    self:RegisterEvent("PVP_ROLE_POPUP_HIDE")
    self:RegisterEvent("PLAYER_JOINED_PVP_MATCH")
    self.RolePool=CreateFramePool("FRAME",self,"PvpRoleButtonWithCountTemplate")
end
function popup:OnEvent(event,info)
    if event=="PVP_ROLE_POPUP_SHOW" then self.startHide=false; self:Setup(info)
    elseif event=="PLAYER_JOINED_PVP_MATCH" and self:IsShown() then StaticPopupSpecial_Hide(PVPReadyPopup)
    elseif event=="PVP_ROLE_POPUP_HIDE" and self:IsShown() then
        if info==nil then
            PlaySound(SOUNDKIT.LFG_DENIED)
            StaticPopupSpecial_Hide(PVPReadyPopup)
        else self.startHide=true; self:Setup(info) end
    end
end
function popup:Reset()
    self.RolePool:ReleaseAll()
    self.lastRole=nil
    self.RolelessButton:Hide()
end
function popup:GetCenterOffsetBasedOffNumRoles(roles)
    local n=0
    for _,info in ipairs(roles) do if info.totalRole>0 then n=n+1 end end
    return (self:GetWidth()-22*(n-1)-55*n)/2
end
function popup:SetupRole(info,offset)
    local b=self.RolePool:Acquire()
    if self.lastRole then b:SetPoint("LEFT",self.lastRole,"RIGHT",22,0)
    else b:SetPoint("LEFT",offset,40) end
    b:Setup(info)
    return b
end
function popup:SetupRoleButtons(roles)
    local offset=self:GetCenterOffsetBasedOffNumRoles(roles)
    for _,info in ipairs(roles) do
        if info.totalRole>0 then self.lastRole=self:SetupRole(info,offset) end
    end
    if not self.lastRole then StaticPopupSpecial_Hide(PVPReadyPopup) end
end
function popup:SetupRolelessButton(info)
    if info.totalNumPlayers>0 then self.RolelessButton:Setup(info) end
end
function popup:Setup(info)
    self:Reset()
    if #info.roles>0 then self:SetupRoleButtons(info.roles) else self:SetupRolelessButton(info) end
    StaticPopupSpecial_Show(PVPReadyPopup)
    if self.startHide then
        self.myExpirationTime=GetTime()+5
        self:SetScript("OnUpdate",self.OnUpdate)
    else self:SetScript("OnUpdate",nil) end
end
function popup:OnUpdate()
    if self.myExpirationTime<GetTime() then
        StaticPopupSpecial_Hide(PVPReadyPopup)
        self.startHide=false
        self:SetScript("OnUpdate",nil)
    end
end
bind("PVPReadyPopupMixin",popup)
