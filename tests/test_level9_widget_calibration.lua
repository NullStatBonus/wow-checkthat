-- What CTProbeWidgets read in the game (tests/fixtures/CTProbe/widgets.json) against the same probe in the fake client at level 9.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Json = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", Json)
local f = assert(io.open("tests/fixtures/CTProbe/widgets.json"))
local measured = assert(Json.Json.Decode(f:read("*a")))
f:close()

-- What the fake client does not claim. The game may hold a script, a template or a named frame that the fake client lacks. A false error is
-- worse than none, so it warns about an unknown template and accepts the other two.
local OPEN = { "badScript", "badTemplate", "missingRelative" }
local function clean(results, load)
    for _, key in ipairs(OPEN) do results.errors[key] = nil end
    for key, text in pairs(results.errors) do results.errors[key] = tostring(text):gsub("\nRelative.*", ""):gsub("\nLua Taint.*", "") end
    for _, row in ipairs(results["range.Slider"]) do row[3] = type(row[3]) == "string" and row[3]:gsub("\nLua Taint.*", "") or row[3] end
    for _, chat in ipairs(results.client.chat) do chat.buffer = type(chat.buffer) end
    results.client.level = nil -- the character's
    for path, name in pairs(load) do if name == "GENERAL_CHAT_DOCK" then load[path] = "GeneralDockManager" end end -- the frame's other name
    return results, load
end

local function show(v)
    if type(v) == "number" then return ("%g"):format(v) end
    if type(v) ~= "table" then return tostring(v) end
    local keys, out = {}, {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) if type(a) == type(b) then return a < b end return type(a) == "number" end)
    for _, k in ipairs(keys) do out[#out + 1] = (type(k) == "string" and k .. "=" or "") .. show(v[k]) end
    return "{" .. table.concat(out, ", ") .. "}"
end
for _, client in ipairs({ { "era", "Vanilla" }, { "forever", "Camelot" } }) do
    test("widget calibration: " .. client[1] .. " answers as the game did", function()
        local got
        W.at(9, function(ctx)
            for _ = 1, 160 do ctx.advance(0.5) end
            local _, run = next(CTProbeWidgetsDB)
            got = { done = run.done, errors = run.errors }
            if os.getenv("CT_PROBE_DUMP") then for id, v in pairs(run.results) do if id:find("^order") or id:find("^scroll") then io.write("D ", id, " ", show(v), "\n") end end end
            got.results, got.load = clean(run.results, run.load.file)
        end, "tools/ctprobe/CTProbeWidgets/CTProbeWidgets_" .. client[2] .. ".toc")
        T.ok(got and got.done, "the probe finished")
        T.same(got.errors, {})
        local want, wrong = measured[client[1]], {}
        clean(want.results, want.load)
        want.results["size.inHandler"], got.results["size.inHandler"] = nil, nil -- the probe compares with 40, and Forever reads just under it
        for id, value in pairs(want.results) do
            local a, b = show(value), show(got.results[id])
            if a ~= b then wrong[#wrong + 1] = id .. "\n  game " .. a .. "\n  fake " .. b end
        end
        if show(want.load) ~= show(got.load) then wrong[#wrong + 1] = "load\n  game " .. show(want.load) .. "\n  fake " .. show(got.load) end
        for id, value in pairs(want.later.results) do -- probe version 2, read on a later build of Forever
            local a, b = show(value), show(got.results[id])
            if a ~= b then wrong[#wrong + 1] = id .. "\n  game " .. a .. "\n  fake " .. b end
        end
        table.sort(wrong)
        T.eq(table.concat(wrong, "\n"), "")
    end)
end
for _, client in ipairs({ { "era", "Vanilla" }, { "forever", "Camelot" } }) do
    test("saved file probe: " .. client[1] .. " reads its values back after a reload", function()
        W.at(9, function(ctx)
            ctx.reload()
            local _, seen = next(CTProbeSavedSeen)
            T.eq(seen.loads, 2)
            T.eq(seen.values.booleans, "{string no = false; string yes = true}")
            T.eq(seen.values.dropped, "{string frame = {}; string kept = number 1}")
            T.eq(seen.odd, "{string after = string text}")
            T.ok(seen.values.numbers:find("minusZero = number 0;", 1, true))
            T.eq(seen.sharedStays, false)
            ctx.reload()
            _, seen = next(CTProbeSavedSeen)
            T.eq(seen.loads, 3)
        end, "tools/ctprobe/CTProbeSaved/CTProbeSaved_" .. client[2] .. ".toc")
    end)
end
W.finish()
