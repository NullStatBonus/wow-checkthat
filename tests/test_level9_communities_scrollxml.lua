local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, case in ipairs({ { "era", W.ERA }, { "forever", W.FOREVER } }) do
    local client, toc = case[1], case[2]
    test(client .. " named Communities list initializes its scroll view with the XML children", function()
        if not H.uiSourceDir(client) then return end
        local _, result = W.ok(9, function()
            local list = CommunitiesFrameCommunitiesList
            assert(list == CommunitiesFrame.CommunitiesList, "named list is not the panel's list")
            local box = rawget(list, "ScrollBox")
            local target = box and rawget(box, "ScrollTarget")
            local shadows = box and rawget(box, "Shadows")
            local upper = shadows and rawget(shadows, "Upper")
            local lower = shadows and rawget(shadows, "Lower")
            assert(target and target:GetObjectType() == "Frame", "missing XML scroll target")
            assert(upper and lower and upper:GetObjectType() == "Texture" and lower:GetObjectType() == "Texture",
                "missing XML shadow textures")
            assert(box:GetView() and box:GetScrollTarget() == target and box:GetUpperShadowTexture() == upper,
                "scroll view did not use its XML children")
        end, toc)
        for _, warning in ipairs(result.warnings) do
            T.ok(not warning:find("guessed: ?.ScrollTarget", 1, true)
                and not warning:find("guessed: ?.Shadows", 1, true), warning)
        end
    end)
end

finish()
