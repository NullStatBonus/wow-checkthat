#!/usr/bin/env python3
"""Read what the CTJournal probe saved (#1133): check it, clean it, keep it and merge it into tools/clients/journal.json.

  python tools/journal.py add CTJournal.lua [more files]   # after a session. The same file twice changes nothing
  python tools/journal.py report [era|forever]             # what is noted and wanted for each build
  python tools/journal.py ask C_Item.GetItemInfo           # every kept observation of one function or event, for a new question
  python tools/journal.py patch era OLD_DIR NEW_DIR        # which situations Blizzard's changed code touches

Nothing is overwritten: each different observation stays, by build and character. add writes a clean copy of the whole file outside Git
(--keep DIR, default ../shared-addon-resources/journal) and only the short form into the repository. Read the diff before you commit it.

Cleaning. The probe already leaves out names, realms and chat. This tool does not trust the file: it copies only the fields it knows, and a
text stays only when it is a token, a path, a color, a unit or a text that the game's own data holds. Any other text becomes its length and
is counted. After a review, --texts keeps the texts of functions on the content list (new items and quests)."""
import argparse
import difflib
import hashlib
import json
import os
from pathlib import Path
import re
import sys

import ct

ROOT = Path(__file__).resolve().parents[1]
STORE = ROOT / "tools/clients/journal.json"
RULES = ROOT / "tools/ctprobe/journal.json"
KEEP = ROOT.parent / "shared-addon-resources/journal"
FORMAT = 1
CLIENTS = ("era", "forever")
SAFE = (re.compile(r"[A-Z][A-Z0-9_]*"), re.compile(r"\|c[0-9a-fA-F]{8}"), re.compile(r"(?i)(interface|fonts|sound)[\\/][\w\-.\\/ ]+"),
        re.compile(r"(player|pet|npc|none|target|focus|mouseover|vehicle|softenemy|softfriend|softinteract|(party|raid|partypet|raidpet|boss|arena|nameplate)\d+)(pet)?(target)*"))
STATE = {"at": str, "money": (int, float), "free": int, "level": int, "xp": int, "combat": bool, "dead": bool, "map": int, "group": int, "instance": str,
         "resting": bool, "mounted": bool, "swimming": bool, "stealth": bool, "form": int, "cursor": str, "taxi": bool, "target": str}
KINDS = {"normal", "elite", "rare", "rareelite", "worldboss", "trivial", "minus"}  # UnitClassification
WORDS = {"", "none", "pvp", "arena", "party", "raid", "scenario", "item", "money", "spell", "merchant", "macro", "petaction", "companion", "mount",
         "player", "hostile", "friendly", "combat"}


class Refused(ValueError):
    pass


def load(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def items(value):
    """A Lua array as a list, whether the reader gave a list or an object with number keys."""
    if isinstance(value, dict):
        return [value[k] for k in sorted(value, key=lambda k: int(k) if k.isdigit() else 0) if k.isdigit()]
    return value if isinstance(value, list) else []


def table(value):
    return value if isinstance(value, dict) else {}


class Cleaner:
    def __init__(self, client, texts=False):
        self.game, self.texts, self.left_out = ct._game_strings(client), texts, {}
        rules = load(RULES)
        self.content, self.types = re.compile(rules["content"]), re.compile(rules["typeOnly"] + "|" + rules["privateEvents"])
        self.places = set(rules["situations"])

    def text(self, s, name):
        if s == "" or s == "|r" or s in KINDS or s in self.game or any(p.fullmatch(s) for p in SAFE) or self.texts and self.content.search(name):
            return s
        self.left_out.setdefault(name, []).append(s)
        return {"len": len(s)}

    def value(self, v, name, depth=0):
        if isinstance(v, bool) or v is None or isinstance(v, (int, float)):
            return v if v is None or not self.types.search(name) else {"type": "boolean" if isinstance(v, bool) else "number"}
        if isinstance(v, str):
            return {"type": "string"} if self.types.search(name) and v else self.text(v, name)
        if not isinstance(v, dict) or depth > 8:
            return {"type": "table"}
        if "t" in v:
            rows = table(v["t"]) or {"#%d" % (i + 1): x for i, x in enumerate(items(v["t"]))}
            return {"t": {k: self.value(x, name, depth + 1) for k, x in rows.items() if re.fullmatch(r"#-?[\d.]+|[A-Za-z_]\w{0,39}", k)}}
        for key, kind in (("secret", bool), ("len", int), ("cut", bool)):
            if isinstance(v.get(key), kind):
                return {key: v[key]}
        for key in ("type", "guid", "number"):
            if isinstance(v.get(key), str) and re.fullmatch(r"-?[A-Za-z]{1,12}", v[key]):
                return {key: v[key]}
        return {"type": "table"}

    def values(self, seq, name):
        """{n, v} with v up to the last value that is not nil."""
        if not isinstance(seq, (dict, list)):
            return {"n": 0, "v": []}
        n = seq.get("n") if isinstance(seq, dict) else len(seq)
        n = n if isinstance(n, int) and 0 <= n <= 300 else 0
        got = {int(k): v for k, v in seq.items() if k.isdigit()} if isinstance(seq, dict) else dict(enumerate(seq, 1))
        out = [self.value(got.get(i), name) for i in range(1, min(n, 40) + 1)]
        while out and out[-1] is None:
            out.pop()
        return {"n": n, "v": out}

    def args(self, seq, name):
        """The arguments of a call. A large number in a call about people can be an account or a club, so only its type stays."""
        got = self.values(seq, "argument")
        if self.types.search(name):
            got["v"] = [{"type": "number"} if number(v) is not None and abs(v) > 1000 else v for v in got["v"]]
        return got

    def state(self, s):
        out = {}
        for key, kind in STATE.items():
            v = table(s).get(key)
            if isinstance(v, kind) and (not isinstance(v, bool) or kind is bool) and (not isinstance(v, str) or all(w in WORDS | self.places for w in v.split(" "))):
                out[key] = v
        return out

    def place(self, at):
        return at if isinstance(at, str) and at in WORDS | self.places else ""


def name_ok(name):
    return isinstance(name, str) and re.fullmatch(r"[A-Za-z_][\w.]{0,80}(:[A-Z_]{1,60})?", name)


def number(v):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) else None


