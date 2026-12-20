local _, ns = ...
ns.LibThatThatPins = {
    {major="LibThatThat-1.0", minor=16, sha256="d2a926ea3f70381be3ff81cdb26c7b1aa0cf041cf6837fa1ac4f80b3d162dd43", revision="617f688f80f56a14695883863dc699a361852948"},
    {major="CallbackHandler-1.0", minor=8, sha256="24f7342068e0d1b8d38ee1b8c7ceeea625bea079a01f0222e341660c7b104432", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceAddon-3.0", minor=13, sha256="2a05d7c7ce0a0923e049a50f6f127a3c5cfb63c0cdaee62dda7250fbaf9056d7", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceEvent-3.0", minor=4, sha256="3b67a95becba4a4e2ff9763aed2751a25ee03c5293d19f4e8394fbf111339806", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceDB-3.0", minor=40, sha256="eb264524d978a457b926a38337ff82df3c86e86dc15cfe72518b13198ee69a6b", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceConsole-3.0", minor=7, sha256="6ed8ee534b822a5b567e517ab5edd94028079f4d17047ea20fe4c362e4754217", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceGUI-3.0", minor=41, sha256="3e67dead580af45abbdfdef8dd7afa3f7dddb77a6d0beaef192410101785fd01", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceGUI-3.0-DropDown-ItemBase", minor=2000, sha256="5687b70a88e42854fa2422b4664625a7517331d288733f33d059527311fb30ae", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceConfigRegistry-3.0", minor=22, sha256="283d4d4e82fed2eff7a440daf0b70cabf77ce2307f642b3e28493eff33dd1578", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceConfigCmd-3.0", minor=14, sha256="2113762166c39bb2b3e0d6ad8cabf74b9af9b9347d1e708e61dfa1efe0aa752e", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceConfigDialog-3.0", minor=93, sha256="cd2d55ad034759e7ee8ae7d1d8777c2df5c9174d4b916d1d551494e47bc2d122", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceConfig-3.0", minor=3, sha256="d91b044415355377a9a9b4b9ed331afc1ce837298e7dc0d4cac4a87c2982014b", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
    {major="AceDBOptions-3.0", minor=17, sha256="77c3eb9956348bd5d6b44ab090f590d6e6f0a4854dba742c2046cfc9ffaefce6", revision="ac3d1225037e0dc74e025a72342c0f7824aae147"},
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
