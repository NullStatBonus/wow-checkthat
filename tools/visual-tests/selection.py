"""Opt-in browser checks for selection across a real level 9 reload."""
import argparse
import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import ct
import plan_check
from visual.proof import Proof, obligations

ADDON = ROOT / "examples/RowCheck"
PLAN = ADDON / "plans/rendered.yaml"
SELECTED = "Row 12 (selected)"
UNSELECTED = "Row 11"


def workflow(client, folder, *, blocked=False):
    plan = ct.merge_sections(ct.load_yaml(PLAN))
    review = plan_check.review(PLAN.with_suffix(".review.json"), plan)
    rows = {client: plan_check.steps(plan, review, client)}
    required = {client: ct.scenario_requirements(ADDON / "tests/scenarios.json")[client]}
    watch = {client: plan_check.bind(plan, rows[client], required[client], {"row.restore"})}
    expected = obligations(plan, rows)
    if blocked:
        # Deliberately disagree with the real button's rendered label.
        expected[client, "row.restore", "row.select"]["checks"][0]["equals"] = "Select row 11"
    artifact = folder / ("blocked.ct" if blocked else "clean.ct")
    artifact.write_text(ct.encode(plan), encoding="utf-8")
    item = dict(plan=str(PLAN), artifact=str(artifact))
    args = SimpleNamespace(addon=str(ADDON), visual_profile="synthetic",
                           hooks=None, scenarios=None, faults=None, out=None, wow=None, art=None)
    proof = Proof(args, expected, item, ())
    got = ct.addon_tests(str(ADDON), client=client, jobs=1, force_errors=True,
                         check_scenarios=required, checkpoints=watch, visual=proof)
    assert len(got["results"]) == 1, got["results"]
    result = got["results"][0]
    cases = {c["card"]: c for c in proof.finish()}
    traces = [s for runs in proof.results.values() for run in runs for s in run["steps"]]
    if blocked:
        assert not result["ok"] and "browser blocked checkpoint" in result["detail"], result
        assert not result.get("interactions") and "last row selected" not in result.get("checks", []), result
        assert cases["row.select"]["status"] == "fail", cases
        assert cases["row.restore"]["status"] == "incomplete", cases
        assert "event" not in cases["row.select"], cases
        assert not any(t["kind"] in ("input", "verified") for t in traces), traces
        return

    assert result["ok"], result
    assert set(result["observed"]) == {"row.select", "row.reload", "row.saved", "row.restore"}, result
    assert "stored selection" in result["checks"] and "selection facts" in result["checks"], result
    assert all(c["status"] == "pass" for c in cases.values()), cases
    assert cases["row.select"]["callbacks"] == 1, cases
    assert sum(t["kind"] == "input" for t in traces) == 1, traces
    for runs in proof.results.values():
        for run in runs:
            restore = next(s for s in run["steps"] if s["kind"] == "verified" and s["label"] == "row.restore")
            return run["scenes"][restore["scene"]]
    raise AssertionError("Missing post-reload scene")


def browser_status(scene, client, target_id, expected_text):
    data = dict(format=1, live=True, assets={},
                runs=[dict(client=client, name="two rows after reload", build="synthetic",
                           scenes=[scene], steps=[dict(kind="checkpoint", label="selection", scene=0, time=1)])])
    payload = dict(data=data, targetId=target_id,
                   visual=dict(checks=[dict(id="marker", kind="text", equals=expected_text),
                                       dict(id="paint", kind="painted")]))
    got = subprocess.run(["node", str(ROOT / "tools/visual/verify.cjs")], input=json.dumps(payload),
                         text=True, capture_output=True, timeout=45)
    assert got.returncode == 0, got.stderr
    return {c["id"]: c["status"] for c in json.loads(got.stdout)["checks"]}


def two_rows(client, scene):
    # Keep the two real post-reload labels (and their clip bounds) in an
    # isolated synthetic viewer fixture. The Lua state and facts already passed.
    # Expected marker strings are authored independently from the scene.
    nodes = []
    for expected in (UNSELECTED, SELECTED):
        matches = [n for n in scene["nodes"] if n.get("text") == expected]
        assert len(matches) == 1, matches
        node = copy.deepcopy(matches[0])
        node.pop("parent", None)
        node.pop("font", None)
        nodes.append(node)
    fixture = dict(width=scene["width"], height=scene["height"], nodes=nodes)
    for actual, expected in zip(nodes, (UNSELECTED, SELECTED)):
        assert browser_status(fixture, client, actual["id"], expected) == {"marker": "pass", "paint": "pass"}

    # A visual-only regression selects the other row despite unchanged facts.
    nodes[0]["text"], nodes[1]["text"] = "Row 11 (selected)", "Row 12"
    for actual, expected in zip(nodes, (UNSELECTED, SELECTED)):
        assert browser_status(fixture, client, actual["id"], expected) == {"marker": "fail", "paint": "pass"}

    # A second visible marker must also fail when the correct row stays selected.
    nodes[1]["text"] = SELECTED
    assert browser_status(fixture, client, nodes[0]["id"], UNSELECTED) == {"marker": "fail", "paint": "pass"}
    assert browser_status(fixture, client, nodes[1]["id"], SELECTED) == {"marker": "pass", "paint": "pass"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--client", choices=("era", "forever"), required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="ct-rendered-selection-") as directory:
        folder = Path(directory)
        scene = workflow(args.client, folder)
        workflow(args.client, folder, blocked=True)
        two_rows(args.client, scene)
    print(args.client + ": browser click, blocked-input rejection, wrong and duplicate painted markers passed")


if __name__ == "__main__":
    main()