def clean(db, texts=False):
    """The sessions of one saved file, field by field, and the texts that were left out: ([session], {function: [text]})."""
    if not isinstance(db, dict) or db.get("format") != FORMAT:
        raise Refused("this is not a CTJournal file of format %d" % FORMAT)
    people = {str(i): c for i, c in enumerate(items(db.get("characters")), 1)}
    out, left_out, cleaners = [], {}, {}
    for s in items(db.get("sessions")):
        s = table(s)
        client, build = s.get("client"), s.get("build")
        if client not in CLIENTS or not re.fullmatch(r"\d+(\.\d+){3}", str(build)):
            continue
        c = cleaners.setdefault(client, Cleaner(client, texts))
        key = table(people.get(str(s.get("character")))).get("key")
        who = hashlib.sha256(f"{db.get('salt')}:{key}".encode()).hexdigest()[:8]
        row = {"client": client, "build": build, "who": who, "level": number(s.get("level")), "ended": s.get("ended") is True}
        for k in ("class", "race", "locale"):
            if isinstance(s.get(k), str) and re.fullmatch(r"[A-Za-z]{2,20}", s[k]):
                row[k] = s[k]
        row["calls"] = {name: [dict(args=c.args(r.get("args"), name), at=c.place(r.get("at")), level=number(r.get("level")), own=r.get("own") is True,
                                    **({"error": True} if table(r.get("returns")).get("error") else c.values(r.get("returns"), name)))
                               for r in map(table, items(rows))] for name, rows in table(s.get("calls")).items() if name_ok(name)}
        row["events"] = {name: {"count": number(table(e).get("count")) or 0, "rows": [dict(at=c.place(r.get("at")), time=number(r.get("frameTime")), **c.values(r.get("args"), name.split(":")[0]))
                                for r in map(table, items(table(e).get("rows")))]} for name, e in table(s.get("events")).items() if name_ok(name)}
        row["episodes"] = [{"action": e["action"], "args": c.args(e.get("args"), e["action"]), "level": number(e.get("level")), "before": c.state(e.get("before")),
                            "after": c.state(e.get("after")), "cut": e.get("cut") is True,
                            "follow": [dict(event=f["event"], after=number(f.get("after")), frame=number(f.get("frame")), **c.values(f.get("args"), f["event"]))
                                       for f in map(table, items(e.get("follow"))) if name_ok(f.get("event"))]}
                           for e in map(table, items(s.get("episodes"))) if name_ok(e.get("action"))]
        row["frames"] = {name: {k: c.value(v, "frame") if not isinstance(v, str) or k not in ("type", "parent") else v if name_ok(v) else None
                                for k, v in table(f).items() if k in ("width", "height", "type", "points", "strata", "level", "alpha", "scale", "mouse", "parent")}
                         for name, f in table(s.get("frames")).items() if name_ok(name)}
        out.append(row)
    for c in cleaners.values():
        for name, found in c.left_out.items():
            left_out.setdefault(name, []).extend(found)
    done = {b: {p: {n: number(v) for n, v in table(needs).items() if re.fullmatch(r"[\w|.]{1,160}", n)} for p, needs in table(places).items() if name_ok(p)}
            for b, places in table(db.get("done")).items() if re.fullmatch(r"\d+(\.\d+){3}", b)}
    return out, left_out, done


def same(a, b):
    return json.dumps(a, sort_keys=True) == json.dumps(b, sort_keys=True)


