-- Collects the size of texts: the simulator only estimates it (gap W7), so there is no answer to compare yet. Nothing here judges the game.
-- The widths of single letters come first, then pairs (does the game move letters together?), then random texts with a width, lines and a scale.
local _, ns = ...
local FONTS = { "FRIZQT__", "ARIALN", "MORPHEUS", "SKURRI" }
local SIZES = { 8, 9, 10, 11, 12, 13, 14, 15, 16, 18, 20, 22, 24, 26, 32 }
local WORDS = { "a", "I", "to", "the", "of", "Sword", "level", "Requires", "Will", "ToFu", "AVATAR", "10", "2,500", "gold.", "(rare)", "item-level", "supercalifragilistic", "\195\169t\195\169", "|cff00ff00green|r", "two  spaces", "new\nline" }
local FLAGS = { "", "", "", "OUTLINE", "THICKOUTLINE" }
local BATCH = 300
local function path(name) return "Fonts\\" .. name .. ".TTF" end
local function short(v) return v and (("%.4f"):format(v):gsub("0+$", ""):gsub("%.$", "")) or "-" end

function ns.texts(seed, n)
    local pick, out = ns.random(seed), {}
    local function one(list) return list[pick(#list)] end
    for i = 1, n do
        local words = {}
        for k = 1, pick(9) do words[k] = one(WORDS) end
        out[i] = { font = one(FONTS), size = one(SIZES), flags = one(FLAGS), scale = one({ 1, 1, 1, 0.5, 0.8, 1.5 }), text = table.concat(words, " "),
            width = one({ 0, 0, 40, 75, 120, 300 }), wrap = pick(4) > 1, lines = one({ 0, 0, 1, 2 }), spacing = one({ 0, 0, 0, 3 }), height = one({ 0, 0, 0, 20 }) }
    end
    return out
end

function ns.collect(done)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetPoint("TOPLEFT"); f:SetSize(10, 10); f:SetAlpha(0)
    local jobs, out = {}, { build = (select(2, GetBuildInfo())), client = (select(4, GetBuildInfo())), scale = f:GetEffectiveScale(), seed = 71, letters = {}, heights = {}, pairs = {}, texts = {} }
    if GetPhysicalScreenSize then out.physical = { GetPhysicalScreenSize() } end
    CTSampleDB = CTSampleDB or {}
    CTSampleDB.text = out
    local fs = f:CreateFontString(nil, "OVERLAY")
    -- Two passes: the second shows whether the first use of a font answers too early.
    for pass = 1, 2 do
        for _, name in ipairs(FONTS) do
            for _, flags in ipairs({ "", "OUTLINE", "THICKOUTLINE" }) do
                for _, size in ipairs(flags == "" and SIZES or { 10, 12, 16 }) do
                    jobs[#jobs + 1] = function()
                        fs:SetFont(path(name), size, flags)
                        local key, widths = name .. " " .. size .. " " .. flags, {}
                        for b = 32, 126 do
                            fs:SetText(b == 124 and "||" or string.char(b)); widths[#widths + 1] = short(fs:GetStringWidth())
                        end
                        widths = table.concat(widths, " ")
                        fs:SetText("Ag"); local height = short(fs:GetStringHeight()) .. " " .. short(fs.GetLineHeight and fs:GetLineHeight())
                        if pass == 1 then out.letters[key], out.heights[key] = widths, height
                        elseif out.letters[key] ~= widths or out.heights[key] ~= height then out.letters[key .. " again"], out.heights[key .. " again"] = widths, height end
                    end
                end
            end
        end
    end
    for _, name in ipairs(FONTS) do
        for a = 33, 126 do
            jobs[#jobs + 1] = function()
                fs:SetFont(path(name), 32, "")
                local row = {}
                for b = 33, 126 do
                    fs:SetText((a == 124 and "||" or string.char(a)) .. (b == 124 and "||" or string.char(b))); row[#row + 1] = short(fs:GetStringWidth())
                end
                out.pairs[name .. " " .. a] = table.concat(row, " ")
            end
        end
    end
    for i, t in ipairs(ns.texts(out.seed, 2000)) do
        jobs[#jobs + 1] = function()
            f:SetScale(t.scale)
            local s = f:CreateFontString(nil, "OVERLAY")
            s:SetPoint("TOPLEFT"); s:SetFont(path(t.font), t.size, t.flags)
            s:SetSpacing(t.spacing); s:SetWordWrap(t.wrap); s:SetMaxLines(t.lines)
            if t.width > 0 then s:SetWidth(t.width) end
            if t.height > 0 then s:SetHeight(t.height) end
            s:SetText(t.text)
            out.texts[i] = table.concat({ short(s:GetStringWidth()), short(s:GetUnboundedStringWidth()), short(s:GetWrappedWidth()), short(s:GetStringHeight()), short(s:GetWidth()), short(s:GetHeight()),
                s:GetNumLines(), tostring(s:IsTruncated()), short(s:GetLeft() and s:GetRight() - s:GetLeft()), short(s:GetTop() and s:GetTop() - s:GetBottom()) }, " ")
            s:Hide()
            f:SetScale(1)
        end
    end
    local at, errors = 0, 0
    f:SetScript("OnUpdate", function()
        local stop = debugprofilestop() + 20 -- milliseconds for each frame of the game
        for _ = 1, BATCH do
            at = at + 1
            if not jobs[at] then
                f:SetScript("OnUpdate", nil); f:Hide()
                out.finished, out.errors = true, errors
                return done(("(%d jobs %d errors)"):format(#jobs, errors))
            end
            local ok, why = pcall(jobs[at])
            if not ok then errors = errors + 1; out.error = tostring(why):gsub("|", "!"):sub(1, 200) end
            if debugprofilestop() > stop then return end
        end
    end)
    return #jobs
end
