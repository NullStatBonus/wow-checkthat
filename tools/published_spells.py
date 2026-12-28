#!/usr/bin/env python3
"""Write tools/clients/published-spells.json from the published spell tables. See docs/maintaining.md (Published spell tables).

usage: published_spells.py DIR   DIR holds SpellMisc-, SpellRange- and SpellCastTimes-<build>.csv for the census build of each client

The file holds the cast time in milliseconds and the least and greatest range of each recorded spell that has one. A spell of combat range
has no entry: the table says 5 yards, and no reading shows whether the game answers that."""
import csv
import hashlib
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "tools", "clients", "published-spells.json")
SOURCE = "https://wago.tools/db2/%s/csv?build=%s"
TABLES = ("SpellMisc", "SpellRange", "SpellCastTimes")
COMBAT = "1"  # SpellRange Flags


def load(*path):
    with open(os.path.join(ROOT, *path), encoding="utf-8") as f:
        return json.load(f)


def table(folder, name, build):
    path = os.path.join(folder, "%s-%s.csv" % (name, build))
    with open(path, "rb") as f:
        digest = hashlib.sha256(f.read()).hexdigest()
    with open(path, encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f)), digest


def number(text):
    value = float(text)
    return int(value) if value == int(value) else round(value, 2)


def facts(spells, misc, ranges, times):
    """{(cast time, least range, greatest range): [spell ID]} without the spells where all three are 0."""
    ranges, times = {r["ID"]: r for r in ranges}, {r["ID"]: r for r in times}
    out = {}
    for row in misc:
        spell = row["SpellID"]
        if row["DifficultyID"] != "0" or spell not in spells:
            continue
        reach = ranges.get(row["RangeIndex"])
        if reach is None or reach["Flags"] == COMBAT:
            least, greatest = 0, 0
        else:
            least, greatest = number(reach["RangeMin_0"]), number(reach["RangeMax_0"])
        cast = max(0, int(times.get(row["CastingTimeIndex"], {"Base": "0"})["Base"]))  # a negative base has no fixed time
        if cast or least or greatest:
            out.setdefault((cast, least, greatest), set()).add(int(spell))
    return {key: sorted(ids) for key, ids in out.items()}


def steps(ids):
    """The IDs as the distance of each from the one before."""
    return " ".join(str(b - a) for a, b in zip([0, *ids], ids))


def generate(folder):
    out = {}
    for client in ("era", "forever"):
        build = load("tools", "clients", client + ".json")["build"]
        rows = {name: table(folder, name, build) for name in TABLES}
        got = facts(load("tools", "recordings", client + "-spells.json")["spells"], *(rows[name][0] for name in TABLES))
        out[client] = {"build": build, "tables": {name: {"source": SOURCE % (name, build), "sha256": rows[name][1]} for name in TABLES},
                       "spells": {" ".join(map(str, key)): steps(got[key]) for key in sorted(got)}}
    return {"format": 1, "clients": out}


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    text = json.dumps(generate(sys.argv[1]), indent=1) + "\n"
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
