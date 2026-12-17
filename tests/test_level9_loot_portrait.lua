local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("SetLootPortrait applies only the supplied open loot texture to an existing portrait", function()
    for _, client in ipairs({W.ERA, W.FOREVER}) do
        W.withState(9, function(ctx, st)
            local chosen, defaults = {}, 0
            st.onChosen = function(name, method) chosen[#chosen + 1] = {name, method} end
            st.onDefault = function(name)
                if name == "SetLootPortrait" then defaults = defaults + 1 end
            end
            local frame = CreateFrame("Frame")
            local portrait = frame:CreateTexture()
            portrait:SetTexture(11)
            frame.PortraitContainer = {portrait = portrait}
            local unrelated = frame:CreateTexture()
            unrelated:SetTexture(12)
            T.eq(select("#", SetLootPortrait(frame)), 0)
            T.eq(portrait:GetTexture(), 11)
            ctx.character({loot = {{money = 1}}})
            SetLootPortrait(frame)
            T.eq(portrait:GetTexture(), 11)
            ctx.character({loot = {portraitTexture = 42, {money = 1}}})
            SetLootPortrait({PortraitContainer = frame.PortraitContainer})
            SetLootPortrait(unrelated)
            SetLootPortrait(CreateFrame("Frame"))
            SetLootPortrait(frame, nil)
            T.eq(portrait:GetTexture(), 11)
            T.eq(select("#", SetLootPortrait(frame)), 0)
            T.eq(portrait:GetTexture(), 42)
            T.eq(unrelated:GetTexture(), 12)
            T.raises(function()
                ctx.character({loot = {portraitTexture = false}})
            end, "loot.portraitTexture")
            CloseLoot()
            portrait:SetTexture(11)
            SetLootPortrait(frame)
            T.eq(portrait:GetTexture(), 11)
            T.same(chosen, {{"SetLootPortrait", "inferred"}})
            T.eq(defaults, 7)
        end, client)
    end
end)

finish()
