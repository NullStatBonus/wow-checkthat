-- Fixture: makes a frame while it loads, so the whole file is skipped.
local f = CreateFrame("Frame")
function NegateIf() return "fixture-frame-file" end
