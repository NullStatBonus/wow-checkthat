#!/usr/bin/env python3
"""Compare our models with the readings of the game that they never see (#1132).

  python tools/compare_readings.py                 # check tools/clients/compared-readings.json
  python tools/compare_readings.py --write         # refresh its generated parts
  python tools/compare_readings.py --show NAME     # every reading of one function that differs

tools/compare_readings.lua hides the stored readings from the fake client, rebuilds the tester's character (tools/testers.lua) and asks
each model again. So a wrong model shows up here, although a stored reading corrects that one call for an addon's test.

The file holds for each client:
  match        generated, by build: every reading of the function equals our answer, and one holds more than an empty, zero or false value.
               Only these count as verified in tools/clients/evidence.tsv. A function that gives back what the tester's setup holds is left out
  placeholder  generated: we have no model. A typed default or an empty stub stands there, and a stored reading replaces it
  differs      written by hand: our model gives another answer, and why. Each reason starts with one of the words in "reasons"

A model that differs without a reason fails the check, and so does a reason that is no longer needed.
"""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
LIST = ROOT / "tools/clients/compared-readings.json"
AGREE = ("same", "type", "empty")
CLIENTS = ("era", "forever")


def run(client, readings=None):
    """{name: [(arguments, build, result, detail, source)]} and the names that only give back the tester's setup."""
    command = ["luajit", "tools/compare_readings.lua", client] + ([str(readings)] if readings else [])
    done = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    rows, copied = defaultdict(list), None
    for line in done.stdout.splitlines():
        cells = line.split("\t")
        if cells[0] == "@copied":
            copied = set(cells[1].split())
        elif len(cells) == 6:
            rows[cells[0]].append(tuple(cells[1:]))
    if done.returncode or copied is None or not rows:
        raise ValueError(f"the {client} comparison did not finish: {(done.stderr or done.stdout)[-500:]}")
    return rows, copied


def sort(rows, copied):
    """The generated parts, and every model that differs with its first difference."""
    match, placeholder, differs = defaultdict(list), [], {}
    for name, readings in sorted(rows.items()):
        wrong = [r for r in readings if r[2] not in AGREE]
        if wrong and wrong[0][4] == "default":
            placeholder.append(name)
        elif wrong:
            differs[name] = f"{len(wrong)} of {len(readings)} readings, ({wrong[0][0]}): {wrong[0][3]}"
        elif name not in copied:
            for build in sorted({r[1] for r in readings if r[2] == "same"}):
                match[build].append(name)
    return dict(sorted(match.items())), placeholder, differs


def problems(client, differs, reasons, kinds):
    out = [f"{client} {name}: our model differs from the game and has no reason: {why}" for name, why in differs.items() if name not in reasons]
    out += [f"{client} {name}: the reason is no longer needed" for name in reasons if name not in differs]
    for name, why in reasons.items():
        kind, _, text = why.partition(":")
        if kind not in kinds or not text.strip():
            out.append(f"{client} {name}: start the reason with one of {', '.join(kinds)}, then a colon and the cause")
        elif kind == "model" and not re.search(r"#\d+", text):
            out.append(f"{client} {name}: name the issue that tracks this model")
    return out


def verify(*, write=False):
    data = json.loads(LIST.read_text(encoding="utf-8"))
    failed, lines = [], []
    for client in CLIENTS:
        mine = data["clients"][client]
        match, placeholder, differs = sort(*run(client))
        failed += problems(client, differs, mine["differs"], data["reasons"])
        if write:
            mine.update(match=match, placeholder=placeholder)
        elif (mine["match"], mine["placeholder"]) != (match, placeholder):
            failed.append(f"{client}: the generated lists are out of date. Check the change, then run python tools/compare_readings.py --write")
        lines.append(f"{client}: {sum(map(len, match.values()))} models match, {len(differs)} differ with a reason, {len(placeholder)} have no model")
    if write:
        LIST.write_text(json.dumps(data, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    if failed:
        raise ValueError("\n".join(failed))
    print("\n".join(lines))


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--write", action="store_true", help="refresh the generated parts after you check the change")
    parser.add_argument("--show", metavar="NAME", help="list the readings of this function that differ")
    args = parser.parse_args(argv)
    try:
        if args.show:
            for client in CLIENTS:
                for key, build, result, detail, source in run(client)[0].get(args.show, ()):
                    if result not in AGREE:
                        print(f"{client} {build} {args.show}({key}) {result} [{source}] {detail}")
            return 0
        verify(write=args.write)
    except ValueError as err:
        print("error:", err, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
