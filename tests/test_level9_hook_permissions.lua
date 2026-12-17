local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({W.ERA, W.FOREVER}) do
    test(toc.." rejects documented forbidden hooks without replacing the original", function()
        W.final(function(_, st)
            local original, callback = Mixin, function() end
            T.raises(function() hooksecurefunc("Mixin", callback) end, "forbidden")
            T.raises(function() hooksecurefunc(_G, "Mixin", callback) end, "forbidden")
            T.eq(Mixin, original)
            local checked = 0
            for path in pairs(st.forbiddenHooks) do
                local ns, key = path:match("^([^.]+)%.(.+)$")
                local owner = ns and _G[ns] or _G
                key = key or path
                local fn = owner[key]
                T.raises(function() hooksecurefunc(owner, key, callback) end, "forbidden")
                T.eq(owner[key], fn)
                checked = checked + 1
            end
            T.eq(checked, toc == W.ERA and 22 or 23)
            local security = toc == W.ERA and "SetTableSecurityOption" or "settablesecurity"
            T.raises(function() hooksecurefunc(security, callback) end, "forbidden")
            local api = C_RestrictedActions.CheckAllowProtectedFunctions
            T.raises(function() hooksecurefunc(C_RestrictedActions, "CheckAllowProtectedFunctions", callback) end, "forbidden")
            T.eq(C_RestrictedActions.CheckAllowProtectedFunctions, api)
            local calls = 0
            local own = { Mixin = function() return "ok" end }
            hooksecurefunc(own, "Mixin", function() calls = calls + 1 end)
            T.eq(own.Mixin(), "ok")
            T.eq(calls, 1)
        end, toc)
    end)
    test(toc.." level 8 retains existing hook behavior", function()
        W.ok(8, function()
            local original = Mixin
            hooksecurefunc("Mixin", function() end)
            T.ok(Mixin ~= original)
        end, toc)
    end)
end
test("older signatures load without assuming any hook permissions", function()
    for _, key in ipairs({"functionReturns", "functionArrays", "functionArgs", "forbiddenHooks", "functionSources"}) do
        H.stub(package.loaded, "checkthat." .. key, nil)
    end
    local open = io.open
    H.stub(io, "open", function(path, ...)
        if path:match("function%-returns%.json$") then
            return { read = function() return '{"format":1,"clients":{"era":{"Mixin":[]}}}' end, close = function() end }
        end
        return open(path, ...)
    end)
    local returns, _, _, forbidden = H.functionReturns("era", "1.15.9.71313")
    T.ok(returns.Mixin)
    T.eq(forbidden, nil)
end)

test("a stale function manifest cannot prohibit hooks", function()
    local _, _, _, stale = H.functionReturns("forever", "1.60.1.71309")
    T.eq(stale, nil)
end)

W.finish()
