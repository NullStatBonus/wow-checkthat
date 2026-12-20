local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " real shared copy widget closes on Escape without the fallback", function()
        T.finally(H.snapshot())
        H.stubClient({ client = client, widgets = true, gameData = true, level8 = true, level9 = true })
        local host = {}
        H.loadToc(host, client == "era" and "CheckThat/CheckThat_Vanilla.toc" or "CheckThat/CheckThat_Camelot.toc")
        local gui, captured = LibStub("AceGUI-3.0"), {}
        local create = gui.Create
        H.stub(gui, "Create", function(self, kind)
            local widget = create(self, kind)
            captured[kind] = widget
            return widget
        end)
        local text = "First line\nSecond line \206\178"
        host.Export.Show("Results", text, "Copy notice", "export")
        local frame, edit = captured.LTT14Copy, captured.MultiLineEditBox
        T.ok(frame and edit and frame.frame:IsShown())
        T.eq(rawget(_G, "CheckThatTextBox"), nil)
        T.eq(edit:GetText(), text)
        T.ok(host.Export.IsOpen())
        local key = frame.frame:GetScript("OnKeyDown")
        T.eq(type(key), "function")
        key(frame.frame, "ESCAPE")
        T.eq(frame.frame:IsShown(), false)
        T.eq(host.Export.IsOpen(), false)
        T.eq(edit:GetText(), "")
        local provider = host.LTTProvider
        local peer = provider(14, "NewCopyWindow").NewCopyWindow(gui)
        T.ok(peer.Show("diagnostics", "Peer", "peer text", "Copy notice"))
        local peerFrame = captured.LTT14Copy
        T.eq(host.Export.IsOpen(), false)
        host.Export.Show("Own", text)
        local own = captured.LTT14Copy
        T.ok(own ~= peerFrame and host.Export.IsOpen())
        own.frame:GetScript("OnKeyDown")(own.frame, "ESCAPE")
        T.eq(host.Export.IsOpen(), false)
        T.ok(peerFrame.frame:IsShown())
        peer.Close()
        host.Export.Show("Own again", text)
        local previous = captured.LTT14Copy
        H.stub(host, "LTTProvider", function() end)
        host.Export.Show("Fallback", text)
        local fallback = rawget(_G, "CheckThatTextBox")
        T.ok(fallback and fallback:IsShown() and host.Export.IsOpen())
        T.eq(previous.frame:IsShown(), false)
        host.LTTProvider = provider
        host.Export.Show("Shared again", text)
        T.eq(fallback:IsShown(), false)
        T.ok(host.Export.IsOpen())
        local reopened = captured.LTT14Copy
        reopened.frame:GetScript("OnKeyDown")(reopened.frame, "ESCAPE")
        T.eq(host.Export.IsOpen(), false)
    end)
    test(client .. " import rejects invalid text without losing draft or accepting twice", function()
        T.finally(H.snapshot())
        H.stubClient({ client = client, widgets = true, gameData = true, level8 = true, level9 = true })
        local host = {}
        CheckThatDB = nil
        H.loadToc(host, client == "era" and "CheckThat/CheckThat_Vanilla.toc" or "CheckThat/CheckThat_Camelot.toc")
        host.addon:OnInitialize(); host.addon:OnEnable()
        local gui, captured = LibStub("AceGUI-3.0"), {}
        local create = gui.Create
        H.stub(gui, "Create", function(self, kind)
            local widget = create(self, kind)
            captured[kind] = widget
            return widget
        end)
        local real = host.App.ImportPlan
        local calls = 0
        H.stub(host.App, "ImportPlan", function(...)
            calls = calls + 1
            return real(...)
        end)
        local f = assert(io.open("build/keepthat.ct")); local valid = f:read("*a"); f:close()
        local importChoices = host.App.ImportChoices
        H.stub(host.App, "ImportChoices", function() return {} end)
        host.Card.ImportPrompt()
        T.eq(captured.Dropdown.button:IsEnabled(), false)
        host.App.ImportChoices = importChoices
        for _, plain in ipairs({false, true}) do
            if plain then gui.Create = nil end
            host.Card.ImportPrompt()
            if not plain then T.ok(captured.Dropdown.button:IsEnabled()) end
            local frame, edit, submit
            if plain then
                local box = CheckThatTextBox
                frame, edit, submit = box, box.edit, function() box.ok:Click() end
            else
                frame, edit = captured.Frame.frame, captured.MultiLineEditBox
                submit = function() edit.button:GetScript("OnClick")(edit.button) end
            end
            local before, oldPlan = calls, host.App.db.plans.KeepThat
            edit:SetText("invalid draft")
            submit()
            T.ok(frame:IsShown() and host.Export.IsOpen())
            T.eq(edit:GetText(), "invalid draft")
            T.ok((plain and edit or edit.editBox):HasFocus())
            T.eq(host.App.db.plans.KeepThat, oldPlan)
            T.eq(calls, before + 1)
            edit:SetText(valid)
            submit()
            T.eq(host.Export.IsOpen(), false)
            T.eq(calls, before + 2)
            T.ok(host.App.db.plans.KeepThat)
            if plain then submit(); T.eq(calls, before + 2) end
        end
    end)
end

finish()
