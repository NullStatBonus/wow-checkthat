"""The Forever event dispatcher registers handlers from three specific tables."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class EventManifest(unittest.TestCase):
    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_routes_keep_documented_payloads_and_exclude_other_tracks(self):
        root = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as directory:
            addons = Path(directory) / "Interface/AddOns"
            docs = addons / "Blizzard_APIDocumentationGenerated"
            docs.mkdir(parents=True)
            (docs / "Events.lua").write_text(
                'APIDocumentation:AddDocumentationTable({Events={{LiteralName="KNOWN",CallbackEvent=true,Payload={{Type="number"},{Type="bool",Nilable=true}}}}})')
            (docs / "Types.lua").write_text(
                'APIDocumentation:AddDocumentationTable({Tables={{Name="Example",Type="Structure"},'
                '{Name="Unused",Type="Enumeration"}},Events={{LiteralName="TYPED",Payload={{Type="Example"}}}}})')
            for track in ("Shared", "Mainline", "Camelot", "Classic"):
                path = addons / "Blizzard_Game" / track / "EventRouting.lua"
                path.parent.mkdir(parents=True)
                path.write_text('local unrelated = {\n ["UNRELATED"] = function() end,\n};\n'
                                'local eventHandlers = {\n -- ["IGNORED"] = function() end,\n'
                                ' ["KNOWN"] = function() end,\n'
                                f' ["{track.upper()}"] = function() end,\n'
                                '};\nGameEvent.RegisterInternalEvents(eventHandlers);\n')
            raw = subprocess.check_output(["luajit", "tools/events_manifest.lua", directory, "forever", "16001"],
                                          cwd=root, stderr=subprocess.PIPE)
            unknown = {"documented": False}
            manifest = json.loads(raw)
            self.assertEqual((manifest["format"], manifest["revision"], manifest["client"]), (1, 2, "forever"))
            self.assertEqual(manifest["fieldKinds"], {"Example": "Structure"})
            self.assertEqual(manifest["events"], {
                "TYPED": {"payload": 1, "required": 1, "types": ["Example"]},
                "KNOWN": {"payload": 2, "required": 1, "callback": True, "types": ["number", "bool?"]}, "SHARED": unknown,
                "MAINLINE": unknown, "CAMELOT": unknown})

    def test_pinned_forever_routes_have_no_invented_payload(self):
        path = Path(__file__).parent / "events/forever.json"
        events = json.loads(path.read_text())["events"]
        for event in ("BILLING_NAG_DIALOG", "IGR_BILLING_NAG_DIALOG", "TRIAL_CAP_REACHED_LEVEL",
                      "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED"):
            self.assertEqual(events.get(event), {"documented": False}, event)
