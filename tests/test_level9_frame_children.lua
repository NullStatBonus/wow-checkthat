-- GetChildren gives the frames of a parent: no texture, no font string and no animation group.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("a walk with GetChildren meets only frames", function(ctx)
    local f = CreateFrame("Frame", nil, UIParent)
    local group = f:CreateAnimationGroup()
    group:CreateAnimation("Alpha")
    f:CreateTexture():CreateAnimationGroup():CreateAnimation("Scale")
    f:CreateFontString()
    local first, second = CreateFrame("Frame", nil, f), CreateFrame("Button", nil, f)
    local a, b, more = f:GetChildren()
    local bad = 0
    local function walk(frame)
        for _, child in ipairs({ frame:GetChildren() }) do
            if type(child.IsVisible) ~= "function" or not child:IsObjectType("Frame") then bad = bad + 1 else walk(child) end
        end
    end
    walk(UIParent)
    return W.J(f:GetNumChildren(), a == first, b == second, more, f:GetNumRegions(), group:GetParent() == f, bad)
end, "returned [2|true|true|nil|2|true|0]")

W.finish()
