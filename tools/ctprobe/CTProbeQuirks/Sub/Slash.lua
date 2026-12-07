-- #424 H7: listed in the TOC with a forward slash.
CTProbeQuirks = CTProbeQuirks or {}
CTProbeQuirks.order = CTProbeQuirks.order or {}
CTProbeQuirks.order[#CTProbeQuirks.order + 1] = "tocForwardSlash"
CTProbeQuirks["tocForwardSlash"] = true
