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
  match     a test compares our answer with a reading of this build that holds more than an empty, zero or false value
  blizzard-open  Blizzard's own code answers, but something below it is not verified. For a window, a test opens Blizzard's window and
            no reading from the game backs it
  lua       Lua's own function
  absent    this client does not have it
  idle      only empty, zero or false readings of this build
  read      a reading of this build that no test compares with our answer
  old       only readings of an older build, or of an unknown one
  none      no reading of what it does. A frame can still name W13 as evidence: the probe saw that the frame exists

Columns. families is the larger of the call count and the hook count. A name that one family calls and one family hooks also has a row: the
data does not tell whether they are the same family. evidence names the CTProbe reading. rests names every answer of ours below
Blizzard's code: "Frame.Name" is a widget method and "?Name" a call that the tool cannot follow. Game strings that the code
reads have no entry: the client census supplies them.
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
STOCK_WINDOW = ("Stock host", "Stock tab", "Checked window")
NO_WINDOW = ("Off track", "Unavailable", "Restricted")
EMPTY = (None, False, 0, "", [], {})


def load(path):
    return json.loads((ROOT / path).read_text(encoding="utf-8"))


def used(usage):
    """{(kind, name): families} for each function, event and frame that enough addon families use."""
    out, hooks = {}, {}
    for name, row in usage["hooks"].items():
        hooks["cApi" if name.startswith("C_") else "tableMethods" if "." in name else "api", name] = row[0]
    for kind, group in (("api", "api"), ("cApi", "cApi"), ("widgetMethods", "widgetMethods"), ("tableMethods", "tableCalls"),
                        ("events", "events"), ("frames", "frames")):
        out.update({(kind, name): (row[0], hooks.pop((kind, name), 0)) for name, row in usage[group].items()})
    out.update({key: (0, count) for key, count in hooks.items()})
    return {key: max(counts) for key, counts in out.items() if sum(counts) >= FAMILIES}


def empty(value):
    """Whether an answer holds only nil, false, 0 and empty values. Its return count and markers do not count."""
    if isinstance(value, dict):
        return all(empty(v) for k, v in value.items() if k not in ("n", "isNil"))
    if isinstance(value, list):
        return all(map(empty, value))
    return value in ("nil", "false") or value in EMPTY


def widget_readings(client, gaps):
    """(build, method, before, answer, whether the calibration test compares it) for each widget call that the probe made (W23)."""
    skip = set(load("tests/fixtures/CTProbe/uncompared-getters.json")["uncompared"])
    for profile in gaps.get("W23", {}).values():
        for kind, row in profile.get("v", {}).get("types", {}).items():
            for name, value in (row.get("getters") or {}).items():
                if not (isinstance(value, dict) and "err" in value):
                    tested = skip.isdisjoint((f"*.{name}", f"{kind}.{name}", f"{client}:{kind}.{name}"))
                    yield profile["sourceBuild"], name, None, value, tested
            for name, reading in (row.get("setters") or {}).items():
                if not reading.get("err"):
                    yield profile["sourceBuild"], name, reading["before"], reading["after"], True


def readings(client):
    """What the game answered: {name: {build: {source: whether a reading holds more than an empty answer}}}. Only layouts that name the
    call count, so a reading in another layout is missing here. A probe entry that shows that a name exists, or that an
    event registered, is not an answer."""
    out = {}

    def add(name, build, source, full):
        found = out.setdefault(name, {}).setdefault(build, {})
        found[source] = found.get(source, False) or bool(full)

    for name, templates in load("tools/clients/measured-values.json")["clients"][client]["functions"].items():
        for row in templates.values():
            add(name, row["build"], "values", not empty(row["v"]))
    recording = load(f"tools/recordings/{client}.json")
    for call in recording["calls"].values():
        if not call.get("source"):  # a source names what someone wrote, not what the game returned
            add(call["api"], recording["build"], "recording", not empty(call.get("returns")))
    for name, row in load("tools/clients/measured-shapes.json")["clients"][client].items():
        if isinstance(row, dict):  # types only, and the file names no build
            add(name, "unknown", "shapes", not empty(row.get("types") or []))
    inventory = load(f"tests/fixtures/CTProbe/{client}-inventory.json")
    for group in ("match", "value", "type"):
        for name, value in inventory.get(group, {}).items():
            add(name, inventory["build"], "inventory", not empty(value))
    gaps = load("tools/clients/measured-gaps.json")["clients"][client]["gaps"]
    for gap in ("M15", "W19"):  # {"Name(arguments)": {n, v}}
        for profile in gaps.get(gap, {}).values():
            for call, row in profile.get("v", {}).items():
                if isinstance(row, dict) and "n" in row and "v" in row:
                    add(call.split("(")[0], profile["sourceBuild"], gap, not empty(row["v"]))
    for profile in gaps.get("P9", {}).values():  # how often each event fired
        for name, row in profile.get("v", {}).get("events", {}).items():
            if row["count"]:
                add(name, profile["sourceBuild"], "P9", True)
    for build, noted in journal(client).items():  # tools/journal.py
        for name, rows in noted["calls"].items():
            for row in rows:
                if not row.get("error"):
                    add(name, build, "journal", any(map(told, row["v"])))
        for name, rows in noted["events"].items():
            if rows:
                add(name, build, "journal", True)
    for build, name, before, value, _ in widget_readings(client, gaps):
        add("Frame." + name, build, "W23", not empty(value) or before not in (None, value))
    return out


def told(value):
    """Whether a value of the lasting probe says something. A type, a length or a hidden value alone does not."""
    return any(map(told, value.get("t", {}).values())) if isinstance(value, dict) else not empty(value)


