local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("console collections resolve tags, nested elements and inert script records", function(ctx)
    local api = C_ConsoleScriptCollection
    local collections = { [8] = { name = "Group", tag = "sample",
        elements = { { collectionID = 9 }, { consoleScriptID = 17 } } }, [9] = { name = "Child" } }
    local script = { ID = 17, name = "Example", help = "Test", params = "", script = "error('inert')", isLuaScript = true }
    ctx.state({ console = { collections = collections, scripts = { [17] = script } } })
    collections[8].name = "Changed"
    T.same(api.GetCollectionDataByTag("sample"), { ID = 8, name = "Group" })
    T.same(api.GetCollectionDataByID(9), { ID = 9, name = "Child" })
    T.eq(api.GetCollectionDataByTag("missing"), nil)
    T.eq(api.GetCollectionDataByID(10), nil)
    local elements = api.GetElements(8)
    T.same(elements, collections[8].elements)
    elements[1].collectionID = 3
    T.eq(api.GetElements(8)[1].collectionID, 9)
    T.same(api.GetElements(9), {})
    api.GetScriptData(17).name = "Mutated"
    T.same(api.GetScriptData(17), script)
    ctx.state({ console = false })
    T.eq(api.GetCollectionDataByTag("sample"), nil)
    return #api.GetElements(8)
end, "returned [0]")

W.both("console color records create independent colors", function(ctx)
    local kind = Enum.ConsoleColorType.ErrorColor
    ctx.state({ console = { colors = { [kind] = { r = .5, g = .25, b = .75 } } } })
    local color = ConsoleGetColorFromType(kind)
    color.r = 1
    return W.J(ConsoleGetColorFromType(kind):GetRGB())
end, "returned [0.5|0.25|0.75]")

W.both("camera FOV uses fixture limits independently of player settings", function(ctx)
    ctx.state({ modelInfo = { fov = { default = 90, min = 60, max = 100 } } })
    return W.J(GetCameraFOVDefaults())
end, "returned [90|60|100]")

W.both("expansion sale and upgrade eligibility are independent", function(ctx)
    ctx.character({ player = { canUpgradeExpansion = false, regionSellsExpansions = true } })
    T.eq(CanUpgradeToCurrentExpansion(), false)
    T.eq(DoesCurrentLocaleSellExpansionLevels(), true)
    ctx.character({ player = { canUpgradeExpansion = true, regionSellsExpansions = false } })
    return W.J(CanUpgradeToCurrentExpansion(), DoesCurrentLocaleSellExpansionLevels())
end, "returned [true|false]")

W.both("event profiles restore the outer event after nested callbacks", function(ctx)
    ctx.character({ player = { eventCPU = { ms = 7, calls = 2, ids = { BAG_UPDATE = 41, CVAR_UPDATE = 52 }, profiles = {
        [41] = { totalElapsedTime = 7, numExecutedHandlers = 2, slowestHandlerName = "Inventory", slowestHandlerTime = 5 }
    } } } })
    local got = {}
    local f = CreateFrame("Frame")
    f:RegisterEvent("BAG_UPDATE")
    f:RegisterEvent("CVAR_UPDATE")
    f:SetScript("OnEvent", function(_, event)
        got[#got + 1] = GetCurrentEventID()
        if event == "BAG_UPDATE" then
            SetCVar("Sound_EnableMusic", 0)
            got[#got + 1] = GetCurrentEventID()
        end
    end)
    T.eq(GetCurrentEventID(), nil)
    ctx.fire("BAG_UPDATE", 1)
    T.same(got, { 41, 52, 41 })
    T.eq(GetCurrentEventID(), nil)
    T.same({ GetEventTime(41) }, { 7, 2, "Inventory", 5 })
    T.eq(select("#", GetEventTime(52)), 0)
    ResetCPUUsage()
    return select("#", GetEventTime(41))
end, "returned [0]")

W.both("invalid console, profile and FOV fixtures leave earlier answers intact", function(ctx)
    ctx.state({ console = { collections = { [5] = { name = "Keep" } } } })
    T.raises(function() ctx.state({ console = { collections = {
        [1] = { name = "One", tag = "same" }, [2] = { name = "Two", tag = "same" }
    } } }) end, "tag")
    T.raises(function() ctx.state({ console = { scripts = { [9] = { name = "Invalid" } } } }) end, "script")
    T.raises(function() ctx.state({ console = { colors = { [0] = { r = 2, g = 0, b = 0 } } } }) end, "color")
    T.raises(function() ctx.state({ modelInfo = { fov = { default = 95, min = 60, max = 90 } } }) end, "fov")
    T.raises(function() ctx.character({ player = { eventCPU = { ms = 1, calls = 1, ids = { BAG_UPDATE = -1 } } } }) end, "eventCPU.ids")
    return C_ConsoleScriptCollection.GetCollectionDataByID(5).name
end, "returned [Keep]")

W.finish()
