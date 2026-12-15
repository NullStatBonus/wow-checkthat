local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

-- Fixed synthetic link used by CTProbe for every W18 capture.
local LINK = "|cffffffff|Hitem:6948::::::::1:::::::|h[Hearthstone]|h|r"

local function insertResult(...)
    local first = ...
    return { n = select("#", ...), v = { first } }
end

for _, client in ipairs(W.BOTH) do
    test("level 9 W18 " .. client[1] .. ": chat edit input and hyperlink insertion", function()
        W.final(function(_, st)
            ChatFrame_OpenChat("")
            local box = ChatFrame1EditBox
            local active = ChatEdit_GetActiveWindow()
            local actual = {
                getActive = { isThisBox = active == box, object = active:GetObjectType() },
                frameUtilActive = ChatFrameUtil.GetActiveWindow() == active,
                shown = box:IsShown(),
                hasFocus = box:HasFocus(),
                chatType = box:GetAttribute("chatType"),
                textBefore = #box:GetText(),
            }
            for _, method in ipairs({
                "Insert", "SetText", "GetText", "SetFocus", "HasFocus", "GetCursorPosition",
                "SetCursorPosition", "AddHistoryLine", "GetNumLetters", "HighlightText",
            }) do
                actual[method] = type(box[method]) == "function"
            end
            actual.insert = insertResult(ChatEdit_InsertLink(LINK))
            local after = box:GetText()
            actual.textAfter = #after
            actual.hasLink = after:find("item:6948", 1, true) ~= nil
            actual.hasHyperlinkMarkup = after:find("|H", 1, true) ~= nil
            actual.firstCharIsSlash = after:sub(1, 1) == "/"
            actual.sameAsLink = after == LINK

            sample(st, "W18", function(reading)
                T.same(actual, reading.open)
            end)
        end, client[2])
    end)
end

W.finish()
