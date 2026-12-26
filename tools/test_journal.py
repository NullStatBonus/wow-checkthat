"""The lasting probe (#1133): its lists, its play in the fake client, and the tool that reads its files."""
import contextlib
import copy
import io
import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
PROBE = ROOT / "tools/ctprobe"
sys.path[:0] = [str(ROOT / "tools"), str(PROBE)]
import ct  # noqa: E402
import evidence  # noqa: E402
import gen_journal  # noqa: E402
import journal  # noqa: E402

LUA = unittest.skipUnless(shutil.which("luajit"), "needs luajit")
OLD, NEW = "1.15.9.70000", "1.15.9.70001"


def saved(**more):
    """What a saved file holds after sv_json."""
    session = {"probe": 1, "client": "era", "build": OLD, "character": 1, "level": 60, "class": "MAGE", "race": "Troll", "locale": "enUS", "ended": True,
               "calls": {"UnitClass": [{"key": "x", "args": {"n": 1, "1": "player"}, "returns": {"n": 3, "1": "Mage", "2": "MAGE", "3": 8}, "level": 60, "own": True}]},
               "events": {"BAG_UPDATE": {"count": 9, "rows": [{"args": {"n": 1, "1": 0}, "frameTime": 5.5}]}},
               "episodes": [{"action": "BuyMerchantItem", "args": {"n": 1, "1": 1}, "level": 60, "before": {"at": "vendor", "money": 0}, "after": {"at": "vendor", "money": -5},
                             "follow": [{"event": "PLAYER_MONEY", "after": 0.2, "frame": 6, "args": {"n": 0}}]}],
               "frames": {"MerchantFrame": {"width": 384, "type": "Frame", "parent": "UIParent", "strata": "MEDIUM"}}}
    session.update(more)
    return {"format": 1, "salt": 7, "characters": [{"key": 99, "class": "MAGE"}], "sessions": [session], "done": {OLD: {"login": {"PLAYER_LOGIN": 60}}}}


def store_of(*dbs):
    store = {"format": 1, "clients": {}}
    for db in dbs:
        sessions, _, done = journal.clean(db)
        journal.merge(store, sessions, done)
    return store


class Lists(unittest.TestCase):
    def test_the_generated_lists_are_current(self):
        self.assertEqual(gen_journal.main([]), 0, "run python tools/ctprobe/gen_journal.py --write")

    def test_a_read_that_nobody_reviewed_stops_the_generator(self):
        rules = gen_journal.load(gen_journal.RULES)
        rules["reviewed"] = rules["reviewed"].replace("UnitIsTrivial ", "")
        self.assertEqual(gen_journal.undecided(rules, evidence.read_list()), ["UnitIsTrivial"])

    def test_no_action_is_called_and_the_withdrawn_scans_stay_out(self):
        rules, rows = gen_journal.load(gen_journal.RULES), evidence.read_list()
        for client in ("era", "forever"):
            reads, watch, events, _, exists = gen_journal.lists(rules, rows, client)
            names = {r.split("|")[0] for r in reads}
            self.assertFalse(names & {w.split("|")[0] for w in watch})
            self.assertFalse(names & set(rules["flows"]))
            for name in names:
                self.assertRegex(name.split(".")[-1], r"^(Get|Is|Has|Can|Num|Unit|Does|Are|Should|Was|Find|In[A-Z]|Player|EJ_Get|BN|Have|Casting|Flyout|Pet|Cursor|"
                                 r"Loot|Spell|Item|Taxi|Ready|Aura|Container|Incoming|CombatLogGet)")
                self.assertNotRegex(name, r"(^|\.)Set[A-Z]|Cancel|Delete|OpenMenu|GetQuestReward$|GetNextToast")
            if client == "forever":
                self.assertEqual({r.split(".")[0] for r in reads if re.search(r"[|;]0(;|$)", r)} - {"C_Container", "C_Item"}, set(), "a lone 0 (#424)")
        own = [key for keys in rules["arguments"] if keys != "note" for key in keys.split(";")]
        self.assertFalse([k for k in own if "0" in k.lstrip("@").split(",")], "slot 0 can crash the game (#844)")
        self.assertNotIn("COMBAT_LOG_EVENT", " ".join(gen_journal.lists(rules, rows, "forever")[2]))

    def test_every_need_of_a_situation_can_happen(self):
        rules = gen_journal.load(gen_journal.RULES)
        for client in ("era", "forever"):
            _, watch, _, _, exists = gen_journal.lists(rules, evidence.read_list(), client)
            watched = {w.split("|")[0] for w in watch}
            for line in gen_journal.situations(rules, client, exists):
                for need in line.split("=")[1].split():
                    for name in need.split("|"):
                        if name != "SELL" and not re.fullmatch(r"[A-Z][A-Z0-9_]+", name):
                            self.assertIn(name, watched, line)


