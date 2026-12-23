"""Offline plan handoff. Author review data never enters the in-game import."""
from pathlib import Path
import contextlib
import io
import json
import os
import sys

import yaml

import corpus_scan
import ct
import verify_addon as verify


def review(path, plan):
    def unique(items):
        data = dict(items)
        if len(data) != len(items):
            raise ValueError(f"{path}: duplicate review key")
        return data

    if not path.is_file():
        raise ValueError(f"create {path} mapping each card to its route and evidence (docs/verification.md)")
    data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)
    if (not isinstance(data, dict) or set(data) != {"format", "cards"}
            or type(data["format"]) is not int or data["format"] != 1 or not isinstance(data["cards"], dict)):
        raise ValueError(f"{path}: expected format 1 and a cards object")
    ids = {step["id"] for section in plan["sections"] for step in section["steps"]}
    diff = ids ^ data["cards"].keys()
    if diff:
        raise ValueError(f"{path}: missing or stale card IDs: {', '.join(sorted(diff))}")
    return data["cards"]


def steps(plan, cards, client):
    """Use compiled order, including inherited client restrictions and categories."""
    ordered = []
    seen = set()
    captures = ct.plan_captures(plan)
    providers = {}
    for section in plan["sections"]:
        for step in section["steps"]:
            if step.get("clients") and ct.CLIENT_ALIAS[client] not in step["clients"]:
                continue
            sid = step["id"]
            card = cards.get(sid)
            fields = {"place", "window", "character", "setup", "reason", "scenario", "check", "live", "after", "action", "critical"}
            if not isinstance(card, dict) or card.keys() - fields:
                raise ValueError(f"{sid}: missing review or unknown review field")
            for key, value in card.items():
                if key in ("action", "critical"):
                    if type(value) is not bool:
                        raise ValueError(f"{sid}: {key} must be a boolean")
                elif key == "after":
                    if not isinstance(value, list) or not all(isinstance(v, str) and v for v in value):
                        raise ValueError(f"{sid}: after must list prerequisite IDs")
                elif not isinstance(value, str) or value.strip().casefold() in ("", "?", "unknown", "todo", "tbd"):
                    raise ValueError(f"{sid}: review the {key} value")
            passive = bool(step.get("async") or step.get("background"))
            if not passive and "place" not in card:
                raise ValueError(f"{sid}: specify place or 'here' for a check without travel")
            live_only = ("player" in step.get("verify", []) and not step.get("auto") and not step.get("call")
                         and not ct.required_assertion_indices(step))
            if "scenario" not in card and not live_only:
                raise ValueError(f"{sid}: name an addon scenario. Only a player-only observation can omit it")
            if "player" in step.get("verify", []) and not card.get("live"):
                raise ValueError(f"{sid}: say what the player must observe in live")
            if live_only and card.get("critical"):
                raise ValueError(f"{sid}: a critical workflow needs a required assertion and a scenario")
            deps = list(card.get("after", ()))
            for assertion in step.get("assertions", []):
                for text in ct.capture_texts(assertion):
                    for name in ct.PLACEHOLDER.findall(text):
                        if name in captures:
                            if name not in providers:
                                raise ValueError(f"{sid}: missing earlier capture {name} on {client}")
                            deps.append(providers[name])
                if "capture" in assertion:
                    providers[assertion["capture"]] = sid
            for dep in deps:
                if dep not in seen:
                    raise ValueError(f"{sid}: prerequisite {dep} must appear earlier on {client}")
            seen.add(sid)
            ordered.append(dict(card, id=sid, after=list(dict.fromkeys(deps)),
                                category=step.get("category", section["id"]), passive=passive,
                                reload=step.get("reload") == "after_action", setup=card.get("setup", step.get("setup"))))
            if live_only:
                ordered[-1]["liveOnly"] = True
    return ordered


