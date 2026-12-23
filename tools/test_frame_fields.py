import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


class FrameParents(unittest.TestCase):
    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_complete_wins_and_partial_only_requires_agreement(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = Path(__file__).resolve().parents[1]
            for path in ("CheckThat/Model/Json.lua", "tests/fake_xml.lua",
                         "tests/frame_parent_scan.lua", "tools/frame_fields_from_source.lua"):
                (root / path).parent.mkdir(parents=True, exist_ok=True)
                (root / path).symlink_to(source / path)
            clients = root / "tools/clients"
            clients.mkdir()
            output = clients / "frame-fields.json"
            output.write_text('{"format":1,"clients":{}}')
            frames = {key: {"kind": "Frame"} for key in ("A", "B", "C")}
            parent, detached = {"parent": "UIParent"}, {"root": True}
            rows = {"full": {"v": {"complete": True, "frames": {"A": detached}}},
                    "first": {"v": {"frames": {"A": parent, "B": parent, "C": detached}}},
                    "second": {"v": {"frames": {"B": detached, "C": detached}}}}
            bundle = {name: {"build": "1", "gaps": {"W13": rows}} for name in ("era", "forever")}
            for name in bundle:
                (clients / (name + ".json")).write_text(json.dumps({"build": "1", "frames": frames}))

            def generate():
                (clients / "measured-gaps.json").write_text(json.dumps({"clients": bundle}))
                return subprocess.run(["luajit", str(root / "tools/frame_fields_from_source.lua"), "--parents"], capture_output=True, text=True)

            result = generate()
            self.assertEqual(result.returncode, 0, result.stderr)
            saved = output.read_text()
            self.assertEqual(json.loads(saved)["parents"]["forever"], {"A": "", "C": ""})
            for key in ("full", "first"):
                observed = rows[key]["v"]["frames"]
                old = observed["A"]
                for bad in ({"root": True, "parent": "UIParent"}, {"type": "Frame"}, {"root": 1}):
                    observed["A"] = bad
                    with self.subTest(key=key, bad=bad):
                        self.assertIn("W13 parent outcome", generate().stderr)
                        self.assertEqual(output.read_text(), saved)
                observed["A"] = old
            rows["full"]["v"]["total"] = 2
            self.assertIn("W13 frame count", generate().stderr)
            self.assertEqual(output.read_text(), saved)
            rows["full"]["v"]["total"] = 1
            rows["first"]["sourceBuild"] = "2"
            self.assertIn("source mismatch", generate().stderr)
            self.assertEqual(output.read_text(), saved)
            rows["first"]["sourceBuild"] = "1.60.1.71309"
            for name in bundle:
                bundle[name]["build"] = "1.60.1.71346"
                (clients / (name + ".json")).write_text(json.dumps({"build": bundle[name]["build"], "frames": frames}))
            result = generate()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(json.loads(output.read_text())["parents"]["forever"], {"A": "", "B": "", "C": ""})
            bundle["era"]["gaps"]["W13"] = {"full": rows["full"]}
            rows["full"] = dict(rows["full"], sourceBuild="1.60.1.71309")
            self.assertIn("missing complete W13", generate().stderr)
            rows["current"] = {"v": {"complete": True, "total": 1, "frames": {"A": parent}}}
            result = generate()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(json.loads(output.read_text())["parents"]["forever"], {"A": "UIParent", "B": "", "C": ""})
            rows["duplicate"] = rows["current"]
            self.assertIn("ambiguous", generate().stderr)
            del rows["duplicate"]
            rows["full"]["sourceBuild"] = "1.60.1.71427"
            self.assertIn("source mismatch", generate().stderr)


class FrameLayout(unittest.TestCase):
    XML = """<Ui>
<Frame name="PartTemplate" virtual="true"><Size x="30" y="20"/><Anchors><Anchor point="LEFT" x="1"/></Anchors></Frame>
<Frame name="EditModeBarSystemTemplate" virtual="true"/>
<Frame name="Host"><Size x="200" y="100"/><Anchors><Anchor point="CENTER"/></Anchors><Frames>
<Frame parentKey="Part" inherits="PartTemplate"><Anchors><Anchor point="LEFT" relativeKey="$parent.Fill" x="5"/></Anchors></Frame>
<Frame parentKey="Fill" setAllPoints="true"/><Frame parentKey="Bare"/></Frames></Frame>
<Frame name="Late" hidden="true"/>
<Frame name="Bar" hidden="true" inherits="EditModeBarSystemTemplate"><Size x="9" y="8"/><Anchors><Anchor point="TOP"/></Anchors></Frame></Ui>"""

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_layout_merges_templates_and_leaves_out_what_edit_mode_places(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = Path(__file__).resolve().parents[1]
            for path in ("CheckThat/Model/Json.lua", "tests/fake_xml.lua", "tools/frame_fields_from_source.lua"):
                (root / path).parent.mkdir(parents=True, exist_ok=True)
                (root / path).symlink_to(source / path)
            (root / "tools/clients").mkdir()
            (root / "tools/clients/era.json").write_text(json.dumps({"frames": {"Host": {}, "Bar": {}, "Late": {}}}))
            (root / "tests/fixtures/CTProbe").mkdir(parents=True)
            (root / "tests/fixtures/CTProbe/login-frames.json").write_text(json.dumps({"clients": {"era": {"hidden": ["Late"]}}}))
            ui = root / "ui/Interface/AddOns/Blizzard_Host"
            ui.mkdir(parents=True)
            (ui / "Host.xml").write_text(self.XML.replace('<Frame name="Host">', '<Frame name="Host" hidden="true">'))
            (ui / "Host.lua").write_text('UIPanelWindows["Host"] = { area = "left" }')
            done = subprocess.run(["luajit", str(root / "tools/frame_fields_from_source.lua"), "--layout", "era=" + str(root / "ui")],
                                  capture_output=True, text=True)
            self.assertEqual(done.returncode, 0, done.stderr)
            got = json.loads((root / "tools/clients/frame-layout.json").read_text())["clients"]["era"]
            self.assertEqual(got, {"Bar": {"z": [9, 8]}, "Late": {"h": True}, "Host": {"h": True, "z": [200, 100], "a": [["CENTER"]], "c": {
                "Part": {"z": [30, 20], "a": [["LEFT", "=$parent.Fill", "LEFT", 5, 0]]}, "Fill": {"all": True}}}})
