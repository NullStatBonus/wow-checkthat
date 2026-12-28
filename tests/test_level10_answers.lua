-- Offline level 10: answers that the comparison with the game (#1108) showed to be wrong. Level 9 is released and keeps its answers.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function range(place)
    local p = CreateFrame("Frame", nil, UIParent); p:SetSize(100, 60); p:SetPoint("CENTER")
    local s, c = CreateFrame("ScrollFrame", nil, p), CreateFrame("Frame")
    place(s); c:SetSize(130, 200); s:SetScrollChild(c)
    return s
end
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": the scroll range uses the size that anchors give", function()
        for level, want in pairs({ [9] = { 200, 130 }, [10] = { 140, 30 } }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function(ctx)
                local corners = range(function(s) s:SetPoint("TOPLEFT"); s:SetPoint("BOTTOMRIGHT") end)
                local sized = range(function(s) s:SetSize(100, 60); s:SetPoint("CENTER") end)
                ctx.advance(0.1)
                local stretched = range(function(s) s:SetSize(100, 60); s:SetPoint("CENTER") end)
                local child, tall = stretched:GetScrollChild(), CreateFrame("Frame", nil, UIParent)
                tall:SetSize(130, 200); tall:SetPoint("CENTER"); child:SetSize(0, 0); child:SetAllPoints(tall); ctx.advance(0.1)
                T.same({ stretched:GetVerticalScrollRange(), stretched:GetHorizontalScrollRange() }, level < 10 and { 0, 0 } or { 140, 30 }, "a child that anchors size, level " .. level)
                T.same({ corners:GetVerticalScrollRange(), corners:GetHorizontalScrollRange() }, want, "corners, level " .. level)
                T.same({ sized:GetVerticalScrollRange(), sized:GetHorizontalScrollRange() }, { 140, 30 }, "its own size, level " .. level)
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": a disabled button says so, and RegisterEvent answers", function()
        for level, want in pairs({ [9] = { "NORMAL" }, [10] = { "DISABLED", true, false, true, false } }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function()
                local b, f = CreateFrame("Button"), CreateFrame("Frame")
                b:Disable()
                T.same({ b:GetButtonState(), f:RegisterEvent("BAG_UPDATE"), f:RegisterEvent("BAG_UPDATE"), f:RegisterUnitEvent("UNIT_HEALTH", "player"),
                    f:RegisterUnitEvent("UNIT_HEALTH", "player") }, want, "level " .. level)
                b:Enable(); T.eq(b:GetButtonState(), "NORMAL")
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
-- GetItemInfoInstant names the type of an item instead of a placeholder: test_the_simulator_still_gives_these_answers in tools/test_compare.py.
finish()
