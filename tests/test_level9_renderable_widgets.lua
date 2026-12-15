local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({W.ERA, W.FOREVER}) do
    test(client .. " renderable classification follows region type, independent of visibility", function()
        W.withState(9, function(_, st)
            local button = CreateFrame("Button")
            local texture = button:CreateTexture()
            local text = button:CreateFontString()
            local group = button:CreateAnimationGroup()
            local animation = group:CreateAnimation("Alpha")
            local font = CreateFont("CTRenderableTestFont")
            local chosen, missing
            st.onChosen = function(name) chosen = name end
            st.onEmpty = function(name) missing = name end
            local check = C_Widget.IsRenderableWidget
            T.eq(check(button), true)
            T.eq(chosen, "C_Widget.IsRenderableWidget")
            button:Hide()
            T.eq(check(UIParent), true)
            T.eq(check(button), true)
            T.eq(check(texture), true)
            T.eq(check(text), true)
            T.eq(check(button:CreateLine()), true)
            T.eq(check(button:CreateMaskTexture()), true)
            if client == W.FOREVER then T.eq(check(button:CreateVectorGraphics()), true) end
            T.eq(check(group), false)
            T.eq(check(animation), false)
            T.eq(check(font), false)
            T.eq(check(nil), false)
            T.eq(check(42), false)
            local function unexpected() error("addon code should not run") end
            T.eq(check(setmetatable({}, {__index=unexpected})), false)
            T.eq(check({kind="Frame",_frames8=st.frames,IsObjectType=unexpected}), false)
            button.IsObjectType = unexpected
            T.eq(check(button), true)
            T.eq(select("#", check(button, nil)), 0)
            T.eq(missing, "C_Widget.IsRenderableWidget")
        end, client)
    end)
end

W.finish()
