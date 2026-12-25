"""Offline tests of the level 9 gap list: the comparison sees a difference and rejects a missing reading or an old page."""
import contextlib
import io
import json
import os
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

import level_gaps as gaps

STOCK = ("modeled", gaps.STOCK)
OURS = ("ok", "fake_blizzard.lua", "1")
THEIRS = ("ok", gaps.SOURCE, "1")


def result(**changes):
    base = dict(build="1.2.3.4", pin="a" * 40, used=["Same", *gaps.DIFFERENCES], uncounted=5, known=[],
                changed=dict.fromkeys(gaps.DIFFERENCES, "0a1b2c3d"), gained=gaps.Counter(api=2, cApi=1, tableMethods=3), owners=gaps.Counter({"MixinA": 3}), hosts=["MailFrame"])
    return {"era": {**base, **changes}}


class LevelGaps(unittest.TestCase):
    def test_queue_holds_used_answers_that_blizzard_replaces(self):
        ours, measured = ("modeled", "fake_blizzard.lua"), ("measured", "measured-values")
        keys = [("api", "Copy"), ("api", "Rare"), ("api", "Engine"), ("api", "Stock"), ("api", "Read"), ("tableMethods", "Util.Copy"),
                ("tableMethods", "Util.Unknown")]
        before = dict(zip(keys, (ours, ours, ours, STOCK, measured, ours, ours)))
        after = dict(zip(keys, (STOCK, STOCK, ours, STOCK, STOCK, STOCK, STOCK)))
        usage = {"api": {"Copy": [3], "Rare": [1], "Engine": [9], "Stock": [9], "Read": [5]}, "tableCalls": {"Util.Copy": [4]}}
        self.assertEqual(gaps.queue(usage, before, after), ({"Copy": 3, "Read": 5, "Util.Copy": 4}, 1))
        with self.assertRaisesRegex(ValueError, "no copied function found"):
            gaps.queue(usage, before, before)

    def test_differences_need_a_good_reading_from_the_right_provider(self):
        def compare(before, after, copies=("A",), others=()):
            return gaps.differences("era", copies, others, before, after)
        self.assertEqual(compare({"A": OURS}, {"A": THEIRS}), {})
        two, three = (compare({"A": OURS}, {"A": ("ok", gaps.SOURCE, v)}) for v in "23")
        self.assertEqual((list(two), list(three)), (["A"], ["A"]))
        self.assertNotEqual(two, three, "another reading gives another mark")
        # A name that keeps our provider can still change, and a copy that does nothing is a difference, not an error.
        self.assertEqual(list(compare({"W": OURS}, {"W": ("ok", OURS[1], "2")}, (), ("W",))), ["W"])
        self.assertEqual(list(compare({"A": ("weak", OURS[1], "")}, {"A": THEIRS})), ["A"])
        for before, after, text in (
                ({}, {"A": THEIRS}, "A without Blizzard's code: missing"),
                ({"A": OURS}, {}, "A with Blizzard's code: missing"),
                ({"A": ("error", OURS[1], "boom")}, {"A": THEIRS}, "error: boom"),
                ({"A": ("absent", "-", "")}, {"A": THEIRS}, "absent"),
                ({"A": OURS}, {"A": ("weak", gaps.SOURCE, "1")}, "A with Blizzard's code: weak"),
                ({"A": ("weak", OURS[1], "1")}, {"A": THEIRS}, "an empty function gives it too"),
                ({"A": ("ok", "-", "1")}, {"A": THEIRS}, "answered by -"),
                ({"A": OURS}, {"A": OURS}, "answered by fake_blizzard.lua"),
                ({"A": THEIRS}, {"A": THEIRS}, "answered by blizzard-ui")):
            with self.subTest(text), self.assertRaisesRegex(ValueError, text):
                compare(before, after)

    def test_every_difference_has_one_explanation(self):
        with self.assertRaisesRegex(ValueError, "Explain in DIFFERENCES: New"):
            gaps.render(result(changed={**result()["era"]["changed"], "New": "1"}))
        with self.assertRaisesRegex(ValueError, "Remove from it: SecondsToTime"):
            gaps.render(result(changed={k: v for k, v in result()["era"]["changed"].items() if k != "SecondsToTime"}))
        page = gaps.render(result())
        other = gaps.render(result(changed={**result()["era"]["changed"], "SecondsToTime": "ffffffff"}))
        self.assertNotEqual(page, other, "a changed reading makes the page out of date")

    def test_an_old_page_fails_and_write_refreshes_it(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(gaps, "PAGE", Path(tmp) / "page.md"), \
                patch.object(gaps, "NEEDS", Path(tmp) / "needs.json"), patch.object(gaps, "collect", return_value=result()), contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaisesRegex(ValueError, "out of date"):
                gaps.verify({})
            gaps.verify({}, write=True)
            gaps.verify({})
            self.assertIn("SecondsToTime", json.loads(gaps.NEEDS.read_text())["era"])
            for path in (gaps.PAGE, gaps.NEEDS):
                good = path.read_text()
                path.write_text(good + "old")
                with self.assertRaisesRegex(ValueError, "out of date"):
                    gaps.verify({})
                path.write_text(good)

    def test_the_level_9_reports_know_both_clients(self):
        needs = json.loads(gaps.NEEDS.read_text())
        self.assertEqual(sorted(needs), ["era", "forever"])
        for client, names in needs.items():
            self.assertTrue(set(names) <= set(gaps.DIFFERENCES) and len(names) > 15, client)

    @unittest.skipUnless(shutil.which("luajit") and hasattr(os, "fork"), "needs luajit and fork")
    def test_the_real_scenarios_show_a_planted_difference(self):
        plain = gaps.readings("era", "")
        planted = gaps.readings("era", "", env={"CT_LEVEL_GAPS_PLANT": "Wrap"})
        self.assertEqual({r[0] for r in plain.values()} - {"ok", "weak", "absent"}, set(), plain)
        self.assertEqual([name for name in plain if plain[name] != planted[name]], ["Wrap"])
        self.assertEqual((plain["Wrap"][0], planted["Wrap"][0]), ("ok", "ok"))
        stock = {"Wrap": ("ok", gaps.SOURCE, plain["Wrap"][2])}
        self.assertEqual(gaps.differences("era", ("Wrap",), (), plain, stock), {})
        self.assertEqual(list(gaps.differences("era", ("Wrap",), (), planted, stock)), ["Wrap"])
        self.assertLessEqual(set(gaps.DIFFERENCES), set(plain))


if __name__ == "__main__":
    unittest.main()
