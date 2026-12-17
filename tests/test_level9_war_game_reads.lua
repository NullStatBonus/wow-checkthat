local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("War Game reads use only the supplied list and its selection", function(ctx)
    assert(GetNumWarGameTypes() == nil and GetSelectedWarGameType() == nil)
    ctx.character({pvp={warGameTypes={}, selectedWarGameType=0}})
    assert(GetNumWarGameTypes() == 0 and GetSelectedWarGameType() == 0)
    ctx.character({pvp={
        warGameTypes={
            {name="header", gameType=0, collapsed=false},
            {name="Gulch", gameType=0, battlegroundID=12, minPlayers=5, maxPlayers=10, isRandom=false,
                iconTexture=42, shortDescription="Short", longDescription="Long"},
        },
        selectedWarGameType=2,
    }})
    assert(GetNumWarGameTypes() == 2 and GetSelectedWarGameType() == 2)
    local name, gameType, collapsed, id = GetWarGameTypeInfo(1)
    assert(name == "header" and gameType == 0 and collapsed == false and id == nil)
    assert(GetWarGameTypeInfo(0) == nil and GetWarGameTypeInfo(3) == nil and GetWarGameTypeInfo("2") == nil)
    T.raises(function()
        ctx.character({ pvp = { warGameTypes = {}, selectedWarGameType = 1 } })
    end, "pvp.selectedWarGameType")
    assert(GetNumWarGameTypes() == 2 and GetSelectedWarGameType() == 2)
    return W.J(GetWarGameTypeInfo(GetSelectedWarGameType()))
end, "returned [Gulch|0|nil|12|5|10|false|42|Short|Long]")

W.finish()
