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
ORDER = re.compile(r'\{ name = "([\w-]+)", from = "([\w-]+)", (?:episode = (\d+)|rows = \{ "([^"]+)", (\d+), (\d+), (\d+) \}),'
                   r'(?: asked = "([^"]+)",)?\s+events = "([^"]+)" \}')
# The events that an order must account for. This list does not come from the orders: an event of the recording that an order leaves out is an error.
GOODS = {"PLAYER_MONEY", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "CHAT_MSG_LOOT", "ITEM_PUSH", "BAG_NEW_ITEMS_UPDATED"}
QUEST = {"QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_FINISHED", "QUEST_LOG_UPDATE", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_LEVEL_CHANGED", "UNIT_LEVEL"}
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
    "taxi": {"PLAYER_MONEY", "TAXIMAP_CLOSED", "PLAYER_CONTROL_LOST"},
}
# Rows of ForeverAPI's timeline, complete and as they are there: position, ms, event. So these two run without the file.
ROWS = {
    ("vendor open", 2, 96, 108): [(96, 1225, "PLAYER_MONEY")] + [(n, 1225, "PLAYER_EQUIPED_SPELLS_CHANGED") for n in range(97, 105)] + [
        (105, 1228, "BAG_UPDATE"), (106, 1230, "BAG_UPDATE"), (107, 1230, "MERCHANT_UPDATE"), (108, 1232, "BAG_UPDATE_DELAYED")],
    ("mailbox open", 3, 104, 111): [
        (104, 3039, "MAIL_INBOX_UPDATE"), (105, 3039, "MAIL_SUCCESS"), (106, 3039, "ITEM_PUSH"), (107, 3039, "CHAT_MSG_LOOT"),
        (108, 3039, "BAG_NEW_ITEMS_UPDATED"), (109, 3084, "BAG_UPDATE"), (110, 3085, "BAG_UPDATE"), (111, 3086, "BAG_UPDATE_DELAYED")],
}
CLIENT = {"forever-71619": ("forever", "1.60.1.71619"), "era-71313": ("era", "1.15.9.71313")}


def orders():
    with open(os.path.join(ROOT, "tests", "fake_orders.lua"), encoding="utf-8") as f:
        text = f.read()
    keys = ("name", "from", "episode", "scenario", "window", "first", "last", "asked", "events")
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


def matches(order, episode, slack=6):
    """Each place of the episode that holds the order: its first and its last frame."""
    grouped = []
    for x in episode["follow"]:
        if grouped and grouped[-1][0] == x["frame"]:
            grouped[-1][2].append(x["event"])
        else:
            grouped.append([x["frame"], x["after"] * 1000, [x["event"]]])
    want, places = frames(order["events"]), []
    for start, group in enumerate(grouped):
        if not follows(want[0][1], group[2]):
            continue
        zero = next(x["after"] * 1000 for x in episode["follow"] if x["frame"] == group[0] and x["event"] == want[0][1][0])
        at, good = start, True
        for ms, names in want[1:]:
            at += 1
            while at < len(grouped) and grouped[at][1] - zero < ms - slack - 60:
                at += 1
            while at < len(grouped) and grouped[at][1] - zero <= ms + slack and not follows(names, grouped[at][2]):
                at += 1
            if at >= len(grouped) or grouped[at][1] - zero > ms + slack or not follows(names, grouped[at][2]):
                good = False
                break
        if good:
            places.append((group[0], grouped[at][0]))
    return places


# Episodes that hold more events than one request explains. Each has its reason, and only these events may be missing.
MORE = {
    ("train", "money-late"): {"TRAINER_UPDATE"},  # a profession teaches several spells, and each one sends the event
    ("mailsend", "together"): {"BAG_UPDATE"},  # the letter had eight attachments
    ("loot", "money"): {"LOOT_SLOT_CLEARED", "LOOT_OPENED", "LOOT_CLOSED", "CHAT_MSG_LOOT"},  # other slots are taken before the money arrives
}


def left_out(order, episode):
    """Events of the flow that the recording has in or between the frames of the order, and the order does not name. At the best place."""
    named = [event for _, names in frames(order["events"]) for event in names]
    found = []
    for first, last in matches(order, episode):
        heard = [x["event"] for x in episode["follow"] if first <= x["frame"] <= last and x["event"] in TOLD[order["flow"]] and not x.get("same")]
        found.append({event for event in heard if heard.count(event) > named.count(event)})
    return min(found, key=len)


class Orders(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.orders, cls.text = orders()
        with open(os.path.join(ROOT, "tools", "clients", "journal.json"), encoding="utf-8") as f:
            cls.journal = json.load(f)["clients"]

    def test_every_order_is_read(self):
        self.assertEqual(len(self.orders), self.text.count("events = \""))

    def test_the_recordings_have_the_orders(self):
        seen = 0
        for o in self.orders:
            if o["from"] in CLIENT:
                client, build = CLIENT[o["from"]]
                episode = self.journal[client][build]["episodes"][int(o["episode"])]
                self.assertTrue(matches(o, episode), (o, [(round(x["after"] * 1000), x["frame"], x["event"]) for x in episode["follow"][:60]]))
                self.assertEqual(left_out(o, episode) - MORE.get((o["flow"], o["name"]), set()), set(), (o["flow"], o["name"]))
                if o["asked"]:
                    same = [x["event"] for x in episode["follow"] if x.get("same")]
                    self.assertTrue(follows(frames("0 " + o["asked"])[0][1], same), o)
                seen += 1
        self.assertGreater(seen, 20)

    def test_an_order_without_an_event_of_the_episode_fails(self):
        o = next(o for o in self.orders if o["name"] == "money-between" and o["flow"] == "train")
        episode = self.journal["forever"]["1.60.1.71619"]["episodes"][int(o["episode"])]
        without = dict(o, events=o["events"].replace(" PLAYER_MONEY", ""))
        self.assertEqual(left_out(without, episode), {"PLAYER_MONEY"})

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
        self.assertEqual(sorted(o["name"] for o in kept), ["bags-45ms", "update-between"])
        for o in kept:
            self.assertEqual(differences(o, [row[1:] for row in ROWS[row_key(o)]]), [], o["name"])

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
                self.assertEqual([(first + i, row[0], row[1]) for i, row in enumerate(events)], ROWS[row_key(o)])


if __name__ == "__main__":
    unittest.main()
