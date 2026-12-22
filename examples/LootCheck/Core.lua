-- Fictional drops only. No inventory, loot or server calls.
local addon, ns = ...
local L = setmetatable({}, { __index = function(_, key) return key end })
local items = {
    { id = 8101, name = L["Oathkeeper"], slot = L["Shield"], stat = L["+12 Defense"], lore = L["Its crest has outlasted three kings."] },
    { id = 8102, name = L["Grimoire of Ash"], slot = L["Off hand"], stat = L["+20 Fire damage"], lore = L["Even the margins are hot to the touch."] },
    { id = 8103, name = L["Aster’s Star"], slot = L["Trinket"], stat = L["+16 Intellect"], lore = L["A piece of the night sky, caught in gold."], epic = true },
    { id = 8104, name = L["Ironveil"], slot = L["Plate helm"], stat = L["+14 Stamina"], lore = L["Made for the guardians of the lower gate."] },
    { id = 8105, name = L["Lifespring"], slot = L["Ring"], stat = L["+21 Healing"], lore = L["A tiny leaf stirs beneath the stone."] },
    { id = 8106, name = L["Frostfall"], slot = L["One-hand sword"], stat = L["+14 Agility"], lore = L["Snow gathers along the edge."] },
    { id = 8107, name = L["Crown of Sparks"], slot = L["Mail helm"], stat = L["+18 Strength"], lore = L["An ember glows behind the visor."], epic = true },
    { id = 8108, name = L["The Tidecaller"], slot = L["Off hand"], stat = L["+19 Spirit"], lore = L["It hums with the sound of distant rain."] },
    { id = 8109, name = L["Nightwatch"], slot = L["Shield"], stat = L["+24 Stamina"], lore = L["Carry a little of the night with you."], epic = true },
    { id = 8110, name = L["Keeper’s Signet"], slot = L["Ring"], stat = L["+12 Agility"], lore = L["A promise, sealed with a single stone."] },
    { id = 8111, name = L["Winter Codex"], slot = L["Off hand"], stat = L["+28 Frost damage"], lore = L["The pages turn in an unseen wind."] },
    { id = 8112, name = L["Emberglass Blade"], slot = L["Two-hand sword"], stat = L["+26 Strength"], lore = L["A vein of fire runs through the glass."], epic = true },
}
local media = "Interface\\AddOns\\LootCheck\\Media\\"
local ROW, PAGE, WIDTH = 50, 5, 244
local panel = CreateFrame("Frame", nil, UIParent)
panel:SetSize(564, 378)
panel:SetPoint("LEFT", UIParent, "LEFT", 24, 0)
panel:SetFrameStrata("HIGH")
panel:Hide()
ns.panel, ns.rows = panel, {}

local function place(region, parent, x, y, width, height)
    region:SetSize(width, height)
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    return region
end

local function texture(parent, layer, x, y, width, height, file)
    local t = place(parent:CreateTexture(nil, layer), parent, x, y, width, height)
    if file then t:SetTexture(media .. file .. ".tga") end
    return t
end

local function fill(parent, x, y, width, height, r, g, b)
    local t = texture(parent, "BACKGROUND", x, y, width, height)
    t:SetColorTexture(r, g, b, 1)
    return t
end

local function label(parent, text, x, y, width, height, size, align)
    local s = place(parent:CreateFontString(nil, "OVERLAY", "GameFontNormal"), parent, x, y, width, height)
    s:SetFont("Fonts\\FRIZQT__.TTF", size)
    s:SetJustifyH(align or "LEFT")
    s:SetTextColor(0.85, 0.86, 0.86)
    s:SetText(text)
    return s
end

local function tint(s, item)
    if item.epic then s:SetTextColor(0.87, 0.63, 1) else s:SetTextColor(0.48, 0.77, 1) end
end

fill(panel, 0, 0, 564, 378, 0.48, 0.36, 0.17)
fill(panel, 1, 1, 562, 376, 0.05, 0.06, 0.08)
fill(panel, 1, 1, 562, 41, 0.13, 0.13, 0.14)
texture(panel, "ARTWORK", 14, 10, 22, 22, "chest")
label(panel, L["LootCheck"], 44, 6, 184, 30, 19):SetTextColor(1, 0.84, 0.55)
label(panel, L["Cinderfall Keep"], 305, 7, 242, 28, 13, "RIGHT")
label(panel, L["LOOT TABLE"], 15, 45, 133, 24, 11)
local counter = label(panel, "", 146, 45, 107, 24, 11, "RIGHT")
texture(panel, "ARTWORK", 266, 42, 297, 174, "hero")
local icon = texture(panel, "OVERLAY", 356, 60, 118, 118)
local quality = label(panel, "", 272, 201, 285, 24, 11, "CENTER")
quality:SetTextColor(1, 0.84, 0.55)
ns.name = label(panel, "", 270, 224, 289, 29, 21, "CENTER")
local stat = label(panel, "", 270, 254, 289, 22, 14, "CENTER")
stat:SetTextColor(0.45, 1, 0.72)
local lore = label(panel, "", 280, 279, 269, 40, 12, "CENTER")
lore:SetTextColor(0.9, 0.8, 0.64)

