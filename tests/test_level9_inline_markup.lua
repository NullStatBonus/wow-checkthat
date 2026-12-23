local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function coin(path, size) return ("|T%s:%d:%d|t"):format(path, size, size) end

for _, recorded in ipairs({ true, false }) do
    for _, client in ipairs(W.BOTH) do
        test(("inline markup %s %s: text is measured as drawn"):format(client[1], recorded and "recorded" or "modeled"), function()
            if recorded then W.withRealData() end
            W.final(function()
                local fs = CreateFrame("Frame", nil, UIParent):CreateFontString(nil, "OVERLAY")
                fs:SetFont("Fonts\\Custom.ttf", 12, "")
                local function width(text) fs:SetText(text); return fs:GetStringWidth() end
                local function near(a, b, label) T.ok(math.abs(a - b) < 0.001, label .. ": expected " .. b .. ", got " .. a) end
                local ten, silver = width("10"), "Interface\\MoneyFrame\\UI-SilverIcon"
                near(width(coin(silver, 12)), 12, "one texture takes its declared width")
                near(width("10" .. coin(silver, 12)), ten + 12, "text and texture")
                near(width("10" .. coin("A", 12)), ten + 12, "the path length does not count")
                near(width("10" .. coin(silver, 12):rep(3)), ten + 36, "three coins")
                near(width("10|T" .. silver .. ":14:20:0:-2|t"), ten + 20, "height comes before width")
                near(width("10|T" .. silver .. ":14|t"), ten + 14, "a missing width follows the height")
                near(width("10|T" .. silver .. ":0|t"), ten + 12, "no size follows the font")
                near(width("10|A:some-long-atlas-name:10:16:0:0|a"), ten + 16, "atlas")
                near(width("|cffffffff10|r"), ten, "color")
                near(width("|cnGREEN_FONT_COLOR:10|r"), ten, "named color")
                near(width("|Hitem:2589::::::::|h10|h"), ten, "link label")
                near(width("|Hitem:2589|h" .. coin(silver, 12) .. "10|h"), ten + 12, "texture in a link")
                near(width("1||"), ten, "an escaped pipe is one character")
                near(width("||Tx"), width("abc"), "an escaped pipe does not open markup")
                near(width("10|n10"), ten, "|n starts a line")
                T.eq(fs:GetNumLines(), 2)
                near(width("\195\169\195\169"), ten, "UTF-8")
                near(width("|Tabc"), width("xxxxx"), "unclosed markup stays text")
                T.eq(width("abc|Txx:12:12|t") > width("abc"), true)

                -- #1051: a texture path must not add a line.
                local text = "Projected +44" .. coin(silver, 12)
                fs:SetWordWrap(true)
                for _, limit in ipairs({ 176, 166 }) do
                    fs:SetWidth(limit)
                    fs:SetText("One line")
                    local height = fs:GetStringHeight()
                    fs:SetText(text)
                    T.eq(fs:GetNumLines(), 1, "one line at " .. limit)
                    T.eq(fs:GetStringHeight(), height, "one line high at " .. limit)
                    T.eq(fs:GetText(), text, "the source text stays")
                end
                fs:SetWidth(50)
                T.ok(fs:GetNumLines() > 1, "a narrow width still wraps")
                fs:SetWordWrap(false)
                fs:SetWidth(166)
                T.eq(fs:IsTruncated(), false)
                fs:SetWidth(50)
                T.eq(fs:IsTruncated(), true)
            end, client[2])
        end)
    end
end

W.finish()
