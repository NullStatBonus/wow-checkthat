import contextlib
import csv
import errno
import io
import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from unittest import mock

import ui_source as ui


class UISourceTest(unittest.TestCase):
    def test_every_client_has_sources_replay_and_corpus_controls(self):
        self.assertEqual(set(ui.PINS), set(ui.ct.CLIENT_ALIAS))
        self.assertEqual(set(ui.corpus.CLIENTS), set(ui.ct.CLIENT_ALIAS))
        self.assertCountEqual((name for name, _ in ui.ct.CLIENTS), ui.ct.CLIENT_ALIAS.values())

    def test_package_and_inventory_overlap_after_all_pins_and_both_must_pass(self):
        import subprocess
        from threading import Barrier
        with tempfile.TemporaryDirectory() as d, mock.patch.object(ui, "ROOT", Path(d)), \
                mock.patch.dict(ui.os.environ), mock.patch.object(ui, "check_templates"), \
                mock.patch.object(ui, "check_layouts"), mock.patch.object(ui, "check_absent"), mock.patch("builtins.print"), \
                mock.patch("sys.argv", ["ui_source.py", "--toolkit", "build/test.zip"]):
            census = ui.ROOT / "tools/clients"
            census.mkdir(parents=True)
            paths = {}
            for client, (folder, _) in ui.PINS.items():
                (census / (client + ".json")).write_text(json.dumps({"build": client}))
                paths["CT_UI_SOURCE_" + client.upper()] = str(ui.ROOT / "build" / folder)
            settings = ui.ROOT / "build/ui-source.env"
            for failure in ("pin", "package", "inventory", None):
                barrier = Barrier(2, timeout=3)
                def run(cmd, **kwargs):
                    self.assertEqual(cmd[1:], ["tools/verify_toolkit.py", "--ui-source", "build/test.zip"])
                    self.assertTrue(kwargs["check"])
                    self.assertTrue(paths.items() <= kwargs["env"].items())
                    barrier.wait()
                    if failure == "package":
                        raise subprocess.CalledProcessError(1, cmd)
                def inventory(build, base):
                    barrier.wait()
                    return int(failure == "inventory")
                with self.subTest(failure=failure), mock.patch.object(ui, "checkout") as checkout, \
                        mock.patch.object(ui.subprocess, "run", side_effect=run) as launched, \
                        mock.patch.object(ui, "verify_inventory", side_effect=inventory) as scan:
                    if failure == "pin":
                        checkout.side_effect = ValueError("wrong pin")
                        with self.assertRaisesRegex(ValueError, "wrong pin"):
                            ui.main()
                        launched.assert_not_called()
                        scan.assert_not_called()
                    elif failure == "package":
                        with self.assertRaises(subprocess.CalledProcessError):
                            ui.main()
                    else:
                        self.assertEqual(ui.main(), int(failure == "inventory"))
                    self.assertEqual(settings.exists(), failure is None)

    def test_every_selected_pin_verifies_concurrently_including_a_third_client(self):
        from threading import Barrier
        pins = dict(ui.PINS, additional=("added", "third"))
        barrier = Barrier(len(pins), timeout=3)
        def verify(path, pin, build):
            self.assertEqual(build, path.name)
            barrier.wait()
        with tempfile.TemporaryDirectory() as d, mock.patch.object(ui, "PINS", pins), \
                mock.patch.object(ui, "ROOT", Path(d)), mock.patch.object(ui, "verify_checkout", side_effect=verify):
            census = Path(d, "tools/clients")
            census.mkdir(parents=True)
            env = {}
            for client in pins:
                Path(d, client, ".git").mkdir(parents=True)
                (census / (client + ".json")).write_text(json.dumps({"build": client}))
                env["CT_UI_SOURCE_" + client.upper()] = str(Path(d, client))
            with mock.patch.dict(ui.os.environ, env):
                self.assertEqual(list(ui.verified_pins().items()), [(key, value[1]) for key, value in pins.items()])

    def test_support_rubric_matches_pinned_decisions_and_provider_scopes(self):
        policy = json.loads((ui.ROOT / "tools/gap-scope.json").read_text())
        models = json.loads((ui.ROOT / "tools/model-scopes.json").read_text())
        rubric = (ui.ROOT / "docs/support-rubric.md").read_text()
        expected, inferred, recorded = {}, set(), {}
        for client, decisions in policy.items():
            self.assertIn(decisions["build"], rubric)
            for group in ("required", "deferred", "excluded"):
                for name in decisions[group]:
                    expected[client, name] = group
            for target, _, category, scope, names in models:
                if target in ("both", client) and scope == "inferred":
                    for name in names.split():
                        inferred.add((client, "widgetMethods." + name if category == "widgetMethods" else name))
        for line in rubric.splitlines():
            if not line.startswith(("| Era |", "| Forever |")):
                continue
            client, api, scope, result, behavior, upgrade = (c.strip() for c in line.strip("|").split("|"))
            key = client.lower(), api.strip("`")
            self.assertNotIn(key, recorded)
            recorded[key] = scope.lower()
            self.assertTrue(behavior and upgrade, key)
            if scope == "Excluded":
                self.assertEqual(result, "Excluded", key)
                self.assertNotIn(key, inferred)
            elif result == "Subscription":
                self.assertTrue(key[1].isupper(), key)
                self.assertNotIn(key, inferred)
            else:
                self.assertIn(result, {"Lookup", "State", "Request", "Widget"}, key)
                self.assertIn(key, inferred)
        self.assertEqual(recorded, expected)
        self.assertEqual(len(recorded), 51)
        self.assertEqual(len(inferred.intersection(expected)), 42)
        self.assertEqual(sum(group == "excluded" for group in recorded.values()), 5)

    def test_support_scope_separates_operator_effects_from_queries(self):
        era = {"C_Debug.ToggleDebugCharInfo", "C_Debug.ToggleWindDebugMenu", "Kiosk.ShutdownSession"}
        for client, build, required, excluded in (
                ("era", "1.15.9.71313", "GetBattlegroundPoints", era),
                ("forever", "1.60.1.71619", "PLAYERBANKBAGSLOTS_CHANGED", era - {"C_Debug.ToggleWindDebugMenu"})):
            reads = {"C_Debug.DashboardIsEnabled"}
            if client == "forever":
                reads.update({"Kiosk.ShouldDeleteAllCharacters", "GetBattlegroundPoints"})
            targets = dict.fromkeys(excluded | reads | {required, "table.freeze", "NewCall"}, True)
            before = targets.copy()
            result = ui.support_scope(client, build, targets)
            self.assertEqual(result["required"], [required])
            self.assertEqual(set(result["excluded"]), excluded)
            self.assertEqual(set(result["deferred"]), reads)
            self.assertEqual(result["limited"], ["table.freeze"])
            self.assertEqual(result["unreviewed"], ["NewCall"])
            self.assertIn("widgetMethods.AdvanceTime", result["noLongerListed"])
            self.assertEqual(targets, before)
            changed = ui.support_scope(client, "new", targets)
            self.assertEqual(changed["excluded"], [])
            self.assertEqual(changed["unreviewed"], sorted(targets))
            if client == "forever":
                historical = ui.support_scope(client, "1.60.1.71427", targets)
                self.assertEqual(historical["required"], [])
                self.assertEqual(historical["unreviewed"], sorted(targets))

    def test_event_gap_evidence_separates_source_leads_from_documented_payloads(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "A.lua").write_text('f:RegisterEvent("UNIT_MANA") -- "SCENARIO_UPDATE"\n'
                                       'local example = [[f:RegisterEvent("ACCOUNT_CHARACTER_LIST_RECIEVED")]]')
            (root / "B.lua").write_text("if event == 'UNIT_MANA' then end")
            (root / "Blizzard_APIDocumentationGenerated").mkdir()
            (root / "Blizzard_APIDocumentationGenerated/Event.lua").write_text('LiteralName = "UNIT_MANA"')
            scope = {"active": ["UNIT_MANA", "UNKNOWN_EVENT"],
                     "deferredBy": {"SCENARIO_UPDATE": "feature"},
                     "restrictedBy": {"ACCOUNT_CHARACTER_LIST_RECIEVED": "restriction"}}
            ui.gap_evidence(root, "era", root, {"A.lua": "loaded"}, {}, {}, scope)
            with (root / "era-event-gap-evidence.csv").open() as stream:
                rows = {r["name"]: r for r in csv.DictReader(stream)}
            self.assertEqual(set(rows), {"UNIT_MANA", "UNKNOWN_EVENT", "SCENARIO_UPDATE",
                                         "ACCOUNT_CHARACTER_LIST_RECIEVED"})
            mana = rows["UNIT_MANA"]
            self.assertEqual((mana["scope"], mana["loadedReferences"], mana["otherReferences"]),
                             ("active", "A.lua", "B.lua"))
            self.assertGreater(int(mana["addonFamilies"]), 0)
            step = rows["SCENARIO_UPDATE"]
            self.assertEqual((step["scope"], step["gate"], step["required"], step["payload"],
                              step["loadedReferences"]), ("deferred", "feature", "0", "1", ""))
            extra = rows["ACCOUNT_CHARACTER_LIST_RECIEVED"]
            self.assertEqual((extra["scope"], extra["contract"], extra["payload"], extra["loadedReferences"]),
                             ("restricted", "registration", "", ""))
            self.assertEqual(rows["UNKNOWN_EVENT"]["contract"], "unknown")
            with mock.patch.dict(ui.PINS, {"era": ("unused", "wrong-pin")}):
                with self.assertRaisesRegex(ValueError, "event manifest"):
                    ui.gap_evidence(root, "era", root, {}, {}, {}, scope)

    def test_unused_event_evidence_preserves_usage_rows_and_separates_xml(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "era-inventory.csv").write_text("category,name,class,source,deferredBy\n")
            (root / "A.lua").write_text('f:RegisterEvent("UNIT_MANA")\nf:RegisterEvent([=[CONSOLE_LOG]=])')
            (root / "B.lua").write_text('-- "CONSOLE_MESSAGE"\nf:RegisterEvent("CONSOLE_LOG")')
            (root / "C.xml").write_text("""<Ui xmlns="urn:test">
                <Button text="CONSOLE_MESSAGE"><Scripts><OnLoad><![CDATA[
                self:RegisterEvent("CONSOLE_LOG") -- "CONSOLE_MESSAGE"
                ]]></OnLoad></Scripts></Button></Ui>""")
            used = {"active": ["UNIT_MANA"], "deferredBy": {}, "restrictedBy": {}}
            catalog = {"active": ["UNIT_MANA", "CONSOLE_LOG"], "deferredBy": {"CONSOLE_MESSAGE": "gate"},
                       "restrictedBy": {}}
            ui.report_calls(root, "era", root, {"A.lua": "loaded", "C.xml": "loaded"}, used, catalog_scope=catalog)
            with (root / "era-event-gap-evidence.csv").open() as stream:
                self.assertEqual([r["name"] for r in csv.DictReader(stream)], ["UNIT_MANA"])
            with (root / "era-catalog-event-gap-evidence.csv").open() as stream:
                rows = {r["name"]: r for r in csv.DictReader(stream)}
            self.assertEqual(set(rows), {"UNIT_MANA", "CONSOLE_LOG", "CONSOLE_MESSAGE"})
            self.assertEqual([rows["CONSOLE_LOG"][k] for k in ("loadedReferences", "otherReferences", "xmlHandlers")],
                             ["A.lua", "B.lua", "C.xml"])
            self.assertEqual(rows["CONSOLE_LOG"]["addonFamilies"], "0")
            self.assertEqual([rows["CONSOLE_MESSAGE"][k] for k in ("scope", "gate", "otherReferences", "xmlHandlers")],
                             ["deferred", "gate", "", ""])

    def test_loaded_calls_distinguish_methods_and_ignore_declarations_and_literals(self):
        code = """
            -- Missing()
            local text = [=[Missing()]=]
            function Missing() end
            function T:Declared() end
            local function Shadow() end
            Shadow()
            widget:SetCursorPosition(1)
            _G.Equip(1)
            C_Test . Ready ()
            Kiosk.IsEnabled()
        """
        self.assertEqual(ui.call_names(code), {
            ("api", "Equip"), ("cApi", "C_Test.Ready"), ("tableMethods", "Kiosk.IsEnabled"),
            ("widgetMethods", "SetCursorPosition")})

    def test_skipped_files_alone_do_not_establish_source_coverage(self):
        with self.assertRaisesRegex(ValueError, "no loaded UI files"):
            ui.report_calls(None, "era", None, {"A.lua": "skipped"})

    def test_gap_report_uses_loaded_files_once_and_excludes_unavailable_and_supplied_names(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "A.lua").write_text("Shared() Shared() Solo() Supplied() Deferred() Hook() Empty()")
            (root / "B.lua").write_text("Solo()")
            (root / "Skip.lua").write_text("Skipped()")
            with (root / "era-inventory.csv").open("w") as stream:
                stream.write("category,name,class,source,deferredBy\n"
                             "api,Shared,stub,census name,\napi,Solo,defaulted,typed,\n"
                             "api,Supplied,modeled,state,\napi,Deferred,stub,census name,gate\n"
                             "api,Hook,defaulted,client hook (nothing),\napi,Empty,defaulted,blizzard-ui (nothing),\n"
                             "api,Skipped,stub,census name,\n")
            ui.report_calls(root, "era", root, {"A.lua": "loaded", "B.lua": "loaded", "Skip.lua": "skipped"})
            with (root / "era-ui-calls.csv").open() as stream:
                rows = list(csv.DictReader(stream))
            self.assertEqual([(r["name"], r["files"]) for r in rows], [("Solo", "2"), ("Shared", "1")])
            self.assertIn("B.lua", rows[0]["paths"])
            self.assertIn("skipped,Skip.lua", (root / "era-ui-files.csv").read_text())

    def test_gap_index_separates_binding_callers_from_loaded_and_unloaded_definitions(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "Blizzard_FrameXML").mkdir()
            (root / "Blizzard_FrameXML/Bindings_Camelot.xml").write_text(
                '<Bindings><!-- <Binding name="SKIP">Other()</Binding> -->'
                '<Binding name="GO">Move() Move() Shared() -- Other()\n</Binding></Bindings>')
            (root / "Blizzard_FrameXML/Bindings_Vanilla.xml").write_text(
                '<Bindings><Binding name="WRONG">Other()</Binding></Bindings>')
            (root / "A.lua").write_text("function Shared() end\nMove()")
            (root / "B.lua").write_text("function Menu:Show() end\nShared = function() end\n"
                                       "--[[\nfunction Other() end\n]]\nlocal function Other() end")
            (root / "forever-inventory.csv").write_text(
                "category,name,class,source,deferredBy\napi,Move,stub,census name,\n"
                "api,Shared,defaulted,typed,\ntableMethods,Menu.Show,stub,census name,\n"
                "api,Other,stub,census name,\napi,Empty,defaulted,blizzard-ui (nothing),\n"
                "api,Hook,defaulted,client hook (nothing),\napi,Hidden,stub,census name,gate\n"
                "api,Known,modeled,state,\n")
            ui.report_calls(root, "forever", root, {"A.lua": "loaded"})
            with (root / "forever-gap-evidence.csv").open() as stream:
                rows = {r["name"]: r for r in csv.DictReader(stream)}
            self.assertEqual(set(rows), {"Move", "Shared", "Menu.Show", "Other", "Empty"})
            self.assertEqual(rows["Move"]["bindings"], "GO")
            self.assertEqual(rows["Move"]["callers"], "A.lua")
            self.assertEqual(rows["Shared"]["loadedDefinitions"], "A.lua")
            self.assertEqual(rows["Shared"]["otherDefinitions"], "B.lua")
            self.assertEqual(rows["Menu.Show"]["otherDefinitions"], "B.lua")
            self.assertFalse(rows["Other"]["bindings"] or rows["Other"]["otherDefinitions"])
            self.assertEqual(rows["Empty"]["source"], "blizzard-ui (nothing)")

    def test_dormant_lua_and_xml_leads_never_count_as_loaded_calls(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "A.lua").write_text("Move()")
            (root / "B.lua").write_text('Move() Move() C_Test . Ready() -- Other()\nlocal s = "Other()"')
            (root / "C.lua").write_text('function Other() end\nlocal function Move() end\nMove()')
            (root / "D.xml").write_text("""<Ui xmlns="urn:test">
                <!-- <OnLoad>Other()</OnLoad> -->
                <Button text="Other()"><Scripts>
                <OnLoad>if a &lt; b then Move() end</OnLoad>
                <OnShow><![CDATA[self:Move() -- Other()]]></OnShow>
                <OnClick function="C_Test.Ready"/>
                <PostClick>Move()</PostClick></Scripts></Button>
                <Binding name="SKIP">Other()</Binding></Ui>""")
            (root / "era-inventory.csv").write_text(
                "category,name,class,source,deferredBy\napi,Move,stub,census name,\n"
                "widgetMethods,Move,stub,census name,\ncApi,C_Test.Ready,stub,census name,\n"
                "api,Other,stub,census name,\n")
            ui.report_calls(root, "era", root, {"A.lua": "loaded", "B.lua": "skipped"})
            with (root / "era-gap-evidence.csv").open() as stream:
                rows = {(r["category"], r["name"]): r for r in csv.DictReader(stream)}
            for key, leads in {("api","Move"): ("A.lua","B.lua","D.xml"),
                               ("widgetMethods","Move"): ("","","D.xml"),
                               ("cApi","C_Test.Ready"): ("","B.lua","D.xml"),
                               ("api","Other"): ("","","")}.items():
                self.assertEqual(tuple(rows[key][k] for k in ("callers", "otherCallers", "xmlHandlers")), leads)
            with (root / "era-ui-calls.csv").open() as stream:
                self.assertEqual(list(csv.reader(stream))[1:], [["api","Move","1","A.lua"]])
            (root / "Bad.xml").write_text("<Ui><OnLoad>Move()")
            with self.assertRaisesRegex(ValueError, "Bad.xml"):
                ui.report_calls(root, "era", root, {"A.lua": "loaded"})

    def test_template_drift_stops_setup_without_rewriting_committed_data(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(ui, "ROOT", Path(folder)):
            templates = ui.ROOT / "tools/clients/templates.json"
            templates.parent.mkdir(parents=True)
            templates.write_bytes(b"committed")
            def generate(args, **kwargs):
                self.assertTrue(kwargs["check"])
                self.assertEqual(args[-2], "-o")
                Path(args[-1]).write_bytes(data)
            with mock.patch.object(ui.subprocess, "run", side_effect=generate):
                data = b"committed"
                ui.check_templates(ui.ROOT)
                data = b"changed"
                with self.assertRaisesRegex(ValueError, "templates.json"):
                    ui.check_templates(ui.ROOT)
            self.assertEqual(templates.read_bytes(), b"committed")

    def test_layout_drift_stops_setup_without_rewriting_data(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(ui, "ROOT", Path(folder)):
            layouts = ui.ROOT / "tools/clients/slice-layouts.json"
            layouts.parent.mkdir(parents=True)
            layouts.write_bytes(b"committed")
            def generate(args, **kwargs):
                self.assertTrue(kwargs["check"])
                Path(args[-1]).write_bytes(data)
            with mock.patch.object(ui.subprocess, "run", side_effect=generate):
                data = b"committed"
                ui.check_layouts(ui.ROOT)
                data = b"changed"
                with self.assertRaisesRegex(ValueError, "slice-layouts.json"):
                    ui.check_layouts(ui.ROOT)
            self.assertEqual(layouts.read_bytes(), b"committed")

    def test_absent_name_drift_stops_setup_without_rewriting_data(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(ui, "ROOT", Path(folder)):
            names = ui.ROOT / "tools/clients/absent-names.json"
            names.parent.mkdir(parents=True)
            names.write_bytes(b"committed")
            with mock.patch.object(ui.subprocess, "run", side_effect=lambda args, **kwargs: Path(args[-1]).write_bytes(data)):
                data = b"committed"
                ui.check_absent(ui.ROOT)
                data = b"changed"
                with self.assertRaisesRegex(ValueError, "absent-names.json"):
                    ui.check_absent(ui.ROOT)
            self.assertEqual(names.read_bytes(), b"committed")

    def test_source_guard_catches_losses_hidden_by_equal_totals(self):
        hook = ("defaulted", "client hook (nothing)")
        empty = ("defaulted", "blizzard-ui (nothing)")
        model = ("modeled", "Blizzard UI Lua")
        stub = ("stub", "census name")
        before = {("api", k): v for k, v in zip("ABCDEFG", (hook, empty, model, stub, model, hook, hook))}
        after = {("api", k): v for k, v in zip("ABCDEF", (empty, hook, stub, model, ("measured", "recordings"), hook))}
        self.assertEqual(ui.source_losses(before, after), [("api", k) for k in "ACG"])

    def test_only_new_redundant_models_fail(self):
        before = {("api", key): ("defaulted", "typed") for key in "ABCDE"}
        after = {key: "modeled" for key in before}
        before["api", "A"] = ("modeled", "Blizzard UI Lua")
        before["api", "B"] = ("measured", "harvest")
        before["api", "D"] = ("defaulted", "client hook (nothing)")
        before["api", "E"] = ("modeled", "Blizzard UI Lua")
        after["api", "E"] = "stub"
        self.assertEqual(ui.overlaps(before, after, {("api", "B"): "measured"}),
                         [("api", "A"), ("api", "D")])

    def test_fresh_checkout_has_even_sparse_blobs_for_offline_verification(self):
        with tempfile.TemporaryDirectory() as folder:
            origin = Path(folder) / "origin"
            origin.mkdir()
            ui.git(origin, "init", "-q")
            ui.git(origin, "config", "uploadpack.allowFilter", "true")
            source = origin / "Interface/AddOns/UI.lua"
            source.parent.mkdir(parents=True)
            source.write_text("return true")
            (origin / "version.txt").write_text("build")
            (origin / "excluded.txt").write_text("outside the sparse selection")
            ui.git(origin, "add", ".")
            ui.git(origin, "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                   "commit", "-qm", "pinned tree")
            target = Path(folder) / "checkout"
            with mock.patch.object(ui, "REMOTE", origin.as_uri()):
                ui.checkout(target, ui.git(origin, "rev-parse", "HEAD"), "build")
            self.assertFalse((target / "excluded.txt").exists())
            self.assertEqual(ui.git(target, "show", "HEAD:excluded.txt", local=True),
                             "outside the sparse selection")

    def origin(self, folder):
        """A small stand-in for the mirror, with its commit as the Era pin."""
        origin = Path(folder) / "origin"
        source = origin / "Interface/AddOns/UI.lua"
        source.parent.mkdir(parents=True)
        source.write_text("return true")
        build = json.loads((ui.ROOT / "tools/clients/era.json").read_text())["build"]
        (origin / "version.txt").write_text(build)
        ui.git(origin, "init", "-q")
        ui.git(origin, "config", "uploadpack.allowFilter", "true")
        ui.git(origin, "add", ".")
        ui.git(origin, "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "commit", "-qm", "pinned tree")
        return origin.as_uri(), {"era": ("wus-classic_era", ui.git(origin, "rev-parse", "HEAD"))}

    def test_two_setups_at_once_download_once_and_later_ones_work_offline(self):
        with tempfile.TemporaryDirectory() as folder:
            remote, pins = self.origin(folder)
            real, fetches = ui.git, []
            def git(path, *args, **kw):
                if args[0] == "fetch":
                    fetches.append(path)
                    time.sleep(0.5)  # the second run arrives while the first one downloads
                return real(path, *args, **kw)
            with mock.patch.object(ui, "PINS", pins), mock.patch.object(ui, "git", git), \
                    mock.patch.dict(os.environ, CT_UI_CACHE=str(Path(folder) / "cache")), contextlib.redirect_stderr(io.StringIO()):
                path = ui.cached("era")
                self.assertEqual(path.name, "era-" + pins["era"][1][:12])
                with mock.patch.object(ui, "REMOTE", remote), ThreadPoolExecutor(2) as pool:
                    for run in [pool.submit(ui.download, "era", path) for _ in range(2)]:
                        run.result()
                self.assertEqual(len(fetches), 1)
                with mock.patch.object(ui, "REMOTE", "file:///nowhere"):
                    ui.download("era", path)
                self.assertEqual(len(fetches), 1)
                self.assertEqual(sorted(p.name for p in path.parent.iterdir()), [path.name, path.name + ".lock"])
                (path / "Interface/AddOns/UI.lua").write_text("changed")
                with self.assertRaisesRegex(ValueError, "modified checkout. Delete the folder or move it aside"):
                    ui.download("era", path)
                self.assertEqual((path / "Interface/AddOns/UI.lua").read_text(), "changed")

    def test_a_stopped_or_failed_download_leaves_no_half_copy(self):
        with tempfile.TemporaryDirectory() as folder:
            remote, pins = self.origin(folder)
            with mock.patch.object(ui, "PINS", pins), mock.patch.dict(os.environ, CT_UI_CACHE=str(Path(folder) / "cache")), \
                    contextlib.redirect_stderr(io.StringIO()):
                path = ui.cached("era")
                left = path.parent / f".{path.name}.download-killed" / "objects"
                left.mkdir(parents=True)
                (left / "pack").write_text("half")
                (left / "pack").chmod(0o444)
                kept = path.parent / f".{path.name}.backup"  # the user's own folder
                kept.mkdir()
                with mock.patch.object(ui, "REMOTE", (Path(folder) / "missing").as_uri()):
                    with self.assertRaisesRegex(ValueError, "download from .* failed: Git gave the error above. Check the network"):
                        ui.download("era", path)
                self.assertEqual({p.name for p in path.parent.iterdir()}, {path.name + ".lock", kept.name})
                with mock.patch.object(ui, "REMOTE", remote):
                    ui.download("era", path)
                self.assertTrue((path / "Interface/AddOns/UI.lua").exists())
                with mock.patch.object(ui.shutil, "which", return_value=None), self.assertRaisesRegex(ValueError, "Git is not installed"):
                    ui.download("era", path)

    def test_level_10_takes_only_a_verified_copy(self):
        with tempfile.TemporaryDirectory() as folder:
            remote, pins = self.origin(folder)
            pins = {"era": ("absent", pins["era"][1])}  # never the copy in build/ of this checkout
            with mock.patch.object(ui, "PINS", pins), mock.patch.object(ui, "REMOTE", remote), \
                    mock.patch.dict(os.environ, CT_UI_CACHE=str(Path(folder) / "cache"), CT_UI_SOURCE_ERA=""), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaisesRegex(ValueError, "^offline level 10 runs .*not set up. Run once: ct setup --ui-source era. .*level = 9"):
                    ui.ready(["era"])
                with self.assertRaisesRegex(ValueError, "^offline level 11 runs "):
                    ui.ready(["era"], 11)
                path = ui.cached("era")
                ui.download("era", path)
                self.assertEqual(ui.ready(["era"]), {"era": str(path)})
                os.environ["CT_UI_SOURCE_ERA"] = str(Path(folder) / "other")  # a folder with no checkout never hides the good copy
                self.assertEqual(ui.ready(["era"]), {"era": str(path)})
                (path / "Interface/AddOns/UI.lua").write_text("changed")
                with self.assertRaisesRegex(ValueError, "modified checkout"):
                    ui.ready(["era"])
                with mock.patch.object(ui, "PINS", {"era": (pins["era"][0], "0" * 40)}):
                    os.environ["CT_UI_SOURCE_ERA"] = str(path)
                    with self.assertRaisesRegex(ValueError, "expected commit 000"):
                        ui.ready(["era"])

    def test_a_leftover_that_cannot_be_deleted_never_blocks_a_download_or_a_good_copy(self):
        with tempfile.TemporaryDirectory() as folder:
            remote, pins = self.origin(folder)
            with mock.patch.object(ui, "PINS", pins), mock.patch.object(ui, "REMOTE", remote), \
                    mock.patch.dict(os.environ, CT_UI_CACHE=str(Path(folder) / "cache")), contextlib.redirect_stderr(io.StringIO()) as err:
                path = ui.cached("era")
                (path.parent / f".{path.name}.download-killed").mkdir(parents=True)
                with mock.patch.object(ui, "remove", side_effect=OSError(66, "Directory not empty")):
                    ui.download("era", path)
                    ui.download("era", path)
                self.assertIn("cannot delete", err.getvalue())
                self.assertTrue((path / "Interface/AddOns/UI.lua").exists())

    @unittest.skipUnless(os.name == "posix" and os.getuid(), "needs folder permissions")
    def test_removal_keeps_a_folder_usable_when_it_fails(self):
        with tempfile.TemporaryDirectory() as folder:
            locked = Path(folder) / "left" / "locked"
            locked.mkdir(parents=True)
            (locked / "file").write_text("")
            locked.chmod(0o500)
            with self.assertRaises(OSError):
                ui.remove(Path(folder) / "left")
            self.assertTrue(os.access(locked, os.R_OK | os.X_OK))
            locked.chmod(0o700)

    def test_a_damaged_copy_is_not_called_a_network_failure(self):
        with tempfile.TemporaryDirectory() as folder:
            remote, pins = self.origin(folder)
            with mock.patch.object(ui, "PINS", pins), mock.patch.object(ui, "REMOTE", remote), \
                    mock.patch.dict(os.environ, CT_UI_CACHE=str(Path(folder) / "cache")), contextlib.redirect_stderr(io.StringIO()):
                path = ui.cached("era")
                ui.download("era", path)
                (path / ".git/HEAD").rename(path / ".git/HEAD.gone")
                with self.assertRaisesRegex(ValueError, "cannot use the copy at .* Delete the folder"):
                    ui.download("era", path)

    def test_a_new_pin_replaces_a_saved_path_into_the_cache(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stderr(io.StringIO()) as err, \
                contextlib.redirect_stdout(io.StringIO()) as out, mock.patch.object(ui, "ROOT", Path(folder) / "root"), \
                mock.patch.object(ui, "download") as download, mock.patch.object(ui.cov, "probe", return_value={}), \
                mock.patch.object(ui.cov, "inventory_names", return_value=set()), mock.patch.object(ui.cov, "verified_loads", return_value={}), \
                mock.patch.object(ui, "require_source", return_value="ok"):
            census = ui.ROOT / "tools/clients"
            census.mkdir(parents=True)
            (census / "era.json").write_text('{"build": "b"}')
            cache = Path(folder).resolve() / "cache"
            old = cache / "era-000000000000"
            for name in ("era-000000000000", "era-verification.md", "era-notes-abc"):
                (cache / name).mkdir(parents=True)
            with mock.patch.dict(os.environ, CT_UI_CACHE=str(cache), CT_UI_SOURCE_ERA=str(old)):
                ui.prepare("era", ui.ROOT / "build", [])
                new = ui.cached("era")
            download.assert_called_once_with("era", new)
            self.assertIn(f"CT_UI_SOURCE_ERA={new}", out.getvalue())
            self.assertIn("CT_UI_SOURCE_ERA names another version", err.getvalue())
            self.assertIn(f"{old} is another version", err.getvalue())
            self.assertNotIn("verification", err.getvalue())
            self.assertNotIn("notes", err.getvalue())

    def test_a_git_hook_s_repository_is_never_changed(self):
        with tempfile.TemporaryDirectory() as folder:
            remote, pins = self.origin(folder)
            own = Path(folder) / "own"
            own.mkdir()
            ui.git(own, "init", "-q")
            before = (own / ".git/config").read_text()
            with mock.patch.object(ui, "PINS", pins), mock.patch.object(ui, "REMOTE", remote), contextlib.redirect_stderr(io.StringIO()), \
                    mock.patch.dict(os.environ, CT_UI_CACHE=str(Path(folder) / "cache"), GIT_DIR=str(own / ".git")):
                ui.download("era", ui.cached("era"))
            self.assertEqual((own / ".git/config").read_text(), before)

    @unittest.skipUnless(os.name == "posix", "flock")
    def test_a_file_system_without_locks_fails_instead_of_waiting(self):
        import fcntl
        with tempfile.TemporaryDirectory() as folder, mock.patch.dict(os.environ, CT_UI_CACHE=folder), \
                mock.patch.object(fcntl, "flock", side_effect=OSError(errno.ENOTSUP, "not supported")):
            with self.assertRaisesRegex(ValueError, "Set CT_UI_CACHE to another folder"):
                ui.download("era", ui.cached("era"))

    def test_a_cache_folder_that_cannot_be_written_names_the_setting(self):
        with tempfile.TemporaryDirectory() as folder:
            (Path(folder) / "file").write_text("")
            with mock.patch.dict(os.environ, CT_UI_CACHE=str(Path(folder) / "file")), self.assertRaisesRegex(ValueError, "Set CT_UI_CACHE to another folder"):
                ui.download("era", ui.cached("era"))

    def test_ct_setup_prepares_the_named_client_and_reports_a_failure(self):
        import ct
        for args, clients in ((["--ui-source"], ["era", "forever"]), (["--ui-source", "era"], ["era"])):
            with mock.patch.object(ui, "prepare") as prepare:
                self.assertEqual(ct.main(["setup", *args]), 0)
            self.assertEqual([call.args[0] for call in prepare.call_args_list], clients)
        with mock.patch.object(ui, "prepare", side_effect=ValueError("no network")), contextlib.redirect_stderr(io.StringIO()) as err:
            self.assertEqual(ct.main(["setup", "--ui-source"]), 2)
        self.assertIn("no network", err.getvalue())

    def test_checkout_never_repairs_existing_files(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(ui, "git") as git:
            git.side_effect = ["wrong", "pin", "wrong", "pin", "build", " M file.lua"]
            for message in ("commit", "build", "modified"):
                with self.assertRaisesRegex(ValueError, message):
                    ui.checkout(Path(folder), "pin", "build")
            self.assertFalse(any(call.args[1] == "fetch" for call in git.call_args_list))

    @unittest.skipUnless(os.name == "posix", "make")
    def test_required_source_run_fails_without_the_sources(self):
        env = {k: v for k, v in os.environ.items() if not k.startswith("CT_UI_SOURCE_")}
        def make(*args):
            return subprocess.run(["make", "test-uisource", "CT_BUILT=1", "PY=" + sys.executable, *args],
                                  cwd=ui.ROOT, env=env, capture_output=True, text=True)
        optional, required = make(), make("REQUIRED=1")
        self.assertEqual(optional.returncode, 0, optional.stderr)
        self.assertIn("skip:", optional.stdout)
        self.assertNotEqual(required.returncode, 0)
        self.assertRegex(required.stderr, "(?m)^ERROR: CT_UI_SOURCE_ERA: expected an existing pinned UI source checkout")
        self.assertNotIn("skip:", required.stdout)

    def test_a_slow_event_step_fails_by_name(self):
        slow = subprocess.TimeoutExpired("luajit", 5)
        with mock.patch.dict(os.environ, CT_TIME_LIMIT="5"), \
                mock.patch.object(ui.cov.subprocess, "run", side_effect=slow) as run:
            with self.assertRaisesRegex(ValueError, "^tools/coverage_events.lua 16001 took more than the limit of 5 seconds"):
                ui.cov.event_rows({"interface": 16001})
        self.assertEqual(run.call_args.kwargs["timeout"], 5)

    def test_scheduled_run_requires_sources_keeps_them_private_and_reports_every_job(self):
        import yaml
        text = (ui.ROOT / ".github/workflows/ui-source.yml").read_text(encoding="utf-8")
        flow = yaml.safe_load(text)
        jobs = flow["jobs"]
        self.assertIn("schedule", flow.get("on", flow.get(True)))
        for step in (s for job in jobs.values() for s in job["steps"]):  # Blizzard's code never leaves the job
            self.assertNotRegex(step.get("uses", ""), "cache|upload")
        shards = jobs["tests"]["strategy"]["matrix"]["shard"]
        self.assertEqual(shards, [f"{i + 1}/{len(shards)}" for i in range(len(shards))])
        self.assertIn("make test-uisource REQUIRED=1 SHARD=${{ matrix.shard }}", [s.get("run") for s in jobs["tests"]["steps"]])
        inventory = [s.get("run") for s in jobs["inventory"]["steps"]]
        self.assertLess(inventory.index("make build-toolkit"), inventory.index(".venv/bin/python tools/ui_source.py --toolkit build/CheckThat-toolkit-*.zip"))
        report = jobs["report"]
        self.assertEqual(report["steps"][-1]["env"]["REPORT_JOBS"].split(), ["tests", "inventory"])
        self.assertCountEqual(report["needs"], ["changed", "tests", "inventory"])
        self.assertIn("github.event_name == 'schedule'", report["if"])
        self.assertEqual([n for n, job in jobs.items() if "write" in job.get("permissions", {}).values()], ["report"])

    def test_empty_source_cannot_pass_as_real_coverage(self):
        with self.assertRaisesRegex(ValueError, "Blizzard"):
            ui.require_source("era", {("api", "GetTime"): ("modeled", "clock")})

    def test_verified_pins_requires_two_complete_local_checkouts(self):
        with tempfile.TemporaryDirectory() as tmp, mock.patch.object(ui, "ROOT", Path(tmp)), \
                mock.patch.dict(ui.os.environ, {"CT_UI_SOURCE_ERA": "", "CT_UI_SOURCE_FOREVER": ""}):
            paths = {}
            pins = {}
            census = ui.ROOT / "tools/clients"
            census.mkdir(parents=True)
            for client, (folder, _) in ui.PINS.items():
                path = ui.ROOT / folder
                source = path / "Interface/AddOns/UI.lua"
                source.parent.mkdir(parents=True)
                source.write_text("return true\n")
                (path / "version.txt").write_text(client + "\n")
                (census / f"{client}.json").write_text(json.dumps({"build": client}))
                ui.git(path, "init", "-q")
                ui.git(path, "add", ".")
                ui.git(path, "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                       "-c", "commit.gpgsign=false", "commit", "-qm", "pin")
                pins[client] = folder, ui.git(path, "rev-parse", "HEAD")
                paths[f"CT_UI_SOURCE_{client.upper()}"] = str(path)

            with mock.patch.object(ui, "PINS", pins):
                for key in paths:
                    with self.subTest(key=key), mock.patch.dict(ui.os.environ, {k: v for k, v in paths.items() if k != key}):
                        with self.assertRaisesRegex(ValueError, key):
                            ui.verified_pins()
                        selected = [c for c in pins if "CT_UI_SOURCE_" + c.upper() != key]
                        self.assertEqual(ui.verified_pins(selected), {c: pins[c][1] for c in selected})
                with mock.patch.dict(ui.os.environ, paths):
                    self.assertEqual(ui.verified_pins(), {client: pin for client, (_, pin) in pins.items()})
                    path = Path(paths["CT_UI_SOURCE_FOREVER"])
                    with mock.patch.dict(ui.os.environ, CT_UI_SOURCE_FOREVER=paths["CT_UI_SOURCE_ERA"]):
                        with self.assertRaisesRegex(ValueError, "expected commit"):
                            ui.verified_pins()
                    (census / "forever.json").write_text('{"build": "wrong"}')
                    with self.assertRaisesRegex(ValueError, "expected census build"):
                        ui.verified_pins()
                    (census / "forever.json").write_text('{"build": "forever"}')
                    source = path / "Interface/AddOns/UI.lua"
                    source.unlink()
                    with self.assertRaisesRegex(ValueError, "modified"):
                        ui.verified_pins()
                    ui.git(path, "update-index", "--skip-worktree", "Interface/AddOns/UI.lua")
                    with self.assertRaisesRegex(ValueError, "incomplete"):
                        ui.verified_pins()
                    ui.git(path, "update-index", "--no-skip-worktree", "Interface/AddOns/UI.lua")
                    ui.git(path, "rm", "--cached", "-f", "Interface/AddOns/UI.lua")
                    ui.git(path, "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                           "-c", "commit.gpgsign=false", "commit", "-qm", "empty")
                    pins["forever"] = path.name, ui.git(path, "rev-parse", "HEAD")
                    with self.assertRaisesRegex(ValueError, "no Blizzard UI Lua"):
                        ui.verified_pins()
                    with mock.patch.dict(ui.os.environ, CT_UI_SOURCE_FOREVER=str(path / "missing")):
                        with self.assertRaisesRegex(ValueError, "CT_UI_SOURCE_FOREVER"):
                            ui.verified_pins()
                    with mock.patch.dict(ui.os.environ, CT_UI_SOURCE_FOREVER=str(ui.ROOT)):
                        with self.assertRaisesRegex(ValueError, "CT_UI_SOURCE_FOREVER"):
                            ui.verified_pins()

    @mock.patch.dict(ui.os.environ, CT_UI_SOURCE_ERA="")
    def test_load_on_demand_requires_a_matching_exercised_provider(self):
        key = ("api", "MacroFrame_SaveMacro")
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(ui.subprocess, "check_output") as run:
            root = Path(folder)
            source = root / "Interface/AddOns"
            source.mkdir(parents=True)
            with (root / "era-inventory.csv").open("w") as stream:
                stream.write("category,name,class,source,deferredBy\napi,MacroFrame_SaveMacro,defaulted,blizzard-ui (nothing),\n")
            (source / "A.lua").write_text("function MacroFrame_SaveMacro() end")
            self.assertEqual(ui.cov.verified_loads("forever", root, {key}), {})
            self.assertEqual(ui.cov.verified_loads("era", root, {("api", "Other")}), {})
            run.assert_not_called()
            run.return_value = "tests passed"
            with self.assertRaisesRegex(ValueError, "MacroFrame_SaveMacro"):
                ui.cov.verified_loads("era", root, {key})
            run.return_value = "Blizzard_MacroUI\tMacroFrame_SaveMacro\tEditMacro\n"
            ui.report_calls(root, "era", source, {"A.lua": "loaded"})
            self.assertEqual(run.call_args.kwargs["env"]["CT_UI_SOURCE_ERA"], str(root))
            with (root / "era-gap-evidence.csv").open() as stream:
                row, = csv.DictReader(stream)
            self.assertEqual(row["source"], "blizzard-ui (nothing)")
            self.assertEqual(row["verifiedAfterLoad"], "Blizzard_MacroUI -> EditMacro")
            rows = {key: ("defaulted", "blizzard-ui (nothing)"), ("api", "Other"): ("modeled", "Blizzard UI Lua")}
            with mock.patch.object(ui, "checkout"), mock.patch.object(ui.cov, "probe", return_value=rows), \
                    mock.patch.dict(os.environ, CT_UI_CACHE=str(root / "cache")), mock.patch("builtins.print") as output:
                ui.prepare("era", root, [key[1]])
            output.assert_any_call("api MacroFrame_SaveMacro: defaulted (blizzard-ui (nothing))")
            output.assert_any_call("api MacroFrame_SaveMacro after load: Blizzard_MacroUI -> EditMacro")

    def test_author_preparation_reuses_configured_checkout_without_downloading(self):
        for client in ui.PINS:
            key = "CT_UI_SOURCE_" + client.upper()
            with self.subTest(client=client), tempfile.TemporaryDirectory() as tmp, \
                    mock.patch.dict(ui.os.environ, {key: "", "CT_ENV": str(Path(tmp) / "source.env")}), \
                    mock.patch("sys.argv", ["ui_source.py", "--prepare", client]), \
                    mock.patch.object(ui, "checkout") as download, mock.patch.object(ui, "verify_checkout") as verify, \
                    mock.patch.object(ui.cov, "probe", return_value={("api", "Accumulate"): ("modeled", "Blizzard UI Lua")}) as probe, \
                    mock.patch("builtins.print") as output:
                del ui.os.environ[key]
                path = Path(tmp).resolve() / "local UI"
                (path / ".git").mkdir(parents=True)
                Path(tmp, "source.env").write_text(f'{key}="{path}"\n')
                self.assertEqual(ui.main(), 0)
                download.assert_not_called()
                verify.assert_called_once_with(path, ui.PINS[client][1], mock.ANY)
                self.assertEqual(probe.call_args.kwargs["env"][key], str(path))
                output.assert_any_call(f"{key}={path}")
                ui.os.environ[key] = str(path / "missing")
                with self.assertRaisesRegex(ValueError, key):
                    ui.main()
                download.assert_not_called()
                probe.assert_called_once()

    @mock.patch.dict(ui.os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER="")
    def test_author_preparation_checks_only_requested_pin_and_actual_providers(self):
        for client, (folder, pin) in ui.PINS.items():
            with self.subTest(client=client), tempfile.TemporaryDirectory() as tmp, \
                    mock.patch.object(ui, "checkout") as checkout, mock.patch.object(ui.cov, "probe") as probe, \
                    mock.patch.dict(os.environ, CT_UI_CACHE=str(Path(tmp) / "cache")), contextlib.redirect_stderr(io.StringIO()):
                Path(tmp, folder).mkdir()  # the copy of a source checkout comes first
                probe.side_effect = subprocess.CalledProcessError(1, "luajit")
                with self.assertRaisesRegex(ValueError, "LuaJIT could not check the code"):
                    ui.prepare(client, Path(tmp), [])
                probe.side_effect = FileNotFoundError("luajit")
                with self.assertRaisesRegex(ValueError, "LuaJIT is not installed"):
                    ui.prepare(client, Path(tmp), [])
                checkout.reset_mock()
                probe.side_effect = None
                probe.return_value = {("api", "GetTime"): ("modeled", "clock")}
                with self.assertRaisesRegex(ValueError, "no Blizzard"):
                    ui.prepare(client, Path(tmp), [])
                checkout.assert_called_once_with(Path(tmp) / folder, pin, mock.ANY)
                self.assertEqual(probe.call_args.kwargs["env"]["CT_UI_SOURCE_" + client.upper()], str(Path(tmp) / folder))
                probe.return_value[("api", "Accumulate")] = ("modeled", "Blizzard UI Lua")
                with mock.patch("builtins.print") as output:
                    ui.prepare(client, Path(tmp), ["Accumulate", "GetTime", "UnknownHelper"])
                lines = str(output.call_args_list)
                for text in ("Accumulate", "Blizzard UI Lua", "GetTime", "clock", "UnknownHelper", "unclassified"):
                    self.assertIn(text, lines)
