local ct = ...
local ns, emit = {}, print
assert(loadfile("../../../CheckThat/Model/Json.lua"))("CheckThat", ns)
ct.test("frozen table writes", function(ctx)
    -- TOC loading lets the offline runner guard direct writes to existing frozen fields.
    ctx.ns.tableCheck()
    emit(ns.Json.Encode(CTProbeDB.measure.freezeWrites))
end)
