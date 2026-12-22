local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local getinfo = debug.getinfo

for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. " pinned stock macro editor loads once and saves typed text on close", function()
        local source = H.uiSourceDir(client)
        if not source then return end
        W.withRealData()
        W.withState(9, function(ctx)
            local addon = "Blizzard_MacroUI"
            T.eq(C_AddOns.IsAddOnLoaded(addon), false)
            T.eq(MacroFrame, nil)
            local bootstrap = MacroFrame_SaveMacro
            local loaded = 0
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("ADDON_LOADED")
            listener:SetScript("OnEvent", function(_, _, name)
                if name == addon then
                    loaded = loaded + 1
                    T.ok(MacroFrame and MacroFrameText and MacroFrame_SaveMacro ~= bootstrap)
                end
            end)
            local edits = {}
            hooksecurefunc("EditMacro", function(index, _, _, body) edits[#edits + 1] = { index, body } end)
            ctx.character({ macros = { { name = "Editor", icon = 134400, body = "/say initial" } } })
            if client == "era" then
                T.eq(type(bootstrap), "function")
                bootstrap()
            else
                T.eq(bootstrap, nil)
            end
            T.eq(C_AddOns.IsAddOnLoaded(addon), false)
            T.same(edits, {})
            MacroFrame_LoadUI()
            T.eq(C_AddOns.IsAddOnLoaded(addon), true)
            T.eq(loaded, 1)
            T.ok(getinfo(MacroFrame_SaveMacro, "S").source:match("Blizzard_MacroUI/Blizzard_MacroUI%.lua$"))
            local frame, save = MacroFrame, MacroFrame_SaveMacro
            MacroFrame_Show()
            T.ok(frame:IsShown())
            T.ok(MacroFrameText:IsVisible())
            T.eq(MacroFrameText:GetText(), "/say initial")
            MacroFrameText:SetCursorPosition(#MacroFrameText:GetText())
            ctx.type(MacroFrameText, " updated", false)
            T.eq(MacroFrameText:GetText(), "/say initial updated")
            T.ok(frame.textChanged)
            T.eq(GetMacroBody(1), "/say initial")
            T.same(edits, {})
            HideUIPanel(frame)
            T.eq(frame:IsShown(), false)
            T.eq(GetMacroBody(1), "/say initial updated")
            T.same(edits, { { 1, "/say initial updated" } })
            ctx.advance(0)
            C_AddOns.LoadAddOn(addon)
            MacroFrame_Show()
            T.eq(MacroFrame, frame)
            T.eq(MacroFrame_SaveMacro, save)
            T.eq(loaded, 1)
            T.ok(frame:IsShown())
            T.eq(MacroFrameText:GetText(), "/say initial updated")
            HideUIPanel(frame)
            T.same(edits, { { 1, "/say initial updated" } })
        end, toc, nil, source)
    end)
end

for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. " pinned stock color picker cancels and accepts on native button clicks", function()
        local source = H.uiSourceDir(client)
        if not source then return end
        W.withRealData()
        W.withState(9, function(ctx, st)
            local frame = ColorPickerFrame
            T.eq(st.installedFrom["ColorPickerFrameMixin.SetupColorPickerAndShow"], "blizzard-ui")
            T.eq(frame.SetupColorPickerAndShow, ColorPickerFrameMixin.SetupColorPickerAndShow)
            T.eq(frame:IsShown(), false)
            local cancelled, accepted = {}, {}
            local info = {
                r = 0.4, g = 0.2, b = 0.7, opacity = 0.8, hasOpacity = true,
                cancelFunc = function(previous) cancelled[#cancelled + 1] = previous end,
                swatchFunc = function() accepted[#accepted + 1] = { frame:GetColorRGB() } end,
            }
            frame:SetupColorPickerAndShow(info)
            T.eq(frame:IsVisible(), true)
            T.eq(frame:GetWidth(), client == "era" and 365 or 388)
            T.same({ frame:GetColorRGB() }, { 0.4, 0.2, 0.7 })
            T.eq(frame:GetColorAlpha(), 0.8)
            local cancel = client == "era" and ColorPickerCancelButton or frame.Footer.CancelButton
            local okay = client == "era" and ColorPickerOkayButton or frame.Footer.OkayButton
            T.ok(cancel:IsVisible())
            T.ok(okay:IsVisible())
            ctx.click(cancel)
            T.eq(frame:IsShown(), false)
            T.same(cancelled, { { r = 0.4, g = 0.2, b = 0.7, a = 0.8 } })
            info.hasOpacity = false
            frame:SetupColorPickerAndShow(info)
            T.eq(ColorPickerFrame, frame)
            T.eq(frame:GetWidth(), client == "era" and 305 or 331)
            local picker = client == "era" and frame or frame.Content.ColorPicker
            picker:SetColorRGB(0.1, 0.2, 0.3)
            -- The confirm button calls swatchFunc independently of the native
            -- ColorSelect callback, which this harness does not yet deliver.
            local before = #accepted
            ctx.click(okay)
            T.eq(frame:IsShown(), false)
            T.eq(#accepted, before + 1)
            T.same(accepted[#accepted], { 0.1, 0.2, 0.3 })
            T.eq(#cancelled, 1)
        end, toc, nil, source)
    end)
end

test("forever pinned stock color picker glow falls back to its parent frame", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    W.withRealData()
    W.withState(9, function(ctx)
        local frame = ColorPickerFrame
        T.ok(ctx.uiSourceInstalled("FrameGlowMixin.GetContainerFrame"))
        T.eq(frame.FrameGlow:GetContainerFrame(), frame)
        T.eq(frame.NineSlice, nil)
        T.ok(frame.Border)
        local _, relative = frame.FrameGlow:GetPoint(1)
        T.eq(relative, frame)
    end, W.FOREVER, nil, source)
end)

W.finish()
