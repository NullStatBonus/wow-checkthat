local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client .. " dropping secret access changes only the immediate function", function()
        W.ok(9, function()
            local build = assert(loadstring([[
                return function(drop)
                    local before = canaccesssecrets()
                    if drop then dropsecretaccess() end
                    return before, canaccesssecrets(), issecure()
                end
            ]], "@Interface/AddOns/Blizzard_Fixture/Access.lua"))
            local first, sibling = build(), build()
            T.same({ first(true) }, { true, false, true })
            T.same({ sibling(false) }, { true, true, true })
            T.eq(canaccesssecrets(), false)
            dropsecretaccess()
            T.eq(canaccesssecrets(), false)
        end, client)
    end)

    test(client .. " insecure value checks deny even client functions and expose no guessed owner", function()
        W.withState(9, function(_, st)
            local defaults = {}
            local original = st.onDefault
            st.onDefault = function(name) defaults[#defaults + 1] = name end
            local secure, owner = issecurevalue(GetTime)
            T.eq(secure, false)
            T.eq(owner, nil)
            T.eq(issecurevalue({}), false)
            T.eq(issecurevalue(nil), false)
            T.same(defaults, {})
            local read = assert(loadstring("local result = issecurevalue(GetTime); return result",
                "@Interface/AddOns/Blizzard_Fixture/Access.lua"))
            T.eq(read(), nil)
            T.same(defaults, { "issecurevalue" })
            st.onDefault = original
        end, client)
    end)
end

W.finish()
