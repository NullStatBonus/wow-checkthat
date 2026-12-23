-- What a click, a typed letter, a range and an anchor do, beyond the names existing. Both clients share the widget code.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function both(name, fn)
    for _, client in ipairs(W.BOTH) do
        test("widget behavior: " .. client[1] .. " " .. name, function() W.final(fn, client[2]) end)
    end
end

both("Click flips a CheckButton before its scripts and does nothing while disabled or already clicked", function(ctx)
    local seen = {}
    local box = CreateFrame("CheckButton", nil, UIParent)
    box:SetSize(20, 20); box:SetPoint("CENTER"); box:EnableMouse(true)
    box:SetScript("PreClick", function(self) seen[#seen + 1] = "pre:" .. tostring(self:GetChecked()) end)
    box:SetScript("OnClick", function(self) seen[#seen + 1] = "click:" .. tostring(self:GetChecked()); self:Click() end)
    box:Click()
    T.same(seen, { "pre:true", "click:true" })
    ctx.click(box)
    T.eq(seen[3], "pre:false")
    local ran = #seen
    box:Disable(); box:Click()
    T.eq(box:GetChecked(), true) -- measured: it flips and runs no script
    T.eq(#seen, ran)
    local count, button = 0, CreateFrame("Button", nil, UIParent)
    button:SetScript("OnClick", function() count = count + 1 end)
    button:Disable(); button:Click(); T.eq(count, 0)
    button:Enable(); button:Click(); T.eq(count, 1)
    button:SetScript("OnClick", function() count = count + 1; error("boom") end)
    pcall(button.Click, button); pcall(button.Click, button)
    T.eq(count, 3) -- an error in a handler does not leave the button stuck
end)

both("stock windows are closed after login and open with ShowUIPanel", function(ctx)
    for _, name in ipairs({ "MailFrame", "MerchantFrame", "TradeFrame", "TaxiFrame", "ItemTextFrame", "DressUpFrame", "HelpFrame", "ColorPickerFrame", "StackSplitFrame", "FriendsFrame" }) do
        T.eq(_G[name]:IsShown(), false, name)
    end
    T.eq(PlayerFrame:IsShown(), true)
    T.eq(MainMenuBar == nil or MainMenuBar:IsShown(), true)
    ShowUIPanel(DressUpFrame)
    T.eq(DressUpFrame:IsShown(), true)
end)

both("a Slider and a StatusBar keep the value inside their range", function()
    for _, kind in ipairs({ "Slider", "StatusBar" }) do
        local bar, seen = CreateFrame(kind, nil, UIParent), {}
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(40)
        bar:SetScript("OnValueChanged", function(_, value) seen[#seen + 1] = value end)
        bar:SetValue(250); T.eq(bar:GetValue(), 100)
        bar:SetValue(-5); T.eq(bar:GetValue(), 0)
        bar:SetValue(80); bar:SetMinMaxValues(0, 50); T.eq(bar:GetValue(), 50)
        T.same(seen, { 100, 0, 80, 50 })
    end
end)

both("an EditBox reports changes, stops at its letter limit and takes digits only when numeric", function(ctx)
    local box, seen = CreateFrame("EditBox", nil, UIParent), {}
    box:SetSize(100, 20); box:SetPoint("CENTER"); box:SetFontObject(ChatFontNormal); box:SetAutoFocus(false)
    box:SetScript("OnTextChanged", function(self, user) seen[#seen + 1] = self:GetText() .. ":" .. tostring(user) end)
    box:SetText("a"); box:Insert("b")
    T.same(seen, {}) -- the next frame reports it
    ctx.advance(0.1)
    T.same(seen, { "ab:true" }) -- measured: true after Insert
    box:SetText("ab"); ctx.advance(0.1); T.eq(#seen, 1)
    box:Hide(); box:SetText("x"); ctx.advance(0.1); T.eq(#seen, 1)
    box:Show()
    box:SetMaxLetters(3); box:SetText("h\195\169llo")
    T.eq(box:GetText(), "h\195\169l") -- letters, not bytes
    box:SetText(""); ctx.advance(0.1); seen = {}
    ctx.type(box, "wxyz")
    T.same(seen, { "w:true", "wx:true", "wxy:true" })
    box:SetNumeric(true); box:SetText("")
    ctx.type(box, "1a2")
    T.eq(box:GetText(), "12")
end)

both("anchors reject unknown points, themselves and cycles", function()
    local a, b, c = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
    T.raises(function() a:SetPoint("MIDDLE") end, "point")
    T.raises(function() a:SetPoint("CENTER", a) end, "itself")
    b:SetPoint("LEFT", a, "RIGHT"); c:SetPoint("LEFT", b, "RIGHT")
    T.raises(function() a:SetPoint("LEFT", c, "RIGHT") end, "dependent")
    c:ClearAllPoints(); a:SetPoint("left", c, "RIGHT")
    T.eq((a:GetPoint(1)), "LEFT")
end)

both("a new frame must be made movable before StartMoving, and an unknown frame type raises", function()
    local f = CreateFrame("Frame", nil, UIParent)
    T.raises(function() f:StartMoving() end, "not movable")
    f:SetMovable(true); f:StartMoving(); f:StopMovingOrSizing()
    T.raises(function() CreateFrame("Buton", nil, UIParent) end, "Buton")
    for _, kind in ipairs({ "frame", "Button", "CheckButton", "EditBox", "ScrollFrame", "Slider", "StatusBar", "Cooldown", "GameTooltip",
        "MessageFrame", "ScrollingMessageFrame", "SimpleHTML", "PlayerModel", "DressUpModel", "ModelScene", "ColorSelect", "Minimap" }) do
        T.ok(CreateFrame(kind, nil, UIParent), kind)
    end
end)

both("Button SetText makes the label, GetAttribute falls back by modifier and button, strlenutf8 counts characters", function()
    local b = CreateFrame("Button", nil, UIParent)
    T.eq(b:GetFontString(), nil)
    b:SetText("Go")
    T.eq(b:GetFontString():GetText(), "Go")
    b:SetAttribute("*type*", "any"); T.eq(b:GetAttribute("shift-", "type", "1"), "any")
    b:SetAttribute("type1", "spell"); T.eq(b:GetAttribute("", "type", "1"), "spell")
    b:SetAttribute("shift-type1", "macro"); T.eq(b:GetAttribute("shift-", "type", "1"), "macro")
    T.eq(b:GetAttribute("", "unit", "2"), nil)
    T.eq(strlenutf8("h\195\169"), 2)
end)

both("a button dresses its label, a list button has its toggle, and the expansion checks follow the client", function()
    local b = CreateFrame("Button", nil, UIParent)
    b:SetFontString(b:CreateFontString())
    b:SetNormalFontObject("GameFontNormalSmall")
    b:SetText("Go")
    T.eq(b:GetFontString():GetText(), "Go")
    local row = CreateFrame("Button", "CTTestTreeRow", UIParent, "OptionsListButtonTemplate")
    T.eq(row.toggle, row.Toggle); T.eq(row.toggle:IsObjectType("Button"), true)
    local forever = WOW_PROJECT_CAMELOT ~= nil
    T.eq(ClassicExpansionAtMost(LE_EXPANSION_CATACLYSM), not forever)
    T.eq(ClassicExpansionAtLeast(LE_EXPANSION_MISTS_OF_PANDARIA), forever)
end)

both("a zoom change inside MINIMAP_UPDATE_ZOOM sends no nested event", function()
    local count, f = 0, CreateFrame("Frame")
    f:RegisterEvent("MINIMAP_UPDATE_ZOOM")
    f:SetScript("OnEvent", function()
        count = count + 1
        local zoom = Minimap:GetZoom()
        Minimap:SetZoom(zoom > 0 and zoom - 1 or zoom + 1); Minimap:SetZoom(zoom)
    end)
    Minimap:SetZoom(Minimap:GetZoom() == 2 and 3 or 2)
    T.eq(count, 1)
    f:UnregisterAllEvents()
end)

both("chat dock, group filter, cast bar icon and trivial range answer as stock UI leaves them", function()
    T.same({ GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES[1] == ChatFrame1, GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES[2] == ChatFrame2 }, { true, true })
    T.ok(ChatFrame1.ResizeButton)
    T.ok(PartyFrame.MemberFrame1)
    local header = CreateFrame("Frame", "CTTestHeader", UIParent, "SecureGroupHeaderTemplate")
    header:SetAttribute("template", "SecureUnitButtonTemplate")
    header:SetAttribute("groupFilter", 1) -- a number, as strsplit takes
    header:Show()
    if WOW_PROJECT_CAMELOT then T.eq(type(UnitQuestTrivialLevelRange("player")), "number")
    else T.eq((TargetFrameSpellBar.Icon:GetPoint(1)), "RIGHT") end
end)

test("widget behavior: forever aura buttons keep the regions an addon gives them", function()
    W.final(function()
        local container, seen = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate"), nil
        container:AddAuraGroup("CT", "HELPFUL", { maxFrameCount = 1, initializeFrame = function(button)
            if seen then return end
            local border = button:CreateTexture()
            button:AddDispelTypeTexture(border, {})
            button:SetDurationText(button:CreateFontString(), {})
            seen = { button:GetDispelTypeTextureCount(), button:GetDispelTypeTexture(1) == border, button:GetDurationText() ~= nil }
            button:RemoveDispelTypeTexture(border)
            seen[4] = button:GetDispelTypeTextureCount()
        end })
        T.same(seen, { 1, true, true, 0 })
    end, W.BOTH[2][2])
end)

test("widget behavior: forever a loop over a guessed iterator ends", function()
    W.final(function()
        local n = 0
        for _ in ZoneAbilityFrame.SpellButtonContainer:EnumerateActive() do
            n = n + 1
            if n > 3 then break end
        end
        T.eq(n, 0)
    end, W.BOTH[2][2])
end)

both("chat windows keep their lines and a font family answers each alphabet", function()
    for _, chat in ipairs({ ChatFrame1, ChatFrame3 }) do
        local before = chat:GetNumMessages()
        chat:AddMessage("one"); chat:AddMessage("two")
        T.eq(chat:GetNumMessages(), before + 2)
        T.eq((chat:GetMessageInfo(chat:GetNumMessages())), "two")
        T.ok(chat.historyBuffer)
    end
    local family = CreateFontFamily("CTTestFamily", { { alphabet = "roman", file = "Fonts\\FRIZQT__.TTF", height = 11, flags = "" } })
    local roman = family:GetFontObjectForAlphabet("roman")
    T.eq((select(2, roman:GetFont())), 11)
    T.eq(family:GetFontObjectForAlphabet("roman"), roman)
    T.ok(GameFontNormal:GetFontObjectForAlphabet("korean"):GetFont())
end)

test("a file with more constants than LuaJIT allows says that the game allows more", function()
    local dir = W.tmpTree({ ["Big/Big.toc"] = "## Interface: 11509\nBig.lua\n", ["Big/Big.lua"] = (function()
        local out = {}
        for i = 1, 66000 do out[i] = "a[" .. i .. "]='k" .. i .. "'" end
        return "local a={}\n" .. table.concat(out, "\n")
    end)() })
    local r = W.at(9, function() end, dir .. "/Big/Big.toc")
    os.execute("rm -rf " .. dir)
    T.ok(tostring(r.loadError or r.error or (r.steps[1] or {}).detail):find("limit of LuaJIT", 1, true), "names the limit")
end)

test("an empty XML script element cancels the handler of the template", function()
    local dir = W.tmpTree({ ["Quiet/Quiet.toc"] = "## Interface: 11509\nQuiet.xml\n", ["Quiet/Quiet.xml"] = [[
<Ui xmlns="http://www.blizzard.com/wow/ui/">
  <Frame name="QuietBase" virtual="true"><Scripts><OnShow>QUIET_RAN = (QUIET_RAN or 0) + 1</OnShow></Scripts></Frame>
  <Frame name="QuietLoud" inherits="QuietBase" hidden="true"/>
  <Frame name="QuietFrame" inherits="QuietBase" hidden="true"><Scripts><OnShow></OnShow></Scripts></Frame>
</Ui>]] })
    T.finally(function() os.execute("rm -rf " .. dir) end)
    local seen = {}
    local _, step = W.at(9, function()
        QuietLoud:Show(); seen[1] = QUIET_RAN
        QuietFrame:Show(); seen[2] = QUIET_RAN
        assert(seen[1] == 1 and seen[2] == 1, tostring(seen[1]) .. " " .. tostring(seen[2]))
    end, dir .. "/Quiet/Quiet.toc")
    T.ok(step.ok, step.detail)
end)

both("a method an addon adds to a widget type reaches stock frames and replaces a guessed one", function()
    local methods = getmetatable(CreateFrame("Frame")).__index
    local function mine() return "mine" end
    methods.WidgetProbeNew = mine
    T.eq(MinimapCluster.WidgetProbeNew, mine)
    T.eq(UIParent.WidgetProbeNew, mine)
    T.ok(MinimapCluster.WidgetProbeKey ~= mine) -- a capitalised key nobody knows: the fake client guesses
    getmetatable(MinimapCluster).__index.WidgetProbeKey = mine
    T.eq(MinimapCluster.WidgetProbeKey, mine)
    T.eq(CreateFrame("Frame"):WidgetProbeNew(), "mine")
end)

both("the target and focus frames hold their target-of-target frame", function()
    T.eq(TargetFrame.totFrame, TargetFrameToT)
    T.eq(FocusFrame.totFrame, FocusFrameToT)
end)

both("a full edit box takes no more text and keeps what follows the cursor", function()
    local box = CreateFrame("EditBox", nil, UIParent)
    box:SetFontObject(GameFontNormal); box:SetMaxLetters(3); box:SetText("abc")
    box:SetCursorPosition(0); box:Insert("x")
    T.eq(box:GetText(), "abc")
    box:HighlightText(0, 1); box:Insert("xyz")
    T.eq(box:GetText(), "xbc")
end)

both("a new anchor reports the new size in the next frame", function(ctx)
    local host = CreateFrame("Frame", nil, UIParent)
    host:SetPoint("CENTER"); host:SetSize(80, 40)
    local child, seen = CreateFrame("Frame", nil, host), {}
    child:SetPoint("CENTER"); child:SetSize(10, 10)
    T.eq(child:GetWidth(), 10)
    child:SetScript("OnSizeChanged", function(_, w, h) seen[#seen + 1] = { w, h } end)
    ctx.advance(0.1)
    child:ClearAllPoints(); child:SetAllPoints(host)
    ctx.advance(0.1)
    T.same(seen, { { 80, 40 } })
end)

test("widget behavior: forever stock window parts have the size and anchor of Blizzard's XML", function()
    W.final(function()
        local bar = PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.ManaBarArea.ManaBar
        local point, rel, relPoint, x, y = bar:GetPoint()
        T.same({ point, relPoint, x, y, bar:GetWidth(), bar:GetHeight() }, { "TOPLEFT", "TOPLEFT", 85, -61, 124, 10 })
        T.eq(rel, PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.ManaBarArea)
        T.eq(PlayerFrame:GetNumPoints(), 0) -- Edit Mode places it
        T.same(ExternalDefensivesFrame.auraFrames, {})
    end, W.FOREVER)
end)

both("a scroll child sits in its scroll frame, moves with the scroll and takes the mouse only where it shows", function(ctx)
    local scroll = CreateFrame("ScrollFrame", nil, UIParent)
    scroll:SetSize(200, 100); scroll:SetPoint("CENTER")
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(200, 400); scroll:SetScrollChild(body)
    T.eq(body:GetLeft(), scroll:GetLeft()); T.eq(body:GetTop(), scroll:GetTop())
    local function button(y)
        local b = CreateFrame("Button", nil, body)
        b:SetSize(100, 20); b:SetPoint("TOPLEFT", 0, y)
        return b
    end
    local first, last = button(0), button(-300)
    ctx.moveCursor(first); T.ok(first:IsMouseMotionFocus())
    ctx.moveCursor(last); T.ok(not last:IsMouseMotionFocus(), "below the visible part")
    scroll:SetVerticalScroll(300)
    T.eq(body:GetTop(), scroll:GetTop() + 300)
    ctx.moveCursor(last); T.ok(last:IsMouseMotionFocus())
    body:ClearAllPoints(); body:SetPoint("TOPLEFT", scroll, "TOPLEFT", 5, 0)
    T.eq(body:GetLeft(), scroll:GetLeft() + 5, "its own anchor stays")
end)

both("typing after SetText reports the waiting change first, then each letter once", function(ctx)
    local box, seen = CreateFrame("EditBox", nil, UIParent), {}
    box:SetSize(100, 20); box:SetPoint("CENTER"); box:SetFontObject("ChatFontNormal")
    ctx.advance(1)
    box:SetScript("OnTextChanged", function(self, user) seen[#seen + 1] = self:GetText() .. ":" .. tostring(user) end)
    box:SetText("a")
    ctx.type(box, "b")
    local n = #seen
    T.eq(seen[1], "a:false"); T.ok(seen[n]:find(":true$"), seen[n])
    ctx.advance(1)
    T.eq(#seen, n, "nothing more on the next frame")
end)

both("the micro menu has the methods of its layout templates", function()
    MicroMenu:Layout()
    for _, key in ipairs({ "ShouldUpdateLayout", "CacheLayoutSettings", "GetFixedSize", "MarkClean" }) do
        T.eq(type(MicroMenu[key]), "function", key)
        T.ok(not H.guessedKeys[MicroMenu[key]], key)
    end
end)

both("EnumerateFrames shows each widget type once and ends", function()
    local kinds, seen, n, f = {}, {}, 0, EnumerateFrames()
    while f and n < 200000 do
        T.ok(not seen[f], "each frame comes once")
        seen[f], n = true, n + 1
        kinds[f:GetObjectType()] = true
        f = EnumerateFrames(f)
    end
    T.eq(f, nil)
    for _, kind in ipairs({ "Frame", "Button", "CheckButton", "EditBox", "Slider", "StatusBar", "ScrollFrame", "GameTooltip" }) do T.ok(kinds[kind], kind) end
end)

both("a skin that strips every art key of every child comes to an end", function()
    local depth = 0
    local function strip(frame, level)
        depth = math.max(depth, level)
        assert(level < 20, "endless guessed art")
        for _, key in ipairs({ "NineSlice", "Bg", "Inset", "Border", "Background" }) do
            local art = frame[key]
            if type(art) == "table" then strip(art, level + 1) end
        end
    end
    strip(MinimapCluster, 0)
    T.ok(depth < 20)
end)

test("a cleanup that a shared client's hook registers runs in its copy, and a failing one is reported", function()
    local cleaned = false
    local r = W.at(9, function() T.finally(function() cleaned = true end) end)
    T.ok(r.ok and H.stubbed(), "the cleanup changed a local of the test, so the hook ran here and waits for the end of the test")
    H.unwind()
    T.ok(cleaned)
    W.at(9, function() T.finally(function() error("cleanup broke") end) end)
    T.ok(tostring(H.unwind()):find("cleanup broke", 1, true))
end)

W.finish()
