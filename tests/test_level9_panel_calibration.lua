local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

for client, toc in pairs({ era = W.ERA, forever = W.FOREVER }) do
    test("level 9 W24 " .. client .. ": left panel placement before show and after hide", function()
        W.final(function(_, st)
            local observed = sample(st, "W24")
            local panel = CreateFrame("Frame", "CTProbePanel", UIParent)
            panel:SetSize(200, 100)
            panel:SetPoint("CENTER")
            UIPanelWindows.CTProbePanel = { area = "left", pushable = 3, whileDead = 1 }
            local function check(state)
                local point, relative, anchor, x, y = panel:GetPoint(1)
                T.same({ point, { object = relative:GetObjectType() }, anchor, x, y }, state.point.v)
                T.eq(panel:GetParent():GetObjectType(), state.parent.object)
                T.eq(panel:GetNumPoints(), state.points)
                T.eq(panel:GetFrameStrata(), state.strata)
                T.eq(panel:GetFrameLevel(), state.level)
                -- CTProbe first() retains the tuple for false and a marker for nil.
                local shown = panel:IsShown()
                local layout = panel:GetAttribute("UIPanelLayout-defined")
                T.same(shown == false and { n = 1, v = { false } } or shown, state.shown)
                T.same(layout == nil and { isNil = true } or layout, state.layout)
            end
            panel:Hide()
            check(observed.before)
            ShowUIPanel(panel)
            check(observed.afterShow)
            HideUIPanel(panel)
            check(observed.afterHide)
            UIPanelWindows.CTProbePanel = nil
        end, toc)
    end)
end
W.finish()
