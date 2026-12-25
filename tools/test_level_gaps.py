"""Offline tests of the level 9 gap list: the comparison sees a difference and rejects a missing reading or an old page."""
import contextlib
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import level_gaps as gaps

STOCK = ("modeled", gaps.STOCK)
OURS = ("ok", "fake_blizzard.lua", "1")
THEIRS = ("ok", gaps.SOURCE, "1")


def result(**changes):
    base = dict(build="1.2.3.4", pin="a" * 40, used=["Same", *gaps.DIFFERENCES], changed=sorted(gaps.DIFFERENCES),
                gained=gaps.Counter({"global": 2, "table": 3}), owners=gaps.Counter({"MixinA": 3}), hosts=["MailFrame"])
    return {"era": {**base, **changes}}


class LevelGaps(unittest.TestCase):
    def test_queue_holds_used_copies_that_blizzard_replaces(self):
        ours = ("modeled", "fake_blizzard.lua")
        keys = [("api", "Copy"), ("api", "Rare"), ("api", "Engine"), ("api", "Stock"), ("tableMethods", "Util.Copy")]
        before = dict(zip(keys, (ours, ours, ours, STOCK, ours)))
        after = dict(zip(keys, (STOCK, STOCK, ours, STOCK, STOCK)))
        usage = {"api": {"Copy": [3], "Rare": [2], "Engine": [9], "Stock": [9]}, "tableCalls": {"Util.Copy": [4]}}
        self.assertEqual(gaps.queue(usage, before, after), {"Copy": 3, "Util.Copy": 4})
        with self.assertRaisesRegex(ValueError, "no copied function found"):
            gaps.queue(usage, before, before)

    def test_differences_need_a_good_reading_from_the_right_provider(self):
        self.assertEqual(gaps.differences("era", ["A"], {"A": OURS}, {"A": THEIRS}), [])
        self.assertEqual(gaps.differences("era", ["A"], {"A": OURS}, {"A": ("ok", gaps.SOURCE, "2")}), ["A"])
        window = {"window W": ("ok", "-", "1")}
        self.assertEqual(gaps.differences("era", [], window, {"window W": ("ok", "-", "2")}), ["window W"])
        for before, after, text in (
                ({}, {"A": THEIRS}, "A without Blizzard's code: missing"),
                ({"A": OURS}, {}, "A with Blizzard's code: missing"),
                ({"A": ("error", "fake_blizzard.lua", "boom")}, {"A": THEIRS}, "error: boom"),
                ({"A": ("absent", "-", "")}, {"A": THEIRS}, "absent"),
                ({"A": OURS}, {"A": OURS}, "answered by fake_blizzard.lua"),
                ({"A": THEIRS}, {"A": THEIRS}, "answered by blizzard-ui")):
            with self.subTest(text), self.assertRaisesRegex(ValueError, text):
                gaps.differences("era", ["A"], before, after)

    def test_every_difference_has_one_explanation(self):
        with self.assertRaisesRegex(ValueError, "Explain in DIFFERENCES: New"):
            gaps.render(result(changed=[*gaps.DIFFERENCES, "New"]))
        with self.assertRaisesRegex(ValueError, "Remove from it: SecondsToTime"):
            gaps.render(result(changed=sorted(set(gaps.DIFFERENCES) - {"SecondsToTime"})))

    def test_an_old_page_fails_and_write_refreshes_it(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(gaps, "PAGE", Path(tmp) / "page.md"), \
                patch.object(gaps, "collect", return_value=result()), contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaisesRegex(ValueError, "out of date"):
                gaps.verify({})
            gaps.verify({}, write=True)
            gaps.verify({})
            gaps.PAGE.write_text(gaps.PAGE.read_text() + "old")
            with self.assertRaisesRegex(ValueError, "out of date"):
                gaps.verify({})

    def test_the_real_scenarios_show_a_planted_difference(self):
        plain = gaps.readings("era", "")
        planted = gaps.readings("era", "", env={"CT_LEVEL_GAPS_PLANT": "Wrap"})
        self.assertEqual({r[0] for r in plain.values()} - {"ok", "absent"}, set(), plain)
        self.assertEqual([name for name in plain if plain[name] != planted[name]], ["Wrap"])
        self.assertLessEqual(set(gaps.DIFFERENCES), set(plain))


if __name__ == "__main__":
    unittest.main()
