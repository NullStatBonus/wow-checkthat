#!/usr/bin/env python3
"""Read what the CTJournal probe saved (#1133): check it, clean it, keep it and merge it into tools/clients/journal.json.

  python tools/journal.py add CTJournal.lua [more files]   # after a session. The same file twice changes nothing
  python tools/journal.py report [era|forever]             # what is noted and wanted for each build
  python tools/journal.py ask C_Item.GetItemInfo           # every kept observation of one function or event, for a new question
  python tools/journal.py patch era OLD_DIR NEW_DIR        # which situations Blizzard's changed code touches

Nothing is overwritten: each different observation stays, by build and character. add writes a clean copy of the whole file outside Git
(--keep DIR, default ../shared-addon-resources/journal) and only the short form into the repository. Read the diff before you commit it.

Cleaning. The probe already leaves out names, realms, chat and money. This tool does not trust the file: it takes only the names on the
generated lists, applies the same decisions of tools/ctprobe/journal.json, and keeps a text, a token or a field name only when the game's own
data holds it. Anything else becomes its length and is counted. After a review, --texts keeps new texts of the functions whose texts the game
writes (items, spells and quests that our data does not have)."""
import argparse
import difflib
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import zipfile

import ct

ROOT = Path(__file__).resolve().parents[1]
STORE = ROOT / "tools/clients/journal.json"
LISTS = ROOT / "tools/ctprobe/CTJournal/JournalList.lua"
KEEP = ROOT.parent / "shared-addon-resources/journal"
PAGE = ROOT / "docs/journal.md"
LARGEST = 50_000_000  # bytes. The probe stops long before
MOST, PEOPLE = 2000, 100  # rows of one thing for one character and build, and characters in one file
GROUPS = ("new", "low", "high")
FORMAT = 1
CLIENTS = ("era", "forever")
LUA_TYPES = {"nil", "boolean", "number", "string", "table", "function", "userdata", "thread", "frame"}
GUIDS = {"Player", "Creature", "Pet", "Item", "GameObject", "Vehicle", "Vignette", "Cast", "Corpse", "Party", "DynamicObject"}
KINDS = {"normal", "elite", "rare", "rareelite", "worldboss", "trivial", "minus"}  # UnitClassification
LOCALES = {"enUS", "enGB", "deDE", "frFR", "esES", "esMX", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW"}
CLASSES = set("WARRIOR PALADIN HUNTER ROGUE PRIEST DEATHKNIGHT SHAMAN MAGE WARLOCK MONK DRUID DEMONHUNTER EVOKER".split())
RACES = set("Human Orc Dwarf NightElf Scourge Tauren Gnome Troll Goblin BloodElf Draenei Worgen Pandaren".split())
UNIT = re.compile(r"(player|pet|npc|none|target|focus|mouseover|vehicle|softenemy|softfriend|softinteract|playerpet|(party|raid|partypet|raidpet|boss|arena|nameplate)\d+)(target)*")
PATH = re.compile(r"(?ia)(interface|fonts|sound)[\\/][\w\-.\\/ ]+")
LINK = re.compile(r"(\|c[0-9a-fA-F]{8}|\|cnIQ\d+:)?\|H(item|spell|enchant|quest|talent):[-\d:]*\|h\[(.*)\]\|h(\|r)?")
COLOR = re.compile(r"\|c[0-9a-fA-F]{8}|\|r")
STATE = {"money": (int, float), "free": int, "level": int, "xp": int, "combat": bool, "dead": bool, "map": int, "group": int,
         "resting": bool, "mounted": bool, "swimming": bool, "stealth": bool, "form": int, "taxi": bool}
STATE_WORDS = {"instance": {"none", "pvp", "arena", "party", "raid", "scenario"}, "target": {"player", "hostile", "friendly"},
               "cursor": {"item", "money", "spell", "merchant", "macro", "petaction", "companion", "mount", "battlepet"}}
BUILD = re.compile(r"\d{1,2}(\.\d{1,3}){2}\.\d{4,7}")


class Refused(ValueError):
    pass


def load(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def table(value):
    return value if isinstance(value, dict) else {}


def numbered(value):
    """{index: item} of a Lua array, whether the reader gave a list or an object with number keys."""
    if isinstance(value, list):
        return dict(enumerate(value, 1))
    return {int(k): v for k, v in table(value).items() if re.fullmatch(r"\d{1,10}", k)}


def rows_of(value):
    return [v for _, v in sorted(numbered(value).items())]


def number(v):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) else None


def level_of(v):
    return v if isinstance(v, int) and not isinstance(v, bool) and 1 <= v <= 100 else None


def generated(client):
    """The generated lists of one client, the same ones that the probe uses: {key: {name: [fields]}}, and the words that may be arguments."""
    text = LISTS.read_text(encoding="utf-8")
    block = text[text.index("\n  %s = {" % client):]
    out = {}
    for key in ("reads", "watch", "events", "frames", "situations"):
        lines = re.search(r"\n    %s = \[\[\n(.*?)\n\]\]" % key, block, re.S).group(1).split("\n")
        out[key] = {line.split("=")[0]: line.split("=")[1].split() for line in lines} if key == "situations" else {p[0]: p[1:] for p in (line.split("|") for line in lines)}
    return out, set(re.findall(r'\["([^"]+)"\] = true', text[text.index("ns.words"):]))


def game_words(client):
    """Field names and tokens that the game's own data or our model of it holds. A key or a token outside of it is left out for a review."""
    text = "".join(p.read_text(encoding="utf-8") for p in (ROOT / f"tools/clients/{client}.json", ROOT / "tools/clients/measured-values.json", ROOT / "tools/clients/measured-shapes.json",
                                                          ROOT / f"tools/events/{client}.json", *sorted((ROOT / "tests").glob("fake_*.lua"))))
    return set(re.findall(r"[A-Za-z_]\w*", text))


class Cleaner:
    def __init__(self, client, texts=False):
        self.lists, self.arguments = generated(client)
        self.game, self.known, self.texts, self.left_out, self.dropped = ct._game_strings(client), game_words(client), texts, {}, 0
        self.places = set(self.lists["situations"]) | {"combat"}

    def leave(self, s, name):
        self.left_out.setdefault(name, []).append(s)
        return {"len": len(s)}

    def text(self, s, name, flag):
        if s in ("", "|r") or COLOR.fullmatch(s) or s in KINDS or UNIT.fullmatch(s) or s in self.known and re.fullmatch(r"[A-Z][A-Z0-9_]+", s):
            return s
        link = LINK.fullmatch(s) if flag in ("c", "o") else None
        if link and link[3] in self.game:
            return s
        if PATH.fullmatch(s) and (s in self.game or set(re.findall(r"[A-Za-z_]\w*", s)) <= self.known) or flag in ("c", "o") and (s in self.game or self.texts):
            return s
        return self.leave(s, name)

    def value(self, v, name, flag, depth=0):
        """One saved value under the policy of its name: t types only, c and o the game's own texts, else tokens."""
        if v is None:
            return None
        if isinstance(v, (bool, int, float)):
            return v if flag != "t" else {"type": "boolean" if isinstance(v, bool) else "number"}
        if isinstance(v, str):
            return {"type": "string"} if flag == "t" else self.text(v, name, flag)
        if not isinstance(v, dict) or depth > 8:
            return {"type": "table"}
        if "t" in v:
            out = {}
            for k, x in ({f"#{i}": x for i, x in numbered(v["t"]).items()} if isinstance(v["t"], list) else table(v["t"])).items():
                index = re.fullmatch(r"#(-?\d+(\.\d+)?)", k)
                if index and (flag != "t" or 1 <= float(index[1]) <= 100) or k in self.known and re.fullmatch(r"[a-z]\w*" if flag == "t" else r"[a-z]\w*|[A-Z][A-Z0-9_]+", k):
                    out[k] = self.value(x, name, flag, depth + 1)
                else:
                    self.leave(k, name)
            return {"t": out, **({"cut": True} if v.get("cut") is True else {}), **({"other": v["other"]} if level_of(v.get("other")) else {})}
        if v.get("secret") is True:
            return {"secret": True}
        if isinstance(v.get("len"), int):
            return {"len": v["len"]}
        for key, allowed in (("type", LUA_TYPES), ("guid", GUIDS), ("number", {"inf", "-inf", "nan", "-nan"})):
            if isinstance(v.get(key), str) and v[key] in allowed:
                return {key: v[key]}
        return {"type": "table"}

    def values(self, seq, one):
        """{n, v} with v up to the last value that is not nil. None when the count is missing."""
        n = seq.get("n") if isinstance(seq, dict) else None
        if not isinstance(n, int) or isinstance(n, bool) or not 0 <= n <= 300:
            return None
        got = numbered(seq)
        out = [one(got.get(i)) for i in range(1, min(n, 40) + 1)]
        while out and out[-1] is None:
            out.pop()
        return {"n": n, "v": out}

    def result(self, seq, name, flag):
        return self.values(seq, lambda v: self.value(v, name, flag))

    def args(self, seq, name, flag):
        def one(v):
            if isinstance(v, str) and flag != "t":
                return v if v == "" or v in self.arguments or UNIT.fullmatch(v) else self.leave(v, name)
            return self.value(v, name, flag)
        return self.values(seq, one)

    def state(self, s):
        s = table(s)
        out = {k: s[k] for k, kind in STATE.items() if isinstance(s.get(k), kind) and isinstance(s[k], bool) == (kind is bool)}
        out.update({k: s[k] for k, allowed in STATE_WORDS.items() if isinstance(s.get(k), str) and s[k] in allowed})
        if isinstance(s.get("at"), str) and set(s["at"].split()) <= self.places:
            out["at"] = s["at"]
        return out

    def place(self, row):
        return row["at"] if isinstance(row.get("at"), str) and row["at"] in self.places else ""

    def drop(self, row):
        self.dropped += row is None
        return row is not None

    def call(self, r, name):
        r, flag = table(r), self.lists["reads"][name][1]
        own = r.get("own") is True
        if flag == "o" and not own:
            return None
        args = self.args(r.get("args"), name, "" if own else flag)
        got = {"error": True} if table(r.get("returns")).get("error") is True else self.result(r.get("returns"), name, flag)
        return args and got and {"args": args, "at": self.place(r), "level": level_of(r.get("level")), "own": own, **got}

    def event(self, r, name):
        kind = name.split(":")[0]
        got = self.result(table(r).get("args"), name, "" if ":" in name else self.lists["events"][kind][1])
        return got and {"at": self.place(r), "time": number(r.get("time")), **got}

    def episode(self, e):
        e = table(e)
        name, follow = e.get("action"), []
        if not isinstance(name, str) or name not in self.lists["watch"]:
            return None
        args = self.args(e.get("args"), name, self.lists["watch"][name][1])
        for f in map(table, rows_of(e.get("follow"))):
            got = isinstance(f.get("event"), str) and f["event"] in self.lists["events"] and self.result(f.get("args"), f["event"], self.lists["events"][f["event"]][1])
            if got:
                follow.append({"event": f["event"], "after": number(f.get("after")), "frame": number(f.get("frame")), "same": f.get("same") is True, **got})
        before, after = self.state(e.get("before")), self.state(e.get("after"))
        if before.get("money") != 0:  # then the other one is not a change during the action
            before.pop("money", None)
            after.pop("money", None)
        return args and {"action": name, "args": args, "level": level_of(e.get("level")), "before": before, "beforeAge": number(e.get("beforeAge")), "after": after, "cut": e.get("cut") is True, "ended": e.get("ended") == "logout",
                         "with": [w for w in rows_of(e.get("with")) if isinstance(w, str) and w in self.lists["watch"]], "follow": follow}

    def frame(self, f):
        f, out = table(f), {}
        for key in ("width", "height", "points", "level", "alpha", "scale"):
            if number(f.get(key)) is not None:
                out[key] = f[key]
        if isinstance(f.get("mouse"), bool):
            out["mouse"] = f["mouse"]
        for key, allowed in (("type", self.known), ("strata", self.known), ("parent", {"UIParent", *self.lists["frames"]})):
            if isinstance(f.get(key), str) and f[key] in allowed:
                out[key] = f[key]
        return out if "width" in out and "height" in out else None


def clean(db, texts=False):
    """The sessions of one saved file, field by field. Returns (sessions, done, {function: [text left out]}, how many rows were damaged)."""
    if not isinstance(db, dict) or db.get("format") != FORMAT:
        raise Refused("this is not a CTJournal file of format %d" % FORMAT)
    out, cleaners, dropped, held, people = [], {}, 0, {}, set()

    def limit(rows, *key):  # more rows of one thing than the probe can write are not from the probe
        free = MOST - held.get(key, 0)
        held[key] = held.get(key, 0) + len(rows[:max(free, 0)])
        return rows[:max(free, 0)]

    for s in map(table, rows_of(db.get("sessions"))):
        client, build, who = s.get("client"), s.get("build"), s.get("character")
        if client not in CLIENTS or not isinstance(build, str) or not BUILD.fullmatch(build) or not isinstance(who, int) or not 0 < who < 2 ** 31 or not level_of(s.get("level")) \
                or len(people | {who}) > PEOPLE:
            dropped += 1
            continue
        people.add(who)
        if client not in cleaners:
            cleaners[client] = Cleaner(client, texts)
        c = cleaners[client]
        row = {"client": client, "build": build, "who": "%08x" % who, "level": s["level"], "ended": s.get("ended") is True}
        for key, allowed in (("class", CLASSES), ("race", RACES), ("locale", LOCALES), ("group", set(GROUPS))):
            if isinstance(s.get(key), str) and s[key] in allowed:
                row[key] = s[key]
        calls, events, frames = table(s.get("calls")), table(s.get("events")), table(s.get("frames"))
        row["calls"] = {n: [r for r in (c.call(r, n) for r in limit(rows_of(rs), who, build, n)) if c.drop(r)] for n, rs in calls.items() if n in c.lists["reads"]}
        row["events"] = {n: {"count": number(table(e).get("count")) or 0, "rows": [r for r in (c.event(r, n) for r in limit(rows_of(table(e).get("rows")), who, build, n)) if c.drop(r)]}
                         for n, e in events.items() if n in c.lists["events"] or re.fullmatch(r"COMBAT_LOG_EVENT(_UNFILTERED)?:[A-Z_]+", n) and n.split(":")[1] in c.known
                         and n.split(":")[0] in c.lists["events"]}
        row["episodes"] = [e for e in map(c.episode, limit(rows_of(s.get("episodes")), who, build, "")) if c.drop(e)]
        row["frames"] = {n: f for n, f in ((n, c.frame(f)) for n, f in frames.items() if n in c.lists["frames"]) if c.drop(f)}
        dropped += sum(len(all_) - len(row[key]) for key, all_ in (("calls", calls), ("events", events)))
        out.append(row)
    if not out:
        raise Refused("no session in it can be read")
    seen = {}  # what the rows of each build and group show: a need without one is not believed
    for s in out:
        names = seen.setdefault((s["build"], s.get("group")), set())
        names.update({n for n, e in s["events"].items() if e["rows"]}, {e["action"] for e in s["episodes"]}, ["READS"] if any(r["own"] for rs in s["calls"].values() for r in rs) else ())
        if names & {"C_Container.UseContainerItem", "SellCursorItem"}:
            names.add("SELL")

    def shown(need, build, group):
        return bool(set(need.split("|")) & seen.get((build, group), set()))

    done = {}
    for build in {s["build"] for s in out}:
        needs = cleaners[next(s["client"] for s in out if s["build"] == build)].lists["situations"]
        for group in GROUPS:
            for place, found in table(table(table(db.get("done")).get(build)).get(group)).items():
                good = {n: v for n, v in table(found).items() if n in needs.get(place, ()) and level_of(v) and shown(n, build, group)}
                if good:
                    done.setdefault(build, {}).setdefault(group, {})[place] = good
    left_out = {}
    for c in cleaners.values():
        dropped += c.dropped
        for name, found in c.left_out.items():
            left_out.setdefault(name, []).extend(found)
    return out, done, left_out, dropped


def same(a, b):
    return json.dumps(a, sort_keys=True) == json.dumps(b, sort_keys=True)


def add_once(rows, row, who):
    """Keep every different observation once, with the characters that saw it."""
    for r in rows:
        if same({k: v for k, v in r.items() if k != "who"}, row):
            r["who"] = sorted({*r["who"], who})
            return 0
    rows.append({**row, "who": [who]})
    return 1


def merge(store, sessions, done):
    """Put the short form into the store. Returns how many observations are new."""
    new = 0
    for s in sessions:
        here = store["clients"].setdefault(s["client"], {}).setdefault(s["build"], {"people": {}, "done": {}, "calls": {}, "events": {}, "episodes": [], "frames": {}})
        person = here["people"].setdefault(s["who"], {k: s[k] for k in ("class", "race", "locale") if k in s})
        person["levels"] = sorted({*person.get("levels", []), s["level"]})
        for name, rows in s["calls"].items():
            for r in rows:
                new += add_once(here["calls"].setdefault(name, []), r, s["who"])
        for name, e in s["events"].items():
            for r in e["rows"]:
                new += add_once(here["events"].setdefault(name, []), {k: r[k] for k in ("at", "n", "v")}, s["who"])
        for e in s["episodes"]:
            new += add_once(here["episodes"], e, s["who"])
        for name, f in s["frames"].items():
            new += add_once(here["frames"].setdefault(name, []), f, s["who"])
        for group, places in done.get(s["build"], {}).items():
            for place, needs in places.items():
                mine = here["done"].setdefault(group, {}).setdefault(place, {})
                mine.update({n: v for n, v in needs.items() if n not in mine})
    return new


def shape(v):
    if isinstance(v, dict):
        return "{%s}" % ",".join(sorted(v["t"])) if "t" in v else next(iter(v), "table")
    return "nil" if v is None else "boolean" if isinstance(v, bool) else "text" if isinstance(v, str) else "number"


def build_key(build):
    return [int(p) for p in build.split(".")]


def differences(builds):
    """Calls with the same arguments in the same place that answered with another number or other kinds of values: between two builds, or
    between two characters of one build. A level or a class can explain it, so a person decides."""
    seen = {}
    for build in sorted(builds, key=build_key):
        for name, rows in builds[build]["calls"].items():
            for r in rows:
                key = (name, json.dumps(r["args"], sort_keys=True), r["at"])
                kind = "error" if r.get("error") else "%d values (%s)" % (r["n"], " ".join(map(shape, r["v"])))
                seen.setdefault(key, {}).setdefault(kind, set()).update((build, who) for who in r["who"])
    out = []
    for (name, args, at), kinds in sorted(seen.items()):
        if len(kinds) > 1 and len({w for places in kinds.values() for w in places}) > 1:
            shown = ", ".join("null" if a is None else str(a) for a in json.loads(args)["v"])
            out.append(f"{name}({shown}){' at ' + at if at else ''}: " + "; ".join(
                "%s on %s" % (kind, ", ".join(sorted(f"{b} by {w}" for b, w in places))) for kind, places in kinds.items()))
    return out


def open_store(path=STORE):
    return load(path) if Path(path).exists() else {"format": FORMAT, "clients": {}}


def write_store(store, path=STORE):
    """One observation on a line, so that a review can read the difference."""
    for builds in store["clients"].values():
        for b in builds.values():
            for group in ("calls", "events", "frames"):
                b[group] = {name: sorted(rows, key=lambda r: json.dumps(r, sort_keys=True)) for name, rows in sorted(b[group].items())}
    text = json.dumps(store, indent=1, sort_keys=False, ensure_ascii=False)
    lines, depth = [], None
    for line in text.split("\n"):  # fold everything below the row level
        indent = len(line) - len(line.lstrip())
        if depth is not None:
            lines[-1] += (" " if lines[-1].endswith(",") else "") + line.strip()
            if indent <= depth:
                depth = None
        else:
            lines.append(line)
            if indent >= 7 and line.endswith(("{", "[")) or indent == 6 and line.strip() == "{":
                depth = indent
    fresh = Path(str(path) + ".new")  # a failed write leaves the old file whole
    with open(fresh, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    os.replace(fresh, path)


def report(store, only=None, out=print):
    rules = load(ROOT / "tools/ctprobe/journal.json")["groups"]
    for client in CLIENTS:
        if only and client != only:
            continue
        builds, needs = store["clients"].get(client, {}), generated(client)[0]["situations"]
        if not builds:
            out(f"{client}: nothing noted yet. Install tools/ctprobe/CTJournal and play.")
            continue
        for build in sorted(builds, key=build_key, reverse=True):
            b = builds[build]
            who = "; ".join("%s %s, level %s" % (p.get("race", "?"), p.get("class", "?"), "-".join(map(str, p["levels"]))) for p in b["people"].values())
            out(f"{client} {build}: {len(b['people'])} characters ({who}). {sum(map(len, b['calls'].values()))} answers of {len(b['calls'])} functions, "
                f"{len(b['events'])} events, {len(b['episodes'])} actions, {len(b['frames'])} frames.")
            for group in GROUPS:
                asked, have = [p for p in needs if p in rules[group].split()], b["done"].get(group, {})
                full = [p for p in needs if all(n in have.get(p, {}) for n in needs[p])]
                part = [f"{p} ({', '.join(n for n in needs[p] if n not in have[p])})" for p in needs if p in have and p not in full]
                out(f"  {group} character")
                out("    noted: " + (", ".join(full) or "-"))
                out("    partly, still wanted: " + (", ".join(part) or "-"))
                out("    wanted: " + (", ".join(p for p in asked if p not in have) or "-"))
        for line in differences(builds):
            out("  differs: " + line)


def wanted(store):
    """The table of the page for testers: each situation that no character of a group has noted in full, those that answer most open rows first."""
    groups, tour, quiet = (load(ROOT / "tools/ctprobe/journal.json")[k] for k in ("groups", "tour", "listenOnly"))
    rows = [line.split("\t") for line in (ROOT / "tools/clients/evidence.tsv").read_text(encoding="utf-8").splitlines()[2:]]
    out = []
    for client, label in (("era", "Classic Era"), ("forever", "WoW Forever")):
        names, order = generated(client)[0], []
        build = load(ROOT / f"tools/clients/{client}.json")["build"]  # the current one. An older or an unknown build in the store answers nothing here
        here = store["clients"].get(client, {}).get(build, {})
        noted = {n for key in ("calls", "events", "frames") for n, found in here.get(key, {}).items() if found} | {e["action"] for e in here.get("episodes", ())}
        listed = {n for key in (("watch", "events") if client in quiet else ("reads", "watch", "events", "frames")) for n in names[key]} - noted
        open_ = [r[8] for r in rows if r[0] == client and r[2] in listed and r[5] in ("none", "old") and build not in r[7].split()]
        for place, all_ in names["situations"].items():
            missing = [g for g in GROUPS if place in groups[g].split() and not all(n in here.get("done", {}).get(g, {}).get(place, {}) for n in all_)]
            if missing:
                order.append((-open_.count(place), place, missing))
        out += [f"### {label}", "", "| What to do | Open questions | Wanted from |", "| :--- | :--- | :--- |"]
        out += [f"| {tour[place]['title']}{' (with other players)' if tour[place].get('together') else ''} | {-n} | {', '.join(missing)} |" for n, place, missing in sorted(order)]
        out.append("")
    return "\n".join(out)


def page(store, write=False):
    """Whether docs/journal.md shows what is wanted now. With write, make it so."""
    text = PAGE.read_text(encoding="utf-8")
    start, end = "<!-- wanted: written by tools/journal.py -->\n", "<!-- /wanted -->"
    fresh = text[:text.index(start) + len(start)] + "\n" + wanted(store) + text[text.index(end):]
    if write and fresh != text:
        with open(PAGE, "w", encoding="utf-8", newline="\n") as f:
            f.write(fresh)
    return fresh == text


def pack(path, out=print):
    """One zip for a tester: the addon, the tours as text to import, and the page."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for name in ("CTJournal_Vanilla.toc", "CTJournal_Camelot.toc", "JournalList.lua", "Journal.lua"):
            z.writestr(f"CTJournal/{name}", (ROOT / "tools/ctprobe/CTJournal" / name).read_bytes())
        for group in (*GROUPS, "together"):
            plan = ct.load_yaml(str(ROOT / f"plans/journal-{group}.yaml"))
            z.writestr(f"tours/{group}.txt", ct.encode(ct.merge_sections(plan)))
        z.writestr("READ-ME.md", re.sub(r"\n!\[.*?\n---\n|\n## For maintainers.*|<!--.*?-->\n", "", PAGE.read_text(encoding="utf-8"), flags=re.S))
    out(f"built {path}")


def add(files, keep=KEEP, store_path=STORE, texts=False, out=print):
    store, status = open_store(store_path), 0
    for path in files:
        try:
            if os.path.exists(path) and os.path.getsize(path) > LARGEST:
                raise Refused("larger than the probe can write")
            db = table(ct.sv_json(path)).get("CTJournalDB")
            sessions, done, left_out, dropped = clean(db, texts)
        except (OSError, ValueError, TypeError, KeyError, AttributeError, RecursionError) as err:  # one bad file must not stop the others
            out(f"{path}: refused: {err}")
            status = 1
            continue
        new = merge(store, sessions, done)
        text = json.dumps({"format": FORMAT, "sessions": sessions, "done": done}, sort_keys=True, ensure_ascii=False)
        Path(keep).mkdir(parents=True, exist_ok=True)
        copy = Path(keep) / (hashlib.sha256(text.encode()).hexdigest()[:16] + ".json")
        copy.write_text(text, encoding="utf-8")
        out(f"{path}: {len(sessions)} sessions, {new} new observations" + (f", {dropped} damaged or unknown entries left out." if dropped else "."))
        if left_out:  # the texts themselves are not printed: one of them can be a name
            review = copy.with_suffix(".texts")
            review.write_text("".join(f"{n}\t{t!r}\n" for n, ts in sorted(left_out.items()) for t in sorted(set(ts))), encoding="utf-8")
            out("  %d texts left out that the game's data does not hold (%s). Read them in %s, delete it after that." % (
                sum(map(len, left_out.values())), ", ".join(f"{n} {len(t)}" for n, t in sorted(left_out.items())), review))
    write_store(store, store_path)
    return status


def ask(name, keep=KEEP, out=print):
    for path in sorted(Path(keep).glob("*.json")):
        for s in load(path)["sessions"]:
            where = f"{s['client']} {s['build']} {s['who']} level {s['level']}"
            for r in s["calls"].get(name, []):
                out(f"{where} {json.dumps(r, ensure_ascii=False)}")
            for r in s["events"].get(name, {}).get("rows", []):
                out(f"{where} {json.dumps(r, ensure_ascii=False)}")
            for e in s["episodes"]:
                if e["action"] == name or any(f["event"] == name for f in e["follow"]):
                    out(f"{where} {json.dumps(e, ensure_ascii=False)}")


def patch(client, old, new, out=print):
    """Situations whose listed functions stand on a changed line of Blizzard's Lua or XML."""
    names = generated(client)[0]
    place = {n: fields[0] for key in ("reads", "watch", "events") for n, fields in names[key].items()}
    before, after = ({p.relative_to(d).as_posix(): p for p in Path(d).rglob("*") if p.suffix in (".lua", ".xml")} for d in (old, new))
    if not before or not after:
        raise Refused("each folder must hold Blizzard's interface code")
    found = {}
    for name in sorted(before.keys() | after.keys()):
        a, b = (p[name].read_text(encoding="utf-8", errors="replace").splitlines() if name in p else [] for p in (before, after))
        if a == b:
            continue
        for line in difflib.unified_diff(a, b, lineterm="", n=0):
            if line[:1] in "+-" and line[:3] not in ("+++", "---"):
                for word in re.findall(r"[A-Za-z_][\w.]*", line):
                    if word in place:
                        found.setdefault(place[word], set()).add(word)
    for where, names in sorted(found.items(), key=lambda kv: -len(kv[1])):
        out(f"{where}: {', '.join(sorted(names))}")
    out("Review these, then put the situations into again.%s in tools/ctprobe/journal.json and run python tools/ctprobe/gen_journal.py --write" % client if found
        else "No changed line names a listed function.")
    return found


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="command", required=True)
    a = sub.add_parser("add")
    a.add_argument("files", nargs="+")
    a.add_argument("--keep", default=os.environ.get("CT_JOURNAL_KEEP", str(KEEP)))
    a.add_argument("--store", default=str(STORE))
    a.add_argument("--texts", action="store_true", help="keep new item, spell and quest texts. Only for a file whose texts you read")
    r = sub.add_parser("report")
    r.add_argument("client", nargs="?", choices=CLIENTS)
    r.add_argument("--store", default=str(STORE))
    q = sub.add_parser("ask")
    q.add_argument("name")
    q.add_argument("--keep", default=os.environ.get("CT_JOURNAL_KEEP", str(KEEP)))
    d = sub.add_parser("patch")
    d.add_argument("client", choices=CLIENTS)
    d.add_argument("old")
    d.add_argument("new")
    k = sub.add_parser("pack")
    k.add_argument("--out", default=str(ROOT / "build/CTJournal.zip"))
    sub.add_parser("page")
    args = p.parse_args(argv)
    try:
        if args.command == "add":
            return add(args.files, args.keep, args.store, args.texts)
        if args.command == "report":
            report(open_store(args.store), args.client)
        elif args.command == "pack":
            pack(args.out)
        elif args.command == "page":
            page(open_store(STORE), write=True)
        elif args.command == "ask":
            ask(args.name, args.keep)
        else:
            patch(args.client, args.old, args.new)
    except (OSError, ValueError) as err:
        print("error:", err, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
