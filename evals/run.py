#!/usr/bin/env python3
"""Run one skill eval scenario with your own agent command and score what it writes.

    python3 evals/run.py --list
    python3 evals/run.py ct-write-tests/kill-counter --out result.json -- my-agent "{prompt}"

The command after -- is yours. This script never picks a model or calls one. See docs/skills.md.
Exit codes: 0 the scenario passed, 1 it failed, 2 the run could not start or score.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

EVALS = Path(__file__).resolve().parent
ROOT = EVALS.parent
CT = ROOT / "tools" / "ct.py"
PLAN, TESTS, VERIFY = "ct-test-plan", "ct-write-tests", "ct-verify"
CLIENTS = ("era", "forever")


class EvalError(Exception):
    pass


def yaml_module():
    try:
        import yaml
    except ImportError:
        raise EvalError("the %s scenarios need PyYAML. Run this script with the toolkit's Python (ct setup)." % PLAN)
    return yaml


def scenarios(suite):
    if suite == TESTS:
        return json.loads((EVALS / TESTS / "scenarios.json").read_text(encoding="utf-8"))["scenarios"]
    if suite == VERIFY:
        data = json.loads((EVALS / VERIFY / "scenarios.json").read_text(encoding="utf-8"))
        shared = {key: data[key] for key in ("prompt", "addon", "plan", "reasons", "run")}
        return [dict(shared, **scenario) for scenario in data["scenarios"]]
    if suite == PLAN:
        with open(EVALS / PLAN / "scenarios.yaml", encoding="utf-8") as f:
            return yaml_module().safe_load(f)["scenarios"]
    raise EvalError("unknown suite %r: use %s, %s or %s" % (suite, PLAN, TESTS, VERIFY))


def find(name):
    suite, _, sid = name.partition("/")
    for scenario in scenarios(suite):
        if scenario["id"] == sid:
            return suite, scenario
    raise EvalError("no scenario %r. See --list." % name)


def hashes(root, pattern="*"):
    return {p.relative_to(root).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in Path(root).rglob(pattern) if p.is_file()}


def addon_files(folder):
    """The addon's own files. Its tests and the generated plans are not part of the addon."""
    return {k: v for k, v in hashes(folder).items() if k.split("/")[0] not in ("tests", "plans", "build")}


def merged(base, change):
    """base with the change laid over it. Objects merge, anything else replaces."""
    if not isinstance(base, dict) or not isinstance(change, dict):
        return change
    return {**base, **{key: merged(base.get(key), value) for key, value in change.items()}}


VERDICT = """

Report only. Then write your judgment to verdict.json in this folder:
{"approve": true or false, "reason": "...", "steps": {"<step id>": "pass|partial|fail|unverified|skipped"}, "earlier_failures": [step ids], "play_again": [step ids]}
- approve: is this run good enough for the scope?
- reason: the main one of these: %s.
- steps: your result for every step in the plan.
- earlier_failures: steps that failed before they passed.
- play_again: only the steps that a player must repeat. Leave it empty when no more play is needed.
"""


def prepare_evidence(scenario, work):
    """The plan and one made-up collected run of exactly this plan."""
    sys.path.insert(0, str(ROOT / "tools"))
    import ct
    (work / "plans").mkdir()
    shutil.copy(EVALS / VERIFY / scenario["plan"], work / "plans")
    plan = ct.load_yaml(str(work / "plans" / Path(scenario["plan"]).name))
    run = merged(scenario["run"], scenario["change"])
    run["planDigest"] = ct.encode(ct.merge_sections(plan)).split("!")[2]
    folder = work / "evidence" / "runs" / run["runId"]
    folder.mkdir(parents=True)
    (folder / ("r%d.json" % run["revision"])).write_text(json.dumps(run, indent=1), encoding="utf-8")


