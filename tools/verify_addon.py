"""Join the two-client offline and live checks without exporting player records."""
from collections import Counter
import json
import math
import os
import re
import sys
import tempfile

import corpus_scan
import ct

REPORT_FORMAT = 20
# Reviewed 71542 and 71619 census refreshes retained the exact 71427 GameRule enum and fixtures.
# Only offline model-only pilot verification can accept this provenance.
ARCHIVED_PILOT_BUILDS = {"forever": dict(census="1.60.1.71619", values="1.60.1.71427", gaps="1.60.1.71427")}


def writer_version(value):
    return value if isinstance(value, str) and re.fullmatch(r"[0-9]{1,5}(?:[.][0-9]{1,5}){2}", value) else "unknown"


def attempt_writer(attempt):
    """The version that both opened and finished an attempt: unknown without provenance, mixed across versions."""
    rev = attempt.get("formatRev")
    if not ct.is_num(rev) or rev < 10:  # an older CheckThat finished it and wrote no finishedWriter
        return "unknown"
    start = writer_version(attempt.get("writerVersion"))
    return joint_writer([start, writer_version(attempt.get("finishedWriter", attempt.get("writerVersion")))])


def joint_writer(writers):
    if "unknown" in writers:
        return "unknown"
    return writers[0] if len(set(writers)) == 1 else "mixed"


def covered(attempt):
    rev = attempt.get("formatRev")
    return ct.is_num(rev) and rev >= 10 and "errorCoverage" not in attempt


def approximate_calls(calls):
    return any(c.get("nearest") or c.get("redacted") for c in calls.values())


def current_calls(calls):
    """Every recorded answer must have one method and one current build attribution."""
    return isinstance(calls, dict) and all(
        isinstance(api, str) and api and isinstance(c, dict)
        and c.keys() <= {"exact", "derived", "nearest", "current", "unknown", "stale", "redacted"}
        and all(type(n) is int and n >= 0 for n in c.values())
        and c.get("redacted", 0) <= c.get("current", 0)
        and not c.get("unknown") and not c.get("stale")
        and 0 < c.get("current", 0) == c.get("exact", 0) + c.get("derived", 0) + c.get("nearest", 0)
        for api, c in calls.items())


def supported_trace(trace):
    """Controls and seeded failures must not depend on unsupported answers."""
    if not isinstance(trace, dict) or trace.keys() - {"measuredCalls"}:
        return False
    calls = trace.get("measuredCalls", {})
    return current_calls(calls) and not approximate_calls(calls)


def step_observations(runs, plan, digest, version, flavor, steps, unresolved):
    """Explain unresolved checks without copying player data or deciding eligibility."""
    observations = {sid: [] for sid in unresolved}
    for _, run in sorted(runs.items()):
        if (run.get("client"), run.get("addon"), run.get("planTitle")) != (flavor, plan["addon"], plan["title"]):
            continue
        complete = ct.finished(run, plan)
        for sid, rows in observations.items():
            rec = run.get("steps", {}).get(sid)
            if not rec:
                continue
            attempt = (rec.get("attempts") or [{}])[-1]
            build = attempt.get("build", run.get("build"))
            revision = run.get("revision")
            verdict = rec.get("verdict")
            category = steps[sid]
            selected = None
            if verdict == "deselected":
                selected = False
            elif run.get("cat", {}).get(sid) == category and "selected" in run:
                selected = run["selected"].get(category) is True
            rows.append(dict(
                category=category, selected=selected, finished=complete,
                revision=revision if type(revision) is int and revision >= 0 else None,
                build=build if isinstance(build, str) and re.fullmatch(r"[0-9]+(?:[.][0-9]+){0,3}", build) else None,
                verdict=verdict if verdict in ("pending", "pass", "partial", "fail", "skip", "unverified",
                                               "deselected", "inapplicable") else "unknown",
                retry=ct.awaiting_retry(rec), samePlan=run.get("planDigest") == digest,
                sameVersion=run.get("targetVersion") == version))
    return observations


def verified_results(got, cases):
    # An additional empty test cannot stand in for a scenario with required assertions.
    checked = {(c["client"], c["scenario"]) for c in cases if c["status"] == "verified"}
    return [r for r in got["results"] if (r["client"], r.get("scenario")) in checked]


def handoff_build(probe, census):
    observed = probe.get("sessionBuild") or probe.get("build") or census
    return observed, ct._value_build(observed) < ct._value_build(census)


def cards_without_evidence(plan):
    return [step["id"] for section in plan["sections"] for step in section["steps"]
            if not ct.required_assertion_indices(step)]


def diagnostic_steps(checks, linked):
    """Only request checks when each assumption has a verified scenario and a card."""
    defaults = ("chosenDefaults", "typedDefaults")
    if any(not supported_trace({k: v for k, v in row.get("fidelity", {}).items() if k not in defaults})
           for row in linked):
        return set()
    steps = set()
    for kind in defaults:
        missing = set(checks.get(kind, []))
        for row in linked:
            values = row.get("fidelity", {}).get(kind, [])
            if values and row.get("predicts"):
                missing.difference_update(values)
                steps.update(row["predicts"])
        if missing:
            return set()
    return steps


