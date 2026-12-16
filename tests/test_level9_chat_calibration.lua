local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local gaps = assert(loadfile("tools/ctprobe/CTProbe/Gaps.lua"))
local system = assert(loadfile("tools/ctprobe/CTProbe/GapsSystem.lua"))

local function layout(shape)
    shape = shape:gsub("<link>%[([^%]]*)%]</link>", function(label)
        return label:find("<c>", 1, true) and "<link>[<c><r>]</link>" or "<link>[]</link>"
    end)
    return shape:match("^(.-</link>[^<]-: )")
end

for _, client in ipairs(W.BOTH) do
    test("level 9 C7 " .. client[1] .. ": chat scene records simulated lines", function()
        W.final(function(ctx, st)
            local ns = { pack = function(...) return { n = select("#", ...), ... } end }
            gaps("CTProbe", ns)
            system("CTProbe", ns)
            local probe = ns.gaps
            CTProbeDB = { gapsScenes = true }
            local scene = probe.readers.C7.spec
            scene.setup()
            local listener = CreateFrame("Frame")
            for _, event in ipairs(scene.events) do listener:RegisterEvent(event) end
            listener:SetScript("OnEvent", function(_, event) scene.read(event) end)

            local lineID = 700
            local function replay(kind, text, class, reference)
                lineID = lineID + 1
                ctx.character({ target = { name = "Testsender", guid = "Player-1-700", player = true, class = class } })
                -- Replay the observed player setting on each client.
                SetCVar("showTimestamps", reference.timestampCvar)
                probe.db().C7 = nil
                ctx.advance(0)
                if kind == "SYSTEM" and reference.shape == "a a 9 (9-9)" then
                    ctx.character({ player = { randomRoll = 42 } })
                    RandomRoll(1, 100)
                elseif kind == "SYSTEM" then
                    SendSystemMessage(text)
                else
                    ctx.state({ incomingChat = {
                        distribution = kind, text = text, lineID = lineID, name = "Testsender",
                        guid = "Player-1-700", channel = kind == "CHANNEL" and "Testrelay" or nil,
                    } })
                end
                local record = assert(probe.db().C7, kind .. " did not add a chat line")
                return assert(record.v[kind], kind .. " did not record a chat line")
            end

            if client[1] == "forever" then
                ctx.character({ channels = { { name = "Testrelay" } } })
                ChatFrame1:AddChannel("Testrelay")
            end
            local classes = { ffabd473 = "HUNTER", ffaad372 = "HUNTER", ff3fc7eb = "MAGE", ffff7c0a = "DRUID",
                fffff468 = "ROGUE", ffc69b6d = "WARRIOR", ffffffff = "PRIEST", ff0070dd = "SHAMAN" }
            local seen = {}
            sample(st, "C7", function(reading)
                for kind, reference in pairs(reading) do
                    seen[kind] = true
                    local text = "Synthetic"
                    if kind == "SYSTEM" then text = "This is sample text: Synthetic"
                    elseif reference.linkTypes[2] == "item" then
                        text = "Synthetic |cnIQ2:|Hitem:42|h[Sample Item]|h|r"
                    end
                    local class = reference.colors[1] and assert(classes[reference.colors[1]])
                    local actual = replay(kind, text, class, reference)
                    T.same(actual.colors, reference.colors)
                    T.eq(actual.colorCodes, reference.colorCodes)
                    T.same(actual.linkTypes, reference.linkTypes)
                    T.eq(actual.timestampCvar, reference.timestampCvar)
                    T.eq(actual.timestampFormat, reference.timestampFormat)
                    -- Compare the full prefix through the sender delimiter.
                    -- Message text and hyperlink labels vary with the input.
                    if kind == "SYSTEM" then
                        T.eq(actual.shape, reference.shape)
                    else
                        T.eq(layout(actual.shape), assert(layout(reference.shape)))
                    end
                end
            end)
            T.ok(seen.SAY, "missing SAY observation")
            if client[1] == "forever" then
                T.ok(seen.CHANNEL and seen.YELL and seen.SYSTEM, "missing Forever channel, yell or system observation")
            end
        end, client[2])
    end)
end

W.finish()
