#!/usr/bin/env python3
"""The complete list of what backs the offline client's answers (#1131).

One row for each function, event and frame that 2 or more addon families use, for each client: who answers, the evidence from the game,
its build, and the situation that would give the evidence.

  python tools/evidence.py                 # check the list, print the counts
  python tools/evidence.py --write         # refresh tools/clients/evidence.tsv
  python tools/evidence.py --need vendor   # what one situation can still give

The check rebuilds the list. The columns that only Blizzard's code can tell (answer and rests) need both pinned sources
(tools/ui_source.py --prepare era|forever). Without them the check keeps those two columns from the file and rebuilds the rest.

States. Only the first two count as verified:
  blizzard  Blizzard's own code answers, and every answer of ours below it matches the game
  match     a test compares our answer with a reading of this build
  blizzard-open  Blizzard's own code answers, but it rests on answers of ours that nobody verified (column rests). For a window, a
            test opens Blizzard's window and no reading from the game backs it
  lua       Lua's own function
  absent    this client does not have it, and the game census shows that
  idle      only empty, zero or false readings of this build
  read      a reading of this build that no test compares with our answer
  old       only readings of an older build
  none      no game example
"""
import argparse
from collections import Counter
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

import coverage as cov
import ct

ROOT = Path(__file__).resolve().parents[1]
CLIENTS = ROOT / "tools/clients"
LIST = CLIENTS / "evidence.tsv"
FAMILIES = 2
COLUMNS = ("client", "kind", "name", "families", "answer", "state", "evidence", "builds", "situation", "read", "rests")
STATES = ("blizzard", "match", "blizzard-open", "lua", "absent", "idle", "read", "old", "none")
VERIFIED = ("blizzard", "match")
STOCK_WINDOW = ("Stock host", "Stock tab")
NO_WINDOW = ("Off track", "Unavailable", "Restricted")
EMPTY = (None, False, 0, "", [], {})


def load(path):
    return json.loads((ROOT / path).read_text(encoding="utf-8"))


def used(usage):
    """{(kind, name): families} for each function, event and frame that enough addon families use."""
    out = {}
    for kind, group in (("api", "api"), ("cApi", "cApi"), ("widgetMethods", "widgetMethods"), ("tableMethods", "tableCalls"),
                        ("events", "events"), ("frames", "frames")):
        out.update({(kind, name): row[0] for name, row in usage[group].items() if row[0] >= FAMILIES})
    for name, row in usage["hooks"].items():  # names that addons only hook
        kind = "cApi" if name.startswith("C_") else "tableMethods" if "." in name else "api"
        if row[0] >= FAMILIES and (kind, name) not in out:
            out[kind, name] = row[0]
    return out


def empty(value):
    if isinstance(value, dict):  # a measured value: {"1": first return, ...}, or a marker such as {"isNil": true}
        return all(empty(v) for k, v in value.items() if k != "isNil")
    return value in EMPTY


class Readings:
    """What the game answered: name -> {build: {source: whether a reading holds more than an empty answer}}."""

    def __init__(self):
        self.rows = {}

    def add(self, name, build, source, full):
        found = self.rows.setdefault(name, {}).setdefault(str(build), {})
        found[source] = found.get(source, False) or bool(full)


def readings(client):
    out = Readings()
    for name, templates in load("tools/clients/measured-values.json")["clients"][client]["functions"].items():
        for row in templates.values():
            out.add(name, row["build"], "values", not empty(row["v"]))
    recording = load(f"tools/recordings/{client}.json")
    for call in recording["calls"].values():
        if not call.get("source"):  # a source names what someone wrote, not what the game returned
            out.add(call["api"], recording["build"], "recording", not empty(call.get("returns")))
    for name, row in load("tools/clients/measured-shapes.json")["clients"][client].items():
        if isinstance(row, dict):  # types only, and the file names no build
            out.add(name, "unknown", "shapes", any(t not in ("nil", "false") for t in row.get("types") or []))
    known = re.compile(r"^((?:C_\w+\.)?[A-Za-z_]\w+)(?:\(.*\))?$")
    for gap, profiles in load("tools/clients/measured-gaps.json")["clients"][client]["gaps"].items():
        for profile in profiles.values():
            build = profile["sourceBuild"]

            def walk(value):
                for key, item in value.items() if isinstance(value, dict) else enumerate(value) if isinstance(value, list) else ():
                    name = known.match(key) if isinstance(key, str) else known.match(item) if isinstance(item, str) else None
                    if name:
                        out.add(name.group(1), build, gap, isinstance(key, str) and not empty(item))
                    walk(item)
            walk(profile.get("v"))
    return out.rows


