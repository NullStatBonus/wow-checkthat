local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({"era", "forever"}) do
    test(client .. " legacy tutorial reset eligibility reads the fixture", function()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client, ".")), widgets=true,
            gameData=true, level8=true, level9=true})
        T.eq(CanResetTutorials(), nil)
        st.character.set({player={canResetTutorials=true}})
        T.eq(CanResetTutorials(), true)
        st.character.set({player={canResetTutorials=false}})
        T.eq(CanResetTutorials(), false)
        T.raises(function()
            st.character.set({player={canResetTutorials=1}})
        end, "player.canResetTutorials")
    end)
end

finish()
