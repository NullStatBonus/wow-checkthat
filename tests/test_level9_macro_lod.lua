local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever opens the stock macro panel under UIParent after its first load event", function()
    if not H.uiSourceDir("forever") then return end
    local _, result = W.ok(9, function(ctx)
        local name, events = "Blizzard_MacroUI", 0
        local listener = CreateFrame("Frame")
        listener:RegisterEvent("ADDON_LOADED")
        listener:SetScript("OnEvent", function(_, _, addon)
            if addon == name then events = events + 1 end
        end)
        assert(not C_AddOns.IsAddOnLoaded(name), "already loaded")
        assert(CharacterMicroButton.UpdateMicroButton == CharacterMicroButtonMixin.UpdateMicroButton, "missing stock binding")
        assert(TalentMicroButton.talentsOnly and SpellbookMicroButton.spellbookOnly, "missing button modes")
        assert(LFGParentFrame.Tabs == nil and LFGParentFrame.Tab1 == LFGParentFrameTab1, "wrong group finder tab lookup")
        assert(LegacyMicroButton:IsLegacySystemUnlocked() == false, "missing locked Legacy state")
        local bootstrap = ShowMacroFrame
        ShowMacroFrame()
        assert(ShowMacroFrame == bootstrap, "bootstrap replaced")
        local loaded, finished = C_AddOns.IsAddOnLoaded(name)
        assert(loaded and finished and events == 1, "macro load transition")
        assert(MacroFrame and MacroFrame:IsShown() and MacroFrame:GetParent() == UIParent, "macro panel")
        ShowMacroFrame()
        assert(events == 1, "duplicate load")
        local id = Constants.LegacyConsts.LEGACY_REWARD_TRACK_FACTION_ID
        ctx.character({ reputation = { factions = { { id = id, name = "Legacy", major = { renownLevel = 2 } } } } })
        assert(LegacyMicroButton:IsLegacySystemUnlocked() == true, "ignored configured renown")
        assert(select("#", C_MajorFactions.GetCurrentRenownLevel(999999)) == 1
            and C_MajorFactions.GetCurrentRenownLevel(999999) == nil, "changed unrelated renown")
    end, W.FOREVER)
    for _, warning in ipairs(result.warnings) do
        T.ok(not warning:find("MicroButton.UpdateMicroButton", 1, true)
            and not warning:find("MicroButton.Event", 1, true)
            and not warning:find("LFGParentFrame.Tabs", 1, true), warning)
    end
    T.eq(#result.handledErrors, 0)
    T.ok(result.ok)
end)

test("Era loads the stock macro editor before reporting it loaded", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    W.ok(9, dofile("tools/coverage_lod.lua"), W.ERA)
end)

test("Era rejects a startup save that edits the macro before the editor loads", function()
    if not H.uiSourceDir("era") then return end
    local exercise = dofile("tools/coverage_lod.lua")
    W.ok(9, function(ctx)
        MacroFrame_SaveMacro = function() EditMacro(1, nil, nil, "/say early") end
        T.raises(function() exercise(ctx) end, "startup save unexpectedly")
    end, W.ERA)
end)

test("both clients keep the load-on-demand fallback without stock source", function()
    local function fallback()
        local oldSave = MacroFrame_SaveMacro
        local loaded = C_AddOns.LoadAddOn("Blizzard_MacroUI")
        return W.J(loaded, MacroFrame_SaveMacro == oldSave, MacroFrame == nil, MacroFrameText == nil)
    end
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        local result = W.Runner.run({ toc = toc, level = 9, steps = { { hook = "load" } } },
            { uiSource = false, hooks = { load = fallback } })
        local step = result.steps[#result.steps]
        T.ok(step.ok, step.detail)
        T.eq(step.detail, "returned [true|true|true|true]")
    end
end)

finish()