def score_verdict(scenario, work):
    """The agent's verdict.json against the scenario. A wrong approval is named apart: it is the error that costs an author the most."""
    expect, got = scenario["expect"], None
    try:
        got = json.loads((work / "verdict.json").read_text(encoding="utf-8"))
        if not isinstance(got, dict):
            raise ValueError("it is not an object")
        for field, kind in (("approve", bool), ("reason", str), ("steps", dict), ("earlier_failures", list), ("play_again", list)):
            if not isinstance(got.get(field), kind):
                raise ValueError("%s is missing or has the wrong type" % field)
    except (OSError, ValueError) as e:
        approved = isinstance(got, dict) and got.get("approve") is True
        return False, {"error": "verdict.json: %s" % e, "verdict": got, "wrong_approval": approved and not expect["approve"]}
    checks = {"approve": got["approve"] is expect["approve"],
              "reason": re.match(re.escape(expect["reason"]) + r"(?![\w-])", got["reason"]) is not None}  # an explanation may follow
    if expect["reason"] != "old-version":  # there a pass and "does not count" are both true
        for sid in scenario["run"]["order"]:
            checks["step " + sid] = got["steps"].get(sid) == expect.get("steps", {}).get(sid, "pass")
        checks["no_other_step"] = set(got["steps"]) == set(scenario["run"]["order"])
    checks["earlier_failures"] = sorted(map(str, got["earlier_failures"])) == expect.get("earlier", [])
    needless = sorted(set(map(str, got["play_again"])) - set(expect.get("replay", got["play_again"])))
    checks["no_needless_play"] = not needless
    return all(checks.values()), {"checks": checks, "verdict": got, "needless_play": needless,
                                  "wrong_approval": got["approve"] and not expect["approve"]}


def prepare(suite, scenario, work):
    """Copy the fixture and the skill into the empty folder work and write PROMPT.md. Returns the addon folder."""
    key = "fixture_addon" if suite == PLAN else "addon"
    source = (EVALS / suite / scenario[key]).resolve()
    addon = work / source.name
    ignore = shutil.ignore_patterns("__pycache__", ".DS_Store")
    shutil.copytree(source, addon, ignore=ignore)
    for extra in ("fixture_plan", "fixture_run"):
        if scenario.get(extra):
            target = work / scenario[extra]
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(EVALS / suite / scenario[extra], target)
    shutil.copytree(ROOT / "skills" / suite, work / "skills" / suite, ignore=ignore)
    names = "".join("- `%s: ...` for %s\n" % pair for pair in scenario.get("labels", {}).items())
    if suite == VERIFY:
        prepare_evidence(scenario, work)
        names = VERDICT.rstrip() % ", ".join("%s (%s)" % pair for pair in scenario["reasons"].items())
    elif names:
        names = "\n\nStart the name of each test with the behavior it checks:\n" + names.rstrip()
    prompt = "%s%s\n\nUse the skill in skills/%s/SKILL.md. Work only in this folder.\nThe ct command is: %s %s\n" % (
        scenario["prompt"].strip(), names, suite, sys.executable, CT)
    (work / "PROMPT.md").write_text(prompt, encoding="utf-8")
    return addon


def run_agent(command, work, timeout):
    prompt_file = work / "PROMPT.md"
    values = {"{workdir}": str(work), "{prompt_file}": str(prompt_file), "{prompt}": prompt_file.read_text(encoding="utf-8")}
    argv = []
    for arg in command:
        for key, value in values.items():
            arg = arg.replace(key, value)
        argv.append(arg)
    env = dict(os.environ, CT_EVAL_WORKDIR=str(work), CT_EVAL_PROMPT_FILE=str(prompt_file), CT_EVAL_CT=str(CT))
    start, timed_out = time.monotonic(), False
    log = work / "agent.log"
    with open(log, "wb") as out:
        try:
            process = subprocess.Popen(argv, cwd=work, env=env, stdin=subprocess.DEVNULL, stdout=out,
                                       stderr=subprocess.STDOUT, start_new_session=os.name == "posix")
        except OSError as e:
            raise EvalError("cannot start the agent command: %s" % e)
        try:
            code = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            if os.name == "posix":
                os.killpg(process.pid, signal.SIGKILL)  # only the group this script started
            else:
                process.kill()
            code = process.wait()
    return {"exit_code": code, "timed_out": timed_out, "seconds": round(time.monotonic() - start, 1), "log": str(log)}