def assess(plan, version, required, got, seeds, builds, probes, runs, *, replay=True, unreadable=0, conflicts=0,
           strict=(), blocks=None, seed_ok=True, pins=None, diagnostic=None, controls=None,
           faults=None, fault_results=None, clients=None, require_writer=None, require_coverage=False):
    if clients is not None and (not clients or set(clients) - ct.CLIENT_ALIAS.keys()):
        raise ValueError("expected at least one supported client")
    cases = ct.scenario_report(got, required)
    defaults_only = set()
    confidence = ct.confidence_report(got, defaults_only=defaults_only)
    if diagnostic is not None:
        diagnostic.clear()
    predictions = ct.test_predictions({"results": verified_results(got, cases)})
    unsupported = set(cards_without_evidence(plan))
    seed_checks = {cl: corpus_scan.complete_seeds(seeds[cl]) for cl in ct.CLIENT_ALIAS}
    report = dict(format=REPORT_FORMAT, addon=plan["addon"], version=version, planDigest=ct.encode(plan).split("!")[2],
                  replayPassed=replay, unreadableRevisions=unreadable, conflictingRevisions=conflicts,
                  strictFailures=len(strict), seededControlsPassed=seed_ok and all(seed_checks.values()), clients={})
    for cl, flavor in ct.CLIENT_ALIAS.items():
        if clients is not None and cl not in clients:
            continue
        steps = {s["id"]: s.get("category", section["id"]) for section in plan["sections"] for s in section["steps"]
                 if not s.get("clients") or flavor in s["clients"]}
        scenarios = [c for c in cases if c["client"] == cl]
        blocked = [c["scenario"] for c in scenarios if c["status"] != "verified"]
        verified = len(scenarios) - len(blocked)
        conditional = [c["scenario"] for c in scenarios if c["status"] == "verified"
                       and not supported_trace(c.get("fidelity", {}))]
        block = (blocks or {}).get(cl)
        measured = {api: Counter(counts) for api, counts in got["measuredCalls"][cl].items()}
        if block:
            for api, counts in block["measuredCalls"].items():
                measured.setdefault(api, Counter()).update(counts)
        checks = confidence[cl]
        seed = seeds[cl]
        provenance = builds[cl]
        build = provenance["census"]
        probe = probes.get(cl, {"status": "missing"})
        predicted = predictions.get(flavor, {})
        missing = [sid for sid in steps if sid not in predicted]
        extra = sorted(set(predicted) - set(steps))
        strict_count = sum(f.startswith(cl + ":") for f in strict)
        offline = bool(replay and seed_ok and not strict_count and verified == len(scenarios) > 0
                       and not approximate_calls(measured)
                       and seed_checks[cl]
                       and build and seed["build"] == got["builds"].get(cl) == build
                       and steps and unsupported.isdisjoint(steps) and not missing and not extra
                       and all(p["predicted"] == "pass" for p in predicted.values())
                       and (block is None or (block["passed"] == block["total"] > 0
                                             and block["build"] == build and ct.toc_client(block["interface"] or 0) == cl
                                             and block["confidence"]["level"] == "HIGH")))
        if pins is not None:
            offline = (offline and seed.get("source") == "enabled"
                       and ct._pos(checks.get("uiSourceProviders"))
                       and ct._pos(seed["confidence"].get("uiSourceProviders"))
                       and (block is None or ct._pos(block["confidence"].get("uiSourceProviders"))))
        offline = offline and not (block and block["confidence"].get("mockAnswers"))
        if faults is not None:
            expected = {name: fault["scenario"] for name, fault in faults.items() if cl in fault["clients"]}
            observed_faults = (fault_results or {}).get(cl, {})
            offline = offline and observed_faults == dict.fromkeys(expected, "detected")
        if (diagnostic is not None and offline and cl in defaults_only
                and (controls is None or corpus_scan.complete_row_controls(controls.get(cl), diagnostic=True))):
            targets = diagnostic_steps(checks, verified_results(got, scenarios))
            if targets:
                diagnostic[cl] = targets
        # A matched author mock can test addon logic. It cannot establish a client answer.
        offline = (offline and checks["level"] == "HIGH" and not conditional
                   and (controls is None or corpus_scan.complete_row_controls(controls.get(cl))))
        pending_by_run = {}
        evidence = ct.drift_evidence({flavor: predicted}, runs, plan, version, {cl: build}, pending_by_run=pending_by_run)
        states = {sid: [] for sid in steps}
        matched = Counter()
        attempts = {}  # run -> step -> the attempt that drift_evidence matched
        for row in evidence["rows"]:
            states.setdefault(row["step"], []).append(row["status"])
            if row["status"] == "matched" and row["step"] in steps:
                matched[row["run"]] += 1
                tried = runs[row["run"]]["steps"][row["step"]].get("attempts") or []
                attempts.setdefault(row["run"], {})[row["step"]] = next((a for a in reversed(tried) if a.get("verdict")), {})
        writers = sorted({writer_version(runs[rid].get("writerVersion"))
                          for rid, count in matched.items() if count == len(steps)})
        attempt_writers = sorted({joint_writer([attempt_writer(a) for a in attempts[rid].values()])
                                  for rid, count in matched.items() if count == len(steps)})
        failures = []
        if require_writer and require_writer not in attempt_writers:
            failures.append(f"no finished run has every matched attempt written by CheckThat {require_writer}")
        if require_coverage:
            weak = sorted({sid for found in attempts.values() for sid, a in found.items() if not covered(a)})
            if weak:
                failures.append("matched attempts without confirmed Lua error coverage: " + ", ".join(weak))
        step_conflicts = {sid for sid in steps if any(ct.evidence_conflict(s) for s in states[sid])}
        unresolved = [sid for sid in steps if "matched" not in states[sid] or sid in step_conflicts]
        categories = list(dict.fromkeys(steps[sid] for sid in unresolved))
        # When the probe is newer than the simulator, use its build only for handoff advice.
        observed, older = handoff_build(probe, build)
        probe_evidence = evidence if observed == build else ct.drift_evidence(
            {flavor: predicted}, runs, plan, version, {cl: observed}, pending_by_run=None if older else pending_by_run)
        pending = evidence if older else probe_evidence
        open_passes = {}
        sources = {build: evidence}
        if not older:
            sources[observed] = pending
        for revision, source in sources.items():
            for row in source["rows"]:
                if row["status"] == "open-matched":
                    open_passes.setdefault((revision, row["run"]), set()).add(row["step"])
        waiting = set().union(*open_passes.values())
        finished = {r["step"] for r in pending["rows"] if r["status"] == "matched"}
        # Probe-build conflicts inform the handoff without changing census-build evidence.
        probe_conflicts = {}
        if observed != build:
            for row in probe_evidence["rows"]:
                if ct.evidence_conflict(row["status"]):
                    probe_conflicts.setdefault(row["step"], set()).add(row["status"])
        disputed = step_conflicts if older else step_conflicts | probe_conflicts.keys()
        calibration = [sid for sid in unresolved if sid in finished and sid not in disputed]
        retry = {r["step"] for source in (evidence, pending) for r in source["rows"]
                 if r["status"].startswith("open-") and ct.evidence_conflict(r["status"])}
        unfinished = set().union(*pending_by_run.values())
        needed = set(unresolved) - finished - {sid for sid in step_conflicts if "matched" in states[sid]}
        remaining = (needed & unfinished) - waiting
        # Complementary open passes cannot finish a run on either character.
        if waiting & unfinished & needed and not retry:
            choices = [cards for key, cards in pending_by_run.items()
                       if cards <= needed and needed <= open_passes.get(key, set()) | cards]
            if choices:
                remaining = min(choices, key=lambda cards: (len(cards), sorted(cards)))
        resume = [sid for sid in unresolved if sid in remaining]
        pending_end = [] if retry or resume else [sid for sid in unresolved if sid in waiting and sid not in disputed and sid not in finished]
        current = bool(build and all(v == build for v in provenance.values()))
        attributed = current_calls(got["measuredCalls"][cl]) and (block is None or current_calls(block["measuredCalls"]))
        live = (current and attributed and not unreadable and not conflicts and probe["status"] == "matched"
                and "sessionBuild" not in probe and probe.get("build") == build
                and evidence["complete"] and not unresolved and not failures)
        observations = step_observations(runs, plan, report["planDigest"], version, flavor, steps, unresolved)
        workflow = dict(executed=sum(c["status"] in ("failed", "unverified", "verified") for c in scenarios),
                        checked=verified, conditional=conditional, blocked=blocked,
                        matchedSteps=len(steps) - len(unresolved),
                        corroboratedSteps=len(steps) if offline and live else 0)
        if controls is not None:
            workflow["controls"] = controls.get(cl, {})
        if faults is not None:
            workflow["authorFaults"] = {k: observed_faults.get(k, "missing") for k in expected}
            workflow["scenariosWithoutAuthorFaults"] = sorted(set(required[cl]) - set(expected.values()))
        report["clients"][cl] = dict(workflow=workflow, observations=observations, scenarios=scenarios, required=len(scenarios), exercised=verified,
                                     confidence=checks, strictFailures=strict_count, measuredCalls=measured, seeds=seed, builds=provenance,
                                     alignedBuilds=current, attributedCalls=attributed, probe=probe, evidence=states, unresolved=unresolved,
                                     completeRunWriters=writers, completeAttemptWriters=attempt_writers, categories=categories, pendingSteps=resume, pendingEnd=pending_end, pendingCalibration=calibration,
                                     openConflicts=sorted(retry), unlinked=missing, unknownSteps=extra, offlineBlock=block,
                                     offlinePassed=offline, verified=offline and live)
        if failures:
            report["clients"][cl]["requirementFailures"] = failures
        if observed != build:
            report["clients"][cl]["probeConflicts"] = {
                sid: sorted(statuses) for sid, statuses in probe_conflicts.items()}
        if pins is not None:
            report["clients"][cl]["uiSourcePin"] = pins[cl]
    for key in ("offlinePassed", "verified"):
        report[key] = all(c[key] for c in report["clients"].values())
    return report


# Inputs consumed by the level 9 calibration replays on both clients. Only
# multi-session replays can choose between multiple character observations.
CALIBRATION_FIELDS = {
    "S2": ("item1", "item1Old", "name1", "numTabs", "tabs"),
    "S3": ("numTabs", "specs"), "S5": ("numTabs", "tabs"),
    "U12": ("channelList", "channels", "currencies", "lines", "skillLines"),
    "M5": ("bit", "snippets", "types", "hugeInt"),
    "I14": (), "I17": ("open", "closed"),
    "W22": ("open",), "P9": ("events",),
    "S4": ("specs", "trees", "treeIDs"), "S6": (), "S13": ("hashes",),
    "C1": ("rows", "types", "categories"),
    "C2": ("GetMacroIcons", "GetMacroItemIcons", "GetLooseMacroIcons", "GetLooseMacroItemIcons", "numIcons"),
    "C3": ("rows", "flags", "returns"), "C4": ("closedInfoFrames", "notBitfield", "unknown"),
    "P7": ("tick", "missingFile", "lowerCaseChannel"),
    "C5": ("rows", "numBindings", "currentSet", "clicks", "modified"),
    **ct.REQUIRED_SCENES,
    "C6": ("(empty)", "BUTTON3"), "H3": ("a", "b"), "H5": ("record", "load"),
    "H1": ("addonLoaded", "exists", "types"), "H2": ("fields",), "H7": ("addonLoaded", "fields"),
    "H4": ("absent", "addons", "invented"),
    "H6": ("unknownRegistered", "lowerRegistered"), "I4": ("answers", "events", "request"),
    "H9": ("info", "exists", "enable", "deps", "index"),
    "H10": ("early", "now", "set1", "pcallError", "xpcallError", "nonFunction", "restore"),
    "H12": ("meta", "secrets", "gamePad", "createSecureDelegate", "issecretvalue"),
    "I6": ("items",),
    **ct.PROFILE_SCENES,
    "I9": ("ready", "opened", "order"),
    "I10": ("pickup1", "putdownEmpty"),
    "I12": ("azerite", "engraving", "equipmentSets", "lootHistory", "lossOfControl", "mounts", "mythicPlus", "scenario", "toys"),
    "I15": ("cvars", "enemy", "friendly", "size"),
    "I16": ("month", "dayEvents", "petSources", "petTypes", "numPets"),
    "I19": ("bow", "gun", "mace", "potion", "sword", "wand"),
    "I20": ("samples",),
    "U1": ("stats",), "U2": ("defense",), "U3": ("xp", "xpMax", "exhaustion"),
    "U4": ("health", "healthMax", "power", "powerMax", "powerType"),
    "U10": ("buff",),
    "U11": ("raid", "dungeon", "legacyRaid", "instanceInfo"),
    "U13": ("max", "forExpansion", "levelTable"),
    "U14": ("lootMethod", "inGroup", "inRaid", "members"),
    "U7": ("1", "2"), "U8": ("succeeded",),
    "U9": ("itemIDByGUID", "itemIDByBadGUID"),
    "M1": ("calendarFields", "localGameTime"),
    "M3": ("byType", "yesIds", "returnTypes", "invalid", "nilArg"),
    "M4": ("rules", "invalid"),
    "M6": ("positional", "positionalWidth", "nilArg", "badSpec"),
    "M7": ("clampStrings", "lerpNil", "roundString", "tIndexOfMissing", "wipeNil", "secureCallFunctionError"),
    "M8": ("abbreviate", "abbreviateLarge", "breakUp", "ambiguate", "globals"),
    "M11": ("compress", "functions", "levels", "methods", "serialize"),
    "M12": ("functions", "known", "knownId", "knownNil", "knownZero"),
    "M13": ("cities", "bestMapInfo", "bestMapNilUnit", "bestMapNoUnit"),
    "M15": ("GetMastery", "GetNumBindings", "UnitArmor(player)", "IsInInstance", "BNGetNumFriends"),
    "M17": ("atlases", "nilArg", "emptyArg", "numberArg"),
    "M16": ("calls", "events", "registered"),
    "S1": ("actionOld", "actionNew", "spellOld", "spellNew", "itemOld", "itemNew", "item6948"),
    "S8": ("numSpecGroupsC", "numSpecGroups", "activeSpecGroupC", "activeSpecGroup",
           "numTalentGroups", "activeTalentGroup"),
    "S11": ("unknown", "unknownHidden", "unknownBank", "autoAttack", "isKnown"),
    "T3": ("gear", "bags", "aura", "spells"),
    "T1": ("atOnce", "later"),
    "T2": ("uncachedItemId", "uncachedLink"), "T4": ("setHyperlink", "refresh"),
    "W1": ("frame", "texture", "fontString"),
    "W6": ("ReputationFrame",), "W7": ("samples",), "W9": ("events",),
    "W10": ("layouts",),
    "W11": ("button", "buttonPanel", "editBox", "editBoxInput", "itemButton", "itemButtonTemplate"),
    "W12": ("templates",), "W13": ("frames",), "W15": ("dropdown", "sliders"),
    "W16": ("events", "findVisible"), "W17": ("hover",), "W18": ("open",),
    "W19": ("protected",), "W21": ("childName", "parentName", "hasParent", "id", "order"),
    "W23": ("types",), "W24": ("before", "afterShow", "afterHide"),
}


