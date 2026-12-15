local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era loads the stock macro editor before reporting it loaded", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    local detail = W.ok(9, function(ctx)
        local oldSave = MacroFrame_SaveMacro
        local absentBefore = MacroFrame == nil and MacroFrameText == nil
        local loadedWithFrames = false
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("ADDON_LOADED")
        frame:SetScript("OnEvent", function(_, _, addon)
            if addon == "Blizzard_MacroUI" then
                loadedWithFrames = MacroFrame ~= nil and MacroFrameText ~= nil and MacroFrame_SaveMacro ~= oldSave
            end
        end)
        ctx.character({ macros = { { name = "Save", icon = 134400, body = "/say original" } } })
        MacroFrame_LoadUI()
        local loaded = C_AddOns.IsAddOnLoaded("Blizzard_MacroUI")
        if not MacroFrame then return W.J(absentBefore, loaded, loadedWithFrames) end
        local newSave = MacroFrame_SaveMacro
        C_AddOns.LoadAddOn("Blizzard_MacroUI")
        MacroFrame:SetAccountMacros()
        local index, text
        local originalEdit = EditMacro
        EditMacro = function(slot, _, _, body) index, text = slot, body end
        MacroFrameText:SetText("/say updated")
        MacroFrameText:GetScript("OnTextChanged")(MacroFrameText)
        MacroFrame_SaveMacro()
        EditMacro = originalEdit
        return W.J(absentBefore, loaded, loadedWithFrames, MacroFrame_SaveMacro == newSave, index, text, MacroFrame.textChanged)
    end, W.ERA)
    T.eq(detail, "returned [true|true|true|true|1|/say updated|nil]")
end)

test("Era keeps the load-on-demand fallback when stock source is unavailable", function()
    local function fallback()
        local oldSave = MacroFrame_SaveMacro
        local loaded = C_AddOns.LoadAddOn("Blizzard_MacroUI")
        return W.J(loaded, MacroFrame_SaveMacro == oldSave, MacroFrame == nil, MacroFrameText == nil)
    end
    local result = W.Runner.run({ toc = W.ERA, level = 9, steps = { { hook = "load" } } },
        { uiSource = false, hooks = { load = fallback } })
    local step = result.steps[#result.steps]
    T.ok(step.ok, step.detail)
    T.eq(step.detail, "returned [true|true|true|true]")
end)

finish()
