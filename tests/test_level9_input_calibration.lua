local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local function keyOf(frame, child)
    for key, value in pairs(frame) do
        if type(key) == "string" and value == child then return key end
    end
    return ""
end

local function shape(frame)
    local regions, children = {}, {}
    for i, region in ipairs({ frame:GetRegions() }) do
        regions[i] = {
            type = region:GetObjectType(),
            layer = region:GetDrawLayer(),
            key = keyOf(frame, region),
        }
    end
    for i, child in ipairs({ frame:GetChildren() }) do
        children[i] = { type = child:GetObjectType(), key = keyOf(frame, child) }
    end
    return { regions = regions, children = children }
end

for _, client in ipairs(W.BOTH) do
    for _, spec in ipairs({
        { "buttonPanel", "Button", "UIPanelButtonTemplate" },
        { "editBoxInput", "EditBox", "InputBoxTemplate" },
    }) do
        local key, kind, template = unpack(spec)
        test("level 9 W11 " .. client[1] .. ": " .. template .. " region and child shape", function()
            W.final(function(_, st)
                local frame = CreateFrame(kind, nil, UIParent, template)
                if frame.SetAutoFocus then frame:SetAutoFocus(false) end
                T.same(shape(frame), sample(st, "W11")[key])
            end, client[2])
        end)
    end
end

W.finish()
