local _, test, T, finish = dofile("tests/harness.lua")()
local Runner = dofile("tools/entry_runner.lua")

local function fixture(interface, event, register)
    local base = os.tmpname()
    local toc, lua = base .. ".toc", base .. ".lua"
    T.finally(function() os.remove(toc); os.remove(lua); os.remove(base) end)
    local f = assert(io.open(toc, "w"))
    f:write("## Interface: ", interface, "\n", lua:match("[^/]+$"), "\n")
    f:close()
    f = assert(io.open(lua, "w"))
    f:write(([[
local _, ns = ...
local frame = CreateFrame("Frame")
ns.frame = frame
local event = %q
%s
]]):format(event, register or "frame:RegisterEvent(event)"))
    f:close()
    return toc
end

for _, c in ipairs({
    { "Era", 11509, { "ACCOUNT_MONEY", "SUPER_TRACKING_CHANGED", "HONOR_LEVEL_UPDATE" }, "PLAYERBANKBAGSLOTS_CHANGED" },
    { "Forever", 16001, { "PLAYERBANKBAGSLOTS_CHANGED" }, "ACCOUNT_MONEY" },
}) do
    test(c[1] .. " unavailable subscriptions apply at load and trace only an attempted registration", function()
        local event = c[3][1]
        local chosen, trace = {}, { wanted = { [event] = true }, seen = {}, rows = {} }
        local unavailable = {}
        for _, name in ipairs(c[3]) do unavailable[name] = true end
        local r = Runner.run({
            toc = fixture(c[2], event), level = 9, state = { unavailableEvents = unavailable },
            steps = { { hook = "test" } },
        }, { testDir = "tests", chosenDefaults = chosen, gapTrace = trace, hooks = { test = function(ctx)
            T.eq(ctx.ns.frame:IsEventRegistered(event), false, "startup subscription refused")
            T.raises(function() ctx.character({ unavailableEvents = { [c[4]] = true } }) end, "unconfirmed")
            T.raises(function() ctx.character({ unavailableEvents = { NOT_AN_EVENT = true } }) end, "unconfirmed")
            ctx.character({ unavailableEvents = false })
            for _, name in ipairs(c[3]) do
                local existing, refused = CreateFrame("Frame"), CreateFrame("Frame")
                local received = 0
                existing:SetScript("OnEvent", function() received = received + 1 end)
                refused:SetScript("OnEvent", function() received = received + 100 end)
                existing:RegisterEvent(name)
                ctx.character({ unavailableEvents = { [name] = true } })
                T.eq(received, 0)
                T.eq(C_EventUtils.IsEventValid(name), true)
                refused:RegisterUnitEvent(name:lower(), "player")
                T.eq(refused:IsEventRegistered(name), false)
                ctx.fire(name)
                T.eq(received, 1, "explicit injection still reaches existing subscriber")
                ctx.character({ unavailableEvents = false })
            end
        end } })
        T.ok(r.steps[1] and r.steps[1].ok, r.steps[1] and r.steps[1].detail)
        T.same(chosen, { ["inferred.eventRegistration." .. event] = true })
        local addonPhases = {}
        for _, row in ipairs(trace.rows) do
            if row.owner == "addon" then addonPhases[#addonPhases + 1] = row.phase end
        end
        T.same(addonPhases, { "registration-refused" })
    end)
end

for _, variant in ipairs({
    { "protected", "pcall(frame.RegisterEvent, frame, event)" },
    { "tail", "return frame:RegisterEvent(event)" },
    { "protected tail", "return pcall(frame.RegisterEvent, frame, event)" },
}) do
    test("addon " .. variant[1] .. " registration refusal reduces confidence", function()
        local chosen = {}
        local event = "ACCOUNT_MONEY"
        local trace = { wanted = { [event] = true }, seen = {}, rows = {} }
        local r = Runner.run({
            toc = fixture(11509, event, variant[2]), level = 9, state = { unavailableEvents = { [event] = true } },
            steps = { { hook = "test" } },
        }, { testDir = "tests", chosenDefaults = chosen, gapTrace = trace, hooks = { test = function(ctx)
            T.eq(ctx.ns.frame:IsEventRegistered(event), false)
        end } })
        T.ok(r.steps[1] and r.steps[1].ok, r.steps[1] and r.steps[1].detail)
        T.same(chosen, { ["inferred.eventRegistration." .. event] = true })
        T.eq(#trace.rows, 1)
        T.eq(trace.rows[1].owner, "addon")
        T.eq(trace.rows[1].phase, "registration-refused")
    end)
end

test("test-only registration refusals do not downgrade addon confidence", function()
    local chosen = {}
    local r = Runner.run({
        toc = "tests/fixtures/MockAddon/Hook.toc", level = 9, state = { unavailableEvents = { ACCOUNT_MONEY = true } },
        steps = { { hook = "test" } },
    }, { testDir = "tests", chosenDefaults = chosen, hooks = { test = function()
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("ACCOUNT_MONEY")
        T.eq(frame:IsEventRegistered("ACCOUNT_MONEY"), false)
        return pcall(frame.RegisterEvent, frame, "ACCOUNT_MONEY")
    end } })
    T.ok(r.steps[1] and r.steps[1].ok, r.steps[1] and r.steps[1].detail)
    T.same(chosen, {})
end)

finish()
