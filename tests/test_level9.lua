-- Offline level 9 (#385-#393): what the fake client answers beyond level 8. Each test runs a hook at level 9 and, where an answer
-- changed, at level 8 to show the old answer stays. Sections are by issue so a merge keeps them apart.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local Runner = dofile("tools/entry_runner.lua")

local ERA, FOREVER = "tests/fixtures/MockAddon/Hook.toc", "tests/fixtures/MockAddon/MockAddon_Camelot.toc"
local function at(level, fn, toc, spec)
    local s = { toc = toc or ERA, level = level, steps = { { hook = "t" } } }
    for k, v in pairs(spec or {}) do s[k] = v end
    local r = Runner.run(s, { hooks = { t = fn } })
    return r, r.steps[#r.steps]
end
local function ok(level, fn, toc, spec)
    local r, s = at(level, fn, toc, spec)
    T.ok(s and s.ok, tostring(s and s.detail))
    return s.detail, r
end

test("the runner knows level 9", function() T.ok(Runner.LEVEL >= 9) end)

-- ===== #391: census child keys are frames, more templates, a warning for an unknown template (branch feat/l9-templates) =====

test("#391 level 9: a key the census lists and a key below it are frames, level 8 answers a function below", function()
    local function f() return type(SettingsPanel.Container), type(SettingsPanel.Container.SettingsList) end
    T.eq(ok(9, f, FOREVER), "returned [table, table]")
    T.eq(ok(8, f, FOREVER), "returned [table, function]")
    T.eq(ok(9, function() return type(SettingsPanel.Container.SettingsList.ScrollBox.ScrollTarget) end, FOREVER), "returned [table]")
end)

test("#391 level 9: a child frame is still callable and a method name stays a method", function()
    T.eq(ok(9, function()
        local c = SettingsPanel.Container
        c.SettingsList:SetShown(true)
        return type(c.Layout), type(c.SetPoint), type(c:MarkDirty()), type(c.SettingsList.Header)
    end, FOREVER), "returned [table, function, table, table]")
end)

test("#391 level 9: a key is the frame Blizzard names by its parent, with the measured kind", function()
    local detail = ok(9, function()
        local k = BankPanel.MoneyDisplay
        return k:GetObjectType(), rawequal(ContainerFrame1.MoneyFrame, ContainerFrame1MoneyFrame)
    end, FOREVER)
    T.ok(detail:find("true]", 1, true), detail)
    T.eq(ok(8, function() return rawequal(ContainerFrame1.MoneyFrame, ContainerFrame1MoneyFrame) end, FOREVER), "returned [false]")
end)

test("#391 level 9: ChatConfigCheckButtonTemplate makes its Text, SecureHandlerStateTemplate its scripts; level 8 makes neither", function()
    local function f()
        local b = CreateFrame("CheckButton", "CTL9Check", UIParent, "ChatConfigCheckButtonTemplate")
        local s = CreateFrame("Frame", "CTL9State", UIParent, "SecureHandlerStateTemplate")
        return type(_G.CTL9CheckText), type(s:GetScript("OnAttributeChanged")), b:GetObjectType()
    end
    T.eq(ok(9, f), "returned [table, function, CheckButton]")
    T.eq(ok(8, f), "returned [nil, nil, CheckButton]")
    T.eq(ok(9, f, FOREVER), "returned [table, function, CheckButton]")
end)

test("#391: a template nothing knows is one warning per name, at level 8 and 9; a known template gives none", function()
    local function f()
        CreateFrame("Frame", nil, UIParent, "CTNoSuchTemplate")
        CreateFrame("Frame", nil, UIParent, "CTNoSuchTemplate")
        CreateFrame("Frame", nil, UIParent, "BackdropTemplate, CTOtherMissing")
        CreateFrame("CheckButton", nil, UIParent, "ChatConfigCheckButtonTemplate")
    end
    for _, level in ipairs({ 8, 9 }) do
        local _, r = ok(level, f)
        local n, text = 0, ""
        for _, w in ipairs(r.warnings) do if w:find("template", 1, true) then n = n + 1; text = text .. w .. "\n" end end
        T.eq(n, 2, text)
        T.ok(text:find("CTNoSuchTemplate", 1, true) and text:find("CTOtherMissing", 1, true) and not text:find("ChatConfig", 1, true), text)
    end
    local _, r7 = ok(7, function() CreateFrame("Frame", nil, UIParent, "CTNoSuchTemplate") end)
    for _, w in ipairs(r7.warnings) do T.ok(not w:find("CTNoSuchTemplate", 1, true), w) end
end)

test("#391: templates.json keeps its level 8 set: a new entry carries since 9", function()
    local s = H.clientSurface("era")
    T.ok(s.templates8.ChatConfigCheckButtonTemplate.since == 9)
    local old = 0
    for _, d in pairs(s.templates8) do if not d.since then old = old + 1 end end
    T.eq(old, 521)
end)

finish()
