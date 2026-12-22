-- Level 9 additions to the harness dialog pool. Both clients use Blizzard_StaticPopup/StaticPopup.lua
-- and Blizzard_StaticPopup_Game/GameDialog.lua. Keep one set of shown frames for the public helpers.
local st, shown, pool = ...
st.shownPopups = shown
local g, popup, conditions, queue = _G, {}, {}, {}
local fullscreen
-- GameDialog.lua fills these labels on the first tick. Their format arguments
-- are the time and unit, which do not come from StaticPopup_Show.
popup.spell = { SPELL_CONFIRMATION_PROMPT=true, SPELL_CONFIRMATION_PROMPT_ALERT=true,
    SPELL_CONFIRMATION_WARNING=true, SPELL_CONFIRMATION_WARNING_ALERT=true }
popup.deferred = {
    PREMADE_GROUP_LEADER_CHANGE_DELIST_WARNING=true,
    DEATH=true, CAMP=true, PLUNDERSTORM_LEAVE=true, QUIT=true, DUEL_OUTOFBOUNDS=true, RECOVER_CORPSE=true,
    RESURRECT=true, RESURRECT_NO_SICKNESS=true, INSTANCE_BOOT=true, GARRISON_BOOT=true, INSTANCE_LOCK=true,
    CONFIRM_SUMMON=true, CONFIRM_SUMMON_SCENARIO=true, CONFIRM_SUMMON_STARTING_AREA=true, BFMGR_INVITED_TO_ENTER=true,
    AREA_SPIRIT_HEAL=true, CONFIRM_REMOVE_COMMUNITY_MEMBER=true, CONFIRM_DESTROY_COMMUNITY_STREAM=true,
    ON_BATTLEFIELD_AUTO_QUEUE=true, ON_BATTLEFIELD_AUTO_QUEUE_EJECT=true, ON_WORLD_PVP_QUEUE=true,
    CONFIRM_RUNEFORGE_LEGENDARY_CRAFT=true, ANIMA_DIVERSION_CONFIRM_CHANNEL=true,
}
st.dynamicPopupText = function(key) return popup.spell[key] or popup.deferred[key] end
local function parent() return fullscreen or g.GetAppropriateTopLevelParent() or g.UIParent end
local function visit(fn, reverse)
    -- A callback can hide its dialog and change both lists.
    local list = {}
    for _, d in ipairs(shown) do list[#list + 1] = d end
    for _, d in ipairs(st.specialPopups or {}) do if d:IsShown() then list[#list + 1] = d end end
    for i = 1, #list do
        local d = list[reverse and #list + 1 - i or i]
        if d:IsShown() then fn(d) end
    end
end
st.visitPopups = visit
function g.StaticPopup_AddDialog(d) pool[#pool + 1] = d end
function g.StaticPopup_RemoveDialog(d)
    -- Both clients call tIndexOf with the dialog alone. With no index this pops
    -- the final pool entry. Do not infer a search by identity from the API name.
    table.remove(pool, g.tIndexOf(d))
end
function g.StaticPopup_AddDefinition(which, definition) g.StaticPopupDialogs[which] = definition end
function g.StaticPopup_SetButtonText(which, index, label) g.StaticPopupDialogs[which]["button" .. index] = label end
function g.StaticPopup_AddShowCondition(fn) conditions[#conditions + 1] = fn end
function popup.allowed(info, data)
    for _, condition in ipairs(conditions) do
        if condition(info, data) ~= true then
            if info.OnCancel then info.OnCancel(nil, data) end
            return false
        end
    end
    return true
end
function g.StaticPopup_Queue(which, a, b, data, frame, onHide)
    queue[#queue + 1] = {which, a, b, data, frame, onHide}
end
function g.StaticPopup_CheckQueuedDialogs()
    if queue[1] and not g.StaticPopup_IsAnyDialogShown() then
        g.StaticPopup_Show(unpack(queue[1], 1, 6))
        table.remove(queue, 1)
    end
end
function g.StaticPopup_IsAnyDialogShown()
    local any = false
    visit(function() any = true end)
    return any
end
function g.StaticPopup_IsSpecial(d) return d.special end
function g.StaticPopup_IsLastDisplayedFrame(frame)
    local last
    visit(function(d) if not d.hasFixedPosition then last = d end end)
    return last == frame
end
function g.StaticPopup_HideAllExcept(which)
    visit(function(d) if d.which ~= which then d:Hide() end end, true)
end
function g.StaticPopup_HideAll()
    visit(function(d)
        local info = g.StaticPopupDialogs[d.which]
        if not info or not info.explicitAcknowledge then d:Hide() end
    end, true)
end
local function token(prefix, kind) return (prefix or "NOTIFICATION_") .. (kind or "GENERIC") end
function g.StaticPopup_ShowNotification(prefix, kind, message)
    local key = token(prefix, kind)
    if not g.StaticPopupDialogs[key] then
        g.StaticPopupDialogs[key] = { text = "", button1 = g.OKAY, timeout = 0, whileDead = 1,
            OnShow = function(d, msg) d:GetTextFontString():SetText(msg) end }
    end
    g.StaticPopup_Show(key, nil, nil, message)
end
function g.StaticPopup_HideNotification(prefix, kind) g.StaticPopup_Hide(token(prefix, kind)) end
function g.StaticPopup_ReparentDialogs()
    visit(function(d) d:SetParent(parent()); d:SetFrameStrata("DIALOG") end)
end
function g.StaticPopup_SetFullScreenFrame(frame)
    if frame then fullscreen = frame; g.StaticPopup_ReparentDialogs() end
end
function g.StaticPopup_ClearFullScreenFrame() fullscreen = nil; g.StaticPopup_ReparentDialogs() end
function g.StaticPopup_SetUpPosition(d)
    d:SetParent(parent())
    d:SetFrameStrata("DIALOG")
    local info = d.dialogInfo
    d.hasFixedPosition = info and (info.GetReservedDialogFrame or info.AnchorDialogFrame)
    if d.hasFixedPosition then
        if info.AnchorDialogFrame then d:ClearAllPoints(); info.AnchorDialogFrame(d) end
        return
    end
    local previous
    local function position(frame)
        if frame.hasFixedPosition then return end
        frame:ClearAllPoints()
        if previous then frame:SetPoint("TOP", previous, "BOTTOM", 0, 0)
        else frame:SetPoint("TOP", parent(), "TOP", 0, frame.topOffset or -135) end
        previous = frame
    end
    -- Normal dialogs occupy numbered slots. Special frames follow the last occupied slot.
    local placed = false
    visit(function(other)
        if not placed and not d.special and (other.special or other:GetID() > d:GetID()) then position(d); placed = true end
        if other == d then placed = true end
        position(other)
    end)
    if not placed then position(d) end
end
function g.StaticPopup_StandardConfirmationTextHandler(box, expected)
    box:GetParent():GetButton1():SetEnabled(box:GetText():upper() == expected:upper())
end
function g.StaticPopup_OnCloseButtonClicked(close, button) close:GetParent():OnCloseButtonClicked(button) end
for _, event in ipairs({"OnHyperlinkClick", "OnHyperlinkEnter", "OnHyperlinkLeave"}) do
    g["StaticPopup_" .. event] = function(d, ...)
        if d:IsShown() then
            local info = g.StaticPopupDialogs[d.which]
            if info and info[event] then info[event](d, ...) end
        end
    end
end
function g.StaticPopup_ReleaseInsertedFrame(d)
    if d.insertedFrame then
        d.insertedFrame:Hide()
        d.insertedFrame:SetParent(nil)
        d.insertedFrame = nil
    end
end
function g.StaticPopup_SetTimeLeft(d, seconds) d.timeleft = seconds end
function g.StaticPopup_SetProgressBarTime(d, duration, remaining)
    if d.dialogInfo and d.dialogInfo.progressBar then d.progressBarDuration, d.timeleft = duration, remaining end
end
function g.StaticPopup_UpdateProgressBar(d, fraction)
    local fill = d.ProgressBarFill
    fill:SetShown(fraction > 0)
    if fraction > 0 then
        fill:SetWidth((d.ProgressBarBorder:GetWidth() - 8) * fraction)
        fill:SetTexCoord(0, fraction, 0, 1)
    end
end
function g.StaticPopup_UpdateSubText(d, info)
    local text = info.subText
    if info.subtextIsTimer and info.timeFormatter then text = text:format(info.timeFormatter:Format(d.timeleft)) end
    d.SubText:SetText(text)
end
function g.StaticPopup_UpdateAll(elapsed)
    visit(function(d)
        if not d.special and not d:IsVisible() then g.StaticPopup_OnUpdate(d, elapsed) end
    end)
end
-- Blizzard_StaticPopup/SharedTemplates.lua. Money fields call OnEnterPressed
-- directly without inheriting the edit box mixin.
local function installEditControls()
    local forever = st.surface.client == "forever"
    local function bind(name, methods)
        local target = name and g[name] or g
        for key, fn in pairs(methods) do
            local path = name and name .. "." .. key or key
            if st.generated[path] and target[key] == st.generated[path] then
                target[key] = fn
                st.generated[path], st.installedFrom[path] = nil, "fake_popup.lua"
                st.installed[#st.installed+1] = path
            end
        end
    end
    local element = {}
    function element:SetOwningDialog(dialog) self.owningDialog = dialog end
    function element:GetOwningDialog() return self.owningDialog end
    function element:GetOwningDialogInfo()
        local d = self:GetOwningDialog()
        return d and d.dialogInfo
    end
    function element:GetOwningDialogData()
        local d = self:GetOwningDialog()
        return d and d.data
    end
    bind("StaticPopupElementMixin", element)
    local edit = g.CreateFromMixins(element)
    local function dialog(box)
        local d = box:GetParent()
        if not d.which then d = d:GetParent() end
        if forever then while not d.which do d = d:GetParent() end end
        return d
    end
    function edit:OnAttributeChanged(attr)
        if attr == "clear-editbox" then
            self:SetText("")
            self:SetSecureText(false)
        end
    end
    function edit:ClearText() self:SetAttribute("clear-editbox", true) end
    function edit:OnEnterPressed()
        local d = dialog(self)
        if self.hasAutoComplete and g.AutoCompleteEditBox_OnEnterPressed(self) then return end
        local callback = g.StaticPopupDialogs[d.which].EditBoxOnEnterPressed
        if callback then callback(self, d.data)
        elseif forever and d.dialogInfo.hasConfirmationEditBox then d:GetButton1():Click() end
    end
    function edit:OnEscapePressed()
        local d = forever and dialog(self) or self:GetParent()
        local callback = g.StaticPopupDialogs[d.which].EditBoxOnEscapePressed
        if callback then callback(self, self:GetParent().data)
        elseif forever and d.dialogInfo.hasConfirmationEditBox then g.StaticPopup_StandardEditBoxOnEscapePressed(self) end
    end
    function edit:OnTextChanged(userInput)
        local parent = self:GetParent()
        if not self.hasAutoComplete or not g.AutoCompleteEditBox_OnTextChanged(self, userInput) then
            local callback = g.StaticPopupDialogs[parent.which].EditBoxOnTextChanged
            if callback then callback(self, parent.data)
            elseif forever and parent.dialogInfo.hasConfirmationEditBox then
                g.StaticPopup_StandardConfirmationTextHandler(self, parent.dialogInfo.confirmationString)
            end
        end
        self.Instructions:SetShown(self:GetText() == "")
    end
    bind("StaticPopupEditBoxMixin", edit)
    if forever then
        bind("StaticPopupDialogNarrationMixin", {
            NarrationShouldIgnoreFocus = function() return true end,
            NarrationGetContext = function() return g.NARRATION_REGION_TYPE_DIALOG end,
            NarrationGetDescription = function(self)
                local text = self.SubText and self.SubText:GetText()
                if text and text ~= "" then return text end
                return nil
            end,
        })
        -- Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua
        bind(nil, {UIPanelStaticPopupSpecialCloseButton_OnClick = function(b) g.StaticPopupSpecial_Hide(b:GetParent()) end})
    else
        -- Blizzard_UIParent/Vanilla/UIParent.lua
        bind(nil, {GetDeathStaticPopup = function() return g.C_GameRules.IsHardcoreActive() and "HARDCORE_DEATH" or "DEATH" end})
    end
end

-- StaticPopup.lua builds this singleton from the active registry. The
-- census already supplies its Event constants, but not its live tables.
local function installPopupEvents()
    local manager, registry = g.PopupEventManager, g.CallbackRegistryMixin
    if st.surface.client ~= "forever" or not manager or not registry then return end
    st.inheritedFrom = st.inheritedFrom or {}
    for key, fn in pairs(registry) do
        local base, path = "CallbackRegistryMixin." .. key, "PopupEventManager." .. key
        local source = st.installedFrom[base]
        if source and type(fn) == "function" and st.generated[path] and manager[key] == st.generated[path] then
            manager[key], st.generated[path] = fn, nil
            st.installedFrom[path], st.inheritedFrom[path] = source, base
            st.installed[#st.installed+1] = path
        end
    end
    if st.inheritedFrom["PopupEventManager.OnLoad"] then
        manager:OnLoad()
        popup.events = manager
    end
end

-- SharedTemplates and GameDialogDefs. Install after UI source so real handlers take priority.
function st.installPopupCallbacks()
    installPopupEvents()
    installEditControls()
    for _, d in ipairs(pool) do popup.initEdit(d) end
    local function fill(key, callbacks)
        local target = g.StaticPopupDialogs[key]
        if not target then return end
        for field, fn in pairs(callbacks) do
            local path = "StaticPopupDialogs." .. key .. "." .. field
            -- Source gossip retains its private MoneyFrame_Update instead of the fixture renderer.
            local privateMoney = path == "StaticPopupDialogs.GOSSIP_CONFIRM.OnShow"
                and st.surface.client == "forever" and st.installedFrom[path] == "blizzard-ui"
            -- Mainline GameDialogDefs reads dialog.Button1 here. The XML puts
            -- Button1 on ButtonContainer, so use the same getter as DELETE_GOOD_ITEM.
            local questButton = path == "StaticPopupDialogs.DELETE_GOOD_QUEST_ITEM.EditBoxOnEnterPressed"
                and st.surface.client == "forever" and st.installedFrom[path] == "blizzard-ui"
            if privateMoney or questButton or st.generated[path] and target[field] == st.generated[path] then
                target[field], st.generated[path], st.installedFrom[path] = fn, nil, "fake_popup.lua"
            end
        end
    end
    -- GameDialogDefs (shared, Classic and Mainline). Only Forever accepts a
    -- GUID independently of the cursor. Never redirect an expired GUID.
    local forever = st.surface.client == "forever"
    -- Blizzard_UIParent/Vanilla/UIParent.lua handles the Era event directly.
    if not forever and not g.UIParent:IsEventRegistered("DELETE_ITEM_CONFIRM") then
        local frame = g.CreateFrame("Frame")
        frame:RegisterEvent("DELETE_ITEM_CONFIRM")
        frame:SetScript("OnEvent", function(_, _, name, quality)
            local good = quality >= g.LE_ITEM_QUALITY_RARE and quality ~= g.LE_ITEM_QUALITY_HEIRLOOM
            g.StaticPopup_Show(good and "DELETE_GOOD_ITEM" or "DELETE_ITEM", name)
        end)
    end
    local function delete(_, data)
        if forever and data and data.itemGUID then g.C_Item.DeleteItem(data.itemGUID)
        else g.DeleteCursorItem() end
    end
    local function resetRefund() g.MerchantFrame_ResetRefundItem() end
    local function updateDelete(d)
        if not g.CursorHasItem() and not (forever and g.InputUtil.IsGamepadUIEnabled()) then d:Hide() end
    end
    local function hideDelete(d)
        g.ChatFrameUtil.FocusActiveWindow()
        d:GetEditBox():SetText("")
        resetRefund()
        if forever and d.which=="DELETE_GOOD_ITEM" and g.GameTooltip:GetOwner()==d then g.GameTooltip:Hide() end
    end
    for _,key in ipairs({"DELETE_ITEM","DELETE_QUEST_ITEM","DELETE_GOOD_ITEM","DELETE_GOOD_QUEST_ITEM"}) do
        local confirm = key:find("GOOD",1,true)
        fill(key,{
            OnAccept=delete, OnCancel=function() g.ClearCursor() end, OnUpdate=updateDelete,
            OnHide=confirm and hideDelete or resetRefund,
            OnShow=function(d)
                d:GetButton1():Disable()
                d:GetButton2():Enable()
                d:GetEditBox():SetFocus()
            end,
            EditBoxOnTextChanged=function(box)
                g.StaticPopup_StandardConfirmationTextHandler(box,g.DELETE_ITEM_CONFIRM_STRING)
            end,
            EditBoxOnEscapePressed=function(box) box:GetParent():Hide(); g.ClearCursor() end,
            EditBoxOnEnterPressed=function(box,data)
                local d=box:GetParent()
                if d:GetButton1():IsEnabled() then delete(d,data); d:Hide() end
            end,
        })
    end
    local function refund(item,equipped)
        g.MerchantFrame.refundItem,g.MerchantFrame.refundItemEquipped=item,equipped
    end
    for path,fn in pairs({MerchantFrame_SetRefundItem=refund,MerchantFrame_ResetRefundItem=function() refund() end}) do
        if st.generated[path] and g[path]==st.generated[path] then
            g[path],st.generated[path],st.installedFrom[path]=fn,nil,"fake_popup.lua"
        end
    end
    -- Blizzard_StaticPopup_Game/GameDialogDefs.lua. The normal summon
    -- temporarily locks decline. Scenario and starting-area offers do not.
    local function lockDecline(d,seconds)
        if d.ticker then d.ticker:Cancel() end
        local button=d:GetButton2()
        local label=button:GetText()
        d.originalHideOnEscape,d.hideOnEscape=d.hideOnEscape,false
        d.declineTimeLeft=seconds or .5
        local fmt=g.CreateFromMixins(g.SecondsFormatterMixin)
        fmt:Init(0,g.SecondsFormatter.Abbreviation.OneLetter,true)
        fmt:SetStripIntervalWhitespace(true)
        local function update()
            button:Disable()
            button:SetText(("%s (%s)"):format(label,fmt:Format(d.declineTimeLeft)))
        end
        update()
        d.ticker=g.C_Timer.NewTicker(.5,function()
            d.declineTimeLeft=d.declineTimeLeft-.5
            if d.declineTimeLeft>0 then update() return end
            d.ticker:Cancel()
            button:Enable()
            button:SetText(label)
            d.hideOnEscape=d.originalHideOnEscape
            d.originalHideOnEscape,d.declineTimeLeft,d.ticker=nil,nil,nil
        end)
    end
    st.lockDecline=lockDecline
    local function showSummon(d)
        d.timeleft = g.C_SummonInfo.GetSummonConfirmTimeLeft()
        if d.which == "CONFIRM_SUMMON" then lockDecline(d) end
    end
    fill("PARTY_INVITE",{
        OnShow=function(d) d.inviteAccepted=nil; lockDecline(d) end,
        OnAccept=function(d) g.AcceptGroup(); d.inviteAccepted=1 end,
        OnCancel=function() g.DeclineGroup() end,
        OnHide=function(d)
            if not d.inviteAccepted then g.DeclineGroup(); d:Hide() end
        end,
    })
    local function summonText(d, _, seconds)
        local c = g.C_SummonInfo
        local minutes = seconds >= 60
        return d.dialogInfo.text:format(c.GetSummonConfirmSummoner() or "", c.GetSummonConfirmAreaName(),
            minutes and math.ceil(seconds/60) or seconds, minutes and g.MINUTES or g.SECONDS)
    end
    for _, key in ipairs({"CONFIRM_SUMMON","CONFIRM_SUMMON_SCENARIO","CONFIRM_SUMMON_STARTING_AREA"}) do
        fill(key, { OnShow=showSummon, GetExpirationText=summonText,
            OnUpdate=function(d) d:GetButton1():SetEnabled(not g.UnitAffectingCombat("player") and g.PlayerCanTeleport()) end,
            OnAccept=function() g.C_SummonInfo.ConfirmSummon() end,
            OnCancel=function() g.C_SummonInfo.CancelSummon() end })
    end
    local function spellText(d, _, seconds)
        local fmt = g.CreateFromMixins(g.SecondsFormatterMixin)
        fmt:Init(0,g.SecondsFormatter.Abbreviation.None,true,true)
        return d.dialogInfo.text.." "..g.TIME_REMAINING.." "..fmt:Format(seconds)
    end
    for key in pairs(popup.spell) do
        fill(key,{OnAccept=function(_, id) g.AcceptSpellConfirmationPrompt(id) end,
            OnCancel=function(_, id) g.DeclineSpellConfirmationPrompt(id) end,
            GetExpirationText=spellText})
    end
    fill("CONFIRM_LOOT_ROLL",{OnAccept=function(_,id,choice) g.ConfirmLootRoll(id,choice) end})
    fill("CONFIRM_LOOT_DISTRIBUTION",{OnAccept=function(_,source)
        if source == "LootWindow" then g.MasterLooterFrame_GiveMasterLoot()
        elseif st.surface.client == "era" and source == "LootHistory" then g.LootHistoryDropdown_GiveMasterLoot() end
    end})
    fill("CONFIRM_LEAVE_INSTANCE_PARTY", {OnAccept=function()
        if g.IsInGroup(g.LE_PARTY_CATEGORY_INSTANCE) then g.LeaveInstanceParty() end
    end})
    -- Classic and Mainline GameDialogDefs.lua override the shared conversion prompts.
    if st.surface.client == "era" then
        fill("CONVERT_TO_RAID", {OnAccept=function(_, name)
            g.ConvertToRaid()
            g.C_PartyInfo.InviteUnit(name)
        end})
        fill("LFG_LIST_AUTO_ACCEPT_CONVERT_TO_RAID", {OnAccept=function() g.ConvertToRaid() end})
    else
        fill("CONVERT_TO_RAID", {OnAccept=function(_, name) g.C_PartyInfo.ConfirmInviteUnit(name) end})
        fill("LFG_LIST_AUTO_ACCEPT_CONVERT_TO_RAID", {OnAccept=function() g.C_PartyInfo.ConfirmConvertToRaid() end})
    end
    do
        local function boot(d)
            d.timeleft = g.GetInstanceBootTimeRemaining()
            if d.timeleft <= 0 then d:Hide() end
        end
        local function expiry(d,data,left)
            local early = forever and g.ClassicExpansionAtMost(g.LE_EXPANSION_BURNING_CRUSADE)
                or not forever and g.GetClassicExpansionLevel() < g.LE_EXPANSION_WRATH_OF_THE_LICH_KING
            if not early then return g.GameDialogDefsUtil.GetDefaultExpirationText(d,data,left) end
            if left < 60 then return d.dialogInfo.text:format(g.GetBindLocation(),left,g.SECONDS) end
            return d.dialogInfo.text:format(g.GetBindLocation(),math.ceil(left/60),g.MINUTES)
        end
        for _, key in ipairs({"INSTANCE_BOOT","GARRISON_BOOT"}) do fill(key,{OnShow=boot,GetExpirationText=expiry}) end
        local function dungeon(name,difficulty)
            name = name or ""
            if difficulty ~= "" then name = g.DUNGEON_NAME_WITH_DIFFICULTY:format(name,difficulty) end
            return g.NORMAL_FONT_COLOR_CODE..name..g.FONT_COLOR_CODE_CLOSE
        end
        local function enter(label)
            local data,tip = label:GetOwningDialogData(),g.GameTooltip
            tip:SetOwner(label:GetOwningDialog(),"ANCHOR_BOTTOM")
            if data.encountersComplete > 0 then
                tip:SetText(g.BOSSES)
                for i=1,data.encountersTotal do
                    local name,_,killed = g.GetInstanceLockTimeRemainingEncounter(i)
                    local color = killed and g.RED_FONT_COLOR or g.GREEN_FONT_COLOR
                    tip:AddDoubleLine(name,killed and g.BOSS_DEAD or g.BOSS_ALIVE,color.r,color.g,color.b,color.r,color.g,color.b)
                end
            else tip:SetText(g.ALL_BOSSES_ALIVE) end
            tip:Show()
        end
        for path,fn in pairs({GetDungeonNameWithDifficulty=dungeon,InstanceLock_OnEnter=enter}) do
            if st.generated[path] and g[path]==st.generated[path] then
                g[path],st.generated[path],st.installedFrom[path]=fn,nil,"fake_popup.lua"
            end
        end
        local function lockText(d)
            local data = d.data
            local name = (forever and dungeon or g.GetDungeonNameWithDifficulty)(d.name,d.difficultyName)
            local fmt = data.enforceTime and "INSTANCE_LOCK_TIMER" or "INSTANCE_LOCK_WARNING"
            if d.isPreviousInstance then fmt = fmt.."_PREVIOUSLY_SAVED" end
            local msg = g[fmt]:format(name,
                g.SecondsToTime(math.ceil(d.lockTimeleft),nil,1))
            local _, _, total, complete = g.GetInstanceLockTimeRemaining()
            data.encountersTotal, data.encountersComplete = total, complete
            d:SetFormattedText(g.INSTANCE_LOCK_SEPARATOR,msg,g.BOSSES_KILLED:format(complete,total))
            d:Resize("INSTANCE_LOCK")
        end
        local function reply(d, accepted)
            g.RespondInstanceLock(accepted)
            d.name, d.difficultyName, d.lockTimeleft = nil, nil, nil
        end
        fill("INSTANCE_LOCK",{
            textOnEnterScript=enter,textOnLeaveScript=function() g.GameTooltip:Hide() end,
            OnShow=function(d,data)
                d.lockTimeleft, d.isPreviousInstance = g.GetInstanceLockTimeRemaining()
                if data.enforceTime and d.lockTimeleft <= 0 then d:Hide() return end
                local name, _, _, difficulty = g.GetInstanceInfo()
                d.name, d.difficultyName = name, difficulty
                if not data.enforceTime then lockText(d) end
            end,
            OnUpdate=function(d,elapsed)
                if not d.data.enforceTime then return end
                local left = d.lockTimeleft - elapsed
                if left <= 0 then
                    local cancel = g.StaticPopupDialogs.INSTANCE_LOCK.OnCancel
                    if cancel then cancel(d,nil,"timeout") end
                    d:Hide()
                    return
                end
                d.lockTimeleft = left
                lockText(d)
            end,
            OnAccept=function(d) reply(d,true) end,
            OnCancel=function(d,_,reason)
                if reason=="timeout" then d:Hide() else reply(d,false) end
            end,
            DisplayButton2=function(_,data) return data.enforceTime ~= nil end,
        })
    end
    fill("GOSSIP_CONFIRM",{
        OnShow=function(d,data)
            d.MoneyFrame:SetShown(data.cost > 0)
            if data.cost > 0 then g.MoneyFrame_Update(d.MoneyFrame,data.cost) end
            d:Resize()
        end,
        OnAccept=function(_,data)
            local id = st.surface.client == "forever" and data.optionID or data
            g.C_GossipInfo.SelectOption(id,"",true)
        end,
    })
    local function expiration(d, _, seconds)
        local fmt = d.dialogInfo.text
        if seconds < 60 then return fmt:format(seconds, g.SECONDS) end
        return fmt:format(math.ceil(seconds / 60), g.MINUTES)
    end
    local path = "GameDialogDefsUtil.GetDefaultExpirationText"
    if g.GameDialogDefsUtil and st.generated[path] and g.GameDialogDefsUtil.GetDefaultExpirationText == st.generated[path] then
        g.GameDialogDefsUtil.GetDefaultExpirationText = expiration
        st.generated[path], st.installedFrom[path] = nil, "fake_popup.lua"
    end
    for _, key in ipairs({"DEATH", "CAMP", "QUIT", "DUEL_OUTOFBOUNDS", "AREA_SPIRIT_HEAL", "PLUNDERSTORM_LEAVE"}) do
        fill(key, {GetExpirationText = expiration})
    end
    local function accept(d, data) data.callback(d:GetEditBox():GetText()) end
    fill("GENERIC_INPUT_BOX", {
        OnShow = function(d, data)
            d:SetFormattedText(data.text, data.text_arg1, data.text_arg2)
            d:GetButton1():SetText(data.acceptText or g.DONE)
            d:GetButton2():SetText(data.cancelText or g.CANCEL)
            d:GetEditBox():SetMaxLetters(data.maxLetters or 24)
            d:GetEditBox():SetCountInvisibleLetters(not not data.countInvisibleLetters)
        end,
        OnAccept = accept,
        OnCancel = function(_, data) if data.cancelCallback then data.cancelCallback() end end,
        EditBoxOnEnterPressed = function(box, data)
            local d = box:GetParent()
            if d:GetButton1():IsEnabled() then accept(d, data); d:Hide() end
        end,
        EditBoxOnTextChanged = g.StaticPopup_StandardNonEmptyTextHandler,
        EditBoxOnEscapePressed = g.StaticPopup_StandardEditBoxOnEscapePressed,
    })
    fill("GENERIC_DROP_DOWN", {
        OnShow = function(d, data)
            d:SetText(data.text)
            d:GetButton1():SetShown(data.requiresConfirmation)
            d:GetButton2():SetShown(data.requiresConfirmation)
            d.selection = data.defaultOption
            d.Dropdown:SetupMenu(function(_, root)
                local function selected(value) return d.selection == value end
                local function pick(value)
                    if data.requiresConfirmation then d.selection = value
                    else data.callback(value); d:Hide() end
                end
                for _, item in ipairs(data.options) do root:CreateRadio(item.text, selected, pick, item.value) end
            end)
        end,
        OnAccept = function(d, data) if d.selection then data.callback(d.selection) end end,
    })
end
function g.StaticPopup_ShowCustomGenericInputBox(data, inserted)
    g.StaticPopup_Show("GENERIC_INPUT_BOX", nil, nil, data, inserted)
end
function g.StaticPopup_ShowGenericDropdown(text, callback, options, requiresConfirmation, defaultOption)
    g.StaticPopup_Show("GENERIC_DROP_DOWN", nil, nil, {text=text, callback=callback, options=options,
        requiresConfirmation=requiresConfirmation, defaultOption=defaultOption})
end
function g.StaticPopup_OnKeyDown(d, key)
    local binding = g.GetBindingFromClick(key)
    if binding == "SCREENSHOT" then g.RunBinding(binding); return end
    local info = g.StaticPopupDialogs[d.which]
    if not info or info.ignoreKeys then return end
    if binding == "TOGGLEGAMEMENU" then
        if info.escapeHides then d:Hide() end
        if st.surface.client == "forever" and info.OnEscape then info.OnEscape(d, d.data, "clicked"); d:Hide() end
    elseif key == "ENTER" and d.enterClicksFirstButton then
        for index, button in ipairs(d:GetButtons()) do
            if button:IsShown() and button:IsEnabled() then g.StaticPopup_OnClick(d, index); break end
        end
    end
end
function g.StaticPopup_OnAcceptWithSpinner(start, finish, events, delay, d)
    start(d)
    d:GetButton1():Disable()
    d:GetButton2():Disable()
    local timer = g.C_Timer.NewTimer(delay, function() d.DarkOverlay:Show(); d.Spinner:Show() end)
    local oldEvent, oldHide = d:GetScript("OnEvent"), d:GetScript("OnHide")
    for _, event in ipairs(events) do d:RegisterEvent(event) end
    local function complete()
        timer:Cancel()
        d.Spinner:Hide()
        d:SetScript("OnEvent", oldEvent)
        d:SetScript("OnHide", oldHide)
        for _, event in ipairs(events) do d:UnregisterEvent(event) end
        d:Hide()
    end
    d:SetScript("OnEvent", function(self, event, ...)
        if oldEvent then oldEvent(self, event, ...) end
        for _, name in ipairs(events) do
            if name == event and finish(self, event, ...) then complete(); return end
        end
    end)
    d:SetScript("OnHide", function(self)
        if oldHide then oldHide(self) end
        complete()
    end)
    return true
end
function popup.initEdit(d)
    local box = d:GetEditBox()
    g.Mixin(d.Text, g.StaticPopupElementMixin)
    d.Text:SetOwningDialog(d)
    local function attach(button)
        g.Mixin(button, g.StaticPopupElementMixin)
        -- GameDialog.lua SetupButton references the global self.
        button:SetOwningDialog(g.self)
    end
    for _, button in ipairs(d:GetButtons()) do attach(button) end
    attach(d.ExtraButton)
    g.Mixin(box, g.StaticPopupEditBoxMixin)
    box:SetOwningDialog(d)
    box.baseWidth = 130
    box:SetSize(box.baseWidth, 24)
    box:SetPoint("BOTTOM", d, "BOTTOM", 0, 45)
    box.SetDesiredWidth = box.SetWidth
    box.Instructions = box:CreateFontString(nil, "ARTWORK", "UserScaledFontGameDisableSmall")
    box.Instructions:SetPoint("TOPLEFT", 8, 0)
    box.Instructions:SetPoint("BOTTOMRIGHT", -8, 0)
    local setText = box.SetText
    function box:SetText(text)
        setText(self, text)
        if self:IsShown() then
            local changed = self:GetScript("OnTextChanged")
            if changed then changed(self, false) end
        end
    end
    for _, event in ipairs({"OnAttributeChanged", "OnEnterPressed", "OnEscapePressed", "OnTextChanged"}) do
        box:SetScript(event, box[event])
    end
end
function popup.prepare(d, info)
    if d.ticker then
        d.ticker:Cancel()
        d.originalHideOnEscape,d.declineTimeLeft,d.ticker=nil,nil,nil
    end
    if (info.hasMoneyFrame or d.which == "GOSSIP_CONFIRM") and not rawget(d,"MoneyFrame") then
        d.MoneyFrame = g.CreateFrame("Frame",nil,d)
        for _, coin in ipairs({"GoldButton","SilverButton","CopperButton"}) do
            d.MoneyFrame[coin] = g.CreateFrame("Button",nil,d.MoneyFrame)
        end
    end
    if rawget(d,"MoneyFrame") then d.MoneyFrame:SetShown(info.hasMoneyFrame) end
    -- GameDialog.xml names the input and its children. Era resolves the boxes by name.
    local input=rawget(d,"MoneyInputFrame")
    if info.hasMoneyInputFrame and not input then
        local name=d:GetName().."MoneyInputFrame"
        input=g.CreateFrame("Frame",name,d)
        d.MoneyInputFrame=input
        for _,coin in ipairs({"Gold","Silver","Copper"}) do
            local box=g.CreateFrame("EditBox",name..coin,input)
            box:SetText("")
            input[coin:lower()]=box
        end
    end
    if input then
        input:SetShown(not info.hasMoneyFrame and info.hasMoneyInputFrame)
        local enter=info.EditBoxOnEnterPressed and g.StaticPopupEditBoxMixin.OnEnterPressed or nil
        for _,box in ipairs({input.gold,input.silver,input.copper}) do box:SetScript("OnEnterPressed",enter) end
    end
    if not d.SubText then
        if not rawget(d:GetEditBox(), "ClearText") then popup.initEdit(d) end
        function d:SetText(text) self.Text:SetText(text) end
        -- Approximate content height without the XML button and inset geometry.
        function d:Resize()
            local money = rawget(self,"MoneyFrame")
            self:SetHeight(self.Text:GetStringHeight() + (money and money:IsShown() and money:GetHeight() or 0))
        end
        d.AlertIcon, d.DarkOverlay, d.Spinner = d:CreateTexture(), d:CreateTexture(), g.CreateFrame("Frame", nil, d)
        d.SubText = d:CreateFontString(nil, "ARTWORK", "UserScaledFontGameNormalSmall")
        d.ProgressBarBorder, d.ProgressBarFill = d:CreateTexture(), d:CreateTexture()
        function d:OnCloseButtonClicked()
            if self.dialogInfo.OnCloseClicked then self.dialogInfo.OnCloseClicked(self, self.data) end
            self:Hide()
        end
    end
    d.AlertIcon:Hide()
    d.DarkOverlay:Hide()
    d.Spinner:Hide()
    if st.surface.client == "forever" and info.confirmationString then
        info.hasConfirmationEditBox = g.InputUtil.IsMKBUIEnabled()
        info.requiresConfirmation = true
    end
    g.GameDialogMixin.SetTextScripts(d,info)
    g.GameDialogMixin.SetupEditBox(d, info)
    d.ExtraButton:SetShown(info.extraButton~=nil)
    if info.extraButton then
        d.ExtraButton:Enable()
        d.ExtraButton:SetText(info.extraButton)
        d.ExtraButton:SetWidth(math.max(128,d.ExtraButton:GetTextWidth()+40))
    end
    if info.hasDropdown and not d.Dropdown then d.Dropdown = g.CreateFrame("DropdownButton", nil, d) end
    if d.Dropdown then d.Dropdown:SetShown(info.hasDropdown) end
    if info.enterClicksFirstButton then d:SetScript("OnKeyDown", g.StaticPopup_OnKeyDown) end
    d.SubText:SetShown(info.subText ~= nil)
    if info.subText then g.StaticPopup_UpdateSubText(d, info) end
    d.progressBarDuration = nil
    d.ProgressBarBorder:SetWidth(d:GetWidth() - 8)
    d.ProgressBarBorder:SetShown(info.progressBar)
    d.ProgressBarFill:SetShown(info.progressBar)
    d.startDelay, d.acceptDelay = nil, nil
    if info.StartDelay then d.startDelay = info.StartDelay(d) else d.acceptDelay = info.acceptDelay end
    d:GetButton2():Enable()
    d:GetButton1():SetEnabled(not d.acceptDelay and (not d.startDelay or d.startDelay <= 0))
    if d.insertedFrame then d.insertedFrame:SetParent(d); d.insertedFrame:Show() end
    g.StaticPopup_SetUpPosition(d)
end
function popup.tick(d, info, elapsed)
    if d.timeleft > 0 then
        if info.subtextIsTimer and info.timeFormatter then g.StaticPopup_UpdateSubText(d, info)
        elseif not d.startDelay then
            local left = math.ceil(d.timeleft)
            if info.GetExpirationText then d.Text:SetText(info.GetExpirationText(d, d.data, left)) end
            if info.GetExpirationSubText then d.SubText:SetText(info.GetExpirationSubText(d, d.data, left)) end
            if d.progressBarDuration then g.StaticPopup_UpdateProgressBar(d, d.timeleft / d.progressBarDuration) end
        end
    end
    if d.startDelay then
        d.startDelay = d.startDelay - elapsed
        if d.startDelay <= 0 then
            d.startDelay = nil
            d.Text:SetFormattedText(info.text, d.Text.text_arg1, d.Text.text_arg2)
            d:GetButton1():Enable()
            return
        end
        if info.GetExpirationText then d.Text:SetText(info.GetExpirationText(d, d.data, math.ceil(d.startDelay))) end
    end
    if d.acceptDelay then
        d.acceptDelay = d.acceptDelay - elapsed
        local button = d:GetButton1()
        if d.acceptDelay <= 0 then
            button:Enable()
            button:SetText(info.button1)
            d.acceptDelay = nil
            if info.OnAcceptDelayExpired then info.OnAcceptDelayExpired(d, d.data) end
        else
            button:Disable()
            button:SetText(math.ceil(d.acceptDelay))
        end
    end
    if info.OnUpdate then info.OnUpdate(d, elapsed, d.data) end
end
return popup
