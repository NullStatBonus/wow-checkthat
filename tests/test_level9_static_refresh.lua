local _, test, T, finish, H = dofile("tests/harness.lua")()

local function price(rows)
    H.stub(package.loaded, "checkthat.harvestCache", {})
    local _, _, _, _, harness = dofile("tests/harness.lua")()
    local path = os.tmpname()
    T.finally(function() os.remove(path) end)
    local file = assert(io.open(path, "w"))
    assert(file:write('{"clients":{"forever":{"build":"1.60.1.71346","gaps":{"I6":{', rows, '}}}}}'))
    assert(file:close())
    H.stub(package.loaded, "checkthat.staticSnapshot", path)

    return harness.harvestData("forever", nil, "1.60.1.71346").items[2589].sellPrice
end

local old = [["old":{"sourceBuild":"1.60.1.71309","v":{"complete":true,"items":{"2589":"{\"p\":13}"}}}]]
local fresh = [["current":{"sourceBuild":"1.60.1.71346","v":{"complete":true,"items":{"2589":"{\"p\":29}"}}}]]

test("I6 selects only the complete current item capture", function()
    T.eq(price(old), nil)
    T.eq(price(old .. "," .. fresh), 29)
    T.eq(price(old .. "," .. fresh:gsub("true", "false")), nil)
    T.eq(price(old .. "," .. fresh .. "," .. fresh:gsub("current", "another")), nil)
end)

-- The published item table of the census build (tools/published_items.py, #1208).
test("the published table fills only what it proves", function()
    H.stub(package.loaded, "checkthat.harvestCache", {})
    local items = H.harvestData("forever", nil, assert(H.clientSurface("forever", ".")).build).items
    T.same({ items[2589].itemDescription, items[2589].sellPrice }, { "", 13 })
    -- In no table: the description and the older reading stay unknown.
    T.same({ items[10057].name ~= nil, items[10057].itemDescription, items[10057].sellPrice }, { true, nil, nil })
    -- Its table row changed after the older reading: only the description is known.
    T.same({ items[16882].itemDescription, items[16882].sellPrice, items[16882].maxStack }, { "", nil, nil })
    -- The client formats this text before it answers.
    T.eq(items[227337].itemDescription, nil)
    T.eq(H.harvestData("forever", nil, "stale").items[2589].itemDescription, nil)
end)
test("a frozen replay sees no published value", function()
    local build = assert(H.clientSurface("forever", ".")).build
    local path = os.tmpname()
    T.finally(function() os.remove(path) end)
    local file = assert(io.open(path, "w"))
    assert(file:write('{"clients":{"forever":{"build":"', build, '","gaps":{}}}}'))
    assert(file:close())
    for _, mode in ipairs({ { "checkthat.historicalFixture", "1.60.1.71309" }, { "checkthat.staticSnapshot", path } }) do
        H.stub(package.loaded, "checkthat.harvestCache", {})
        local _, _, _, _, harness = dofile("tests/harness.lua")()
        H.stub(package.loaded, mode[1], mode[2])
        T.eq(harness.harvestData("forever", nil, build).items[2589].itemDescription, nil, mode[1])
        package.loaded[mode[1]] = nil
    end
end)
test("an older reading never replaces a value of this build's record", function()
    local build = assert(H.clientSurface("forever", ".")).build
    local cache = {}
    H.stub(package.loaded, "checkthat.harvestCache", cache)
    local _, _, _, _, harness = dofile("tests/harness.lua")()
    harness.harvestData("forever", nil, build).items[2589] = nil
    local key
    for k, v in pairs(cache) do if type(k) == "string" and k:match("^recorded.*/forever%-items%.json$") and type(v) == "table" then key = k end end
    for k in pairs(cache) do if k ~= assert(key, "the bundled items are in the cache") then cache[k] = nil end end
    cache[key] = { items = { ["2589"] = { name = "Linen Cloth", quality = 1, sellPrice = 0, isCraftingReagent = false, itemDescription = "Read." } } }
    local item = harness.harvestData("forever", nil, build).items[2589]
    T.same({ item.sellPrice, item.isCraftingReagent, item.itemDescription, item.maxStack }, { 0, false, "Read.", 20 })
end)

finish()
