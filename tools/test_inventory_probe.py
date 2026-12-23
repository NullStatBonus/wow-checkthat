"""The offline inventory reader accepts complete, typed CTProbe snapshots only."""
import json
import shutil
import tempfile
from pathlib import Path
import unittest

from ctprobe import inventory_report as report


class InventoryEvidence(unittest.TestCase):
    def test_exact_zero_argument_matches_credit_the_capture_build(self):
        clients = json.loads((report.ROOT / "clients/measured-values.json").read_text())["clients"]
        for client, data in clients.items():
            path = report.ROOT.parent / "tests/fixtures/CTProbe" / f"{client}-inventory.json"
            fixture = json.loads(path.read_text())
            self.assertEqual(data["build"], fixture["build"])
            for name, result in fixture["match"].items():
                row = data["functions"].get(name, {}).get("")
                if row and row["n"] == 1 and len(result) == 1 and type(result[0]) in (bool, int, float):
                    value = row["v"].get("1")
                    if type(value) is type(result[0]) and value == result[0]:
                        self.assertEqual(row["build"], fixture["build"], name)


    def test_saved_lua_is_read_as_data(self):
        names = report.catalog()
        fields = [f'["{key.decode()}"] = {{ missing = true }}' for key in names]
        record = ('CTProbeDB = { inventory = { ["1.15.9.71313"] = { build = "1.15.9.71313", '
                  f'interface = 11509, checked = {len(names)}, total = {len(names)}, revision = 1, complete = true, calls = {{'
                  + ','.join(fields) + '}}}}')
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "CTProbe.lua"
            path.write_text(record)
            self.assertEqual(len(report.read(path)["1.15.9.71313"]), len(names))

            path.write_text(record.replace("11509", "16001"))
            with self.assertRaises(ValueError):
                report.read(path)

    def test_positions_and_failures(self):
        rows = {key: {b"missing": True} for key in report.catalog()}
        rows[b"C_GameRules.IsStandard"] = {b"n": 4, 1: False, 2: b"nil", 3: 0, 4: b"string"}
        rows[b"Frame.GetRaisedFrameLevel"] = {b"error": True}
        record = {b"build": b"1.15.9.71313", b"interface": 11509, b"checked": len(rows), b"total": len(rows),
                  b"complete": True, b"revision": 1, b"calls": rows}
        data = report.validate(record)
        self.assertEqual(data["C_GameRules.IsStandard"], [False, "nil", 0, "string"])
        self.assertEqual(data["Frame.GetRaisedFrameLevel"], "error")
        self.assertEqual(data["Frame.IsPreventingSecretValues"], "missing")
        for key, value in [(b"complete", False), (b"checked", 0), (b"calls", {}), (b"revision", 99), (b"revision", True)]:
            with self.assertRaises(ValueError):
                report.validate({**record, key: value})
        for bad in ({b"error": True, b"missing": True}, {b"n": 0, 1: "unexpected"}, {b"n": True}):
            with self.assertRaises(ValueError):
                report.validate({**record, b"calls": {**rows, b"C_GameRules.IsStandard": bad}})
        rows[b"C_GameRules.IsStandard"][4] = b"private"
        with self.assertRaises(ValueError):
            report.validate(record)


