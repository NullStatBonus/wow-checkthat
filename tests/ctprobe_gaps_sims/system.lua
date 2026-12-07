-- The sims of the system gaps (tools/ctprobe/CTProbe/GapsSystem.lua): the scene readers wait for something the player does.
return {
    -- C7: the first CHAT_MSG_ line ChatFrame1 shows. The sim adds a line with a coloured player link, a timestamp and a raid icon, then fires the event.
    C7 = function(st, fire, G)
        local cf = rawget(_G, "ChatFrame1")
        if type(cf) == "table" and type(cf.AddMessage) == "function" then
            cf:AddMessage("|cff888888 12:34:56|r |Hplayer:Foo-Bar:12:SAY|h[|cffc79c6eFoo|r]|h says: {rt1} hello world")
            fire("CHAT_MSG_SAY", "hello world", "Foo-Bar")
            st.advance(0.2)
        end
        if not G.has("C7", "SAY") then
            G.sceneRead("C7", "SAY", G.chatShape("|cff888888 12:34:56|r |Hplayer:Foo-Bar:12:SAY|h[|cffc79c6eFoo|r]|h says: {rt1} hello world"))
        end
    end,
    -- The companion readers wait (they write nothing) until the companion is enabled; the sim plants what each companion sets and reads again.
    H1 = function(st, fire, G)
        assert(G.readers.H1.fn() == G.WAIT, "H1 waits without the companion")
        _G.CTProbeGameTypes = { all = { loaded = true } }
        G.put("H1", G.readers.H1.fn())
    end,
    H2 = function(st, fire, G)
        assert(G.readers.H2.fn() == G.WAIT, "H2 waits without the companion")
        _G.CTProbeDirectives = { interface = 1 }
        G.put("H2", G.readers.H2.fn())
    end,
    H3 = function(st, fire, G)
        assert(G.readers.H3.fn() == G.WAIT, "H3 waits without the companions")
        _G.CTProbeDepA, _G.CTProbeDepB = { order = { "file" } }, { order = { "file" } }
        _G.CTProbeDepADB = { counter = 1 }
        assert(G.readers.H3.fn() == G.WAIT, "H3 waits until a reload has happened (counter 2)")
        _G.CTProbeDepADB.counter = 2
        G.put("H3", G.readers.H3.fn())
    end,
    H5 = function(st, fire, G)
        assert(G.readers.H5.fn() == G.WAIT, "H5 waits without the companion")
        _G.CTProbeLoD = { order = { "file" } }
        _G.CTProbeLoDDB = { loads = 1 }
        assert(G.readers.H5.fn() == G.WAIT)
        st.advance(1.5)
        assert(not G.has("H5"), "H5 is not written before a reload (loads is 1)")
        _G.CTProbeLoDDB.loads = 2
        assert(G.readers.H5.fn() == G.WAIT)
        st.advance(1.5)
        assert(G.has("H5"), "H5 is written once loads is 2 or more")
    end,
    H7 = function(st, fire, G)
        assert(G.readers.H7.fn() == G.WAIT, "H7 waits without the companion")
        _G.CTProbeQuirks = { missingFile = true }
        G.put("H7", G.readers.H7.fn())
    end,
    H10 = function(st, fire, G)
        _G.CTEarlyDB = nil
        assert(G.readers.H10.fn() == G.WAIT, "H10 waits without !CTEarly")
        _G.CTEarlyDB = { runs = { { fileScope = { errorHandler = "function" } } } }
        G.put("H10", G.readers.H10.fn())
    end,
    -- M10: the reader waits for a /ctp budget force run; the sim writes the log lines such a run writes, then reads again.
    M10 = function(st, fire, G)
        local log = CTProbeDB.log
        log[#log + 1] = "1.00 combat=false budget: start, cap 30000 ms per stage"
        log[#log + 1] = "1.00 combat=false budget: starting loop n=1024"
        log[#log + 1] = "1.10 combat=false budget: loop n=1024 ok=true 3 ms"
        log[#log + 1] = "1.20 combat=false budget: done. loop 300 iterations per ms, calls 40 per ms"
        G.put("M10", G.readers.M10.fn())
    end,
}