def route(rows, *, categories=(), retry=(), done=()):
    """Keep actual execution order. A completed provider counts only for a same-run retry."""
    ids = {row["id"] for row in rows}
    unknown = ((set(categories) - {row["category"] for row in rows}) |
               ((set(retry) | set(done)) - ids))
    if unknown:
        raise ValueError("unknown route selection: " + ", ".join(sorted(unknown)))
    if (categories and retry) or (done and not retry) or set(retry) & set(done):
        raise ValueError("select categories or retry with separate completed prerequisites")
    wanted = set(retry) or {r["id"] for r in rows if not categories or r["category"] in categories}
    for row in reversed(rows):
        if row["id"] in wanted:
            wanted.update(set(row["after"]) - set(done))
    result = dict(order=[], visits=[], repeats=[], problems=[], actions=0, changes=0, swaps=0, reloads=0, reopens=0)
    last = {}
    seen = {}

    def visit(field, value, counter):
        if last.get(field) == value:
            return
        if value is not None:
            if field in last and field in ("place", "character"):
                result[counter] += 1
            if (field, value) in seen:
                if field == "window":
                    result[counter] += 1
                reason = row.get("reason")
                detail = f"{sid}: repeat {field} {value} from {seen[field, value]}"
                if reason:
                    result["repeats"].append(f"{detail} — {reason}")
                else:
                    result["problems"].append(f"{detail}. Group the checks or document the dependency in reason")
            seen[field, value] = sid
        last[field] = value

    for row in rows:
        sid = row["id"]
        if sid not in wanted:
            continue
        if row["passive"]:
            continue
        result["order"].append(sid)
        result["actions"] += int(row.get("action", True))
        character = row.get("character", "main")
        if last.get("character") != character:
            last.pop("window", None)
            last.pop("place", None)
        visit("character", character, "swaps")
        if row["place"] != "here":
            place = row["place"]
            if last.get("place") != place:
                result["visits"].append(place)
                last.pop("window", None)
            visit("place", place, "changes")
        if "window" in row or row["place"] != "here":
            visit("window", row.get("window"), "reopens")
        if row["setup"]:
            visit("setup", row["setup"], None)
            last.pop("setup")
        if row["reload"]:
            result["reloads"] += 1
            visit("reload", "UI", None)
            last.pop("reload")
            last.pop("window", None)
    return result


def bind(plan, rows, scenarios, controls, *, foundation=False):
    """Only a named required assertion can open a card evidence boundary."""
    steps_by_id = {s["id"]: s for sec in plan["sections"] for s in sec["steps"]}
    watch = {}
    for row in rows:
        sid, case = row["id"], row.get("scenario")
        if not case:
            if row.get("critical"):
                raise ValueError(f"{sid}: a critical workflow needs a scenario")
            continue
        check = row.get("check")
        labels = scenarios.get(case, [])
        if check not in (labels["checks"] if isinstance(labels, dict) else labels):
            raise ValueError(f"{sid}: {case} needs a required check named in the scenario manifest")
        if (foundation or row.get("critical", True)) and case not in controls:
            raise ValueError(f"{sid}: {case} needs a negative control in the fault file")
        group = watch.setdefault(case, {"plan": plan, "cards": []})
        if any(c["check"] == check for c in group["cards"]):
            raise ValueError(f"{sid}: use a distinct check for each action window in {case}")
        group["cards"].append(dict(step=steps_by_id[sid], check=check))
    if foundation and not watch:
        raise ValueError("foundation needs at least one instrumented workflow")
    return watch


def artifact(path, text):
    if len(text) > ct.MAX_ENCODED:
        raise ValueError("import exceeds the game limit")
    if path.exists():
        if path.read_text(encoding="utf-8").rstrip("\r\n") != text:
            raise ValueError(f"stale import {path}. Recompile the reviewed plan before handoff")
    else:
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("x", encoding="utf-8") as stream:
            stream.write(text + "\n")


