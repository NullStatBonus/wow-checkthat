-- The opt-in login self-check (issue 99): calls the entries imported plans name, with no run open.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local st = H.stubClient()
H.loadToc(ns, "CheckThat/CheckThat_Vanilla.toc")
local addon = ns.addon

local function plan(expect)
    return { kind = "plan", ct = 1, addon = "KeepThat", title = "KT",
        logs = { facts = { global = "CheckThatDB", path = "global.facts", format = "strings" } },
        sections = { { id = "s", title = "S", steps = {
            { id = "kt.add", title = "Add", action = { kind = "manual", text = "t" }, expect = "e", auto = true,
              call = { addon = "KeepThat", entry = "add", args = { 2, 3 } }, verify = { "assertions" },
              assertions = { { kind = "log", source = "facts", equals = expect } } },
            { id = "kt.plain", title = "Plain", action = { kind = "manual", text = "t" }, expect = "e", verify = { "player" } },
        } } } }
end

local function boot(expect, enabled)
    CheckThatDB = nil
    addon:OnInitialize()
    addon.db.profile.loginCheck = enabled
    ns.Facts.API().Entry("KeepThat", "add", function(a, b) return a + b end)
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(plan(expect)))))
    local said = {}
    -- The login line that names the profile is not part of the self-check (tests/test_options.lua covers it).
    -- Capture the final text. Slash.Print owns escaping, including the self-check miss.
    H.stub(DEFAULT_CHAT_FRAME, "AddMessage", function(_, line)
        local text = line:match("^|c%x+%[CheckThat%]|r (.*)$") or line
        if not text:find("^Profile in use: ") then said[#said + 1] = text end
    end)
    ns.Adapter.After = function(_, fn) fn() end
    return said
end

test("the setting is off by default", function()
    CheckThatDB = nil; addon:OnInitialize()
    T.eq(addon.db.profile.loginCheck, false)
end)

test("a matching entry check prints one line and records no fact", function()
    local said = boot("[KeepThat] entry.add=5", true)
    addon:OnEnable()
    T.eq(#said, 1); T.eq(said[1], "Self-check: 1 of 1 entry checks matched.")
    T.eq(#addon.db.global.facts, 0)
end)

test("a wrong expectation names the first miss", function()
    local said = boot("[KeepThat] entry.add=6", true)
    addon:OnEnable()
    T.eq(said[1], "Self-check: 0 of 1 entry checks matched. First miss: kt.add: [KeepThat] entry.add=5")
end)

test("a raw bar in the miss text is doubled for chat", function()
    local said = boot("[KeepThat] entry.add=5", true)
    ns.Facts.API().Entry("KeepThat", "add", function() return "|cffff0000x|r" end)
    addon:OnEnable()
    T.ok(said[1]:find("entry.add=||cffff0000x||r", 1, true), said[1])
end)

test("a check that cannot be judged at login is a miss, never a match", function()
    local said = boot("[KeepThat] entry.add=5", true)
    local p = plan("[KeepThat] entry.add=5")
    p.sections[1].steps[1].assertions[1].count = { min = 2 }
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(p))))
    addon:OnEnable()
    T.eq(said[1], "Self-check: 0 of 1 entry checks matched. First miss: kt.add: check not judged at login")
end)

test("the timer looks again: setting turned off, or a run opened, before it fires", function()
    local said = boot("[KeepThat] entry.add=5", true)
    local fire
    ns.Adapter.After = function(_, fn) fire = fn end
    addon:OnEnable()
    addon.db.profile.loginCheck = false
    fire()
    T.eq(#said, 0, "setting off by the time it fires")
    addon.db.profile.loginCheck = true
    assert(ns.App.Start("KeepThat"))
    fire()
    T.eq(#said, 0, "a run is open")
end)

test("with the setting off nothing is called", function()
    local called = false
    local said = boot("[KeepThat] entry.add=5", false)
    ns.Facts.API().Entry("KeepThat", "add", function() called = true; return 5 end)
    addon:OnEnable()
    T.eq(#said, 0); T.eq(called, false)
end)

test("in combat the check is skipped and no entry runs", function()
    local called = false
    local said = boot("[KeepThat] entry.add=5", true)
    ns.Facts.API().Entry("KeepThat", "add", function() called = true; return 5 end)
    st.combat = true
    addon:OnEnable()
    st.combat = false
    T.eq(#said, 0); T.eq(called, false)
end)

test("only auto steps are called, and a step that reads a captured value is skipped, not a miss (#225)", function()
    local said = boot("[KeepThat] entry.add=5", true)
    local calls = 0
    ns.Facts.API().Entry("KeepThat", "add", function(a, b) calls = calls + 1; return a + b end)
    local p = plan("[KeepThat] entry.add=5")
    local s = p.sections[1].steps
    s[2].call, s[2].verify, s[2].assertions = { addon = "KeepThat", entry = "add", args = { 1, 1 } }, { "player", "assertions" },
        { { kind = "log", source = "facts", pattern = "^%[KeepThat%] entry%.add=(%d+)$", capture = "sum" } }
    s[3] = { id = "kt.later", title = "Later", action = { kind = "manual", text = "t" }, expect = "e", auto = true, verify = { "assertions" },
        call = { addon = "KeepThat", entry = "add", args = { 2, 3 } }, assertions = { { kind = "log", source = "facts", equals = "[KeepThat] entry.add={sum}" } } }
    assert(ns.App.ImportPlan(assert(ns.Codec.Encode(p))))
    addon:OnEnable()
    T.eq(said[1], "Self-check: 1 of 1 entry checks matched.")
    T.eq(calls, 1, "the player step and the step that reads {sum} are not called")
end)


test("login sends no test error: only /ct checkerrors does", function()
    local sent = 0
    local raise = ns.Adapter.RaiseTestError
    H.stub(ns.Adapter, "RaiseTestError", function(msg) sent = sent + 1; return raise(msg) end)
    boot("[KeepThat] entry.add=5", true)
    ns.Adapter.After = function() end -- the card's own timer would reschedule itself without end
    assert(ns.App.Start("KeepThat"))
    addon:OnEnable()
    T.eq(sent, 0)
    ns.Slash.Run("checkerrors", {})
    T.eq(sent, 1)
end)
finish()