@LUA
class Play(unittest.TestCase):
    def test_the_probe_plays_through_on_both_clients(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            code = ct.main(["test", str(PROBE / "CTJournal"), "--tests", str(PROBE / "journal")])
        self.assertEqual(code, 0, out.getvalue())
        self.assertIn("30 passed, 0 failed", out.getvalue())

    def test_one_file_fills_the_rows_that_it_can(self):
        for client in ("era", "forever"):
            with self.subTest(client), tempfile.TemporaryDirectory() as tmp:
                path, store = Path(tmp) / "CTJournal.lua", Path(tmp) / "journal.json"
                with open(path, "wb") as f:
                    subprocess.run(["luajit", "tools/ctprobe/journal/session.lua", client, "patch"], cwd=ROOT, check=True, stdout=f)
                said = []
                self.assertEqual(journal.add([path], Path(tmp) / "keep", store, out=said.append), 0, said)
                builds = journal.load(store)["clients"][client]
                self.assertEqual(len(builds), 2)
                first, second = (builds[b] for b in sorted(builds, key=journal.build_key))
                rules, rows = gen_journal.load(gen_journal.RULES), evidence.read_list()
                # All but those that need a target, or a situation that this session did not have
                templated = {r.split("|")[0] for r in gen_journal.lists(rules, rows, client)[0] if re.search(r"[|;](-|player|item|location|\d[\d,]*)(;|$)", r)
                             or "|vendor|" in r and not r.endswith("|")}
                missing = templated - set(first["calls"])
                self.assertFalse(missing, "own reads without a row")
                self.assertEqual([e["action"] for e in first["episodes"]], ["BuyMerchantItem", "C_Container.UseContainerItem"])
                self.assertIn("PLAYER_MONEY", [f["event"] for f in first["episodes"][0]["follow"]])
                self.assertEqual(sorted(first["done"]["vendor"]), ["BuyMerchantItem", "MERCHANT_SHOW", "SELL"])
                # The newer build answers UnitClass with fewer values. Both stay, and the report shows it.
                self.assertEqual({r["n"] for r in first["calls"]["UnitClass"] if r["args"]["v"] == ["player"]}, {3})
                self.assertIn(2, {r["n"] for r in second["calls"]["UnitClass"]})
                self.assertTrue([d for d in journal.differences(builds) if d.startswith("UnitClass(player)") and "2 values" in d and "3 values" in d])
                before = store.read_text(encoding="utf-8")
                journal.add([path], Path(tmp) / "keep", store, out=said.append)
                self.assertIn(" 0 new observations", said[-2] + said[-1])
                self.assertEqual(store.read_text(encoding="utf-8"), before)
                said.clear()
                journal.ask("PLAYER_MONEY", Path(tmp) / "keep", out=said.append)
                self.assertTrue(any('"frame"' in line for line in said), "an old export answers a new question")


class Files(unittest.TestCase):
    def test_names_and_unknown_fields_do_not_pass(self):
        db = saved()
        s = db["sessions"][0]
        s["name"] = "Zorblat"
        db["characters"][0]["name"] = "Zorblat"
        s["calls"]["UnitClass"][0]["returns"]["1"] = "Zorblat"
        s["calls"]["GetGuildInfo"] = [{"args": {"n": 1, "1": "Zorblat"}, "returns": {"n": 2, "1": "Zorblat", "2": {"t": {"Zorblat x": 1, "ok": "Zorblat"}}}}]
        s["calls"]["Zorblat of Quux"] = s["calls"]["UnitClass"]
        s["calls"]["BNGetFriendInfoByID"] = [{"args": {"n": 1, "1": 123456789}, "returns": {"n": 1, "1": 123456789}}]
        s["events"]["CHAT_MSG_SAY"] = {"count": 1, "rows": [{"args": {"n": 2, "1": "Zorblat says", "2": "Zorblat"}, "at": "Zorblat"}]}
        s["episodes"][0]["before"]["at"] = "Zorblat"
        s["episodes"][0]["follow"][0]["args"] = {"n": 1, "1": "Zorblat"}
        s["frames"]["MerchantFrame"]["strata"] = "Zorblat"
        s["class"] = "Zorblat 1"
        db["done"][OLD]["login"]["Zorblat x"] = 1
        sessions, left_out, done = journal.clean(db)
        text = json.dumps([sessions, done])
        self.assertNotIn("Zorblat", text)
        self.assertNotIn("123456789", text)
        self.assertEqual(left_out["UnitClass"], ["Zorblat"])
        self.assertEqual(sessions[0]["calls"]["UnitClass"][0]["v"], [{"len": 7}, "MAGE", 8])

    def test_the_tool_counts_unknown_texts_and_does_not_print_them(self):
        db = saved()
        db["sessions"][0]["calls"]["UnitClass"][0]["returns"]["1"] = "Zorblat"
        said = []
        with tempfile.TemporaryDirectory() as tmp, mock.patch.object(ct, "sv_json", return_value={"CTJournalDB": db}):
            self.assertEqual(journal.add(["x"], tmp, Path(tmp) / "s.json", out=said.append), 0)
            self.assertIn("Zorblat", next(Path(tmp).glob("*.texts")).read_text(encoding="utf-8"))
            self.assertNotIn("Zorblat", (Path(tmp) / "s.json").read_text(encoding="utf-8"))
        self.assertIn("UnitClass 1", said[1])
        self.assertNotIn("Zorblat", " ".join(said))

    def test_other_files_are_refused(self):
        said = []
        for top in ([], {}, {"CTJournalDB": {"format": 2}}, {"CTJournalDB": []}):
            with tempfile.TemporaryDirectory() as tmp, mock.patch.object(ct, "sv_json", return_value=top):
                self.assertEqual(journal.add(["x"], tmp, Path(tmp) / "s.json", out=said.append), 1, top)
        self.assertEqual(len(said), 4)
        db = saved()
        db["sessions"] = [None, 5, {"client": "retail", "build": OLD}, {"client": "era", "build": "x"}, {"client": "era", "build": OLD, "calls": [1], "events": 3, "episodes": {"a": 1}}]
        self.assertEqual(len(journal.clean(db)[0]), 1)

    def test_a_second_character_adds_and_a_difference_shows(self):
        one, two = saved(), saved()
        two["salt"], two["characters"][0]["key"] = 8, 100
        two["sessions"][0]["calls"]["UnitClass"][0]["returns"] = {"n": 2, "1": "Mage", "2": "MAGE"}
        store = store_of(one, two)
        here = store["clients"]["era"][OLD]
        self.assertEqual(len(here["people"]), 2)
        self.assertEqual([r["n"] for r in here["calls"]["UnitClass"]], [3, 2])
        self.assertEqual(len(journal.differences(store["clients"]["era"])), 1)
        # The same character may get another answer on the same build: a buff or a level explains it, so it is not reported.
        three = saved()
        three["sessions"].append(copy.deepcopy(two["sessions"][0]))
        self.assertEqual(journal.differences(store_of(three)["clients"]["era"]), [])

    def test_the_report_names_what_is_wanted(self):
        said = []
        journal.report(store_of(saved()), out=said.append)
        text = "\n".join(said)
        self.assertIn("era 1.15.9.70000: 1 characters (Troll MAGE, level 60)", text)
        self.assertIn("partly, still wanted: login (PLAYER_ENTERING_WORLD)", text)
        self.assertRegex(text, r"wanted: pet, vendor, trainer")
        self.assertIn("forever: nothing noted yet", text)

    def test_the_store_keeps_one_observation_on_a_line(self):
        with tempfile.TemporaryDirectory() as tmp:
            path, store = Path(tmp) / "s.json", store_of(saved())
            journal.write_store(store, path)
            self.assertEqual(journal.load(path), store)
            self.assertEqual(len([line for line in path.read_text(encoding="utf-8").splitlines() if '"MAGE", 8' in line]), 1)

    def test_changed_blizzard_code_names_the_situations(self):
        with tempfile.TemporaryDirectory() as tmp:
            for side, line in (("old", "BuyMerchantItem(i)"), ("new", "BuyMerchantItem(i, 1)")):
                (Path(tmp) / side).mkdir()
                (Path(tmp) / side / "A.lua").write_text("GetMoney()\n" + line + "\n", encoding="utf-8")
            found = journal.patch("era", Path(tmp) / "old", Path(tmp) / "new", out=lambda _: None)
            self.assertEqual(found, {"vendor": {"BuyMerchantItem"}})
            with self.assertRaises(journal.Refused):
                journal.patch("era", Path(tmp) / "none", Path(tmp) / "new")


class Evidence(unittest.TestCase):
    def test_a_noted_answer_is_evidence_and_an_empty_one_is_idle(self):
        db = saved()
        db["sessions"][0]["calls"]["GetMoney"] = [{"args": {"n": 0}, "returns": {"n": 1, "1": {"type": "number"}}}]
        db["sessions"][0]["calls"]["UnitXP"] = [{"args": {"n": 0}, "returns": {"error": True}}]
        with mock.patch.object(evidence, "journal", return_value=store_of(db)["clients"]["era"]):
            found, frames = evidence.readings("era"), evidence.seen_frames("era")
        self.assertEqual(found["UnitClass"][OLD], {"journal": True})
        self.assertEqual(found["GetMoney"][OLD], {"journal": False})
        self.assertNotIn(OLD, found.get("UnitXP", {}))
        self.assertEqual(found["BAG_UPDATE"][OLD], {"journal": True})
        self.assertIn(OLD, frames["MerchantFrame"])


if __name__ == "__main__":
    unittest.main()
