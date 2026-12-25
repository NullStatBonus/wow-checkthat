"""What the browser preview is told about gradients, edit boxes without a template and text shadows (examples/PaintCheck)."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class VisualPaint(unittest.TestCase):
    def nodes(self, client):
        with tempfile.TemporaryDirectory() as out:
            p = subprocess.run([sys.executable, "tools/ct.py", "test", "examples/PaintCheck", "--client", client, "--render", out],
                               capture_output=True, text=True, cwd=ROOT, timeout=90)
            self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
            data = json.loads((Path(out) / "scenes.json").read_text())
        run, = data["runs"]
        return run["scenes"][-1]["nodes"]

    def close(self, got, want):
        self.assertEqual(len(got), len(want), got)
        for a, b in zip(got, want):
            self.assertAlmostEqual(a, b, delta=0.01, msg=str(got))

    def test_both_clients_send_what_the_addon_set(self):
        for client in ("era", "forever"):
            with self.subTest(client=client):
                nodes = self.nodes(client)
                text = {n["text"]: n for n in nodes if n.get("text")}
                # The texture with a later SetVertexColor has no gradient.
                gradient, across = sorted((n for n in nodes if n.get("gradient")), key=lambda n: n["y"])
                self.assertEqual(across["gradient"], ["HORIZONTAL", [0, 0, 1, 1], [0, 1, 0, 1]])
                self.assertEqual(gradient["gradient"][0], "VERTICAL")
                self.close(gradient["gradient"][1], [0.2, 0.1, 0, 1])
                self.close(gradient["gradient"][2], [1, 0.5, 0, 1])
                self.assertIs(text["Own art"].get("plain"), True)
                self.assertNotIn("plain", text["Stock art"])
                self.assertIs(text["No shadow"]["shadow"], False)
                scale = text["Red shadow"]["h"] / 16
                if client == "era":  # measured: Era draws no shadow on a text without a font object
                    self.assertIs(text["Red shadow"]["shadow"], False)
                else:
                    self.close(text["Red shadow"]["shadow"], [2 * scale, 3 * scale, 1, 0, 0, 0.5])
                self.close(text["Red on game font"]["shadow"], [2 * scale, 3 * scale, 1, 0, 0, 1])
                self.close(text["Font shadow"]["shadow"], [scale, 2 * scale, 0, 0, 1, 1])
                self.close(text["Game font"]["shadow"], [scale, scale, 0, 0, 0, 1])
                self.assertIs(text["Tooltip font"]["shadow"], False)
                moved = text["Moved shadow"]["shadow"]
                self.close(moved[:2], [2 * scale, 2 * scale])
                self.assertGreater(moved[2], moved[4])  # the brown of QuestTitleFont, not black


if __name__ == "__main__":
    unittest.main()
