-- Shared by tests/test_ctprobe.lua and tests/test_ctprobe_gaps.lua: load CTProbe (tools/ctprobe) in the fake client.
local P = {}
local loadfile, io, assert, ipairs = loadfile, io, assert, ipairs -- the fake client hides loadfile and io
P.DIR = "tools/ctprobe/CTProbe/"
function P.files() -- the Lua files the TOC loads, in order (CTProbeFont.xml is not Lua)
    local out = {}
    for line in io.lines(P.DIR .. "CTProbe_Vanilla.toc") do
        if line:find("%.lua$") and line ~= "AtlasNames.lua" then out[#out + 1] = P.DIR .. line end -- the 4000 atlas names: the tests give their own
    end
    return out
end
-- Loads the probe like the game: the TOC's files with one private table, then ADDON_LOADED. opts go to H.stubClient; opts.db is the
-- saved CTProbeDB of the session before (a reload), opts.ns the private table, opts.noEvents the events this client does not have.
function P.probe(H, T, opts)
    local restore = H.snapshot()
    T.finally(restore)
    opts.client = opts.client or "era"
    opts.clock = opts.clock or {}
    local st = H.stubClient(opts)
    local create = _G.CreateFrame -- the shared fake client keeps no record of registered events: the runner adds one the same way
    _G.CreateFrame = function(...)
        local f = create(...)
        f.events = {}
        rawset(f, "RegisterEvent", function(self, ev)
            if opts.noEvents and opts.noEvents[ev] then error("unknown event " .. ev) end -- a client without the event raises
            self.events[ev] = true
        end)
        local unregister = f.UnregisterEvent
        rawset(f, "UnregisterEvent", function(self, ev) self.events[ev] = nil; if unregister then return unregister(self, ev) end end)
        local unregisterAll = f.UnregisterAllEvents
        rawset(f, "UnregisterAllEvents", function(self) self.events = {}; if unregisterAll then return unregisterAll(self) end end)
        return f
    end
    _G.CTProbeDB = opts.db -- a reload: the saved variables of the session before
    local ns = opts.ns or {}
    for _, f in ipairs(P.files()) do assert(loadfile(f))("CTProbe", ns) end
    local function fire(e, ...) -- every frame registered for the event, in the order they were made
        for _, f in ipairs(st.frames) do
            if rawget(f, "events") and f.events[e] and rawget(f, "scripts") and f.scripts.OnEvent then f.scripts.OnEvent(f, e, ...) end
        end
    end
    fire("ADDON_LOADED", "CTProbe")
    return st, fire, ns
end
function P.has(pattern) for _, l in ipairs(CTProbeDB.log) do if l:find(pattern, 1, true) then return l end end end
return P
