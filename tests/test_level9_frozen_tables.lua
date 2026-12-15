local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local collect = collectgarbage
local function clean(ctx) ctx.assertClean({ allowTaint = true }) end

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client.." frozen identity is shallow and preserves indexing and delegated writes", function()
        W.withState(9, function(ctx)
            local sink, nested = {}, {}
            local t = setmetatable({ 1, 2, nested = nested, special = 0/0 }, { __newindex = sink, __metatable = false })
            T.eq(table.isfrozen(t), false)
            T.eq(rawequal(table.freeze(t), t), true)
            T.eq(table.isfrozen(t), true)
            T.eq(table.isfrozen(nested), false)
            T.eq(table.isfrozen({}), false)
            T.eq(#t, 2)
            T.eq(rawget(t, 2), 2)
            nested.changed = true
            t.extra = "delegated"
            T.eq(sink.extra, "delegated")
            clean(ctx)
        end, client)
    end)

    test(client.." frozen weak tables release entries and check surviving fields", function()
        W.withState(9, function(ctx)
            for _, mode in ipairs({ "k", "v", "kv" }) do
                local key, value = {}, {}
                local function create()
                    local t = setmetatable({ [key] = value }, { __mode = mode, __metatable = false })
                    if mode == "k" then t[{}] = true else t.temporary = {} end
                    return table.freeze(t)
                end
                local t = create()
                collect()
                collect()
                T.eq(next(t), key)
                T.eq(next(t, key), nil)
                clean(ctx)
                rawset(t, key, false)
                T.raises(function() clean(ctx) end, "frozen table")
                t[key] = value
                clean(ctx)
                t.extra = true
                T.raises(function() clean(ctx) end, "frozen table")
                t.extra = nil
                t[key] = nil
                T.raises(function() clean(ctx) end, "frozen table")
                t[key] = value
                clean(ctx)
            end
        end, client)
    end)

    test(client.." frozen checks catch overwrites, deletions, raw additions and metatable swaps", function()
        W.withState(9, function(ctx)
            local equal = { __eq = function() return true end }
            local original = setmetatable({}, equal)
            local t = table.freeze({ key = original })
            local function dirty() T.raises(function() clean(ctx) end, "frozen table") end
            t.key = setmetatable({}, equal)
            table.freeze(t)
            dirty()
            t.key = nil
            dirty()
            t.key = original
            rawset(t, 1, false)
            dirty()
            rawset(t, 1, nil)
            clean(ctx)
            setmetatable(t, {})
            dirty()
        end, client)
    end)
end

W.finish()
