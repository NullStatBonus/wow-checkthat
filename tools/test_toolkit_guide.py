"""Check that the packaged pilot hands off every live step."""
from pathlib import Path
import subprocess
import unittest
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))

import verify_toolkit as gate


class PackagedMutation(unittest.TestCase):
    def test_shared_bundle_supports_listing_mutations(self):
        root = Path(gate.ct.ROOT)
        inputs = subprocess.check_output(["make", "--no-print-directory", "-s", "toolkit-inputs"],
                                         cwd=root, text=True).splitlines()
        self.assertIn("tools/mutate.py", inputs)
        gate.check_mutation(root)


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
        details = []
        for i, (card, step) in enumerate(zip(self.cards, self.plan["sections"][0]["steps"])):
            details.append(card)
            if i == 0:
                details.append("    Requires  RowCheck is loaded")
            details.append("    Action  " + step["action"]["text"])
            if step["id"] == "row.reload":
                details.append("    Card command  /reload")
            details.extend(["    Check  " + step["expect"],
                            "    Automatic checks  " + ", ".join(a["label"] for a in step["assertions"])])
        setup = "    Before starting  " + self.plan["preamble"]
        self.lines = [self.header]
        for flavor, command in (("forever-camelot", self.forever), ("classic-era", self.era)):
            self.lines.extend(["", flavor, "Client calibration is incomplete. See builds and probe in the report.",
                               setup, "Reload after updating the addon. Use /ct import to paste plan.ct.",
                               command, "Open /ct tracker to see progress.", *details,
                               "Let automatic checks finish. For player decisions, use Pass only if the result matches.",
                               "Use Partial for a small problem, Fail for a wrong result or Skip if you cannot check it.",
                               "Use Undo to retry the last result.",
                               "When every selected card has a result, use /reload and collect the saved results."])

    def test_rejects_missing_or_extra_player_directions(self):
        for extra in ("Card command  /ct skip", "Skip every card."):
            with self.subTest(extra=extra), self.assertRaisesRegex(SystemExit, "guide"):
                self.check(self.lines + [extra])
        for prefix in ("Client calibration", "Reload after", "Open /ct tracker", "Card command",
                       "Let automatic", "Use Partial", "Use Undo", "When every"):
            with self.subTest(prefix=prefix), self.assertRaisesRegex(SystemExit, "guide"):
                self.check([line for line in self.lines if not line.strip().startswith(prefix)])

    def test_rejects_incomplete_or_substituted_instructions(self):
        for prefix in ("Before starting", "Requires", "Action", "Check", "Automatic checks"):
            index = next(i for i, line in enumerate(self.lines) if line.strip().startswith(prefix + "  "))
            with self.subTest(prefix=prefix), self.assertRaisesRegex(SystemExit, "guide"):
                self.check(self.lines[:index] + self.lines[index+1:])
        with self.assertRaisesRegex(SystemExit, "guide"):
            self.check([line.replace("without scrolling", "after scrolling") for line in self.lines])

    def check(self, lines):
        gate.check_guide("\n".join(lines), self.report, self.plan)

    def test_both_clients_have_matching_commands_and_cards(self):
        self.check(self.lines)

    def test_rejects_missing_wrong_or_duplicate_commands(self):
        for lines in (
            [self.header],
            self.lines[:2] + self.lines[self.lines.index("classic-era"):],
            [line for line in self.lines if line != self.forever],
            [line.replace(self.forever, self.era) for line in self.lines],
            [line.replace(self.forever, self.forever.replace("12624de6", "00000000")) for line in self.lines],
            self.lines + [self.era],
        ):
            with self.subTest(lines=lines), self.assertRaisesRegex(SystemExit, "guide"):
                self.check(lines)

    def test_rejects_missing_wrong_or_duplicate_card_modes(self):
        for index, mode in ((2, "Background"), (3, "Player decision")):
            for lines in ([line for line in self.lines if line != self.cards[index]],
                          [line.replace(mode, "Automatic") for line in self.lines],
                          [line.replace(" · row.restore", " · unrelated") if line == self.cards[2] else line for line in self.lines],
                          self.lines + [self.cards[index]]):
                with self.subTest(mode=mode, lines=lines), self.assertRaisesRegex(SystemExit, "guide"):
                    self.check(lines)


if __name__ == "__main__":
    unittest.main()
