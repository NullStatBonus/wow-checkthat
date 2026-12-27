-- The global names that compiled Lua sets, read from its bytecode: X = 1, function X() end, _G.X = 1 and _G["X"] = 1. The code never runs.
-- A name that the code builds from pieces does not show. Returns function(chunk, set) -> set. The fake client hides require: pass the host's.
local require = ... or require
local util, names, bit = require("jit.util"), require("jit.vmdef").bcnames, require("bit")
local band, rshift = bit.band, bit.rshift
local function op(ins)
    local at = band(ins, 255) * 6
    return (names:sub(at + 1, at + 6):gsub("%s", ""))
end
local function scan(chunk, set)
    set = set or {}
    local info = util.funcinfo(chunk)
    local holdsG = {} -- the registers that hold _G
    for pc = 1, info.bytecodes - 1 do
        local ins, mode = util.funcbc(chunk, pc)
        local what, a = op(ins), band(rshift(ins, 8), 255)
        if what == "GSET" then set[util.funck(chunk, -rshift(ins, 16) - 1)] = true
        elseif what == "TSETS" then
            if holdsG[rshift(ins, 24)] then set[util.funck(chunk, -band(rshift(ins, 16), 255) - 1)] = true end
        elseif band(mode, 7) == 1 then -- the instruction writes register A
            holdsG[a] = what == "GGET" and util.funck(chunk, -rshift(ins, 16) - 1) == "_G" or nil
        end
    end
    if info.children then
        for k = -1, -info.gcconsts, -1 do
            local child = util.funck(chunk, k)
            if type(child) == "proto" then scan(child, set) end
        end
    end
    return set
end
return scan