def journal(client):
    """{build: what the lasting probe noted} (tools/journal.py)."""
    return load("tools/clients/journal.json")["clients"].get(client, {}) if (ROOT / "tools/clients/journal.json").exists() else {}


def seen_frames(client):
    """{frame name: builds} of the frames that the probe found in the game (W13, and the journal)."""
    out = {}
    for build, noted in journal(client).items():
        for name, rows in noted["frames"].items():
            if rows:
                out.setdefault(name, set()).add(build)
    for profile in load("tools/clients/measured-gaps.json")["clients"][client]["gaps"].get("W13", {}).values():
        for name in profile.get("v", {}).get("frames", {}):
            out.setdefault(name, set()).add(profile["sourceBuild"])
    return out


def compared(client, build):
    """Names whose answer a test compares with a full reading of this build. The inventory hides texts and tables behind their type, and a
    type alone gives no credit. The idle calls test (M15) gives none: it puts the game's numbers into the client and reads them back."""
    types = {"nil", "string", "secret", "table", "function", "thread", "userdata", "number", "missing", "error"}
    fixture = load(f"tests/fixtures/CTProbe/{client}-inventory.json")
    out = set()
    if fixture["build"] == build:  # tools/test_inventory_probe.py
        out = {name for name, values in fixture["match"].items()
               if isinstance(values, list) and any(v not in types and not empty(v) for v in values)}
    gaps = load("tools/clients/measured-gaps.json")["clients"][client]["gaps"]
    for read, name, before, value, tested in widget_readings(client, gaps):  # tests/test_level9_widget_contract_calibration.lua
        if tested and read == build and (not empty(value) if before is None else before != value):
            out.add("Frame." + name)
    # Our models, asked again without the stored readings (tools/compare_readings.py)
    out.update(load("tools/clients/compared-readings.json")["clients"][client]["match"].get(build, ()))
    return out


def judge(answer, found, checked, build):
    """The state of one answer of ours, from the readings of the game and whether a test compares it with a full one."""
    if answer in ("lua", "absent"):
        return answer
    if checked:
        return "match"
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
    """Frame name -> (window, status, whether it is the window itself). A control can have several windows: one that the client uses wins."""
    out = {}
    for line in (ROOT / "docs/stock-windows.html").read_text(encoding="utf-8").splitlines():
        if not line.startswith('{"addon":'):
            continue
        row = json.loads(line.rstrip(","))
        if row["client"] != client:
            continue
        rank = 0 if row["status"] in NO_WINDOW else 1
        for own, names in ((False, (*row["controls"], *row.get("control_aliases", {}))), (True, (row["name"], *row.get("aliases", [])))):
            for name in names:
                if name not in out or (rank, own) > out[name][:2]:
                    out[name] = (rank, own, row["name"], row["status"])
    return {name: (window, status, own) for name, (_, own, window, status) in out.items()}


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
    build = load(f"tools/clients/{client}.json")["build"]
    rules = [(place, re.compile(pattern)) for place, pattern in load("tools/clients/situations.json")["rules"]]
    found, checked, frames, reviewed, seen = readings(client), compared(client, build), windows(client), reviewed_reads(), seen_frames(client)
    names = used(load("tools/clients/usage.json")["usage"][client])

    def state(name, answer="ours"):
        return judge(answer, found.get(name, {}), name in checked, build)

    rows = []
    for (kind, name), families in sorted(names.items()):
        key = "Frame." + name if kind == "widgetMethods" else name
        rests, sources = "", found.get(key, {})
        evidence, builds = sorted({s for by in sources.values() for s in by}), sorted(sources)
        if kind == "frames":
            window, status, own = frames.get(name, (name, "", True))
            answer = "window" if status else "frame"
            current = "blizzard-open" if status in STOCK_WINDOW and own else "none"
            if status in NO_WINDOW and name not in seen:
                answer = current = "absent"
            evidence, builds = ["W13"] if name in seen else [], sorted(seen.get(name, ()))
            rests = "" if own else "in " + window
        elif kind == "events":
            answer, current = "event", state(name)
        elif (kind, name) not in who:
            raise ValueError(f"{client}: {name} has no row. Run python tools/evidence.py --write with both Blizzard sources.")
        else:
            answer, below = who[kind, name]
            current, rests = state(key, answer), " ".join(below)
            if answer == "blizzard":
                current = "blizzard" if all(state(r) == "match" for r in below) else "blizzard-open"
        rows.append((client, kind, name, str(families), answer, current, " ".join(evidence), " ".join(builds),
                     situation(rules, kind, name), how(kind, name, answer, reviewed), rests))
    return rows


def read_list():
    if not LIST.exists():
        return []
    lines = LIST.read_text(encoding="utf-8").splitlines()
    return [tuple("" if cell == "-" else cell for cell in line.split("\t")) for line in lines if not line.startswith("#")][1:]


def render(rows):
    builds = ", ".join(f"{c} {load(f'tools/clients/{c}.json')['build']}" for c in ("era", "forever"))
    return "\n".join([f"# Written by tools/evidence.py for {builds}. States and columns are explained there.",
                      "\t".join(COLUMNS), *("\t".join(cell or "-" for cell in row) for row in rows)]) + "\n"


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


def verify(_pins=None, *, write=False, source=True):
    """_pins: tools/ui_source.py gives every report its pins. This one takes the builds from tools/clients."""
    rows = collect(source)
    page = render(rows)
    if write:
        LIST.write_text(page, encoding="utf-8")
    elif not LIST.exists() or LIST.read_text(encoding="utf-8") != page:
        names = sorted({f"{r[0]} {r[2]}" for r in set(read_list()) ^ set(rows)})
        raise ValueError(f"tools/clients/evidence.tsv is out of date: {len(names)} rows ({', '.join(names[:8]) or 'only the header'}). "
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
