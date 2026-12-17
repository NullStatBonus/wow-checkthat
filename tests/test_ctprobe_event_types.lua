local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")
local cancel, target = "CANCEL_PLAYER_COUNTDOWN", "PLAYER_SOFT_INTERACT_CHANGED"
local function session(client, missing)
    local _, fire = CP.probe(H, T, {client=client, widgets=true, noEvents=missing})
    local create = CreateFrame
    H.stub(_G, "CreateFrame", function(...)
        local frame = create(...)
        local register = frame.RegisterEvent
        frame.RegisterEvent = function(self, event)
            if event == "QUEST_WATCH_UPDATE" then return false end
            return register(self, event)
        end
        frame.IsEventRegistered = function(self, event) return self.events[event] == true end
        return frame
    end)
    local era = client == "era"
    H.stub(_G, "GetBuildInfo", function()
        return era and "1.15.9" or "1.60.1", era and "71313" or "71427", "", era and 11509 or 16001
    end)
    return fire, SlashCmdList.CTPROBE
end

for _, client in ipairs({"era", "forever"}) do
    test("event signatures keep only types on " .. client, function()
        local fire, command = session(client)
        local secret = setmetatable({}, {__tostring=function() error("private") end})
        H.stub(_G, "issecretvalue", function(v) return v == secret end)
        fire(cancel, nil, true)
        T.eq(CTProbeDB.eventTypes, nil)
        command("eventtypes on")
        command("eventtypes on")
        fire(cancel, nil, true)
        fire(cancel, nil, false)
        fire(cancel, "Player-Private", false, nil)
        fire(target, secret, "other")
        fire("CHAT_MSG_SAY", "private")
        local control = client == "era" and "PLAYER_MONEY" or "BANK_TABS_CHANGED"
        fire(control, secret)
        command("eventtypes on")
        fire(control)
        fire("ACCOUNT_MONEY")
        fire("PLAYERBANKBAGSLOTS_CHANGED", 1)
        command("eventtypes")
        command("eventtypes off")
        fire(cancel, nil, false)
        local era = client == "era"
        local data = CTProbeDB.eventTypes[era and "1.15.9.71313" or "1.60.1.71427"]
        local expected = {[cancel]={["2:nil,boolean"]=2, ["3:string,boolean,nil"]=1},
                          [target]={["2:secret,string"]=1}}
        if era then expected.ACCOUNT_MONEY = {["0:"]=1}
        else expected.PLAYERBANKBAGSLOTS_CHANGED = {["1:number"]=1} end
        T.same(data, expected)
        local current = CTProbeDB.eventTypeSessions[era and "1.15.9.71313" or "1.60.1.71427"]
        T.same(current.samples, expected)
        T.same(current.controls, era and {
            PLAYER_MONEY=2, QUEST_WATCH_UPDATE=0, PLAYER_PVP_KILLS_CHANGED=0, PLAYER_PVP_RANK_CHANGED=0,
        } or {BANK_TABS_CHANGED=2})
        T.eq(current.registered[cancel], true)
        T.eq(current.registered[era and "PLAYER_MONEY" or "BANK_TABS_CHANGED"], true)
        if era then T.eq(current.registered.QUEST_WATCH_UPDATE, false) end
        T.eq(current.dropped, 0)
        T.ok(CP.has("eventtypes: off"))
        T.ok(CP.has("related 2"))
        T.ok(not CP.has("Player-Private"))
    end)
end

test("unsupported events and oversized callbacks do not stop other samples", function()
    local fire, command = session("era", {[cancel]=true})
    command("eventtypes on")
    fire(cancel, nil, true)
    fire(target, 1, 2, 3, 4, 5, 6, 7, 8, 9)
    fire(target, nil, "private")
    command("eventtypes off")
    T.same(CTProbeDB.eventTypes["1.15.9.71313"], {[target]={["2:nil,string"]=1}})
    local current = CTProbeDB.eventTypeSessions["1.15.9.71313"]
    T.eq(current.registered[cancel], false)
    T.eq(current.registered[target], true)
    T.eq(current.dropped, 1)
    T.ok(CP.has("unavailable"))
    T.ok(CP.has("dropped 1"))
end)
test("signature limit still counts repeats and restart reuses the same frame", function()
    local fire, command = session("forever")
    command("eventtypes on")
    for n = 0, 16 do
        local args = {}
        for bit = 1, 5 do args[bit] = n % 2^bit >= 2^(bit-1) and true or "value" end
        fire(target, unpack(args))
    end
    command("eventtypes off")
    T.ok(CP.has("recorded 16, dropped 1"))
    command("eventtypes on")
    fire(target, "", "", "", "", "")
    command("eventtypes off")
    T.eq(CTProbeDB.eventTypes["1.60.1.71427"][target]["5:string,string,string,string,string"], 2)
    local current = CTProbeDB.eventTypeSessions["1.60.1.71427"]
    T.same(current.samples, {[target]={["5:string,string,string,string,string"]=1}})
    T.eq(current.dropped, 0)
end)

test("malformed prior samples remain intact and cannot break event dispatch", function()
    local fire, command = session("era")
    local previous = {[cancel]="bad", [target]={["2:nil,string"]="bad"}}
    CTProbeDB.eventTypes = {["1.15.9.71313"]=previous}
    command("eventtypes on")
    fire(cancel, nil, false)
    fire(target, nil, "private")
    command("eventtypes off")
    T.eq(previous[cancel], "bad")
    T.eq(previous[target]["2:nil,string"], "bad")
    T.ok(CP.has("dropped 2"))
    T.ok(CP.has("window recorded 2, dropped 0"))
end)

test("malformed sessions container is preserved and leaves the listener off", function()
    local fire, command = session("era")
    CTProbeDB.eventTypeSessions = "bad"
    command("eventtypes on")
    fire(target)
    T.eq(CTProbeDB.eventTypeSessions, "bad")
    T.eq(CTProbeDB.eventTypes["1.15.9.71313"], nil)
    T.ok(CP.has("invalid saved sessions"))
end)
finish()
