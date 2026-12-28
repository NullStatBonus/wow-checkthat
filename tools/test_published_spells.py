#!/usr/bin/env python3
"""tools/published_spells.py: cast times and ranges from the published tables."""
import json
import unittest
from pathlib import Path

import published_spells as published


class PublishedSpells(unittest.TestCase):
    def test_facts(self):
        def misc(spell, cast, reach, difficulty="0"):
            return {"SpellID": spell, "DifficultyID": difficulty, "CastingTimeIndex": cast, "RangeIndex": reach}
        ranges = [{"ID": i, "Flags": f, "RangeMin_0": a, "RangeMax_0": b} for i, f, a, b in (("1", "0", "0", "0"), ("2", "1", "0", "5"), ("3", "0", "8", "35.5"))]
        times = [{"ID": "1", "Base": "0"}, {"ID": "2", "Base": "1500"}, {"ID": "3", "Base": "-1000000"}]
        got = published.facts({"10", "11", "12", "13", "14"}, [misc("10", "2", "3"), misc("11", "1", "2"), misc("12", "2", "3"), misc("13", "3", "3"),
                              misc("14", "1", "1"), misc("14", "2", "3", "1"), misc("99", "2", "3")], ranges, times)
        self.assertEqual(got, {(1500, 8, 35.5): [10, 12], (0, 8, 35.5): [13]})
        self.assertEqual(published.steps([10, 12, 20]), "10 2 8")

    def test_the_committed_file(self):
        for client, own in json.loads(Path(published.OUT).read_text(encoding="utf-8"))["clients"].items():
            with self.subTest(client=client):
                self.assertEqual(own["build"], published.load("tools", "clients", client + ".json")["build"], "run tools/published_spells.py for the new census build")
                known, seen = published.load("tools", "recordings", client + "-spells.json")["spells"], set()
                for text in own["spells"].values():
                    last = 0
                    for step in map(int, text.split()):
                        last += step
                        self.assertNotIn(last, seen)
                        self.assertIn(str(last), known)
                        seen.add(last)
                self.assertGreater(len(seen), 5000)


if __name__ == "__main__":
    unittest.main()
