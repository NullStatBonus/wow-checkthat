local _, ns = ...
local raise = error
function ns.read(key, err)
    if err then raise(err) end
    return Marker, nil, key, nil
end
function ns.write()
    Marker = "local"
    return Marker
end

local current, global = GetCurrentEnvironment, GetGlobalEnvironment
local inGlobal, swap = IsInGlobalEnvironment, SwapToGlobalEnvironment
function ns.switch(callback)
    local prior, wasGlobal = current(), inGlobal()
    if callback then callback() end
    local resumed = current()
    swap()
    local after, isGlobal = current(), inGlobal()
    return prior, wasGlobal, resumed, after, isGlobal, global(), Marker
end
