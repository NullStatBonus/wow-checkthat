"""Private diagnostics never grant build credit."""
import io
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import preview_calibration as preview


class Preview(unittest.TestCase):
    def test_private_replay(self):
        build = "1.60.1.71427"
        row = {"sourceBuild": build, "v": {"n": 2, "1": {"type": "string", "len": 6},
                                          "2": {"type": "string", "len": 11}}}
        old = {"sourceBuild": "1.60.1.71346", "v": {"n": 1}}
        data = {"build": build, "gaps": {"U7": {"old": old, "new": row}}}
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp) / "candidate"
            with patch.dict(os.environ, CT_CALIBRATION_LOG=str(log)):
                self.assertTrue(preview.replay(data, "U7", "selection", "forever U7"))
                self.assertFalse(log.exists())
            row["v"]["n"] = 3
            self.assertFalse(preview.replay(data, "U7", "selection", "forever U7"))
            self.assertFalse(preview.replay(data, "U7", "selection", "nonexistent"))
            del data["gaps"]["U7"]["new"]
            with self.assertRaisesRegex(ValueError, "no current"):
                preview.replay(data, "U7", "selection", "forever U7")

    def test_friendly_samples_are_independent(self):
        build = "1.60.1.71427"

        def packed(*values):
            return {"n": len(values), "v": list(values)}

        def sample(reverse, kind):
            color = packed(1 if kind == 2 else 0, 1, 0, 1)
            return dict(isPlayer=False, reaction=packed(5), targetReaction=packed(reverse),
                        selectionType=packed(kind), selectionTypeExtended=packed(kind),
                        color=color, colorExtended=color)

        old = {"1.60.1.71346": {"5-2": sample(5, 2)}}
        self.assertEqual(preview.friendly_results(old, build), {})
        rows = {"4-2": sample(4, 2), "5-3": sample(5, 3), "5-2": sample(5, 2)}
        self.assertEqual(preview.friendly_results({**old, build: rows}, build),
                         {"4-2": True, "5-3": True, "5-2": False})
        for bad in ({"private": sample(4, 2)}, {"5-2": sample(4, 2)}, {"4-2": {}},
                    {"4-2": dict(sample(4, 2), isPlayer=True)}, {"4-2": None}):
            with self.assertRaisesRegex(ValueError, "invalid friendly"):
                preview.friendly_results({build: bad}, build)

        for main, diagnostic, expected in (("4-2", "5-3", 0), ("5-2", "4-2", 1), ("4-2", "5-2", 1)):
            record = {"U6": {"v": {"friendly": rows[main]}}}
            db = dict(gaps={build: {"MAGE-Gnome-1": record}}, gapsInfo={build: {"toc": 16001}},
                      friendlySelection={build: {diagnostic: rows[diagnostic]}})
            with patch.object(preview.ct, "sv_json", return_value={"CTProbeDB": db}), \
                    patch.object(sys, "argv", ["preview", "file", "U6", "selection", "forever U6"]), \
                    patch.object(sys, "stdout", io.StringIO()) as output:
                self.assertEqual(preview.main(), expected)
                self.assertIn("Reverse reaction", output.getvalue())
                self.assertNotIn("MAGE", output.getvalue())

    def test_session_dependent_addon_and_clock(self):
        import json
        data = json.loads((Path(preview.ct.ROOT) / "tools/clients/measured-gaps.json").read_text())["clients"]["forever"]
        build = data["build"] = "1.60.1.71427"
        for key in ("M1", "H9"):
            row = next(iter(data["gaps"][key].values()))
            data["gaps"][key] = {"profile": row}
            row["sourceBuild"] = build
        enable = row["v"]["enable"]
        for addon in ("CTProbe", "ctprobe"):
            for call in ("nameOnly", "nameNil"):
                enable[addon][call]["v"] = [1]
        self.assertTrue(preview.replay(data, "H9", "addon", "forever H9"))
        enable["ctprobe"]["nameNil"]["v"] = [2]
        self.assertFalse(preview.replay(data, "H9", "addon", "forever H9"))
        clock = data["gaps"]["M1"]["profile"]["v"]
        clock.update(calendarWeekdayRange=3, serverMinusTimeSeconds=-1)
        self.assertTrue(preview.replay(data, "M1", "calendar", "forever M1"))
        for change in (dict(calendarWeekdayRange=8), dict(serverMinusTimeSeconds=-2),
                       dict(calendarMinusGameMinutes=1), dict(serverMinusTimeSeconds=1)):
            with patch.dict(clock, change):
                self.assertFalse(preview.replay(data, "M1", "calendar", "forever M1"))
