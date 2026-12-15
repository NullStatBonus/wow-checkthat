local addon, ns = ...
ns.revision = SeedLib.revision
local button = CreateFrame("Button", nil, UIParent)
ns.button = button
local active
CheckThat.OnRun(addon, function(event, info)
    active = event == "start" and info or nil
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
        if SeedDB.old then
            SeedDB.count = SeedDB.old
            SeedDB.old = nil
        end
        ns.row = 1
        if CheckThat.ActiveRun(addon) then CheckThat.Report(addon, "restored", SeedDB.count or 0) end
    elseif event == "BAG_UPDATE" then
        local owner = active
        if owner then
            C_Timer.After(0.1, function()
                if owner == active then CheckThat.Report(addon, "ready", 1) end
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
