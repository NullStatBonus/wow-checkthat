local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local collect, hostRawset, hostSetmetatable = collectgarbage, rawset, setmetatable
local function clean(ctx) ctx.assertClean({ allowTaint = true }) end

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client.." shared widget methods stay protected when first requested by addon code", function()
        W.withState(9, function()
            local picker = CreateFrame("ColorSelect")
            local mt = getmetatable(picker)
            local methods = mt.__index
            T.raises(function() table.freeze(mt) end, "client-owned")
            T.raises(function() table.freeze(methods) end, "client-owned")
            T.eq(getmetatable(CreateFrame("ColorSelect")).__index, methods)
            local copy = { GetName = methods.GetName }
            T.eq(table.freeze(copy), copy)
        end, client)
    end)

    test(client.." frozen plain tables reject absent keys before a write can be undone", function()
        local retained
        W.withState(9, function(ctx)
            local inspect = getmetatable
            local t = { 3, 5, nested = {} }
            retained = t
            T.eq(table.freeze(t), t)
            T.eq(inspect(t), nil)
            T.eq(#t, 2)
            T.eq(table.concat(t, ","), "3,5")
            T.raises(function() t.new = 4; t.new = nil end, "frozen")
            T.raises(function() t[3] = false end, "frozen")
            T.eq(rawget(t, 3), nil)
            t.nested.new = true
            T.eq(t.nested.new, true)
            clean(ctx)
        end, client)
        T.eq(getmetatable(retained), nil)
        retained.after = 42
        T.eq(retained.after, 42)
    end)

    test(client.." frozen mixins reject direct post-hooks but their frame copies remain hookable", function()
        W.withState(9, function(ctx)
            local calls = 0
            local function original() return 9 end
            local function hook() calls = calls + 1 end
            local source = table.freeze({ Update = original })
            T.raises(function() hooksecurefunc(source, "Update", hook) end, "frozen")
            T.eq(source.Update, original)
            T.eq(source.Update(), 9)
            T.eq(calls, 0)
            local frame = CreateFrame("Frame")
            Mixin(frame, source)
            hooksecurefunc(frame, "Update", hook)
            T.eq(frame:Update(), 9)
            T.eq(calls, 1)
            T.eq(source.Update, original)
            clean(ctx)
        end, client)
    end)

    test(client.." frozen tables reject explicit mutations without changing the original", function()
        W.withState(9, function(ctx)
            local t = table.freeze({ 2, 1 })
            for _, f in ipairs({
                function() rawset(t, 1, 0) end,
                function() setmetatable(t, {}) end,
                function() table.insert(t, 3) end,
                function() table.remove(t) end,
                function() table.sort(t) end,
            }) do T.raises(f, "frozen") end
            T.same(t, { 2, 1 })
            T.eq(getmetatable(t), nil)
            T.raises(function() table.freeze(false) end, "table expected")
            T.raises(function() table.isfrozen(nil) end, "table expected")
            local other = { 2, 1 }
            table.sort(other)
            T.eq(table.remove(other), 2)
            table.insert(other, 4)
            T.eq(rawset(other, "ok", true), other)
            T.eq(setmetatable(other, {}), other)
            T.same(other, { 1, 4, ok = true })
            clean(ctx)
        end, client)
    end)

    test(client.." global mutation aliases honor frozen tables", function()
        W.withState(9, function(ctx)
            T.eq(wipe, table.wipe)
            T.eq(tinsert, table.insert)
            T.eq(tremove, table.remove)
            T.eq(sort, table.sort)
            local mutations = {
                tinsert = function(t) tinsert(t, 3) end,
                tremove = function(t) tremove(t) end,
                sort = function(t) sort(t) end,
                wipe = function(t) wipe(t) end,
                ["table.wipe"] = function(t) table.wipe(t) end,
                ["table.removemulti"] = function(t) table.removemulti(t, 1, 2) end,
                tUnorderedRemove = function(t) tUnorderedRemove(t, 1) end,
                tDeleteItem = function(t) tDeleteItem(t, 1) end,
            }
            if client == W.FOREVER then
                mutations["table.removeunordered"] = function(t) table.removeunordered(t, 1) end
                mutations["table.removevalue"] = function(t) table.removevalue(t, 1) end
            end
            for name, mutate in pairs(mutations) do
                local t = table.freeze({ 2, 1 })
                local ok, err = pcall(mutate, t)
                T.ok(not ok and tostring(err):find("frozen", 1, true), name)
                T.same(t, { 2, 1 })
                mutate({ 2, 1 })
            end
            clean(ctx)
        end, client)
    end)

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
                hostRawset(t, key, false)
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
            T.raises(function() t.key = original end, "frozen")
            hostRawset(t, "key", original)
            hostRawset(t, 1, false)
            dirty()
            hostRawset(t, 1, nil)
            clean(ctx)
            hostSetmetatable(t, {})
            dirty()
        end, client)
    end)
end

W.finish()
