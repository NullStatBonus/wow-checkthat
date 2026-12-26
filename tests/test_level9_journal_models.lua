-- Models that gave another answer than the game (#1147). The answers come from CTProbe and from the lasting probe (tools/clients/journal.json).
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era: the watch list starts at the lower quest, and quest 0 is the first empty row", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ quests = { { header = true, title = "Northshire" }, { id = 7, title = "Kobold Camp Cleanup", watched = true }, { id = 33, title = "Wolves Across the Border", watched = true } } })
        assert(GetQuestIndexForWatch(1) == 3 and GetQuestIndexForWatch(2) == 2 and GetQuestIndexForWatch(3) == nil)
        assert(GetNumQuestLogEntries() == 3 and GetQuestLogIndexByID(0) == 4 and GetQuestLogIndexByID(33) == 3 and GetQuestLogIndexByID(1) == 0)
        return true
    end, W.ERA), "returned [true]")
end)

test("Era: a talent link counts the rank from -1, and a mob that is there gives a lead of 0", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ player = { class = "HUNTER" }, pet = { name = "Cat" }, talents = { tabs = { { name = "Beast Mastery", talents = { { id = 1382, name = "Improved Aspect of the Hawk", rank = 0 }, { id = 1381, name = "Endurance", rank = 2 } } } } } })
        assert(GetTalentLink(1, 1) == "|cff4e96f7|Htalent:1382:-1|h[Improved Aspect of the Hawk]|h|r")
        assert(GetTalentLink(1, 2):find("talent:1381:1|h", 1, true))
        assert(UnitThreatPercentageOfLead("player", "pet") == 0 and UnitThreatPercentageOfLead("player", "target") == nil and UnitThreatPercentageOfLead("target", "player") == 0)
        return true
    end, W.ERA), "returned [true]")
end)

test("both clients: the specialization is 1, with no points and with points in the second tab", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            assert(C_SpecializationInfo.GetSpecialization() == 1)
            ctx.character({ talents = { tabs = { { name = "A", talents = { { id = 1, name = "a", rank = 0 } } }, { name = "B", talents = { { id = 2, name = "b", rank = 1 } } } } } })
            assert(C_SpecializationInfo.GetSpecialization() == 1 and (not GetPrimaryTalentTree or GetPrimaryTalentTree() == 1))
            ctx.character({ talents = { selectedSpec = 2, primaryTree = 2, tabs = { { name = "A" }, { name = "B" } } } })
            assert(C_SpecializationInfo.GetSpecialization() == 2, "a test can still name another one")
            assert(C_SpecializationInfo.GetSpecialization(false, true) == 1, "the pet does not take the player's")
            return true
        end, client), "returned [true]")
    end
end)

test("Forever: hidden range values, restrictions and unit comparison", function()
    T.eq(W.ok(9, function(ctx)
        for _, unit in ipairs({ "player", "party1", "focus" }) do
            local near, checked = UnitInRange(unit)
            assert(issecretvalue(near) and issecretvalue(checked), unit)
        end
        assert(C_Secrets.HasSecretRestrictions() == true)
        assert(C_Secrets.CanCompareUnitTokens(1, 1) == true and C_Secrets.CanCompareUnitTokens(1, 2) == false and C_Secrets.CanCompareUnitTokens("player", 1) == true)
        assert(select("#", UnitIsUnit(1, 2)) == 0 and UnitIsUnit(1, 1) == false and UnitIsUnit("player", "player") == true)
        return true
    end, W.FOREVER), "returned [true]")
end)

test("Forever: the raid frames read the hidden range values and fade a member out of range", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ group = { members = { { name = "Ann", outOfRange = true }, { name = "Bob" } } } })
        local function outside(unit)
            local f = { displayedUnit = unit, unit = unit, optionTable = { fadeOutOfRange = true } }
            pcall(CompactUnitFrame_UpdateInRange, f) -- a frame without art: the icons that follow are not tested here
            return f.outOfRange
        end
        assert(outside("party1") == true and outside("party2") == false, tostring(outside("party1")))
        assert(issecretvalue(UnitInRange("party1")))
        return true
    end, W.FOREVER), "returned [true]")
end)

