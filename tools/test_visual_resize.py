"""Browser check for a child layout that follows the parent's size-change script."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

import ct


ROOT = Path(__file__).resolve().parents[1]
TEST = r'''
local ct = ...
ct.test("resize scene", function(ctx)
    local host = CreateFrame("Button", "ResizeHost", UIParent)
    host:SetPoint("CENTER")
    host:SetSize(110, 22)
    local adjacent = CreateFrame("Button", "ResizeAdjacent", UIParent)
    adjacent:SetPoint("LEFT", host, "RIGHT", 2, 0)
    adjacent:SetSize(36, 22)
    adjacent:EnableMouse(true)
    local child = CreateFrame("Button", "ResizeChild", host)
    child:SetPoint("TOPLEFT", host, "TOPLEFT")
    child:SetSize(110, 22)
    child:EnableMouse(true)
    child:SetFrameLevel(adjacent:GetFrameLevel() + 1)
    host:SetScript("OnSizeChanged", function(_, w, h) child:SetSize(w, h) end)
    host:SetWidth(72)
    ctx.capture("resized")
end)
'''


class VisualResize(unittest.TestCase):
    def test_resized_child_leaves_adjacent_button_reachable(self):
        selected = os.environ.get("CT_VISUAL_CLIENT")
        clients = (selected,) if selected else ("era", "forever")
        missing = self.fail if selected else self.skipTest
        if not (shutil.which("luajit") and shutil.which("node")):
            missing("LuaJIT and Node required")
        browser = "if (!require('fs').existsSync(require('playwright').chromium.executablePath())) process.exit(1)"
        if subprocess.run(["node", "-e", browser], capture_output=True).returncode:
            missing("Playwright Chromium required")
        with tempfile.TemporaryDirectory(prefix="ct-resize-visual-") as directory:
            root = Path(directory)
            (root / "test_resize.lua").write_text(TEST)
            def exercise(client):
                output = root / client
                command = [sys.executable, "tools/ct.py", "test", "examples/HelloCT", "--tests", str(root),
                           "--client", client, "--name", "resize scene", "--render", str(output)]
                if os.environ.get("CT_UI_SOURCE_" + client.upper()):
                    command.append("--ui-source")
                result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=45)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                data = json.loads((output / "scenes.json").read_bytes())
                run = data["runs"][0]
                step = next(s for s in run["steps"] if s.get("label") == "resized")
                scene = run["scenes"][step["scene"]]
                nodes = {n.get("name"): n for n in scene["nodes"]}
                host, child, adjacent = (nodes[name] for name in ("ResizeHost", "ResizeChild", "ResizeAdjacent"))
                self.assertEqual(host["w"], 72)
                self.assertEqual(child["w"], host["w"])
                self.assertEqual(child["h"], host["h"])
                self.assertEqual(child["x"], host["x"])
                self.assertLess(child["x"] + child["w"], adjacent["x"])
                # The actual browser must hit the adjacent button instead of the child.
                payload = {"data": dict(data, live=True, runs=[dict(run, scenes=[scene], steps=[dict(step, scene=0)])]),
                           "targetId": adjacent["id"], "visual": {"checks": [{"id": "hit", "kind": "receivesPointer"}],
                           "input": {"id": "click", "kind": "click", "at": "center", "callbacks": 1}}}
                result = subprocess.run(["node", "tools/visual/verify.cjs"], input=json.dumps(payload),
                                        cwd=ROOT, capture_output=True, text=True, timeout=45)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                observed = json.loads(result.stdout)
                self.assertTrue(all(c["status"] == "pass" for c in observed["checks"]), observed["checks"])
                self.assertEqual(observed["event"]["id"], adjacent["id"])

            ct.by_client(clients, exercise)


if __name__ == "__main__":
    unittest.main()