def prepare(args, path, tocs):
    source = ct.load_yaml(path)
    if not isinstance(source, dict):
        raise ValueError(f"{path}: expected a YAML plan")
    reqs = ct.plan_requirements(source, str(path))
    errors = ct.validate(source, reqs)
    if errors:
        raise ValueError("; ".join(errors))
    if source.get("purpose") not in ("foundation", "feature"):
        raise ValueError("declare purpose foundation or feature for plan review")
    with contextlib.redirect_stdout(io.StringIO()) as warnings:
        if ct.print_warnings(source, ct.plan_toc(source, args.addon)):
            raise ValueError(warnings.getvalue().strip())
    partial = []
    _, misses = ct.lines_check(source, args.addon, partial=partial)
    if misses:
        raise ValueError("unconfirmed source lines or facts: " + ", ".join(f"{sid} {label}" for sid, label, _ in misses))
    plan = ct.merge_sections(source)
    cards = review(path.with_suffix(".review.json"), plan)
    roots = Path(args.addon).resolve().parent
    rows, clients = {}, {}
    for cl in ct.CLIENT_ALIAS:
        active = steps(plan, cards, cl)
        if not active:
            continue
        target = tocs.get(cl)
        if not target or target["addon"] != plan["addon"]:
            raise ValueError(f"{cl}: missing matching TOC for {plan['addon']}")
        version = ct.toc_version_raw(target["toc"])
        if not version or args.expect_version and version != args.expect_version:
            raise ValueError(f"{cl}: missing or unexpected addon version")
        client_plan = dict(plan, sections=[dict(sec, steps=[s for s in sec["steps"]
                           if not s.get("clients") or ct.CLIENT_ALIAS[cl] in s["clients"]]) for sec in plan["sections"]])
        client_plan["sections"] = [s for s in client_plan["sections"] if s["steps"]]
        warning = ct.version_warning(client_plan) or ct.version_lag_warning(client_plan, target["toc"], target=True)
        if warning:
            raise ValueError(f"{cl}: {warning}")
        if source["purpose"] == "foundation":
            last = client_plan["sections"][-1]["steps"][-1]
            if not any(a.get("kind") == "log" and a.get("scope") == "run" and a.get("absent") and not a.get("diagnostic")
                       and plan.get("logs", {}).get(a.get("source"), {}).get("global") == "CheckThatDB"
                       and plan.get("logs", {}).get(a.get("source"), {}).get("path") == "global.errors"
                       for a in last.get("assertions", [])):
                raise ValueError(f"{cl}: finish the foundation with a run-wide error check")
        if source.get("offline"):
            rel = source["offline"].get("tocs", {}).get(cl)
            if not rel or (roots / rel).resolve() != Path(target["toc"]).resolve():
                raise ValueError(f"offline.tocs.{cl} must match the test target")
        rows[cl] = active
        clients[cl] = dict(version=version, route=route(active), cards=active)
    if not clients or len({c["version"] for c in clients.values()}) != 1:
        raise ValueError("plan needs applicable clients with a consistent addon version")
    encoded = ct.encode(plan)
    dest = Path(args.build_dir) / (path.stem + ".ct")
    report = dict(plan=str(path), digest=encoded.split("!")[2], artifact=str(dest),
                  flow=False, partialSources=[sid for sid, _, _ in partial], clients=clients)
    return source, plan, reqs, rows, report


def check_routes(args, reviews, report):
    """A focused route changes the advice only. Always verify the full original plan."""
    selection = args.retry or args.category
    if args.done and not args.retry:
        raise ValueError("--done requires --retry")
    if len(reviews) > 1 and (selection or args.hooks):
        raise ValueError("use one plan for a retry, category selection or explicit replay hooks")
    found = set()
    for cl in ct.CLIENT_ALIAS:
        combined = []
        for _, _, _, rows, item in reviews:
            if cl not in rows:
                continue
            active = rows[cl]
            client = item["clients"][cl]
            prefix = Path(item["plan"]).stem + "/" if len(reviews) > 1 else ""
            for row in active:
                combined.append(dict(row, id=prefix + row["id"], after=[prefix + d for d in row["after"]]))
            if selection:
                key = "id" if args.retry else "category"
                subset = {row[key] for row in active}.intersection(selection)
                found.update(subset)
                if subset:
                    client["selected"] = route(active, categories=subset if args.category else (),
                                               retry=subset if args.retry else (), done=args.done or ())
                    report["problems"].extend(f"{cl}: {p}" for p in client["selected"]["problems"])
        if combined:
            report["routes"][cl] = route(combined)
            report["problems"].extend(f"{cl}: {p}" for p in report["routes"][cl]["problems"])
    if set(selection or ()) - found:
        raise ValueError("unknown route selection: " + ", ".join(sorted(set(selection) - found)))


