-- #424 H7: included by <sCrIpT file=...> in Mixed.xml.
CTProbeQuirks = CTProbeQuirks or {}
CTProbeQuirks.order = CTProbeQuirks.order or {}
CTProbeQuirks.order[#CTProbeQuirks.order + 1] = "xmlMixedCaseTag"
CTProbeQuirks["xmlMixedCaseTag"] = true
