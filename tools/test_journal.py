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
import zipfile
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
    session = {"probe": 1, "client": "era", "build": OLD, "character": 77, "level": 60, "group": "high", "class": "MAGE", "race": "Troll", "locale": "enUS", "ended": True,
               "calls": {"UnitClass": [{"key": "x", "args": {"n": 1, "1": "player"}, "returns": {"n": 3, "1": "Mage", "2": "MAGE", "3": 8}, "level": 60, "own": True}]},
               "events": {"BAG_UPDATE": {"count": 9, "rows": [{"args": {"n": 1, "1": 0}, "time": 5.5}]}, "PLAYER_LOGIN": {"count": 1, "rows": [{"args": {"n": 0}, "time": 1}]}},
               "episodes": [{"action": "BuyMerchantItem", "args": {"n": 1, "1": 1}, "level": 60, "before": {"at": "vendor", "money": 0}, "after": {"at": "vendor", "money": -5},
                             "follow": [{"event": "PLAYER_MONEY", "after": 0.2, "frame": 6, "args": {"n": 0}}]}],
               "frames": {"MerchantFrame": {"width": 384, "height": 512, "type": "Frame", "parent": "UIParent", "strata": "MEDIUM"}}}
    session.update(more)
    return {"format": 1, "characters": [{"class": "MAGE"}], "sessions": [session], "done": {OLD: {"high": {"login": {"PLAYER_LOGIN": 60}}}}}


def store_of(*dbs):
    store = {"format": 1, "clients": {}}
    for db in dbs:
        sessions, done, _, _ = journal.clean(db)
        journal.merge(store, sessions, done)
    return store


