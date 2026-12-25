-- The stock settings panel as addons use it (#1113): open a category by its ID, change a control, close, and open again.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function rows()
    local out = {}
    SettingsPanel.Container.SettingsList.ScrollBox:ForEachFrame(function(row) out[#out + 1] = row end)
    return out
end
local function names(list, key)
    local out = {}
    for i, frame in ipairs(list) do out[i] = frame[key] and frame[key]:GetText() or "?" end
    return table.concat(out, ",")
end
local function categories()
    local out = {}
    SettingsPanel.CategoryList.ScrollBox:ForEachFrame(function(row) if row.Label then out[#out + 1] = row end end)
    return out
end
local function register(name, db)
    local category = Settings.RegisterVerticalLayoutCategory(name)
    local on = Settings.RegisterAddOnSetting(category, name .. "_ON", "on", db, "boolean", name .. " on", true)
    Settings.CreateCheckbox(category, on, "tip")
    local size = Settings.RegisterAddOnSetting(category, name .. "_SIZE", "size", db, "number", name .. " size", 5)
    Settings.CreateSlider(category, size, Settings.CreateSliderOptions(1, 10, 1), "tip")
    Settings.RegisterAddOnCategory(category)
    return category, on
end

W.both("an addon category opens with its rows, a click changes the saved value, and it opens again", function(ctx)
    local db = { on = true }
    local category = register("Probe", db)
    local other = register("Alpha", {})
    T.eq(SettingsPanel:IsShown(), false)

    Settings.OpenToCategory(category:GetID())
    ctx.advance(0.1)
    T.eq(SettingsPanel:IsVisible(), true)
    T.eq(SettingsPanel:GetCurrentCategory(), category)
    T.eq(SettingsPanel.Container.SettingsList.Header.Title:GetText(), "Probe")
    T.eq(names(categories(), "Label"), "Alpha,Probe")
    T.eq(names(rows(), "Text"), "Probe on,Probe size")

    local check = rows()[1].Checkbox
    T.eq(check:GetChecked(), true)
    ctx.click(check)
    T.eq(db.on, false)
    T.eq(rows()[1].Checkbox, check) -- the row stays, so a control a test holds stays the one on the screen
    T.eq(check:GetChecked(), false)
    ctx.click(check)
    T.eq(db.on, true)
    ctx.click(check)
    rows()[2].SliderWithSteppers.Slider:SetValue(7)
    T.eq(db.size, 7)
    ctx.click(rows()[2].SliderWithSteppers.Forward)
    T.eq(db.size, 8)
    ctx.click(rows()[2].SliderWithSteppers.Back)
    T.eq(db.size, 7)

    ctx.click(categories()[1])
    T.eq(SettingsPanel:GetCurrentCategory(), other)
    T.eq(names(rows(), "Text"), "Alpha on,Alpha size")

    ctx.click(SettingsPanel.CloseButton)
    T.eq(SettingsPanel:IsShown(), false)
    Settings.OpenToCategory(category:GetID())
    ctx.advance(0.1)
    T.eq(SettingsPanel:IsVisible(), true)
    T.eq(SettingsPanel:GetCurrentCategory(), category)
    T.eq(rows()[1].Checkbox:GetChecked(), false)
    T.eq(rows()[2].SliderWithSteppers.Slider:GetValue(), 7)
end, "returned []", nil, true)

W.both("a long category shows the rows in view, and its scroll bar moves them", function(ctx)
    local db, category = {}, Settings.RegisterVerticalLayoutCategory("Long")
    for i = 1, 40 do
        local setting = Settings.RegisterAddOnSetting(category, "LONG_" .. i, "row" .. i, db, "boolean", "Row " .. i, false)
        Settings.CreateCheckbox(category, setting, "tip")
    end
    Settings.RegisterAddOnCategory(category)
    local short = register("Short", {})
    local list = SettingsPanel.Container.SettingsList
    local function check(first, last)
        ctx.advance(0.1)
        local left, bottom, width, height = list.ScrollBox:GetRect()
        local shown, above, seen = rows(), nil, {}
        T.ok(#shown > 5 and #shown < 40)
        for _, row in ipairs(shown) do
            local x, y, w, h = row:GetRect()
            T.ok(w > 0 and h > 0 and x >= left - 0.1 and x + w <= left + width + 0.1)
            T.ok(y < bottom + height and y + h > bottom) -- in view, whole or in part
            T.ok(not above or y + h <= above + 0.1)
            above, seen[row.Text:GetText()] = y, true
        end
        T.eq(seen["Row 1"], first)
        T.eq(seen["Row 40"], last)
    end
    Settings.OpenToCategory(category:GetID())
    check(true, nil)
    T.eq(list.ScrollBar:IsShown(), true)
    list.ScrollBox:ScrollToEnd()
    check(nil, true)
    Settings.OpenToCategory(short:GetID())
    ctx.advance(0.1)
    T.eq(#rows(), 2)
    T.eq(list.ScrollBar:IsShown(), false)
end, "returned []", nil, true)

W.both("the Game and AddOns tabs choose the category list", function(ctx)
    Settings.OpenToCategory(register("Tabbed", {}):GetID())
    ctx.advance(0.1)
    local panel = SettingsPanel
    T.eq(panel.AddOnsTab:IsSelected(), true)
    ctx.click(panel.GameTab)
    ctx.advance(0.1)
    T.eq(panel.CategoryList:GetCategorySet(), Settings.CategorySet.Game)
    local game = names(categories(), "Label")
    T.ok(game:find(CONTROLS_LABEL, 1, true) and not game:find("Tabbed", 1, true), game)
    ctx.click(panel.AddOnsTab)
    ctx.advance(0.1)
    T.eq(names(categories(), "Label"), "Tabbed")
end, "returned []", nil, true)

W.both("a canvas category shows the addon's own frame, and a subcategory opens under its parent", function(ctx)
    local canvas, page = CreateFrame("Frame"), CreateFrame("Frame")
    canvas:Hide(); page:Hide()
    local shows = {}
    for name, frame in pairs({ canvas = canvas, page = page }) do
        shows[name] = 0
        frame:SetScript("OnShow", function() shows[name] = shows[name] + 1 end)
    end
    local parent = Settings.RegisterCanvasLayoutCategory(canvas, "Canvas")
    local child = Settings.RegisterCanvasLayoutSubcategory(parent, page, "Page")
    Settings.RegisterAddOnCategory(parent)
    Settings.OpenToCategory(child:GetID()) -- the parent's page stays closed
    ctx.advance(0.1)
    T.eq(shows.canvas .. " " .. shows.page, "0 1")
    Settings.OpenToCategory(parent:GetID())
    ctx.advance(0.1)
    T.eq(shows.canvas .. " " .. shows.page, "1 1")
    T.eq(canvas:IsVisible(), true)
    T.eq(canvas:GetParent(), SettingsPanel.Container.SettingsCanvas)
    T.eq(SettingsPanel.Container.SettingsList:IsShown(), false)
    Settings.OpenToCategory(child:GetID())
    ctx.advance(0.1)
    T.eq(canvas:IsVisible(), false)
    T.eq(page:IsVisible(), true)
    T.eq(names(categories(), "Label"), "Canvas,Page")
end, "returned []", nil, true)

W.both("a changed value shows and hides the rows that depend on it", function(ctx)
    local db = { on = false }
    local category = Settings.RegisterVerticalLayoutCategory("Depends")
    local on = Settings.RegisterAddOnSetting(category, "DEPENDS_ON", "on", db, "boolean", "Main", false)
    Settings.CreateCheckbox(category, on, "tip")
    local extra = Settings.RegisterAddOnSetting(category, "DEPENDS_EXTRA", "extra", db, "boolean", "Extra", false)
    Settings.CreateCheckbox(category, extra, "tip"):AddShownPredicate(function() return db.on end)
    local last = Settings.RegisterAddOnSetting(category, "DEPENDS_LAST", "last", db, "boolean", "Last", false)
    Settings.CreateCheckbox(category, last, "tip")
    Settings.RegisterAddOnCategory(category)
    Settings.OpenToCategory(category:GetID())
    ctx.advance(0.1)
    T.eq(names(rows(), "Text"), "Main,Last")
    ctx.click(rows()[1].Checkbox)
    ctx.advance(0.1)
    T.eq(names(rows(), "Text"), "Main,Extra,Last")
    ctx.click(rows()[1].Checkbox)
    ctx.advance(0.1)
    T.eq(names(rows(), "Text"), "Main,Last")
end, "returned []", nil, true)

W.finish()
