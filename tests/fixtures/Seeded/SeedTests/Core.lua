local addon, ns = ...
ns.revision = SeedLib.revision
local button = CreateFrame("Button", nil, UIParent)
ns.button = button
local active, queued
local function enterPreview()
    if SeedDB.previewBackup == nil then SeedDB.previewBackup = SeedDB.preview end
    SeedDB.preview = true
end
CheckThat.OnRun(addon, function(event, info)
    active = event == "start" and info or nil
    if active then
        if ns.loaded then enterPreview() end
    elseif SeedDB.previewBackup ~= nil then
        SeedDB.preview = SeedDB.previewBackup
        SeedDB.previewBackup = nil
    end
end)
button:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 8, -12)
button:SetSize(96, 24)
local overlay = CreateFrame("Button", nil, button)
overlay:SetSize(36, 24)
overlay:SetPoint("RIGHT", button, "RIGHT")
overlay:SetFrameLevel(button:GetFrameLevel() + 1)
local hint = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
hint:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
hint:SetText("Toggle updates")
hint:Hide()
ns.pointerOverlay = overlay
ns.pointerHint = hint
button:SetScript("OnUpdate", function(self)
    hint:SetShown(self:IsMouseMotionFocus())
end)
button:EnableMouseWheel(true)
button:EnableKeyboard(true)
button:SetScript("OnMouseWheel", function(_, delta) ns.row = ns.row - delta end)
button:SetScript("OnKeyDown", function(self, key)
    if key == "ESCAPE" then self:Hide() end
end)
button:SetScript("OnClick", function()
    SeedDB.enabled = not SeedDB.enabled
end)
function ns.openSearch()
    local box = CreateFrame("EditBox", nil, UIParent)
    box:SetSize(160, 24)
    box:SetPoint("CENTER")
    box:SetFontObject("GameFontNormal")
    box:SetAutoFocus(false)
    box:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        local query = self:GetText()
        -- A broad search finishes after the narrower one.
        C_Timer.After(#query == 1 and 0.3 or 0.1, function()
            if self:GetText() == query then ns.result = query end
        end)
    end)
    box:SetScript("OnEnterPressed", function(self)
        ns.submitted = self:GetText()
        self:ClearFocus()
    end)
    return box
end
function ns.openMenu()
    local menu = CreateFrame("Frame", nil, UIParent, "UIDropDownMenuTemplate")
    ns.closes = 0
    DropDownList1:HookScript("OnHide", function() ns.closes = ns.closes + 1 end)
    UIDropDownMenu_Initialize(menu, function(_, level)
        local info = UIDropDownMenu_CreateInfo()
        info.text = "Row options"
        UIDropDownMenu_AddButton(info, level)
    end)
    ToggleDropDownMenu(1, nil, menu, "cursor", 0, 0)
end

local list = CreateFrame("ScrollFrame", nil, UIParent)
ns.list = list
list:SetSize(160, 96)
list:SetPoint("CENTER")
local content = CreateFrame("Frame", nil, list)
content:SetSize(160, 288)
list:SetScrollChild(content)
ns.last = CreateFrame("Button", nil, UIParent)
ns.last:SetSize(160, 24)
ns.last:SetPoint("BOTTOM", list, "TOP")
ns.last:SetScript("OnClick", function()
    SeedDB.selected = 12
    list:SetVerticalScroll(list:GetVerticalScrollRange())
end)

button:RegisterEvent("ADDON_LOADED")
button:RegisterEvent("BAG_UPDATE")
button:RegisterEvent("PLAYER_REGEN_ENABLED")
button:RegisterEvent("PLAYER_MONEY")
button:RegisterEvent("ITEM_DATA_LOAD_RESULT")
function ns.requestItem(itemID)
    ns.pendingItem = itemID
    ns.itemStatus = "loading"
    C_Item.RequestLoadItemDataByID(itemID)
end
button:SetScript("OnEvent", function(_, event, name, success)
    if event == "ADDON_LOADED" and name == addon then
        SeedDB = SeedDB or {}
        ns.loaded = true
        if SeedDB.preview == nil then SeedDB.preview = false end
        if active then enterPreview() end
        if SeedDB.enabled == nil then SeedDB.enabled = true end
        if SeedDB.old then
            SeedDB.count = SeedDB.old
            SeedDB.old = nil
        end
        ns.row = 1
        if SeedDB.selected then
            list:SetVerticalScroll(SeedDB.selected * 24 - list:GetHeight())
        end
        if CheckThat.ActiveRun(addon) then CheckThat.Report(addon, "restored", SeedDB.count or 0) end
    elseif event == "BAG_UPDATE" then
        local owner = active
        if owner and queued ~= owner then
            queued = owner
            C_Timer.After(0.1, function()
                local balance = GetMoney()
                if queued == owner then queued = nil end
                if owner == active then CheckThat.Report(addon, "balance", balance) end
            end)
        end
        if InCombatLockdown() then ns.pending = true else ns.updated = true end
    elseif event == "PLAYER_REGEN_ENABLED" and ns.pending then
        ns.updated = true
    elseif event == "ITEM_DATA_LOAD_RESULT" and name == ns.pendingItem then
        ns.pendingItem = nil
        ns.itemStatus = success and "ready" or "unavailable"
    elseif event == "PLAYER_MONEY" then
        ns.balance = GetMoney()
    end
end)