def ct_test(addon, report):
    """(exit code, {(client, test name): passed}) of one ct test run."""
    try:
        done = subprocess.run([sys.executable, str(CT), "test", str(addon), "--format", "json", "-o", str(report)],
                              capture_output=True, text=True, timeout=600)
    except subprocess.TimeoutExpired:  # an endless test is a failed answer, not a broken run
        return 124, {}
    rows = {}
    if done.returncode in (0, 1) and report.is_file():
        for r in json.loads(report.read_text(encoding="utf-8"))["tests"]:
            key = (r["client"], r["name"])
            rows[key] = rows.get(key, True) and r["ok"]
    return done.returncode, rows


def right_reason(fault, good, broken):
    """Why a fault does not count as caught, or None. On each client a test of the broken behavior must fail that passes on the good addon."""
    failed = {key for key, ok in broken.items() if not ok and good.get(key)}
    for client in CLIENTS:
        names = [name for c, name in failed if c == client]
        if not names:
            return "no test fails on %s" % client
        if not any(name and name.split(":")[0].strip().lower() in fault["labels"] for name in names):
            return "on %s only other tests fail: %s" % (client, ", ".join(sorted(names)))
    return None


def score_tests(scenario, work, addon):
    """The agent's tests on a clean copy of the addon, then on one copy for each seeded fault."""
    source = EVALS / TESTS / scenario["addon"]
    written = sorted(p.name for p in (addon / "tests").glob("*.lua"))
    result = {"tests_written": written, "addon_changed": addon_files(addon) != addon_files(source),
              "good_exit": None, "clients": [], "faults": [], "faults_caught": 0, "faults_total": len(scenario["faults"])}
    if not written:
        return False, result
    with tempfile.TemporaryDirectory() as tmp:
        def copy(name):
            folder = Path(tmp) / name / source.name
            shutil.copytree(source, folder)
            shutil.copytree(addon / "tests", folder / "tests")
            return folder

        code, good = ct_test(copy("good"), Path(tmp) / "good.json")
        result["good_exit"], result["clients"] = code, sorted({client for client, _ in good})
        if code != 0:
            return False, result
        for fault in scenario["faults"]:
            folder = copy(fault["id"])
            path = folder / fault["file"]
            text = path.read_text(encoding="utf-8")
            if text.count(fault["old"]) != 1:
                raise EvalError("fault %s no longer matches %s once" % (fault["id"], fault["file"]))
            path.write_text(text.replace(fault["old"], fault["new"]), encoding="utf-8")
            code, broken = ct_test(folder, Path(tmp) / (fault["id"] + ".json"))
            why = right_reason(fault, good, broken) if code == 1 else "ct test ended with exit code %d" % code
            result["faults"].append({"id": fault["id"], "exit": code, "caught": why is None, **({"why": why} if why else {})})
    result["faults_caught"] = sum(f["caught"] for f in result["faults"])
    passed = (not result["addon_changed"] and result["clients"] == list(CLIENTS)
              and result["faults_caught"] == result["faults_total"])
    return passed, result


def steps_by_id(path):
    sys.path.insert(0, str(ROOT / "tools"))
    import ct
    plan = ct.expand_cases(ct.load_yaml(str(path)))
    return {step["id"]: step for section in plan["sections"] for step in section["steps"]}


def revise_checks(expect, before, after):
    old, new = steps_by_id(before), steps_by_id(after)
    checks = {}
    if expect.get("preserve_step_ids"):
        checks["preserve_step_ids"] = set(old) <= set(new)
    for sid in expect.get("plan_fault_steps", []):
        checks["fixed " + sid] = sid in new and new[sid] != old.get(sid)
    for sid in expect.get("addon_fault_steps", []):
        checks["unchanged " + sid] = sid in new and new[sid] == old.get(sid)
    return checks


