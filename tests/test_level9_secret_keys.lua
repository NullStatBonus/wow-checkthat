local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever reports retained secret keys without inspecting values or replacing metatables", function()
    T.eq(W.final(function(ctx, st)
        ctx.character({ secrets = { health = true } })
        local key = UnitHealth("player")
        local mt = { __metatable = false, __pairs = function() error("unexpected iteration") end }
        local t = setmetatable({ visible = key }, mt)
        local function clean() ctx.assertClean({ allowTaint = true }) end
        local option = Enum.TableSecurityOption.DisallowSecretKeys
        local defaults = 0
        st.onDefault = function(name) if name == "settablesecurity" then defaults = defaults + 1 end end
        local n = select("#", settablesecurity(t, option))
        clean()
        t[key] = false
        T.raises(clean, "secret key")
        t[key] = nil
        clean()
        rawset(t, key, "private")
        settablesecurity(t, option)
        T.raises(clean, "secret key")
        rawset(t, key, nil)
        clean()
        return W.J(n, defaults, getmetatable(t), issecretvalue(t.visible), SetTableSecurityOption == nil)
    end, W.FOREVER), "returned [0|2|false|true|true]")
end)

test("Forever leaves unmarked tables and unsupported options alone", function()
    T.eq(W.final(function(ctx)
        ctx.character({ secrets = { health = true } })
        local key = UnitHealth("player")
        local ordinary, other = {}, {}
        settablesecurity(other, Enum.TableSecurityOption.SecretWrapContents)
        settablesecurity(ordinary, Enum.TableSecurityOption.DisallowSecretKeys, nil)
        ordinary[key], other[key] = 1, 2
        ctx.assertClean({ allowTaint = true })
        return W.J(ordinary[key], other[key])
    end, W.FOREVER), "returned [1|2]")
end)

test("Era exposes only its original table security API", function()
    T.eq(W.final(function()
        return W.J(type(SetTableSecurityOption), settablesecurity == nil)
    end, W.ERA), "returned [function|true]")
end)
W.finish()
