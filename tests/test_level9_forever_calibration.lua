local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

for _, id in ipairs({ "M3", "M4" }) do
    test("level 9: Forever " .. id .. " replay", function()
        W.withRealData()
        W.final(function(ctx, st)
            local expected, source = sample(st, id)
            local actual
            readers()(id, function(result) actual = result end)
            for _ = 1, 14 do
                if actual then break end
                ctx.advance(0)
            end
            T.ok(actual, id)
            if id == "M4" then
                T.eq(actual.preservesFalse, true)
                T.same(actual.invalid, expected.invalid)
                T.eq(actual.n, expected.n)
                -- Original M4 encoded false as an error. The older values capture
                -- supports false for these rules, but cannot settle the current build.
                for name, row in pairs(expected.rules) do
                    if not expected.preservesFalse and type(row.active) == "table" and row.active.err then
                        T.ok(source ~= st.surface.build and (source == "1.60.1.71309" or source == "1.60.1.71346")
                            and expected.preservesFalse == nil,
                            "ambiguous current game rule: " .. name)
                        T.same(row.active, { err = true }, name)
                        T.eq(actual.rules[name].active, false, name)
                        T.eq(actual.rules[name].float, row.float, name)
                    else
                        T.same(actual.rules[name], row, name)
                    end
                end
            else
                -- M3 records eligibility independently of the map harvest. Count
                -- eligible IDs absent from the tree against the continent total.
                local missing = actual.byType.noMap.yes
                T.eq(actual.byType["2"].yes + missing, expected.byType["2"].yes)
                T.eq(actual.byType.noMap.no, expected.byType.noMap.no)
                T.same(actual.yesIds, expected.yesIds)
                T.same(actual.returnTypes, expected.returnTypes)
                T.same(actual.invalid, expected.invalid)
                T.same(actual.nilArg, expected.nilArg)
                for _, kind in ipairs({ "1", "3", "6" }) do T.same(actual.byType[kind], expected.byType[kind]) end
            end
        end, W.FOREVER)
    end)
end
W.finish()
