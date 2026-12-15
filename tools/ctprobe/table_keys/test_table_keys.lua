-- ct behavior --table-keys runs this file from the bundled CTProbe folder.
local ct = ...
local ns, emit = {}, print
assert(loadfile("../../../CheckThat/Model/Json.lua"))("CheckThat", ns)
ct.test("table key access", function()
    SlashCmdList.CTPROBE("tablekeys")
    emit(ns.Json.Encode(CTProbeDB.measure.tableKeys))
end)
