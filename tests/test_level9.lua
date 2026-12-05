-- Offline level 9: typed function defaults (#385) and the fixes of the 1.3.0 fake client. Each test runs a hook at level 9 and,
-- where an answer changed, at level 8 to show the old answer stays.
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

test("the runner knows level 9", function() T.eq(Runner.LEVEL, 9) end)

-- #385: typed defaults
test("level 9: a documented count answers 0, level 8 answers nothing", function()
    local function f() return C_Container.GetContainerNumSlots(1) end
    T.eq(ok(9, f), "returned [0]")
    T.eq(ok(8, f), "returned []")
end)

test("level 9: an idle character has a 16-slot backpack and no skill lines (#396)", function()
    T.eq(ok(9, function() return C_Container.GetContainerNumSlots(0), GetNumSkillLines and GetNumSkillLines() end), "returned [16, 0]")
end)

test("level 9: a typed default is in the answered-nothing report, marked defaulted", function()
    local _, r = ok(9, function() return C_Container.GetContainerNumSlots(0) end)
    local found
    for _, e in ipairs(r.emptyCalls or {}) do if e.name == "C_Container.GetContainerNumSlots" then found = e end end
    T.ok(found and found.defaulted, "defaulted entry")
end)

-- ScrollingMessageFrame's FontableFrameMixin methods (#393 follow-up)
test("level 9: a ScrollingMessageFrame keeps a font, level 8 has no SetFont", function()
    local function f()
        local m = CreateFrame("ScrollingMessageFrame")
        if not m.SetFont then return "none" end
        m:SetFont("Fonts\\ARIALN.TTF", 14, "")
        local _, size = m:GetFont()
        return size
    end
    T.eq(ok(9, f), "returned [14]")
    T.eq(ok(8, f), "returned [none]")
end)

finish()
