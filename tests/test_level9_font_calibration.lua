local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

-- CTProbe GapsUI W7 records these inputs as lengths.
local texts = { [5] = "Hello", [43] = "The quick brown fox jumps over the lazy dog" }
local friz = "Fonts\\FRIZQT__.TTF"

local function near(actual, observed, tolerance, label)
    T.ok(math.abs(actual - observed) <= observed * tolerance,
        label .. ": observed " .. observed .. ", replayed " .. actual)
end

for _, client in ipairs(W.BOTH) do
    test("level 9 W7 " .. client[1] .. ": font round trips and approximate text layout", function()
        W.final(function(_, st)
            local frame = CreateFrame("Frame", nil, UIParent)
            local label = frame:CreateFontString(nil, "OVERLAY")
            for _, font in ipairs(sample(st, "W7").samples) do
                local description = font.font .. " at " .. font.size
                T.eq(label:SetFont(font.font, font.size, ""), font.set, description)
                local path, size, flags = label:GetFont()
                T.eq(path:lower(), font.fontBack.v[1]:lower(), description)
                T.eq(size, font.fontBack.v[2], description)
                T.eq(flags, font.fontBack.v[3], description)
                for _, reading in ipairs(font.texts) do
                    local text = assert(texts[reading.len], "unknown W7 input")
                    local case = description .. " with " .. text
                    label:SetWidth(0)
                    label:SetText(text)
                    local width = label:GetUnboundedStringWidth()
                    T.eq(label:GetStringWidth(), width, case)
                    local height = label:GetStringHeight()
                    near(height, reading.height, 0.05, case .. " line height")
                    -- Allow glyph-width error in Friz. The other faces have
                    -- different glyph advances that the fixed-cell model omits.
                    if font.font == friz then
                        near(width, reading.unbounded, 0.15, case .. " natural width")
                    end
                    label:SetWidth(60)
                    label:SetWordWrap(true)
                    T.eq(label:GetUnboundedStringWidth(), width, case)
                    T.eq(label:GetStringWidth() == width, reading.wrapWidth == reading.unbounded,
                        case .. " natural width after wrapping")
                    if reading.len == 43 then
                        T.eq(label:GetNumLines() > 1, reading.lines > 1, case)
                        T.eq(label:GetStringHeight() > height, reading.wrapHeight > reading.height, case)
                    end
                end
            end
        end, client[2])
    end)
end

W.finish()
