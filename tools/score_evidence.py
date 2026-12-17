#!/usr/bin/env python3
"""Review CTProbe workflow observations and compare paired Arathi score reads."""
import argparse
import json
import math
from pathlib import Path

import ct


STAGES = ("scoreIdle", "scorePlaying", "scoreFinal")
TEAMS = ("horde", "alliance")


def number(value):
    return type(value) is int or (type(value) is float and math.isfinite(value))


def position(read, index):
    return read.get(str(index), read.get(index))


def read_status(read, arity):
    if read == "missing":
        return "missing"
    if read == "error":
        return "error"
    if not isinstance(read, dict) or type(read.get("n")) is not int or read["n"] != arity:
        return "opaque"
    if all(number(position(read, index)) for index in range(1, arity + 1)):
        return "numeric"
    return "opaque"


def team_status(row, team, stage):
    direct = row.get(team)
    status = read_status(direct, 2)
    if status != "numeric":
        return status
    display = row.get("display")
    if stage == "scoreIdle" or not isinstance(display, dict):
        return "unpaired"
    points, maximum = display.get(team), display.get("max")
    if not number(points) or not number(maximum) or maximum <= 0 or not 0 <= points <= maximum:
        return "unpaired"
    pair = (position(direct, 1), position(direct, 2))
    if pair == (0, 0):
        return "historical-zeroes"
    if pair == (points, maximum):
        return "agreement"
    return "conflict"


def context_status(row, expected):
    if not isinstance(row, dict):
        return "invalid"
    signature = row.get("signature")
    if signature is None:
        return "no-signature"
    if not isinstance(signature, str) or len(signature) > 160:
        return "invalid"
    count, colon, tail = signature.partition(":")
    fields = tail.split(",") if tail else []
    allowed = {"number", "string", "nil", "boolean", "secret", "table", "userdata", "function", "thread"}
    if not colon or count != str(len(fields)) or len(fields) > 16 or not allowed.issuperset(fields):
        return "invalid"
    if "secret" in fields:
        return "opaque"
    if expected is None:
        return "observed"
    return "same-shape" if signature == expected else "different"


def compare(database, client, build):
    """Return fixed labels only. Do not copy fields from saved variables."""
    report = {"client": client, "build": build, "nativeCredit": False, "samples": {}}
    history = database.get("observations") if isinstance(database, dict) else None
    window = history.get(build) if isinstance(history, dict) else None
    if window is None:
        return dict(report, status="missing-current-build")
    if not isinstance(window, dict) or type(window.get("revision")) is not int or window["revision"] != 1:
        return dict(report, status="invalid-window")
    samples = window.get("samples")
    if samples == []:  # Empty Lua table.
        samples = {}
    if not isinstance(samples, dict):
        return dict(report, status="invalid-window")
    # Only compare against shapes the simulator already supplies.
    shapes = {"questChoice": "5:string,number,number,number,boolean", "achievementReward": None}
    if client == "forever":
        shapes["questChoice"] = "6:string,number,number,number,boolean,number"
        shapes.update(TRADE_SHOW=None, PLAYER_TRADE_CURRENCY="0:", TRADE_CURRENCY_CHANGED="0:", TRADE_CLOSED=None)
    context = {key: context_status(samples[key], expected) for key, expected in shapes.items() if key in samples}
    if context:
        report["context"] = context
    for stage in STAGES:
        if stage not in samples:
            continue
        row = samples[stage]
        if not isinstance(row, dict):
            report["samples"][stage] = {"status": "invalid-row"}
            continue
        if stage == "scoreIdle":
            fallback = report["idleFallback"] = {}
            for team in TEAMS:
                read = row.get(team)
                state = read_status(read, 2)
                if state == "numeric":
                    state = "zero-pair" if position(read, 1) == position(read, 2) == 0 else "different"
                fallback[team] = state
        report["samples"][stage] = {
            **{team: team_status(row, team, stage) for team in TEAMS},
            "winner": read_status(row.get("winner"), 1),
        }
    return dict(report, status="compared" if report["samples"] or context else "missing-score-samples")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--client", required=True, choices=ct.CLIENT_ALIAS)
    parser.add_argument("saved_variables")
    args = parser.parse_args(argv)
    surface_path = Path(ct.ROOT) / "tools" / "clients" / (args.client + ".json")
    build = json.loads(surface_path.read_text(encoding="utf-8"))["build"]
    try:
        db = ct.sv_json(args.saved_variables).get("CTProbeDB")
    except (OSError, ValueError, RecursionError):
        parser.exit(2, "Unable to read CTProbe saved variables.\n")
    report = compare(db, args.client, build)
    print(json.dumps(report, sort_keys=True))
    return int(report["status"] != "compared")


if __name__ == "__main__":
    raise SystemExit(main())
