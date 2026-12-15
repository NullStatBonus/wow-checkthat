-- Exercise the stock replacement through the same XML loader used by level 9.
local getinfo = debug.getinfo
local verified
local function exercise(ctx)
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
    local index, text, count = nil, nil, 0
    hooksecurefunc("EditMacro", function(slot, _, _, body) index, text, count = slot, body, count + 1 end)
    assert(type(oldSave) == "function" and select("#", oldSave()) == 0 and count == 0
        and MacroFrame == nil and MacroFrameText == nil and not C_AddOns.IsAddOnLoaded("Blizzard_MacroUI")
        and GetMacroBody(1) == "/say original", "startup save unexpectedly loaded or edited the macro")
    MacroFrame_LoadUI()
    local loaded = C_AddOns.IsAddOnLoaded("Blizzard_MacroUI")
    assert(absentBefore and loaded and loadedWithFrames, "macro editor did not replace its startup hook before ADDON_LOADED")
    local newSave = MacroFrame_SaveMacro
    assert(getinfo(newSave, "S").source:match("Blizzard_MacroUI/Blizzard_MacroUI%.lua$"), "unexpected save provider")
    C_AddOns.LoadAddOn("Blizzard_MacroUI")
    MacroFrame:SetAccountMacros()
    MacroFrameText:SetText("/say updated")
    MacroFrameText:GetScript("OnTextChanged")(MacroFrameText)
    MacroFrame_SaveMacro()
    MacroFrame_SaveMacro()
    assert(MacroFrame_SaveMacro == newSave and count == 1 and index == 1 and text == "/say updated" and MacroFrame.textChanged == nil,
        "stock editor did not dispatch the changed macro")
    assert(GetMacroBody(1) == "/say updated" and GetMacroBody("Save") == "/say updated",
        "stock editor did not persist the changed macro in the fixture")
    verified = true
end

local toc = ...
if not toc then return exercise end
local result = dofile("tools/entry_runner.lua").run({ toc = toc, level = 9, steps = { { hook = "exercise" } } },
    { hooks = { exercise = exercise } })
for _, step in ipairs(result.steps) do assert(step.ok, step.detail) end
assert(verified and result.ok and result.interface == 11509 and #result.handledErrors == 0, "macro editor probe failed")
print("Blizzard_MacroUI\tMacroFrame_SaveMacro\tEditMacro")
