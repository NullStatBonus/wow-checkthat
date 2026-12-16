"""Private diagnostics never grant build credit."""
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