def calibration_groups(client):
    return {name: fields for name, fields in CALIBRATION_FIELDS.items()
            if (client == "forever" and name != "S5")
            or (client == "era" and name not in ("M3", "M4", "I14", "I17", "S4", "S6", "S13"))}


def rule_gap(data, build, rules, functions, *, archived=False):
    """M4 retains the first result. Only compare it with the same build and argument."""
    invalid = data.get("invalid")
    for field in ("active", "float"):
        control = invalid.get(field) if isinstance(invalid, dict) else None
        if not isinstance(control, dict) or not isinstance(control.get("err"), str) or not control["err"]:
            return "missing"
    rows = data["rules"]
    if (not isinstance(rows, dict) or type(data.get("n")) is not int or data["n"] != len(rows)
            or (rules is not None and rows.keys() != rules.keys())
            or ("preservesFalse" in data and data["preservesFalse"] is not True)):
        return "missing"
    for name, row in rows.items():
        if not isinstance(row, dict):
            return "missing"
        for field, api in (("active", "IsGameRuleActive"), ("float", "GetGameRuleAsFloat")):
            value = row.get(field)
            if field == "active":
                # Only historical diagnostics may tolerate the old false/error encoding.
                if (archived and build in ("1.60.1.71309", "1.60.1.71346") and "preservesFalse" not in data
                        and isinstance(value, dict) and value.keys() == {"err"} and value["err"] is True):
                    continue
                if type(value) is not bool:
                    return "missing"
            elif type(value) is not int and (type(value) is not float or not math.isfinite(value)):
                return "missing"
            if rules is None or not functions:
                continue
            sample = functions.get("C_GameRules." + api, {}).get(str(rules[name]))
            if not isinstance(sample, dict) or sample.get("build") != build:
                continue
            if not valid_value(sample) or sample["n"] != 1:
                return "missing"
            values = sample["v"]
            first = values.get("1") if isinstance(values, dict) else values[0] if values else None
            if first != value or isinstance(first, bool) != isinstance(value, bool):
                return "mismatch"


def item_cache_gap(data, client):
    """I4 records return arity and relative callback timing, not request latency."""
    events, answers = data["events"], data["answers"]
    if not isinstance(events, list) or len(events) < 2 or not isinstance(answers, dict):
        return "missing"
    for row in events:
        if (not isinstance(row, dict) or not isinstance(row.get("event"), str) or not row["event"]
                or type(row.get("success")) is not bool or type(row.get("time")) not in (int, float)
                or not 0 <= row["time"] < math.inf):
            return "missing"
    if (len(events) != 2 or [row["event"] for row in events] != ["ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED"]
            or any(row["success"] for row in events) or events[0]["time"] != events[1]["time"]):
        return "mismatch"
    calls = [(data["request"], False)]
    for key in ("big", "zero", "negative", "link", "text", "nilId"):
        result = answers.get(key)
        if not isinstance(result, dict):
            return "missing"
        if key == "nilId":
            for name in ("info", "instant"):
                error = result.get(name)
                if not isinstance(error, dict) or set(error) != {"err"} or not isinstance(error["err"], str) or not error["err"]:
                    return "missing"
                if "Usage" not in error["err"]:
                    return "mismatch"
            continue
        for name in ("info", "instant", "globalInfo", "globalInstant"):
            calls.append((result.get(name), client == "forever" and name.startswith("global")))
    for call, absent in calls:
        missing = isinstance(call, dict) and set(call) == {"missing"} and call["missing"] is True
        if not missing and (not valid_value(call) or "missing" in call):
            return "missing"
        if absent != missing or not missing and call["n"] != 0:
            return "mismatch"


def calibration_difference(actual, expected):
    """Check the fields used by a replay. Preserve Lua's distinction between false and zero."""
    if isinstance(expected, dict):
        if not isinstance(actual, dict):
            return "missing"
        for key, value in expected.items():
            issue = calibration_difference(actual.get(key), value)
            if issue:
                return issue
    elif isinstance(expected, list):
        if not isinstance(actual, list) or len(actual) < len(expected):
            return "missing"
        if len(actual) != len(expected):
            return "mismatch"
        for item, value in zip(actual, expected):
            issue = calibration_difference(item, value)
            if issue:
                return issue
    elif type(expected) in (int, float):
        if type(actual) not in (int, float) or (type(actual) is float and not math.isfinite(actual)):
            return "missing"
        # Only the three fractional W6 comparisons allow rounding in the Lua replay.
        if actual != expected and (type(expected) is int or not expected - 0.001 < actual < expected + 0.001):
            return "mismatch"
    elif type(actual) is not type(expected):
        return "missing"
    elif actual != expected:
        return "mismatch"


def complete_loot_window(data):
    order = data["order"]
    if not isinstance(order, list) or len(order) < 3 or not all(isinstance(row, dict) for row in order):
        return False
    if order[-1].get("event") != "LOOT_CLOSED" or any(
            row.get("event") not in ("LOOT_SLOT_CLEARED", "LOOT_SLOT_CHANGED") for row in order[2:-1]):
        return False
    for phase, row in zip(("ready", "opened"), order):
        snapshot = data[phase]
        if (not isinstance(snapshot, dict) or row.get("event") != "LOOT_" + phase.upper()
                or "args" not in snapshot or row.get("args") != snapshot["args"]
                or "num" not in snapshot or row.get("numLoot") != snapshot["num"]):
            return False
    return True


def demand_load_gap(data, client):
    # H4 partitions 38 stock names. Replay verifies the identities and each
    # observed result against the pinned client, including skipped talent UI.
    addons, absent, skipped = data["addons"], data["absent"], data.get("skipped")
    if not isinstance(addons, dict) or not isinstance(absent, list) or not isinstance(skipped, list):
        return "missing"
    names = [*addons, *absent, *skipped]
    if (len(names) != 38 or not all(isinstance(name, str) and name.startswith("Blizzard_") for name in names)
            or len(set(names)) != len(names)
            or skipped != (["Blizzard_ClassTalentUI", "Blizzard_TalentUI"] if client == "forever" else [])):
        return "missing"
    for row in addons.values():
        if not isinstance(row, dict):
            return "missing"
        for field, arity in (("lod", 1), ("loadedBefore", 2), ("load", 2), ("loadedAfter", 2)):
            result = row.get(field)
            if (not isinstance(result, dict) or type(result.get("n")) is not int
                    or result["n"] != arity or "err" in result or "missing" in result):
                return "missing"
            values = result.get("v")
            if not isinstance(values, list) or not values or type(values[0]) is not bool:
                return "missing"
            if field == "load":
                # A successful second return is nil, absent from the saved list.
                if values[0]:
                    if len(values) != 1:
                        return "missing"
                elif len(values) != 2 or not isinstance(values[1], str) or not values[1]:
                    return "missing"
            elif len(values) != arity or any(type(value) is not bool for value in values):
                return "missing"
        if row["load"]["v"][0] and row["loadedAfter"]["v"] != [True, True]:
            return "mismatch"
    return calibration_difference(data["invented"], dict(n=2, v=[False, "MISSING"]))


