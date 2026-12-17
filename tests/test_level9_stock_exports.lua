-- Stock globals declared inside initialization blocks.
local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({"era", "forever"}) do
    test(client .. " secure font string pool collection reuses a released region", function()
        local source = H.uiSourceDir(client)
        if not source then return end
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true,
            gameData = true, level8 = true, level9 = true, uiSource = source })
        T.eq(st.installedFrom.CreateSecureFontStringPoolCollection, "blizzard-ui")
        local collection = CreateSecureFontStringPoolCollection()
        local parent = CreateFrame("Frame")
        local resets = {}
        local function reset(_, font, new)
            resets[#resets + 1] = new and true or false
            font:SetText("")
        end
        local pool = collection:GetOrCreatePool(parent, "OVERLAY", 0, "GameFontNormal", reset)
        local font = pool:Acquire()
        T.ok(font:IsObjectType("FontString"))
        font:SetText("before release")
        pool:Release(font)
        T.eq(collection:GetOrCreatePool(parent, "OVERLAY", 0, "GameFontNormal", reset), pool)
        T.eq(pool:Acquire(), font)
        T.eq(font:GetText(), "")
        T.same(resets, {true, false})
    end)
end

test("Era stock world map dropdowns select the listed map", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = source })
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    T.eq(st.installedFrom.WorldMapContinentDropdown_OnShow, "blizzard-ui")
    T.eq(st.installedFrom.WorldMapZoneDropdown_OnShow, "blizzard-ui")

    local kind = Enum.UIMapType
    local worldID, continentID, zoneID = 100, 101, 102
    local current = zoneID
    H.stub(WorldMapFrame, "continentInfo", {mapID = continentID})
    H.stub(WorldMapFrame, "GetMapID", function() return current end)
    H.stub(WorldMapFrame, "SetMapID", function(_, id) current = id end)
    local maps = {
        [worldID] = {mapID = worldID, mapType = kind.World, parentMapID = 0},
        [continentID] = {mapID = continentID, mapType = kind.Continent, parentMapID = worldID},
        [zoneID] = {mapID = zoneID, mapType = kind.Zone, parentMapID = continentID},
    }
    H.stub(C_Map, "GetMapInfo", function(id) return maps[id] end)
    H.stub(C_Map, "GetMapChildrenInfo", function(id)
        if id == worldID then
            return {{mapID = continentID, mapType = kind.Continent, name = "Continent"},
                {mapID = 103, mapType = kind.Zone, name = "Instance"}}
        end
        T.eq(id, continentID)
        return {{mapID = zoneID, name = "Valley"}, {mapID = 104, name = "Basin"}}
    end)
    local tag, choices, selectBasin
    local menu = {SetTag = function(_, value) tag = value end,
        CreateRadio = function(_, label, selected, choose, row)
            choices[#choices + 1] = {label, selected(row)}
            if label == "Basin" then selectBasin = function() choose(row) end end
        end}
    local dropdown = {SetupMenu = function(self, generator) choices = {}; generator(self, menu) end}
    WorldMapContinentDropdown_OnShow(dropdown)
    T.eq(tag, "MENU_WORLD_MAP_CONTINENT")
    T.same(choices, {{"Continent", true}})
    WorldMapZoneDropdown_OnShow(dropdown)
    T.eq(tag, "MENU_WORLD_MAP_ZONE")
    T.same(choices, {{"Basin", false}, {"Valley", true}})
    selectBasin()
    T.eq(current, 104)
end)

finish()
