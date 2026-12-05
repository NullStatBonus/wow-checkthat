#!/usr/bin/env python3
"""Coverage report (#394): how much of what addons commonly use the newest offline fake client answers.

Reads the usage ranking of the corpus scan (tools/clients/usage.json, tools/corpus_scan.py) and asks the fake client
(tools/coverage_probe.lua) how it answers each name. Each name is weighted by the number of addon families that use it.

  python3 tools/coverage.py                 # both clients: summary, top uncovered names, and the change since the last run
  python3 tools/coverage.py --client era --top 40

Classes: modeled (keeps state or behaves), measured (census, harvest or recordings), defaulted (a chosen or typed default),
stub (answers nothing), missing (the fake client lacks the name). "Answered" is modeled + measured + defaulted.
A name the probe could not classify (class "error" or "unknown") counts as a stub, and the report warns. A source ending in
"(nothing)" is a function answered with nothing on purpose (class defaulted). The report shows three shares of the calls:
substantive (modeled + measured), defaulted (without the nothing ones) and nothing on purpose.
The result goes to build/coverage/<client>.json; the previous one becomes the baseline for the diff.
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
USAGE = os.path.join(HERE, "clients", "usage.json")
OUT = os.path.join(ROOT, "build", "coverage")
ANSWERED = ("modeled", "measured", "defaulted")
CLASSES = ANSWERED + ("stub", "missing")
# The categories the headline number weighs: what an addon calls or reads. Events, scripts, XML and Lua features are reported
# beside it (a test fires an event or runs a script; XML and Lua features are not names the fake client answers).
HEADLINE = ("api", "cApi", "widgetMethods", "hooks", "frames", "tables", "templates", "enums", "values", "strings")
# The calls an addon makes: the stricter number, since values and strings come whole from the census.
CALLS = ("api", "cApi", "widgetMethods")


def load_env():
    """Fill unset variables from CT_ENV, ./.ct.env and ~/.checkthat.env (the files tools/ct.py reads), so CT_UI_SOURCE_ERA and
    CT_UI_SOURCE_FOREVER reach the probe: with a local Blizzard UI source the report counts what its Lua answers (#157)."""
    for p in (os.environ.get("CT_ENV"), os.path.join(os.getcwd(), ".ct.env"), os.path.expanduser("~/.checkthat.env")):
        if not p or not os.path.isfile(p):
            continue
        with open(p, encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                key, val = line.split("=", 1)
                key = key.strip()
                if key.startswith("export "):
                    key = key[7:].strip()
                if key:
                    os.environ.setdefault(key, os.path.expanduser(val.strip().strip("\"'")))

def probe(client, names):
    with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False, encoding="utf-8") as f:
        for cat, name in names:
            f.write("%s\t%s\n" % (cat, name))
        path = f.name
    try:
        out = subprocess.run(["luajit", "tools/coverage_probe.lua", client, path], cwd=ROOT, check=True,
                             capture_output=True, text=True).stdout
    finally:
        os.unlink(path)
    result = {}
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 3:
            result[(parts[0], parts[1])] = (parts[2], parts[3] if len(parts) > 3 else "")
    return result


def measure(usage, client, classes):
    cats = {}
    unclassified = []
    for cat, rows in usage.items():
        tally = {c: 0 for c in CLASSES}
        total = 0
        for name, row in rows.items():
            weight = row[0]
            if not weight:
                continue
            cls = classes.get((cat, name), ("missing", ""))[0]
            if cls not in CLASSES:  # "error" (a classifier failure) or "unknown": unanswered, never dropped from the weight
                if cls == "error":
                    unclassified.append((cat, name))
                cls = "stub"
            tally[cls] = tally.get(cls, 0) + weight
            total += weight
        cats[cat] = {"weight": total, "classes": tally,
                     "answered": round(sum(tally.get(c, 0) for c in ANSWERED) / total, 4) if total else None}
    def total(keys):
        head = {c: sum(cats[k]["classes"].get(c, 0) for k in keys if k in cats) for c in CLASSES}
        weight = sum(head.values())
        return {"weight": weight, "classes": head, "answered": round(sum(head[c] for c in ANSWERED) / weight, 4) if weight else None}
    # Calls answered on purpose with nothing (a function whose idle answer is nothing or an empty list): counted as answered, shown
    # apart. The three shares of a total: substantive (modeled + measured), defaulted (a chosen or typed answer, without the
    # nothing ones) and nothing on purpose; with the stub and missing shares they add up to 1.
    def shares(keys, out):
        def is_nothing(cat, name):
            return "(nothing)" in classes.get((cat, name), ("", ""))[1]
        empty = sum(row[0] for cat in keys for name, row in (usage.get(cat) or {}).items() if is_nothing(cat, name))
        w = out["weight"]
        c = out["classes"]
        out["emptyOnPurpose"] = round(empty / w, 4) if w else None
        out["substantive"] = round((c["modeled"] + c["measured"]) / w, 4) if w else None
        out["defaultedOnly"] = round((c["defaulted"] - empty) / w, 4) if w else None
        return out
    calls = shares(CALLS, total(CALLS))
    headline = shares(HEADLINE, total(HEADLINE))
    return {"headline": headline, "calls": calls, "categories": cats, "unclassified": len(unclassified)}


def target(usage, classes, min_families):
    """The release bar (1.3.0): every name in the headline categories that at least min_families addon families use answers with a
    modeled or measured answer. Returns the share (by name, not weighted) and the names still short of it."""
    names, gaps = 0, []
    for cat in HEADLINE:
        for name, row in (usage.get(cat) or {}).items():
            if row[0] < min_families:
                continue
            names += 1
            cls, src = classes.get((cat, name), ("missing", ""))
            if cls not in ("modeled", "measured"):
                gaps.append((row[0], cat, name, cls, src))
    gaps.sort(key=lambda g: (-g[0], g[1], g[2]))
    return {"minFamilies": min_families, "names": names, "substantive": round(1 - len(gaps) / names, 4) if names else None,
            "gaps": [list(g) for g in gaps]}


def uncovered(usage, classes, top):
    rows = []
    for cat in HEADLINE:
        for name, row in (usage.get(cat) or {}).items():
            cls, src = classes.get((cat, name), ("missing", ""))
            if cls not in ANSWERED and row[0]:
                rows.append((row[0], cat, name, cls, src))
    rows.sort(key=lambda r: (-r[0], r[1], r[2]))
    return rows[:top]


def pct(x):
    return "  -  " if x is None else "%5.1f%%" % (100 * x)


def report(client, families, result, prev, top_rows):
    lines = ["%s: %d addon families" % (client, families)]
    h = result["headline"]
    delta = ""
    if prev and prev.get("headline", {}).get("answered") is not None and h["answered"] is not None:
        delta = "  (%+.1f points since the last run)" % (100 * (h["answered"] - prev["headline"]["answered"]))
    lines.append("  answered, weighted by use: %s%s" % (pct(h["answered"]), delta))
    lines.append("  calls answered (api, cApi, widgetMethods): %s" % pct(result["calls"]["answered"]))
    lines.append("    substantive (modeled + measured): %s   defaulted (without nothing): %s   nothing on purpose: %s"
                 % (pct(result["calls"].get("substantive")), pct(result["calls"].get("defaultedOnly")),
                    pct(result["calls"].get("emptyOnPurpose"))))
    if result.get("unclassified"):
        lines.append("  WARNING: the probe failed on %d names (counted as stubs)" % result["unclassified"])
    lines.append("  %-14s %7s  %s" % ("category", "answered", "  ".join("%9s" % c for c in CLASSES)))
    for cat, c in sorted(result["categories"].items()):
        w = c["weight"] or 1
        lines.append("  %-14s %7s  %s" % (cat + ("" if cat in HEADLINE else "*"), pct(c["answered"]),
                                          "  ".join("%8.1f%%" % (100 * c["classes"].get(k, 0) / w) for k in CLASSES)))
    lines.append("  (* not in the headline)")
    lines.append("  top uncovered (uses, category, name, class, source):")
    for uses, cat, name, cls, src in top_rows:
        lines.append("    %3d  %-13s %-45s %-8s %s" % (uses, cat, name, cls, src))
    return "\n".join(lines)


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--client", choices=("era", "forever"), action="append")
    p.add_argument("--usage", default=USAGE)
    p.add_argument("--top", type=int, default=25)
    p.add_argument("--out", default=OUT)
    p.add_argument("--min-families", type=int, default=3, help="the release bar counts names at least this many families use")
    args = p.parse_args(argv)
    load_env()
    with open(args.usage, encoding="utf-8") as f:
        doc = json.load(f)
    os.makedirs(args.out, exist_ok=True)
    for client in args.client or ("era", "forever"):
        usage = doc["usage"].get(client) or {}
        names = [(cat, name) for cat, rows in usage.items() for name in rows]
        classes = probe(client, names)
        result = measure(usage, client, classes)
        result["target"] = target(usage, classes, args.min_families)
        result["items"] = {"%s\t%s" % k: v[0] for k, v in sorted(classes.items())}
        path = os.path.join(args.out, client + ".json")
        prev = None
        if os.path.exists(path):
            with open(path, encoding="utf-8") as f:
                prev = json.load(f)
            os.replace(path, os.path.join(args.out, client + ".previous.json"))
        with open(path, "w", encoding="utf-8") as f:
            json.dump(result, f, indent=1, sort_keys=True)
        t = result["target"]
        print("%s: release bar: %s of %d names used by %d or more families answer modeled or measured (%d short)"
              % (client, pct(t["substantive"]), t["names"], t["minFamilies"], len(t["gaps"])))
        print(report(client, doc["families"].get(client, 0), result, prev, uncovered(usage, classes, args.top)))
        if prev:
            changed = [(k, prev["items"].get(k), v) for k, v in result["items"].items() if prev.get("items", {}).get(k) != v]
            if changed:
                print("  changed since the last run:")
                for k, old, new in changed[:50]:
                    print("    %-60s %s -> %s" % (k.replace("\t", " "), old, new))
        print()
    return 0


if __name__ == "__main__":
    sys.exit(main())