def reload_gap(group, data):
    # Each character has an independent counter. The sessions need not be consecutive.
    now = data.get("depACounterNow" if group == "H3" else "counterNow")
    if type(now) is not int or now < 1:
        return "missing"
    order = ["file", "ADDON_LOADED"]
    loaded = dict(n=2, v=[True, True])
    counters = dict(db="table", counterBefore=now - 1, counterAfter=now)
    if group == "H3":
        dep = dict(depACounter=now, depADb="table", depAGlobal="table")
        expected = dict(loaded=True, depADb="table", depBDbLast=dict(depACounter=now),
                        depALoaded=loaded, depBLoaded=loaded,
                        a=dict(fileScope=dict(db="nil"), order=order, addonLoaded=counters),
                        b=dict(fileScope=dict(dep, depAAddonLoadedSeen=True), order=order,
                               addonLoaded=dict(dep, ownDb="table", previousSession=dict(depACounter=now - 1))))
    else:
        expected = dict(loaded=True, globalBefore="nil", dbNow="table", loadedAfter=loaded,
                        loadedBefore=dict(n=2, v=[False, False]), lod=dict(n=1, v=[True]), load=dict(n=2, v=[True]),
                        record=dict(order=order, fileScope=dict(db="nil", loggedIn=True),
                                    ADDON_LOADED=dict(counters, loggedIn=True)))
    return calibration_difference(data, expected)


def scroll_gap(panel, client):
    # Only the W6 viewport reproduced in test_level9_scroll_calibration.lua.
    if client == "era":
        return calibration_difference(panel, dict(fauxOffsetFn=True, scrollFrames=[dict(height=354, range=0, offset=0)]))
    boxes = panel.get("boxes") if isinstance(panel, dict) else None
    if not isinstance(boxes, list) or len(boxes) != 1 or not isinstance(boxes[0], dict):
        return "missing"
    # Camelot ReputationFrame.xml template heights and ReputationFrame.lua
    # padding and spacing. Legacy captures only support one known layout.
    kinds = boxes[0].get("rowKinds", "HEEEE")
    heights = {"H": 28, "S": 22, "E": 30}
    if not isinstance(kinds, str) or not 1 <= len(kinds) <= 500 or set(kinds) - heights.keys():
        return "missing"
    edge, visible = 10, 0
    for kind in kinds:
        if edge < 409:
            visible += 1
        edge += heights[kind] + 3
    extent = edge - 3 + 10
    box = dict(depth=1, viewKind="extent", dataProviderSize=len(kinds), GetFrameCount=visible,
               frames=dict(total=visible, shown=visible), GetUpperPadding=10, GetLowerPadding=10,
               GetScrollPercentage=0, GetHeight=409, GetVisibleExtent=409, GetWidth=363.0,
               GetDerivedExtent=float(extent), GetVisibleExtentPercentage=409 / extent,
               GetPanExtent=heights[kinds[0]] + 3, GetDerivedScrollRange=max(0, extent - 409),
               HasScrollableExtent=extent > 409)
    return calibration_difference(panel, dict(boxes=[box]))


def widget_gap(types, client):
    if not isinstance(types, dict):
        return "missing"
    regions = ("Texture", "FontString", "Line")
    frames = ("Frame", "Button", "CheckButton", "ColorSelect", "Cooldown", "EditBox",
              "MessageFrame", "ScrollFrame", "SimpleHTML", "Slider", "StatusBar")
    for kind in frames + regions:
        widget = types.get(kind)
        getters = widget.get("getters") if isinstance(widget, dict) else None
        # CTProbe compact encodes zero results as [] and a single nil as {isNil=true}.
        expected = dict(GetName=dict(isNil=True), GetParentKey=dict(isNil=True),
                        GetLeft=[], GetRight=[], GetTop=[], GetBottom=[],
                        CanChangeProtectedState=True, IsProtected=[False, False])
        required = ["GetPointByName", "GetScript", "HasScript", "IsObjectType"]
        if kind in frames:
            expected["GetBoundsRect"] = [0, 0, 0, 0]
            required.extend(("GetAttribute", "IsEventRegistered"))
        if client == "forever":
            required.append("GetInheritableForbiddenAspects")
        issue = calibration_difference(getters, expected)
        if issue:
            return issue
        for name in required:
            row = getters.get(name)
            if not isinstance(row, dict) or not isinstance(row.get("err"), str) or not row["err"]:
                return "missing"


def positive_ids(ids):
    return (isinstance(ids, list) and len(ids) > 0
            and all(type(value) is int and value > 0 for value in ids)
            and len(set(ids)) == len(ids))


def tree_node_lists(data):
    if not isinstance(data, dict):
        return {}
    specs, ids, trees = (data.get(key) for key in ("specs", "treeIDs", "trees"))
    if (not positive_ids(ids) or not isinstance(specs, list) or not 1 <= len(specs) <= 5
            or not isinstance(trees, list) or len(trees) != len(ids)):
        return {}
    if (any(not isinstance(row, dict) or "err" in row for row in specs)
            or not positive_ids([row.get("specID") for row in specs])):
        return {}
    spec_trees = [row.get("treeID") for row in specs]
    if (any(type(tree) is not int or tree <= 0 for tree in spec_trees)
            or list(dict.fromkeys(spec_trees)) != ids):
        return {}
    nodes = {}
    for tree, row in zip(ids, trees):
        if (not isinstance(row, dict) or type(row.get("treeID")) is not int or row["treeID"] != tree
                or type(row.get("nodeCount")) is not int):
            return {}
        result = row.get("nodeList")
        if (not isinstance(result, dict) or "err" in result or type(result.get("n")) is not int
                or result["n"] != 1 or not isinstance(result.get("v"), list) or len(result["v"]) != 1):
            return {}
        node_ids = result["v"][0]
        if not positive_ids(node_ids) or row["nodeCount"] != len(node_ids):
            return {}
        nodes[tree] = node_ids
    return nodes


def tree_hashes(data):
    if type(data.get("classID")) is not int or data["classID"] <= 0:
        return {}
    hashes = data.get("hashes")
    if not isinstance(hashes, list) or not hashes:
        return {}
    out = {}
    for row in hashes:
        if (not isinstance(row, dict) or row.get("ok") is not True or row.get("type") != "table"
                or type(row.get("treeID")) is not int or row["treeID"] <= 0 or row["treeID"] in out):
            return {}
        bytes_ = row.get("v")
        if (not isinstance(bytes_, list) or len(bytes_) != 16
                or any(type(byte) is not int or not 0 <= byte <= 255 for byte in bytes_)):
            return {}
        out[row["treeID"]] = bytes_
    return out


def selection_gap(rows, client, build):
    """One set of selection outputs per build and independently recorded input."""
    seen = {}
    for row in rows.values():
        for kind, scene in row["v"].items():
            if not isinstance(scene, dict) or type(scene.get("isPlayer")) is not bool:
                return "missing"
            inputs = [row.get("sourceBuild", build), kind, scene["isPlayer"]]
            for key in ("reaction", "targetReaction"):
                if key == "targetReaction" and key not in scene:
                    continue
                packed = scene.get(key)
                values = packed.get("v") if isinstance(packed, dict) else None
                if (not isinstance(values, list) or len(values) != 1 or type(values[0]) is not int
                        or not 1 <= values[0] <= 8 or type(packed.get("n")) is not int or packed["n"] != 1):
                    return "missing"
                inputs.append(values[0])
            result = {}
            for key in ("color", "colorExtended", "selectionType", "selectionTypeExtended"):
                packed = scene.get(key)
                if client == "era" and key.startswith("selectionType"):
                    if not isinstance(packed, dict) or packed.get("missing") is not True:
                        return "missing"
                    continue
                values = packed.get("v") if isinstance(packed, dict) else None
                size = 4 if key.startswith("color") else 1
                if (not isinstance(values, list) or len(values) != size or type(packed.get("n")) is not int
                        or packed["n"] != size):
                    return "missing"
                if size == 4 and any(type(x) not in (int, float) or not 0 <= x <= 1 for x in values):
                    return "missing"
                if size == 1 and type(values[0]) is not int:
                    return "missing"
                result[key] = values
            if seen.setdefault(tuple(inputs), result) != result:
                return "mismatch"


def public_chat_gap(rows):
    for row in rows.values():
        for kind, line in row["v"].items():
            if kind not in ("SAY", "YELL", "CHANNEL", "SYSTEM"):
                continue
            if not isinstance(line, dict):
                return "missing"
            links, colors = line.get("linkTypes"), line.get("colors")
            prefix = ["channel", "player"] if kind == "CHANNEL" else ["player"]
            if (not all(isinstance(line.get(k), str) and line[k] for k in ("shape", "timestampCvar", "timestampFormat"))
                    or not isinstance(links, list) or not all(isinstance(link, str) for link in links)
                    or (kind != "SYSTEM" and links[:len(prefix)] != prefix)
                    or not isinstance(colors, list) or type(line.get("colorCodes")) is not int
                    or line["colorCodes"] < len(colors)
                    or any(not isinstance(c, str) or not re.fullmatch(r"[0-9a-fA-F]{8}", c) for c in colors)):
                return "missing"


