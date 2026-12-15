local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items")
local loadGaps = assert(loadfile("tools/ctprobe/CTProbe/Gaps.lua"))
local loadUI = assert(loadfile("tools/ctprobe/CTProbe/GapsUI.lua"))

local function replayEditMode(ctx, row)
    local ns = {}
    loadGaps("CTProbe", ns)
    loadUI("CTProbe", ns)
    local read = ns.gaps.editModeSnapshot
    EditModeManagerFrame:SetShown(false)
    ctx.character({ encounters = { events = {} } })
    T.same(read(false), row.closed)

    local events = row.open.events
    T.eq(#events, row.open.list.count)
    T.ok(#events <= 6)
    ctx.character({ encounters = { events = events } })
    for name, cvar in pairs(row.open.cvars) do
        T.ok(name == "encounterTimelineEnabled" or name == "combatWarningsEnabled")
        local value = cvar.v[1]
        T.ok(value == "0" or value == "1")
        SetCVar(name, value)
    end
    EditModeManagerFrame:SetShown(true)
    local observed = read(true)
    T.same(observed.list, row.open.list)
    T.eq(#observed.events, #row.open.events)
    for i, event in ipairs(row.open.events) do
        for field, value in pairs(event) do T.eq(observed.events[i][field], value, field) end
    end
    for name, cvar in pairs(row.open.cvars) do T.same(observed.cvars[name], cvar) end
end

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

test("Forever I17 replays bounded Edit Mode previews", function()
    W.final(function(ctx)
        replayEditMode(ctx, {
            closed = { list = { count = 0 }, events = {} },
            open = {
                list = { count = 1 },
                events = { { id = 17, source = 2, spellID = 133, duration = 10, isApproximate = false } },
                cvars = { encounterTimelineEnabled = { n = 1, v = { "1" } } },
            },
        })
    end, W.FOREVER)
end)

test("Forever I17 encounter timeline matches both Edit Mode readings", function()
    W.final(function(ctx, st)
        local read = readers()
        local expected = {}
        sample(st, "I17", function(row)
            if row.readOnly then
                replayEditMode(ctx, row)
                expected.readOnly = true
                return
            end
            if row.open then expected.open = row.open end
            if row.closed or row.add then expected.closed = row.closed or row end
        end)
        if expected.readOnly and not expected.open and not expected.closed then return end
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
