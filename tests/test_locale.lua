local ns, test, T, finish, H = dofile("tests/harness.lua")()
H.plain(ns)
-- Every player-facing sentence is L["The whole English sentence"]: no concatenation, no variable keys.
local function files()
    local out = {}
    local p = io.popen("find CheckThat -name '*.lua' -not -path 'CheckThat/Libs/*' | sort")
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    return out
end
test("every L[...] key is a complete English literal", function()
    local count = 0
    for _, path in ipairs(files()) do
        local f = io.open(path); local src = f:read("*a"); f:close()
        local n = 0
        for line in (src .. "\n"):gmatch("(.-)\n") do
            n = n + 1
            if not line:match("^%s*%-%-") then
                local from = 1
                while true do
                    local a, b = line:find("L%[", from)
                    if not a then break end
                    if a == 1 or not line:sub(a - 1, a - 1):match("[%w_]") then
                        count = count + 1
                        T.ok(line:sub(b + 1, b + 1) == '"', ("%s:%d: L[] needs a string literal"):format(path, n))
                        local close = line:find('"%]', b + 2)
                        T.ok(close, ("%s:%d: L[] literal is not closed on its line"):format(path, n))
                    end
                    from = b + 1
                end
                T.ok(not line:find('L%["[^"]*"%s*%.%.'), ("%s:%d: L[] key is concatenated"):format(path, n))
                -- The wording checks read a key up to its first quote, so a key may not hold an escaped quote.
                T.ok(not line:find('L%["[^"]*\\"'), ("%s:%d: L[] key holds an escaped quote"):format(path, n))
            end
        end
    end
    T.ok(count > 40, "found the keys")
end)
test("chat text has no raw pipe except color codes", function()
    for _, path in ipairs(files()) do
        local f = io.open(path); local src = f:read("*a"); f:close()
        for key in src:gmatch('L%["([^"]*)"%]') do
            local stripped = key:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", "")
            T.ok(not stripped:find("|", 1, true), path .. ": raw | in " .. key)
        end
    end
end)
-- Wording rules from DESIGN.md: at most 20 words per sentence, no contractions, no Markdown.
local function allKeys()
    local out, seen = {}, {}
    for _, path in ipairs(files()) do
        local f = io.open(path); local src = f:read("*a"); f:close()
        for key in src:gmatch('L%["([^"]*)"%]') do
            if not seen[key] then seen[key] = true; out[#out + 1] = { key = key, path = path } end
        end
    end
    return out
end
local function plainText(key)
    return (key:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", "\n"):gsub("\\n", "\n"))
end
-- Longest sentence in words. Sentences end at . ! ? followed by a space or the end, or at a line break.
local function longestSentence(key)
    local worst = 0
    for line in (plainText(key) .. "\n"):gmatch("(.-)\n") do
        local words = 0
        for word in line:gmatch("%S+") do
            words = words + 1
            if word:match("[%.!%?][%)\"']*$") then worst = math.max(worst, words); words = 0 end
        end
        worst = math.max(worst, words)
    end
    return worst
end
-- Strings that break the 20-word rule today. This list may only shrink.
-- Two command lists in /ct help and the run summary line (4 long sentences in 3 strings).
local LONG_ALLOWED = {
    ["Diagnostics: /ct debug on, /ct debug off, /ct log, /ct log clear (confirmation required), /ct fact (report a test fact during a run), /ct census (record the names available in this game session), /ct sound <name> (play one result sound)."] = true,
    ["Runs: /ct import, /ct start <addon>, /ct end, /ct pass, /ct partial [note], /ct fail [note], /ct skip, /ct undo, /ct back, /ct next, /ct export, /ct macro, /ct macrorun <step id>, /ct reload. Categories: /ct categories, /ct tracker, /ct run <category or step id>, /ct rerun <category>, /ct rerun failed (retries the failed and unverified steps of all categories)."] = true,
    ["%s: %d pass, %d partial, %d fail, %d unverified, %d skipped, %d left, %d not for this client or character (revision %d, saved on reload)"] = true,
}
test("player text sentences have at most 20 words", function()
    local found = {}
    for _, e in ipairs(allKeys()) do
        local n = longestSentence(e.key)
        if n > 20 then
            found[e.key] = true
            T.ok(LONG_ALLOWED[e.key], ("%s: %d words in a sentence: %s"):format(e.path, n, e.key))
        end
    end
    for key in pairs(LONG_ALLOWED) do
        T.ok(found[key], "stale allow list entry (gone or now short enough), remove it: " .. key)
    end
end)
test("player text has no contractions", function()
    for _, e in ipairs(allKeys()) do
        local t = plainText(e.key):gsub("%%%a", "")
        local low = " " .. t:lower():gsub("\226\128\153", "'") .. " "
        local bad = low:find("n't[%s%p]") or low:find("%a'll[%s%p]") or low:find("%a're[%s%p]") or low:find("%a've[%s%p]")
            or low:find("%a'm[%s%p]") or low:find("%a'd[%s%p]")
        for _, w in ipairs({ "it", "that", "there", "here", "let", "what", "who", "he", "she", "how", "where", "when", "why" }) do
            bad = bad or low:find("[%s%p]" .. w .. "'s[%s%p]")
        end
        T.ok(not bad, e.path .. ": contraction in " .. e.key)
    end
end)
-- Not Markdown: the Setup fold marker pairs "- " with "+ " like a tree control. May only shrink.
local MARKDOWN_ALLOWED = { ["- Setup: %s"] = true }
test("player text has no Markdown", function()
    local found = {}
    for _, e in ipairs(allKeys()) do
        local t = plainText(e.key)
        local why = t:find("`", 1, true) and "backtick" or t:find("**", 1, true) and "bold" or t:find("^%s*%- ") and "bullet"
            or t:find("\n%s*%- ") and "bullet" or t:find("%[[^%]]*%]%([^)]*%)") and "link" or (t:find("^#+ ") or t:find("\n#+ ")) and "heading" or nil
        if why then found[e.key] = true end
        T.ok(not why or MARKDOWN_ALLOWED[e.key], ("%s: Markdown (%s) in %s"):format(e.path, why or "", e.key))
    end
    for key in pairs(MARKDOWN_ALLOWED) do
        T.ok(found[key], "stale allow list entry, remove it: " .. key)
    end
end)
test("enUS returns the key, never errors on a missing entry", function()
    T.eq(ns.L["Some sentence"], "Some sentence")
end)
finish()