def gap_build(bundle, client, rules=None, functions=None, *, diagnose=False, issues=None):
    build = bundle["build"]
    gaps = bundle.get("gaps", {})
    current_trees, archived_trees = set(), set()
    archives = ct.FOREVER_REFRESH_BUILDS.get(build, ()) if client == "forever" else ()
    fresh_forever = bool(archives)
    verify_tree_pair = fresh_forever and "S4" in CALIBRATION_FIELDS and "S13" in CALIBRATION_FIELDS
    if verify_tree_pair:
        for row in gaps.get("S4", {}).values():
            source = row.get("sourceBuild", build)
            if source == build:
                current_trees.update(tree_node_lists(row.get("v")))
            elif source in archives:
                archived_trees.update(tree_node_lists(row.get("v")))

    def check(name, fields, rows, *, with_archives=False):
        fields += ct.PROFILE_EXTRAS.get((client, name), ())
        if name == "S3" and client == "era":
            fields += ("tabs",)
        if name == "M5" and client == "era" and rows:
            rows = {k: r for k, r in rows.items() if not (
                r.get("v") is None and r.get("err") == "integer overflow attempting to store 2147483648")}
        if name in ct.REQUIRED_SCENES and rows:
            if any(not isinstance(row.get("v"), dict) or not row["v"] for row in rows.values()):
                return "missing"
            if name == "U6":
                issue = selection_gap(rows, client, build)
                if issue:
                    return issue
            if name == "C7" and public_chat_gap(rows):
                return "missing"
            if name == "I13":
                # Every menu replays separately. Check its label against the observed counts.
                for row in rows.values():
                    for variant, menu in row["v"].items():
                        if not isinstance(menu, dict):
                            return "missing"
                        counts = [menu[k].get("count") for k in ("options", "available", "active")
                                  if isinstance(menu.get(k), dict)]
                        if len(counts) != 3 or any(type(n) is not int or n < 0 for n in counts):
                            return "missing"
                        options, available, active = counts
                        recorded = menu["options"].get("rows")
                        if (not isinstance(recorded, list) or len(recorded) != min(options, 6)
                                or any(not isinstance(r, dict) or type(r.get("gossipOptionID")) is not int for r in recorded)):
                            return "missing"
                        if variant != ("options" if options else "quests" if available or active else "empty"):
                            return "missing"
            return "missing" if ct.missing_scenes(client, name, rows.values()) else None
        if name == "I17" and rows:
            scenes = {}
            for row in rows.values():
                data = row.get("v")
                if not isinstance(data, dict) or not data:
                    return "missing"
                if "add" in data:
                    data = {"closed": data}
                if scenes.keys() & data.keys():
                    return "ambiguous"
                scenes.update(data)
            rows = {"combined": {"v": scenes}}
        if name == "W13" and rows:
            rows = {k: r for k, r in rows.items() if isinstance(r.get("v"), dict)
                    and r["v"].get("complete") is True and isinstance(r["v"].get("frames"), dict)}
            if len(rows) == 1:
                capture = next(iter(rows.values()))
                frames = capture["v"]["frames"]
                if not ct.valid_frame_scan(capture["v"], client, capture.get("sourceBuild", build)):
                    return "missing"
                expected = {"ActionButton1": "MainActionBarButtonContainer1", "ActionBarActionEventsFrame": None}
                if client == "forever":
                    source = capture.get("sourceBuild", build)
                    expected["BackpackTokenFrame"] = "UIParent" if source in (
                        "1.60.1.71427", "1.60.1.71542", "1.60.1.71619") else "ContainerFrame1"
                for key, parent in expected.items():
                    frame = frames.get(key)
                    if (not frame or frame.get("parent") != parent
                            or (parent and not isinstance(frames.get(parent), dict))
                            or (frame.get("root") is True) != (parent is None)):
                        return "missing"
        if name == "C1" and rows:
            rows = {k: r for k, r in rows.items() if isinstance(r.get("v"), dict) and "rows" in r["v"]}
        if name == "C2" and rows:
            rows = {k: r for k, r in rows.items() if isinstance(r.get("v"), dict) and all(
                isinstance(r["v"].get(api), dict) and isinstance(r["v"][api].get("chunks"), list)
                and r["v"][api]["chunks"] for api in ("GetMacroIcons", "GetMacroItemIcons"))}
        if name == "I10" and rows:
            # Older sessions captured default-cursor noise or a partial pickup only.
            rows = {k: r for k, r in rows.items() if isinstance(r.get("v"), dict) and "putdownEmpty" in r["v"]}
            if (any(not ct.item_moves_complete(r["v"], require_return=False) for r in rows.values())
                    or client == "forever" and not any(r["v"].get("putdownSame") for r in rows.values())):
                return "missing"
        if name == "U4" and client == "forever" and rows:
            rows = {k: r for k, r in rows.items() if not (
                r.get("v") is None and isinstance(r.get("err"), str) and "secret number value" in r["err"])}
        if not rows:
            return "missing"
        # Main and starter characters can both run these fixed queries. Compare typed
        # JSON so that true and 1 cannot hide a conflicting result.
        if fresh_forever and name in ("H1", "H2", "H7", "S1", "S11") and len(rows) > 1:
            if len({json.dumps(row.get("v"), sort_keys=True) for row in rows.values()}) != 1:
                return "ambiguous"
        elif (len(rows) > 1 and not (fresh_forever and name == "S13")
                and name not in ("W22", "S2", "S3", "S4", "S5", "U12", "I14", "C1", "C2", "C5", "H3",
                                 "H5", "H10", "I10", "I12", "U1", "U2", "U4", "U8", "U10", "W17", "W18")):
            return "ambiguous"
        tree_samples = {}
        for row in rows.values():
            data = row.get("v")
            if name == "S6":
                if not isinstance(data, list) or len(data) != 13 or any(
                        not isinstance(item, dict) or item.get("n") != 1 or not isinstance(item.get("v"), list)
                        or len(item["v"]) != 1 or type(item["v"][0]) is not int or item["v"][0] < 0
                        for item in data):
                    return "missing"
                continue
            if not isinstance(data, dict) or any(
                    not isinstance(data.get(field), (dict, list)) or not data[field] for field in fields):
                return "missing"
            if fresh_forever and row.get("sourceBuild", build) == build and name in ("S4", "S13"):
                if "err" in row:
                    return "missing"
                samples = tree_node_lists(data) if name == "S4" else tree_hashes(data)
                if not samples:
                    return "missing"
                if any(tree in tree_samples and tree_samples[tree] != sample for tree, sample in samples.items()):
                    return "mismatch"
                tree_samples.update(samples)
            if name in ("H1", "H2", "H7") and data.get("loaded") is not True:
                return "missing"
            if name == "H2" and not (isinstance(data.get("locale"), str) and data["locale"]):
                return "missing"
            if name == "H10" and (data.get("earlyLoaded") is not True or data.get("restored") is not True):
                return "missing"
            if name == "H12" and data.get("loggedIn") is not False:
                return "missing"
            if name == "I9" and row.get("sourceBuild", build) in ct.FOREVER_REFRESH_BUILDS and not complete_loot_window(data):
                return "missing"
            if fresh_forever and row.get("sourceBuild", build) == build:
                if name == "W12":
                    templates = data["templates"]
                    if (not isinstance(templates, dict) or type(data.get("count")) is not int
                            or data["count"] != len(templates)
                            or sum(isinstance(t, dict) and bool(t.get("err")) for t in templates.values()) != 53):
                        return "missing"
                if name == "I20" and (type(data.get("missing")) is not int or data["missing"] != 0
                                      or not isinstance(data["samples"], list) or len(data["samples"]) != 18):
                    return "missing"
                if name == "T3" and (not all(isinstance(data[k], dict) for k in fields)
                                     or len(data["gear"]) != 4 or len(data["bags"]) != 2
                                     or set(data["spells"]) != {"1459", "2061"}
                                     or set(data["aura"]) != {"unitAura", "unitBuff"}):
                    return "missing"
            if name == "W19":
                issue = calibration_difference(data["protected"], dict(n=2, v=[True, True]))
                if issue:
                    return issue
            if name == "W23":
                issue = widget_gap(data["types"], client)
                if issue:
                    return issue
            if name == "H4":
                issue = demand_load_gap(data, client)
                if issue:
                    return issue
            if name in ("H3", "H5"):
                issue = reload_gap(name, data)
                if issue:
                    return issue
            if name == "W6":
                issue = scroll_gap(data["ReputationFrame"], client)
                if issue:
                    return issue
            if name == "I4":
                issue = item_cache_gap(data, client)
                if issue:
                    return issue
            if name == "I6":
                if data.get("complete") is not True or not isinstance(data["items"], dict):
                    return "missing"
                if not ct.item_scope_matches(client, row.get("sourceBuild", build), data["items"]):
                    return "missing"
                try:
                    for key, _ in ct.item_field_rows(data["items"]):
                        if not isinstance(data["items"][key], str):
                            return "missing"
                except ValueError:
                    return "missing"
            if name == "I14":
                if any(type(data.get(key)) is not int or data[key] < 0 for key in (
                        "slots", "items", "scrappable", "notScrappable", "scrapNil", "errors",
                        "accountUntilEquip", "accountNil")):
                    return "missing"
                if (not 0 < data["items"] <= data["slots"] or data["errors"]
                        or data["scrappable"] + data["notScrappable"] + data["scrapNil"] != data["items"]
                        or data["accountUntilEquip"] + data["accountNil"] > data["items"]):
                    return "missing"
            if name == "M4":
                source = row.get("sourceBuild", build)
                issue = rule_gap(data, source, rules, functions, archived=source in archives)
                if issue:
                    return issue
            if name == "M1" and any(type(data.get(key)) is not int for key in (
                    "gameMinusLocalMinutes", "serverLocalMinusTimeSeconds", "serverMinusTimeSeconds",
                    "calendarMinusGameMinutes", "calendarWeekdayRange")):
                return "missing"
            if name == "W1" and type(data.get("effective")) not in (int, float):
                return "missing"
            if name == "S11" and type(data.get("playerBank")) is not int:
                return "missing"
        if verify_tree_pair and name == "S13":
            backing = current_trees | archived_trees if with_archives else current_trees
            if tree_samples.keys() - backing:
                return "missing"

    first_issue = None
    historical, partial = [], []
    for name, fields in calibration_groups(client).items():
        rows = gaps.get(name, {})
        current = {key: row for key, row in rows.items() if row.get("sourceBuild", build) == build}
        issue = check(name, fields, current)
        if issue and issues is not None:
            issues[name] = issue
            first_issue = first_issue or issue
            continue
        if len(current) != len(rows) or (name == "S13" and archived_trees - current_trees):
            # An archived session can explain a missing scene, never supply it.
            known = all(row.get("sourceBuild", build) in (build, *archives) for row in rows.values())
            if not known or not fresh_forever:
                historical.append(name)
            elif issue == "missing" and not check(name, fields, rows, with_archives=True):
                (partial if current else historical).append(name)
                continue
        if issue:
            if not diagnose:
                return issue
            first_issue = first_issue or issue
            print(f"calibration {client} {name}: {issue}", file=sys.stderr)
    if diagnose:
        for reason, names in (("historical only", historical), ("incomplete on current build", partial)):
            if names:
                print(f"calibration {client}: {reason} ({len(names)}): " + ", ".join(sorted(names)), file=sys.stderr)
    return first_issue or ("mixed" if historical or partial else build)


