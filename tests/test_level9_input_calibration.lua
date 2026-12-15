local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local function keyOf(frame, child)
    for key, value in pairs(frame) do
        if type(key) == "string" and value == child then return key end
    end
    return ""
end

local function shape(frame)
    local regions, children = {}, {}
    for i, region in ipairs({ frame:GetRegions() }) do
        regions[i] = {
            type = region:GetObjectType(),
            layer = region:GetDrawLayer(),
            key = keyOf(frame, region),
        }
    end
    for i, child in ipairs({ frame:GetChildren() }) do
        children[i] = { type = child:GetObjectType(), key = keyOf(frame, child) }
    end
    return { regions = regions, children = children }
end

for _, client in ipairs(W.BOTH) do
    test("level 9 W21 " .. client[1] .. ": settings category names and ordering", function()
        W.final(function(_, st)
            local captured = sample(st, "W21")
            local function compare(expected, ...)
                T.eq(select("#", ...), expected.n)
                T.same({ ... }, expected.v)
            end
            T.eq(type(Settings), captured.settings)
            T.eq(SettingsPanel:GetObjectType(), captured.panel)
            T.eq(SETTINGS_SUBCATEGORY_FMT == nil, captured.formatIsNil)
            T.eq(SETTINGS_SUBCATEGORY_FMT or "", captured.format)
            -- CTProbe assigns private negative IDs without advancing the category counter.
            local parent = CreateFromMixins(SettingsCategoryMixin)
            local child = CreateFromMixins(SettingsCategoryMixin)
            parent.subcategories, parent.ID, parent.order, parent.name = {}, -1, -1, "CTProbe Parent"
            child.subcategories, child.ID, child.order, child.name = {}, -2, -2, "CTProbe Child"
            T.eq(select("#", parent:GetQualifiedName()), captured.parentName.n)
            T.eq(#parent:GetQualifiedName(), captured.parentName.v[1].len)
            child:SetParentCategory(parent)
            compare(captured.childName, child:GetQualifiedName())
            compare(captured.hasParent, child:HasParentCategory())
            compare(captured.id, parent:GetID())
            compare(captured.order, parent:GetOrder())
        end, client[2])
    end)

    for _, template in ipairs({ "MinimalSliderTemplate", "OptionsSliderTemplate", "UISliderTemplate" }) do
        test("level 9 W15 " .. client[1] .. ": " .. template, function()
            W.final(function(_, st)
                local slider = CreateFrame("Slider", nil, UIParent, template)
                local expected = sample(st, "W15").sliders[template]
                T.eq(slider:GetOrientation(), expected.orientation)
                T.eq(select("#", slider:GetMinMaxValues()), expected.minmax.n)
                T.same({ slider:GetMinMaxValues() }, expected.minmax.v)
                T.same(shape(slider), expected.shape)
            end, client[2])
        end)
    end

    test("level 9 W15 " .. client[1] .. ": dropdown callbacks, placement and button contents", function()
        W.final(function(_, st)
            local drop = sample(st, "W15").dropdown
            local dd = CreateFrame("Frame", nil, UIParent, "UIDropDownMenuTemplate")
            T.same(shape(dd), drop.template)
            local list, events, count = DropDownList1, {}, 0
            list:HookScript("OnShow", function() events[#events+1] = "OnShow" end)
            list:HookScript("OnHide", function() events[#events+1] = "OnHide" end)
            UIDropDownMenu_Initialize(dd, function(owner, level)
                count = count + 1
                T.eq(owner == dd, drop.selfIsFrame)
                if count == drop.inits then T.eq(level, drop.level) end
                local a, b = UIDropDownMenu_CreateInfo(), UIDropDownMenu_CreateInfo()
                T.same(a, drop.infoKeys)
                a.text, a.value, a.func = "CTProbe A", 1, function() end
                b.text, b.checked, b.func = "CTProbe B", true, function() end
                UIDropDownMenu_AddButton(a, level)
                UIDropDownMenu_AddButton(b, level)
            end)
            ToggleDropDownMenu(1, nil, dd, "cursor", 0, 0)
            T.eq(count, drop.initsAfterToggle)
            T.eq(list:IsShown(), drop.shown)
            T.eq(list.numButtons, drop.numButtons)
            T.eq(list:GetNumPoints(), drop.points)
            T.eq(list:GetFrameStrata(), drop.strata)
            T.ok(math.abs(list:GetHeight() - drop.height) < 0.001)
            T.eq(UIDROPDOWNMENU_OPEN_MENU == dd, drop.owner)
            T.eq(UIDROPDOWNMENU_MENU_LEVEL, drop.menuLevel)
            local first = DropDownList1Button1
            T.eq(first:GetText(), drop.button1.text)
            T.eq(first:IsEnabled(), drop.button1.enabled)
            CloseDropDownMenus()
            T.same(events, drop.events)
        end, client[2])
    end)

    for _, spec in ipairs({
        { "button", "Button" },
        { "editBox", "EditBox" },
        { "itemButton", "ItemButton" },
        { "itemButtonTemplate", "Button", "ItemButtonTemplate" },
        { "buttonPanel", "Button", "UIPanelButtonTemplate" },
        { "editBoxInput", "EditBox", "InputBoxTemplate" },
    }) do
        local key, kind, template = unpack(spec)
        test("level 9 W11 " .. client[1] .. ": " .. (template or kind) .. " region and child shape", function()
            W.final(function(_, st)
                local expected = sample(st, "W11")[key]
                if expected.err then
                    local success, err = pcall(CreateFrame, kind, nil, UIParent, template)
                    T.eq(success, false)
                    T.eq(err, expected.err:match("^[^\n]+"))
                    return
                end
                local frame = CreateFrame(kind, nil, UIParent, template)
                if frame.SetAutoFocus then frame:SetAutoFocus(false) end
                T.same(shape(frame), expected)
            end, client[2])
        end)
    end
end

test("Forever allows an addon-defined ItemButtonTemplate and preserves level 8", function()
    W.withState(8, function()
        T.eq(CreateFrame("Button", nil, UIParent, "ItemButtonTemplate"):GetObjectType(), "Button")
    end, W.FOREVER)
    W.final(function(_, st)
        st.frames.addonTemplates.ItemButtonTemplate = { type = "Button", size = { 17, 21 } }
        local b = CreateFrame("Button", nil, UIParent, "ItemButtonTemplate")
        T.same({ b:GetSize() }, { 17, 21 })
    end, W.FOREVER)
end)

W.finish()
