"""Exercise the bundled pilot with and without a real viewport assertion."""
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import corpus_scan
import ct
from verify_toolkit import packaged_env


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class RowCheckBounds(unittest.TestCase):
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
            clean = ct.addon_tests(addon, check_scenarios=required, force_errors=True)
            self.assertTrue(all(r["status"] == "verified" for r in ct.scenario_report(clean, required)))
            fault = {"right-clip": corpus_scan.ROW_FAULTS["right-clip"]}
            with patch.object(corpus_scan, "ROOT", tmp), patch.dict(corpus_scan.ROW_FAULTS, fault, clear=True):
                checks = corpus_scan.row_controls(required, clean, 2)
                for client in required:
                    self.assertEqual(checks[client], {"right-clip": "survived"})
                    self.assertFalse(corpus_scan.complete_row_controls(checks[client]))