def valid_value(row):
    if not isinstance(row, dict) or "err" in row or not isinstance(row.get("v"), (dict, list)):
        return False
    try:
        return ct._value_entry("template", row, set(), Counter()) is not None
    except ValueError:
        return False


def value_inventory(bundle, census):
    counts = dict(apis=0, allCurrent=0, someCurrent=0, noneCurrent=0,
                  templates=0, current=0, stale=0, unknown=0, invalid=0)
    for templates in bundle.get("functions", {}).values():
        if not templates:
            continue
        counts["apis"] += 1
        counts["templates"] += len(templates)
        current = 0
        for row in templates.values():
            if not valid_value(row):
                counts["invalid"] += 1
            elif not isinstance(row.get("build"), str) or not row["build"]:
                counts["unknown"] += 1
            elif row["build"] != census:
                counts["stale"] += 1
            else:
                current += 1
        counts["current"] += current
        counts["allCurrent" if current == len(templates) else "someCurrent" if current else "noneCurrent"] += 1
    return counts


def value_build(bundle):
    # A recorded zero-return call is data. Empty template maps and error-only rows are not.
    for templates in bundle.get("functions", {}).values():
        for row in templates.values():
            if valid_value(row) and row.get("build") == bundle["build"]:
                return bundle["build"]
    return "missing"


def calibration_sources(*, diagnose=False, gap_data=None, clients=None):
    def read(name):
        with open(os.path.join(ct.ROOT, "tools", "clients", name + ".json"), encoding="utf-8") as f:
            return json.load(f)
    values = read("measured-values")["clients"]
    data = read("measured-gaps") if gap_data is None else gap_data
    ct.check_gap_origins(data)
    gaps = data["clients"]
    builds = {}
    if clients is None:
        clients = ct.CLIENT_ALIAS
    for cl in clients:
        census = read(cl)
        source_builds = dict(census=census["build"], values=value_build(values[cl]), gaps=gaps[cl]["build"])
        same_rules = census["build"] == gaps[cl]["build"] or source_builds == ARCHIVED_PILOT_BUILDS.get(cl)
        rules = census.get("enums", {}).get("GameRule", {}) if same_rules else None
        builds[cl] = dict(source_builds, gaps=gap_build(gaps[cl], cl, rules, values[cl].get("functions"), diagnose=diagnose))
    return builds, {cl: value_inventory(values[cl], builds[cl]["census"]) for cl in builds}


def provenance():
    return calibration_sources()[0]


def probes(paths):
    result = {}
    for path in paths:
        measure = ct.sv_json(path)["CTProbeDB"]["measure"]
        trace = measure["behavior"]
        if not isinstance(trace, dict) or type(trace.get("interface")) is not int:
            raise ValueError("missing /ctp behavior interface")
        cl = ct.toc_client(trace["interface"])
        if not cl or cl in result:
            raise ValueError("supply one behavior reading per supported client")
        try:
            provenance, differences = ct.compare_behavior(trace, measure=measure)
        except ValueError:
            result[cl] = dict(status="incompatible")
            if re.fullmatch(r"[0-9]+(?:[.][0-9]+){3}", str(trace.get("build"))):
                result[cl]["build"] = trace["build"]
        else:
            status = "incompatible" if provenance else "different" if differences else "matched"
            result[cl] = dict(status=status, build=trace["build"], differences=differences,
                              provenanceDifferences=provenance)
        # A completed widget trace survives reloads. Only the timer session is refreshed.
        session = ct.timer_build(measure, trace["interface"])
        widget = ct._value_build(trace.get("build"))
        if widget and ct._value_build(session) > widget:
            result[cl]["sessionBuild"] = session
    return result


def focus_categories(plan, client, unresolved):
    """Keep whole categories and every provider of a value read by their checks."""
    steps = [(st.get("category", sec["id"]), st) for sec in plan["sections"] for st in sec["steps"]
             if not st.get("clients") or ct.CLIENT_ALIAS[client] in st["clients"]]
    providers = {a["capture"]: cat for cat, st in steps for a in st.get("assertions", []) if "capture" in a}
    captures = ct.plan_captures(plan)
    wanted = {cat for cat, st in steps if st["id"] in unresolved}
    pending = list(wanted)
    while pending:
        category = pending.pop()
        for cat, st in steps:
            if cat != category:
                continue
            for a in st.get("assertions", []):
                for text in ct.capture_texts(a):
                    for name in ct.PLACEHOLDER.findall(text):
                        if name not in captures:
                            continue
                        if name not in providers:
                            raise ValueError(f"{client}: no applicable step provides capture {name}")
                        if providers[name] not in wanted:
                            wanted.add(providers[name])
                            pending.append(providers[name])
    return list(dict.fromkeys(cat for cat, _ in steps if cat in wanted))


