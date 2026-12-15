local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs(W.BOTH) do
    local label, toc = client[1], client[2]
    test(label .. " Line rotation returns an angle and a pivot", function()
        T.eq(W.ok(9, function()
            local line = CreateFrame("Frame"):CreateLine()
            local function read()
                local angle, pivot = line:GetRotation()
                return W.J(angle, type(pivot), select("#", line:GetRotation()))
            end
            local before = read()
            line:SetRotation(1)
            return W.J(before, read())
        end, toc), "returned [0|table|2|1|table|2]")
    end)

    test(label .. " FontString draw layer ignores the supplied sublevel", function()
        T.eq(W.ok(9, function()
            local frame = CreateFrame("Frame")
            local text = frame:CreateFontString(nil, "BACKGROUND", "GameFontNormal")
            local texture = frame:CreateTexture()
            local before = W.J(text:GetDrawLayer())
            text:SetDrawLayer("OVERLAY", 2)
            texture:SetDrawLayer("OVERLAY", 2)
            return W.J(before, W.J(text:GetDrawLayer()), texture:GetDrawLayer())
        end, toc), "returned [BACKGROUND|0|OVERLAY|0|OVERLAY|2]")
    end)
end

W.finish()
