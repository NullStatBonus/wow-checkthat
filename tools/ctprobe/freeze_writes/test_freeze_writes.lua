local ct = ...
local ns, emit = {}, print
assert(loadfile("../../../CheckThat/Model/Json.lua"))("CheckThat", ns)
ct.test("frozen table writes", function()
    SlashCmdList.CTPROBE("tablecheck")
    emit(ns.Json.Encode(CTProbeDB.measure.freezeWrites))
end)
