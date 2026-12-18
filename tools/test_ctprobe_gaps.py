"""The gap manifest of issue #424 (tools/ctprobe/gaps.json): every fact the fake client or docs/contracts.md still treat as chosen, guessed
or unmeasured names a gap, every gap the probe can read has a probe stage, and the probe writes only keys the importer reads.
Runs on the standard library only."""
import json, os, re, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST = os.path.join(ROOT, "tools", "ctprobe", "gaps.json")
GAP_LIST = os.path.join(ROOT, "tools", "ctprobe", "CTProbe", "GapList.lua")
DRY_RUN = os.path.join(ROOT, "build", "ctprobe-gaps-run.json")
CATEGORIES = {"A", "B", "C", "D", "R", "X"}
CLIENTS = {"era", "forever"}
SOURCE = re.compile(r"^(probe:[a-z][a-z.]*|companion:[!A-Za-z+]+|plan:selftest|import)$")
# A line that says a fact is not measured. "pending" counts only beside measurement words, so a pending timer is not a gap.
MARKER = re.compile(r"\b(chosen|guess(?:ed|es|ing)?|unmeasured|not measured|pending (?:measurement|in-game|in game))\b", re.I)
GAP_REF = re.compile(r"\bgaps? ((?:[A-Z]\d{1,2})(?:(?:, | and | to |/)[A-Z]\d{1,2})*)\b")
MARKED_DOCS = [os.path.join("docs", "contracts.md")] + sorted(
    os.path.join("docs", "contracts", f) for f in os.listdir(os.path.join(ROOT, "docs", "contracts")) if f.endswith(".md")
)
MARKED_LUA = ["tests/harness.lua"] + sorted("tests/" + f for f in os.listdir(os.path.join(ROOT, "tests")) if f.startswith("fake_") and f.endswith(".lua"))


def load():
    with open(MANIFEST, encoding="utf-8") as fh:
        return json.load(fh)


def ids_in(text):
    out = set()
    for m in GAP_REF.finditer(text):
        for part in re.split(r", | and |/", m.group(1)):
            r = re.match(r"([A-Z])(\d+) to [A-Z](\d+)$", part)
            if r:
                out.update("%s%d" % (r.group(1), n) for n in range(int(r.group(2)), int(r.group(3)) + 1))
            else:
                out.add(part)
    return out


def marked_lines():
    """(path, line number, text) of each line that says a fact is chosen, guessed or unmeasured: whole lines in the docs, comments in Lua."""
    for rel in MARKED_DOCS + MARKED_LUA:
        with open(os.path.join(ROOT, rel), encoding="utf-8") as fh:
            for n, line in enumerate(fh, 1):
                text = line
                if rel.endswith(".lua"):
                    i = line.find("--")
                    if i < 0:
                        continue
                    text = line[i:]
                if MARKER.search(text):
                    yield rel, n, line.rstrip("\n")


class Manifest(unittest.TestCase):
    def test_each_gap_has_an_id_a_category_clients_and_a_source_or_a_reason(self):
        m = load()
        self.assertEqual(m.get("format"), 1)
        steps = {s["step"] for s in m["steps"]}
        seen = set()
        for g in m["gaps"]:
            gid = g["id"]
            self.assertRegex(gid, r"^[A-Z]\d{1,2}$")
            self.assertNotIn(gid, seen, "duplicate gap id")
            seen.add(gid)
            self.assertIn(g["category"], CATEGORIES, gid)
            self.assertTrue(g["clients"] and set(g["clients"]) <= CLIENTS, gid)
            self.assertTrue(g.get("title"), gid)
            if g["category"] == "R":
                self.assertTrue(g.get("reason"), gid)
                self.assertTrue(g.get("issues"), gid)
                self.assertNotIn("source", g, gid)
                self.assertNotIn("step", g, gid)
                continue
            if g["category"] == "X":
                self.assertTrue(g.get("reason"), "%s: an X gap says why an addon cannot measure it" % gid)
                self.assertNotIn("source", g, gid)
                continue
            self.assertRegex(g.get("source", ""), SOURCE, "%s: an A, B, C or D gap names where its reading comes from" % gid)
            if g["category"] == "D":
                self.assertEqual(g["source"], "import", gid)
            else:
                self.assertNotEqual(g["source"], "import", "%s: an A, B or C gap needs a probe stage, a companion or the self-test plan" % gid)
            if g["category"] in ("B", "C"):
                self.assertIn(g.get("step"), steps, "%s: a gap that needs a setup names its session step" % gid)
            elif "step" in g:
                self.assertIn(g["step"], steps, gid)

    def test_steps_are_numbered_in_order_with_minutes(self):
        steps = load()["steps"]
        self.assertEqual([s["step"] for s in steps], list(range(1, len(steps) + 1)))
        for s in steps:
            self.assertTrue(s["text"] and s["minutes"] > 0, s)
            self.assertNotIn("`", s["text"], "step text is read by a player in game: no Markdown")