def verify_behavior(args, reviews, tocs, pins, report, proofs):
    tests = Path(args.addon) / "tests"
    required = ct.scenario_requirements(str(args.scenarios or tests / "scenarios.json"))
    fault_path = Path(args.faults or tests / "faults.json")
    faults = (corpus_scan.author_faults(str(fault_path), args.addon, required)
              if args.faults or fault_path.exists() else {})
    cache = {}
    for source, plan, reqs, rows, item in reviews:
        active = {cl: r for cl, r in rows.items() if any("scenario" in card and not card.get("liveOnly") for card in r)}
        if active.keys() != rows.keys():
            raise ValueError("no instrumented scenario for " + ", ".join(sorted(rows.keys() - active.keys())))
        watch = {}
        for cl, cards in active.items():
            covered = {f["scenario"] for f in faults.values() if cl in f["clients"]}
            watch[cl] = bind(plan, cards, required.get(cl, {}), covered, foundation=source["purpose"] == "foundation")
        selected = {cl: required[cl] for cl in active}
        proof = proofs.get(item["artifact"])
        got = ct.addon_tests(args.addon, client=next(iter(active)) if len(active) == 1 else None,
                             jobs=args.jobs, force_errors=True, check_scenarios=selected,
                             checkpoints=watch, require_ui_source=pins or (), **({"visual": proof} if proof else {}))
        cases = ct.scenario_report(got, selected)
        verified = {(r["client"], r["scenario"]): r for r in verify.verified_results(got, cases)}
        for cl, cards in active.items():
            for card in cards:
                if "scenario" not in card:
                    continue
                match = verified.get((cl, card["scenario"]))
                if (not match or card["id"] not in match.get("predicts", [])
                        or card["id"] not in match.get("observed", [])):
                    report["problems"].append(f"{cl} {card['id']}: {card['scenario']} must pass and predict this card")
                elif not card.get("liveOnly"):
                    card["test"] = match["name"]
                    card["observed"] = True
        if any(not result["ok"] for result in got["results"]):
            for result in got["results"]:
                if not result["ok"]:
                    report["problems"].append(f"{result['client']} {result['name']}: {result.get('detail', 'failed')}")
        if report["problems"]:
            continue
        root = os.path.dirname(os.path.realpath(args.addon))
        blocks = verify.verify_blocks(source, root, reqs, {cl: tocs[cl] for cl in active}, args.jobs,
                                      got=got, cases=[c for c in cases if c["scenario"] in watch[c["client"]]]) if source.get("offline") else {}
        checks = {k: dict(f, clients=[cl for cl in f["clients"] if cl in active])
                  for k, f in faults.items() if set(active).intersection(f["clients"])}
        controls = corpus_scan.author_controls(args.addon, checks, selected, got, args.jobs, pins or ()) if checks else {}
        if "seeds" not in cache:
            cache["seeds"] = corpus_scan.cached_seeded_report(args.jobs, sources=tuple(pins or ()), pins=pins)
            cache["builds"] = verify.calibration_sources()[0]
        seeds = cache["seeds"]
        # Only claims with real evidence enter the offline verifier. A human judgment never earns credit.
        proved = {s["id"] for group in active.values() for s in group if "scenario" in s and not s.get("liveOnly")}
        subset = dict(plan, sections=[dict(sec, steps=[s for s in sec["steps"] if s["id"] in proved])
                                      for sec in plan["sections"]])
        linked = dict(got, results=[dict(r, predicts=[sid for sid in r.get("predicts", []) if sid in proved])
                                    for r in got["results"]])
        version = item["clients"][next(iter(active))]["version"]
        result = verify.assess(subset, version, selected, linked, seeds["clients"], cache["builds"], {}, {},
                               clients=active, seed_ok=seeds["ok"], pins=pins, blocks=blocks,
                               strict=ct.strict_test_failures(got, ct.census_manifests()),
                               faults=checks, fault_results=controls)
        for cl, assessment in result["clients"].items():
            target = item["clients"][cl]
            target.update(offline=assessment["offlinePassed"], confidence=assessment["confidence"]["level"],
                          controls=controls.get(cl, {}), build=assessment["builds"]["census"])
            confidence = assessment["confidence"]
            if confidence.get("expectedAbsent") or confidence.get("unverifiedAbsences"):
                report["format"] = 2
                for key in ("nilReads", "expectedAbsent", "unverifiedAbsences"):
                    if key in confidence:
                        target[key] = confidence[key]
            if pins:
                target["uiSourcePin"] = assessment["uiSourcePin"]
            if not target["offline"]:
                report["problems"].append(f"{cl}: offline verification failed, confidence {target['confidence']}, "
                                          f"blocked {assessment['workflow']['blocked']}, conditional "
                                          f"{assessment['workflow']['conditional']}, controls {target['controls']}"
                                          + (" (invalid control: the unchanged addon did not pass this scenario at HIGH confidence, "
                                             "so the fault proves nothing yet)" if "invalid control" in target["controls"].values() else "")
                                          + ("" if seeds["ok"] else ", the toolkit self-test failed"))


