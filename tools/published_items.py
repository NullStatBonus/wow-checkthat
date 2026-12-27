#!/usr/bin/env python3
"""Write tools/clients/published-items.json from the published ItemSparse tables. See docs/maintaining.md (Published item tables).

usage: published_items.py DIR   DIR holds ItemSparse-<build>.csv for the census build of each client and for the build of its last complete I6 reading

The file holds only what no reading in the game has: item descriptions, and which items of an older I6 reading still hold.
A row of an older reading holds while the item's table row is the same in the build of that reading and in the census build. The values stay
those of the reading. Checked with the two readings of 1.60.1.71309 and 1.60.1.71427: of 15,950 items with an unchanged row none had changed."""
import csv
import hashlib
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "tools", "clients", "published-items.json")
SOURCE = "https://wago.tools/db2/ItemSparse/csv?build="
FORMATTED = re.compile(r"[$|\r\n]")   # the client can change such a text before it answers


def load(*path):
    with open(os.path.join(ROOT, *path), encoding="utf-8") as f:
        return json.load(f)


def table(folder, build):
    path = os.path.join(folder, "ItemSparse-%s.csv" % build)
    with open(path, "rb") as f:
        digest = hashlib.sha256(f.read()).hexdigest()
    with open(path, encoding="utf-8", newline="") as f:
        return {row["ID"]: row for row in csv.DictReader(f)}, digest


def ranges(ids, chosen):
    """The chosen IDs as "2-9,14". A range covers every known ID between its ends, so an ID that is not known can lie in it."""
    out, first, last = [], None, None
    for i in sorted(map(int, ids)) + [None]:
        if i is not None and str(i) in chosen:
            first, last = first or i, i
        elif first:
            out.append(str(first) if first == last else "%d-%d" % (first, last))
            first = None
    return ",".join(out)


def client_rows(build, items, readings, tables, calls=()):
    """items: the harvested records. readings: {build: {ID: packed I6 row}}. tables: build -> (rows, digest)."""
    rows, digest = tables(build)
    recorded = hashlib.sha256(",".join(sorted(items, key=int)).encode()).hexdigest()   # the ranges fit only these items
    known = {i for i in items if i in rows}
    wrong = sorted(i for i in known if (items[i]["name"], items[i]["level"]) != (rows[i]["Display_lang"], int(rows[i]["ItemLevel"])))
    if wrong:
        raise ValueError("the table of %s does not fit the recorded items: %s" % (build, ", ".join(wrong[:5])))
    text = {i: rows[i]["Description_lang"] for i in known}
    for i, said in calls:
        if i in text and text[i] != said:
            raise ValueError("the description of item %s differs from its reading on %s" % (i, build))
    out = {"build": build, "source": SOURCE + build, "sha256": digest, "items": recorded,
           "text": {i: t for i, t in sorted(text.items(), key=lambda p: int(p[0])) if t and not FORMATTED.search(t)},
           "none": ranges(items, {i for i, t in text.items() if not t})}
    older = [b for b in readings if b != build]
    if build not in readings and older:
        old = max(older, key=lambda b: [int(n) for n in b.split(".")])
        before, before_digest = tables(old)
        out["reading"] = {"build": old, "source": SOURCE + old, "sha256": before_digest,
                          "holds": ranges(items, {i for i in items if i in readings[old] and i in rows and rows[i] == before.get(i)})}
    return out


def generate(folder):
    out = {}
    for client in ("era", "forever"):
        gaps = load("tools", "clients", "measured-gaps.json")["clients"][client]
        readings = {row.get("sourceBuild") or gaps["build"]: row["v"]["items"] for row in gaps["gaps"].get("I6", {}).values() if row["v"].get("complete") is True}
        calls = [(str(c["args"][0]), c["returns"][17]) for c in load("tools", "recordings", client + ".json")["calls"].values()
                 if c.get("api") in ("GetItemInfo", "C_Item.GetItemInfo") and len(c.get("returns") or ()) > 17]
        out[client] = client_rows(load("tools", "clients", client + ".json")["build"], load("tools", "recordings", client + "-items.json")["items"],
                                  readings, lambda build: table(folder, build), calls)
    return {"format": 1, "clients": out}


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    text = json.dumps(generate(sys.argv[1]), ensure_ascii=False, indent=1) + "\n"   # before the file opens: a refused table keeps the old file
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
