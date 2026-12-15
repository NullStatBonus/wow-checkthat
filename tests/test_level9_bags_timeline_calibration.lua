local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items")

test("Forever I14 bag scans distinguish scrappable items without opening the machine", function()
    W.final(function(ctx, st)
        local read = readers()
        sample(st, "I14", function(row)
            local bags = {}
            for i = 1, row.slots do
                local bag, slot = math.floor((i - 1) / 16), (i - 1) % 16 + 1
                if slot == 1 then bags[bag] = { slots = {} } end
                bags[bag].size = slot
                if i <= row.items then
                    bags[bag].slots[slot] = { id = 2589, scrappable = i <= row.scrappable }
                end
            end
            ctx.character({ bags = bags })
            T.same(read("I14"), row)
        end)
    end, W.FOREVER)
end)

test("Forever I17 empty encounter timeline with Edit Mode closed and open", function()
    W.final(function(ctx, st)
        local read = readers()
        local expected = {}
        sample(st, "I17", function(row)
            if row.open then expected.open = row.open end
            if row.closed or row.add then expected.closed = row.closed or row end
        end)
        local function capture(open)
            EditModeManagerFrame:SetShown(open)
            local result
            read("I17", function(data) result = data end)
            T.eq(result, nil)
            ctx.advance(2)
            T.ok(result, "timeline callback")
            return result
        end
        T.same(capture(false).closed, expected.closed)
        T.same(capture(true).open, expected.open)
    end, W.FOREVER)
end)
W.finish()
