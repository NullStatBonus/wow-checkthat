#!/usr/bin/env python3
"""Report which unresolved inventory entries a pinned offline addon test reaches."""
import argparse
import csv
import json
import re
import sys
from pathlib import Path

import ct

CLIENTS = ("era", "forever")
OWNERS = {"addon", "stock", "dependency", "test", "unknown"}
PHASES = {"load", "call", "simulator", "registration", "registration-refused", "injected"}
SYMBOL = re.compile(r"[A-Za-z_][A-Za-z0-9_.]*")
CODE_PATH = re.compile(r"(?:[A-Za-z0-9_ .-]+/)*[A-Za-z0-9_ .-]+\.(?:lua|xml)", re.IGNORECASE)


def client_build(client):
    return json.loads((Path(ct.ROOT) / "tools" / "clients" / f"{client}.json").read_text(encoding="utf-8"))["build"]


def csv_rows(directory, client, kind, required):
    with (directory / f"{client}-{kind}.csv").open(encoding="utf-8", newline="") as stream:
        reader = csv.DictReader(stream, strict=True)
        fields = reader.fieldnames or []
        if not set(required.split()) <= set(fields) or len(fields) != len(set(fields)):
            raise ValueError(f"invalid {client} {kind} columns")
        for row in reader:
            if None in row or None in row.values():
                raise ValueError(f"invalid {client} {kind} row")
            yield row


def candidates(directory, client, build, *, allow_empty=False):
    inventory = {}
    unresolved = {}
    for row in csv_rows(directory, client, "inventory", "client build category name class source deferredBy"):
        key = row["category"], row["name"]
        if row["client"] != client or row["build"] != build:
            raise ValueError(f"{client} inventory build or client mismatch")
        if (key in inventory or key[0] not in {"api", "cApi", "tableMethods", "widgetMethods"}
                or not all(key) or row["class"] not in {"modeled", "measured", "defaulted", "stub", "unknown"}
                or not row["source"]):
            raise ValueError(f"invalid {client} inventory entry")
        inventory[key] = row
        if (not row["deferredBy"] and row["class"] not in {"modeled", "measured"}
                and row["source"] != "client hook (nothing)"):
            unresolved[key] = row["source"]
    if not inventory:
        raise ValueError(f"empty {client} inventory")

    names = {}
    seen = set()
    for row in csv_rows(directory, client, "gap-evidence", "category name source verifiedAfterLoad"):
        key = row["category"], row["name"]
        if key in seen or unresolved.get(key) != row["source"]:
            raise ValueError(f"{client} gap evidence does not match inventory")
        seen.add(key)
        if row["verifiedAfterLoad"] or row["source"].startswith("verified stock error:"):
            continue
        name = f"widgetMethods.{key[1]}" if key[0] == "widgetMethods" else key[1]
        if not SYMBOL.fullmatch(name) or name in names:
            raise ValueError(f"invalid {client} runtime name")
        names[name] = True
    if seen != unresolved.keys():
        raise ValueError(f"incomplete {client} gap evidence")

    summary = json.loads((directory / f"{client}.json").read_text(encoding="utf-8"))["inventoryScope"]
    if len(names) != summary["gapWork"]["unresolved"]:
        raise ValueError(f"{client} unresolved total disagrees with inventory")
    active = set()
    seen.clear()
    for row in csv_rows(directory, client, "event-gap-evidence", "build name scope"):
        name, scope = row["name"], row["scope"]
        if (row["build"] != build or scope not in {"active", "deferred", "restricted"}
                or not SYMBOL.fullmatch(name) or name in seen or name in names):
            raise ValueError(f"invalid {client} event evidence")
        seen.add(name)
        if scope == "active":
            active.add(name)
            names[name] = True
    if active != set(summary["eventGaps"]["active"]):
        raise ValueError(f"incomplete {client} event evidence")
    # Inferred calls have a model but still need corroboration. Keep them outside the stub count.
    for (category, name), row in inventory.items():
        if row.get("modelScope") == "inferred" and not row["deferredBy"]:
            symbol = f"widgetMethods.{name}" if category == "widgetMethods" else name
            if row["class"] != "modeled" or not SYMBOL.fullmatch(symbol) or symbol in names:
                raise ValueError(f"invalid {client} inferred model")
            names[symbol] = True
    if not names and not allow_empty:
        raise ValueError(f"empty {client} trace targets")
    return dict(sorted(names.items()))


