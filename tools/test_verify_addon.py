"""Offline and live verification use the same release criteria."""
import contextlib
import io
import json
import os
import sys
import tempfile
import shutil
from pathlib import Path
import unittest
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0, os.path.dirname(__file__))
import ct
import verify_addon as v

I6_SYNTHETIC_IDS = ("12731", "12752", "12756", "12757", "17064", "17067", "17068",
                    "17075", "17078", "18202", "18203", "18204", "18205", "18813")


def detected_seeds(build):
    """Complete seed results for tests that exercise plan evidence independently."""
    cases = dict.fromkeys(v.corpus_scan.SEEDS, "detected")
    return dict(executed=len(cases), expected=len(cases), detected=len(cases), cases=cases,
                missed=[], build=build, source="skipped",
                confidence=dict(level="HIGH", passed=len(cases), failed=0, handledErrors=0,
                                interactions=12, scenarios=sorted(cases), unmodeledStubs=[],
                                typedDefaults=[], guessedKeys=[], nilReads=[], freshSavedReads=[]))


def synthetic_flags(m4):
    """Model the explicit 71427 booleans for tests that realign archived profiles."""
    for row in m4["rules"].values():
        if row["active"] == {"err": True}:
            row["active"] = False
    m4["preservesFalse"] = True


def aligned_gaps(*, current=False):
    """Isolate behavior mutations from the separate build provenance check."""
    bundles = json.loads((Path(ct.ROOT) / "tools/clients/measured-gaps.json").read_text())["clients"]
    # Use the same starter and main inputs regardless of later captures.
    forever = bundles["forever"]
    for gid, rows in forever["gaps"].items():
        forever["gaps"][gid] = {key: row for key, row in rows.items()
                                if key in ("MAGE-Gnome-10", "PRIEST-NightElf-1")
                                or (gid in ("C7", "I10", "W13") and key == "ROGUE-Dwarf-10")}
    # The public chat fixture exercises sender colors, rolls and channel layout.
    forever["gaps"]["C7"]["MAGE-Gnome-10"]["v"].pop("LOOT", None)
    for client, bundle in bundles.items():
        if current:
            # These deliberately synthetic replays exercise the active fake client,
            # not the build attribution of the original archived observations.
            census = json.loads((Path(ct.ROOT) / "tools/clients" / (client + ".json")).read_text())
            bundle["build"] = census["build"]
        for rows in bundle["gaps"].values():
            for row in rows.values():
                row["sourceBuild"] = bundle["build"]
    synthetic_flags(next(iter(forever["gaps"]["M4"].values()))["v"])
    forever["gaps"]["S13"]["MAGE-Gnome-10"]["v"]["classID"] = 8
    items = next(iter(forever["gaps"]["I6"].values()))["v"]["items"]
    # Synthetic values for the 14 IDs omitted by the archived 71309 scan.
    for key in I6_SYNTHETIC_IDS:
        items.setdefault(key, items["100"])
    # Legacy I9 retained only the close event. Build a complete synthetic window.
    loot = next(iter(forever["gaps"]["I9"].values()))["v"]
    if len(loot["order"]) == 1:
        loot["order"][:0] = [dict(event="LOOT_" + phase.upper(), args=loot[phase]["args"],
                                   numLoot=loot[phase]["num"]) for phase in ("ready", "opened")]
    return bundles


