-- Two short measurements around login, on the probe's own frames only: the height of text and the scale at each stage of
-- loading, and how often a tooltip sets its item when the item was not shown before in this session.
local EVENTS = { "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }
local ITEM = 6948 -- Hearthstone
local FONTS = { "GameFontNormal", "GameFontNormalLarge" }
local text, tooltip = {}, { events = {} }
local holder = CreateFrame("Frame", nil, UIParent)
holder:SetAlpha(0)
local first = {}

local function measure(font)
    local s = holder:CreateFontString(nil, "ARTWORK", font)
    s:SetPoint("CENTER")
    s:SetText("Height Test")
    return s
end
local function stage(name)
    if #text >= 12 then return end
    local row = { stage = name, scale = UIParent:GetEffectiveScale(), screen = UIParent:GetHeight() }
    for _, font in ipairs(FONTS) do
        local fresh = measure(font)
        first[font] = first[font] or fresh
        row[font] = { fresh = fresh:GetStringHeight(), first = first[font]:GetStringHeight(), width = fresh:GetStringWidth() }
    end
    text[#text + 1] = row
end
stage("file load")

local tip, began
local function note(what)
    if began and #tooltip.events < 40 then
        tooltip.events[#tooltip.events + 1] = { what = what, ms = math.floor((GetTime() - began) * 1000 + 0.5), lines = tip:NumLines() }
    end
end
local function show(name)
    note("SetHyperlink " .. name)
    tip:SetOwner(UIParent, "ANCHOR_NONE")
    tip:SetPoint("CENTER")
    tip:SetHyperlink("item:" .. ITEM)
    tip:Show()
    tip:SetAlpha(0)
end
local function cached()
    local read = C_Item and C_Item.IsItemDataCachedByID
    if read then return read(ITEM) end
end
local function startTooltip()
    tip = CreateFrame("GameTooltip", "CTProbeWindowsTooltip", UIParent, "GameTooltipTemplate")
    if tip:HasScript("OnTooltipSetItem") then
        tooltip.script = true
        tip:HookScript("OnTooltipSetItem", function() note("OnTooltipSetItem") end)
    end
    if TooltipDataProcessor and Enum and Enum.TooltipDataType then
        tooltip.processor = true
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(t)
            if t == tip then note("post call") end
        end)
    end
    tooltip.cached = cached()
    began = GetTime()
    show("first")
    C_Timer.After(1, function() tip:Hide() show("second") end)
end

local driver = CreateFrame("Frame")
for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
for _, event in ipairs({ "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "TOOLTIP_DATA_UPDATE" }) do pcall(driver.RegisterEvent, driver, event) end
driver:SetScript("OnEvent", function(self, event, a)
    if event == "ADDON_LOADED" and a ~= "CTProbeWindows" then return end
    if event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        if a == ITEM then note(event) end
        return
    elseif event == "TOOLTIP_DATA_UPDATE" then
        note(event) -- of any tooltip: the event names a data instance, not a frame
        return
    end
    stage(event)
    if event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent(event)
        if CTProbeWindowsDB.extra then return end
        C_Timer.After(1, function() stage("1 s later") startTooltip() end)
        C_Timer.After(4, function()
            if tip then tip:Hide() end
            began = nil
            self:UnregisterAllEvents()
            CTProbeWindowsDB.extra = { text = text, tooltip = tooltip }
        end)
    end
end)
