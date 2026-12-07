-- Dry-run sims of the scene readers of the ui area (tools/ctprobe/CTProbe/GapsUI.lua): each sets the fake state and fires what the
-- player would cause, so the scene writes its key. When the fake client cannot produce the trigger, the reading function is called.
local function show(name, st)
    local f = _G[name]
    if f and type(f.Show) == "function" then f:Show(); st.advance(1) end
end
return {
    W17 = function(st, fire, G)
        local f = G.hoverFrame
        assert(f, "the hover probe frame is made when the scenes turn on")
        local enter = f.GetScript and f:GetScript("OnEnter") or (f.scripts and f.scripts.OnEnter)
        assert(enter, "the probe frame has an OnEnter script")
        enter(f)
        assert(not f:IsShown(), "the probe frame hides after the reading")
    end,
    W18 = function(st, fire, G)
        local box = _G.ChatFrame1EditBox
        fire("PLAYER_ENTERING_WORLD", true, false)
        if type(_G.ChatEdit_ActivateChat) == "function" and box then _G.ChatEdit_ActivateChat(box) end
        st.advance(1)
        if not G.has("W18", "open") then
            if box and box.Show then box:Show() end
            st.advance(1)
        end
        if not G.has("W18", "open") then G.sceneRead("W18", "open", { fake = "the fake client has no chat edit box to open" }) end
    end,
    W22 = function(st, fire, G)
        fire("PLAYER_ENTERING_WORLD", true, false)
        show("WorldMapFrame", st)
        if not G.has("W22", "open") then
            local m = _G.WorldMapFrame
            if m then G.sceneRead("W22", "open", G.mapReading(m)) else G.sceneRead("W22", "open", { noFrame = true }) end
        end
    end,
    W6 = function(st, fire, G)
        fire("PLAYER_ENTERING_WORLD", true, false)
        for _, name in ipairs({ "ReputationFrame", "FriendsFrame", "SpellBookFrame" }) do
            show(name, st)
            if not G.has("W6", name) and _G[name] then G.sceneRead("W6", name, G.scrollReading(_G[name])) end
        end
        if not G.db().W6 then G.sceneRead("W6", "none", { noFrames = true }) end
    end,
}
