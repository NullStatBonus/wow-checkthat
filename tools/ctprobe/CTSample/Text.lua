-- Collects what the simulator needs for the size of texts (gap W7). Nothing here judges the game.
-- Every width is a whole number of screen pixels, so the letters are measured for each pixel size: alone, before another letter, and in the pairs that move closer together.
-- Then come random texts with a width, lines and a scale, in batches of their own seeds. The first batch is for finding the rules. The others stay unread until the rules are committed.
local _, ns = ...
local FONTS = { "FRIZQT__", "ARIALN", "MORPHEUS", "SKURRI" }
local SIZES = { 8, 9, 10, 11, 12, 13, 14, 15, 16, 18, 20, 22, 24, 26, 32 }
local WORDS = { "a", "I", "to", "the", "of", "Sword", "level", "Requires", "Will", "ToFu", "AVATAR", "10", "2,500", "gold.", "(rare)", "item-level", "supercalifragilistic", "\195\169t\195\169", "|cff00ff00green|r", "two  spaces", "new\nline" }
local FLAGS = { "", "", "", "OUTLINE", "THICKOUTLINE" }
local BATCH = 300
local FIRST, LAST = 6, 64 -- pixel sizes
ns.textSeeds, ns.textCount = { 72, 73, 74, 75 }, 4100 -- three tries share the 5% of doubt: each needs 4,095 texts without a difference
-- The pairs that version 3 found closer together at 54 and 59 pixels, two letters each.
local CLOSER = {
    FRIZQT__ = [[,1-T-V-W-Y.101071,1.10111213141516171819212731374147515761677,7.71727374757677787:8187919497ACAGAOAQATAUAVAWAYAcAdAeAgAoAqAtAuAvAwAyBABVBWBYCODADVDWDXDYF,F.FAFOFaFeFoFrFuGTGVGWGYK-KCKGKOKeKoKuKyLGLOLTLULVLWLYLyOAOVOWOXOYP,P-P.PAPJPaPePoR-RCRGRORURVRWRYReRoSAT,T-T.T:T;TATCTGTOTaTcTeTgToTrTsTuTvTwTyV,V-V.V:V;VAVCVGVOVaVeVgVoVrVuW,W.W:W;WAWCWGWOWaWeWgWoWrWuX-XCXOXQXeXoXuXyY,Y-Y.Y:Y;YAYCYGYOYSYaYeYgYoYpYuYvZvZyavawaybvbwbyeteveweyfagagehyk-kekgkomvmwmynTnvnwnyoTovowoxoypyr,r-r.rav,v.vavcvevgvow,w.wawcwgxcxexoxqy,y.yaycyeygyo]],
    ARIALN = [[11ATAVAWAYF,F.FALTLVLWLYLyP,P.PAT,T-T.T:T;TATaTcTeTiToTrTsTuTwTyV,V-V.V:V;VAVaVeVoVrVuVyW,W.WAWaY,Y-Y.Y:Y;YAYaYeYiYoYpYqYuYvr,r.v,v.w,w.y,y.]],
    MORPHEUS = [[AVAWAvAwOUOVOWOYRA]],
}
local function path(name) return "Fonts\\" .. name .. ".TTF" end
local function short(v) return v and (("%.4f"):format(v):gsub("0+$", ""):gsub("%.$", "")) or "-" end
local function shown(text) return (text:gsub("|", "||")) end

