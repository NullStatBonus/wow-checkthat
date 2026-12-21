local _, ns = ...
ns.LibThatThatPins = {
    {major="LibThatThat-1.0", minor=17, sha256="1577cefe53ea1a07acdc72530846dde81cce25e82397be6767f6e24465030d83", revision="58845a4b0d892063c194d34bf17003528eb77146"},
    {major="CallbackHandler-1.0", minor=8, sha256="24f7342068e0d1b8d38ee1b8c7ceeea625bea079a01f0222e341660c7b104432", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceAddon-3.0", minor=13, sha256="2a05d7c7ce0a0923e049a50f6f127a3c5cfb63c0cdaee62dda7250fbaf9056d7", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceEvent-3.0", minor=4, sha256="3b67a95becba4a4e2ff9763aed2751a25ee03c5293d19f4e8394fbf111339806", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceDB-3.0", minor=40, sha256="eb264524d978a457b926a38337ff82df3c86e86dc15cfe72518b13198ee69a6b", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceConsole-3.0", minor=7, sha256="6ed8ee534b822a5b567e517ab5edd94028079f4d17047ea20fe4c362e4754217", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceConfigRegistry-3.0", minor=22, sha256="283d4d4e82fed2eff7a440daf0b70cabf77ce2307f642b3e28493eff33dd1578", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="LibDeflate", minor=3, sha256="6f1f4faee29e140cfaba1e14c1937ca972d72c4878ee370a7f1f3a932fe01c0f"},
}
-- Look up the current provider at use time, including after a LibStub upgrade.
function ns.LTTProvider(minimum, ...)
    local stub = _G.LibStub
    if type(stub) ~= "table" then return nil, "missing" end
    local ok, lib, minor = pcall(stub.GetLibrary, stub, "LibThatThat-1.0", true)
    if not ok or type(lib) ~= "table" or type(minor) ~= "number" then return nil, "missing" end
    if minor < minimum then return nil, "older" end
    for i = 1, select("#", ...) do
        local method = select(i, ...)
        if type(lib[method]) ~= "function" then return nil, method end
    end
    return lib, minor
end
