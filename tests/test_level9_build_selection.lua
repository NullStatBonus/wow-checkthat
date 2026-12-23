local _, test, T, finish, H = dofile("tests/harness.lua")()

test("candidate calibration only credits the current Forever build", function()
    local current, previous, oldest = "1.60.1.71619", "1.60.1.71427", "1.60.1.71309"
    local earlier = "1.60.1.71542"
    local ns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns)
    local pipe = assert(io.popen("mktemp -d"))
    local dir = assert(pipe:read("*l"))
    pipe:close()
    local log = dir .. "/replay.log"
    T.finally(function()
        os.remove(log)
        os.remove(dir)
    end)
    local function record(id, rows)
        local path = dir .. "/" .. id .. ".json"
        T.finally(function() os.remove(path) end)
        local file = assert(io.open(path, "w"))
        assert(file:write(ns.Json.Encode({ forever = { build = current, gaps = { [id] = rows } } })))
        assert(file:close())
    end
    local first = { v = "oldest", sourceBuild = oldest }
    local second = { v = "previous", sourceBuild = previous }
    local fresh = { v = "current", sourceBuild = current }
    record("W24", { first = first, second = second, fresh = fresh })
    record("W25", { first = first, second = second })
    record("W26", { invalid = { v = "future", sourceBuild = "1.60.1.99999" }, fresh = fresh })
    record("W27", { invalid = { v = "unknown", sourceBuild = "1.60.1.1" }, fresh = fresh })
    record("W28", { fresh = fresh, additional = { v = "implicit current" } })
    record("W29", { fresh = fresh })
    record("W30", { second = second, earlier = { v = "earlier", sourceBuild = earlier } })
    local getenv, useDir = os.getenv, true
    H.stub(os, "getenv", function(key)
        if key == "CT_CALIBRATION_DIR" then return useDir and dir or nil end
        if key == "CT_CALIBRATION_LOG" then return log end
        return getenv(key)
    end)
    H.stub(package.loaded, "checkthat.measuredValuesFile", nil)
    H.stub(package.loaded, "checkthat.recordedBundled", nil)
    local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
    local sample = W.calibration()
    T.raises(function()
        sample({ surface = { client = "forever", build = "1.60.1.99999" } }, "W24")
    end, "calibration build mismatch")
    local st = { surface = { client = "forever", build = current } }
    local values = {}
    sample(st, "W24", function(value, source) values[#values + 1] = { value, source } end)
    T.same(values, { { "current", current } })
    T.same({ sample(st, "W25") }, { "previous", previous, "second" })
    -- A reading taken on 71542 is still accepted and keeps its own build.
    T.same({ sample(st, "W30") }, { "earlier", earlier, "earlier" })
    local function unexpected() error("replay must not start") end
    T.raises(function() sample(st, "W26", unexpected) end, "observation build mismatch")
    T.raises(function() sample(st, "W27", unexpected) end, "observation build mismatch")
    T.raises(function() sample(st, "W28") end, "one unambiguous measurement")
    T.raises(function() sample(st, "W29", unexpected) end, "replay must not start")
    -- Exercise the bundled archive without awarding current candidate credit.
    useDir = false
    local _, source = W.calibration()(st, "M4")
    T.eq(source, previous)
    local file = assert(io.open(log, "r"))
    local contents = file:read("*a")
    file:close()
    T.eq(contents, "forever W24\n")
end)

finish()
