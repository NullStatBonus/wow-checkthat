local _, test, T, finish, H = dofile("tests/harness.lua")()

-- Same category and step IDs as the ClosestVendor core plan; no vendor service or external fixture.
local function plan()
    local p = { kind = "plan", ct = 1, addon = "ClosestVendor", title = "Core", sections = {} }
    for _, section in ipairs({
        { "s0", "Setup", { 1, 2, 3, 4 } },
        { "s1", "Selling", { 1, 2, 3, 5 } },
        { "s2", "Learn and find a profession trainer", { 5, 7 } },
        { "s6", "Finish", { 2, 3 } },
    }) do
        local c = { id = section[1], title = section[2], steps = {} }
        for _, n in ipairs(section[3]) do
            c.steps[#c.steps + 1] = {
                id = "cv." .. c.id .. "." .. n, title = "Check " .. n,
                action = { kind = "manual", text = "Check the feature." }, expect = "Done", verify = { "player" },
            }
        end
        p.sections[#p.sections + 1] = c
    end
    return p
end

local function setup(client, saved)
    local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
    local ns = {}
    H.loadToc(ns, "CheckThat/CheckThat_" .. (client == "era" and "Vanilla" or "Camelot") .. ".toc")
    CheckThatDB = saved
    local lib = assert(ns.LTTProvider(17, "NewTracker"))
    local original, view = lib.NewTracker
    H.stub(lib, "NewTracker", function(parent, options)
        view = assert(original(parent, options))
        return view
    end)
    ns.addon:OnInitialize(); ns.addon:OnEnable()
    return ns, st, function() return assert(view, "Categories uses the shared tracker") end
end

local function passive(frame)
    T.eq(frame:GetScript("OnKeyDown"), nil, "idle Categories has no key handler")
    T.eq(frame:IsKeyboardEnabled(), false, "idle Categories has no keyboard capture")
end

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " CVN categories release keyboard and retain the run over reload", function()
        local restore = H.snapshot()
        T.finally(restore)
        local ns, st, currentView = setup(client)
        assert(ns.App.ImportPlan(assert(ns.Codec.Encode(plan()))))
        local run = assert(ns.App.Start("ClosestVendor"))
        local first = ns.Run.CurrentId(run)
        ns.Tracker.Show()
        local view = currentView()
        local frame = view.frame
        local chat = CreateFrame("EditBox", nil, UIParent)
        chat:SetAutoFocus(false)
        chat:SetFontObject("ChatFontNormal")
        passive(frame)
        chat:SetFocus()
        T.ok(not view.Focus(1))
        T.ok(chat:HasFocus())
        passive(frame)
        chat:ClearFocus()

        assert(view.Focus(1, "expand"))
        local key = assert(frame:GetScript("OnKeyDown"))
        key(frame, "W")
        T.eq(frame.calls.SetPropagateKeyboardInput[1], true, "movement passes while deliberately focused")
        chat:SetFocus()
        key(frame, "ENTER")
        T.ok(chat:HasFocus())
        T.eq(view.items[2].id, "category:s1")
        passive(frame)
        chat:ClearFocus()

        assert(view.Focus(1, "expand"))
        key(frame, "ENTER")
        T.eq(view.items[2].id, "step:cv.s0.1")
        T.eq(ns.Run.CurrentId(run), first, "expand does not change the run")
        passive(frame)

        assert(view.Focus(3))
        key(frame, "ENTER")
        T.eq(ns.Run.CurrentId(run), "cv.s0.2")
        passive(frame)
        assert(view.Focus(3)); key(frame, "ESCAPE")
        passive(frame)
        T.ok(CheckThatCategories:IsShown(), "focus Escape leaves Categories visible")

        assert(view.Focus(3))
        ns.Tracker.Refresh()
        passive(frame)
        chat:SetFocus()
        T.ok(not view.Focus(3)); T.ok(chat:HasFocus())
        ns.Tracker.Refresh()
        passive(frame)
        T.ok(chat:HasFocus())
        chat:ClearFocus()

        assert(view.Focus(3))
        key(frame, "W")
        T.eq(frame.calls.SetPropagateKeyboardInput[1], true, "movement still passes after refresh")
        CheckThatCategories:Hide(); ns.Tracker.Show()
        passive(frame)

        assert(view.Focus(3))
        st.setCombat(true)
        local focused = view.rows[3]
        focused:GetScript("OnEvent")(focused, "PLAYER_REGEN_DISABLED")
        passive(frame)
        T.ok(not view.Focus(3), "cannot take focus in combat")
        st.setCombat(false)
        T.eq(ns.Run.CurrentId(run), "cv.s0.2")

        assert(view.Focus(3))
        ns.Tracker.Leaving(); CheckThatCategories:Hide()
        passive(frame)
        T.ok(ns.addon.db.profile.card.trackerOpen)
        local saved, runId = CheckThatDB, run.runId
        restore()
        local resumed, _, resumedView = setup(client, saved)
        T.ok(CheckThatCategories:IsShown())
        passive(resumedView().frame)
        local resumedRun = assert(resumed.App.Current())
        T.eq(resumedRun.runId, runId)
        T.eq(resumed.Run.CurrentId(resumedRun), "cv.s0.2")
        T.eq(resumed.addon.db.profile.card.trackerOpen, true)
    end)
end

finish()