def compared(client, build):
    """Names whose answer an existing test compares with the game on this build: {name: whether the reading holds more than empty}."""
    out = {}
    fixture = load(f"tests/fixtures/CTProbe/{client}-inventory.json")
    if fixture["build"] == build:
        for name, value in fixture["match"].items():
            out[name] = out.get(name, False) or not empty(value)
    # Widget getters and setters: tests/test_level9_widget_contract_calibration.lua. The idle calls test (M15) gives no credit here: it
    # puts most of the game's numbers into the client and reads the same numbers back.
    for profile in load("tools/clients/measured-gaps.json")["clients"][client]["gaps"].get("W23", {}).values():
        if profile["sourceBuild"] != build or "v" not in profile:
            continue
        for kind in profile["v"]["types"].values():
            for name, value in kind.get("getters", {}).items():
                if not (isinstance(value, dict) and "err" in value):
                    out["Frame." + name] = out.get("Frame." + name, False) or not empty(value)
            for name, row in kind.get("setters", {}).items():
                if not row.get("err"):
                    out["Frame." + name] = out.get("Frame." + name, False) or row["before"] != row["after"]
    return out


def judge(answer, found, checked, build):
    """The state of one answer of ours, from the readings of the game and from what a test compares."""
    if answer in ("lua", "absent"):
        return answer
    if checked is not None:
        return "match" if checked else "idle"
    if build in found:
        return "read" if any(found[build].values()) else "idle"
    return "old" if found else "none"


def answers(client, names):
    """Ask the fake client with Blizzard's code who answers each function: {(kind, name): (answer, what it rests on)}."""
    env = dict(os.environ)
    classes = cov.probe(client, sorted(names), env=env)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "names"
        path.write_text("".join(f"{kind}\t{name}\n" for kind, name in sorted(names)), encoding="utf-8")
        run = subprocess.run(["luajit", "tools/coverage_probe.lua", client, str(path), "--below"], cwd=ROOT, env=env, check=True,
                             stdout=subprocess.PIPE, text=True)
    below = {}
    for line in run.stdout.splitlines():
        mark, name, owner, rests = line.split("\t")
        below[name] = (owner, rests.split())
    out = {}
    for kind, name in names:
        cls, source = classes[kind, name]
        owner, rests = below.get(name, ("ours", [])) if kind != "widgetMethods" else ("ours", [])
        if cls == "missing":
            out[kind, name] = ("absent", [])
        elif owner == "lua":
            out[kind, name] = ("lua", [])
        elif owner == "blizzard":
            out[kind, name] = ("blizzard", rests)
        elif cls == "stub" or "(nothing)" in source:
            out[kind, name] = ("nothing", [])
        else:
            out[kind, name] = ({"measured": "data", "defaulted": "default"}.get(cls, "ours"), [])
    return out


def windows(client):
    """Frame name -> (window, status, whether it is the window itself) from the reviewed window inventory."""
    out = {}
    for line in (ROOT / "docs/stock-windows.html").read_text(encoding="utf-8").splitlines():
        if not line.startswith('{"addon":'):
            continue
        row = json.loads(line.rstrip(","))
        if row["client"] != client:
            continue
        for name in (*row["controls"], *row.get("control_aliases", {})):
            out.setdefault(name, (row["name"], row["status"], False))
        for name in (row["name"], *row.get("aliases", [])):
            out[name] = (row["name"], row["status"], True)
    return out


def situation(rules, kind, name):
    if kind in ("widgetMethods", "tableMethods"):
        return "probe"
    words = "".join(word.capitalize() for word in name.split("_")) if kind == "events" else name  # MAIL_SHOW reads as MailShow
    for place, pattern in rules:
        if pattern.search(name) or pattern.search(words):
            return place
    return "windows" if kind == "frames" else "probe"


def how(kind, name, answer, reviewed):
    """How the probe may get it: alone (reviewed, or on its own frames), review (looks like a read, nobody reviewed the call), or
    player (it acts, so the probe only watches a player do it)."""
    if kind in ("widgetMethods", "events", "frames"):
        return "alone" if kind == "widgetMethods" else "player"
    if name in reviewed or answer == "lua":
        return "alone"
    last = name.split(".")[-1]
    return "review" if re.match(r"(Get|Is|Has|Can|Num|Unit|Does|Are|Should|Was|Find|In[A-Z]|Player(Has|Is)|EJ_Get|BNGet)", last) else "player"


def reviewed_reads():
    text = (ROOT / "tools/ctprobe/CTProbe/ProbeLists.lua").read_text(encoding="utf-8")
    return {name for block in re.findall(r"local (?:SHAPE|VALUE)_NAMES = \[\[(.*?)\]\]", text, re.S) for name in block.split()}