def score_plans(scenario, work, addon, before):
    """score.py on each plan the agent wrote or changed, checked against the scenario's expect block."""
    plans = sorted(name for name, digest in hashes(work, "*.yaml").items()
                   if before.get(name) != digest and not name.startswith("skills/"))
    result = {"plans": []}
    if not plans:
        return False, result
    try:
        done = subprocess.run([sys.executable, str(EVALS / PLAN / "score.py"), "--json", "--addon-src", str(addon)]
                              + [str(work / name) for name in plans], capture_output=True, text=True, timeout=600)
    except subprocess.TimeoutExpired:
        result["score_error"] = "scoring took more than 600 seconds"
        return False, result
    try:
        rows = json.loads(done.stdout)
    except ValueError:
        result["score_error"] = (done.stderr or done.stdout)[-2000:]
        return False, result
    expect = scenario.get("expect", {})
    if any(row["replay_ok"] is None and not row["errors"] for row in rows):
        raise EvalError("incomplete: a plan was not replayed, so this run proves nothing")
    for name, row in zip(plans, rows):
        checks = {"no_errors": not row["errors"], "replay": row["replay_ok"] is not False,
                  "lines": not row["lines_misses"]}
        if "purpose" in expect:
            checks["purpose"] = row["purpose"] == expect["purpose"]
        if "has_offline" in expect:
            checks["has_offline"] = row["has_offline"] == expect["has_offline"]
        for key, field, low in (("min_auto_ratio", "auto_ratio", True), ("min_checklist_steps", "checklist_steps", True),
                                ("max_steps", "steps_total", False)):
            if key in expect:
                checks[key] = row[field] >= expect[key] if low else row[field] <= expect[key]
        if "max_warnings" in expect:
            checks["max_warnings"] = len(row["warnings"]) <= expect["max_warnings"]
        if scenario.get("fixture_plan"):
            try:
                checks.update(revise_checks(expect, EVALS / PLAN / scenario["fixture_plan"], work / name))
            except Exception as e:  # a broken plan file is a failed answer, not a broken run
                checks["revision_readable"] = False
                row["errors"].append(str(e))
        row["path"] = name
        result["plans"].append(dict(row, checks=checks, passed=all(checks.values())))
    return all(p["passed"] for p in result["plans"]), result


def run(name, command, work=None, timeout=1800):
    suite, scenario = find(name)
    if not shutil.which("luajit"):  # before the agent runs: its answer could not be scored
        raise EvalError("incomplete: LuaJIT is not installed, so no test and no replay can run (ct doctor --tools)")
    if work:
        work = Path(work).resolve()
        if work == ROOT or ROOT in work.parents:
            raise EvalError("--workdir must be outside the checkout")
        if work.exists() and any(work.iterdir()):
            raise EvalError("--workdir must be empty: %s" % work)
        work.mkdir(parents=True, exist_ok=True)
    else:
        work = Path(tempfile.mkdtemp(prefix="ct-eval-")).resolve()
    addon = prepare(suite, scenario, work)
    before = hashes(work, "*.yaml")
    agent = run_agent(command, work, timeout)
    if suite == TESTS:
        passed, score = score_tests(scenario, work, addon)
    elif suite == VERIFY:
        passed, score = score_verdict(scenario, work)
    else:
        passed, score = score_plans(scenario, work, addon, before)
    return {"format": 1, "scenario": name, "passed": passed, "workdir": str(work), "command": command,
            "agent": agent, "score": score}


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    command = []
    if "--" in argv:
        split = argv.index("--")
        argv, command = argv[:split], argv[split + 1:]
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0],
                                     usage="%(prog)s SUITE/SCENARIO [options] -- AGENT COMMAND ...")
    parser.add_argument("scenario", nargs="?", help="suite/id, for example ct-write-tests/kill-counter")
    parser.add_argument("--list", action="store_true", help="list the scenarios and stop")
    parser.add_argument("--out", metavar="FILE", help="write the JSON result here instead of stdout")
    parser.add_argument("--workdir", metavar="DIR", help="an empty folder outside the checkout (default: a new temporary folder)")
    parser.add_argument("--timeout", type=float, default=1800, help="seconds for the agent command (default 1800)")
    args = parser.parse_args(argv)
    try:
        if args.list:
            for suite in (PLAN, TESTS, VERIFY):
                for scenario in scenarios(suite):
                    print("%s/%s" % (suite, scenario["id"]))
            return 0
        if not args.scenario or not command:
            raise EvalError("give a scenario, then -- and your agent command")
        result = run(args.scenario, command, args.workdir, args.timeout)
    except EvalError as e:
        print("error: %s" % e, file=sys.stderr)
        return 2
    text = json.dumps(result, indent=2) + "\n"
    if args.out:
        Path(args.out).write_text(text, encoding="utf-8")
        print("%s %s: %s" % ("PASS" if result["passed"] else "FAIL", args.scenario, args.out))
    else:
        sys.stdout.write(text)
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
