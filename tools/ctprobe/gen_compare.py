#!/usr/bin/env python3
"""Write the comparison of the game with the simulator (#1108): plans/compare-forever.yaml and CTCompare/tests/test_compare.lua.

  python tools/ctprobe/gen_compare.py          # check that both files are up to date (runs the simulator)
  python tools/ctprobe/gen_compare.py --write

The simulator answers every check of tools/ctprobe/CTCompare/Checks.lua. Its answer becomes the plan's expectation, and the
offline test names each step (predicts), so ct drift compares each step. Write the files before anybody plays. After a run, never change an
expectation to what the game answered: fix the simulator, raise the addon's version, and write a new plan."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
ADDON = ROOT / "tools/ctprobe/CTCompare"
PLAN = ROOT / "plans/compare-forever.yaml"
TEST = ADDON / "tests/test_compare.lua"
AREAS = {"layout": "Places and sizes", "frame": "Frames", "button": "Buttons", "check": "Check buttons", "slider": "Sliders", "bar": "Status bars",
         "edit": "Edit boxes", "scroll": "Scroll frames", "text": "Texts", "texture": "Textures", "event": "Events", "timer": "Timers",
         "hook": "Hooks", "cvar": "Game settings", "lua": "Lua", "item": "Items", "spell": "Spells", "unit": "Units", "bag": "Bags", "map": "Maps",
         "tip": "Tooltips", "color": "Colors", "pool": "Frame pools", "callback": "Callbacks", "anim": "Animations", "addon": "Addons", "slash": "Commands"}
ASK = r"""local ct = ...
ct.test("answers", { level = 10 }, function(ctx)
    ctx.run("start", { plan = "Compare" })
    local out = {}
    for _, id in ipairs(ctx.ns.order) do
        ctx.entry("check", id)
        ctx.advance(5)
        local start = "[CTCompare] " .. id .. "="
        for _, line in ipairs(ctx.reports()) do
            if line:sub(1, #start) == start then out[#out + 1] = "ANSWER " .. id .. "\t" .. line:sub(#start + 1) end
        end
    end
    error("\n" .. table.concat(out, "\n") .. "\nEND", 0)
end)
"""

def checks():
    """[(id, title)] in the order of the file."""
    text = (ADDON / "Checks.lua").read_text(encoding="utf-8")
    found = [(a or "item." + b, title) for a, b, title in re.findall(r'^(?:(?:check|later)\("([a-z]+\.[a-z]+)"|describe\(\d+, "([a-z]+)"), "([^"]+)"', text, re.M)]
    if len({i for i, _ in found}) != len(found):
        raise ValueError("a check is there twice")
    areas = list(dict.fromkeys(i.split(".")[0] for i, _ in found))
    return sorted(found, key=lambda row: areas.index(row[0].split(".")[0]))  # one section for each area

def answers():
    with tempfile.TemporaryDirectory() as folder:
        (Path(folder) / "test_ask.lua").write_text(ASK, encoding="utf-8")
        run = subprocess.run([sys.executable, str(ROOT / "tools/ct.py"), "test", str(ADDON), "--client", "forever", "--tests", folder],
                             capture_output=True, text=True, encoding="utf-8")
    got = dict(line.strip()[7:].split("\t", 1) for line in run.stdout.splitlines() if line.strip().startswith("ANSWER ") and "\t" in line)
    missing = [i for i, _ in checks() if not got.get(i, "").startswith("(") or got[i] in ("(error)", "(no answer)", "()")]
    if missing:
        raise ValueError("the simulator gives no answer to %s\n%s" % (", ".join(missing), run.stdout[-1500:]))
    return got

def lua(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'

def test_text(got):
    out = ["-- Written by tools/ctprobe/gen_compare.py --write. Do not edit. The test names every plan step, so ct drift compares each step (#1108).", "local ct = ...", "local WANT = {"]
    out += ["    { %s, %s }," % (lua(i), lua(got[i])) for i, _ in checks()]
    out += ["}", "local ids = {}", "for i, row in ipairs(WANT) do ids[i] = row[1] end",
            '-- One login for all: the plan runs the checks one after the other in one login too.',
            'ct.test("the simulator gives the answers that the plan expects", { level = 10, clients = { "forever" }, predicts = ids }, function(ctx)',
            '    ctx.run("start", { plan = "Compare" })', "    for _, row in ipairs(WANT) do", "        local id, got = row[1], nil",
            '        ctx.entry("check", id)', "        ctx.advance(5)", '        local start = "[CTCompare] " .. id .. "="',
            "        for _, line in ipairs(ctx.reports()) do if line:sub(1, #start) == start then got = line:sub(#start + 1) end end",
            "        ctx.eq(got, row[2], id)", "    end", "end)"]
    return "\n".join(out) + "\n"

def plan_text(got):
    q = lambda s: json.dumps(s, ensure_ascii=False)
    out = ["# Written by tools/ctprobe/gen_compare.py --write. Do not edit.", "ct: 1", "kind: plan", "addon: CTCompare",
           "title: Compare the game with the simulator", "purpose: feature",
           "preamble: Turn off all other addons first. Stand still in a safe place, out of combat. Press Start. CheckThat does every step by itself.",
           "logs:", "  facts:", "    global: CheckThatDB", "    path: global.facts", "    format: strings", "    cap: 300",
           "requirements:", "  loaded:", "    text: CTCompare is loaded", "    probe: addon-loaded", "    name: CTCompare", "sections:"]
    area = None
    for i, title in checks():
        a = i.split(".")[0]
        if a != area:
            area = a
            out += ["- id: s-%s" % a, "  title: %s" % AREAS[a], "  requires: [loaded]", "  steps:"]
        out += ["  - id: %s" % i, "    title: %s" % q(title), "    action: { kind: manual, text: Wait until the step moves on by itself. }",
                "    expect: The game gives the same answer as the simulator.", "    verify: [assertions]", "    auto: true", "    clients: [forever]", "    timeout: 5",
                "    call: { addon: CTCompare, entry: check, args: [%s] }" % q(i), "    assertions:",
                "    - { kind: fact, source: facts, addon: CTCompare, key: %s, op: eq, value: %s, label: Same answer }" % (i, q(got[i]))]
    return "\n".join(out) + "\n"

def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--write", action="store_true")
    a = p.parse_args(argv)
    got = answers()
    stale = 0
    for path, text in ((PLAN, plan_text(got)), (TEST, test_text(got))):
        if a.write:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
        elif not path.exists() or path.read_text(encoding="utf-8") != text:
            print("out of date: %s" % path.relative_to(ROOT), file=sys.stderr)
            stale = 1
    print("%d checks" % len(got))
    return stale

if __name__ == "__main__":
    sys.exit(main())
