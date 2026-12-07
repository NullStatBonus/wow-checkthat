-- #424 H7: sits in the addon root, not beside Sub\Rooted.xml, which names it with no folder.
CTProbeQuirks = CTProbeQuirks or {}
CTProbeQuirks.order = CTProbeQuirks.order or {}
CTProbeQuirks.order[#CTProbeQuirks.order + 1] = "xmlNamesFileInRoot"
CTProbeQuirks["xmlNamesFileInRoot"] = true
