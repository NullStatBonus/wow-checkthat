#!/usr/bin/env python3
"""Write tools/ctprobe/CTJournal/JournalList.lua: what the journal reads, watches and wants (#1133).

  python tools/ctprobe/gen_journal.py          # check that the file is up to date
  python tools/ctprobe/gen_journal.py --write

The work comes from the evidence list (tools/clients/evidence.tsv). tools/ctprobe/journal.json holds a decision for every single name: what
may be saved of it, or why it is skipped. A name without a decision stops the generator, so a new name in the evidence list is never read or
saved by a pattern. An own read uses an argument list that the game answered before (tools/clients/measured-values.json) or one that a
person reviewed (arguments in journal.json). Everything else waits until the game's own windows make the call, and the journal repeats it
with the same arguments."""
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
OURS = ("ours", "data", "default", "nothing")
FLAGS = {"personal": "t", "content": "c", "own": "o", "plain": ""}
CLIENTS = ("era", "forever")


def load(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def policy(group):
    """{name: flag} of one group of decisions. A name in two of them is an error."""
    out = {}
    for key, names in group.items():
        for name in names.split() if key != "note" else ():
            if name in out:
                raise SystemExit(f"{name} stands twice in tools/ctprobe/journal.json")
            out[name] = FLAGS[key]
    return out


def templates(name, found, own, client):
    if name in own and re.search("item|location", own[name]):
        return own[name].split(";")
    # A lone index 0 crashed Forever once (GetCombatRatingBonus(0), #424), so only bags and item classes get it there.
    keys = [k for k, _ in found if re.fullmatch(r"[\w,.]*", k) and (client == "era" or k != "0" or re.match(r"C_Container\.|C_Item\.GetItem(Sub)?Class", name))]
    if re.match(r"C_Item\.|GetItem|GetDetailedItem", name) and not re.search("Class|QualityColor|SetInfo|InventorySlot", name):
        keys = list(dict.fromkeys(re.sub(r"^\d+", "item", k) for k in keys))  # the answer for any other item makes the game ask the server
    return [k or "-" for k in keys[:TEMPLATES]] or [k for k in own.get(name, "").split(";") if k]


def lists(rules, rows, client):
    """The reads, watched actions, events and frames of one client, and the names that have no decision."""
    skipped = {n for names in rules["skip"].values() for n in names.split()}
    also, measured = set(rules["alsoRead"].split()), load(ROOT / "tools/clients/measured-values.json")["clients"][client]["functions"]
    own = {name: keys for keys, names in rules["arguments"].items() if keys != "note" for name in names.split()}
    may, act, hear = policy(rules["reads"]), policy(rules["actions"]), policy(rules["events"])
    no_action = re.compile(rules["notActions"])
    reads, watch, events, frames, undecided = [], {}, [], [], []
    for r in rows:
        if r[0] != client:
            continue
        kind, name, answer, place, how = r[1], r[2], r[4], r[8], r[9]
        if kind == "frames" and answer != "absent":
            frames.append(name)
        elif kind == "events" and name not in rules["skipEvents"][client].split():
            events.append("%s|%s|%s" % (name, place, hear.get(name, "t")))
            undecided += [name] * (name not in hear)
        elif kind in ("api", "cApi") and answer in OURS and name not in skipped:
            if name in also or how in ("alone", "review"):
                found = sorted(measured.get(name, {}).items(), key=lambda kv: (evidence.empty(kv[1]["v"]), len(kv[0]), kv[0]))
                reads.append("%s|%s|%s|%s" % (name, place, may.get(name, "t"), ";".join(templates(name, found, own, client))))
                undecided += [name] * (name not in may)
            elif place not in rules["noActionSituations"] and not no_action.search(name):
                watch[name] = place
    # The events that answer a need or show the result of an action, also those that fewer families use: no credit without a saved row.
    known, listed = load(ROOT / f"tools/events/{client}.json")["events"], {e.split("|")[0] for e in events}
    wanted = [(n, place) for place, needs in rules["situations"].items() for need in needs for n in need.split("|")]
    wanted += [(e, place) for n, place in wanted for e in rules["results"].get(n, "").split()]
    for name, place in wanted:
        if name in known and name not in listed and name not in rules["skipEvents"][client].split():
            listed.add(name)
            events.append("%s|%s|%s" % (name, place, hear.get(name, "t")))
            undecided += [name] * (name not in hear)
    # The actions of the one-player flows, also those that fewer families call: the server sheets need what follows them.
    census = load(ROOT / f"tools/clients/{client}.json")
    exists = set(census["functions"]) | {f"{ns}.{f}" for ns, fs in census["namespaces"].items() for f in fs}
    for name, place in rules["flows"].items():
        if name in exists:
            watch.setdefault(name, place)
    undecided += [name for name in watch if name not in act]
    return sorted(reads), sorted(f"{n}|{p}|{act.get(n, 't')}" for n, p in watch.items()), sorted(events), sorted(frames), sorted(undecided), exists


def situations(rules, client, exists):
    known = set(load(ROOT / f"tools/events/{client}.json")["events"])
    out = []
    for place, needs in rules["situations"].items():
        kept = []
        for need in needs:
            names = [n for n in need.split("|") if n == "SELL" or n in (known if re.fullmatch(r"[A-Z][A-Z0-9_]+", n) else exists)]
            if names:
                kept.append("|".join(names))
        if kept:
            out.append("%s=%s" % (place, " ".join(kept)))
    return out


def words(rules, rows):
    """Text arguments that may be saved: the reviewed ones, and those of the argument lists."""
    used = {w for c in CLIENTS for r in lists(rules, rows, c)[0] for w in re.split("[;,]", r.split("|", 3)[3].replace("@", ""))}
    return sorted(set(rules["words"].split()) | {w for w in used if re.fullmatch("[A-Za-z]\\w*", w)} - {"item", "link", "location", "true", "false"})


def render():
    rules, rows = load(RULES), evidence.read_list()
    made = {client: lists(rules, rows, client) for client in CLIENTS}
    missing = sorted({n for m in made.values() for n in m[4]})
    if missing:
        raise SystemExit("Decide about these names in tools/ctprobe/journal.json (reads, actions, events, or skip with the reason): " + " ".join(missing))
    out = ["-- Written by tools/ctprobe/gen_journal.py from tools/clients/evidence.tsv and tools/ctprobe/journal.json. Do not edit by hand.",
           "-- reads: name|situation|policy|argument lists (- is none, @ only while the window is open). watch: name|situation|policy, only listened to.",
           "-- events: name|situation|policy. Policy t saves types only, c keeps the game's own texts, o counts only the journal's own calls.",
           "-- situations: what has to happen once on each build. groups: what each group of characters is asked for.",
           "local _, ns = ...", "ns.lists = {"]
    text = load(ROOT / "tools/clients/situations.json")["situations"]
    for client, (reads, watch, events, frames, _, exists) in made.items():
        out.append("  %s = {" % client)
        for key, items in (("reads", reads), ("watch", watch), ("events", events), ("frames", frames), ("situations", situations(rules, client, exists))):
            out.append("    %s = [[\n%s\n]]," % (key, "\n".join(items)))
        out.append("    again = { %s }," % ", ".join(f"{name} = true" for name in rules["again"][client].split()))
        out.append("  },")
    out += ["}", "ns.situationText = {"]
    out += ["  %s = %s," % (k, json.dumps(text[k])) for k in rules["situations"]]
    out += ["}", "ns.groups = {"]
    out += ["  %s = { %s }," % (g, ", ".join(f"{p} = true" for p in rules["groups"][g].split())) for g in ("new", "low", "high")]
    out += ["}", "-- An action answers its need only when one of these events follows it.", "ns.results = {"]
    out += ["  %s = %s," % (n, json.dumps(events)) for n, events in rules["results"].items() if n != "note"]
    out += ["}", "ns.words = { %s }" % ", ".join("[%s] = true" % json.dumps(w) for w in words(rules, rows)),
            "ns.noisy = { %s }" % ", ".join("%s = true" % n for n in rules["noisyEvents"].split())]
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
