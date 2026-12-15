local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("toy filter updates run before the call returns with no payload", function(ctx)
    local toys = C_ToyBox
    ctx.state({ toyBox = { [11] = { name = "Kite" }, [12] = { name = "Boat" } } })
    T.eq(toys.GetNumFilteredToys(), 2)

    local count = 0
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("TOYS_UPDATED")
    frame:SetScript("OnEvent", function(_, event, ...)
        count = count + 1
        T.eq(select("#", ...), 0)
        T.eq(toys.GetNumFilteredToys(), 1)
    end)
    toys.SetFilterString("Kite")
    T.eq(count, 1)
    toys.SetFilterString("Kite")
    T.eq(count, 1)
    toys.ForceToyRefilter()
    T.eq(count, 2)
    ctx.advance(0)
    T.eq(count, 2)
    frame:UnregisterAllEvents()
end, "returned []")

W.both("toy favorite and fanfare callbacks see committed state and item payload", function(ctx)
    local toys, info = C_ToyBox, C_ToyBoxInfo
    ctx.character({ player = { toys = { [11] = true } } })
    ctx.state({ toyBox = { [11] = { name = "Kite", hasFanfare = true } } })

    local count = 0
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("TOYS_UPDATED")
    frame:SetScript("OnEvent", function(_, event, ...)
        count = count + 1
        T.eq(select("#", ...), 3)
        local id, isNew, hasFanfare = ...
        T.eq(id, 11)
        T.eq(isNew, false)
        T.eq(hasFanfare, count == 1)
        T.eq(info.NeedsFanfare(id), hasFanfare)
        T.eq(toys.GetIsFavorite(id), true)
    end)
    toys.SetIsFavorite(11, true)
    T.eq(count, 1)
    toys.SetIsFavorite(11, true)
    T.eq(count, 1)
    info.ClearFanfare(11)
    T.eq(count, 2)
    info.ClearFanfare(11)
    ctx.advance(0)
    T.eq(count, 2)
    frame:UnregisterAllEvents()
end, "returned []")

W.finish()
