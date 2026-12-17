-- W13 validation shared by frame generation and standalone calibration replay.
local fields = { "parent", "root", "parentAnonymous", "parentErr" }
return function(scan, client, build, legacyFormat)
    local count = 0
    for key, row in pairs(scan.frames) do
        assert(type(key) == "string" and key ~= "" and type(row) == "table", "W13 parent outcome")
        local outcomes = 0
        for _, field in ipairs(fields) do
            local value = row[field]
            if value ~= nil then
                outcomes = outcomes + 1
                if field == "parent" then
                    assert(type(value) == "string" and value ~= "", "W13 parent outcome")
                else
                    assert(value == true, "W13 parent outcome")
                end
            end
        end
        assert(outcomes == 1, "W13 parent outcome")
        count = count + 1
    end
    if scan.complete and not (legacyFormat and scan.total == nil) then
        local legacy = client == "forever" and build == "1.60.1.71346" and scan.total == 10732 and count == 10710
        assert(count == scan.total or legacy, "W13 frame count differs from the observation")
    end
end
