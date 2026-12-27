"""Guarded addon reads must stay traceable through the handoff and its controls."""
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(__file__))
import ct
import corpus_scan
import verify_addon as verify


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class ExpectedAbsence(unittest.TestCase):
    parallel_methods = True

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.folder = self.root / "Reader"
        self.tests = self.folder / "tests"
        self.tests.mkdir(parents=True)
        for client, suffix, interface in (("era", "Vanilla", 11507), ("forever", "Camelot", 16001)):
            (self.folder / ("Reader_" + suffix + ".toc")).write_text(
                f"## Interface: {interface}\n## OptionalDeps: OptionalBags\nCore.lua\n")
        self.core = self.folder / "Core.lua"
        self.core.write_text("local _, ns = ...; ns.mode = OptionalBags and 'provider' or 'stock'\n")
        self.test = self.tests / "test_bags.lua"
        self.test.write_text("""local ct = ...
ct.test("bags", { scenario="bags" }, function(ctx)
    ctx.eq(ctx.ns.mode, "stock", "uses stock")
end)
""")
        self.manifest = self.tests / "scenarios.json"

    def required(self, name="OptionalBags"):
        return {"era": {"bags": {"checks": ["uses stock"], "expectedAbsent": {name: "uses stock"}}}}

    def run_case(self, name="OptionalBags", **kwargs):
        required = self.required(name)
        self.manifest.write_text(json.dumps(required))
        got = ct.addon_tests(str(self.folder), client="era", check_scenarios=ct.scenario_requirements(str(self.manifest)), **kwargs)
        return ct.confidence_report(got)["era"], ct.scenario_report(got, required)[0], got

    def test_declared_fallback_retains_the_raw_read_and_supports_a_matching_control(self):
        conf, case, got = self.run_case()
        self.assertEqual(conf["level"], "HIGH", conf)
        self.assertEqual(conf["nilReads"], ["OptionalBags"])
        self.assertEqual(conf["expectedAbsent"], ["OptionalBags"])
        self.assertEqual(case["expectedAbsent"], {"OptionalBags": "uses stock"})
        self.assertTrue(verify.supported_trace(case.get("fidelity", {})))
        self.assertEqual(ct.test_json(got)["nilReads"]["era"]["names"], ["OptionalBags"])
        self.core.write_text("local _, ns = ...; ns.mode = OptionalBags and 'provider' or 'broken'\n")
        conf, case, got = self.run_case()
        self.assertEqual(conf["level"], "LOW")
        self.assertEqual(corpus_scan.verdict("verified", got["results"], "bags",
                                           "uses stock: expected stock, got broken"), "detected")

    def test_an_embedded_library_that_makes_itself_is_explained(self):
        for lines, level in (("OwnLib = OwnLib or {}", "HIGH"),
                             ("local _ = OwnLib", "PARTIAL"),
                             ("local _ = OwnLib; function ns.later() OwnLib = {} end", "PARTIAL")):
            with self.subTest(lines=lines):
                self.core.write_text("local _, ns = ...; ns.mode = 'stock'; " + lines + "\n")
                conf = ct.confidence_report(ct.addon_tests(str(self.folder), client="era"))["era"]
                self.assertEqual(conf["nilReads"], ["OwnLib"])
                self.assertEqual(conf["level"], level, conf)
                self.assertEqual(conf["freshSavedReads"], ["OwnLib"] if level == "HIGH" else [])

    def test_unknown_present_installed_and_unobserved_probes_stay_conditional(self):
        for name, setup in (("OptionalBagz", "local _ = OptionalBagz"),
                            ("CreateFrame", "local _ = CreateFrame"),
                            ("OptionalBags", "local _ = 1"),
                            ("OptionalBags", "local _ = OptionalBags; OptionalBags = false"),
                            ("OptionalBags", "local _ = OptionalBags; OptionalBags = {}")):
            with self.subTest(setup=setup):
                self.core.write_text("local _, ns = ...; ns.mode = 'stock'; " + setup)
                conf, case, _ = self.run_case(name)
                self.assertEqual(conf["level"], "PARTIAL", conf)
                self.assertFalse(verify.supported_trace(case.get("fidelity", {})))
        sibling = self.root / "OptionalBags"
        sibling.mkdir()
        (sibling / "OptionalBags.toc").write_text("## Interface: 11507\n")
        self.core.write_text("local _, ns = ...; ns.mode = OptionalBags or 'stock'")
        self.assertEqual(self.run_case(optional_deps=False)[0]["level"], "PARTIAL")

    def test_other_client_symbol_and_legacy_shape(self):
        self.core.write_text("local _, ns = ...; ns.mode = C_SkillInfo and 'provider' or 'stock'")
        conf, _, _ = self.run_case("C_SkillInfo")
        self.assertEqual(conf["level"], "HIGH", conf)
        legacy = {"era": {"bags": ["uses stock"]}}
        got = ct.addon_tests(str(self.folder), client="era", check_scenarios=legacy)
        self.assertEqual(ct.confidence_report(got)["era"]["level"], "PARTIAL")
        self.core.write_text("local _, ns = ...; ns.mode = C_SkillInfo and 'stock' or 'other'")
        required = {"forever": self.required("C_SkillInfo")["era"]}
        got = ct.addon_tests(str(self.folder), client="forever", check_scenarios=required)
        self.assertEqual(ct.confidence_report(got)["forever"]["level"], "PARTIAL")

    def test_check_before_probe_or_omitted_is_insufficient(self):
        self.core.write_text("local _, ns = ...; function ns.test() return OptionalBags end")
        for body in ('ctx.eq(true,true,"uses stock"); ctx.ns.test()', 'ctx.ns.test()',
                     'ctx.ns.test(); pcall(ctx.eq,1,2,"uses stock"); ctx.eq(1,1,"uses stock")'):
            self.test.write_text('local ct=...; ct.test("bags",{scenario="bags"},function(ctx) ' + body + ' end)')
            conf, case, _ = self.run_case()
            self.assertEqual(conf["level"], "PARTIAL", conf)
            self.assertFalse(verify.supported_trace(case.get("fidelity", {})))

    def test_a_second_unexplained_read_wins_within_or_across_files(self):
        line = 'ct.test("unscoped", function(ctx) ctx.eq(ctx.ns.mode, "stock") end)'
        original = self.test.read_text()
        for other in (self.test, self.tests / "test_other.lua"):
            self.test.write_text(original)
            other.write_text((original if other == self.test else "local ct=...\n") + line)
            conf, case, _ = self.run_case()
            self.assertEqual(conf["level"], "PARTIAL")
            self.assertTrue(verify.supported_trace(case.get("fidelity", {})))

    def proven(self, client, name):
        self.core.write_text(f"local _, ns = ...; ns.mode = {name} and 'provider' or 'stock'")
        required = {client: self.required(name)["era"]}
        got = ct.addon_tests(str(self.folder), client=client, check_scenarios=required)
        return ct.confidence_report(got)[client]["level"] == "HIGH"

    def test_names_that_a_client_never_has(self):
        for client, name, want in (
                ("era", "GetContainerItemInfo", True), ("forever", "GetContainerItemInfo", True),   # only in C_Container
                ("era", "GetContainerItemInfos", False),
                ("era", "AuctionHouseFrame", True),       # its TOC does not allow Classic Era
                ("era", "AuctionHuoseFrame", False),
                ("era", "AuctionFrameTab4", True), ("era", "AuctionFrameTab3", False),
                ("forever", "AuctionHouseFrameTab4", True), ("forever", "AuctionHouseFrameTab3", False),
                ("forever", "AuctionHuoseFrameTab4", False), ("forever", "AuctionHouseFrameTab04", False)):
            with self.subTest(client=client, name=name):
                self.assertEqual(self.proven(client, name), want)

    def test_window_that_loads_on_demand_is_not_absent(self):
        for client, name in (("era", "AuctionFrame"), ("forever", "AuctionHouseFrame")):
            rule = ct.absence_rules({client: {"a": {"checks": ["x"], "expectedAbsent": {name: "x"}}}})[client]["a"][name]
            self.assertTrue(rule.get("present") or rule.get("provider") == name, rule)

    def test_data_of_another_build_proves_no_window(self):
        path = Path(ct.ROOT) / "tools/clients/absent-names.json"
        old = json.loads(path.read_text())
        old["clients"]["era"]["build"] = "1.15.8.1"
        shutil.copytree(path.parent, self.root / "tools/clients")
        (self.root / "tools/clients/absent-names.json").write_text(json.dumps(old))
        with mock.patch.object(ct, "ROOT", str(self.root)):
            rules = ct.absence_rules({"era": {"a": {"checks": ["x"], "expectedAbsent": {"AuctionHouseFrame": "x", "GetContainerItemInfo": "x"}}}})
        self.assertEqual(rules["era"]["a"]["AuctionHouseFrame"].get("provider"), "AuctionHouseFrame")
        self.assertNotIn("provider", rules["era"]["a"]["GetContainerItemInfo"])

    def test_provider_with_another_global_name(self):
        def level(name="Bags_Data", provider="OptionalBags", read="Bags_Data"):
            self.core.write_text(f"local _, ns = ...; ns.mode = {read} and 'provider' or 'stock'")
            required = {"era": {"bags": {"checks": ["uses stock"], "expectedAbsent": {name: {"check": "uses stock", "provider": provider}}}}}
            self.manifest.write_text(json.dumps(required))
            got = ct.addon_tests(str(self.folder), client="era", check_scenarios=ct.scenario_requirements(str(self.manifest)))
            case = ct.scenario_report(got, required)[0]
            return ct.confidence_report(got)["era"]["level"], case.get("expectedAbsent")
        self.assertEqual(level(), ("HIGH", {"Bags_Data": "uses stock"}))
        self.assertEqual(level(name="Bags_Dtaa")[0], "PARTIAL")                       # the addon reads another name
        self.assertEqual(level(provider="OtherBags")[0], "PARTIAL")                   # not in OptionalDeps
        self.assertEqual(level(name="CreateFrame", read="CreateFrame and nil")[0], "PARTIAL")   # the client has it
        claim = {"era": {"a": {"checks": ["x"], "expectedAbsent": {"CreateFrame": {"check": "x", "provider": "OptionalBags"}}}}}
        self.assertTrue(ct.absence_rules(claim)["era"]["a"]["CreateFrame"].get("present"))
        sibling = self.root / "OptionalBags"
        sibling.mkdir()
        (sibling / "OptionalBags.toc").write_text("## Interface: 11507\n")
        self.assertEqual(level()[0], "PARTIAL")                                       # installed

    def test_reject_invalid_manifest(self):
        for bad in ([], {}, {"not.a.global": "uses stock"}, {"X": "no check"}, {"X": []}, {"X": {"check": "uses stock"}},
                    {"X": {"check": "no check", "provider": "A"}}, {"X": {"check": "uses stock", "provider": ""}},
                    {"X": {"check": "uses stock", "provider": "A", "other": 1}}):
            template = self.required()
            template["era"]["bags"]["expectedAbsent"] = bad
            self.manifest.write_text(json.dumps(template))
            with self.assertRaisesRegex(ValueError, "expectedAbsent"):
                ct.scenario_requirements(str(self.manifest))

    def test_present_before_reload_invalidates_the_declaration(self):
        self.test.write_text("""local ct=...
ct.test("bags", {scenario="bags"}, function(ctx)
    OptionalBags = {}
    ctx.reload()
    ctx.eq(ctx.ns.mode,"stock","uses stock")
end)
""")
        conf, case, _ = self.run_case()
        self.assertEqual(conf["level"], "PARTIAL", conf)
        self.assertEqual(case["fidelity"]["unverifiedAbsences"], ["OptionalBags"])

    def test_cli_keeps_events_and_names_the_tested_fallback(self):
        required = self.required()
        required["era"]["bags"]["eventSequence"] = ["BAG_UPDATE"]
        self.manifest.write_text(json.dumps(required))
        self.core.write_text(self.core.read_text() + """
local f=CreateFrame("Frame")
f:RegisterEvent("BAG_UPDATE")
f:SetScript("OnEvent", function() ns.called=true end)
""")
        self.test.write_text(self.test.read_text().replace("ctx.eq(ctx.ns.mode",
                             'ctx.fire("BAG_UPDATE",0); ctx.eq(ctx.ns.called,true); ctx.eq(ctx.ns.mode'))
        dest = self.root / "results.json"
        args = ["test", str(self.folder), "--client", "era", "--require-scenarios", str(self.manifest),
                "--format", "json", "--confidence", "--out", str(dest)]
        self.assertEqual(ct.main(args), 0, dest.read_text())
        report = json.loads(dest.read_text())
        self.assertEqual(report["format"], 11)
        self.assertEqual(report["scenarios"][0]["matchedEvents"], ["BAG_UPDATE"])
        self.assertEqual(report["confidence"]["era"]["expectedAbsent"], ["OptionalBags"])
        self.assertEqual(report["nilReads"]["era"]["names"], ["OptionalBags"])

    def test_only_same_plan_and_client_can_share_evidence_with_an_offline_block(self):
        self.test.write_text(self.test.read_text().replace('scenario="bags"', 'scenario="bags",predicts={"hello.bags"}'))
        _, case, got = self.run_case()
        plan = ct.load_yaml(Path(ct.ROOT) / "examples/HelloCT/plans/hello.yaml")
        plan["addon"] = "Reader"
        path = "Reader/Reader_Vanilla.toc"
        plan["offline"] = dict(level=9, toc=path, tocs=dict(era=path), steps=[dict(wait=1)])
        tocs = {"era": ct.addon_tocs(str(self.folder))["era"]}
        def level():
            block = verify.verify_blocks(plan, str(self.root), None, tocs, 1, got=got, cases=[case])["era"]
            self.assertEqual(block["confidence"]["nilReads"], ["OptionalBags"])
            return block["confidence"]["level"]
        self.assertEqual(level(), "HIGH")
        got["results"][0]["predicts"] = ["a.different.card"]
        self.assertEqual(level(), "PARTIAL")
        got["results"][0]["predicts"] = ["hello.bags"]
        got["builds"]["era"] = "stale"
        self.assertEqual(level(), "PARTIAL")
