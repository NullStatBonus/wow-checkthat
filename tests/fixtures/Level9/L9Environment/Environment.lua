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