class Markers(unittest.TestCase):
    def test_contract_tables_keep_all_evidence_cells(self):
        for rel in MARKED_DOCS:
            width = header = None
            with open(os.path.join(ROOT, rel), encoding="utf-8") as fh:
                for n, line in enumerate(fh, 1):
                    if not line.startswith("|"):
                        width = None
                        continue
                    count = line.replace(r"\|", "").count("|")
                    if width is None:
                        width, header = count, n
                    elif n == header + 1:
                        self.assertRegex(line, r"^\| *:?-+", f"{rel}:{header} needs a table header and separator")
                    self.assertEqual(count, width, f"{rel}:{n} has a different column count")

    def test_every_chosen_guessed_or_unmeasured_line_names_a_known_gap(self):
        known = {g["id"] for g in load()["gaps"]}
        missing, unknown = [], []
        for rel, n, line in marked_lines():
            ids = ids_in(line)
            if not ids:
                missing.append("%s:%d: %s" % (rel, n, line.strip()[:160]))
            elif ids - known:
                unknown.append("%s:%d: %s" % (rel, n, ", ".join(sorted(ids - known))))
        self.assertEqual(missing, [], "these lines say a fact is chosen, guessed or unmeasured and name no gap (add 'gap <id>' from tools/ctprobe/gaps.json)")
        self.assertEqual(unknown, [], "these lines name gap ids tools/ctprobe/gaps.json does not have")

    def test_the_gap_reference_reads_lists_and_ranges(self):
        self.assertEqual(ids_in("chosen (gap U1)"), {"U1"})
        self.assertEqual(ids_in("guessed (gaps W2 to W4, M9 and H1)"), {"W2", "W3", "W4", "M9", "H1"})
        self.assertEqual(ids_in("gap I1/I2"), {"I1", "I2"})
        self.assertEqual(ids_in("the gaps of #424"), set())


class ProbeGapList(unittest.TestCase):
    def test_the_probe_gap_list_is_generated_from_the_manifest(self):
        import subprocess, sys
        gen = os.path.join(ROOT, "tools", "ctprobe", "gen_gap_list.py")
        want = subprocess.run([sys.executable, gen, "--stdout"], check=True, capture_output=True, text=True).stdout
        with open(GAP_LIST, encoding="utf-8") as fh:
            self.assertEqual(fh.read(), want, "run python3 tools/ctprobe/gen_gap_list.py after editing gaps.json")


# Gaps whose dry-run value may say "missing": the fake client lacks what they read on purpose. Each needs a reason.
EMPTY_OK = set()


class DryRun(unittest.TestCase):
    """tests/test_ctprobe_gaps.lua runs every v19 stage in the fake client at offline level 9 and writes build/ctprobe-gaps-run.json."""

    def setUp(self):
        if not os.path.exists(DRY_RUN):
            self.skipTest("build/ctprobe-gaps-run.json is missing: make test runs the Lua tests first")
        with open(DRY_RUN, encoding="utf-8") as fh:
            self.run_ = json.load(fh)

    def test_the_probe_writes_every_probe_gap_and_no_key_the_importer_does_not_read(self):
        m = load()
        by_id = {g["id"]: g for g in m["gaps"]}
        for client in sorted(CLIENTS):
            written = set(self.run_.get(client, []))
            stray = sorted(k for k in written if k not in by_id or by_id[k]["category"] not in ("A", "B", "C") or client not in by_id[k]["clients"])
            self.assertEqual(stray, [], "%s: the probe writes keys the importer does not read" % client)
            want = sorted(g["id"] for g in m["gaps"] if g["category"] in "ABC" and client in g["clients"] and g["source"].startswith("probe:"))
            self.assertEqual(sorted(set(want) - written), [], "%s: probe gaps the dry run did not write" % client)
            # a reader that writes only {missing=true}, {loaded=false} or an error has not measured its gap
            empty = sorted(set(self.run_.get(client + "_empty", [])) - EMPTY_OK)
            self.assertEqual(empty, [], "%s: gaps whose dry-run value measures nothing (missing, loaded=false or err)" % client)


