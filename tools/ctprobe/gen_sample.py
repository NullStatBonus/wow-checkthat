#!/usr/bin/env python3
"""Random comparison of each area with the simulator (#1108): writes CTSample/Expected.lua and plans/sample.yaml.

  python tools/ctprobe/gen_sample.py                       # check that the files are up to date (runs the simulator)
  python tools/ctprobe/gen_sample.py --write [--seed N]    # a new seed for each new run in the game
  python tools/ctprobe/gen_sample.py --bound 3000 2        # what 2 differences in 3000 cases prove
  python tools/ctprobe/gen_sample.py --case era layout 17  # the simulator's answer to case 17

Commit the seed and the hashes before anybody plays. The bound holds for the list of cases of the area, the build and the screen of that run."""
import argparse
from math import comb
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
ADDON = ROOT / "tools/ctprobe/CTSample"
EXPECTED, PLAN = ADDON / "Expected.lua", ROOT / "plans/sample.yaml"
CLIENTS, CASES = ("era", "forever"), 3000
AREAS = {"layout": "Random places and sizes", "points": "Frames with many points", "scroll": "Scroll frames", "visible": "Order of showing and hiding",
         "values": "Sliders and status bars", "hooks": "Scripts and hooks", "strings": "Texts and numbers"}
SAME = "(%d compared 0 different 0 errors 0 unstable)" % CASES
ASK = r"""local ct = ...
ct.test("answers", { level = 10 }, function(ctx)
    local out, ns = {}, ctx.ns
    for i, case in ipairs(ns.cases("%s", %d, %d)) do if i >= %d then out[#out + 1] = %s end end
    error("\nHASHES " .. table.concat(out, " ") .. "\nEND", 0)
end)
"""

def ask(client, area, seed, first=1, last=CASES, what="ns.hash(assert(ns.answer(AREA, case)))"):
    with tempfile.TemporaryDirectory() as folder:
        (Path(folder) / "test_ask.lua").write_text(ASK % (area, seed, last, first, what.replace("AREA", '"%s"' % area)), encoding="utf-8")
        run = subprocess.run([sys.executable, str(ROOT / "tools/ct.py"), "test", str(ADDON), "--client", client, "--tests", folder],
                             capture_output=True, text=True, encoding="utf-8")
    found = re.search(r"HASHES (.*)", run.stdout)
    if not found:
        raise ValueError("%s: the simulator gives no answers\n%s" % (client, run.stdout[-1500:]))
    return found.group(1)

def upper_bound(n, k, confidence=0.95):
    """The largest share of differing cases that still gives k or fewer in n random cases with a chance of 1 - confidence (exact binomial)."""
    low, high = k / n, 1.0
    for _ in range(60):
        p = (low + high) / 2
        if sum(comb(n, i) * p ** i * (1 - p) ** (n - i) for i in range(k + 1)) > 1 - confidence:
            low = p
        else:
            high = p
    return high

def expected_text(seed, hashes):
    out = ["-- Written by tools/ctprobe/gen_sample.py --write. Do not edit. One hash for each answer of the simulator, written before anybody played (#1108).",
           "local _, ns = ...", "local era = (select(4, GetBuildInfo())) < 16000"]
    for client in CLIENTS:
        for area in AREAS:
            text = hashes[client, area]
            out += ['%s era then ns.expected.%s = { seed = %d, n = %d, hashes = table.concat({' % ("if" if client == "era" else "if not", area, seed, CASES)]
            out += ['    "%s",' % text[i:i + 150] for i in range(0, len(text), 150)] + ["}) } end"]
    return "\n".join(out) + "\n"

def plan_text(version):
    step = """  - id: %s
    title: "%s"
    action: { kind: manual, text: Wait until the step moves on by itself. }
    expect: %s
    verify: [assertions]
    auto: true
    timeout: %d
    call: { addon: CTSample, entry: %s }
    assertions:
    - { kind: fact, source: facts, addon: CTSample, key: %s, op: eq, value: "%s", label: Same answer }"""
    return "\n".join(["# Written by tools/ctprobe/gen_sample.py --write. Do not edit.", "ct: 1", "kind: plan", "addon: CTSample", "title: Compare random cases with the simulator",
        "purpose: feature", "preamble: Turn off all other addons first. Stand still in a safe place, out of combat. Press Start. CheckThat does every step by itself.",
        "handoff: Type |cff99ccff/reload|r so the game saves the results and frees the frames.", "logs:", "  facts:", "    global: CheckThatDB", "    path: global.facts", "    format: strings", "    cap: 300",
        "requirements:", "  loaded:", "    text: CTSample is loaded", "    probe: addon-loaded", "    name: CTSample",
        "sections:", "- id: s1", "  title: Random cases", "  requires: [loaded]", "  steps:",
        step % ("version", "The version of this addon", "The plan and the addon belong together.", 5, "version", "version", "(%s)" % version),
        *[step % (area, title, "The game gives the same answers as the simulator.", 30, "sample, args: [%s]" % area, area, SAME) for area, title in AREAS.items()],
        "- id: s2", "  title: Collect", "  requires: [loaded]", "  steps:",
        re.sub(r"op: eq, value: .*, label: Same answer", 'op: matches, value: "^%(%d+ jobs 0 errors%)$", label: Collected', step % ("collect", "The size of texts", "CTSample measured all texts.", 120, "collect", "collect", "x"))]) + "\n"

def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--seed", type=int)
    parser.add_argument("--bound", nargs=2, type=int, metavar=("CASES", "DIFFERENT"))
    parser.add_argument("--case", nargs=3, metavar=("CLIENT", "AREA", "NUMBER"))
    a = parser.parse_args()
    if a.bound:
        print("With 95%% confidence at most %.3f%% of the cases differ." % (100 * upper_bound(*a.bound)))
        return 0
    old = EXPECTED.read_text(encoding="utf-8") if EXPECTED.exists() else ""
    seed = int(re.search(r"seed = (\d+)", old).group(1)) if a.seed is None else a.seed
    if not 0 < seed < 2 ** 31:
        parser.error("the seed must be from 1 to 2147483647")
    if a.case:
        print(ask(a.case[0], a.case[1], seed, int(a.case[2]), int(a.case[2]), "assert(ns.answer(AREA, case))"))
        return 0
    version = re.search(r"^## Version: (\S+)", (ADDON / "CTSample_Vanilla.toc").read_text(encoding="utf-8"), re.M).group(1)
    hashes = {(client, area): ask(client, area, seed).replace(" ", "") for client in CLIENTS for area in AREAS}
    if a.write and a.seed is None and old and expected_text(seed, hashes) != old:
        parser.error("the simulator's answers changed: take a new --seed, because a repeat of the old cases proves nothing")
    stale = 0
    for path, text in ((EXPECTED, expected_text(seed, hashes)), (PLAN, plan_text(version))):
        if a.write:
            path.write_text(text, encoding="utf-8")
        elif not path.exists() or path.read_text(encoding="utf-8") != text:
            stale = 1
            print("%s is not up to date: run gen_sample.py --write" % path.relative_to(ROOT))
    for area in AREAS:
        era, forever = hashes["era", area], hashes["forever", area]
        print("%s: %d cases, seed %d, %d answers differ between the clients" % (area, CASES, seed, sum(era[i:i + 6] != forever[i:i + 6] for i in range(0, 6 * CASES, 6))))
    return stale

if __name__ == "__main__":
    sys.exit(main())
