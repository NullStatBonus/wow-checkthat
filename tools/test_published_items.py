import csv
import hashlib
import json
import tempfile
import unittest
from pathlib import Path

import ct
import published_items as published


def row(name, text="", level="1", price="5"):
    return {"Display_lang": name, "Description_lang": text, "ItemLevel": level, "SellPrice": price}


class PublishedItems(unittest.TestCase):
    ITEMS = {i: {"name": n, "level": 1} for i, n in (("2", "Two"), ("3", "Three"), ("5", "Five"), ("9", "Nine"), ("12", "Twelve"))}

    def client(self, new, old=None, readings=None, calls=()):
        tables = {"1.0.0.2": (new, "new"), "1.0.0.1": (old or {}, "old")}
        return published.client_rows("1.0.0.2", self.ITEMS, readings or {}, tables.__getitem__, calls)

    def test_descriptions_and_ranges(self):
        got = self.client({"2": row("Two"), "3": row("Three"), "5": row("Five", "A text."), "9": row("Nine", "Costs $1s1."), "7": row("Not recorded", "x")})
        self.assertEqual(got["text"], {"5": "A text."})   # 9: the client formats it. 7: no record
        self.assertEqual(got["none"], "2-3")               # 12 is in no table
        self.assertNotIn("reading", got)

    def test_an_older_reading_holds_only_for_an_unchanged_row(self):
        new = {"2": row("Two"), "3": row("Three", price="6"), "5": row("Five"), "9": row("Nine")}
        old = {"2": row("Two"), "3": row("Three"), "5": row("Five")}
        got = self.client(new, old, {"1.0.0.1": {i: "{}" for i in ("2", "3", "9", "12")}})
        self.assertEqual((got["reading"]["build"], got["reading"]["holds"]), ("1.0.0.1", "2"))   # 3 changed, 5 not read, 9 new, 12 in no table
        self.assertNotIn("reading", self.client(new, old, {"1.0.0.1": {"2": "{}"}, "1.0.0.2": {"2": "{}"}}))

    def test_a_table_that_does_not_fit_is_refused(self):
        with self.assertRaisesRegex(ValueError, "does not fit the recorded items: 2"):
            self.client({"2": row("Another")})
        with self.assertRaisesRegex(ValueError, "description of item 2 differs"):
            self.client({"2": row("Two")}, calls=[("2", "Read in the game")])

    def test_the_committed_file_fits_the_bundled_data(self):
        data = json.loads(Path(published.OUT).read_text(encoding="utf-8"))["clients"]
        for client in ct.CLIENT_ALIAS:
            with self.subTest(client=client):
                own = data[client]
                self.assertEqual(own["build"], published.load("tools", "clients", client + ".json")["build"], "run tools/published_items.py for the new census build")
                self.assertEqual(own["source"], published.SOURCE + own["build"])
                items = published.load("tools", "recordings", client + "-items.json")["items"]
                self.assertEqual(own["items"], hashlib.sha256(",".join(sorted(items, key=int)).encode()).hexdigest(), "the recorded items changed: run tools/published_items.py")
                self.assertLessEqual(own["text"].keys(), items.keys())
                self.assertFalse([t for t in own["text"].values() if not t or published.FORMATTED.search(t)])

    def test_reads_the_tables_from_a_folder(self):
        with tempfile.TemporaryDirectory() as d:
            with open(Path(d) / "ItemSparse-1.0.0.2.csv", "w", encoding="utf-8", newline="") as f:
                w = csv.DictWriter(f, ["ID", "Display_lang"])
                w.writeheader()
                w.writerow({"ID": "2", "Display_lang": 'Two, "quoted"'})
            rows, digest = published.table(d, "1.0.0.2")
        self.assertEqual((rows["2"]["Display_lang"], len(digest)), ('Two, "quoted"', 64))


if __name__ == "__main__":
    unittest.main()
