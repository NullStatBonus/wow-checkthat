-- Offline level 10: answers that the comparison with the game (#1108) showed to be wrong. Level 9 is released and keeps its answers.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function range(place)
    local p = CreateFrame("Frame", nil, UIParent); p:SetSize(100, 60); p:SetPoint("CENTER")
    local s, c = CreateFrame("ScrollFrame", nil, p), CreateFrame("Frame")
    place(s); c:SetSize(130, 200); s:SetScrollChild(c)
    return s
end
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": the scroll range uses the size that anchors give", function()
        for level, want in pairs({ [9] = { 200, 130 }, [10] = { 140, 30 } }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function(ctx)
                local corners = range(function(s) s:SetPoint("TOPLEFT"); s:SetPoint("BOTTOMRIGHT") end)
                local sized = range(function(s) s:SetSize(100, 60); s:SetPoint("CENTER") end)
                ctx.advance(0.1)
                local stretched = range(function(s) s:SetSize(100, 60); s:SetPoint("CENTER") end)
                local child, tall = stretched:GetScrollChild(), CreateFrame("Frame", nil, UIParent)
                tall:SetSize(130, 200); tall:SetPoint("CENTER"); child:SetSize(0, 0); child:SetAllPoints(tall); ctx.advance(0.1)
                T.same({ stretched:GetVerticalScrollRange(), stretched:GetHorizontalScrollRange() }, level < 10 and { 0, 0 } or { 140, 30 }, "a child that anchors size, level " .. level)
                T.same({ corners:GetVerticalScrollRange(), corners:GetHorizontalScrollRange() }, want, "corners, level " .. level)
                T.same({ sized:GetVerticalScrollRange(), sized:GetHorizontalScrollRange() }, { 140, 30 }, "its own size, level " .. level)
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": a disabled button says so, and RegisterEvent answers", function()
        for level, want in pairs({ [9] = { "NORMAL" }, [10] = { "DISABLED", true, false, true, false } }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function()
                local b, f = CreateFrame("Button"), CreateFrame("Frame")
                b:Disable()
                T.same({ b:GetButtonState(), f:RegisterEvent("BAG_UPDATE"), f:RegisterEvent("BAG_UPDATE"), f:RegisterUnitEvent("UNIT_HEALTH", "player"),
                    f:RegisterUnitEvent("UNIT_HEALTH", "player") }, want, "level " .. level)
                b:Enable(); T.eq(b:GetButtonState(), "NORMAL")
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
-- What the first session only noted (#1220). Forever's colors are the game's. Era's come from the same rule (tools/font_colors.py).
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": font colors, the edge of the screen and a missing template", function()
        for _, level in ipairs({ 9, 10 }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function()
                local new = level == 10
                local gold, white, black = { 255, client == "era" and 209 or 210, 0 }, { 255, 255, 255 }, { 0, 0, 0 }
                local function color(o) local out = { o:GetTextColor() }; for i = 1, 3 do out[i] = math.floor(out[i] * 255 + 0.5) end; out[4] = nil; return out end
                local f = CreateFrame("Frame", nil, UIParent)
                local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                T.same(color(GameFontNormal), new and gold or white, "the font"); T.same(color(text), new and gold or white, "a text that uses it")
                T.same(color(GameFontHighlight), white)
                text:SetFontObject("QuestFont"); T.same(color(text), new and black or white, "another font")
                local box = CreateFrame("EditBox"); box:SetFontObject(GameFontNormal); T.same(color(box), new and gold or white, "an edit box")
                local copy = CreateFont("CTColorCopy"); copy:CopyFontObject(GameFontNormal); T.same(color(copy), new and gold or white, "a copy")
                local before = GameFontNormal.textColor; GameFontNormal.textColor = true; T.same(color(text), new and black or white); GameFontNormal.textColor = before
                copy:SetTextColor(0, 0, 1); text:SetFontObject(copy); T.same(color(text), new and { 0, 0, 255 } or white, "a font of the addon")
                text:SetTextColor(0, 1, 0); T.same(color(text), { 0, 255, 0 }, "its own color")

                f:SetSize(100, 100); f:SetClampedToScreen(true); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
                T.same({ f:GetLeft(), f:GetTop() - UIParent:GetTop() }, new and { 0, 0 } or { -50, 50 }, "clamped")
                T.eq(select(4, f:GetPoint()), -50, "the anchor keeps its offset")
                f:ClearAllPoints(); f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 30, -30)
                T.same({ f:GetRight() - UIParent:GetRight(), f:GetBottom() }, new and { 0, 0 } or { 30, -30 }, "the other corner")
                f:SetClampedToScreen(false); T.eq(f:GetBottom(), -30, "not clamped")

                local ok, why = pcall(CreateFrame, "Frame", nil, UIParent, "CTNoSuchTemplate")
                T.eq(ok, not new); if new then T.eq(why, "CreateFrame(): Couldn't find inherited node 'CTNoSuchTemplate'") end
                for _, name in ipairs({ "UIPanelButtonTemplate", "uipanelbuttontemplate" }) do T.eq((pcall(CreateFrame, "Button", nil, UIParent, name)), true, name) end
                if client == "forever" then T.eq((pcall(CreateFrame, "AuraContainer", nil, UIParent, "customauracontainertemplate")), true, "the census name in another case") end
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
for _, entry in ipairs(W.BOTH) do
    local client = entry[1]
    if H.uiSourceDir(client) then test(client .. ": XML colors, the label of a button, a template that loads later, and the scale of UIParent", function()
        local dir = W.tmpTree({ ["ZZ/ZZ.toc"] = "## Interface: " .. (client == "era" and 11509 or 16001) .. "\n## Title: ZZ\nZZ.xml\n", ["ZZ/ZZ.xml"] = [[<Ui>
<Font name="ZZBlue" inherits="GameFontNormal"><Color r="0" g="0" b="1"/></Font>
<Frame name="ZZFrame" parent="UIParent" clampedToScreen="true"><Size x="50" y="50"/><Anchors><Anchor point="TOPLEFT" x="-50" y="0"/></Anchors>
<Layers><Layer level="ARTWORK">
<FontString parentKey="Red" inherits="GameFontDisable"><Color r="1" g="0" b="0"/></FontString>
<FontString parentKey="Named" inherits="GameFontDisable"><Color color="NORMAL_FONT_COLOR"/></FontString>
</Layer></Layers></Frame>
<Button name="ZZButton" parent="UIParent"><ButtonText/><NormalFont style="GameFontNormal"/></Button>
</Ui>]] })
        W.withState(10, function()
            local function color(o) T.ok(o, "no widget"); local r, g, b = o:GetTextColor(); return { r, math.floor(g * 100 + 0.5) / 100, b } end
            local gold = { 1, 0.82, 0 }
            T.same(color(ZZBlue), { 0, 0, 1 }, "the font's own color")
            T.same(color(ZZFrame.Red), { 1, 0, 0 }, "the text's own color")
            T.same(color(ZZFrame.Named), gold, "a color by name")
            T.eq(ZZFrame:IsClampedToScreen(), true); T.eq(ZZFrame:GetLeft(), 0)
            ZZButton:SetText("x"); T.same(color(ZZButton:GetFontString()), gold, "the label of an XML button")
            local b = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate"); b:SetText("x")
            T.same(color(b:GetFontString()), gold, "the label of a standard button")
            T.eq((pcall(CreateFrame, "Button", nil, UIParent, client == "era" and "TradeSkillSkillButtonTemplate" or "AuctionCategoryButtonTemplate")), true, "a template of an addon that loads on demand")
            local f = CreateFrame("Frame"); f:SetSize(50, 50); f:SetPoint("BOTTOMLEFT", WorldFrame, "BOTTOMLEFT", 900, 700); f:SetClampedToScreen(true)
            local before = f:GetLeft(); UIParent:SetScale(0.5); local after = f:GetLeft(); UIParent:SetScale(1)
            T.eq(after, before, "the scale of UIParent does not shrink the screen")
        end, dir .. "/ZZ/ZZ.toc", nil, H.uiSourceDir(client))
    end) end
    if H.uiSourceDir(client) then test(client .. ": a text of an addon's XML takes the color of its font", function()
        W.withState(10, function()
            local r, g, b = L8XmlFrame.Title:GetTextColor()
            T.same({ r, math.floor(g * 255 + 0.5), b }, { 1, client == "era" and 209 or 210, 0 })
        end, "tests/fixtures/Level8/L8Xml/L8Xml_" .. (client == "era" and "Vanilla" or "Camelot") .. ".toc", nil, H.uiSourceDir(client))
    end) end
end
for _, entry in ipairs(W.BOTH) do
    local client = entry[1]
    if H.uiSourceDir(client) then test(client .. ": cast time and range of a spell", function() W.withRealData(function()
        for _, level in ipairs({ 9, 10 }) do
            local new = level == 10
            W.withState(level, function(ctx)
                -- Fireball, Charge, Hearthstone, Serpent Sting (no fixed cast time), Sinister Strike (combat range)
                for id, want in pairs({ [133] = { 1500, 0, 35 }, [100] = { 0, 8, 25 }, [8690] = { 10000, 0, 0 }, [1978] = { 0, 8, 35 }, [1752] = { 0, 0, 0 } }) do
                    if not new then want = { 0, 0, 0 } end
                    local info = C_Spell.GetSpellInfo(id)
                    T.same({ info.castTime, info.minRange, info.maxRange }, want, level .. " " .. id)
                    if client == "era" then T.same({ select(4, GetSpellInfo(id)) }, { want[1], want[2], want[3], id }, level .. " GetSpellInfo " .. id) end
                end
                T.eq(C_Spell.GetSpellInfo(999999999), nil)
                ctx.character({ spellbook = { tabs = { { name = "Fire", spells = { { id = 133, name = "Fireball" }, { id = 143, name = "Fireball", castTime = 3000, maxRange = 41 },
                    { id = 8690, name = "Hearthstone" } } } } }, actionbars = { [1] = { type = "spell", id = 133 }, [2] = { type = "spell", id = 8690 } } })
                local info = C_Spell.GetSpellInfo(143)
                T.same({ info.castTime, info.maxRange }, new and { 3000, 41 } or { 0, 0 }, "the spell of the test")
                local has = C_ActionBar and C_ActionBar.HasRangeRequirements or ActionHasRange
                T.eq(has(1), new); T.eq(has(2), false)
                T.eq(C_Spell.SpellHasRange(143), true)
                ctx.character({ target = { name = "Wolf", guid = "Creature-0-1", reaction = 2 } })
                CastSpellByID(133, "target")
                T.eq(UnitCastingInfo("player") ~= nil, new, "a cast with the published cast time")
            end, entry[2], nil, new and H.uiSourceDir(client) or nil)
        end
    end) end) end
end
for _, entry in ipairs(W.BOTH) do
    local code = H.uiSourceDir(entry[1])
    if code then test(entry[1] .. ": the power bar and threat of an absent unit are no defaults", function()
        for _, level in ipairs({ 9, 10 }) do
            W.withState(level, function(ctx, st)
                ctx.character({ target = { name = "Wolf", guid = "Creature-0-1", reaction = 2 } })
                local asked = {}
                st.onDefault = function(name) asked[#asked + 1] = name end
                st.onEmpty = st.onDefault
                for _, unit in ipairs({ "pet", "arenapet1", "boss1" }) do
                    if level == 10 then
                        T.eq(select("#", UnitPowerType(unit)), 0); T.eq(select("#", GetUnitPowerBarInfo(unit)), 0)
                        T.eq(select("#", UnitThreatSituation(unit)), 1); T.eq(UnitThreatSituation(unit), nil)
                    else
                        UnitPowerType(unit); GetUnitPowerBarInfo(unit); UnitThreatSituation(unit)
                    end
                end
                if level == 10 then T.same(asked, {}) else T.ok(#asked > 0, "level 9 keeps its report") end
                asked = {}
                UnitPowerType("vehicle"); UnitPowerType("Somebody")
                T.eq(#asked, 2, "a unit that is not modeled stays a default")
                if level == 10 then
                    ctx.character({ group = { type = "party", members = { { name = "Mate", class = "HUNTER" } } } })
                    asked = {}; UnitPowerType("party2"); UnitPowerType("party1target"); T.same(asked, {})
                    asked = {}; UnitPowerType("partypet1"); T.eq(#asked, 1, "the pet of a member is not modeled")
                    ctx.character({ group = { type = "raid", members = { { name = "Mate", class = "HUNTER", subgroup = 1 } } } })
                    asked = {}; UnitPowerType("party1"); T.eq(#asked, 1, "the subgroup of a raid is not modeled")
                end
                T.ok(UnitPowerType("target") ~= nil, "a unit that is there")
            end, entry[2], nil, level == 10 and code or nil)
        end
    end) end
end
-- 3,000 random layouts, the same answers on WoW Forever 1.60.1.71619 and Classic Era 1.15.9.71313 (docs/contracts.md, Random layouts).
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    if H.uiSourceDir(client) then test(client .. ": the layout rules that the random comparison found", function()
        W.withState(10, function()
            local box = CreateFrame("Frame", nil, UIParent); box:SetSize(400, 300); box:SetPoint("BOTTOMLEFT", 100, 100)
            local function place(w, h, ...)
                local f = CreateFrame("Frame", nil, box)
                if w > 0 then f:SetWidth(w) end
                if h > 0 then f:SetHeight(h) end
                for _, p in ipairs({ ... }) do f:SetPoint(p[1], p[2] or box, p[3], p[4], p[5]) end
                return f
            end
            local function at(f)
                if not f:GetLeft() then return ("none %g %g"):format(f:GetWidth(), f:GetHeight()) end
                return ("%g %g %g %g"):format(f:GetLeft() - 100, f:GetBottom() - 100, f:GetWidth(), f:GetHeight())
            end
            local lost = place(10, 0, { "CENTER", nil, "CENTER", 0, 0 })
            T.eq(at(lost), "none 10 0", "no height, so no place")
            T.eq(at(place(10, 10, { "TOP", lost, "TOP", 0, 0 })), "none 10 10", "its only point hangs on a frame without a place")
            T.eq(at(place(10, 10, { "TOP", lost, "TOP", 0, 0 }, { "LEFT", nil, "LEFT", 5, 0 })), "5 145 10 10", "that point does not count, and the other one does")
            T.eq(at(place(40, 40, { "BOTTOMLEFT", nil, "TOPRIGHT", -30, 0 }, { "TOPRIGHT", nil, "BOTTOMLEFT", 12, -7 })), "370 300 0 0", "crossed sides give 0, and the left and bottom side stay")
            T.eq(at(place(0, 100, { "CENTER", nil, "TOPRIGHT", -7, 0 }, { "LEFT", nil, "BOTTOMLEFT", -30, 0 })), "-30 -50 846 100", "a side and the middle give the width; LEFT comes before CENTER")
            T.eq(at(place(50, 10, { "LEFT", nil, "LEFT", 0, 0 }, { "CENTER", nil, "CENTER", 0, 0 })), "0 145 50 10", "a width that was set stays")
            T.eq(at(place(0, 10, { "RIGHT", nil, "RIGHT", 0, 0 }, { "TOP", nil, "TOP", 0, 0 })), "0 290 400 10", "the middle and the right side; TOP comes before RIGHT")
            T.eq(at(place(25, 10, { "TOPLEFT", nil, "LEFT", 0, 12 }, { "TOP", nil, "TOP", 5, -7 })), "0 152 25 10", "TOPLEFT comes before TOP, whatever was set last")
            -- Not part of the sample: what follows from the rules.
            local scroll = CreateFrame("ScrollFrame", nil, box); scroll:SetSize(100, 100); scroll:SetPoint("CENTER")
            local child = CreateFrame("Frame", nil, scroll); scroll:SetScrollChild(child)
            T.eq(child:GetLeft(), nil, "a scroll child without a size has no place")
            child:SetSize(10, 10); T.ok(child:GetLeft(), "and with a size it has one")
            local a, b = place(10, 10, { "LEFT", nil, "LEFT", 0, 0 }), CreateFrame("Frame", nil, box)
            a:SetPoint("RIGHT", b, "RIGHT"); b:SetAllPoints(a)
            T.eq(a:Intersects(b), b:Intersects(a), "a circle gives one answer from both sides")
            T.eq(b:GetLeft(), nil, "and no place")
            local picture = box:CreateTexture(); picture:SetPoint("CENTER"); picture:SetAtlas("common-icon-checkmark")
            T.ok(picture:GetLeft(), "a picture has a size of its own")
            picture:SetTexture(nil); T.eq(picture:GetLeft(), nil, "without the picture it has none")
            child:ClearAllPoints(); child:SetPoint("TOPLEFT", scroll, "TOPLEFT", 20, -10); child:SetHeight(0)
            T.eq(child:GetLeft(), nil, "a scroll child with a point does not fall back to the corner")
            local tip = CreateFrame("GameTooltip", nil, box, "GameTooltipTemplate"); tip:SetOwner(box, "ANCHOR_NONE"); tip:SetPoint("TOPLEFT", box, "TOPRIGHT"); tip:SetText("Hello"); tip:Show()
            T.eq(tip:GetLeft(), 500, "a tooltip gets its size from its lines")
            local edit = CreateFrame("EditBox", nil, box); edit:SetMultiLine(true); edit:SetPoint("TOPLEFT", 10, -10); edit:SetPoint("TOPRIGHT", -10, -10)
            T.eq(("%g %g"):format(edit:GetLeft(), edit:GetWidth()), "110 380", "an edit box gets its height from its text")
            local row
            for _ = 1, 620 do
                local f = CreateFrame("Frame", nil, box); f:SetHeight(1)
                f:SetPoint("TOPLEFT", row or box, row and "BOTTOMLEFT" or "TOPLEFT"); f:SetPoint("RIGHT", box); row = f
            end
            local long = CreateFrame("Frame", nil, box); long:SetPoint("TOPLEFT"); long:SetPoint("RIGHT"); long:SetPoint("BOTTOMRIGHT", row)
            T.ok(not long:GetLeft() or ("%g"):format(long:GetHeight()) == "620", "a long chain gives no wrong place")
        end, toc, nil, H.uiSourceDir(client))
    end) end
end
-- Random cases of CTSample version 3 on the same builds (#1108): 2,927 of 3,000 for the points, 1,099 for scroll frames and 1,379 for sliders and bars differed before.
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": points, scroll ranges and values answer as the random cases did in the game", function()
        for _, level in ipairs({ 9, 10 }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function()
                local new = level >= 10
                local f = CreateFrame("Frame", nil, UIParent); f:SetSize(10, 10)
                f:SetPoint("BOTTOM", UIParent, "RIGHT", 0, 15); f:SetPoint("LEFT", 1, 0); f:SetPoint("TOPRIGHT", 2, 0)
                local names = {}
                for i = 1, f:GetNumPoints() do names[i] = (f:GetPoint(i)) end
                T.eq(table.concat(names, " "), new and "TOPRIGHT LEFT BOTTOM" or "BOTTOM LEFT TOPRIGHT")
                T.eq((select(5, f:GetPointByName("BOTTOM"))), 15); T.eq(f:GetPoint(4), nil)
                -- The range covers the shown frames in the child, in the child's own units.
                local s = CreateFrame("ScrollFrame", nil, UIParent); s:SetSize(100, 50); s:SetPoint("CENTER")
                local child = CreateFrame("Frame", nil, s); child:SetSize(100, 50); child:SetScale(0.5); s:SetScrollChild(child)
                local inner = CreateFrame("Frame", nil, child); inner:SetSize(120, 300); inner:SetPoint("TOPLEFT", -30, 0)
                s:UpdateScrollChildRect()
                T.eq(math.floor(s:GetVerticalScrollRange() + 0.5), new and 250 or 0); T.eq(math.floor(s:GetHorizontalScrollRange() + 0.5), new and 30 or 0)
                local function run(kind, ...)
                    local w, log = CreateFrame(kind), {}
                    w:SetScript("OnValueChanged", function(_, v) log[#log + 1] = ("v%.1f"):format(v) end)
                    w:SetScript("OnMinMaxChanged", function(_, a, b) log[#log + 1] = ("m%d/%d"):format(a, b) end)
                    for _, op in ipairs({ ... }) do w[op[1]](w, op[2], op[3]); log[#log + 1] = ("=%.1f"):format(w:GetValue()) end
                    return table.concat(log, " ")
                end
                local range, value, by = "SetMinMaxValues", "SetValue", "SetValueStep"
                -- A bar without a value answers its minimum. The first value always tells.
                T.eq(run("StatusBar", { range, 5, 105 }, { value, 1 }, { value, 3 }), new and "m5/105 =5.0 v5.0 =5.0 =5.0" or "m5/105 v5.0 =5.0 =5.0 =5.0")
                -- A slider without a value stays at 0, and the first range tells also when it is 0 to 0.
                T.eq(run("Slider", { range, 0, 0 }, { range, 5, 15 }, { value, -20 }), new and "m0/0 =0.0 m5/15 =0.0 v5.0 =5.0" or "=0.0 m5/15 v5.0 =5.0 =5.0")
                -- The step counts from the minimum, without SetObeyStepOnDrag too. A new step moves the value at once. The maximum stays.
                T.eq(run("Slider", { by, 4 }, { range, 5, 15 }, { value, 9.9 }, { by, 2.5 }, { value, 50 }, { by, 4 }), new and "=0.0 m5/15 =0.0 v9.0 =9.0 v10.0 =10.0 v15.0 =15.0 =15.0"
                    or "=0.0 m5/15 v5.0 =5.0 v9.9 =9.9 =9.9 v15.0 =15.0 =15.0")
                T.eq(run("Slider", { by, 0.4 }, { range, 0, 0.9 }, { value, 5 }), new and "=0.0 m0/0 =0.0 v0.9 =0.9" or "=0.0 m0/0 =0.0 v0.9 =0.9")
                -- An addon that replaces SetValue is called for its own calls only.
                local own = CreateFrame("Slider"); own:SetMinMaxValues(0, 10); own:SetValue(5)
                local set, calls = own.SetValue, 0
                own.SetValue = function(w, v) calls = calls + 1; w:SetValueStep(2); return set(w, v) end
                own:SetValue(3); T.eq(calls, 1); T.eq(own:GetValue(), new and 4 or 3)
                local bar = CreateFrame("StatusBar"); bar:SetMinMaxValues(5, 105); T.eq(bar:GetInterpolatedValue(), bar:GetValue())
                -- The default step is 0.001 in single precision, so the same value can come back with other last digits, and that tells.
                T.eq(run("Slider", { range, 5, 6 }, { value, 50 }, { range, 0, 100 }), new and "m5/6 =0.0 v6.0 =6.0 m0/100 v6.0 =6.0" or "m5/6 v5.0 =5.0 v6.0 =6.0 m0/100 =6.0")
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
-- CTSample version 4 on the same builds (#1108): 596 of 3,000 scroll frames, 5 of 3,000 sliders and 213 (Era) and 181 (Forever) of 3,000 texts differed before.
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": deep scroll frames, small slider moves and texts answer as the second random cases did", function()
        for _, level in ipairs({ 9, 10 }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function()
                local new, era = level >= 10, client == "era"
                local function range(placed, hidden)
                    local s = CreateFrame("ScrollFrame", nil, UIParent); s:SetSize(100, 50)
                    if placed then s:SetPoint("CENTER") end
                    local child = CreateFrame("Frame", nil, s); child:SetSize(150, 80); s:SetScrollChild(child)
                    local inner = CreateFrame("Frame", nil, child); inner:SetSize(20, 20); inner:SetPoint("TOPLEFT"); inner:SetShown(not hidden)
                    local deep = CreateFrame("Frame", nil, inner); deep:SetSize(400, 350); deep:SetPoint("TOPLEFT")
                    s:UpdateScrollChildRect()
                    return ("%.0f %.0f"):format(s:GetHorizontalScrollRange(), s:GetVerticalScrollRange())
                end
                T.eq(range(true), new and "300 300" or "50 30", "a frame in a frame of the child counts")
                T.eq(range(true, true), "50 30", "not in a hidden one")
                T.eq(range(false), new and "0 0" or "50 30", "a scroll frame without a place has no range")
                if new then
                    local small = CreateFrame("Slider"); small:SetMinMaxValues(0, 1); small:SetValue(0); small:SetMinMaxValues(1e-7, 1e-7)
                    T.ok(small:GetValue() > 0, "a move that tells nothing still happens")
                    for _, shown in ipairs({ true, false }) do
                        local s = CreateFrame("ScrollFrame", nil, UIParent); s:SetPoint("CENTER"); s:SetSize(100, 50)
                        local child = CreateFrame("Frame", nil, s); child:SetSize(100, 50); s:SetScrollChild(child)
                        local t = child:CreateTexture(); t:SetSize(150, 20); t:SetPoint("TOPLEFT"); t:SetShown(shown); s:UpdateScrollChildRect()
                        T.eq(("%.0f"):format(s:GetHorizontalScrollRange()), shown and "50" or "0", "a shown picture counts")
                    end
                    T.ok(strcmputf8i("a\255", "a") ~= 0); local ok, why = pcall(strupper); T.ok(not ok and why:find("string expected, got no value", 1, true), why)
                    H.stub(_G, "DECIMAL_SEPERATOR", ","); T.eq(BreakUpLargeNumbers(12.5), "12,5"); DECIMAL_SEPERATOR = "."
                    if not era then T.eq(BreakUpLargeNumbers(999.96), "1,000"); T.eq(BreakUpLargeNumbers(3e21, true), "3000000000 trillion") end
                    local s = CreateFrame("ScrollFrame", nil, UIParent); s:SetPoint("CENTER"); s:SetSize(10, 10)
                    local a = CreateFrame("Frame", nil, s); a:SetSize(20, 20); local b = CreateFrame("Frame", nil, a); s:SetScrollChild(a); a:SetParent(b)
                    s:UpdateScrollChildRect(); T.ok(s:GetVerticalScrollRange() >= 0, "parents in a circle end")
                    -- 0.9 lands 0.00000006 away on the new step, 5 lands 0.0000005 away. Only the second one tells.
                    for _, case in ipairs({ { 0.9, 0 }, { 5, 1 } }) do
                        local s, calls = CreateFrame("Slider"), 0
                        if case[1] == 5 then s:SetMinMaxValues(5, 6) else s:SetMinMaxValues(0, 0.9) end
                        s:SetValue(case[1]); s:SetScript("OnValueChanged", function() calls = calls + 1 end)
                        s:SetMinMaxValues(-10, 90); if case[1] ~= 5 then calls = 0; s:SetMinMaxValues(0, 0.9); s:SetValue(5); calls = 0; s:SetMinMaxValues(0, 100) end
                        T.eq(calls, case[2], case[1])
                    end
                end
                T.eq(strupper("\195\169t\195\169"), new and "\195\137T\195\137" or "\195\169T\195\169"); T.eq(("\195\183"):upper(), "\195\183", "the division sign is no letter")
                -- The difference of the first two capital letters that differ, by code point.
                T.same({ strcmputf8i("a", "ABC abc"), strcmputf8i("", "\195\169"), strcmputf8i("ABC", "a,b"), strcmputf8i("abc", "ABC") }, new and { -66, -201, 22, 0 } or { -1, -1, 1, 0 })
                T.same({ bit.band(1.7, 1), bit.bor(1.7, 6), bit.bxor(1.7, 1), bit.arshift(-8, 1), bit.arshift(2 ^ 31, 31), bit.band(-1, -2) },
                    new and { 1, 7, 0, -4, -1, 4294967294 } or { 0, 6, 3, 4294967292, 4294967295, 4294967294 })
                T.same({ ("%x"):format(-1):sub(1, 9), ("%X"):format(-1234567):sub(-8), ("%x"):format(255) }, { new and "ffffffff" or "fffffffff", "FFED2979", "ff" })
                local big = BreakUpLargeNumbers
                T.same({ big(1 / 3), big(1.5, true), big(-0.5, true), big(-1, true), big(-0.5), big(1234), big(123456.789) },
                    new and { "0.3", "1", "0", "-1", era and "0.5" or "-0.5", era and "1234" or "1,234", era and "123456.8" or "123,456" }
                    or { "0.33", "1.5", era and "0.5" or "-0.5", era and "1" or "-1", era and "0.5" or "-0.5", era and "1234" or "1,234", era and "123456.789" or "123,456" })
                if new then T.same({ big(1e10, true), big(1e15, true), big(1e10) }, era and { "10000000000", "1000000000000000", "10000000000" } or { "10 billion", "1000 trillion", "10,000,000,000" }) end
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
test("a client that starts inside another one, or ends, leaves the text and bit functions of its own level", function()
    if not H.uiSourceDir("era") then return end
    local toc = W.BOTH[1][1] == "era" and W.BOTH[1][2] or W.BOTH[2][2]
    local function now() return ("%d %d %s %s"):format(bit.band(1.7, 1), bit.arshift(-8, 1) < 0 and 1 or 0, strupper and ("\195\169"):upper() == "\195\137" and "E" or "e", #("%x"):format(-1)) end
    local first, inner
    W.withState(9, function()
        first = now()
        W.withState(10, function() inner = now(); W.withState(9, function() T.eq(now(), first, "level 9 inside level 10") end, toc) end, toc, nil, H.uiSourceDir("era"))
        T.eq(now(), first, "level 9 after level 10")
    end, toc)
    T.eq(first, "0 0 e 16"); T.eq(inner, "1 1 E 8")
end)
-- The first play sessions on WoW Forever 1.60.1.71619 and Classic Era 1.15.9.71313 (#1108) answered these. Level 9 keeps what it answered.
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": the answers that the first comparison with the game corrected", function()
        for level, want in pairs({
            [9] = { place = true, slider = 5, free = 5, number = 0, text = "number", ticker = true, stop = "stop,end", late = "stop,end", name = 1, item = 1, again = "first,after,again" },
            [10] = { place = false, slider = 6, free = 6, number = 12, text = "string", ticker = false, stop = "stop", late = "stop,end",
                name = 2, item = 0, again = "first,again,after" },
        }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function(ctx)
                local got = {}
                local f = CreateFrame("Frame", nil, UIParent); f:SetPoint("CENTER"); got.place = f:GetLeft() ~= nil
                f:SetWidth(4); T.eq(f:GetLeft() ~= nil, level < 10, "one side is not enough (#1108)")
                local s = CreateFrame("Slider"); s:SetMinMaxValues(0, 10); s:SetValueStep(2); s:SetValue(5); got.free = s:GetValue()
                s:SetValue(0); s:SetObeyStepOnDrag(true); s:SetValue(5); got.slider = s:GetValue()
                local e = CreateFrame("EditBox"); e:SetFontObject(GameFontNormal); e:SetText("12abc"); got.number = e:GetNumber()
                e:SetText("abc"); T.eq(e:GetNumber(), 0)
                local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetText(12.5); got.text = type(t:GetText())
                local k = C_Timer.NewTicker(0.05, function() end, 2)
                local function stops(wait)
                    local g, log = CreateFrame("Frame"):CreateAnimationGroup(), {}
                    g:CreateAnimation("Alpha"):SetDuration(1)
                    g:SetScript("OnStop", function() log[#log + 1] = "stop" end); g:SetScript("OnFinished", function() log[#log + 1] = "end" end)
                    g:Play(); if wait then ctx.advance(wait) end; g:Stop()
                    return table.concat(log, ",")
                end
                got.stop, got.late = stops(), stops(0.1)
                got.name = select("#", UnitName("ctnobody"))
                local tip = CreateFrame("GameTooltip", "CTAnswersTip", UIParent, "GameTooltipTemplate"); tip:SetOwner(UIParent, "ANCHOR_NONE"); got.item = select("#", tip:GetItem())
                local log, item = {}, Item:CreateFromItemID(6948)
                item:ContinueOnItemLoad(function() log[#log + 1] = "first"; item:ContinueOnItemLoad(function() log[#log + 1] = "again" end); log[#log + 1] = "after" end)
                ctx.advance(0.5); got.ticker = k:IsCancelled(); got.again = table.concat(log, ",")
                T.same(got, want, "level " .. level)
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
test("a handler that always asks for its item again cannot hang the test", function()
    if not H.uiSourceDir("forever") then return end
    W.withState(10, function(ctx)
        local n, f = 0, CreateFrame("Frame"); f:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        f:SetScript("OnEvent", function(_, _, id) n = n + 1; C_Item.RequestLoadItemDataByID(id) end)
        C_Item.RequestLoadItemDataByID(6948); ctx.advance(0.1)
        T.ok(n > 1 and n < 50, n)
    end, W.BOTH[1][1] == "forever" and W.BOTH[1][2] or W.BOTH[2][2], nil, H.uiSourceDir("forever"))
end)
-- GetItemInfoInstant names the type of an item instead of a placeholder: test_the_simulator_still_gives_these_answers in tools/test_compare.py.
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": Blizzard's own layout runs in combat, and an addon's call is refused", function()
        if not H.uiSourceDir(client) then return end
        W.withState(10, function(ctx, st)
            st.testPrefix = "@tests/" -- this file and what started it are the test here, not an addon
            T.eq(MainActionBar:IsVisible(), true); MainActionBar.visibility = "Hidden"
            ctx.combat(true); ctx.advance(4)
            ctx.fire("PLAYER_REGEN_DISABLED") -- each action bar follows its visibility setting
            T.same(st.blockedActions or {}, {}, "Blizzard's own calls"); T.eq(MainActionBar:IsVisible(), false, "the bar follows its setting")
            local ok, why = pcall(function() MainActionBar:SetAttribute("ct", 1) end)
            T.ok(not ok and tostring(why):find("Interface action failed", 1, true), tostring(why))
            T.eq(#st.blockedActions, 1); T.eq(MainActionBar:GetAttribute("ct"), nil)
        end, toc, nil, H.uiSourceDir(client))
    end)
end
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": a wrapped text keeps its line count after SetWordWrap(false) (#1234)", function()
        for level = 9, 10 do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function(ctx)
                local t = CreateFrame("Frame", nil, UIParent):CreateFontString(nil, "OVERLAY", "GameFontNormal")
                t:SetPoint("TOPLEFT"); t:SetWidth(60); t:SetText("one two three four five six")
                local wrapped = t:GetNumLines(); T.ok(wrapped > 1, "it wraps")
                t:SetWordWrap(false)
                local want = level == 10 and wrapped or 1
                T.eq(t:GetNumLines(), want, "at once, level " .. level); T.eq(t:IsTruncated(), true)
                ctx.advance(0.1); T.eq(t:GetNumLines(), want, "after 0.1 s, level " .. level)
                t:SetText("one two three four five six seven"); T.eq(t:GetNumLines(), 1, "a new text counts again")
                t:SetWordWrap(true); T.ok(t:GetNumLines() > 1, "wrapped again")
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
-- Era's Item.lua asks DoesItemExistByID first, so ContinueOnItemLoad failed there for every item that only the recorded tables hold (#1108).
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    if H.uiSourceDir(client) then test(client .. ": an item of the recorded tables exists, and ContinueOnItemLoad calls back", function()
        W.withState(10, function(ctx)
            T.same({ C_Item.DoesItemExistByID(2589), C_Item.DoesItemExistByID(999999999) }, { true, false })
            local name; local item = Item:CreateFromItemID(2589)
            item:ContinueOnItemLoad(function() name = item:GetItemName() end); ctx.advance(0.5)
            T.eq(name, "Linen Cloth")
        end, toc, nil, H.uiSourceDir(client))
        W.withState(9, function() T.eq(C_Item.DoesItemExistByID(2589), false, "level 9 keeps its answer") end, toc, nil, H.uiSourceDir(client))
    end) end
end
-- What the browser preview of a level 10 or 11 test showed wrong, or in another way each run (#1294, #1313).
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    local source = H.uiSourceDir(client)
    if source then
        test(client .. ": a tab's label takes the small font of its template, and the tab fits it", function()
            W.withRealData() -- the sizes of the tab art
            W.withState(10, function()
                local panel = CreateFrame("Frame", nil, UIParent)
                local tab = CreateFrame("Button", "CTFontTab", panel, "PanelTabButtonTemplate")
                tab:SetText("Sample tab"); panel:Hide(); panel:Show()
                T.eq(tab.Text:GetFontObject(), GameFontNormalSmall); T.eq(select(2, tab.Text:GetFont()), 10)
                T.eq(tab:GetWidth(), tab.Text:GetStringWidth() + (client == "era" and 24 + 2 * 35 or 20)) -- Era adds both 35 wide ends
            end, toc, nil, source)
        end)
        test(client .. ": a released pool gives its frames back in a fixed order", function()
            W.withState(10, function()
                local pool, first = CreateFramePool("Frame", UIParent), {}
                for i = 1, 20 do first[i] = pool:Acquire() end
                pool:ReleaseAll()
                for i = 20, 1, -1 do T.ok(pool:Acquire() == first[i], "frame " .. i) end
                -- A pool with plain tables too, and a loop inside the loop that releases.
                local n, mixed = 0
                mixed = CreateObjectPool(function() n = n + 1; return n % 3 == 0 and {} or CreateFrame("Frame") end, function() end)
                for _ = 1, 30 do mixed:Acquire() end
                local seen = 0
                for object in mixed:EnumerateActive() do
                    seen = seen + 1; mixed:Release(object)
                    if seen == 5 then for inner in mixed:EnumerateActive() do T.ok(mixed:IsActive(inner)) end end
                end
                T.eq(seen, 30); T.eq(mixed:GetNumActive(), 0)
                for _ = 1, 30 do mixed:Acquire() end
                mixed:ReleaseAll(); T.eq(mixed:GetNumActive(), 0, "all released")
            end, toc, nil, source)
        end)
        test(client .. ": the login loads the stock group finder and leaves no message open", function()
            local loaded, text
            local r = W.Runner.run({ toc = toc, level = 10, steps = { { hook = "test" } } }, { uiSource = source, hooks = { test = function()
                loaded = C_AddOns.IsAddOnLoaded("Blizzard_GroupFinder_VanillaStyle")
                text = BasicMessageDialog:IsShown() and BasicMessageDialog.Text:GetText() or nil
            end } })
            T.ok(r.ok, r.steps[1].detail); T.eq(text, nil); T.eq(loaded, true)
        end)
    end
end
finish()
