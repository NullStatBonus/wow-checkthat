-- Preserve direct invocation and test-name filters. The parallel runner schedules the parts separately.
local parts = dofile("tests/character/parts.lua")
local suite = parts.suite()
for _, path in ipairs(parts) do assert(loadfile(path))(suite) end
suite.W.finish()
