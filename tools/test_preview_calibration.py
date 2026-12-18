"""Private diagnostics never grant build credit."""
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import preview_calibration as preview


class Preview(unittest.TestCase):
    parallel_methods = True

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_batch_explains_current_evidence_without_printing_profiles(self):
        from test_verify_addon import aligned_gaps
        data = aligned_gaps()["forever"]
        build = data["build"] = "1.60.1.71427"
        for row in data["gaps"]["H4"].values():
            row["sourceBuild"] = "1.60.1.71309"
        friendly = next(r["v"]["friendly"] for r in data["gaps"]["U6"].values() if "friendly" in r["v"])
        data["gaps"]["U6"] = {"Private": dict(sourceBuild=build, v={"friendly": friendly})}
        data["gaps"]["U7"] = {name: dict(sourceBuild=build, v={}) for name in ("Private", "Other")}
        fields = {k: preview.verify_addon.CALIBRATION_FIELDS[k] for k in ("U6", "U7", "H4")}
        with patch.dict(preview.verify_addon.CALIBRATION_FIELDS, fields, clear=True), \
                patch.object(sys, "stderr", io.StringIO()) as output:
            result = preview.batch(data, ["selection"], diagnose=True)
        self.assertEqual(result["unresolved"], set(fields))
        self.assertIn("U6 missing scenes: dead, hostile, neutralAttackable, player, tapped", output.getvalue())
        self.assertIn("ambiguous: U7", output.getvalue())
        self.assertIn("no current reading: H4", output.getvalue())
        self.assertNotIn("Private", output.getvalue())

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_private_replay(self):
        build = "1.60.1.71427"
        row = {"sourceBuild": build, "v": {"n": 2, "1": {"type": "string", "len": 6},
                                          "2": {"type": "string", "len": 11}}}
        old = {"sourceBuild": "1.60.1.71346", "v": {"n": 1}}
        data = {"build": build, "gaps": {"U7": {"old": old, "new": row}}}
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp) / "candidate"
            with patch.dict(os.environ, CT_CALIBRATION_LOG=str(log)):
                self.assertTrue(preview.replay(data, "U7", "selection", "forever U7"))
                self.assertFalse(log.exists())
            row["v"]["n"] = 3
            self.assertFalse(preview.replay(data, "U7", "selection", "forever U7"))
            self.assertFalse(preview.replay(data, "U7", "selection", "nonexistent"))
            del data["gaps"]["U7"]["new"]
            with self.assertRaisesRegex(ValueError, "no current"):
                preview.replay(data, "U7", "selection", "forever U7")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_friendly_samples_are_independent(self):
        build = "1.60.1.71427"

        def packed(*values):
            return {"n": len(values), "v": list(values)}

        def sample(reverse, kind):
            color = packed(1 if kind == 2 else 0, 1, 0, 1)
            return dict(isPlayer=False, reaction=packed(5), targetReaction=packed(reverse),
                        selectionType=packed(kind), selectionTypeExtended=packed(kind),
                        color=color, colorExtended=color)

        old = {"1.60.1.71346": {"5-2": sample(5, 2)}}
        self.assertEqual(preview.friendly_results(old, build), {})
        rows = {"4-2": sample(4, 2), "5-3": sample(5, 3), "5-2": sample(5, 2)}
        self.assertEqual(preview.friendly_results({**old, build: rows}, build),
                         {"4-2": True, "5-3": True, "5-2": False})
        for bad in ({"private": sample(4, 2)}, {"5-2": sample(4, 2)}, {"4-2": {}},
                    {"4-2": dict(sample(4, 2), isPlayer=True)}, {"4-2": None}):
            with self.assertRaisesRegex(ValueError, "invalid friendly"):
                preview.friendly_results({build: bad}, build)

        for main, diagnostic, expected in (("4-2", "5-3", 0), ("5-2", "4-2", 1), ("4-2", "5-2", 1)):
            record = {"U6": {"v": {"friendly": rows[main]}}}
            db = dict(gaps={build: {"MAGE-Gnome-1": record}}, gapsInfo={build: {"toc": 16001}},
                      friendlySelection={build: {diagnostic: rows[diagnostic]}})
            with patch.object(preview.ct, "sv_json", return_value={"CTProbeDB": db}), \
                    patch.object(sys, "argv", ["preview", "file", "U6", "selection", "forever U6"]), \
                    patch.object(sys, "stdout", io.StringIO()) as output:
                self.assertEqual(preview.main(), expected)
                self.assertIn("Reverse reaction", output.getvalue())
                self.assertNotIn("MAGE", output.getvalue())

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_session_dependent_addon_and_clock(self):
        data = json.loads((Path(preview.ct.ROOT) / "tools/clients/measured-gaps.json").read_text())["clients"]["forever"]
        build = data["build"] = "1.60.1.71427"
        for key in ("M1", "H9"):
            row = next(iter(data["gaps"][key].values()))
            data["gaps"][key] = {"profile": row}
            row["sourceBuild"] = build
        enable = row["v"]["enable"]
        for addon in ("CTProbe", "ctprobe"):
            for call in ("nameOnly", "nameNil"):
                enable[addon][call]["v"] = [1]
        self.assertTrue(preview.replay(data, "H9", "addon", "forever H9"))
        enable["ctprobe"]["nameNil"]["v"] = [2]
        self.assertFalse(preview.replay(data, "H9", "addon", "forever H9"))
        clock = data["gaps"]["M1"]["profile"]["v"]
        clock.update(calendarWeekdayRange=3, serverMinusTimeSeconds=-1)
        self.assertTrue(preview.replay(data, "M1", "calendar", "forever M1"))
        for change in (dict(calendarWeekdayRange=8), dict(serverMinusTimeSeconds=-2),
                       dict(calendarMinusGameMinutes=1), dict(serverMinusTimeSeconds=1)):
            with patch.dict(clock, change):
                self.assertFalse(preview.replay(data, "M1", "calendar", "forever M1"))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_static_replay_requires_explicit_opt_in(self):
        from test_verify_addon import aligned_gaps
        data = aligned_gaps()["forever"]
        data["build"] = "1.60.1.71427"
        for key in ("I6", "S3", "S4", "S13", "W16"):
            for row in data["gaps"][key].values():
                row["sourceBuild"] = data["build"]
        self.assertTrue(preview.replay(data, "W16", "dialog", "forever W16"))
        with self.assertRaisesRegex(ValueError, "static"):
            preview.replay(data, "W16", "dialog", "forever W16", static=True)
        items = next(iter(data["gaps"]["I6"].values()))["v"]["items"]
        items["15741"] = '{"b":1,"l":0,"p":4001,"r":0,"s":1,"x":0}'
        self.assertFalse(preview.replay(data, "I6", "item_fields", "forever I6 all"))
        self.assertTrue(preview.replay(data, "I6", "item_fields", "forever I6 all", static=True))
        self.assertTrue(preview.replay(data, "S4", "tree", "Forever S4", static=True))
        self.assertTrue(preview.replay(data, "S13", "tree", "Forever S13", static=True))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_forever_71427_recorded_items_and_rogue_tree(self):
        root = Path(preview.ct.ROOT)
        fixture = json.loads((root / "tests/fixtures/CTProbe/forever-71427-static.json").read_text())
        source = json.loads((root / "tools/clients/measured-gaps.json").read_text())["clients"]["forever"]
        build, delta = fixture["build"], fixture["I6"]
        base, = [r["v"] for r in source["gaps"]["I6"].values() if r["sourceBuild"] == delta["base"]]
        items = dict(base["items"])
        for key, value in delta["changed"].items():
            items[key] = json.dumps(value, sort_keys=True, separators=(",", ":"))
        packed = json.dumps(items, sort_keys=True, separators=(",", ":")).encode()
        self.assertEqual(hashlib.sha256(packed).hexdigest(), delta["sha256"])
        self.assertEqual(len(items), 20294)
        self.assertEqual(len(fixture["S4"]["trees"][0]["nodeList"]["v"][0]), 54)
        self.assertEqual(len(fixture["S13"]["hashes"][0]["v"]), 16)
        readings = {k: fixture[k] for k in ("S3", "S4", "S13")}
        readings["I6"] = {"items": items, "complete": True}
        data = {"build": build, "gaps": {
            gid: {"profile": {"sourceBuild": build, "v": value}} for gid, value in readings.items()}}
        self.assertTrue(preview.replay(data, "I6", "item_fields", "forever I6 all", static=True))
        self.assertTrue(preview.replay(data, "S4", "tree", "Forever S4", static=True))
        self.assertTrue(preview.replay(data, "S13", "tree", "Forever S13", static=True))

        groups = {k: preview.verify_addon.CALIBRATION_FIELDS[k] for k in readings}
        with patch.dict(preview.verify_addon.CALIBRATION_FIELDS, groups, clear=True):
            # Replay against the archive before the Rogue tree and item changes shipped.
            source["gaps"] = {gid: {k: row for k, row in source["gaps"][gid].items()
                                     if row["sourceBuild"] == delta["base"]} for gid in readings}
            run = preview.ct.run_luajit

            def archived(cmd, **kwargs):
                setup = 'package.loaded["checkthat.bundledSnapshot"] = os.getenv("CT_TEST_ARCHIVE"); '
                kwargs["env"] = dict(kwargs["env"], CT_TEST_ARCHIVE=str(archive))
                return run([cmd[0], setup + cmd[1], *cmd[2:]], **kwargs)

            with tempfile.TemporaryDirectory() as tmp, patch.object(preview.ct, "run_luajit", archived):
                archive = Path(tmp) / "archive.json"
                archive.write_text(json.dumps({"clients": {"forever": source}}))
                result = preview.batch(data, ["tree", "item_fields"])
            self.assertEqual(result["static"], {"I6", "S4", "S13"})
            self.assertFalse(result["matched"])
            items["15741"] = json.dumps(dict(reversed(delta["changed"]["15741"].items())))
            self.assertFalse(preview.static_conflicts(data["gaps"], {}))
            fixture["S4"]["trees"][0]["nodeList"]["v"][0][0] += 10000
            self.assertEqual(preview.static_conflicts(data["gaps"], {}), {"S4"})
            fixture["S13"]["hashes"][0]["v"][0] ^= 1
            items["15741"] = items["15741"].replace("4000", "4001")
            result = preview.batch(data, ["tree", "item_fields"])
            self.assertTrue({"I6", "S4", "S13"} <= result["unresolved"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_static_mapping_only_constrains_recorded_class_and_tree(self):
        fixture = json.loads((Path(preview.ct.ROOT) / "tests/fixtures/CTProbe/forever-71427-static.json").read_text())
        build = fixture["build"]
        gaps = {k: {"profile": {"sourceBuild": build, "v": fixture[k]}} for k in ("S3", "S4", "S13")}
        groups = {k: preview.verify_addon.CALIBRATION_FIELDS[k] for k in gaps}
        fixture["S4"]["specs"][0].update(specID=1482, treeID=1112)
        fixture["S4"]["treeIDs"][0] = fixture["S4"]["trees"][0]["treeID"] = 1112
        fixture["S13"]["hashes"][0]["treeID"] = 1112
        with patch.dict(preview.verify_addon.CALIBRATION_FIELDS, groups, clear=True):
            data = {"build": build, "gaps": gaps}
            result = preview.batch(data, ["tree"])
            self.assertTrue({"S4", "S13"} <= result["unresolved"])
            fixture["S3"]["classID"] = fixture["S13"]["classID"] = 8
            result = preview.batch(data, ["tree"])
            self.assertEqual(result["static"], {"S4", "S13"})

    def test_tooltip_preview_needs_a_current_companion(self):
        data = {"build": "1.60.1.71427", "gaps": {
            "T4": {"one": {"sourceBuild": "1.60.1.71427"}},
            "T3": {"old": {"sourceBuild": "1.60.1.71346"}}}}
        with self.assertRaisesRegex(ValueError, "no current readings for T3"):
            preview.replay(data, "T4", "tooltip", "forever CTProbe T4")

        data["gaps"]["T3"]["other"] = {"sourceBuild": data["build"], "v": {}}
        with self.assertRaisesRegex(ValueError, "profile"):
            preview.replay(data, "T4", "tooltip", "forever CTProbe T4")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_batch_separates_comparisons_from_static_and_missing(self):
        from test_verify_addon import aligned_gaps
        data = aligned_gaps()["forever"]
        data["build"] = "1.60.1.71427"
        for key in ("U6", "U7", "W16", "I6", "H1", "H2", "H7", "T2"):
            for row in data["gaps"][key].values():
                row["sourceBuild"] = data["build"]
        for row in data["gaps"]["H4"].values():
            row["sourceBuild"] = "1.60.1.71309"
        # A failed U6 case must not suppress U7 in the same process.
        for row in data["gaps"]["U6"].values():
            for scene in row["v"].values():
                scene["color"]["v"][0] = 0.123
        next(iter(data["gaps"]["I6"].values()))["v"]["items"]["15741"] = '{"b":1,"l":0,"p":4000,"r":0,"s":1,"x":0}'
        # The next T2 check will pass. It must not erase the first comparison failure.
        next(iter(data["gaps"]["T2"].values()))["v"]["uncachedLink"]["numLines"] = 999
        keys = ("U6", "U7", "W16", "I6", "H4", "H1", "H2", "H7", "T2")
        groups = {k: preview.verify_addon.CALIBRATION_FIELDS[k] for k in keys}
        with patch.dict(preview.verify_addon.CALIBRATION_FIELDS, groups, clear=True), \
                patch.dict(os.environ, CT_CALIBRATION_LOG="inherited", CT_RUN_TESTNAME="nothing"), \
                patch.object(sys, "stderr", io.StringIO()) as output:
            result = preview.batch(data, ["selection", "dialog", "item_fields", "toc", "cache"], diagnose=True)
        self.assertIn("replay failed: T2, U6", output.getvalue())
        self.assertIn("static mismatch: I6", output.getvalue())
        self.assertEqual(result, {"matched": {"U7", "W16", "H1", "H2", "H7"}, "static": set(),
                                  "unresolved": {"U6", "H4", "T2", "I6"}})

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_era_auto_detection_and_build_isolation(self):
        build = "1.15.9.71313"
        raw = {"U7": {"v": {"n": 2, "1": {"type": "string", "len": 8}, "2": {"type": "nil"}}}}
        db = dict(gaps={build: {"WARRIOR-Human-1": raw}}, gapsInfo={build: {"toc": 11509}})
        with patch.object(preview.ct, "sv_json", return_value={"CTProbeDB": db}), \
                patch.object(sys, "argv", ["preview", "file", "U7", "selection", "era U7"]), \
                patch.object(sys, "stdout", io.StringIO()) as output:
            self.assertEqual(preview.main(), 0)
            self.assertIn("Era " + build, output.getvalue())
        data = preview.ct.probe_db_gaps(db, "test")["era"]
        self.assertFalse(preview.replay(data, "U7", "selection", "forever U7", client="era"))
        data["build"] = data["gaps"]["U7"]["WARRIOR-Human-1"]["sourceBuild"] = "1.15.9.99999"
        self.assertFalse(preview.replay(data, "U7", "selection", "era U7", client="era"))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_era_batch_uses_era_groups_and_vanilla_reload_cases(self):
        from test_verify_addon import aligned_gaps
        data = aligned_gaps()["era"]
        keys = ("H3", "H5", "S5", "S3", "S4")
        groups = {k: preview.verify_addon.CALIBRATION_FIELDS[k] for k in keys}
        with patch.dict(preview.verify_addon.CALIBRATION_FIELDS, groups, clear=True):
            result = preview.batch(data, ["reload", "talent"], client="era")
        self.assertEqual(result, {"matched": {"H3", "H5", "S5", "S3"}, "static": set(), "unresolved": set()})

    def test_batch_rejects_mixed_client_save(self):
        db = {"gaps": {}, "gapsInfo": {}}
        for build, toc in (("1.15.9.71313", 11509), ("1.60.1.71427", 16001)):
            db["gaps"][build] = {"WARRIOR-Human-1": {"U7": {"v": {"n": 2}}}}
            db["gapsInfo"][build] = {"toc": toc}
        with patch.object(preview.ct, "sv_json", return_value={"CTProbeDB": db}), \
                patch.object(sys, "argv", ["preview", "file", "all"]), \
                patch.object(sys, "stderr", io.StringIO()) as output, \
                patch.object(preview, "batch") as compare, self.assertRaises(SystemExit) as error:
            preview.main()
        self.assertEqual(error.exception.code, 2)
        self.assertIn("exactly one client", output.getvalue())
        compare.assert_not_called()

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_quick_replays_both_clients_without_granting_credit(self):
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp) / "credit"
            with patch.dict(os.environ, CT_CALIBRATION_LOG=str(log), CT_RUN_TESTNAME="unrelated"):
                models = preview.quick_models()
            self.assertFalse(log.exists())
        for client, build in (("era", "1.15.9.71313"), ("forever", "1.60.1.71427")):
            row = models[client]["row"]
            self.assertEqual(row["cursor"]["SetText"], 5)
            self.assertEqual(row["cursor"]["SetCursorPosition"], 0)
            earlier = build.rsplit(".", 1)[0] + ".9999"
            saved = {"quickWidgets": {earlier: dict(row, htmlHeight=88), build: row}}
            with patch.object(preview.ct, "sv_json", return_value={"CTProbeDB": saved}), \
                    patch.object(preview, "quick_models", return_value=models), \
                    patch.object(sys, "argv", ["preview", "file", "quick"]), \
                    patch.object(sys, "stdout", io.StringIO()) as out:
                self.assertEqual(preview.main(), 0)
                self.assertIn("no credit", out.getvalue())
                self.assertIn(build, out.getvalue())
                self.assertIn(models[client]["build"], out.getvalue())
                saved["quickWidgets"][build] = dict(row, htmlHeight=72,
                    cursor=dict(row["cursor"], SetNumeric=9, SetEnabled=9))
                self.assertEqual(preview.main(), 1)
                text = out.getvalue()
                self.assertLess(text.index("SetNumeric"), text.index("SetEnabled"))
                self.assertIn("htmlHeight", text)
                self.assertNotIn("88", text)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_quick_recordings_isolate_the_bare_html_discrepancy(self):
        models = preview.quick_models()
        # Numeric readings only. Do not use the model as the expected result.
        offsets = [2.8366115093231, -2.8366115093231]
        common = dict(Button=offsets, CheckButton=offsets, height=-2836.6115722656,
                      fontHeight=-2836.6115722656, lineHeight=0,
                      cursor=dict(SetText=5, SetMaxLetters=5, SetNumeric=0, SetMultiLine=0,
                                  SetEnabled=0, SetCursorPosition=0))
        for build, height in (("1.15.9.71313", 0), ("1.60.1.71427", -3.3202298579066e35)):
            with self.subTest(build=build), patch.object(preview, "quick_models", return_value=models), \
                    patch.object(sys, "stdout", io.StringIO()) as out:
                self.assertEqual(preview.quick({"quickWidgets": {build: dict(common, htmlHeight=height)}}),
                                 int(height != 0))
                lines = out.getvalue().splitlines()
                self.assertEqual(len(lines), 2, lines)
                self.assertTrue(lines[1].startswith("htmlHeight observed" if height else "All quick widget readings matched"), lines)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_quick_rejects_invalid_readings_without_disclosing_them(self):
        models = preview.quick_models()
        row = models["era"]["row"]
        with patch.object(preview, "quick_models", return_value=models):
            for saved in ({}, {"1.15.9.71313": row, "1.60.1.71427": row}, {"12.0.0.12345": row}):
                with self.assertRaises(ValueError):
                    preview.quick({"quickWidgets": saved})
        for bad in (dict(row, cursor={}), dict(row, Button=[1]), dict(row, private="secret"),
                    dict(row, lineHeight=False), dict(row, height=float("inf")), dict(row, htmlHeight="secret")):
            with self.assertRaises(ValueError) as error, patch.object(preview, "quick_models", return_value=models):
                preview.quick({"quickWidgets": {"1.15.9.71313": bad}})
            self.assertNotIn("secret", str(error.exception))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_missing_readings_cannot_veto_independent_comparisons(self):
        from test_verify_addon import aligned_gaps
        keys = ("M6", "M7", "M8", "I19", "I20", "U9", "U13", "U14")
        fields = {k: preview.verify_addon.CALIBRATION_FIELDS[k] for k in keys}
        for client, data in aligned_gaps().items():
            for key in ("M7", "I20", "U13"):
                del data["gaps"][key]
            with self.subTest(client=client), patch.dict(preview.verify_addon.CALIBRATION_FIELDS, fields, clear=True):
                result = preview.batch(data, ["lua", "item", "unit"], client=client)
                self.assertEqual(result["matched"], {"M6", "M8", "I19", "U9", "U14"})
                self.assertEqual(result["unresolved"], {"M7", "I20", "U13"})