function ns.texts(seed, n)
    local pick, out = ns.random(seed), {}
    local function one(list) return list[pick(#list)] end
    for i = 1, n do
        local words = {}
        for k = 1, pick(9) do
            words[k] = one(WORDS)
            if pick(3) == 1 then
                local letters = {}
                for j = 1, pick(8) do letters[j] = string.char(32 + pick(94)) end
                words[k] = shown(table.concat(letters))
            end
        end
        out[i] = { font = one(FONTS), size = one(SIZES), flags = one(FLAGS), scale = one({ 1, 1, 1, 0.5, 0.8, 1.5 }), text = table.concat(words, " "),
            width = one({ 0, 0, 40, 75, 120, 300 }), wrap = pick(4) > 1, lines = one({ 0, 0, 1, 2 }), spacing = one({ 0, 0, 0, 3 }), height = one({ 0, 0, 0, 20 }) }
    end
    return out
end

function ns.collect(done)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetPoint("TOPLEFT"); f:SetSize(10, 10); f:SetAlpha(0)
    local jobs, high = {}, select(2, GetPhysicalScreenSize())
    local out = { build = (select(2, GetBuildInfo())), client = (select(4, GetBuildInfo())), scale = f:GetEffectiveScale(), physical = { GetPhysicalScreenSize() }, alone = {}, before = {}, closer = {}, spaces = {}, texts = {}, fonts = {} }
    CTSampleDB = CTSampleDB or {}
    CTSampleDB.text = out
    local g = CreateFrame("Frame", nil, f)
    g:SetPoint("TOPLEFT"); g:SetSize(10, 10); g:SetScale(768 / high / f:GetEffectiveScale()) -- one unit is one pixel
    local fs = g:CreateFontString(nil, "OVERLAY")
    local function width(text) fs:SetText(shown(text)); return ("%.0f"):format(fs:GetStringWidth()) end
    for _, name in ipairs(FONTS) do
        for size = FIRST, LAST do
            jobs[#jobs + 1] = function()
                fs:SetFont(path(name), size, "")
                local alone, before, closer, key = {}, {}, {}, name .. " " .. size
                for b = 32, 126 do alone[#alone + 1] = width(string.char(b)); before[#before + 1] = width(string.char(b) .. "!") end
                alone[#alone + 1] = width("\195\169"); before[#before + 1] = width("\195\169!")
                for pair in (CLOSER[name] or ""):gmatch("..") do closer[#closer + 1] = width(pair) end
                out.alone[key], out.before[key], out.closer[key] = table.concat(alone, " "), table.concat(before, " "), table.concat(closer, " ")
                fs:SetText("Ag"); out.alone[key .. " height"] = short(fs:GetStringHeight())
            end
        end
        jobs[#jobs + 1] = function() -- does a space move closer to a letter, and does a space at the end count?
            fs:SetFont(path(name), 54, "")
            local row = {}
            for b = 33, 126 do row[#row + 1] = width("!" .. string.char(b)) .. "/" .. width(" " .. string.char(b)) .. "/" .. width(string.char(b) .. " ") .. "/" .. width(string.char(b) .. " !") end
            out.spaces[name] = table.concat(row, " ")
        end
    end
    -- The look of each stock font. Reading it changes nothing.
    for _, name in ipairs(GetFonts and GetFonts() or {}) do
        jobs[#jobs + 1] = function()
            local font = type(name) == "string" and _G[name]
            if type(font) ~= "table" or not font.GetFont then return end
            local row = {}
            for _, method in ipairs({ "GetFont", "GetTextColor", "GetShadowColor", "GetShadowOffset", "GetSpacing", "GetJustifyH", "GetJustifyV" }) do
                local got = { font[method](font) }
                for i = 1, #got do got[i] = type(got[i]) == "number" and short(got[i]) or tostring(got[i]) end
                row[#row + 1] = table.concat(got, ",")
            end
            out.fonts[name] = table.concat(row, ";")
        end
    end
    for _, seed in ipairs(ns.textSeeds) do
        local kept, parents = {}, {} -- one parent for each scale, so no text changes its size later
        out.texts[seed] = kept
        for i, t in ipairs(ns.texts(seed, ns.textCount)) do
            jobs[#jobs + 1] = function()
                local p = parents[t.scale]
                if not p then p = CreateFrame("Frame", nil, f); p:SetPoint("TOPLEFT"); p:SetSize(10, 10); p:SetScale(t.scale); parents[t.scale] = p end
                local s = p:CreateFontString(nil, "OVERLAY")
                s:SetPoint("TOPLEFT"); s:SetFont(path(t.font), t.size, t.flags)
                s:SetSpacing(t.spacing); s:SetWordWrap(t.wrap); s:SetMaxLines(t.lines)
                if t.width > 0 then s:SetWidth(t.width) end
                if t.height > 0 then s:SetHeight(t.height) end
                s:SetText(t.text)
                kept[i] = table.concat({ short(s:GetStringWidth()), short(s:GetUnboundedStringWidth()), short(s:GetWrappedWidth()), short(s:GetStringHeight()), short(s:GetWidth()), short(s:GetHeight()),
                    s:GetNumLines(), tostring(s:IsTruncated()), short(s:GetLeft() and s:GetRight() - s:GetLeft()), short(s:GetTop() and s:GetTop() - s:GetBottom()) }, " ")
                s:Hide()
            end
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
