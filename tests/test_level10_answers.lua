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
                T.same({ corners:GetVerticalScrollRange(), corners:GetHorizontalScrollRange() }, want, "corners, level " .. level)
                T.same({ sized:GetVerticalScrollRange(), sized:GetHorizontalScrollRange() }, { 140, 30 }, "its own size, level " .. level)
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
-- GetItemInfoInstant names the type of an item instead of a placeholder: item.type in tools/ctprobe/CTCompare/tests/test_compare.lua.
finish()
