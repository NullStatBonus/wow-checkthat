-- !CTEarly, last file: runs after the embedded LibStub and AceAddon-3.0, so this frame is made after AceAddon's frame.
local _, ns = ...
ns.run.afterLibs = { aceAddon = (ns.ace()), aceFrame = rawget(_G, "AceAddon30Frame") ~= nil }
ns.watch("after")