class Lists(unittest.TestCase):
    def test_the_generated_lists_are_current(self):
        self.assertEqual(gen_journal.main([]), 0, "run python tools/ctprobe/gen_journal.py --write")

    def test_a_name_without_a_decision_stops_the_generator(self):
        for group, kind, name in (("reads", "plain", "UnitExists"), ("actions", "plain", "BuyMerchantItem"), ("events", "plain", "BAG_UPDATE")):
            rules = gen_journal.load(gen_journal.RULES)
            rules[group][kind] = " ".join(n for n in rules[group][kind].split() if n != name)
            self.assertEqual(set(gen_journal.lists(rules, evidence.read_list(), "era")[4]), {name})
            with mock.patch.object(gen_journal, "load", side_effect=lambda p, r=rules, real=gen_journal.load: r if p == gen_journal.RULES else real(p)):
                with self.assertRaisesRegex(SystemExit, name):
                    gen_journal.render()
        with self.assertRaisesRegex(SystemExit, "stands twice"):
            gen_journal.policy(gen_journal.load(gen_journal.RULES)["reads"] | {"content": "UnitIsTrivial"})

    def test_what_can_name_a_person_saves_types_only(self):
        rules = gen_journal.load(gen_journal.RULES)
        reads, actions, events = (gen_journal.policy(rules[g]) for g in ("reads", "actions", "events"))
        for name in ("UnitName", "GetActionInfo", "GetFactionInfo", "C_Reputation.GetFactionDataByIndex", "GetRealmName", "GetGuildInfo", "GetGuildRosterInfo", "GetMoney", "GetAuctionItemInfo", "GetActionText", "GetMacroInfo", "GetStablePetInfo", "C_CVar.GetCVar",
                     "GetInboxHeaderInfo", "GetRaidRosterInfo", "GetPlayerInfoByGUID", "GetBattlefieldScore", "BNGetFriendInfo", "GetTradeSkillListLink"):
            self.assertEqual(reads[name], "t", name)
        for name in ("SendChatMessage", "SendMail", "C_BattleNet.SendWhisper", "C_PartyInfo.InviteUnit", "GuildInvite", "SetSendMailMoney", "JoinChannelByName"):
            self.assertEqual(actions[name], "t", name)
        for name in events:
            if re.match("CHAT_MSG|BN_", name):
                self.assertEqual(events[name], "t", name)

    def test_no_action_is_called_and_the_withdrawn_scans_stay_out(self):
        rules, rows = gen_journal.load(gen_journal.RULES), evidence.read_list()
        for client in ("era", "forever"):
            reads, watch, _, _, _, _ = gen_journal.lists(rules, rows, client)
            names = {r.split("|")[0] for r in reads}
            self.assertFalse(names & {w.split("|")[0] for w in watch})
            self.assertFalse(names & set(rules["flows"]))
            for name in names:
                self.assertRegex(name.split(".")[-1], r"^(Get|Is|Has|Can|Num|Unit|Does|Are|Should|Was|Find|In[A-Z]|Player|EJ_Get|BN|Have|Casting|Flyout|Pet|Cursor|"
                                 r"Loot|Spell|Item|Taxi|Ready|Aura|Container|Incoming|CombatLogGet)")
                self.assertNotRegex(name, r"(^|\.)Set[A-Z]|Cancel|Delete|OpenMenu|GetQuestReward$|GetNextToast")
            if client == "forever":
                self.assertEqual({r.split(".")[0] for r in reads if re.search(r"[|;]0(;|$)", r)} - {"C_Container", "C_Item"}, set(), "a lone 0 (#424)")
            for r in reads:  # only the item in the bag: another one makes the game ask the server
                if re.match(r"C_Item\.GetItem(Info|Name|Spell|Link)|GetItemInfo", r):
                    self.assertNotRegex(r, r"[|;]\d", r)
        own = [key for keys in rules["arguments"] if keys != "note" for key in keys.split(";")]
        self.assertFalse([k for k in own if "0" in k.lstrip("@").split(",")], "slot 0 can crash the game (#844)")
        self.assertNotIn("COMBAT_LOG_EVENT", " ".join(gen_journal.lists(rules, rows, "forever")[2]))

    def test_no_list_asks_for_the_entry_before_the_first(self):
        """Index 0 most likely crashed both clients, and pcall cannot catch that (docs/contracts.md, Client crash evidence)."""
        text = (ROOT / "tools/ctprobe/CTJournal/JournalList.lua").read_text(encoding="utf-8")
        asked = [line.split("|")[0] for block in re.findall(r"reads = \[\[\n(.*?)\]\]", text, re.S) for line in block.splitlines()
                 if "0" in re.split("[;,]", line.split("|")[3].replace("@", ""))]
        self.assertTrue(asked)
        self.assertEqual([n for n in asked if not re.match(r"C_Container\.|C_Item\.GetItem(Sub)?Class", n)], [])
        found = [("1,0", None), ("player,0", None), ("0", None), ("10", None)]
        self.assertEqual(gen_journal.templates("GetQuestLogLeaderBoard", found, {}), ["10"])
        self.assertEqual(gen_journal.templates("C_Container.GetContainerItemInfo", [("0,1", None)], {}), ["0,1"])

    def test_the_probe_only_listens_on_classic_era(self):
        """One of its reads crashed 1.15.9.71313, and pcall cannot catch that. Where it does read, the crash report must name the call."""
        lists, probe = gen_journal.render(), (PROBE / "CTJournal/Journal.lua").read_text(encoding="utf-8")
        era, forever = lists[lists.index("\n  era = {"):lists.index("\n  forever = {")], lists[lists.index("\n  forever = {"):]
        self.assertIn("listens = true", era)
        self.assertNotRegex(era, r"login=.*READS")
        self.assertNotIn("listens = true", forever)
        self.assertRegex(forever, r"login=.*READS")
        calls = list(re.finditer(r"pcall\(row\.fn", probe))
        self.assertEqual(len(calls), 2)
        for call in calls:
            self.assertIn("local reading = ", probe[probe.rindex("local function", 0, call.start()):call.start()])

    def test_every_need_of_a_situation_can_happen(self):
        rules = gen_journal.load(gen_journal.RULES)
        for client in ("era", "forever"):
            _, watch, _, _, _, exists = gen_journal.lists(rules, evidence.read_list(), client)
            watched = {w.split("|")[0] for w in watch}
            for line in gen_journal.situations(rules, client, exists):
                for need in line.split("=")[1].split():
                    for name in need.split("|"):
                        if name != "SELL" and not re.fullmatch(r"[A-Z][A-Z0-9_]+", name):
                            self.assertIn(name, watched, line)
            events = {e.split("|")[0] for e in gen_journal.lists(rules, evidence.read_list(), client)[2]}
            for line in gen_journal.situations(rules, client, exists):  # each one leaves a row
                for name in re.split("[ |]", line.split("=")[1]):
                    if name not in gen_journal.OWN_NEEDS:
                        self.assertTrue(name in events or events & set(rules["results"].get(name, "").split()), name)
        for group in journal.GROUPS:  # each situation that a group is asked for has a card in its tour, or in the one for more players
            cards = set(re.findall(r"id: j\.(\w+)", gen_journal.tour(group) + gen_journal.tour("together"))) - {"version"}
            self.assertLessEqual(set(rules["groups"][group].split()), cards)
        self.assertLessEqual(set(" ".join(rules["groups"][g] for g in journal.GROUPS).split()), set(rules["situations"]))


