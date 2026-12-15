"""Check that the packaged pilot hands off every live step."""
from pathlib import Path
import unittest
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))

import verify_toolkit as gate


class PackagedGuide(unittest.TestCase):
    def setUp(self):
        path = Path(gate.ct.ROOT) / "examples/RowCheck/plans/row.yaml"
        self.plan = gate.ct.merge_sections(gate.ct.load_yaml(str(path)))
        self.report = {"version": "0.1.0", "planDigest": "12624de6"}
        self.header = "RowCheck 0.1.0   12624de6"
        self.forever = "/ct focus RowCheck forever 0.1.0 rows 12624de6"
        self.era = "/ct focus RowCheck era 0.1.0 rows 12624de6"
        self.cards = [
            "  Needed · Automatic · row.select · Select the last row · row.restore",
            "  Needed · Automatic · row.reload · Reload with the last row selected · row.restore",
            "  Needed · Background · row.saved · Saved selection loaded · row.restore",
            "  Needed · Player decision · row.restore · Check the last row after reload · row.restore",
        ]
        self.lines = [self.header, "", "forever-camelot", self.forever, *self.cards,
                      "", "classic-era", self.era, *self.cards]

    def check(self, lines):
        gate.check_guide("\n".join(lines), self.report, self.plan)

    def test_both_clients_have_matching_commands_and_cards(self):
        self.check(self.lines)

    def test_rejects_missing_wrong_or_duplicate_commands(self):
        for lines in (
            [self.header],
            self.lines[:2] + self.lines[8:],
            [line for line in self.lines if line != self.forever],
            [line.replace(self.forever, self.era) for line in self.lines],
            [line.replace(self.forever, self.forever.replace("12624de6", "00000000")) for line in self.lines],
            self.lines + [self.era],
        ):
            with self.subTest(lines=lines), self.assertRaisesRegex(SystemExit, "guide"):
                self.check(lines)

    def test_rejects_missing_wrong_or_duplicate_card_modes(self):
        for index, mode in ((2, "Background"), (3, "Player decision")):
            for lines in (self.lines[:-4] + [line for line in self.cards if line != self.cards[index]],
                          [line.replace(mode, "Automatic") for line in self.lines],
                          [line.replace(" · row.restore", " · unrelated") if line == self.cards[2] else line for line in self.lines],
                          self.lines + [self.cards[index]]):
                with self.subTest(mode=mode, lines=lines), self.assertRaisesRegex(SystemExit, "guide"):
                    self.check(lines)


if __name__ == "__main__":
    unittest.main()
