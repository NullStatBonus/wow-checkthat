-- A script handler the widget type does not have fails, as in game.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local function noop() end

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client .. " rejects OnClick on a plain Frame and names the frame", function()
        W.withState(9, function()
            local f = CreateFrame("Frame", "ScriptProbe")
            T.eq(f:HasScript("OnClick"), false)
            T.raises(function() f:SetScript("OnClick", noop) end, 'Frame:SetScript(): ScriptProbe doesn\'t have a "OnClick" script')
            T.raises(function() CreateFrame("Frame"):HookScript("OnClick", noop) end, 'Frame:HookScript(): the frame doesn\'t have a "OnClick" script')
            T.eq(f:GetScript("OnClick"), nil)
            if CreateFrameWithOptions then
                T.raises(function() CreateFrameWithOptions({ frameType = "Frame" }):SetScript("OnClick", noop) end, 'doesn\'t have a "OnClick" script')
            end
        end, client)
    end)

    test(client .. " accepts every measured script, and judges no name or type the census lacks", function()
        W.withState(9, function()
            for _, kind in ipairs({ "Frame", "Button", "CheckButton", "EditBox", "Slider", "ScrollFrame", "StatusBar", "GameTooltip" }) do
                local f = CreateFrame(kind)
                for _, name in ipairs({ "OnShow", "OnEvent", "OnUpdate", "OnMouseDown" }) do f:SetScript(name, noop); T.eq(f:GetScript(name), noop) end
            end
            local b = CreateFrame("Button")
            b.kind = "Frame" -- an addon's own field, not the widget type
            b:SetScript("OnClick", noop)
            T.raises(function() CreateFrame("frame"):SetScript("OnClick", noop) end, 'doesn\'t have a "OnClick" script')
            CreateFrame("Button", nil, nil, "UIPanelButtonTemplate"):HookScript("OnClick", noop)
            CreateFrame("Frame"):SetScript("OnNotMeasured", noop)
            CreateFrame("Frame"):SetScript("OnClick", nil)
        end, client)
    end)
end

test("level 8 keeps accepting the handler", function()
    W.withState(8, function() CreateFrame("Frame"):SetScript("OnClick", noop) end, W.ERA)
end)

W.finish()
