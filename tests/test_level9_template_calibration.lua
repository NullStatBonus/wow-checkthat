local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test("level 9: forbidden templates match the " .. name .. " W12 capture", function()
        local expected, actual = {}, {}
        W.final(function(_, st)
            local capture = sample(st, "W12")
            local count = 0
            for template, row in pairs(capture.templates) do
                count = count + 1
                if row.err then
                    -- Forever appends the probe addon's taint attribution.
                    expected[template] = row.err:match("^[^\n]+")
                    local kind = assert(st.surface.game.templateNames[template], template)
                    local ok, result = pcall(CreateFrame, kind, nil, UIParent, template)
                    actual[template] = not ok and result
                end
            end
            T.eq(count, capture.count)
            for template in pairs(H.FORBIDDEN_TEMPLATES[name]) do
                if template ~= template:lower() then T.ok(expected[template], "missing rejection of " .. template) end
            end
        end, toc)
        T.same(actual, expected, name .. " W12 forbidden templates")
    end)
end

W.finish()
