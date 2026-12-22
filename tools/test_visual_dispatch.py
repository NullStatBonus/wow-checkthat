"""Live input must not record an incomplete callback transition."""
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

import ct
from visual import live

ROOT = Path(__file__).resolve().parents[1]
TEST = r'''
local ct = ...
ct.test("dispatch", function(ctx)
    local b = CreateFrame("Button", "DispatchButton", UIParent)
    b:SetSize(100, 30)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -60)
    b:SetText("Ready")
    b:SetScript("OnClick", function()
        b:SetText("Clicked")
        CALLBACK_ERROR
    end)
    ctx.capture("ready")
    ctx.eq(b:GetText(), "Clicked")
end)
'''


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class Dispatch(unittest.TestCase):
    def run_session(self, fail, repeat=False):
        with tempfile.TemporaryDirectory() as directory:
            temp = Path(directory)
            output = temp / "output"
            body = TEST.replace("CALLBACK_ERROR", 'error("callback failed after mutation")' if fail else "")
            if repeat:
                body += '\nct.test("dispatch second", function(ctx) ctx.capture("ready") end)\n'
            (temp / "test_dispatch.lua").write_text(body)

            def serve(initial, act):
                nodes = initial["runs"][0]["scenes"][0]["nodes"]
                button = next(n for n in nodes if n.get("name") == "DispatchButton")
                click = dict(op="click", id=button["id"], x=45, y=70, button="LeftButton")
                # Stale target validation occurs before any callback and permits retry.
                rejected = act(dict(click, id=0))
                self.assertIn("hidden or stale", rejected["error"])
                act(click)
                act({"op": "resume"})

            with patch.object(live, "serve", serve):
                code = ct.main(["test", str(ROOT / "examples/HelloCT"), "--tests", directory,
                                "--client", "forever", "--name", "dispatch", "--live",
                                "--pause-at", "ready", "--render", str(output)])
            if fail or repeat:
                self.assertEqual(code, 2)
                self.assertFalse((output / "input.json").exists())
            else:
                self.assertEqual(code, 0)
                record = json.loads((output / "input.json").read_text())
                self.assertEqual([event["op"] for event in record["events"]], ["click", "resume"])

    def test_callback_failure_aborts_recording(self):
        self.run_session(fail=True)

    def test_repeated_pause_cannot_publish_a_unique_recording(self):
        self.run_session(fail=False, repeat=True)

    def test_pre_dispatch_rejection_can_retry(self):
        self.run_session(fail=False)


if __name__ == "__main__":
    unittest.main()
