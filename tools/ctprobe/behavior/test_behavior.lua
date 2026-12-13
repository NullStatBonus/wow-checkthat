-- ct behavior runs this file from the bundled CTProbe folder.
local ct = ...
local ns, emit = {}, print
assert(loadfile("../../../CheckThat/Model/Json.lua"))("CheckThat", ns)
ct.test("programmatic widget behavior", function()
    SlashCmdList.CTPROBE("behavior")
    emit(ns.Json.Encode(CTProbeDB.measure.behavior))
end)