def build_rows(client, who):
    surface = load(f"tools/clients/{client}.json")
    build = surface["build"]
    rules = [(place, re.compile(pattern)) for place, pattern in load("tools/clients/situations.json")["rules"]]
    found, checked, frames, reviewed = readings(client), compared(client, build), windows(client), reviewed_reads()
    names = used(load("tools/clients/usage.json")["usage"][client])

    def state(name):
        return judge("ours", found.get(name, {}), checked.get(name), build)

    rows = []
    for (kind, name), families in sorted(names.items()):
        key = "Frame." + name if kind == "widgetMethods" else name
        rests, note = [], ""
        if kind == "frames":
            window, status, own = frames.get(name, (name, "", True))
            answer = "absent" if status in NO_WINDOW else "window" if status else "frame"
            current = "absent" if answer == "absent" else "blizzard-open" if status in STOCK_WINDOW and own else "none"
            note = "" if own else "in " + window
        elif kind == "events":
            answer, current = "event", state(name)
        else:
            if (kind, name) not in who:
                raise ValueError(f"{client}: {name} has no row. Run python tools/evidence.py --write with both Blizzard sources.")
            answer, rests = who[kind, name]
            current = judge(answer, found.get(key, {}), checked.get(key), build)
            if answer == "blizzard":
                rests = [r for r in rests if state(r) != "match"]
                current = "blizzard-open" if rests else "blizzard"
        sources = found.get(key, {})
        rows.append((client, kind, name, str(families), answer, current,
                     " ".join(sorted({s for by in sources.values() for s in by})), " ".join(sorted(sources)),
                     situation(rules, kind, name), how(kind, name, answer, reviewed), note or " ".join(rests)))
    return rows


def read_list():
    if not LIST.exists():
        return []
    lines = LIST.read_text(encoding="utf-8").splitlines()
    return [tuple(line.split("\t")) for line in lines if line and not line.startswith("#")][1:]


def render(rows):
    builds = ", ".join(f"{c} {load(f'tools/clients/{c}.json')['build']}" for c in ("era", "forever"))
    return "\n".join([f"# Written by tools/evidence.py for {builds}. States and columns are explained there.",
                      "\t".join(COLUMNS), *("\t".join(row) for row in rows)]) + "\n"


def saved_answers(rows, client):
    return {(r[1], r[2]): (r[4], r[10].split()) for r in rows if r[0] == client and r[1] not in ("events", "frames")}


def collect(source):
    saved = [] if source else read_list()

    def one(client):
        if source:
            names = used(load("tools/clients/usage.json")["usage"][client])
            who = answers(client, [k for k in names if k[0] not in ("events", "frames")])
        else:
            who = saved_answers(saved, client)
        return build_rows(client, who)

    done = ct.by_client(("era", "forever"), one)
    return [row for client in ("era", "forever") for row in done[client]]


def summary(rows):
    out = []
    for client in ("era", "forever"):
        mine = [r for r in rows if r[0] == client]
        for label, kinds in (("functions", ("api", "cApi", "tableMethods", "widgetMethods")), ("events", ("events",)), ("frames", ("frames",))):
            group = [r for r in mine if r[1] in kinds]
            states = Counter(r[5] for r in group)
            known = len(group) - states["absent"]
            good = sum(states[s] for s in VERIFIED)
            out.append(f"{client} {label}: {good} of {known} verified ({100 * good / known:.1f}%). "
                       + ", ".join(f"{s} {states[s]}" for s in STATES if states[s]))
    return "\n".join(out)


def verify(pins=None, *, write=False, source=True):
    rows = collect(source)
    page = render(rows)
    if write:
        LIST.write_text(page, encoding="utf-8")
    elif render(read_list()) != page:
        old, new = set(read_list()), set(rows)
        names = sorted({f"{r[0]} {r[2]}" for r in old ^ new})
        raise ValueError(f"tools/clients/evidence.tsv is out of date: {len(names)} rows ({', '.join(names[:8])}). "
                         "Check the change, then run python tools/evidence.py --write with both Blizzard sources.")
    print(summary(rows))
    return rows


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--write", action="store_true", help="refresh the list after you check the change")
    parser.add_argument("--need", metavar="SITUATION", help="list what this situation can still give")
    args = parser.parse_args(argv)
    cov.load_env()
    source = all(os.environ.get("CT_UI_SOURCE_" + c) for c in ("ERA", "FOREVER"))
    if args.write and not source:
        parser.error("--write needs both Blizzard sources: python tools/ui_source.py --prepare era, then forever")
    if source:
        import ui_source
        ui_source.verified_pins()
    try:
        if args.need:
            places = load("tools/clients/situations.json")["situations"]
            if args.need not in places:
                parser.error("situations: " + ", ".join(places))
            print(places[args.need])
            for row in read_list():
                if row[8] == args.need and row[5] not in (*VERIFIED, "absent", "lua"):
                    print("\t".join((row[0], row[2], row[5], row[9])))
            return 0
        verify(write=args.write, source=source)
    except ValueError as err:
        print("error:", err, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
