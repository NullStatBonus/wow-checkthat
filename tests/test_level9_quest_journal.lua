local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local J = W.J

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test("spell confirmation events expose full payload and expire only pending prompts " .. toc, function()
        T.eq(W.ok(9, function(ctx)
            local log = {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("SPELL_CONFIRMATION_PROMPT")
            frame:RegisterEvent("SPELL_CONFIRMATION_TIMEOUT")
            frame:SetScript("OnEvent", function(_, event, ...)
                log[#log + 1] = J(event, select("#", ...), ...)
            end)
            local kind = Enum.ConfirmationPromptUIType.StaticText
            ctx.character({player={spellConfirmations={
                {spellID=41, confirmType=kind, text="Enter?", duration=2, live=true,
                    currencyID=3, currencyCost=4, difficultyID=5, displayItemID=6, itemContext=7, treasureContextLevel=8},
                {spellID=42, confirmType=kind, text="Stay?", duration=2, live=true,
                    currencyID=0, currencyCost=0, difficultyID=0, displayItemID=0, itemContext=0, treasureContextLevel=0},
            }}})
            AcceptSpellConfirmationPrompt(42)
            ctx.advance(2)
            ctx.advance(2)
            return J(kind, #GetSpellConfirmationPromptsInfo(), table.concat(log, ";"))
        end, toc), "returned [0|0|SPELL_CONFIRMATION_PROMPT|10|41|0|Enter?|2|3|4|5|6|7|8;"
            .. "SPELL_CONFIRMATION_PROMPT|10|42|0|Stay?|2|0|0|0|0|0|0;SPELL_CONFIRMATION_TIMEOUT|2|41|0]")
    end)
end

test("spell confirmation replacement cancels a stale timeout for the same spell", function()
    T.eq(W.ok(9, function(ctx)
        local fired = 0
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("SPELL_CONFIRMATION_TIMEOUT")
        frame:SetScript("OnEvent", function() fired = fired + 1 end)
        local function offer(duration)
            ctx.character({player={spellConfirmations={{
                spellID=41, confirmType=Enum.ConfirmationPromptUIType.StaticText, text="Enter?",
                duration=duration, live=true, currencyID=0, currencyCost=0, difficultyID=0,
                displayItemID=0, itemContext=0, treasureContextLevel=0,
            }}}})
        end
        offer(2)
        ctx.advance(1)
        offer(4)
        ctx.advance(1)
        local before = J(fired, GetSpellConfirmationPromptsInfo()[1].duration)
        ctx.advance(3)
        return J(before, fired, #GetSpellConfirmationPromptsInfo())
    end, W.FOREVER), "returned [0|3|1|0]")
end)

test("Forever spell confirmation journal lookup uses the active prompt", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({player={spellConfirmations={
            {spellID=51, confirmType=Enum.ConfirmationPromptUIType.BonusRoll, text="Roll?", journalInstanceID=31, journalEncounterID=32},
        }}})
        local instanceID, encounterID = GetJournalInfoForSpellConfirmation(51)
        local unknown = GetJournalInfoForSpellConfirmation(52)
        DeclineSpellConfirmationPrompt(51)
        return J(instanceID, encounterID, unknown == nil, GetJournalInfoForSpellConfirmation(51) == nil)
    end, W.FOREVER), "returned [31|32|true|true]")
end)

test("Forever world map action spell exposes both identifiers and clears with the quest fixture", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({quests={mapActionSpell={spellID=51, spellVisualKitID=72}}})
        local spellID, kit = GetWorldMapActionButtonSpellInfo()
        ctx.character({quests={}})
        return J(spellID, kit, GetWorldMapActionButtonSpellInfo() == nil)
    end, W.FOREVER), "returned [51|72|true]")
end)

W.finish()
