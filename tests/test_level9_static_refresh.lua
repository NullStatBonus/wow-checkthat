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

finish()
