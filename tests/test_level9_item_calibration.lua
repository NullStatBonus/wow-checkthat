local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items", "Unit")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    local pinned = H.uiSourceDir(name)
    local prefix = "level 9: replay " .. name .. " CTProbe item queries "
    test(prefix .. "U9", function()
        W.withRealData()
        W.final(function(ctx, st)
            local expected = sample(st, "U9")
            ctx.character({ bags = { [0] = { slots = { [1] = 6948 } } } })
            local guid = readers()("U9")
            guid.guid = nil
            T.same(guid, expected, name .. " GUID lookup")
        end, toc)
    end)
    test(prefix .. "I19", function()
        W.withRealData()
        W.final(function(_, st)
            local expected = sample(st, "I19")
            local replay = readers()
            local chosen = {}
            local previous = st.onChosen
            st.onChosen = function(path) chosen[#chosen + 1] = path end
            local ranges = replay("I19")
            T.same(chosen, {})
            T.eq(C_Item.ItemHasRange(6948), false)
            T.same(chosen, { "C_Item.ItemHasRange" })
            st.onChosen = previous
            if name == "era" and not pinned then
                -- Deprecated_ItemScript.lua owns the Era alias. The standalone replay checks C_Item.
                for key, row in pairs(ranges) do row.legacy, expected[key].legacy = nil, nil end
            end
            T.same(ranges, expected, name .. " item range")
        end, toc)
    end)
    test(prefix .. "I20", function()
        W.withRealData()
        W.final(function(ctx, st)
            local expectedLinks, _, profile = sample(st, "I20")
            local class = assert(profile:match("^([A-Z]+)%-"))
            ctx.character({ player = { level = 10, class = class }, bags = { [0] = { slots = { [1] = 6948, [2] = { id = 2589, link = "item:2589:123" } } } } })
            local replay = readers()
            local links
            replay("I20", function(result) links = result end)
            ctx.advance(2)
            T.same(links, expectedLinks, name .. " item links")
            T.eq(C_Container.GetContainerItemLink(0, 1), (select(2, C_Item.GetItemInfo(6948))))
            ctx.character({ player = { level = 21, class = class } })
            local _, changed = C_Item.GetItemInfo(6948)
            T.ok(changed:find("::::::::21:", 1, true))
            T.eq(C_Container.GetContainerItemLink(0, 1), changed)
            T.eq(C_Container.GetContainerItemLink(0, 2), "item:2589:123")
            ctx.character({ reset = true, bags = { [0] = { slots = { [1] = 6948 } } } })
            T.eq(C_Container.GetContainerItemLink(0, 1), (select(2, C_Item.GetItemInfo(6948))))
        end, toc)
    end)
end
test("Forever I20 changes the generated link field with the player class", function()
    W.final(function(ctx)
        ctx.character({ player = { class = "MAGE", level = 10 }, bags = { [0] = { slots = {
            6948, { id = 2589, link = "item:2589:123" },
        } } } })
        local function check(field)
            T.ok(C_Container.GetContainerItemLink(0, 1):find("::::::::10:" .. field .. ":", 1, true))
            T.eq(C_Container.GetContainerItemLink(0, 2), "item:2589:123")
        end
        check(1482)
        ctx.character({ player = { class = "ROGUE", level = 10 } })
        check(1488)
        ctx.character({ player = { class = "MAGE", level = 10 } })
        check(1482)
    end, W.FOREVER)
end)
W.finish()
