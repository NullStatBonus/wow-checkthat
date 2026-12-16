local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local function probePopup(ctx, result)
    local key = "CTPROBE_W16"
    local events = {}
    StaticPopupDialogs[key] = {
        text = "CTProbe dialog %s",
        button1 = "CTProbe OK",
        button2 = "CTProbe Cancel",
        timeout = 0,
        whileDead = 1,
        hideOnEscape = 1,
        OnShow = function(self, data)
            events[#events + 1] = { ev = "OnShow", dataType = type(data), selfWhich = self.which }
        end,
        OnHide = function(_, data)
            events[#events + 1] = { ev = "OnHide", dataType = type(data) }
        end,
        OnAccept = function() end,
    }

    local dialog = StaticPopup_Show(key, "one", "two", { probe = 1 })
    local first, second = dialog:GetButton1(), dialog:GetButton2()
    local item = dialog:GetItemFrame()
    result.events = events
    result.returnType = type(dialog)
    result.returnObject = dialog:GetObjectType()
    result.which = dialog.which
    result.dataType = type(dialog.data)
    result.timeleft = dialog.timeleft
    result.shown = dialog:IsShown()
    result.strata = dialog:GetFrameStrata()
    result.points = dialog:GetNumPoints()
    result.height = dialog:GetHeight()
    result.text = dialog.Text:GetText()
    result.button1 = { text = first:GetText(), shown = first:IsShown(), enabled = first:IsEnabled() }
    result.button2 = { text = second:GetText(), shown = second:IsShown() }
    result.itemFrame = { n = select("#", dialog:GetItemFrame()), v = { { object = item:GetObjectType() } } }
    result.findVisibleArity = select("#", StaticPopup_FindVisible(key))
    result.visibleArity = select("#", StaticPopup_Visible(key))
    StaticPopup_Hide(key)
    ctx.advance(0.2)
    result.eventsAfterHide = #events
    StaticPopupDialogs[key] = nil
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test("level 9: static popup behavior matches " .. name .. " W16 capture", function()
        local result, expected = {}, nil
        W.final(function(ctx, st)
            expected = sample(st, "W16")
            probePopup(ctx, result)
        end, toc)
        for _, field in ipairs({ "events", "eventsAfterHide", "returnType", "returnObject", "which", "dataType",
            "timeleft", "shown", "strata", "points", "text", "button1", "button2", "itemFrame" }) do
            T.ok(expected[field] ~= nil, name .. " W16 missing " .. field)
            T.same(result[field], expected[field], name .. " W16 " .. field)
        end
        -- Capture redaction preserves the lookup arities.
        T.eq(result.findVisibleArity, expected.findVisible.n, name .. " W16 StaticPopup_FindVisible")
        T.eq(result.visibleArity, expected.visibleFn.n, name .. " W16 StaticPopup_Visible")
        -- Popup height uses simulated font metrics. Compare whether the dialog was sized.
        T.eq(result.height > 0, expected.size.v[2] > 0, name .. " W16 positive height")
    end)
end

W.finish()
