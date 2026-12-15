local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items", "Unit")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    local pinned = H.uiSourceDir(name)
    test("level 9: replay " .. name .. " CTProbe item queries", function()
        W.withRealData()
        W.final(function(ctx, st)
            ctx.character({ player = { level = 10 }, bags = { [0] = { slots = { [1] = 6948, [2] = { id = 2589, link = "item:2589:123" } } } } })
            local replay = readers()
            local guid = replay("U9")
            guid.guid = nil
            local links
            local chosen = {}
            local previous = st.onChosen
            st.onChosen = function(path) chosen[#chosen + 1] = path end
            local ranges = replay("I19")
            T.same(chosen, {})
            T.eq(C_Item.ItemHasRange(6948), false)
            T.same(chosen, { "C_Item.ItemHasRange" })
            st.onChosen = previous
            replay("I20", function(result) links = result end)
            ctx.advance(2)
            T.same(guid, sample(st, "U9"), name .. " GUID lookup")
            local expected = sample(st, "I19")
            if name == "era" and not pinned then
                -- Deprecated_ItemScript.lua owns the Era alias. The standalone replay checks C_Item.
                for key, row in pairs(ranges) do row.legacy, expected[key].legacy = nil, nil end
            end
            T.same(ranges, expected, name .. " item range")
            T.same(links, sample(st, "I20"), name .. " item links")
            T.eq(C_Container.GetContainerItemLink(0, 1), (select(2, C_Item.GetItemInfo(6948))))
            ctx.character({ player = { level = 21 } })
            local _, changed = C_Item.GetItemInfo(6948)
            T.ok(changed:find("::::::::21:", 1, true))
            T.eq(C_Container.GetContainerItemLink(0, 1), changed)
            T.eq(C_Container.GetContainerItemLink(0, 2), "item:2589:123")
            ctx.character({ reset = true, bags = { [0] = { slots = { [1] = 6948 } } } })
            T.eq(C_Container.GetContainerItemLink(0, 1), (select(2, C_Item.GetItemInfo(6948))))
        end, toc)
    end)
end
W.finish()