@LUA
class Play(unittest.TestCase):
    def test_the_probe_plays_through_on_both_clients(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            code = ct.main(["test", str(PROBE / "CTJournal"), "--tests", str(PROBE / "journal")])
        self.assertEqual(code, 0, out.getvalue())
        self.assertIn("52 passed, 0 failed", out.getvalue())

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
                             or "|vendor|" in r and not r.endswith("|")} - {"GetItemStats"}
                missing = templated - set(first["calls"])
                if client in rules["listenOnly"]:
                    self.assertEqual((first["calls"], second["calls"], first["frames"]), ({}, {}, {}), "it only listens")
                    self.assertEqual(sorted(first["done"]["high"]["login"]), ["PLAYER_ENTERING_WORLD", "PLAYER_LOGIN"])
                else:
                    self.assertFalse(missing, "own reads without a row")
                self.assertEqual([e["action"] for e in first["episodes"]], ["BuyMerchantItem", "C_Container.UseContainerItem"])
                self.assertIn("PLAYER_MONEY", [f["event"] for f in first["episodes"][0]["follow"]])
                self.assertEqual(sorted(first["done"]["high"]["vendor"]), ["BuyMerchantItem", "MERCHANT_SHOW", "SELL"])
                if client not in rules["listenOnly"]:  # The newer build answers UnitClass with fewer values. Both stay, and the report shows it.
                    self.assertEqual({r["n"] for r in first["calls"]["UnitClass"] if r["args"]["v"] == ["player"]}, {3})
                    self.assertIn(2, {r["n"] for r in second["calls"]["UnitClass"]})
                    self.assertTrue([d for d in journal.differences(builds) if d.startswith("UnitClass(player)") and "2 values" in d and "3 values" in d])
                self.assertEqual(first["episodes"][0]["before"]["at"], "vendor")
                before = store.read_text(encoding="utf-8")
                journal.add([path], Path(tmp) / "keep", store, out=said.append)
                self.assertIn(" 0 new observations", " ".join(said[-2:]))
                self.assertEqual(store.read_text(encoding="utf-8"), before)
                said.clear()
                journal.ask("PLAYER_MONEY", Path(tmp) / "keep", out=said.append)
                self.assertTrue(any('"frame"' in line for line in said), "an old export answers a new question")


