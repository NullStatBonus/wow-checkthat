-- The stock Mac settings definitions are exported even when startup skips registration.
local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({"era", "forever"}) do
    test(client .. " exposes the stock Mac settings and dialog helpers", function()
        local source = H.uiSourceDir(client)
        if not source then return end
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true,
            gameData = true, level8 = true, level9 = true, uiSource = source })
        for _, name in ipairs({"RegisterMacSettings", "DefineGameSettingsMacOpenUniversalAccessDialog",
            "DefineGameSettingsMacOpenInputMonitoringDialog"}) do
            T.eq(st.installedFrom[name], "blizzard-ui", name)
        end

        T.eq(IsMacClient(), false)
        T.eq(Settings.MAC_CATEGORY_ID, nil)
        local dialogs = {}
        DefineGameSettingsMacOpenUniversalAccessDialog(dialogs)
        DefineGameSettingsMacOpenInputMonitoringDialog(dialogs)
        for _, dialog in pairs(dialogs) do
            T.eq(dialog.showAlert, 1)
            T.eq(dialog.hideOnEscape, false)
            T.eq(type(dialog.OnAccept), "function")
            T.eq(type(dialog.OnShow), "function")
        end
        T.ok(dialogs.MAC_OPEN_UNIVERSAL_ACCESS)
        T.ok(dialogs.MAC_OPEN_INPUT_MONITORING)

        local calls, category = {}, {GetID = function() return 127 end}
        H.stub(Settings, "RegisterVerticalLayoutCategory", function() return category end)
        H.stub(Settings, "SetupCVarCheckbox", function(c, name)
            T.eq(c, category)
            calls[#calls + 1] = name
            return {GetVariable = function() return name end}
        end)
        H.stub(Settings, "SetOnValueChangedCallback", function(name, callback)
            T.eq(name, "MacDisableOsShortcuts")
            T.eq(type(callback), "function")
        end)
        H.stub(Settings, "RegisterCategory", function(c) T.eq(c, category) end)
        RegisterMacSettings()
        T.eq(Settings.MAC_CATEGORY_ID, 127)
        T.same(calls, {"MacDisableOsShortcuts", "MacUseCommandLeftClickAsRightClick"})
    end)
end

finish()
