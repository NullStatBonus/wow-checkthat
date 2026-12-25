-- The addon compartment on Forever: what an addon registers, the count, and the menu's click, enter and leave callbacks.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

-- Blizzard's own menu builds other frames, so with its code loaded the handlers run through the menu description.
local function entries(root)
    local out = {}
    for _, entry in root:EnumerateElementDescriptions() do out[#out + 1] = entry end
    return out
end
local function rowOf(menu, i) return menu and rawget(menu, "rows") and menu.rows[i] or nil end
local function hover(entry, row)
    local frame = row or CreateFrame("Button")
    if row then row:GetScript("OnEnter")(row); row:GetScript("OnLeave")(row)
    else entry:HandleOnEnter(frame); entry:HandleOnLeave(frame) end
    return frame
end

W.helpers2("RegisterAddon shows the compartment, and its menu runs the addon's callbacks", "AddonCompartmentFrame", function()
    local seen = {}
    local function note(name) return function(...) seen[#seen + 1] = { name, ... } end end
    T.eq(AddonCompartmentFrame:IsShown(), false)
    AddonCompartmentFrame:RegisterAddon({ text = "Zeta", func = note("zeta") })
    AddonCompartmentFrame:RegisterAddon({ text = "|cffff0000alpha|r", icon = 134400, func = note("click"), funcOnEnter = note("enter"), funcOnLeave = note("leave") })
    T.eq(AddonCompartmentFrame:IsShown(), true)
    T.eq(tostring(AddonCompartmentFrame.Text:GetText()), "2")

    AddonCompartmentFrame:OpenMenu()
    T.eq(AddonCompartmentFrame:IsMenuOpen(), true)
    local root = AddonCompartmentFrame:GetMenuDescription()
    T.eq(root:GetTag(), "MENU_ADDON_COMPARTMENT")
    local entry, row = entries(root)[1], rowOf(AddonCompartmentFrame.menu, 1)
    if row then T.eq(row.fontString:GetText(), "|cffff0000alpha|r") end
    local frame = hover(entry, row)
    if row then row:Click("RightButton") else entry:Pick(MenuInputContext.MouseButton, "RightButton") end
    T.eq(#seen, 3)
    T.eq(seen[1][1], "enter"); T.eq(seen[1][2], frame)
    T.eq(seen[2][1], "leave"); T.eq(seen[2][2], frame)
    T.eq(seen[3][1], "click"); T.eq(seen[3][3].buttonName, "RightButton")
    if row then T.eq(AddonCompartmentFrame:IsMenuOpen(), false) end
end, "returned []", nil, true)

W.both("menu entries take, hook and answer enter and leave callbacks", function()
    local seen = {}
    MenuUtil.CreateContextMenu(UIParent, function(_, root)
        local entry = root:CreateButton("x", function() end)
        T.eq(entry:GetOnEnter(), nil)
        entry:SetOnEnter(function(_, desc) seen[#seen + 1] = desc == entry and "enter" end)
        entry:HookOnEnter(function() seen[#seen + 1] = "hook" end)
        entry:SetOnLeave(function() seen[#seen + 1] = "leave" end)
        seen.entry = entry
    end)
    hover(seen.entry, rowOf(rawget(seen.entry, "menu"), 1))
    T.eq(table.concat(seen, " "), "enter hook leave")
end, "returned []", nil, true)

W.both("a menu entry keeps its callbacks after an initializer, hides its tooltip and leaves on close", function()
    local seen, entry = {}, nil
    local function note(name) return function() seen[#seen + 1] = name end end
    local function open()
        MenuUtil.CreateContextMenu(UIParent, function(_, root)
            entry = root:CreateButton("x", function() end)
            entry:AddInitializer(function(row) row:SetScript("OnEnter", note("initializer")) end)
            entry:SetOnEnter(function(row)
                seen[#seen + 1] = "enter"
                GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                GameTooltip:SetText("tip")
                GameTooltip:Show()
            end)
            entry:SetOnLeave(note("leave"))
        end)
    end
    open()
    local row = rowOf(rawget(entry, "menu"), 1)
    if not row then return end -- Blizzard's own menu
    row:GetScript("OnEnter")(row)
    T.eq(GameTooltip:IsShown(), true)
    row:GetScript("OnLeave")(row)
    T.eq(GameTooltip:IsShown(), false)
    T.eq(table.concat(seen, " "), "enter leave")
end, "returned []", nil, true)

W.finish()