def add_once(rows, row):
    if any(same(r, row) for r in rows):
        return 0
    rows.append(row)
    return 1


def merge(store, sessions, done):
    """Put the short form into the store. Every different observation stays. Returns how many are new."""
    new = 0
    for s in sessions:
        here = store["clients"].setdefault(s["client"], {}).setdefault(s["build"], {"people": {}, "done": {}, "calls": {}, "events": {}, "episodes": [], "frames": {}})
        person = here["people"].setdefault(s["who"], {k: s[k] for k in ("class", "race", "locale") if k in s})
        person["levels"] = sorted({*person.get("levels", []), *([s["level"]] if s["level"] else [])})
        for name, rows in s["calls"].items():
            for r in rows:
                new += add_once(here["calls"].setdefault(name, []), {**{k: v for k, v in r.items() if k != "own"}, "who": s["who"]})
        for name, e in s["events"].items():
            mine = here["events"].setdefault(name, [])
            for r in e["rows"]:
                new += add_once(mine, {k: r[k] for k in ("at", "n", "v")})
        for e in s["episodes"]:
            new += add_once(here["episodes"], {**e, "who": s["who"]})
        for name, f in s["frames"].items():
            new += add_once(here["frames"].setdefault(name, []), f)
        for place, needs in done.get(s["build"], {}).items():
            here["done"].setdefault(place, {}).update({n: v for n, v in needs.items() if n not in here["done"].get(place, {})})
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
                seen.setdefault(key, {}).setdefault(kind, set()).add((build, r["who"]))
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
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def situations(client):
    """{situation: [need]} from the generated list, the same one that the probe uses."""
    text = (ROOT / "tools/ctprobe/CTJournal/JournalList.lua").read_text(encoding="utf-8")
    block = text[text.index("\n  %s = {" % client):]
    block = re.search(r"situations = \[\[\n(.*?)\n\]\]", block, re.S).group(1)
    return {line.split("=")[0]: line.split("=")[1].split() for line in block.split("\n")}


def report(store, only=None, out=print):
    for client in CLIENTS:
        if only and client != only:
            continue
        builds, needs = store["clients"].get(client, {}), situations(client)
        if not builds:
            out(f"{client}: nothing noted yet. Install tools/ctprobe/CTJournal and play.")
            continue
        for build in sorted(builds, key=build_key, reverse=True):
            b = builds[build]
            who = "; ".join("%s %s, level %s" % (p.get("race", "?"), p.get("class", "?"), "-".join(map(str, p["levels"]))) for p in b["people"].values())
            out(f"{client} {build}: {len(b['people'])} characters ({who}). {sum(map(len, b['calls'].values()))} answers of {len(b['calls'])} functions, "
                f"{len(b['events'])} events, {len(b['episodes'])} actions, {len(b['frames'])} frames.")
            full = [p for p, ns in needs.items() if all(n in b["done"].get(p, {}) for n in ns)]
            part = [f"{p} ({', '.join(n for n in ns if n not in b['done'].get(p, {}))})" for p, ns in needs.items() if p not in full and b["done"].get(p)]
            out("  noted: " + (", ".join(full) or "-"))
            out("  partly, still wanted: " + (", ".join(part) or "-"))
            out("  wanted: " + (", ".join(p for p in needs if p not in full and not b["done"].get(p)) or "-"))
        for line in differences(builds):
            out("  differs: " + line)


def add(files, keep=KEEP, store_path=STORE, texts=False, out=print):
    store, status = open_store(store_path), 0
    for path in files:
        try:
            db = table(ct.sv_json(path)).get("CTJournalDB")
            sessions, left_out, done = clean(db, texts)
        except (OSError, ValueError, KeyError) as err:
            out(f"{path}: refused: {err}")
            status = 1
            continue
        new = merge(store, sessions, done)
        text = json.dumps({"format": FORMAT, "sessions": sessions, "done": done}, sort_keys=True, ensure_ascii=False)
        Path(keep).mkdir(parents=True, exist_ok=True)
        copy = Path(keep) / (hashlib.sha256(text.encode()).hexdigest()[:16] + ".json")
        copy.write_text(text, encoding="utf-8")
        out(f"{path}: {len(sessions)} sessions, {new} new observations.")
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
    text = (ROOT / "tools/ctprobe/CTJournal/JournalList.lua").read_text(encoding="utf-8")
    block = text[text.index("\n  %s = {" % client):]
    place = {m[0]: m[1] for key in ("reads", "watch", "events") for m in
             re.findall(r"^([\w.]+)\|(\w+)", re.search(key + r" = \[\[\n(.*?)\n\]\]", block, re.S).group(1), re.M)}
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
    args = p.parse_args(argv)
    try:
        if args.command == "add":
            return add(args.files, args.keep, args.store, args.texts)
        if args.command == "report":
            report(open_store(args.store), args.client)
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
