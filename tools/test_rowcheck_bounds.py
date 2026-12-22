"""Exercise the bundled pilot with and without a real viewport assertion."""
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import corpus_scan
import ct
import verify_addon
from verify_toolkit import packaged_env


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class RowCheckBounds(unittest.TestCase):
    def test_diagnostic_fault_cannot_add_an_assumption_or_hide_a_survivor(self):
        control = dict(status="verified", fidelity=dict(typedDefaults=["first"]))
        bad = dict(ok=False, scenario="row.restore", failedCheck="row", detail="test: row: clipped")
        def result(**fields):
            return corpus_scan.row_verdict(control, [dict(bad, **fields)], "row: clipped", "row")
        self.assertEqual(result(fidelity=control["fidelity"]), "default-dependent")
        self.assertEqual(result(fidelity=dict(typedDefaults=["second"])), "unsupported evidence")
        self.assertEqual(result(fidelity=dict(typedDefaults=None)), "unsupported evidence")
        self.assertEqual(result(fidelity=dict(chosenDefaults=["first"])), "unsupported evidence")
        self.assertEqual(result(fidelity=dict(guessedKeys=["first"])), "unsupported evidence")
        self.assertEqual(result(ok=True), "survived")
        self.assertEqual(result(failedCheck="wrong"), "wrong diagnostic")

    def test_pilot_copy_requires_the_actual_plan_and_a_local_mutation_site(self):
        original = Path(ct.ROOT) / "examples" / "RowCheck"
        plan = ct.merge_sections(ct.load_yaml(original / "plans/row.yaml"))
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            self.assertFalse(verify_addon.row_pilot(folder, dict(plan, addon="Other")))
            self.assertFalse(verify_addon.row_pilot(folder, dict(plan, title="Different plan")))
            self.assertTrue(verify_addon.row_pilot(folder, plan))
            (folder / "Core.lua").symlink_to(original / "Core.lua")
            with self.assertRaisesRegex(ValueError, "regular Core.lua"):
                corpus_scan.row_controls({}, {}, 1, folder=folder)

    def test_detects_horizontal_clipping(self):
        with patch.dict(os.environ, packaged_env(), clear=True):
            self.check_bounds(())

    def test_detects_horizontal_clipping_with_pinned_ui(self):
        if not all(os.environ.get(key) for key, _ in ct.UI_SOURCE_VARS):
            self.skipTest("needs both pinned UI source paths")
        self.check_bounds(tuple(client for _, client in ct.UI_SOURCE_VARS))

    def check_bounds(self, sources):
        addon = Path(ct.ROOT) / "examples" / "RowCheck"
        required = ct.scenario_requirements(addon / "tests" / "scenarios.json")
        labels = {diag.split(":", 1)[0].split(".", 1)[0] for _, _, diag in corpus_scan.ROW_FAULTS.values()}
        for client in required:
            self.assertEqual(labels, set(required[client]["row.restore"]["checks"]))
        faults = {key: corpus_scan.ROW_FAULTS[key] for key in ("left-clip", "right-clip", "below-view")}
        with patch.dict(corpus_scan.ROW_FAULTS, faults, clear=True):
            clean = ct.addon_tests(addon, check_scenarios=required, force_errors=True, require_ui_source=sources)
            checks = corpus_scan.row_controls(required, clean, 2, sources)
            self.assertEqual(checks, {c: dict.fromkeys(faults, "detected") for c in required})

    def test_empty_assertion_keeps_label_but_fails_gate(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, packaged_env(), clear=True):
            addon = Path(tmp) / "examples" / "RowCheck"
            shutil.copytree(Path(ct.ROOT) / "examples" / "RowCheck", addon)
            test = addon / "tests" / "test_selection.lua"
            source = test.read_text()
            test.write_text(source[:source.index("ctx.eq(row:IsVisible()")] +
                            'ctx.eq(true, true, "selected row inside viewport")\n    ' +
                            source[source.index("ctx.eq(ctx.ns.selectLast:IsShown()"):])
            required = ct.scenario_requirements(addon / "tests" / "scenarios.json")
            args = SimpleNamespace(addon=addon, plan=addon / "plans/row.yaml", expect_version="0.1.0",
                                   scenarios=None, offline_only=True, probe=[], hooks=None, jobs=2,
                                   out=Path(tmp) / "report.json", handoff=None)
            builds, _ = verify_addon.calibration_sources()
            seeds = {c: dict(build=builds[c]["census"]) for c in required}
            fault = {"right-clip": corpus_scan.ROW_FAULTS["right-clip"]}
            with patch.object(corpus_scan, "cached_seeded_report", return_value=dict(ok=True, clients=seeds)), \
                    patch.object(corpus_scan, "complete_seeds", return_value=True), \
                    patch.dict(corpus_scan.ROW_FAULTS, fault, clear=True):
                self.assertEqual(verify_addon.run(args), 1)
                report = json.loads(args.out.read_text())
                for client in required:
                    row = report["clients"][client]
                    self.assertEqual(row["workflow"]["checked"], 1)
                    self.assertEqual(row["workflow"]["controls"], {"right-clip": "survived"})
                    self.assertFalse(row["offlinePassed"])