function ns.makeRow(id)
    local panel = CreateFrame("Frame", "SeedPanel", UIParent)
    local row = CreateFrame("Frame", nil, panel)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.choose = CreateFrame("Button", "$parentChoose", row, "UIPanelButtonTemplate")
    row.icon = row:CreateTexture()
    function row:LoadIcon(file, delay)
        local binding = self.binding
        C_Timer.After(delay, function()
            if self.binding == binding then self.icon:SetTexture(file) end
        end)
    end
    function row:Bind(item)
        self.binding = (self.binding or 0) + 1
        self.item = item
        self.name:SetText(tostring(item))
    end
    row:Bind(id)
    row.choose:SetScript("OnClick", function() ns.picked = row.item end)
    return row
end

function ns.annotate(tip)
    tip:AddLine("Selected item")
end

function ns.makeUnitButton()
    local unitButton = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    unitButton:SetAttribute("unit", "player")
    function ns.selectUnit(unit)
        if InCombatLockdown() then
            ns.pendingUnit = unit
        else
            unitButton:SetAttribute("unit", unit)
        end
    end
    unitButton:RegisterEvent("PLAYER_REGEN_ENABLED")
    unitButton:SetScript("OnEvent", function()
        if ns.pendingUnit then
            ns.selectUnit(ns.pendingUnit)
            ns.pendingUnit = nil
        end
    end)
    return unitButton
end

local function watchLabel(event, update)
    local frame = CreateFrame("Frame", nil, UIParent)
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame:RegisterEvent(event)
    frame:SetScript("OnEvent", function(_, _, ...) update(label, ...) end)
    return label
end

function ns.watchGear(slot)
    return watchLabel("PLAYER_EQUIPMENT_CHANGED", function(label, changed)
        if changed ~= slot then return end
        local id = GetInventoryItemID("player", slot)
        label:SetText(id and tostring(id) or "Empty")
    end)
end

function ns.watchProfession()
    return watchLabel("SKILL_LINES_CHANGED", function(label)
        local primary = GetProfessions()
        local name = primary and GetProfessionInfo(primary)
        label:SetText(name or "None")
    end)
end

function ns.watchPoints()
    return watchLabel("PLAYER_TALENT_UPDATE", function(label)
        local spent = select(7, C_SpecializationInfo.GetSpecializationInfo(1))
        label:SetText(tostring(spent))
    end)
end

function ns.watchBuff()
    return watchLabel("UNIT_AURA", function(label, unit)
        if unit ~= "player" then return end
        local aura = C_UnitAuras.GetAuraDataByIndex(unit, 1, "HELPFUL")
        label:SetText(aura and aura.name or "None")
    end)
end

function ns.watchBagCount(bag, itemID)
    return watchLabel("BAG_UPDATE_DELAYED", function(label)
        local count = 0
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local item = C_Container.GetContainerItemInfo(bag, slot)
            if item and item.itemID == itemID then count = count + item.stackCount end
        end
        label:SetText(tostring(count))
    end)
end

function ns.watchPagedBuff(spellID)
    return watchLabel("UNIT_AURA", function(label, unit)
        if unit == "player" then
            local token, found
            repeat
                local slot
                token, slot = C_UnitAuras.GetAuraSlots(unit, "HELPFUL", 1, token)
                local aura = slot and C_UnitAuras.GetAuraDataBySlot(unit, slot)
                if aura and aura.spellId == spellID then found = aura.name end
            until found or not token
            label:SetText(found or "Missing")
        end
    end)
end

function ns.watchMana()
    local frame = CreateFrame("Frame", nil, UIParent)
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local function refresh()
        label:SetText(("%d/%d"):format(UnitPower("player", 0), UnitPowerMax("player", 0)))
    end
    frame:RegisterEvent("UNIT_POWER_UPDATE")
    frame:RegisterEvent("UNIT_MAXPOWER")
    frame:SetScript("OnEvent", function(_, _, unit, token)
        if unit == "player" and token == "MANA" then refresh() end
    end)
    refresh()
    return label
end