def run(args, report):
    tocs = ct.addon_tocs(args.addon)
    if len({Path(p).stem.casefold() for p in args.plans}) != len(args.plans):
        raise ValueError("choose distinct plan filenames for a handoff set")
    reviews = [prepare(args, Path(path), tocs) for path in args.plans]
    report["plans"] = [r[-1] for r in reviews]
    required, proofs = {}, {}
    if getattr(args, "visual", False):
        from visual.proof import Proof, obligations
        for _, plan, _, rows, item in reviews:
            required[item["artifact"]] = obligations(plan, rows)
    elif any(plan["ct"] == 2 for _, plan, _, _, _ in reviews):
        raise ValueError("ct: 2 handoff requires --visual to verify the declared rendered checks")
    elif getattr(args, "art", None) or getattr(args, "wow", None) or getattr(args, "visual_profile", "local") != "local":
        raise ValueError("visual assets and profiles require --visual")
    check_routes(args, reviews, report)
    if report["problems"]:
        return
    pins = None
    if args.ui_source:
        import ui_source
        pins = ui_source.verified_pins()
    # Bind every plan before replaying the first one. Later controls may run
    # long enough for a checkout or its media to change under the verifier.
    for _, plan, _, _, item in reviews:
        artifact(Path(item["artifact"]), ct.encode(plan))
        if required:
            key = item["artifact"]
            proofs[key] = Proof(args, required[key], item, pins)
    for source, plan, reqs, rows, item in reviews:
        path = Path(item["artifact"])
        version = next(iter(item["clients"].values()))["version"]
        status, trace = ct.replay_flow(source, args.hooks, reqs, version, artifact=path, jobs=args.jobs)
        if status:
            raise ValueError(f"{path}: flow replay failed\n{trace}")
        item["flow"] = True
    verify_behavior(args, reviews, tocs, pins, report, proofs)
    if proofs and pins and ui_source.verified_pins() != pins:
        raise ValueError("Blizzard UI source changed during verification")
    for proof in proofs.values():
        for case in proof.finish():
            if case["status"] != "pass":
                report["problems"].append("{client} {card}: browser {status}: {detail}".format(**case))
    for _, plan, _, _, item in reviews:
        if Path(item["artifact"]).read_text(encoding="utf-8").rstrip("\r\n") != ct.encode(plan):
            raise ValueError("compiled import changed during verification")


