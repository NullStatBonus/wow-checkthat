#!/usr/bin/env python3
"""Write tools/ctprobe/CTJournal/JournalList.lua: what the journal reads, watches and wants (#1133).

  python tools/ctprobe/gen_journal.py          # check that the file is up to date
  python tools/ctprobe/gen_journal.py --write

The work comes from the evidence list (tools/clients/evidence.tsv). tools/ctprobe/journal.json holds the decisions about single names. An
own read uses an argument list that the game answered before (tools/clients/measured-values.json) or one that a person reviewed (arguments
in journal.json). Everything else waits until the game's own windows make the call, and the journal repeats it with the same arguments."""
import argparse
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import evidence  # noqa: E402

RULES = ROOT / "tools/ctprobe/journal.json"
OUT = ROOT / "tools/ctprobe/CTJournal/JournalList.lua"
TEMPLATES = 2   # own reads for each function


def load(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def undecided(rules, rows):
    """Functions that look like a read and that journal.json does not name."""
    skipped = {n for names in rules["skip"].values() for n in names.split()}
    known = skipped | set(rules["reviewed"].split()) | set(rules["alsoRead"].split())
    return sorted({r[2] for r in rows if r[1] in ("api", "cApi") and r[9] == "review" and r[4] in OURS} - known)


OURS = ("ours", "data", "default", "nothing")


def lists(rules, rows, client):
    skipped = {n for names in rules["skip"].values() for n in names.split()}
    also, measured = set(rules["alsoRead"].split()), load(ROOT / "tools/clients/measured-values.json")["clients"][client]["functions"]
    own = {name: keys for keys, names in rules["arguments"].items() if keys != "note" for name in names.split()}
    types, content, private = (re.compile(rules[k]) for k in ("typeOnly", "content", "privateEvents"))
    no_action = re.compile(rules["notActions"])
    reads, watch, events, frames = [], [], [], []
    for r in rows:
        if r[0] != client:
            continue
        kind, name, answer, place, how = r[1], r[2], r[4], r[8], r[9]
        if kind == "frames" and answer != "absent":
            frames.append(name)
        elif kind == "events" and name not in rules["skipEvents"][client].split():
            events.append("%s|%s|%s" % (name, place, "t" if private.search(name) else ""))
        elif kind in ("api", "cApi") and answer in OURS and name not in skipped:
            if name in also or how in ("alone", "review"):
                flag = "t" if types.search(name) else "c" if content.search(name) else ""
                found = sorted(measured.get(name, {}).items(), key=lambda kv: (evidence.empty(kv[1]["v"]), len(kv[0]), kv[0]))
                # A lone index 0 crashed Forever once (GetCombatRatingBonus(0), #424), so only bags and item classes get it there.
                found = [f for f in found if client == "era" or f[0] != "0" or re.match(r"C_Container\.|C_Item\.GetItem(Sub)?Class", name)]
                keys = [k or "-" for k, _ in found if re.fullmatch(r"[\w,.]*", k)][:TEMPLATES] or own.get(name, "").split(";")
                reads.append("%s|%s|%s|%s" % (name, place, flag, ";".join(keys)))
            elif place not in rules["noActionSituations"] and not no_action.search(name):
                watch.append("%s|%s" % (name, place))
    # The actions of the one-player flows, also those that fewer families call: the server sheets need what follows them.
    have = {w.split("|")[0] for w in watch}
    census = load(ROOT / f"tools/clients/{client}.json")
    exists = set(census["functions"]) | {f"{ns}.{f}" for ns, fs in census["namespaces"].items() for f in fs}
    for name, place in rules["flows"].items():
        if name in exists and name not in have:
            watch.append("%s|%s" % (name, place))
    return sorted(reads), sorted(watch), sorted(events), sorted(frames), exists


def situations(rules, client, exists):
    known = set(load(ROOT / f"tools/events/{client}.json")["events"])
    out = []
    for place, needs in rules["situations"].items():
        kept = []
        for need in needs:
            names = [n for n in need.split("|") if n == "SELL" or (n in exists if not re.fullmatch(r"[A-Z][A-Z0-9_]+", n) else n in known)]
            if names:
                kept.append("|".join(names))
        if kept:
            out.append("%s=%s" % (place, " ".join(kept)))
    return out


def render():
    rules, rows = load(RULES), evidence.read_list()
    missing = undecided(rules, rows)
    if missing:
        raise SystemExit("Decide about these names in tools/ctprobe/journal.json (reviewed, or skip with the reason): " + " ".join(missing))
    out = ["-- Written by tools/ctprobe/gen_journal.py from tools/clients/evidence.tsv and tools/ctprobe/journal.json. Do not edit by hand.",
           "-- reads: name|situation|t (types only) or c (the game's own texts)|argument lists (- is none, @ only while the situation goes on)",
           "-- watch: name|situation, only listened to. events: name|situation|t. situations: what has to happen once on each build.",
           "local _, ns = ...", "ns.lists = {"]
    text = load(ROOT / "tools/clients/situations.json")["situations"]
    for client in ("era", "forever"):
        reads, watch, events, frames, exists = lists(rules, rows, client)
        out.append("  %s = {" % client)
        for key, items in (("reads", reads), ("watch", watch), ("events", events), ("frames", frames), ("situations", situations(rules, client, exists))):
            out.append("    %s = [[\n%s\n]]," % (key, "\n".join(items)))
        out.append("    again = { %s }," % ", ".join(f"{name} = true" for name in rules["again"][client].split()))
        out.append("  },")
    out.append("}")
    out.append("ns.situationText = {")
    out += ["  %s = %s," % (k, json.dumps(text[k])) for k in rules["situations"]]
    out.append("}")
    out.append("ns.noisy = { %s }" % ", ".join("%s = true" % n for n in rules["noisyEvents"].split()))
    return "\n".join(out) + "\n"


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--write", action="store_true")
    a, page = p.parse_args(argv), render()
    if a.write:
        OUT.parent.mkdir(exist_ok=True)
        with open(OUT, "w", encoding="utf-8", newline="\n") as f:
            f.write(page)
        return 0
    if not OUT.exists() or OUT.read_text(encoding="utf-8") != page:
        print("CTJournal/JournalList.lua is out of date: run python tools/ctprobe/gen_journal.py --write", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