class CompareInventory(unittest.TestCase):
    def test_mismatch_categories_keep_false_zero_and_nil_distinct(self):
        pairs = [
            ("missing", "missing", "both_missing"), ("missing", [1], "client_missing"),
            ([1], "missing", "offline_missing"), ("error", "error", "client_error"),
            ([1], "error", "offline_error"), ([], ["nil"], "arity"),
            ([False], [0], "type"), ([True], [False], "value"), ([3], [4], "value"),
            (["nil", False], ["nil", False], "match"), ([], [], "match"),
            (["table"], ["table"], "shape_only"), (["secret"], [5], "secret"),
            (["string"], ["table"], "type"), (["number"], [1], "shape_only"),
        ]
        for live, model, expected in pairs:
            with self.subTest(live=live, model=model):
                self.assertEqual(report.difference(live, model), expected)

    def test_build_mismatch_and_unmodeled_calls_are_not_verified(self):
        snapshot = {"build": "1.60.1.71309", "calls": {
            "a": {"value": [True], "class": "modeled", "source": "character-state"},
            "b": {"value": [False], "class": "defaulted", "source": "fake_typed.lua"},
            "c": {"value": [], "class": "stub", "source": "census name"},
        }}
        live = {"a": [True], "b": [False], "c": []}
        result = report.compare("1.60.1.71346", live, snapshot)
        self.assertFalse(result["sameBuild"])
        self.assertEqual(result["counts"], {"match": 1, "defaulted": 1, "stub": 1})
        self.assertEqual(result["verified"], 0)
        self.assertEqual(report.compare(snapshot["build"], live, snapshot)["verified"], 1)
        with self.assertRaises(ValueError):
            report.compare(snapshot["build"], {"a": [True]}, snapshot)

    def test_w23_idle_widget_readings(self):
        clients = json.loads((report.ROOT / "clients" / "measured-gaps.json").read_text())["clients"]
        frames = set("Frame Button CheckButton ColorSelect Cooldown EditBox MessageFrame ScrollFrame SimpleHTML Slider StatusBar".split())
        for client in ("era", "forever"):
            readings = clients[client]["gaps"]["W23"]
            full_build = "1.15.9.71313" if client == "era" else "1.60.1.71309"
            self.assertIn(full_build, {row["sourceBuild"] for row in readings.values()})
            for capture in readings.values():
                types = capture["v"]["types"]
                if capture["sourceBuild"] == "1.60.1.71427":
                    # Focused W23 did not call either idle getter.
                    for kind in frames | {"Texture", "Line", "FontString"}:
                        self.assertNotIn("IsPreventingSecretValues", types[kind]["getters"])
                        self.assertNotIn("GetRaisedFrameLevel", types[kind]["getters"])
                    continue
                for kind in frames | {"Texture", "Line", "FontString"}:
                    row = types[kind]["getters"]
                    self.assertIs(row["IsPreventingSecretValues"], False)
                    if kind in frames:
                        self.assertEqual(row["GetRaisedFrameLevel"], 0)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_real_catalog_runs_on_both_simulated_clients(self):
        for client in ("era", "forever"):
            snapshot = report.offline(client)
            self.assertEqual(set(snapshot["calls"]), {name.decode() for name in report.catalog()})
            self.assertEqual(snapshot["calls"]["C_GameRules.IsStandard"]["value"], [True])
            for method in ("GetRaisedFrameLevel", "IsPreventingSecretValues"):
                self.assertEqual(snapshot["calls"]["Frame." + method]["class"], "measured" if client == "era" else "modeled")
            self.assertNotEqual(snapshot["calls"]["C_GameRules.IsStandard"]["class"], "stub")
            # The fixture holds only the live values. The section identifies the reviewed level of agreement.
            path = report.ROOT.parent / "tests" / "fixtures" / "CTProbe" / f"{client}-inventory.json"
            fixture = json.loads(path.read_text(encoding="utf-8"))
            build = fixture.pop("build")
            live = {name: value for group in fixture.values() for name, value in group.items()}
            self.assertEqual(len(live), sum(map(len, fixture.values())), "duplicate fixture query")
            self.assertEqual(live.keys(), snapshot["calls"].keys())
            markers = {marker.decode() for marker in report.MARKERS}
            for name, values in live.items():
                if values not in ("missing", "error"):
                    self.assertIsInstance(values, list, name)
                    for value in values:
                        self.assertTrue(isinstance(value, (bool, int, float)) or value in markers, name)
            result = report.compare(build, live, snapshot)
            # The 71542 and 71619 censuses refreshed names only. Check every archived outcome, with no live credit.
            archived = (client, build) == ("forever", "1.60.1.71427") and snapshot["build"] in ("1.60.1.71542", "1.60.1.71619")
            self.assertEqual(result["sameBuild"], not archived, f"{client} needs a reviewed capture for {snapshot['build']}")
            for group, entries in fixture.items():
                for name in entries:
                    with self.subTest(client=client, name=name):
                        row = result["calls"][name]
                        status = row["status"]
                        if status == "value" and row["class"] == "defaulted":
                            status = "default_value"
                        self.assertEqual(status, group, row)
                        if group in ("type", "value"):
                            self.assertIn(row["class"], ("modeled", "measured"), row)
            self.assertEqual(result["verified"], 0 if archived else len(fixture["match"]))
