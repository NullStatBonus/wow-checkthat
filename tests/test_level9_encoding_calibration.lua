local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test("level 9: replay " .. name .. " CTProbe encoding", function()
        W.final(function(_, st)
            T.same(readers()("M11"), sample(st, "M11"), name .. " M11")
        end, toc)
    end)

    test("level 9: replay " .. name .. " CTProbe file assets", function()
        local dir = W.tmpTree({
            ["CTProbe/CTProbe.lua"] = "",
            ["CTProbe/CTProbe.toc"] = "",
            ["CheckThat/Media/Sounds/tick.ogg"] = "",
        })
        T.finally(function() os.execute("rm -rf " .. dir) end)
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(name, ".")), addonsRoot = dir,
            widgets = true, gameData = true, level8 = true, level9 = true })
        T.same(readers()("M12"), sample(st, "M12"), name .. " M12")
    end)
end
W.finish()
