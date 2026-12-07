-- #424 H7: included by <SCRIPT FILE=...> in Mixed.xml.
CTProbeQuirks = CTProbeQuirks or {}
CTProbeQuirks.order = CTProbeQuirks.order or {}
CTProbeQuirks.order[#CTProbeQuirks.order + 1] = "xmlUpperCaseAttribute"
CTProbeQuirks["xmlUpperCaseAttribute"] = true
