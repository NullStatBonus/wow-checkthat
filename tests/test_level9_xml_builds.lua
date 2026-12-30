-- What an XML file gives a frame, on both clients: an animation group's scripts and looping, a built-in type's own handlers under two templates,
-- and the order of children after a new parent. Found when Blizzard's login screen was built from its files (#1129).
local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({ "era", "forever" }) do
    local function with(name, fn)
        test(client .. ": " .. name, function()
            T.finally(H.snapshot())
            local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true, level8 = true, level9 = true })
            fn(function(text)
                local xml = H.xmlModule()
                for _, item in ipairs(xml.items(xml.parse("<Ui>" .. text .. "</Ui>"), nil, true)) do
                    H.compileXmlScripts(item.def, "CT.xml")
                    H.xmlWidget(item.def)
                end
            end, st.character)
        end)
    end

    with("an animation group keeps its scripts, its mixin and its looping", function(load)
        local log = {}
        _G.CTGroupMixin = { Done = function() log[#log + 1] = "method" end }
        _G.CTGroupDone = function() log[#log + 1] = "function" end
        load([[
            <Frame name="CTFade"><Animations>
                <AnimationGroup parentKey="ByMethod" mixin="CTGroupMixin">
                    <Alpha duration="0.2" fromAlpha="1" toAlpha="0"/><Scripts><OnFinished method="Done"/></Scripts>
                </AnimationGroup>
                <AnimationGroup parentKey="ByFunction">
                    <Alpha duration="0.2" fromAlpha="1" toAlpha="0"/><Scripts><OnFinished function="CTGroupDone"/></Scripts>
                </AnimationGroup>
                <AnimationGroup parentKey="Again" looping="REPEAT"><Alpha duration="0.2" fromAlpha="1" toAlpha="0"/></AnimationGroup>
            </Animations></Frame>]])
        T.eq(CTFade.ByMethod:GetObjectType(), "AnimationGroup")
        T.eq(CTFade.Again:GetLooping(), "REPEAT"); T.eq(CTFade.ByMethod:GetLooping(), "NONE")
        for _, key in ipairs({ "ByMethod", "ByFunction" }) do CTFade[key]:GetScript("OnFinished")(CTFade[key]) end
        T.same(log, { "method", "function" })
    end)

    with("a built-in type keeps its handlers when two templates bring their own", function()
        local log = {}
        local function say(text) return function() log[#log + 1] = text end end
        local frames = H.activeFrames
        frames.templates8.CTType = { name = "CTType", type = "Frame", intrinsic = true, virtual = true, scripts = {
            { handler = "OnLoad", compiled = say("type load"), intrinsicOrder = "precall" },
            { handler = "OnMouseUp", compiled = say("type up"), intrinsicOrder = "postcall" },
            { handler = "OnMouseDown", compiled = say("type down"), intrinsicOrder = "precall" } } }
        for _, name in ipairs({ "A", "B" }) do
            H.xmlWidget({ type = "Frame", name = "CTTemplate" .. name, virtual = true, scripts = {
                { handler = "OnLoad", compiled = say(name .. " load"), inherit = name == "B" and "append" or nil },
                { handler = "OnMouseUp", compiled = say(name .. " up"), inherit = name == "B" and "prepend" or nil },
                { handler = "OnMouseDown", compiled = say(name .. " down") } } })
        end
        local f = CreateFrame("CTType", nil, UIParent, "CTTemplateA, CTTemplateB")
        T.same(log, { "type load", "B load", "A load" })
        log = {}
        f:GetScript("OnMouseUp")(f); f:GetScript("OnMouseDown")(f)
        T.same(log, { "A up", "B up", "type up", "type down", "B down" })
        log = {}
        H.xmlWidget({ type = "Frame", name = "CTTemplateC", virtual = true, inherits = "CTTemplateA", scripts = {
            { handler = "OnMouseUp", compiled = say("C up"), inherit = "none" } } })
        f = CreateFrame("CTType", nil, UIParent, "CTTemplateC")
        log = {}
        f:GetScript("OnMouseUp")(f)
        T.same(log, { "C up", "type up" }, "inherit none replaces the template's handler")
        log = {}
        H.xmlWidget({ type = "Frame", name = "CTHolder", children = {
            { type = "Frame", parentKey = "Child", intrinsicType = "CTType", inherits = "CTTemplateA, CTTemplateB" } } })
        T.same(log, { "type load", "B load", "A load" }, "a child in an XML file")
        T.ok(CTHolder.Child, "the child")
    end)

    with("a frame that gets a new parent comes last there", function()
        local a, b = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
        local first, second, moved = CreateFrame("Frame", nil, a), CreateFrame("Frame", nil, a), CreateFrame("Frame", nil, b)
        T.eq(b:GetNumChildren(), 1)
        first:SetParent(b)
        T.same({ a:GetNumChildren(), b:GetNumChildren() }, { 1, 2 })
        T.ok(a:GetChildren() == second and b:GetChildren() == moved and select(2, b:GetChildren()) == first, "the order")
        first:SetParent(a)
        T.ok(select(2, a:GetChildren()) == first and b:GetNumChildren() == 1, "back again, last")
    end)

    if client == "era" then with("a spell texture can be asked by its slot in the book", function(_, actor)
        actor.set({ spellbook = { tabs = { { name = "Fire", spells = { { id = 133, name = "Fireball", icon = 135812 } } } } } })
        T.eq(GetSpellTexture(1, "spell"), 135812)
        T.eq(GetSpellTexture(133), 135812)
        T.eq(GetSpellTexture(99, "spell"), nil, "an empty slot")
        actor.set({ pet = { name = "Cat", spellbook = { { spellID = 987654321, name = "Bite", texture = 424242 } } } })
        T.eq(GetSpellTexture(1, "pet"), GetSpellBookItemTexture(1, "pet"))
    end) end
end

-- #1277: one client start loads the reader many times and reads the same files with each copy.
test("a second copy of the XML reader does not parse the same text again, and its tree is its own", function()
    local text = '<Ui><Frame name="CTParsedOnce" parentkey="A"><Size x="1"/></Frame></Ui>'
    local first = assert(loadfile("tests/fake_xml.lua"))()
    local tree = first.parse(text)
    if not package.loaded["checkthat.parsedXml"].buffer then return end -- a LuaJIT without string.buffer parses each time
    tree[1].children[1].attrs.name = "changed"
    tree[1].children[1].children[1] = nil
    local second = assert(loadfile("tests/fake_xml.lua"))("runtime")
    second.parseExact = function() error("parsed again") end
    local again = second.parse(text, true)
    T.eq(again[1].children[1].attrs.name, "CTParsedOnce")
    T.eq(again[1].children[1].attrs.parentKey, "A", "a caller that ignores case")
    T.eq(#again[1].children[1].children, 1)
    T.eq(rawget(second.parse(text)[1].children[1].attrs, "parentkey"), "A")
    T.eq(second.parse(text)[1].children[1].attrs.parentKey, nil, "a caller that reads the exact case")
end)

test("the XML reader reads elements that are nested deeper than string.buffer allows", function()
    local reader = assert(loadfile("tests/fake_xml.lua"))()
    for _ = 1, 2 do
        local el, depth = reader.parse(("<Frame>"):rep(80) .. ("</Frame>"):rep(80))[1], 0
        while el do el, depth = el.children[1], depth + 1 end
        T.eq(depth, 80)
    end
end)
finish()