local scroll = place(CreateFrame("ScrollFrame", nil, panel), panel, 11, 70, WIDTH, PAGE * ROW)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(WIDTH, #items * ROW)
scroll:SetScrollChild(content)
ns.scroll = scroll
local locked, hint, runID, choosing
local function move(offset)
    if not locked then scroll:SetVerticalScroll(math.max(0, math.min(offset, (#items - PAGE) * ROW))) end
end

local function display(index)
    local item = items[index]
    icon:SetTexture(media .. "loot-" .. item.id .. ".tga")
    local tracked = LootCheckDB.itemID == item.id
    counter:SetText(L["%d of %d"]:format(index, #items))
    hint:SetText(tracked and L["Tracked drop · ID %d"]:format(item.id) or L["Pick a drop to track it."])
    quality:SetText((item.epic and L["Epic · %s"] or L["Rare · %s"]):format(item.slot))
    ns.name:SetText(item.name)
    tint(ns.name, item)
    stat:SetText(item.stat)
    lore:SetText(item.lore)
    for i, row in ipairs(ns.rows) do
        local selected = tracked and i == index
        row.marker:SetShown(selected)
        row.edge:SetShown(selected)
        if selected then row.bg:SetColorTexture(0.23, 0.18, 0.11, 1)
        else row.bg:SetColorTexture(0.075, 0.09, 0.11, 1) end
    end
end

local function hold(text)
    locked = true
    ns.first:Hide()
    ns.next:Hide()
    ns.last:Hide()
    hint:SetText(text)
end

local function prepareReload()
    LootCheckDB.heldRun = runID
    hold(L["Press Run on the CheckThat card."])
end

for i, item in ipairs(items) do
    local row = place(CreateFrame("Button", nil, content), content, 0, (i - 1) * ROW, WIDTH, ROW)
    ns.rows[i] = row
    row.bg = fill(row, 0, 0, WIDTH, ROW - 1, 0.075, 0.09, 0.11)
    row.edge = texture(row, "BORDER", 0, 0, 3, ROW - 1)
    row.edge:SetColorTexture(1, 0.78, 0.39, 1)
    texture(row, "ARTWORK", 8, 6, 37, 37, "loot-" .. item.id)
    row.title = label(row, item.name, 53, 5, 161, 20, 13)
    tint(row.title, item)
    label(row, item.slot, 53, 25, 162, 18, 11)
    row.marker = texture(row, "ARTWORK", 220, 15, 17, 19, "bookmark")
    row:SetScript("OnClick", function()
        if locked then return end
        LootCheckDB.itemID = item.id
        display(i)
        CheckThat.Report(addon, "version", 100)
        CheckThat.Report(addon, "selected", item.id)
        if choosing and item.id == 8112 then prepareReload() end
    end)
end

fill(panel, 1, 329, 562, 48, 0.10, 0.11, 0.13)
local function control(x, text, action)
    local b = place(CreateFrame("Button", nil, panel), panel, x, 338, 72, 30)
    local bg = fill(b, 0, 0, 72, 30, 0.21, 0.25, 0.30)
    label(b, text, 1, 0, 70, 30, 12, "CENTER")
    b:SetScript("OnEnter", function() bg:SetColorTexture(0.35, 0.29, 0.17, 1) end)
    b:SetScript("OnLeave", function() bg:SetColorTexture(0.21, 0.25, 0.30, 1) end)
    b:SetScript("OnClick", action)
    return b
end
ns.first = control(14, L["First"], function() move(0) end)
ns.next = control(94, L["Next"], function() move(scroll:GetVerticalScroll() + PAGE * ROW) end)
ns.last = control(174, L["Last"], function() move(#items * ROW) end)
hint = label(panel, "", 254, 336, 292, 34, 12, "RIGHT")
hint:SetTextColor(1, 0.84, 0.55)
scroll:EnableMouseWheel(true)
scroll:SetScript("OnMouseWheel", function(_, delta) move(scroll:GetVerticalScroll() - delta * ROW) end)

local function open(id)
    locked, runID = false, id
    panel:Show()
    scroll:UpdateScrollChildRect()
    for _, b in ipairs({ ns.first, ns.next, ns.last }) do b:Show() end
    local saved = LootCheckDB.itemID
    local index = #items
    for i, item in ipairs(items) do
        if saved == item.id then index = i; break end
    end
    display(index)
    local item = items[index]
    local restore = saved == item.id
    if restore then move(math.max(0, index - PAGE) * ROW)
    elseif saved then move(0)
    else move((#items - PAGE) * ROW) end
    if runID and LootCheckDB.heldRun == runID then hold(L["Can you read the whole name?"]) end
end

CheckThat.Entry(addon, "choose", function()
    -- A retake may return to an already open reload card. Hold the drop
    -- on the click as well as when the reload card first opens.
    choosing = true
    if locked then
        LootCheckDB.heldRun = nil
        open(runID)
    end
end)
CheckThat.Entry(addon, "prepareReload", prepareReload)
CheckThat.Entry(addon, "position", function()
    hold(L["Can you read the whole name?"])
    CheckThat.Report(addon, "selected", LootCheckDB.itemID or 0)
    CheckThat.Report(addon, "offset", math.floor(scroll:GetVerticalScroll() + 0.5))
end)

panel:RegisterEvent("PLAYER_LOGIN")
panel:SetScript("OnEvent", function()
    panel:UnregisterEvent("PLAYER_LOGIN")
    LootCheckDB = LootCheckDB or {}
    if CheckThat.ActiveRun(addon) then
        CheckThat.Report(addon, "restored", LootCheckDB.itemID or 0)
    end
    CheckThat.OnRun(addon, function(event, info)
        if event == "start" then
            open(info.runId)
        else
            choosing, LootCheckDB.heldRun = false, nil
            panel:Hide()
        end
    end)
end)
