local _, test, T, finish, H = dofile("tests/harness.lua")()

local function setup(client)
    T.finally(H.snapshot())
    H.stubClient({ client = client, widgets = true, gameData = true, level8 = true, level9 = true })
    local host, seen = {}, {}
    CheckThatDB = nil
    H.loadToc(host, client == "era" and "CheckThat/CheckThat_Vanilla.toc" or "CheckThat/CheckThat_Camelot.toc")
    host.addon:OnInitialize()
    local lib = LibStub("LibThatThat-1.0")
    T.eq(LibStub("AceGUI-3.0", true), nil)
    for _, name in ipairs({ "NewWindow", "NewControl", "NewMultiline" }) do
        local original = lib[name]
        H.stub(lib, name, function(...)
            local value = assert(original(...))
            seen[name] = value
            return value
        end)
    end
    return host, seen, lib
end

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " owned copy guards verdict keys, respects other owners and closes on Escape", function()
        local host, seen, lib = setup(client)
        local text = "First line\nSecond line β"
        local peer = assert(lib.NewCopyWindow(nil, { native = true }))
        T.ok(peer.Show("diagnostics", "Other addon", text, "Select and copy."))
        T.ok(not host.Export.IsOpen())
        T.ok(host.Export.Show("Results", text, "Copy notice", "export"))
        local window, edit = seen.NewWindow, seen.NewMultiline.edit
        T.eq(edit:GetText(), text)
        T.ok(edit:HasFocus() and window.frame:IsVisible())
        T.ok(window.status:GetText():find("Copy notice", 1, true))
        T.ok(host.Export.IsOpen() and host.Review.BlocksKeys())
        edit:GetScript("OnEscapePressed")(edit)
        T.eq(host.Export.IsOpen(), false)
        T.eq(edit:GetText(), "")
        T.ok(peer.IsOpen())
        peer.Close()
        T.ok(not host.Review.BlocksKeys())
        local provider = host.LTTProvider
        host.LTTProvider = function() end
        T.ok(not host.Export.Show("Unavailable", text))
        T.eq(rawget(_G, "CheckThatTextBox"), nil)
        host.LTTProvider = provider
        T.ok(host.Export.Show("Shared again", text))
        edit:GetScript("OnEscapePressed")(edit)
        T.eq(host.Export.IsOpen(), false)
    end)
    test(client .. " invalid import keeps the draft and commits a valid payload only once", function()
        local host, seen = setup(client)
        local real, calls = host.App.ImportPlan, 0
        H.stub(host.App, "ImportPlan", function(...)
            calls = calls + 1
            return real(...)
        end)
        local choices = host.App.ImportChoices
        H.stub(host.App, "ImportChoices", function() return {} end)
        host.Card.ImportPrompt()
        local field, menu = assert(seen.NewMultiline), assert(seen.NewControl)
        T.ok(not menu.buttons[1]:IsEnabled())
        field.SetDraft("invalid draft")
        T.ok(not field.Submit())
        T.eq(calls, 0)
        T.eq(field.Draft(), "invalid draft")
        field.SetDraft("!CT1!deadbeef!wrong")
        field.submit:Click()
        T.eq(calls, 1)
        T.ok(host.Export.IsOpen() and field.edit:HasFocus())
        T.ok(not host.Export.Show("Other", "report"))
        host.Card.ImportPrompt()
        T.eq(field.Draft(), "!CT1!deadbeef!wrong")
        T.eq(host.App.db.plans.KeepThat, nil)
        field.Cancel()
        host.App.ImportChoices = choices
        host.Card.ImportPrompt()
        T.ok(menu.buttons[1]:IsEnabled())
        local f = assert(io.open("build/keepthat.ct"))
        field.SetDraft(f:read("*a"))
        f:close()
        field.submit:Click()
        T.ok(not host.Export.IsOpen())
        T.ok(host.App.db.plans.KeepThat)
        T.ok(not field.Submit())
        T.eq(calls, 2)
    end)
end

finish()
