-- #424 H7: a plain file the TOC lists after a missing one.
CTProbeQuirks = CTProbeQuirks or {}
CTProbeQuirks.order = CTProbeQuirks.order or {}
CTProbeQuirks.order[#CTProbeQuirks.order + 1] = "real"
CTProbeQuirks["real"] = true
