local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

for _, client in ipairs(W.BOTH) do
    test("level 9 W10 " .. client[1] .. ": captured layout pieces on fresh frames", function()
        W.final(function(_, st)
            local expected = sample(st, "W10")
            local count = 0
            for name, row in pairs(expected.layouts) do
                count = count + 1
                local frame = CreateFrame("Frame", nil, UIParent)
                local layout = assert(NineSliceLayouts[name], name)
                local entries = 0
                for _ in pairs(layout) do entries = entries + 1 end
                T.eq(entries, row.layoutEntries, name)
                -- Like CTProbe, pass no texture kit. Failed applications still create some regions.
                local ok, err = pcall(NineSliceUtil.ApplyLayout, frame, layout)
                T.eq(ok, row.err == false, name)
                if not ok then
                    T.ok(tostring(err):find("string expected, got nil", 1, true), name)
                end
                T.eq(frame:GetNumRegions(), row.regions, name)
                T.eq(frame:GetNumChildren(), row.children, name)
                for key, kind in pairs(row.pieces) do
                    T.eq("table:" .. frame[key]:GetObjectType(), kind, name .. "." .. key)
                end
                frame:Hide()
            end
            T.eq(count, expected.count)
        end, client[2])
    end)
end
W.finish()
