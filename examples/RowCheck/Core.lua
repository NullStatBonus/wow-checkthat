-- Standalone test fixture. The panel exists only for a CheckThat run.
local addon, ns = ...
local L = setmetatable({}, { __index = function(_, key) return key end })
local panel = CreateFrame("Frame", nil, UIParent)
ns.panel = panel
panel:SetSize(220, 170)
panel:SetPoint("LEFT", UIParent, "LEFT", 48, 0)
panel:Hide()

local function button(label, anchor)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(184, 26)
    b:SetPoint(anchor, panel, anchor)
    b:SetText(label)
    return b
end
ns.selectLast = button(L["Select row 12"], "TOP")
ns.check = button(L["Check position"], "BOTTOM")

local scroll = CreateFrame("ScrollFrame", "RowCheckScroll", panel, "UIPanelScrollFrameTemplate")
ns.scroll = scroll
scroll:SetSize(176, 96)
scroll:SetPoint("LEFT", panel, "LEFT", 8, 0)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(176, 288)
scroll:SetScrollChild(content)
for i = 1, 12 do
    local row = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -(i - 1) * 24)
    row:SetSize(168, 24)
    row:SetJustifyH("LEFT")
    row:SetText(L["Row %d"]:format(i))
    if i == 12 then ns.last = row end
end

local function showSelection()
    local selected = RowCheckDB.selected == 12
    ns.last:SetText(selected and L["Row 12 (selected)"] or L["Row 12"])
    scroll:SetVerticalScroll(selected and 192 or 0)
end

ns.selectLast:SetScript("OnClick", function()
    RowCheckDB.selected = 12
    showSelection()
    CheckThat.Report(addon, "version", 100)
    CheckThat.Report(addon, "selected", RowCheckDB.selected)
end)
local function reportPosition()
    CheckThat.Report(addon, "selected", RowCheckDB.selected or 0)
    CheckThat.Report(addon, "offset", math.floor(scroll:GetVerticalScroll() + 0.5))
end
ns.check:SetScript("OnClick", reportPosition) -- older manual plans
CheckThat.Entry(addon, "position", function()
    ns.selectLast:Hide()
    ns.check:Hide()
    reportPosition()
end)

panel:RegisterEvent("ADDON_LOADED")
panel:SetScript("OnEvent", function(_, _, name)
    if name ~= addon then return end
    RowCheckDB = RowCheckDB or {}
    if CheckThat.ActiveRun(addon) then
        CheckThat.Report(addon, "restored", RowCheckDB.selected or 0)
    end
    CheckThat.OnRun(addon, function(event, info)
        if event == "start" then
            ns.selectLast:Show()
            -- The bundled plan measures position automatically on the final card.
            -- Keep the manual control for other plans, including older imports.
            ns.check:SetShown(info.digest ~= "12624de6")
            panel:Show()
            showSelection()
        else
            panel:Hide()
        end
    end)
end)
