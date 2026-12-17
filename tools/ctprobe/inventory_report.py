"""Read only complete /ctp inventory results. Never execute saved Lua."""
import argparse
from collections import Counter
import subprocess
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
MARKERS = {b"nil", b"string", b"secret", b"table", b"number", b"function", b"thread", b"userdata"}


def catalog():
    code = (ROOT / "ctprobe/CTProbe/Inventory.lua").read_bytes()
    rows = code.split(b"local catalog = [[", 1)[1].split(b"]]", 1)[0].strip().splitlines()
    return {line.split()[0] + b"." + key for line in rows for key in line.split()[1:]}


def validate(record):
    names = catalog()
    if (not isinstance(record, dict) or record.get(b"complete") is not True or record.get(b"revision") != 1
            or isinstance(record[b"revision"], bool)
            or record.get(b"checked") != len(names) or record.get(b"total") != len(names)
            or not isinstance(record.get(b"calls"), dict) or record[b"calls"].keys() != names):
        raise ValueError("incomplete or incompatible inventory")
    results = {}
    for key, row in record[b"calls"].items():
        name = key.decode("ascii")
        if not isinstance(row, dict):
            raise ValueError(f"invalid result for {name}")
        if row.get(b"missing") is True or row.get(b"error") is True:
            if len(row) != 1:
                raise ValueError(f"ambiguous status for {name}")
            results[name] = "missing" if row.get(b"missing") is True else "error"
            continue
        count = row.get(b"n")
        if type(count) not in (float, int) or not 0 <= count <= 32 or count != int(count) or len(row) != count + 1:
            raise ValueError(f"invalid return count for {name}")
        values = []
        for i in range(1, int(count) + 1):
            item = row.get(i)
            if isinstance(item, bytes) and item in MARKERS:
                values.append(item.decode("ascii"))
            elif isinstance(item, (bool, int, float)) and abs(item) <= 2147483647:
                values.append(item)
            else:
                raise ValueError(f"invalid value at {name} position {i}")
        results[name] = values
    return results


def read(path):
    sys.path.insert(0, str(ROOT))
    from ct import sv_globals
    db = sv_globals(path.read_bytes()).get(b"CTProbeDB")
    snapshots = db.get(b"inventory") if isinstance(db, dict) else None
    if not isinstance(snapshots, dict) or not snapshots:
        raise ValueError("no inventory snapshots")
    out = {}
    for key, record in snapshots.items():
        if not isinstance(key, bytes) or not re.fullmatch(rb"1\.(15|60)\.\d+\.\d+", key):
            raise ValueError("invalid build")
        rows = validate(record)
        interface = record.get(b"interface")
        if (type(interface) not in (float, int) or not 10000 <= interface < 20000 or int(interface) != interface
                or (interface < 16000) != key.startswith(b"1.15.")):
            raise ValueError("mismatched interface")
        if record.get(b"build") != key:
            raise ValueError("mismatched build")
        out[key.decode("ascii")] = rows
    return out


def offline(client):
    if client not in ("era", "forever"):
        raise ValueError("unsupported client")
    result = subprocess.run(["luajit", str(ROOT / "coverage_probe.lua"), client, "--inventory"],
                            cwd=ROOT.parent, check=True, stdout=subprocess.PIPE, text=True, timeout=60)
    return json.loads(result.stdout)


def kind(value):
    if isinstance(value, bool):
        return "boolean"
    if isinstance(value, (float, int)):
        return "number"
    return value


def difference(live, model):
    if live == model == "missing":
        return "both_missing"
    if isinstance(live, str):
        return "client_" + live
    if isinstance(model, str):
        return "offline_" + model
    if len(live) != len(model):
        return "arity"
    if "secret" in live or "secret" in model:
        return "secret"
    if list(map(kind, live)) != list(map(kind, model)):
        return "type"
    partial = False
    for left, right in zip(live, model):
        if isinstance(left, str) or isinstance(right, str):
            partial |= left != "nil"
        elif left != right:
            return "value"
    return "shape_only" if partial else "match"


def compare(build, live, snapshot):
    if live.keys() != snapshot["calls"].keys():
        raise ValueError("offline and recorded catalogs differ")
    rows, counts = {}, Counter()
    for name, observed in live.items():
        model = snapshot["calls"][name]
        status = difference(observed, model["value"])
        if status in ("match", "shape_only") and model["class"] not in ("measured", "modeled"):
            status = model["class"]
        counts[status] += 1
        rows[name] = {"status": status, "observed": observed, "offline": model["value"],
                      "class": model["class"], "source": model["source"]}
    same = snapshot["build"] == build
    return {"offlineBuild": snapshot["build"], "sameBuild": same, "counts": dict(counts),
            "verified": counts["match"] if same else 0, "calls": rows}


def comparisons(saved):
    snapshots = {}
    results = {}
    for build, live in saved.items():
        client = "era" if build.startswith("1.15.") else "forever"
        if client not in snapshots:
            snapshots[client] = offline(client)
        results[build] = compare(build, live, snapshots[client])
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("saved", type=Path)
    parser.add_argument("--compare", action="store_true", help="compare each build with its offline client")
    args = parser.parse_args()
    try:
        saved = read(args.saved)
        print(json.dumps(comparisons(saved) if args.compare else saved, indent=2, sort_keys=True))
    except (OSError, ValueError, subprocess.SubprocessError) as err:
        parser.error(str(err))
