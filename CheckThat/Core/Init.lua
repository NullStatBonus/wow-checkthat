local addonName, ns = ...

ns.name = addonName

ns.version = "unknown" -- Core/Adapter.lua reads the real value

-- Another addon may upgrade the same LibStub table after our files load.
function ns.LTTProvider(minimum, ...)
    if type(LibStub) ~= "table" or type(LibStub.GetLibrary) ~= "function" then return end
    local lib, minor = LibStub:GetLibrary("LibThatThat-1.0", true)
    if type(lib) ~= "table" or type(minor) ~= "number" or minor < minimum then return end
    for i = 1, select("#", ...) do
        if type(lib[select(i, ...)]) ~= "function" then return end
    end
    return lib, minor
end
