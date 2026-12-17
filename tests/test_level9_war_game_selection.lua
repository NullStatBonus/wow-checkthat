local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("War Game headers fold the supplied rows and selection uses visible map indices", function(ctx)
    SetSelectedWarGameType(2)
    CollapseWarGameHeader(1)
    assert(GetSelectedWarGameType() == nil and GetNumWarGameTypes() == nil)

    ctx.character({pvp={
        warGameTypes={
            {name="header", gameType=0, collapsed=false},
            {name="Gulch", gameType=0, battlegroundID=12},
            {name="header", gameType=1, collapsed=false},
            {name="Nagrand", gameType=1, battlegroundID=14},
        },
        selectedWarGameType=0,
    }})
    SetSelectedWarGameType(1)
    SetSelectedWarGameType("4")
    assert(GetSelectedWarGameType() == 0)
    UpdateWarGamesList()
    assert(ctx.character().pvp.warGameListRequested == true)
    assert(GetNumWarGameTypes() == 4 and GetSelectedWarGameType() == 0)
    SetSelectedWarGameType(4)
    assert(GetSelectedWarGameType() == 4)
    CollapseWarGameHeader(2)
    assert(GetNumWarGameTypes() == 4)
    CollapseWarGameHeader(1)
    assert(GetNumWarGameTypes() == 3 and select(3, GetWarGameTypeInfo(1)) == true)
    assert(GetWarGameTypeInfo(2) == "header")
    assert(GetWarGameTypeInfo(GetSelectedWarGameType()) == "Nagrand")
    SetSelectedWarGameType(3)
    ExpandWarGameHeader(1)
    assert(GetNumWarGameTypes() == 4 and select(3, GetWarGameTypeInfo(1)) == false)
    assert(GetSelectedWarGameType() == 4)
    local name = GetWarGameTypeInfo(2)
    return name
end, "returned [Gulch]")

W.finish()