test("both clients: a restart closes the vendor for its functions too, and unlocks the mail draft", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            for _, how in ipairs({ "reload", "quit", "crash" }) do
                ctx.character({ merchant = { name = "Vendor", canRepair = true, items = { { id = 44, price = 1, name = "Water" } } }, mail = { open = true, sendShowing = true, openingAll = true } })
                assert(CanMerchantRepair() and GetMerchantNumItems() == 1, "open before " .. how)
                ctx[how]()
                local mail = ctx.character().mail
                assert(not CanMerchantRepair() and GetMerchantNumItems() == 0, "vendor after " .. how)
                assert(not mail.open and not mail.sendShowing and not mail.openingAll, "mail after " .. how)
            end
            return true
        end, client), "returned [true]")
    end
end)

test("Forever: tables and values of systems that nobody uses", function()
    T.eq(W.ok(9, function(ctx)
        local slot = C_SpecializationInfo.GetPvpTalentSlotInfo(1)
        assert(slot.enabled == false and slot.level == 0 and #slot.availableTalentIDs == 0 and C_SpecializationInfo.GetPvpTalentSlotInfo(133) == nil)
        local rating = C_PlayerInfo.GetPlayerMythicPlusRatingSummary("player")
        assert(rating.currentSeasonScore == 0 and #rating.runs == 0)
        assert(C_ArtifactUI.IsEquippedArtifactDisabled() == true and GetSpecializationRole(1) == "DAMAGER" and GetSpecializationRole(1, 1) == 0)
        return true
    end, W.FOREVER), "returned [true]")
end)

test("Forever: a spell link names the rank, and an item link the specialization of the class", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ player = { class = "SHAMAN", level = 2 }, spellbook = { tabs = { { name = "Fire", spells = { { id = 133, name = "Fireball", rank = "Rank 1" }, { id = 134, name = "Plain" } } } } }, bags = { [0] = { size = 2, slots = { { id = 6948, name = "Hearthstone" } } } } })
        assert(C_Spell.GetSpellLink(133) == "|cff71d5ff|Hspell:133:0|h[Fireball (Rank 1)]|h|r", C_Spell.GetSpellLink(133))
        assert(C_Spell.GetSpellLink(134) == "|cff71d5ff|Hspell:134:0|h[Plain]|h|r")
        assert(C_Container.GetContainerItemLink(0, 1):find("Hitem:6948::::::::2:1489:", 1, true), C_Container.GetContainerItemLink(0, 1))
        return true
    end, W.FOREVER), "returned [true]")
end)

test("both clients: a relog closes the vendor, the mail and the trainer, so the next one opens again", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local heard
            local function listen()
                heard = {}
                local f = CreateFrame("Frame")
                for _, e in ipairs({ "MERCHANT_SHOW", "MERCHANT_UPDATE", "MAIL_SHOW", "TRAINER_SHOW" }) do f:RegisterEvent(e) end
                f:SetScript("OnEvent", function(_, e) heard[e] = (heard[e] or 0) + 1 end)
            end
            local function open()
                ctx.character({ merchant = { name = "Vendor", items = { { id = 44, price = 1, name = "Water" } } }, mail = { open = true }, trainer = { open = true } })
                ctx.settle()
            end
            for round = 1, 2 do
                listen(); open()
                assert(heard.MERCHANT_SHOW == 1 and heard.MAIL_SHOW == 1 and heard.TRAINER_SHOW == 1, ("round %d: vendor %s, mail %s, trainer %s, update %s"):format(round, tostring(heard.MERCHANT_SHOW), tostring(heard.MAIL_SHOW), tostring(heard.TRAINER_SHOW), tostring(heard.MERCHANT_UPDATE)))
                ctx.quit()
            end
            return true
        end, client), "returned [true]")
    end
end)

test("both clients: a formatted time keeps the plural escape", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function()
            local f = CreateFromMixins(SecondsFormatterMixin)
            f:Init(0, SecondsFormatter.Abbreviation.None)
            local text = f:Format(0)
            assert(text == "0 |4Second:Seconds;", text)
            local a, b = UIParent:CreateFontString(nil, nil, "GameFontNormal"), UIParent:CreateFontString(nil, nil, "GameFontNormal")
            for raw, drawn in pairs({ [text] = "0 Seconds", ["1 |4Hour:Hours; 2 |4Minute:Minutes;"] = "1 Hour 2 Minutes" }) do
                a:SetText(raw); b:SetText(drawn)
                assert(a:GetText() == raw and a:GetStringWidth() == b:GetStringWidth(), "the drawn word sets the width")
            end
            return true
        end, client), "returned [true]")
    end
end)

W.finish()
