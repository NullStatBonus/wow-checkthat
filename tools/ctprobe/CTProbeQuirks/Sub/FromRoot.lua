-- #424 H7: sits beside Sub\Rooted.xml, named with the path from the addon root.
CTProbeQuirks = CTProbeQuirks or {}
CTProbeQuirks.order = CTProbeQuirks.order or {}
CTProbeQuirks.order[#CTProbeQuirks.order + 1] = "xmlRootPathBesideXml"
CTProbeQuirks["xmlRootPathBesideXml"] = true