def write_handoff(folder, plan, report, got, hooks=None, *, diagnostic=None, jobs=None):
    """Replay the guarded selection before giving a player the full, unchanged import."""
    if diagnostic is not None:
        blocked = {cl for cl, row in report["clients"].items() if not row["offlinePassed"]}
        if not blocked or set(diagnostic) != blocked:
            raise ValueError("diagnostic review requires scenario defaults as the only offline blocker")
    elif not report["offlinePassed"]:
        raise ValueError("resolve offline failures before preparing a handoff")
    encoded = ct.encode(plan)
    if len(encoded) > ct.MAX_ENCODED or encoded.split("!")[2] != report["planDigest"]:
        raise ValueError("the import is too large or does not match the verification report")
    lines = [f'{plan["addon"]} {report["version"]}   {report["planDigest"]}']
    if diagnostic is not None:
        lines.append("Diagnostic only. Offline verification failed. A visual pass cannot verify simulator assumptions.")
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "plan.ct")
        ct.write_out(path, encoded + "\n")
        replays = {}
        for flavor, interface in ct.CLIENTS:
            client = ct.FLAVOR[flavor]
            result = report["clients"][client]
            lines.extend(["", flavor])
            if diagnostic is not None:
                if client not in diagnostic:
                    lines.append("No diagnostic checks requested.")
                    continue
                for row in result["scenarios"]:
                    for kind in ("chosenDefaults", "typedDefaults"):
                        for name in row.get("fidelity", {}).get(kind, []):
                            detail = " ".join(f"{row['scenario']} · {kind} · {name}".split())
                            lines.append(f"  {detail}")
            if report["conflictingRevisions"] or report["unreadableRevisions"]:
                lines.append("Inspect ct status and resolve evidence folder problems before requesting player checks.")
                continue
            if not result["alignedBuilds"] or result["probe"]["status"] != "matched":
                lines.append("Client calibration is incomplete. See builds and probe in the report.")
            probe = result["probe"]
            census = result["builds"]["census"]
            observed, older = handoff_build(probe, census)
            if older:
                lines.append(f"The saved probe ({observed}) is older than the simulator ({census}). "
                             "Check for a newer saved probe before testing.")
            elif "sessionBuild" in probe:
                lines.append("The widget check is older than the saved session. Review runs on " +
                             result["probe"]["sessionBuild"] + " before repeating player checks.")
            if not result["attributedCalls"]:
                lines.append("Check measuredCalls for API answers from an older or unknown build. Refresh those measurements.")
            probe_conflicts = result.get("probeConflicts", {})
            for sid, statuses in probe_conflicts.items():
                lines.append(f"Review {sid} on the probe build ({', '.join(statuses)}) before requesting another check.")
            if any(status in ("selection-conflict", "open-selection-conflict")
                   for source in (result["evidence"], probe_conflicts)
                   for states in source.values() for status in states):
                lines.append("The saved results conflict with the run's category selection or step order. "
                             "Check the original export and collect the latest saved revision before requesting player checks.")
                continue
            if (diagnostic is not None and diagnostic[client].isdisjoint(result["unresolved"])
                    and diagnostic[client].isdisjoint(probe_conflicts)):
                lines.append("No new player checks requested.")
                continue

            # Another pass cannot settle a disagreement between finished runs.
            # Probe-build passes are advice only. They cannot supply release credit.
            review = {sid for sid, states in result["evidence"].items()
                      if "matched" in states and any(ct.evidence_conflict(s) and not s.startswith("open-")
                                                    for s in states)}
            for sid in (() if older else probe_conflicts):
                if all(status.startswith("open-") for status in probe_conflicts[sid]):
                    continue
                if any(r["finished"] and r["samePlan"] and r["sameVersion"] and r["build"] == observed
                       and r["verdict"] == "pass" for r in result.get("observations", {}).get(sid, [])):
                    review.add(sid)
            if review:
                lines.append("Review the conflicting finished results for " + ", ".join(sorted(review)) +
                             ". Another pass cannot resolve the disagreement.")

            def independent_cards(cards):
                if not review:
                    return cards
                categories = ct.step_categories(plan)
                blocked = {categories[sid] for sid in review}
                # A category can also depend on a disputed capture provider.
                return [sid for sid in cards if blocked.isdisjoint(focus_categories(plan, client, [sid]))]

            def find_run():
                lines.append(f"On the original character, use /ct status run to confirm {plan['addon']} is active.")
                lines.append("If needed, use /ct settings home. Past runs lists the character for each run.")
                lines.append("On that character, select the matching run and choose Open run.")

            open_conflicts = independent_cards(result["openConflicts"])
            if len(open_conflicts) < len(result["openConflicts"]):
                lines.append("Keep the disputed cards and their recorded results while reviewing the disagreement.")
            if open_conflicts:
                lines.append("Review " + ", ".join(open_conflicts) + " in the original open run before ending it.")
                find_run()
                builds = (census,) if older else (census, observed)
                skipped = set()
                for sid in open_conflicts:
                    states = result["evidence"].get(sid, [])
                    if ("open-skipped" in states and ("matched" in states or "open-matched" in states)
                            and any(r["verdict"] == "skip" and not r["finished"] and r["samePlan"]
                                    and r["sameVersion"] and r["build"] == census
                                    for r in result["observations"].get(sid, []))):
                        skipped.add(sid)
                    if any(r["retry"] and not r["finished"] and r["samePlan"] and r["sameVersion"]
                           and r["build"] and r["build"] in builds for r in result.get("observations", {}).get(sid, [])):
                        lines.append(f"{sid} is awaiting a retry. Open its card in /ct tracker.")
                if skipped:
                    lines.append("In /ct tracker, expand the category and find the run that marks these cards as skipped.")
                    for section in plan["sections"]:
                        for step in section["steps"]:
                            if step["id"] in skipped:
                                lines.append("  " + " ".join(step["title"].split()))
                    lines.append("Leave the passing run unchanged for these cards.")
                lines.append("Investigate the result. If a retry is needed, use the card or rerun the category. Reload and collect again.")
                continue

            def instruction(label, text):
                for item in ct.lines_of(text):
                    value = " ".join(ct._strip_color(item).split())
                    if value:
                        lines.append(f"    {label}  {value}")

            def finish_instructions(*, held=False):
                lines.append("Let automatic checks finish. For player decisions, use Pass only if the result matches.")
                lines.append("Use Partial for a small problem, Fail for a wrong result or Skip if you cannot check it.")
                lines.append("Use Undo to retry the last result.")
                if held:
                    lines.append("Keep the remaining cards open while reviewing the disagreement.")
                    lines.append("When the listed cards have results, use /reload and collect the saved results.")
                elif needs_background_end:
                    lines.append("When only background checks that wait for the run to end are pending, "
                                 "use /ct end to judge them.")
                    lines.append("Then use /reload and collect the saved results.")
                else:
                    lines.append("When every selected card has a result, use /reload and collect the saved results.")

            previous = []
            needs_background_end = False
            linked = verified_results(got, result["scenarios"])

            def write_card(step, purpose):
                nonlocal previous, needs_background_end
                sid = step["id"]
                if step.get("background") and any(ct.waits_for_background_end(a) for a in step.get("assertions", [])):
                    needs_background_end = True
                mode = "Background" if step.get("background") else "Automatic" if step.get("auto") else "Player decision"
                scenarios = [r["scenario"] for r in linked if sid in r.get("predicts", [])]
                label = " ".join(f'{sid} · {step["title"]} · {", ".join(scenarios)}'.split())
                lines.append(f"  {purpose} · {mode} · {label}")
                requirements = step.get("requires", [])
                for key in requirements:
                    if key not in previous:
                        instruction("Requires", plan["requirements"][key]["text"])
                previous = requirements
                instruction("Setup", step.get("setup"))
                action = step["action"]
                kind = action["kind"]
                # Match App.Copyables. Normalizing whitespace can merge two commands or change arguments.
                commands = list(action.get("commands", []))
                if kind == "copy-slash":
                    commands.insert(0, action["text"])
                else:
                    instruction("Action", action.get("text"))
                if kind == "secure-macro":
                    commands.append(next(m["text"] for m in plan["macros"] if m["id"] == action["macro"]))
                elif kind == "reload":
                    commands.append("/reload")
                copies = [line for command in commands for line in command.split("\n") if line]
                if not action.get("text"):
                    if copies:
                        instruction("Action", "Use the command on the card." if len(copies) == 1 else "Use the commands on the card in order.")
                    elif kind == "wait-event":
                        instruction("Action", "Wait for CheckThat to record the result.")
                lines.extend("    Card command  " + line for line in copies)
                if step.get("reload") == "after_action" and not any(line.strip().lower() in ("/reload", "/reloadui") for line in copies):
                    instruction("Reload", "If the card asks for a reload, type /reload after the action.")
                instruction("Check", step.get("expect"))
                if step.get("screenshot"):
                    instruction("Screenshot", "Press Print Screen while the result is visible.")
                labels = [a["label"] for a in step.get("assertions", []) if a.get("label") and not a.get("diagnostic")]
                instruction("Automatic checks", ", ".join(labels))
                instruction("After the result", step.get("cleanup"))
                if step.get("share") == "reload":
                    instruction("After the result", "Type /reload to save the log.")
                elif step.get("share") == "export":
                    instruction("After the result", "Copy the run from the export window.")

            if result.get("pendingSteps"):
                pending = independent_cards(result["pendingSteps"])
                if not pending:
                    lines.append("Keep the open run and its recorded results while reviewing the disagreement.")
                    continue
                find_run()
                lines.append("Use /ct tracker to continue the open cards. Let background checks finish.")
                lines.append("If several runs match, choose the one where the listed cards are still pending.")
                for sec in plan["sections"]:
                    for step in sec["steps"]:
                        if step["id"] in pending:
                            write_card(step, "Continue")
                finish_instructions(held=len(pending) < len(result["pendingSteps"]))
                continue
            if result["pendingCalibration"]:
                lines.append("Recheck saved results after updating the simulator to the probe build for " +
                             ", ".join(result["pendingCalibration"]) + ".")
            remaining = [sid for sid in result["unresolved"]
                         if diagnostic is None or sid in diagnostic[client]
                         if sid not in result["pendingEnd"] and sid not in result["pendingCalibration"]]
            remaining = independent_cards(remaining)
            if result["pendingEnd"]:
                find_run()
                lines.append("Check /ct tracker for unfinished cards in the original run. Keep recorded results.")
                lines.append("Use /reload, collect the latest saved results and verify again.")
                continue
            if not remaining:
                lines.append("No new player checks requested.")
                continue
            instruction("Before starting", plan.get("preamble"))
            lines.append("Reload after updating the addon. Use /ct import to paste plan.ct.")
            categories = focus_categories(plan, client, remaining)
            command = " ".join(["/ct focus", plan["addon"], client, report["version"], *categories, report["planDigest"]])
            if not categories or any(not re.fullmatch(r"[a-zA-Z0-9._+-]+", value) for value in [plan["addon"], report["version"], *categories]):
                raise ValueError(f"{client}: cannot make a safe focus command")
            replays[client] = ["tests/replay_plan.lua", path, os.path.abspath(hooks) if hooks else "-",
                               interface, command, report["version"], "verify"]
            if len(command) > 255:
                lines.append("In the category picker, select only " + ", ".join(categories) + ". Then start the run.")
            else:
                lines.append(command)
            lines.append("Open /ct tracker to see progress.")
            for sec in plan["sections"]:
                for step in sec["steps"]:
                    if step.get("category", sec["id"]) not in categories or step.get("clients") and flavor not in step["clients"]:
                        continue
                    purpose = "Needed" if step["id"] in remaining else "Setup"
                    write_card(step, purpose)
            finish_instructions()
        for client, replay in ct.by_client(replays, lambda c: ct.run_luajit(replays[c], ct.ROOT), jobs).items():
            if replay.returncode:
                raise ValueError(f"{client}: focused replay failed\n{replay.stdout}{replay.stderr}")
    ct.write_out(os.path.join(folder, "plan.ct"), encoded + "\n")
    ct.write_out(os.path.join(folder, "guide.txt"), "\n".join(lines) + "\n")


