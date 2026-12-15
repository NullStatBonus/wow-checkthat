local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test("level 9: " .. name .. " W13 complete census parents take priority", function()
        W.final(function(_, st)
            local frames, parents = st.surface.game.frames, st.frames.parents9
            local complete
            sample(st, "W13", function(row)
                if row.complete == true then
                    assert(not complete, "ambiguous W13 capture")
                    complete = row.frames
                end
            end)
            for key, row in pairs(assert(complete, "missing complete W13 capture")) do
                if frames[key] and frames[key].kind and not key:find("$", 1, true) then
                    local parent = row.parent
                    if row.root then
                        T.eq(parents[key], "", key)
                    elseif parent and parent ~= key and (parent == "UIParent" or frames[parent] and frames[parent].kind) then
                        T.eq(parents[key], parent, key)
                    end
                end
            end
            T.ok(rawequal(ActionButton1:GetParent(), MainActionBarButtonContainer1))
            T.eq(ActionBarActionEventsFrame:GetParent(), nil)
            if name == "forever" then
                T.ok(rawequal(BackpackTokenFrame:GetParent(), ContainerFrame1))
            end
        end, toc)
    end)
end
W.finish()
