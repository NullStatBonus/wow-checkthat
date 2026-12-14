import tempfile
import unittest
from pathlib import Path
from unittest import mock

import ui_source as ui


class UISourceTest(unittest.TestCase):
    def test_template_drift_stops_setup_without_rewriting_committed_data(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(ui, "ROOT", Path(folder)):
            templates = ui.ROOT / "tools/clients/templates.json"
            templates.parent.mkdir(parents=True)
            templates.write_bytes(b"committed")
            def generate(args, **kwargs):
                self.assertTrue(kwargs["check"])
                self.assertEqual(args[-2], "-o")
                Path(args[-1]).write_bytes(data)
            with mock.patch.object(ui.subprocess, "run", side_effect=generate):
                data = b"committed"
                ui.check_templates(ui.ROOT)
                data = b"changed"
                with self.assertRaisesRegex(ValueError, "templates.json"):
                    ui.check_templates(ui.ROOT)
            self.assertEqual(templates.read_bytes(), b"committed")

    def test_source_guard_catches_losses_hidden_by_equal_totals(self):
        hook = ("defaulted", "client hook (nothing)")
        empty = ("defaulted", "blizzard-ui (nothing)")
        model = ("modeled", "Blizzard UI Lua")
        stub = ("stub", "census name")
        before = {("api", k): v for k, v in zip("ABCDEFG", (hook, empty, model, stub, model, hook, hook))}
        after = {("api", k): v for k, v in zip("ABCDEF", (empty, hook, stub, model, ("measured", "recordings"), hook))}
        self.assertEqual(ui.source_losses(before, after), [("api", k) for k in "ACG"])

    def test_only_new_redundant_models_fail(self):
        before = {("api", key): ("defaulted", "typed") for key in "ABCDE"}
        after = {key: "modeled" for key in before}
        before["api", "A"] = ("modeled", "Blizzard UI Lua")
        before["api", "B"] = ("measured", "harvest")
        before["api", "D"] = ("defaulted", "client hook (nothing)")
        before["api", "E"] = ("modeled", "Blizzard UI Lua")
        after["api", "E"] = "stub"
        self.assertEqual(ui.overlaps(before, after, {("api", "B"): "measured"}),
                         [("api", "A"), ("api", "D")])

    def test_checkout_never_repairs_existing_files(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(ui, "git") as git:
            git.side_effect = ["wrong", "pin", "wrong", "pin", "build", " M file.lua"]
            for message in ("commit", "build", "modified"):
                with self.assertRaisesRegex(ValueError, message):
                    ui.checkout(Path(folder), "pin", "build")
            self.assertFalse(any(call.args[1] == "fetch" for call in git.call_args_list))

    def test_empty_source_cannot_pass_as_real_coverage(self):
        with self.assertRaisesRegex(ValueError, "Blizzard"):
            ui.require_source("era", {("api", "GetTime"): ("modeled", "clock")})