class Verification(unittest.TestCase):
    parallel_methods = True

    def test_shipped_gap_bundle_preserves_builds_across_imports(self):
        data = json.loads((Path(ct.ROOT) / "tools/clients/measured-gaps.json").read_text())
        self.assertEqual(data["format"], ct.GAPS_FORMAT)
        for bundle in data["clients"].values():
            for rows in bundle["gaps"].values():
                for reading in rows.values():
                    self.assertTrue(ct._value_build(reading.get("sourceBuild")))
        bundle = data["clients"]["forever"]
        if bundle["build"] == "1.60.1.71346":
            self.assertEqual(v.gap_build(bundle, "forever"), "mixed")
            self.assertEqual(next(iter(bundle["gaps"]["W23"].values()))["sourceBuild"], "1.60.1.71309")

    def test_game_rule_errors_and_extra_returns_cannot_receive_live_credit(self):
        build = "1.60.1.71427"
        row = dict(active={"err": True}, float=0)
        data = dict(rules={"Flag": row}, n=1, invalid={key: {"err": "usage"} for key in ("active", "float")})
        rules = {"Flag": 1}
        bundle = dict(build=build, gaps={"M4": {"one": {"v": data}}})
        with patch.dict(v.CALIBRATION_FIELDS, {"M4": ("rules", "invalid")}, clear=True):
            self.assertEqual(v.gap_build(bundle, "forever", rules), "missing")
            bundle["gaps"]["M4"]["one"]["sourceBuild"] = "1.60.1.71309"
            self.assertEqual(v.gap_build(bundle, "forever", rules), "mixed")
        data["preservesFalse"] = True
        self.assertEqual(v.rule_gap(data, build, rules, {}), "missing")
        row["active"] = False
        for api, value in (("IsGameRuleActive", False), ("GetGameRuleAsFloat", 0)):
            template = dict(build=build, n=1, v={"1": value})
            functions = {"C_GameRules." + api: {"1": template}}
            self.assertIsNone(v.rule_gap(data, build, rules, functions))
            template["n"] = 2
            self.assertEqual(v.rule_gap(data, build, rules, functions), "missing")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_game_rule_replay_rejects_ambiguous_current_flags(self):
        bundle = aligned_gaps(current=True)["forever"]
        rows = bundle["gaps"]["M4"]
        data = next(iter(rows.values()))["v"]
        with tempfile.TemporaryDirectory() as tmp:
            def replay():
                payload = {"forever": dict(build=bundle["build"], gaps={"M4": rows})}
                Path(tmp, "M4.json").write_text(json.dumps(payload))
                return ct.run_luajit(["tests/test_level9_forever_calibration.lua", "Forever M4"],
                                     ct.ROOT, env=dict(os.environ, CT_CALIBRATION_DIR=tmp))
            result = replay()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            data.pop("preservesFalse", None)
            data["rules"]["AchievementsPanelDisabled"]["active"] = {"err": True}
            result = replay()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("ambiguous current game rule", result.stdout + result.stderr)

    def test_refresh_checklist_accounts_for_each_required_group_once(self):
        guide = (Path(ct.ROOT) / "tools/ctprobe/forever-refresh.md").read_text()
        rows = guide.split("## Reviewer checklist", 1)[1].splitlines()
        groups = [gid for row in rows if row.startswith("| ") and row.split("|")[2].strip() != "Groups"
                  for gid in row.split("|")[2].split() if gid != "---"]
        self.assertCountEqual(groups, v.calibration_groups("forever"))

    def test_gossip_replays_each_profile_without_counting_a_vendor_as_quest_only(self):
        bundle = aligned_gaps()["forever"]
        rows = bundle["gaps"]["I13"]
        options = next(r["v"]["options"] for r in rows.values() if "options" in r["v"])
        quests = next(r["v"]["quests"] for r in rows.values() if "quests" in r["v"])
        vendor = dict(options, available=quests["available"])
        rows["other"] = {"v": {"options": vendor}}
        with patch.dict(v.CALIBRATION_FIELDS, {"I13": ("options",)}, clear=True):
            self.assertEqual(v.gap_build(bundle, "forever"), bundle["build"])
            for row in list(rows):
                if "quests" in rows[row]["v"]:
                    del rows[row]
            self.assertEqual(v.gap_build(bundle, "forever"), "missing")
            rows["other"]["v"]["quests"] = vendor
            self.assertEqual(v.gap_build(bundle, "forever"), "missing")

    def test_gossip_requires_recorded_option_ids_up_to_probe_limit(self):
        for client, bundle in aligned_gaps().items():
            menus = bundle["gaps"]["I13"].values()
            options = next(r["v"]["options"]["options"] for r in menus if "options" in r["v"])
            rows = options["rows"]
            with patch.dict(v.CALIBRATION_FIELDS, {"I13": ("options",)}, clear=True):
                self.assertEqual(v.gap_build(bundle, client), bundle["build"])
                for bad in (rows[:-1], [dict(rows[0], gossipOptionID=True), *rows[1:]],
                            [{k: v for k, v in rows[0].items() if k != "gossipOptionID"}, *rows[1:]]):
                    with self.subTest(client=client, count=len(bad)), patch.dict(options, rows=bad):
                        self.assertEqual(v.gap_build(bundle, client), "missing")

    def test_repeated_companion_and_starter_profiles_must_agree(self):
        bundle = aligned_gaps()["forever"]
        for group in ("H1", "H2", "H7", "S1", "S11"):
            with self.subTest(group=group), patch.dict(v.CALIBRATION_FIELDS, {group: v.CALIBRATION_FIELDS[group]}, clear=True):
                first = next(iter(bundle["gaps"][group].values()))
                second = json.loads(json.dumps(first))
                data = dict(build=bundle["build"], gaps={group: dict(main=first, starter=second)})
                self.assertEqual(v.gap_build(data, "forever"), data["build"])
                with patch.dict(second["v"], extra=True):
                    self.assertEqual(v.gap_build(data, "forever"), "ambiguous")
                with patch.dict(first["v"], flag=True), patch.dict(second["v"], flag=1):
                    self.assertEqual(v.gap_build(data, "forever"), "ambiguous")
                with patch.dict(second, sourceBuild="unknown"):
                    self.assertEqual(v.gap_build(data, "forever"), "mixed")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_starter_replays_check_both_profiles(self):
        bundle = aligned_gaps(current=True)["forever"]
        with tempfile.TemporaryDirectory() as tmp:
            env = dict(os.environ, CT_CALIBRATION_DIR=tmp, CT_CALIBRATION_LOG=str(Path(tmp, "log")))
            for group, module in (("S1", "cooldown"), ("S11", "spell_read")):
                first = next(iter(bundle["gaps"][group].values()))
                second = json.loads(json.dumps(first))
                data = dict(build=bundle["build"], gaps={group: dict(main=first, starter=second)})
                def replay():
                    Path(tmp, group + ".json").write_text(json.dumps({"forever": data}))
                    name = "S1 forever" if group == "S1" else "forever S11"
                    return ct.run_luajit([f"tests/test_level9_{module}_calibration.lua", name], ct.ROOT, env=env)
                result = replay()
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                if group == "S1":
                    second["v"]["item6948"]["n"] = 99
                else:
                    second["v"]["playerBank"] = 99
                self.assertNotEqual(replay().returncode, 0)
            self.assertCountEqual(Path(tmp, "log").read_text().splitlines(), ["forever S1", "forever S11"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_forever_hunter_channel_does_not_replace_other_chat_scenes(self):
        bundle = aligned_gaps(current=True)["forever"]
        rows = bundle["gaps"]["C7"]
        channel = next(r["v"]["CHANNEL"] for r in rows.values() if "CHANNEL" in r["v"])
        row = dict(v={"CHANNEL": dict(channel, colors=["ffaad372"])}, sourceBuild=bundle["build"])
        data = dict(build=bundle["build"], gaps={"C7": {"hunter": row}})
        with tempfile.TemporaryDirectory() as tmp:
            def replay():
                Path(tmp, "C7.json").write_text(json.dumps({"forever": data}))
                return ct.run_luajit(["tests/test_level9_chat_calibration.lua", "C7 forever"], ct.ROOT,
                                     env=dict(os.environ, CT_CALIBRATION_DIR=tmp))
            result = replay()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("missing SAY observation", result.stdout + result.stderr)
            data["gaps"]["C7"].update(rows)
            result = replay()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            system = next(r["v"]["SYSTEM"] for r in rows.values() if "SYSTEM" in r["v"])
            system["shape"] = "a a 9 (9-9)"
            result = replay()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            system["shape"] = "a a a 9 (9-9)"
            result = replay()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            system["shape"] = "a a a 9 (9:9)"
            self.assertNotEqual(replay().returncode, 0)
            system["shape"] = "a a 9 (9:9)"
            self.assertNotEqual(replay().returncode, 0)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_chat_replay_uses_each_clients_census_colors(self):
        data = {}
        for client, bundle in aligned_gaps(current=True).items():
            fields = json.loads(Path(ct.ROOT, "tools/clients", client + ".json").read_text())["fields"]
            rows = bundle["gaps"]["C7"]
            say = next(r["v"]["SAY"] for r in rows.values() if "SAY" in r["v"])
            for key, value in fields.items():
                if key.startswith("RAID_CLASS_COLORS."):
                    rows[key] = dict(sourceBuild=bundle["build"], v={"SAY": dict(say, colors=[value["colorStr"]])})
            data[client] = dict(build=bundle["build"], gaps={"C7": rows})
        with tempfile.TemporaryDirectory() as tmp:
            def replay():
                Path(tmp, "C7.json").write_text(json.dumps(data))
                return ct.run_luajit(["tests/test_level9_chat_calibration.lua"], ct.ROOT,
                                     env=dict(os.environ, CT_CALIBRATION_DIR=tmp))
            result = replay()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            # An Era hunter color cannot stand in for a Forever sender.
            data["forever"]["gaps"]["C7"]["RAID_CLASS_COLORS.HUNTER"]["v"]["SAY"]["colors"] = ["ffabd473"]
            result = replay()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("unknown sender color", result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_frame_parent_replay_keeps_complete_archives_separate(self):
        bundle = aligned_gaps(current=True)["forever"]
        current = next(r for r in bundle["gaps"]["W13"].values() if r["v"].get("complete"))
        rows = {"current": current, "archive": dict(sourceBuild="1.60.1.71309",
                v={"complete": True, "frames": {"ActionButton1": {"root": True}}})}
        with tempfile.TemporaryDirectory() as tmp:
            def replay():
                data = {"forever": dict(build=bundle["build"], gaps={"W13": rows})}
                Path(tmp, "W13.json").write_text(json.dumps(data))
                env = dict(os.environ, CT_CALIBRATION_DIR=tmp)
                env.pop("CT_CALIBRATION_LOG", None)
                return ct.run_luajit(["tests/test_level9_frame_parent_calibration.lua", "forever W13"],
                                     ct.ROOT, env=env)
            result = replay()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            rows["duplicate"] = current
            result = replay()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("ambiguous W13", result.stdout + result.stderr)

            del rows["duplicate"]
            full = current["v"]
            with patch.dict(full["frames"], MainActionBarButtonContainer1={"type": "Frame"}):
                result = replay()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("W13 parent outcome", result.stdout + result.stderr)
            full["frames"] = {key: full["frames"][key] for key in
                              ("ActionButton1", "ActionBarActionEventsFrame", "BackpackTokenFrame")}
            result = replay()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("W13 frame count", result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_friendly_selection_uses_independent_reactions(self):
        bundle = aligned_gaps(current=True)["forever"]
        row = next(r["v"]["friendly"] for r in bundle["gaps"]["U6"].values() if "friendly" in r["v"])
        row["reaction"] = dict(n=1, v=[5])
        row["targetReaction"] = dict(n=1, v=[4])
        for key in ("color", "colorExtended"):
            row[key] = dict(n=4, v=[1, 1, 0, 1])
        for key in ("selectionType", "selectionTypeExtended"):
            row[key] = dict(n=1, v=[2])
        with tempfile.TemporaryDirectory() as tmp:
            def replay():
                data = {"forever": dict(build=bundle["build"], gaps={"U6": {"one": {"v": {"friendly": row}}}})}
                Path(tmp, "U6.json").write_text(json.dumps(data))
                return ct.run_luajit(["tests/test_level9_selection_calibration.lua", "forever U6"],
                                     ct.ROOT, env=dict(os.environ, CT_CALIBRATION_DIR=tmp))
            result = replay()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            row["targetReaction"]["v"] = [5]
            self.assertNotEqual(replay().returncode, 0)
            row["targetReaction"]["v"] = [0]
            result = replay()
            self.assertIn("invalid friendly target reaction", result.stdout + result.stderr)
            del row["targetReaction"]
            self.assertNotEqual(replay().returncode, 0)

    def test_frame_parent_credit_rejects_truncated_complete_scans(self):
        for client, bundle in aligned_gaps().items():
            rec = next(r["v"] for r in bundle["gaps"]["W13"].values() if r["v"].get("complete"))
            with patch.dict(v.CALIBRATION_FIELDS, {"W13": ("frames",)}, clear=True):
                self.assertEqual(v.gap_build(bundle, client), bundle["build"])
                keep = {k: rec["frames"][k] for k in ("ActionButton1", "ActionBarActionEventsFrame", "BackpackTokenFrame")
                        if k in rec["frames"]}
                for bad in ({"type": "Frame"}, {"root": True, "parent": "UIParent"},
                            {"parent": ""}, {"parentErr": 1}, {"parentAnonymous": False}):
                    with patch.dict(rec["frames"], MainActionBarButtonContainer1=bad):
                        self.assertEqual(v.gap_build(bundle, client), "missing")
                with patch.dict(rec, frames=keep):
                    self.assertEqual(v.gap_build(bundle, client), "missing")
                with patch.dict(rec, frames=keep, total=len(keep)):
                    self.assertEqual(v.gap_build(bundle, client), "missing")
                with patch.dict(rec, total=len(rec["frames"]) + 1):
                    self.assertEqual(v.gap_build(bundle, client), "missing")
                with patch.dict(rec, total=True):
                    self.assertEqual(v.gap_build(bundle, client), "missing")

    def test_selection_preflight_compares_matching_inputs_on_one_build(self):
        from copy import deepcopy
        bundle = aligned_gaps()["forever"]
        rows = bundle["gaps"]["U6"]
        original = next(r["v"]["friendly"] for r in rows.values() if "friendly" in r["v"])
        other = deepcopy(original)
        extra = {"sourceBuild": bundle["build"], "v": {"friendly": other}}
        rows["extra"] = extra
        with patch.dict(v.CALIBRATION_FIELDS, {"U6": ()}, clear=True):
            self.assertEqual(v.gap_build(bundle, "forever"), bundle["build"])
            for key in ("color", "colorExtended"):
                other[key]["v"] = [1, 1, 0, 1]
            for key in ("selectionType", "selectionTypeExtended"):
                other[key]["v"] = [2]
            self.assertEqual(v.gap_build(bundle, "forever"), "mismatch")
            other["targetReaction"] = dict(n=1, v=[4])
            self.assertEqual(v.gap_build(bundle, "forever"), bundle["build"])
            other["targetReaction"]["v"] = [False]
            self.assertEqual(v.gap_build(bundle, "forever"), "missing")
            del other["targetReaction"]
            extra["sourceBuild"] = "1.60.1.71309"
            self.assertEqual(v.gap_build(bundle, "forever"), bundle["build"])

    def test_public_chat_preflight_requires_observed_layout_and_metadata(self):
        bundle = aligned_gaps()["forever"]
        rows = bundle["gaps"]["C7"]
        say = next(r["v"]["SAY"] for r in rows.values() if "SAY" in r["v"])
        with patch.dict(v.CALIBRATION_FIELDS, {"C7": ()}, clear=True):
            self.assertEqual(v.gap_build(bundle, "forever"), bundle["build"])
            for change in (dict(shape=""), dict(linkTypes=["channel"]), dict(colorCodes=True),
                           dict(colors=["invalid"]), dict(timestampCvar=None)):
                with patch.dict(say, change):
                    self.assertEqual(v.gap_build(bundle, "forever"), "missing", change)

    def test_current_sessions_must_independently_supply_all_scenes(self):
        for current, older in (("1.60.1.71346", "1.60.1.71309"), ("1.60.1.71427", "1.60.1.71346")):
            with self.subTest(build=current):
                self._check_scene_history(current, older)

    def _check_scene_history(self, current, older):
        captures = aligned_gaps()["forever"]["gaps"]["C7"]
        lines = {k: v for r in captures.values() for k, v in r["v"].items()}
        say = lines.pop("SAY")
        rows = {"old": dict(sourceBuild=older, v={"SAY": say}),
                "new": dict(sourceBuild=current, v=lines)}
        bundle = dict(build=current, gaps={"C7": rows, "unrelated": {"old": rows["old"]}})
        with patch.dict(v.CALIBRATION_FIELDS, {"C7": ("SAY",)}, clear=True):
            self.assertEqual(v.gap_build(bundle, "forever"), "mixed")
            rows["new"]["v"]["SAY"] = say
            self.assertEqual(v.gap_build(bundle, "forever"), current)
            with patch.dict(rows["old"], sourceBuild="1.60.1.71428"):
                self.assertNotEqual(v.gap_build(bundle, "forever"), current)
            rows["new"]["v"]["SAY"] = []
            self.assertNotEqual(v.gap_build(bundle, "forever"), current)
            rows.pop("old")
            self.assertEqual(v.gap_build(bundle, "forever"), "missing")

    def test_current_tree_calibration_requires_ordered_node_lists_and_exact_hash_bytes(self):
        for build in ("1.60.1.71346", "1.60.1.71427"):
            with self.subTest(build=build):
                self._test_current_tree_calibration(build)

    def _test_current_tree_calibration(self, build):
        specs = [dict(specID=201, treeID=23), dict(specID=202, treeID=19), dict(specID=203, treeID=23)]
        trees = [dict(treeID=tree, nodeCount=2, nodeList=dict(n=1, v=[[90, 17]])) for tree in (23, 19)]
        nodes = dict(specs=specs, trees=trees, treeIDs=[23, 19])
        hashes = [dict(treeID=tree, ok=True, type="table", v=list(range(16))) for tree in (23, 19)]
        bundle = dict(build=build, gaps={
            "S4": {"ROGUE-Human-20": {"v": nodes}},
            "S13": {f"session-{i}": {"v": {"classID": 4, "hashes": [row]}} for i, row in enumerate(hashes)},
        })
        fields = {name: v.CALIBRATION_FIELDS[name] for name in bundle["gaps"]}
        with patch.dict(v.CALIBRATION_FIELDS, fields, clear=True):
            self.assertEqual(v.gap_build(bundle, "forever"), build)
            tests = (
                (nodes, dict(specs=specs[1:])),
                (nodes, dict(specs=[specs[0], specs[0], *specs[1:]])),
                (nodes, dict(treeIDs=[19, 23])),
                (nodes, dict(treeIDs=[23, 19, 19])),
                (nodes, dict(trees=trees[::-1])),
                (trees[0], dict(nodeCount=3)),
                (trees[0], dict(nodeList=dict(n=True, v=[[90, 17]]))),
                (trees[0], dict(nodeList=dict(n=1, v=[{"1": 90, "3": 17}]))),
                (trees[0], dict(nodeList=dict(n=1, v=[[90, 90]]))),
                (trees[0], dict(nodeList=dict(n=1, v=[[90, True]]))),
                (hashes[0], dict(treeID=1000)),
                (hashes[0], dict(ok=False)),
                (hashes[0], dict(type="number")),
                (hashes[0], dict(v=list(range(15)))),
                (hashes[0], dict(v=[256] * 16)),
                (hashes[0], dict(v=[False] * 16)),
            )
            for target, changes in tests:
                with self.subTest(changes=changes), patch.dict(target, changes):
                    self.assertEqual(v.gap_build(bundle, "forever"), "missing")
            for bad in (None, True, 0, "4"):
                with patch.dict(bundle["gaps"]["S13"]["session-0"]["v"], classID=bad):
                    self.assertEqual(v.gap_build(bundle, "forever"), "missing")
            extra = dict(classID=4, hashes=[dict(hashes[0])])
            with patch.dict(bundle["gaps"]["S13"], same={"v": extra}):
                self.assertEqual(v.gap_build(bundle, "forever"), build)
                extra["hashes"][0]["v"] = [255] * 16
                self.assertEqual(v.gap_build(bundle, "forever"), "mismatch")
            with patch.dict(bundle["gaps"]["S4"], different={"v": dict(nodes, trees=[
                    dict(trees[0], nodeList=dict(n=1, v=[[17, 90]])), trees[1]])}):
                self.assertEqual(v.gap_build(bundle, "forever"), "mismatch")

    def test_tree_archives_diagnose_missing_current_evidence_independently(self):
        for build, older in (("1.60.1.71346", "1.60.1.71309"), ("1.60.1.71427", "1.60.1.71346")):
            with self.subTest(build=build):
                self._check_tree_history(build, older)

    def _check_tree_history(self, build, older):
        nodes = dict(specs=[dict(specID=8, treeID=22)], treeIDs=[22], trees=[
            dict(treeID=22, nodeCount=1, nodeList=dict(n=1, v=[[44]]))])
        hashes = dict(classID=4, hashes=[dict(treeID=22, ok=True, type="table", v=[0] * 16)])
        bundle = dict(build=build, gaps={"S4": {"a": {"v": nodes}}, "S13": {"b": {"v": hashes}}})
        fields = {name: v.CALIBRATION_FIELDS[name] for name in bundle["gaps"]}
        with patch.dict(v.CALIBRATION_FIELDS, fields, clear=True):
            self.assertEqual(v.gap_build(bundle, "forever"), build)
            for name, session in (("S4", "a"), ("S13", "b")):
                with self.subTest(archive=name), patch.dict(bundle["gaps"][name][session], sourceBuild=older):
                    self.assertEqual(v.gap_build(bundle, "forever"), "mixed")
            # A current hash remains independently usable when S4 is outside the verification scope.
            with patch.dict(v.CALIBRATION_FIELDS, {"S13": fields["S13"]}, clear=True):
                with patch.dict(bundle["gaps"]["S4"]["a"], sourceBuild=older):
                    self.assertEqual(v.gap_build(bundle, "forever"), build)
            # Unrelated older trees cannot justify a currently unbacked hash.
            other = dict(specs=[dict(specID=9, treeID=25)], treeIDs=[25], trees=[
                dict(treeID=25, nodeCount=1, nodeList=dict(n=1, v=[[46]]))])
            with patch.dict(bundle["gaps"]["S4"], a=dict(sourceBuild=older, v=other)):
                self.assertEqual(v.gap_build(bundle, "forever"), "missing")
            old = dict(build=older, gaps={"S4": {"a": {"v": nodes}}, "S13": {"b": {"v": hashes}}})
            self.assertEqual(v.gap_build(old, "forever"), older)

    def test_reputation_geometry_uses_captured_row_kinds_and_rejects_drift(self):
        bundle = aligned_gaps()["forever"]
        panel = next(iter(bundle["gaps"]["W6"].values()))["v"]["ReputationFrame"]
        box = panel["boxes"][0]
        box.update(rowKinds="HS" + "E" * 14, dataProviderSize=16, GetFrameCount=13,
                   frames=dict(total=13, shown=13), GetDerivedExtent=535, GetDerivedScrollRange=126,
                   GetVisibleExtentPercentage=409 / 535, HasScrollableExtent=True)
        self.assertIsNone(v.scroll_gap(panel, "forever"))
        for change, expected in ((dict(rowKinds="?"), "missing"),
                                 (dict(rowKinds="H" + "E" * 15), "mismatch"),
                                 (dict(GetFrameCount=16), "mismatch"),
                                 (dict(GetScrollPercentage=0.5), "mismatch"),
                                 (dict(GetDerivedScrollRange=0), "mismatch")):
            with patch.dict(box, change):
                self.assertEqual(v.scroll_gap(panel, "forever"), expected)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_current_forever_tree_profile_passes_verifier_and_replay(self):
        # Simulate one recollection of S4, S6 and S13 on the current build.
        forever = aligned_gaps(current=True)["forever"]
        groups = ("S4", "S6", "S13")
        profile = "MAGE-Gnome-10"
        gaps = {gid: {profile: forever["gaps"][gid][profile]} for gid in groups}
        bundle = dict(build=forever["build"], gaps=gaps)
        with patch.dict(v.CALIBRATION_FIELDS, {gid: v.CALIBRATION_FIELDS[gid] for gid in groups}, clear=True):
            self.assertEqual(v.gap_build(bundle, "forever"), forever["build"])

        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            snapshot = folder / "snapshot.json"
            snapshot.write_text(json.dumps({"clients": {"forever": bundle}}))
            for gid in groups:
                (folder / (gid + ".json")).write_text(json.dumps({
                    "forever": dict(build=bundle["build"], gaps={gid: gaps[gid]})
                }))
            log = folder / "replay.log"
            env = dict(os.environ, CT_CALIBRATION_DIR=tmp, CT_CALIBRATION_LOG=str(log),
                       CT_PROFILE_SNAPSHOT=str(snapshot))
            # The replay and static providers must read the same current bundle.
            lua = ('package.loaded["checkthat.bundledSnapshot"] = os.getenv("CT_PROFILE_SNAPSHOT"); '
                   'dofile("tests/test_level9_tree_calibration.lua")')
            result = ct.run_luajit(["-e", lua], ct.ROOT, env=env)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(set(log.read_text().splitlines()), {"forever " + gid for gid in groups})

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_error_handler_replay_checks_the_startup_observation(self):
        bundle = aligned_gaps(current=True)["forever"]
        row = next(iter(bundle["gaps"]["H10"].values()))
        observed = row["v"]
        data = dict(build=bundle["build"], gaps={"H10": {"startup": row}})
        with patch.dict(v.CALIBRATION_FIELDS, {"H10": v.CALIBRATION_FIELDS["H10"]}, clear=True):
            self.assertEqual(v.gap_build(data, "forever"), bundle["build"])
            for bad in (dict(earlyLoaded=False), dict(early={}), dict(restored=False)):
                with patch.dict(observed, bad):
                    self.assertEqual(v.gap_build(data, "forever"), "missing")
        with tempfile.TemporaryDirectory() as tmp:
            env = dict(os.environ, CT_CALIBRATION_DIR=tmp)
            observed["early"]["handler"] = "nil"
            Path(tmp, "H10.json").write_text(json.dumps({"forever": data}))
            result = ct.run_luajit(["tests/test_level9_registration_calibration.lua", "forever H10"], ct.ROOT, env=env)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("H10 early", result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_item_replay_checks_both_moves_without_requiring_historical_count(self):
        bundle = aligned_gaps(current=True)["forever"]
        trace = bundle["gaps"]["I10"]["ROGUE-Dwarf-10"]["v"]["pickup1"]
        same, empty = trace[:6], trace[6:]
        # Synthetic second move uses the same item and slot number in a different bag.
        bag, slot = same[2]["args"]
        for row in empty:
            if row.get("cursor") == "item":
                row["cursorId"] = same[0]["cursorId"]
            if row["event"] != "CURSOR_CHANGED":
                row["args"] = [bag if row.get("cursor") == "item" else bag + 1, slot]
        moves = dict(pickup1=same, putdownSame=same, pickup2=empty, putdownEmpty=empty)
        data = dict(build=bundle["build"], gaps={"I10": {"profile": {"v": moves}}})
        with tempfile.TemporaryDirectory() as tmp:
            env = dict(os.environ, CT_CALIBRATION_DIR=tmp)
            def replay():
                Path(tmp, "I10.json").write_text(json.dumps({"forever": data}))
                return ct.run_luajit(["tests/test_level9_storage_calibration.lua", "forever I10"], ct.ROOT, env=env)
            result = replay()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            # A same-slot unlock can arrive before the cursor clears, so the
            # probe may save both complete moves under the first pickup.
            def combined(trace):
                return dict(pickup1=trace, putdownSame=trace, putdownEmpty=trace)
            with patch.dict(moves, combined(same + empty), clear=True), \
                    patch.dict(v.CALIBRATION_FIELDS, {"I10": v.CALIBRATION_FIELDS["I10"]}, clear=True):
                self.assertEqual(v.gap_build(data, "forever"), bundle["build"])
                result = replay()
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                for trace in (same, empty + same, same + same, same + empty[:-1]):
                    with patch.dict(moves, combined(trace), clear=True):
                        self.assertEqual(v.gap_build(data, "forever"), "missing")
                        self.assertNotEqual(replay().returncode, 0)
            for change in (dict(pickup1=empty, putdownSame=empty), dict(pickup2=same, putdownEmpty=same),
                           dict(pickup1=same[:-1], putdownSame=same[:-1])):
                with patch.dict(moves, change):
                    self.assertNotEqual(replay().returncode, 0)
            with patch.dict(empty[1], event="ITEM_UNLOCKED"):
                self.assertNotEqual(replay().returncode, 0)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_busy_event_replay_uses_session_traffic_and_checks_registration(self):
        bundle = aligned_gaps(current=True)["forever"]
        readings = bundle["gaps"]["P9"]
        events = next(iter(readings.values()))["v"]["events"]
        for event, count in (("UNIT_AURA", 2), ("UNIT_HEALTH", 4), ("UNIT_POWER_UPDATE", 10)):
            events[event]["count"] = count
        with tempfile.TemporaryDirectory() as tmp:
            env = dict(os.environ, CT_CALIBRATION_DIR=tmp)
            def replay():
                data = dict(build=bundle["build"], gaps={"P9": readings})
                Path(tmp, "P9.json").write_text(json.dumps({"forever": data}))
                return ct.run_luajit(["tests/test_level9_event_sample_calibration.lua", "forever"], ct.ROOT, env=env)
            result = replay()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            for bad in (dict(registered=False), dict(count=-1), dict(count=0.5), dict(count=10001)):
                with patch.dict(events["UNIT_HEALTH"], bad):
                    self.assertNotEqual(replay().returncode, 0)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_idle_profile_replays_without_binding_credit_and_checks_level_cost(self):
        bundle = aligned_gaps(current=True)["forever"]
        row = next(iter(bundle["gaps"]["M15"].values()))
        values = row["v"]
        for key, inputs in {"UnitXPMax(player)": [900], "GetXPExhaustion": [320],
                            "IsResting": [False], "IsOutdoors": [True], "IsIndoors": [False],
                            "GetNumBindings": [286], "GetNumMacros": [11, 2],
                            "BNGetNumFriends": [17, 3, 4, 1]}.items():
            values[key]["v"] = inputs
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp, "replay.log")
            env = dict(os.environ, CT_CALIBRATION_DIR=tmp, CT_CALIBRATION_LOG=str(log))
            def replay():
                Path(tmp, "M15.json").write_text(json.dumps({"forever": dict(
                    build=bundle["build"], gaps={"M15": {"MAGE-Gnome-2": row}})}))
                return ct.run_luajit(["tests/test_level9_idle_calls_calibration.lua", "forever M15"], ct.ROOT, env=env)
            result = replay()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(log.read_text().splitlines(), ["forever M15"])
            values["UnitXPMax(player)"]["v"] = [901]
            result = replay()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("UnitXPMax", result.stdout + result.stderr)

    def test_inventory_distinguishes_partial_coverage_and_usable_templates(self):
        fresh = dict(n=0, v={}, build="2")
        older = dict(n=1, v=[False], build="1")
        unknown = dict(n=1, v={})
        bad = dict(n=0, v=[1], build="2")
        bundle = dict(build="2", functions={
            "A": {"": fresh}, "B": {"1": fresh, "2": older, "3": unknown},
            "C": {"1": older}, "D": {"": bad}, "E": {},
        })
        self.assertEqual(v.value_inventory(bundle, "2"), dict(
            apis=4, allCurrent=1, someCurrent=1, noneCurrent=2,
            templates=6, current=2, stale=2, unknown=1, invalid=1))
        self.assertEqual(v.value_inventory(bundle, "3")["current"], 0)
        self.assertEqual(v.value_build(dict(build="2", functions={"D": {"": bad}})), "missing")

    def test_value_bundle_needs_a_reading_from_its_declared_build(self):
        templates = {"old": dict(build="1", n=1, v=[True]), "legacy": dict(n=0, v={})}
        bundle = dict(build="2", functions={"Read": templates})
        self.assertEqual(v.value_build(bundle), "missing")
        for invalid in (dict(build="2", n=True, v=[]), dict(build="2", n=0), dict(build="2", err="failed")):
            with patch.dict(templates, current=invalid):
                self.assertEqual(v.value_build(bundle), "missing")
        templates["current"] = dict(build="2", n=0, v={})
        self.assertEqual(v.value_build(bundle), "2")

    def test_failed_item_lookup_requires_matching_returns_and_ordered_callbacks(self):
        gaps = aligned_gaps()
        for client, bundle in gaps.items():
            row = next(iter(bundle["gaps"]["I4"].values()))["v"]
            events, answers = row["events"], row["answers"]
            self.assertEqual(v.gap_build(bundle, client), bundle["build"])
            for target, changes, expected in (
                (row, dict(events=events[:1]), "missing"),
                (row, dict(events=events[::-1]), "mismatch"),
                (events[0], dict(success=0), "missing"),
                (events[1], dict(success=True), "mismatch"),
                (events[1], dict(time=True), "missing"),
                (events[1], dict(time=events[0]["time"] + 1), "mismatch"),
                (row, dict(request={"n": 1, "v": []}), "mismatch"),
                (answers, dict(link={}), "missing"),
                (answers["zero"], dict(info={"n": False, "v": []}), "missing"),
                (answers["text"], dict(globalInstant={"missing": True} if client == "era" else {"n": 0, "v": []}), "mismatch"),
                (answers["nilId"], dict(instant={"err": ""}), "missing"),
            ):
                with self.subTest(client=client, changes=changes), patch.dict(target, changes):
                    self.assertEqual(v.gap_build(bundle, client), expected)

    def test_reload_and_scroll_calibration_rejects_incomplete_and_divergent_sessions(self):
        bundles = aligned_gaps()
        for client, bundle in bundles.items():
            self.assertEqual(v.gap_build(bundle, client), bundle["build"])
            def last(group):
                return list(bundle["gaps"][group].values())[-1]["v"]
            dep, lod, panel = last("H3"), last("H5"), last("W6")["ReputationFrame"]
            cases = [
                (dep["a"], dict(order=["ADDON_LOADED", "file"]), "mismatch"),
                (dep["b"]["fileScope"], dict(depAAddonLoadedSeen=1), "missing"),
                (dep["b"]["addonLoaded"], dict(previousSession={}), "missing"),
                (dep["b"]["addonLoaded"]["previousSession"], dict(depACounter=dep["depACounterNow"]), "mismatch"),
                (lod["record"]["ADDON_LOADED"], dict(counterBefore=lod["counterNow"]), "mismatch"),
                (lod["record"], dict(fileScope={"db": "table", "loggedIn": True}), "mismatch"),
                (lod["load"], dict(n=1), "mismatch"),
                (lod["loadedBefore"], dict(v=[False]), "missing"),
            ]
            if client == "era":
                scroll = panel["scrollFrames"][0]
                cases.extend([(panel, dict(scrollFrames=[]), "missing"), (scroll, dict(offset=False), "missing"),
                              (scroll, dict(range=1), "mismatch"), (panel, dict(fauxOffsetFn=False), "mismatch")])
            else:
                box = panel["boxes"][0]
                cases.extend([(box, dict(frames={"shown": 5}), "missing"), (box, dict(GetDerivedExtent=181), "mismatch"),
                              (box, dict(GetFrameCount=4), "mismatch"), (box, dict(GetWidth=float("nan")), "missing"),
                              (box, dict(HasScrollableExtent=True), "mismatch")])
                with patch.dict(box, GetDerivedExtent=180, GetWidth=363, GetExtent=123):
                    self.assertEqual(v.gap_build(bundle, client), bundle["build"])
            for target, changes, expected in cases:
                with self.subTest(client=client, changes=changes), patch.dict(target, changes):
                    self.assertEqual(v.gap_build(bundle, client), expected)

    def test_calibration_diagnostics_identify_all_groups_without_session_data(self):
        bundle = aligned_gaps()["era"]
        del bundle["gaps"]["H3"]
        bundle["gaps"]["W6"]["private session"] = {"v": {}}
        with patch.object(v.sys, "stderr") as stream:
            self.assertEqual(v.gap_build(bundle, "era", diagnose=True), "missing")
        lines = "".join(call.args[0] for call in stream.write.call_args_list)
        self.assertIn("era H3: missing", lines)
        self.assertIn("era W6: ambiguous", lines)
        self.assertNotIn("private", lines)

    def test_widget_calibration_requires_protection_and_getter_outcomes(self):
        bundles = aligned_gaps()
        for client, bundle in bundles.items():
            secure = next(iter(bundle["gaps"]["W19"].values()))["v"]
            types = next(iter(bundle["gaps"]["W23"].values()))["v"]["types"]
            self.assertEqual(v.gap_build(bundle, client), bundle["build"])
            for target, changes, expected in (
                (secure["protected"], dict(v=[True, False]), "mismatch"),
                (types, dict(Button={}), "missing"),
                (types["EditBox"]["getters"], dict(IsProtected=[0, 0]), "missing"),
                (types["Texture"]["getters"], dict(CanChangeProtectedState=False), "mismatch"),
                (types["Frame"]["getters"], dict(GetBoundsRect=[]), "missing"),
                (types["Line"]["getters"], dict(GetLeft={"isNil": True}), "missing"),
                (types["FontString"]["getters"], dict(GetName=[]), "missing"),
                (types["Slider"]["getters"], dict(GetScript={"err": ""}), "missing"),
            ):
                with self.subTest(client=client, changes=changes), patch.dict(target, changes):
                    self.assertEqual(v.gap_build(bundle, client), expected)

    def test_demand_load_requires_every_addon_and_exact_return_shapes(self):
        for client, bundle in aligned_gaps().items():
            group = bundle["gaps"]["H4"]
            data = next(iter(group.values()))["v"]
            addon, row = next(iter(data["addons"].items()))
            partial = {name: record for name, record in data["addons"].items() if name != addon}
            with patch.dict(v.CALIBRATION_FIELDS, {"H4": v.CALIBRATION_FIELDS["H4"]}, clear=True):
                self.assertEqual(v.gap_build(bundle, client), bundle["build"])
                for target, change, expected in (
                    (data, dict(addons=partial), "missing"),
                    (data, dict(addons=partial, absent=data["absent"] + [data["absent"][0]]), "missing"),
                    (data, dict(skipped=[addon]), "missing"),
                    (data, dict(invented=dict(n=2, v=[False, "OTHER"])), "mismatch"),
                    (row, dict(load=dict(n=1, v=[True])), "missing"),
                    (row, dict(load=dict(n=2, v=[False])), "missing"),
                    (row, dict(lod=dict(n=1, v=[1])), "missing"),
                    (row, dict(loadedBefore=dict(n=2, v=[False, 0])), "missing"),
                    (row, dict(load=dict(n=2, v=[True]), loadedAfter=dict(n=2, v=[False, False])), "mismatch"),
                ):
                    with self.subTest(client=client, fields=list(change)), patch.dict(target, change):
                        self.assertEqual(v.gap_build(bundle, client), expected)

    def test_focused_forever_samples_require_complete_probe_sets(self):
        bundle = aligned_gaps()["forever"]
        def value(name):
            return next(iter(bundle["gaps"][name].values()))["v"]

        templates, links, tooltip = value("W12"), value("I20"), value("T3")
        rejected = {name: row for name, row in templates["templates"].items() if row.get("err")}
        self.assertEqual(len(rejected), 53)
        templates.update(templates=rejected, count=len(rejected))
        self.assertEqual(v.gap_build(bundle, "forever"), bundle["build"])
        for target, change in (
            (templates, dict(templates=dict(list(rejected.items())[1:]), count=52)),
            (templates, dict(count=True)),
            (links, dict(samples=links["samples"][:-1])),
            (links, dict(missing=1)),
            (tooltip, dict(bags={"0:1": {}})),
            (tooltip, dict(spells={"1": {}, "2": {}})),
            (tooltip, dict(aura={"unitAura": {}})),
        ):
            with self.subTest(fields=list(change)), patch.dict(target, change):
                self.assertEqual(v.gap_build(bundle, "forever"), "missing")

    def test_current_loot_requires_the_same_window_from_ready_to_close(self):
        bundle = aligned_gaps()["forever"]
        record = next(iter(bundle["gaps"]["I9"].values()))
        data = record["v"]
        start, opened, close = data["order"][:2] + data["order"][-1:]
        with patch.dict(v.CALIBRATION_FIELDS, {"I9": ("ready", "opened", "order")}, clear=True):
            self.assertEqual(v.gap_build(bundle, "forever"), bundle["build"])
            for bad in ([close], [opened, start, close], [start, opened, opened, close],
                        [start, opened, dict(close, event="LOOT_SLOT_CHANGED")],
                        [start, dict(opened, args=[True, False]), close]):
                with self.subTest(order=bad), patch.dict(data, order=bad):
                    self.assertEqual(v.gap_build(bundle, "forever"), "missing")
            with patch.dict(record, sourceBuild="1.60.1.71309"), patch.dict(data, order=[close]):
                self.assertEqual(v.gap_build(bundle, "forever"), "mixed")

    def test_item_fields_cannot_certify_malformed_packed_data(self):
        gaps = aligned_gaps()
        for client, bundle in gaps.items():
            row = next(iter(bundle["gaps"]["I6"].values()))["v"]
            items = row["items"]
            full = json.loads(items["2589"])
            with patch.dict(v.CALIBRATION_FIELDS, {"I6": ("items",)}, clear=True):
                self.assertEqual(v.gap_build(bundle, client), bundle["build"])
                for bad in ({"p": False}, {k: n for k, n in full.items() if k != "r"},
                            dict(full, s=0), dict(full, p=-1), dict(full, t=0)):
                    with self.subTest(client=client, bad=bad), patch.dict(items, {"2589": json.dumps(bad)}):
                        self.assertEqual(v.gap_build(bundle, client), "missing")
                with patch.dict(items):
                    items["999999"] = items.pop("2589")
                    self.assertEqual(v.gap_build(bundle, client), "missing")

    def test_current_forever_item_fields_require_exact_recorded_ids(self):
        bundle = aligned_gaps()["forever"]
        current = next(iter(bundle["gaps"]["I6"].values()))
        items = current["v"]["items"]
        historical = dict(sourceBuild="1.60.1.71309",
                          v=dict(complete=True, items={key: row for key, row in items.items() if key not in I6_SYNTHETIC_IDS}))
        rows = {"current": current, "historical": historical}
        with patch.dict(v.CALIBRATION_FIELDS, {"I6": ("items",)}, clear=True), patch.dict(bundle["gaps"], I6=rows):
            self.assertEqual(v.gap_build(bundle, "forever"), bundle["build"])
            with patch.dict(items):
                removed = items.pop("18813")
                self.assertEqual(v.gap_build(bundle, "forever"), "missing")
                items["999999"] = removed
                self.assertEqual(v.gap_build(bundle, "forever"), "missing")
            with tempfile.TemporaryDirectory() as tmp, patch.object(ct, "ROOT", tmp), patch.dict(rows):
                del rows["current"]
                self.assertEqual(v.gap_build(bundle, "forever"), "mixed")

    def test_calibration_bundles_need_actual_observations_for_live_credit(self):
        source = Path(ct.ROOT) / "tools/clients"
        gaps = aligned_gaps()
        with tempfile.TemporaryDirectory() as tmp, patch.object(ct, "ROOT", tmp):
            root = Path(tmp) / "tools/clients"
            root.mkdir(parents=True)
            clients = {cl: {"build": "1", "functions": {"Read": {"": {"build": "1", "n": 0, "v": {}}}}}
                       for cl in ct.CLIENT_ALIAS}
            for cl in clients:
                census = json.loads((source / (cl + ".json")).read_text())
                (root / (cl + ".json")).write_text(json.dumps({"build": "1", "enums": census["enums"]}))
                for rows in gaps[cl]["gaps"].values():
                    for row in rows.values():
                        row.pop("sourceBuild", None)
                gaps[cl]["build"] = "1"
            # Synthetic build 1 uses the legacy backpack parent.
            frames = gaps["forever"]["gaps"]["W13"]["ROGUE-Dwarf-10"]["v"]["frames"]
            frames["BackpackTokenFrame"]["parent"] = "ContainerFrame1"

            def read_builds():
                for filename, data in (("values", clients), ("gaps", gaps)):
                    (root / ("measured-" + filename + ".json")).write_text(json.dumps({"clients": data}))
                return v.provenance()

            def check(key=None, status=None):
                self.builds = read_builds()
                report = self.report()
                self.assertTrue(report["offlinePassed"])
                self.assertTrue(report["clients"]["forever"]["verified"])
                self.assertEqual(report["verified"], key is None)
                if key:
                    self.assertEqual(self.builds["era"][key], status)

            rules = json.loads((source / "forever.json").read_text())["enums"]["GameRule"]
            m4 = next(iter(gaps["forever"]["gaps"]["M4"].values()))["v"]

            with patch.dict(m4, rules={"Other": {"float": 0, "active": True}}, n=1):
                self.assertEqual(read_builds()["forever"]["gaps"], "missing")
            with patch.dict(m4, preservesFalse=False):
                self.assertEqual(v.rule_gap(m4, "1", rules, {}), "missing")
            with patch.dict(m4, invalid={"active": {"err": "usage"}}):
                self.assertEqual(v.rule_gap(m4, "1", rules, {}), "missing")
            row = m4["rules"]["PvPRuleset"]
            for bad in (False, float("nan"), float("inf"), None):
                with patch.dict(row, float=bad):
                    self.assertEqual(v.rule_gap(m4, "1", rules, {}), "missing")
            with patch.dict(row, active=False):
                template = dict(build="1", n=1, v={"1": False})
                functions = {"C_GameRules.IsGameRuleActive": {str(rules["PvPRuleset"]): template}}
                self.assertIsNone(v.rule_gap(m4, "1", rules, functions))
                template["v"]["1"] = True
                with patch.dict(clients["forever"]["functions"], functions):
                    self.builds = read_builds()
                    self.assertEqual(self.builds["forever"]["gaps"], "mismatch")
                    self.assertFalse(self.report()["clients"]["forever"]["verified"])
                template["v"]["1"] = 0
                self.assertEqual(v.rule_gap(m4, "1", rules, functions), "mismatch")
                template["build"] = "0"
                self.assertIsNone(v.rule_gap(m4, "1", rules, functions))
            check()
            with patch.dict(clients["era"], functions={}):
                check("values", "missing")
            with patch.dict(clients["era"], functions={"Read": {"": {}}}):
                check("values", "missing")
            with patch.dict(gaps["era"], gaps={}):
                check("gaps", "missing")
            readings = gaps["era"]["gaps"]
            with patch.dict(next(iter(gaps["forever"]["gaps"]["I3"].values()))["v"], norepair={}):
                self.assertEqual(v.gap_build(gaps["forever"], "forever"), "missing")
            for group in ("M3", "M4", "C7", "U10", "I15", "I14", "I17", "S4", "S6", "S13", "P9", "W22"):
                with self.subTest(group=group), patch.dict(gaps["forever"]["gaps"], {group: {}}):
                    self.assertEqual(v.gap_build(gaps["forever"], "forever"), "missing")
            for group in ("H4", "H12", "M13", "M15", "M17", "I12", "I13", "T3", "S2", "S3", "S5", "U12", "M5", "W22", "P9"):
                with self.subTest(group=group), patch.dict(readings, {group: {}}):
                    self.assertEqual(v.gap_build(gaps["era"], "era"), "missing")
            forever = gaps["forever"]
            with patch.dict(forever["gaps"], S6={"one": {"v": [{}]}}):
                self.assertEqual(v.gap_build(forever, "forever"), "missing")
            with patch.dict(next(iter(forever["gaps"]["I14"].values()))["v"], items=0):
                self.assertEqual(v.gap_build(forever, "forever"), "missing")
            for row in forever["gaps"]["I17"].values():
                with patch.dict(forever["gaps"], I17={"only": row}):
                    self.assertEqual(v.gap_build(forever, "forever"), "missing")
            with patch.dict(readings, M5={k: r for k, r in readings["M5"].items() if "err" in r}):
                check("gaps", "missing")
            sessions = gaps["forever"]["gaps"]["I13"]
            with patch.dict(sessions, {k: r for k, r in sessions.items() if "quests" not in r["v"]}, clear=True):
                self.assertEqual(v.gap_build(gaps["forever"], "forever"), "missing")
            for client in ("era", "forever"):
                bundle = gaps[client]
                captures = bundle["gaps"]["W13"]
                complete = next(r for r in captures.values() if r["v"].get("complete"))
                for frames in ({"Unknown": {"root": True}}, {"ActionButton1": {"parent": "Unknown"}},
                               {"ActionBarActionEventsFrame": {"root": True}}):
                    with patch.dict(captures, {"only": {"v": {"complete": True, "frames": frames}}}, clear=True):
                        self.assertEqual(v.gap_build(bundle, client), "missing")
                with patch.dict(captures, duplicate=complete):
                    self.assertEqual(v.gap_build(bundle, client), "ambiguous")
                for key in ["ActionButton1", "ActionBarActionEventsFrame"] + (["BackpackTokenFrame"] if client == "forever" else []):
                    with patch.dict(complete["v"]["frames"], {key: {}}):
                        self.assertEqual(v.gap_build(bundle, client), "missing")
            for capture in ({"frames": {"Root": {"root": True}}}, {"complete": True, "frames": [1]}):
                with patch.dict(readings, W13={"one": {"v": capture}}):
                    self.assertEqual(v.gap_build(gaps["era"], "era"), "missing")
            with patch.dict(readings, W6={}):
                check("gaps", "missing")
            with patch.dict(readings, W6={"one": {"v": {"FriendsFrame": {}}}}):
                check("gaps", "missing")
            with patch.dict(readings, W7={"one": {"v": {"samples": "failed"}}}):
                check("gaps", "missing")
            with patch.dict(readings, H6={"one": {"error": "failed"}}):
                check("gaps", "missing")
            with patch.dict(next(iter(readings["H9"].values()))["v"], enable={}):
                check("gaps", "missing")
            with patch.dict(next(iter(readings["H10"].values()))["v"], restore={}):
                check("gaps", "missing")
            with patch.dict(readings, I10={"one": {"v": {"burst1": [{"event": "CURSOR_CHANGED"}]}}}):
                check("gaps", "missing")
            forever = gaps["forever"]
            with patch.dict(forever["gaps"], I10=readings["I10"]):
                self.assertEqual(v.gap_build(forever, "forever"), "missing")
            with patch.dict(next(iter(readings["I7"].values()))["v"], PLAYER_INTERACTION_MANAGER_FRAME_SHOW={}):
                check("gaps", "missing")
            with patch.dict(forever["gaps"], U4={"one": {"err": "secret number value"}}):
                self.assertEqual(v.gap_build(forever, "forever"), "missing")
            for key in ("C1", "C2"):
                summary = next(r for r in readings[key].values() if "rows" not in r["v"]
                               and "chunks" not in r["v"].get("GetMacroIcons", {}))
                with patch.dict(readings, {key: {"one": summary}}):
                    self.assertEqual(v.gap_build(gaps["era"], "era"), "missing")
            with patch.dict(readings, U6={"one": {"v": {"dead": {"reaction": {}}}}}):
                self.assertEqual(v.gap_build(gaps["era"], "era"), "missing")
            with patch.dict(next(iter(readings["S11"].values()))["v"], playerBank=False):
                self.assertEqual(v.gap_build(gaps["era"], "era"), "missing")
            for group, key in (("H1", "loaded"), ("H2", "locale"), ("H7", "loaded"),
                               ("M1", "calendarMinusGameMinutes"), ("W1", "effective")):
                with patch.dict(next(iter(readings[group].values()))["v"], {key: False}):
                    self.assertEqual(v.gap_build(gaps["era"], "era"), "missing")
            with patch.dict(next(iter(readings["I6"].values()))["v"], complete=False):
                self.assertEqual(v.gap_build(gaps["era"], "era"), "missing")
            for group in ("I6", "H1", "H2", "H7", "M1", "I16", "I18", "W1",
                          "C5", "M11", "M12", "S8", "S11", "U6", "U7", "U8",
                          "C1", "C2", "C3", "C4", "P7", "I3", "I7", "I9", "I10", "I19", "I20", "U1", "U2", "U3", "U4", "U9",
                          "U11", "U13", "U14", "M6", "M7", "M8"):
                with self.subTest(group=group), patch.dict(readings, {group: {}}):
                    check("gaps", "missing")
            with patch.dict(readings["W6"], duplicate=next(iter(readings["W6"].values()))):
                check("gaps", "ambiguous")
            with patch.dict(next(iter(readings["H5"].values())), sourceBuild="older"):
                check("gaps", "mixed")

    def setUp(self):
        self.plan = ct.merge_sections(ct.load_yaml(os.path.join(ct.ROOT, "examples/RowCheck/plans/row.yaml")))
        self.required, self.runs, self.seeds, self.builds, self.probes = {}, {}, {}, {}, {}
        self.got = {"clients": ["era", "forever"], "builds": {}, "results": [], "measuredCalls": {"era": {}, "forever": {}}}
        for cl, flavor in ct.CLIENT_ALIAS.items():
            self.required[cl] = {"row.restore": ["offset"]}
            self.seeds[cl] = detected_seeds("1")
            self.builds[cl] = dict(census="1", values="1", gaps="1")
            self.probes[cl] = {"status": "matched", "build": "1"}
            self.got["builds"][cl] = "1"
            steps = {}
            for step in self.plan["sections"][0]["steps"]:
                attempt = {"n": 1, "verdict": "pass", "claimed": "pass", "evidence": "matched",
                           "outcomes": [{"result": "pass"} for _ in step["assertions"]]}
                if step.get("auto"):
                    attempt["by"] = "auto"
                steps[step["id"]] = {"verdict": "pass", "attempts": [attempt]}
            self.got["results"].append(dict(client=cl, name="selection", scenario="row.restore", ok=True,
                                             predicts=list(steps), checks=["offset"]))
            self.runs[cl+"-private"] = dict(addon="RowCheck", planTitle="Row selection", client=flavor,
                                           endedAt=123, targetVersion="0.1.0", build="1", steps=steps,
                                           character="Private User", planDigest=ct.encode(self.plan).split("!")[2])

    def report(self, **kw):
        return v.assess(self.plan, "0.1.0", self.required, self.got, self.seeds, self.builds, self.probes,
                        self.runs, **kw)

    def test_absence_evidence_keeps_raw_reads_and_does_not_hide_other_gaps(self):
        self.assertEqual(self.report()["format"], 20)
        self.got["nilReads"] = {"era": (11509, ["OptionalBags", "Typo"])}
        self.got["expectedAbsent"] = {"era": ["OptionalBags"]}
        report = self.report()
        self.assertEqual(report["format"], 20)
        era = report["clients"]["era"]
        self.assertEqual(era["confidence"]["nilReads"], ["OptionalBags", "Typo"])
        self.assertEqual(era["confidence"]["expectedAbsent"], ["OptionalBags"])
        self.assertFalse(era["offlinePassed"])
        self.assertTrue(report["clients"]["forever"]["offlinePassed"])

    def test_pinned_verification_needs_both_source_loads_and_every_control(self):
        pins = {"era": "a" * 40, "forever": "b" * 40}
        self.got["uiSourceProviders"] = dict(era=12, forever=21)
        for seed in self.seeds.values():
            seed["confidence"]["uiSourceProviders"] = 20
            seed["source"] = "enabled"
        block = dict(total=1, passed=1, interface=11509, build="1", measuredCalls={},
                     confidence=dict(level="HIGH", uiSourceProviders=3))
        def report():
            return self.report(pins=pins, blocks={"era": block})
        self.assertTrue(report()["offlinePassed"])
        self.assertEqual(report()["clients"]["era"]["uiSourcePin"], pins["era"])
        self.assertNotIn("uiSourcePin", self.report()["clients"]["era"])
        for row, key, value in ((self.got["uiSourceProviders"], "era", 0),
                                (self.seeds["era"]["confidence"], "uiSourceProviders", None),
                                (self.seeds["era"], "source", "skipped"),
                                (block["confidence"], "uiSourceProviders", False)):
            with self.subTest(key=key), patch.dict(row, {key: value}):
                data = report()
                self.assertFalse(data["offlinePassed"])
                self.assertFalse(data["clients"]["era"]["verified"])
                self.assertTrue(data["clients"]["forever"]["offlinePassed"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_required_scenario_cannot_run_without_providers_in_pin_mode(self):
        addon = Path(ct.ROOT) / "examples/RowCheck"
        with patch.dict(os.environ, {name: "" for name, _ in ct.UI_SOURCE_VARS}):
            result = ct.addon_tests(addon, client="era", check_scenarios=self.required, require_ui_source=("era",))
        self.assertEqual(result["uiSourceProviders"]["era"], 0)
        self.assertNotEqual(ct.confidence_report(result)["era"]["level"], "HIGH")

    def test_source_mode_requires_explicit_opt_in_and_two_checkouts(self):
        env = {name: "/missing/pins/" + client for name, client in ct.UI_SOURCE_VARS}
        with patch.dict(os.environ, env), patch.object(v, "run") as run:
            run.side_effect = lambda args: any(os.environ.get(name) for name in env)
            self.assertFalse(v.command(SimpleNamespace(ui_source=False)))
            self.assertEqual(v.command(SimpleNamespace(ui_source=True)), 2)
            self.assertEqual(run.call_count, 1)
            self.assertTrue(env.items() <= os.environ.items())

    def test_verification_runs_independent_blocks_together_with_explicit_serial_option(self):
        from threading import Barrier
        started = Barrier(2, timeout=3)
        targets = {c: c + ".toc" for c in ct.CLIENT_ALIAS}
        def run(plan, root, reqs, client, target):
            self.assertEqual(target, targets[client])
            started.wait()
            return client
        with patch.object(v, "verify_block", side_effect=run):
            results = v.verify_blocks({}, ".", None, targets, None)
        self.assertEqual(list(results.items()), [(c, c) for c in targets])
        with patch.object(v, "verify_block", return_value={}) as serial:
            v.verify_blocks({}, ".", None, targets, 1)
            self.assertEqual([call.args[3] for call in serial.call_args_list], list(targets))

    def test_event_requirement_blocks_verification_despite_passing_checks(self):
        self.required["era"]["row.restore"] = {"checks": ["offset"], "eventSequence": ["ADDON_LOADED"] * 2}
        row = next(r for r in self.got["results"] if r["client"] == "era")
        row["matchedEvents"] = ["ADDON_LOADED"]
        report = self.report()
        self.assertFalse(report["offlinePassed"])
        self.assertFalse(report["verified"])
        self.assertEqual(report["clients"]["era"]["scenarios"][0]["missingEvents"], ["ADDON_LOADED"])
        row["matchedEvents"].append("ADDON_LOADED")
        self.assertTrue(self.report()["verified"])

    def test_foreign_or_swapped_offline_target_stops_before_replay(self):
        folder = os.path.join(ct.ROOT, "examples/RowCheck")
        args = SimpleNamespace(addon=folder, plan=os.path.join(folder, "plans/row.yaml"),
                               scenarios=None, expect_version="0.1.0", offline_only=True, probe=None, hooks=None)
        for wrong in ("RowCheck/RowCheck_Vanilla.toc", "HelloCT/HelloCT_Camelot.toc"):
            plan = ct.load_yaml(args.plan)
            era = "RowCheck/RowCheck_Vanilla.toc"
            plan["offline"] = dict(level=9, toc=era, tocs=dict(era=era, forever=wrong), steps=[dict(wait=1)])
            self.assertEqual(ct.validate(plan), [])
            with self.subTest(wrong=wrong), patch.object(ct, "load_yaml", return_value=plan), \
                    patch.object(ct, "replay_flow", side_effect=AssertionError("reached replay")):
                with self.assertRaisesRegex(ValueError, "offline.tocs.forever"):
                    v.run(args)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_shared_toc_uses_selected_interface_and_addon_name(self):
        with tempfile.TemporaryDirectory() as d:
            folder = Path(d) / "checkout"
            folder.mkdir()
            (folder / "RowCheck.toc").write_text("## Interface: 11509, 16001\nCore.lua\n")
            (folder / "Core.lua").write_text("""
local addon = ...
CheckThat.Entry(addon, "client", function()
    return select(4, GetBuildInfo())
end)
""")
            toc = "checkout/RowCheck.toc"
            plan = ct.load_yaml(os.path.join(ct.ROOT, "examples/RowCheck/plans/row.yaml"))
            targets = ct.addon_tocs(str(folder))
            for client, interface in (("era", 11509), ("forever", 16001)):
                step = {"call": {"addon": "RowCheck", "entry": "client"}, "returns": [interface]}
                plan["offline"] = dict(level=9, toc=toc, tocs=dict(era=toc, forever=toc), steps=[step])
                self.assertEqual(ct.validate(plan), [])
                block = v.verify_block(plan, d, None, client, targets[client])
                self.assertEqual(block["passed"], 1, block)
                self.assertEqual(block["interface"], interface)
                self.assertEqual(block["build"], v.provenance()[client]["census"])
                self.assertEqual(block["confidence"]["level"], "HIGH")
                self.assertEqual(block["measuredCalls"], {})

            # Standalone runs retain the checkout name and the default interface without --client.
            step["call"]["addon"] = "checkout"
            for client, interface in ((None, 11509), ("forever", 16001)):
                step["returns"] = [interface]
                info = {}
                result = ct.offline_plan(plan, d, info=info, client=client)
                self.assertEqual(result[0]["result"], "pass", result)
                self.assertEqual(info["interface"], interface)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_block_attributes_injected_event_payloads_per_client(self):
        with tempfile.TemporaryDirectory() as d:
            folder = Path(d) / "RowCheck"
            folder.mkdir()
            (folder / "RowCheck.toc").write_text("## Interface: 11509, 16001\nCore.lua\n")
            (folder / "Core.lua").write_text("""
local addon = ...
local f = CreateFrame("Frame")
f:RegisterEvent("ACCOUNT_MONEY")
f:SetScript("OnEvent", function(self, event) self.last = event end)
CheckThat.Entry(addon, "read", function() return f.last end)
""")
            toc = "RowCheck/RowCheck.toc"
            plan = ct.load_yaml(Path(ct.ROOT) / "examples/RowCheck/plans/row.yaml")
            plan["offline"] = dict(level=9, toc=toc, tocs=dict(era=toc, forever=toc), steps=[
                dict(event=dict(name="ACCOUNT_MONEY")),
                dict(call=dict(addon="RowCheck", entry="read"), returns=["ACCOUNT_MONEY"])])
            targets = ct.addon_tocs(str(folder))
            for client in ct.CLIENT_ALIAS:
                block = v.verify_block(plan, d, None, client, targets[client])
                self.assertEqual(block["passed"], 2, block)
                confidence = block["confidence"]
                self.assertEqual(confidence["level"], "PARTIAL" if client == "era" else "HIGH")
                self.assertEqual(confidence.get("chosenDefaults", []),
                                 ["eventPayloads.ACCOUNT_MONEY"] if client == "era" else [])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_offline_block_forces_verification_errors(self):
        with tempfile.TemporaryDirectory() as d:
            folder = Path(d) / "RowCheck"
            folder.mkdir()
            (folder / "RowCheck.toc").write_text("## Interface: 11509, 16001\nCore.lua\n")
            (folder / "Core.lua").write_text("""
local addon, ns = ...
CheckThat.Entry(addon, "inspect", function(mode)
    if mode == "protected" then
        SetMoveEnabled(true)
    elseif mode == "frozen" then
        ns.t = table.freeze({ value = 1 })
        ns.t.value = 2
    elseif mode == "dynamic" then
        ns.t = table.freeze({ value = 1 })
        assert(loadstring("local t = ...; t.value = 2"))(ns.t)
    elseif mode == "callback" then
        seterrorhandler(function() end)
        securecallfunction(function() error("private callback failure") end)
    end
    return true
end)
""")
            targets = ct.addon_tocs(str(folder))
            toc = "RowCheck/RowCheck.toc"
            plan = ct.load_yaml(Path(ct.ROOT) / "examples/RowCheck/plans/row.yaml")
            for client, target in targets.items():
                for mode in ("protected", "callback", "frozen", "dynamic", "clean"):
                    with self.subTest(client=client, mode=mode):
                        call = dict(addon="RowCheck", entry="inspect", args=[mode])
                        plan["offline"] = dict(level=9, toc=toc, tocs=dict(era=toc, forever=toc),
                                               steps=[dict(call=call, returns=[True]), dict(reload=True)])
                        ordinary = ct.offline_plan(plan, d, client=client)
                        # The TOC guard rejects direct writes immediately. A dynamic write still needs the reload audit.
                        expected = "fail" if mode == "frozen" else "pass"
                        self.assertEqual([s["result"] for s in ordinary], [expected, "pass"])
                        if mode == "frozen":
                            self.assertIn("cannot modify a frozen table", json.dumps(ordinary[0]))
                        block = v.verify_block(plan, d, None, client, target)
                        self.assertNotIn("private callback failure", json.dumps(block))
                        if mode == "clean":
                            self.assertEqual(block["confidence"]["level"], "HIGH", block)
                        else:
                            self.assertLess(block["passed"], block["total"], block)
                            self.assertEqual(block["confidence"]["level"], "LOW", block)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_rowcheck_block_loads_the_same_run_api_as_addon_tests(self):
        folder = Path(ct.ROOT) / "examples/RowCheck"
        plan = ct.load_yaml(folder / "plans/row.yaml")
        era = "RowCheck/RowCheck_Vanilla.toc"
        step = {"call": {"addon": "RowCheck", "entry": "position"}}
        plan["offline"] = dict(level=9, toc=era, tocs=dict(era=era), steps=[step])
        block = v.verify_block(plan, str(folder.parent), None, "era", ct.addon_tocs(str(folder))["era"])
        self.assertEqual(block["passed"], 1, block)
        self.assertEqual(block["confidence"]["level"], "HIGH")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_block_reports_actual_approximations_without_payloads(self):
        with tempfile.TemporaryDirectory() as d:
            folder = Path(d) / "RowCheck"
            folder.mkdir()
            (folder / "RowCheck.toc").write_text("## Interface: 11509\nCore.lua\n")
            (folder / "Core.lua").write_text("""
local addon = ...
CheckThat.Entry(addon, "inspect", function()
    UnitName("private-unit")
    UnitHasPowerType("party3", 1)
    GetBattlefieldMapIconScale()
    GetNumDisplayChannels()
    return true
end)
""")
            toc = "RowCheck/RowCheck.toc"
            plan = ct.load_yaml(os.path.join(ct.ROOT, "examples/RowCheck/plans/row.yaml"))
            step = {"call": {"addon": "RowCheck", "entry": "inspect"}, "returns": [True]}
            plan["offline"] = dict(level=9, toc=toc, tocs=dict(era=toc), steps=[step],
                                   mocks={"UnitName": {"args": ["player"], "returns": ["fixture"]}})
            block = v.verify_block(plan, d, None, "era", ct.addon_tocs(str(folder))["era"])
            self.assertEqual(block["passed"], 1, block)
            self.assertEqual(block["measuredCalls"]["UnitHasPowerType"]["nearest"], 1)
            self.assertNotIn("party3", json.dumps(block))
            self.assertNotIn("private-unit", json.dumps(block))
            self.assertEqual(block["confidence"]["mockAnswers"], {"UnitName": {"unmatched": 1}})
            self.assertEqual(block["confidence"]["level"], "PARTIAL")
            self.assertIn("GetBattlefieldMapIconScale", block["confidence"]["typedDefaults"])
            self.assertEqual(block["confidence"]["chosenDefaults"], ["GetNumDisplayChannels"])

    def test_scenario_failure_exports_only_a_required_label(self):
        for row in self.got["results"]:
            row.update(ok=False, checks=[], detail="private error",
                       failedCheck="offset" if row["client"] == "era" else "private assertion")
        report = self.report()
        self.assertEqual(report["clients"]["era"]["scenarios"][0]["failedCheck"], "offset")
        self.assertNotIn("failedCheck", report["clients"]["forever"]["scenarios"][0])
        self.assertNotIn("private", json.dumps(report))

    def test_required_mock_keeps_outcomes_without_certifying_client(self):
        calls = {"GetName": {"matched": 1}}
        self.got["mockAnswers"] = {"era": calls, "forever": calls}
        self.got["results"][0]["fidelity"] = {"mockAnswers": calls}
        report = self.report()
        era = report["clients"]["era"]
        self.assertFalse(era["verified"])
        self.assertFalse(era["offlinePassed"])
        self.assertEqual(era["workflow"], dict(executed=1, checked=1, conditional=["row.restore"],
                                               blocked=[], matchedSteps=4, corroboratedSteps=0))
        self.assertTrue(report["clients"]["forever"]["verified"])
        self.assertEqual(report["clients"]["forever"]["workflow"]["corroboratedSteps"], 4)

    def test_missing_assertion_failed_execution_and_absence_are_distinct(self):
        self.required["era"]["never-ran"] = ["required"]
        self.got["skippedScenarios"] = []
        self.got["results"][0]["checks"] = []
        self.got["results"][1]["ok"] = False
        clients = self.report()["clients"]
        self.assertEqual(clients["era"]["workflow"]["executed"], 1)
        self.assertEqual(clients["era"]["workflow"]["blocked"], ["row.restore", "never-ran"])
        self.assertEqual(clients["forever"]["workflow"]["blocked"], ["row.restore"])
        self.assertEqual(clients["forever"]["workflow"]["checked"], 0)
        self.assertFalse(clients["era"]["verified"])

    def test_live_corroboration_requires_current_independent_inputs(self):
        self.probes["forever"]["status"] = "missing"
        self.builds["era"]["values"] = "older"
        for row in self.report()["clients"].values():
            self.assertEqual(row["workflow"]["matchedSteps"], 4)
            self.assertEqual(row["workflow"]["corroboratedSteps"], 0)
            self.assertTrue(row["offlinePassed"])
            self.assertFalse(row["verified"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_declared_counter_fault_checks_the_actual_addon_not_just_the_toolkit(self):
        with tempfile.TemporaryDirectory() as d:
            addon = Path(d) / "HelloCT"
            shutil.copytree(Path(ct.ROOT) / "examples/HelloCT", addon)
            test = addon / "tests/test_bags.lua"  # verify-addon runs the newest level, and CI has none of Blizzard's code
            test.write_text(test.read_text().replace("{ scenario =", "{ level = 9, scenario ="))
            original = (addon / "Core.lua").read_bytes()
            # An installed example can be read-only. Only the temporary copy may change.
            (addon / "Core.lua").chmod(0o444)
            manifest = addon / "tests/faults.json"
            out = Path(d) / "report.json"
            cmd = ["verify-addon", str(addon), str(addon / "plans/hello.yaml"), "--expect-version", "0.1.0",
                   "--offline-only", "--out", str(out), "--faults", str(manifest)]
            builds = v.provenance()
            seeds = {c: dict(self.seeds[c], build=builds[c]["census"]) for c in ct.CLIENT_ALIAS}
            with patch.object(v.corpus_scan, "cached_seeded_report", return_value=dict(ok=True, clients=seeds)):
                err = io.StringIO()
                with contextlib.redirect_stderr(err):
                    self.assertEqual(ct.main(cmd), 0)
                self.assertEqual(err.getvalue().splitlines()[-1], "OFFLINE PASSED. 2 cards still need a live run.")
                report = json.loads(out.read_text())
                for row in report["clients"].values():
                    self.assertEqual(row["workflow"]["authorFaults"],
                                     {"stuck-count": "detected", "wrong-reset": "detected"})
                    self.assertEqual(row["workflow"]["scenariosWithoutAuthorFaults"], [])
                test.write_text(test.read_text().replace("ctx.eq(HelloCTDB.bags, 2,", "ctx.eq(2, 2,"))
                spec = json.loads(manifest.read_text())
                spec["faults"]["stuck-count"]["clients"] = ["era"]
                manifest.write_text(json.dumps(spec))
                err = io.StringIO()
                with contextlib.redirect_stderr(err):
                    self.assertEqual(ct.main(cmd), 1)
                self.assertIn("OFFLINE FAILED: era ", err.getvalue().rstrip().splitlines()[-1])
                report = json.loads(out.read_text())
                self.assertTrue(report["seededControlsPassed"])
                era, forever = (report["clients"][key] for key in ("era", "forever"))
                self.assertEqual(era["workflow"]["authorFaults"]["stuck-count"], "survived")
                self.assertFalse(era["offlinePassed"])
                self.assertTrue(forever["offlinePassed"])
                self.assertEqual(forever["workflow"]["scenariosWithoutAuthorFaults"], ["bags"])
                self.assertNotIn("HelloCTDB", json.dumps(era["workflow"]))
                self.assertEqual((addon / "Core.lua").read_bytes(), original)
                self.assertFalse((addon / "Core.lua").stat().st_mode & 0o200)
                self.assertEqual(ct.main(cmd[:-2]), 0)
                self.assertNotIn("authorFaults", json.loads(out.read_text())["clients"]["era"]["workflow"])

    def test_author_fault_manifest_rejects_unknown_or_untrusted_instructions(self):
        addon = Path(ct.ROOT) / "examples/HelloCT"
        required = ct.scenario_requirements(addon / "tests/scenarios.json")
        original = (addon / "tests/faults.json").read_text()
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "bad.json"
            for change in (dict(scenario="absent"), dict(check="not required"), dict(clients=[]),
                           dict(clients=["era", "era"]), dict(clients=["retail"]), dict(after="error()"),
                           dict(file="../Core.lua"), dict(operator="script"), dict(source="absent"), dict(diagnostic="")):
                data = json.loads(original)
                data["faults"]["stuck-count"].update(change)
                path.write_text(json.dumps(data))
                with self.subTest(change=change), self.assertRaises(ValueError):
                    v.corpus_scan.author_faults(path, addon, required)
            for text in ('{"format":1,"faults":{}}', original.replace('"format": 1', '"format": true'),
                         original.replace('"wrong-reset"', '"stuck-count"')):
                path.write_text(text)
                with self.assertRaises(ValueError):
                    v.corpus_scan.author_faults(path, addon, required)

    def test_author_faults_fail_closed_in_live_verification(self):
        faults = {"edge": dict(scenario="row.restore", clients=["era"])}
        for outcome in (None, "invalid control", "missing or ambiguous", "test error", "wrong diagnostic",
                        "unsupported evidence", "handled error", "wrong build", "missing UI source", "detected"):
            with self.subTest(outcome=outcome):
                results = {"era": {"edge": outcome}} if outcome is not None else {}
                report = self.report(faults=faults, fault_results=results)
                self.assertEqual(report["verified"], outcome == "detected")
                self.assertTrue(report["clients"]["forever"]["verified"])
                era = report["clients"]["era"]
                self.assertEqual(era["workflow"]["authorFaults"]["edge"], outcome or "missing")
                self.assertEqual(era["workflow"]["corroboratedSteps"], 4 if outcome == "detected" else 0)

    def test_missing_or_surviving_workflow_fault_blocks_only_its_client(self):
        good = dict.fromkeys(v.corpus_scan.ROW_FAULTS, "detected")
        for faults in ({}, dict(good, **{"right-clip": "survived"}), dict(good, extra="detected")):
            clients = self.report(controls={"era": faults, "forever": good})["clients"]
            self.assertFalse(clients["era"]["offlinePassed"])
            self.assertFalse(clients["era"]["verified"])
            self.assertTrue(clients["forever"]["verified"])

    def test_unmatched_mock_blocks_only_its_client(self):
        self.got["mockAnswers"] = {"era": {"UnitName": {"matched": 1, "unmatched": 1}},
                                  "forever": {"UnitName": {"matched": 1}}}
        result = self.report()
        self.assertEqual(result["format"], 20)
        self.assertFalse(result["offlinePassed"])
        self.assertFalse(result["clients"]["era"]["verified"])
        self.assertTrue(result["clients"]["forever"]["verified"])

    def test_restriction_warnings_include_the_offline_block_once(self):
        row = dict(confidence={"chosenDefaults": ["table.freeze"]},
                   offlineBlock={"confidence": {"chosenDefaults": ["table.freeze"],
                                                "typedDefaults": ["settablesecurity"],
                                                "unmodeledStubs": ["setsecurehookforbidden"]}})
        self.assertEqual([w.split()[0] for w in v.restriction_warnings(row)],
                         ["table.freeze", "settablesecurity", "setsecurehookforbidden"])
        self.assertEqual(list(v.restriction_warnings({"confidence": {}, "offlineBlock": None})), [])

    def test_offline_block_cannot_hide_simulator_gaps(self):
        block = dict(total=1, passed=1, interface=11509, build="1", confidence=dict(level="HIGH"), measuredCalls={})
        for change in (dict(interface=16001), dict(build="old"), dict(confidence=dict(level="PARTIAL")),
                       dict(confidence=dict(level="HIGH", mockAnswers={"Example": {"matched": 1}})),
                       dict(measuredCalls={"Read": {"nearest": 1, "current": 1}})):
            with self.subTest(change=change), patch.dict(block, change):
                report = self.report(blocks={"era": block})
                self.assertFalse(report["offlinePassed"])
                self.assertTrue(report["clients"]["forever"]["verified"])
        block["measuredCalls"] = {"Read": {"exact": 1, "stale": 1}}
        self.got["measuredCalls"]["era"] = {"Read": {"exact": 1, "current": 1}}
        result = self.report(blocks={"era": block})
        self.assertTrue(result["offlinePassed"])
        self.assertFalse(result["verified"])
        self.assertEqual(result["clients"]["era"]["measuredCalls"]["Read"]["exact"], 2)
        self.assertEqual(self.got["measuredCalls"]["era"]["Read"]["exact"], 1)

        block["measuredCalls"] = {"Read": {"exact": -1, "derived": 2, "current": 1}}
        self.assertFalse(self.report(blocks={"era": block})["verified"])

    def test_verification_rejects_cards_that_cannot_supply_required_evidence(self):
        folder = os.path.join(ct.ROOT, "examples/RowCheck")
        args = SimpleNamespace(addon=folder, plan=os.path.join(folder, "plans/row.yaml"),
                               scenarios=None, expect_version="0.1.0", offline_only=True, probe=None, hooks=None)
        for diagnostic in (False, True):
            plan = ct.load_yaml(args.plan)
            card = plan["sections"][0]["steps"][-1]
            if diagnostic:
                for assertion in card["assertions"]:
                    assertion["diagnostic"] = True
            else:
                card.pop("assertions")
                card["verify"] = ["player"]
            with self.subTest(diagnostic=diagnostic):
                self.assertEqual(ct.validate(plan), [])
                with patch.object(ct, "load_yaml", return_value=plan), \
                        patch.object(ct, "replay_flow", side_effect=AssertionError("reached replay")):
                    with self.assertRaisesRegex(ValueError, "row.restore.*required assertion"):
                        v.run(args)
                self.plan = ct.merge_sections(plan)
                report = self.report()
                self.assertFalse(report["offlinePassed"])
                with tempfile.TemporaryDirectory() as d, self.assertRaisesRegex(ValueError, "offline failures"):
                    v.write_handoff(d, self.plan, report, self.got)

    def test_bad_plan_stops_before_simulation(self):
        folder = os.path.join(ct.ROOT, "examples/RowCheck")
        args = SimpleNamespace(addon=folder, plan=os.path.join(folder, "plans/row.yaml"),
                               scenarios=None, expect_version="0.1.0", offline_only=True, probe=None)
        for field, change, reason in (("version", 101, "row.select"), ("expect", [
                "|cffffd100Press Pass|r if visible.", "Click Partial if clipped.", "Press Fail if missing."], "row.restore")):
            plan = ct.load_yaml(args.plan)
            steps = plan["sections"][0]["steps"]
            if field == "version":
                steps[0]["assertions"][0]["value"] = change
            else:
                steps[-1][field] = change
            self.assertEqual(ct.validate(plan), [])
            with self.subTest(field=field), patch.object(ct, "load_yaml", return_value=plan), \
                    patch.object(ct, "replay_flow", side_effect=AssertionError("reached replay")):
                with self.assertRaisesRegex(ValueError, reason):
                    v.run(args)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_verification_requires_handled_errors_to_fail(self):
        with tempfile.TemporaryDirectory() as d:
            addon = Path(d) / "RowCheck"
            shutil.copytree(Path(ct.ROOT) / "examples/RowCheck", addon)
            core = addon / "Core.lua"
            core.write_text(core.read_text().replace(
                'CheckThat.Entry(addon, "position", function()',
                'CheckThat.Entry(addon, "position", function()\n'
                '    pcall(geterrorhandler(), "position callback failed")',
            ))
            test = addon / "tests/test_selection.lua"
            test.write_text(test.read_text().replace('scenario = "row.restore"', 'failOnError = false, scenario = "row.restore"'))
            ordinary = ct.addon_tests(addon, jobs=1, fail_on_error=True)
            self.assertTrue(all(row["ok"] for row in ordinary["results"]), ordinary["results"])

            builds = v.provenance()
            seeds = {cl: dict(self.seeds[cl], build=builds[cl]["census"]) for cl in ct.CLIENT_ALIAS}
            out = Path(d) / "report.json"
            args = SimpleNamespace(addon=addon, plan=addon / "plans/row.yaml", scenarios=None,
                                   expect_version="0.1.0", offline_only=True, probe=[], hooks=None,
                                   jobs=1, out=out, handoff=None)
            with patch.object(ct, "replay_flow", return_value=(0, "")), patch.dict(os.environ, CT_TEST_LEVEL="8"), \
                    patch.object(v.corpus_scan, "cached_seeded_report", return_value={"ok": True, "clients": seeds}):
                self.assertEqual(v.run(args), 1)  # verification ignores the author's level
            report = json.loads(out.read_text())
            for row in report["clients"].values():
                self.assertFalse(row["offlinePassed"])
                self.assertEqual(row["confidence"]["handledErrors"], 1)
                self.assertEqual(row["scenarios"][0]["status"], "failed")

    def test_version_target_checks_the_addon_under_test(self):
        toc = os.path.join(ct.ROOT, "examples/RowCheck/RowCheck_Camelot.toc")
        fact = self.plan["sections"][0]["steps"][0]["assertions"][0]
        for change, conflict in ((dict(op="ge", value=99), False), (dict(op="ge", value=101), True),
                                 (dict(op="le", value=99), True), (dict(value=101, diagnostic=True), False),
                                 (dict(value=101, addon="Other"), False)):
            with self.subTest(change=change), patch.dict(fact, change):
                self.assertEqual(bool(ct.version_lag_warning(self.plan, toc, target=True)), conflict)

    def test_manual_pass_cannot_certify_automatic_checks(self):
        for sid in ("row.select", "row.saved"):
            attempt = self.runs["era-private"]["steps"][sid]["attempts"][0]
            for by in (None, "player"):
                with self.subTest(step=sid, by=by), patch.dict(attempt, by=by):
                    self.assertEqual(self.report()["clients"]["era"]["unresolved"], [sid])

    def test_required_outcomes_belong_to_their_plan_assertions(self):
        rec = self.runs["era-private"]["steps"]["row.select"]
        checks = self.plan["sections"][0]["steps"][0]["assertions"]
        rows = rec["attempts"][0]["outcomes"]
        self.assertTrue(self.report()["verified"])  # Older outcomes omit metadata.
        for row, check in zip(rows, checks):
            row.update(kind=check["kind"], source=check["source"], label=check["label"], scope="attempt")
        self.assertTrue(self.report()["verified"])
        for change in (dict(kind="log"), dict(source="debug"), dict(label=rows[1]["label"]),
                       dict(scope="session"), dict(since="run")):
            with self.subTest(change=change), patch.dict(rows[0], change):
                report = self.report()
                client = report["clients"]["era"]
                self.assertFalse(client["verified"])
                self.assertEqual(client["completeRunWriters"], [])
                self.assertEqual(client["evidence"]["row.select"], ["unverified"])
                self.assertTrue(report["clients"]["forever"]["verified"])
        rows.reverse()
        self.assertFalse(self.report()["verified"])

    def test_inconsistent_passes_cannot_verify_or_supply_run_writers(self):
        rec = self.runs["era-private"]["steps"]["row.select"]
        attempt = rec["attempts"][0]
        for obj, change in ((attempt, dict(evidence="unverified")), (attempt, dict(evidence="diagnostic-only")),
                            (attempt, dict(claimed="fail")), (rec, dict(evidence="contradicts")),
                            (rec, dict(attempts=[attempt, {"n": 2}]))):
            with self.subTest(change=change), patch.dict(obj, change):
                result = self.report()["clients"]["era"]
                self.assertFalse(result["verified"])
                self.assertEqual(result["completeRunWriters"], [])
                self.assertEqual(result["unresolved"], ["row.select"])

    def test_attempt_times_must_fit_run(self):
        run = self.runs["era-private"]
        run.update(started=10, endedAt=20)
        rec = run["steps"]["row.select"]
        passed = dict(rec["attempts"][0], n=2, started=15, finished=20)
        failed = dict(n=1, verdict="fail", started=10, finished=15)
        rec["attempts"] = [failed, passed]
        self.assertTrue(self.report()["verified"])
        for target, change in ((failed, dict(started=9)), (failed, dict(finished=16)),
                               (passed, dict(finished=21)), (passed, dict(finished=14)),
                               (passed, dict(started=True))):
            with self.subTest(change=change), patch.dict(target, change):
                report = self.report()
                self.assertFalse(report["clients"]["era"]["verified"])
                self.assertEqual(report["clients"]["era"]["completeRunWriters"], [])
                self.assertTrue(report["clients"]["forever"]["verified"])

    def test_only_ordered_retries_can_supply_a_complete_run(self):
        rec = self.runs["era-private"]["steps"]["row.select"]
        passed = rec["attempts"][0]
        failed = dict(n=1, verdict="fail")
        for attempts in ([dict(failed, n=2), passed], [failed, passed], [dict(passed, n=True)],
                         [dict(passed, n="1")], [{"n": 1}, dict(passed, n=2)]):
            with self.subTest(attempts=attempts), patch.dict(rec, attempts=attempts):
                report = self.report()
                era = report["clients"]["era"]
                self.assertEqual(era["evidence"]["row.select"], ["unverified"])
                self.assertFalse(era["verified"])
                self.assertEqual(era["completeRunWriters"], [])
                self.assertTrue(report["clients"]["forever"]["verified"])
        for attempts in ([failed, dict(passed, n=2)], [dict(verdict="fail"), dict(passed, n=2)]):
            with patch.dict(rec, attempts=attempts):
                self.assertTrue(self.report()["verified"])

    def test_selection_conflicts_block_credit_and_request_export_review(self):
        self.assertTrue(self.report()["verified"])  # Legacy export with no selection fields.
        for client in ("era", "forever"):
            run = self.runs[client + "-private"]
            order = list(run["steps"])
            run.update(order=order, selected={"rows": True}, cat=dict.fromkeys(order, "rows"))
            self.assertTrue(self.report()["verified"])
            for change in (dict(selected={}), dict(selected={"rows": False}), dict(selected={"rows": 1}),
                           dict(cat={"row.restore": "private"}), dict(order=order[:-1]), dict(order=order + ["row.restore"])):
                for ended in (None, 123):
                    with self.subTest(client=client, change=change, ended=ended), patch.dict(run, endedAt=ended, **change):
                        report = self.report()
                        row = report["clients"][client]
                        self.assertFalse(row["verified"])
                        self.assertEqual(row["completeRunWriters"], [])
                        status = "selection-conflict" if ended else "open-selection-conflict"
                        self.assertIn(status, row["evidence"]["row.restore"])
                        with tempfile.TemporaryDirectory() as d:
                            v.write_handoff(d, self.plan, report, self.got)
                            guide = (Path(d) / "guide.txt").read_text()
                            self.assertIn("selection", guide)
                            self.assertNotIn("private", guide)
                            self.assertNotIn("/ct focus", guide)
                            self.assertNotIn("/ct end", guide)

    def test_attempt_writers_and_opt_in_requirements(self):
        run = self.runs["era-private"]
        run["writerVersion"] = "1.5.0"
        attempts = [rec["attempts"][-1] for rec in run["steps"].values()]
        def era(**kw):
            return self.report(**kw)["clients"]["era"]
        # The run's writer never stands in for an attempt's.
        self.assertEqual(era()["completeAttemptWriters"], ["unknown"])
        for attempt in attempts:
            attempt.update(writerVersion="1.5.0", formatRev=10)
        self.assertEqual(era()["completeAttemptWriters"], ["1.5.0"])
        for change, want in ((dict(finishedWriter="1.6.0"), "mixed"), (dict(finishedWriter="unknown"), "unknown"),
                             (dict(writerVersion="1.4.0"), "mixed"), (dict(formatRev=9), "unknown"), (dict(formatRev=None), "unknown")):
            with self.subTest(change=change), patch.dict(attempts[0], change):
                self.assertEqual(era()["completeAttemptWriters"], [want])
                self.assertTrue(era()["verified"])
                self.assertFalse(era(require_writer="1.5.0")["verified"])
        self.assertTrue(era(require_writer="1.5.0", require_coverage=True)["verified"])
        self.assertNotIn("requirementFailures", era())
        report = self.report(require_writer="1.6.0")
        self.assertFalse(report["verified"])
        self.assertIn("1.6.0", v.first_cause(report))
        for change in (dict(errorCoverage="unconfirmed"), dict(errorCoverage="blocked"), dict(formatRev=9)):
            with self.subTest(change=change), patch.dict(attempts[0], change):
                self.assertTrue(era()["verified"])
                row = era(require_coverage=True)
                self.assertFalse(row["verified"])
                self.assertIn("error coverage", row["requirementFailures"][0])

    def test_complete_run_writers_exclude_incomplete_stale_and_split_attempts(self):
        run = self.runs["era-private"]
        def writers():
            return self.report()["clients"]["era"]["completeRunWriters"]
        self.assertEqual(writers(), ["unknown"])
        run["writerVersion"] = "private-name"
        self.assertEqual(writers(), ["unknown"])
        run["writerVersion"] = "1.4.0"
        self.runs["old"] = dict(run, targetVersion="0", writerVersion="1.3.0")
        self.runs["open"] = dict(run, endedAt=None, writerVersion="1.5.0", steps={"row.select": run["steps"]["row.select"]})
        self.assertEqual(writers(), ["1.4.0"])
        steps = run["steps"]
        self.runs["second"] = dict(run, steps={"row.restore": steps["row.restore"]})
        run["steps"] = {k: v for k, v in steps.items() if k != "row.restore"}
        self.assertTrue(self.report()["verified"])
        self.assertEqual(writers(), [])

    def test_reordered_saved_steps_cannot_supply_complete_run_writers(self):
        run = self.runs["era-private"]
        order = list(run["steps"])
        run.update(order=order, selected={"rows": True}, cat=dict.fromkeys(order, "rows"), writerVersion="1.5.0")
        # The background check may finish before the reload card advances.
        for sid, time in zip(order, (1, 3, 2, 4)):
            run["steps"][sid]["attempts"][0]["finished"] = time
        self.assertEqual(self.report()["clients"]["era"]["completeRunWriters"], ["1.5.0"])
        run["order"] = list(reversed(order))
        result = self.report()["clients"]["era"]
        self.assertFalse(result["verified"])
        self.assertEqual(result["completeRunWriters"], [])
        self.assertEqual(result["evidence"]["row.restore"], ["selection-conflict"])
        run["planDigest"] = "old"
        self.assertEqual(self.report()["clients"]["era"]["evidence"]["row.restore"], ["stale-plan", "missing"])

    def test_failed_fact_rejects_reordered_saved_steps(self):
        run = self.runs["era-private"]
        run.update(runId="case", order=list(reversed(run["steps"])))
        with patch.object(ct, "latest_runs", return_value={"case": run}), \
                patch.object(ct, "revision_conflicts", return_value=0):
            with self.assertRaisesRegex(ValueError, "step conflicts with the saved selection or order"):
                ct.failed_fact(self.plan, "unused", "case", "0.1.0", ("row.restore", "offset"))

    def test_seed_rating_cannot_hide_missing_or_failed_controls(self):
        self.assertTrue(self.report()["verified"])
        seed = self.seeds["era"]
        for change in (dict(scenarios=sorted(seed["cases"])[1:]), dict(failed=1), dict(handledErrors=True),
                       dict(passed=len(seed["cases"]) - 1), dict(guessedKeys=["Frame.Missing"]),
                       dict(nilReads=["Unknown"]), dict(mockAnswers={"placeholder": {}}), dict(interactions=0)):
            with self.subTest(change=change), patch.dict(seed["confidence"], change):
                report = self.report()
                self.assertFalse(report["seededControlsPassed"])
                self.assertFalse(report["clients"]["era"]["offlinePassed"])
                self.assertFalse(report["verified"])
                self.assertTrue(report["clients"]["forever"]["offlinePassed"])

    def test_complete_requires_independent_evidence(self):
        good = self.report()
        self.assertTrue(good["verified"], good)
        self.assertNotIn("private", json.dumps(good).lower())
        for obj, change in [
            (self.seeds["era"], dict(cases={})), (self.seeds["era"], dict(confidence={"level": "PARTIAL"})),
            (self.seeds["era"], dict(executed=1, expected=1, detected=1)),
            (self.seeds["era"], dict(detected=8)), (self.seeds["era"], dict(executed=8)),
            (self.seeds["era"], dict(build="2")), (self.got["results"][0], dict(ok=False)),
            (self.got["results"][0], dict(checks=[])), (self.got["results"][0], dict(predicts=["row.restore"])),
            (self.got["measuredCalls"], {"era": {"UnitHasPowerType": {"nearest": 1}}}),
        ]:
            with self.subTest(change=change), patch.dict(obj, change):
                self.assertFalse(self.report()["offlinePassed"])
                self.assertFalse(self.report()["verified"])
        self.assertFalse(self.report(replay=False)["offlinePassed"])
        self.assertFalse(self.report(unreadable=1)["verified"])
        conflict = self.report(conflicts=1)
        self.assertFalse(conflict["verified"])
        self.assertTrue(conflict["offlinePassed"])
        self.assertEqual(conflict["conflictingRevisions"], 1)
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, conflict, self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("ct status", guide)
            self.assertNotIn("/ct focus", guide)

    def test_all_selected_verdicts_count_as_finished_without_an_end_time(self):
        run = self.runs["era-private"]
        run.update(order=list(run["steps"]), selected={"rows": True}, cat=dict.fromkeys(run["steps"], "rows"))
        rec = run["steps"]["row.restore"]
        for verdict in ("pass", "partial", "fail", "skip"):
            rec["verdict"] = verdict
            rec["attempts"][0].update(verdict=verdict, claimed=verdict)
            ended = self.report()["clients"]["era"]
            with self.subTest(verdict=verdict), patch.dict(run, endedAt=None):
                client = self.report()["clients"]["era"]
                self.assertEqual(client["pendingEnd"], [])
                self.assertEqual(client["verified"], verdict == "pass")
                self.assertEqual(client["unresolved"], [] if verdict == "pass" else ["row.restore"])
                self.assertEqual(client, ended)

    def test_missing_or_reopened_card_blocks_implicit_completion(self):
        run = self.runs["era-private"]
        del run["endedAt"]
        steps = run["steps"]
        rec = steps.pop("row.restore")
        for state in ("missing", "reopened"):
            if state == "reopened":
                steps["row.restore"] = dict(rec, verdict="pending", reopened=True)
            with self.subTest(state=state):
                client = self.report()["clients"]["era"]
                self.assertFalse(client["verified"])
                self.assertIn("open-matched", client["evidence"]["row.select"])
                self.assertEqual(client["completeRunWriters"], [])

    def test_live_gaps_never_inherit_offline_success(self):
        run = self.runs["era-private"]
        for obj, change in [(self.probes["era"], dict(status="missing")), (self.probes["era"], dict(build="2")),
                            (self.builds["forever"], dict(gaps="2")),
                            (run, dict(planDigest="old")), (run, dict(build="2")), (run, dict(targetVersion="2"))]:
            with self.subTest(change=change), patch.dict(obj, change):
                result = self.report()
                self.assertTrue(result["offlinePassed"])
                self.assertFalse(result["verified"])
        del self.runs["era-private"]
        result = self.report()
        self.assertEqual(result["clients"]["era"]["unresolved"], ["row.select", "row.reload", "row.saved", "row.restore"])
        self.assertEqual(result["clients"]["forever"]["unresolved"], [])
        self.assertFalse(result["verified"])

    def test_unresolved_manual_check_recommends_its_setup_category(self):
        rec = self.runs["era-private"]["steps"]["row.restore"]
        rec.update(verdict="partial")
        rec["attempts"][0].update(verdict="partial", claimed="partial", note="private")
        result = self.report()
        self.assertEqual(result["clients"]["era"]["unresolved"], ["row.restore"])
        self.assertEqual(result["clients"]["era"]["categories"], ["rows"])
        self.assertNotIn("private", json.dumps(result))
        self.assertFalse(result["verified"])

    def test_focused_handoff_includes_transitive_capture_providers_only(self):
        def step(sid, **check):
            return dict(id=sid, assertions=[check])
        sections = [dict(id="setup", steps=[step("provide", capture="first")]),
                    dict(id="other", steps=[step("unrelated")]),
                    dict(id="middle", steps=[step("relay", pattern="{first}", capture="last")]),
                    dict(id="inspect", steps=[step("observe", sequence=[dict(contains="{last}")])])]
        plan = dict(sections=sections)
        self.assertEqual(v.focus_categories(plan, "era", ["observe"]), ["setup", "middle", "inspect"])
        sections[0]["steps"][0]["clients"] = ["classic-era"]
        with self.assertRaisesRegex(ValueError, "first"):
            v.focus_categories(plan, "forever", ["observe"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_handoff_preserves_command_lines_and_card_instructions(self):
        from threading import Barrier
        started = Barrier(2, timeout=3)
        original = ct.run_luajit
        def replay(cmd, root):
            started.wait()
            return original(cmd, root)

        self.plan["commands"] = ["/row"]
        self.plan["macros"] = [{"id": "select", "text": "/row select  12\n/row check"}]
        select, reload, saved, visual = self.plan["sections"][0]["steps"]
        select.update(action={"kind": "secure-macro", "macro": "select"}, share="export")
        reload["action"] = {"kind": "reload"}
        saved["action"] = {"kind": "wait-event"}
        visual["action"] = {"kind": "copy-slash", "text": "/row show\n/row list", "commands": ["/row inspect"]}
        visual.update(screenshot=True, reload="after_action", cleanup="Close the list.", share="reload")
        self.runs.clear()
        with tempfile.TemporaryDirectory() as d, patch.object(ct, "run_luajit", side_effect=replay) as run:
            v.write_handoff(d, self.plan, self.report(), self.got)
            self.assertEqual(run.call_count, 2)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertEqual((Path(d) / "plan.ct").read_text().strip(), ct.encode(self.plan))
        for line in ("Card command  /row select  12\n    Card command  /row check",
                     "Card command  /reload", "Action  Wait for CheckThat to record the result.",
                     "Card command  /row show\n    Card command  /row list\n    Card command  /row inspect",
                     "If the card asks for a reload, type /reload after the action.",
                     "Press Print Screen while the result is visible.", "After the result  Close the list.",
                     "After the result  Type /reload to save the log.",
                     "After the result  Copy the run from the export window."):
            self.assertEqual(guide.count(line), 2, guide)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_focus_replays_original_import_and_excludes_complete_client(self):
        del self.runs["era-private"]["steps"]["row.restore"]
        self.got["results"].append(dict(client="era", name="unrequired", scenario="unchecked.extra",
                                        ok=True, predicts=["row.restore"], checks=[]))
        report = self.report()
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, report, self.got)
            self.assertEqual((Path(d) / "plan.ct").read_text().strip(), ct.encode(self.plan))
            guide = (Path(d) / "guide.txt").read_text()
            self.assertNotIn("unchecked.extra", guide)
            self.assertIn("row.restore · Check the last row after reload · row.restore", guide)
            self.assertIn("/ct focus RowCheck era 0.1.0 rows " + report["planDigest"], guide)
            self.assertNotIn("/ct focus RowCheck forever", guide)
            self.assertEqual(guide.count("/ct import"), 1)
            self.assertEqual(guide.count("Install RowCheck beside CheckThat."), 1)
            self.assertEqual(guide.count("Requires  RowCheck is loaded"), 1)
            self.assertIn("Action  Look at the bottom row without scrolling.", guide)
            self.assertIn("Check  The full label Row 12 (selected) is visible at the bottom.", guide)
            self.assertIn("Automatic checks  Saved row is 12, List scrolled to the last four rows", guide)
            self.assertNotIn("CheckThatDB", guide)
            self.assertIn("Player decision", guide)
            self.assertIn("Background", guide)
            self.assertNotIn("private", guide)
            self.assertEqual(report["clients"]["era"]["unresolved"], ["row.restore"])
            self.assertFalse(report["verified"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_trusted_hooks_and_final_verdicts_in_full_and_focused_verification(self):
        del self.runs["era-private"]
        report = self.report()
        with tempfile.TemporaryDirectory() as d:
            hooks = Path(d) / "hooks.lua"
            # Ordinary replay can exercise an intentional partial. A printed pass cannot certify it.
            hooks.write_text('io.write("row.restore pass\\n"); return {verdict={["row.restore"]="partial"}}')
            self.assertEqual(ct.replay_flow(self.plan, str(hooks))[0], 0)
            code, text = ct.replay_flow(self.plan, str(hooks), verify_version="0.1.0")
            self.assertNotEqual(code, 0)
            self.assertIn("row.restore: expected pass, got partial", text)
            with self.assertRaisesRegex(ValueError, "row.restore: expected pass, got partial"):
                v.write_handoff(d, self.plan, report, self.got, hooks=str(hooks))
            self.assertFalse((Path(d) / "guide.txt").exists())
            hooks.write_text('return {action={["row.restore"]=function(R) '
                             'R.feed(R.step); assert(R.press(R.App.Client()=="classic-era" and "skip" or "pass")) end}}')
            code, text = ct.replay_flow(self.plan, str(hooks), verify_version="0.1.0")
            self.assertNotEqual(code, 0)
            self.assertEqual(text.count("row.restore: expected pass, got skip"), 1)
            hooks.write_text('return {action={["row.select"]=function(R) R.feed(R.step); assert(R.press("pass")) end}}')
            code, text = ct.replay_flow(self.plan, str(hooks), verify_version="0.1.0")
            self.assertNotEqual(code, 0)
            self.assertIn("row.select: automatic step needed a player verdict", text)
            hooks.write_text('return {}')
            v.write_handoff(d, self.plan, report, self.got, hooks=str(hooks))
            self.assertIn("/ct focus RowCheck era", (Path(d) / "guide.txt").read_text())

    def test_finished_pass_cannot_hide_an_open_conflict(self):
        finished = self.runs["era-private"]
        rec = {"verdict": "partial", "attempts": [{"n": 1, "verdict": "partial", "claimed": "partial"}]}
        current = dict(finished, endedAt=None, steps={"row.restore": rec})
        self.runs["open"] = current
        result = self.report()
        self.assertFalse(result["verified"])
        self.assertEqual(result["clients"]["era"]["unresolved"], ["row.restore"])
        self.assertTrue(result["clients"]["forever"]["verified"])
        with patch.dict(current, build="older"):
            self.assertTrue(self.report()["verified"])
        with patch.dict(rec, verdict="pending", reopened=True):
            self.assertFalse(self.report()["verified"])
        with patch.dict(rec, verdict="pending", attempts=[]):
            self.assertTrue(self.report()["verified"])
        with patch.dict(current, steps=finished["steps"]):
            self.assertTrue(self.report()["verified"])
        finished["endedAt"] = None
        self.assertNotIn("row.restore", self.report()["clients"]["era"]["pendingEnd"])

    def test_pending_selection_conflict_is_not_a_card_to_resume(self):
        for client in ("era", "forever"):
            finished = self.runs[client + "-private"]
            sid = "row.restore"
            current = dict(finished, endedAt=None, steps={sid: dict(verdict="pending", attempts=[])},
                           order=[sid], selected={"rows": True}, cat={sid: "rows"})
            with patch.dict(self.runs, current=current):
                self.assertTrue(self.report()["verified"])
                for change in (dict(order=[]), dict(order=[sid, sid]), dict(selected={}), dict(cat={sid: "other"})):
                    with self.subTest(client=client, change=change), patch.dict(current, change):
                        report = self.report()
                        row = report["clients"][client]
                        self.assertFalse(report["verified"])
                        self.assertIn("open-selection-conflict", row["evidence"][sid])
                        self.assertEqual(row["pendingSteps"], [])
                        with tempfile.TemporaryDirectory() as d:
                            v.write_handoff(d, self.plan, report, self.got)
                            guide = (Path(d) / "guide.txt").read_text()
                            self.assertIn("selection", guide)
                            self.assertNotIn("/ct tracker", guide)
                            self.assertNotIn("/ct end", guide)
                        with patch.dict(current, build="old"):
                            self.assertTrue(self.report()["verified"])

    def test_probe_selection_conflicts_stop_repeat_checks_even_after_an_older_pass(self):
        for client in ("era", "forever"):
            original = self.runs[client + "-private"]
            latest = dict(original, build="2", order=list(original["steps"])[:-1])
            with patch.dict(self.probes, {client: dict(status="incompatible", build="2")}):
                for ended in (None, 123):
                    for retain in (True, False):
                        key = "latest" if retain else client + "-private"
                        with self.subTest(client=client, ended=ended, retain=retain), patch.dict(
                                self.runs, {key: dict(latest, endedAt=ended)}), tempfile.TemporaryDirectory() as d:
                            report = self.report()
                            v.write_handoff(d, self.plan, report, self.got)
                            guide = (Path(d) / "guide.txt").read_text()
                            self.assertIn("selection", guide)
                            self.assertNotIn("/ct import", guide)
                            self.assertNotIn("/ct end", guide)
                            self.assertNotIn("/ct focus", guide)
                            self.assertNotIn("private", json.dumps(report))
                            row = report["clients"][client]
                            self.assertFalse(row["verified"])
                            self.assertIn("stale-build", row["evidence"]["row.restore"])
                            conflict = "selection-conflict" if ended else "open-selection-conflict"
                            self.assertEqual(row["probeConflicts"], {"row.restore": [conflict]})

    def test_legacy_handoff_without_probe_conflicts_preserves_finished_checks(self):
        self.probes["forever"] = dict(status="incompatible", build="2")
        self.runs["forever-private"]["build"] = "2"
        report = self.report()
        report["format"] = 14
        self.assertEqual(report["clients"]["forever"].pop("probeConflicts"), {})
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, report, self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("Recheck saved results", guide)
            self.assertNotIn("/ct import", guide)

    def test_probe_partial_is_visible_when_a_simulator_build_pass_exists(self):
        self.probes["forever"] = dict(status="incompatible", build="2")
        rec = dict(verdict="partial", attempts=[dict(verdict="partial", claimed="partial", note="private")])
        self.runs["latest"] = dict(self.runs["forever-private"], build="2", steps={"row.restore": rec})
        report = self.report()
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, report, self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("row.restore", guide)
            self.assertIn("partial", guide)
            self.assertNotIn("/ct import", guide)
            self.assertNotIn("private", guide)
        self.assertEqual(report["clients"]["forever"]["probeConflicts"], {"row.restore": ["partial"]})
        self.assertNotIn("probeConflicts", report["clients"]["era"])
        self.assertNotIn("private", json.dumps(report))

    def test_newer_probe_does_not_erase_complete_matches_on_the_simulator_build(self):
        run = self.runs["era-private"]
        run["endedAt"] = None
        self.probes["era"] = dict(status="incompatible", build="2")
        report = self.report()
        self.assertFalse(report["verified"])
        self.assertEqual(report["clients"]["era"]["pendingEnd"], [])
        self.assertEqual(report["clients"]["era"]["unresolved"], [])
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, report, self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("calibration", guide)
            self.assertNotIn("/ct focus", guide)
            self.assertNotIn("/ct import", guide)

    def test_complementary_open_runs_resume_one_character_without_closing(self):
        run = self.runs["era-private"]
        run["endedAt"] = None
        other = self.runs["second"] = dict(run, steps=dict(run["steps"]), character="Private Second")
        run["steps"]["row.restore"] = dict(verdict="pending", attempts=[])
        for sid in ("row.select", "row.reload"):
            other["steps"][sid] = dict(verdict="pending", attempts=[])
        report = self.report()
        client = report["clients"]["era"]
        self.assertEqual(client["pendingSteps"], ["row.restore"])
        self.assertEqual(client["pendingEnd"], [])
        self.assertEqual(len(client["unresolved"]), 4)
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, report, self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("row.restore", guide)
            for text in ("row.select", "row.reload", "Private Second", "/ct end", "/ct import"):
                self.assertNotIn(text, guide)
        run["steps"]["row.restore"] = other["steps"]["row.restore"]
        self.assertEqual(self.report()["clients"]["era"]["unresolved"], [])

    def test_incomplete_save_without_pending_cards_requests_recollection(self):
        run = self.runs["era-private"]
        run["endedAt"] = None
        del run["steps"]["row.restore"]
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, self.report(), self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("collect the latest saved results", guide)
            self.assertNotIn("/ct end", guide)
            self.assertNotIn("/ct import", guide)

    def test_split_evidence_does_not_request_already_finished_cards(self):
        finished = self.runs["forever-private"]
        del finished["steps"]["row.restore"]
        self.runs["open"] = dict(finished, endedAt=None, steps={
            sid: dict(verdict="pending", attempts=[]) for sid in ("row.select", "row.restore")})
        report = self.report()
        self.assertEqual(report["clients"]["forever"]["pendingSteps"], ["row.restore"])
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, report, self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("row.restore", guide)
            self.assertNotIn("row.select", guide)

    def test_finished_disagreement_needs_review_instead_of_another_pass(self):
        run = self.runs["era-private"]
        rec = dict(verdict="partial", attempts=[dict(n=1, verdict="partial", claimed="partial", note="private")])
        for build in ("1", "2"):
            run["build"] = self.probes["era"]["build"] = build
            self.runs["unfinished"] = dict(run, endedAt=None, steps={
                "row.restore": dict(verdict="pending", attempts=[])})
            self.runs["other"] = dict(run, steps={"row.restore": rec})
            with self.subTest(build=build), tempfile.TemporaryDirectory() as d:
                report = self.report()
                self.assertFalse(report["verified"])
                self.assertIn("row.restore", report["clients"]["era"]["unresolved"])
                v.write_handoff(d, self.plan, report, self.got)
                guide = (Path(d) / "guide.txt").read_text()
                self.assertIn("Review", guide)
                self.assertIn("row.restore", guide)
                self.assertNotIn("/ct focus", guide)
                self.assertNotIn("/ct import", guide)
                self.assertNotIn("private", guide)

    def test_finished_disagreement_is_reviewed_before_open_cards(self):
        for relation in ("same category", "dependent", "independent", "old version"):
            with self.subTest(relation=relation):
                self.setUp()
                run = self.runs["era-private"]
                if relation in ("independent", "dependent"):
                    steps = self.plan["sections"][0]["steps"]
                    steps[1]["category"] = "reload"
                    if relation == "dependent":
                        steps[0]["assertions"][0] = dict(kind="log", source="facts", pattern="version=(%d+)", capture="version")
                        steps[1]["assertions"][0]["pattern"] = "resumed {version}"
                    digest = ct.encode(self.plan).split("!")[2]
                    for record in self.runs.values():
                        record["planDigest"] = digest
                partial = dict(verdict="partial", attempts=[dict(n=1, verdict="partial", claimed="partial")])
                self.runs["other"] = dict(run, steps={"row.restore": partial})
                if relation == "old version":
                    self.runs["other"]["targetVersion"] = "old"
                del run["steps"]["row.reload"]
                self.runs["open"] = dict(run, endedAt=None, steps={
                    "row.reload": dict(verdict="pending", attempts=[])})
                report = self.report()
                self.assertEqual(report["clients"]["era"]["pendingSteps"], ["row.reload"])
                with tempfile.TemporaryDirectory() as d:
                    v.write_handoff(d, self.plan, report, self.got)
                    guide = (Path(d) / "guide.txt").read_text()
                review = "Review the conflicting finished results for row.restore"
                if relation in ("same category", "dependent"):
                    self.assertIn(review, guide)
                    self.assertIn("Keep the open run and its recorded results", guide)
                    self.assertNotIn("Continue ·", guide)
                elif relation == "independent":
                    self.assertLess(guide.index(review), guide.index("Continue ·"))
                    self.assertIn("row.reload", guide)
                else:
                    self.assertNotIn(review, guide)
                    self.assertIn("Continue ·", guide)
                self.assertNotIn("/ct import", guide)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_finished_disagreement_keeps_independent_client_available(self):
        run = self.runs["era-private"]
        self.runs["other"] = dict(run, steps={"row.restore": dict(verdict="skip", attempts=[dict(verdict="skip")])})
        del run["steps"]["row.reload"]  # Same category as the disputed check.
        del self.runs["forever-private"]["steps"]["row.restore"]
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, self.report(), self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertNotIn("/ct focus RowCheck era", guide)
            self.assertIn("/ct focus RowCheck forever", guide)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_review_holds_dependent_categories_but_keeps_independent_checks(self):
        steps = self.plan["sections"][0]["steps"]
        for step, category in zip(steps, ("select", "reload", "saved", "visual")):
            step["category"] = category
        self.plan["categories"] = [dict(id=st["category"], title=st["category"]) for st in steps]
        steps[0]["assertions"][1] = dict(kind="log", source="facts", pattern="selected=(%d+)", capture="picked")
        steps[2]["assertions"][0]["value"] = "{picked}"
        self.plan["needs"] = ct.plan_needs(self.plan)[0]
        for run in self.runs.values():
            run["planDigest"] = ct.encode(self.plan).split("!")[2]
        run = self.runs["era-private"]
        self.runs["other"] = dict(run, steps={"row.select": dict(verdict="skip", attempts=[dict(verdict="skip")])})
        del run["steps"]["row.saved"], run["steps"]["row.restore"]
        with tempfile.TemporaryDirectory() as d:
            report = self.report()
            v.write_handoff(d, self.plan, report, self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("/ct focus RowCheck era 0.1.0 visual " + report["planDigest"], guide)
            self.assertNotIn("Needed · Background", guide)
            self.assertNotIn("Setup · Automatic", guide)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_stale_pass_cannot_suppress_first_current_retry(self):
        run = self.runs["era-private"]
        self.probes["era"]["build"] = "2"
        self.runs["other"] = dict(run, build="2", steps={"row.restore": dict(verdict="skip", attempts=[dict(verdict="skip")])})
        run.update(build="2", targetVersion="old")
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, self.report(), self.got)
            self.assertIn("/ct focus RowCheck era", (Path(d) / "guide.txt").read_text())

    def test_handoff_distinguishes_a_skipped_run_from_a_passing_run(self):
        run = self.runs["era-private"]
        rec = {"verdict": "skip", "attempts": [{"n": 1, "verdict": "skip", "claimed": "skip"}]}
        self.runs["private-skipped"] = dict(run, endedAt=None, steps={"row.restore": rec})
        for ended in (None, run["endedAt"]):
            with patch.dict(run, endedAt=ended), tempfile.TemporaryDirectory() as d:
                report = self.report()
                self.assertFalse(report["verified"])
                v.write_handoff(d, self.plan, report, self.got)
                guide = (Path(d) / "guide.txt").read_text()
                self.assertIn("Past runs", guide)
                self.assertIn("as skipped", guide)
                self.assertIn("Check the last row after reload", guide)
                self.assertIn("Leave the passing run unchanged", guide)
                self.assertNotIn("private-skipped", guide)
                self.assertNotIn("/ct end", guide)
        with patch.dict(rec, verdict="pending", reopened=True), tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, self.report(), self.got)
            self.assertNotIn("as skipped", (Path(d) / "guide.txt").read_text())

    def test_handoff_prioritizes_open_conflict_before_resuming_a_run(self):
        run = self.runs["era-private"]
        run["endedAt"] = None
        rec = run["steps"]["row.restore"]
        run["steps"]["row.saved"].update(verdict="pending", attempts=[])
        rec["verdict"] = "partial"
        rec["attempts"][0].update(verdict="partial", claimed="partial")
        for build in ("1", "2"):
            run["build"] = self.probes["era"]["build"] = build
            with self.subTest(build=build), tempfile.TemporaryDirectory() as d:
                report = self.report()
                v.write_handoff(d, self.plan, report, self.got)
                guide = (Path(d) / "guide.txt").read_text()
                self.assertIn("row.restore", guide)
                self.assertIn("open run", guide)
                self.assertNotIn("/ct end", guide)
                self.assertNotIn("/ct import", guide)
                self.assertEqual(report["clients"]["era"]["pendingEnd"], [])

    def test_handoff_closes_run_to_judge_background_absence(self):
        self.runs.clear()
        step = self.plan["sections"][0]["steps"][-1]
        step.update(auto=True, background=True, assertions=[
            dict(kind="fact", op="missing", scope="run"),
        ])
        report = self.report()
        for resume in (False, True):
            if resume:
                report["clients"]["era"]["pendingSteps"] = [step["id"]]
            with self.subTest(resume=resume), tempfile.TemporaryDirectory() as d, patch.object(
                    ct, "run_luajit", return_value=SimpleNamespace(returncode=0)):
                v.write_handoff(d, self.plan, report, self.got)
                guide = (Path(d) / "guide.txt").read_text()
                era = guide.split("\nclassic-era\n", 1)[1]
                self.assertIn("use /ct end to judge them.", era)
                self.assertEqual(era.count("use /ct end"), 1)
                if resume:
                    self.assertIn("Continue · Background", era)
                    self.assertNotIn("/ct focus", era)
                else:
                    self.assertIn("/ct focus", era)

    def test_handoff_preserves_the_open_run_until_the_visual_card_is_done(self):
        self.got["results"].append(dict(client="era", name="extra", scenario="unrequired",
                                        ok=True, predicts=["row.restore"], checks=[]))
        run = self.runs["era-private"]
        run["endedAt"] = None
        visual = run["steps"]["row.restore"]
        for build in ("1", "2"):
            run["build"] = self.probes["era"]["build"] = build
            with self.subTest(build=build), tempfile.TemporaryDirectory() as d, patch.dict(
                    visual, verdict="pending", attempts=[{"n": 1, "build": build}]):
                report = self.report()
                v.write_handoff(d, self.plan, report, self.got)
                guide = (Path(d) / "guide.txt").read_text()
                self.assertNotIn("/ct end", guide)
                self.assertNotIn("/ct import", guide)
                self.assertNotIn("/ct focus", guide)
                self.assertNotIn("Private User", guide)
                self.assertIn("Player decision · row.restore", guide)
                self.assertNotIn("unrequired", guide)
                self.assertIn("Look at the bottom row without scrolling.", guide)
                self.assertIn("The full label Row 12 (selected) is visible", guide)
                self.assertNotIn("Click Select row 12", guide)
                self.assertNotIn("Install RowCheck", guide)
                self.assertIn("row.restore · Check the last row after reload", guide)
                self.assertIn("/ct tracker", guide)
                client = report["clients"]["era"]
                self.assertFalse(client["verified"])
                self.assertEqual(client["pendingEnd"], [])
                self.assertEqual(client["pendingSteps"], ["row.restore"])
                self.assertEqual(client["openConflicts"], [])
                self.assertTrue(report["clients"]["forever"]["verified"])
            complete = self.report()["clients"]["era"]
            self.assertEqual(complete["pendingEnd"], [])
            self.assertEqual(complete["verified"], build == "1")
            self.assertEqual(complete["pendingCalibration"], [] if build == "1" else list(run["steps"]))

    def test_resumed_guide_uses_plain_plan_text_and_omits_diagnostics(self):
        run = self.runs["forever-private"]
        run["endedAt"] = None
        run["steps"]["row.restore"].update(verdict="pending", attempts=[])
        card = self.plan["sections"][0]["steps"][-1]
        card["setup"] = "|cffffd100Keep the list visible.|r"
        card["action"]["commands"] = ["/reload"]
        card["reload"] = "after_action"
        card["cleanup"] = "|cffffd100Close the list.|r"
        card["expect"] = ["The label is complete.", "The selection is visible."]
        card["assertions"].append(dict(card["assertions"][0], diagnostic=True, label="Optional reviewer detail"))
        run["planDigest"] = ct.encode(self.plan).split("!")[2]
        self.runs["era-private"]["planDigest"] = run["planDigest"]
        self.runs["era-private"]["steps"]["row.restore"]["attempts"][0]["outcomes"].append(
            {"diagnostic": True, "result": "unverified"})
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, self.report(), self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("Setup  Keep the list visible.", guide)
            self.assertEqual(guide.count("Card command  /reload"), 1)
            self.assertNotIn("type /reload after the action", guide)
            self.assertIn("After the result  Close the list.", guide)
            self.assertIn("Check  The label is complete.\n    Check  The selection is visible.", guide)
            self.assertNotIn("Optional reviewer detail", guide)
            self.assertNotIn("|cffffd100", guide)
            self.assertIn("Use Undo", guide)
            self.assertIn("/ct settings home", guide)
            self.assertIn("Past runs", guide)
            self.assertIn("Open run", guide)
            self.assertNotIn("End run", guide)
            self.assertIn("/reload", guide)
            self.assertIn("Skip", guide)

    def test_only_current_selected_open_steps_need_continuation(self):
        run = self.runs["forever-private"]
        run["endedAt"] = None
        for step in run["steps"].values():
            step.update(verdict="pending", attempts=[])
        run["steps"]["row.saved"]["verdict"] = "deselected"
        result = self.report()["clients"]["forever"]
        self.assertEqual(result["pendingSteps"], ["row.select", "row.reload", "row.restore"])
        for change in (dict(build="old"), dict(targetVersion="old"), dict(planDigest="old"),
                       dict(endedAt=4), dict(planTitle="old"), dict(addon="Other")):
            with self.subTest(change=change), patch.dict(run, change):
                self.assertEqual(self.report()["clients"]["forever"]["pendingSteps"], [])
        with patch.dict(run["steps"]["row.restore"], attempts=[{"build": "old"}]):
            self.assertEqual(self.report()["clients"]["forever"]["pendingSteps"], ["row.select", "row.reload"])

    def test_unresolved_observations_are_private_and_do_not_supply_proof(self):
        run = self.runs["era-private"]
        run.update(endedAt=None, revision=17, selected={"rows": True}, cat={"row.restore": "rows"})
        run["steps"]["row.restore"].update(verdict="pending", attempts=[dict(build="1", note="private")])
        run["steps"]["row.reload"] = dict(verdict="deselected", attempts=[])
        del run["steps"]["row.select"]
        run["steps"]["row.saved"] = dict(verdict="private", attempts=[dict(build="private")])
        result = self.report()["clients"]["era"]
        self.assertFalse(result["verified"])
        seen = result["observations"]
        self.assertEqual(seen["row.select"], [])
        self.assertEqual(seen["row.restore"], [dict(category="rows", selected=True, revision=17, build="1",
            finished=False, verdict="pending", retry=False, samePlan=True, sameVersion=True)])
        self.assertIs(seen["row.reload"][0]["selected"], False)
        self.assertEqual(seen["row.saved"][0]["verdict"], "unknown")
        self.assertNotIn("private", json.dumps(seen))
        self.assertEqual(self.report()["clients"]["forever"]["observations"], {})

    def test_retry_guidance_uses_only_the_current_run(self):
        run = self.runs["forever-private"]
        run.update(endedAt=None, revision=9)
        run["steps"]["row.restore"] = dict(verdict="pending", attempts=[])
        retry = dict(verdict="pending", reopened=True, attempts=[])
        self.runs["old"] = dict(run, build="0", steps={"row.restore": retry})
        with tempfile.TemporaryDirectory() as d:
            def guide():
                report = self.report()
                self.assertFalse(report["verified"])
                v.write_handoff(d, self.plan, report, self.got)
                return (Path(d) / "guide.txt").read_text()
            self.assertNotIn("awaiting a retry", guide())
            run["steps"]["row.restore"] = retry
            text = guide()
            self.assertIn("row.restore is awaiting a retry", text)
            self.assertNotIn("/ct end", text)
            self.assertNotIn("private", text)
            self.probes["forever"].update(status="incompatible", sessionBuild="2")
            run["build"] = "2"
            self.assertIn("row.restore is awaiting a retry", guide())

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_older_probe_cannot_divert_current_handoff(self):
        for client, prefix in (("era", "1.15.9."), ("forever", "1.60.1.")):
            current, old = prefix + "10000", prefix + "9999"
            run = self.runs[client + "-private"]
            with patch.dict(self.builds[client], dict(census=current, values=current, gaps=current)), \
                    patch.dict(self.got["builds"], {client: current}), patch.dict(self.seeds[client], build=current), \
                    patch.dict(run, build=old), patch.dict(self.probes[client], status="incompatible", build=old):
                for end, verdict in ((123, "pass"), (None, "pass"), (None, "pending"), (None, "fail")):
                    steps = run["steps"] if verdict == "pass" else {"row.restore": dict(verdict=verdict, attempts=[])}
                    with self.subTest(client=client, end=end, verdict=verdict), patch.dict(run, endedAt=end, steps=steps):
                        row = self.report()["clients"][client]
                        self.assertFalse(row["verified"])
                        if verdict == "fail":
                            self.assertIn("row.restore", row["probeConflicts"])
                        for key in ("pendingSteps", "pendingCalibration", "pendingEnd", "openConflicts"):
                            self.assertEqual(row[key], [], key)
                with patch.dict(self.probes[client], build=prefix + "9998", sessionBuild=old), tempfile.TemporaryDirectory() as d:
                    report = self.report()
                    v.write_handoff(d, self.plan, report, self.got)
                    guide = (Path(d) / "guide.txt").read_text()
                    self.assertIn("/ct focus RowCheck " + client, guide)
                    self.assertIn("older than the simulator", guide)
                    self.assertNotIn("after updating the simulator", guide)
                    self.assertNotIn("Review runs on " + old, guide)

    def test_finished_probe_build_needs_calibration_without_another_player_run(self):
        run = self.runs["forever-private"]
        run["build"] = "2"
        self.probes["forever"] = dict(status="incompatible", build="2")
        ended = self.report()["clients"]["forever"]
        del run["endedAt"]
        report = self.report()
        client = report["clients"]["forever"]
        self.assertEqual(client, ended)
        self.assertFalse(report["verified"])
        self.assertEqual(client["unresolved"], list(run["steps"]))
        self.assertEqual(client["pendingEnd"], [])
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, report, self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertNotIn("/ct import", guide)
            self.assertNotIn("/ct end", guide)
            self.assertNotIn("/ct focus", guide)
            self.assertNotIn("/ct tracker", guide)
            self.assertIn("Recheck", guide)
        self.assertEqual(client["pendingCalibration"], list(run["steps"]))
        self.assertEqual(report["clients"]["era"]["pendingCalibration"], [])
        for change in (dict(build="3"), dict(targetVersion="old"), dict(planDigest="old")):
            with self.subTest(change=change), patch.dict(run, change):
                stale = self.report()["clients"]["forever"]
                self.assertEqual(stale["pendingCalibration"], [])
                self.assertEqual(stale["pendingEnd"], [])

    def test_conflicting_probe_build_results_do_not_defer_failed_steps(self):
        run = self.runs["era-private"]
        run["build"] = self.probes["era"]["build"] = "2"
        rec = dict(verdict="partial", attempts=[dict(verdict="partial", claimed="partial")])
        self.runs["another"] = dict(run, steps={"row.restore": rec})
        client = self.report()["clients"]["era"]
        self.assertEqual(client["pendingCalibration"], ["row.select", "row.reload", "row.saved"])
        self.assertFalse(client["verified"])

    def test_new_session_with_retained_behavior_guides_without_credit(self):
        trace = {"interface": 16001, "build": "1.60.1.71346", "complete": True}
        measure = dict(behavior=trace, build="1.60.1 71427 Dec 10 2026 16001")
        def read():
            with patch.object(ct, "sv_json", return_value={"CTProbeDB": {"measure": measure}}):
                return v.probes(["sample"])["forever"]
        probe = self.probes["forever"] = read()
        self.assertEqual(probe["build"], trace["build"])
        self.assertEqual(probe["sessionBuild"], "1.60.1.71427")
        self.assertEqual(probe["status"], "incompatible")
        run = self.runs["forever-private"]
        run["build"] = probe["sessionBuild"]
        report = self.report()
        row = report["clients"]["forever"]
        self.assertFalse(row["verified"])
        self.assertEqual(row["pendingCalibration"], list(run["steps"]))
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, report, self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertNotIn("/ct import", guide)
            self.assertIn("1.60.1.71427", guide)
        run["order"] = list(run["steps"])[:-1]
        self.assertEqual(self.report()["clients"]["forever"]["probeConflicts"],
                         {"row.restore": ["selection-conflict"]})
        for build in ("1.60.1 71427 Dec 10 2026 11509", "1.60.1 71309 Dec 10 2026 16001",
                      "1.60.1 71346 Dec 10 2026 16001", "private 71427 Dec 10 2026 16001", None):
            with patch.dict(measure, build=build):
                self.assertNotIn("sessionBuild", read())

    def test_probe_checks_timer_session_separately_from_saved_widget_trace(self):
        traces = json.loads((Path(ct.ROOT) / "tests/fixtures/CTProbe/behavior.json").read_text())
        for client, trace in traces.items():
            build = trace["build"].rsplit(".", 1)
            timers = {key: dict(frame1=0, frame2=1, sameFrame=False) for key in ("afterInAfter", "afterInOnUpdate")}
            measure = dict(behavior=trace, build=" ".join(build) + " Dec  4 2026 " + str(trace["interface"]), timers=timers)
            offline = dict(trace, timers=dict(timers, afterInAfter=dict(frame1=1, frame2=2, sameFrame=False)))
            with patch.object(ct, "sv_json", return_value={"CTProbeDB": {"measure": measure}}), \
                    patch.object(ct, "offline_behavior", return_value=offline):
                def read():
                    return v.probes(["sample"])[client]
                self.assertEqual(read()["status"], "matched")
                newer = build[0] + "." + str(int(build[1]) + 1)
                with patch.dict(measure, build=" ".join(newer.rsplit(".", 1))
                                + " Dec 10 2026 " + str(trace["interface"])):
                    result = read()
                    self.assertEqual(result["sessionBuild"], newer)
                    self.assertEqual(result["build"], trace["build"])
                    self.assertEqual(result["provenanceDifferences"], ["timers.build"])
                    self.assertEqual(result["status"], "incompatible")
                for key in timers:
                    with patch.dict(timers, {key: dict(frame1=0, frame2=0, sameFrame=True)}):
                        self.assertEqual(read()["differences"], ["timers." + key])
                        self.assertEqual(read()["status"], "different")
                for change in (dict(build="1.15.9 0"), dict(timers={}), dict(timers=dict(timers, afterInAfter=dict(frame1=False, frame2=1, sameFrame=False)))):
                    with patch.dict(measure, change):
                        self.assertEqual(read()["status"], "incompatible")

    def test_cross_build_probe_preserves_field_diagnostics_but_never_verifies(self):
        traces = json.loads((Path(ct.ROOT) / "tests/fixtures/CTProbe/behavior.json").read_text())
        for client, trace in traces.items():
            offline = dict(trace, build="1", editOrder=["private"])
            with patch.object(ct, "sv_json", return_value={"CTProbeDB": {"measure": {"behavior": trace}}}), \
                    patch.object(ct, "offline_behavior", return_value=offline):
                result = v.probes(["sample"])[client]
                self.assertEqual(result["status"], "incompatible")
                self.assertEqual(result["provenanceDifferences"], ["build", "timers.build", "timers.afterInAfter", "timers.afterInOnUpdate"])
                self.assertEqual(result["differences"], ["editOrder"])
                self.assertNotIn("private", json.dumps(result))
                offline["editOrder"] = []
                self.probes[client] = v.probes(["sample"])[client]
                self.assertEqual(self.probes[client]["differences"], [])
                self.assertFalse(self.report()["clients"][client]["verified"])

    def test_incompatible_probe_retains_the_observed_build(self):
        trace = {"interface": 16001, "build": "1.60.1.71346", "complete": True}
        with patch.object(ct, "sv_json", return_value={"CTProbeDB": {"measure": {"behavior": trace}}}):
            self.assertEqual(v.probes(["sample"])["forever"]["build"], trace["build"])

    def test_handoff_names_the_source_gap_without_requesting_a_player_rerun(self):
        self.got["measuredCalls"]["era"] = {"Find": {"derived": 1, "stale": 1}}
        with tempfile.TemporaryDirectory() as d:
            report = self.report()
            v.write_handoff(d, self.plan, report, self.got)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("measuredCalls", guide)
            self.assertNotIn("/ct focus", guide)
            self.assertFalse(report["clients"]["era"]["attributedCalls"])

    def diagnostic_fixture(self):
        self.runs.clear()
        self.got["chosenDefaults"] = {"era": ["eventPayloads.PLAYER_SOFT_INTERACT_CHANGED"]}
        self.got["emptyCalls"] = {"era": [{"name": "GetExample", "defaulted": True}]}
        self.got["results"][0]["fidelity"] = {"chosenDefaults": self.got["chosenDefaults"]["era"],
                                               "typedDefaults": ["GetExample"]}

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_diagnostic_handoff_cli_replays_without_credit(self):
        with tempfile.TemporaryDirectory() as d:
            addon = Path(d) / "RowCheck"
            shutil.copytree(Path(ct.ROOT) / "examples/RowCheck", addon)
            with (addon / "Core.lua").open("a") as f:
                f.write('\nlocal listener = CreateFrame("Frame")\nlistener:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED")\n'
                        'listener:SetScript("OnEvent", function() ns.acquired = true end)\n')
            test = addon / "tests/test_selection.lua"
            test.write_text(test.read_text().replace('    ctx.run("start"', '''
    ctx.character({softinteract={name="Guard", guid="Creature-1"}})
    ctx.eq(ctx.ns.acquired, true)
    ctx.run("start"'''))
            builds = v.provenance()
            seeds = {cl: dict(self.seeds[cl], build=builds[cl]["census"]) for cl in ct.CLIENT_ALIAS}
            out, folder = Path(d) / "report.json", Path(d) / "review"
            with patch.object(v.corpus_scan, "cached_seeded_report", return_value={"ok": True, "clients": seeds}):
                code = ct.main(["verify-addon", str(addon), str(addon / "plans/row.yaml"), "--expect-version", "0.1.0",
                                "--offline-only", "--diagnostic-handoff", str(folder), "--out", str(out)])
            self.assertEqual(code, 1)
            report = json.loads(out.read_text())
            self.assertTrue(report["replayPassed"])
            self.assertFalse(report["offlinePassed"])
            for row in report["clients"].values():
                faults = row["workflow"]["controls"]
                self.assertEqual(faults, dict.fromkeys(v.corpus_scan.ROW_FAULTS, "default-dependent"))
                self.assertFalse(v.corpus_scan.complete_row_controls(faults))
            guide = (folder / "guide.txt").read_text()
            self.assertEqual(guide.count("/ct focus"), 2)
            self.assertEqual(guide.count("eventPayloads.PLAYER_SOFT_INTERACT_CHANGED"), 2)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_diagnostic_handoff_preserves_failed_gate_and_limits_scope(self):
        completed = self.runs.copy()
        self.diagnostic_fixture()
        diagnostic = {}
        report = self.report(diagnostic=diagnostic)
        self.assertEqual(report, self.report())
        self.assertFalse(report["offlinePassed"])
        self.assertFalse(report["verified"])
        with tempfile.TemporaryDirectory() as d:
            with self.assertRaisesRegex(ValueError, "offline"):
                v.write_handoff(d, self.plan, report, self.got)
            v.write_handoff(d, self.plan, report, self.got, diagnostic=diagnostic)
            self.assertEqual((Path(d) / "plan.ct").read_text().strip(), ct.encode(self.plan))
            guide = (Path(d) / "guide.txt").read_text()
            self.assertIn("Diagnostic only", guide)
            self.assertIn("row.restore", guide)
            self.assertIn("eventPayloads.PLAYER_SOFT_INTERACT_CHANGED", guide)
            self.assertIn("GetExample", guide)
            self.assertEqual(guide.count("/ct focus"), 1)
            self.assertIn(ct.CLIENT_ALIAS["forever"] + "\nNo diagnostic checks requested.", guide)
        self.runs.update(completed)
        report = self.report(diagnostic=diagnostic)
        self.assertFalse(report["verified"])
        with tempfile.TemporaryDirectory() as d:
            v.write_handoff(d, self.plan, report, self.got, diagnostic=diagnostic)
            guide = (Path(d) / "guide.txt").read_text()
            self.assertNotIn("/ct focus", guide)
            self.assertIn("No new player checks requested.", guide)

    def test_completed_diagnostic_target_does_not_reopen_unrelated_work(self):
        run = self.runs["era-private"]
        self.diagnostic_fixture()
        self.got["results"][0]["predicts"] = ["row.select"]
        self.required["era"]["other"] = ["checked"]
        self.got["results"].append(dict(client="era", name="other", scenario="other", ok=True,
                                        predicts=["row.reload", "row.saved", "row.restore"], checks=["checked"]))
        self.runs["finished"] = dict(run, steps={"row.select": run["steps"]["row.select"]})
        self.runs["open"] = run
        run["endedAt"] = None
        run["steps"]["row.saved"].update(verdict="pending", attempts=[])
        for status in ("pending", "partial"):
            with self.subTest(status=status), tempfile.TemporaryDirectory() as d:
                attempts = [] if status == "pending" else [dict(n=1, verdict=status, claimed=status)]
                run["steps"]["row.restore"] = dict(verdict=status, attempts=attempts)
                diagnostic = {}
                report = self.report(diagnostic=diagnostic)
                result = report["clients"]["era"]
                self.assertNotIn("row.select", result["unresolved"])
                self.assertIn("row.restore", result["pendingSteps" if status == "pending" else "openConflicts"])
                v.write_handoff(d, self.plan, report, self.got, diagnostic=diagnostic)
                guide = (Path(d) / "guide.txt").read_text()
                self.assertIn("No new player checks requested.", guide)
                self.assertNotIn("Open run", guide)
                self.assertNotIn("/ct focus", guide)

    def test_diagnostic_handoff_rejects_unrelated_failures(self):
        for cause in ("replay", "controls", "strict", "unlinked", "guessed", "other", "failed", "unattributed", "mock"):
            with self.subTest(cause=cause), tempfile.TemporaryDirectory() as d:
                self.setUp()
                self.diagnostic_fixture()
                if cause == "unlinked":
                    self.got["results"][0]["predicts"] = []
                if cause == "guessed":
                    self.got["guessedKeys"] = {"era": ["UnknownKey"]}
                if cause == "failed":
                    self.got["results"][0]["ok"] = False
                if cause == "other":
                    self.got["results"][1]["ok"] = False
                if cause == "mock":
                    self.got["results"][0]["fidelity"]["mockAnswers"] = {"Example": {"matched": 1}}
                if cause == "unattributed":
                    del self.got["results"][0]["fidelity"]["typedDefaults"]
                diagnostic = {}
                report = self.report(diagnostic=diagnostic, replay=cause != "replay", seed_ok=cause != "controls",
                                     strict=["era: failure"] if cause == "strict" else [])
                with self.assertRaisesRegex(ValueError, "offline"):
                    v.write_handoff(d, self.plan, report, self.got, diagnostic=diagnostic)
                self.assertFalse(os.listdir(d))

    def test_failed_offline_checks_cannot_produce_a_handoff(self):
        with tempfile.TemporaryDirectory() as d:
            with self.assertRaisesRegex(ValueError, "offline"):
                v.write_handoff(d, self.plan, self.report(replay=False), self.got)
            self.assertFalse(os.listdir(d))

    def test_unchecked_prediction_cannot_fill_a_required_scenario(self):
        era = self.got["results"][0]
        era["predicts"].remove("row.restore")
        self.got["results"].append(dict(client="era", ok=True, name="empty", predicts=["row.restore"]))
        result = self.report()
        self.assertFalse(result["clients"]["era"]["offlinePassed"])
        self.assertEqual(result["clients"]["era"]["unlinked"], ["row.restore"])
        self.assertTrue(result["clients"]["forever"]["offlinePassed"])

    def test_deselection_is_not_a_conflicting_attempt_in_a_separate_run(self):
        first = self.runs["era-private"]
        self.runs["another"] = dict(first, steps={"row.restore": {"verdict": "deselected", "attempts": []}})
        self.assertTrue(self.report()["verified"])
        self.runs["another"]["steps"]["row.restore"]["verdict"] = "pending"
        self.assertFalse(self.report()["verified"])

    def test_current_redacted_return_cannot_verify_addon(self):
        self.got["measuredCalls"]["era"] = {"Read": dict(exact=1, current=1, redacted=1)}
        report = self.report()
        self.assertFalse(report["offlinePassed"])
        self.assertTrue(report["clients"]["era"]["attributedCalls"])
        self.assertFalse(report["verified"])
        self.assertTrue(report["clients"]["forever"]["verified"])

    def test_untested_or_approximate_answer_never_counts_as_full_proof(self):
        for counts in ({}, dict(current=True, exact=1), dict(current=1, exact=2, derived=-1)):
            self.got["measuredCalls"]["era"] = {"Find": counts}
            self.assertFalse(self.report()["verified"])
        for source in ({}, {"unknown": 1}, {"stale": 1}, {"current": 1, "stale": 1}):
            self.got["measuredCalls"]["era"] = {"Find": dict(source, exact=1)}
            report = self.report()
            self.assertFalse(report["verified"])
            self.assertTrue(report["offlinePassed"])
            self.assertTrue(report["clients"]["forever"]["verified"])
        self.got["measuredCalls"]["era"] = {"Find": {"exact": 1, "current": 1}}
        self.assertTrue(self.report()["verified"])
        self.got["measuredCalls"]["era"]["Find"]["nearest"] = 1
        self.assertFalse(self.report()["verified"])
