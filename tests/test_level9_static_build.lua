local _, test, T, finish, H = dofile("tests/harness.lua")()

local current, prior = "1.60.1.71427", "1.60.1.71309"
local function snapshot(gaps)
    local path = os.tmpname()
    T.finally(function() os.remove(path) end)
    local file = assert(io.open(path, "w"))
    assert(file:write('{"clients":{"forever":{"build":"', current, '","gaps":{', gaps, '}}}}'))
    assert(file:close())
    return path
end

test("static snapshots stay separate at the same client build", function()
    H.stub(package.loaded, "checkthat.staticSnapshot",
        snapshot([=["S3":{"current":{"v":{"specs":[[{"id":1}]]}}}]=]))
    T.eq(H.recordedData("forever", nil, current).talentCalibration.specs[1][1].id, 1)
    package.loaded["checkthat.staticSnapshot"] =
        snapshot([=["S3":{"current":{"v":{"specs":[[{"id":2}]]}}}]=])
    T.eq(H.recordedData("forever", nil, current).talentCalibration.specs[1][1].id, 2)
end)

test("current talent trees cannot borrow availability from an older build", function()
    H.stub(package.loaded, "checkthat.historicalFixture", prior)
    H.stub(package.loaded, "checkthat.staticSnapshot", snapshot([=[
      "S3":{"player":{"v":{"classID":8,"specs":[[{"id":1}]],"tabs":[{"name":"Current"}]}}},
      "S5":{"player":{"sourceBuild":"1.60.1.71309","v":{"level":10,"tabs":[[]]}}}
    ]=]))
    local calibration = H.recordedData("forever", nil, current).talentCalibration
    T.eq(calibration.trees[8][1].name, "Current")
    T.eq(calibration.availability[8], nil)
end)

test("a bundled read cannot bypass strict static snapshot build validation", function()
    local path = snapshot("")
    H.stub(package.loaded, "checkthat.bundledSnapshot", path)
    H.recordedData("forever", nil, prior)
    H.stub(package.loaded, "checkthat.staticSnapshot", path)
    T.raises(function() H.recordedData("forever", nil, prior) end, "wrong static snapshot")
end)

for _, build in ipairs({ "1.60.1.71542", "1.60.1.71619" }) do
    test(build .. " only reads the 71427 archive in historical fixture tests", function()
        local path = snapshot([=["S3":{"current":{"v":{"specs":[[{"id":1}]]}}}]=])
        H.stub(package.loaded, "checkthat.bundledSnapshot", path)
        T.eq(H.recordedData("forever", nil, build).talentCalibration, nil)
        H.stub(package.loaded, "checkthat.historicalFixture", prior)
        T.eq(H.recordedData("forever", nil, build).talentCalibration.build, current)
        H.stub(package.loaded, "checkthat.staticSnapshot", path)
        T.raises(function() H.recordedData("forever", nil, build) end, "wrong static snapshot")
    end)
end

test("the bundled Forever client is build 71619", function()
    local surface = assert(H.clientSurface("forever", "."))
    T.eq(surface.build, "1.60.1.71619")
    T.eq(surface.cvars.userTCPSelection, "0")
    T.eq(surface.game.strings.PREFER_TCP, "Prefer TCP")
end)

test("trait calibration uses current nodes and hashes for overlapping trees", function()
    H.stub(package.loaded, "checkthat.historicalFixture", prior)
    H.stub(package.loaded, "checkthat.staticSnapshot", snapshot([=[
      "S4":{
        "old":{"sourceBuild":"1.60.1.71309","v":{"trees":[{"treeID":1,"nodeCount":1,"nodeList":{"n":1,"v":[[10]]}}]}},
        "now":{"v":{"trees":[{"treeID":1,"nodeCount":1,"nodeList":{"n":1,"v":[[20]]}}]}}},
      "S13":{
        "old":{"sourceBuild":"1.60.1.71309","v":{"hashes":[
          {"treeID":1,"ok":true,"v":[10,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]},
          {"treeID":2,"ok":true,"v":[10,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]}]}},
        "now":{"v":{"hashes":[{"treeID":1,"ok":true,"v":[20,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]}]}}}
    ]=]))
    local calibration = H.recordedData("forever", nil, current).traitCalibration
    T.same(calibration.nodes[1], { 20 })
    T.eq(calibration.hashes[1][1], 20)
    package.loaded["checkthat.historicalFixture"] = nil
    calibration = H.recordedData("forever", nil, current).traitCalibration
    T.eq(calibration.hashes[2], nil)
end)

finish()
