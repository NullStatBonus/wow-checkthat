-- #424 H7: runs only when the game goes on after a TOC line whose file is not on disk.
CTProbeQuirks = CTProbeQuirks or {}
CTProbeQuirks.order = CTProbeQuirks.order or {}
CTProbeQuirks.order[#CTProbeQuirks.order + 1] = "afterMissing"
CTProbeQuirks["afterMissing"] = true
