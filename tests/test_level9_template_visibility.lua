local _, test, T, finish, H = dofile("tests/harness.lua")()

local function setup()
    T.finally(H.snapshot())
    H.stubClient({client=assert(H.clientSurface("forever",".")), widgets=true, gameData=true, level8=true, level9=true})
end

local function template(name, hidden, load, children)
    local calls = {}
    H.xmlWidget({type="Frame", name=name, virtual=true, hidden=hidden, hiddenSet=hidden~=nil,
        scripts={
            {handler="OnLoad", compiled=function(f) calls[#calls+1]="load"; if load then load(f) end end},
            {handler="OnShow", compiled=function() calls[#calls+1]="show" end},
            {handler="OnHide", compiled=function() calls[#calls+1]="hide" end},
        }, children=children})
    return calls
end

test("visible template and XML child show once after loading", function()
    setup()
    local childCalls = template("CTInitialChild")
    local rootCalls = template("CTInitialRoot", nil, nil, {{type="Frame",parentKey="Child",inherits="CTInitialChild"}})
    local f = CreateFrame("Frame", nil, UIParent, "CTInitialRoot")
    T.same(rootCalls,{"load","show"})
    T.same(childCalls,{"load","show"})
    f:Show()
    T.same(rootCalls,{"load","show"})
    T.same(childCalls,{"load","show"})
    f:Hide(); f:Show()
    T.same(rootCalls,{"load","show","hide","show"})
    T.same(childCalls,{"load","show","hide","show"})
end)

test("hidden template and hidden parent defer initial visibility", function()
    setup()
    local calls = template("CTInitialHidden", true)
    local f = CreateFrame("Frame", nil, UIParent, "CTInitialHidden")
    T.same(calls,{"load"})
    f:Show()
    T.same(calls,{"load","show"})
    local parent = CreateFrame("Frame", nil, UIParent)
    parent:Hide()
    local c = template("CTInitialUnderHidden")
    CreateFrame("Frame", nil, parent, "CTInitialUnderHidden")
    T.same(c,{"load"})
    parent:Show()
    T.same(c,{"load","show"})
end)

test("a frame its OnLoad showed still gets the OnShow that ends the build", function()
    setup()
    local shown = template("CTInitialShownByLoad", true, function(f) f:Show() end)
    CreateFrame("Frame", nil, UIParent, "CTInitialShownByLoad")
    T.same(shown,{"load","show","show"}) -- measured for hide then show in OnLoad (gap W23)
    local hidden = template("CTInitialHiddenByLoad", nil, function(f) f:Hide() end)
    local f = CreateFrame("Frame", nil, UIParent, "CTInitialHiddenByLoad")
    T.same(hidden,{"load","hide"})
    f:Show()
    T.same(hidden,{"load","hide","show"})
    local call=0
    local ordinary = CreateFrame("Frame", nil, UIParent)
    ordinary:SetScript("OnShow",function() call=call+1 end)
    ordinary:Show()
    T.eq(call,0)
end)
finish()