def summary(report):
    yield "Ready for player review" if report["ready"] else "Unverified"
    for plan in report["plans"]:
        if "visual" in plan:
            proof = plan["visual"]
            count = sum(c["status"] == "pass" for c in proof["cases"])
            yield f"  Browser ({proof['profile']})  {count}/{proof['expected']} rendered cards passed"
        if plan["partialSources"]:
            yield "  Inspect partial source matches  " + ", ".join(plan["partialSources"])
        for cl, data in plan["clients"].items():
            route = data.get("selected", data["route"])
            yield (f"{cl} {plan['artifact']} {plan['digest']} | flow {plan['flow']} | "
                   f"behavior {data.get('offline', False)} {data.get('confidence', '')} | "
                   f"{route['actions']} action card{'s' if route['actions'] != 1 else ''}, {route['changes']} moves, "
                   f"{route['reopens']} reopens, {route['reloads']} reloads, {route['swaps']} swaps")
            yield ("  Selected route  " if "selected" in data else "  Route  ") + " → ".join(route["order"])
            for card in data["cards"]:
                if card.get("live"):
                    yield f"  In game  {card['id']} — {card['live']}"
    # A failed card also fails every card of its scenario. Print the causes and count the rest; the JSON report keeps them all.
    follow_on = [p for p in report["problems"] if p.endswith(" must pass and predict this card")]
    causes = [p for p in report["problems"] if p not in follow_on]
    if causes and follow_on:
        yield from causes
        yield f"{len(follow_on)} card checks did not pass because of this. The JSON report (--out) lists them."
    else:
        yield from report["problems"]


def verdict(report):
    """One plain line for the end of the text output."""
    if not report["ready"]:
        causes = [p for p in report["problems"] if not p.endswith(" must pass and predict this card")] or report["problems"]
        return "PLAN CHECK FAILED: " + (str(causes[0]).splitlines()[0] if causes else "see the report")
    cards = len({(plan["artifact"], card["id"]) for plan in report["plans"] for data in plan["clients"].values() for card in data["cards"]})
    return "PLAN CHECK PASSED. %d card%s still need%s a live run." % (cards, "" if cards == 1 else "s", "s" if cards == 1 else "")

def command(args):
    report = dict(format=1, ready=False, plans=[], routes={}, problems=[])
    visual = getattr(args, "visual", False)
    if args.out:
        dest = Path(args.out).resolve()
        source = [Path(p) for p in args.plans]
        tests = Path(args.addon) / "tests"
        inputs = source + [p.with_suffix(".review.json") for p in source]
        inputs.extend([tests / "scenarios.json", tests / "faults.json"])
        inputs.extend(Path(p) for p in (args.hooks, args.scenarios, args.faults) if p)
        if dest.suffix != ".json" or dest in {p.resolve() for p in inputs}:
            print("Unverified. Choose a separate .json file for --out")
            return 1
        # Invalidate a previous successful receipt even if this run is interrupted.
        if visual:
            from visual.proof import junit
            from visual.session import private
            dest.parent.mkdir(parents=True, exist_ok=True)
            xml = dest.with_suffix(".junit.xml")
            if xml.exists() and (xml.is_symlink() or not xml.is_file() or
                                 not xml.read_bytes()[:120].startswith(b'<testsuite name="CheckThat rendered cards"')):
                print("Unverified. Choose a new --out name to avoid replacing an unrelated JUnit file")
                return 2
            private(xml, junit(report))
            private(dest, json.dumps(report) + "\n")
        else:
            ct.write_out(dest, json.dumps(report) + "\n")
    saved = {key: os.environ.pop(key, None) for key, _ in ct.UI_SOURCE_VARS}
    invalid = False
    try:
        if args.ui_source:
            for key, path in saved.items():
                if path:
                    os.environ[key] = os.path.realpath(path)
        run(args, report)
        report["ready"] = not report["problems"]
    except (OSError, TypeError, ValueError, KeyError, RuntimeError, yaml.YAMLError) as exc:
        invalid = True
        report["problems"].append(str(exc))
    finally:
        for key, path in saved.items():
            if path is not None:
                os.environ[key] = path
    if args.out:
        if visual:
            private(xml, junit(report))
            private(dest, json.dumps(report, indent=2) + "\n")
        else:
            ct.write_out(args.out, json.dumps(report, indent=2) + "\n")
        print(*summary(report), sep="\n")
    else:
        print(json.dumps(report, indent=2))
    # stderr: without --out, stdout is the JSON report.
    print(verdict(report), file=sys.stderr)
    if report["ready"]:
        return 0
    if getattr(args, "visual", False):
        cases = [c for plan in report["plans"] for c in plan.get("visual", {}).get("cases", [])]
        if not cases or invalid:
            return 2
        if any(c["status"] == "incomplete" for c in cases) and not any(c["status"] == "fail" for c in cases):
            return 3
    return 1
