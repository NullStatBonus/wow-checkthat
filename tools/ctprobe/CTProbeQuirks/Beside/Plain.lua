-- #424 H7: included by Mixed.xml with a path from the addon root.
CTProbeQuirks = CTProbeQuirks or {}
CTProbeQuirks.order = CTProbeQuirks.order or {}
CTProbeQuirks.order[#CTProbeQuirks.order + 1] = "xmlRootPathInSubfolder"
CTProbeQuirks["xmlRootPathInSubfolder"] = true
