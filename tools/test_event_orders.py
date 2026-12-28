#!/usr/bin/env python3
"""The recorded orders of tests/fake_orders.lua against their recordings.

An order from tools/clients/journal.json must occur in the episode it names: same frames, same sequence, same time after the first
frame. An order from ForeverAPI's timeline is compared with that file when CT_FOREVERAPI_TIMELINE names a copy (the file is not in
this repository: its licence covers only part of it, and only event names and times were taken).
"""
import gzip
import json
import os
import re
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ORDER = re.compile(r'\{ name = "([\w-]+)", from = "([\w-]+)",(?: (?:episode = (\d+)|rows = \{ "([^"]+)", (\d+), (\d+), (\d+) \}|lines = \{ (\d+), (\d+), (\d+) \}),)?'
                   r'(?: asked = "([^"]+)",)?\s+events = "([^"]+)" \}')
# The events that an order must account for. This list does not come from the orders: an event of the recording that an order leaves out is an error.
GOODS = {"PLAYER_MONEY", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "CHAT_MSG_LOOT", "ITEM_PUSH", "BAG_NEW_ITEMS_UPDATED"}
QUEST = {"QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_FINISHED", "QUEST_LOG_UPDATE", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_LEVEL_CHANGED", "UNIT_LEVEL"}
CAST = {"UNIT_SPELLCAST_" + x for x in ("SENT", "START", "SUCCEEDED", "STOP", "FAILED", "FAILED_QUIET", "INTERRUPTED", "DELAYED")} | {
    "CURRENT_SPELL_CAST_CHANGED", "UNIT_POWER_UPDATE", "ACTIONBAR_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_STATE", "SPELL_UPDATE_COOLDOWN"}
TOLD = {
    "buy": GOODS | {"MERCHANT_UPDATE"},
    "sell": GOODS | {"MERCHANT_UPDATE"},
    "buyback": GOODS | {"MERCHANT_UPDATE"},
    "repair": {"PLAYER_MONEY", "MERCHANT_UPDATE", "UPDATE_INVENTORY_DURABILITY", "UPDATE_INVENTORY_ALERTS"},
    "train": {"PLAYER_MONEY", "TRAINER_UPDATE", "SPELLS_CHANGED"},
    "mailtake": GOODS | {"MAIL_INBOX_UPDATE", "MAIL_SUCCESS", "MAIL_FAILED"},
    "mailsend": GOODS | {"MAIL_SEND_SUCCESS", "MAIL_SUCCESS", "MAIL_FAILED"},
    "questreward": GOODS | QUEST,
    "questaccept": {"QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "QUEST_FINISHED"},
    "loot": GOODS | {"LOOT_READY", "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_CLOSED"},
    "hit": {"UNIT_SPELLCAST_DELAYED", "UNIT_HEALTH"},
    "kill": {"UNIT_DIED", "CHAT_MSG_COMBAT_XP_GAIN", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_LEVEL_CHANGED", "UNIT_LEVEL",
             "CHAT_MSG_COMBAT_FACTION_CHANGE", "COMBAT_TEXT_UPDATE", "FACTION_STANDING_CHANGED", "UPDATE_FACTION"},
    "cast": CAST,
    "caststart": CAST,
    "castend": CAST,
    "interrupt": CAST,
    "death": {"PLAYER_DEAD"},
    "release": {"PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_FLAGS_CHANGED", "UNIT_HEALTH"},
    "corpse": {"PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_FLAGS_CHANGED", "UNIT_HEALTH"},
    "tradeaccept": {"TRADE_ACCEPT_UPDATE", "TRADE_CLOSED", "PLAYER_MONEY"},
    "tradeclose": {"TRADE_CLOSED", "TRADE_REQUEST_CANCEL", "PLAYER_MONEY"},
    "groupleave": {"GROUP_ROSTER_UPDATE", "CHAT_MSG_SYSTEM", "CANCEL_SUMMON"},
    "groupremove": {"GROUP_ROSTER_UPDATE", "CHAT_MSG_SYSTEM", "CANCEL_SUMMON"},
    "groupinvite": {"PARTY_INVITE_REQUEST", "CHAT_MSG_SYSTEM"},
    "summonarrive": {"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA"},
    "taxi": {"PLAYER_MONEY", "TAXIMAP_CLOSED", "PLAYER_CONTROL_LOST"},
}
# Rows of ForeverAPI's timeline, complete and as they are there: position, ms, event. So these two run without the file.
ROWS = {
    ("vendor open", 2, 96, 108): [(96, 1225, "PLAYER_MONEY")] + [(n, 1225, "PLAYER_EQUIPED_SPELLS_CHANGED") for n in range(97, 105)] + [
        (105, 1228, "BAG_UPDATE"), (106, 1230, "BAG_UPDATE"), (107, 1230, "MERCHANT_UPDATE"), (108, 1232, "BAG_UPDATE_DELAYED")],
    ("mailbox open", 3, 104, 111): [
        (104, 3039, "MAIL_INBOX_UPDATE"), (105, 3039, "MAIL_SUCCESS"), (106, 3039, "ITEM_PUSH"), (107, 3039, "CHAT_MSG_LOOT"),
        (108, 3039, "BAG_NEW_ITEMS_UPDATED"), (109, 3084, "BAG_UPDATE"), (110, 3085, "BAG_UPDATE"), (111, 3086, "BAG_UPDATE_DELAYED")],
    # Only the events of the flow.
    ("vendor open", 2, 82, 94): [
        (82, 1186, "PLAYER_MONEY"), (83, 1187, "MERCHANT_UPDATE"), (92, 1189, "BAG_UPDATE"),
        (94, 1191, "BAG_UPDATE_DELAYED")],
    ("vendor open", 2, 122, 134): [
        (122, 1337, "PLAYER_MONEY"), (131, 1340, "BAG_UPDATE"), (132, 1341, "BAG_UPDATE"),
        (133, 1342, "MERCHANT_UPDATE"), (134, 1344, "BAG_UPDATE_DELAYED")],
    ("vendor open", 3, 169, 186): [
        (169, 123, "UPDATE_INVENTORY_DURABILITY"), (170, 123, "UPDATE_INVENTORY_DURABILITY"), (171, 123, "UPDATE_INVENTORY_DURABILITY"),
        (172, 123, "UPDATE_INVENTORY_DURABILITY"), (173, 123, "UPDATE_INVENTORY_DURABILITY"), (174, 123, "UPDATE_INVENTORY_DURABILITY"),
        (175, 123, "UPDATE_INVENTORY_DURABILITY"), (176, 123, "PLAYER_MONEY"), (177, 123, "UPDATE_INVENTORY_DURABILITY"),
        (178, 123, "UPDATE_INVENTORY_DURABILITY"), (179, 124, "UPDATE_INVENTORY_DURABILITY"), (180, 124, "UPDATE_INVENTORY_DURABILITY"),
        (181, 124, "UPDATE_INVENTORY_DURABILITY"), (182, 124, "UPDATE_INVENTORY_DURABILITY"), (183, 124, "UPDATE_INVENTORY_DURABILITY"),
        (184, 124, "UPDATE_INVENTORY_DURABILITY"), (185, 124, "UPDATE_INVENTORY_DURABILITY"), (186, 124, "UPDATE_INVENTORY_DURABILITY")],
    ("mailbox open", 3, 117, 124): [
        (117, 3410, "MAIL_INBOX_UPDATE"), (118, 3410, "MAIL_SUCCESS"), (119, 3410, "ITEM_PUSH"),
        (120, 3410, "CHAT_MSG_LOOT"), (121, 3410, "BAG_NEW_ITEMS_UPDATED"), (122, 3412, "BAG_UPDATE"),
        (123, 3413, "BAG_UPDATE"), (124, 3414, "BAG_UPDATE_DELAYED")],
    ("quest turned in", 1, 120, 217): [
        (120, 0, "QUEST_TURNED_IN"), (123, 96, "ITEM_PUSH"), (124, 96, "CHAT_MSG_LOOT"),
        (125, 96, "BAG_NEW_ITEMS_UPDATED"), (126, 97, "ITEM_PUSH"), (127, 97, "CHAT_MSG_LOOT"),
        (128, 100, "BAG_UPDATE"), (129, 101, "BAG_UPDATE_DELAYED"), (133, 190, "QUEST_FINISHED"),
        (136, 190, "QUEST_FINISHED"), (206, 258, "BAG_UPDATE"), (207, 259, "BAG_UPDATE"),
        (209, 260, "PLAYER_MONEY"), (210, 260, "PLAYER_XP_UPDATE"), (212, 262, "BAG_UPDATE_DELAYED"),
        (214, 262, "QUEST_LOG_UPDATE"), (216, 264, "QUEST_REMOVED"), (217, 270, "QUEST_LOG_UPDATE")],
    ("quest turned in", 3, 33, 79): [
        (33, -134, "PLAYER_MONEY"), (34, -134, "PLAYER_XP_UPDATE"), (39, -130, "QUEST_LOG_UPDATE"),
        (43, -129, "QUEST_REMOVED"), (44, -124, "QUEST_LOG_UPDATE"), (48, -71, "BAG_UPDATE"),
        (50, -69, "BAG_UPDATE"), (51, -69, "BAG_UPDATE_DELAYED"), (58, 0, "QUEST_TURNED_IN"),
        (59, 10, "QUEST_FINISHED"), (62, 10, "QUEST_FINISHED"), (65, 50, "ITEM_PUSH"),
        (66, 50, "CHAT_MSG_LOOT"), (67, 50, "BAG_NEW_ITEMS_UPDATED"), (68, 50, "ITEM_PUSH"),
        (69, 51, "CHAT_MSG_LOOT"), (70, 51, "BAG_NEW_ITEMS_UPDATED"), (71, 51, "ITEM_PUSH"),
        (72, 51, "CHAT_MSG_LOOT"), (73, 51, "BAG_NEW_ITEMS_UPDATED"), (74, 51, "ITEM_PUSH"),
        (75, 51, "CHAT_MSG_LOOT"), (76, 51, "BAG_NEW_ITEMS_UPDATED"), (77, 53, "BAG_UPDATE"),
        (78, 54, "BAG_UPDATE"), (79, 55, "BAG_UPDATE_DELAYED")],
    ("quest turned in", 2, 165, 206): [
        (165, -32, "PLAYER_MONEY"), (166, -32, "PLAYER_XP_UPDATE"), (167, -30, "BAG_UPDATE"),
        (168, -29, "BAG_UPDATE"), (170, -28, "BAG_UPDATE"), (171, -27, "BAG_UPDATE"),
        (173, -26, "BAG_UPDATE_DELAYED"), (174, -25, "QUEST_LOG_UPDATE"), (178, -24, "QUEST_REMOVED"),
        (179, -19, "QUEST_LOG_UPDATE"), (182, -4, "BAG_UPDATE"), (184, -4, "ITEM_PUSH"),
        (185, -3, "CHAT_MSG_LOOT"), (186, -3, "BAG_NEW_ITEMS_UPDATED"), (187, -3, "ITEM_PUSH"),
        (188, -2, "CHAT_MSG_LOOT"), (189, -2, "BAG_NEW_ITEMS_UPDATED"), (190, -2, "ITEM_PUSH"),
        (191, -2, "CHAT_MSG_LOOT"), (192, -2, "BAG_NEW_ITEMS_UPDATED"), (193, -2, "ITEM_PUSH"),
        (194, -2, "CHAT_MSG_LOOT"), (195, -2, "BAG_NEW_ITEMS_UPDATED"), (200, 0, "QUEST_TURNED_IN"),
        (201, 1, "QUEST_FINISHED"), (204, 1, "QUEST_FINISHED"), (206, 2, "BAG_UPDATE_DELAYED")],
    ("loot window", 1, 10, 17): [
        (10, 139, "LOOT_SLOT_CLEARED"), (11, 139, "LOOT_CLOSED"), (12, 139, "LOOT_CLOSED"),
        (13, 179, "ITEM_PUSH"), (14, 180, "CHAT_MSG_LOOT"), (15, 180, "BAG_NEW_ITEMS_UPDATED"),
        (16, 182, "BAG_UPDATE"), (17, 183, "BAG_UPDATE_DELAYED")],
    ("boss end", 1, 150, 232): [
        (150, 12, "CHAT_MSG_COMBAT_XP_GAIN"), (152, 25, "UNIT_DIED"), (187, 36, "CHAT_MSG_COMBAT_FACTION_CHANGE"),
        (188, 36, "COMBAT_TEXT_UPDATE"), (189, 36, "FACTION_STANDING_CHANGED"), (190, 36, "UPDATE_FACTION"),
        (231, 153, "PLAYER_XP_UPDATE"), (232, 153, "PLAYER_XP_UPDATE")],
    ("boss end", 3, 171, 208): [
        (171, 3, "CHAT_MSG_COMBAT_XP_GAIN"), (192, 22, "CHAT_MSG_COMBAT_FACTION_CHANGE"), (193, 22, "COMBAT_TEXT_UPDATE"),
        (194, 22, "FACTION_STANDING_CHANGED"), (195, 22, "UPDATE_FACTION"), (197, 22, "UNIT_DIED"),
        (208, 25, "PLAYER_XP_UPDATE")],
    ("level up", 2, 38, 132): [
        (38, -7, "CHAT_MSG_COMBAT_XP_GAIN"), (54, 0, "PLAYER_LEVEL_UP"), (116, 100, "PLAYER_LEVEL_CHANGED"),
        (117, 100, "UNIT_LEVEL"), (131, 101, "PLAYER_XP_UPDATE"), (132, 101, "PLAYER_XP_UPDATE")],
}
# Lines of published logs, most of them LibClassicSwingTimerAPI's: (source, session): (line, ms since the session began, event). A death goes on until the release.
LINES = {
    ("era-70003", 2): [(870, 743080, "PLAYER_DEAD"), (874, 743080, "PLAYER_REGEN_ENABLED"), (878, 745996, "PLAYER_ALIVE")],
    ("era-70003", 8): [(1315, 198203, "PLAYER_DEAD"), (1319, 198203, "PLAYER_REGEN_ENABLED"), (1320, 198787, "PLAYER_DEAD"), (1325, 202725, "PLAYER_ALIVE")],
    ("era-70003", 10): [(1504, 46323, "PLAYER_DEAD"), (1508, 46323, "PLAYER_REGEN_ENABLED"), (1509, 47102, "PLAYER_DEAD"), (1514, 50140, "PLAYER_ALIVE")],
    ("forever-70235", 11): [(1919, 469430, "UNIT_SPELLCAST_INTERRUPTED"), (1920, 469430, "UNIT_SPELLCAST_STOP"),
                            (1921, 469430, "UNIT_SPELLCAST_INTERRUPTED"), (1922, 469430, "UNIT_SPELLCAST_INTERRUPTED")],
    ("forever-70235", 13): [(3473, 192317, "UNIT_SPELLCAST_INTERRUPTED"), (3474, 192317, "UNIT_SPELLCAST_STOP"), (3475, 192517, "UNIT_SPELLCAST_INTERRUPTED"),
                            (3476, 192517, "UNIT_SPELLCAST_INTERRUPTED"), (3477, 192517, "UNIT_SPELLCAST_INTERRUPTED")],
    # Both sides of one finished trade, then both sides of one cancelled trade. The source has the four as comments. The line is that of the comment.
    ("forever-wuber", 1): [(31, 15359, "TRADE_CLOSED"), (31, 15359, "TRADE_CLOSED"), (33, 15578, "PLAYER_MONEY")],
    ("forever-wuber", 2): [(30, 4141, "TRADE_CLOSED"), (30, 4141, "TRADE_CLOSED"), (32, 4394, "PLAYER_MONEY")],
    ("forever-wuber", 3): [(90, 0, "PLAYER_MONEY"), (90, 0, "TRADE_REQUEST_CANCEL"), (90, 0, "TRADE_CLOSED"), (90, 0, "TRADE_CLOSED")],
    ("forever-wuber", 4): [(91, 0, "TRADE_CLOSED"), (91, 0, "TRADE_CLOSED"), (92, 107, "PLAYER_MONEY"), (92, 107, "TRADE_REQUEST_CANCEL")],
    # Two removals from a group and one invitation, also from comments.
    ("forever-wuber-group", 1): [(45, 47107179, "GROUP_ROSTER_UPDATE"), (46, 47107329, "CHAT_MSG_SYSTEM"), (46, 47107329, "CANCEL_SUMMON")],
    ("forever-wuber-group", 2): [(47, 474545, "CHAT_MSG_SYSTEM"), (47, 474545, "CANCEL_SUMMON"), (48, 474595, "GROUP_ROSTER_UPDATE")],
    ("forever-wuber-invite", 1): [(20, 0, "PARTY_INVITE_REQUEST"), (24, 0, "CHAT_MSG_SYSTEM")],
    # Two arrivals after a summon, a far one and one within a zone. Times after the call of ConfirmSummon, from the comments.
    ("forever-wuber-summon", 1): [(11, 2880, "PLAYER_ENTERING_WORLD"), (11, 3500, "ZONE_CHANGED_NEW_AREA")],
    ("forever-wuber-summon", 2): [(7, 620, "ZONE_CHANGED_NEW_AREA")],
    ("forever-70170", 2): [(79, 21478, "PLAYER_DEAD"), (83, 21478, "PLAYER_REGEN_ENABLED"), (84, 24606, "PLAYER_ALIVE")],
}
CLIENT = {"forever-71619": ("forever", "1.60.1.71619"), "era-71313": ("era", "1.15.9.71313")}


def orders():
    with open(os.path.join(ROOT, "tests", "fake_orders.lua"), encoding="utf-8") as f:
        text = f.read()
    keys = ("name", "from", "episode", "scenario", "window", "first", "last", "session", "line", "until", "asked", "events")
    out = []
    for m in ORDER.finditer(text):
        flow = re.findall(r"\n        (\w+) = \{\n", text[:m.start()])[-1]
        out.append(dict(zip(keys, m.groups("")), flow=flow))
    return out, text


def differences(order, rows):
    """What the order says and what the rows (ms, event) hold of the events that its flow must account for."""
    want = [(ms, event) for ms, event in ((ms - rows[0][0], event) for ms, event in rows) if event in TOLD[order["flow"]]]
    have = [(ms, event) for ms, names in frames(order["events"]) for event in names]
    return [] if want == have else [("recorded", want), ("order", have)]


def row_key(order):
    return order["scenario"], int(order["window"]), int(order["first"]), int(order["last"])


def frames(text):
    """[(ms, [event, ...])] with each repeat written out."""
    out = []
    for part in text.split("|"):
        at, *words = part.split()
        names = []
        for word in words:
            event, times = re.fullmatch(r"\+?([A-Z_]+)\??(?:\*(\d+))?", word).groups()
            names += [event] * int(times or 1)
        out.append((int(at), names))
    return out


def follows(names, heard):
    """The names occur in heard in this sequence."""
    rest = iter(heard)
    return all(any(name == x for x in rest) for name in names)


def matches(order, episode, slack=1):
    """Each place of the episode that holds the order: its first and its last frame. slack is for the rounding of the times."""
    grouped = {}
    for x in episode["follow"]:
        grouped.setdefault(x["frame"], (x["after"] * 1000, []))[1].append(x["event"])
    grouped = sorted((at, number, names) for number, (at, names) in grouped.items())
    want, places = frames(order["events"]), []
    for zero, first, names in grouped:
        last = first if follows(want[0][1], names) else None
        for ms, events in want[1:]:
            last = None if last is None else next((n for at, n, heard in grouped if n > last and abs(at - zero - ms) <= slack and follows(events, heard)), None)
        if last is not None:
            places.append((first, last))
    return places


# When the frames of a reply start, in ms after the first one. Read from the recordings by hand, so an order cannot shorten its own check.
STARTS = {
    ("forever", "train", "money-late"): (0, 129),
    ("forever", "buy", "money-late"): (0, 103),
    ("forever", "mailtake", "bags-late"): (0, 157),
    ("forever", "mailsend", "money-late"): (0, 189),
    ("forever", "questreward", "experience-late"): (0, 42, 143, 151, 204),
    ("forever", "questreward", "experience-first"): (0, 19, 114, 198),
    ("forever", "questreward", "finished-first"): (0, 59, 93, 226),
    ("forever", "loot", "slot-first"): (0, 119),
    ("forever", "loot", "window-closes"): (0, 58),
    ("forever", "loot", "money"): (0, 218),
    ("era", "questreward", "removed-last"): (0, 185),
    ("era", "questreward", "removed-before-goods"): (0, 233),
    ("era", "questreward", "finished-between"): (0, 191, 366, 382),
    ("era", "kill", "experience-101ms"): (0, 101),
    ("era", "kill", "level-89ms"): (0, 89),
    ("era", "buy", "goods-late"): (0, 397),
    ("era", "buy", "goods-234ms"): (0, 234),
    ("era", "train", "money-66ms"): (0, 66),
    ("era", "loot", "window-closes"): (0, 40),
}  # every other order is one frame
# The events that the simulator adds because the recording has them and the model does not send them (+X), by flow. Written down here, so a lost + is an error.
ADDED = {
    "cast": {"ACTIONBAR_UPDATE_STATE": 2},
    "caststart": {"ACTIONBAR_UPDATE_STATE": 1},
    "castend": {"ACTIONBAR_UPDATE_STATE": 2},
    "buy": {"BAG_NEW_ITEMS_UPDATED": 3},
    "train": {"SPELLS_CHANGED": 3},
    "mailtake": {"BAG_NEW_ITEMS_UPDATED": 3},
    "mailsend": {"MAIL_SUCCESS": 2},
    "questreward": {"BAG_NEW_ITEMS_UPDATED": 10},
    "loot": {"BAG_NEW_ITEMS_UPDATED": 2},
    "groupleave": {"CANCEL_SUMMON": 2},
    "groupremove": {"CANCEL_SUMMON": 2},
}# Episodes that hold more events than one request explains: how many more of each, and why.
MORE = {
    ("train", "money-late"): {"TRAINER_UPDATE": 5},  # a profession teaches several spells, and each one sends the event
    ("mailsend", "together"): {"BAG_UPDATE": 4},  # the letter had eight attachments
    ("loot", "money"): {"CHAT_MSG_LOOT": 2, "LOOT_CLOSED": 2, "LOOT_OPENED": 1, "LOOT_SLOT_CLEARED": 3},  # other slots are taken before the money arrives
}


def left_out(order, episode):
    """How many more events of the flow the recording has, in and between the frames of the order, than the order names. At the best place."""
    named = [event for _, names in frames(order["events"]) for event in names]
    found = []
    for first, last in matches(order, episode):
        heard = [x["event"] for x in episode["follow"] if first <= x["frame"] <= last and x["event"] in TOLD[order["flow"]]
                 and not (order["asked"] and x.get("same"))]
        found.append({event: heard.count(event) - named.count(event) for event in sorted(set(heard)) if heard.count(event) > named.count(event)})
    return min(found, key=lambda more: sum(more.values()))


def of_player(episode):
    """The episode without the events of other units: the client tells a unit event for each unit ID that names the same unit."""
    def other(x):
        unit = (x.get("v") or [None])[0]
        return x["event"].startswith("UNIT_") and isinstance(unit, str) and unit != "player"
    return dict(episode, follow=[x for x in episode["follow"] if not other(x)])


class Orders(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.orders, cls.text = orders()
        with open(os.path.join(ROOT, "tools", "clients", "journal.json"), encoding="utf-8") as f:
            journal = json.load(f)["clients"]
        cls.journal = {c: {b: dict(d, episodes=[of_player(e) for e in d["episodes"]]) for b, d in builds.items()} for c, builds in journal.items()}

    def test_every_order_is_read(self):
        self.assertEqual(len(self.orders), self.text.count("events = \""))

    def test_the_recordings_have_the_orders(self):
        seen = 0
        for o in self.orders:
            if o["from"] in CLIENT:
                client, build = CLIENT[o["from"]]
                episode = self.journal[client][build]["episodes"][int(o["episode"])]
                self.assertEqual(tuple(ms for ms, _ in frames(o["events"])), STARTS.get((client, o["flow"], o["name"]), (0,)), (o["flow"], o["name"]))
                self.assertTrue(matches(o, episode), (o, [(round(x["after"] * 1000), x["frame"], x["event"]) for x in episode["follow"][:60]]))
                self.assertEqual(left_out(o, episode), MORE.get((o["flow"], o["name"]), {}), (o["flow"], o["name"]))
                if o["asked"]:
                    same = [x["event"] for x in episode["follow"] if x.get("same")]
                    self.assertTrue(follows(frames("0 " + o["asked"])[0][1], same), o)
                seen += 1
        self.assertGreater(seen, 20)

    def test_an_order_without_an_event_of_the_episode_fails(self):
        o = next(o for o in self.orders if o["name"] == "money-between" and o["flow"] == "train")
        episode = self.journal["forever"]["1.60.1.71619"]["episodes"][int(o["episode"])]
        without = dict(o, events=o["events"].replace(" PLAYER_MONEY", ""))
        self.assertEqual(left_out(without, episode), {"PLAYER_MONEY": 1})

    def test_each_event_of_each_order_is_checked(self):
        for o in self.orders:
            if o["from"] not in CLIENT:
                continue
            client, build = CLIENT[o["from"]]
            episode = self.journal[client][build]["episodes"][int(o["episode"])]
            words = o["events"].split()
            for i, word in enumerate(words):
                if word == "|" or word.isdigit():
                    continue
                less = dict(o, events=" ".join(words[:i] + words[i + 1:]))
                if any(not names for _, names in frames(less["events"])):
                    continue  # an empty frame: test_the_recordings_have_the_orders compares the frames with STARTS
                found = matches(less, episode)
                self.assertFalse(found and left_out(less, episode) == MORE.get((o["flow"], o["name"]), {}), (o["flow"], o["name"], i, word))

    def test_an_order_without_its_last_frame_or_with_another_time_fails(self):
        o = next(o for o in self.orders if o["name"] == "money-late" and o["flow"] == "buy")
        episode = self.journal["forever"]["1.60.1.71619"]["episodes"][int(o["episode"])]
        self.assertIn(" | 103 PLAYER_MONEY", o["events"])
        self.assertNotEqual((0,), STARTS["forever", "buy", "money-late"])  # what is left without the last frame
        for bad in ("150", "106", "100"):
            self.assertEqual(matches(dict(o, events=o["events"].replace("103", bad)), episode), [], bad)

    def test_the_added_events_are_marked(self):
        added = {}
        for o in self.orders:
            for event in re.findall(r"\+([A-Z_]+)", o["events"]):
                flow = added.setdefault(o["flow"], {})
                flow[event] = flow.get(event, 0) + 1
        self.assertEqual(added, ADDED)

    def test_a_wrong_order_does_not_match(self):
        o = next(o for o in self.orders if o["name"] == "removed-last")
        episode = self.journal["era"]["1.15.9.71313"]["episodes"][int(o["episode"])]
        for good, bad in (("QUEST_TURNED_IN QUEST_FINISHED", "QUEST_FINISHED QUEST_TURNED_IN"), ("185", "120"), ("QUEST_FINISHED ", "QUEST_FINISHED*2 ")):
            self.assertIn(good, o["events"])
            self.assertFalse(matches(dict(o, events=o["events"].replace(good, bad, 1)), episode), bad)

    def test_the_second_bag_update_belongs_to_bag_0(self):
        for client, second in (("era", -2), ("forever", -1)):
            for build in self.journal[client].values():
                for episode in build["episodes"]:
                    bags = [x["v"][0] for x in episode["follow"] if x["event"] == "BAG_UPDATE" and x.get("v")]
                    for i, bag in enumerate(bags):
                        after = bags[i + 1] if i + 1 < len(bags) else None
                        if bag == 0 and after is not None:
                            self.assertEqual(after, second)
                        elif bag > 0:
                            self.assertNotEqual(after, second)

    def test_the_kept_rows_have_the_orders(self):
        kept = [o for o in self.orders if o["scenario"] and row_key(o) in ROWS]
        self.assertEqual(sorted(o["name"] for o in kept), sorted(o["name"] for o in self.orders if o["from"] == "forever-70862"))
        for o in kept:
            self.assertEqual(differences(o, [row[1:] for row in ROWS[row_key(o)]]), [], o["name"])

    def test_the_kept_lines_have_the_orders(self):
        kept = [o for o in self.orders if o["session"]]
        self.assertEqual({(o["from"], int(o["session"])) for o in kept}, set(LINES))
        for o in kept:
            lines = LINES[o["from"], int(o["session"])]
            self.assertEqual((lines[0][0], lines[-1][0]), (int(o["line"]), int(o["until"])), o["name"])
            self.assertEqual(differences(o, [row[1:] for row in lines]), [], o["name"])
        twice = next(o for o in kept if o["name"] == "dead-twice-584ms")
        rows = [row[1:] for row in LINES["era-70003", 8]]
        for bad in ("0 PLAYER_DEAD", "0 PLAYER_DEAD | 779 PLAYER_DEAD", "0 PLAYER_DEAD*2"):
            self.assertNotEqual(differences(dict(twice, events=bad), rows), [], bad)

    def test_an_order_without_a_recorded_event_fails(self):
        o = next(o for o in self.orders if o["name"] == "update-between")
        rows = [row[1:] for row in ROWS["vendor open", 2, 96, 108]]
        for good, bad in ((" MERCHANT_UPDATE", ""), (" | 3 BAG_UPDATE", ""), ("5 BAG_UPDATE MERCHANT_UPDATE", "5 MERCHANT_UPDATE BAG_UPDATE"), ("| 7", "| 6")):
            self.assertIn(good, o["events"])
            self.assertNotEqual(differences(dict(o, events=o["events"].replace(good, bad)), rows), [], (good, bad))

    @unittest.skipUnless(os.environ.get("CT_FOREVERAPI_TIMELINE"), "CT_FOREVERAPI_TIMELINE names no file")
    def test_the_timeline_has_the_orders(self):
        with gzip.open(os.environ["CT_FOREVERAPI_TIMELINE"], "rt", encoding="utf-8") as f:
            traces = json.load(f)["traces"]
        for o in self.orders:
            if o["from"] != "forever-70862":
                continue
            scenario, window, first, last = row_key(o)
            events = traces[scenario][window - 1]["events"][first - 1:last]
            self.assertEqual(differences(o, [(row[0], row[1]) for row in events]), [], o["name"])
            if row_key(o) in ROWS:
                kept = ROWS[row_key(o)]
                told = TOLD[o["flow"]] | {row[2] for row in kept}
                self.assertEqual([(first + i, row[0], row[1]) for i, row in enumerate(events) if row[1] in told], kept)


if __name__ == "__main__":
    unittest.main()
