-- Snapshot level 9 globals and the stock load catalogue before testing selected windows.
-- A frame name is not evidence that a script ran, a control works or a window paints.
local toc, path = ...
local rows, panels = {}, {}
for line in io.lines(path) do
    local id, addon = line:match("^([%w_%.]+)\t([%w_%-]+)$")
    assert(id and addon, "invalid window probe row")
    rows[#rows + 1] = {id, addon}
end
local installed, dynamicText, shown
local function dialog(id, def)
    local key = id:match("^StaticPopupDialogs%.(.+)$")
    if not key or type(def) ~= "table" then return "-" end
    -- The pool belongs to the simulator. Require independent proof of a stock
    -- definition before checking the labels. Never invoke a button callback.
    local stock = false
    for field, fn in pairs(def) do
        if type(fn) == "function" and installed[id.."."..field] == "blizzard-ui" then stock = true end
    end
    if not stock then return "registry" end
    if dynamicText(key) then return "dynamic" end
    if def.OnShow or def.OnHide or def.OnLoad or def.OnCancel and def.OnButton2 then return "handler" end
    if type(def.text) ~= "string" or def.text == "" or type(def.button1) ~= "string"
        or def.button1 == "" then return "labels" end
    if def.hasEditBox or def.hasConfirmationEditBox or def.hasMoneyInputFrame or def.hasItemFrame
        or def.hasMoneyFrame or def.cancels then return "context" end
    -- Only substitute simple arguments accepted by the two text slots. Use
    -- different values to catch a swapped or repeated argument.
    local args = {}
    local remaining = def.text:gsub("%%%%", ""):gsub("%%([sd])", function(kind)
        local n = #args + 1
        args[n] = kind == "s" and ("Sample"..n) or n
        return ""
    end)
    if #args > 2 or remaining:find("%%") then return "format" end
    local expected = def.text:format(unpack(args))
    for i = 1, 4 do
        if def["DisplayButton"..i] or type(def["button"..i]) == "function" then return "context" end
    end
    for _ = 1, 2 do
        local frame = StaticPopup_Show(key, unpack(args))
        assert(frame and frame:IsShown() and StaticPopup_FindVisible(key) == frame, id.." did not open")
        assert(frame.Text:GetText() == expected, id.." text")
        for i = 1, 4 do
            local button, label = frame.ButtonContainer["Button"..i], def["button"..i]
            assert(button:IsShown() == (label ~= nil), id.." button "..i)
            if label then assert(button:GetText() == label, id.." label "..i) end
        end
        StaticPopup_Hide(key)
        assert(not frame:IsShown() and not StaticPopup_FindVisible(key), id.." did not close")
    end
    return "reopened" .. #args
end
local boundaries = {
    {"BankFrame", function(ctx) ctx.state({bank={open=true}}) end,
        function(ctx) ctx.state({bank={open=false}}) end},
    {"QuestFrame", function(ctx) ctx.character({questgiver={available={{id=110,title="A task"}}}}) end,
        function(ctx) ctx.character({questgiver={available={}}}) end},
    {"GossipFrame", function(ctx) ctx.character({gossip={text="Hello",options={}}}) end,
        function() C_GossipInfo.CloseGossip() end},
    {"AddonCompartmentFrame", function() AddonCompartmentFrame:RegisterAddon({text="Probe"}); AddonCompartmentFrame:OpenMenu() end,
        function() AddonCompartmentFrame:CloseMenu() end},
    {"ContainerFrame1", function() ToggleBackpack() end, function() CloseBackpack() end},
    {"CharacterFrame", function() ToggleCharacter("PaperDollFrame") end},
    {"SettingsPanel", function()
        local category = Settings.RegisterVerticalLayoutCategory("Probe")
        Settings.RegisterAddOnCategory(category)
        Settings.OpenToCategory(category:GetID())
    end},
    {"FriendsFrame", function() ToggleFriendsFrame() end},
    {"LFGParentFrame", function() LFGParentFrame:Show() end},
    {"TradeSkillFrame", function(ctx) ctx.character({tradeskill={open=true,recipes={}}}) end},
    {"ProfessionsBookFrame", function(ctx) ctx.character({tradeskill={open=true,recipes={}}}) end},
}
local function boundary(ctx, id, open, close)
    open(ctx)
    ctx.advance(0)
    local frame = rawget(_G, id)
    local observation = "absent"
    if type(frame) == "table" then
        local visibility = frame:IsVisible() and "visible" or frame:IsShown() and "shown but obscured" or "hidden"
        observation = ("%s %gx%g"):format(visibility, frame:GetWidth(), frame:GetHeight())
    end
    if close then close(ctx)
    elseif type(frame) == "table" and frame:IsShown() then HideUIPanel(frame) end
    ctx.advance(0)
    return observation
end
local function probe(ctx)
    local definitions = {}
    for _, row in ipairs(rows) do
        local id, addon = unpack(row)
        if not panels[addon] then
            local _, _, _, ok, reason = C_AddOns.GetAddOnInfo(addon)
            panels[addon] = ok and (C_AddOns.IsAddOnLoadOnDemand(addon) and "demand" or "listed")
                or reason or "unknown"
        end
        local value = _G
        for key in id:gmatch("[^.]+") do
            if type(value) ~= "table" then value = nil; break end
            value = rawget(value, key)
        end
        row[2] = panels[addon]
        row[3] = type(value) == "table" and rawget(value, "kind") or type(value)
        if id:match("^StaticPopupDialogs%.") then definitions[id] = value end
    end
    -- A popup can allocate children. Freeze the startup observations first.
    for _, row in ipairs(rows) do
        assert(#shown == 0, "dialog pool must start empty")
        row[4] = dialog(row[1], definitions[row[1]])
    end
    assert(#shown == 0, "dialog left open")
    local selected = {}
    for _, row in ipairs(rows) do row[5] = "-"; selected[row[1]] = row end
    for _, check in ipairs(boundaries) do
        local row = selected[check[1]]
        if row then row[5] = boundary(ctx, unpack(check)) end
    end
end
local result = dofile("tools/entry_runner.lua").run({toc=toc, level=9, steps={{hook="snapshot"}}},
    {hooks={snapshot=probe}, loaded=function(_, st)
        installed, dynamicText, shown = st.installedFrom, st.dynamicPopupText, st.shownPopups
    end})
for _, step in ipairs(result.steps) do assert(step.ok, step.detail) end
assert(result.ok and #result.handledErrors == 0 and (result.uiSourceProviders or 0) > 0, "stock window startup failed")
for _, row in ipairs(rows) do io.write(table.concat(row, "\t"), "\n") end