class Importer(unittest.TestCase):
    """ct.py gaps: what CTProbe v19 saved, checked again and merged, and the readiness lines."""

    SV = """CTProbeDB = {
["gaps"] = {
["1.15.9.71313"] = {
["WARRIOR-Human-60"] = {
["U3"] = { ["v"] = { ["xp"] = 0, ["name"] = "Zyx", ["cast"] = "Cast-3-4170-0-15-133-0000ABCDEF" } },
["U6"] = { ["v"] = { ["hostile"] = { 1, 0, 0 } } },
},
["MAGE-Gnome-1"] = {
["U1"] = { ["v"] = { 20, 21 } },
},
},
},
["gapsInfo"] = { ["1.15.9.71313"] = { ["toc"] = 11509 } },
}
"""

    def setUp(self):
        import sys, tempfile
        sys.path.insert(0, os.path.join(ROOT, "tools"))
        import ct
        self.ct = ct
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.src = os.path.join(self.dir.name, "CTProbe.lua")
        with open(self.src, "w", encoding="utf-8") as fh:
            fh.write(self.SV)

    def test_selection_pair_requires_new_complete_consistent_inputs(self):
        import verify_addon
        build = "1.60.1.71427"
        def sample(reverse, kind):
            color = dict(n=4, v=[1 if kind == 2 else 0, 1, 0, 1])
            return dict(isPlayer=False, reaction=dict(n=1, v=[5]), targetReaction=dict(n=1, v=[reverse]),
                        selectionType=dict(n=1, v=[kind]), selectionTypeExtended=dict(n=1, v=[kind]),
                        color=color, colorExtended=color)
        pair = {"4": sample(4, 2), "5": sample(5, 3)}
        old = dict(pair["4"])
        del old["targetReaction"]
        green = dict(pair["5"])
        del green["targetReaction"]
        profiles = {"MAGE-Human-10": {"U6": {"v": {"friendly": old, "hostile": sample(3, 0)}}},
                    "PRIEST-Human-1": {"U6": {"v": {"friendly": green}}}}
        db = dict(gaps={build: profiles}, gapsInfo={build: dict(toc=16001)}, friendlySelection={build: {"4-2": pair["4"], "5-3": pair["5"]}})
        def rows(fresh):
            return self.ct.probe_db_gaps(db, "test", selection_pair=fresh)["forever"]["gaps"]["U6"]
        self.assertEqual(verify_addon.selection_gap(rows(False), "forever", build), "mismatch")
        for bad in (None, {}, {"4": pair["4"]}, dict(pair, conflict=True), {"4": pair["5"], "5": pair["4"]},
                    {"4": old, "5": green}, {"4": sample(4, 3), "5": pair["5"]}):
            db["selectionCalibration"] = {"1.60.1.71346": pair, build: bad}
            with self.subTest(bad=bad), self.assertRaisesRegex(ValueError, "selection"):
                rows(True)
        db["selectionCalibration"][build] = pair
        current = rows(True)
        self.assertEqual(verify_addon.selection_gap(current, "forever", build), None)
        self.assertEqual(len(current), 3)
        self.assertIn("hostile", current["MAGE-Human-10"]["v"])
        self.assertEqual(verify_addon.selection_gap(rows(False), "forever", build), "mismatch")
        db["friendlySelection"][build]["4-3"] = sample(4, 3)
        with self.assertRaisesRegex(ValueError, "selection"):
            rows(True)
        del db["friendlySelection"][build]["4-3"]
        out = os.path.join(self.dir.name, "pairs.json")
        self.ct._merge_gaps(out, self.ct.probe_db_gaps(db, "test"))
        incoming = self.ct.probe_db_gaps(db, "test", selection_pair=True)
        merged = self.ct._merged_gaps(out, incoming)["clients"]["forever"]["gaps"]["U6"]
        self.assertEqual(merged, current)
        profiles["PRIEST-Human-1"]["U6"]["v"]["friendly"] = sample(4, 3)
        self.ct._merge_gaps(out, self.ct.probe_db_gaps(db, "test"))
        with self.assertRaisesRegex(ValueError, "selection"):
            self.ct._merge_gaps(out, incoming)
        prior = {"selection-4": {"sourceBuild": build, "v": {"friendly": sample(4, 3)}}}
        with self.assertRaisesRegex(ValueError, "selection"):
            self.ct._store_gap(prior, "U6", "selection-4", current["selection-4"])
        profiles["PRIEST-Human-1"]["U6"]["v"]["friendly"] = sample(4, 3)
        with self.assertRaisesRegex(ValueError, "selection"):
            rows(True)

    def test_a_reading_is_kept_with_private_fields_dropped_and_ids_masked(self):
        found = self.ct.probe_gaps(self.src)
        u3 = found["era"]["gaps"]["U3"]["WARRIOR-Human-60"]["v"]
        self.assertNotIn("name", u3)
        self.assertEqual(u3["cast"], "Cast-" + "0-0000-0-00-000-0000000000")
        self.assertEqual(found["era"]["build"], "1.15.9.71313")

    def test_talent_and_skill_names_are_kept_as_game_text_and_no_other_name(self):
        with open(self.src, "w", encoding="utf-8") as fh:
            fh.write(self.SV.replace('["U6"] = { ["v"] = { ["hostile"] = { 1, 0, 0 } } },',
                '["S3"] = { ["v"] = { ["tabs"] = { { ["name"] = "Arms", ["talents"] = { { ["name"] = "Improved Rend", ["realm"] = "Zyx" } } } } } },'
                ' ["U12"] = { ["v"] = { ["lines"] = { { ["name"] = "Defense" } } } },'
                ' ["I7"] = { ["v"] = { ["tab"] = { ["name"] = "Zyx" } } },'))
        gaps = self.ct.probe_gaps(self.src)["era"]["gaps"]
        tab = gaps["S3"]["WARRIOR-Human-60"]["v"]["tabs"][0]
        self.assertEqual((tab["name"], tab["talents"][0]["name"]), ("Arms", "Improved Rend"))
        self.assertNotIn("realm", tab["talents"][0], "only the name is kept in S3")
        self.assertEqual(gaps["U12"]["WARRIOR-Human-60"]["v"]["lines"][0]["name"], "Defense")
        self.assertNotIn("name", gaps["I7"]["WARRIOR-Human-60"]["v"]["tab"], "a bank tab name is typed by the player: dropped")
        self.assertNotIn("name", gaps["U3"]["WARRIOR-Human-60"]["v"])

    def test_chat_readiness_needs_each_current_scene(self):
        rows = {"old": {"sourceBuild": "1.60.1.71309", "v": {"SAY": {"shape": "old"}}},
                "one": {"v": {"SYSTEM": [1], "CHANNEL": [1]}}, "two": {"v": {"YELL": [1]}}}
        bundle = {"build": "1.60.1.71346", "gaps": {"C7": rows}}
        def report(client):
            return self.ct.gap_readiness({client: bundle}, client)
        self.assertIn("forever: C7 missing current scenes: SAY", report("forever"))
        instructions = next(line for line in report("forever") if "step 10," in line)
        self.assertNotIn("any chat line", instructions)
        self.assertIn("SAY", instructions)
        self.assertIn("SYSTEM", instructions)
        self.assertIn("0 of", report("forever")[0])
        rows["two"]["v"]["SAY"] = {}
        self.assertIn("0 of", report("forever")[0])
        rows["two"]["v"]["SAY"] = {"shape": "new"}
        self.assertIn("1 of", report("forever")[0])
        del rows["one"]
        self.assertIn("1 of", report("era")[0])
        self.assertIn("forever: C7 missing current scenes: CHANNEL SYSTEM", report("forever"))

    def test_target_scenes_must_be_current(self):
        rows = {"new": {"v": {"friendly": {"reaction": 5}}},
                "old": {"sourceBuild": "older", "v": {"tapped": {"reaction": 2}}}}
        bundle = {"build": "current", "gaps": {"U6": rows}}
        def report(client):
            return self.ct.gap_readiness({client: bundle}, client)
        self.assertIn("forever: U6 missing current scenes: dead hostile neutralAttackable player tapped", report("forever"))
        rows["two"] = {"v": {name: {"reaction": 4} for name in ("dead", "hostile", "neutralAttackable")}}
        self.assertIn("1 of", report("era")[0])
        self.assertIn("0 of", report("forever")[0])
        rows["three"] = {"v": {"player": {"reaction": 5}, "tapped": {"reaction": 2}}}
        self.assertIn("1 of", report("forever")[0])

    def test_watch_readiness_requires_matching_profile_and_preserves_separate_saves(self):
        build = "1.60.1.71427"
        bundle = {"build": build, "gaps": {}}
        def save(gid, key, variant, source=build):
            rows = bundle["gaps"].setdefault(gid, {})
            self.ct._store_gap(rows, gid, key, {"sourceBuild": source, "v": {variant: {"seen": 1}}})
        def count(client):
            return int(self.ct.gap_readiness({client: bundle}, client)[0].split()[1])
        save("I7", "one", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
        save("I18", "one", "EXHAUSTION")
        save("I3", "one", "repair")
        save("I3", "two", "norepair")
        self.assertEqual(count("forever"), 0)
        self.assertEqual(count("era"), 1)
        save("I7", "one", "BANKFRAME_OPENED")
        save("I18", "one", "BREATH")
        save("I18", "one", "FEIGNDEATH")
        save("I3", "one", "norepair")
        self.assertEqual(count("era"), 3)
        self.assertEqual(count("forever"), 3)
        save("I18", "one", "EXHAUSTION", "1.60.1.71428")
        self.assertNotIn("BREATH", bundle["gaps"]["I18"]["one"]["v"])
        for variant in ("empty", "options"):
            save("I13", "one", variant)
        self.assertIn("forever: I13 missing current scenes: quests", self.ct.gap_readiness({"forever": bundle}, "forever"))
        save("I13", "one", "quests")
        self.assertEqual(set(bundle["gaps"]["I13"]["one"]["v"]), {"empty", "options", "quests"})

    def test_item_moves_require_one_profile_with_both_pickups(self):
        same, empty = [{"slot": 1}], [{"slot": 2}]
        first = dict(pickup1=same, putdownSame=same)
        second = dict(pickup2=empty, putdownEmpty=empty)
        rows = {"one": {"v": first}, "two": {"v": second}}
        def count(client):
            found = {client: {"gaps": {"I10": rows}}}
            return int(self.ct.gap_readiness(found, client)[0].split()[1])
        self.assertEqual(count("forever"), 0)
        second["pickup1"] = same
        self.assertEqual(count("era"), 1)
        self.assertEqual(count("forever"), 0)
        second["putdownSame"] = empty
        self.assertEqual(count("forever"), 0)
        second["putdownSame"] = same
        self.assertEqual(count("forever"), 1)

    def test_readiness_counts_i17_only_with_the_edit_mode_reading(self):
        found = {"forever": {"gaps": {"I17": {"MAGE-Gnome-10": {"v": {"closed": {"list": {"count": 0}}}}}}}}
        waiting = lambda: [l for l in self.ct.gap_readiness(found, "forever") if "step 14" in l]
        self.assertTrue(waiting() and "I17" in waiting()[0], "a closed reading alone leaves step 14 waiting")
        found["forever"]["gaps"]["I17"]["MAGE-Gnome-10"]["v"]["open"] = {"list": {"count": 2}}
        self.assertEqual(waiting(), [])

    def test_a_key_the_manifest_does_not_list_is_an_error(self):
        with open(self.src, "w", encoding="utf-8") as fh:
            fh.write(self.SV.replace('["U6"]', '["Q99"]'))
        with self.assertRaisesRegex(ValueError, "Q99"):
            self.ct.probe_gaps(self.src)

    def test_a_gap_of_another_client_is_an_error(self):
        with open(self.src, "w", encoding="utf-8") as fh:
            fh.write(self.SV.replace('["U6"]', '["M4"]'))
        with self.assertRaisesRegex(ValueError, "M4"):
            self.ct.probe_gaps(self.src)

    def test_refresh_reports_main_and_starter_readings_separately(self):
        for build in self.ct.FOREVER_REFRESH_BUILDS:
            gaps = {gid: {"MAGE-Gnome-10": {"v": {field: [1]}}}
                    for gid, field in (("U1", "stats"), ("S3", "specs"), ("S4", "treeIDs"), ("U2", "defense"))}
            bundle = {"build": build, "gaps": gaps}
            def pending():
                return " ".join(line for line in self.ct.gap_readiness({"forever": bundle}, "forever")
                                if "step 12" in line)
            self.assertEqual(pending().count("/ctp gaps starter"), 1)
            self.assertIn("U2", pending())
            self.assertNotIn("U1 ", pending())
            self.assertNotIn("collect-fresh", pending())
            for gid in ("U2", "U4", "U12", "S2", "I12"):
                gaps[gid] = {"MAGE-Gnome-1": {"v": {"ok": True}}}
            self.assertIn("/ctp gaps bindings", pending())
            gaps["C5"] = {"MAGE-Gnome-1": {"v": {"ok": True}}}
            self.assertEqual(pending(), "")
            gaps["S4"]["MAGE-Gnome-10"]["sourceBuild"] = "older"
            gaps["S3"]["MAGE-Gnome-10"] = {"err": "failed"}
            self.assertIn("/ctp gaps nodes", pending())
            self.assertIn("/ctp gaps character", pending())
            self.assertNotIn("level 1", pending())
            bundle["build"] = "1.60.1.71309"
            self.assertIn("collect-fresh", pending())

    def test_readiness_counts_a_fresh_character_gap_only_from_a_level_1_character(self):
        found = self.ct.probe_gaps(self.src)
        lines = self.ct.gap_readiness(found, "era")
        self.assertRegex(lines[0], r"^era: 2 of \d+ gaps collected$")
        step12 = [l for l in lines if "step 12" in l]
        self.assertTrue(step12 and "U1" not in step12[0].split("waiting for ")[1].split(":")[0].split(), lines)
        found["era"]["gaps"]["U1"] = {"WARRIOR-Human-60": {"v": [1]}}
        lines = self.ct.gap_readiness(found, "era")
        self.assertIn("U1", [l for l in lines if "step 12" in l][0].split("waiting for ")[1].split(":")[0].split())

    def test_v21_importer_unpacks_c1_rows_w13_frames_and_validates_c2_chunks(self):
        long_chunk = "[" + ",".join(str(130000 + i) for i in range(100)) + "]"
        self.assertGreater(len(long_chunk), self.ct.GAP_TEXT_MAX)
        c1_row = json.dumps({"command": "reload", "category": 1, "commandType": 1, "help": "Reloads UI", "realm": "SecretRealm"})
        w13_row = json.dumps({"type": "Frame", "parent": "UIParent", "name": "SecretName"})
        sv = """CTProbeDB = {
["gaps"] = {
["1.15.9.71313"] = {
["WARRIOR-Human-60"] = {
["C1"] = { ["v"] = { ["n"] = 1, ["rows"] = { %s } } },
["C2"] = { ["v"] = { ["GetMacroIcons"] = { ["filled"] = 100, ["chunks"] = { %s } } } },
["W13"] = { ["v"] = { ["total"] = 1, ["complete"] = true, ["frames"] = { ["ChatFrame1"] = %s } } },
},
},
},
["gapsInfo"] = { ["1.15.9.71313"] = { ["toc"] = 11509 } },
}
""" % (json.dumps(c1_row), json.dumps(long_chunk), json.dumps(w13_row))
        with open(self.src, "w", encoding="utf-8") as fh:
            fh.write(sv)
        gaps = self.ct.probe_gaps(self.src)["era"]["gaps"]
        row = gaps["C1"]["WARRIOR-Human-60"]["v"]["rows"][0]
        self.assertEqual(row["command"], "reload")
        self.assertNotIn("realm", row, "private key dropped after unpacking C1 row")
        chunk = gaps["C2"]["WARRIOR-Human-60"]["v"]["GetMacroIcons"]["chunks"][0]
        self.assertIsInstance(chunk, str, "C2 chunk > 400 chars is not redacted")
        self.assertEqual(len(json.loads(chunk)), 100)
        fr = gaps["W13"]["WARRIOR-Human-60"]["v"]["frames"]["ChatFrame1"]
        self.assertEqual(fr["parent"], "UIParent")
        self.assertNotIn("name", fr, "private key dropped after unpacking W13 frame")

    def test_short_current_item_scan_cannot_replace_complete_capture(self):
        for build, toc in (("1.15.9.71313", 11509), ("1.60.1.71346", 16001), ("1.60.1.71427", 16001)):
            with self.subTest(build=build):
                self._test_short_current_scan(build, toc)

    def _test_short_current_scan(self, build, toc):
        from unittest.mock import patch
        rec = {"complete": True, "items": {"2589": '{"b":0,"l":0,"p":13,"r":1,"s":20,"x":0}'}}
        db = {"gapsInfo": {build: {"toc": toc}},
              "gaps": {build: {"MAGE-Human-60": {"I6": {"v": rec}}}}}
        with patch.object(self.ct, "sv_json", return_value={"CTProbeDB": db}):
            with self.assertRaisesRegex(ValueError, "I6 item IDs"):
                self.ct.probe_gaps(self.src)

    def test_interrupted_item_fields_never_replace_complete_rows(self):
        from unittest.mock import patch
        key = "WARRIOR-Human-60"
        packed = '{"b":0,"l":0,"p":13,"r":1,"s":20,"x":0}'
        for client, toc in (("era", 11509), ("forever", 16001)):
            first, last = "1.2.3.4", "1.2.3.5"
            old = {"complete": True, "items": {"2589": packed}}
            for partial in ({"items": {"25": packed}}, {"complete": True, "items": []}):
                db = {"gapsInfo": {b: {"toc": toc} for b in (first, last)},
                      "gaps": {first: {key: {"I6": {"v": old}}},
                               last: {key: {"I6": {"v": partial}, "U3": {"v": {"xp": 0}}}}}}
                with patch.object(self.ct, "sv_json", return_value={"CTProbeDB": db}):
                    found = self.ct.probe_gaps(self.src)
                    self.assertEqual(found[client]["gaps"]["I6"][key]["sourceBuild"], first)
                    self.assertRegex(self.ct.gap_readiness(found, client)[0], client + ": 1 of ")
                    out = os.path.join(self.dir.name, client + ".json")
                    self.ct._merge_gaps(out, found)
                    del db["gaps"][first]
                    interrupted = self.ct.probe_gaps(self.src)
                    self.assertNotIn("I6", interrupted[client]["gaps"])
                    self.ct._merge_gaps(out, interrupted)
                    with open(out) as f:
                        saved = json.load(f)["clients"][client]
                    self.assertEqual(saved["build"], last)
                    self.assertEqual(saved["gaps"]["I6"][key], {"sourceBuild": first, "v": old})

    def test_item_fields_accept_only_numeric_packed_columns(self):
        from unittest.mock import patch
        record = {"complete": True, "items": {}}
        db = {"gapsInfo": {"1.2.3.4": {"toc": 11509}},
              "gaps": {"1.2.3.4": {"WARRIOR-Human-60": {"I6": {"v": record}}}}}
        with patch.object(self.ct, "sv_json", return_value={"CTProbeDB": db}):
            for row in ('{"p":13,"name":"private"}', '{"p":false}', '{"r":2}', 'broken', '{}'):
                record["items"]["2589"] = row
                with self.subTest(row=row), self.assertRaisesRegex(ValueError, "I6"):
                    self.ct.probe_gaps(self.src)

    def test_partial_frame_scan_preserves_previous_complete_capture(self):
        from unittest.mock import patch
        key, other = "WARRIOR-Human-60", "MAGE-Gnome-1"
        first, last = "1.2.3.4", "1.2.3.5"
        complete = {"v": {"complete": True, "frames": {"FrameA": {"root": True}}}}
        partial = {"v": {"complete": False, "frames": {"FrameB": {"root": True}}}}
        db = {"gapsInfo": {b: {"toc": 11509} for b in (first, last)},
              "gaps": {first: {key: {"W13": complete}}, last: {key: {"W13": partial}, other: {"W13": partial}}}}
        with patch.object(self.ct, "sv_json", return_value={"CTProbeDB": db}):
            combined = self.ct.probe_gaps(self.src)
            old = db["gaps"].pop(first)
            newest = self.ct.probe_gaps(self.src)
            db["gaps"] = {first: old}
            original = self.ct.probe_gaps(self.src)
        out = os.path.join(self.dir.name, "frames.json")
        self.ct._merge_gaps(out, original)
        self.ct._merge_gaps(out, newest)
        with open(out) as f:
            saved = json.load(f)["clients"]
        for result in (combined, saved):
            frames = result["era"]["gaps"]["W13"]
            self.assertEqual(result["era"]["build"], last)
            self.assertEqual(frames[key], dict(complete, sourceBuild=first))
            self.assertEqual(frames[other], dict(partial, sourceBuild=last))
            self.assertRegex(self.ct.gap_readiness(result, "era")[0], "era: 0 of ")

    def test_complete_frame_import_validates_declared_total(self):
        from unittest.mock import patch
        row = {"complete": True, "frames": {"A": {"root": True}}}
        db = {"gapsInfo": {"1.2.3.4": {"toc": 11509}},
              "gaps": {"1.2.3.4": {"WARRIOR-Human-60": {"W13": {"v": row}}}}}
        with patch.object(self.ct, "sv_json", return_value={"CTProbeDB": db}):
            for total in (2, True):
                row["total"] = total
                with self.subTest(total=total), self.assertRaisesRegex(ValueError, "W13"):
                    self.ct.probe_gaps(self.src)

    def test_empty_and_corrupt_frame_maps_cannot_replace_finished_scans(self):
        from unittest.mock import patch
        row = {"complete": True}
        db = {"gapsInfo": {"1.2.3.4": {"toc": 11509}},
              "gaps": {"1.2.3.4": {"WARRIOR-Human-60": {"W13": {"v": row}}}}}
        with patch.object(self.ct, "sv_json", return_value={"CTProbeDB": db}):
            for frames in ({}, [], {"FrameA": "invalid"}, {"FrameA": {}},
                           {"FrameA": {"type": "Frame"}}, {"FrameA": {"root": True, "parent": "UIParent"}}):
                row["frames"] = frames
                with self.subTest(frames=frames), self.assertRaisesRegex(ValueError, "W13"):
                    self.ct.probe_gaps(self.src)

    def test_readiness_counts_w13_only_when_complete(self):
        found = {"era": {"gaps": {"W13": {"WARRIOR-Human-60": {"v": {"total": 10, "frames": {}, "complete": False}}}}}}
        idle = lambda: [l for l in self.ct.gap_readiness(found, "era") if "not read yet" in l]
        self.assertTrue(idle() and "W13" in idle()[0], "incomplete W13 stays pending")
        found["era"]["gaps"]["W13"]["WARRIOR-Human-60"]["v"]["complete"] = True
        self.assertNotIn("W13", idle()[0].split(": ")[-1].split())

    def test_reputation_layout_survives_the_text_limit_without_exempting_other_strings(self):
        def read(kinds, size, gid="W6"):
            box = {"rowKinds": kinds, "dataProviderSize": size, "label": kinds, "name": "private"}
            rec = {"v": {"ReputationFrame": {"boxes": [box]}}}
            return self.ct._unpack_gap_reading(gid, rec, set())["v"]["ReputationFrame"]["boxes"][0]

        kinds = "HS" + "E" * 498
        box = read(kinds, 500)
        self.assertEqual(box["rowKinds"], kinds)
        self.assertTrue(box["label"]["redacted"])
        self.assertNotIn("name", box)
        for invalid in (read(kinds + "H", 501), read(kinds, 499), read(kinds, 500, "W7"),
                        read("private" + kinds[7:], 500)):
            self.assertTrue(invalid["rowKinds"]["redacted"])

    def test_mixed_builds_keep_their_origin_and_only_current_readings_count(self):
        data = {"CTProbeDB": {"gaps": {}, "gapsInfo": {}}}
        db = data["CTProbeDB"]
        key = "WARRIOR-Human-60"
        for build, value in (("1.15.9.9", 9), ("1.15.9.10", 10)):
            db["gapsInfo"][build] = {"toc": 11509}
            db["gaps"][build] = {key: {"U3": {"v": value}}}
        db["gaps"]["1.15.9.9"][key]["U6"] = {"v": {}, "sourceBuild": "1.15.9.10"}
        from unittest.mock import patch
        with patch.object(self.ct, "sv_json", return_value=data):
            found = self.ct.probe_gaps(self.src)
        self.assertEqual(found["era"]["build"], "1.15.9.10")
        self.assertEqual(found["era"]["gaps"]["U3"][key]["v"], 10)
        self.assertEqual(found["era"]["gaps"]["U6"][key]["sourceBuild"], "1.15.9.9")
        self.assertRegex(self.ct.gap_readiness(found, "era")[0], r"^era: 1 of ")

    def test_split_scene_imports_keep_only_observations_from_the_same_build(self):
        from unittest.mock import patch
        client, key = "forever", "MAGE-Human-60"
        historical, current = "1.60.1.71309", "1.60.1.71346"
        out = os.path.join(self.dir.name, "scenes.json")

        def collect(build, chat, units):
            db = {"gapsInfo": {build: {"toc": 16001}},
                  "gaps": {build: {key: {"C7": {"v": chat}, "U6": {"v": units}}}}}
            with patch.object(self.ct, "sv_json", return_value={"CTProbeDB": db}):
                self.ct._merge_gaps(out, self.ct.probe_gaps(self.src))

        collect(historical, {"CHANNEL": {"n": 17}}, {"dead": {"exists": True}})
        collect(current, {"SAY": {"n": 17}}, {"friendly": {"exists": True}, "hostile": {"oldOnly": True}})
        collect(current, {"YELL": {"n": 17}}, {"hostile": {"exists": True, "canAttack": True}})
        with open(out, encoding="utf-8") as source:
            found = json.load(source)["clients"]
        gaps = found[client]["gaps"]
        self.assertEqual(gaps["C7"][key], {"sourceBuild": current, "v": {"SAY": {"n": 17}, "YELL": {"n": 17}}})
        self.assertEqual(gaps["U6"][key], {"sourceBuild": current, "v": {
            "friendly": {"exists": True}, "hostile": {"exists": True, "canAttack": True}}})
        readiness = self.ct.gap_readiness(found, client)
        self.assertIn("forever: C7 missing current scenes: CHANNEL SYSTEM", readiness)
        self.assertIn("forever: U6 missing current scenes: dead neutralAttackable player tapped", readiness)

    def test_preview_checks_merged_scenes_without_writing_or_granting_replay_credit(self):
        import contextlib, io
        from unittest.mock import patch
        import verify_addon
        path = os.path.join(self.dir.name, "preview.json")
        client, build = "era", "1.15.9.71313"
        def preview():
            stream = io.StringIO()
            with contextlib.redirect_stdout(stream), contextlib.redirect_stderr(stream):
                code = self.ct.main(["gaps", "--src", self.src, "--preview", "-o", path])
            return code, stream.getvalue()

        with open(os.path.join(ROOT, "tools", "clients", "measured-gaps.json")) as source:
            captures = json.load(source)["clients"][client]["gaps"]["U6"]
        scenes = {k: v for rec in captures.values() for k, v in rec["v"].items()}
        db = self.ct.sv_json(self.src)
        db["CTProbeDB"]["gaps"][build]["WARRIOR-Human-60"]["U6"]["v"] = {"hostile": scenes.pop("hostile")}
        with patch.dict(verify_addon.CALIBRATION_FIELDS, {"U6": ()}, clear=True), patch.object(self.ct, "sv_json", return_value=db):
            code, message = preview()
            self.assertEqual(code, 1, message)
            self.assertIn("U6: missing", message)
            self.assertFalse(os.path.exists(path))
            rows = {"WARRIOR-Human-60": dict(sourceBuild=build, v=scenes)}
            previous = json.dumps(dict(format=2, clients={client: dict(build=build, gaps=dict(U6=rows))}))
            with open(path, "w") as dest:
                dest.write(previous)
            code, message = preview()
            self.assertEqual(code, 0, message)
            self.assertNotIn("U6 missing current scenes", message)
            self.assertIn("replay pending", message)
            self.assertNotIn("WARRIOR-Human-60", message)
            with open(path) as source:
                self.assertEqual(source.read(), previous)
            with open(path, "w") as dest:
                dest.write(previous.replace(build, "1.15.9.1"))
            self.assertEqual(preview()[0], 1)

    def test_unsupported_interface_is_not_forever(self):
        with open(self.src, "w", encoding="utf-8") as fh:
            fh.write(self.SV.replace("11509", "120000"))
        with self.assertRaisesRegex(ValueError, "interface"):
            self.ct.probe_gaps(self.src)

    def test_refuse_an_unknown_bundle_without_overwriting_it(self):
        import contextlib, io
        out = os.path.join(self.dir.name, "future.json")
        for source in ('{"format":99,"clients":{}}', '{"format":2,"clients":null}', '{'):
            with open(out, "w") as f:
                f.write(source)
            with contextlib.redirect_stderr(io.StringIO()), contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(self.ct.main(["gaps", "--src", self.src, "-o", out]), 2)
            with open(out) as f:
                self.assertEqual(f.read(), source)

    def test_format_two_merge_cannot_invent_an_observation_build(self):
        path = os.path.join(self.dir.name, "incomplete.json")
        data = {"format": 2, "clients": {"era": {"build": "1.15.9.71313", "gaps": {"W6": {"one": {"v": 1}}}}}}
        original = json.dumps(data)
        with open(path, "w") as f:
            f.write(original)
        with self.assertRaisesRegex(ValueError, "gap build"):
            self.ct._merge_gaps(path, {})
        with open(path) as f:
            self.assertEqual(f.read(), original)

    def test_the_merge_keeps_what_an_earlier_run_read(self):
        import argparse, contextlib, io
        out = os.path.join(self.dir.name, "measured-gaps.json")
        with open(out, "w", encoding="utf-8") as fh:
            json.dump({"format": 1, "clients": {
                "era": {"build": "1.15.8.1", "gaps": {"M1": {"WARRIOR-Human-60": {"v": 1}}}},
                "forever": {"build": "1.60.1.71309", "gaps": {"W6": {"one": {"v": 1}}}},
            }}, fh)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(self.ct.cmd_gaps(argparse.Namespace(src=self.src, out=out, check=False)), 0)
        with open(out, encoding="utf-8") as fh:
            data = json.load(fh)
        self.assertEqual(data["clients"]["forever"]["gaps"]["W6"]["one"]["sourceBuild"], "1.60.1.71309")
        self.assertEqual(sorted(data["clients"]["era"]["gaps"]), ["M1", "U1", "U3", "U6"])
        self.assertEqual(data["clients"]["era"]["build"], "1.15.9.71313")
        self.assertEqual(data["clients"]["era"]["gaps"]["M1"]["WARRIOR-Human-60"]["sourceBuild"], "1.15.8.1")
        self.assertRegex(self.ct.gap_readiness(data["clients"], "era")[0], r"^era: 2 of ")
        with open(self.src, "w", encoding="utf-8") as fh:
            fh.write(self.SV.replace("1.15.9.71313", "1.15.8.1").replace('["xp"] = 0', '["xp"] = 42'))
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(self.ct.cmd_gaps(argparse.Namespace(src=self.src, out=out, check=False)), 0)
        with open(out, encoding="utf-8") as fh:
            self.assertEqual(json.load(fh), data)


if __name__ == "__main__":
    unittest.main()
