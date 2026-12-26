-- Offline level 9: GetMouseFoci walks down from the shown frames without a parent. It must see each move, hide and show.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
for _, entry in ipairs(W.BOTH) do
    test(entry[1] .. ": the mouse focus follows a moved, hidden and shown branch", function()
        W.ok(9, function(ctx)
            local function top() return GetMouseFoci()[1] end
            local function big(parent)
                local f = CreateFrame("Button", nil, parent)
                f:SetSize(4000, 4000); f:SetPoint("CENTER", UIParent); f:SetFrameStrata("TOOLTIP")
                return f
            end
            local outer = CreateFrame("Frame", nil, UIParent)
            local button = big(outer)
            T.ok(top() == button, "a child of a shown frame")
            outer:Hide()
            T.ok(top() ~= button, "under a hidden frame")
            button:SetParent(nil); button:Show()
            T.ok(top() == button, "without a parent")
            button:SetParent(outer)
            T.ok(top() ~= button, "back under the hidden frame")
            outer:Show()
            T.ok(top() == button, "shown again")
            local later = big(button)
            T.ok(top() == later, "a new frame after the first look")
            later:SetParent(UIParent); button:Hide()
            T.ok(top() == later, "moved to another parent")
            button:SetParent(later); button:Show(); later:Hide()
            T.ok(top() ~= button and top() ~= later, "a branch that moved with its child")
        end, entry[2])
    end)
end
finish()