def verify_block(plan, root, reqs, client, target):
    info = {}
    results = ct.offline_plan(plan, root, reqs, info, client, target=target)
    # Use the same confidence rules as named tests. Only counts and API names leave the runner.
    got = {key: {client: info[key]} for key in ("emptyCalls", "nilReads", "freshSavedReads", "chosenDefaults", "mockAnswers", "guessedKeys", "handledErrors")}
    evidence = info.get("absenceEvidence", {})
    if evidence:
        got["expectedAbsent"] = {client: sorted(n for n in info["nilReads"] if evidence.get(n) is True)}
        got["unverifiedAbsences"] = {client: sorted(n for n, valid in evidence.items() if not valid)}
    got["windowAnswers"] = {client: info.get("windowAnswers")}
    if "uiSourceProviders" in info:
        got["uiSourceProviders"] = {client: info["uiSourceProviders"]}
    got.update(clients=[client], results=[dict(client=client, ok=r["result"] == "pass") for r in results])
    confidence = ct.confidence_report(got)[client]
    confidence["interactions"] = info["interactions"]
    return dict(total=len(results), passed=confidence["passed"], interface=info["interface"], build=info["build"],
                confidence=confidence, measuredCalls=info["measuredCalls"])


def verify_blocks(plan, root, reqs, tocs, jobs, *, got=None, cases=()):
    def check(client):
        target = tocs[client]
        if got and got.get("expectedAbsent", {}).get(client):
            steps = {s["id"] for section in ct.merge_sections(plan)["sections"] for s in section["steps"]
                     if not s.get("clients") or ct.CLIENT_ALIAS[client] in s["clients"]}
            rules = {}
            for row in verified_results(got, cases):
                if row["client"] == client and steps.intersection(row.get("predicts", [])):
                    for name in row.get("expectedAbsent", {}):
                        if name in got["expectedAbsent"][client]:
                            rules[name] = dict(client=client, build=got["builds"][client])
            if rules:
                target = dict(target, absenceRules=rules)
        return verify_block(plan, root, reqs, client, target)
    return ct.by_client(tocs, check, jobs)


def restriction_warnings(row):
    return ct.restriction_warnings(*(source["confidence"].get(kind, ())
                                     for source in (row, row["offlineBlock"]) if source
                                     for kind in ("chosenDefaults", "typedDefaults", "unmodeledStubs")))


def row_pilot(addon, compiled):
    pilot = os.path.join(ct.ROOT, "examples", "RowCheck")
    if os.path.realpath(addon) == os.path.realpath(pilot):
        return True
    return compiled["addon"] == "RowCheck" and compiled == ct.merge_sections(
        ct.load_yaml(os.path.join(pilot, "plans", "row.yaml")))


def run(a, pins=None):
    required = ct.scenario_requirements(a.scenarios or os.path.join(a.addon, "tests", "scenarios.json"))
    plan = ct.load_yaml(a.plan)
    reqs = ct.plan_requirements(plan, a.plan)
    errors = ct.validate(plan, reqs)
    if errors:
        raise ValueError("; ".join(errors))
    tocs = ct.addon_tocs(a.addon)
    if set(required) != set(ct.CLIENT_ALIAS) or set(tocs) != set(ct.CLIENT_ALIAS):
        raise ValueError("verification requires TOCs and required scenarios for both clients")
    if any(t["addon"] != plan["addon"] or ct.toc_version_raw(t["toc"]) != a.expect_version for t in tocs.values()):
        raise ValueError("both TOCs must match the plan addon and --expect-version")
    root = os.path.dirname(os.path.realpath(a.addon))
    if plan.get("offline"):
        for client, target in tocs.items():
            path = (plan["offline"].get("tocs") or {}).get(client)
            if not path or os.path.realpath(os.path.join(root, path)) != os.path.realpath(target["toc"]):
                raise ValueError(f"offline.tocs.{client} must select the same TOC as ct test for {plan['addon']}")
    # Both TOCs already agree. Catch a stale plan before generating any synthetic evidence.
    issues = ct.quality_warnings(plan)
    compiled = ct.merge_sections(plan)
    for sid in cards_without_evidence(compiled):
        issues.append(f"{sid} needs a required assertion for verify-addon. Keep the player judgment and check the state it depends on.")
    version = ct.version_lag_warning(plan, tocs["era"]["toc"], target=True)
    if version:
        issues.append(version)
    if issues:
        raise ValueError("; ".join(issues))
    if a.offline_only and a.probe:
        raise ValueError("--offline-only cannot compare --probe")
    require_writer = getattr(a, "require_attempt_writer", None)
    require_coverage = getattr(a, "require_error_coverage", False)
    if require_writer is not None and writer_version(require_writer) == "unknown":
        raise ValueError("--require-attempt-writer needs a version such as 1.2.3")
    if a.offline_only and (require_writer or require_coverage):
        raise ValueError("--offline-only has no live attempts to check")
    faults = corpus_scan.author_faults(a.faults, a.addon, required) if getattr(a, "faults", None) is not None else None
    readings = {} if a.offline_only else probes(a.probe)
    skipped = []
    runs = {} if a.offline_only else ct.latest_runs(a.dest, skipped, verify_identity=True)
    flow, trace = ct.replay_flow(plan, hooks=a.hooks, requirements=reqs, verify_version=a.expect_version, jobs=a.jobs)
    if flow:
        print(trace, file=sys.stderr)
    got = ct.addon_tests(a.addon, jobs=a.jobs, force_errors=True, check_scenarios=required, require_ui_source=pins or (), level=ct.default_level())
    blocks = verify_blocks(plan, root, reqs, {cl: tocs[cl] for cl in ct.CLIENT_ALIAS}, a.jobs,
                           got=got, cases=ct.scenario_report(got, required)) if plan.get("offline") else {}
    seeds = corpus_scan.cached_seeded_report(a.jobs, sources=tuple(pins or ()), pins=pins)
    failures = ct.strict_test_failures(got, ct.census_manifests())
    builds, inventories = calibration_sources(diagnose=True)
    diagnostic = {} if getattr(a, "diagnostic_handoff", None) else None
    controls = None
    if row_pilot(a.addon, compiled):
        controls = corpus_scan.row_controls(required, got, a.jobs, pins or (), folder=a.addon)
    fault_results = None
    if faults is not None:
        fault_results = corpus_scan.author_controls(a.addon, faults, required, got, a.jobs, pins or ())
    report = assess(compiled, a.expect_version, required, got, seeds["clients"], builds,
                    readings, runs, faults=faults, fault_results=fault_results, controls=controls,
                    diagnostic=diagnostic, replay=flow == 0, unreadable=len(skipped), blocks=blocks,
                    conflicts=0 if a.offline_only else ct.revision_conflicts(a.dest), strict=failures, seed_ok=seeds["ok"], pins=pins,
                    require_writer=require_writer, require_coverage=require_coverage)
    for client, row in report["clients"].items():
        row["measurementInventory"] = inventories[client]
        for warning in restriction_warnings(row):
            print(f"{client}: warning: {warning}", file=sys.stderr)
    text = json.dumps(report, indent=2, sort_keys=True) + "\n"
    if a.out:
        ct.write_out(a.out, text)
    else:
        sys.stdout.write(text)
    if a.handoff:
        write_handoff(a.handoff, compiled, report, got, hooks=a.hooks, jobs=a.jobs)
    elif diagnostic is not None:
        write_handoff(a.diagnostic_handoff, compiled, report, got, hooks=a.hooks, diagnostic=diagnostic, jobs=a.jobs)
    passed = report["offlinePassed" if a.offline_only else "verified"]
    # stderr: without --out, stdout is the JSON report.
    print(verdict(report, a.offline_only, passed), file=sys.stderr)
    return 0 if passed else 1


def verdict(report, offline_only, passed):
    """One plain line for the end of the text output."""
    if passed and not offline_only:
        return "VERIFIED on both clients."
    if passed:
        cards = len({sid for c in report["clients"].values() for sid in c["unresolved"]})
        if not cards:
            return "OFFLINE PASSED. A live run is still needed."
        return "OFFLINE PASSED. %d card%s still need%s a live run." % (cards, "" if cards == 1 else "s", "s" if cards == 1 else "")
    return "%s FAILED: %s" % ("OFFLINE" if offline_only else "VERIFICATION", first_cause(report))


def first_cause(report):
    if not report["replayPassed"]:
        return "the replay of the plan failed (see the trace above)."
    if report["strictFailures"]:
        return "%d strict test failures (run ct test --strict)." % report["strictFailures"]
    for cl, c in report["clients"].items():
        if c["workflow"]["blocked"]:
            return "%s scenario %s is not verified." % (cl, c["workflow"]["blocked"][0])
    if not report["seededControlsPassed"]:
        return "the toolkit's seeded controls missed a fault."
    for cl, c in report["clients"].items():
        if not c["offlinePassed"]:
            return "%s did not meet the offline criteria, confidence %s (see the report)." % (cl, c["confidence"]["level"])
    for cl, c in report["clients"].items():
        if c.get("requirementFailures"):
            return "%s: %s." % (cl, c["requirementFailures"][0])
    return "live evidence is missing or does not match (see the report)."


def command(a):
    # Default verification stays independent of optional source settings.
    saved = {name: os.environ.pop(name, None) for name, _ in ct.UI_SOURCE_VARS}
    try:
        if getattr(a, "ui_source", False):
            import ui_source
            for name, path in saved.items():
                if path:
                    os.environ[name] = os.path.realpath(path)
            return run(a, ui_source.verified_pins())
        return run(a)
    except (OSError, KeyError, TypeError, ValueError, RuntimeError) as e:
        print("error: cannot verify addon:", e, file=sys.stderr)
        return 2
    finally:
        os.environ.update({k: v for k, v in saved.items() if v is not None})