def observations(rows, names):
    if not isinstance(rows, list):
        raise ValueError("missing trace observations")
    first = {}
    reached = set()
    for row in rows:
        name, owner, phase = (row[key] for key in ("name", "owner", "phase"))
        event = row.get("event", "")
        if name not in names or owner not in OWNERS or phase not in PHASES or event and not SYMBOL.fullmatch(event):
            raise ValueError("invalid trace observation")
        item = {"name": name, "owner": owner, "phase": phase}
        via = row.get("via", "")
        if via:
            if owner != "stock" or via not in {"addon", "test", "dependency"}:
                raise ValueError("invalid stock caller")
            item["via"] = via
        if event:
            item["event"] = event
        mock = row.get("mock", "")
        if "mock" in row:
            if mock not in ("matched", "unmatched"):
                raise ValueError("invalid mock status")
            item["mock"] = mock
        file, line = row.get("file"), row.get("line")
        if (isinstance(file, str) and CODE_PATH.fullmatch(file)
                and not any(part in {".", ".."} for part in file.split("/"))):
            item["file"] = file
            if type(line) is int and line > 0:
                item["line"] = line
        first.setdefault((name, owner, phase, event, via, mock), item)
        if not mock and (via or owner) in {"addon", "stock"} and phase not in {"registration", "registration-refused", "injected"}:
            reached.add(name)
    return {"observed": [first[key] for key in sorted(first)], "missed": sorted(names.keys() - reached)}


def scope_feedback(client, build, observed):
    from ui_source import support_scope

    evidence = {}
    for item in observed:
        if item.get("mock") or (item.get("via") or item["owner"]) not in {"addon", "stock"}:
            continue
        name, phase = item["name"], item["phase"]
        if phase in {"injected", "registration-refused"}:
            continue
        if phase == "registration":
            kind = "listenerRegistration"
        elif phase == "simulator" and item.get("event") == name:
            kind = "simulatedDelivery"
        else:
            kind = "operationReached"
        evidence.setdefault(name, set()).add(kind)
    scope = support_scope(client, build, evidence)
    return sorted(
        ({"name": name, "scope": group, "evidence": sorted(evidence[name])}
         for group in ("required", "deferred", "excluded", "limited", "unreviewed")
         for name in scope[group]),
        key=lambda item: item["name"],
    )


def report(addon, inventory, client=None, *, tests=None, jobs=None, name=None, include_failed=False):
    clients = (client,) if client else CLIENTS
    builds = {cl: client_build(cl) for cl in clients}
    trace = {cl: candidates(inventory, cl, builds[cl]) for cl in clients}
    got = ct.addon_tests(addon, client=client, tests=tests, jobs=jobs, name=name, pin_ui_source=True,
                         fail_on_error=True, gap_trace=trace)
    results = got["results"]
    handled = got.get("handledErrors", {})
    if not include_failed and (any(not row["ok"] for row in results) or any(handled.values())):
        raise ValueError("addon tests failed")
    if ({row["client"] for row in results if row["name"]} != set(clients)
            or any(row["client"] not in builds for row in results)
            or any(errors and cl not in builds for cl, errors in handled.items())
            or got["builds"] != builds
            or any(got["uiSourceProviders"].get(cl, 0) <= 0 for cl in clients)
            or got["gapTrace"].keys() != builds.keys()):
        raise ValueError("missing or mismatched pinned test results")
    reports = {}
    for cl in clients:
        result = observations(got["gapTrace"][cl], trace[cl])
        reports[cl] = {"build": builds[cl], **result,
                       "scopeFeedback": scope_feedback(cl, builds[cl], result["observed"])}
        if include_failed:
            failed = [row for row in results if row["client"] == cl and not row["ok"]]
            failures = {"tests": sum(bool(row["name"]) for row in failed),
                        "runner": sum(not row["name"] for row in failed),
                        "handledErrors": len(handled.get(cl, []))}
            passed = not any(failures.values())
            reports[cl].update(passed=passed, failures=failures)
            if not passed:
                # Aggregated rows cannot establish which observations came from passing tests.
                reports[cl]["missed"] = sorted(trace[cl])
    return {"clients": reports}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("addon")
    parser.add_argument("--tests")
    parser.add_argument("--name", help="only test names containing this text")
    parser.add_argument("--client", choices=CLIENTS)
    parser.add_argument("--inventory", type=Path, default=Path("build/coverage-ui"))
    parser.add_argument("--jobs", type=int)
    parser.add_argument("--include-failed", action="store_true",
                        help="emit diagnostics for failed pinned tests and still exit nonzero")
    args = parser.parse_args(argv)
    try:
        ct.load_env()
        result = report(args.addon, args.inventory, args.client, tests=args.tests, jobs=args.jobs, name=args.name,
                        include_failed=args.include_failed)
    except (OSError, ValueError, KeyError, TypeError, csv.Error):
        print("Trace failed. Check pinned UI sources (ct setup --ui-source), coverage inventory, and addon tests.", file=sys.stderr)
        return 1
    print(json.dumps(result, separators=(",", ":"), sort_keys=True))
    return int(any(not row.get("passed", True) for row in result["clients"].values()))


if __name__ == "__main__":
    sys.exit(main())