class Files(unittest.TestCase):
    def test_only_what_the_game_wrote_passes(self):
        """Every field of a file that somebody changed by hand, with names that look like identifiers."""
        bad, big = "Zorblat", "ZORBLAT"
        db = saved()
        s = db["sessions"][0]
        s["name"] = db["characters"][0]["name"] = bad
        s["calls"]["UnitClass"][0]["returns"] = {"n": 4, "1": bad, "2": big, "3": {"guid": bad}, "4": {"type": bad, "t": {bad: 1, "zorblat": 1, "name": bad}}}
        s["calls"]["UnitClass"][0]["args"]["1"] = big
        s["calls"]["UnitClass"][0]["at"] = bad
        s["calls"][bad] = s["calls"]["UnitClass"]
        s["calls"]["UnitExists"] = [{"args": {"n": 1, "1": big}, "returns": {"n": 1, "1": big}}]
        s["calls"]["BNGetFriendInfoByID"] = [{"args": {"n": 1, "1": 987654321}, "returns": {"n": 2, "1": 987654321, "2": {"t": {"accountName": big, "zorblat": 5, "#987654321": 1}}}}]
        s["calls"]["GetMoney"] = [{"args": {"n": 0}, "returns": {"n": 1, "1": 987654321}}]
        s["events"]["CHAT_MSG_SAY"] = {"count": 1, "rows": [{"args": {"n": 2, "1": big, "2": bad}, "at": bad}]}
        s["events"][big] = s["events"]["BAG_UPDATE"]
        s["events"]["COMBAT_LOG_EVENT:" + big] = s["events"]["BAG_UPDATE"]
        s["episodes"][0]["before"].update(at=bad, cursor=bad, instance=big, target=bad)
        s["episodes"][0]["with"] = [bad]
        s["episodes"][0]["follow"] += [{"event": big, "args": {"n": 0}}, {"event": "UI_ERROR_MESSAGE", "args": {"n": 2, "1": 5, "2": bad}}]
        s["episodes"].append({"action": "SendChatMessage", "args": {"n": 2, "1": big, "2": "SAY"}})
        s["frames"]["MerchantFrame"].update(strata=bad, parent=bad, type=bad)
        s["frames"][bad] = s["frames"]["MerchantFrame"]
        s.update({"class": big, "race": bad, "locale": "zoRB"})
        self.assertNotIn(bad, json.dumps(store_of(saved(group=bad))))
        db["done"][OLD]["high"].update({bad: {"PLAYER_LOGIN": 1}, "vendor": {bad: 1, "MERCHANT_SHOW": bad}})
        store = store_of(db)
        self.assertNotRegex(json.dumps(store), "(?i)zorb|987654321")
        here = store["clients"]["era"][OLD]
        self.assertEqual([r["args"]["v"] for r in here["calls"]["UnitExists"]], [[{"len": 7}]])
        self.assertEqual(here["calls"]["BNGetFriendInfoByID"][0]["v"], [{"type": "number"}, {"t": {"accountName": {"type": "string"}}}])
        self.assertEqual(here["done"], {"high": {"login": {"PLAYER_LOGIN": 60}}})
        # The review option keeps new texts, but only of functions whose texts the game writes.
        db["sessions"][0]["calls"]["UnitClass"][0]["returns"]["1"] = "New class"
        text = json.dumps(journal.clean(db, texts=True)[0])
        self.assertIn("New class", text)
        self.assertNotIn("SAY", text.replace("CHAT_MSG_SAY", ""))

    def test_a_link_stays_when_the_game_has_its_name(self):
        c = journal.Cleaner("era")
        c.game = c.game | {"Test pelt"}
        for text, kept in (("|cffffffff|Hitem:42::::::::60::::::::::|h[Test pelt]|h|r", True), ("|cffffffff|Hitem:42::::::::60::::::::::|h[Zorblat]|h|r", False),
                           ("|cffffffff|Hplayer:Zorblat|h[Test pelt]|h|r", False), ("|cZorblatX|Hitem:1|h[Test pelt]|h|r", False), ("Interface/小明", False), ("Interface/Icons/Bo", False)):
            self.assertEqual(c.text(text, "C_Item.GetItemLink", "c") == text, kept, text)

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

    def test_other_and_damaged_files_are_refused_and_the_rest_is_still_merged(self):
        said, deep = [], {}
        for _ in range(3000):
            deep = {"t": deep}
        odd = [saved(episodes=[{"action": {"t": 1}}, {"action": "BuyMerchantItem", "args": {"n": 0}, "with": [{}], "follow": [{"event": {}}]}]), saved(events={"BAG_UPDATE": 5}), saved(calls=[{}])]
        for db in odd:  # a table where a name belongs is only left out
            self.assertEqual(len(journal.clean(db)[0]), 1)
        tops = [[], {}, {"CTJournalDB": {"format": 2}}, {"CTJournalDB": []}, {"CTJournalDB": {"format": 1, "sessions": 5}}, RecursionError("deep"), TypeError("odd"), {"CTJournalDB": saved()}]
        with tempfile.TemporaryDirectory() as tmp, mock.patch.object(ct, "sv_json", side_effect=tops):
            self.assertEqual(journal.add(["x"] * len(tops), tmp, Path(tmp) / "s.json", out=said.append), 1)
            self.assertIn("UnitClass", journal.load(Path(tmp) / "s.json")["clients"]["era"][OLD]["calls"])
        self.assertEqual(sum("refused" in line for line in said), len(tops) - 1)
        self.assertLess(len(json.dumps(journal.clean(saved(calls={"UnitClass": [{"args": {"n": 0}, "returns": {"n": 1, "1": deep}}]}))[0])), 5000)

    def test_the_sum_of_money_does_not_pass(self):
        db = saved()
        db["sessions"][0]["calls"]["GetCoinTextureString"] = [{"args": {"n": 1, "1": 7357}, "returns": {"n": 1, "1": ""}}]  # not the probe's own call
        db["sessions"][0]["episodes"][0].update(before={"money": 7357}, after={"money": 7357})
        self.assertNotIn("7357", json.dumps(store_of(db)))

    def test_a_shared_file_with_a_name_a_realm_and_chat_is_cleaned(self):
        """The whole way from a Lua file that somebody sent."""
        lua = 'CTJournalDB = { format = 1, owner = "Zorblat", sessions = { { client = "era", build = "%s", character = 5, level = 60, note = "Zorblat-Farrealm", calls = { UnitName = { ' \
              '{ args = { n = 1, "player" }, returns = { n = 2, "Zorblat", "Farrealm" } } } }, events = { CHAT_MSG_SAY = { count = 1, rows = { { args = { n = 2, "meet me", "Zorblat-Farrealm" } } } } } } } }\n' % OLD
        said = []
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "good.lua").write_text(lua, encoding="utf-8")
            Path(tmp, "bad.lua").write_text("os.exit(1) CTJournalDB = {", encoding="utf-8")
            Path(tmp, "large.lua").write_text(lua, encoding="utf-8")
            with mock.patch.object(journal.os.path, "getsize", side_effect=lambda p: 10 ** 9 if "large" in str(p) else 10):
                self.assertEqual(journal.add([Path(tmp, n) for n in ("good.lua", "bad.lua", "large.lua")], Path(tmp, "keep"), Path(tmp, "s.json"), out=said.append), 1)
            kept = Path(tmp, "s.json").read_text(encoding="utf-8") + "".join(p.read_text(encoding="utf-8") for p in Path(tmp, "keep").glob("*.json"))
        self.assertIn("UnitName", kept)
        self.assertNotRegex(kept + " ".join(said), "(?i)zorblat|farrealm|meet me")
        self.assertEqual(sum("refused" in line for line in said), 2)

    def test_the_page_shows_what_is_wanted_now(self):
        self.assertTrue(journal.page(journal.open_store(journal.STORE)), "run python tools/journal.py page")
        now, heard = journal.load(journal.ROOT / "tools/clients/era.json")["build"], journal.generated("era")[0]["events"]
        # Two events that nobody has noted yet, so that a new recording in the repository does not change this test
        open_ = [r for r in evidence.read_list() if r[0] == "era" and r[1] == "events" and r[5] == "none" and r[2] in heard]
        place = next(p for p in ("group", "spells", "quest", "chat") if sum(r[8] == p for r in open_) >= 2)
        two, title = [r[2] for r in open_ if r[8] == place][:2], re.escape(gen_journal.load(gen_journal.RULES)["tour"][place]["title"])

        def high(build):
            db = saved(build=build)
            db["done"] = {build: {"high": {"login": {"PLAYER_LOGIN": 60, "PLAYER_ENTERING_WORLD": 60}}}}
            events = db["sessions"][0]["events"]
            for name in ("PLAYER_ENTERING_WORLD", *two):
                events[name] = events["PLAYER_LOGIN"]
            return journal.wanted(store_of(db))
        before = journal.wanted(store_of())
        self.assertRegex(before, r"Let the journal read \| \d+ \| new, low, high")
        names = journal.generated("era")[0]  # only what the probe can still note there: no answers of functions and no windows
        still = [r for r in evidence.read_list() if r[0] == "era" and r[8] == "login" and r[5] in ("none", "old") and now not in r[7].split()]
        noted, reads = (sum(r[2] in {n for k in keys for n in names[k]} for r in still) for keys in (("watch", "events"), ("reads", "frames")))
        self.assertGreater(reads, 0, "there is something to leave out")
        self.assertIn(f"Let the journal read | {noted} |", before)
        self.assertRegex(high(now), r"Let the journal read \| \d+ \| new, low \|")
        self.assertEqual(high(OLD), before, "an older version answers nothing for this one")
        count = [int(re.search(title + r"[^|]*\| (\d+)", page)[1]) for page in (before, high(now))]
        self.assertEqual(count[0] - count[1], 2, "the two noted events are no longer open")

    def test_a_need_without_a_row_is_not_believed(self):
        db = saved()
        db["done"][OLD]["high"].update(input={"MODIFIER_STATE_CHANGED": 60}, vendor={"SELL": 60, "BuyMerchantItem": 60})
        db["done"][OLD]["low"] = {"login": {"PLAYER_LOGIN": 20}}
        self.assertEqual(store_of(db)["clients"]["era"][OLD]["done"], {"high": {"login": {"PLAYER_LOGIN": 60}, "vendor": {"BuyMerchantItem": 60}}})

    def test_a_flood_of_rows_or_characters_is_cut(self):
        row = {"args": {"n": 0}, "returns": {"n": 0}}
        with mock.patch.object(journal, "MOST", 3), mock.patch.object(journal, "PEOPLE", 2):
            db = saved(calls={"UnitClass": [row] * 9})
            db["sessions"] += [dict(db["sessions"][0]), *(dict(db["sessions"][0], character=n) for n in (1, 2, 3))]
            sessions = journal.clean(db)[0]
        self.assertEqual([len(s["calls"]["UnitClass"]) for s in sessions], [3, 0, 3])

    def test_the_package_holds_the_addon_the_tours_and_the_page(self):
        with tempfile.TemporaryDirectory() as tmp:
            journal.pack(Path(tmp, "x", "j.zip"), out=str)
            with zipfile.ZipFile(Path(tmp, "x", "j.zip")) as z:
                names = set(z.namelist())
                self.assertLessEqual({"CTJournal/Journal.lua", "CTJournal/JournalList.lua", "CTJournal/CTJournal_Vanilla.toc", "CTJournal/CTJournal_Camelot.toc", "READ-ME.md"}, names)
                for group in (*journal.GROUPS, "together"):
                    self.assertTrue(z.read(f"tours/{group}.txt").startswith(b"!CT1!"), group)
                self.assertNotIn("banner.png", z.read("READ-ME.md").decode())

    def test_a_damaged_row_gives_nothing_and_is_counted(self):
        db = saved(calls={"UnitClass": [{"args": {"n": "x"}, "returns": {"n": 1}}, {"args": {"n": 0}}, 5], "Nonsense": []}, events={"BAG_UPDATE": {}, "BAG_CLOSED": {"count": 3, "rows": [{}]}},
                   episodes=[{"action": "BuyMerchantItem"}], frames={"MerchantFrame": {}})
        db["sessions"] += [None, {"client": "retail", "build": OLD}, {"client": "era", "build": OLD, "character": "x", "level": 5}, {"client": "era", "build": OLD, "character": 5}]
        sessions, _, _, dropped = journal.clean(db)
        self.assertEqual(len(sessions), 1)
        self.assertEqual(dropped, 11)
        store = store_of(db)["clients"]["era"]
        store[OLD]["events"]["BAG_CLOSED"] = store[OLD]["frames"]["MerchantFrame"] = []  # an empty list in the store counts for nothing either
        with mock.patch.object(evidence, "journal", return_value=store):
            found, frames = evidence.readings("era"), evidence.seen_frames("era")
        self.assertFalse([n for n in ("UnitClass", "BAG_UPDATE", "BAG_CLOSED") if OLD in found.get(n, {})])
        self.assertNotIn(OLD, frames.get("MerchantFrame", ()))

    def test_a_second_character_adds_and_a_difference_shows(self):
        one, two = saved(), saved(character=78)
        two["sessions"][0]["calls"]["UnitClass"][0]["returns"] = {"n": 2, "1": "Mage", "2": "MAGE"}
        store = store_of(one, two)
        here = store["clients"]["era"][OLD]
        self.assertEqual(sorted(here["people"]), ["0000004d", "0000004e"])
        self.assertEqual([(r["n"], r["who"]) for r in here["calls"]["UnitClass"]], [(3, ["0000004d"]), (2, ["0000004e"])])
        self.assertEqual([r["who"] for r in here["events"]["BAG_UPDATE"]], [["0000004d", "0000004e"]], "one row, two characters")
        self.assertEqual(len(journal.differences(store["clients"]["era"])), 1)
        # The same character may get another answer on the same build: a buff or a level explains it, so it is not reported.
        three = saved()
        three["sessions"].append(dict(copy.deepcopy(two["sessions"][0]), character=77))
        self.assertEqual(journal.differences(store_of(three)["clients"]["era"]), [])

    def test_the_report_names_what_is_wanted(self):
        said = []
        journal.report(store_of(saved()), out=said.append)
        text = "\n".join(said)
        self.assertIn("era 1.15.9.70000: 1 characters (Troll MAGE, level 60)", text)
        self.assertRegex(text, r"high character\n    noted: -\n    partly, still wanted: login \(PLAYER_ENTERING_WORLD\)\n    wanted: pet, vendor, repair, trainer")
        self.assertRegex(text, r"new character\n    noted: -\n    partly, still wanted: -\n    wanted: login, vendor, repair, quest")
        self.assertIn("forever: nothing noted yet", text)

    def test_a_failed_write_leaves_the_store_whole(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "s.json"
            journal.write_store(store_of(saved()), path)
            before = path.read_text(encoding="utf-8")
            with mock.patch.object(journal.os, "replace", side_effect=OSError("full")), self.assertRaises(OSError):
                journal.write_store({"format": 1, "clients": {}}, path)
            self.assertEqual(path.read_text(encoding="utf-8"), before)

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
        db["sessions"][0]["calls"]["GetMoney"] = [{"args": {"n": 0}, "returns": {"n": 2, "1": 7, "2": {"t": {"name": {"type": "string"}}}}}]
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
