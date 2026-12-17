local ns = select(2, ...)

local function secret(value)
    if type(issecretvalue) ~= "function" then return false end
    local ok, result = pcall(issecretvalue, value)
    return not ok or result
end

local function nonnegativeInteger(value)
    return not secret(value) and type(value) == "number"
        and value >= 0 and value < math.huge and value % 1 == 0
end

local function signature(...)
    local count = select("#", ...)
    if count > 16 then return end
    local kinds = {}
    for index = 1, count do
        local value = select(index, ...)
        kinds[index] = secret(value) and "secret" or type(value)
    end
    return count .. ":" .. table.concat(kinds, ",")
end

local function resultSignature(ok, ...)
    if ok then return signature(...) end
end

local function capture(put, key, countFunction, rewardFunction, context)
    if type(countFunction) ~= "function" then return end
    local ok, count
    if context == "choice" then
        ok, count = pcall(countFunction)
    else
        ok, count = pcall(countFunction, context)
    end
    if not ok or not nonnegativeInteger(count) then return end
    local row = { count = count }
    if count > 0 and type(rewardFunction) == "function" then
        row.signature = resultSignature(pcall(rewardFunction, context, 1))
    end
    put(key, row)
end

-- The caller registers the natural events and enforces the consent window and caps.
function ns.contextEvidence(era, put, event, ...)
    if event == "QUEST_COMPLETE" then
        capture(put, "questChoice", GetNumQuestChoices, GetQuestItemInfo, "choice")
    elseif event == "ACHIEVEMENT_EARNED" then
        local id = ...
        if nonnegativeInteger(id) and id > 0 then
            capture(put, "achievementReward", GetAchievementNumRewards, GetAchievementReward, id)
        end
    elseif not era and (event == "TRADE_SHOW" or event == "PLAYER_TRADE_CURRENCY"
        or event == "TRADE_CURRENCY_CHANGED" or event == "TRADE_CLOSED") then
        put(event, { signature = signature(...) })
    end
end
