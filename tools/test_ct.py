import contextlib, glob, io, json, os, re, shutil, subprocess, sys, tempfile, time, unittest, unittest.mock, zipfile, zlib
from pathlib import Path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ct
import hermetic


_leave = []


def setUpModule():
    _leave.append(hermetic.enter())   # no ~/.checkthat.env, CT_UI_SOURCE_* or CT_WOW from the developer's machine


def tearDownModule():
    while _leave:
        _leave.pop()()


ROOT = ct.ROOT


def good():
    return {"ct": 1, "addon": "KeepThat", "title": "t",
            "logs": {"debug": {"global": "G", "path": "log", "format": "strings"}},
            "requirements": {"r": {"text": "r"}},
            "macros": [{"id": "m", "text": "/kt debug on\n/reload"}],
            "sections": [{"id": "s", "title": "S", "requires": ["r"], "setup": "Do this.", "clients": ["classic-era"], "steps": [
                {"id": "a.1", "title": "A", "action": {"kind": "secure-macro", "macro": "m"}, "expect": "e",
                 "verify": ["player", "assertions"], "assertions": [{"kind": "log", "source": "debug", "contains": "x"}]},
                {"id": "a.2", "title": "B", "setup": "Own.", "action": {"kind": "manual", "text": "t"}, "expect": "e", "verify": ["player"]}]}]}


class Validate(unittest.TestCase):
    def test_result_pause_is_optional_and_needs_no_revision(self):
        for value, ok in ((0, True), (0.5, True), (3, True), (4, False), (-1, False), ("0", False)):
            plan = dict(good(), resultPause=value)
            self.assertEqual(ct.validate(plan) == [], ok, value)
            self.assertEqual(ct.plan_needs(plan), ct.plan_needs(good()))   # an older CheckThat reads the plan and pauses as always

    def test_good(self):
        self.assertEqual(ct.validate(good()), [])

    def test_within_needs_a_whole_number_after_the_first_item(self):
        def errors(items):
            p = good()
            p["sections"][0]["steps"][0]["assertions"] = [{"kind": "log-sequence", "source": "debug", "sequence": items}]
            return ct.validate(p)
        self.assertEqual(errors([{"contains": "a"}, {"contains": "b", "within": 2}]), [])
        self.assertTrue(any("the first sequence item has no earlier line, so within does not apply" in e
                            for e in errors([{"contains": "a", "within": 2}, {"contains": "b"}])))
        for wrong in (0, 1.5, 601, "2"):
            self.assertTrue(errors([{"contains": "a"}, {"contains": "b", "within": wrong}]), wrong)
        self.assertEqual(ct.plan_needs(good()), (1, None))
        p = good()
        p["sections"][0]["steps"][0]["assertions"] = [{"kind": "log-sequence", "source": "debug",
                                                       "sequence": [{"contains": "a"}, {"contains": "b", "within": 2}]}]
        self.assertEqual(ct.plan_needs(p), (3, "within"), "compile writes needs: 3 for within")

    def test_the_bind_location_and_in_combat_probes_need_revision_4(self):
        for probe in ("bind-location", "in-combat"):
            p = good()
            p["sections"][0]["steps"][0]["assertions"] = [{"kind": "state", "probe": probe, "op": "exists"}]
            self.assertEqual(ct.validate(p), [], probe)
            self.assertEqual(ct.plan_needs(p), (4, "the bind-location or in-combat probe"), probe)

    def test_capture_is_a_name_on_a_pattern_check_read_only_by_a_later_step(self):
        def errors(first, second):
            p = good()
            s = p["sections"][0]["steps"]
            s[0]["assertions"], s[1]["verify"], s[1]["assertions"] = [first], ["player", "assertions"], [second]
            return ct.validate(p)
        cap = {"kind": "log", "source": "debug", "pattern": "npc (%d+)", "capture": "npc"}
        use = {"kind": "log", "source": "debug", "contains": "npc {npc}"}
        self.assertEqual(errors(cap, use), [])
        p = good(); p["sections"][0]["steps"][0]["assertions"] = [cap]
        self.assertEqual(ct.plan_needs(p), (4, "capture"))
        self.assertEqual(errors({"kind": "log", "source": "debug", "contains": "{npc}"}, use), [], "a plan with no capture keeps its braces")
        self.assertTrue(any("reads {npc} before a step captures it" in e for e in errors(use, cap)))
        self.assertTrue(any("capture npc is named twice" in e for e in errors(cap, dict(cap, pattern="x {npc}"))))
        self.assertTrue(errors(dict(cap, capture="1npc"), use), "the schema refuses a bad name")
        self.assertTrue(any("capture needs a log check with a pattern" in e for e in errors(dict(cap, count={"min": 1}), use)))
        self.assertTrue(errors({"kind": "log", "source": "debug", "contains": "x", "capture": "npc"}, use))
        grow = "can be longer than 200 characters once filled"
        self.assertEqual(errors(cap, {"kind": "log", "source": "debug", "pattern": "^kept " + "x" * 30 + " {npc}$"}), [])
        self.assertTrue(any(grow in e for e in errors(cap, {"kind": "log", "source": "debug", "pattern": "^{npc} and {npc}$"})))
        self.assertTrue(any(grow in e for e in errors(cap, {"kind": "fact", "source": "debug", "addon": "A", "key": "k", "op": "matches", "value": "{npc}{npc}"})))
        self.assertEqual(errors(cap, {"kind": "log", "source": "debug", "contains": "{npc} and {npc}"}), [])
        wide = 197 - 2 * ct.CAPTURE_LEN   # 200 characters once filled, but each é is two bytes, as the game counts (#347)
        self.assertTrue(any(grow in e for e in errors(cap, {"kind": "log", "source": "debug", "pattern": "^" + "é" * wide + " {npc}$"})))
        self.assertEqual(errors(cap, {"kind": "log", "source": "debug", "pattern": "^" + "e" * wide + " {npc}$"}), [], "200 bytes is the limit, not over it")
        plan_lua = Path(ROOT, "CheckThat", "Model", "Plan.lua").read_text(encoding="utf-8")
        self.assertEqual(ct.CAPTURE_LEN, int(re.search(r"Plan\.CAPTURE_LEN = (\d+)", plan_lua).group(1)))

    def test_the_state_probe_id_and_bag_have_the_bounds_the_game_reads(self):
        def errors(extra):
            p = good()
            p["sections"][0]["steps"][0]["assertions"] = [dict({"kind": "state", "op": "ge", "value": 1}, **extra)]
            return ct.validate(p)
        self.assertEqual(errors({"probe": "bag-free-slots", "bag": 4}), [])
        self.assertEqual(errors({"probe": "item-count", "id": 6948}), [])
        for bad in ({"probe": "bag-free-slots", "bag": -1}, {"probe": "bag-free-slots", "bag": 5}, {"probe": "item-count", "id": 1.5}, {"probe": "item-count", "id": -3}):
            self.assertTrue(errors(bad), bad)

    def test_unknown_field(self):
        p = good(); p["sections"][0]["steps"][0]["bogus"] = 1
        self.assertTrue(ct.validate(p))

    def test_duplicate_id(self):
        p = good(); p["sections"][0]["steps"][1]["id"] = "a.1"
        self.assertTrue(any("duplicate" in e for e in ct.validate(p)))

    def test_unknown_action(self):
        p = good(); p["sections"][0]["steps"][1]["action"]["kind"] = "cast"
        self.assertTrue(ct.validate(p))

    def test_unresolved_requirement(self):
        p = good(); p["sections"][0]["requires"] = ["zzz"]
        self.assertTrue(any("unresolved" in e for e in ct.validate(p)))

    def test_macro_must_be_allowed(self):
        for bad in ("/run print(1)", "/cast x", "/ddt debug on", "/console scriptErrors 1\n/script x"):
            p = good(); p["macros"][0]["text"] = bad
            self.assertTrue(any("not allowed" in e for e in ct.validate(p)), bad)

    def test_screenshot_flag_must_be_boolean(self):
        p = good(); p["sections"][0]["steps"][1]["screenshot"] = True
        self.assertEqual(ct.validate(p), [])
        p["sections"][0]["steps"][1]["screenshot"] = "yes"
        self.assertTrue(ct.validate(p))

    def test_section_share_lands_on_last_step(self):
        p = good(); p["sections"][0]["share"] = "export"
        self.assertEqual(ct.validate(p), [])
        m = ct.merge_sections(p)
        self.assertEqual(m["sections"][0]["steps"][-1]["share"], "export")
        self.assertNotIn("share", m["sections"][0]["steps"][0])
        p["sections"][0]["share"] = "email"
        self.assertTrue(ct.validate(p))

    def test_runner_plans_allow_ct_and_checkthat_only(self):
        for cmd in ("/ct", "/checkthat"):
            p = good(); p["addon"] = "CheckThat"; p["macros"][0]["text"] = cmd + " debug on\n/reload"
            self.assertEqual(ct.validate(p), [], cmd)
        for cmd in ("/kt debug on", "/ct2 debug on"):
            p = good(); p["addon"] = "CheckThat"; p["macros"][0]["text"] = cmd
            self.assertTrue(ct.validate(p), cmd)

    def test_unknown_probe(self):
        p = good(); p["sections"][0]["steps"][0]["assertions"] = [{"kind": "state", "probe": "cast", "op": "eq"}]
        self.assertTrue(ct.validate(p))

    def auto(self):
        p = good(); st = p["sections"][0]["steps"][0]
        st["verify"] = ["assertions"]; st["auto"] = True
        return p, st

    def has(self, p, needle):
        errs = ct.validate(p)
        self.assertTrue(any(needle in e for e in errs), "%r not in %r" % (needle, errs))

    def test_auto_step_valid(self):
        p, st = self.auto()
        self.assertEqual(ct.validate(p), [])
        for n in (5, 30, 300):
            st["timeout"] = n
            self.assertEqual(ct.validate(p), [], n)

    def test_auto_step_needs_assertions_alone(self):
        p, st = self.auto(); st["verify"] = ["player", "assertions"]
        self.assertTrue(ct.validate(p))
        p, st = self.auto(); st["verify"] = ["reviewer"]; st["reviewer"] = "r"; del st["assertions"]
        self.assertTrue(ct.validate(p))

    def test_auto_step_needs_a_required_assertion(self):
        p, st = self.auto(); st["assertions"][0]["diagnostic"] = True
        self.assertTrue(ct.validate(p))

    def test_auto_step_with_a_check_that_something_did_not_happen_needs_a_timeout(self):
        for mut in (lambda a: a.update(absent=True), lambda a: a.update(count={"exactly": 2}), lambda a: a.update(count={"max": 2})):
            p, st = self.auto(); mut(st["assertions"][0])
            self.assertTrue(any("needs a timeout for a check that is judged at the end" in e for e in ct.validate(p)))
            st["timeout"] = 30
            self.assertEqual(ct.validate(p), [])
        p, st = self.auto(); st["assertions"][0]["count"] = {"min": 2}
        self.assertEqual(ct.validate(p), [], "a lower bound needs no timeout")

    def test_timeout_range_and_auto_only(self):
        for n in (3, 4, 301, 600, 7.5, -1, "30"):
            p, st = self.auto(); st["timeout"] = n
            self.assertTrue(ct.validate(p), n)
        p = good(); p["sections"][0]["steps"][0]["timeout"] = 30
        self.assertTrue(ct.validate(p))

    def test_schema_alone_rejects_the_cross_field_auto_rules(self):
        import jsonschema
        with open(ct.SCHEMA, encoding="utf-8") as f:
            v = jsonschema.Draft202012Validator(json.load(f))
        def errs(mut):
            p, st = self.auto(); mut(st)
            return list(v.iter_errors(p))
        self.assertEqual(errs(lambda st: None), [])
        self.assertTrue(errs(lambda st: st.update(auto=False, timeout=30)), "timeout without auto")
        self.assertTrue(errs(lambda st: st.update(verify=["player", "assertions"])), "auto with player")
        self.assertTrue(errs(lambda st: st.update(verify=["reviewer"], reviewer="r")), "auto without assertions")
        self.assertTrue(errs(lambda st: st.update(auto=False, action={"kind": "wait-event"})), "wait-event without auto")
        self.assertTrue(errs(lambda st: st["assertions"][0].update(diagnostic=True)), "only diagnostic assertions")
        self.assertEqual(errs(lambda st: st["assertions"][0].update(absent=True)), [], "the schema leaves the timeout rule to the tool")
        def with_diagnostic_absence(st):
            st["assertions"].append({"kind": "log", "source": "debug", "contains": "y", "absent": True, "diagnostic": True})
        self.assertEqual(errs(with_diagnostic_absence), [], "a diagnostic absence check beside a required one is fine")

    def test_wait_event_needs_auto(self):
        p = good(); p["sections"][0]["steps"][0]["action"] = {"kind": "wait-event", "text": "t"}
        self.assertTrue(ct.validate(p))
        p, st = self.auto(); st["action"] = {"kind": "wait-event", "text": "t"}
        self.assertEqual(ct.validate(p), [])


class Compile(unittest.TestCase):
    def compile_out(self, plan):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        src, out = os.path.join(d, "p.yaml"), os.path.join(d, "p.ct")
        with open(src, "w") as f: json.dump(plan, f)
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            code = ct.main(["compile", src, "-o", out])
        return code, (Path(out).read_text(encoding="utf-8").strip() if code == 0 else err.getvalue())

    def test_the_new_state_probes_compile_to_needs_3_and_the_old_ones_do_not(self):
        probes = {"money": {}, "bag-free-slots": {}, "item-count": {"id": 6948}, "frame-text": {"name": "MyAddonFrame"}}
        for probe, extra in probes.items():
            p = good()
            p["sections"][0]["steps"][0]["assertions"] = [dict({"kind": "state", "probe": probe, "op": "exists"}, **extra)]
            code, s = self.compile_out(p)
            self.assertEqual(code, 0, s)
            self.assertEqual(ct.decode(s).get("needs"), 3, "%s is plan revision 3, so CheckThat 1.0.0 says it needs a newer CheckThat" % probe)
        p = good()
        p["sections"][0]["steps"][0]["assertions"] = [{"kind": "state", "probe": "addon-loaded", "name": "CheckThat", "op": "eq", "value": True}]
        code, s = self.compile_out(p)
        self.assertEqual(code, 0, s)
        self.assertNotIn("needs", ct.decode(s), "a probe of revision 1 compiles as before")

    def test_handoff_and_evidence_use_identical_plan_bytes(self):
        plan = ct.load_yaml(os.path.join(ROOT, "examples/RowCheck/plans/row.yaml"))
        code, handoff = self.compile_out(plan)
        self.assertEqual(code, 0, handoff)
        evidence = ct.merge_sections(plan)
        self.assertEqual(ct.decode(handoff)["needs"], 5)
        self.assertEqual(ct.encode(evidence), handoff)
        self.assertNotIn("needs", plan)

    def test_a_revision_1_plan_compiles_without_needs_so_its_string_does_not_change(self):
        code, s = self.compile_out(good())
        self.assertEqual(code, 0, s)
        self.assertNotIn("needs", ct.decode(s))
        self.assertEqual(s, ct.encode(ct.merge_sections(good())), "byte for byte the string of the tools before #245")

    def test_compile_writes_the_revision_a_newer_key_needs_and_validate_holds_the_plan_to_it(self):
        with unittest.mock.patch.object(ct, "PLAN_REV", 2), unittest.mock.patch.object(ct, "PLAN_NEEDS", [(2, "a step within", lambda p: any("within" in st for sec in p["sections"] for st in sec["steps"]))]):
            p = good()
            self.assertEqual(ct.plan_needs(p), (1, None))
            code, s = self.compile_out(p)
            self.assertNotIn("needs", ct.decode(s), "the rule does not match, so no stamp")
            uses = good(); uses["sections"][0]["steps"][0]["within"] = 2
            self.assertEqual(ct.plan_needs(uses), (2, "a step within"))
            low = dict(uses, needs=1)
            errs = ct.validate(low)
            self.assertTrue(any("uses a step within, which needs plan revision 2, but it says needs 1" in e for e in errs), errs)
        hi = dict(good(), needs=ct.PLAN_REV + 1)
        self.assertEqual(ct.validate(hi), ["needs: the plan needs plan revision %d; this ct.py reads up to %d: use newer tools" % (ct.PLAN_REV + 1, ct.PLAN_REV)])
        self.assertEqual(ct.validate(dict(good(), needs=1)), [], "needs 1 is valid")
        for bad in (0, True, "1", 1.5):
            self.assertTrue(ct.validate(dict(good(), needs=bad)), bad)

    def test_compile_stamps_needs_when_a_rule_matches(self):
        with unittest.mock.patch.object(ct, "PLAN_REV", 2), unittest.mock.patch.object(ct, "PLAN_NEEDS", [(2, "anything", lambda p: True)]), \
             unittest.mock.patch.object(ct, "validate", lambda plan, req=None: []):
            code, s = self.compile_out(good())
            self.assertEqual(code, 0, s)
            self.assertEqual(ct.decode(s)["needs"], 2)

    def test_a_plan_for_any_addon_lists_its_own_commands_and_compiles_as_revision_2(self):
        p = good(); p["addon"] = "MyAddon"; p["macros"][0]["text"] = "/my debug on\n/reload"
        errs = ct.validate(p)
        self.assertTrue(any("macro m: text not allowed" in e for e in errs), errs)
        p["commands"] = ["/my"]
        self.assertEqual(ct.validate(p), [], "a listed prefix is allowed for any addon")
        code, s = self.compile_out(p)
        self.assertEqual(code, 0, s)
        self.assertEqual(ct.decode(s)["needs"], 2, "commands is a revision 2 key")
        for bad, why in ((["/my", "/run"], "/run is not allowed (a command CheckThat never adds)"), (["/my", "/kt"], "/kt is not allowed (a command of KeepThat)"),
                         (["/my", "/my thing"], "commands/1"), (["/my", "my"], "commands/1"), ([], "commands"), (["/my"] + ["/a%d" % i for i in range(8)], "commands")):
            errs = ct.validate(dict(p, commands=bad))
            self.assertTrue(any(why in e for e in errs), (bad, errs))
        self.assertTrue(ct.validate(dict(good(), addon="Bad Name")), "a name with a space is refused")
        self.assertEqual(ct.validate(dict(good(), commands=["/kt"])), [], "a known addon may list its own command")
        step = dict(good()["sections"][0]["steps"][1]); step["action"] = {"kind": "manual", "text": "t", "commands": ["/oth go"]}
        r = dict(p); r["sections"] = [dict(p["sections"][0], steps=[step])]
        self.assertTrue(any("list its prefix in commands" in e for e in ct.validate(r)), ct.validate(r))

    def test_listed_commands_hold_on_steps_after_one_with_an_assertion(self):
        p = good(); p["addon"] = "MyAddon"; p["commands"] = ["/my"]; p["macros"][0]["text"] = "/reload"
        p["sections"][0]["steps"][1]["action"] = {"kind": "manual", "text": "t", "commands": ["/my go"]}   # step a.1 has a log assertion
        self.assertEqual(ct.validate(p), [], "a later step's command is checked against the plan's commands, not a leftover value")

    def test_the_deny_list_and_command_rules_match_the_addon(self):
        with open(os.path.join(ROOT, "CheckThat", "Model", "Plan.lua")) as f:
            src = f.read()
        block = re.search(r"^Plan\.DENY = \{(.*?)\}$", src, re.M | re.S).group(1)
        self.assertEqual(set(re.findall(r'\["(/[a-z]+)"\]', block)), ct.DENY)
        self.assertEqual(int(re.search(r"^Plan\.COMMANDS_MAX = (\d+)", src, re.M).group(1)), ct.COMMANDS_MAX)

    def test_from_md_takes_any_addon(self):
        with tempfile.TemporaryDirectory() as d:
            md = os.path.join(d, "p.md")
            with open(md, "w") as fh:
                fh.write("# T\n\n## 1. Sec\n\n- [ ] Do it.\n  Check: it works.\n  Log: none; on screen only.\n")
            plan = ct.from_md(md, "MyAddon")
            self.assertEqual((plan["addon"], plan["logs"]), ("MyAddon", {}))
            self.assertTrue(plan["sections"][0]["steps"][0]["id"].startswith("myaddon"))

    def test_plan_rev_matches_the_addon(self):
        with open(os.path.join(ROOT, "CheckThat", "Model", "Plan.lua")) as f:
            m = re.search(r"^Plan\.REV = (\d+)\b", f.read(), re.M)
        self.assertEqual(int(m.group(1)), ct.PLAN_REV, "ct.py PLAN_REV and Plan.REV move together")

    def test_section_fields_merge_into_steps(self):
        m = ct.merge_sections(good())
        s0, s1 = m["sections"][0]["steps"]
        self.assertEqual(s0["requires"], ["r"]); self.assertEqual(s0["clients"], ["classic-era"])
        self.assertEqual(s1["setup"], "Do this. Own.")
        self.assertNotIn("requires", m["sections"][0])

    def test_round_trip_and_checksum(self):
        s = ct.encode(ct.merge_sections(good()))
        self.assertTrue(s.startswith("!CT1!"))
        self.assertEqual(ct.decode(s), ct.merge_sections(good()))
        bad = s[:6] + "00000000" + s[14:]
        with self.assertRaises(ValueError):
            ct.decode(bad)

    def test_log_none_maps_to_player_only(self):
        with tempfile.TemporaryDirectory() as d:
            md = os.path.join(d, "p.md")
            with open(md, "w") as fh:
                fh.write("# T\n\n## 1. Sec\n\n- [ ] Do it.\n  Check: it works.\n  Log: none; on screen only.\n- [ ] Type `/kt log`.\n  Check: ok.\n  Log: `[kt] started` and `[x] n=<n>`\n")
            plan = ct.from_md(md, "KeepThat")
            s = plan["sections"][0]["steps"]
            self.assertEqual(s[0]["verify"], ["player"])
            self.assertEqual(s[1]["action"]["commands"], ["/kt log"])
            self.assertEqual([a["contains"] for a in s[1]["assertions"]], ["[kt] started"])
            self.assertTrue(all(a["diagnostic"] for a in s[1]["assertions"]))
            self.assertEqual(ct.validate(plan), [])


class BuiltIn(unittest.TestCase):
    def test_the_shipped_self_test_is_the_compiled_plan(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "selftest.ct")
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(ct.main(["compile", os.path.join(ROOT, "plans", "selftest.yaml"), "-o", out]), 0)
        lua = Path(ROOT, "CheckThat", "Model", "BuiltIn.lua").read_text(encoding="utf-8")
        shipped = re.search(r'selftest = "([^"]*)"', lua)
        self.assertIsNotNone(shipped, "CheckThat/Model/BuiltIn.lua holds no selftest string")
        # Compare the plan, not the packed text: zlib-ng packs the same plan into other bytes (#1101).
        self.assertTrue(ct.decode(shipped.group(1)) == ct.decode(Path(out).read_text(encoding="utf-8")),
                        "CheckThat/Model/BuiltIn.lua differs from plans/selftest.yaml: run make builtin")


class Plans(unittest.TestCase):
    def test_shipped_plans_validate(self):
        for n in ("dontdothat", "selftest"):
            plan = ct.load_yaml(os.path.join(ROOT, "plans", n + ".yaml"))
            self.assertEqual(ct.validate(plan), [], n)
            self.assertEqual(ct.warnings(plan), [], n)


class TemplateSlice(unittest.TestCase):
    """tools/template_slice.py reads templates from Blizzard-style XML and Lua; here a tiny fake source tree."""
    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_era_template_uses_vanilla_group_finder_and_bar_atlas(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            out = root / "templates.json"
            for source, mixin in [("Blizzard_GroupFinder/Classic/LFGList.xml", "ExpansionMixin"),
                                  ("Blizzard_GroupFinder_VanillaStyle/Blizzard_LFGVanilla_Browse.xml", "VanillaMixin")]:
                path = root / "Interface" / "AddOns" / source
                path.parent.mkdir(parents=True)
                path.write_text(f'<Ui><Frame name="LFGListGroupDataDisplayTemplate" virtual="true" mixin="{mixin}">'
                                '<BarTexture atlas="TestBar"/></Frame></Ui>')
            subprocess.run(["luajit", "tools/templates_from_source.lua", "-o", str(out), f"era={root}"],
                           cwd=ROOT, check=True, capture_output=True)
            frame = json.loads(out.read_text())["clients"]["era"]["LFGListGroupDataDisplayTemplate"]
            self.assertEqual(frame["mixin"], ["VanillaMixin"])
            self.assertEqual(frame["children"][0]["atlas"], "TestBar")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_ingame_template_wins_over_character_selection(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            out = root / "templates.json"
            for addon, mixin in [("Blizzard_GlueXML", "SelectionMixin"), ("Blizzard_UnitFrame", "PartyMemberFrameMixin")]:
                path = root / "Interface" / "AddOns" / addon
                path.mkdir(parents=True)
                (path / "Frame.xml").write_text(
                    f'<Ui><Button name="PartyMemberFrameTemplate" virtual="true" mixin="{mixin}"/></Ui>')
            subprocess.run(["luajit", "tools/templates_from_source.lua", "-o", str(out),
                            f"forever={root}"], cwd=ROOT, check=True, capture_output=True)
            frame = json.loads(out.read_text())["clients"]["forever"]["PartyMemberFrameTemplate"]
            self.assertEqual(frame["mixin"], ["PartyMemberFrameMixin"])

    def tree(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        def put(name, text):
            p = os.path.join(d, "src", name); os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "w") as f: f.write(text)
        put("a.xml", '<Ui><!-- <Frame name="Commented" virtual="true"/> -->'
                     '<Frame name="Base" virtual="true" mixin="BaseMixin"><Frames><Frame parentKey="Inner"/></Frames></Frame>'
                     '<Button name="Child" virtual="true" inherits="Base, Missing" mixin="ChildMixin"><Layers><Layer><FontString parentKey="Text"/></Layer></Layers></Button></Ui>')
        put("b.lua", 'LateMixin = LateMixin or {}\nLateMixin.Direct = function() end\nBaseMixin = Mixin(BaseMixin, LateMixin)\n')
        put("a.lua", 'BaseMixin = {}\nfunction BaseMixin:Ping() end\nChildMixin = CreateFromMixins(BaseMixin, OtherMixin)\nfunction ChildMixin:Pong() end\nOtherMixin = {}\nfunction OtherMixin.Far() end\nfunction Unrelated:Nope() end\n')
        surface = os.path.join(d, "surface.json")
        with open(surface, "w") as f: f.write('{\n "format": 1,\n "client": "x",\n "widgets": {"Frame": ["SetPoint"]}\n}\n')
        return d, surface

    def test_methods_follow_mixins_parents_and_inherits_and_keys_are_collected(self):
        import template_slice
        d, surface = self.tree()
        templates, mixins = template_slice.scan(os.path.join(d, "src"))
        self.assertNotIn("Commented", templates)
        methods, keys = template_slice.resolve("Child", templates, mixins)
        self.assertEqual(sorted(methods), ["Direct", "Far", "Ping", "Pong"], "also Name.Method = function and Mixin(Name, ...)"); self.assertEqual(sorted(keys), ["Inner", "Text"])
        self.assertNotIn("Nope", methods)

    def test_the_tooltip_hook_key_is_written_kept_and_stays_before_the_templates(self):
        d, surface = self.tree()
        tool = [sys.executable, os.path.join(ROOT, "tools", "template_slice.py"), surface, os.path.join(d, "src")]
        first = os.path.join(d, "first.json")
        self.assertEqual(subprocess.run(tool + ["Child", "--tooltip-hooks", "processor", "-o", first], capture_output=True, text=True).returncode, 0)
        with open(first) as fh: text = fh.read()
        self.assertEqual(list(json.loads(text)), ["format", "client", "widgets", "tooltipHooks", "templates"])
        self.assertEqual(json.loads(text)["tooltipHooks"], "processor")
        again = os.path.join(d, "again.json")
        r = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "template_slice.py"), first, os.path.join(d, "src"), "Base", "-o", again], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(again) as fh: j = json.load(fh)
        self.assertEqual(j["tooltipHooks"], "processor", "a run without the flag keeps it"); self.assertEqual(sorted(j["templates"]), ["Base", "Child"])
        third = os.path.join(d, "third.json")
        subprocess.run([sys.executable, os.path.join(ROOT, "tools", "template_slice.py"), again, os.path.join(d, "src"), "Base", "--tooltip-hooks", "script", "-o", third], check=True, capture_output=True)
        with open(third) as fh: self.assertEqual(json.load(fh)["tooltipHooks"], "script"); 
        bad = subprocess.run(tool + ["Child", "--tooltip-hooks", "other"], capture_output=True, text=True)
        self.assertNotEqual(bad.returncode, 0)

    def test_generated_tooltip_accessors_count_as_mixin_methods(self):
        import template_slice
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        with open(os.path.join(d, "h.lua"), "w") as f:
            f.write('TooltipDataHandlerMixin = {}\nlocal accessors = {\n\tSetHyperlink = "GetHyperlink",\n\tSetBagItem = "GetBagItem"\n}\nfor a, g in pairs(accessors) do AddTooltipDataAccessorDelegate(TooltipDataHandlerMixin, a, g) end\n'
                    'GameTooltipDataMixin = CreateFromMixins(TooltipDataHandlerMixin)\nfunction GameTooltipDataMixin:OnLoad() end\n')
        with open(os.path.join(d, "t.xml"), "w") as f:
            f.write('<Ui><GameTooltip name="TipTemplate" mixin="GameTooltipDataMixin" virtual="true"/></Ui>')
        templates, mixins = template_slice.scan(d)
        methods, _ = template_slice.resolve("TipTemplate", templates, mixins)
        self.assertEqual(sorted(methods), ["OnLoad", "SetBagItem", "SetHyperlink"])

    def test_the_surface_file_keeps_every_other_byte_and_an_unknown_template_is_an_error(self):
        d, surface = self.tree()
        with open(surface) as fh: before = fh.read()
        tool = [sys.executable, os.path.join(ROOT, "tools", "template_slice.py"), surface, os.path.join(d, "src")]
        out = subprocess.run(tool + ["Child"], capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertTrue(out.stdout.startswith(before.rstrip()[:-1].rstrip()), "the old text is the prefix")
        j = json.loads(out.stdout)
        self.assertEqual(j["widgets"], {"Frame": ["SetPoint"]}); self.assertEqual(j["templates"]["Child"]["methods"], ["Direct", "Far", "Ping", "Pong"])
        again = os.path.join(d, "again.json")
        with open(again, "w") as fh: fh.write(out.stdout)
        twice = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "template_slice.py"), again, os.path.join(d, "src"), "Base", "-o", again], capture_output=True, text=True)
        self.assertEqual(twice.returncode, 0, twice.stderr)
        with open(again) as fh: t2 = fh.read()
        self.assertTrue(t2.startswith(before.rstrip()[:-1].rstrip()), "a second run keeps the rest of the file"); self.assertEqual(sorted(json.loads(t2)["templates"]), ["Base", "Child"])
        bad = subprocess.run(tool + ["Nope"], capture_output=True, text=True)
        self.assertNotEqual(bad.returncode, 0); self.assertIn("no template named Nope", bad.stderr)

    def test_the_committed_surfaces_list_the_templates_checkthat_uses(self):
        for client in ("era", "forever"):
            with open(os.path.join(ROOT, "tools", "clients", client + ".json")) as f:
                t = json.load(f)["templates"]
            for n in ("BackdropTemplate", "UIPanelButtonTemplate", "UIPanelScrollFrameTemplate", "UICheckButtonTemplate", "UIDropDownMenuTemplate", "GameTooltipTemplate"):
                self.assertIn(n, t, client)
            self.assertIn("SetBackdrop", t["BackdropTemplate"]["methods"], client)

class Recordings(unittest.TestCase):
    """ct.py recordings: CTProbe's saved variables become tools/recordings/<client>.json."""
    SV = '''CTProbeDB = {
["fixturesBuild"] = "1.60.1 71139",
["version"] = 3,
["fixtures"] = {
["GetBuildInfo()"] = { ["n"] = 4, ["values"] = { { ["type"] = "string", ["value"] = "1.60.1" }, { ["type"] = "string", ["value"] = "71139" }, { ["type"] = "string", ["value"] = "Nov 24 2026" }, { ["type"] = "number", ["value"] = 16001 } } },
["C_Item.GetItemInfo(6948)"] = { ["n"] = 4, ["values"] = { { ["type"] = "string", ["value"] = "Hearthstone" }, { ["type"] = "string", ["value"] = "|cnIQ1:|Hitem:6948::::::::10:1482:::::|h[Hearthstone]|h|r" }, { ["type"] = "nil" }, { ["type"] = "number", ["value"] = 1 } } },
["C_Container.GetContainerNumSlots(0)"] = { ["n"] = 1, ["values"] = { { ["type"] = "number", ["value"] = 20 } } },
["GetMoney()"] = { ["n"] = 1, ["typeOnly"] = true, ["values"] = { { ["type"] = "number" } } },
["UnitClass(player)"] = { ["n"] = 1, ["values"] = { { ["type"] = "string", ["value"] = "Mage" } } },
["GetItemInfo(6948)"] = { ["error"] = "attempt to call a nil value" },
["GetFlag(true, 5)"] = { ["n"] = 1, ["values"] = { { ["type"] = "boolean", ["value"] = true } } },
["GetNamed(\\"a,b\\")"] = { ["n"] = 1, ["values"] = { { ["type"] = "number", ["value"] = 1 } } },
["GetWord(playerfoo)"] = { ["n"] = 1, ["values"] = { { ["type"] = "number", ["value"] = 2 } } },
["C_Container.GetContainerItemInfo(0, 1)"] = { ["n"] = 1, ["values"] = { { ["type"] = "table", ["value"] = {} } } },
["GetHandler()"] = { ["n"] = 1, ["values"] = { { ["type"] = "function" } } },
},
}
'''

    def make(self, text=None):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        path = os.path.join(d, "CTProbe.lua")
        with open(path, "w") as f: f.write(text or self.SV)
        return d, path

    HARVEST = '''CTProbeDB = {
["harvest"] = {
["build"] = { "1.15.9", "70576", "Nov 1 2026", 11509 },
["maps"] = { [1415] = { ["name"] = "Eastern Kingdoms", ["mapType"] = 2, ["parent"] = 947, ["instance"] = 0, ["rect"] = { 4000, 5000, 20000, 16000 }, ["extra"] = 1 } },
["spells"] = { [133] = { ["name"] = "Fireball", ["icon"] = 135812 } },
},
}
'''

    def test_a_harvest_becomes_the_maps_and_spells_files(self):
        # #373: /ctp harvest data, with no recorded calls in the file
        d, path = self.make(self.HARVEST)
        out = os.path.join(d, "rec")
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(ct.main(["recordings", "--src", path, "-o", out]), 0)
        with open(os.path.join(out, "era-maps.json")) as f: maps = json.load(f)
        with open(os.path.join(out, "era-spells.json")) as f: spells = json.load(f)
        self.assertEqual(maps["maps"]["1415"], {"name": "Eastern Kingdoms", "mapType": 2, "parent": 947, "instance": 0, "rect": [4000, 5000, 20000, 16000]},
                         "only the fields the fake client reads")
        self.assertEqual((maps["format"], maps["client"], maps["build"]), (1, "era", "1.15.9"))
        self.assertEqual(spells["spells"]["133"], {"name": "Fireball", "icon": 135812})
        self.assertIn("era-maps.json", buf.getvalue())
        self.assertFalse(os.path.exists(os.path.join(out, "era.json")), "no calls, no calls file")

    def test_bundled_harvest_files_are_real_harvests(self):
        # a fixture written by a test must never ship as game data: a real harvest has dozens of maps and thousands of spells
        for path in glob.glob(os.path.join(ROOT, "tools", "recordings", "*-maps.json")) + glob.glob(os.path.join(ROOT, "tools", "recordings", "*-spells.json")):
            with open(path, encoding="utf-8") as f:
                data = json.load(f)
            kind = "maps" if path.endswith("-maps.json") else "spells"
            self.assertGreater(len(data[kind]), 30 if kind == "maps" else 1000, "%s holds %d entries: a test fixture, not a harvest" % (path, len(data[kind])))

    def test_a_harvest_with_ids_from_one_keeps_its_ids(self):
        # the saved-variables reader gives keys 1..n as a list: id 1 stays id 1
        d, path = self.make('''CTProbeDB = { ["harvest"] = { ["build"] = { "1.15.9", "70576", "x", 11509 },
["spells"] = { [1] = { ["name"] = "One" }, [2] = { ["name"] = "Two" }, [3] = { ["name"] = "Three" } } } }
''')
        client, data, _ = ct.probe_harvest(path)
        self.assertEqual({k: v["name"] for k, v in data["spells"].items()}, {"1": "One", "2": "Two", "3": "Three"})

    def test_harvested_items_keep_only_game_data(self):
        d, path = self.make('''CTProbeDB = { ["harvest"] = { ["build"] = { "1.15.9", "70576", "x", 11509 },
["items"] = { [6948] = { ["name"] = "Hearthstone", ["quality"] = 1, ["level"] = 1, ["equipLoc"] = "", ["icon"] = 134414, ["classID"] = 15, ["subClassID"] = 0, ["link"] = "x" } } } }
''')
        out = os.path.join(d, "rec")
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ct.main(["recordings", "--src", path, "-o", out]), 0)
        with open(os.path.join(out, "era-items.json")) as f: items = json.load(f)
        self.assertEqual((items["format"], items["client"]), (1, "era"))
        self.assertEqual(items["items"]["6948"], {"name": "Hearthstone", "quality": 1, "level": 1, "equipLoc": "", "icon": 134414, "classID": 15, "subClassID": 0})
        self.assertFalse(os.path.exists(os.path.join(out, "era-maps.json")), "no maps, no maps file")

    def test_packed_rows_read_the_same_as_the_tables_v17_wrote(self):
        # CTProbe v18 keeps each harvested row as one string of JSON text; v17 kept the table. Both must give the same data.
        old = '''CTProbeDB = { ["harvest"] = { ["build"] = { "1.15.9", "70576", "x", 11509 },
["spells"] = { [133] = { ["name"] = "Fireball", ["icon"] = 135812 }, [134] = { ["name"] = "Quote \\"x\\"", ["icon"] = 1 } },
["items"] = { [6948] = { ["name"] = "Hearthstone", ["quality"] = 1, ["level"] = 1, ["equipLoc"] = "", ["icon"] = 134414, ["classID"] = 15, ["subClassID"] = 0,
["stats"] = { ["ITEM_MOD_STRENGTH_SHORT"] = 5, ["Bad Key"] = 3 }, ["nilReturns"] = { 11, 12 } } },
["itemsInstant"] = { [26] = { ["n"] = 7, ["v"] = { 26, "Armor", "Cloth", "INVTYPE_CHEST", 135001, 4, 1 } } },
["spellflags"] = { [133] = { ["passive"] = false, ["harmful"] = true, ["description"] = "Hurls a fiery ball.", ["powerCost"] = { { ["type"] = 0, ["cost"] = 30 } } } },
["atlases"] = { ["good-atlas"] = { ["width"] = 32, ["height"] = 16, ["rawSize"] = { ["x"] = 64, ["y"] = 32 }, ["file"] = 12345, ["tilesVertically"] = true } } } }
'''
        new = '''CTProbeDB = { ["harvest"] = { ["build"] = { "1.15.9", "70576", "x", 11509 },
["spells"] = { [133] = "{\\"icon\\":135812,\\"name\\":\\"Fireball\\"}", [134] = "{\\"icon\\":1,\\"name\\":\\"Quote \\\\\\"x\\\\\\"\\"}" },
["items"] = { [6948] = "{\\"classID\\":15,\\"equipLoc\\":\\"\\",\\"icon\\":134414,\\"level\\":1,\\"name\\":\\"Hearthstone\\",\\"nilReturns\\":[11,12],\\"quality\\":1,\\"stats\\":{\\"Bad Key\\":3,\\"ITEM_MOD_STRENGTH_SHORT\\":5},\\"subClassID\\":0}" },
["itemsInstant"] = { [26] = "{\\"n\\":7,\\"v\\":[26,\\"Armor\\",\\"Cloth\\",\\"INVTYPE_CHEST\\",135001,4,1]}" },
["spellflags"] = { [133] = "{\\"description\\":\\"Hurls a fiery ball.\\",\\"harmful\\":true,\\"passive\\":false,\\"powerCost\\":[{\\"cost\\":30,\\"type\\":0}]}" },
["atlases"] = { ["good-atlas"] = "{\\"file\\":12345,\\"height\\":16,\\"rawSize\\":{\\"x\\":64,\\"y\\":32},\\"tilesVertically\\":true,\\"width\\":32}", ["junk"] = "not json" } } }
'''
        _, p_old = self.make(old)
        _, p_new = self.make(new)
        c1, d1, _ = ct.probe_harvest(p_old)
        c2, d2, _ = ct.probe_harvest(p_new)
        self.assertEqual(c1, c2)
        self.assertEqual(d1, d2, "the packed form and the table form give the same data")
        self.assertEqual(d2["spells"]["134"]["name"], 'Quote "x"')
        self.assertEqual(d2["items"]["6948"]["stats"], {"ITEM_MOD_STRENGTH_SHORT": 5}, "a stat that is not an upper-case name is dropped")
        self.assertEqual(d2["instant"]["26"]["n"], 7)
        self.assertEqual(d2["spellflags"]["133"]["powerCost"], [{"type": 0, "cost": 30}])
        self.assertNotIn("junk", d2["atlases"], "text that is no row never reaches a file")
        self.assertEqual(d2["atlases"]["good-atlas"]["rawSize"], {"x": 64, "y": 32})

    def test_a_packed_harvest_with_ids_from_one_keeps_its_ids(self):
        d, path = self.make('''CTProbeDB = { ["harvest"] = { ["build"] = { "1.15.9", "70576", "x", 11509 },
["spells"] = { "{\\"name\\":\\"One\\"}", "{\\"name\\":\\"Two\\"}" } } }
''')
        _, data, _ = ct.probe_harvest(path)
        self.assertEqual({k: v["name"] for k, v in data["spells"].items()}, {"1": "One", "2": "Two"})

    def test_an_installed_copy_needs_o_for_a_harvest(self):
        d, path = self.make(self.HARVEST)
        real = os.path.exists
        with unittest.mock.patch("os.path.exists", lambda p: False if p.endswith(".git") else real(p)), \
                contextlib.redirect_stderr(io.StringIO()) as err:
            self.assertEqual(ct.main(["recordings", "--src", path]), 2)
        self.assertIn("installed copy", err.getvalue())

    def test_calls_become_a_recording_and_personal_ones_are_left_out(self):
        d, path = self.make()
        client, rec, skipped = ct.probe_recordings(path)
        self.assertEqual((client, rec["format"], rec["build"]), ("forever", 1, "1.60.1.71139"))
        self.assertEqual(sorted(rec["calls"]), ["C_Container.GetContainerItemInfo(0, 1)", "C_Container.GetContainerNumSlots(0)", "C_Item.GetItemInfo(6948)", "GetBuildInfo()", "GetFlag(true, 5)", "GetWord(playerfoo)"])
        self.assertEqual(rec["calls"]["C_Container.GetContainerItemInfo(0, 1)"]["returns"], [{}], "an empty table return is kept (rev 5)")
        self.assertEqual(rec["calls"]["GetFlag(true, 5)"]["args"], [True, 5], "a boolean argument stays a boolean")
        self.assertEqual(rec["calls"]["GetWord(playerfoo)"]["args"], ["playerfoo"], "only the exact word player marks a call on the player")
        c = rec["calls"]["C_Item.GetItemInfo(6948)"]
        self.assertEqual((c["api"], c["args"], c["n"], c["nils"]), ("C_Item.GetItemInfo", [6948], 4, [3]))
        self.assertEqual(c["returns"][2], False, "a nil is a placeholder listed in nils")
        self.assertEqual(rec["calls"]["C_Container.GetContainerNumSlots(0)"]["args"], [0])
        self.assertEqual(rec["calls"]["GetBuildInfo()"]["args"], [])
        why = dict(skipped)
        self.assertIn("personal", why["GetMoney()"]); self.assertIn("player", why["UnitClass(player)"])
        self.assertIn("cannot be read back", why['GetNamed("a,b")'])
        self.assertIn("error", why["GetItemInfo(6948)"]); self.assertIn("a function", why["GetHandler()"])

    def test_a_table_return_becomes_json_names_no_player_and_a_table_argument_is_read_from_the_call(self):
        def sv(fixtures):
            return 'CTProbeDB = { ["fixtures"] = { ["GetBuildInfo()"] = { ["n"] = 4, ["values"] = { { ["type"] = "string", ["value"] = "1.60.1" }, { ["type"] = "string", ["value"] = "71139" }, { ["type"] = "string", ["value"] = "x" }, { ["type"] = "number", ["value"] = 16001 } } }, ' + fixtures + ' } }'
        def num(v): return '{ ["type"] = "number", ["value"] = %d }' % v
        def s(v): return '{ ["type"] = "string", ["value"] = "%s" }' % v
        key = '{ ["type"] = "table", ["value"] = { ["itemID"] = %s, ["itemLevel"] = %s } }' % (num(2589), num(5))
        info = ('{ ["type"] = "table", ["value"] = { ["itemKey"] = %s, ["owners"] = { ["type"] = "table", ["value"] = { ["1"] = %s } }, ["bidder"] = %s, '
                '["buyoutAmount"] = %s, ["itemLink"] = %s } }') % (key, s("Seller"), s("Player-1-0ABC"), num(300), s("|Hitem:2589:0:0:0:0:0:0:123456:40:0|h[Linen Cloth]|h"))
        merchant = '{ ["type"] = "table", ["value"] = { ["name"] = %s, ["price"] = %s, ["stackCount"] = %s, ["isUsable"] = { ["type"] = "boolean", ["value"] = true } } }' % (s("Coarse Thread"), num(10), num(1))
        browse = '{ ["type"] = "table", ["value"] = { ["1"] = { ["type"] = "table", ["value"] = { ["minPrice"] = %s } }, ["2"] = { ["type"] = "table", ["value"] = { ["minPrice"] = %s } } } }' % (num(1), num(2))
        text = sv('["C_MerchantFrame.GetItemInfo(1)"] = { ["window"] = "merchant", ["n"] = 1, ["values"] = { %s } }, ' % merchant
                  + '["C_AuctionHouse.GetItemSearchResultInfo(itemKey:2589,1)"] = { ["window"] = "auction", ["n"] = 1, ["args"] = { %s, %s }, ["values"] = { %s } }, ' % (key, num(1), info)
                  + '["C_AuctionHouse.GetBrowseResults()"] = { ["window"] = "auction", ["n"] = 1, ["values"] = { %s } }, ' % browse
                  + '["C_MerchantFrame.GetItemInfo(2)"] = { ["window"] = "merchant", ["n"] = 1, ["values"] = { { ["type"] = "table", ["cut"] = true, ["value"] = {} } } }, '
                  + '["C_AuctionHouse.GetItemSearchResultInfo(itemKey:1,1)"] = { ["window"] = "auction", ["n"] = 1, ["args"] = { { ["type"] = "nil" }, %s }, ["values"] = { %s } }' % (num(1), num(1)))
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        path = os.path.join(d, "CTProbe.lua")
        with open(path, "w") as f: f.write(text)
        client, rec, skipped = ct.probe_recordings(path)
        self.assertEqual((client, rec["rev"]), ("forever", 5))
        calls = rec["calls"]
        self.assertEqual(calls["C_MerchantFrame.GetItemInfo(1)"]["returns"], [{"name": "Coarse Thread", "price": 10, "stackCount": 1, "isUsable": True}])
        r = calls["C_AuctionHouse.GetItemSearchResultInfo(itemKey:2589,1)"]
        self.assertEqual((r["api"], r["args"]), ("C_AuctionHouse.GetItemSearchResultInfo", [{"itemID": 2589, "itemLevel": 5}, 1]), "the stored itemKey is the argument")
        self.assertEqual(r["returns"][0]["owners"], [], "no seller is named"); self.assertNotIn("bidder", r["returns"][0], "and no bidder")
        self.assertEqual(r["returns"][0]["itemLink"], "|Hitem:2589:0:0:0:0:0:0:::|h[Linen Cloth]|h", "a link inside a table is anonymized")
        self.assertNotIn("Seller", json.dumps(rec)); self.assertNotIn("Player-1", json.dumps(rec))
        self.assertEqual(calls["C_AuctionHouse.GetBrowseResults()"]["returns"], [[{"minPrice": 1}, {"minPrice": 2}]], "a Lua array becomes a list")
        why = dict(skipped)
        self.assertIn("a table cut short", why["C_MerchantFrame.GetItemInfo(2)"])
        self.assertIn("a nil argument", why["C_AuctionHouse.GetItemSearchResultInfo(itemKey:1,1)"])

    def test_an_item_link_keeps_the_item_and_loses_the_level_and_specialization(self):
        _, path = self.make()
        link = ct.probe_recordings(path)[1]["calls"]["C_Item.GetItemInfo(6948)"]["returns"][1]
        self.assertEqual(link, "|cnIQ1:|Hitem:6948::::::::::::::|h[Hearthstone]|h|r")
        self.assertEqual(ct.anonymize_link("|Hitem:19019:0:0:0:0:0:0:0:60:261|h[x]|h"), "|Hitem:19019:0:0:0:0:0:0:::|h[x]|h")
        self.assertEqual(ct.anonymize_link("|Hitem:15210:0:0:0:0:0:1207:827654321:40:0|h[x]|h"), "|Hitem:15210:0:0:0:0:0:1207:::|h[x]|h", "the uniqueID of a random-suffix copy is blanked; the suffix stays")
        self.assertEqual(ct.anonymize_link(5), 5); self.assertEqual(ct.anonymize_link("plain"), "plain")

    def test_the_command_writes_the_client_file_and_a_file_with_no_fixtures_is_an_error(self):
        d, path = self.make()
        out = os.path.join(d, "out")
        o = io.StringIO()
        with contextlib.redirect_stdout(o):
            self.assertEqual(ct.main(["recordings", "--src", path, "-o", out]), 0)
        with open(os.path.join(out, "forever.json")) as f: self.assertEqual(json.load(f)["client"], "forever")
        self.assertIn("left out", o.getvalue())
        _, bare = self.make('CTProbeDB = { ["version"] = 3 }\n')
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(ct.main(["recordings", "--src", bare, "-o", out]), 2)
        self.assertIn("/ctp record", err.getvalue())

    def test_an_installed_copy_needs_o_and_a_checkout_keeps_its_default(self):
        d, path = self.make()
        installed = os.path.join(d, "ct")
        os.makedirs(installed)
        err = io.StringIO()
        with unittest.mock.patch.object(ct, "ROOT", installed), contextlib.redirect_stderr(err):
            self.assertEqual(ct.main(["recordings", "--src", path]), 2)
        self.assertIn("-o", err.getvalue()); self.assertIn("offline.recordings", err.getvalue())
        self.assertFalse(os.path.exists(os.path.join(installed, "tools")), "nothing is written")
        os.makedirs(os.path.join(installed, ".git"))
        with unittest.mock.patch.object(ct, "ROOT", installed), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ct.main(["recordings", "--src", path]), 0)
        self.assertTrue(os.path.isfile(os.path.join(installed, "tools", "recordings", "forever.json")), "a checkout writes tools/recordings")

    def test_a_call_stored_with_a_player_argument_is_left_out(self):
        build = '["GetBuildInfo()"] = { ["n"] = 4, ["values"] = { { ["type"] = "string", ["value"] = "1.15.9" }, { ["type"] = "string", ["value"] = "70576" }, { ["type"] = "string", ["value"] = "x" }, { ["type"] = "number", ["value"] = 11509 } } }'
        one = lambda label, arg: '["%s"] = { ["n"] = 1, ["args"] = { { ["type"] = "string", ["value"] = "%s" } }, ["values"] = { { ["type"] = "number", ["value"] = 60 } } }' % (label, arg)
        _, path = self.make('CTProbeDB = { ["fixtures"] = { %s, %s, %s } }' % (build, one("UnitLevel(player)", "player"), one("UnitLevel(target)", "target")))
        _, rec, skipped = ct.probe_recordings(path)
        self.assertEqual(rec["calls"]["UnitLevel(target)"]["args"], ["target"])
        self.assertNotIn("UnitLevel(player)", rec["calls"]); self.assertIn("player", dict(skipped)["UnitLevel(player)"])

class WindowRecordings(unittest.TestCase):
    """Calls CTProbe recorded with a vendor, trainer or auction window open carry a window tag. The file keeps format 1 and gains rev 2."""
    SV = '''CTProbeDB = {
["version"] = 4,
["fixtures"] = {
["GetBuildInfo()"] = { ["n"] = 4, ["values"] = { { ["type"] = "string", ["value"] = "1.15.9" }, { ["type"] = "string", ["value"] = "70576" }, { ["type"] = "string", ["value"] = "Oct 22 2026" }, { ["type"] = "number", ["value"] = 11509 } } },
["GetNumAuctionItems(list)"] = { ["window"] = "auction", ["n"] = 2, ["values"] = { { ["type"] = "number", ["value"] = 2 }, { ["type"] = "number", ["value"] = 40 } } },
["GetAuctionItemInfo(list,1)"] = { ["window"] = "auction", ["n"] = 16, ["values"] = { { ["type"] = "string", ["value"] = "Ore" }, { ["type"] = "number", ["value"] = 1 }, { ["type"] = "number", ["value"] = 20 }, { ["type"] = "number", ["value"] = 1 }, { ["type"] = "boolean", ["value"] = true }, { ["type"] = "number", ["value"] = 10 }, { ["type"] = "string", ["value"] = "" }, { ["type"] = "number", ["value"] = 100 }, { ["type"] = "number", ["value"] = 5 }, { ["type"] = "number", ["value"] = 500 }, { ["type"] = "number", ["value"] = 0 }, { ["type"] = "string", ["value"] = "BidderOne" }, { ["type"] = "string", ["value"] = "BidderOne-Realm" }, { ["type"] = "string", ["value"] = "SellerOne" }, { ["type"] = "string", ["value"] = "SellerOne-Realm" }, { ["type"] = "number", ["value"] = 0 } } },
["GetMerchantItemLink(1)"] = { ["window"] = "merchant", ["n"] = 1, ["values"] = { { ["type"] = "string", ["value"] = "|cffffffff|Hitem:2092::::::::25:262:::::|h[Worn Dagger]|h|r" } } },
["GetNumTrainerServices()"] = { ["window"] = "trainer", ["error"] = "attempt to call a nil value" },
["GetTrainerServiceInfo(1)"] = { ["window"] = "bogus", ["n"] = 1, ["values"] = { { ["type"] = "string", ["value"] = "Spell" } } },
["GetLocale()"] = { ["n"] = 1, ["values"] = { { ["type"] = "string", ["value"] = "enUS" } } },
["gear:GetMerchantItemInfo(1)"] = { ["window"] = "merchant", ["n"] = 3, ["values"] = { { ["type"] = "string", ["value"] = "Lionheart Helm" }, { ["type"] = "number", ["value"] = 1 }, { ["type"] = "number", ["value"] = 250000 } } },
["gear:GetMoney()"] = { ["window"] = "merchant", ["n"] = 1, ["values"] = { { ["type"] = "number", ["value"] = 98765 } } },
["Gear:GetMoney()"] = { ["window"] = "merchant", ["n"] = 1, ["values"] = { { ["type"] = "number", ["value"] = 1 } } },
},
}
'''

    def make(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        path = os.path.join(d, "CTProbe.lua")
        with open(path, "w") as f: f.write(self.SV)
        return path

    def test_a_scene_label_keeps_its_name_and_the_mocked_function_and_money_beside_a_window_keeps_its_value(self):
        _, rec, skipped = ct.probe_recordings(self.make())
        c = rec["calls"]["gear:GetMerchantItemInfo(1)"]
        self.assertEqual((c["api"], c["args"], c["returns"][2], c["window"]), ("GetMerchantItemInfo", [1], 250000, "merchant"))
        self.assertEqual(rec["calls"]["gear:GetMoney()"]["returns"], [98765], "a balance recorded at a window is kept")
        self.assertIn("not a call", dict(skipped)["Gear:GetMoney()"], "a scene name is lower case")

    def test_a_window_call_keeps_its_tag_and_the_file_says_rev_5(self):
        client, rec, skipped = ct.probe_recordings(self.make())
        self.assertEqual((client, rec["format"], rec["rev"]), ("era", 1, 5))
        self.assertEqual(rec["calls"]["GetNumAuctionItems(list)"]["window"], "auction")
        self.assertEqual(rec["calls"]["GetNumAuctionItems(list)"]["args"], ["list"], "a plain word argument reads back")
        self.assertEqual(rec["calls"]["GetAuctionItemInfo(list,1)"]["args"], ["list", 1])
        self.assertEqual(rec["calls"]["GetMerchantItemLink(1)"]["window"], "merchant")
        self.assertNotIn("window", rec["calls"]["GetLocale()"], "a call recorded with no window has no tag")
        self.assertNotIn("window", rec["calls"]["GetTrainerServiceInfo(1)"] if "GetTrainerServiceInfo(1)" in rec["calls"] else {}, "an unknown tag is dropped")
        self.assertIn("error", dict(skipped)["GetNumTrainerServices()"])

    def test_an_auction_row_names_no_bidder_or_seller(self):
        _, rec, _ = ct.probe_recordings(self.make())
        r = rec["calls"]["GetAuctionItemInfo(list,1)"]["returns"]
        self.assertEqual(r[:3], ["Ore", 1, 20])
        self.assertEqual(r[11:15], ["", "", "", ""], "highBidder, bidderFullName, owner and ownerFullName are blank")
        self.assertNotIn("Seller", json.dumps(rec)); self.assertNotIn("Bidder", json.dumps(rec))
        self.assertEqual(rec["calls"]["GetMerchantItemLink(1)"]["returns"][0], "|cffffffff|Hitem:2092::::::::::::::|h[Worn Dagger]|h|r")

    def test_a_run_that_records_a_scene_replaces_its_derived_rows(self):
        out = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, out)
        authored = lambda api, args: {"api": api, "args": args, "returns": [1], "n": 1, "window": "merchant", "source": {"kind": "authored", "ref": "t"}}
        with open(os.path.join(out, "era.json"), "w") as f:
            json.dump({"format": 1, "calls": {"GetMerchantItemLink(9)": authored("GetMerchantItemLink", [9]),
                                              "class:GetTrainerServiceInfo(9)": dict(authored("GetTrainerServiceInfo", [9]), window="trainer"),
                                              "GetTrainerServiceInfo(9)": dict(authored("GetTrainerServiceInfo", [9]), window="trainer")}}, f)
        o = io.StringIO()
        with contextlib.redirect_stdout(o):
            ct.main(["recordings", "--src", self.make(), "-o", out, "--merge"])
        with open(os.path.join(out, "era.json")) as f: calls = json.load(f)["calls"]
        self.assertNotIn("GetMerchantItemLink(9)", calls, "the run recorded the plain vendor scene, so its authored row goes")
        self.assertIn("replaced GetMerchantItemLink(9)", o.getvalue())
        self.assertIn("class:GetTrainerServiceInfo(9)", calls, "a scene the run did not record keeps its authored rows")
        self.assertIn("GetTrainerServiceInfo(9)", calls, "the plain trainer scene too: its only call raised an error")

    def test_a_new_run_names_the_labels_it_drops_and_merge_keeps_them(self):
        out = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, out)
        with open(os.path.join(out, "era.json"), "w") as f:
            json.dump({"format": 1, "calls": {"OldCall(1)": {"api": "OldCall", "args": [1], "returns": [1], "n": 1}, "GetLocale()": {"api": "GetLocale", "args": [], "returns": ["deDE"], "n": 1}}}, f)
        o = io.StringIO()
        with contextlib.redirect_stdout(o):
            self.assertEqual(ct.main(["recordings", "--src", self.make(), "-o", out]), 0)
        self.assertIn("dropped  OldCall(1)", o.getvalue())
        with open(os.path.join(out, "era.json")) as f: self.assertNotIn("OldCall(1)", json.load(f)["calls"])
        with open(os.path.join(out, "era.json"), "w") as f:
            json.dump({"format": 1, "calls": {"OldCall(1)": {"api": "OldCall", "args": [1], "returns": [1], "n": 1}, "GetLocale()": {"api": "GetLocale", "args": [], "returns": ["deDE"], "n": 1}}}, f)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ct.main(["recordings", "--src", self.make(), "-o", out, "--merge"]), 0)
        with open(os.path.join(out, "era.json")) as f: calls = json.load(f)["calls"]
        self.assertIn("OldCall(1)", calls, "--merge keeps a call this run did not record")
        self.assertEqual(calls["GetLocale()"]["returns"], ["enUS"], "and this run wins where both have one")

    def test_a_call_that_does_not_fit_its_signature_is_named(self):
        sigs = {"GetX": {"era": {"returns": ["name", "flag", "count"], "types": ["string", "number", "number"], "nilable": [1], "oneornil": [2]}},
                "GetItem": {"era": {"returns": ["a"], "types": ["string"], "emptyOk": True}}}
        ok = {"api": "GetX", "n": 3, "returns": [False, 1, 5], "nils": [1]}
        self.assertEqual(ct.signature_problems("era", "GetX()", ok, sigs), [], "a nil where nilable and a 1 where 1 or nil fit")
        self.assertEqual(ct.signature_problems("era", "GetX()", dict(ok, nils=[1, 2], returns=[False, False, 5]), sigs), [], "nil fits a 1-or-nil")
        self.assertIn("is nil", ct.signature_problems("era", "GetX()", dict(ok, nils=[3], returns=["a", 1, False]), sigs)[0])
        self.assertIn("answers 1 or nil, got True", ct.signature_problems("era", "GetX()", dict(ok, returns=[False, True, 5]), sigs)[0])
        self.assertIn("is a string, the signature says number", ct.signature_problems("era", "GetX()", dict(ok, returns=[False, 1, "5"]), sigs)[0])
        self.assertIn("4 returns, the signature has 3", ct.signature_problems("era", "GetX()", dict(ok, n=4, returns=[False, 1, 5, 6]), sigs)[0])
        self.assertEqual(ct.signature_problems("forever", "GetX()", dict(ok, n=9), sigs), [], "no signature for the client: nothing to say")
        self.assertEqual(ct.signature_problems("era", "GetItem(1)", {"api": "GetItem", "n": 0, "returns": []}, sigs), [], "an uncached item may return nothing")

    def test_a_table_return_is_checked_field_by_field(self):
        st = {"Key": {"itemID": "number", "itemLevel": "number?"}, "Info": {"itemKey": "Key", "owners": "list<string>", "name": "string?"}}
        sigs = {"GetInfo": {"forever": {"returns": ["info"], "types": ["Info"], "nilable": [1]}}, "GetAll": {"forever": {"returns": ["all"], "types": ["list<Key>"]}}}
        good = {"api": "GetInfo", "n": 1, "returns": [{"itemKey": {"itemID": 1}, "owners": []}]}
        self.assertEqual(ct.signature_problems("forever", "x", good, sigs, st), [], "an optional field may be missing")
        bad = {"api": "GetInfo", "n": 1, "returns": [{"itemKey": {"itemLevel": 2, "color": 1}, "owners": ["a", 3]}]}
        p = ct.signature_problems("forever", "x", bad, sigs, st)
        self.assertIn("return 1 (info).itemKey.color is not a field of Key", p)
        self.assertIn("return 1 (info).itemKey.itemID is missing", p)
        self.assertIn("return 1 (info).owners[2] is a number, the signature says string", p)
        self.assertEqual(ct.signature_problems("forever", "x", {"api": "GetAll", "n": 1, "returns": [{}]}, sigs, st), [], "an empty list may read back as {}")
        self.assertIn("is a string", ct.signature_problems("forever", "x", {"api": "GetAll", "n": 1, "returns": ["no"]}, sigs, st)[0])
        self.assertIn("not in structures", ct.signature_problems("forever", "x", {"api": "GetInfo", "n": 1, "returns": [{}]}, sigs, {})[0])

    def test_the_committed_recordings_fit_the_signatures_and_say_where_a_derived_call_came_from(self):
        sigs, structures = ct.load_signatures(True)
        for client in ("era", "forever"):
            with open(os.path.join(ROOT, "tools", "recordings", client + ".json")) as f: rec = json.load(f)
            self.assertIn(rec.get("rev", 1), (1, 2, 3, 4, 5))
            for label, call in rec["calls"].items():
                self.assertEqual(ct.signature_problems(client, label, call, sigs, structures), [], "%s %s" % (client, label))
                if call.get("window") or call.get("source"):
                    self.assertIn(client, sigs.get(call["api"], {}), "%s %s: a window or derived call needs a signature" % (client, label))
                src = call.get("source")
                if src is not None:
                    self.assertIn(src.get("kind"), ct.RECORDING_SOURCES, label)
                    self.assertTrue(isinstance(src.get("ref"), str) and src["ref"].strip(), label + " names where it came from")
        for api, per in sigs.items():
            for client, s in per.items():
                self.assertEqual(len(s["returns"]), len(s["types"]), api)
                self.assertTrue(s.get("ref"), api + " names its source")
                for i in (s.get("nilable") or []) + (s.get("oneornil") or []):
                    self.assertTrue(1 <= i <= len(s["returns"]), api)
                for t in s["types"]:
                    base = t[5:-1] if t.startswith("list<") else t
                    self.assertTrue(base in ct.SCALARS or base in structures, "%s names %s" % (api, t))

    def test_a_run_confirms_or_flags_a_derived_entry_and_names_a_call_off_its_signature(self):
        out = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, out)
        derived = {"api": "GetMerchantItemLink", "args": [1], "returns": ["|Hitem:1|h"], "n": 1, "window": "merchant", "source": {"kind": "authored", "ref": "test"}}
        changed = {"api": "GetLocale", "args": [], "returns": [5], "n": 1, "source": {"kind": "wiki", "ref": "test"}}
        with open(os.path.join(out, "era.json"), "w") as f:
            json.dump({"format": 1, "calls": {"GetMerchantItemLink(1)": derived, "GetLocale()": changed}}, f)
        o = io.StringIO()
        with contextlib.redirect_stdout(o):
            self.assertEqual(ct.main(["recordings", "--src", self.make(), "-o", out]), 0)
        self.assertIn("confirmed GetMerchantItemLink(1): the game agrees with the authored entry", o.getvalue())
        self.assertIn("changed  GetLocale(): the game differs from the wiki entry", o.getvalue())
        with open(os.path.join(out, "era.json")) as f: self.assertNotIn("source", json.load(f)["calls"]["GetMerchantItemLink(1)"], "the game's entry replaces it")
        bad = self.SV.replace('["GetMerchantItemLink(1)"] = { ["window"] = "merchant", ["n"] = 1, ["values"] = { { ["type"] = "string"', '["GetMerchantItemLink(1)"] = { ["window"] = "merchant", ["n"] = 1, ["values"] = { { ["type"] = "number", ["value"] = 7 }, { ["type"] = "string"')
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        with open(os.path.join(d, "CTProbe.lua"), "w") as f: f.write(bad)
        o = io.StringIO()
        with contextlib.redirect_stdout(o):
            ct.main(["recordings", "--src", os.path.join(d, "CTProbe.lua"), "-o", out])
        self.assertIn("differs from signature  GetMerchantItemLink(1): return 1 (link) is a number", o.getvalue())

    def test_a_recording_without_tags_still_loads(self):
        _, rec, _ = ct.probe_recordings(Recordings.make(Recordings(), None)[1])
        self.assertTrue(rec["calls"])
        self.assertFalse([c for c in rec["calls"].values() if "window" in c], "a v3 probe file has no tags")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_the_offline_runner_reads_a_rev_2_file_with_tags(self):
        root = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, root)
        for name in ("CheckThat", "tests"):
            os.symlink(os.path.join(ROOT, name), os.path.join(root, name))
        os.makedirs(os.path.join(root, "tools", "recordings"))
        for name in os.listdir(os.path.join(ROOT, "tools")):
            if name != "recordings":
                os.symlink(os.path.join(ROOT, "tools", name), os.path.join(root, "tools", name))
        with open(os.path.join(ROOT, "tools", "recordings", "era.json")) as f: rec = json.load(f)
        rec["rev"] = 2; rec["calls"]["GetItemInfo(6948)"]["window"] = "merchant"
        with open(os.path.join(root, "tools", "recordings", "era.json"), "w") as f: json.dump(rec, f)
        spec = {"toc": "tests/fixtures/MockAddon/Rec_Vanilla.toc", "level": 5, "mocks": {"GetItemInfo": {"recording": "GetItemInfo(6948)"}},
                "steps": [{"call": {"addon": "MockAddon", "entry": "info_old", "args": [6948]}, "returns": ["Hearthstone"]}]}
        with open(os.path.join(root, "spec.json"), "w") as f: json.dump(spec, f)
        p = subprocess.run(["luajit", os.path.join(root, "tools", "entry_runner.lua"), os.path.join(root, "spec.json")], capture_output=True, text=True, cwd=root)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        rec["rev"] = 3; rec["calls"]["gear:GetItemInfo(6948)"] = dict(rec["calls"]["GetItemInfo(6948)"])
        rec["calls"]["gear:GetItemInfo(6948)"]["returns"] = ["Gear stone"] + rec["calls"]["GetItemInfo(6948)"]["returns"][1:]
        with open(os.path.join(root, "tools", "recordings", "era.json"), "w") as f: json.dump(rec, f)
        spec["mocks"] = {"GetItemInfo": {"recording": "gear:GetItemInfo(6948)"}}; spec["steps"][0]["returns"] = ["Gear stone"]
        with open(os.path.join(root, "spec.json"), "w") as f: json.dump(spec, f)
        p = subprocess.run(["luajit", os.path.join(root, "tools", "entry_runner.lua"), os.path.join(root, "spec.json")], capture_output=True, text=True, cwd=root)
        self.assertEqual(p.returncode, 0, "a rev 3 file and a scene label: " + p.stdout + p.stderr)

class ContributeRecordings(unittest.TestCase):
    """ct.py recordings --contribute: what a run offers the bundled recordings, printed as a pull request body, never written."""

    CONTRIBUTE_SV = '''CTProbeDB = {
["fixtures"] = {
["GetBuildInfo()"] = { ["n"] = 4, ["values"] = { { ["type"] = "string", ["value"] = "1.60.1" }, { ["type"] = "string", ["value"] = "71139" }, { ["type"] = "string", ["value"] = "Nov 24 2026" }, { ["type"] = "number", ["value"] = 16001 } } },
["C_Container.GetContainerNumSlots(0)"] = { ["n"] = 1, ["values"] = { { ["type"] = "number", ["value"] = 20 } } },
["C_Item.GetItemInfo(6948)"] = { ["n"] = 1, ["values"] = { { ["type"] = "string", ["value"] = "Hearthstone" } } },
["C_Item.GetItemInfo(12785)"] = { ["n"] = 1, ["values"] = { { ["type"] = "number", ["value"] = 5 } } },
["GetFlag(true, 5)"] = { ["n"] = 1, ["values"] = { { ["type"] = "boolean", ["value"] = true } } },
},
}
'''

    BUNDLED_ONLY_SV = '''CTProbeDB = {
["fixtures"] = {
["GetBuildInfo()"] = { ["n"] = 4, ["values"] = { { ["type"] = "string", ["value"] = "1.60.1" }, { ["type"] = "string", ["value"] = "71139" }, { ["type"] = "string", ["value"] = "Nov 24 2026" }, { ["type"] = "number", ["value"] = 16001 } } },
["C_Container.GetContainerNumSlots(0)"] = { ["n"] = 1, ["values"] = { { ["type"] = "number", ["value"] = 20 } } },
},
}
'''

    def make(self, text):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        path = os.path.join(d, "CTProbeDB.lua")
        with open(path, "w") as f: f.write(text)
        return path

    def contribute(self, text):
        """(slice, everything printed) of a --contribute run: the JSON between the markers, or None when it printed none."""
        path = self.make(text)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            code = ct.main(["recordings", "--src", path, "--contribute"])
        out = buf.getvalue()
        self.assertEqual(code, 0, out)
        if "---8<--- contribute:forever\n" not in out:
            return None, out
        return json.loads(out.split("---8<--- contribute:forever\n", 1)[1].split("\n---8<---", 1)[0]), out

    def test_contribute_prints_the_new_and_changed_calls_and_names_the_rest(self):
        """--contribute offers what a maintainer does not have yet: a new call, and one the bundled entry knows in another shape. A
        call that matches, or that does not fit its signature, is named instead and stays out."""
        bundled = os.path.join(ROOT, "tools", "recordings", "forever.json")
        with open(bundled, "rb") as f: before = f.read()
        part, out = self.contribute(self.CONTRIBUTE_SV)
        self.assertEqual((part["client"], part["build"]), ("forever", "1.60.1.71139"))
        self.assertEqual(sorted(part["calls"]), ["C_Item.GetItemInfo(6948)", "GetFlag(true, 5)"],
                         "a new call and one the bundled entry holds in another shape")
        self.assertEqual(part["calls"]["GetFlag(true, 5)"], {"api": "GetFlag", "args": [True, 5], "returns": [True], "n": 1})
        self.assertNotIn("C_Container.GetContainerNumSlots(0)", part["calls"], "a call the bundled recording matches is not sent again")
        self.assertIn("already recorded", out)
        self.assertIn("changes ", out)
        self.assertIn("differs from signature", out); self.assertIn("C_Item.GetItemInfo(12785)", out)
        self.assertNotIn("C_Item.GetItemInfo(12785)", part["calls"], "a call that does not fit its signature waits for the signature to be looked at")
        with open(bundled, "rb") as f: self.assertEqual(f.read(), before, "--contribute writes no file")

    def test_contribute_prints_no_slice_when_the_run_adds_no_call(self):
        part, out = self.contribute(self.BUNDLED_ONLY_SV)
        self.assertIsNone(part, "no markers, so there is nothing to paste")
        self.assertIn("nothing new", out); self.assertIn("already recorded", out)

    def test_contribute_needs_no_output_folder_in_an_installed_copy(self):
        """A developer runs the installed tools, where a write needs -o; --contribute only prints, so it asks for none."""
        with unittest.mock.patch.object(ct, "ROOT", os.path.join(tempfile.mkdtemp(), "installed")):
            part, out = self.contribute(self.CONTRIBUTE_SV)
        self.assertEqual(sorted(part["calls"]), ["C_Container.GetContainerNumSlots(0)", "C_Item.GetItemInfo(6948)", "GetFlag(true, 5)"],
                         "an installed copy carries no recording to compare with, so every call the run fits is offered")

class EmptyCalls(unittest.TestCase):
    """#372: the "answered nothing" report and the /ctp record lines it suggests."""

    def test_ui_failure_counts_survive_merges_and_cannot_suggest_recording(self):
        failed = {"name": "GetExample", "count": 2, "uiSourceError": True}
        default = {"name": "GetExample", "count": 1, "args": ["private"], "defaulted": True}
        for first, last in [(default, failed), (failed, default)]:
            calls = ct.merge_empty_calls([first], [last])
            self.assertEqual(calls, [{**failed, "count": 3}])
            self.assertEqual(ct.probe_lines(calls)[0], [])
            self.assertIn("UI source", ct.probe_lines(calls)[1][0][1])
            self.assertNotIn("record", ct.empty_call_report(calls))
            drift = {"drift": [{"flavor": "classic-era", "step": "x", "run": 1, "predicted": "pass", "actual": "fail"}]}
            self.assertNotIn("GetExample", str(ct.capture_drift_commands(drift, {"era": calls})))
            got = {"clients": ["era"], "results": [{"client": "era", "ok": True}], "emptyCalls": {"era": calls}}
            confidence = ct.confidence_report(got)
            self.assertEqual(confidence["era"]["level"], "PARTIAL")
            self.assertEqual(confidence["era"]["unmodeledStubs"], [])
            self.assertIn("UI source", ct.confidence_text(confidence))
            self.assertIn("UI source", ct.strict_test_failures(got, [])[0])

    def test_a_ui_failure_names_its_place_and_files_that_did_not_load_are_listed(self):
        failed = {"name": "GetExample", "count": 1, "uiSourceError": True, "at": "Interface/AddOns/Blizzard_A/B.lua:2"}
        calls = ct.merge_empty_calls([{"name": "GetExample", "count": 1}], [failed])
        self.assertEqual(calls[0]["at"], failed["at"])
        self.assertIn("at Interface/AddOns/Blizzard_A/B.lua:2", ct.empty_call_report(calls))
        got = {"clients": ["era"], "results": [{"client": "era", "ok": True}], "uiSourceNotLoaded": {"era": ["Blizzard_A/C.lua"]}}
        self.assertIn("did not load: Blizzard_A/C.lua", ct.confidence_text(ct.confidence_report(got)))

    def test_call_text_writes_lua_literals_or_marks_unknown_arguments(self):
        self.assertEqual(ct.call_text({"name": "GetCVar", "args": ["minimapZoom"]}), 'GetCVar("minimapZoom")')
        self.assertEqual(ct.call_text({"name": "C_Map.GetMapInfo", "args": [1415, True, 2.5]}), "C_Map.GetMapInfo(1415, true, 2.5)")
        self.assertEqual(ct.call_text({"name": "IsInGroup", "args": {}}), "IsInGroup()", "an empty Lua table comes back as a dict: no arguments")
        self.assertEqual(ct.call_text({"name": "UnitAura"}), "UnitAura(...)", "arguments that were not plain")

    def test_merge_adds_counts_and_keeps_the_first_arguments(self):
        got = ct.merge_empty_calls([{"name": "GetCVar", "count": 2, "args": ["a"]}], [{"name": "GetCVar", "count": 1, "args": ["b"]}, {"name": "A", "count": 1}])
        self.assertEqual(got, [{"name": "A", "count": 1}, {"name": "GetCVar", "count": 3, "args": ["a"]}])

    def test_report_lists_the_most_called_first_and_is_empty_without_calls(self):
        self.assertEqual(ct.empty_call_report([]), "")
        text = ct.empty_call_report([{"name": "A", "count": 1, "args": []}, {"name": "GetCVar", "count": 4, "args": ["x"]}])
        self.assertIn("answered nothing: 2 game function(s)", text)
        self.assertLess(text.index("GetCVar"), text.index("  A "))

    def test_probe_lines_keep_what_ctprobe_records_and_say_why_the_rest_is_left_out(self):
        lines, left = ct.probe_lines([{"name": "GetCVar", "count": 1, "args": ["minimapZoom"]}, {"name": "PlaySound", "count": 1, "args": [5]},
                                      {"name": "UnitLevel", "count": 1, "args": ["player"]}, {"name": "C_Item.GetItemInfo", "count": 1},
                                      {"name": "GetQuestReward", "count": 1, "args": [1]}])
        self.assertEqual(lines, ['/ctp record GetCVar("minimapZoom")'])
        lines2, left2 = ct.probe_lines([{"name": "GetSpellInfo", "count": 1, "args": ["Éclair"]}, {"name": "GetX", "count": 1, "args": ['a"b']},
                                      {"name": "GetY", "count": 1, "args": ["a\\b"]}])
        self.assertEqual(lines2, ['/ctp record GetSpellInfo("Éclair")'], "text as it is, no JSON escape")
        self.assertEqual([n for n, _ in left2], ["GetX", "GetY"])
        self.assertEqual([n for n, _ in left], ["PlaySound", "UnitLevel", "C_Item.GetItemInfo", "GetQuestReward"])


class NextStep(unittest.TestCase):
    """Each command of the main path ends with the one command to run next, on stderr (ct.next_step)."""

    def hint(self, argv, code):
        with unittest.mock.patch.dict(ct.PARSED, clear=True), unittest.mock.patch.object(ct, "cmd_check", return_value=code), tempfile.TemporaryDirectory() as empty:
            argv = [empty if x == "EMPTY" else x for x in argv]
            with unittest.mock.patch("sys.stdout", io.StringIO()), unittest.mock.patch("sys.stderr", io.StringIO()):
                try:
                    ct.main(argv)
                except (SystemExit, OSError, ValueError):
                    pass
            return ct.next_step(argv, code)

    def test_the_next_command(self):
        for argv, code, want in ((["test", "--client", "era", "EMPTY"], 0, "ct check "), (["test", "EMPTY"], 1, "--name TEXT"), (["validate", "no.yaml"], 0, "ct check ADDON_FOLDER no.yaml"),
                                 (["validate", "no.yaml"], 1, "ct validate no.yaml"), (["collect", "--src", "no", "--dest", "EMPTY"], 0, "ct doctor")):
            with self.subTest(argv=argv, code=code):
                self.assertIn(want, self.hint(argv, code))

    def test_no_hint(self):
        for argv, code in ((["test", "EMPTY", "--format=json"], 0), (["test", "EMPTY"], 2), (["decode", "x"], 0)):
            with self.subTest(argv=argv, code=code):
                self.assertIsNone(self.hint(argv, code))

    def test_the_hint_stays_off_stdout(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "bad.yaml")
            with open(path, "w", encoding="utf-8") as f:
                f.write("ct: 1\n")
            p = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "ct.py"), "validate", path], capture_output=True, text=True)
        self.assertEqual(p.returncode, 1)
        self.assertNotIn("Next:", p.stdout)
        self.assertIn("Next: fix the first error above", p.stderr)


FORKS = os.name != "nt"   # tools/fork_tests.lua has no copies of a process on Windows

@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class SharedLoad(unittest.TestCase):
    """Tests with equal options share one load (tools/fork_tests.lua). CT_FORK=1 shares also in a file with state that cannot be compared."""
    def setUp(self):
        patch = unittest.mock.patch.dict(os.environ, CT_FORK="1")
        patch.start(); self.addCleanup(patch.stop)

    def test_a_file_that_uses_ffi_shares_only_with_ct_fork_1(self):
        # A shared test runs in another process than the one that read the test file.
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            for suffix, number in (("Vanilla", 11509), ("Camelot", 16001)):
                Path(folder, "One_%s.toc" % suffix).write_text("## Interface: %d\nCore.lua\n" % number)
            Path(folder, "Core.lua").write_text("")
            Path(folder, "tests", "test_one.lua").write_text("""local ct = ...
local ffi = require("ffi")
pcall(ffi.cdef, "int getpid(void);")
local first = ffi.C.getpid()
for i = 1, 3 do
    ct.test("test " .. i, function(ctx)
        ctx.ok(type(ctx) == "table", "a call that ct test observes")
        assert(ffi.C.getpid() ~= first, "not shared")
    end)
end
""")
            for mode, shared in (("1", True), ("0", False), (None, False)):
                with self.subTest(mode):
                    if mode is None: os.environ.pop("CT_FORK")
                    else: os.environ["CT_FORK"] = mode
                    got = ct.addon_tests(folder)["results"]
                    self.assertEqual([r["ok"] for r in got], [shared] * 6)
                    for r in got:
                        if not shared: self.assertIn("not shared", r["detail"])

    def test_the_default_gives_the_results_of_a_load_for_each_test(self):
        # (file level, what test a does, what test b finds, whether they share)
        kinds = {
            "nothing": ("", "", "true", True),
            "a wrapped coroutine": ("local next = coroutine.wrap(function() for i = 1, 9 do coroutine.yield(i) end end)", "next()", "next() == 2", False),
            "a coroutine": ("local co = coroutine.create(function() for i = 1, 9 do coroutine.yield(i) end end)", "coroutine.resume(co)",
                            "select(2, coroutine.resume(co)) == 2", False),
            "a coroutine of one test": ("", "coroutine.wrap(function() coroutine.yield() end)()", "true", True),
            "a coroutine made by a test": ("local co", "co = coroutine.create(function() end)", "co ~= nil", False),
            "a weak table": ("local held = setmetatable({}, { __mode = 'v' })", "held[1] = ct", "held[1] == ct", False),
            "a function environment": ("local env = { n = 0 }; local f = setfenv(function() n = n + 1; return n end, env)", "f()", "f() == 2", False),
            "a field of ct": ("", "ct.seen = 1", "ct.seen == 1", False),
            "a table in a field of ct": ("ct.box = { n = 0 }", "ct.box.n = 1", "ct.box.n == 1", False),
            "the metatable of ct": ("", "setmetatable(ct, { __index = { seen = 1 } })", "ct.seen == 1", False),
            "a key with the name of a library": ("local row = { debug = true, io = 1 }", "", "row.debug", True),
            "a library under another name": ("local files = io", "", "true", False),
            "a text to stderr": ("local n = 0", "n = 1; io.stderr:write('once ')", "n == 1", False),
            "its own random numbers": ("math.randomseed(42)", "", "true", False),
            "io after a text that looks like a comment": ("local dash = '--'; local open = io.open", "", "true", False),
            "a close number": ("local n = 1", "n = 1 + 1e-15", "n > 1", False),
            "a text like another": ("local t = { '1' }", "t[1] = 1", "t[1] == 1", False),
            "a local": ("local n = 0", "n = n + 1", "n == 1", False)}
        for kind, (top, change, check, shares) in kinds.items():
            with self.subTest(kind), tempfile.TemporaryDirectory() as folder:
                os.mkdir(os.path.join(folder, "tests"))
                Path(folder, "One.toc").write_text("## Interface: 11509\nCore.lua\n")
                Path(folder, "Core.lua").write_text("")
                Path(folder, "tests", "test_one.lua").write_text(
                    "local ct = ...\nlocal say = io.write\n%s\nct.test('a', function() %s; say(math.random(1000000), ' ') end)\n"
                    "ct.test('b', function() assert(%s); say(math.random(1000000), ' ') end)\nct.test('c', function() say(math.random(1000000), ' ') end)\n" % (top, change, check))
                got = {}
                for mode in ("CT_FORK=0", "CT_ZYGOTE=0", None):   # None: a copy of a prepared client for each test (tools/ct_zygote.lua)
                    out, err = io.StringIO(), io.StringIO()
                    os.environ.pop("CT_FORK", None)
                    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err), \
                            unittest.mock.patch.dict(os.environ, dict([mode.split("=")] if mode else [])):
                        code = ct.main(["test", folder, "--format", "json", "--timing"])
                    got[mode] = (code, out.getvalue())
                    self.assertEqual(got["CT_FORK=0"], got[mode], mode)
                    self.assertEqual("3 shared results used" in err.getvalue(), mode == "CT_ZYGOTE=0" and shares and FORKS, err.getvalue())
                self.assertEqual(got[None][0], 0, got[None][1])
                numbers = re.findall(r"\b\d+ ", json.dumps(json.loads(got[None][1])["outputs"]))
                self.assertEqual(len(numbers), 3, got[None][1])
                if "42" not in top:
                    self.assertEqual(len(set(numbers)), 1, got[None][1])   # each test starts from the same random numbers

    @unittest.skipUnless(FORKS, "needs copies of a process")
    def test_a_crashed_test_never_runs_again_in_a_new_group(self):
        # d crashes in the first group of a, c and d. b makes the result of c stale, so c starts a new group.
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            Path(folder, "One.toc").write_text("## Interface: 11509\n## SavedVariables: OneDB\nCore.lua\n")
            Path(folder, "Core.lua").write_text("")
            Path(folder, "tests", "test_one.lua").write_text("""local ct = ...
local open, exit, count = io.open, os.exit, 0
ct.test("a", function() end)
ct.test("b", { savedVariables = { OneDB = {} } }, function() count = 1 end)
ct.test("c", function() assert(count == 1) end)
ct.test("d", function()
    local f = open(%r)
    if not f then open(%r, "w"):close(); exit(7) end
end)
ct.test("e", function() end)
""" % ((os.path.join(folder, "seen"),) * 2))
            got = ct.addon_tests(folder)["results"]
            self.assertEqual([r["ok"] for r in got], [True, True, True, False, True], got)

    def test_a_load_that_changes_a_value_of_the_file_is_not_shared(self):
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            Path(folder, "One.toc").write_text("## Interface: 11509\nCore.lua\n")
            Path(folder, "Core.lua").write_text("Row.n = Row.n + 1\n")
            Path(folder, "tests", "test_one.lua").write_text(
                "local ct = ...\nRow = { n = 0 }\n"
                "local say = io.write\nct.test('a', function() say(Row.n, ' ') end)\nct.test('b', function() say(Row.n, ' ') end)\n")
            got = []
            for mode in ("0", None):
                if mode is None: os.environ.pop("CT_FORK")
                else: os.environ["CT_FORK"] = mode
                got.append(re.findall(r"\d+ ", str(ct.addon_tests(folder)["outputs"])))
            self.assertEqual(got[0], got[1])
            self.assertEqual(len(set(got[1])), 2, got)

    TESTS = """local ct = ...
local count, opts = 0, { savedVariables = { SharedDB = { n = 5 } } }
local helper = require("helper")
Made = { n = 0 }
ct.test("first", function(ctx) assert(Loads == 1); Loads = 9; Leak = true; print("printed by first"); CreateFrame("Frame", "SharedLeak") end)
ct.test("clean", function(ctx) assert(Loads == 1 and Leak == nil and SharedLeak == nil and SharedDB.n == 1); SharedDB.n = 7 end)
ct.test("fails", function(ctx) assert(SharedDB.n == 1); error("on purpose") end)
ct.test("other options", opts, function(ctx) assert(SharedDB.n == 5) end)
ct.test("other options again", opts, function(ctx) assert(SharedDB.n == 5); ctx.reload(); assert(Loads == 1) end)
ct.test("counts one", function(ctx) count = count + 1; assert(count == 1) end)
ct.test("counts two", function(ctx) count = count + 1; assert(count == 2) end)
ct.test("sees two", function(ctx) assert(count == 2 and Leak == nil) end)
ct.test("changes a module", function(ctx) require("helper").n = 1 end)
ct.test("sees the module", function(ctx) assert(helper.n == nil, "module changed") end)
ct.test("changes a global of the file", function(ctx) Made.n = 1 end)
ct.test("sees the global", function(ctx) assert(Made.n == 0, "global changed") end)
"""

    def test_results_match_a_load_for_each_test(self):
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            for suffix, number in (("Vanilla", 11509), ("Camelot", 16001)):
                Path(folder, "Shared_%s.toc" % suffix).write_text("## Interface: %d\n## SavedVariables: SharedDB\nCore.lua\n" % number)
            Path(folder, "Core.lua").write_text("Loads = (Loads or 0) + 1\nSharedDB = SharedDB or { n = 1 }\n"
                "local f = CreateFrame('Frame'); f:RegisterEvent('ADDON_LOADED')\n"
                "f:SetScript('OnEvent', function() SharedDB = SharedDB or { n = 1 } end)\nprint('printed by the load')\n")
            Path(folder, "tests", "test_shared.lua").write_text(self.TESTS)
            Path(folder, "tests", "helper.lua").write_text("return {}\n")
            got = {}
            for mode in ("0", "1"):
                with unittest.mock.patch.dict(os.environ, CT_FORK=mode):
                    got[mode] = ct.addon_tests(folder)
            self.assertEqual(got["0"]["results"], got["1"]["results"])
            for key in ("nilReads", "handledErrors", "builds"):
                self.assertEqual(got["0"][key], got["1"][key], key)
            failed = [r["name"] for r in got["1"]["results"] if not r["ok"]]
            self.assertEqual(failed, ["fails", "sees the module", "sees the global"] * 2)

    def test_a_test_between_two_groups_can_change_what_the_next_one_reads(self):
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            Path(folder, "One.toc").write_text("## Interface: 11509\n## SavedVariables: OneDB\nCore.lua\n")
            Path(folder, "Core.lua").write_text("")
            Path(folder, "tests", "test_one.lua").write_text(
                "local ct = ...\nlocal count = 0\nct.test('first', function() assert(count == 0) end)\n"
                "ct.test('own options', { savedVariables = { OneDB = {} } }, function() count = count + 1 end)\n"
                "ct.test('reads it', function() assert(count == 1) end)\n")
            self.assertEqual([r["ok"] for r in ct.addon_tests(folder)["results"]], [True, True, True])

    def test_timing_counts_the_work_and_leaves_the_report_alone(self):
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            for suffix, number in (("Vanilla", 11509), ("Camelot", 16001)):
                Path(folder, "One_%s.toc" % suffix).write_text("## Interface: %d\nCore.lua\n" % number)
            Path(folder, "Core.lua").write_text("")
            Path(folder, "tests", "test_one.lua").write_text("""local ct = ...
local count = 0
ct.test("secret name a", function() end)
ct.test("secret name b", function(ctx) ctx.reload() end)
ct.test("secret name c", function() print("printed text"); count = count + 1 end)
ct.test("secret name d", function(ctx) assert(count == 1); ctx.advance(1); error("on purpose") end)
""")
            got = {}
            for fork in ("0", "1"):
                os.environ["CT_FORK"] = fork
                for timing in ((), ("--timing",)):
                    out, err = io.StringIO(), io.StringIO()
                    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                        code = ct.main(["test", folder, "--format", "json", "--confidence", *timing])
                    got[fork, bool(timing)] = code, out.getvalue(), err.getvalue()
                self.assertEqual(got[fork, False][:2], got[fork, True][:2])
                self.assertEqual(got[fork, True][0], 1)
                self.assertNotIn("Time in test files", got[fork, False][2])
                text = got[fork, True][2]
                self.assertNotIn("secret name", text)
                self.assertNotIn("printed text", text)
                rows = re.findall(r"(era|forever) +tests/test_one\.lua: (\d+) client loads?, (\d+) reloads?, (\d+) frame steps", text)
                self.assertEqual(sorted(r[0] for r in rows), ["era", "forever"])
                # Shared: one load for a, b and the discarded try of c, then one for c and one for d.
                self.assertEqual([r[1:3] for r in rows], [("3" if fork == "1" else "4", "1")] * 2, text)
                self.assertTrue(all(int(r[3]) >= 32 for r in rows), text)
                shared = text.count("2 shared results used, 1 discarded (a test left state behind: 1)")
                self.assertEqual(shared, 2 if fork == "1" else 0, text)

    def test_a_copy_that_crashes_fails_its_test_and_is_not_run_again(self):
        # Each test crashes on its first run only: a second run would pass and hide it (#1253).
        for crash, reason in (("ffi.C.raise(9)", "it ended with signal 9"), ("ffi.C._exit(7)", "it ended with exit code 7"),
                              ("ffi.C._exit(0)", "it gave no result")):
            with self.subTest(crash), tempfile.TemporaryDirectory() as folder:
                os.mkdir(os.path.join(folder, "tests"))
                for suffix, number in (("Vanilla", 11509), ("Camelot", 16001)):
                    Path(folder, "One_%s.toc" % suffix).write_text("## Interface: %d\nCore.lua\n" % number)
                Path(folder, "Core.lua").write_text("OneLoaded = true\n")
                Path(folder, "tests", "test_one.lua").write_text("""local ct = ...
local ffi, open = require("ffi"), io.open
pcall(ffi.cdef, "int raise(int s); void _exit(int code);")
local seen = %r .. ct.client
ct.test("before", function() if not OneLoaded then error("not loaded") end end)
ct.test("crashes once", function()
    local f = open(seen)
    if not f then open(seen, "w"):close(); %s end
end)
ct.test("fails", function() error("on purpose") end)
ct.test("after", function() if not OneLoaded then error("not loaded") end end)
""" % (os.path.join(folder, "seen-"), crash))
                got = ct.addon_tests(folder)["results"]
                self.assertEqual([r["ok"] for r in got], [True, False, False, True] * 2)
                for r in got[1::4]:
                    self.assertIn("did not finish: " + reason, r["detail"])
                for r in got[2::4]:
                    self.assertIn("on purpose", r["detail"])

    def test_timing_counts_a_shared_result_when_the_report_uses_it(self):
        # One load for the group, one for the test between and, when that one changes state, one more for the last test (#1263).
        for change, loads, line in (("count = count + 1", 3, "1 shared result used, 0 discarded, 1 thrown away later (another test changed the state)"),
                                    ("local _ = count", 2, "2 shared results used, 0 discarded")):
            with self.subTest(change), tempfile.TemporaryDirectory() as folder:
                os.mkdir(os.path.join(folder, "tests"))
                for suffix, number in (("Vanilla", 11509), ("Camelot", 16001)):
                    Path(folder, "One_%s.toc" % suffix).write_text("## Interface: %d\n## SavedVariables: OneDB\nCore.lua\n" % number)
                Path(folder, "Core.lua").write_text("")
                Path(folder, "tests", "test_one.lua").write_text(
                    "local ct = ...\nlocal count = 0\nct.test('first', function() assert(count == 0) end)\n"
                    "ct.test('own options', { savedVariables = { OneDB = {} } }, function() %s end)\n"
                    "ct.test('last', function() assert(count <= 1) end)\n" % change)
                got = []
                for more in ((), ("--timing",)):
                    out, err = io.StringIO(), io.StringIO()
                    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                        code = ct.main(["test", folder, "--format", "json", *more])
                    got.append((code, out.getvalue()))
                self.assertEqual(got[0], got[1])
                self.assertEqual(got[0][0], 0, got[0][1])
                text = [row.strip() for row in err.getvalue().splitlines()]
                self.assertEqual(text.count(line), 2, err.getvalue())
                self.assertEqual(len([row for row in text if ": %d client loads, 0 reloads" % loads in row]), 2, err.getvalue())

    def test_timing_measures_a_run_that_reports_no_seconds(self):
        # The live preview starts the process itself (tools/visual/live.py).
        def slow(cmd, cwd=None, timeout=None, **_):
            time.sleep(.05)
            return subprocess.CompletedProcess(cmd, 1, "", "")
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            Path(folder, "One.toc").write_text("## Interface: 11509\nCore.lua\n")
            Path(folder, "Core.lua").write_text("")
            Path(folder, "tests", "test_one.lua").write_text("local ct = ...\nct.test('a', function() end)\n")
            with unittest.mock.patch.object(ct, "run_luajit", slow):
                rows = ct.addon_tests(folder, timing=True)["timing"]
        self.assertGreaterEqual(rows[0]["seconds"], .05)

    def test_a_crashed_copy_stays_failed_when_a_test_between_changes_state(self):
        # c crashes on its first run only and shares a load with a. b has its own options and changes what c reads (#1264).
        def files(folder, c, between=True):
            os.mkdir(os.path.join(folder, "tests"))
            for suffix, number in (("Vanilla", 11509), ("Camelot", 16001)):
                Path(folder, "One_%s.toc" % suffix).write_text("## Interface: %d\n## SavedVariables: OneDB\nCore.lua\n" % number)
            Path(folder, "Core.lua").write_text("OneLoaded = true\n")
            Path(folder, "tests", "test_one.lua").write_text("""local ct = ...
local ffi, open = require("ffi"), io.open
pcall(ffi.cdef, "int raise(int s); void _exit(int code);")
local runs, count = %r .. ct.client, 0
local function crash_once()
    local f = open(runs)
    if f then f:close() end
    local g = open(runs, "a"); g:write("x"); g:close()
    if not f then ffi.C._exit(7) end
end
ct.test("a", function() assert(OneLoaded) end)
%sct.test("c", function() %s end)
ct.test("d", function() assert(OneLoaded) end)
""" % (os.path.join(folder, "runs-"), 'ct.test("b", { savedVariables = { OneDB = {} } }, function() count = count + 1 end)\n' if between else "", c))

        def run(folder, *more):
            out, err = io.StringIO(), io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                code = ct.main(["test", folder, "--format", "json", *more])
            return code, json.loads(out.getvalue())["tests"]

        for timing in ((), ("--timing",)):
            for between in (True, False):
                with self.subTest(timing=timing, between=between), tempfile.TemporaryDirectory() as folder:
                    files(folder, "crash_once()", between)
                    code, got = run(folder, *timing)
                    names = ["a", "b", "c", "d"] if between else ["a", "c", "d"]
                    self.assertEqual(code, 1)
                    self.assertEqual([(r["client"], r["name"], r["ok"]) for r in got],
                                     [(cl, n, n != "c") for cl in ("era", "forever") for n in names])
                    for r in got:
                        if r["name"] == "c": self.assertIn("did not finish: it ended with exit code 7", r["detail"])
                    for cl in ("era", "forever"):
                        self.assertEqual(Path(folder, "runs-" + cl).read_text(), "x", "c ran once")
            # A shared result that did not crash is stale after b: c has to see the change.
            with self.subTest(timing=timing, c="sees b"), tempfile.TemporaryDirectory() as folder:
                files(folder, "assert(count == 1)")
                code, got = run(folder, *timing)
                self.assertEqual((code, [r["ok"] for r in got]), (0, [True] * 8))

    def test_a_result_counts_only_when_its_copy_ended_normally(self):
        script = """local path, dir = "tools/fork_tests.lua", arg[1]
local ffi = require("ffi")
ffi.cdef("int raise(int s); int kill(int pid, int s); int getppid(void);")
local f = assert(io.open(path)); local text = f:read("*a"); f:close()
local function change(from, to)
    local a, b = text:find(from, 1, true)
    return assert(loadstring(text:sub(1, assert(a, from) - 1) .. to .. text:sub(b + 1)))()
end
local plain = change("local M = {}", "local M = {}")
local late = change("C._exit(0) end", "C._exit(7) end") -- after the result is complete
local cut = change("f:write(text)", "f:write(text:sub(1, -2))")
local lost = change("got ~= pid", "true")
local function call(Fork, fn)
    local r, why, broken = Fork.call(fn, dir .. "/call")
    print("call", r and r.n or "nil", why or "-", broken and "broken" or "-")
end
call(plain, function() return { n = 1 } end)
call(plain, function() return nil end)
call(plain, function() ffi.C.raise(9) end)
call(late, function() return { n = 1 } end)
call(cut, function() return { n = 1 } end)
call(lost, function() return { n = 1 } end)
local function run(Fork, fn)
    local tests, current = { { 1 }, { 2 }, { 3 } }
    local results, broken, why, printed = Fork.run(tests, dir .. "/run", function(forkPoint)
        io.write("load ")
        forkPoint()
        io.write("test", current[1], " ")
        fn(current[1])
        return { n = current[1] }
    end, function(test) current = test end, {}, {})
    local n = {}
    for _, test in ipairs(tests) do n[#n + 1] = results[test] and results[test].n .. "[" .. results[test].printed .. "]" or "-" end
    print("run", table.concat(n, ","), broken and broken[1] or "-", why or "-", broken and printed or "-")
end
run(plain, function() end)
run(plain, function(n) if n == 2 then io.flush(); ffi.C.raise(9) end end)
run(late, function() end)
run(cut, function() end)
run(plain, function(n) if n == 2 then ffi.C.kill(ffi.C.getppid(), 9) end end)
"""
        with tempfile.TemporaryDirectory() as folder:
            Path(folder, "run.lua").write_text(script)
            env = {k: v for k, v in os.environ.items() if k != "CT_FORK"}
            run = subprocess.run(["luajit", os.path.join(folder, "run.lua"), folder], cwd=ROOT, env=env, capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stderr)
            lines = [line.split("\t") for line in run.stdout.splitlines()]
            self.assertEqual(lines[:6], [
                ["call", "1", "-", "-"], ["call", "nil", "it gave no result", "-"], ["call", "nil", "it ended with signal 9", "broken"],
                ["call", "nil", "it ended with exit code 7", "broken"], ["call", "nil", "it wrote an incomplete result", "broken"],
                ["call", "nil", "its end could not be read", "broken"]])
            self.assertEqual(lines[6:10], [
                ["run", "1[load test1 ],2[load test2 ],3[load test3 ]", "-", "-", "-"], ["run", "1[load test1 ],-,-", "2", "it ended with signal 9", "load test2 "],
                ["run", "-,-,-", "1", "it ended with exit code 7", "load test1 "], ["run", "-,-,-", "1", "it wrote an incomplete result", "load test1 "]])
            self.assertEqual(lines[10][3], "it ended with signal 9")

    def test_item_data_is_decoded_once_for_the_copies_that_follow(self):
        # The loader stands in for the harness: one client data table whose items are built on the first read.
        script = """local Fork, dir = dofile("tools/fork_tests.lua"), arg[1]
local function build(_, key)
    if key ~= "items" then return nil end
    local f = io.open(dir .. "/builds", "ab"); f:write("x"); f:close()
    return { [1] = "bundled" }
end
local data = setmetatable({ maps = {}, spells = {} }, { __index = function(t, k) local v = build(t, k); rawset(t, k, v); return v end })
package.loaded["checkthat.harvestCache"] = { client = data, absent = false }
local tests, current = {}
for i, reads in ipairs({ false, true, true, true, false, true }) do tests[i] = { reads = reads } end
local results = Fork.run(tests, dir .. "/run", function(forkPoint)
    forkPoint()
    local seen = current.reads and data.items[1] or "none"
    if current.reads then data.items[1] = "changed" end
    return { seen = seen }
end, function(test) current = test end, {}, {})
for _, test in ipairs(tests) do io.write(results[test] and results[test].seen or "missing", " ") end
"""
        with tempfile.TemporaryDirectory() as folder:
            Path(folder, "run.lua").write_text(script)
            env = {k: v for k, v in os.environ.items() if k != "CT_FORK"}
            run = subprocess.run(["luajit", os.path.join(folder, "run.lua"), folder], cwd=ROOT, env=env, capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertEqual(run.stdout.split(), ["none", "bundled", "bundled", "bundled", "none", "bundled"])
            # Once in the first copy that reads it and once in the process the other copies start from.
            self.assertEqual(Path(folder, "builds").read_text(), "xx")
            self.assertFalse(Path(folder, "run.items").exists())

    def test_options_with_a_metatable_never_share_a_load(self):
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            Path(folder, "One.toc").write_text("## Interface: 11509\n## SavedVariables: OneDB\nCore.lua\n")
            Path(folder, "Core.lua").write_text("")
            Path(folder, "tests", "test_one.lua").write_text(
                "local ct = ...\nlocal function saved(n) return setmetatable({ OneDB = { n = n } }, { __tostring = function() return 'saved' end }) end\n"
                "for i = 1, 2 do ct.test('n' .. i, { savedVariables = saved(i) }, function() assert(OneDB.n == i) end) end\n")
            self.assertEqual([r["ok"] for r in ct.addon_tests(folder)["results"]], [True, True])

    def test_two_fixtures_never_share_a_load(self):
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            Path(folder, "One.toc").write_text("## Interface: 11509\n## SavedVariables: OneDB\nCore.lua\n")
            Path(folder, "Core.lua").write_text("")
            Path(folder, "tests", "test_one.lua").write_text(
                "local ct = ...\n"
                "ct.test('a', { savedVariables = { OneDB = { a = 'b=string:c' } } }, function() assert(OneDB.a) end)\n"
                "ct.test('b', { savedVariables = { OneDB = { ['a=string:b'] = 'c' } } }, function() assert(not OneDB.a) end)\n")
            self.assertEqual([r["ok"] for r in ct.addon_tests(folder)["results"]], [True, True])


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
@unittest.skipIf(os.name == "nt", "POSIX fork zygote")
class ZygoteAndCache(unittest.TestCase):
    """Universal post-stubClient() fork zygote (tools/ct_zygote.lua), multi-slot reloads, PROTO_NOJIT budget, and binary cache (tools/bin_cache.lua)."""

    def test_zygote_parity_with_ct_fork_0_single_and_multi_slot(self):
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            for suffix, number in (("Vanilla", 11509), ("Camelot", 16001)):
                Path(folder, "Zyg_%s.toc" % suffix).write_text("## Interface: %d\n## SavedVariables: ZygDB\nCore.lua\n" % number)
            Path(folder, "Core.lua").write_text("""
ZygLoads = (ZygLoads or 0) + 1
ZygDB = ZygDB or { seen = 0 }
ZygBtn = CreateFrame("Button", "ZygBtn", UIParent)
ZygBtn:SetText("v" .. tostring(ZygDB.seen))
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, name)
    if name == "Zyg" then ZygDB = ZygDB or { seen = 0 }; ZygBtn:SetText("v" .. tostring(ZygDB.seen)) end
end)
""")
            Path(folder, "tests", "test_zyg_parity.lua").write_text("""local ct = ...
local painted = setmetatable({}, { __mode = "k" })
ct.test("weak widget table and taint parity", function(ctx)
    local tex = ZygBtn:CreateTexture()
    painted[tex] = true
    assert(ZygLoads == 1)
    assert(issecurevariable("UIParent") == true)
    assert(issecurevariable("ZygLoads") == false)
end)
ct.test("character identity and saved variables", { savedVariables = { ZygDB = { seen = 7 } }, character = { name = "ZygHero", realm = "ZygRealm" } }, function(ctx)
    local n, r = UnitName("player")
    assert(n == "ZygHero", tostring(n))
    assert(GetRealmName() == "ZygRealm", tostring(GetRealmName()))
    assert(ZygDB.seen == 7 and ZygBtn:GetText() == "v7")
end)
ct.test("reload keeps held widget, advances clock, and toggles IsFirstLoadThisSession", { savedVariables = { ZygDB = { seen = 2 } } }, function(ctx)
    local oldBtn = ZygBtn
    assert(C_Glue.IsFirstLoadThisSession() == true)
    ctx.advance(3)
    local t1 = GetTime()
    local s1 = GetSessionTime()
    ZygDB.seen = 9
    ctx.reload()
    assert(C_Glue.IsFirstLoadThisSession() == false)
    assert(GetTime() >= t1, "clock preserved across reload")
    assert(GetSessionTime() >= s1, "session time preserved across reload")
    assert(oldBtn ~= ZygBtn and oldBtn:GetText() == "v2", "held frame kept old state")
    assert(ZygBtn:GetText() == "v9", "new frame loaded saved variable")
end)
ct.test("checkThat late and missing options", { checkThat = "missing" }, function(ctx)
    assert(CheckThat == nil)
end)
""")
            Path(folder, "tests", "test_zyg_fallback.lua").write_text("""local ct = ...
local sharedCount = 0
ct.test("mutates file state", function(ctx)
    sharedCount = sharedCount + 1
    assert(sharedCount == 1)
    assert(UIParent:GetWidth() > 0, "slot 1 UIParent width")
    assert(ChatFrame1:GetFontObject() ~= nil, "slot 1 chat font")
end)
ct.test("observes mutated file state via sequential fallback", function(ctx)
    sharedCount = sharedCount + 1
    assert(sharedCount == 2)
    -- Slot 2 must retain its pre-warmed W[f] widget state after Test 1's end-of-run restoreGlobals.
    assert(UIParent:GetWidth() > 0, "slot 2 UIParent width")
    assert(ChatFrame1:GetFontObject() ~= nil, "slot 2 chat font")
    assert(ChatFrame1:GetParent() == UIParent, "slot 2 chat parent")
end)
ct.test("third sequential test past pre-warmed slot count", function(ctx)
    sharedCount = sharedCount + 1
    assert(sharedCount == 3)
    assert(UIParent:GetWidth() > 0, "fresh client UIParent width")
    assert(ChatFrame1:GetFontObject() ~= nil, "fresh client chat font")
    assert(ChatFrame1:GetParent() == UIParent, "fresh client chat parent")
end)
""")
            ref = None
            for label, extra_env in (
                ("fork0", {"CT_FORK": "0", "CT_ZYGOTE": "0"}),
                ("zygote_off", {"CT_ZYGOTE": "0"}),
                ("zygote_1slot", {"CT_ZYGOTE": "1", "CT_ZYGOTE_SLOTS": "1"}),
                ("zygote_2slot", {"CT_ZYGOTE": "1", "CT_ZYGOTE_SLOTS": "2"}),
            ):
                with self.subTest(label):
                    env = {k: v for k, v in os.environ.items() if k not in ("CT_FORK", "CT_ZYGOTE", "CT_ZYGOTE_SLOTS")}
                    env.update(extra_env)
                    with unittest.mock.patch.dict(os.environ, env, clear=True):
                        got = ct.addon_tests(folder, level=9)
                    self.assertTrue(all(r["ok"] for r in got["results"]), got["results"])
                    if ref is None:
                        ref = got
                    else:
                        for key in ("results", "nilReads", "emptyCalls", "handledErrors", "builds"):
                            self.assertEqual(got[key], ref[key], f"{label}:{key}")

    def test_zygote_crash_not_rerun_and_runaway_loop_stopped_under_nojit(self):
        with tempfile.TemporaryDirectory() as folder:
            os.mkdir(os.path.join(folder, "tests"))
            Path(folder, "Safe.toc").write_text("## Interface: 11509\nCore.lua\n")
            Path(folder, "Core.lua").write_text("""
local f = CreateFrame("Frame")
f:RegisterEvent("MERCHANT_SHOW")
f:SetScript("OnEvent", function()
    local i = 0
    while true do i = i + 1 end
end)
""")
            runs_file = os.path.join(folder, "crash_runs")
            # io and os by a name that Fork.hidden does not see: a file that names them does not run in copies of the prepared client.
            Path(folder, "tests", "test_safe.lua").write_text("""local ct = ...
local open, exit, path, changed = _G["i" .. "o"].open, _G["o" .. "s"].exit, %r, false
ct.test("changes state after the next test crashed", function()
    changed = true
    repeat local f = open(path) until f and f:close()
end)
ct.test("crashes once", function()
    local f = open(path, "a")
    f:write("x"); f:close()
    exit(7)
end)
ct.test("runaway loop in event handler hits script budget under PROTO_NOJIT", function(ctx)
    local ok, err = pcall(ctx.fire, "MERCHANT_SHOW")
    assert(not ok and tostring(err):find("script ran too long", 1, true), "expected budget error, got " .. tostring(err))
end)
""" % runs_file)
            env = {k: v for k, v in os.environ.items() if k not in ("CT_FORK", "CT_ZYGOTE")}
            with unittest.mock.patch.dict(os.environ, env, clear=True), unittest.mock.patch.object(ct, "TEST_TIMEOUT", 15):
                got = ct.addon_tests(folder, level=9, jobs=2)["results"]
            self.assertEqual([r["ok"] for r in got], [True, False, True], got)
            self.assertIn("did not finish: it ended with exit code 7", got[1]["detail"])
            self.assertEqual(Path(runs_file).read_text(), "x", "crashing worker must not be re-run")

    def test_an_addon_that_loads_later_is_in_the_list_of_the_client(self):
        with tempfile.TemporaryDirectory() as root:
            for name, more in (("Zyg", ""), ("Later", "## LoadOnDemand: 1\n")):
                os.makedirs(os.path.join(root, name, "tests"))
                Path(root, name, name + ".toc").write_text("## Interface: 11509\n%sCore.lua\n" % more)
                Path(root, name, "Core.lua").write_text("%sLoads = (%sLoads or 0) + 1\n" % (name, name))
            Path(root, "Zyg", "tests", "test_later.lua").write_text("""local ct = ...
ct.test("loads once", function(ctx)
    local function check()
        assert(not C_AddOns.IsAddOnLoaded("Later"))
        for _ = 1, 2 do
            local ok, why = C_AddOns.LoadAddOn("Later")
            assert(ok, tostring(why))
            assert(C_AddOns.IsAddOnLoaded("Later") and LaterLoads == 1)
        end
    end
    check()
    ctx.reload()
    check()
end)
""")
            for mode in ({"CT_FORK": "0"}, {"CT_ZYGOTE_SLOTS": "1"}, {"CT_ZYGOTE_SLOTS": "2"}):
                env = {k: v for k, v in os.environ.items() if k not in ("CT_FORK", "CT_ZYGOTE")}
                with self.subTest(mode), unittest.mock.patch.dict(os.environ, dict(env, **mode), clear=True):
                    got = ct.addon_tests(os.path.join(root, "Zyg"), level=9)["results"]
                    self.assertEqual([r["ok"] for r in got], [True], got)

    def test_bin_cache_invalidation_corruption_and_opt_out(self):
        # 1. Direct bin_cache.lua contract: disabled without CT_CACHE_DIR, hit/miss, corruption recovery, CT_CACHE=0 opt-out.
        lua_check = """
local bc = dofile("tools/bin_cache.lua")
assert(not bc.enabled(), "disabled when CT_CACHE_DIR unset")
local dir = arg[1]
bc.setDir(dir)
assert(bc.enabled(), "enabled with explicit dir")
assert(bc.get("item", "s1") == nil)
assert(bc.put("item", "s1", { a = 42, b = { "x", true } }))
local hit = bc.get("item", "s1")
assert(hit and hit.a == 42 and hit.b[1] == "x" and hit.b[2] == true)
assert(bc.get("item", "s2") == nil, "stamp mismatch must miss")
-- Truncated/corrupted entry recovers cleanly
local f = assert(io.open(dir .. "/item.bin", "wb")); f:write("CTBIN1\\ncorrupted"); f:close()
assert(bc.get("item", "s1") == nil, "corrupted file must miss")
assert(bc.put("item", "s1", { a = 99 }))
assert(bc.get("item", "s1").a == 99)
"""
        with tempfile.TemporaryDirectory() as d:
            cache_unit = os.path.join(d, "unit_cache")
            script = os.path.join(d, "check_cache.lua")
            Path(script).write_text(lua_check)
            env = {k: v for k, v in os.environ.items() if k not in ("CT_CACHE", "CT_CACHE_DIR")}
            r = subprocess.run(["luajit", script, cache_unit], cwd=ROOT, env=env, capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr + r.stdout)

            # 2. End-to-end compileToc binary cache invalidation, corruption recovery, and CT_CACHE=0 opt-out.
            addon = os.path.join(d, "Addon")
            os.makedirs(os.path.join(addon, "tests"))
            Path(addon, "Cached.toc").write_text("## Interface: 11509\nCore.lua\n")
            Path(addon, "Core.lua").write_text("CachedVal = 1\n")
            Path(addon, "tests", "test_cached.lua").write_text("local ct = ...\nct.test('val', function() assert(CachedVal == 1) end)\n")

            cdir = os.path.join(d, "bin_cache")
            base_env = {k: v for k, v in os.environ.items() if k not in ("CT_FORK", "CT_ZYGOTE", "CT_CACHE", "CT_CACHE_DIR")}
            with unittest.mock.patch.dict(os.environ, dict(base_env, CT_CACHE_DIR=cdir), clear=True):
                res1 = ct.addon_tests(addon, level=9)["results"]
            self.assertTrue(all(x["ok"] for x in res1), res1)
            bins = list(Path(cdir).glob("*.bin"))
            self.assertTrue(any(p.name.startswith("tocf_") for p in bins), bins)

            # Edit Core.lua by 1 byte -> must invalidate cache immediately.
            Path(addon, "Core.lua").write_text("CachedVal = 2\n")
            Path(addon, "tests", "test_cached.lua").write_text("local ct = ...\nct.test('val', function() assert(CachedVal == 2) end)\n")
            with unittest.mock.patch.dict(os.environ, dict(base_env, CT_CACHE_DIR=cdir), clear=True):
                res2 = ct.addon_tests(addon, level=9)["results"]
            self.assertTrue(all(x["ok"] for x in res2), res2)

            # Corrupt every .bin file -> must recover and pass.
            for p in Path(cdir).glob("*.bin"):
                p.write_bytes(b"corrupt")
            with unittest.mock.patch.dict(os.environ, dict(base_env, CT_CACHE_DIR=cdir), clear=True):
                res3 = ct.addon_tests(addon, level=9)["results"]
            self.assertTrue(all(x["ok"] for x in res3), res3)

            # CT_CACHE=0 must write zero files.
            off_dir = os.path.join(d, "off_cache")
            with unittest.mock.patch.dict(os.environ, dict(base_env, CT_CACHE="0", CT_CACHE_DIR=off_dir), clear=True):
                res4 = ct.addon_tests(addon, level=9)["results"]
            self.assertTrue(all(x["ok"] for x in res4), res4)
            self.assertFalse(os.path.exists(off_dir))

    def test_copies_of_an_addon_share_the_cache_and_report_their_own_paths(self):
        core = ('Text = "a \\mango"\n'                                       # a finding with the path
                'function Broken() local t = nil; return t.x end\n'           # an error with the path and the line
                'function Where() local stack = debugstack(1, 1, 0); return stack end\n')
        tests = ('local ct = ...\nfor _, secrets in ipairs({ false, true }) do\n'
                 'ct.test("broken " .. tostring(secrets), { secrets = secrets }, function() Broken() end)\n'
                 'ct.test("where " .. tostring(secrets), { secrets = secrets }, function() error(Where(), 0) end)\nend\n')
        base_env = {k: v for k, v in os.environ.items() if k not in ("CT_FORK", "CT_ZYGOTE", "CT_CACHE", "CT_CACHE_DIR")}
        with tempfile.TemporaryDirectory() as d:
            cdir = os.path.join(d, "cache")

            def run(addon, **env):
                with unittest.mock.patch.dict(os.environ, dict(base_env, **env), clear=True):
                    out = ct.addon_tests(addon, level=9)
                return [{k: v for k, v in r.items() if k not in ("seconds", "ms", "time")} for r in out["results"]], out.get("warnings")

            def entries():
                return {p.name: p.stat().st_mtime_ns for p in Path(cdir).glob("tocf_*.bin")}

            made = None
            for name in ("one", "two", "a" * 150):  # the length of a name over 127 takes two bytes
                addon = os.path.join(d, name, "Moved")
                os.makedirs(os.path.join(addon, "tests"))
                Path(addon, "Moved.toc").write_text("## Interface: 11509, 16001\nCore.lua\n")
                Path(addon, "Core.lua").write_text(core)
                Path(addon, "tests", "test_moved.lua").write_text(tests)
                with self.subTest(name[:3]):
                    cached = run(addon, CT_CACHE_DIR=cdir)
                    self.assertEqual(cached, run(addon, CT_CACHE="0"), "the same result as without a cache")
                    for text in ("Moved/Core.lua:1: Lua 5.1 reads", "Moved/Core.lua:2: attempt to index", "Moved/Core.lua]:3: in function"):
                        self.assertIn(text, str(cached))
                    made = made or entries()
                    self.assertEqual(len(made), 2, "one entry with secrets and one without")
                    self.assertEqual(entries(), made, "a copy adds and replaces no entry")

    def test_a_warning_with_a_shortened_path_stays_with_its_own_copy(self):
        # More constants than LuaJIT takes: the secret check cannot compile the file, and its warning holds LuaJIT's message.
        big = "Big = {\n" + "\n".join('[%d] = { "n%d", max(%d, 1) },' % (i, i, i) for i in range(1, 70001)) + "\n}\n"
        base_env = {k: v for k, v in os.environ.items() if k not in ("CT_FORK", "CT_ZYGOTE", "CT_CACHE", "CT_CACHE_DIR")}
        with tempfile.TemporaryDirectory() as d:
            for name in ("one", "two"):
                addon = os.path.join(d, name, "Moved")
                os.makedirs(os.path.join(addon, "tests"))
                Path(addon, "Moved.toc").write_text("## Interface: 16001\nBig.lua\n")
                Path(addon, "Big.lua").write_text(big)
                Path(addon, "tests", "test_big.lua").write_text('local ct = ...\nct.test("big", { secrets = true }, function() assert(Big[70000][1] == "n70000") end)\n')
                with unittest.mock.patch.dict(os.environ, dict(base_env, CT_CACHE_DIR=os.path.join(d, "cache")), clear=True):
                    for _ in range(2):  # the second run reads the entry
                        out = ct.addon_tests(addon, level=9)
                        self.assertEqual([r["ok"] for r in out["results"]], [True], out["results"])
                        self.assertIn(os.path.join(addon, "Big.lua") + ": operations on secret values are not checked", str(out["warnings"]))
                        self.assertEqual(str(out["warnings"]).count("Big.lua: operations"), 1)
                self.assertEqual(len(glob.glob(os.path.join(d, "cache", "tocf_*.bin"))), 2, "one entry with secrets and one without")

    def test_the_cache_is_pruned_by_age_and_then_by_size(self):
        with tempfile.TemporaryDirectory() as d:
            now = time.time()
            for name, size, days in (("old.bin", 10, 20), ("a.bin", 400, 3), ("b.bin", 400, 2), ("c.bin", 400, 1), ("gaps.json", 900, 4)):
                Path(d, name).write_bytes(b"x" * size)
                os.utime(os.path.join(d, name), (now - days * 86400,) * 2)
            ct.prune_cache(d, limit=1200)
            self.assertEqual(sorted(os.listdir(d)), ["a.bin", "b.bin", "c.bin", "gaps.json"])
            ct.prune_cache(d, limit=1000)
            self.assertEqual(sorted(os.listdir(d)), ["b.bin", "c.bin", "gaps.json"], "the oldest entry goes, and a .json file stays")
            remove = os.remove
            def locked(path):
                if path.endswith("b.bin"):
                    raise PermissionError(path)
                remove(path)
            with unittest.mock.patch.object(ct.os, "remove", locked):
                ct.prune_cache(d, limit=500)
            self.assertEqual(sorted(os.listdir(d)), ["b.bin", "gaps.json"], "a locked entry does not count as removed")
            ct.prune_cache(os.path.join(d, "missing"))

    def test_each_kind_of_carried_state_ends_the_sharing(self):
        for change, check in (('require("helper").n = 1', 'require("helper").n == nil'), ("Made.n = 1", "Made.n == 0"),
                              ("Made.f = function() return 2 end", "Made.f() == 1"),
                              ("getmetatable(Made).__index.deep = 1", "Made.deep == 0")):
            with self.subTest(change), tempfile.TemporaryDirectory() as folder:
                os.mkdir(os.path.join(folder, "tests"))
                Path(folder, "One.toc").write_text("## Interface: 11509\nCore.lua\n")
                Path(folder, "Core.lua").write_text("")
                Path(folder, "tests", "helper.lua").write_text("return {}\n")
                Path(folder, "tests", "test_one.lua").write_text(
                    'local ct = ...\nrequire("helper")\nMade = setmetatable({ n = 0, f = function() return 1 end }, { __index = { deep = 0 } })\n'
                    'ct.test("a", function() %s end)\nct.test("b", function() assert(%s) end)\n' % (change, check))
                self.assertEqual([r["ok"] for r in ct.addon_tests(folder)["results"]], [True, False])


class AddonTests(unittest.TestCase):
    """ct test (#273): a developer's own tests/test_*.lua run in the fake client for each client the addon has a TOC for."""
    parallel_methods = True

    def folder(self, files=None, bare=False):
        """The fixture addon plus files. bare leaves out its own tests (10 a client), for a case that writes the test file it needs."""
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        dest = os.path.join(d, "TestedAddon")
        shutil.copytree(os.path.join(ROOT, "tests", "fixtures", "TestedAddon"), dest)
        if bare:
            shutil.rmtree(os.path.join(dest, "tests"))
        for name, text in (files or {}).items():
            path = os.path.join(dest, name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w") as f: f.write(text)
        return dest

    def run_test(self, *argv):
        buf, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(err):
            code = ct.main(["test"] + list(argv))
        return code, buf.getvalue(), err.getvalue()

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_missing_method_is_named_at_the_line_of_the_test(self):
        folder = self.folder({"tests/test_missing.lua": """local ct = ...
ct.test("missing", function(ctx)
    local f = CreateFrame("Frame", nil, UIParent)
    f:NoSuchMethod()
end)
"""}, bare=True)
        code, out, _ = self.run_test(folder)
        self.assertEqual(code, 1)
        self.assertIn("test_missing.lua:4: attempt to call method 'NoSuchMethod' (a nil value)", out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_hidden_unit_stays_hidden_through_a_helper_of_the_addon(self):
        folder = self.folder({"Extra.lua": "function ZZUnit(u) return UnitGUID(u) end\n",
                              "tests/test_hidden.lua": """local ct = ...
ct.test("hidden", { level = 9, secrets = true, clients = { "forever" } }, function(ctx)
    ctx.character({ secrets = { identity = true }, target = { name = "Trogg", guid = "Creature-0-1" } })
    ctx.ok(issecretvalue(ZZUnit("target")), "a helper that ends in a call")
    local fine, guid = pcall(UnitGUID, "target")
    ctx.ok(fine and issecretvalue(guid), "pcall")
end)
"""}, bare=True)
        for toc in os.listdir(folder):
            if toc.endswith(".toc"):
                with open(os.path.join(folder, toc), "a") as f: f.write("\nExtra.lua\n")
        code, out, _ = self.run_test(folder)
        self.assertEqual(code, 0, out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_test_can_replace_a_global_that_the_runner_uses(self):
        folder = self.folder({"tests/test_type.lua": """local ct = ...
ct.test("type", { level = 9 }, function(ctx)
    local real, seen = type, 0
    type = function(v) seen = seen + 1; return real(v) end
    local ok, why = pcall(ctx.fire, "PLAYER_TARGET_CHANGED"); type = real
    ctx.ok(ok, tostring(why)); ctx.ok(seen > 0)
end)
"""}, bare=True)
        code, out, _ = self.run_test(folder)
        self.assertEqual(code, 0, out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_player_scrolls_in_a_later_frame_than_the_code_before(self):
        folder = self.folder({"tests/test_scroll.lua": """local ct = ...
ct.test("scroll", function(ctx)
    local s, c = CreateFrame("ScrollFrame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
    s:SetSize(100, 50); s:SetPoint("CENTER"); c:SetSize(100, 200)
    s:EnableMouseWheel(true)
    local range
    s:SetScript("OnMouseWheel", function(self) range = self:GetVerticalScrollRange() end)
    s:SetScrollChild(c)
    ctx.eq(s:GetVerticalScrollRange(), 0)
    ctx.scroll(s, -1)
    ctx.eq(range, 150)
end)
"""}, bare=True)
        code, out, _ = self.run_test(folder)
        self.assertEqual(code, 0, out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_gap_trace_observes_callers_without_altering_confidence(self):
        folder = self.folder({
            "TestedAddon_Vanilla.toc": "## Interface: 11509\n## Dependencies: Helper\nCore.lua\nUI.xml\n",
            "../Helper/Helper.toc": "## Interface: 11509\nHelper.lua\n",
            "../Helper/Helper.lua": "GetWarGameQueueStatus()",
            "UI.xml": '<Ui><Frame name="Trace972"><Scripts><OnLoad>GetNumScenarios()</OnLoad></Scripts></Frame></Ui>',
            "Core.lua": """local _, ns = ...
GetAchievementReward(42, "private-payload")
GetAchievementReward(43)
RegisterEventCallback("PLAYER_ENTERING_WORLD", function() end)
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ACCOUNT_MONEY")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then GuildMasterAbsent() else GetInspectTalent() end
end)
function ns.run()
    CreateFrame("EditBox"):ResetInputMode()
    assert(loadstring("GetInspectTalent()", "hidden"))()
    table.freeze({})
    if StartAuction then StartAuction(1, 2, 3) end
    if false then GetLFGRoleUpdateMember() end
end
""",
            "tests/test_trace.lua": """local ct = ...
ct.test("gap trace", function(ctx)
    ctx.ns.run()
    GetWarGameQueueStatus()
    ctx.fire("ACCOUNT_MONEY")
end)
""",
        }, bare=True)
        targets = dict.fromkeys(("GetAchievementReward", "GetWarGameQueueStatus", "GetInspectTalent",
                                "GetNumScenarios", "GetLFGRoleUpdateMember", "StartAuction", "GuildMasterAbsent",
                                "table.freeze", "widgetMethods.ResetInputMode", "ACCOUNT_MONEY", "PLAYER_ENTERING_WORLD"), True)
        normal = ct.addon_tests(folder)
        self.assertNotIn("gapTrace", normal)
        self.assertTrue(all(r["ok"] for r in normal["results"]), normal["results"])
        traced = ct.addon_tests(folder, gap_trace=dict.fromkeys(("era", "forever"), targets))
        rows = traced.pop("gapTrace")
        self.assertEqual(normal, traced)
        self.assertNotIn("private-payload", json.dumps(rows))
        self.assertNotIn(folder, json.dumps(rows))
        for client, hits in rows.items():
            by = {(r["name"], r["owner"], r["phase"]): r for r in hits}
            self.assertEqual(len(by), len(hits))
            self.assertEqual(by["GetAchievementReward", "addon", "load"]["line"], 2)
            self.assertEqual(by["GuildMasterAbsent", "addon", "simulator"]["event"], "PLAYER_LOGIN")
            self.assertEqual(by["GetInspectTalent", "addon", "injected"]["event"], "ACCOUNT_MONEY")
            self.assertIn(("PLAYER_ENTERING_WORLD", "addon", "registration"), by)
            self.assertIn(("PLAYER_ENTERING_WORLD", "addon", "simulator"), by)
            self.assertIn(("ACCOUNT_MONEY", "addon", "registration"), by)
            self.assertIn(("ACCOUNT_MONEY", "addon", "injected"), by)
            self.assertIn(("GetWarGameQueueStatus", "test", "call"), by)
            self.assertIn(("widgetMethods.ResetInputMode", "addon", "call"), by)
            self.assertIn(("table.freeze", "addon", "call"), by)
            self.assertEqual(by["GetInspectTalent", "unknown", "call"],
                             {"name": "GetInspectTalent", "owner": "unknown", "phase": "call"})
            self.assertFalse(any(r["name"] == "GetLFGRoleUpdateMember" for r in hits))
            self.assertEqual(("StartAuction", "addon", "call") in by, client == "era")
            if client == "era":
                self.assertEqual(by["GetWarGameQueueStatus", "dependency", "load"]["file"], "Helper.lua")
                self.assertEqual(by["GetNumScenarios", "addon", "load"]["file"], "UI.xml")
                self.assertNotIn("line", by["GetNumScenarios", "addon", "load"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_gap_trace_attributes_tail_calls_in_frame_scripts(self):
        folder = self.folder({
            "Core.lua": """local _, ns = ...
local edit = CreateFrame("EditBox")
local dismiss = CreateFrame("Button")
dismiss:SetScript("OnClick", function()
    edit:ClearFocus()
    return edit:ResetInputMode()
end)
dismiss:HookScript("OnClick", function() return CreateFrame("Model"):AdvanceTime() end)
edit:SetScript("OnHide", function() return CreateFrame("PlayerModel"):ZeroCachedCenterXY() end)
edit:HookScript("OnShow", function() return CreateFrame("ModelScene"):TakeActor() end)
ns.edit, ns.dismiss = edit, dismiss
""",
            "tests/test_dismiss.lua": """local ct = ...
ct.test("dismiss", function(ctx)
    ctx.ns.edit:SetFocus()
    ctx.ok(ctx.ns.edit:HasFocus())
    ctx.ns.dismiss:Click()
    ctx.ok(not ctx.ns.edit:HasFocus())
    ctx.ns.edit:Hide()
    ctx.ns.edit:Show()
    local button = CreateFrame("Button")
    button:SetScript("OnClick", function() return ctx.ns.edit:ResetInputMode() end)
    button:Click()
end)
""",
        }, bare=True)
        names = {"widgetMethods." + method for method in ("ResetInputMode", "AdvanceTime", "ZeroCachedCenterXY", "TakeActor")}
        traces = dict.fromkeys(ct.CLIENT_ALIAS, dict.fromkeys(names, True))
        report = ct.addon_tests(folder, gap_trace=traces)
        self.assertTrue(all(row["ok"] for row in report["results"]), report["results"])
        for client in traces:
            self.assertEqual({r["name"]: r["count"] for r in report["emptyCalls"][client]}, dict.fromkeys(names, 1))
            rows = {(r["name"], r["owner"], r["file"], r["phase"]) for r in report["gapTrace"][client]}
            self.assertEqual(rows, {(name, "addon", "Core.lua", "call") for name in names}
                             | {("widgetMethods.ResetInputMode", "test", "test_dismiss.lua", "call")})

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_gap_trace_distinguishes_mocks_from_the_provider_on_both_clients(self):
        folder = self.folder({
            "Core.lua": """local _, ns = ...
function ns.read(id) return GetAchievementReward(id, 1) end
function ns.dashboard() return C_Debug.DashboardIsEnabled() end
""",
            "tests/test_mocks.lua": """local ct = ...
ct.test("answers", function(ctx)
    ctx.ns.read(17)
    ctx.mock("GetAchievementReward", {args={17}, returns={"private-reward"}})
    ctx.eq(ctx.ns.read(17), "private-reward")
    ctx.ns.read(17)
    ctx.ns.read(19)
    ctx.mock("C_Debug.DashboardIsEnabled", {returns={true}})
    ctx.eq(ctx.ns.dashboard(), true)
    C_Debug.DashboardIsEnabled()
end)
""",
        }, bare=True)
        reward, dashboard = "GetAchievementReward", "C_Debug.DashboardIsEnabled"
        targets = dict.fromkeys(ct.CLIENT_ALIAS, {reward: True, dashboard: True})
        normal = ct.addon_tests(folder)
        traced = ct.addon_tests(folder, gap_trace=targets)
        hits = traced.pop("gapTrace")
        self.assertEqual(normal, traced)
        self.assertTrue(all(r["ok"] for r in normal["results"]), normal["results"])
        self.assertNotIn("private-reward", json.dumps(hits))
        for client in targets:
            self.assertCountEqual([(r["name"], r["owner"], r.get("mock")) for r in hits[client]], [
                (reward, "addon", None), (reward, "addon", "matched"), (reward, "addon", "unmatched"),
                (dashboard, "addon", "matched"), (dashboard, "test", "matched")])

    def test_client_batches_overlap_on_one_core_unless_explicitly_limited(self):
        clients = ["era", "forever", "additional"]
        tasks = clients * 2
        with unittest.mock.patch.object(ct.os, "sched_getaffinity", return_value={0}, create=True):
            self.assertEqual(ct.test_workers(None, tasks, clients), 3)
            self.assertEqual(ct.test_workers(1, tasks, clients), 1)
            self.assertEqual(ct.test_workers(None, tasks), 1)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_workers_share_only_their_clients_bundled_readings(self):
        from threading import Barrier
        started = Barrier(2, timeout=4)
        folder = self.folder({"tests/test_" + name + ".lua":
            'local ct = ...; ct.test("' + name + '", function(ctx) ctx.eq(select(11, C_Item.GetItemInfo(12589)), ctx.client == "era" and 10251 or nil) end)'
            for name in ("a", "b")}, bare=True)
        run, paths = ct.run_luajit, {}

        def inspect(cmd, *args, **options):
            job = json.loads(Path(cmd[-1]).read_text())
            snapshot = Path(job["bundledSnapshot"])
            cl = job["client"]
            self.assertEqual(paths.setdefault(cl, snapshot), snapshot)
            started.wait()
            self.assertEqual(set(paths), {"era", "forever"})
            bundled = json.loads(snapshot.read_text())["clients"]
            self.assertEqual(list(bundled), [cl])
            if cl == "forever":
                self.assertEqual(bundled[cl]["build"], "1.60.1.71427")
                for row in bundled[cl]["gaps"]["I6"].values():
                    self.assertIn(row["sourceBuild"], ("1.60.1.71309", "1.60.1.71427"))
                    self.assertEqual(json.loads(row["v"]["items"]["12589"])["p"], 10445)
            return run(cmd, *args, **options)

        with unittest.mock.patch.object(ct, "run_luajit", inspect):
            result = ct.addon_tests(folder, jobs=2)
        self.assertEqual(set(paths), {"era", "forever"})
        self.assertFalse(any(path.exists() for path in paths.values()))
        self.assertEqual([row["ok"] for row in result["results"]], [True] * 4, result["results"])
        full = os.path.join(ROOT, "tools/clients/measured-gaps.json")
        explicit = ct.addon_tests(folder, jobs=2, static_snapshot=full)["results"]
        self.assertEqual(result["results"][:2], explicit[:2])
        self.assertEqual([row["ok"] for row in explicit[2:]], [False, False])
        self.assertTrue(all("wrong static snapshot" in row["detail"] for row in explicit[2:]), explicit)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_ui_source_counts_in_junit(self):
        from xml.etree import ElementTree as ET
        env = dict(CT_UI_SOURCE_ERA=os.path.join(ROOT, "tests/fixtures/UISource"), CT_UI_SOURCE_FOREVER="/missing")
        with unittest.mock.patch.dict(os.environ, env):
            code, out, err = self.run_test(os.path.join(ROOT, "examples", "HelloCT"), "--format", "junit")
            self.assertEqual(code, 0, err)
            props = {p.get("name"): p.get("value") for p in ET.fromstring(out).find("properties")}
            self.assertEqual(props["uiSourceProviders.forever"], "0")
            self.assertGreater(int(props["uiSourceProviders.era"]), 0)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_ui_source_gate_requires_each_selected_load(self):
        import ui_source
        from xml.etree import ElementTree as ET
        folder = self.folder({"tests/test_source.lua": 'local ct=...; ct.test("stock", function(ctx) ctx.eq(ctx.uiSourceInstalled("Square"), true) end)'}, bare=True)
        source = os.path.relpath(os.path.join(ROOT, "tests/fixtures/UISource"))
        with unittest.mock.patch.dict(os.environ, CT_UI_SOURCE_ERA=source, CT_UI_SOURCE_FOREVER=""):
            args = (folder, "--ui-source", "--client", "era")
            with unittest.mock.patch.object(ui_source, "verified_pins", return_value={"era": "a" * 40}) as pins:
                code, out, err = self.run_test(*args, "--format", "json")
                self.assertEqual(code, 0, err + out)
                self.assertEqual(list(pins.call_args.args[0]), ["era"])
                data = json.loads(out)
                self.assertEqual(data["format"], 11)
                self.assertEqual(data["confidence"]["era"]["uiSourcePin"], "a" * 40)
                self.assertGreater(data["confidence"]["era"]["uiSourceProviders"], 0)
                code, out, err = self.run_test(*args, "--format", "junit")
                props = {p.get("name"): p.get("value") for p in ET.fromstring(out).find("properties")}
                self.assertEqual(props["uiSourcePin.era"], "a" * 40)
                named = (folder, "--client", "era", "--ui-helper", "Square", "--format", "json")
                code, out, err = self.run_test(*named)
                self.assertEqual(code, 0, err + out)
                self.assertIn("uiSourcePin", json.loads(out)["confidence"]["era"])
                code, out, err = self.run_test(*named, "--ui-helper", "GetTime")
                self.assertEqual(code, 1, err + out)
                self.assertIn("missing Blizzard UI helper GetTime", out)
                with open(os.path.join(folder, "tests/test_source.lua"), "a") as f:
                    f.write('; ct.test("legacy", {level=8}, function() end)')
                code, out, err = self.run_test(*args, "--format", "json")
                self.assertEqual(code, 1, err + out)
                self.assertEqual(json.loads(out)["failed"], 0)
                self.assertIn("Blizzard UI", json.loads(out)["gateFailures"][0])
            with unittest.mock.patch.object(ct, "run_luajit") as runner:
                code, _, err = self.run_test(folder, "--ui-source", "--client", "forever")
                self.assertEqual(code, 2)
                self.assertIn("CT_UI_SOURCE_FOREVER", err)
                runner.assert_not_called()

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_requested_ui_source_reports_per_client_fallback(self):
        addon = os.path.join(ROOT, "examples", "HelloCT")
        with tempfile.TemporaryDirectory() as tmp:
            empty = Path(tmp) / "Interface/AddOns/Blizzard_SharedXMLBase"
            empty.mkdir(parents=True)
            (empty / "Blizzard_SharedXMLBase.toc").write_text("")
            for source in (os.path.join(tmp, "missing"), tmp):
                env = dict(CT_UI_SOURCE_ERA=source, CT_UI_SOURCE_FOREVER=os.path.join(ROOT, "tests/fixtures/UISource"))
                with self.subTest(source=source), unittest.mock.patch.dict(os.environ, env):
                    rc, out, err = self.run_test(addon, "--format", "json", "--confidence-min", "HIGH")
                    data = json.loads(out)
                    self.assertEqual(rc, 1, err)
                    self.assertEqual(data["failed"], 0)
                    self.assertEqual(data["format"], 11)
                    self.assertEqual(data["confidence"]["era"]["level"], "PARTIAL")
                    self.assertEqual(data["confidence"]["era"]["uiSourceProviders"], 0)
                    self.assertGreater(data["confidence"]["forever"]["uiSourceProviders"], 0)
                    self.assertEqual(data["confidence"]["forever"]["level"], "HIGH")
                    self.assertIn("CT_UI_SOURCE_ERA", " ".join(data["warnings"]["era"]))
                    self.assertNotIn(tmp, out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_ui_source_throw_survives_test_file_aggregation(self):
        folder = self.folder({
            "Core.lua": 'AddonList_IsAddOnLoadOnDemand("private argument")',
            "tests/test_ui.lua": 'local ct=...; ct.test("one",function() end); ct.test("two",function() end)',
            "../Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc": "",
            "../Interface/AddOns/Blizzard_Channels/Blizzard_Channels.toc": "Panel.lua",
            "../Interface/AddOns/Blizzard_Channels/Panel.lua": 'function AddonList_IsAddOnLoadOnDemand(i) error(i) end',
        }, bare=True)
        root = os.path.dirname(folder)
        with unittest.mock.patch.dict(os.environ, CT_UI_SOURCE_ERA=root, CT_UI_SOURCE_FOREVER=root):
            code, out, err = self.run_test(folder, "--format", "json", "--confidence", "--strict")
            with unittest.mock.patch("ui_source.verified_pins", return_value={"era": "a" * 40, "forever": "b" * 40}):
                status, source_out, source_err = self.run_test(folder, "--format", "json", "--ui-source")
                self.assertEqual(status, 1, source_err)
                self.assertEqual(len(json.loads(source_out)["gateFailures"]), 2)
        self.assertEqual(code, 1, err)
        data = json.loads(out)
        self.assertNotIn("private argument", out)
        for cl in ("era", "forever"):
            self.assertEqual(data["emptyCalls"][cl], [dict(name="AddonList_IsAddOnLoadOnDemand", count=2, uiSourceError=True,
                                                              at="Interface/AddOns/Blizzard_Channels/Panel.lua:1")])
            self.assertEqual(data["confidence"][cl]["uiSourceErrors"], ["AddonList_IsAddOnLoadOnDemand"])
            self.assertEqual(data["confidence"][cl]["unmodeledStubs"], [])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_offline_ui_source_fallback_warning(self):
        root = Path(ROOT) / "tests/fixtures"
        plan = ct.load_yaml(root / "offline-plan/plan.yaml")
        plan["offline"].update(level=9, steps=[dict(wait=0.1)])
        with unittest.mock.patch.dict(os.environ, CT_UI_SOURCE_ERA=str(root / "missing")):
            info = {}
            self.assertEqual(ct.offline_plan(plan, root, info=info)[0]["result"], "pass")
            self.assertIn("CT_UI_SOURCE_ERA", " ".join(info["warnings"]))
            self.assertEqual(info["uiSourceProviders"], 0)
            with tempfile.TemporaryDirectory() as tmp:
                path = Path(tmp) / "plan.yaml"
                path.write_text(json.dumps(plan))
                out = io.StringIO()
                with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
                    self.assertEqual(ct.main(["offline", str(path), "--addons", str(root)]), 0)
                self.assertIn('name="uiSourceProviders" value="0"', out.getvalue())

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_offline_source_gate_checks_selected_tocs_and_actual_loads(self):
        import ui_source
        from xml.etree import ElementTree as ET
        fixtures = Path(ROOT) / "tests/fixtures"
        plan = ct.load_yaml(fixtures / "offline-plan/plan.yaml")
        block = plan["offline"]
        block.pop("mocks")
        block.update(level=9, steps=[dict(wait=0.1)],
                     tocs={"era": block["toc"], "forever": "MockAddon/MockAddon_Camelot.toc"})
        pins = {"era": "a" * 40, "forever": "b" * 40}
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            shutil.copytree(fixtures / "MockAddon", root / "MockAddon")
            (root / "probe.lua").write_text('return { check = function(ctx) return ctx.uiSourceInstalled("Square"), Square(3) end }')
            path = root / "plan.yaml"
            def run(*args):
                path.write_text(json.dumps(plan))
                out, err = io.StringIO(), io.StringIO()
                with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                    rc = ct.main(["offline", str(path), "--addons", str(root), "--ui-source", *args])
                return rc, out.getvalue(), err.getvalue()

            with unittest.mock.patch.dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER=""):
                with unittest.mock.patch.object(ct, "run_luajit") as runner:
                    rc, _, err = run()
                    self.assertEqual(rc, 2)
                    self.assertIn("CT_UI_SOURCE_ERA", err)
                    runner.assert_not_called()

            src = str(fixtures / "UISource")
            with unittest.mock.patch.dict(os.environ, CT_UI_SOURCE_ERA=src, CT_UI_SOURCE_FOREVER=src), \
                    unittest.mock.patch.object(ui_source, "verified_pins", return_value=pins):
                check = dict(hook="check", returns=[True, "fixture-square"])
                with unittest.mock.patch.dict(block, hooks="probe.lua", steps=[check, dict(reload=True), check]):
                    rc, xml, err = run("--client", "both", "--ui-helper", "Square")
                    bad, report, detail = run("--client", "both", "--ui-helper", "Square", "--ui-helper", "GetTime")
                    self.assertEqual(bad, 1, detail)
                    for load in (1, 2):
                        self.assertEqual(report.count(f"missing Blizzard UI helper GetTime on load {load}"), 2)
                self.assertEqual(rc, 0, err)
                props = {p.get("name"): p.get("value") for p in ET.fromstring(xml).find("properties")}
                for cl, pin in pins.items():
                    self.assertEqual(props["uiSourcePin." + cl], pin)
                    self.assertGreater(int(props["uiSourceProviders." + cl]), 0)
                with unittest.mock.patch.dict(os.environ, CT_UI_SOURCE_ERA=tmp):
                    rc, xml, err = run()
                    self.assertEqual(rc, 1, err)
                    self.assertIn("Blizzard UI", xml)
                    self.assertIn('name="uiSourceProviders" value="0"', xml)
                with unittest.mock.patch.dict(block, level=8):
                    self.assertEqual(run()[0], 2)
                reply = dict(interface=11509, ok=True, steps=[dict(step=1, kind="wait", ok=True)],
                             emptyCalls=[dict(name="Square", count=1, uiSourceError=True)], uiSourceProviders=12)
                with unittest.mock.patch.object(ct, "run_luajit", return_value=subprocess.CompletedProcess([], 0, json.dumps(reply))):
                    rc, xml, err = run()
                    self.assertEqual(rc, 1, err)
                    self.assertIn("Blizzard UI", xml)
                block["tocs"]["forever"] = block["toc"]
                with unittest.mock.patch.object(ct, "run_luajit") as runner:
                    rc, _, err = run("--client", "forever")
                    self.assertEqual(rc, 2)
                    self.assertIn("forever", err)
                    runner.assert_not_called()

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_confidence_by_type_of_claim(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.build()
    ns.frame = CreateFrame("Frame", nil, UIParent)
    ns.frame:SetSize(120, 40); ns.frame:SetPoint("CENTER")
    ns.text = ns.frame:CreateFontString()
    ns.text:SetFont("Fonts\\\\FRIZQT__.TTF", 12, "")
    ns.text:SetShadowColor(0, 0, 0, 1); ns.text:SetShadowOffset(1, -1)
    ns.cached = ns.frame.GetWidth
    ns.width = function() return ns.frame:GetWidth() end
    ns.wide = ns.frame:GetWidth() > 100 and ns.text:GetShadowColor() == 0
end
""",
            "tests/test_type.lua": """
local ct = ...
ct.test("logic", function(ctx) ctx.ns.build(); ctx.eq(ctx.ns.wide, true) end)
ct.test("layout", function(ctx) ctx.ns.build(); ctx.eq(ctx.ns.frame:GetWidth(), 120) end)
ct.test("drawing", function(ctx) ctx.ns.build(); ctx.eq(select(4, ctx.ns.text:GetShadowColor()), 1) end)
ct.test("events", function(ctx) ctx.advance(1) end)
ct.test("server", {mocks={GetMoney={returns={5}}}}, function(ctx) ctx.ns.build(); ctx.ns.money = GetMoney() end)
ct.test("state", function(ctx) ctx.state({warMode=true}) end)
ct.test("pointer", function(ctx) ctx.ns.build(); ctx.moveCursor(ctx.ns.frame) end)
ct.test("addon helper", function(ctx) ctx.ns.build(); ctx.eq(ctx.ns.width(), 120) end)
ct.test("same method", function(ctx) ctx.ns.build(); ctx.ok(ctx.ns.frame.GetWidth == ctx.ns.cached) end)
ct.test("read state", function(ctx) ctx.ok(ctx.state()) end) -- ctx.fire( in a comment
"""}, bare=True)
        def types(name):
            code, out, err = self.run_test(folder, "--confidence", "--format", "json", "--name", name)
            report = json.loads(out)
            self.assertEqual((code, report["failed"], report["format"]), (0, 0, 11), out + err)
            for client in ("era", "forever"):
                row = report["confidence"][client]
                self.assertEqual((row["level"], row["types"].pop("logic")), ("HIGH", "HIGH"), out)
                yield {k: v for k, v in row["types"].items() if v != "NOT_CHECKED"}
        # The addon reads its own size and shadow in every test. Only the test's own reads count.
        for name, want in {"logic": {}, "layout": {"layout": "HIGH"}, "drawing": {"drawing": "PARTIAL"}, "events": {"events": "PARTIAL"},
                           "server": {}, "state": {"server": "PARTIAL"}, "pointer": {"layout": "HIGH"},
                           "addon helper": {}, "same method": {}, "read state": {}}.items():
            with self.subTest(name):
                self.assertEqual(list(types(name)), [want, want])
        # Every test together: the tests with equal options run in forked processes.
        report = json.loads(self.run_test(folder, "--confidence", "--format", "json")[1])
        self.assertEqual({c: r["types"] for c, r in report["confidence"].items()}, dict.fromkeys(("era", "forever"), {
            "logic": "HIGH", "layout": "HIGH", "drawing": "PARTIAL", "events": "PARTIAL", "server": "PARTIAL"}))
        text = self.run_test(folder, "--confidence", "--name", "logic")[1]
        self.assertIn("      logic and saved data:    HIGH\n", text)
        self.assertIn("      drawing:                 not checked (look in the browser preview, then in the game)\n", text)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_mock_hits_and_misses_in_confidence(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.name(unit) local name = UnitName(unit); return name end
""",
            "tests/test_mock.lua": """
local ct = ...
ct.test("mock", {mocks={UnitName={args={"player"}, returns={"fixture"}}}}, function(ctx)
    ctx.eq(ctx.ns.name("player"), "fixture")
    UnitName("test-only")
    if ct.client == "era" then ctx.eq(ctx.ns.name("private-unit"), nil) end
    ctx.mock("UnitName", {returns={}})
    ctx.eq(ctx.ns.name("target"), nil)
    ctx.reload()
    ctx.eq(ctx.ns.name("target"), nil)
end)
""",
            "tests/test_other.lua": """
local ct = ...
ct.test("dynamic", function(ctx)
    ctx.mock("UnitName", {returns={"other"}})
    ctx.eq(ctx.ns.name("player"), "other")
end)
"""}, bare=True)
        code, out, err = self.run_test(folder, "--strict", "--format", "json", "--confidence-min", "HIGH")
        report = json.loads(out)
        self.assertEqual(report["failed"], 0, out)
        self.assertEqual(report["strictFailures"], [])
        self.assertEqual(code, 1, err)
        self.assertEqual(report["format"], 11)
        self.assertNotIn("private-unit", out)
        era, forever = (report["confidence"][cl] for cl in ("era", "forever"))
        self.assertEqual(era["level"], "PARTIAL")
        self.assertEqual(era["mockAnswers"], {"UnitName": {"matched": 4, "unmatched": 1}})
        self.assertEqual(forever["level"], "HIGH")
        self.assertEqual(forever["mockAnswers"], {"UnitName": {"matched": 4}})
        self.assertIn("UnitName (4 matched, 1 unmatched)", ct.confidence_text(report["confidence"]))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_button_phase_and_unseeded_categories_cannot_prove_native_effects(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.check()
    local button = CreateFrame("Button")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("type", "macro")
    local phase = SecureActionButton_OnClick(button, "LeftButton", false)
    local rows = C_SpellDiminish.GetAllSpellDiminishCategories(2)
    return phase and #rows == 0
end
""",
            "tests/test_phase.lua": """
local ct = ...
ct.test("phase", function(ctx)
    ctx.ok(ctx.ns.check(), "phase and fallback")
    ctx.state({spellDiminish={supported=true,categories={{category=0,name="Root",rulesets={[2]=true}}}}})
    ctx.ok(C_SpellDiminish.ShouldTrackSpellDiminishCategory(0,2), "fixture")
end)
"""}, bare=True)
        code, out, err = self.run_test(folder, "--strict", "--format", "json", "--confidence-min", "HIGH")
        self.assertEqual(code, 1, err + out)
        report = json.loads(out)
        self.assertEqual(report["failed"], 0, out)
        self.assertEqual(report["strictFailures"], [])
        for client in ct.CLIENT_ALIAS:
            confidence = report["confidence"][client]
            self.assertEqual(confidence["level"], "PARTIAL")
            self.assertCountEqual(confidence["typedDefaults"], [
                "C_SpellDiminish.GetAllSpellDiminishCategories", "SecureActionButton_OnClick"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    @unittest.mock.patch.dict(os.environ)
    def test_template_initialization_tracks_the_creator(self):
        for var, _ in ct.UI_SOURCE_VARS:
            os.environ.pop(var, None)
        create = 'CreateFrame("GameTooltip", "FixtureTip", UIParent, "GameTooltipTemplate")'
        for origin, call in (("test", create), ("external", create), ("addon", "ctx.ns.create()"), ("tail", "ctx.ns.tail()")):
            with self.subTest(origin=origin):
                folder = self.folder({
                    "Core.lua": "local _, ns = ...\nfunction ns.create() local tip = " + create +
                                "; return tip end\nfunction ns.tail() return " + create + " end",
                    "tests/test_fixture.lua": 'local ct = ...; ct.test("tooltip", function(ctx) ' + call + ' end)',
                }, bare=True)
                tests = None
                if origin == "external":
                    tests = os.path.join(os.path.dirname(folder), "outside")
                    shutil.move(os.path.join(folder, "tests"), tests)
                report = ct.confidence_report(ct.addon_tests(folder, tests=tests, track_measurements=True))
                for cl, row in report.items():
                    self.assertEqual(row["passed"], 1)
                    self.assertEqual(row["level"], "HIGH" if call == create else "PARTIAL", row)
                    if call != create:
                        if cl == "era":
                            self.assertIn("GameTooltipMixin.OnLoadGameTooltip", row["unmodeledStubs"])
                        else:
                            self.assertIn("SharedTooltip_OnLoad", row["chosenDefaults"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_bare_html_height_is_an_assumption_only_before_content(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.height(text)
    local html = CreateFrame("SimpleHTML")
    if text then html:SetText(text) end
    return html:GetContentHeight()
end
""", "tests/test_html.lua": """
local ct = ...
ct.test("bare", function(ctx) ctx.eq(ctx.ns.height(), 0, "empty fallback") end)
ct.test("filled", function(ctx)
    CreateFrame("SimpleHTML"):GetContentHeight()
    ctx.ok(ctx.ns.height("<html><body><p>Title</p></body></html>") > 0, "paragraph")
end)
"""}, bare=True)
        for case in ("bare", "filled"):
            with self.subTest(case=case):
                code, out, err = self.run_test(folder, "--name", case, "--confidence-min", "HIGH", "--format", "json")
                report = json.loads(out)
                self.assertEqual(report["failed"], 0, err + out)
                self.assertEqual(code, int(case == "bare"), err + out)
                for client in ct.CLIENT_ALIAS:
                    self.assertEqual(report["confidence"][client].get("chosenDefaults", []),
                                     ["widgetMethods.GetContentHeight"] if case == "bare" else [])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_widget_defaults_stop_high_confidence(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.refresh()
    local model = CreateFrame("PlayerModel")
    model:MakeCurrentCameraCustom()
    Model_OnEvent(model, "UI_SCALE_CHANGED")
    model:RefreshCamera()
    return model:HasCustomCamera()
end
""",
            "tests/test_camera.lua": """
local ct = ...
ct.test("camera", function(ctx)
    ctx.ok(ctx.ns.refresh(), "custom camera")
    local model = CreateFrame("PlayerModel")
    model:AdvanceTime()
end)
"""}, bare=True)
        code, out, err = self.run_test(folder, "--strict", "--format", "json", "--confidence-min", "HIGH")
        self.assertEqual(code, 1, err + out)
        report = json.loads(out)
        self.assertEqual(report["failed"], 0, out)
        self.assertEqual(report["strictFailures"], [])
        for client in ct.CLIENT_ALIAS:
            confidence = report["confidence"][client]
            self.assertEqual(confidence["level"], "PARTIAL")
            self.assertEqual(confidence["typedDefaults"], ["widgetMethods.RefreshCamera"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_unverified_client_contracts_cannot_disappear_from_addon_confidence(self):
        # Calls run only in the local fake client. These are attribution checks, not live probe recipes.
        shared = """GetAchievementReward GetInspectTalent GetLFGRoleUpdateMember GetNumScenarios
                    GetWarGameQueueStatus GuildMasterAbsent setsecurehookforbidden C_ArrowCalloutManager.HideCallout
                    C_Debug.DashboardIsEnabled C_Debug.ToggleDebugCharInfo Kiosk.ShutdownSession""".split()
        stubs = {
            "era": shared + """GetArenaTeamGdfInfo C_Debug.ToggleWindDebugMenu
                               C_LootHistory.GetExpiration C_LootHistory.SetExpiration""".split(),
            "forever": shared + """ArchaeologyGetIconInfo GetNumTreasurePickerItems GetPlayerTradeCurrency
                                   GetPvpTalentInfoBySpecialization GetTargetTradeCurrency GetTaskPOIs
                                   GetTreasurePickerItemInfo LearnPvpTalents C_Trophy.MonumentCloseMonumentUI
                                   C_WoWLabsMatchmaking.IsWowLabsMatchmakingMember Kiosk.ShouldDeleteAllCharacters""".split(),
        }
        methods = {"Model": "AdvanceTime", "EditBox": "ResetInputMode",
                   "ModelScene": "TakeActor", "PlayerModel": "ZeroCachedCenterXY"}
        defaults = {"era": ["SetTableSecurityOption", "StartAuction"], "forever": ["settablesecurity"]}
        for client, names in stubs.items():
            defaults[client] += ["GetBattlegroundPoints", "SetLootPortrait"]
            calls = [name + "()" for name in names + defaults[client][1:]]
            calls.append(defaults[client][0] + "({}, Enum.TableSecurityOption.DisallowSecretKeys)")
            calls += ['CreateFrame("%s"):%s()' % pair for pair in methods.items()]
            calls.append("table.freeze({})")
            wrappers = [f"function ns.f{i}() return {call} end" for i, call in enumerate(calls)]
            aliases = [f"local f{i} = ctx.ns.f{i}; f{i}()" for i in range(len(calls))]
            folder = self.folder({
                "Core.lua": "\n".join(["local _, ns = ...", "function ns.check()", *calls, "end", *wrappers]),
                "tests/test_contracts.lua": '\n'.join(['local ct = ...', 'ct.test("direct", function(ctx) ctx.ns.check() end)',
                                                      'ct.test("aliases", function(ctx)', *aliases, 'end)']),
            }, bare=True)
            for case in ("direct", "aliases"):
                code, out, err = self.run_test(folder, "--name", case, "--client", client, "--format", "json", "--confidence-min", "HIGH", "--strict")
                self.assertEqual(code, 1, err + out)
                report = json.loads(out)
                self.assertEqual(report["failed"], 0, out)
                self.assertTrue(any("setsecurehookforbidden" in failure for failure in report["strictFailures"]))
                notes = report["warnings"][client]
                for name, scope in (("table.freeze", "other TOCs"), (defaults[client][0], "raw reads"),
                                    ("setsecurehookforbidden", "dynamic")):
                    self.assertEqual(sum(name in note and scope in note for note in notes), 1, notes)
                evidence = report["confidence"][client]
                self.assertEqual(evidence["level"], "PARTIAL")
                self.assertEqual(evidence["unmodeledStubs"], sorted(names))
                self.assertEqual(evidence["typedDefaults"], sorted(defaults[client] + ["widgetMethods." + n for n in methods.values()]))
                self.assertIn("table.freeze", evidence["chosenDefaults"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_inferred_team_points_limit_the_supplied_scenario(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.points(team)
    return GetBattlegroundPoints(team)
end
""",
            "tests/test_scores.lua": """
local ct = ...
ct.test("scores", {scenario="scores"}, function(ctx)
    ctx.character({pvp={match={kind="battleground", state=Enum.PvPMatchState.Complete, winner=0, duration=72,
                               teamPoints={[0]=1750,[1]=900,maxPoints=1800}}}})
    ctx.same({ctx.ns.points(0)}, {1750,1800}, "first")
    ctx.same({ctx.ns.points(1)}, {900,1800}, "second")
end)
""",
        }, bare=True)
        for client in ("era", "forever"):
            cases = {client: {"scores": ["first", "second"]}}
            got = ct.addon_tests(folder, client=client, check_scenarios=cases, gap_trace={client: {"GetBattlegroundPoints": True}})
            row, = ct.scenario_report(got, cases)
            self.assertEqual(row["status"], "verified", got["results"])
            self.assertEqual(row["fidelity"], {"chosenDefaults": ["inferred.GetBattlegroundPoints"]})
            self.assertEqual(ct.confidence_report(got)[client]["level"], "PARTIAL")
            self.assertEqual(got["gapTrace"][client][0]["name"], "GetBattlegroundPoints")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_frame_method_without_a_return_value_is_no_answer_of_a_window(self):
        # Blizzard's documentation lists Minimap:UpdateBlips without a return value. The second call returns one that was never read.
        folder = self.folder({"tests/test_map.lua": 'local ct = ...\nct.test("map", { level = 11 }, function(ctx) Accumulate() end)\n'}, bare=True)
        for body, named in (("Minimap:UpdateBlips()", []), ("local id = C_AdventureJournal.CanBeShown()", ["blizzard.C_AdventureJournal.CanBeShown"])):
            with self.subTest(body=body), self.blizzard_code(f"function Accumulate() {body} end\n", client="forever"):
                got = ct.addon_tests(folder, client="forever")
                self.assertEqual([row["ok"] for row in got["results"]], [True], got["results"])
                self.assertEqual(list(got.get("chosenDefaults", {}).get("forever", [])), named)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_an_assumed_answer_of_the_login_is_named_and_keeps_the_score(self):
        folder = self.folder({"Core.lua": "Accumulate()\n", "tests/test_login.lua": """local ct = ...
ct.test("quiet", { level = 11 }, function(ctx) ctx.eq(1, 1) end)
ct.test("later", { level = 11 }, function(ctx) Accumulate() end)
ct.test("old", { level = 10 }, function(ctx) ctx.eq(1, 1) end)
"""}, bare=True)
        code = "function Accumulate() local shown = C_AdventureJournal.CanBeShown() end\n"
        call = "C_AdventureJournal.CanBeShown"
        with self.blizzard_code(code, client="forever"):
            for name, level, chosen, windows in (("quiet", "HIGH", [], ["login." + call]), ("old", "HIGH", [], []),
                                                 ("later", "PARTIAL", ["blizzard." + call], [])):
                with self.subTest(name=name):
                    got = ct.addon_tests(folder, client="forever", name=name)
                    row = ct.confidence_report(got)["forever"]
                    self.assertEqual((row["level"], row.get("chosenDefaults", []), row.get("windowAnswers", [])), (level, chosen, windows))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_callback_of_the_addon_is_no_window_of_the_login(self):
        # The callback ends in a tail call, so its frame is gone.
        folder = self.folder({"Core.lua": 'Accumulate(function() return UnitStat("player", 1) end)\n',
                              "tests/test_callback.lua": 'local ct = ...\nct.test("quiet", { level = 11 }, function(ctx) ctx.eq(1, 1) end)\n'}, bare=True)
        with self.blizzard_code("function Accumulate(callback) local n = callback(); return n end\n"):
            got = ct.addon_tests(folder, client="era")
        self.assertEqual([row["ok"] for row in got["results"]], [True], got["results"])
        self.assertEqual(got["windowAnswers"], {})

    def test_the_report_keeps_login_answers_apart(self):
        self.assertEqual(ct.window_lines([]), [])
        self.assertEqual(ct.window_names({"login.A", "blizzard.A", "blizzard.B", "blizzard.C", "login.D"}, ["B", "blizzard.C"]), ["blizzard.A", "login.D"])  # each once, and not when it counts
        login = ["login.C_Test.Name%d" % n for n in range(10)]
        reply, taken = ct.window_lines(login + ["serverRules.auctionquery"])
        self.assertTrue(reply.endswith(": auctionquery"), reply)
        self.assertIn("took 10 assumed answers during the login", taken)
        self.assertTrue(taken.endswith("C_Test.Name8, C_Test.Name9"), taken)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_level_11_names_a_game_answer_without_a_recording(self):
        # Rule 93 is recorded as 2 and rule 1 as 0 on both clients, each without decimal places (#1212).
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.float(rule, places)
    local value = C_GameRules.GetGameRuleAsFloat(rule, places)
    return value
end
function ns.area(id)
    local name = C_Map.GetAreaInfo(id)
    return name
end
function ns.cooldown(id)
    local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(id)
    return info
end
""",
            "tests/test_rules.lua": """
local ct = ...
ct.test("assumed", { level = 11 }, function(ctx)
    ctx.eq(ctx.ns.float(93, 2), 0.02)
    ctx.eq(ctx.ns.float(93, "2"), 0.02)
    ctx.eq(ctx.ns.float("93"), 2)
    ctx.eq(ctx.ns.area(999999), nil)
end)
ct.test("known", { level = 11 }, function(ctx)
    ctx.eq(ctx.ns.float(1, 2), 0)
    ctx.eq(ctx.ns.float(93), 2)
    ctx.eq(ctx.ns.float(93, 0), 2)
    if select(4, GetBuildInfo()) >= 16000 then ctx.eq(pcall(ctx.ns.float, 0), false) end
    ctx.ok(ctx.ns.area(12))
    ctx.state({ gameRules = { [93] = 150 }, areas = { [999999] = "Test Hill" } })
    ctx.eq(ctx.ns.float(93, 2), 1.5)
    ctx.eq(ctx.ns.float("PremadeGroupFinderStyle", 2), 1.5)
    ctx.eq(ctx.ns.float("93", 2), 1.5)
    ctx.eq(ctx.ns.area(999999), "Test Hill")
    ctx.state({ areas = { [999999] = false }, cooldownViewer = { [5] = { spellID = 1, category = 0 } } })
    ctx.eq(ctx.ns.area(999999), nil)
    ctx.eq(ctx.ns.cooldown(777), nil)
end)
ct.test("released", { level = 10 }, function(ctx)
    ctx.eq(ctx.ns.float(93, 2), 0)
    ctx.eq(ctx.ns.area(999999), nil)
end)
"""}, bare=True)
        assumed = ["C_GameRules.GetGameRuleAsFloat", "C_Map.GetAreaInfo"]
        for client in ("era", "forever"):
            for name, chosen, derived in (("assumed", assumed, 0), ("known", [], 1), ("released", [], 0)):
                with self.subTest(client=client, name=name), self.blizzard_code(client=client):
                    got = ct.addon_tests(folder, client=client, name=name, track_measurements=True)
                    self.assertEqual([row["ok"] for row in got["results"]], [True], got["results"])
                    self.assertEqual(sorted(got.get("chosenDefaults", {}).get(client, [])), chosen)
                    counts = got.get("measuredCalls", {}).get(client, {}).get("C_GameRules.GetGameRuleAsFloat", {})
                    self.assertEqual(counts.get("derived", 0), derived, got.get("measuredCalls"))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_reviewed_inferences_are_attributed_to_real_addon_calls(self):
        # The addon owns the calls. Supplying fixtures from a test must never earn native agreement.
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.sample(era, events)
    local f = CreateFrame("Frame")
    for event in pairs(events) do f:RegisterEvent(event) end
    f.PortraitContainer = {portrait = f:CreateTexture()}
    SetLootPortrait(f)
    GetAchievementReward(5, 1)
    GetInspectTalent(1, 1)
    GetLFGRoleUpdateMember(1)
    GetNumScenarios()
    GetWarGameQueueStatus()
    GetBattlegroundPoints(1)
    GuildMasterAbsent()
    C_ArrowCalloutManager.HideCallout(42)
    C_Debug.DashboardIsEnabled()
    local model = CreateFrame("PlayerModel", "ProbePreview", UIParent)
    model:AdvanceTime()
    model:ZeroCachedCenterXY()
    local box = CreateFrame("EditBox", "ProbeBox", UIParent)
    box:SetFocus()
    box:ResetInputMode()
    local scene = CreateFrame("ModelScene", "ProbeScene", UIParent)
    scene:CreateActor()
    scene:TakeActor()
    if era then
        C_LootHistory.SetExpiration(2)
        C_LootHistory.GetExpiration()
        GetArenaTeamGdfInfo(1)
        StartAuction(10, 30, 1, 2, 3)
    else
        ArchaeologyGetIconInfo(1)
        GetNumTreasurePickerItems()
        GetTreasurePickerItemInfo(1)
        GetPvpTalentInfoBySpecialization(71, 2)
        GetPlayerTradeCurrency()
        GetTargetTradeCurrency()
        GetTaskPOIs({})
        C_Trophy.MonumentCloseMonumentUI()
        C_WoWLabsMatchmaking.IsWowLabsMatchmakingMember()
        Kiosk.ShouldDeleteAllCharacters()
    end
end
""",
            "tests/test_inference.lua": """
local ct = ...
ct.test("conditional", function(ctx)
    local era = ctx.client == "era"
    local events = era and {ACCOUNT_MONEY=true, SUPER_TRACKING_CHANGED=true, HONOR_LEVEL_UPDATE=true}
        or {PLAYERBANKBAGSLOTS_CHANGED=true}
    local row = {n=2, [2]=7}
    ctx.character({unavailableEvents=events, achievements={[5]={rewardResults={row}}},
        target={name="Inspectee", class="WARRIOR", guid="Player-1-00000001",
            specializations={{talents={{id=10, inspectResult=row}}}}},
        loot={portraitTexture=42,{money=1}}, guild={name="Order", masterAbsent=false},
        lfg={roleCheck={members={{roleResult=row}}}, scenarioChoiceOrder={}},
        pvp={warGameQueueStatus=row, arenaSeasonUsesTeams=era or nil,
            arenaTeams=era and {{name="Order", size=2, gdfInfo=row}} or nil,
            match={kind="battleground", state=Enum.PvPMatchState.Complete, winner=0, duration=72,
                teamPoints={[0]=1750,[1]=900,maxPoints=1800}}}})
    ctx.state({arrowCallouts={ids={[42]=true},hide=true},
        widgetEffects={ProbePreview={stepSeconds=1,centerX=1,centerY=2},ProbeScene={takeActorIndex=1},
                       ProbeBox={resetComposition=true}}})
    if era then
        ctx.character({bags={[0]={slots={{id=81,name="Cloth",count=6}}}}})
        ctx.state({lootHistory={expiration=0}, auctions={open=true,captureStartAuction=true},
                   account={debugDashboardEnabled=false}})
        C_Container.PickupContainerItem(0,1)
        ClickAuctionSellItemButton(nil,"LeftButton")
    else
        ctx.state({archaeology={races={},iconResults={row}}, garrison={monument={open=true,trophies={}}},
            account={debugDashboardEnabled=false,kioskEnabled=true,kioskSession={shouldDeleteAllCharacters=false},
                     wowLabsMatchmakingMember=false}})
        ctx.character({quests={treasurePicker={questID=71,items={row}}, taskPOIOrder={[1411]={}}},
            trade={playerCurrency=row,targetCurrency=row}, traits={pvpTalentInfo={[17]={name="Guard",spellID=52}},
                pvpTalentIDsBySpecialization={[71]={[2]=17}}}})
        C_QuestLog.SetMapForQuestPOIs(1411)
    end
    NotifyInspect("target")
    ctx.advance(0.01)
    ctx.ns.sample(era,events)
end)
""",
        }, bare=True)
        scopes = json.loads((Path(ROOT) / "tools/gap-scope.json").read_text())
        for client, policy in scopes.items():
            expected = set(policy["required"] + policy["deferred"])
            got = ct.addon_tests(folder, client=client, gap_trace={client: dict.fromkeys(expected, True)})
            self.assertEqual([r["ok"] for r in got["results"]], [True], got["results"])
            confidence = ct.confidence_report(got)[client]
            self.assertEqual(confidence["level"], "PARTIAL")
            choices = {name[len("inferred."):].removeprefix("eventRegistration.")
                       for name in confidence["chosenDefaults"] if name.startswith("inferred.")}
            self.assertEqual(choices, expected)
            calls = {row["name"] for row in got["gapTrace"][client] if row["owner"] == "addon"}
            self.assertEqual(calls, expected)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_unknown_frame_templates_lower_only_the_calling_addons_confidence(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.make(template)
    return CreateFrame("Frame", nil, UIParent, template)
end
""",
            "tests/test_templates.lua": """
local ct = ...
ct.test("fixture", {scenario="fixture"}, function(ctx)
    CreateFrame("Frame", nil, UIParent, "CTFixtureOnly")
    ctx.eq(ctx.ns.make("BackdropTemplate"):GetObjectType(), "Frame", "known")
end)
ct.test("missing", {scenario="missing"}, function(ctx)
    CreateFrame("Frame", nil, UIParent, "CTMissing")
    ctx.eq(ctx.ns.make("BackdropTemplate, CTMissing, CTOther"):GetObjectType(), "Frame", "built")
    ctx.ns.make("CTMissing")
end)
""",
        }, bare=True)
        path = Path(folder) / "scenarios.json"
        path.write_text(json.dumps({c: {"fixture": ["known"], "missing": ["built"]} for c in ("era", "forever")}))
        code, out, err = self.run_test(folder, "--require-scenarios", str(path), "--confidence-min", "HIGH", "--format", "json")
        data = json.loads(out)
        self.assertEqual(data["failed"], 0, err + out)
        self.assertEqual(code, 1, err + out)
        expected = ["templates.CTMissing", "templates.CTOther"]
        for client in ("era", "forever"):
            self.assertEqual(data["confidence"][client]["level"], "PARTIAL")
            self.assertEqual(data["confidence"][client]["chosenDefaults"], expected)
            cases = {r["scenario"]: r for r in data["scenarios"] if r["client"] == client}
            self.assertEqual(cases["fixture"]["status"], "verified")
            self.assertNotIn("chosenDefaults", cases["fixture"].get("fidelity", {}))
            self.assertEqual(sorted(cases["missing"]["fidelity"]["chosenDefaults"]), expected)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_only_instantiated_virtual_templates_report_missing_parents(self):
        folder = self.folder({
            "TestedAddon_Vanilla.toc": "## Interface: 11509\nTemplates.xml\nCore.lua\n",
            "Templates.xml": """<Ui>
                <Frame virtual="true" name="Unused" inherits="CTUnusedParent"/>
                <Frame virtual="true" name="Base" inherits="CTMissingParent"/>
                <Frame virtual="true" name="Child" inherits="Base"/>
            </Ui>""",
            "Core.lua": 'local _, ns = ...\nfunction ns.make() CreateFrame("Frame", nil, UIParent, "child") end\n',
            "tests/test_templates.lua": 'local ct = ...\nct.test("child", function(ctx) ctx.ns.make() end)\n',
        }, bare=True)
        code, out, err = self.run_test(folder, "--client", "era", "--confidence-min", "HIGH", "--format", "json")
        data = json.loads(out)
        self.assertEqual(data["failed"], 0, err + out)
        self.assertEqual(code, 1, err + out)
        self.assertEqual(data["confidence"]["era"]["chosenDefaults"], ["templates.CTMissingParent"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_injected_catalog_registration_does_not_prove_a_matching_simulator_trigger(self):
        events = {"era": ["SUPER_TRACKING_CHANGED", "HONOR_LEVEL_UPDATE", "ACCOUNT_MONEY"],
                  "forever": ["PLAYERBANKBAGSLOTS_CHANGED"]}
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
local f = CreateFrame("Frame")
ns.subscribe = function(name) f:RegisterEvent(name) end
f:SetScript("OnEvent", function(_, event) ns.seen = event end)
""",
            "tests/test_events.lua": """
local ct = ...
local events = { era = { "SUPER_TRACKING_CHANGED", "HONOR_LEVEL_UPDATE", "ACCOUNT_MONEY" },
                 forever = { "PLAYERBANKBAGSLOTS_CHANGED" } }
ct.test("listeners", {scenario="listeners"}, function(ctx)
    for _, event in ipairs(events[ctx.client]) do
        ctx.ns.subscribe(event)
        ctx.fire(event)
        ctx.eq(ctx.ns.seen, event, event)
    end
end)
""",
        }, bare=True)
        path = Path(folder) / "scenarios.json"
        for source, expected in (("simulator", "unverified"), ("injected", "verified")):
            cases = {c: {"listeners": {"checks": names, "eventSequence": [{"event": n, "source": source} for n in names]}}
                     for c, names in events.items()}
            path.write_text(json.dumps(cases))
            code, out, err = self.run_test(folder, "--require-scenarios", str(path), "--confidence", "--format", "json")
            self.assertEqual(code, int(source == "simulator"), err + out)
            report = json.loads(out)
            self.assertEqual({r["client"]: r["status"] for r in report["scenarios"]},
                             {c: expected for c in events})
            for row in report["scenarios"]:
                client = row["client"]
                gaps = sorted("eventPayloads." + n for n in events[client])
                self.assertEqual(report["confidence"][client]["level"], "PARTIAL")
                self.assertEqual(report["confidence"][client]["chosenDefaults"], gaps)
                self.assertEqual(row["fidelity"]["chosenDefaults"], gaps)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_registry_frame_delivery_tracks_the_addon_callback(self):
        folder = self.folder({"Core.lua": """
local _, ns = ...
function ns.start(event, bound)
    local function refresh(owner, key) owner.last = key or "plain" end
    if bound then
        EventRegistry:RegisterFrameEventAndCallbackWithHandle(event, refresh, ns, "bound")
    else
        EventRegistry:RegisterFrameEventAndCallback(event, refresh, ns)
    end
end
""", "tests/test_registry.lua": """
local ct = ...
ct.test("refresh", function(ctx)
    local names = ctx.client == "era" and {"ACCOUNT_MONEY", "SUPER_TRACKING_CHANGED", "HONOR_LEVEL_UPDATE"}
        or {"PLAYERBANKBAGSLOTS_CHANGED"}
    for i, event in ipairs(names) do
        if i == 2 then EventRegistry:RegisterFrameEventAndCallback(event, function() end, {}, "first") end
        ctx.ns.start(event, i ~= 2)
        ctx.ns.last = nil
        ctx.fire(event)
        ctx.eq(ctx.ns.last, i == 2 and "plain" or "bound")
    end
end)
ct.test("manual", function(ctx)
    local event = ctx.client == "era" and "ACCOUNT_MONEY" or "PLAYERBANKBAGSLOTS_CHANGED"
    ctx.ns.start(event, false)
    EventRegistry:TriggerEvent(event)
    ctx.eq(ctx.ns.last, "plain")
end)
"""}, bare=True)
        names = {"era": ["ACCOUNT_MONEY", "SUPER_TRACKING_CHANGED", "HONOR_LEVEL_UPDATE"],
                 "forever": ["PLAYERBANKBAGSLOTS_CHANGED"]}
        for case in ("manual", "refresh"):
            got = ct.addon_tests(folder, name=case, gap_trace={c: dict.fromkeys(es, True) for c, es in names.items()})
            self.assertTrue(all(r["ok"] for r in got["results"]), got["results"])
            for client, events in names.items():
                delivered = set(events) if case == "refresh" else set()
                self.assertEqual(ct.confidence_report(got)[client]["level"], "PARTIAL" if delivered else "HIGH")
                self.assertEqual(set(got["chosenDefaults"].get(client, [])), {"eventPayloads." + e for e in delivered})
                hits = got["gapTrace"][client]
                self.assertEqual({r["name"] for r in hits if r["owner"] == "addon" and r["phase"] == "injected"}, delivered)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_wrapped_event_delivery_tracks_only_executed_addon_callbacks(self):
        folder = self.folder({"Core.lua": """
local _, ns = ...
function ns.observe(_, event) ns.last = event end
""", "tests/test_wrapped.lua": """
local ct = ...
local function listen(original, hook)
    local f, owner = CreateFrame("Frame"), {handler=original}
    hooksecurefunc(owner, "handler", hook)
    hooksecurefunc(owner, "handler", function() end)
    f:RegisterEvent("ACCOUNT_MONEY")
    f:SetScript("OnEvent", owner.handler)
end
ct.test("original", {scenario="original"}, function(ctx)
    listen(ctx.ns.observe, function() end)
    ctx.fire("ACCOUNT_MONEY")
    ctx.eq(ctx.ns.last, "ACCOUNT_MONEY", "delivered")
end)
ct.test("posthook", {scenario="posthook"}, function(ctx)
    listen(function() end, ctx.ns.observe)
    ctx.fire("ACCOUNT_MONEY")
    ctx.eq(ctx.ns.last, "ACCOUNT_MONEY", "delivered")
end)
ct.test("helper", function(ctx)
    local owner = {helper=ctx.ns.observe}
    hooksecurefunc(owner, "helper", function() end)
    listen(function() owner.helper(nil, "other") end, function() end)
    ctx.fire("ACCOUNT_MONEY")
    ctx.eq(ctx.ns.last, "other")
end)
ct.test("unreached", function(ctx)
    listen(function() error("stop") end, ctx.ns.observe)
    ctx.raises(function() ctx.fire("ACCOUNT_MONEY") end, "stop")
    ctx.eq(ctx.ns.last, nil)
end)
"""}, bare=True)
        path = Path(folder) / "events.json"
        for name in ("original", "posthook", "unreached", "helper"):
            delivered = name in ("original", "posthook")
            args = []
            if delivered:
                spec = {"checks": ["delivered"], "eventSequence": ["ACCOUNT_MONEY"]}
                path.write_text(json.dumps({c: {name: spec} for c in ct.CLIENT_ALIAS}))
                args = ["--require-scenarios", str(path)]
            code, out, err = self.run_test(folder, "--name", name, *args, "--confidence", "--format", "json")
            self.assertEqual(code, 0, err + out)
            report = json.loads(out)
            self.assertEqual(report["confidence"]["forever"]["level"], "HIGH")
            era = report["confidence"]["era"]
            self.assertEqual(era.get("chosenDefaults", []),
                             ["eventPayloads.ACCOUNT_MONEY"] if delivered else [])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_simulator_payload_confidence_preserves_delivery_evidence(self):
        folder = self.folder({"Core.lua": """
local _, ns = ...
local f = CreateFrame("Frame")
function ns.listen()
    f:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED")
    f:SetScript("OnEvent", function(_, _, previous, current) ns.current = current end)
end
""", "tests/test_targets.lua": """
local ct = ...
ct.test("target", {scenario="target"}, function(ctx)
    if ctx.client == "forever" then
        ctx.character({softinteract={name="Guard", guid="Creature-1"}})
    end
    ctx.ns.listen()
    ctx.character({softinteract={name="Scout", guid="Creature-2"}})
    ctx.eq(ctx.ns.current, "Creature-2", "acquired")
end)
"""}, bare=True)
        event = "PLAYER_SOFT_INTERACT_CHANGED"
        order = [{"event": event, "source": "simulator"}]
        path = Path(folder) / "events.json"
        path.write_text(json.dumps({c: {"target": {"checks": ["acquired"], "eventSequence": order}}
                                    for c in ct.CLIENT_ALIAS}))
        code, out, err = self.run_test(folder, "--require-scenarios", str(path), "--confidence", "--format", "json")
        self.assertEqual(code, 0, err + out)
        report = json.loads(out)
        self.assertEqual(len(report["scenarios"]), 2)
        for row in report["scenarios"]:
            self.assertEqual(row["status"], "verified")
            self.assertEqual(row["matchedEvents"], order)
            evidence = report["confidence"][row["client"]]
            missing = row["client"] == "era"
            self.assertEqual(evidence["level"], "PARTIAL" if missing else "HIGH")
            for source in (evidence, row.get("fidelity", {})):
                self.assertEqual(source.get("chosenDefaults", []), ["eventPayloads." + event] if missing else [])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_event_confidence_only_counts_unchecked_deliveries_to_the_addon(self):
        folder = self.folder({"Core.lua": """
local _, ns = ...
local f = CreateFrame("Frame")
function ns.listen(event, fail)
    f:RegisterEvent(event)
    f:HookScript("OnEvent", function(_, name)
        if fail then error("cannot handle") end
        ns.last = name
    end)
end
""", "tests/test_delivery.lua": """
local ct = ...
ct.test("listener", function(ctx)
    ctx.ns.listen("ACCOUNT_MONEY")
    ctx.fire("ACCOUNT_MONEY")
    ctx.eq(ctx.ns.last, "ACCOUNT_MONEY")
end)
ct.test("caught", function(ctx)
    ctx.ns.listen("ACCOUNT_MONEY", true)
    ctx.raises(function() ctx.fire("ACCOUNT_MONEY") end, "cannot handle")
end)
ct.test("setup", function(ctx)
    ctx.ns.listen("ACCOUNT_MONEY")
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYERBANKBAGSLOTS_CHANGED")
    f:RegisterEvent("HONOR_LEVEL_UPDATE")
    f:SetScript("OnEvent", function() end)
    ctx.fire("PLAYERBANKBAGSLOTS_CHANGED")
    ctx.fire("HONOR_LEVEL_UPDATE", true)
end)
"""}, bare=True)
        for name in ("setup", "listener", "caught"):
            code, out, err = self.run_test(folder, "--name", name, "--confidence-min", "HIGH", "--format", "json")
            report = json.loads(out)
            self.assertEqual(report["failed"], 0, err + out)
            self.assertEqual(code, int(name != "setup"))
            self.assertEqual(report["confidence"]["forever"]["level"], "HIGH")
            era = report["confidence"]["era"]
            self.assertEqual(era["level"], "PARTIAL" if name != "setup" else "HIGH")
            self.assertEqual(era.get("chosenDefaults", []), ["eventPayloads.ACCOUNT_MONEY"] if name != "setup" else [])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_injected_payload_types_affect_confidence_without_publishing_arguments(self):
        folder = self.folder({"Core.lua": """
local _, ns = ...
local f = CreateFrame("Frame")
for _, name in ipairs({"CANCEL_PLAYER_COUNTDOWN", "CLUB_ADDED", "TRACKED_HOUSE_CHANGED",
                       "ENCHANT_SPELL_COMPLETED", "NAME_PLATE_UNIT_ADDED", "SPELL_RANGE_CHECK_UPDATE",
                       "BAG_UPDATE", "UI_ERROR_MESSAGE", "PLAYER_ENTERING_WORLD", "UNIT_POWER_UPDATE", "UNIT_SPELLCAST_STOP", "UPDATE_UI_WIDGET"}) do
    f:RegisterEvent(name)
end
f:SetScript("OnEvent", function(_, name) ns.seen = name end)
""", "tests/test_types.lua": """
local ct = ...
ct.test("supported", function(ctx)
    ctx.fire("TRACKED_HOUSE_CHANGED", nil)
    ctx.fire("SPELL_RANGE_CHECK_UPDATE", "Fireball", true, true)
    ctx.fire("SPELL_RANGE_CHECK_UPDATE", 133, true, true)
    ctx.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    ctx.fire("ENCHANT_SPELL_COMPLETED", true, {})
    ctx.fire("UNIT_POWER_UPDATE", "player", "MANA")
    ctx.fire("BAG_UPDATE", 0)
    ctx.fire("UI_ERROR_MESSAGE", 1, "example")
    ctx.fire("PLAYER_ENTERING_WORLD", false, true)
    ctx.fire("UPDATE_UI_WIDGET", {})
    ctx.fire("UNIT_SPELLCAST_STOP", "player", "Cast-1", 133, nil)
    ctx.eq(ctx.ns.seen, "UNIT_SPELLCAST_STOP")
end)
ct.test("invalid", function(ctx)
    ctx.fire("CLUB_ADDED", false)
    ctx.fire("CANCEL_PLAYER_COUNTDOWN", nil, false)
    ctx.fire("SPELL_RANGE_CHECK_UPDATE", false, true, true)
    ctx.fire("NAME_PLATE_UNIT_ADDED", 1)
    ctx.fire("ENCHANT_SPELL_COMPLETED", true, "wrong")
    ctx.fire("UNIT_POWER_UPDATE", 123, "MANA")
    ctx.fire("BAG_UPDATE", "private-value")
    ctx.fire("UI_ERROR_MESSAGE", 1, false)
    ctx.fire("PLAYER_ENTERING_WORLD", 0, nil)
    ctx.fire("UPDATE_UI_WIDGET", 1)
    ctx.fire("UNIT_SPELLCAST_STOP", "player", "Cast-1", "private-value")
    ctx.eq(ctx.ns.seen, "UNIT_SPELLCAST_STOP")
end)
"""}, bare=True)
        for name in ("supported", "invalid"):
            code, out, err = self.run_test(folder, "--name", name, "--confidence-min", "HIGH", "--format", "json")
            report = json.loads(out)
            self.assertEqual(report["failed"], 0, err + out)
            self.assertNotIn("private-value", out)
            self.assertEqual(code, int(name == "invalid"), out)
            for client in ct.CLIENT_ALIAS:
                evidence = report["confidence"][client]
                self.assertEqual(evidence["level"], "HIGH" if name == "supported" else "PARTIAL")
                if name == "invalid":
                    self.assertEqual(evidence["chosenDefaults"], ["eventPayloads." + n for n in
                                     ("BAG_UPDATE", "CANCEL_PLAYER_COUNTDOWN", "CLUB_ADDED", "ENCHANT_SPELL_COMPLETED", "NAME_PLATE_UNIT_ADDED", "PLAYER_ENTERING_WORLD",
                                      "SPELL_RANGE_CHECK_UPDATE", "UI_ERROR_MESSAGE", "UNIT_POWER_UPDATE", "UNIT_SPELLCAST_STOP", "UPDATE_UI_WIDGET")])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_item_confidence_distinguishes_recorded_nil_from_missing_returns(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.read(id)
    if rawget(_G, "GetItemInfo") then GetItemInfo(id) end
    return C_Item.GetItemInfo(id)
end
""", "tests/test_info.lua": """
local ct = ...
ct.test("missing", function(ctx)
    ctx.eq(ctx.ns.read(9000002), "Incomplete")
end)
ct.test("published", function(ctx) -- the description comes from the item table of the build (#1208)
    ctx.eq(ctx.ns.read(2589), "Linen Cloth")
    ctx.eq(select(18, ctx.ns.read(2589)), "")
    ctx.eq(select(8, ctx.ns.read(2589)), 20)
    ctx.eq(select(11, ctx.ns.read(2589)), 13)
    ctx.eq(select(18, ctx.ns.read(889)), "This dusty letter from long ago was never sent.")
end)
ct.test("complete", function(ctx)
    C_Item.GetItemInfo(2589) -- test setup alone does not lower confidence
    local info = {ctx.ns.read(9000001)}
    ctx.eq(info[1], "Sample")
    ctx.eq(info[11], 0)
    ctx.eq(info[17], false)
    ctx.eq(info[18], "")
end)
""", **{client + "-items.json": json.dumps({"items": {"9000001": {
            "name": "Sample", "quality": 0, "nReturns": 18, "sellPrice": 0,
            "isCraftingReagent": False, "itemDescription": "",
            "nilReturns": [4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16]},
            "9000002": {"name": "Incomplete", "quality": 0, "nReturns": 18, "nilReturns": [16]}}})
            for client in ct.CLIENT_ALIAS}}, bare=True)
        for case in ("missing", "complete", "published"):
            with self.subTest(case=case):
                code, out, err = self.run_test(folder, "--recordings", folder, "--name", case,
                                               "--confidence-min", "HIGH", "--format", "json")
                report = json.loads(out)
                self.assertEqual(report["failed"], 0, err + out)
                self.assertEqual(code, int(case == "missing"), err + out)
                for client in ct.CLIENT_ALIAS:
                    expected = ["C_Item.GetItemInfo"] if case == "missing" else []
                    if case == "missing" and client == "era":
                        expected.append("GetItemInfo")
                    self.assertEqual(report["confidence"][client].get("chosenDefaults", []), expected)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_values_that_the_auction_window_does_not_use_are_no_assumption(self):
        folder = self.folder({"tests/test_token.lua": """
local ct = ...
local function window(id, line)
    local path = debug.getinfo(Accumulate, "S").source:match("^(.*/AddOns/)") .. "Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseSharedTemplates.lua"
    local read = assert(loadstring(("\\n"):rep(line - 1) .. "local name = C_Item.GetItemInfo(...); return name", path))
    local name = read(id)
    return name
end
ct.test("the line", { level = 11 }, function(ctx) ctx.eq(window(122284, 359), "WoW Token") end)
ct.test("another", { level = 11 }, function(ctx) ctx.eq(window(122284, 360), "WoW Token") end)
ct.test("a hook", { level = 11 }, function(ctx)
    local target = { ask = function() end }
    hooksecurefunc(target, "ask", function() return C_Item.GetItemInfo(122284) end)
    local path = debug.getinfo(Accumulate, "S").source:match("^(.*/AddOns/)") .. "Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseSharedTemplates.lua"
    assert(loadstring(("\\n"):rep(358) .. "local target = ...; local a = target.ask(), C_Item.GetItemInfo; return a", path))(target)
end)
"""}, bare=True)
        for name, want in (("the line", []), ("another", ["blizzard.C_Item.GetItemInfo"]), ("a hook", None)):
            with self.subTest(name=name), self.blizzard_code(client="forever"):
                code, out, err = self.run_test(folder, "--client", "forever", "--confidence", "--format", "json", "--name", name)
                self.assertEqual(code, 0, out + err)
                got = json.loads(out)["confidence"]["forever"].get("chosenDefaults", [])
                self.assertTrue(got) if want is None else self.assertEqual(got, want)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_merchant_confidence_tracks_only_price_dependent_calls(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.buy() BuyMerchantItem(1) end
function ns.sell() C_Container.UseContainerItem(0, 1) end
function ns.hover()
    C_Container.ShowContainerSellCursor(0, 1)
    if rawget(_G, "ShowInventorySellCursor") then ShowInventorySellCursor(5) end
end
function ns.cursor()
    C_Container.PickupContainerItem(0, 1)
    SellCursorItem()
end
function ns.junk()
    C_MerchantFrame.GetNumJunkItems()
    C_MerchantFrame.SellAllJunkItems()
end
""", "tests/test_prices.lua": """
local ct = ...
local function buy(ctx, price)
    ctx.character({money=100, merchant={items={{id=9000001, price=80, sellPrice=price}}}})
    ctx.ns.buy()
    ctx.eq(GetMoney(), 20, "purchase")
end
ct.test("supplied", function(ctx)
    buy(ctx, 7)
    ctx.ns.sell()
    ctx.eq(GetMoney(), 27, "configured price")
    buy(ctx, 0)
    ctx.ns.sell()
    ctx.eq(GetMoney(), 20, "explicit zero")
    buy(ctx)
end)
ct.test("estimated", function(ctx)
    buy(ctx)
    ctx.ns.sell()
    ctx.eq(GetMoney(), 40, "legacy estimate")
end)
ct.test("absent", function(ctx)
    ctx.character({money=10, merchant={}, equipment={[5]={id=9000001}}, bags={[0]={slots={{id=9000001,quality=0}}}}})
    ctx.ns.hover()
    if C_MerchantFrame and C_MerchantFrame.GetNumJunkItems then ctx.ns.junk() end
    ctx.ns.cursor()
    ctx.eq(GetMoney(), 10, "no known price")
end)
"""}, bare=True)
        for case in ("supplied", "estimated", "absent"):
            with self.subTest(case=case):
                code, out, err = self.run_test(folder, "--name", case, "--confidence-min", "HIGH", "--format", "json")
                report = json.loads(out)
                self.assertEqual(report["failed"], 0, err + out)
                self.assertEqual(code, int(case != "supplied"), err + out)
                for client in ct.CLIENT_ALIAS:
                    expected = []
                    if case == "estimated":
                        expected = ["C_Container.UseContainerItem"]
                    if case == "absent":
                        expected = ["C_Container.ShowContainerSellCursor", "SellCursorItem"]
                        if client == "era":
                            expected.append("ShowInventorySellCursor")
                        if client == "forever":
                            expected.extend(["C_MerchantFrame.GetNumJunkItems", "C_MerchantFrame.SellAllJunkItems"])
                    self.assertEqual(report["confidence"][client].get("chosenDefaults", []), sorted(expected))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_shared_server_answers_cannot_score_high(self):
        folder = self.folder({"Core.lua": "local _, ns = ...\nfunction ns.buy() BuyMerchantItem(1) end\n", "tests/test_server.lua": """
local ct = ...
local function shop(ctx)
    ctx.character({money=100, bags={[0]={size=4,slots={}}}, merchant={name="Shop", items={{id=9000001, price=80, sellPrice=7, numAvailable=1}}}})
end
ct.test("plain", function(ctx) shop(ctx); ctx.ns.buy(); ctx.settle(); ctx.eq(GetMoney(), 20, "money") end)
ct.test("buy", { server = true }, function(ctx) shop(ctx); ctx.ns.buy(); ctx.settle(); ctx.eq(GetMoney(), 20, "money") end)
ct.test("other", { server = true }, function(ctx)
    shop(ctx); ctx.server.act("Other", "buy", { item = 9000001 }); ctx.settle(); ctx.eq(GetMoney(), 100, "money")
end)
"""}, bare=True)
        for case in ("plain", "buy", "other"):
            with self.subTest(case=case):
                code, out, err = self.run_test(folder, "--name", case, "--confidence", "--format", "json")
                self.assertEqual(code, 0, err + out)
                for client in ct.CLIENT_ALIAS:
                    row = json.loads(out)["confidence"][client]
                    self.assertEqual(row.get("chosenDefaults", []), [] if case == "plain" else ["serverRules.buy"])
                    if case != "plain":
                        self.assertNotEqual(row["level"], "HIGH")
        wrong = self.folder({"Core.lua": "", "tests/test_server.lua": 'local ct = ...\nct.test("bad", { server = { dealy = 1 } }, function() end)\n'}, bare=True)
        code, out, err = self.run_test(wrong)
        self.assertNotEqual(code, 0)
        self.assertIn("server has an unknown key dealy", out + err)
        self.assertNotIn("the addon did not load", out + err)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_chosen_answers_lower_confidence_only_when_the_addon_uses_them(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.channels() return GetNumDisplayChannels() end
function ns.pets() return C_PetJournal.GetNumPets() end
function ns.GetNumPets() return 99 end
function ns.measured() return GetNumLanguages(), GetDungeonDifficultyID() end
""",
            "tests/test_fixed.lua": """
local ct = ...
ct.test("fixed", function(ctx)
    ctx.eq(ctx.ns.channels(), 0, "channel count")
    ctx.reload()
    ctx.eq(ctx.ns.channels(), 0, "channel count after reload")
    local total, owned = ctx.ns.pets()
    ctx.eq(total, 0, "total")
    ctx.eq(owned, 0, "owned")
end)
ct.test("override", {mocks = { GetNumDisplayChannels = { returns = { 7 } } }}, function(ctx)
    ctx.eq(ctx.ns.channels(), 7, "mock")
    local total = C_PetJournal.GetNumPets()
    ctx.eq(total, 0, "test code")
    local languages, difficulty = ctx.ns.measured()
    ctx.eq(languages, 2, "languages")
    ctx.ok(difficulty ~= nil, "difficulty")
end)
"""}, bare=True)
        code, out, err = self.run_test(folder, "--name", "fixed", "--strict", "--format", "json", "--confidence-min", "HIGH")
        self.assertEqual(code, 1, err + out)
        report = json.loads(out)
        self.assertEqual(report["failed"], 0, out)
        self.assertEqual(report["strictFailures"], [])
        self.assertEqual(report["format"], 11)
        for client in ct.CLIENT_ALIAS:
            confidence = report["confidence"][client]
            self.assertEqual(confidence["level"], "PARTIAL")
            self.assertEqual(confidence["chosenDefaults"], ["C_PetJournal.GetNumPets", "GetNumDisplayChannels"])
            self.assertFalse(confidence["typedDefaults"])
        self.assertIn("chosen defaults: C_PetJournal.GetNumPets, GetNumDisplayChannels", ct.confidence_text(report["confidence"]))
        code, out, err = self.run_test(folder, "--name", "override", "--confidence-min", "HIGH")
        self.assertEqual(code, 0, err + out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_only_an_unmeasured_sound_repeat_lowers_confidence(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
local checkbox = SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
function ns.start()
    local ok, handle = PlaySound(checkbox, "SFX")
    return handle
end
function ns.repeatKit()
    local ok, handle = PlaySound(checkbox)
    return ok, handle
end
""",
            "tests/test_sound.lua": """
local ct = ...
ct.test("immediate", function(ctx)
    ctx.ns.start()
    ctx.eq(ctx.ns.repeatKit(), nil, "refused, as measured (#882)")
end)
ct.test("between", function(ctx)
    ctx.ns.start()
    ctx.advance(.1)
    ctx.ok(ctx.ns.repeatKit(), "not measured, so it plays")
end)
ct.test("later", function(ctx)
    ctx.ns.start()
    ctx.advance(.2)
    ctx.ok(ctx.ns.repeatKit(), "plays again, as measured")
end)
"""}, bare=True)
        for name, status in (("immediate", 0), ("between", 1), ("later", 0)):
            with self.subTest(name=name):
                code, out, err = self.run_test(folder, "--name", name, "--confidence-min", "HIGH", "--format", "json")
                self.assertEqual(code, status, err)
                report = json.loads(out)
                self.assertEqual(report["failed"], 0)
                for client in ct.CLIENT_ALIAS:
                    confidence = report["confidence"][client]
                    self.assertEqual(confidence["level"], "PARTIAL" if status else "HIGH")
                    self.assertEqual(confidence.get("chosenDefaults", []), ["PlaySound"] if status else [])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_request_traces_cannot_certify_service_outcomes(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.refresh() C_Discord.RefreshAuth() C_Debug.ToggleWindDebugMenu() end
function ns.request()
    ns.kiosk = Kiosk.GetKioskLoginInfo()
    TargetToggle()
    OutageDetected()
    ClearOutage()
    RequestRatedInfo()
    RequestBattlegroundInstanceInfo(1)
    RequestRandomBattlegroundInstanceInfo()
    UpdateWarGamesList()
    C_ArrowCalloutManager.AcknowledgeCallout(42)
    if not C_LFGInfo.IsLFREnabled() then
        JoinLFG(1)
        JoinSingleLFG(1, 11)
        NeutralPlayerSelectFaction(2)
    end
    SetPOIIconOverlapDistance(1)
    SetPOIIconOverlapPushDistance(2)
    ChannelSetAllSilent("Custom", "Scout", true)
    ChannelSetPartyMemberSilent("Guard", false)
    GMSurveyAnswerSubmit(1, 0, "private reply")
    GMSurveyCommentSubmit("private comment")
    GMSurveySubmit()
    GetGMTicket()
    DeleteGMTicket()
    GMResponseResolve()
    GMReportLag(1)
    if rawget(_G, "LearnPvpTalents") then LearnPvpTalents(33, 22) end
    ReportBug("private report")
    ReportSuggestion("private suggestion")
    if rawget(_G, "GMSubmitBug") then
        GMSubmitBug("private report")
        GMSubmitSuggestion("private suggestion")
    end
    if rawget(_G, "C_Discord") then
        UnlearnSpecialization(1, false)
        C_Discord.Authorize()
        C_Discord.UpdateGuildLobby()
    else
        UnlearnSpecialization(1)
    end
end
""",
            "tests/test_requests.lua": """
local ct = ...
ct.test("outbound", function(ctx)
    ctx.state({arrowCallouts={[42]=true}, restrictedRequests={},
        account={kioskEnabled=true,kioskSession={loginAvailable=true}}})
    ctx.character({
        player={faction="Neutral",canSelectFaction=true,gmEuropaBugsEnabled=true,gmEuropaSuggestionsEnabled=true,
            gmSurveyQuestions={{text="Helpful?",answers={"Yes"}}}},
        channels={{name="Custom", roster={{name="Scout"}}}},
        group={type="party",members={{name="Guard"}}},
        quests={tracePOIOverlap=true},
        pvp={battlemasterIndex=1,battlegrounds={{name="First",instances={91}}}},
    })
    if rawget(_G, "C_Discord") then
        ctx.character({discord={enabled=true},guild={name="Guild",isOfficer=true},
            talents={legacyActions={},tabs={{id=62,name="Arcane"}}}})
    else
        ctx.character({lfg={traceJoinRequests=true,selected={[1]={11}},dungeons={[11]={category=1}}}})
    end
    ctx.ns.request()
    ctx.eq(ctx.state().arrowCallouts.requests[1],42,"acknowledgement")
    ctx.eq(#ctx.state().restrictedRequests,3,"restricted attempts")
    ctx.eq(ctx.ns.kiosk,"fixture-account","synthetic kiosk")
    if rawget(_G, "C_Discord") then
        ctx.character({discord={enabled=true, authorized=true}})
        ctx.ns.refresh()
        ctx.eq(ctx.state().restrictedRequests[4].api,"C_Debug.ToggleWindDebugMenu","debug attempt")
    end
    ctx.eq(ctx.character().pvp.ratedInfoRequested,true,"rated info request")
    ctx.eq(#ctx.character().poiOverlapRequests, 2, "setup calls")
    ctx.eq(#ctx.character().gmSurveyRequests, 3, "survey calls")
end)
ct.test("fixture only", function(ctx)
    RequestRatedInfo()
    ReportBug("test setup")
    ctx.eq(ctx.character().supportRequests[1], "ReportBug", "setup request")
end)
"""}, bare=True)
        code, out, err = self.run_test(folder, "--name", "outbound", "--format", "json", "--confidence-min", "HIGH")
        self.assertEqual(code, 1, err + out)
        report = json.loads(out)
        self.assertEqual(report["failed"], 0, out)
        self.assertNotIn("private ", out)
        for client in ct.CLIENT_ALIAS:
            expected = ["TargetToggle", "OutageDetected", "ClearOutage", "Kiosk.GetKioskLoginInfo",
                        "RequestRatedInfo", "RequestBattlegroundInstanceInfo", "RequestRandomBattlegroundInstanceInfo",
                        "UpdateWarGamesList", "SetPOIIconOverlapDistance", "SetPOIIconOverlapPushDistance", "ChannelSetAllSilent",
                        "ChannelSetPartyMemberSilent", "GMSurveyAnswerSubmit", "GMSurveyCommentSubmit",
                        "GMSurveySubmit", "GetGMTicket", "DeleteGMTicket", "GMResponseResolve", "GMReportLag",
                        "ReportBug", "ReportSuggestion", "UnlearnSpecialization", "C_ArrowCalloutManager.AcknowledgeCallout"]
            if client == "era":
                expected.extend(["GMSubmitBug", "GMSubmitSuggestion", "JoinLFG", "JoinSingleLFG", "NeutralPlayerSelectFaction"])
            if client == "forever":
                expected.extend(["C_Discord.Authorize", "C_Discord.UpdateGuildLobby", "C_Discord.RefreshAuth",
                                 "C_Debug.ToggleWindDebugMenu", "LearnPvpTalents"])
            confidence = report["confidence"][client]
            self.assertEqual(confidence["level"], "PARTIAL")
            self.assertEqual(confidence.get("chosenDefaults"), sorted(expected), confidence)
        code, out, err = self.run_test(folder, "--name", "fixture only", "--confidence-min", "HIGH")
        self.assertEqual(code, 0, err + out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_chat_membership_needs_explicit_state_for_high_confidence(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.membership()
    local c = C_ChatInfo
    return c.GetNumActiveChannels(), c.GetGeneralChannelLocalID and c.GetGeneralChannelLocalID()
end
""",
            "tests/test_channels.lua": """
local ct = ...
ct.test("implicit", function(ctx) ctx.eq(ctx.ns.membership(), 0, "idle") end)
ct.test("explicit", function(ctx)
    ctx.character({channels = {}})
    ctx.eq(ctx.ns.membership(), 0, "empty")
end)
"""}, bare=True)
        code, out, err = self.run_test(folder, "--name", "implicit", "--format", "json", "--confidence-min", "HIGH")
        self.assertEqual(code, 1, err + out)
        report = json.loads(out)
        self.assertEqual(report["failed"], 0, out)
        for client in ct.CLIENT_ALIAS:
            names = ["C_ChatInfo.GetNumActiveChannels"]
            if client == "forever":
                names.insert(0, "C_ChatInfo.GetGeneralChannelLocalID")
            self.assertEqual(report["confidence"][client]["chosenDefaults"], names)
        code, out, err = self.run_test(folder, "--name", "explicit", "--confidence-min", "HIGH")
        self.assertEqual(code, 0, err + out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_measurement_gate_rejects_argument_template_collisions(self):
        folder = self.folder({
            "Core.lua": """
UnitHasPowerType("player", 1)
UnitHasPowerType("player,1")
UnitHasPowerType("player", "1")
""",
            "tests/test_m.lua": 'local ct = ...; ct.test("load", function() end)',
        }, bare=True)
        code, out, err = self.run_test(folder, "--format", "json", "--require-current-measurements")
        report = json.loads(out)
        for client in ("era", "forever"):
            counts = report["measuredCalls"][client]["UnitHasPowerType"]
            self.assertEqual(counts["exact"], 1)
            self.assertEqual(counts["nearest"], 2)
            origin = "current" if client == "era" else "stale"
            self.assertEqual(counts, {"exact": 1, "nearest": 2, origin: 3})
        self.assertEqual(code, 1, err)
        self.assertEqual(report["failed"], 0)
        self.assertEqual(len(report["gateFailures"]), 2)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_saved_addon_callbacks_keep_tail_call_evidence(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.reward() return GetAchievementReward(1, 1) end
function ns.queue() return GetWarGameQueueStatus() end
function ns.power() return UnitHasPowerType("party3", 1) end
function ns.weekly() return C_DateAndTime.GetSecondsUntilWeeklyReset() end
""",
            "tests/test_alias.lua": """
local ct = ...
ct.test("saved", function(ctx)
    local read = ctx.ns.reward
    local queue = ctx.ns.queue
    local power = ctx.ns.power
    local weekly = ctx.ns.weekly
    read()
    power()
    local function callback()
        queue()
        weekly()
    end
    callback()
end)
ct.test("setup", function(ctx)
    local read = ctx.ns.reward
    local queue = GetWarGameQueueStatus
    local power = UnitHasPowerType
    do
        local read = GetAchievementReward
        read(1, 1)
    end
    local function callback()
        queue()
        power("party3", 1)
    end
    callback()
end)
""",
        }, bare=True)
        for name in ("setup", "saved"):
            code, out, err = self.run_test(folder, "--name", name, "--format", "json",
                                           "--confidence-min", "HIGH", "--require-current-measurements")
            result = json.loads(out)
            self.assertEqual(result["failed"], 0, err + out)
            self.assertEqual(code, int(name == "saved"), out)
            for client in ct.CLIENT_ALIAS:
                evidence = result["confidence"][client]
                calls = result["measuredCalls"][client]
                if name == "setup":
                    self.assertEqual(evidence["level"], "HIGH")
                    self.assertEqual(calls, {})
                else:
                    self.assertEqual(evidence["level"], "PARTIAL")
                    self.assertEqual(sorted(evidence["unmodeledStubs"]), ["GetAchievementReward", "GetWarGameQueueStatus"])
                    self.assertEqual(calls["UnitHasPowerType"]["nearest"], 1)
                    self.assertEqual(calls["C_DateAndTime.GetSecondsUntilDailyReset"]["derived"], 1)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_legacy_tail_call_evidence_stays_distinct_in_a_mixed_level_file(self):
        folder = self.folder({
            "Core.lua": """local _, ns = ...
function ns.find() return C_Calendar.GetNumDayEvents(0, 1) end
function LegacyPublicQuery() return GetAchievementReward(1) end
ns.list = {ns.find, other = ns.find}
""",
            "tests/test_levels.lua": """local ct = ...
ct.test("legacy", {level=8}, function(ctx)
    local saved = ctx.ns.find
    ctx.ns.find()
    ctx.ns["find"]()
    LegacyPublicQuery()
    saved()
    ctx.ns.list[1]()
    ctx.ns.list.other()
    pcall(ctx.ns.find)
end)
ct.test("latest", function(ctx) end)
""",
        }, bare=True)
        report = ct.addon_tests(folder)
        self.assertTrue(all(r["ok"] for r in report["results"]), report["results"])
        for client in ct.CLIENT_ALIAS:
            self.assertEqual([(r["name"], r["count"]) for r in report["emptyCalls"][client]],
                             [("C_Calendar.GetNumDayEvents", 3)])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_table_and_protected_callbacks_share_their_actual_origin_with_tracing(self):
        folder = self.folder({
            "Core.lua": """local _, ns = ...
function ns.reward() return GetAchievementReward(1, "private-value") end
function ns.queue() return GetWarGameQueueStatus() end
function ns.echo(...) return ... end
ns.handlers = { ns.reward, read = ns.queue, echo = ns.echo }
""",
            "tests/test_origin.lua": """local ct = ...
local function attempt(fn) return pcall(fn) end
ct.test("addon", function(ctx)
    local handlers = ctx.ns.handlers
    local function index() return 1 end
    handlers[index()]()
    handlers.read()
    handlers:read()
    assert(handlers:echo() == handlers)
    attempt(ctx.ns.reward)
    assert(xpcall(ctx.ns.queue, error))
    local saved = ctx.ns.reward
    saved()
    assert(select("#", handlers.echo(false, nil, nil)) == 3)
    assert(select("#", xpcall(ctx.ns.echo, error, false, nil, nil)) == 4)
end)
ct.test("setup", function(ctx)
    local handlers = { reward = GetAchievementReward, GetWarGameQueueStatus }
    handlers.reward(1, 1)
    handlers:reward()
    handlers[1]()
    assert(xpcall(GetWarGameQueueStatus, error))
    attempt(GetAchievementReward)
    local ok, msg = xpcall(error, function() return "caught" end, "stop")
    assert(not ok and msg == "caught")
end)
""",
        }, bare=True)
        targets = {"GetAchievementReward": True, "GetWarGameQueueStatus": True}
        for case in ("addon", "setup"):
            normal = ct.addon_tests(folder, name=case)
            traced = ct.addon_tests(folder, name=case, gap_trace=dict.fromkeys(ct.CLIENT_ALIAS, targets))
            hits = traced.pop("gapTrace")
            self.assertEqual(normal, traced)
            self.assertNotIn("private-value", json.dumps(hits))
            self.assertTrue(all(r["ok"] for r in normal["results"]), normal["results"])
            for client in ct.CLIENT_ALIAS:
                with self.subTest(case=case, client=client):
                    calls = {r["name"]: r["count"] for r in normal["emptyCalls"][client]}
                    self.assertEqual(calls, {"GetAchievementReward": 3, "GetWarGameQueueStatus": 3} if case == "addon" else {})
                    self.assertEqual({r["name"] for r in hits[client]}, set(targets))
                    self.assertEqual({r["owner"] for r in hits[client]}, {"addon" if case == "addon" else "test"})
                    if case == "addon":
                        self.assertEqual({(r["file"], r["line"]) for r in hits[client]}, {("Core.lua", 2), ("Core.lua", 3)})

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_protected_addon_callbacks_keep_tail_call_evidence(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
ns.original = pcall
function ns.reward() return GetAchievementReward(1, 1) end
function ns.power() return UnitHasPowerType("party3", 1) end
function ns.echo(...) assert(pcall == ns.original) return ... end
""",
            "tests/test_protected.lua": """
local ct = ...
ct.test("protected", function(ctx)
    assert(select("#", pcall(ctx.ns.echo, false, nil, nil)) == 4)
    assert(not pcall(error, "expected"))
    assert(not pcall(pcall))
    assert(pcall(ctx.ns.reward))
    assert(pcall(ctx.ns.power))
end)
ct.test("setup", function(ctx)
    assert(pcall(GetWarGameQueueStatus))
    assert(pcall(UnitHasPowerType, "party3", 1))
end)
""",
        }, bare=True)
        for name in ("setup", "protected"):
            code, out, err = self.run_test(folder, "--name", name, "--format", "json",
                                           "--confidence-min", "HIGH", "--require-current-measurements")
            result = json.loads(out)
            self.assertEqual(result["failed"], 0, err + out)
            self.assertEqual(code, int(name == "protected"), out)
            for client in ct.CLIENT_ALIAS:
                evidence = result["confidence"][client]
                calls = result["measuredCalls"][client]
                if name == "setup":
                    self.assertEqual(evidence["level"], "HIGH")
                    self.assertEqual(calls, {})
                else:
                    self.assertEqual(evidence["unmodeledStubs"], ["GetAchievementReward"])
                    self.assertEqual(calls["UnitHasPowerType"]["nearest"], 1)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_secure_calls_attribute_native_targets_and_tail_callbacks(self):
        folder = self.folder({
            "Core.lua": """local _, ns = ...
function LegacyRead() return GetAchievementReward(1, 1) end
function ns.native() return securecallfunction(GetAchievementReward, 1, 1) end
function ns.named() return securecall("GetAchievementReward", 1, 1) end
""",
            "tests/test_secure.lua": """local ct = ...
ct.test("test native", function()
    securecallfunction(GetAchievementReward, 1, 1)
    securecall("GetAchievementReward", 1, 1)
end)
ct.test("addon calls", function(ctx)
    securecallfunction(LegacyRead)
    securecall("LegacyRead")
    ctx.ns.native()
    ctx.ns.named()
end)
""",
        }, bare=True)
        targets = dict.fromkeys(ct.CLIENT_ALIAS, {"GetAchievementReward": True})
        for case, owner, count in (("test native", "test", 0), ("addon calls", "addon", 4)):
            with self.subTest(case=case):
                code, out, err = self.run_test(folder, "--name", case, "--format", "json",
                                               "--confidence-min", "HIGH")
                result = json.loads(out)
                self.assertEqual(result["failed"], 0, err + out)
                self.assertEqual(code, int(count > 0), out)
                traced = ct.addon_tests(folder, name=case, gap_trace=targets)
                for client in ct.CLIENT_ALIAS:
                    self.assertEqual(result["confidence"][client]["unmodeledStubs"],
                                     ["GetAchievementReward"] if count else [])
                    self.assertEqual(sum(row["count"] for row in traced["emptyCalls"][client]), count)
                    self.assertEqual({row["owner"] for row in traced["gapTrace"][client]}, {owner})

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_timer_gap_trace_preserves_callback_and_registration_owners(self):
        folder = self.folder({
            "Core.lua": """local _, ns = ...
function ns.read() return GetAchievementReward(1, 1) end
function ns.raw() C_Timer.After(0, GetAchievementReward) end
function ns.wrapped() C_Timer.After(0, ns.read) end
function ns.cancel() C_Timer.NewTimer(0, GetAchievementReward):Cancel() end
""",
            "tests/test_timer.lua": """local ct = ...
ct.test("raw", function(ctx) ctx.ns.raw(); ctx.advance(.1) end)
ct.test("wrapped", function(ctx) ctx.ns.wrapped(); ctx.advance(.1) end)
ct.test("cancel", function(ctx) ctx.ns.cancel(); ctx.advance(.1) end)
ct.test("mixed", function(ctx)
    ctx.ns.raw()
    C_Timer.After(0, GetAchievementReward)
    ctx.advance(.1)
end)
ct.test("replace", function(ctx)
    ctx.ns.cancel()
    C_Timer.After(0, function() return GetAchievementReward(1, 1) end)
    ctx.advance(.1)
end)
""",
        }, bare=True)
        targets = dict.fromkeys(ct.CLIENT_ALIAS, {"GetAchievementReward": True})
        expected = {"raw": {"addon"}, "wrapped": {"addon"}, "cancel": set(),
                    "mixed": {"addon", "test"}, "replace": {"test"}}
        for case, owners in expected.items():
            with self.subTest(case=case):
                normal = ct.addon_tests(folder, name=case)
                traced = ct.addon_tests(folder, name=case, gap_trace=targets)
                hits = traced.pop("gapTrace")
                self.assertEqual(normal, traced)
                self.assertTrue(all(row["ok"] for row in normal["results"]))
                for client in ct.CLIENT_ALIAS:
                    self.assertEqual({row["owner"] for row in hits[client]}, owners)
                    if case == "raw":
                        self.assertNotIn("file", hits[client][0])
                    if case == "wrapped":
                        self.assertEqual((hits[client][0]["file"], hits[client][0]["line"]), ("Core.lua", 2))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_raw_frame_script_gap_trace_uses_each_registration(self):
        folder = self.folder({
            "Core.lua": """local _, ns = ...
function ns.button() return CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate") end
function ns.set(frame) frame:SetScript("OnClick", GetAchievementReward) end
function ns.hook(frame) frame:HookScript("OnClick", GetAchievementReward) end
""",
            "tests/test_raw_click.lua": """local ct = ...
ct.test("set", function(ctx)
    local frame = ctx.ns.button()
    ctx.ns.set(frame)
    assert(frame:GetScript("OnClick") == GetAchievementReward)
    frame:Click()
end)
ct.test("hook", function(ctx)
    local frame = ctx.ns.button()
    ctx.ns.hook(frame)
    frame:Click()
end)
ct.test("mixed", function(ctx)
    local frame = ctx.ns.button()
    ctx.ns.set(frame)
    frame:HookScript("OnClick", GetAchievementReward)
    frame:Click()
end)
ct.test("replace", function(ctx)
    local frame = ctx.ns.button()
    ctx.ns.set(frame)
    frame:SetScript("OnClick", GetAchievementReward)
    frame:Click()
end)
ct.test("clear", function(ctx)
    local frame = ctx.ns.button()
    ctx.ns.set(frame)
    frame:SetScript("OnClick", nil)
    frame:Click()
end)
""",
        }, bare=True)
        targets = dict.fromkeys(ct.CLIENT_ALIAS, {"GetAchievementReward": True})
        expected = {"set": {"addon"}, "hook": {"addon"}, "mixed": {"addon", "test"},
                    "replace": {"test"}, "clear": set()}
        for case, owners in expected.items():
            with self.subTest(case=case):
                normal = ct.addon_tests(folder, name=case)
                traced = ct.addon_tests(folder, name=case, gap_trace=targets)
                hits = traced.pop("gapTrace")
                self.assertEqual(normal, traced)
                self.assertTrue(all(row["ok"] for row in normal["results"]), normal["results"])
                for client in ct.CLIENT_ALIAS:
                    self.assertEqual({row["owner"] for row in hits[client]}, owners)
                    self.assertTrue(all("file" not in row for row in hits[client]))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_measurement_gate_tracks_namespace_tail_calls_through_client_helpers(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
function ns.GetSecondsUntilWeeklyReset() return 0 end -- same field as the direct test call
function ns.weekly() return C_DateAndTime.GetSecondsUntilWeeklyReset() end
function ns:weeklyMethod() return C_DateAndTime.GetSecondsUntilWeeklyReset() end
""",
            "tests/test_week.lua": """
local ct = ...
ct.test("weekly", function(ctx)
    C_DateAndTime.GetSecondsUntilWeeklyReset()
    ctx.ns.weekly()
    ctx.ns:weeklyMethod()
end)
""",
        }, bare=True)
        code, out, err = self.run_test(folder, "--format", "json", "--require-current-measurements")
        self.assertEqual(code, 1, err + out)
        report = json.loads(out)
        self.assertEqual(report["failed"], 0)
        for client in ("era", "forever"):
            origin = "current" if client == "era" else "stale"
            self.assertEqual(report["measuredCalls"][client]["C_DateAndTime.GetSecondsUntilDailyReset"],
                             {"derived": 2, origin: 2})
        self.assertEqual(len(report["gateFailures"]), 1)
        self.assertIn("forever", report["gateFailures"][0])
        self.assertIn("stale", report["gateFailures"][0])
        code, out, err = self.run_test(folder, "--client", "era", "--require-current-measurements")
        self.assertEqual(code, 0, err + out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_measured_answers_distinguish_exact_nearest_and_test_code(self):
        folder = self.folder({
            "Core.lua": 'local x = UnitHasPowerType("player", 1)\nlocal y = UnitHasPowerType("party3", 1)',
            "tests/test_m.lua": 'local ct = ...; ct.test("calls", function(ctx) UnitHasPowerType("pet", 1); ctx.reload() end)',
        }, bare=True)
        got = ct.addon_tests(folder, check_scenarios=True)
        self.assertTrue(all(r["ok"] for r in got["results"]), got["results"])
        for client in ("era", "forever"):
            counts = got["measuredCalls"][client]["UnitHasPowerType"]
            self.assertEqual((counts["exact"], counts["nearest"]), (2, 2))
            self.assertEqual(counts["current"] + counts["stale"], 4)

        code, text, err = self.run_test(folder, "--confidence")
        self.assertEqual(code, 0, err)
        self.assertIn("UnitHasPowerType", text)
        self.assertIn("nearest=2", text)
        code, out, err = self.run_test(folder, "--format", "json", "--require-current-measurements")
        self.assertEqual(code, 1, err)
        report = json.loads(out)
        self.assertEqual(report["format"], 11)
        self.assertEqual(report["measuredCalls"], got["measuredCalls"])
        self.assertEqual(report["failed"], 0)
        self.assertEqual(len(report["gateFailures"]), 2)
        for failure in report["gateFailures"]:
            self.assertIn("UnitHasPowerType", failure)
            self.assertIn("nearest", failure)
            self.assertNotIn("party3", failure)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_mock_is_not_credited_as_measured(self):
        folder = self.folder({
            "Core.lua": 'local _, ns = ...; ns.value = UnitHasPowerType("party3", 1)',
            "tests/test_mock.lua": """
local ct = ...
ct.test("mock", {mocks={UnitHasPowerType={returns={true}}}}, function(ctx)
    ctx.eq(ctx.ns.value, true)
end)
"""}, bare=True)
        code, out, err = self.run_test(folder, "--format", "json", "--require-current-measurements")
        self.assertEqual(code, 0, err)
        report = json.loads(out)
        for client in ct.CLIENT_ALIAS:
            self.assertEqual(report["measuredCalls"][client], {})
            self.assertEqual(report["confidence"][client]["mockAnswers"]["UnitHasPowerType"]["matched"], 1)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_measurement_gate_rejects_current_redacted_answer(self):
        folder = self.folder({
            "Core.lua": 'local name = GetBindingName("player")',
            "tests/test_m.lua": 'local ct = ...; ct.test("load", function() end)',
        }, bare=True)
        for fmt in ("json", "junit"):
            code, out, err = self.run_test(folder, "--client", "era", "--format", fmt, "--require-current-measurements")
            self.assertEqual(code, 1, err + out)
            if fmt == "json":
                report = json.loads(out)
                self.assertEqual(report["failed"], 0)
                self.assertEqual(report["measuredCalls"]["era"]["GetBindingName"], dict(current=1, exact=1, redacted=1))
            else:
                self.assertIn('name="measuredCalls.era.GetBindingName.redacted" value="1"', out)

    def test_measurement_gate_allows_current_and_unused_but_rejects_mixed_origins(self):
        got = dict(clients=["era", "forever"], results=[dict(client="era", name="read", file="test.lua", ok=True)],
                   leftOut=0, outputs={}, skipped=[], emptyCalls={}, nilReads={}, warnings={}, builds={},
                   measuredCalls={"era": {}, "forever": {}})
        with unittest.mock.patch.object(ct, "addon_tests", return_value=got):
            for counts, status in (({}, 0), ({"current": 3, "exact": 2, "derived": 1}, 0),
                                   ({"current": 1, "stale": 1, "exact": 2}, 1), ({"unknown": 1, "exact": 1}, 1),
                                   ({"current": 1, "derived": 2}, 1)):
                got["measuredCalls"]["era"] = {"Read": counts} if counts else {}
                with self.subTest(counts=counts):
                    code, out, err = self.run_test("Example", "--format", "json", "--require-current-measurements")
                    self.assertEqual(code, status, err)
                    self.assertEqual(json.loads(out)["ok"], not status)
                    self.assertNotIn("forever measurement", out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_fresh_saved_reads_are_raw_but_do_not_lower_confidence(self):
        code, out, err = self.run_test(os.path.join(ROOT, "examples", "HelloCT"), "--strict", "--confidence-min", "HIGH", "--format", "json")
        self.assertEqual(code, 0, out + err)
        for client in ("era", "forever"):
            report = json.loads(out)["confidence"][client]
            self.assertEqual(report["nilReads"], ["HelloCTDB"])
            self.assertEqual(report["freshSavedReads"], ["HelloCTDB"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_saved_read_exceptions_are_narrow_and_unexplained_reads_win(self):
        folder = self.folder({
            "TestedAddon_Vanilla.toc": "## Interface: 11509\n## Dependencies: Helper\n## SavedVariables: DB, Twice, Empty, Early, Seeded, Later, Mixed, Reloaded\n## SavedVariablesPerCharacter: CharDB\nCore.lua\n",
            "../Helper/Helper.toc": "## Interface: 11509\n## SavedVariables: HelperDB\nHelper.lua\n",
            "../Helper/Helper.lua": "local name = ...",
            "Core.lua": """
local name, ns = ...
local early = Early
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, who)
    if who ~= name then return end
    DB = DB or {}
    CharDB = CharDB or false
    local twice = Twice
    Twice = Twice or {}
    local empty = Empty
    Early = {}
    Seeded = nil
    Seeded = Seeded or {}
    Later = Later or {}
    Mixed = Mixed or {}
    if DB.loaded then Reloaded = nil end
    Reloaded = Reloaded or {}
    DB.loaded = true
    HelperDB = HelperDB or {}
    Typoo = Typoo or {}
end)
function ns.clearLater() Later = nil; Later = Later or {} end
function ns.clearMixed() Mixed = nil; Mixed = Mixed or {} end
""",
            "tests/test_a.lua": """local ct = ...
ct.test("initial", { savedVariables = { Seeded = false } }, function(ctx) ctx.ns.clearLater(); ctx.reload() end)
ct.test("fresh", function() end)
""",
            "tests/test_b.lua": 'local ct = ...; ct.test("mixed", function(ctx) ctx.ns.clearMixed() end)',
        }, bare=True)
        got = ct.addon_tests(folder, client="era")
        report = ct.confidence_report(got)["era"]
        self.assertEqual(report["passed"], 3, got["results"])
        self.assertEqual(report["level"], "PARTIAL")
        self.assertEqual(report["nilReads"], sorted("DB CharDB Twice Empty Early Seeded Later Mixed Reloaded HelperDB Typoo".split()))
        self.assertEqual(report["freshSavedReads"], ["CharDB", "DB"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_scenarios_name_only_the_required_assertion_that_failed(self):
        failures = {
            "equal": 'ctx.eq(1, 2, "expected")',
            "nested": 'ctx.same({a=1}, {a=2}, "expected")',
            "truth": 'ctx.ok(false, "expected")',
            "returned": 'ctx.raises(function() end, "specific expected error", "expected")',
            "wrong": 'ctx.raises(function() error("other") end, "specific expected error", "expected")',
            "private": 'ctx.ok(false, "private")',
            "caught": 'pcall(function() ctx.ok(false, "expected") end) error("elsewhere")',
        }
        cases = {name: ["expected", "later"] for name in failures}
        tests = ["local ct = ..."] + [
            f'ct.test("{name}", {{scenario="{name}"}}, function(ctx) {body} end)'
            for name, body in failures.items()]
        folder = self.folder({"tests/test_bad.lua": "\n".join(tests),
                              "checks.json": json.dumps(dict(era=cases, forever=cases))}, bare=True)
        code, out, err = self.run_test(folder, "--require-scenarios", os.path.join(folder, "checks.json"),
                                       "--format", "json")
        self.assertEqual(code, 1, err)
        report = json.loads(out)
        self.assertEqual(report["format"], 11)
        self.assertEqual(len(report["scenarios"]), 2 * len(cases))
        for row in report["scenarios"]:
            self.assertEqual(row["status"], "failed", row)
            if row["scenario"] in ("private", "caught"):
                self.assertNotIn("failedCheck", row)
            else:
                self.assertEqual(row.get("failedCheck"), "expected", row)
        self.assertIn("failed check: expected", out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_required_error_text_cannot_match_only_a_source_location(self):
        cases = {"errors": ["filename", "windows", "nested", "line", "chunk", "trace", "actual", "message", "any", "plain"]}
        folder = self.folder({"tests/test_marker.lua": r"""
local ct = ...
ct.test("throws", {scenario = "errors"}, function(ctx)
    local err = ctx.raises(function() error("unrelated") end, "marker", "filename")
    assert(err:find("marker", 1, true))
    ctx.raises(function() error([[C:\Program Files\Addon\marker.lua:51: unrelated]], 0) end, "marker", "windows")
    ctx.raises(function() ctx.entry("fail") end, "Core.lua", "nested")
    ctx.raises(function() ctx.entry("fail") end, "entry broke", "actual")
    ctx.raises(function() error("Addon/main.lua:123: unrelated", 0) end, "123", "line")
    ctx.raises(function() error('[string "marker"]:55: unrelated', 0) end, "marker", "chunk")
    ctx.raises(function() error("unrelated\nstack traceback:\n marker.lua:55: in function", 0) end, "marker", "trace")
    ctx.raises(function() error("marker found") end, "marker", "message")
    ctx.raises(function() error("anything") end, nil, "any")
    ctx.raises(function() error("invalid: marker", 0) end, "marker", "plain")
end)
""", "checks.json": json.dumps(dict(era=cases, forever=cases))}, bare=True)
        code, out, err = self.run_test(folder)
        self.assertEqual(code, 0, err + out)
        code, out, err = self.run_test(folder, "--require-scenarios", os.path.join(folder, "checks.json"),
                                       "--format", "json")
        self.assertEqual(code, 1, err)
        report = json.loads(out)
        self.assertEqual(report["passed"], 2)
        self.assertEqual([r["missingChecks"] for r in report["scenarios"]],
                         [["filename", "windows", "nested", "line", "chunk", "trace"]] * 2)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_required_checks_need_a_callable_and_stored_table_fields(self):
        labels = ["absent", "wrongType", "masked", "missingField", "extraField", "lazy", "reused",
                  "callable", "ordinary", "present", "explicit"]
        folder = self.folder({
            "checks.json": json.dumps({cl: {"proof": labels} for cl in ct.CLIENT_ALIAS}),
            "tests/test_proof.lua": """
local ct = ...
ct.test("proof", {scenario = "proof"}, function(ctx)
    ctx.raises(nil, nil, "absent")
    ctx.raises(function() error("real") end, nil, "absent")
    ctx.raises(function() error("real") end, "real", "reused")
    ctx.raises(function() error("other") end, "test_proof.lua", "reused")
    ctx.raises(false, "boolean", "wrongType")
    ctx.raises(setmetatable({}, { __metatable = { __call = function() end } }), nil, "masked")
    local defaults = { __index = {enabled = false} }
    ctx.same({ settings = setmetatable({}, defaults) }, { settings = {enabled = false} }, "missingField")
    ctx.same({enabled = true}, setmetatable({}, defaults), "extraField")
    local lazy = setmetatable({}, { __index = function(t, k) t[k] = 3; return 3 end })
    ctx.same(lazy, {limit = 3}, "lazy")
    ctx.same(lazy, {limit = 3}, "lazy")
    local callable = setmetatable({}, { __metatable = false, __call = function() error("invalid") end })
    ctx.raises(callable, "invalid", "callable")
    ctx.raises(function() error("invalid") end, nil, "ordinary")
    ctx.same(setmetatable({enabled = false}, defaults), {enabled = false}, "present")
    ctx.eq(setmetatable({}, defaults).enabled, false, "explicit")
end)
"""}, bare=True)
        code, out, err = self.run_test(folder)
        self.assertEqual(code, 0, err + out)
        code, out, err = self.run_test(folder, "--require-scenarios", os.path.join(folder, "checks.json"),
                                       "--format", "json")
        self.assertEqual(code, 1, err + out)
        report = json.loads(out)
        self.assertEqual(report["passed"], 2)
        self.assertEqual([(r["status"], r["missingChecks"]) for r in report["scenarios"]],
                         [("unverified", labels[:7])] * 2)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_scenario_rejects_conflicting_checks_even_when_the_error_is_caught(self):
        labels = ["early", "late", "nested", "repeat", "valid"]
        folder = self.folder({
            "checks.json": json.dumps({c: {"update": labels} for c in ct.CLIENT_ALIAS}),
            "tests/test_update.lua": """
local ct = ...
ct.test("update", {scenario="update"}, function(ctx)
    pcall(ctx.eq, 1, 2, "early")
    ctx.eq(2, 2, "early")
    ctx.same({1}, {1}, "late")
    pcall(ctx.same, {1}, {2}, "late")
    ctx.ok(true, "nested")
    ctx.raises(function() ctx.ok(false, "nested") end, "expected a true value", "valid")
    ctx.ok(true, "repeat")
    ctx.ok(true, "repeat")
    pcall(ctx.raises, function() end, "missing", "repeat")
    pcall(ctx.ok, false, "unrelated")
    ctx.ok(true, "valid")
end)
"""}, bare=True)
        args = (folder, "--format", "json")
        self.assertEqual(self.run_test(*args)[0], 0)
        code, out, err = self.run_test(*args, "--require-scenarios", os.path.join(folder, "checks.json"))
        self.assertEqual(code, 1, err + out)
        report = json.loads(out)
        self.assertEqual(report["failed"], 0)
        self.assertEqual(len(report["scenarios"]), 2)
        for row in report["scenarios"]:
            self.assertEqual(row["status"], "unverified")
            self.assertEqual(row["missingChecks"], labels[:-1])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_required_checks_reject_interrupted_comparisons(self):
        labels = ["compare", "diagnostic", "field", "errorText", "nested", "valid"]
        folder = self.folder({
            "checks.json": json.dumps({cl: {"proof": labels} for cl in ct.CLIENT_ALIAS}),
            "tests/test_interrupt.lua": """
local ct = ...
ct.test("proof", { scenario = "proof" }, function(ctx)
    local function interrupt() error("interrupted") end
    local mt = { __eq = interrupt, __tostring = interrupt }
    local a, b = setmetatable({}, mt), setmetatable({}, mt)
    ctx.ok(true, "compare")
    ctx.ok(true, "field")
    assert(not pcall(ctx.eq, a, b, "compare"))
    assert(not pcall(ctx.eq, a, false, "diagnostic"))
    assert(not pcall(ctx.same, {a}, {false}, "field"))
    assert(not pcall(ctx.raises, function() error(a) end, "expected", "errorText"))
    local nested = setmetatable({}, { __tostring = function()
        ctx.ok(true, "nested")
        interrupt()
    end })
    assert(not pcall(ctx.eq, nested, false, "nested"))
    ctx.reload()
    ctx.ok(true, "diagnostic")
    ctx.ok(true, "errorText")
    ctx.raises(function()
        ctx.eq(3, 3, "valid")
        error("expected")
    end, "expected", "valid")
end)
"""}, bare=True)
        args = (folder, "--format", "json")
        self.assertEqual(self.run_test(*args)[0], 0)
        code, out, err = self.run_test(*args, "--require-scenarios", os.path.join(folder, "checks.json"))
        report = json.loads(out)
        self.assertEqual(report["failed"], 0, err + out)
        self.assertEqual([(r["status"], r["missingChecks"]) for r in report["scenarios"]],
                         [("unverified", labels[:-1])] * 2)
        self.assertEqual(code, 1)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_required_scenarios_attribute_calls_to_the_right_test(self):
        cases = {key: ["result"] for key in ("assumed", "mocked", "clean")}
        folder = self.folder({
            "checks.json": json.dumps({cl: cases for cl in ct.CLIENT_ALIAS}),
            "Core.lua": """
local _, ns = ...
function ns.count()
    CreateFrame("PlayerModel"):RefreshCamera()
    return GetNumDisplayChannels()
end
function ns.reset() return C_DateAndTime.GetSecondsUntilWeeklyReset() end
""", "tests/test_calls.lua": """
local ct = ...
ct.test("first", {scenario="assumed"}, function(ctx)
    ctx.eq(ctx.ns.count(), 0, "result")
    ctx.ns.reset()
    ctx.reload()
    ctx.ns.reset()
end)
ct.test("second", {scenario="mocked", mocks={GetNumDisplayChannels={returns={7}}}}, function(ctx)
    ctx.eq(ctx.ns.count(), 7, "result")
    ctx.ns.reset()
end)
ct.test("third", {scenario="clean"}, function(ctx)
    GetNumDisplayChannels()
    ctx.eq(1, 1, "result")
end)
"""}, bare=True)
        args = [folder, "--require-scenarios", os.path.join(folder, "checks.json"), "--format"]
        code, out, err = self.run_test(*args, "json")
        self.assertEqual(code, 0, err + out)
        report = json.loads(out)
        self.assertEqual(report["format"], 11)
        for cl in ct.CLIENT_ALIAS:
            rows = {r["scenario"]: r for r in report["scenarios"] if r["client"] == cl}
            self.assertTrue(all(r["status"] == "verified" for r in rows.values()))
            self.assertNotIn("fidelity", rows["clean"])
            first, second = (rows[s]["fidelity"] for s in ("assumed", "mocked"))
            self.assertEqual(first["chosenDefaults"], ["GetNumDisplayChannels"])
            for trace in (first, second):
                self.assertEqual(trace["typedDefaults"], ["widgetMethods.RefreshCamera"])
            self.assertNotIn("mockAnswers", first)
            self.assertNotIn("chosenDefaults", second)
            self.assertEqual(second["mockAnswers"], {"GetNumDisplayChannels": {"matched": 1}})
            self.assertEqual(second["mockAnswers"], report["confidence"][cl]["mockAnswers"])
            api = "C_DateAndTime.GetSecondsUntilDailyReset"
            one = second["measuredCalls"][api]
            self.assertTrue(one)
            self.assertEqual(first["measuredCalls"][api], {k: 2*v for k, v in one.items()})
            self.assertEqual(report["measuredCalls"][cl][api], {k: 3*v for k, v in one.items()})
        for fmt in ("text", "junit"):
            code, out, err = self.run_test(*args, fmt)
            self.assertEqual(code, 0, err + out)
            self.assertIn("assumed chosenDefaults GetNumDisplayChannels", out)
            self.assertIn("mocked mockAnswers GetNumDisplayChannels", out)
            self.assertNotIn("clean chosenDefaults", out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_required_scenarios(self):
        required = {client: {"sum": ["value", "shape", "valid", "reject"]} for client in ("era", "forever")}
        folder = self.folder({"checks.json": json.dumps(required), "tests/test_cases.lua": """
local ct = ...
ct.test("math", { scenario = "sum" }, function(ctx)
    ctx.eq(1 + 1, 2, "value")
    ctx.same({2}, {2}, "shape")
    ctx.ok(true, "valid")
    ctx.raises(function() error("bad") end, "bad", "reject")
end)
ct.test("empty", { scenario = "empty" }, function() end)
ct.test("caught", { scenario = "caught" }, function(ctx) pcall(ctx.eq, 1, 2, "value") end)
ct.test("one", { scenario = "dup" }, function(ctx) ctx.ok(true, "value") end)
ct.test("two", { scenario = "dup" }, function(ctx) ctx.ok(true, "value") end)
ct.test("only", { scenario = "solo", clients = {"era"} }, function() end)
"""}, bare=True)
        path = os.path.join(folder, "checks.json")
        args = [folder, "--require-scenarios", path]
        code, out, err = self.run_test(*args, "--format", "json")
        self.assertEqual(code, 0, err + out)
        self.assertEqual([r["status"] for r in json.loads(out)["scenarios"]], ["verified", "verified"])
        for extra in (("--client", "era"), ("--name", "empty")):
            code, out, err = self.run_test(*args, *extra)
            self.assertEqual(code, 1, err + out)
            self.assertIn("missing", out)
        with open(path, "w") as f:
            json.dump({"forever": {s: ["value"] for s in ("empty", "caught", "dup", "solo")}}, f)
        code, out, err = self.run_test(*args, "--format", "json")
        self.assertEqual(code, 1, err + out)
        report = json.loads(out)
        self.assertFalse(report["ok"])
        self.assertEqual([r["status"] for r in report["scenarios"]], ["unverified", "unverified", "duplicate", "skipped"])
        from xml.etree import ElementTree as ET
        with open(path) as f:
            cases = json.load(f)
        cases["era"] = required["era"]
        with open(path, "w") as f:
            json.dump(cases, f)
        code, out, err = self.run_test(*args, "--format", "junit")
        self.assertEqual(code, 1, err + out)
        self.assertIn('failures="4"', out)
        suite = ET.fromstring(out)
        props = {row.get("name"): row.get("value") for row in suite.findall("properties/property")}
        self.assertEqual(props["scenario.era.sum"], "verified")
        for row in report["scenarios"]:
            self.assertEqual(props["scenario.forever." + row["scenario"]], row["status"])
        for client in ("era", "forever"):
            self.assertEqual(props["confidence." + client], report["confidence"][client]["level"])
        self.assertEqual(int(suite.get("tests")), len(suite.findall("testcase")))
        for bad in ('{}', '{"era":{"a":[]}}', '{"era":{"a":["x"],"a":["y"]}}', '{"era":{"a":["x","x"]}}', '{"bad":{"a":["ok"]}}'):
            with open(path, "w") as f:
                f.write(bad)
            self.assertEqual(self.run_test(*args)[0], 2)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_name_filter_cannot_hide_a_duplicate_required_scenario(self):
        required = {client: {"update": ["ready"]} for client in ("era", "forever")}
        folder = self.folder({"checks.json": json.dumps(required), "tests/test_selected.lua": """
local ct = ...
ct.test("primary", {scenario="update", clients={"era"}}, function(ctx) ctx.ok(true, "ready") end)
ct.test("primary", {scenario="update", clients={"forever"}}, function(ctx) ctx.ok(true, "ready") end)
""", "tests/test_other.lua": """
local ct = ...
ct.test("secondary", {scenario="update", clients={"forever"}}, function() error("filtered body ran") end)
"""}, bare=True)
        args = [folder, "--require-scenarios", os.path.join(folder, "checks.json"), "--name", "primary"]
        for fmt in ("json", "text", "junit"):
            with self.subTest(fmt=fmt):
                code, out, err = self.run_test(*args, "--format", fmt)
                self.assertEqual(code, 1, err + out)
                self.assertIn("duplicate", out)
                self.assertNotIn("filtered body ran", out)
                if fmt == "json":
                    report = json.loads(out)
                    self.assertEqual(report["passed"], 2)
                    self.assertEqual({r["client"]: r["status"] for r in report["scenarios"]},
                                     {"era": "verified", "forever": "duplicate"})

    def test_scenario_report_accepts_legacy_results_without_filtered_registrations(self):
        got = {"results": [dict(client="era", scenario="update", ok=True, checks=["ready"])],
               "skippedScenarios": {("era", "update")}}
        # Older results also recorded tests intended only for the other client as skipped.
        self.assertEqual(ct.scenario_report(got, {"era": {"update": ["ready"]}})[0]["status"], "verified")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_scenario_event_origin_separates_injection_from_combat_and_reload(self):
        folder = self.folder({"Core.lua": """
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
f:SetScript("OnEvent", function() end)
""", "tests/test_events.lua": """
local ct = ...
ct.test("combat", {scenario="recover"}, function(ctx)
    ctx.fire("PLAYER_REGEN_ENABLED")
    ctx.fire("COMBAT_LOG_EVENT_UNFILTERED")
    ctx.combat(true)
    ctx.combat(false)
    ctx.fire("PLAYER_LOGIN")
    ctx.reload()
    ctx.ok(true, "ready")
end)
"""}, bare=True)
        path = Path(folder) / "events.json"
        regen = "PLAYER_REGEN_ENABLED"
        def event(name, source="simulator"):
            return {"event": name, "source": source}
        def run(order, fmt="json"):
            case = {"checks": ["ready"], "eventSequence": order}
            path.write_text(json.dumps({"era": {"recover": case}, "forever": {"recover": ["ready"]}}))
            return self.run_test(folder, "--require-scenarios", str(path), "--format", fmt)
        order = [event("PLAYER_LOGIN"), event(regen, "injected"), event("COMBAT_LOG_EVENT_UNFILTERED", "injected"),
                 event(regen), "PLAYER_LOGIN", event("PLAYER_LOGIN")]
        code, out, err = run(order)
        self.assertEqual(code, 0, err + out)
        report = json.loads(out)
        self.assertEqual(report["format"], 11)
        self.assertEqual(report["scenarios"][0]["matchedEvents"], order)
        self.assertNotIn("matchedEvents", report["scenarios"][1])
        code, out, err = run([event(regen)] * 2)
        self.assertEqual(code, 1, err + out)
        row = json.loads(out)["scenarios"][0]
        self.assertEqual(row["matchedEvents"], [event(regen)])
        self.assertEqual(row["missingEvents"], [event(regen)])
        code, out, err = run([event("PLAYER_LOGIN", "injected")] * 2, "junit")
        self.assertEqual(code, 1, err + out)
        self.assertIn("PLAYER_LOGIN (injected)", out)
        for bad in (event(regen, "unknown"), event("NO_SUCH_EVENT"), {"event": regen}, dict(event(regen), extra=True)):
            self.assertEqual(run([bad])[0], 2)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_scenario_event_callback_delivery(self):
        folder = self.folder({"Core.lua": """
local f = CreateFrame("Frame")
f:RegisterUnitEventCallback("UNIT_HEALTH", function() end, "player")
RegisterEventCallback("PLAYER_MONEY", function() error("rejected") end)
RegisterEventCallback("BAG_UPDATE", function() end)
""", "tests/test_events.lua": """
local ct = ...
ct.test("callbacks", {scenario="callbacks"}, function(ctx)
    RegisterEventCallback("PLAYER_TARGET_CHANGED", function() end)
    ctx.fire("PLAYER_TARGET_CHANGED")
    ctx.fire("UNIT_HEALTH", "target")
    local ok, err = pcall(ctx.fire, "PLAYER_MONEY")
    ctx.ok(not ok and tostring(err):find("rejected"), "rejected")
    ctx.fire("BAG_UPDATE", 2)
    ctx.fire("UNIT_HEALTH", "player")
end)
"""}, bare=True)
        path = Path(folder) / "events.json"
        success = ["BAG_UPDATE", "UNIT_HEALTH"]
        for order, matched in [(success, success), (["UNIT_HEALTH", "BAG_UPDATE"], ["UNIT_HEALTH"]),
                               (["PLAYER_TARGET_CHANGED"], []), (["PLAYER_MONEY"], [])]:
            case = {"checks": ["rejected"], "eventSequence": order}
            path.write_text(json.dumps({client: {"callbacks": case} for client in ("era", "forever")}))
            code, out, err = self.run_test(folder, "--require-scenarios", str(path), "--format", "json")
            self.assertEqual(code, 0 if matched == order else 1, err + out)
            self.assertEqual([row["matchedEvents"] for row in json.loads(out)["scenarios"]], [matched, matched])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_scenario_counts_only_delivered_addon_map_provider_events(self):
        folder = self.folder({"Map.xml": '<Ui><Frame name="ExamplePin" virtual="true" mixin="MapCanvasPinMixin"/></Ui>',
                              "Core.lua": """
local p = CreateFromMixins(MapCanvasDataProviderMixin)
WorldMapFrame:AddDataProvider(p)
local category = Settings.RegisterVerticalLayoutCategory("Map")
Settings.RegisterAddOnSetting(category, "ShowPin", "enabled", {enabled=false}, "boolean", "Show pin", true)
Settings.SetOnValueChangedCallback("ShowPin", function(_, setting, value)
    if value then p:RegisterEvent("BAG_UPDATE") else p:UnregisterEvent("BAG_UPDATE") end
end, p)
p:RegisterEvent("PLAYER_MONEY")
function p:OnEvent(name, bag)
    if name == "PLAYER_MONEY" then error("rejected") end
    self.bag = bag
    self.pin = WorldMapFrame:AcquirePin("ExamplePin")
    self.pin:SetPosition(0.25, 0.75)
end
local _, ns = ...
ns.provider = p
""", "tests/test_events.lua": """
local ct = ...
ct.test("provider", {scenario="map"}, function(ctx)
    local other = CreateFromMixins(MapCanvasDataProviderMixin)
    WorldMapFrame:AddDataProvider(other)
    function other:OnEvent() end
    other:RegisterEvent("PLAYER_TARGET_CHANGED")
    ctx.fire("PLAYER_TARGET_CHANGED")
    pcall(ctx.fire, "PLAYER_MONEY")
    WorldMapFrame:GetCanvas():SetSize(400,200)
    ctx.eq(Settings.GetValue("ShowPin"), false, "stored value")
    Settings.SetValue("ShowPin", true)
    ctx.fire("BAG_UPDATE", 3)
    Settings.SetValue("ShowPin", false)
    ctx.fire("BAG_UPDATE", 4)
    ctx.eq(ctx.ns.provider.bag, 3, "delivered")
    local _, _, _, x, y = ctx.ns.provider.pin:GetPoint()
    ctx.eq(x, 100, "x")
    ctx.eq(y, -150, "y")
end)
"""}, bare=True)
        for toc in Path(folder).glob("TestedAddon_*.toc"):
            toc.write_text(toc.read_text().replace("Core.lua", "Map.xml\nCore.lua"))
        path = Path(folder) / "events.json"
        for name, expected in [("BAG_UPDATE", 0), ("PLAYER_MONEY", 1), ("PLAYER_TARGET_CHANGED", 1)]:
            case = {"checks": ["delivered"], "eventSequence": [name]}
            path.write_text(json.dumps({client: {"map": case} for client in ("era", "forever")}))
            code, out, err = self.run_test(folder, "--require-scenarios", str(path), "--format", "json")
            self.assertEqual(code, expected, err + out)
            self.assertEqual([r["matchedEvents"] for r in json.loads(out)["scenarios"]],
                             [[name], [name]] if not expected else [[], []])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_scenario_event_sequence_counts_successful_addon_dispatches_only(self):
        folder = self.folder({"Core.lua": """
local _, ns = ...
local function watch()
    local f = CreateFrame("Frame")
    f:RegisterEvent("ADDON_LOADED")
    f:RegisterEvent("PLAYER_LOGIN")
    f:RegisterEvent("BAG_UPDATE")
    f:RegisterUnitEvent("UNIT_HEALTH", "player")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("PLAYER_MONEY")
    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_MONEY" then error("rejected") end
    end)
end
watch(); watch()
""", "tests/test_events.lua": """
local ct = ...
ct.test("events", {scenario="events", checkThat="late"}, function(ctx)
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    f:SetScript("OnEvent", function() end)
    ctx.fire("PLAYER_TARGET_CHANGED")
    ctx.fire("UNIT_HEALTH", "target")
    pcall(ctx.fire, "PLAYER_MONEY")
    ctx.fire("BAG_UPDATE", 99)
    ctx.combat(true)
    ctx.combat(false)
    ctx.reload()
    ctx.ok(true, "done")
end)
"""}, bare=True)
        path = Path(folder) / "events.json"
        args = [folder, "--require-scenarios", str(path)]
        order = ["PLAYER_LOGIN", "BAG_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_LOGIN"]
        def run(events, fmt="json"):
            case = {"checks": ["done"], "eventSequence": events}
            path.write_text(json.dumps({"era": {"events": case}, "forever": {"events": ["done"]}}))
            return self.run_test(*args, "--format", fmt)
        code, out, err = run(order)
        self.assertEqual(code, 0, err + out)
        rows = json.loads(out)["scenarios"]
        self.assertEqual(rows[0]["matchedEvents"], order)
        self.assertNotIn("matchedEvents", rows[1])
        for seq in (["BAG_UPDATE", "BAG_UPDATE"], ["PLAYER_REGEN_ENABLED", "BAG_UPDATE"],
                    ["PLAYER_TARGET_CHANGED"], ["UNIT_HEALTH"], ["PLAYER_MONEY"], ["ADDON_LOADED"] * 3):
            with self.subTest(seq=seq):
                code, out, err = run(seq)
                self.assertEqual(code, 1, err + out)
                row = json.loads(out)["scenarios"][0]
                self.assertEqual(row["status"], "unverified")
                self.assertEqual(row["missingEvents"], seq[-1:])
        for fmt in ("text", "junit"):
            code, out, err = run(["UNIT_HEALTH"], fmt)
            self.assertEqual(code, 1, err + out)
            self.assertIn("UNIT_HEALTH", out)
        for bad in ([], "PLAYER_LOGIN", [None], ["NO_SUCH_EVENT"]):
            self.assertEqual(run(bad)[0], 2)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_confidence_gate_in_all_formats(self):
        folder = self.folder({"tests/test_error.lua": 'local ct = ...; ct.test("error", function() pcall(geterrorhandler(), "oops") end)'}, bare=True)
        for fmt in ("junit", "json", "text"):
            code, out, err = self.run_test(folder, "--client", "era", "--confidence-min", "HIGH", "--format", fmt)
            self.assertEqual(code, 1, err + out)
            if fmt == "json":
                self.assertFalse(json.loads(out)["ok"])
            if fmt == "junit":
                self.assertIn('failures="1"', out)
                self.assertIn('name="confidence.era" value="LOW"', out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_example_scenarios_detect_a_broken_counter(self):
        with tempfile.TemporaryDirectory() as d:
            folder = shutil.copytree(os.path.join(ROOT, "examples", "HelloCT"), os.path.join(d, "HelloCT"))
            args = [folder, "--require-scenarios", os.path.join(folder, "tests", "scenarios.json"), "--format", "json"]
            code, out, err = self.run_test(*args)
            self.assertEqual(code, 0, err + out)
            self.assertEqual([r["status"] for r in json.loads(out)["scenarios"]], ["verified"] * 4)
            core = os.path.join(folder, "Core.lua")
            with open(core) as f:
                broken = f.read().replace("HelloCTDB.bags + 1", "HelloCTDB.bags + 2")
            with open(core, "w") as f:
                f.write(broken)
            code, out, err = self.run_test(*args)
            self.assertEqual(code, 1, err + out)
            report = json.loads(out)
            self.assertEqual([r["status"] for r in report["scenarios"]], ["failed"] * 4)
            self.assertIn("bag updates: expected 1, got 2", out)

    def tocs(self, files, folder="MyAddon"):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        a = os.path.join(d, folder); os.makedirs(a)
        for name, line in files.items():
            with open(os.path.join(a, name), "w") as f: f.write(line + "\n")
        return {k: (os.path.basename(v["toc"]), v["interface"], v["addon"]) for k, v in ct.addon_tocs(a).items()}

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_ct_test_prints_escape_warnings_and_what_answered_nothing(self):
        d = self.folder({"Extra.lua": 'local _, ns = ...\nns.p = "a\\Mb"\nns.z = C_Item.GetItemNameByID(6948)\n',
                         # Level 8: GetItemNameByID answers nothing there; level 9 models it (#407).
                         "tests/test_extra.lua": 'local ct = ...\nct.test("p", { level = 8 }, function(ctx) ctx.eq(ctx.ns.p, "aMb", "p") end)\n'}, bare=True)
        for toc in glob.glob(os.path.join(d, "*.toc")):
            with open(toc, "a") as f: f.write("Extra.lua\n")
        code, out, _ = self.run_test(d, "--client", "era", "--name", "p")
        self.assertEqual(code, 0, out)
        self.assertIn("warning: ", out)
        self.assertIn("Lua 5.1 reads \\M", out)
        self.assertIn('first: C_Item.GetItemNameByID(6948)', out)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(ct.main(["recordings", "--suggest", d, "--client", "forever"]), 0)
        self.assertIn('/ctp record C_Item.GetItemNameByID(6948)', buf.getvalue())

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_test_can_keep_level_7(self):
        d = self.folder({"tests/test_level.lua": 'local ct = ...\n'
                         'ct.test("seven", { level = 7 }, function(ctx) ctx.eq(ctx.level, 7, "level"); ctx.eq(type(getmetatable(CreateFrame("Frame")).__index), "function", "level 7 frames") end)\n'
                         'ct.test("nine", { level = 9 }, function(ctx) ctx.eq(ctx.level, 9, "level") end)\n',
                         "tests/test_level_bad.lua": 'local ct = ...\nct.test("bad", { level = %d }, function() end)\n' % (self.newest() + 1)}, bare=True)
        with unittest.mock.patch.dict(os.environ, CT_TEST_LEVEL=""):
            code, out, _ = self.run_test(d, "--client", "era")
        self.assertIn("ok    era      tests/test_level.lua  seven", out)
        self.assertIn("ok    era      tests/test_level.lua  nine", out)
        self.assertIn("level is a whole number from 7 to %d" % self.newest(), out)

    @contextlib.contextmanager
    def blizzard_code(self, lua='function Accumulate() return "from the pinned code" end\n', client="era"):
        """A small stand-in for the pinned code of one client (Era), so level 10 is tested without Blizzard's. Yields its folder."""
        import ui_source
        with tempfile.TemporaryDirectory() as d:
            shared = os.path.join(d, "code", "Interface", "AddOns", "Blizzard_SharedXMLBase")
            os.makedirs(shared)
            with open(os.path.join(ROOT, "tools", "clients", client + ".json"), encoding="utf-8") as f:
                build = json.load(f)["build"]
            for path, text in ((os.path.join(shared, "Blizzard_SharedXMLBase.toc"), "## Title: Shared\nHelpers.lua\n"),
                               (os.path.join(shared, "Helpers.lua"), lua), (os.path.join(d, "code", "version.txt"), build)):
                with open(path, "w", encoding="utf-8", newline="\n") as f:
                    f.write(text)
            code = Path(d, "code")
            ui_source.git(code, "init", "-q")
            ui_source.git(code, "config", "core.autocrlf", "false")
            ui_source.git(code, "add", ".")
            ui_source.git(code, "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "commit", "-qm", "pinned code")
            pins = {c: ("absent", ui_source.git(code, "rev-parse", "HEAD") if c == client else "0" * 40) for c in ("era", "forever")}
            with unittest.mock.patch.object(ui_source, "PINS", pins), \
                    unittest.mock.patch.dict(os.environ, CT_UI_CACHE=os.path.join(d, "none"), CT_TEST_LEVEL="",
                                             **{"CT_UI_SOURCE_" + c.upper(): str(code) if c == client else "" for c in ("era", "forever")}):
                yield str(code)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_blizzard_s_own_code_may_change_protected_frames_in_combat(self):
        lua = """
function Accumulate() return "from the pinned code" end
local bar = CreateFrame("Button", "StandInBar", UIParent, "SecureActionButtonTemplate")
bar.HideBase = bar.Hide
function bar.stockHide() bar:Hide() end
function bar.stockAlias() bar:HideBase() end
function bar.stockLevel() if UnitLevel("player") then bar:SetScale(1) end end
function bar.stockCall(fn) fn() end
function bar.stockRegister(fn) bar.callbacks = { fn } end
function bar.stockLater() C_Timer.After(1, bar.stockAlias) end
local events = CreateFrame("Frame")
events:RegisterEvent("BAG_UPDATE")
events:RegisterEvent("PLAYER_MONEY")
events:RegisterEvent("PLAYER_XP_UPDATE")
events:RegisterEvent("PLAYER_ALIVE")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_XP_UPDATE" then for _, callback in ipairs(bar.callbacks) do callback() end return end
    if event == "PLAYER_ALIVE" then return bar.stockLater() end
    if event == "BAG_UPDATE" then bar.stockHide() else bar.stockLevel() end end)
"""
        d = self.folder({"Core.lua": """
local _, ns = ...
function ns.direct() StandInBar:Hide() end
function ns.through() StandInBar.stockHide() end
function ns.tail() return StandInBar.stockHide() end
function ns.tailMethod() return StandInBar:Hide() end
function ns.timer() C_Timer.After(1, StandInBar.stockHide) end
function ns.script() local f = CreateFrame("Frame"); f:SetScript("OnUpdate", StandInBar.stockHide) end
function ns.hook() hooksecurefunc(StandInBar, "HideBase", function() end) end
function ns.replace() UnitLevel = function() return 5 end end
function ns.after(fn) C_Timer.After(1, fn) end
function ns.onShow() local f = CreateFrame("Frame"); f:Hide(); f:SetScript("OnShow", ns.tail); f:Show() end
""", "tests/test_combat.lua": """
local ct = ...
local function refused(ctx, fn, ...)
    local ok, why = pcall(fn, ...)
    ctx.eq(ok, false); ctx.ok(tostring(why):find("Interface action failed", 1, true), tostring(why))
end
local function case(name, fn)
    ct.test(name, { failOnError = false }, function(ctx)
        StandInBar:Show()
        ctx.combat(true)
        fn(ctx)
        ctx.eq(StandInBar:IsShown(), name ~= "event" and name ~= "timer" and name ~= "hooked")
    end)
end
case("event", function(ctx) ctx.fire("BAG_UPDATE", 0) end)
case("timer", function(ctx) ctx.fire("PLAYER_ALIVE"); ctx.advance(2) end)
case("hooked", function(ctx) ctx.ns.hook(); ctx.fire("PLAYER_ALIVE"); ctx.advance(2) end)
case("addon timer", function(ctx) ctx.ns.timer(); refused(ctx, ctx.advance, 2) end)
case("addon stock script", function(ctx) ctx.ns.script(); refused(ctx, ctx.advance, 0.1) end)
case("addon direct", function(ctx) refused(ctx, ctx.ns.direct) end)
case("addon through", function(ctx) refused(ctx, ctx.ns.through) end)
case("addon tail", function(ctx) ctx.ns.after(ctx.ns.tail); refused(ctx, ctx.advance, 2) end)
case("addon callback", function(ctx) refused(ctx, StandInBar.stockCall, ctx.ns.tailMethod) end)
case("addon registered", function(ctx) StandInBar.stockRegister(ctx.ns.tail); refused(ctx, ctx.fire, "PLAYER_XP_UPDATE", "player") end)
case("securecall", function(ctx) refused(ctx, securecallfunction, StandInBar.stockHide) end)
ct.test("test tail", { failOnError = false }, function(ctx)
    ctx.combat(true)
    return StandInBar.stockHide()
end)
case("addon script", function(ctx) refused(ctx, ctx.ns.onShow) end)
case("replaced global", function(ctx) ctx.ns.replace(); refused(ctx, ctx.fire, "PLAYER_MONEY") end)
case("unreplaced global", function(ctx) ctx.fire("PLAYER_MONEY") end)
case("test itself", function(ctx) refused(ctx, StandInBar.stockHide) end)
"""}, bare=True)
        for client in ("era", "forever"):
            with self.blizzard_code(lua, client=client):
                report = ct.addon_tests(d, client=client)
            self.assertEqual([r["name"] for r in report["results"] if not r["ok"]], ["test tail"], report["results"])
            blocked = {w.split(": ")[1] for w in report["warnings"][client] if "blocked combat action(s)" in w}
            self.assertEqual(blocked, {"addon direct", "addon through", "addon tail", "addon callback", "addon registered", "addon script",
                                       "addon timer", "addon stock script",
                                       "replaced global", "securecall", "test itself", "test tail"}, (client, report["warnings"]))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_test_that_names_no_level_runs_at_level_11_with_blizzard_s_code(self):
        d = self.folder({"tests/test_ten.lua": 'local ct = ...\n'
                         'local function code() local f = Accumulate; return type(f) == "function" and f({ 1, 2 }) end\n'
                         'ct.test("newest", function(ctx) ctx.eq(ctx.level, 11, "level"); ctx.eq(code(), "from the pinned code", "first load"); ctx.reload(); ctx.eq(code(), "from the pinned code", "reload") end)\n'
                         'ct.test("nine", { level = 9 }, function(ctx) ctx.eq(ctx.level, 9, "level") end)\n'}, bare=True)
        with self.blizzard_code() as code:
            got, out, err = self.run_test(d, "--client", "era", "--confidence")
            self.assertEqual(got, 0, out + err)
            self.assertIn("ok    era      tests/test_ten.lua  newest", out)
            self.assertIn("Blizzard UI commit: ", out)
            self.assertNotIn("without Blizzard's code", out)  # the variable gives it to the level 9 test too
            with unittest.mock.patch.dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_CACHE=os.path.dirname(code)):
                import ui_source
                os.rename(code, ui_source.cached("era"))
                got, out, err = self.run_test(d, "--client", "era", "--confidence")
                os.rename(ui_source.cached("era"), code)
            self.assertEqual(got, 0, out + err)
            self.assertIn("some tests ran at level 9 without Blizzard's code", out)
            with open(os.path.join(code, "Interface", "AddOns", "Blizzard_SharedXMLBase", "Helpers.lua"), "a") as f:
                f.write("-- changed\n")
            got, out, err = self.run_test(d, "--client", "era")
            self.assertEqual(got, 2, out)
            self.assertIn("modified checkout", err)
            self.assertNotIn("ok ", out)
            got, _, err = self.run_test(d, "--client", "forever")
            self.assertEqual(got, 2)
            self.assertIn("ct setup --ui-source forever", err)
            self.assertIn("offline level 11 runs Blizzard's own UI code", err)
            ten = self.folder({"tests/test_ten.lua": 'local ct = ...\nct.test("ten", { level = 10 }, function() end)\n'}, bare=True)
            for env in ({}, {"CT_TEST_LEVEL": "9"}):   # the level of the test, not of the run
                with unittest.mock.patch.dict(os.environ, env):
                    self.assertIn("offline level 10 runs Blizzard's own UI code", self.run_test(ten, "--client", "forever")[2])
            got, out, _ = self.run_test(d, "--client", "era", "--name", "nine")
            self.assertEqual(got, 0, "a level 9 test needs no code: " + out)
            with unittest.mock.patch.dict(os.environ, CT_TEST_LEVEL="9"):
                got, out, err = self.run_test(d, "--client", "era")
            self.assertEqual(got, 1, "the test that expects level 11 now runs at level 9: " + err)
        with self.blizzard_code(lua="local unused = 1\n"):
            got, out, _ = self.run_test(d, "--client", "era", "--name", "newest")
            self.assertEqual(got, 1, out)
            self.assertIn("loaded none of Blizzard's own UI code", out)
            self.assertIn("ct setup --ui-source era", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_level_10_counts_only_the_code_that_was_checked(self):
        with self.blizzard_code() as code:
            helper = os.path.join(code, "Interface", "AddOns", "Blizzard_SharedXMLBase", "Helpers.lua")
            d = self.folder({"tests/test_change.lua": 'local ct = ...\nct.test("change", function(ctx)\n    local f = assert(ct.open(%s, "ab")); f:write("-- changed\\n"); f:close(); ctx.reload()\nend)\n' % json.dumps(helper),
                             "tests/test_nine.lua": 'local ct = ...\nct.test("nine", { level = 9 }, function() end)\n'}, bare=True)
            path = os.path.join(d, "tests", "test_change.lua")
            with open(path, encoding="utf-8") as f:
                text = f.read()
            with open(path, "w", encoding="utf-8") as f:
                f.write(text.replace("local ct = ...", "local ct, open = ..., io.open").replace("ct.open", "open"))
            got, out, err = self.run_test(d, "--client", "era")
            self.assertEqual(got, 2, out)
            self.assertIn("changed during the run", err)
            got, out, err = self.run_test(d, "--client", "era", "--name", "nine")
            self.assertEqual(got, 0, out + err)
            with open(path, "w", encoding="utf-8") as f:   # a test cannot raise the level of a later one after the check
                f.write('local ct = ...\nlocal later = { level = 9 }\nct.test("first", { level = 9 }, function() later.level = 10 end)\n'
                        'ct.test("later", later, function(ctx) ctx.eq(ctx.level, 9, "level") end)\n')
            got, out, err = self.run_test(d, "--client", "era")
            self.assertEqual(got, 0, out + err)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_level_9_run_says_what_it_cannot_check(self):
        d = self.folder({"tests/test_pool.lua": 'local ct = ...\nct.test("pool", { level = 9 }, function() CreateFramePool("Frame") end)\n'}, bare=True)
        with unittest.mock.patch.dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER=""):
            code, out, _ = self.run_test(d, "--confidence")
            data = json.loads(self.run_test(d, "--format", "json")[1])
        self.assertEqual(code, 0, out)
        for client in ("era", "forever"):
            self.assertIn(client + ": not checked: needs level 10", out)
        self.assertEqual(out.count("  CreateFramePool: The pool has no `DoesObjectBelongToPool`."), 2)
        self.assertEqual(data["needsLevel10"], {"era": ["CreateFramePool"], "forever": ["CreateFramePool"]})
        # An offline block says it too, for each client.
        toc = {cl: os.path.join(os.path.basename(d), os.path.basename(t["toc"])) for cl, t in ct.addon_tocs(d).items()}
        plan = os.path.join(d, "plan.yaml")
        with open(os.path.join(d, "hooks.lua"), "w", encoding="utf-8") as f:
            f.write('return { pool = function() CreateFramePool("Frame") end }\n')
        with open(plan, "w", encoding="utf-8") as f:
            step = {"id": "a", "title": "A", "action": {"kind": "manual", "text": "t"}, "expect": "e", "verify": ["player"]}
            json.dump({"ct": 1, "addon": os.path.basename(d), "title": "t", "sections": [{"id": "s", "title": "S", "steps": [step]}],
                       "offline": {"toc": toc["era"], "tocs": toc, "level": 9, "hooks": os.path.join(os.path.basename(d), "hooks.lua"), "steps": [{"hook": "pool"}]}}, f)
        done = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "ct.py"), "offline", plan, "--addons", os.path.dirname(d), "--client", "both"],
                              env=dict(os.environ, CT_ENV="", CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER=""), text=True, capture_output=True)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        for client in ("era", "forever"):
            self.assertIn(client + ": not checked: needs level 10", done.stderr)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_restart_that_fails_never_reuses_the_first_answer(self):
        d = self.folder({"tests/test_retry.lua": 'local ct = ...\nlocal f = io.open("seen"); if f then os.exit(1) end\n'
                         'f = io.open("seen", "w"); f:write("1"); f:close()\nct.test("ten", { level = 10 }, function() end)\n'}, bare=True)
        with self.blizzard_code(), unittest.mock.patch.dict(os.environ, CT_TEST_LEVEL="9"):
            got, out, _ = self.run_test(d, "--client", "era")
        self.assertEqual(got, 1, out)
        self.assertIn("the runner wrote no result", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_level_11_waits_for_the_server_and_level_10_keeps_its_result(self):
        case = """ct.test("%s", { level = %d }, function(ctx)
    ctx.character({ money = 100, bags = { [0] = { size = 4, slots = {} } }, merchant = { name = "Shop", items = { { id = 9000001, price = 80, numAvailable = 1 } } } })
    %s
end)
"""
        trusting = 'ctx.ns.buy(); ctx.settle(); ctx.eq(ctx.ns.spent, 80, "what the addon counted")'
        failed = 'ctx.server.plan("buy", { fail = "cannot-store" }); ctx.ns.%s(); ctx.advance(0.2); ctx.eq(ctx.server.log()[1].result, "cannot-store", "the reply"); ctx.eq(ctx.ns.spent, 0, "nothing was bought")'
        patient = 'ctx.ns.wait(); ctx.settle(); ctx.eq(ctx.ns.spent, 80, "what the addon counted")'
        d = self.folder({
            "Core.lua": """local _, ns = ...
ns.spent = 0
function ns.buy() local before = GetMoney(); BuyMerchantItem(1); ns.spent = before - GetMoney() end
function ns.trust() BuyMerchantItem(1); ns.spent = 80 end
function ns.wait()
    local before, f = GetMoney(), CreateFrame("Frame")
    f:RegisterEvent("PLAYER_MONEY")
    f:SetScript("OnEvent", function() ns.spent = before - GetMoney() end)
    BuyMerchantItem(1)
end
""",
            "tests/test_late.lua": "local ct = ...\n" + "".join(case % row for row in (
                ("trusting", 10, trusting), ("trusting late", 11, trusting), ("patient", 11, patient), ("patient failed", 11, failed % "wait"), ("trusting failed", 11, failed % "trust")))}, bare=True)
        with self.blizzard_code():
            code, out, err = self.run_test(d, "--client", "era", "--confidence", "--format", "json")
            text = self.run_test(d, "--client", "era", "--confidence", "--name", "patient")[1]
        self.assertEqual(code, 1, out + err)
        data = json.loads(out)
        self.assertEqual({t["name"]: t["ok"] for t in data["tests"]}, {"trusting": True, "trusting late": False, "patient": True, "patient failed": True, "trusting failed": False})
        details = {t["name"]: t["detail"] for t in data["tests"]}
        self.assertIn("what the addon counted: expected 80, got 0", details["trusting late"])
        self.assertIn("nothing was bought: expected 0, got 80", details["trusting failed"])
        self.assertIn("serverRules.buy", data["confidence"]["era"]["chosenDefaults"])
        self.assertNotEqual(data["confidence"]["era"]["types"]["server"], "NOT_CHECKED")
        self.assertIn("follow server rules from documents and emulators, not a reading of the game: buy", text)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_query_of_blizzard_s_window_counts_only_when_the_addon_or_the_test_uses_it(self):
        window = "function Accumulate(callback) GetOwnerAuctionItems(); if CTFrame then CTFrame:Show() end; if callback then local x = callback(); return x end end\n"   # a name that the fake client takes from Blizzard's code
        addon = """local _, ns = ...
function ns.read() local n = GetNumAuctionItems("owner"); return n end
function ns.tail() return GetNumAuctionItems("owner") end
function ns.ask() GetOwnerAuctionItems() end
function ns.tip() GameTooltip:SetOwner(UIParent, "ANCHOR_NONE"); GameTooltip:SetAuctionItem("owner", 1) end
function ns.frame(fn) CreateFrame("Frame", "CTFrame"):Hide(); CTFrame:SetScript("OnShow", fn) end
function ns.hear() ns.heard = true end
function ns.listen(event, fn)
    local f = CreateFrame("Frame"); f:RegisterEvent(event); f:SetScript("OnEvent", fn or ns.hear)
    return f
end
"""
        cases = {   # what the test does: whether the query counts
            "only": ("Accumulate()", False),
            "closed": ("Accumulate(); CloseAuctionHouse()", False),
            "other event": ('ctx.ns.listen("AUCTION_HOUSE_CLOSED"); Accumulate(); ctx.settle(); CloseAuctionHouse()', False),
            "addon reads later": ("Accumulate(); ctx.settle(); ctx.ns.read()", True),
            "addon read before": ("ctx.ns.read(); Accumulate()", True),
            "addon reads in a tail call": ("Accumulate(); ctx.settle(); ctx.ns.tail()", True),
            "addon hooks the window": ('hooksecurefunc("Accumulate", ctx.ns.read); Accumulate()', True),
            "addon hooks it with a tail call": ('hooksecurefunc("Accumulate", ctx.ns.tail); Accumulate()', True),
            "addon hooks the request with a tail call": ('hooksecurefunc("GetOwnerAuctionItems", ctx.ns.tail); Accumulate()', True),
            "window shows a frame of the addon": ("ctx.ns.frame(ctx.ns.tail); Accumulate()", True),
            "window shows a frame that reads nothing": ("ctx.ns.frame(function() end); Accumulate()", False),
            "addon hears": ('ctx.ns.listen("AUCTION_OWNED_LIST_UPDATE"); Accumulate(); ctx.settle(); ctx.ok(ctx.ns.heard, "heard")', True),
            "addon asks too": ("Accumulate(); ctx.settle(); ctx.ns.ask()", True),
            "addon function that hands the value to the window": ("Accumulate(ctx.ns.tail)", False),
            "addon function called by the window": ("Accumulate(function() ctx.ns.n = ctx.ns.read() end)", True),
            "addon request called by the window": ("Accumulate(function() return GetBidderAuctionItems() end)", True),
            "addon hears through EventRegistry": ('EventRegistry:RegisterFrameEventAndCallback("AUCTION_OWNED_LIST_UPDATE", ctx.ns.hear, ctx.ns); Accumulate(); ctx.settle(); ctx.ok(ctx.ns.heard, "heard")', True),
            "addon hears in a hook": ('local f = ctx.ns.listen("AUCTION_OWNED_LIST_UPDATE", GetTime); f:HookScript("OnEvent", ctx.ns.hear); Accumulate(); ctx.settle(); ctx.ok(ctx.ns.heard, "heard")', True),
            "text made code hears": ('ctx.ns.listen("AUCTION_OWNED_LIST_UPDATE", loadstring("CTHEARD = true")); Accumulate(); ctx.settle(); ctx.ok(CTHEARD, "heard")', True),
            "window after a reload": ("Accumulate(); ctx.settle(); ctx.reload()", False),
            "test reads the log after a reload": ("Accumulate(); ctx.settle(); ctx.reload(); ctx.server.log()", True),
            "test plans before a reload": ('ctx.server.plan("auctionquery", { delay = 1 }); ctx.reload(); ctx.state({ auctions = { open = true, owner = {} } }); Accumulate()', True),
            "test reads": ('Accumulate(); ctx.settle(); GetNumAuctionItems("owner")', True),
            "addon shows the tooltip": ("Accumulate(); ctx.settle(); ctx.ns.tip()", True),
            "window shows a tooltip": ('local row = CreateFrame("Frame", nil, CreateFrame("Frame", "AuctionFrame")); Accumulate(); ctx.settle(); '
                                       'GameTooltip:SetOwner(row, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink("item:6948")', True),
            "other tooltip": ('CreateFrame("Frame", "AuctionFrame"); Accumulate(); ctx.settle(); GameTooltip:SetOwner(UIParent, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink("item:6948")', False),
            "test reads the state": ("Accumulate(); ctx.settle(); ctx.state()", True),
            "test plans": ('ctx.server.plan("auctionquery", { delay = 1 }); Accumulate()', True),
            "test reads the log": ("Accumulate(); ctx.settle(); ctx.server.log()", True),
        }
        d = self.folder({"Core.lua": addon, "tests/test_window.lua": "local ct = ...\n" + "".join(
            f'ct.test("case {name}.", {{ level = 11 }}, function(ctx) ctx.state({{ auctions = {{ open = true, owner = {{}} }} }}); {body}; ctx.settle() end)\n'
            for name, (body, _) in cases.items())}, bare=True)
        def row(*args):
            code, out, err = self.run_test(d, "--client", "era", "--confidence", "--format", "json", *args)
            self.assertEqual(code, 0, out + err)
            return json.loads(out)["confidence"]["era"]
        with self.blizzard_code(window):
            for name, (_, counts) in cases.items():
                with self.subTest(name=name):
                    got = row("--name", f"case {name}.")
                    self.assertEqual((got.get("chosenDefaults", []), got.get("windowAnswers", [])),
                                     (["serverRules.auctionquery"], []) if counts else ([], ["serverRules.auctionquery"]))
                    self.assertEqual(got["level"], "PARTIAL" if counts else "HIGH")
            both = row()   # one test uses the answer
            self.assertEqual((both["level"], both["chosenDefaults"], "windowAnswers" in both), ("PARTIAL", ["serverRules.auctionquery"], False))
            quiet = self.folder({"tests/test_window.lua": "local ct = ...\n" + "".join(
                f'ct.test("{name}", {options}, function(ctx) ctx.state({{ auctions = {{ open = true, owner = {{}} }} }}); Accumulate(); ctx.settle() end)\n'
                for name, options in (("one", "{ level = 11 }"), ("two", "{ level = 11 }"), ("old", "{ level = 10, server = true }")))}, bare=True)
            for name, want in (("one", "HIGH"), ("o", "PARTIAL"), ("old", "PARTIAL")):   # "o" is in every name
                with self.subTest(name=name):
                    code, out, err = self.run_test(quiet, "--client", "era", "--confidence", "--format", "json", "--name", name)
                    self.assertEqual(code, 0, out + err)
                    self.assertEqual(json.loads(out)["confidence"]["era"]["level"], want)
            text = self.run_test(d, "--client", "era", "--confidence", "--name", "case only.")[1]
        self.assertIn("only Blizzard's own window asked for these assumed replies", text)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_query_of_the_forever_window_counts_only_when_it_is_used(self):
        window = """function Accumulate(kind)
    if kind == "bid" then C_AuctionHouse.QueryOwnedAuctions({}); C_AuctionHouse.PlaceBid(123, 100); C_AuctionHouse.CloseAuctionHouse(); return end
    C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {} })
end
"""
        cases = {
            "only": ("Accumulate()", False),
            "read": ("Accumulate(); ctx.settle(); C_AuctionHouse.GetBrowseResults()", True),
            "hear": ('listen("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); Accumulate(); ctx.settle(); ctx.ok(heard, "heard")', True),
            "tooltip": ("Accumulate(); ctx.settle(); C_TooltipInfo.GetItemKey(4577, 5)", True),
            "hear a refusal": ('listen("AUCTION_HOUSE_SHOW_ERROR"); for _ = 1, 101 do Accumulate(); ctx.advance(0.55) end; ctx.ok(heard, "heard")', True),
            "waiting bid": ('Accumulate("bid")', True),
        }
        d = self.folder({"tests/test_window.lua": """local ct = ...
local heard
local function listen(e) local f = CreateFrame("Frame"); f:RegisterEvent(e); f:SetScript("OnEvent", function() heard = true end) end
""" + "".join(f"""ct.test("case {name}.", {{ level = 11 }}, function(ctx)
    ctx.state({{ auctions = {{ open = true, rows = {{ {{ auctionID = 123, itemID = 4577, itemLevel = 5, name = "Bow", buyoutAmount = 100 }} }} }} }}); {body}; ctx.settle()
end)
""" for name, (body, _) in cases.items())}, bare=True)
        with self.blizzard_code(window, "forever"):
            for name, (_, counts) in cases.items():
                with self.subTest(name=name):
                    code, out, err = self.run_test(d, "--client", "forever", "--confidence", "--format", "json", "--name", f"case {name}.")
                    self.assertEqual(code, 0, out + err)
                    got = json.loads(out)["confidence"]["forever"]
                    self.assertEqual("serverRules.auctionquery" in got.get("chosenDefaults", []), counts, got)
                    self.assertEqual(got.get("windowAnswers", []), [] if counts else ["serverRules.auctionquery"])

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_client_state_is_there_before_the_addon_loads(self):
        import verify_addon
        api = "C_GameRules.IsGameRuleActive"
        d = self.folder({"Core.lua": """local _, ns = ...
ns.atLoad = C_GameRules.IsGameRuleActive(Enum.GameRule.UserAddonsDisabled)
local f = CreateFrame("Frame"); f:RegisterEvent("PLAYER_LOGIN"); f:RegisterEvent("GAME_RULES_CHANGED")
f:SetScript("OnEvent", function(_, e) ns[e] = C_GameRules.IsGameRuleActive(Enum.GameRule.UserAddonsDisabled) end)
""", "tests/test_rules.lua": """local ct = ...
local function check(ctx, want)
    ctx.eq(ctx.ns.atLoad, want, "load"); ctx.eq(ctx.ns.PLAYER_LOGIN, want, "login"); ctx.eq(ctx.ns.GAME_RULES_CHANGED, nil, "no event")
end
ct.test("recorded", { scenario = "recorded" }, function(ctx) check(ctx, false) end)
ct.test("another", { scenario = "another", clientState = { gameRules = { HardcoreRuleset = false } } }, function(ctx) check(ctx, false) end)
for _, on in ipairs({ true, false }) do
    ct.test("declared " .. tostring(on), { scenario = "declared-" .. tostring(on), clientState = { gameRules = { UserAddonsDisabled = on } } }, function(ctx)
        check(ctx, on); ctx.reload(); check(ctx, on)
        ctx.state({ gameRules = { UserAddonsDisabled = not on } }); ctx.eq(ctx.ns.GAME_RULES_CHANGED, not on, "event")
        ctx.reload(); check(ctx, not on)
    end)
end
""", "tests/scenarios.json": json.dumps({"forever": {s: ["load", "login", "no event"] for s in ("recorded", "another", "declared-true", "declared-false")}})}, bare=True)
        code, out, err = self.run_test(d, "--client", "forever", "--require-scenarios", os.path.join(d, "tests", "scenarios.json"), "--confidence", "--format", "json")
        self.assertEqual(code, 0, out + err)
        rows = {r["scenario"]: r.get("fidelity", {}) for r in json.loads(out)["scenarios"]}
        for name in ("recorded", "another"):   # the recording still answers an undeclared rule
            self.assertGreater(rows[name]["measuredCalls"][api]["exact"], 0)
        for name in ("declared-true", "declared-false"):
            self.assertEqual(rows[name], {})
            self.assertTrue(verify_addon.supported_trace(rows[name]))
        for options, problem in (("{ clientState = true }", "clientState is a table of ctx.state areas"), ("{ clientState = { nope = 1 } }", "clientState: st.capi.set: unknown area nope"),
                                 ("{ clientState = { incomingChat = {} } }", "cannot take incomingChat"),
                                 ('{ clientState = { incomingMacro = { call = "Jump", forbidden = false } } }', "cannot take incomingMacro"),
                                 ("{ level = 8, clientState = {} }", "clientState needs offline level 9")):
            with self.subTest(options=options):
                bad = self.folder({"Core.lua": "", "tests/test_bad.lua": f'local ct = ...\nct.test("bad", {options}, function() end)\n'}, bare=True)
                code, out, err = self.run_test(bad, "--client", "forever")
                self.assertNotEqual(code, 0)
                self.assertIn(problem, out + err)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_secret_answers_change_nothing_on_era_without_the_option_at_level_11(self):   # #1303
        call = 'ctx.secretAnswers(CreateFrame("Frame"), "IsVisible")'
        refused = f'local ok, why = pcall(function() {call} end); ctx.eq(ok, false); ctx.ok(tostring(why):find("set secrets = true", 1, true), why)'
        d = self.folder({"tests/test_secret.lua": f"""local ct = ...
ct.test("default", {{ level = 11 }}, function(ctx) ctx.eq({call}, ct.client == "forever") end)
ct.test("on", {{ level = 11, secrets = true }}, function(ctx) ctx.eq({call}, ct.client == "forever") end)
ct.test("off", {{ level = 11, secrets = false }}, function(ctx) {refused} end)
ct.test("nine", {{ level = 9 }}, function(ctx) {refused} end)
"""}, bare=True)
        for client in ("era", "forever"):
            with self.subTest(client=client), self.blizzard_code(client=client):
                got = ct.addon_tests(d, client=client)["results"]
                self.assertEqual([(r["name"], r["ok"]) for r in got], [(n, True) for n in ("default", "on", "off", "nine")], got)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_level_11_names_an_assumed_answer_that_a_window_asks_for_by_itself(self):
        lua = """local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_MONEY")
f:SetScript("OnEvent", function() local _, now = UnitStat("player", 1); f.now = now; if f.tell then f.tell(now) end end)
function Accumulate(tell) f.tell = tell; return f end
"""
        folder = self.folder({"tests/test_window.lua": """local ct = ...
ct.test("event", { level = 11 }, function(ctx) ctx.fire("PLAYER_MONEY"); ctx.ok(true, "ran") end)
ct.test("timer", { level = 11 }, function(ctx) C_Timer.After(1, Accumulate():GetScript("OnEvent")); ctx.advance(2); ctx.ok(true, "ran") end)
ct.test("called", { level = 11 }, function(ctx) Accumulate():GetScript("OnEvent")(); ctx.ok(true, "ran") end)
ct.test("callback", { level = 11 }, function(ctx) Accumulate(function() local n = UnitStat("player", 2); return n end); ctx.fire("PLAYER_MONEY"); ctx.ok(true, "ran") end)
"""}, bare=True)
        with self.blizzard_code(lua):
            for name, level in (("event", "HIGH"), ("timer", "HIGH"), ("called", "PARTIAL"), ("callback", "HIGH")):  # a call of the test itself is no call of the addon
                with self.subTest(name=name):
                    code, out, err = self.run_test(folder, "--client", "era", "--confidence", "--name", name, "--format", "json")
                    self.assertEqual(code, 0, out + err)
                    row = json.loads(out)["confidence"]["era"]
                    self.assertEqual((row["level"], "blizzard.UnitStat" in row.get("windowAnswers", [])), (level, level == "HIGH"), row)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_level_11_counts_an_assumed_answer_that_the_addon_gets_through_blizzard_s_code(self):
        d = self.folder({"tests/test_stock.lua": 'local ct = ...\n' + "".join(
            'ct.test("at %d", { level = %d }, function(ctx) ctx.ok(Accumulate() ~= nil, "an answer") end)\n' % (n, n) for n in (10, 11))}, bare=True)
        plain = 'function Accumulate() local _, now = UnitStat("player", 1); return now or 0 end\n'
        tail = 'function Accumulate() return UnitStat("player", 1) end\n'  # LuaJIT keeps no frame of this function
        for lua, level, want, chosen, windows in ((plain, 10, "HIGH", [], []), (plain, 11, "PARTIAL", ["blizzard.UnitStat"], []),
                                                  (tail, 11, "PARTIAL", ["blizzard.UnitStat"], [])):
            with self.blizzard_code(lua):
                with self.subTest(lua=lua, level=level):
                    code, out, err = self.run_test(d, "--client", "era", "--confidence", "--name", "at %d" % level, "--format", "json")
                    self.assertEqual(code, 0, out + err)
                    row = json.loads(out)["confidence"]["era"]
                    self.assertEqual((row["level"], row.get("chosenDefaults", []), row.get("windowAnswers", [])), (want, chosen, windows))
        with self.blizzard_code(plain):
            self.assertIn("Blizzard's own code asked for these assumed answers: UnitStat", self.run_test(d, "--client", "era", "--confidence", "--name", "at 11")[1])

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_an_addon_error_the_handler_gets_fails_a_level_10_test_unless_it_opts_out(self):
        body = 'pcall(securecallfunction, function() error("ADDON-BUG") end)'
        for level, option, passes in ((10, "", False), (10, ", failOnError = false", True), (9, "", True), (9, ", failOnError = true", False)):
            d = self.folder({"tests/test_bug.lua": 'local ct = ...\nct.test("bug", { level = %d%s }, function() %s end)\n' % (level, option, body)}, bare=True)
            with self.subTest(level=level, option=option), self.blizzard_code():
                code, out, _ = self.run_test(d, "--client", "era", "--format", "json")
                self.assertEqual(code, 0 if passes else 1, out)
                errors = json.loads(out)["handledErrors"]["era"]
                self.assertEqual([bool(e.get("failedTest")) for e in errors], [] if "false" in option else [not passes], out)
                self.assertNotIn(d, out)
                self.assertNotIn("...", " ".join(e["message"] for e in errors))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_named_level_10_test_starts_again_when_the_shared_level_is_older(self):
        d = self.folder({"tests/test_ten.lua": 'local ct = ...\nct.test("ten", { level = 10 }, function(ctx) ctx.eq(ctx.level, 10, "level") end)\n'}, bare=True)
        with self.blizzard_code(), unittest.mock.patch.dict(os.environ, CT_TEST_LEVEL="9"):
            self.assertEqual(self.run_test(d, "--client", "era")[0], 0)
            with unittest.mock.patch.dict(os.environ, CT_UI_SOURCE_ERA=""):
                got, _, err = self.run_test(d, "--client", "era")
            self.assertEqual(got, 2)
            self.assertIn("ct setup --ui-source era", err)

    @staticmethod
    def newest():
        with open(os.path.join(ROOT, "tools", "entry_runner.lua"), encoding="utf-8") as f:
            return int(re.search(r"^Runner\.LEVEL = (\d+)$", f.read(), re.M).group(1))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_ct_test_level_is_for_the_tests_that_name_no_level(self):
        d = self.folder({"tests/test_level.lua": 'local ct = ...\n'
                         'ct.test("own", { level = 9 }, function(ctx) ctx.eq(ctx.level, 9, "level") end)\n'
                         'ct.test("shared", function(ctx) ctx.eq(ctx.level, 8, "level") end)\n'}, bare=True)
        with unittest.mock.patch.dict(os.environ, CT_TEST_LEVEL="8"):
            code, out, err = self.run_test(d, "--client", "era")
            data = json.loads(self.run_test(d, "--client", "era", "--format", "json")[1])
        self.assertEqual(code, 0, out)
        self.assertIn("note: CT_TEST_LEVEL=8", err)
        self.assertEqual(data["sharedLevel"], 8)
        with unittest.mock.patch.dict(os.environ, CT_TEST_LEVEL=str(ct.default_level())):
            self.assertNotIn("CT_TEST_LEVEL", self.run_test(d, "--client", "era")[2])
        with unittest.mock.patch.dict(os.environ, CT_TEST_LEVEL="99"):
            code, out, _ = self.run_test(d, "--client", "era", "--name", "shared")
        self.assertEqual(code, 1, out)
        self.assertIn("offline level 99 is not supported", out)
        with open(os.path.join(d, "tests", "test_level.lua"), "w", encoding="utf-8") as f:
            f.write('local ct = ...\nct.test("saved", { savedVariablesFile = "old.lua" }, function() end)\n')
        with unittest.mock.patch.dict(os.environ, CT_TEST_LEVEL="8"):
            _, out, _ = self.run_test(d, "--client", "era")
        self.assertIn("savedVariablesFile needs offline level 9", out)
        for bad in ("6", "nine"):
            with unittest.mock.patch.dict(os.environ, CT_TEST_LEVEL=bad):
                code, _, err = self.run_test(d, "--client", "era")
            self.assertEqual(code, 2)
            self.assertIn("CT_TEST_LEVEL must be an offline level from 7", err)

    def test_the_toc_for_each_client_comes_from_its_interface_and_a_suffix_wins(self):
        self.assertEqual(self.tocs({"MyAddon.toc": "## Interface: 11507, 16001", "MyAddon_Camelot.toc": "## Interface: 16001", "Other.txt": "## Interface: 11507"}),
                         {"era": ("MyAddon.toc", 11507, "MyAddon"), "forever": ("MyAddon_Camelot.toc", 16001, "MyAddon")},
                         "a comma list counts for each client, and the suffixed TOC wins its client")
        self.assertEqual(self.tocs({"MyAddon.toc": "## Interface: 11507, 16001"}),
                         {"era": ("MyAddon.toc", 11507, "MyAddon"), "forever": ("MyAddon.toc", 16001, "MyAddon")}, "each client gets its own number")

    def test_a_suffix_the_client_reads_wins_and_other_clients_are_left_out(self):
        self.assertEqual(self.tocs({"MyAddon_BCC.toc": "## Interface: 20504", "MyAddon_Mainline.toc": "## Interface: 110207",
                                    "MyAddon_Camelot.toc": "## Interface: 16001", "MyAddon_Beta.toc": "## Interface: 16002",
                                    "MyAddon_Vanilla.toc": "## Interface: 11509"}),
                         {"era": ("MyAddon_Vanilla.toc", 11509, "MyAddon"), "forever": ("MyAddon_Camelot.toc", 16001, "MyAddon")})
        self.assertEqual(self.tocs({"MyAddon_Mainline.toc": "## Interface: 110207", "MyAddon_BCC.toc": "## Interface: 20504"}), {},
                         "a client the fake client does not model is not run as Forever")

    def test_a_checkout_folder_takes_the_addon_name_from_its_tocs(self):
        self.assertEqual(self.tocs({"TestedAddon.toc": "## Interface: 11509", "TestedAddon_Vanilla.toc": "## Interface: 11509"}, "my-repo"),
                         {"era": ("TestedAddon_Vanilla.toc", 11509, "TestedAddon")})
        with self.assertRaises(ValueError) as e:
            self.tocs({"One.toc": "## Interface: 11509", "Two.toc": "## Interface: 11509"}, "my-repo")
        self.assertIn("share no addon name", str(e.exception))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_each_test_runs_once_for_each_client(self):
        code, out, err = self.run_test(self.folder())
        self.assertEqual(code, 0, out + err)
        lines = [l for l in out.splitlines() if l.startswith(("ok", "FAIL"))]
        self.assertEqual(len(lines), 20, out)
        self.assertEqual(sum(" era " in l for l in lines), 10); self.assertEqual(sum(" forever " in l for l in lines), 10)
        self.assertIn("test: 20 passed, 0 failed", out)
        self.assertIn("tests/test_checkthat.lua  CheckThat that loads after the addon is found by PLAYER_LOGIN", out)
        self.assertIn("era: Globals read as nil in this run (interface 11509)", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_tests_runs_a_folder_outside_the_addon_instead_of_its_tests(self):
        a = self.folder()
        outside = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, outside)
        with open(os.path.join(outside, "test_outside.lua"), "w") as f:
            f.write('local ct = ...\nct.test("runs from outside", function(ctx) ctx.ok(ctx.ns, "ns") end)\n')
        with open(os.path.join(outside, "harness_test.lua"), "w") as f:
            f.write('error("not a ct test file")\n')
        code, out, err = self.run_test(a, "--tests", outside, "--client", "era")
        self.assertEqual(code, 0, out + err)
        self.assertIn("test_outside.lua  runs from outside", out)
        self.assertNotIn("tests/test_core.lua", out, "--tests replaces <folder>/tests")
        self.assertIn("test: 1 passed, 0 failed", out, "harness_test.lua does not call ct.test, so it does not run")
        self.assertIn("skipped 1 file(s) that do not call ct.test: ", out); self.assertIn("harness_test.lua", out)
        code, _, err = self.run_test(a, "--tests", os.path.join(outside, "missing"))
        self.assertEqual(code, 2); self.assertIn("is not a folder", err)
        empty = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, empty)
        code, _, err = self.run_test(a, "--tests", empty)
        self.assertEqual(code, 2); self.assertIn("has no test_*.lua or *_test.lua", err)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_test_suffix_counts_and_files_for_another_runner_are_skipped(self):
        a = self.folder({"tests/bags_test.lua": 'local ct = ...\nct.test("suffix", function(ctx) ctx.ok(ctx.ns, "ns") end)\n',
                         "tests/merchant_test.lua": 'local H = dofile("tests/harness.lua")\nerror("another runner")\n'})
        code, out, err = self.run_test(a, "--client", "era", "--name", "suffix")
        self.assertEqual(code, 0, out + err)
        self.assertIn("ok    era      tests/bags_test.lua  suffix", out)
        self.assertIn("skipped 1 file(s) that do not call ct.test: tests/merchant_test.lua", out)
        only = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, only)
        with open(os.path.join(only, "merchant_test.lua"), "w") as f: f.write('error("another runner")\n')
        code, _, err = self.run_test(a, "--tests", only)
        self.assertEqual(code, 2); self.assertIn("has 1 test file(s), and none calls ct.test", err)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_file_knows_its_client_and_a_test_can_run_on_one_client(self):
        a = self.folder()
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        with open(os.path.join(d, "test_client.lua"), "w") as f:
            f.write('local ct = ...\n'
                    'local want = ct.client == "era" and 1 or ct.client == "forever" and 2 or error("no client")\n'
                    'ct.test("the file knows its client", { mocks = { GetMoney = { returns = { want } } } }, function(ctx)\n'
                    '    ctx.eq(ctx.client, ct.client, "client"); ctx.eq(ctx.ns.Money(), want, "money")\n'
                    '    ctx.eq(ct.interface, ct.client == "era" and 11509 or 16001, "interface")\n'
                    'end)\n'
                    'ct.test("forever only", { clients = { "forever" } }, function(ctx) ctx.eq(ctx.client, "forever", "client") end)\n')
        code, out, err = self.run_test(a, "--tests", d)
        self.assertEqual(code, 0, out + err)
        self.assertIn("ok    era      ", out)
        self.assertIn("test_client.lua  the file knows its client", out)
        self.assertEqual([l.split()[1] for l in out.splitlines() if "forever only" in l], ["forever"], "clients skips the test on Era")
        self.assertIn("test: 3 passed, 0 failed", out)
        with open(os.path.join(d, "test_client.lua"), "w") as f:
            f.write('local ct = ...\nct.test("bad", { clients = { "retail" } }, function() end)\n')
        code, out, _ = self.run_test(a, "--tests", d, "--client", "era")
        self.assertEqual(code, 1, out)
        self.assertIn('clients is a list of "era" and "forever"', out)

    def outside(self, files, name=None):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        if name:
            d = os.path.join(d, name); os.makedirs(d)
        for n, text in files.items():
            p = os.path.join(d, n)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            if text is None:
                os.makedirs(p)
            else:
                with open(p, "w") as f: f.write(text)
        return d

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_relative_tests_folder_runs_requires_its_helpers_and_shows_paths_from_here(self):
        a = self.folder()
        d = self.outside({"test_helper.lua": "-- registers through the helper: ct.test\nrequire(\"reg\")(...)\n",
                          "reg.lua": 'return function(ct) ct.test("from the helper", function(ctx) ctx.ok(ctx.ns, "ns") end) end\n'})
        rel = os.path.relpath(d)
        code, out, err = self.run_test(a, "--tests", rel, "--client", "era")
        self.assertEqual(code, 0, out + err)
        self.assertIn("ok    era      %s  from the helper\n" % os.path.relpath(os.path.join(os.path.realpath(d), "test_helper.lua")), out,
                      "a relative --tests is read from here, require finds its helpers, and the path is shown from here")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_only_the_word_ct_test_makes_a_ct_file_and_skipped_files_come_last(self):
        a = self.folder()
        files = {"test_ct.lua": 'local ct = ...\nct.test("runs", function() end)\n', "merchant_test.lua": "subject.test()\nprint('other runner')\n",
                 "dir_test.lua": None}
        files.update({"test_other%d.lua" % i: "-- for another runner\n" for i in range(6)})
        d = self.outside(files, "t[1]")
        code, out, err = self.run_test(a, "--tests", d, "--client", "era")
        self.assertEqual(code, 0, out + err)
        self.assertNotIn("other runner", out, "subject.test is not ct.test, so that file is not run")
        self.assertIn("skipped 7 file(s) that do not call ct.test: ", out)
        self.assertIn(", ...\n", out, "more than 5 skipped files are cut short")
        self.assertLess(out.index("era: Globals"), out.index("skipped 7"), "the skipped list comes after the nil-read report")
        self.assertNotIn("dir_test.lua", out, "a folder is not a test file")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_clients_with_a_gap_fail_and_no_test_for_the_client_exits_2(self):
        a = self.folder()
        d = self.outside({"test_gap.lua": 'local ct = ...\nct.test("gap", { clients = { nil, "era" } }, function() end)\n'})
        code, out, _ = self.run_test(a, "--tests", d, "--client", "era")
        self.assertEqual(code, 1, out)
        self.assertIn('clients is a list of "era" and "forever"', out)
        d = self.outside({"test_f.lua": 'local ct = ...\nct.test("forever one", { clients = { "forever" } }, function() end)\nct.test("forever two", { clients = { "forever" } }, function() end)\n'})
        code, out, err = self.run_test(a, "--tests", d, "--client", "era")
        self.assertEqual(code, 2, out + err)
        self.assertIn("no test runs on era: every test has clients without it", err)
        code, out, err = self.run_test(a, "--tests", d, "--client", "era", "--name", "two")
        self.assertEqual(code, 2, out + err)
        self.assertIn("every test that matches 'two' has clients without it", err)
        code, out, err = self.run_test(a, "--tests", d, "--name", "two")
        self.assertEqual(code, 0, out + err)
        self.assertEqual([l.split()[1] for l in out.splitlines() if l.startswith("ok")], ["forever"], "--name and clients narrow together")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_failing_test_names_the_difference_and_exits_1(self):
        code, out, _ = self.run_test(self.folder({"tests/test_fail.lua": 'local ct = ...\nct.test("counts twice", function(ctx) ctx.fire("BAG_UPDATE", 0); ctx.eq(ctx.ns.count, 2, "count") end)\n'}, bare=True), "--client", "era")
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL  era      tests/test_fail.lua  counts twice: ", out)
        self.assertIn("count: expected 2, got 1", out)
        self.assertNotIn(" forever ", out, "--client era runs one client")
        self.assertIn("test: 0 passed, 1 failed", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_file_that_cannot_run_fails_alone(self):
        code, out, _ = self.run_test(self.folder({
            "tests/test_a_raises.lua": 'local ct = ...\nerror("setup broke")\nct.test("never", function() end)\n',
            "tests/test_b_empty.lua": 'local ct = ...\nif false then ct.test("never", function() end) end\n',
            "tests/test_c_option.lua": 'local ct = ...\nct.test("x", { mock = {} }, function() end)\n',
            "tests/test_d_order.lua": 'local ct = ...\nct.test("y", { checkThat = "sometimes" }, function() end)\n',
            "tests/test_e_fine.lua": 'local ct = ...\nct.test("fine", function(ctx) ctx.ok(ctx.ns, "ns") end)\n'}, bare=True), "--client", "forever")
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL  forever  tests/test_a_raises.lua: the test file raised", out); self.assertIn("setup broke", out)
        self.assertIn("tests/test_b_empty.lua: the test file registers no test (ct.test)", out)
        self.assertIn("unknown option mock (mocks, savedVariables, checkThat, clients, uncachedItems, character, perCharacter, level, state, failOnError, predicts, delayedServer, scenario, savedVariablesFile, server, secrets, clientState or optionalDeps)", out)
        self.assertIn('checkThat is "early", "late", "missing", "installed" or { api = n }, got sometimes', out)
        self.assertIn("test: 1 passed, 4 failed", out, "the other files still ran")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_check_that_api_n_leaves_out_the_newer_functions(self):
        # #339: an addon tests its guard for a function an older CheckThat lacks. The fixture asks for OnRun before it hooks in,
        # and calls Commands without a guard, so api 2 finds it "too old" and api 3 shows the missing guard.
        body = '''local ct = ...
ct.test("api 2", { checkThat = { api = 2 } }, function(ctx)
    ctx.eq(CheckThat.API_VERSION, 2, "API_VERSION"); ctx.ok(CheckThat.Entry and CheckThat.Report, "Entry and Report")
    ctx.eq(CheckThat.OnRun, nil, "OnRun"); ctx.eq(CheckThat.ActiveRun, nil, "ActiveRun"); ctx.eq(CheckThat.Commands, nil, "Commands")
    ctx.eq(ctx.ns.ct.api, "too old", "the addon's own check")
end)
ct.test("api 3", { checkThat = { api = 3 } }, function(ctx) end)
ct.test("api 4", { checkThat = { api = 4 } }, function(ctx)
    ctx.eq(CheckThat.API_VERSION, 4, "API_VERSION"); ctx.eq(ctx.ns.ct.commands, true, "Commands")
end)
ct.test("api 99, above CheckThat", { checkThat = { api = 99 } }, function(ctx) end)
'''
        code, out, _ = self.run_test(self.folder({"tests/test_api.lua": body}, bare=True), "--client", "era", "--name", "api")
        self.assertEqual(code, 1, out)
        self.assertIn("ok    era      tests/test_api.lua  api 2", out)
        self.assertIn("ok    era      tests/test_api.lua  api 4", out)
        self.assertRegex(out, r"FAIL  era      tests/test_api.lua  api 3: .*Commands", "the unguarded Commands call fails at api 3")
        self.assertIn("checkThat = { api = 99 }: CheckThat's API goes up to 5", out)
        bad = 'local ct = ...\nct.test("x", { checkThat = { api = 0 } }, function() end)\nct.test("y", { checkThat = { level = 3 } }, function() end)\n'
        code, out, _ = self.run_test(self.folder({"tests/test_bad.lua": bad}), "--client", "era", "--name", "x")
        self.assertEqual(code, 1, out)
        self.assertIn("checkThat = { api = n } takes only api, a whole number from 1", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_check_that_installed_loads_the_whole_addon(self):
        # A pack of addons is tested with the real CheckThat beside it: its command, its window and its saved variables.
        with tempfile.TemporaryDirectory() as tmp:
            shutil.copytree(os.path.join(ROOT, "CheckThat"), os.path.join(tmp, "CheckThat"))
            for name, deps in (("Pack", "## OptionalDeps: CheckThat\n"), ("Alone", "")):
                folder = Path(tmp, name); (folder / "tests").mkdir(parents=True)
                (folder / f"{name}_Vanilla.toc").write_text(f"## Interface: 11509\n## Title: {name}\n{deps}Main.lua\n", encoding="utf-8")
                (folder / "Main.lua").write_text("local _, ns = ...\nns.early = CheckThat\n", encoding="utf-8")
            Path(tmp, "Pack", "tests", "test_pack.lua").write_text('''local ct = ...
ct.test("the whole addon", { checkThat = "installed", savedVariables = { CheckThatDB = { global = { runLimit = 7 } } } }, function(ctx)
    ctx.ok(ctx.ns.early and ctx.ns.early == CheckThat, "loaded before the addon, as OptionalDeps asks")
    ctx.ok(CheckThat.API_VERSION, "the API"); ctx.ok(C_AddOns.IsAddOnLoaded("CheckThat"), "in the addon list")
    ctx.ok(LibStub("LibThatThat-1.0", true), "its libraries")
    ctx.slash("/ct"); ctx.ok(CheckThatCard:IsVisible(), "its window")
    ctx.eq(CheckThatDB.global.runLimit, 7, "its saved variables")
    ctx.reload(); ctx.eq(CheckThatDB.global.runLimit, 7, "after a reload")
end)
ct.test("ctx.run says where runs start", { checkThat = "installed" }, function(ctx) ctx.run("start") end)
ct.test("the stand-in stays the default", function(ctx)
    ctx.ok(ctx.ns.early, "there before the addon"); ctx.eq(CheckThatDB, nil, "only its API, not the addon")
end)
''', encoding="utf-8")
            Path(tmp, "Alone", "tests", "test_alone.lua").write_text('local ct = ...\nct.test("x", { checkThat = "installed" }, function() end)\n', encoding="utf-8")
            code, out, _ = self.run_test(os.path.join(tmp, "Pack"), "--client", "era")
            self.assertEqual(code, 1, out)
            self.assertIn("ok    era      tests/test_pack.lua  the whole addon", out)
            self.assertIn("ok    era      tests/test_pack.lua  the stand-in stays the default", out)
            self.assertRegex(out, r"FAIL  era      tests/test_pack.lua  ctx.run says where runs start: .*start a run in CheckThat itself")
            code, out, _ = self.run_test(os.path.join(tmp, "Alone"), "--client", "era")
            self.assertEqual(code, 1, out)
            self.assertIn('checkThat = "installed" needs CheckThat on the Dependencies or OptionalDeps line of the TOC', out)
            # A CheckThat that breaks while it loads fails the test, also one that guards its calls.
            Path(tmp, "CheckThat", "Core", "Init.lua").write_text('error("broken copy")\n', encoding="utf-8")
            Path(tmp, "Pack", "tests", "test_pack.lua").write_text('local ct = ...\nct.test("guarded", { checkThat = "installed" }, function() if CheckThat then CheckThat.Report("a", "b", 1) end end)\n', encoding="utf-8")
            code, out, _ = self.run_test(os.path.join(tmp, "Pack"), "--client", "era")
            self.assertEqual(code, 1, out)
            self.assertIn("CheckThat did not start", out); self.assertIn("broken copy", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_the_level_7_options_reach_the_fake_client(self):
        code, out, _ = self.run_test(self.folder({"tests/test_l7.lua":
            'local ct = ...\nct.test("level 7 options", { uncachedItems = { 6948 }, character = { name = "Main", realm = "Far" } }, function(ctx)\n'
            '    ctx.eq(UnitName("player"), "Main", "name"); ctx.eq(GetRealmName(), "Far", "realm")\n'
            '    ctx.eq(C_Item.IsItemDataCachedByID(6948), false, "uncached"); ctx.advance(0)\n'
            '    print("hi"); local said = ctx.said(); ctx.eq(said[#said], "hi", "chat")\nend)\n'}, bare=True), "--name", "level 7 options")
        self.assertEqual(code, 0, out)
        self.assertIn("test: 2 passed, 0 failed", out, "both clients")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_ctx_mock_changes_a_mocks_answers_while_the_test_runs(self):
        code, out, _ = self.run_test(self.folder({"tests/test_mock.lua":
            'local ct = ...\nct.test("money drops", { mocks = { GetMoney = { returns = { 1000000 } } } }, function(ctx)\n'
            '    ctx.eq(ctx.ns.Money(), 1000000, "before")\n'
            '    ctx.mock("GetMoney", { returns = { 990000 } }); ctx.fire("PLAYER_MONEY")\n'
            '    ctx.eq(ctx.ns.Money(), 990000, "after"); ctx.eq(ctx.mockCalls("GetMoney"), 2, "calls")\nend)\n'
            'ct.test("off the list", function(ctx) ctx.mock("CreateFrame", { returns = {} }) end)\n'}, bare=True))
        self.assertEqual(code, 1, out)
        self.assertIn("ok    era      tests/test_mock.lua  money drops", out)
        self.assertIn("ok    forever  tests/test_mock.lua  money drops", out)
        self.assertIn("off the list: ", out); self.assertIn("ctx.mock: mock CreateFrame is not on the allow list", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_load_failure_and_a_test_files_own_nil_reads(self):
        code, out, _ = self.run_test(self.folder({"tests/test_load.lua":
            'local ct = ...\nlocal x = NotAGlobalAnywhere\n'
            'ct.test("reads", function(ctx) ctx.ok(NotAGlobalEither == nil) end)\n'
            'ct.test("absent mock", { mocks = { NoSuchGameCall = { returns = { 1 } } } }, function() end)\n'}, bare=True), "--client", "era")
        self.assertEqual(code, 1, out)
        self.assertIn("absent mock: the addon did not load: mock NoSuchGameCall", out)
        self.assertNotIn("NotAGlobal", out, "a test file's nil reads are not the addon's")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_one_toc_for_both_clients_runs_each_client_and_what_a_file_writes_is_shown(self):
        f = self.folder({"tests/test_where.lua": 'local ct = ...\nprint("loading")\nct.test("where", function(ctx) io.write(ctx.client, " ", select(4, GetBuildInfo()), "\\n") end)\n'}, bare=True)
        for n in ("TestedAddon_Vanilla.toc", "TestedAddon_Camelot.toc"):
            os.remove(os.path.join(f, n))
        with open(os.path.join(f, "TestedAddon.toc"), "w") as t: t.write("## Interface: 11509, 16001\n## SavedVariables: TestedAddonDB\nCore.lua\n")
        code, out, _ = self.run_test(f, "--name", "where")
        self.assertEqual(code, 0, out)
        self.assertIn("      | era 11509", out); self.assertIn("      | forever 16001", out)
        self.assertIn("      | loading", out, "a test file's own output is shown, and does not break the result")
        self.assertIn("forever: Globals read as nil in this run (interface 16001)", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_checkout_folder_loads_the_addon_under_its_own_name(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        repo = os.path.join(d, "my-repo")
        shutil.copytree(os.path.join(ROOT, "tests", "fixtures", "TestedAddon"), repo)
        code, out, _ = self.run_test(repo, "--client", "era", "--name", "saved count")   # the full fixture on both clients runs in test_each_test_runs_once_for_each_client
        self.assertEqual(code, 0, out); self.assertIn("test: 1 passed, 0 failed", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_helpers_load_from_the_tests_folder_and_their_nil_reads_are_not_the_addons(self):
        code, out, _ = self.run_test(self.folder({
            "tests/helper.lua": "local M = {}\nfunction M.read() return HelperUndefinedGlobal end\nreturn M\n",
            "tests/test_help.lua": 'local ct = ...\nlocal helper = require("helper")\nlocal again = dofile("tests/helper.lua")\n'
                                   'ct.test("help", function(ctx) ctx.eq(helper.read(), nil); ctx.eq(again.read(), nil) end)\n'}, bare=True), "--client", "era", "--name", "help")
        self.assertEqual(code, 0, out)
        self.assertNotIn("HelperUndefinedGlobal", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_the_time_limit_is_for_one_test_and_not_for_the_file(self):
        # 6 tests of 1 s with a limit of 4 s, in copies and in one process. A test that never ends fails by name.
        busy = "local function work() local t = os.clock(); while os.clock() - t < 1 do end end\n"
        many = "local ct = ...\n" + busy + "for i = 1, 6 do ct.test('work ' .. i, work) end\n"
        loop = many + "ct.test('endless++', function() while true do end end)\nct.test('after', function() end)\n"
        # "": a copy of a prepared client for each test, and with a coroutine in the file all tests in one copy.
        for fork, top in (("0", ""), ("1", ""), ("", ""), ("", "local co = coroutine.create(work)\nct.test('work 0', function() return co end)\n")) if FORKS else (("0", ""),):
            many, loop = (text.replace("for i = 1, 6", top + "for i = 1, 6") for text in (many, loop))
            with self.subTest(fork=fork, top=top), unittest.mock.patch.dict(os.environ, CT_FORK=fork, CT_TEST_TIMEOUT="4"):
                code, out, _ = self.run_test(self.folder({"tests/test_many.lua": many}, bare=True), "--client", "era", "--name", "work")
                self.assertEqual(code, 0, out)
                self.assertNotIn("ran longer", out)
                code, out, _ = self.run_test(self.folder({"tests/test_many.lua": loop}, bare=True), "--client", "era", "--name", "")
                self.assertNotEqual(code, 0, out)
                self.assertIn("ran longer than 4 seconds, so it was stopped", out)
                if fork == "0": self.assertIn('in the test "endless++"', out)
                else: self.assertIn("ok    era      tests/test_many.lua  after", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_test_that_never_ends_is_stopped_and_no_load_gives_no_report(self):
        with unittest.mock.patch.object(ct, "TEST_TIMEOUT", 2), unittest.mock.patch.dict(os.environ):
            os.environ.pop("CT_TEST_TIMEOUT", None)
            code, out, _ = self.run_test(self.folder({"tests/test_loop.lua": 'local ct = ...\nct.test("loop", function() while true do end end)\n'}, bare=True), "--client", "era", "--name", "loop")
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL  era      tests/test_loop.lua: ran longer than 2 seconds, so it was stopped", out)
        loop = self.folder({"tests/test_loop.lua": 'local ct = ...\nct.test("loop", function() while true do end end)\n'}, bare=True)
        with unittest.mock.patch.dict(os.environ, CT_TEST_TIMEOUT="1"):
            self.assertIn("ran longer than 1 seconds, so it was stopped", self.run_test(loop, "--client", "era")[1])
        with unittest.mock.patch.dict(os.environ, CT_TEST_TIMEOUT="0"):
            code, _, err = self.run_test(loop, "--client", "era")
        self.assertNotEqual(code, 0); self.assertIn("CT_TEST_TIMEOUT must be a whole number of seconds from 1 to 99999 (it is 0)", err)
        code, out, _ = self.run_test(self.folder({"tests/test_a.lua": 'error("broke")\n'}, bare=True), "--client", "era", "--name", "nothing here")
        self.assertNotIn("interface None", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_name_narrows_and_a_name_that_matches_nothing_is_an_error(self):
        code, out, _ = self.run_test(self.folder(), "--client", "era", "--name", "saved count")
        self.assertEqual(code, 0, out); self.assertIn("test: 1 passed, 0 failed", out)
        code, out, err = self.run_test(self.folder(), "--client", "era", "--name", "no such test")
        self.assertEqual(code, 2); self.assertIn("no test matches 'no such test'", err)

    def test_a_folder_without_tocs_tests_or_the_client_is_an_error(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        code, _, err = self.run_test(d)
        self.assertEqual(code, 2); self.assertIn("has no .toc file", err)
        f = self.folder(); shutil.rmtree(os.path.join(f, "tests"))
        code, _, err = self.run_test(f)
        self.assertEqual(code, 2); self.assertIn("has no test_*.lua or *_test.lua", err)
        f = self.folder(); os.remove(os.path.join(f, "TestedAddon_Camelot.toc"))
        code, _, err = self.run_test(f, "--client", "forever")
        self.assertEqual(code, 2); self.assertIn("has no TOC for forever (its TOCs are for era)", err)

    def test_the_file_with_the_most_tests_starts_first_and_the_report_keeps_its_order(self):
        """#1265. A stand-in for the Lua process. The order in which the workers get the jobs is checked, not the clock."""
        import threading
        from concurrent.futures import ThreadPoolExecutor
        submitted = []
        class Pool(ThreadPoolExecutor):
            def submit(self, fn, *args):
                submitted.append((os.path.basename(args[2]), args[1], args[0]))
                return super().submit(fn, *args)
        def body(tests): return "local ct = ...\n" + "".join("ct.test('t%d', function() end)\n" % i for i in range(tests))
        started, ended, running = [], [], threading.Event()
        def fake(cmd, cwd=None, timeout=None, **_):
            with open(cmd[1], encoding="utf-8") as f: job = json.load(f)
            name = os.path.basename(job["file"])
            started.append((name, job["client"]))
            if name == "test_stop.lua":
                running.wait(10)
                raise KeyboardInterrupt
            if name == "test_writes_late.lua":
                running.set()
                time.sleep(.3)
            if name == "test_slow.lua": raise subprocess.TimeoutExpired(cmd, timeout)
            fails = name == "test_fails.lua"
            with open(job["out"], "w", encoding="utf-8") as f:
                json.dump({"format": 1, "tests": [{"name": "t", "ok": not fails, "detail": "broken" if fails else ""}], "nilReads": []}, f)
            ended.append((name, job["client"]))
            return subprocess.CompletedProcess(cmd, int(fails), "", "")
        def run(sizes, **options):
            started.clear(); submitted.clear(); ended.clear()
            files = {"tests/test_%s.lua" % n: body(k) for n, k in sizes.items()}
            files["tests/test_other_runner.lua"] = "print('no ct test')\n"
            with unittest.mock.patch.object(ct, "run_luajit", fake), unittest.mock.patch.object(ct, "prepare_surfaces", return_value=None), \
                    unittest.mock.patch("concurrent.futures.ThreadPoolExecutor", Pool):
                return ct.addon_tests(self.folder(files, bare=True), **options)
        for sizes, first in (({"a": 1, "b": 2, "fails": 1, "slow": 1, "z": 9}, "test_z.lua"), ({"a": 9, "b": 2, "fails": 1, "slow": 1, "z": 1}, "test_a.lua")):
            with self.subTest(first=first):
                paths = [os.path.join("tests", "test_%s.lua" % n) for n in sorted(sizes)]
                parallel = run(sizes, jobs=2)
                order = [first, "test_b.lua"] + [os.path.basename(p) for p in paths if os.path.basename(p) not in (first, "test_b.lua")]
                self.assertEqual(submitted, [(n, cl, 2 * paths.index(os.path.join("tests", n)) + i) for n in order for i, cl in enumerate(("era", "forever"))])
                self.assertEqual(sorted(started), sorted(s[:2] for s in submitted))
                self.assertEqual([(r["client"], r["file"]) for r in parallel["results"]], [(cl, p) for cl in ("era", "forever") for p in paths])
                self.assertEqual(parallel["skipped"], [os.path.join("tests", "test_other_runner.lua")])
                serial = run(sizes, jobs=1)
                self.assertEqual(started, [(os.path.basename(p), cl) for cl in ("era", "forever") for p in paths])
                self.assertEqual(serial["results"], parallel["results"])
                run(sizes, jobs=2, fail_fast=True)
                self.assertEqual(started, [(n, "era") for n in ("test_a.lua", "test_b.lua", "test_fails.lua")])
        # An interruption waits for the jobs that run: their folder is removed next (#1281).
        with self.assertRaises(KeyboardInterrupt):
            run({"stop": 5, "writes_late": 1}, jobs=3)
        self.assertIn(("test_writes_late.lua", "era"), started)
        self.assertEqual(sorted(ended), sorted(s for s in started if s[0] != "test_stop.lua"))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_parallel_jobs_fail_fast_and_formats(self):
        f = self.folder({
            "tests/test_a.lua": 'local ct = ...\nct.test("alpha", function(ctx) ctx.eq(1, 1) end)\n',
            "tests/test_b.lua": 'local ct = ...\nct.test("beta", function(ctx) ctx.eq(2, 2) end)\n',
        }, bare=True)
        # Parallel execution preserves deterministic era-then-forever, a-then-b order
        code, out, err = self.run_test(f, "--jobs", "2", "--format", "json")
        self.assertEqual(code, 0, err + out)
        doc = json.loads(out)
        self.assertEqual(doc["format"], 1)
        self.assertTrue(doc["ok"])
        self.assertEqual(doc["passed"], 4)
        self.assertEqual(doc["failed"], 0)
        self.assertEqual([(t["client"], t["name"]) for t in doc["tests"]],
                         [("era", "alpha"), ("era", "beta"), ("forever", "alpha"), ("forever", "beta")])
        self.assertIn("era", doc["builds"])
        self.assertIn("forever", doc["builds"])

        # Invalid --jobs exits 2
        code, _, err = self.run_test(f, "--jobs", "0")
        self.assertEqual(code, 2); self.assertIn("--jobs", err)

        # JUnit XML output to -o file
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        xml_path = os.path.join(d, "test.xml")
        code, out, err = self.run_test(f, "--client", "era", "--format", "junit", "-o", xml_path)
        self.assertEqual(code, 0, err + out)
        self.assertEqual(out, "")
        with open(xml_path, encoding="utf-8") as xf:
            xml_text = xf.read()
        self.assertIn('<testsuite name="ct test" tests="2" failures="0"', xml_text)
        self.assertIn('name="alpha"', xml_text)

        # --fail-fast stops after first failing file
        ff = self.folder({
            "tests/test_a.lua": 'local ct = ...\nct.test("first fails", function(ctx) ctx.eq(1, 2) end)\n',
            "tests/test_b.lua": 'local ct = ...\nct.test("second skipped", function(ctx) ctx.eq(1, 1) end)\n',
        }, bare=True)
        code, out, _ = self.run_test(ff, "--client", "era", "--fail-fast")
        self.assertEqual(code, 1, out)
        self.assertIn("first fails", out)
        self.assertNotIn("second skipped", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_verification_rejects_silent_blocked_actions(self):
        folder = self.folder({"Core.lua": """
local _, ns = ...
function ns.update()
    EditMacro(1, nil, nil, "modified")
end
function ns.move()
    SetMoveEnabled(true)
end
""", "tests/test_actions.lua": """
local ct = ...
local function combat(ctx)
    ctx.character({ macros = {{ name = "Example", body = "original" }} })
    ctx.combat(true)
end
ct.test("early", { failOnError = false }, function(ctx)
    combat(ctx)
    ctx.ns.update()
    ctx.eq(GetMacroBody(1), "original")
    ctx.combat(false)
    ctx.reload()
end)
ct.test("protected", function(ctx)
    ctx.ns.move()
end)
ct.test("deferred", function(ctx)
    combat(ctx)
    ctx.combat(false)
    ctx.ns.update()
    ctx.eq(GetMacroBody(1), "modified")
    ctx.reload()
end)
"""}, bare=True)
        ordinary = ct.addon_tests(folder, fail_on_error=True)
        self.assertTrue(all(r["ok"] for r in ordinary["results"]), ordinary["results"])
        confidence = ct.confidence_report(ordinary)
        for client in ct.CLIENT_ALIAS:
            self.assertEqual(confidence[client]["level"], "LOW", client)
            self.assertTrue(any("early: 1 blocked combat" in w for w in ordinary["warnings"][client]))
        forced = ct.addon_tests(folder, force_errors=True)
        for client in ct.CLIENT_ALIAS:
            rows = {r["name"]: r for r in forced["results"] if r["client"] == client}
            self.assertTrue(rows["deferred"]["ok"], rows)
            for name, reason in (("early", "blocked combat action(s), first: EditMacro"),
                                 ("protected", "blocked protected action(s), first: SetMoveEnabled")):
                with self.subTest(client=client, case=name):
                    self.assertFalse(rows[name]["ok"], rows)
                    self.assertIn(reason, rows[name]["detail"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_frozen_assignments_in_addon_files(self):
        folder = self.folder({
            "Core.lua": """
local _, ns = ...
local original = { false, 2, x = 1, nested = {} }
ns.t = table.freeze(original)
assert(ns.t == original)
local sink = {}
ns.delegated = table.freeze(setmetatable({x=1}, {__newindex=sink}))
ns.sink = sink
""",
            "Writes.lua": """
local name, ns = ...
assert(name == "TestedAddon")
local __ctWrite = "unchanged"
local function replace(t)
    t.x = 2
end
function ns.check()
    local a = ns.t
    local b = {a}
    local function rejects(fn)
        local ok, err = pcall(fn)
        assert(not ok and tostring(err):find("frozen"), tostring(err))
    end
    rejects(function() replace(a) end)
    rejects(function() ns.t.x = nil end)
    rejects(function() a[1] = false end)
    rejects(function() b[1].x = 2 end)
    rejects(function() a.x, a[2] = 2, 3 end)
    rejects(function() ns.delegated.x = 4 end)
    ns.delegated.extra = 5
    assert(ns.sink.extra == 5 and ns.delegated.x == 1)
    local called = 0
    local function tick() called = called + 1; return called end
    rejects(function() a[tick()] = tick() end)
    assert(called == 2)
    assert(getmetatable(a) == nil and #a == 2 and rawget(a, 1) == false and a.x == 1)
    local count = 0
    for k in pairs(a) do count = count + 1 end
    assert(count == 4 and next(a))
    local t = {a.x, label = [=[a.x = "ignore"]=], [a.x + 1] = 10}
    -- a.x = 6
    assert(t[1] == 1 and t[2] == 10 and __ctWrite == "unchanged")
    t.x = a.x == 1
    a.nested.x = 7
    assert(t.x and a.nested.x == 7)
end
""",
            "tests/test_write.lua": """
local ct = ...
ct.test("write", function(ctx)
    ctx.ns.check()
    ctx.reload()
    ctx.ns.check()
end)
""",
        }, bare=True)
        for toc in Path(folder).glob("*.toc"):
            with toc.open("a") as f:
                f.write("\nWrites.lua\n")
        got = ct.addon_tests(folder, jobs=1)
        self.assertEqual(len(got["results"]), 2)
        self.assertTrue(all(r["ok"] for r in got["results"]), got["results"])

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_freezing_client_tables_cannot_poison_reload_or_the_next_test(self):
        folder = self.folder({"Core.lua": """
local _, ns = ...
local globals, spells = _G, C_Spell
ns.ioType = type(io)
function ns.tryFreeze(t) return pcall(table.freeze, t) end
local button = CreateFrame("Button")
local methods = getmetatable(button).__index
ns.shared = {globals, table, string, math, Enum, Enum.ItemQuality, spells, C_AddOns,
             UIParent, getmetatable(UIParent), getmetatable(button), methods}
""", "tests/test_ownership.lua": """
local ct = ...
ct.test("owner", function(ctx)
    for i = 1, 12 do
        local t = ctx.ns.shared[i]
        ctx.eq(type(t), "table")
        local ok = ctx.ns.tryFreeze(t)
        ctx.eq(ok, false)
        ctx.eq(table.isfrozen(t), false)
    end
    local original = C_Spell
    C_Spell = {}
    ctx.eq(ctx.ns.tryFreeze(original), false)
    ctx.eq(ctx.ns.tryFreeze(C_Spell), true)
    C_Spell = original
    ctx.reload()
    ctx.eq(table.isfrozen(C_Spell), false)
    ctx.eq(table.isfrozen(_G), false)
end)
ct.test("next", function(ctx)
    ctx.eq(table.isfrozen(_G), false)
    ctx.eq(type(C_Spell.GetSpellInfo), "function")
    ctx.eq(ctx.ns.ioType, "nil")
end)
"""}, bare=True)
        got = ct.addon_tests(folder, jobs=1)
        self.assertEqual(len(got["results"]), 4)
        self.assertTrue(all(row["ok"] for row in got["results"]), got["results"])

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_verification_checks_table_integrity_across_loads(self):
        folder = self.folder({"tests/test_integrity.lua": """
local ct = ...
local function marked(ctx)
    local key = secretwrap(12)
    local t = { visible = key }
    local mark = SetTableSecurityOption or settablesecurity
    mark(t, Enum.TableSecurityOption.DisallowSecretKeys)
    ctx.ns.marked = t
    return t, key
end
ct.test("frozen", { failOnError = false }, function(ctx)
    ctx.ns.t = table.freeze({ value = 1 })
    ctx.ns.t.value = 2
    ctx.reload()
end)
ct.test("secret", function(ctx)
    local t, key = marked(ctx)
    t[key] = false
end)
ct.test("clean", function(ctx)
    marked(ctx)
    ctx.ns.t = table.freeze({ nested = {} })
    ctx.ns.t.nested.value = 1
    ctx.reload()
end)
"""}, bare=True)
        ordinary = ct.addon_tests(folder, fail_on_error=True)
        self.assertTrue(all(r["ok"] for r in ordinary["results"]), ordinary["results"])
        confidence = ct.confidence_report(ordinary)
        for client in ct.CLIENT_ALIAS:
            self.assertEqual(confidence[client]["level"], "LOW", client)
            self.assertTrue(any("frozen: frozen table" in w for w in ordinary["warnings"][client]))
        forced = ct.addon_tests(folder, force_errors=True)
        for client in ct.CLIENT_ALIAS:
            rows = {r["name"]: r for r in forced["results"] if r["client"] == client}
            self.assertTrue(rows["clean"]["ok"], rows)
            for name, reason in (("frozen", "frozen table"), ("secret", "secret key")):
                with self.subTest(client=client, case=name):
                    self.assertFalse(rows[name]["ok"], rows)
                    self.assertIn(reason, rows[name]["detail"])

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_verification_catches_secure_callback_errors_before_reload(self):
        folder = self.folder({"tests/test_background.lua": """
local ct = ...
ct.test("background", { failOnError = false }, function(ctx)
    local caught
    seterrorhandler(function(message) caught = message end)
    C_Timer.After(0, function()
        securecallfunction(function() error("background callback failed", 0) end)
    end)
    ctx.advance(.1)
    ctx.eq(caught, "background callback failed")
    ctx.reload()
end)
ct.test("clean", function(ctx)
    seterrorhandler(function() end)
    ctx.eq(securecallfunction(function() return 42 end), 42)
end)
"""}, bare=True)
        ordinary = ct.addon_tests(folder, fail_on_error=True)
        self.assertTrue(all(r["ok"] for r in ordinary["results"]), ordinary["results"])
        forced = ct.addon_tests(folder, force_errors=True)
        for client in ct.CLIENT_ALIAS:
            rows = {r["name"]: r for r in forced["results"] if r["client"] == client}
            self.assertTrue(rows["clean"]["ok"], rows)
            self.assertFalse(rows["background"]["ok"], rows)
            self.assertIn("background callback failed", rows["background"]["detail"])

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_strict_and_fail_on_error(self):
        # Error reaching the error handler passes by default, fails with failOnError or --strict, and opts out with failOnError = false
        f = self.folder({
            "tests/test_err.lua": 'local ct = ...\n'
                                  'ct.test("soft error", function() pcall(geterrorhandler(), "soft boom") end)\n'
                                  'ct.test("opt in fail", { failOnError = true }, function() pcall(geterrorhandler(), "opt boom") end)\n'
                                  'ct.test("opt out ok", { failOnError = false }, function() pcall(geterrorhandler(), "expected boom") end)\n',
        }, bare=True)
        code, out, _ = self.run_test(f, "--client", "era", "--name", "soft error")
        self.assertEqual(code, 0, out)
        code, out, _ = self.run_test(f, "--client", "era", "--name", "opt in fail")
        self.assertEqual(code, 1, out); self.assertIn("opt boom", out)
        # failOnError = false opts out under --strict
        code, out, _ = self.run_test(f, "--client", "era", "--name", "opt out ok", "--strict")
        self.assertEqual(code, 0, out)
        # Under --strict, a handled error that fails the test is not double-counted in strictFailures or JUnit
        code, out, _ = self.run_test(f, "--client", "era", "--name", "soft error", "--strict", "--format", "json")
        self.assertEqual(code, 1, out)
        doc = json.loads(out)
        self.assertFalse(doc["ok"])
        self.assertTrue(doc["strict"])
        self.assertEqual(doc["failed"], 1)
        self.assertIn("soft boom", doc["tests"][0]["detail"])
        self.assertEqual(doc["strictFailures"], [], "already failed the test, not double-counted")
        code, out, _ = self.run_test(f, "--client", "era", "--name", "soft error", "--strict", "--format", "junit")
        self.assertEqual(code, 1, out)
        from xml.etree import ElementTree as ET
        root = ET.fromstring(out)
        self.assertEqual(root.attrib["tests"], "1")
        self.assertEqual(root.attrib["failures"], "1")
        # Invalid failOnError type fails the file
        f_bad = self.folder({
            "tests/test_bad_foe.lua": 'local ct = ...\nct.test("bad", { failOnError = "yes" }, function() end)\n',
        }, bare=True)
        code, out, _ = self.run_test(f_bad, "--client", "era")
        self.assertEqual(code, 1, out); self.assertIn("failOnError is true or false", out)

        # strict_test_failures catches unhandled handledErrors, unmodeled stubs (not typed defaults), Present-in-census nil reads,
        # and warns when no single manifest matches for nil reads
        fake_got = {
            "builds": {"era": "1.15.9.71313"},
            "handledErrors": {"era": [{"message": "unfailed boom", "stack": ""}, {"message": "already failed", "stack": "", "failedTest": True}]},
            "emptyCalls": {"era": [
                {"name": "C_SomeStub.Foo", "count": 2},
                {"name": "C_Typed.Bar", "count": 1, "defaulted": True},
            ]},
            "nilReads": {"era": (11509, {"RealCensusGlobal", "AddonFeatureFlag"})},
        }
        manifests = [{"interface": 11509, "build": "1.15.9.71313", "globals": {"RealCensusGlobal"}, "insecure": {}}]
        sf = ct.strict_test_failures(fake_got, manifests)
        self.assertEqual(len(sf), 3, sf)
        self.assertTrue(any("unfailed boom" in s for s in sf), sf)
        self.assertFalse(any("already failed" in s for s in sf), sf)
        self.assertTrue(any("C_SomeStub.Foo" in s for s in sf), sf)
        self.assertTrue(any("RealCensusGlobal" in s for s in sf), sf)
        self.assertFalse(any("C_Typed.Bar" in s for s in sf), sf)
        self.assertFalse(any("AddonFeatureFlag" in s for s in sf), sf)

        # L1: no single manifest emits a warning on strict_test_failures
        no_match = {"builds": {}, "handledErrors": {}, "emptyCalls": {}, "nilReads": {"era": (99999, {"SomeGlobal"})}}
        sf_none = ct.strict_test_failures(no_match, manifests)
        self.assertEqual(sf_none, [])
        self.assertTrue(any("skipped nil-read check" in w for w in no_match.get("warnings", {}).get("era", [])))

        # L2: test_junit strips XML-illegal control chars and preserves printed outputs; test_json preserves outputs
        ctrl_got = {
            "results": [{"client": "era", "file": "tests/t.lua", "name": "ctrl\x00\x07\x1bname", "ok": False, "detail": "bad\x08char"}],
            "outputs": {("era", "tests/t.lua"): "printed\x00line\n"},
            "builds": {"era": "1.15.9.71313"},
            "clients": ["era"],
        }
        xml = ct.test_junit(ctrl_got, strict_failures=["strict\x07msg"])
        from xml.dom import minidom
        dom = minidom.parseString(xml)
        sys_out = dom.getElementsByTagName("system-out")
        self.assertEqual(len(sys_out), 1)
        self.assertIn("printedline", sys_out[0].firstChild.nodeValue)
        jdoc = ct.test_json(ctrl_got)
        self.assertEqual(jdoc["outputs"], {"era:tests/t.lua": "printed\x00line\n"})

        # L4: merge_empty_calls keeps defaulted False if ANY call was unmodeled, regardless of order
        m1 = ct.merge_empty_calls([{"name": "Foo", "count": 1, "defaulted": True}], [{"name": "Foo", "count": 2}])
        self.assertFalse(m1[0].get("defaulted"), m1)
        self.assertEqual(m1[0]["count"], 3)
        m2 = ct.merge_empty_calls([{"name": "Foo", "count": 2}], [{"name": "Foo", "count": 1, "defaulted": True}])
        self.assertFalse(m2[0].get("defaulted"), m2)
        m3 = ct.merge_empty_calls([{"name": "Foo", "count": 1, "defaulted": True}], [{"name": "Foo", "count": 1, "defaulted": True}])
        self.assertTrue(m3[0].get("defaulted"), m3)

        # L1 + L3: nil_read_report receives known build, and text summary includes strict failure count
        f_nil = self.folder({
            "Addon.lua": "local x = ReloadUI_NotReally\n",
            "tests/test_ok.lua": 'local ct = ...\nct.test("ok", function() local _ = ReloadUI end)\n',
        }, bare=True)
        code, out, _ = self.run_test(f_nil, "--client", "era")
        self.assertEqual(code, 0, out)
        self.assertNotIn("matches multiple builds", out)
        # Call an unmodeled census stub at level 8 so strict_failures is guaranteed non-empty in text mode
        f_strict_sum = self.folder({
            "Core.lua": 'local _, ns = ...\nfunction ns.hitStub() local r = C_Calendar.GetNumDayEvents(0, 1); return r end\n',
            "tests/test_s.lua": 'local ct = ...\nct.test("ok", { level = 8 }, function(ctx) ctx.ns.hitStub() end)\n',
        }, bare=True)
        code, out, _ = self.run_test(f_strict_sum, "--client", "era", "--strict")
        self.assertEqual(code, 1, out)
        self.assertIn("strict: era: unmodeled stub called: C_Calendar.GetNumDayEvents", out)
        self.assertIn("test: 1 passed, 0 failed, 1 strict", out)


class KeepThatPlans(unittest.TestCase):
    def test_the_fixture_plan_validates_and_stays_short(self):
        plan = ct.load_yaml(os.path.join(ROOT, "tests", "fixtures", "keepthat.yaml"))
        self.assertEqual(ct.validate(plan), []); self.assertEqual(ct.warnings(plan), [])
        self.assertLessEqual(sum(len(s["steps"]) for s in plan["sections"]), 8)

    def test_the_plan_of_record_in_the_sibling_repository_validates_when_present(self):
        path = os.path.join(ROOT, "..", "wow-keepthat", "plans", "keepthat.yaml")
        if not os.path.isfile(path):
            self.skipTest("../wow-keepthat is not checked out")
        specs = os.path.join(ROOT, "..", "wow-keepthat", "openspec", "specs")
        names = set(ct.requirement_names(specs)) if os.path.isdir(specs) else None
        self.assertEqual(ct.validate(ct.load_yaml(path), names), [])

class OpenRunPlans(unittest.TestCase):
    PATHS = [os.path.join(ROOT, "plans", "checkthat-openrun.%s.yaml" % r) for r in ("owner", "viewer")]

    def test_plans_validate_and_name_their_partners(self):
        for p in self.PATHS:
            plan = ct.load_yaml(p)
            self.assertEqual(ct.validate(plan), [], p)
            self.assertEqual(ct.warnings(plan), [], p)
        self.assertEqual(PlanSkill.partner_problems(self.PATHS), [])

    def test_every_step_has_one_action_and_no_step_asks_for_another_character(self):
        for p in self.PATHS:
            for sec in ct.load_yaml(p)["sections"]:
                for s in sec["steps"]:
                    self.assertEqual(len(s["action"].get("commands") or []) <= 1, True, s["id"])
                    self.assertNotIn("log in", ct.joined(s["action"].get("text")).lower(), s["id"])


class NativeText(unittest.TestCase):
    def test_markdown_is_converted_to_native_codes_and_rejected_if_left(self):
        p = good()
        st = p["sections"][0]["steps"][1]
        st["action"]["text"] = "Type `/kt log` and press **Pass**."
        st["title"] = "Run `/kt log`"
        self.assertTrue(any("markdown" in e for e in ct.validate(p)))
        ct.nativize(p)
        self.assertEqual(st["action"]["text"], "Type |cff99ccff/kt log|r and press |cffffd100Pass|r.")
        self.assertEqual(st["title"], "Run /kt log")
        self.assertEqual(ct.validate(p), [])

    def test_cleanup_is_shown_text_so_its_markdown_is_converted_too(self):
        p = good()
        st = p["sections"][0]["steps"][1]
        st["cleanup"] = "Type `/kt reset`."
        self.assertEqual(ct.validate(p), [], "a plan that validated before #247 still does")
        self.assertEqual(ct.cleanup_warnings(p), ["a.2: markdown in cleanup: use native color codes (|cffffd100text|r), not backticks or **"])
        ct.nativize(p)
        self.assertEqual(st["cleanup"], "Type |cff99ccff/kt reset|r.", "from-md converts it")
        self.assertEqual(ct.cleanup_warnings(p), [])

    def test_markdown_in_a_category_title_or_intro_is_rejected_and_converted(self):
        p = cats()
        p["categories"][0]["title"] = "The `bank`"
        p["categories"][1]["intro"] = "Open the **bank**."
        self.assertEqual([k for b, k, _ in ct.display_fields(p) if b in p["categories"]], ["title", "title", "intro"])
        self.assertTrue(any(e.startswith("markdown in category one title") for e in ct.validate(p)), ct.validate(p))
        ct.nativize(p)
        self.assertEqual(p["categories"][0]["title"], "The bank", "a title is plain text")
        self.assertEqual(p["categories"][1]["intro"], "Open the |cffffd100bank|r.")
        self.assertEqual(ct.validate(p), [])

    def test_shipped_plans_have_no_markdown(self):
        import glob
        for path in glob.glob(os.path.join(ROOT, "plans", "**", "*.yaml"), recursive=True) + [os.path.join(ROOT, "tests", "fixtures", "keepthat.yaml")]:
            d = ct.load_yaml(path)
            for box, key, _ in ct.display_fields(d):
                for text in ct.lines_of(box[key]):   # action text and expect may be lists
                    self.assertNotRegex(text, r"`|\*\*", path + " " + key)


class SamplePlans(unittest.TestCase):
    def test_sample_plans_stay_short_and_full_plans_stay_valid(self):
        import glob
        for n in ("dontdothat",):
            plan = ct.load_yaml(os.path.join(ROOT, "plans", n + ".yaml"))
            steps = sum(len(s["steps"]) for s in plan["sections"])
            self.assertLessEqual(steps, 8, n)
        # The self-test is the runner's own plan, not an addon sample: it exercises every kind of check.
        plan = ct.load_yaml(os.path.join(ROOT, "plans", "selftest.yaml"))
        self.assertLessEqual(sum(len(s["steps"]) for s in plan["sections"]), 16)
        for path in glob.glob(os.path.join(ROOT, "plans", "full", "*.yaml")):
            plan = ct.load_yaml(path)
            self.assertEqual(ct.validate(plan), [], path)
            self.assertEqual(ct.warnings(plan), [], path)


@unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
class OfflineBlock(unittest.TestCase):
    PLAN = os.path.join(ROOT, "tests", "fixtures", "offline-plan", "plan.yaml")

    def plan(self, mutate=None):
        p = ct.load_yaml(self.PLAN)
        if mutate:
            mutate(p["offline"])
        return p

    def run_plan(self, mutate=None):
        return ct.offline_plan(self.plan(mutate), os.path.dirname(os.path.dirname(self.PLAN)))

    def test_a_matching_block_passes_and_a_wrong_return_fails(self):
        self.assertEqual([i["result"] for i in self.run_plan()], ["pass"] * 5)
        items = self.run_plan(lambda o: o["steps"][0].update(returns=["Wrong"]))
        self.assertEqual([i["result"] for i in items], ["fail", "pass", "pass", "pass", "pass"])
        self.assertEqual(items[0]["label"], "Captured name is mocked")
        self.assertIn("expected [Wrong]", items[0]["why"])

    def test_an_unlisted_mock_stops_the_run_before_load(self):
        items = self.run_plan(lambda o: o["mocks"].update(loadstring={"returns": [1]}))
        self.assertEqual([i["result"] for i in items], ["fail"])
        self.assertIn("loadstring is not on the allow list", items[0]["why"])

    def test_the_block_is_checked_by_the_schema(self):
        self.assertEqual(ct.validate(self.plan()), [])
        self.assertTrue(ct.validate(self.plan(lambda o: o["steps"][0].update(bogus=1))))
        self.assertTrue(ct.validate(self.plan(lambda o: o["steps"].append({"label": "no action"}))))

    def test_predicts_must_name_real_steps(self):
        ok = lambda o: o.update(predicts={self.first_step(): ["offline.1", "offline.5"]})
        self.assertEqual(ct.validate(self.plan(ok)), [])
        errs = ct.validate(self.plan(lambda o: o.update(predicts={self.first_step(): ["offline.9"], "nope": ["offline.1"]})))
        self.assertEqual(len(errs), 2)
        self.assertTrue(any("offline.9 is not a step" in e for e in errs) and any("nope is not a step of the plan" in e for e in errs))
        self.assertTrue(ct.validate(self.plan(lambda o: o.update(predicts={self.first_step(): []}))))
        self.assertTrue(ct.validate(self.plan(lambda o: o.update(predicts={self.first_step(): ["step 1"]}))))

    def first_step(self):
        return ct.load_yaml(self.PLAN)["sections"][0]["steps"][0]["id"]

    def test_the_toc_cannot_leave_the_addons_folder(self):
        with self.assertRaises(ValueError):
            self.run_plan(lambda o: o.update(toc="../../../../../../etc/hosts"))
        with self.assertRaises(ValueError):
            self.run_plan(lambda o: o.update(toc="/etc/hosts"))

    def test_a_toc_that_is_not_there_is_named_before_the_run(self):
        # #338: without the check the runner loads no TOC and blames the saved variables.
        addons = os.path.dirname(os.path.dirname(self.PLAN))
        with self.assertRaises(ValueError) as e:
            self.run_plan(lambda o: o.update(toc="other-folder/MyAddon/MyAddon_Vanilla.toc"))
        self.assertIn("offline.toc other-folder/MyAddon/MyAddon_Vanilla.toc was not found under --addons " + addons, str(e.exception))
        self.assertNotIn("savedVariables", str(e.exception))
        p = self.plan(lambda o: o.update(level=7, tocs={"era": o["toc"], "forever": "other-folder/MyAddon/MyAddon_Camelot.toc"}))
        with self.assertRaises(ValueError) as e:
            ct.offline_plan(p, addons, client="forever")
        self.assertIn("offline.tocs.forever other-folder/MyAddon/MyAddon_Camelot.toc was not found", str(e.exception))

    def test_each_action_takes_only_its_own_fields(self):
        ev = lambda o: o["steps"].append({"event": {"name": "MERCHANT_SHOW"}, "throws": "x"})
        self.assertTrue(ct.validate(self.plan(ev)))
        both = lambda o: o["steps"][0].update(throws="x")      # returns and throws together
        self.assertTrue(ct.validate(self.plan(both)))
        typo = lambda o: o["mocks"]["GetItemInfo"][0].update(retuns=["x"])
        self.assertTrue(ct.validate(self.plan(typo)))

    def test_compile_drops_the_block(self):
        with_block = self.plan()
        without = self.plan(); del without["offline"]
        self.assertEqual(ct.encode(ct.merge_sections(with_block)), ct.encode(ct.merge_sections(without)))
        self.assertNotIn("offline", ct.merge_sections(with_block))

    def test_a_plan_without_a_block_is_an_error(self):
        p = self.plan(); del p["offline"]
        with self.assertRaises(ValueError):
            ct.offline_plan(p, os.path.dirname(os.path.dirname(self.PLAN)))

    def covered(self):
        p = self.plan(); p["sections"][0]["steps"][0]["covers"] = ["First thing works"]
        return p

    def test_a_plan_with_covers_runs_with_the_specs_folder(self):
        specs = os.path.join(ROOT, "tests", "fixtures", "coverage", "openspec", "specs")
        items = ct.offline_plan(self.covered(), os.path.dirname(os.path.dirname(self.PLAN)), ct.plan_requirements(self.covered(), self.PLAN, specs))
        self.assertEqual([i["result"] for i in items], ["pass"] * 5)

    def test_a_plan_with_covers_and_no_specs_folder_exits_2(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "plan.yaml")
            with open(path, "w", encoding="utf-8") as f:
                f.write(json.dumps(self.covered()))
            args = [sys.executable, os.path.join(ROOT, "tools", "ct.py"), "offline", path, "--addons", os.path.dirname(os.path.dirname(self.PLAN))]
            out = subprocess.run(args, capture_output=True, text=True)
            self.assertEqual(out.returncode, 2, out.stderr)
            self.assertIn("covers needs the addon's openspec/specs folder", out.stderr)
            specs = os.path.join(ROOT, "tests", "fixtures", "coverage", "openspec", "specs")
            out = subprocess.run(args + ["--specs", specs], capture_output=True, text=True)
            self.assertEqual(out.returncode, 0, out.stderr)

    def nil_plan(self, o):
        o["toc"] = "MockAddon/Hidden.toc"; o["mocks"] = {}; o["level"] = 2
        o["steps"] = [{"call": {"addon": "MockAddon", "entry": "missing_api"}, "returns": [False]}]

    def run_cli(self, manifests, *extra):
        # CT_TEST_MANIFESTS points census_manifests at the folder this test fills (default: tests/manifests).
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "plan.yaml")
            with open(path, "w", encoding="utf-8") as f:
                f.write(json.dumps(self.plan(self.nil_plan)))
            for name, m in manifests.items():
                os.makedirs(os.path.join(d, "m"), exist_ok=True)
                with open(os.path.join(d, "m", name), "w", encoding="utf-8") as f:
                    f.write(json.dumps(m))
            env = dict(os.environ, CT_TEST_MANIFESTS=os.path.join(d, "m"))
            args = [sys.executable, os.path.join(ROOT, "tools", "ct.py"), "offline", path, "--addons", os.path.dirname(os.path.dirname(self.PLAN))] + list(extra)
            return subprocess.run(args, capture_output=True, text=True, env=env)

    def test_a_block_without_level_runs_level_1_and_warns(self):
        def legacy(o):
            self.nil_plan(o); del o["level"]
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "plan.json")
            with open(path, "w", encoding="utf-8") as f:
                f.write(json.dumps(self.plan(legacy)))
            out = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "ct.py"), "offline", path, "--addons",
                                  os.path.dirname(os.path.dirname(self.PLAN))], capture_output=True, text=True,
                                 env=dict(os.environ, CT_TEST_MANIFESTS=d))
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn(ct.OFFLINE_LEVEL_WARNING, out.stderr)
        self.assertIn("(interface 11507)", out.stderr)

    def test_the_report_lists_nil_reads_and_junit_carries_it_with_the_interface(self):
        out = self.run_cli({})
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertNotIn(ct.OFFLINE_LEVEL_WARNING, out.stderr)
        self.assertIn("Globals read as nil in this run (interface 16001):", out.stderr)
        self.assertIn("C_NotInThisClient", out.stderr)
        from xml.etree import ElementTree as ET
        suite = ET.fromstring(out.stdout)
        self.assertEqual({p.get("name"): p.get("value") for p in suite.find("properties")}, {"interface": "16001"})
        self.assertIn("C_NotInThisClient", suite.find("system-out").text)
        self.assertEqual(suite.get("failures"), "0")

    def test_a_matching_manifest_splits_present_from_absent(self):
        m = {"format": 1, "client": "forever", "build": "1.60.1.71091", "interface": 16001, "globals": {"io": "table", "Other": "function"}}
        out = self.run_cli({"forever-1.60.1.71091.json": m})
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn("Present in census for build 1.60.1.71091: io", out.stderr)
        self.assertIn("Absent from census for build 1.60.1.71091: C_NotInThisClient", out.stderr)
        out = self.run_cli({"forever-1.60.1.71091.json": dict(m, insecure={"C_NotInThisClient": "table"})})
        self.assertIn("Set by addon code in census for build 1.60.1.71091: C_NotInThisClient", out.stderr)
        self.assertNotIn("Absent from census", out.stderr)
        from xml.etree import ElementTree as ET
        props = {p.get("name"): p.get("value") for p in ET.fromstring(out.stdout).find("properties")}
        self.assertEqual(props, {"interface": "16001", "build": "1.60.1.71091"})

    def test_two_builds_for_one_interface_stay_unclassified_until_build_picks_one(self):
        a = {"format": 1, "client": "forever", "build": "1.60.1.1", "interface": 16001, "globals": {"io": "table"}}
        b = dict(a, build="1.61.0.2", globals={"C_NotInThisClient": "table"})
        both = {"a.json": a, "b.json": b}
        out = self.run_cli(both)
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn("Interface 16001 matches multiple builds. Showing unclassified names.", out.stderr)
        self.assertNotIn("Present in census", out.stderr)
        out = self.run_cli(both, "--build", "1.61.0.2")
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn("Present in census for build 1.61.0.2: C_NotInThisClient", out.stderr)
        self.assertNotIn("matches multiple builds", out.stderr)
        self.assertEqual(self.run_cli(both, "--build", "9.9").returncode, 2)

    def test_schema_accepts_levels_1_to_11_only(self):
        for lv, ok in ((1, True), (2, True), (3, True), (4, True), (5, True), (6, True), (7, True), (8, True), (9, True), (10, True), (11, True), (12, False), (0, False), ("2", False)):
            p = self.plan(lambda o: o.__setitem__("level", lv))
            self.assertEqual(not ct.validate(p), ok, lv)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_level_10_block_needs_blizzard_s_code(self):
        p = self.plan(lambda o: o.__setitem__("level", 10))
        info = {}
        with AddonTests.blizzard_code(self):
            items = ct.offline_plan(p, os.path.join(ROOT, "tests", "fixtures"), None, info)
            self.assertNotIn("offline.0", [i["step"] for i in items if i["result"] == "fail"])
            self.assertGreater(info["uiSourceProviders"], 0)
            self.assertEqual(len(info["uiSourcePin"]), 40)
            import ui_source
            with unittest.mock.patch.object(ui_source, "ready", return_value={"era": os.path.join(ROOT, "tests", "fixtures", "UISource")}), \
                    self.assertRaisesRegex(ValueError, "changed during the run"):   # the folder no longer holds the checked code
                ct.offline_plan(p, os.path.join(ROOT, "tests", "fixtures"))
            with unittest.mock.patch.dict(os.environ, CT_UI_SOURCE_ERA=""), self.assertRaisesRegex(ValueError, "ct setup --ui-source"):
                ct.offline_plan(p, os.path.join(ROOT, "tests", "fixtures"))
            p["offline"]["tocs"] = {"forever": p["offline"]["toc"]}   # an Era TOC under the wrong client
            with self.assertRaisesRegex(ValueError, "has no interface for forever"):
                ct.offline_plan(p, os.path.join(ROOT, "tests", "fixtures"), client="forever")

    def test_a_level_11_block_says_which_replies_follow_server_rules(self):
        with tempfile.TemporaryDirectory() as d, AddonTests.blizzard_code(self):
            os.mkdir(os.path.join(d, "Shop"))
            for name, text in (("Shop.toc", "## Interface: 11509\nShop.lua\n"), ("Shop.lua", "Shop = {}\n"), ("hooks.lua", """return { buy = function(ctx)
    ctx.character({ money = 100, bags = { [0] = { size = 4, slots = {} } }, merchant = { name = "Shop", items = { { id = 9000001, price = 80, numAvailable = 1 } } } })
    BuyMerchantItem(1)
    local before = GetMoney()
    ctx.settle()
    return before, GetMoney()
end }
""")):
                with open(os.path.join(d, "Shop", name), "w", encoding="utf-8") as f:
                    f.write(text)
            for level, money in ((10, 20), (11, 100)):
                p = self.plan()
                p["offline"] = {"toc": "Shop/Shop.toc", "level": level, "hooks": "Shop/hooks.lua",
                                "steps": [{"label": "The purchase", "hook": "buy", "returns": [money, 20]}]}
                self.assertEqual(ct.validate(p), [])
                path = os.path.join(d, "plan%d.yaml" % level)
                with open(path, "w", encoding="utf-8") as f:
                    json.dump(p, f)
                err = io.StringIO()
                with contextlib.redirect_stderr(err), contextlib.redirect_stdout(io.StringIO()):
                    code = ct.main(["offline", path, "--addons", d])
                self.assertEqual(code, 0, err.getvalue())
                self.assertEqual("follow server rules from documents and emulators, not a reading of the game: buy" in err.getvalue(), level == 11, err.getvalue())

    def test_the_level_7_keys_need_level_7_and_their_shape(self):
        def block(level, **keys):
            def m(o):
                o["level"] = level
                o.update(keys)
            return self.plan(m)
        good = {"uncachedItems": [6948], "character": {"name": "Main", "realm": "Far Away"}, "perCharacter": {"Alt-Realm": {"AltDB": {"n": 1}}}}
        self.assertEqual(ct.validate(block(7, **good)), [])
        for k, v in good.items():
            self.assertTrue(ct.validate(block(6, **{k: v})), "%s needs level 7" % k)
            self.assertTrue(ct.validate(block(7, **{k: "x"})), "%s has a shape" % k)
        for bad in ({"uncachedItems": [0]}, {"uncachedItems": []}, {"character": {"realm": "R"}}, {"character": {"name": "A-B"}},
                    {"perCharacter": {"NoRealm": {}}}, {"perCharacter": {"Alt-Realm": {"bad name": 1}}}):
            self.assertTrue(ct.validate(block(7, **bad)), bad)

    def test_the_schema_s_newest_level_is_the_runner_s(self):
        with open(os.path.join(ROOT, "tools", "entry_runner.lua"), encoding="utf-8") as f:
            newest = int(re.search(r"^Runner\.LEVEL = (\d+)$", f.read(), re.M).group(1))
        with open(os.path.join(ROOT, "schema", "test-plan.schema.json"), encoding="utf-8") as f:
            levels = json.load(f)["properties"]["offline"]["properties"]["level"]["enum"]
        self.assertEqual(levels, list(range(1, newest + 1)))
        self.assertIn("level: %d" % ct.default_level(), ct.OFFLINE_LEVEL_WARNING)
        self.assertEqual(ct.default_level(), newest, "level 11 is the default (the owner's decision, #1142)")

    def test_a_mock_may_take_and_return_tables(self):
        def m(o):
            o["level"] = 5
            o["mocks"] = {"C_MerchantFrame.GetItemInfo": {"args": [1], "returns": [{"name": "Coarse Thread", "price": 10, "stackCount": 1}]},
                          "C_AuctionHouse.GetItemSearchResultInfo": {"args": [{"itemID": 2589, "itemLevel": 0}, 1], "returns": [{"owners": [], "buyoutAmount": 300}]},
                          "C_AuctionHouse.GetBrowseResults": {"returns": [[{"minPrice": 1}, {"minPrice": 2}]]}}
        self.assertEqual(ct.validate(self.plan(m)), [], "a table argument or return is plain JSON in the plan")

    def test_a_mock_can_name_a_recording_at_level_5_and_not_mix_it_with_args_or_returns(self):
        def with_mocks(mocks, level=5):
            def m(o):
                o["level"] = level
                o["mocks"] = mocks
            return self.plan(m)
        good = [{"GetItemInfo": {"recording": "GetItemInfo(6948)"}},
                {"GetItemInfo": [{"recording": "GetItemInfo(6948)"}, {"args": [7], "returns": ["x"]}]},
                {"GetItemInfo": {"args": [7], "returns": ["x"]}}]
        for mocks in good:
            self.assertEqual(ct.validate(with_mocks(mocks)), [], mocks)
        self.assertEqual(ct.validate(with_mocks(good[0], 6)), [], "level 6 too")
        bad = [{"GetItemInfo": {"recording": ""}}, {"GetItemInfo": {"recording": 5}},
               {"GetItemInfo": {"recording": "GetItemInfo(6948)", "args": [1]}}, {"GetItemInfo": {"recording": "GetItemInfo(6948)", "returns": []}},
               {"GetItemInfo": [{"recording": "GetItemInfo(6948)", "returns": ["x"]}]}, {"GetItemInfo": {"recording": "x", "extra": 1}}]
        for mocks in bad:
            self.assertNotEqual(ct.validate(with_mocks(mocks)), [], mocks)
        for level in (1, 2, 3, 4):
            self.assertNotEqual(ct.validate(with_mocks(good[0], level)), [], "recording at level %d" % level)
            self.assertNotEqual(ct.validate(with_mocks(good[1], level)), [], "array form at level %d" % level)
            self.assertEqual(ct.validate(with_mocks(good[2], level)), [], "a plain mock at level %d keeps validating" % level)
        p = with_mocks(good[0]); p["offline"].pop("level"); self.assertNotEqual(ct.validate(p), [], "no level")

    def test_a_group_mock_with_a_recording_needs_level_5_too(self):
        def grouped(level):
            def m(o):
                o["level"] = level
                steps = o.pop("steps")
                o["groups"] = [{"label": "g", "steps": steps, "mocks": {"GetItemInfo": {"recording": "GetItemInfo(6948)"}}}]
            return self.plan(m)
        self.assertEqual(ct.validate(grouped(5)), [])
        self.assertNotEqual(ct.validate(grouped(4)), [])

    def test_a_tooltip_step_checks_lines_and_needs_level_5(self):
        def with_step(step, level=5, groups=False):
            def m(o):
                o["level"] = level
                if groups:
                    o["level"] = max(level, 3); o.pop("steps"); o["groups"] = [{"steps": [step]}]
                else:
                    o["steps"] = [step]
            return self.plan(m)
        good = [{"tooltip": {"lines": 3}}, {"tooltip": {"lines": 0}}, {"tooltip": {"contains": "Sell price"}}, {"tooltip": {"equals": "Title"}},
                {"tooltip": {"line": 2, "equals": "x"}}, {"tooltip": {"line": 1, "contains": "x"}}, {"label": "Tooltip", "tooltip": {"contains": "x"}}]
        for step in good:
            self.assertEqual(ct.validate(with_step(step)), [], step)
        bad = [{"tooltip": {}}, {"tooltip": {"line": 1}}, {"tooltip": {"lines": 2, "contains": "x"}}, {"tooltip": {"equals": "a", "contains": "b"}},
               {"tooltip": {"lines": -1}}, {"tooltip": {"line": 0, "equals": "x"}}, {"tooltip": {"contains": ""}}, {"tooltip": {"contains": "x", "color": "red"}},
               {"tooltip": {"contains": 5}}, {"tooltip": {"contains": "x"}, "extra": 1}]
        for step in bad:
            self.assertNotEqual(ct.validate(with_step(step)), [], step)
        for level in (1, 2, 3, 4):
            self.assertNotEqual(ct.validate(with_step({"tooltip": {"lines": 1}}, level)), [], "tooltip at level %d" % level)
        self.assertEqual(ct.validate(with_step({"tooltip": {"lines": 1}}, 5, groups=True)), [], "in a group at level 5")
        p = with_step({"tooltip": {"lines": 1}}, 4, groups=True); self.assertNotEqual(ct.validate(p), [], "in a group below level 5")

    def test_tocs_name_a_toc_for_each_client_and_need_level_5(self):
        both = {"era": "MockAddon/MockAddon_Vanilla.toc", "forever": "MockAddon/MockAddon_Camelot.toc"}
        def with_tocs(tocs, level=5):
            def m(o):
                o["level"] = level
                if tocs is not None: o["tocs"] = tocs
            return self.plan(m)
        self.assertEqual(ct.validate(with_tocs(both)), [])
        self.assertEqual(ct.validate(with_tocs({"era": "MockAddon/MockAddon_Vanilla.toc"})), [], "one client is enough")
        self.assertEqual(ct.validate(with_tocs(None)), [], "tocs is optional: a plan without it keeps validating")
        for bad, why in (({}, "empty"), ({"retail": "x.toc"}, "unknown client"), ({"era": ""}, "empty path"), ({"era": 5}, "not a string")):
            self.assertNotEqual(ct.validate(with_tocs(bad)), [], why)
        for level in (1, 2, 3, 4):
            self.assertNotEqual(ct.validate(with_tocs(both, level)), [], "tocs at level %d" % level)
        p = self.plan(lambda o: o.update(tocs=both)); p["offline"].pop("level", None)
        self.assertNotEqual(ct.validate(p), [], "tocs with no level")

    def test_hooks_need_level_5_stay_in_the_addons_folder_and_run(self):
        def hook_plan(level=5, hooks="hooks/offline_hooks.lua", step=None, groups=False):
            def m(o):
                o.clear()
                st = step or {"label": "Count from the namespace", "hook": "count", "returns": [0]}
                o.update(toc="MockAddon/Hook.toc", hooks=hooks)
                if groups: o["groups"] = [{"steps": [st]}]
                else: o["steps"] = [st]
                if level: o["level"] = level
            return self.plan(m)
        self.assertEqual(ct.validate(hook_plan()), [])
        self.assertEqual(ct.validate(hook_plan(groups=True)), [], "in a group")
        for level in (None, 4):
            self.assertNotEqual(ct.validate(hook_plan(level)), [], "hooks at level %s" % level)
            p = hook_plan(level); del p["offline"]["hooks"]
            self.assertNotEqual(ct.validate(p), [], "a hook step at level %s" % level)
            p = hook_plan(level, groups=True); del p["offline"]["hooks"]
            self.assertNotEqual(ct.validate(p), [], "a hook step in a group at level %s" % level)
            p = hook_plan(level, step={"call": {"addon": "MockAddon", "entry": "x"}})
            self.assertNotEqual(ct.validate(p), [], "the hooks key alone at level %s" % level)
        self.assertNotEqual(ct.validate(hook_plan(step={"hook": "count", "returns": [0], "throws": "x"})), [], "returns and throws")
        for groups in (False, True):
            p = hook_plan(groups=groups); del p["offline"]["hooks"]
            self.assertNotEqual(ct.validate(p), [], "a hook step without a hooks file (groups=%s)" % groups)
        self.assertNotEqual(ct.validate(hook_plan(step={"hook": "not a name"})), [], "a hook name is a Lua name")
        self.assertNotEqual(ct.validate(hook_plan(step={"hook": "count", "call": {"addon": "A", "entry": "b"}})), [], "a hook step is not a call")
        addons = os.path.dirname(os.path.dirname(self.PLAN))
        self.assertEqual([i["result"] for i in ct.offline_plan(hook_plan(), addons)], ["pass"])
        self.assertEqual([i["label"] for i in ct.offline_plan(hook_plan(), addons)], ["Count from the namespace"])
        with self.assertRaises(ValueError) as e:
            ct.offline_plan(hook_plan(hooks="../elsewhere.lua"), addons)
        self.assertIn("leaves the addons folder", str(e.exception))

    def test_recordings_needs_level_5_and_stays_in_the_addons_folder(self):
        def rec_plan(level=5, folder="MockAddon/recordings"):
            def m(o):
                o.clear()
                o.update(toc="MockAddon/Rec_Vanilla.toc", recordings=folder, mocks={"GetSpellInfo": {"recording": "GetSpellInfo(133)"}},
                         steps=[{"label": "Spell from the addon's recording", "call": {"addon": "MockAddon", "entry": "spell_name", "args": [133]}, "returns": ["Fireball"]}])
                if level: o["level"] = level
            return self.plan(m)
        self.assertEqual(ct.validate(rec_plan()), [])
        for level in (None, 4):
            p = rec_plan(level); p["offline"]["mocks"] = {"GetItemInfo": {"returns": ["x"]}}   # no mock recording: only recordings needs the level
            self.assertNotEqual(ct.validate(p), [], "recordings at level %s" % level)
        self.assertNotEqual(ct.validate(rec_plan(folder="")), [], "an empty path")
        addons = os.path.dirname(os.path.dirname(self.PLAN))
        self.assertEqual([i["result"] for i in ct.offline_plan(rec_plan(), addons)], ["pass"])
        with self.assertRaises(ValueError) as e:
            ct.offline_plan(rec_plan(folder="../elsewhere"), addons)
        self.assertIn("leaves the addons folder", str(e.exception))

    def client_plan(self, **extra):
        def m(o):
            o.clear()
            o.update(toc="MockAddon/MockAddon_Vanilla.toc", level=5, steps=[
                {"label": "Event reaches the handler", "event": {"name": "MERCHANT_SHOW"}},
                {"label": "Handler state is visible", "call": {"addon": "MockAddon", "entry": "events_seen"}, "returns": [1, "MERCHANT_SHOW"]}], **extra)
        return self.plan(m)

    def offline_cli(self, plan, *extra):
        import yaml
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "plan.yaml")
            with open(path, "w", encoding="utf-8") as f:
                yaml.safe_dump(plan, f)
            args = [sys.executable, os.path.join(ROOT, "tools", "ct.py"), "offline", path, "--addons", os.path.dirname(os.path.dirname(self.PLAN))]
            return subprocess.run(args + list(extra), capture_output=True, text=True)

    def test_offline_includes_both_clients_concurrently(self):
        from threading import Barrier
        started = Barrier(2, timeout=3)
        def run(plan, addons, reqs, info, client, **kwargs):
            info["interface"] = "11509" if client == "era" else "16001"
            started.wait()
            return []
        with unittest.mock.patch.object(ct, "offline_plan", side_effect=run) as execute, \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(ct.main(["offline", self.PLAN, "--addons", ".", "--client", "both"]), 0)
            self.assertCountEqual([c.args[4] for c in execute.call_args_list], ["era", "forever"])

    def test_client_runs_the_toc_of_that_client_and_both_names_each_case(self):
        tocs = {"era": "MockAddon/MockAddon_Vanilla.toc", "forever": "MockAddon/MockAddon_Camelot.toc"}
        plan = self.client_plan(tocs=tocs)
        both = self.offline_cli(plan, "--client", "both")
        self.assertEqual(both.returncode, 0, both.stderr)
        for cl in ("era", "forever"):
            self.assertIn('name="%s: Event reaches the handler"' % cl, both.stdout)
        self.assertIn("interface.era", both.stdout); self.assertIn("interface.forever", both.stdout)
        self.assertIn("offline: 4 passed, 0 failed", both.stderr)
        one = self.offline_cli(plan, "--client", "forever")
        self.assertEqual(one.returncode, 0, one.stderr)
        self.assertIn('name="Event reaches the handler"', one.stdout); self.assertIn('name="interface" value="16001"', one.stdout)
        self.assertIn("offline: 2 passed, 0 failed", one.stderr)

    def test_without_client_a_plan_with_tocs_runs_toc_alone_as_before(self):
        plain = self.offline_cli(self.client_plan())
        with_tocs = self.offline_cli(self.client_plan(tocs={"era": "MockAddon/MockAddon_Vanilla.toc", "forever": "MockAddon/MockAddon_Camelot.toc"}))
        self.assertEqual(plain.returncode, 0, plain.stderr); self.assertEqual(with_tocs.returncode, 0, with_tocs.stderr)
        self.assertEqual(plain.stdout, with_tocs.stdout); self.assertEqual(plain.stderr, with_tocs.stderr)

    def test_a_client_the_block_has_no_toc_for_is_an_error_and_one_failing_client_shows_apart(self):
        missing = self.offline_cli(self.client_plan(tocs={"era": "MockAddon/MockAddon_Vanilla.toc"}), "--client", "both")
        self.assertEqual(missing.returncode, 2); self.assertIn("no tocs.forever", missing.stderr)
        self.assertEqual(self.offline_cli(self.client_plan(), "--client", "era").returncode, 2, "a block with no tocs at all")
        plan = self.client_plan(tocs={"era": "MockAddon/MockAddon_Vanilla.toc", "forever": "MockAddon/MockAddon_Camelot.toc"})
        plan["offline"]["mocks"] = {"GetItemInfo": [{"returns": ["x"]}]}
        out = self.offline_cli(plan, "--client", "both")
        self.assertEqual(out.returncode, 1, out.stderr)
        self.assertRegex(out.stdout, r'name="forever: [^"]*"[^>]*>\s*<failure'); self.assertNotRegex(out.stdout, r'name="era: [^"]*"[^>]*>\s*<failure')

    def test_the_command_runs_a_tooltip_step(self):
        def m(o):
            o.clear()
            o.update(toc="MockAddon/Tip.toc", level=5, steps=[{"event": {"name": "BAG_UPDATE", "args": [0]}},
                                                              {"label": "Tooltip names the price", "tooltip": {"contains": "Sell price"}},
                                                              {"label": "Tooltip has two lines", "tooltip": {"lines": 2}}])
        out = self.offline_cli(self.plan(m))
        self.assertEqual(out.returncode, 1, out.stderr)
        self.assertIn("offline: 2 passed, 1 failed", out.stderr)
        self.assertRegex(out.stdout, r'name="Tooltip has two lines"[^>]*>\s*<failure')

    def test_build_cannot_go_with_both_clients(self):
        plan = self.client_plan(tocs={"era": "MockAddon/MockAddon_Vanilla.toc", "forever": "MockAddon/MockAddon_Camelot.toc"})
        out = self.offline_cli(plan, "--client", "both", "--build", "1.15.9.70576")
        self.assertEqual(out.returncode, 2); self.assertIn("--build names one build", out.stderr)

    def test_compile_still_drops_a_block_that_holds_tocs(self):
        both = {"era": "MockAddon/MockAddon_Vanilla.toc"}
        with_block = self.plan(lambda o: o.update(level=5, tocs=both))
        without = self.plan(); del without["offline"]
        self.assertNotIn("offline", ct.merge_sections(with_block))
        self.assertEqual(ct.encode(ct.merge_sections(with_block)), ct.encode(ct.merge_sections(without)))

    def life(self, o, level=3, **extra):
        o.clear(); o.update(toc="MockAddon/Life.toc", level=level, **extra)

    def test_reload_groups_and_saved_variables_need_level_3(self):
        reload = {"steps": [{"reload": True}]}
        groups = {"groups": [{"steps": [{"reload": True}]}]}
        saved = {"savedVariables": {"MockLifeDB": {"from": "saved"}}, "steps": []}
        for extra in (reload, groups, saved):
            self.assertEqual(ct.validate(self.plan(lambda o: self.life(o, 3, **extra))), [], extra)
            self.assertTrue(ct.validate(self.plan(lambda o: self.life(o, 2, **extra))), extra)
            no_level = lambda o: (self.life(o, 3, **extra), o.pop("level"))
            self.assertTrue(ct.validate(self.plan(no_level)), extra)
        self.assertTrue(ct.validate(self.plan(lambda o: self.life(o, 3, steps=[], groups=[{"steps": []}]))), "steps and groups")
        self.assertTrue(ct.validate(self.plan(lambda o: self.life(o, 3))), "neither steps nor groups")
        self.assertTrue(ct.validate(self.plan(lambda o: self.life(o, 3, steps=[{"reload": False}]))))

    def test_the_command_runs_groups_and_reports_each_step(self):
        groups = [{"label": "A", "steps": [{"call": {"addon": "MockAddon", "entry": "db"}, "returns": ["file"]}]},
                  {"label": "B", "steps": [{"reload": True}, {"call": {"addon": "MockAddon", "entry": "db"}, "returns": ["wrong"]}]}]
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "plan.json")
            with open(path, "w", encoding="utf-8") as f:
                f.write(json.dumps(self.plan(lambda o: self.life(o, 3, groups=groups))))
            out = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "ct.py"), "offline", path, "--addons",
                                  os.path.dirname(os.path.dirname(self.PLAN))], capture_output=True, text=True,
                                 env=dict(os.environ, CT_TEST_MANIFESTS=d))
        self.assertEqual(out.returncode, 1, out.stderr)
        self.assertNotIn(ct.OFFLINE_LEVEL_WARNING, out.stderr)
        self.assertIn("offline: 2 passed, 1 failed", out.stderr)
        from xml.etree import ElementTree as ET
        suite = ET.fromstring(out.stdout)
        self.assertEqual(suite.get("failures"), "1")
        self.assertEqual([(c.get("classname"), c.get("name")) for c in suite.iter("testcase")],
                         [("offline.1.1", "A: call 1"), ("offline.2.1", "B: reload 1"), ("offline.2.2", "B: call 2")])

    def test_a_wait_step_needs_level_4(self):
        wait = [{"wait": 2}]
        self.assertEqual(ct.validate(self.plan(lambda o: self.life(o, 4, steps=wait))), [])
        self.assertEqual(ct.validate(self.plan(lambda o: self.life(o, 4, groups=[{"steps": wait}]))), [])
        for lv in (1, 2, 3):
            self.assertTrue(ct.validate(self.plan(lambda o: self.life(o, lv, steps=wait))), lv)
        self.assertTrue(ct.validate(self.plan(lambda o: self.life(o, 3, groups=[{"steps": wait}]))))
        self.assertTrue(ct.validate(self.plan(lambda o: self.life(o, 4, steps=[{"wait": -1}]))))
        self.assertTrue(ct.validate(self.plan(lambda o: self.life(o, 4, steps=[{"wait": "2"}]))))

    def test_the_command_runs_a_level_4_block_with_a_wait(self):
        steps = [{"call": {"addon": "MockAddon", "entry": "after", "args": [2]}, "returns": [True]}, {"wait": 2},
                 {"call": {"addon": "MockAddon", "entry": "fired"}, "returns": [3]}, {"event": {"name": "BAG_UPDATE", "args": [0]}}]
        items = self.run_plan(lambda o: (o.clear(), o.update(toc="MockAddon/Clock.toc", level=4, steps=steps)))
        self.assertEqual([(i["step"], i["label"], i["result"]) for i in items],
                         [("offline.1", "call 1", "pass"), ("offline.2", "wait 2", "pass"), ("offline.3", "call 3", "pass"), ("offline.4", "event 4", "pass")])
        bad = self.run_plan(lambda o: (o.clear(), o.update(toc="MockAddon/Clock.toc", level=4, steps=[{"event": {"name": "NOT_AN_EVENT"}}])))
        self.assertEqual([(i["step"], i["result"]) for i in bad], [("offline.0", "fail")])
        self.assertIn("the client has no event NOT_AN_EVENT", bad[0]["why"])

    def test_a_block_without_groups_keeps_its_step_ids(self):
        self.assertEqual([i["step"] for i in self.run_plan()], ["offline.%d" % n for n in range(1, 6)])

    def test_groups_get_their_own_load_and_ids(self):
        call = lambda entry, ret, label=None, args=None: dict({"call": {"addon": "MockAddon", "entry": entry, "args": args or []}, "returns": ret},
                                                             **({"label": label} if label else {}))
        groups = [{"label": "Mocked A", "mocks": {"GetItemInfo": {"returns": ["A"]}},
                   "steps": [call("item", ["A"], "Item is A"), call("flag", ["set"], args=["set"])]},
                  {"savedVariables": {"MockLifeDB": {"from": "saved"}},
                   "steps": [call("flag", ["none"]), call("db", ["saved"]), {"reload": True}, call("db", ["saved"])]}]
        items = self.run_plan(lambda o: self.life(o, 3, mocks={"GetItemInfo": {"returns": ["Block"]}}, groups=groups))
        self.assertEqual([(i["step"], i["result"]) for i in items],
                         [("offline.1.1", "pass"), ("offline.1.2", "pass"), ("offline.2.1", "pass"), ("offline.2.2", "pass"),
                          ("offline.2.3", "pass"), ("offline.2.4", "pass")], items)
        self.assertEqual(items[0]["label"], "Mocked A: Item is A")
        self.assertEqual(items[2]["label"], "group 2: call 1")
        self.assertEqual(items[4]["label"], "group 2: reload 3")

    def test_build_never_picks_a_manifest_of_another_interface(self):
        era = {"format": 1, "client": "era", "build": "1.15.9.1", "interface": 11509, "globals": {"io": "table"}}
        fv = {"format": 1, "client": "forever", "build": "1.61.0.2", "interface": 16001, "globals": {"io": "table"}}
        out = self.run_cli({"a.json": era, "b.json": fv}, "--build", "1.15.9.1")
        self.assertEqual(out.returncode, 2, out.stderr)
        self.assertIn("no census manifest for build 1.15.9.1 with interface 16001", out.stderr)
        out = self.run_cli({"a.json": era, "b.json": fv}, "--build", "1.61.0.2")
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn("Present in census for build 1.61.0.2", out.stderr)

    def test_the_build_is_returned_when_no_global_was_read_as_nil(self):
        m = {"build": "1.60.1.1", "interface": 16001, "globals": {}}
        text, build = ct.nil_read_report(16001, [], [m])
        self.assertEqual(build, "1.60.1.1")
        self.assertIn("none", text)

    def test_cli_prints_junit_and_sets_the_exit_code(self):
        out = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "ct.py"), "offline", self.PLAN, "--addons", os.path.dirname(os.path.dirname(self.PLAN))], capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn('failures="0"', out.stdout)
        self.assertIn("offline: 5 passed, 0 failed", out.stderr)


class EntryCall(unittest.TestCase):
    @staticmethod
    def plan(call, auto=True):
        step = {"id": "e.1", "title": "T", "action": {"kind": "manual", "text": "t"}, "expect": "e", "verify": ["assertions"],
                "assertions": [{"kind": "log", "source": "facts", "equals": "[KeepThat] entry.add=5"}], "call": call}
        if auto:
            step["auto"] = True
        return {"ct": 1, "addon": "KeepThat", "title": "T",
                "logs": {"facts": {"global": "CheckThatDB", "path": "global.facts", "format": "strings"}},
                "sections": [{"id": "s", "title": "S", "steps": [step]}]}

    def test_a_call_on_an_auto_step_is_valid_and_travels_in_the_compiled_plan(self):
        p = self.plan({"addon": "KeepThat", "entry": "add", "args": [2, 3, "x", True]})
        self.assertEqual(ct.validate(p), [])
        self.assertEqual(ct.merge_sections(p)["sections"][0]["steps"][0]["call"]["entry"], "add")

    def test_a_call_on_a_player_step_is_valid_and_needs_revision_4(self):
        p = self.plan({"addon": "KeepThat", "entry": "add"}, auto=False)
        p["sections"][0]["steps"][0]["verify"] = ["player", "assertions"]
        self.assertEqual(ct.validate(p), [], "a player step may call an entry (#225)")
        self.assertEqual(ct.plan_needs(p), (4, "a call on a step that is not auto"))
        self.assertEqual(ct.plan_needs(self.plan({"addon": "KeepThat", "entry": "add"})), (1, None), "an auto step's call stays revision 1")
        self.assertTrue(any("needs plan revision 4" in e for e in ct.validate(dict(p, needs=3))), "needs below what the call needs")

    def test_a_call_needs_literal_args_and_known_fields(self):
        self.assertTrue(ct.validate(self.plan({"addon": "KeepThat", "entry": "add", "args": [1, 2, 3, 4, 5, 6, 7, 8, 9]})))
        self.assertTrue(ct.validate(self.plan({"addon": "KeepThat", "entry": "add", "args": [{}]})))
        self.assertTrue(ct.validate(self.plan({"addon": "KeepThat", "entry": "add", "extra": 1})))
        self.assertTrue(ct.validate(self.plan({"addon": "KeepThat"})))
        self.assertTrue(ct.validate(self.plan({"addon": "bad name", "entry": "add"})))


@unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
class ReplayFixture(unittest.TestCase):
    FIXTURE = os.path.join(ROOT, "tests", "fixtures", "replay-sv")

    @staticmethod
    def plan(*assertions):
        steps = [{"id": "r.%d" % i, "title": "T", "action": {"kind": "manual", "text": "Check the version."}, "expect": "e",
                  "verify": ["player", "assertions"], "assertions": [a]} for i, a in enumerate(assertions, 1)]
        return {"ct": 1, "addon": "KeepThat", "title": "Replay",
                "logs": {"debug": {"global": "KeepThatDB", "path": "global.log", "format": "strings"}},
                "sections": [{"id": "s", "title": "S", "steps": steps}]}

    @staticmethod
    def log(**kw):
        return dict({"kind": "log", "source": "debug"}, **kw)

    def results(self, *assertions, **kw):
        items, notes = ct.replay_plan(self.plan(*assertions), self.FIXTURE, **kw)
        return [i["result"] for i in items], notes

    def test_a_captured_value_is_read_by_a_later_check(self):
        cap = self.log(pattern="^second (%a+) done$", capture="what")
        self.assertEqual(self.results(cap, self.log(contains="second {what} done"))[0], ["pass", "pass"])
        self.assertEqual(self.results(cap, self.log(equals="{what}"))[0], ["pass", "fail"], "the value, not the placeholder")
        res, _ = self.results(self.log(pattern="^nothing (%a+)$", capture="what"), self.log(contains="{what}"))
        self.assertEqual(res, ["fail", "skipped"], "no value: the later check is not judged")

    def test_a_captured_value_comes_from_the_runs_own_record_when_the_fixture_has_it(self):
        cap, use = self.log(pattern="^second (%a+) done$", capture="what"), self.log(contains="second {what} done")
        def with_run(steps):
            d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
            shutil.copy(os.path.join(self.FIXTURE, "KeepThatDB.lua"), d)
            with open(os.path.join(d, "CheckThatDB.lua"), "w") as f:
                f.write('CheckThatDB = { global = { runs = { ["old"] = { addon = "KeepThat", started = 1, steps = { ["r.1"] = { verdict = "pass", attempts = { { n = 1, verdict = "pass", captures = { what = "thing" } } } } } },'
                        ' ["new"] = { addon = "KeepThat", started = 9, steps = %s } } } }\n' % steps)
            return [i["result"] for i in ct.replay_plan(self.plan(cap, use), d)[0]]
        self.assertEqual(with_run('{ ["r.1"] = { verdict = "pass", attempts = { { n = 1, verdict = "pass", captures = { what = "other" } } } } }'), ["pass", "fail"],
                         "the newest run's value, not the last match in the saved log")
        self.assertEqual(with_run('{ ["r.1"] = { verdict = "fail", attempts = { { n = 1, verdict = "fail" } } } }'), ["pass", "skipped"],
                         "the run's step did not pass: no value")
        self.assertEqual(with_run('{}'), ["pass", "pass"], "a run without the step: the saved log")
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        shutil.copy(os.path.join(self.FIXTURE, "KeepThatDB.lua"), d)
        with open(os.path.join(d, "CheckThatDB.lua"), "w") as f:   # the run started after every line: its own window is empty
            f.write('CheckThatDB = { global = { runs = { r = { addon = "KeepThat", started = 9, steps = {}, snapshots = { debug = { n = 3, tail = { "[kt] loaded", "second thing done", "[kt] bag=4" } } } } } } }\n')
        res = [i["result"] for i in ct.replay_plan(self.plan(self.log(pattern="^%[kt%] (%a+)", capture="what"), self.log(contains="{what}")), d)[0]]
        self.assertEqual(res, ["pass", "skipped"], "the run's own window holds no matching line, so there is no value")

    def test_a_typo_in_a_check_fails_and_the_corrected_plan_passes(self):
        self.assertEqual(self.results(self.log(contains="second thng done"))[0], ["fail"])
        self.assertEqual(self.results(self.log(contains="second thing done"))[0], ["pass"])
        self.assertEqual(self.results(self.log(pattern="^second .* done$"), self.log(equals="[kt] loaded"))[0], ["pass", "pass"])

    def test_a_forbidden_line_in_the_log_fails(self):
        self.assertEqual(self.results(self.log(contains="second thing done", absent=True))[0], ["fail"])

    def test_a_check_that_needs_the_step_window_never_passes(self):
        res = self.results(self.log(contains="game call failed", absent=True), self.log(contains="loaded", count={"max": 5}),
                           self.log(contains="loaded", count={"exactly": 1}))[0]
        self.assertEqual(res, ["skipped"] * 3)

    def test_a_fact_is_judged_and_a_diagnostic_or_state_check_is_not_a_pass(self):
        fact = lambda **kw: dict({"kind": "fact", "source": "debug", "addon": "kt", "key": "bag", "op": "eq", "value": 4}, **kw)
        self.assertEqual(self.results(fact())[0], ["pass"])
        self.assertEqual(self.results(fact(value=5))[0], ["fail"])
        state = {"kind": "state", "probe": "addon-loaded", "name": "KeepThat", "op": "eq", "value": True}
        self.assertEqual(self.results(state, self.log(contains="never written", diagnostic=True))[0], ["skipped"])
        item = ct.replay_plan(self.plan(state), self.FIXTURE)[0][0]
        self.assertEqual(item["why"], "a state probe needs the game")

    def test_the_report_names_the_fixture_age_and_a_stale_digest(self):
        import datetime
        _, notes = self.results(self.log(contains="loaded"), today=datetime.date(2026, 11, 24))
        self.assertIn("fixture recorded 2026-11-20 (4 days ago)", notes)
        self.assertTrue(any(n.startswith("stale fixture: it was recorded with plan digest 00000000") for n in notes), notes)
        with tempfile.TemporaryDirectory() as d:
            shutil.copy(os.path.join(self.FIXTURE, "KeepThatDB.lua"), d)
            self.assertTrue(any("fixture.json is missing" in n for n in ct.replay_plan(self.plan(self.log(contains="loaded")), d)[1]))

    def test_the_command_prints_junit_and_exits_non_zero_on_a_failed_check(self):
        import yaml
        with tempfile.TemporaryDirectory() as d:
            for text, rc in (("second thng done", 1), ("second thing done", 0)):
                p = os.path.join(d, "p.yaml")
                with open(p, "w") as f:
                    yaml.safe_dump(self.plan(self.log(contains=text)), f)
                out = io.StringIO()
                with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
                    self.assertEqual(ct.main(["replay", p, "--sv", self.FIXTURE]), rc, text)
                self.assertIn('failures="%d"' % rc, out.getvalue())


class LogCaps(unittest.TestCase):
    """Every plan for an addon declares the cap of the addon's own debug log (docs/contracts.md names the source line)."""
    def test_plans_declare_the_cap_the_tool_knows(self):
        import glob
        for addon, logs in ct.LOGS.items():
            self.assertIsInstance(logs["debug"].get("cap"), int, addon)
        paths = glob.glob(os.path.join(ROOT, "plans", "*.yaml")) + glob.glob(os.path.join(ROOT, "plans", "full", "*.yaml")) + [os.path.join(ROOT, "tests", "fixtures", "keepthat.yaml")]
        checked = 0
        for path in paths:
            plan = ct.load_yaml(path)
            known = ct.LOGS.get(plan.get("addon"), {}).get("debug")
            declared = (plan.get("logs") or {}).get("debug")
            if known and declared and declared.get("global") == known["global"]:
                self.assertEqual(declared.get("cap"), known["cap"], path)
                checked += 1
        self.assertGreaterEqual(checked, 7)


class AgentContract(unittest.TestCase):
    # docs/agent-integration.md is what coding agents follow to keep an addon's CheckThat integration current. Its numbers,
    # limits, links, commands and code must follow the code, so each part is checked here, and its code blocks are run.
    RAW = "https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/"

    @staticmethod
    def read(rel):
        with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
            return f.read()

    def doc(self):
        return self.read("docs/agent-integration.md")

    def blocks(self, lang):
        # Fenced blocks, also the ones indented under a list item, with that indent removed.
        out = []
        for indent, body in re.findall(r"^( *)```%s\n(.*?)^\1```" % lang, self.doc(), re.M | re.S):
            out.append("\n".join(l[len(indent):] for l in body.splitlines()) + "\n")
        return out

    def test_numbers_and_rows_match_the_code(self):
        doc = self.doc()
        block = re.search(r"```ct-integration\n(.*?)```", doc, re.S)
        self.assertIsNotNone(block, "the ct-integration block is missing")
        got = dict(re.findall(r"^(\w+): (\S+)$", block.group(1), re.M))
        api_body = re.search(r"function Facts\.API\(\)(.*?)\n    }\nend", self.read("CheckThat/Model/Facts.lua"), re.S).group(1)
        want = {
            "checkthat": re.search(r"^## Version: (\S+)", self.read("CheckThat/CheckThat_Vanilla.toc"), re.M).group(1),
            "api": re.search(r"API_VERSION = (\d+)", api_body).group(1),
            "plan_revision": re.search(r"^Plan\.REV = (\d+)", self.read("CheckThat/Model/Plan.lua"), re.M).group(1),
            "offline_level": str(max(int(n) for n in re.search(r'"enum": \[(1, [\d, ]+)\]', self.read("schema/test-plan.schema.json")).group(1).split(", "))),
            "ctx_api": re.search(r"local ct = \{ API = (\d+)", self.read("tools/addon_test.lua")).group(1),
        }
        for k, v in want.items():
            self.assertEqual(got.get(k), v, f"agent-integration.md {k}")
        # The toolkit's own copy, which ct validate compares a stamp with, is the block's numbers (#336).
        for key, name in (("doc", "doc"), ("api", "api"), ("plan", "plan_revision"), ("offline", "offline_level"), ("ctx", "ctx_api")):
            self.assertEqual(str(ct.CONTRACT[key]), got[name], "ct.CONTRACT " + key)
        self.assertEqual(ct.CONTRACT_URL, self.RAW + "docs/agent-integration.md")
        self.assertEqual(int(want["plan_revision"]), max(rev for rev, _, _ in ct.PLAN_NEEDS), "Plan.REV and PLAN_NEEDS")
        functions = set(re.findall(r"^        (\w+) = function", api_body, re.M))
        public = self.read("docs/contracts.md").split("## Public API of CheckThat", 1)[1].split("## ", 1)[0]
        self.assertIn(f"`CheckThat.API_VERSION` | Number, currently {want['api']}.", public)
        self.assertEqual(set(re.findall(r"^\| `CheckThat\.(\w+)\(", public, re.M)), functions,
                         "contracts.md lists every function of CheckThat")
        since = {name: int(n) for n, name in re.findall(r"^\| (\d+) \| `(\w+)\(", doc, re.M)}
        self.assertEqual(set(since), functions, "the Public API table lists every function of CheckThat")
        runner = dict((k, int(v)) for k, v in re.findall(r"(\w+) = (\d+)", re.search(r"^Runner\.API_SINCE = \{(.*?)\}", self.read("tools/entry_runner.lua"), re.M).group(1)))
        self.assertEqual(runner, since, "Runner.API_SINCE (ct test's checkThat = { api = n }) and the table's Since api column")
        rows = set(re.findall(r"^\| (\w+ [\d-]+) \|", doc, re.M))
        for kind, key in (("api", "api"), ("plan", "plan_revision"), ("ctx", "ctx_api")):
            for n in range(1, int(want[key]) + 1):
                self.assertIn(f"{kind} {n}", rows, f"Upgrades has no row for {kind} {n}")
        revisions = re.findall(r"^\| doc (\d+) \|", doc, re.M)
        self.assertEqual(revisions, [str(n) for n in range(1, int(got["doc"]) + 1)],
                         "Upgrades needs one row per contract revision in order")
        self.assertIn(f"offline 1-{want['offline_level']}", rows, "Upgrades row for the offline levels")
        self.assertIsNone(re.search(r"(?<!offline_)level: \d", doc), "name the level as offline_level, so only the block above holds the number")

    def test_limits_match_the_code(self):
        doc = self.doc()
        def num(path, table, key):
            return int(re.search(r"local %s = \{[^}]*\b%s = (\d+)" % (table, key), self.read(path)).group(1))
        facts, entries = "CheckThat/Model/Facts.lua", "CheckThat/Model/Entries.lua"
        phrases = [
            "`addon` 1-%d of" % num(facts, "Facts", "NAME"), "`key` 1-%d of" % num(facts, "Facts", "KEY"),
            "string up to %d characters" % num(facts, "Facts", "VALUE"), "%d facts per addon per second" % num(facts, "Facts", "RATE"),
            "%d kept. Pass" % num(facts, "Facts", "MAX"), "`name` (1-%d of" % num(entries, "Entries", "ENTRY"),
            "at most %d text" % num(entries, "Entries", "ARGS"), "the fact keeps %d characters" % num(entries, "Entries", "TEXT"),
            "%d kept) and blocked" % num("CheckThat/Model/Errors.lua", "Errors", "MAX"),
            "(%d kept). A plan" % num("CheckThat/Model/Blocked.lua", "Blocked", "MAX"),
            "Declares 1-%s slash prefixes" % re.search(r"^Plan\.COMMANDS_MAX = (\d+)", self.read("CheckThat/Model/Plan.lua"), re.M).group(1),
            re.search(r'Entries\.COMBAT = "([^"]+)"', self.read(entries)).group(1),
        ]
        for p in phrases:
            self.assertIn(p, doc, "the Public API table says the code's limit")
        deny = re.findall(r'\["(/\w+)"\]', re.search(r"^Plan\.DENY = \{(.*?)\}\n", self.read("CheckThat/Model/Plan.lua"), re.M | re.S).group(1))
        inspectors = {"/eventtrace", "/etrace", "/framestack", "/fstack", "/tinspect", "/tableinspect"}
        for c in deny:
            if c not in inspectors:
                self.assertIn("`%s`" % c, doc, "the Commands row names each denied command")

    def test_links_name_files_that_exist(self):
        doc = self.doc()
        for path in re.findall(re.escape(self.RAW) + r"([\w./-]+[\w/])", doc):
            self.assertTrue(os.path.exists(os.path.join(ROOT, path)), f"{path} in a raw link")
        for path in re.findall(r"\]\(([\w-]+\.md)(?:#[\w-]+)?\)", doc):
            self.assertTrue(os.path.exists(os.path.join(ROOT, "docs", path)), f"docs/{path}")

    def test_verify_commands_and_flags_exist(self):
        def help_of(cmd):
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit):
                    ct.main([cmd, "--help"])
            return buf.getvalue()
        lines = [l.split() for b in self.blocks("sh") for l in b.splitlines() if l.startswith("ct ")]
        self.assertTrue(lines, "the Verify block lists ct commands")
        lines.append(["ct", "doctor", "--tools"])
        for words in lines:
            flags = set(re.findall(r"(?<![\w-])(--?[A-Za-z][\w-]*)", help_of(words[1])))
            for w in words[2:]:
                if w.startswith("-"):
                    self.assertIn(w, flags, f"ct {words[1]} has {w}")

    def plan_from_examples(self):
        import yaml
        blocks = self.blocks("yaml")
        steps = [yaml.safe_load(b)[0] for b in blocks if b.startswith("- id:")]
        logs = [yaml.safe_load(b)["logs"] for b in blocks if b.startswith("logs:")]
        self.assertEqual((len(steps), len(logs)), (2, 1), "the version step, the no-Lua-error step and the log sources")
        return {"ct": 1, "kind": "plan", "addon": "MyAddon", "title": "Contract examples", "logs": logs[0],
                "sections": [{"id": "s1", "title": "Examples", "steps": steps}]}

    def test_plan_examples_validate(self):
        self.assertEqual(ct.validate(self.plan_from_examples()), [])

    # A reference addon that meets "Test settings never outlive a run", for the contract's test templates.
    TEST_MODE = """local _, ns = ...
ns.VERSION_NUMBER = 10203
local function copy(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
function ns.EnterTestMode(_, runId)
    MyAddonCharDB = MyAddonCharDB or { cfg = {} }
    local db = MyAddonCharDB
    if db.testRun == runId then return end -- start again after a reload: keep the copy
    db.saved, db.testRun = { cfg = copy(db.cfg) }, runId or true
    db.cfg = { threshold = 2, sound = true }
end
function ns.LeaveTestMode()
    local db = MyAddonCharDB
    if not (db and db.testRun) then return end -- test settings turned on by hand stay
    db.cfg, db.saved, db.testRun = db.saved.cfg, nil, nil
end
"""

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_plan_examples_replay_and_templates_run_in_ct_test(self):
        import yaml
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        plan = os.path.join(d, "plan.yaml")
        with open(plan, "w") as f: f.write(yaml.safe_dump(self.plan_from_examples()))
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
            self.assertEqual(ct.main(["replay-flow", plan]), 0, buf.getvalue())
        lua = self.blocks("lua")
        bridge = [b for b in lua if "CheckThatBridge.lua" in b]
        tests = [b for b in lua if b.startswith("local ct = ...")]
        self.assertEqual((len(bridge), len(tests)), (1, 2), "the bridge file, the integration tests and the test-settings tests")
        addon = os.path.join(d, "MyAddon"); os.makedirs(addon)
        for toc, interface in (("MyAddon_Vanilla.toc", 11509), ("MyAddon_Camelot.toc", 16001)):
            with open(os.path.join(addon, toc), "w") as f:
                f.write("## Interface: %d\n## Title: MyAddon\n## Version: 1.2.3\n## SavedVariablesPerCharacter: MyAddonCharDB\nCore.lua\nCheckThatBridge.lua\n" % interface)
        with open(os.path.join(addon, "Core.lua"), "w") as f:
            f.write(self.TEST_MODE)
        with open(os.path.join(addon, "CheckThatBridge.lua"), "w") as f: f.write(bridge[0])
        body = tests[0].replace("    -- trigger the behavior that reports a fact, then:\n", '    ctx.ns.Fact("hits", 1)\n')
        self.assertNotEqual(body, tests[0], "the fact test still has its placeholder line")
        tdir = os.path.join(d, "tests"); os.makedirs(tdir)
        with open(os.path.join(tdir, "test_checkthat.lua"), "w") as f: f.write(body)
        with open(os.path.join(tdir, "test_testsettings.lua"), "w") as f: f.write(tests[1])
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
            code = ct.main(["test", addon, "--tests", tdir])   # both clients: the bridge and the templates must run on each
        self.assertEqual(code, 0, buf.getvalue())
        self.assertGreaterEqual(len(re.findall(r"^ok\s", buf.getvalue(), re.M)), 2 * (5 + 7), buf.getvalue())


class NamedTools(unittest.TestCase):
    """Player docs name only addons CheckThat works with (docs/contracts.md may record what a test machine had)."""
    def test_docs_name_no_unrelated_tool(self):
        import glob
        files = [os.path.join(ROOT, "README.md")] + [p for p in glob.glob(os.path.join(ROOT, "docs", "*.md")) if not p.endswith("contracts.md")]
        for path in files:
            with open(path, encoding="utf-8") as f:
                hit = re.search(r"wowunit|wowless|wowbench|alluneve", f.read(), re.I)
            self.assertIsNone(hit, f"{path} names {hit and hit.group(0)}")


class PlanSkill(unittest.TestCase):
    SKILL = os.path.join(ROOT, "skills", "ct-test-plan")

    missing_commands = staticmethod(ct.warnings)

    def test_background_guide_matches_the_replayed_step(self):
        import yaml
        guide = (Path(self.SKILL) / "reference.md").read_text(encoding="utf-8")
        example = re.search(r"```yaml\n(- id: row\.saved\n.*?)\n```", guide, re.S)
        self.assertIsNotNone(example)
        plan = ct.load_yaml(os.path.join(ROOT, "examples", "RowCheck", "plans", "row.yaml"))
        saved = [step for section in plan["sections"] for step in section["steps"] if step["id"] == "row.saved"]
        self.assertEqual(yaml.safe_load(example[1]), saved)

    def test_example_plan_validates_and_lists_named_commands(self):
        plan = ct.load_yaml(os.path.join(self.SKILL, "example.yaml"))
        self.assertEqual(ct.validate(plan), [])
        self.assertEqual(self.missing_commands(plan), [])

    def test_missing_command_check_catches_colored_uncolored_and_other_codes(self):
        for text in ("Enter |cff99ccff/cvn test sell|r.", "Enter /cvn test sell.", "Enter |cffffd100/cvn test sell|r."):
            plan = {"sections": [{"steps": [{"id": "x", "action": {"text": text}}]}]}
            self.assertEqual(self.missing_commands(plan), [("x", "/cvn test sell")], text)
            plan["sections"][0]["steps"][0]["action"]["commands"] = ["/cvn test sell"]
            self.assertEqual(self.missing_commands(plan), [], text)

    def test_validate_warns_but_still_succeeds(self):
        import contextlib, io
        plan = good()
        plan["sections"][0]["steps"][1]["action"]["text"] = "Type |cff99ccff/kt debug on|r."
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "p.yaml")
            import yaml
            with open(p, "w") as f:
                yaml.safe_dump(plan, f)
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                rc = ct.main(["validate", p])
        self.assertEqual(rc, 0)
        self.assertIn("warning: a.2: command named in text but not in commands: /kt debug on", out.getvalue())

    def test_skill_states_the_new_draft_review_and_bundle_rules(self):
        skill_dir = os.path.join(ROOT, "skills", "ct-test-plan")
        with open(os.path.join(skill_dir, "SKILL.md"), encoding="utf-8") as f:
            main = f.read()
        self.assertIn("Blizzard UI Lua", main)
        for path in ("ct-test-plan/SKILL.md", "ct-test-plan/revise.md", "ct-test-plan/offline.md", "ct-verify/SKILL.md"):
            self.assertIn("check-plan", (Path(ROOT) / "skills" / path).read_text(encoding="utf-8"), path)
        with open(os.path.join(skill_dir, "offline.md"), encoding="utf-8") as guide:
            offline = guide.read()
        for term in ("--prepare era", "--prepare forever", "configured local checkout", ".ct.env", "--helper", "CT_UI_SOURCE_ERA", "CT_UI_SOURCE_FOREVER", "packaged only", "uiSourceProviders", "uiSourceErrors", "ct test --ui-source", "ct offline", "--ui-source --client both", "uiSourcePin"):
            self.assertIn(term, offline)
        self.assertLess(len(main.split()), 1800, "SKILL.md must stay compact under progressive disclosure")
        self.assertNotIn("Read `$CT/docs/test-plan.md`", main)
        for guide in ("schema-cheatsheet.md", "plan-shapes.md", "offline.md", "revise.md", "reference.md"):
            self.assertIn(guide, main)
            self.assertTrue(os.path.isfile(os.path.join(skill_dir, guide)), guide)
        parts = []
        for p in sorted(glob.glob(os.path.join(skill_dir, "*.md"))):
            with open(p, encoding="utf-8") as f:
                parts.append(f.read())
        text = "\n".join(parts)
        for needle in ("Auto by default", "End every manual step's `expect` with the button press", "`timeout` to `120`",
                       "own result press", "replay-flow", "stale", "make install-skill",
                       "fake game cannot prove", "within 25 steps", "Plan sets by area", "test-settings mode", "Debug goes on first",
                       "Plan Blueprint", "`purpose`", "## Foundation plans", "pillars", "**One character.**",
                       "never the release gate", "foundation plan stays within 8–12 steps",
                       "Never cite a step number or step ID", "--addon-src <addon folder>",
                       "replay <plan> --run <run id>", "not judged offline",
                       "YAML list", "`async: true`", "`unmet: inapplicable`"):
            self.assertIn(needle, text)

    def test_step_cannot_assert_its_own_result_line(self):
        for key, text in (("contains", "[ct] step a.1 pass"), ("equals", "[ct] step a.1 pass")):
            p = good(); p["sections"][0]["steps"][0]["assertions"] = [{"kind": "log", "source": "debug", key: text}]
            self.assertTrue(any("asserts its own result line" in e for e in ct.validate(p)), key)
        p = good()   # another step's line, and a longer id that only shares the prefix, are fine
        p["sections"][0]["steps"][1].update({"verify": ["player", "assertions"], "assertions": [{"kind": "log", "source": "debug", "contains": "[ct] step a.1 pass", "scope": "session"}]})
        p["sections"][0]["steps"][0]["assertions"] = [{"kind": "log", "source": "debug", "contains": "[ct] step a.10 pass"}]
        self.assertEqual(ct.validate(p), [])

    def test_lists_async_and_class_requirements_are_valid(self):
        p = good()
        st = p["sections"][0]["steps"][1]
        st["action"]["text"] = ["Walk in.", "Wait 10 seconds.", "Walk out."]
        st["expect"] = ["It closes.", "It shows again outside."]
        p["requirements"]["caster"] = {"text": "A Mage", "class": ["MAGE"], "profession": ["Tailoring"], "unmet": "inapplicable"}
        self.assertEqual(ct.validate(p), [])
        self.assertIn("Walk in. Wait 10 seconds. Walk out.", ct.joined(st["action"]["text"]))
        q = good(); a = q["sections"][0]["steps"][0]
        inherited = dict(a, verify=["assertions"], auto=True, action={"kind": "manual", "text": "w"}); inherited["async"] = True
        errs = ct.validate(dict(q, sections=[dict(q["sections"][0], steps=[inherited])]))
        self.assertTrue(any("async cannot have setup" in e for e in errs), "a section's setup counts")
        del q["sections"][0]["setup"]
        a.update({"verify": ["assertions"], "auto": True, "async": True, "action": {"kind": "manual", "text": "Wait."}})
        self.assertEqual(ct.validate(q), [])
        a["timeout"] = 30; a["assertions"][0]["absent"] = True
        self.assertTrue(any("async cannot check" in e for e in ct.validate(q)))

    def test_coverage_reads_a_list_of_actions(self):
        p = good(); p["sections"][0]["steps"][1]["action"]["text"] = ["Type /kt log.", "Press Pass."]
        touches = {sid: cmds for sid, _, cmds, _ in ct.step_touches(p)}
        self.assertIn("log", [c for c, _ in touches["a.2"]])

    def test_a_list_item_with_markdown_becomes_color_codes(self):
        p = good(); p["sections"][0]["steps"][1]["action"]["text"] = ["Open the bag.", "Press **Run**."]
        self.assertEqual(ct.nativize(p)["sections"][0]["steps"][1]["action"]["text"][1], "Press |cffffd100Run|r.")

    def test_scope_run_is_valid_and_an_unknown_scope_is_not(self):
        p = good(); p["sections"][0]["steps"][0]["assertions"] = [{"kind": "log", "source": "debug", "contains": "x", "scope": "run"}]
        self.assertEqual(ct.validate(p), [])
        p["sections"][0]["steps"][0]["assertions"][0]["scope"] = "forever"
        self.assertTrue(ct.validate(p))

    def test_a_run_scoped_check_reads_as_since_the_run_started(self):
        o = {"result": "fail", "rule": "absent: a line", "source": "errors", "since": "run", "window": 2, "matched": 1}
        self.assertTrue(ct.outcome_ok(o))
        self.assertIn("errors, since the run started", "\n".join(ct.check_lines({"outcomes": [o]})))
        self.assertIn("errors, whole log", "\n".join(ct.check_lines({"outcomes": [dict(o, since=None, scope="session")]})))
        self.assertFalse(ct.outcome_ok(dict(o, since="forever")))
        at = {"outcomes": [dict(o, hits=[{"n": 1, "line": "boom"}])], "excerpt": {"errors": ["boom", "two"]}}
        shown = "\n".join(ct.attempt_lines(at, [], {}, {}, set()))
        self.assertIn("      boom", shown); self.assertNotIn("    > boom", shown, "a run-scoped hit counts from the run start, not the excerpt")

    def test_unchecked_lines_are_kept_validated_and_shown(self):
        o = {"result": "unverified", "rule": 'absent: pattern "x+y+"', "source": "debug", "scope": "attempt", "window": 9, "matched": 0, "unchecked": 2}
        self.assertTrue(ct.outcome_ok(o))
        for bad in ("bad", 0, True, 1.5):
            self.assertFalse(ct.outcome_ok(dict(o, unchecked=bad)), bad)
        self.assertEqual(ct.outcome_view(1, o)["unchecked"], 2)
        self.assertIn("2 not checked (they took too long)", "\n".join(ct.check_lines({"outcomes": [o]})))
        self.assertNotIn("not checked", "\n".join(ct.check_lines({"outcomes": [dict(o, unchecked=None)]})))

    def test_first_step_without_a_version_check_warns(self):
        p = good()
        self.assertIn("a.1: the first step does not check the version", ct.version_warning(p))
        p["sections"][0]["steps"][0]["assertions"] = [{"kind": "fact", "source": "debug", "addon": "KeepThat", "key": "version", "op": "ge", "value": "0.17.0"}]
        self.assertIsNone(ct.version_warning(p))
        p = good(); p["sections"][0]["steps"][0]["title"] = "Check the version"
        self.assertIsNone(ct.version_warning(p))

    @staticmethod
    def sized(sections):
        """A valid plan with sections of the given step counts (ids s0, s1, ...)."""
        p = good()
        step = p["sections"][0]["steps"][1]
        p["sections"] = [dict(p["sections"][0], id="s%d" % i, steps=[dict(step, id="s%d.%d" % (i, j)) for j in range(n)])
                         for i, n in enumerate(sections)]
        return p

    def test_a_plan_over_25_steps_or_a_section_over_10_warns(self):
        self.assertEqual(ct.size_warnings(self.sized([10, 10, 5])), [], "25 steps and sections of 10 are the limit")
        got = ct.size_warnings(self.sized([10, 10, 6]))
        self.assertEqual(len(got), 1)
        self.assertIn("the plan has 26 steps (more than 25)", got[0])
        self.assertIn("Plan sets", got[0])
        got = ct.size_warnings(self.sized([11, 10, 5]))
        self.assertEqual(len(got), 2, "a long section and a long plan are both reported")
        self.assertIn("section s0 has 11 steps", got[0])
        self.assertIn("the plan has 26 steps", got[1])
        got = ct.size_warnings(self.sized([11, 2]))
        self.assertEqual(got, ["section s0 has 11 steps (more than 10): split it, or move steps a unit test already proves out of the plan"])

    def test_size_counts_each_case_as_a_step(self):
        def with_cases(n):
            p = self.sized([n])
            p["sections"][0]["steps"][0].update({"title": "{{n}}", "cases": [{"id": c, "vars": {"n": c}} for c in ("x", "y")]})
            self.assertEqual(ct.validate(p), [])
            return p
        self.assertEqual(ct.size_warnings(with_cases(9)), [], "9 steps, one of them 2 cases, are 10 on the card")
        self.assertEqual(ct.size_warnings(with_cases(10)),
                         ["section s0 has 11 steps (more than 10): split it, or move steps a unit test already proves out of the plan"])

    def test_size_warning_prints_and_validate_still_succeeds(self):
        import contextlib, io, yaml
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "p.yaml")
            with open(path, "w") as f:
                yaml.safe_dump(self.sized([10, 10, 10]), f)
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                rc = ct.main(["validate", path])
        self.assertEqual(rc, 0)
        self.assertIn("warning: the plan has 30 steps (more than 25)", out.getvalue())

    def test_purpose_is_tools_only_and_takes_two_values(self):
        p = good()
        for v in ("foundation", "feature"):
            self.assertEqual(ct.validate(dict(p, purpose=v)), [], v)
        self.assertTrue(any("purpose" in e for e in ct.validate(dict(p, purpose="release"))))
        self.assertEqual(ct.encode(ct.merge_sections(p)), ct.encode(ct.merge_sections(dict(p, purpose="foundation"))))
        self.assertNotIn("purpose", json.dumps(ct.merge_sections(dict(p, purpose="feature"))))

    @staticmethod
    def worded(text=None, expect=None, kind="manual", purpose="feature"):
        p = good()
        st = p["sections"][0]["steps"][1]
        if text is not None:
            st["action"] = {"kind": kind, "text": text}
        if expect is not None:
            st["expect"] = expect
        if purpose:
            p["purpose"] = purpose
        return p

    def test_wording_warns_about_a_command_in_action_text_or_expect(self):
        for text in ("Enter |cff99ccff/kt debug on|r.", "Enter /kt debug on."):
            got = ct.wording_warnings(self.worded(text=text))
            self.assertEqual(got, ["a.2: the action text shows /kt debug on: write what the player does, and keep the command behind Run"], text)
        got = ct.wording_warnings(self.worded(expect="you typed /kt debug on."))
        self.assertEqual(got, ["a.2: expect shows /kt debug on: say what the player sees on screen"])
        self.assertEqual(ct.wording_warnings(self.worded(text="/kt debug on", kind="copy-slash")), [], "a copy-slash text is the command")

    def test_wording_warns_about_the_log_in_expect_but_not_logging_in(self):
        for expect in ("the addon logs the route.", "a line is logged.", "it shows in the debug log.", "logging starts."):
            self.assertEqual(len(ct.wording_warnings(self.worded(expect=expect))), 1, expect)
            self.assertIn("expect speaks of the log", ct.wording_warnings(self.worded(expect=expect))[0])
        for expect in ("you log in without an error.", "you Log out and back in.", "you log on again.", "the catalog shows."):
            self.assertEqual(ct.wording_warnings(self.worded(expect=expect)), [], expect)

    def test_wording_warnings_need_a_purpose(self):
        p = self.worded(text="Enter /kt debug on.", expect="the addon logs it.", purpose=None)
        self.assertEqual(ct.wording_warnings(p), [], "a plan without purpose keeps its old warnings")
        self.assertEqual(len(ct.wording_warnings(dict(p, purpose="foundation"))), 2)

    def test_a_foundation_plan_over_12_steps_warns(self):
        def plan(n, purpose):
            return dict(self.sized([n] if n <= 10 else [10, n - 10]), purpose=purpose)
        self.assertEqual(ct.wording_warnings(plan(12, "foundation")), [])
        got = ct.wording_warnings(plan(13, "foundation"))
        self.assertEqual(len(got), 1)
        self.assertIn("the foundation plan has 13 steps (more than 12)", got[0])
        self.assertIn("feature plan", got[0])
        self.assertEqual(ct.wording_warnings(plan(13, "feature")), [])
        p = plan(11, "foundation")
        p["sections"][0]["steps"][0].update({"title": "{{n}}", "cases": [{"id": c, "vars": {"n": c}} for c in ("x", "y", "z")]})
        self.assertIn("has 13 steps", ct.wording_warnings(p)[0], "cases count")

    def test_wording_and_foundation_warnings_print_and_validate_succeeds(self):
        import yaml
        p = dict(self.sized([10, 3]), purpose="foundation")
        p["sections"][0]["steps"][1]["expect"] = "the addon logs it."
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "p.yaml")
            with open(path, "w") as f:
                yaml.safe_dump(p, f)
            rc, out = self.run_cli(["validate", path])
        self.assertEqual(rc, 0, out)
        self.assertIn("warning: s0.1: expect speaks of the log", out)
        self.assertIn("warning: the foundation plan has 13 steps (more than 12)", out)

    def run_cli(self, args):
        import contextlib, io
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = ct.main(args)
        return rc, out.getvalue()

    def test_size_warning_waits_for_the_errors_to_be_fixed(self):
        import yaml
        p = self.sized([10, 10, 10])
        p["sections"][0]["steps"][0]["bogus"] = 1
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "p.yaml")
            with open(path, "w") as f:
                yaml.safe_dump(p, f)
            rc, out = self.run_cli(["validate", path])
        self.assertEqual(rc, 1)
        self.assertNotIn("more than 25", out)

    def test_from_md_prints_the_size_warning(self):
        with tempfile.TemporaryDirectory() as d:
            md = os.path.join(d, "p.md")
            with open(md, "w") as fh:
                fh.write("# T\n\n## 1. Sec\n\n" + "".join("- [ ] Do %d.\n  Check: it works.\n  Log: none.\n" % i for i in range(11)))
            rc, out = self.run_cli(["from-md", md, "--addon", "KeepThat", "-o", os.path.join(d, "p.yaml")])
        self.assertEqual(rc, 0, out)
        self.assertIn("has 11 steps (more than 10)", out)

    @staticmethod
    def partner_problems(paths):
        """Each preamble names every partner file. Some reviewer line of the set names each plan with one of its step ids."""
        plans = {os.path.basename(p): ct.load_yaml(p) for p in paths}
        steps = lambda plan: [s for sec in plan["sections"] for s in sec["steps"]]
        out = []
        for name, plan in plans.items():
            for other in plans:
                if other != name and other not in (plan.get("preamble") or ""):
                    out.append("%s: preamble does not name %s" % (name, other))
        def completes(name):
            rev = [s.get("reviewer") or "" for s in steps(plans[name])]
            return all(any(o in r and any(s["id"] in r for s in steps(plans[o])) for r in rev) for o in plans if o != name)
        if len(plans) > 1 and not any(completes(n) for n in plans):
            out.append("no plan has reviewer lines that name every partner file with a step id")
        return out

    def example_set(self):
        return [os.path.join(self.SKILL, n) for n in ("keepthat-tally.bank.yaml", "keepthat-tally.alt.yaml")]

    def test_example_plan_set_validates_and_names_its_partners(self):
        for p in self.example_set():
            self.assertEqual(ct.validate(ct.load_yaml(p)), [], p)
        self.assertEqual(self.partner_problems(self.example_set()), [])

    def test_partner_check_fails_when_a_reference_is_missing(self):
        import yaml
        with tempfile.TemporaryDirectory() as d:
            paths = []
            for p in self.example_set():
                plan = ct.load_yaml(p)
                paths.append(os.path.join(d, os.path.basename(p)))
                with open(paths[-1], "w") as f:
                    yaml.safe_dump(plan, f)
            plan = ct.load_yaml(paths[0]); plan["preamble"] = "No partner named."
            with open(paths[0], "w") as f:
                yaml.safe_dump(plan, f)
            self.assertIn("%s: preamble does not name keepthat-tally.alt.yaml" % os.path.basename(paths[0]), self.partner_problems(paths))
            for p in paths:
                plan = ct.load_yaml(p)
                plan["sections"][0]["steps"][2]["reviewer"] = "Compare the totals."
                with open(p, "w") as f:
                    yaml.safe_dump(plan, f)
            self.assertTrue(any("no plan has reviewer lines" in x for x in self.partner_problems(paths)))

    def test_skill_states_the_interview_and_draft_rules(self):
        parts = []
        for p in sorted(glob.glob(os.path.join(self.SKILL, "*.md"))):
            with open(p, encoding="utf-8") as f:
                parts.append(f.read())
        text = "\n".join(parts)
        for rule in ("one question per turn", "Inspect the repository first", "Break down steps and use checkboxes",
                     "Compound step, drafted on request", "One plan for each character role",
                     "<name>.<role>.yaml", "rejected steps stay out", "ct-verify"):
            self.assertIn(rule, text)

    def test_skill_and_guide_offer_facts_and_the_source_validates(self):
        def read(*parts):
            with open(os.path.join(*parts), encoding="utf-8") as f:
                return f.read()
        skill, guide = read(self.SKILL, "SKILL.md"), read(ROOT, "docs", "debug-logging.md")
        self.assertIn("CheckThat.Report", skill)
        self.assertIn("## Publish a fact", guide)
        self.assertIn("CheckThat.Report", guide)
        plan = ct.load_yaml(os.path.join(self.SKILL, "example.yaml"))
        plan["logs"]["facts"] = {"global": "CheckThatDB", "path": "global.facts", "format": "strings"}
        step = plan["sections"][0]["steps"][1]
        step["assertions"] = [{"kind": "log", "source": "facts", "equals": "[KeepThat] freeSlots=3"}]
        self.assertEqual(ct.validate(plan), [])

    def test_skill_points_at_files_that_exist(self):
        def read(name):
            with open(os.path.join(self.SKILL, name), encoding="utf-8") as f:
                return f.read()
        text = read("SKILL.md")
        for rel in ("tools/ct.py", "schema/test-plan.schema.json", "docs/debug-logging.md", "CheckThat/Model/Plan.lua"):
            self.assertIn(rel, text + read("reference.md"))
            self.assertTrue(os.path.exists(os.path.join(ROOT, rel)), rel)
        for name in ("schema-cheatsheet.md", "plan-shapes.md", "offline.md", "revise.md", "reference.md", "example.yaml"):
            self.assertIn(name, text)
            self.assertTrue(os.path.exists(os.path.join(self.SKILL, name)), name)


class RunReplay(unittest.TestCase):
    """#223: replay a plan against the saved-variable copies collected with a run."""
    T0 = 1795600000

    def setUp(self):
        self.dest = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, self.dest)
        os.makedirs(os.path.join(self.dest, "sv"))

    def copy(self, path, text, t, h=None):
        """One collected copy: path is the source path with / for separators; t is its collect time (seconds after T0)."""
        import hashlib
        h = h or hashlib.sha1((path + text).encode()).hexdigest()[:10]
        p = os.path.join(self.dest, "sv", "%s.%s.lua" % (path.replace("/", "__"), h))
        with open(p, "w") as f:
            f.write(text)
        os.utime(p, (self.T0 + t, self.T0 + t))
        return os.path.basename(p)

    @staticmethod
    def checkthat(rid, rev):
        return 'CheckThatDB = { ["global"] = { ["runs"] = { ["%s"] = { ["revision"] = %d } } } }\n' % (rid, rev)

    @staticmethod
    def keepthat(*lines):
        return 'KeepThatDB = { ["global"] = { ["log"] = { %s } } }\n' % ", ".join('"%s"' % l for l in lines)

    def store(self, rid="R-1", rev=2, character="Testchar3-Realm", client="forever-camelot"):
        for n in range(1, rev + 1):
            ct.write_revision(self.dest, {"runId": rid, "addon": "KeepThat", "planTitle": "Replay", "revision": n, "client": client, "build": "1",
                                          "character": character, "order": ["r.1"], "steps": {"r.1": {"verdict": "fail", "attempts": []}}})

    ACC = "_forever_/WTF/Account/ACC"

    def forever(self):
        self.store()
        a = self.copy(self.ACC + "/SavedVariables/CheckThat", self.checkthat("R-1", 1), 0)
        b = self.copy(self.ACC + "/SavedVariables/CheckThat", self.checkthat("R-1", 2), 100)
        c = self.copy(self.ACC + "/SavedVariables/CheckThat", self.checkthat("R-1", 3), 200)
        mine = [self.copy(self.ACC + "/91/Testchar3-Realm/SavedVariables/KeepThat", self.keepthat("[kt] old"), 0),
                self.copy(self.ACC + "/91/Testchar3-Realm/SavedVariables/KeepThat", self.keepthat("[kt] second thing done"), 101),
                self.copy(self.ACC + "/91/Testchar3-Realm/SavedVariables/KeepThat", self.keepthat("[kt] later"), 200)]
        other = self.copy(self.ACC + "/91/Banksy-Testrealm/SavedVariables/KeepThat", self.keepthat("[kt] other character"), 101)
        acct = self.copy(self.ACC + "/SavedVariables/DontDoThat", 'DontDoThatDB = {}\n', -5000)
        era = self.copy("_classic_era_/WTF/Account/ACC/SavedVariables/DontDoThat", 'DontDoThatDB = {}\n', 100)
        return {"ct": (a, b, c), "mine": mine, "other": other, "acct": acct, "era": era}

    def names(self, files):
        return [os.path.basename(f) for f in files]

    def test_picks_the_collect_that_holds_the_newest_revision_and_the_runs_own_character(self):
        c = self.forever()
        files, notes = ct.run_sv_files(self.dest, "R-1")
        got = self.names(files)
        self.assertEqual(got[0], c["ct"][1], "the CheckThat copy holding revision 2, not the newer one at revision 3")
        self.assertIn(c["mine"][1], got, "the character copy collected with it")
        self.assertNotIn(c["mine"][0], got); self.assertNotIn(c["mine"][2], got)
        self.assertNotIn(c["other"], got, "never another character's copy: per-character databases share a global")
        self.assertNotIn(c["era"], got, "never another client folder")
        self.assertIn(c["acct"], got, "an unchanged account-wide file keeps the copy of its first collect")
        self.assertEqual(notes, [])

    def test_a_file_first_collected_after_the_run_is_used_with_a_warning(self):
        self.store()
        self.copy(self.ACC + "/SavedVariables/CheckThat", self.checkthat("R-1", 2), 0)
        late = self.copy(self.ACC + "/91/Testchar3-Realm/SavedVariables/KeepThat", self.keepthat("x"), 4000)
        files, notes = ct.run_sv_files(self.dest, "R-1")
        self.assertIn(late, self.names(files))
        self.assertEqual(len(notes), 1); self.assertIn("first collected 1h after the CheckThat copy", notes[0])

    def test_character_folders_of_both_clients(self):
        m = ct.character_folder_matches
        self.assertTrue(m(["91", "Testchar3-Realm"], "Testchar3-Realm"))
        self.assertTrue(m(["Test Realm", "Testchar2"], "Testchar2-TestRealm"))
        self.assertFalse(m(["Test Realm", "Testchar2"], "Testchar2-Firemaw"))
        self.assertTrue(m(["91", "Testchar3-Realm"], "Testchar3-?"), "a realm of ? matches on the name")
        self.assertTrue(m(["Firemaw", "Testchar3"], "Testchar3-?"))
        self.assertFalse(m(["91", "Banksy-Testrealm"], "Testchar3-Realm"))
        self.assertFalse(m([], "Testchar3-Realm"))
        self.assertEqual(ct.sv_copy_parts("_classic_era___WTF__Account__ACC__Test Realm__Testchar2__SavedVariables__KeepThat.0123456789.lua"),
                         ("_classic_era___WTF__Account__ACC", ["Test Realm", "Testchar2"], "KeepThat"))
        self.assertIsNone(ct.sv_copy_parts("notes.txt"))

    def test_unknown_run_or_one_no_copy_holds_is_an_error(self):
        with self.assertRaisesRegex(ValueError, "no stored run R-9"):
            ct.run_sv_files(self.dest, "R-9")
        self.store(rev=5)
        self.copy(self.ACC + "/SavedVariables/CheckThat", self.checkthat("R-1", 4), 0)
        with self.assertRaisesRegex(ValueError, "no collected CheckThat.lua holds run R-1 at revision 5: collect again"):
            ct.run_sv_files(self.dest, "R-1")

    def run_cli(self, *args):
        import contextlib, io
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = ct.main(list(args))
        return rc, out.getvalue(), err.getvalue()

    def plan_file(self, line):
        import yaml
        p = ReplayFixture.plan(ReplayFixture.log(contains=line))
        path = os.path.join(self.dest, "p.yaml")
        with open(path, "w") as f:
            yaml.safe_dump(p, f)
        return path

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_replay_run_judges_against_the_runs_own_log(self):
        self.forever()
        rc, out, err = self.run_cli("replay", self.plan_file("second thing done"), "--run", "R-1", "--dest", self.dest)
        self.assertEqual(rc, 0, err)
        self.assertIn("replay: using " + os.path.join("sv", ""), err)
        self.assertIn("1 passed, 0 failed", err)
        rc, out, err = self.run_cli("replay", self.plan_file("other character"), "--run", "R-1", "--dest", self.dest)
        self.assertEqual(rc, 1, "another character's line is not in this run's log")

    def test_replay_needs_exactly_one_source(self):
        path = self.plan_file("x")
        self.assertEqual(self.run_cli("replay", path)[0], 2)
        self.assertEqual(self.run_cli("replay", path, "--sv", self.dest, "--run", "R-1")[0], 2)
        rc, _, err = self.run_cli("replay", path, "--run", "R-9", "--dest", self.dest)
        self.assertEqual(rc, 2); self.assertIn("no stored run R-9", err)


class ReportTocVersion(unittest.TestCase):
    """#226: report's expected version defaults to the addon's TOC version."""
    def setUp(self):
        self.dest = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, self.dest)
        ct.write_revision(self.dest, {"runId": "R-1", "addon": "KeepThat", "planTitle": "Replay", "revision": 1, "client": "forever-camelot", "build": "1",
                                      "character": "X-Y", "targetVersion": "1.13.0", "order": ["r.1"], "steps": {"r.1": {"verdict": "pass", "attempts": []}}})
        self.src = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, self.src)
        with open(os.path.join(self.src, "KT_Vanilla.toc"), "w") as f:
            f.write("## Version: 1.13.1\n")

    def report(self, *args):
        import contextlib, io
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = ct.main(["report", "--dest", self.dest] + list(args))
        return rc, err.getvalue()

    def test_the_toc_version_is_expected_and_named(self):
        rc, err = self.report("--addon-src", self.src)
        self.assertIn("report: expected version 1.13.1, from KT_Vanilla.toc", err)
        self.assertIn("tested addon version 1.13.0, not the expected 1.13.1", err)

    def test_an_explicit_version_wins(self):
        rc, err = self.report("--addon-src", self.src, "--expect-version", "1.13.0")
        self.assertNotIn("expected version 1.13.1", err)
        self.assertNotIn("not the expected", err)

    def test_the_plan_files_offline_toc_is_the_fallback(self):
        import yaml
        addons = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, addons)
        os.makedirs(os.path.join(addons, "wow-kt", "KT"))
        shutil.copy(os.path.join(self.src, "KT_Vanilla.toc"), os.path.join(addons, "wow-kt", "KT", "KT.toc"))
        p = dict(ReplayFixture.plan(ReplayFixture.log(contains="x")), offline={"level": 6, "toc": "wow-kt/KT/KT.toc", "steps": [{"call": "x"}]})
        self.assertTrue(ct.plan_toc(p, None, addons).endswith("KT.toc"))
        self.assertEqual(ct.toc_version_raw(ct.plan_toc(p, None, addons)), "1.13.1")

    def test_no_toc_keeps_the_old_output(self):
        rc, err = self.report()
        self.assertNotIn("expected version", err)
        self.assertNotIn("not the expected", err)


class StepReferences(unittest.TestCase):
    """#222: the card shows titles, not ids, so player text that cites a step number cannot be followed."""
    @staticmethod
    def with_text(field, text):
        p = good()
        st = p["sections"][0]["steps"][1]
        if field == "action":
            st["action"]["text"] = text
        else:
            st[field] = text
        return p

    def test_check_and_step_numbers_and_own_ids_warn_in_player_text(self):
        for field in ("action", "setup", "expect"):
            for text, cited in (("Open the vendor you opened in check 1.3.", "check 1.3"), ("As in Step 2.1.4, wait.", "Step 2.1.4"),
                                ("Repeat a.1 here.", "a.1")):
                got = ct.reference_warnings(self.with_text(field, text))
                self.assertEqual(len(got), 1, (field, text))
                self.assertIn("cites %r" % cited, got[0])
                self.assertTrue(got[0].startswith("a.2: "), got[0])

    def test_notes_reviewer_and_plain_numbers_do_not_warn(self):
        p = good()
        st = p["sections"][0]["steps"][1]
        st["notes"] = "Same window as a.1 and check 1.3."
        st["reviewer"] = "Compare with step a.1."
        self.assertEqual(ct.reference_warnings(p), [])
        for text in ("Wait 1.5 seconds.", "Version 1.13.1 shows.", "Open the a.1x window.", "Type a.1.5 in the box."):
            self.assertEqual(ct.reference_warnings(self.with_text("expect", text)), [], text)

    def test_validate_prints_it_and_exits_zero(self):
        import contextlib, io, yaml
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "p.yaml")
            with open(path, "w") as f:
                yaml.safe_dump(self.with_text("expect", "the vendor from check 1.3 shows."), f)
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                rc = ct.main(["validate", path])
        self.assertEqual(rc, 0)
        self.assertIn("warning: a.2: expect cites 'check 1.3'", out.getvalue())

    def test_on_purpose_in_notes_leaves_the_step_out(self):
        p = self.with_text("expect", "Chat says the macro is for step a.1.")
        p["sections"][0]["steps"][1]["notes"] = "The chat line names the id on purpose."
        self.assertEqual(ct.reference_warnings(p), [])

    # CheckThat's own 0.20 plan checks a chat line that prints step ids; it predates the warning and keeps its digest.
    KNOWN = {"checkthat-0.20.yaml": ["ct20.afteroff"]}

    def test_repository_and_skill_plans_cite_no_step_number(self):
        for path in sorted(glob.glob(os.path.join(ROOT, "plans", "*.yaml")) + glob.glob(os.path.join(ROOT, "plans", "full", "*.yaml"))
                           + glob.glob(os.path.join(ROOT, "skills", "ct-test-plan", "*.yaml"))):
            got = [w.split(":")[0] for w in ct.reference_warnings(ct.load_yaml(path))]
            self.assertEqual(got, self.KNOWN.get(os.path.basename(path), []), path)


class VersionLag(unittest.TestCase):
    """#221: a version step that accepts an older build than the addon's TOC lets the old build pass."""
    def addon(self, version, name="CV_Vanilla.toc"):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        with open(os.path.join(d, name), "w") as f:
            f.write("## Interface: 11507\n## Version: %s\nCV.lua\n" % version)
        return d

    @staticmethod
    def plan(op="ge", value=11300, key="version"):
        p = good()
        p["sections"][0]["steps"][0]["assertions"] = [{"kind": "fact", "source": "debug", "addon": "KeepThat", "key": key, "op": op, "value": value}]
        return p

    def warn(self, plan, version):
        return ct.version_lag_warning(plan, ct.plan_toc(plan, self.addon(version)))

    def test_toc_version_parses_major_minor_patch(self):
        self.assertEqual(ct.toc_version(os.path.join(self.addon("1.13.1"), "CV_Vanilla.toc")), ("1.13.1", 11301))
        self.assertEqual(ct.toc_version(os.path.join(self.addon("0.21"), "CV_Vanilla.toc")), ("0.21.0", 2100))
        self.assertIsNone(ct.toc_version(os.path.join(self.addon("dev"), "CV_Vanilla.toc")))
        self.assertIsNone(ct.toc_version("/nonexistent.toc"))

    def test_ge_behind_the_toc_warns_and_equal_does_not(self):
        self.assertEqual(self.warn(self.plan(), "1.13.1"),
                         "a.1: accepts 1.13.0; the addon is 1.13.1 (CV_Vanilla.toc): raise the version step's value to 11301")
        self.assertIsNone(self.warn(self.plan(value=11301), "1.13.1"))
        self.assertIsNone(self.warn(self.plan(value=11400), "1.13.1"), "a newer floor is the author's choice")
        self.assertIn("accepts 1.13.0", self.warn(self.plan(key="entry.version"), "1.13.1"))
        self.assertIn("accepts 1.13.0", self.warn(self.plan(op="gt"), "1.13.1"))

    def test_eq_warns_when_it_differs(self):
        self.assertIn("accepts 1.14.0", self.warn(self.plan(op="eq", value=11400), "1.13.1"))
        self.assertIsNone(self.warn(self.plan(op="eq", value=11301), "1.13.1"))

    def test_no_warning_without_a_toc_or_a_numeric_version_fact(self):
        self.assertIsNone(ct.version_lag_warning(self.plan(), None))
        self.assertIsNone(self.warn(self.plan(value="1.13.0"), "1.13.1"))
        self.assertIsNone(self.warn(good(), "1.13.1"), "a manual version step has no fact to compare")

    def test_vanilla_toc_first_then_offline_toc_under_the_addons_folder(self):
        d = self.addon("1.13.1", "CV_Mainline.toc")
        with open(os.path.join(d, "CV_Vanilla.toc"), "w") as f:
            f.write("## Version: 1.12.0\n")
        self.assertTrue(ct.plan_toc(self.plan(), d).endswith("CV_Vanilla.toc"))
        addons = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, addons)
        os.makedirs(os.path.join(addons, "wow-cv", "CV"))
        shutil.copy(os.path.join(self.addon("1.13.1"), "CV_Vanilla.toc"), os.path.join(addons, "wow-cv", "CV", "CV.toc"))
        p = dict(self.plan(), offline={"toc": "wow-cv/CV/CV.toc"})
        self.assertIn("accepts 1.13.0", ct.version_lag_warning(p, ct.plan_toc(p, None, addons)))
        self.assertIsNone(ct.plan_toc(dict(self.plan(), offline={"toc": "wow-cv/CV/Missing.toc"}), None, addons))
        self.assertIsNone(ct.plan_toc(self.plan(), None, addons))

    def test_validate_and_compile_print_it_and_exit_zero(self):
        import contextlib, io, yaml
        src = self.addon("1.13.1")
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "p.yaml")
            with open(path, "w") as f:
                yaml.safe_dump(self.plan(), f)
            out, err = io.StringIO(), io.StringIO()
            with contextlib.redirect_stdout(out):
                rc = ct.main(["validate", path, "--addon-src", src])
            self.assertEqual(rc, 0)
            self.assertIn("warning: a.1: accepts 1.13.0; the addon is 1.13.1", out.getvalue())
            out = io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                rc = ct.main(["compile", path, "--addon-src", src])
            self.assertEqual(rc, 0)
            self.assertTrue(out.getvalue().startswith("!CT1!"), "stdout holds only the compiled string")
            self.assertIn("accepts 1.13.0", err.getvalue())


class ClientSlice(unittest.TestCase):
    """tools/clients/*.json are committed slices of a census: game-defined names only (see tools/client_slice.py)."""
    KEYS = ["format", "client", "build", "interface", "source", "functions", "namespaces", "widgets"]

    def test_committed_slices_hold_only_the_reviewed_keys(self):
        for client, interface in (("era", 11509), ("forever", 16001)):
            with open(os.path.join(ROOT, "tools", "clients", client + ".json"), encoding="utf-8") as f:
                s = json.load(f)
            game = ["values", "strings", "enums", "tables", "keyed", "fields", "nested", "frames", "scripts", "templateNames", "proxies", "locale",
                    "returns", "cvars", "fonts", "qualityColors"]   # rev 3 (#369)
            self.assertEqual(list(s), self.KEYS + game + ["tooltipHooks", "templates"], client)   # templates: added by tools/template_slice.py, read from Blizzard's source
            self.assertTrue(all(isinstance(v, (int, float, bool)) for v in s["values"].values()), "values are numbers and booleans")
            self.assertTrue(all(isinstance(v, str) for v in s["strings"].values()))
            self.assertTrue(all(isinstance(v, (int, float)) for e in s["enums"].values() for v in e.values()), "enum values are numbers")
            self.assertFalse([n for n in s["frames"] if n.startswith(("CheckThat", "CTProbe", "Ace"))], "no frame CheckThat or its libraries made")
            self.assertEqual((s["format"], s["client"], s["interface"]), (1, client, interface))
            self.assertTrue(all(isinstance(n, str) for n in s["functions"]))
            self.assertTrue(all(k.startswith("C_") and all(isinstance(n, str) for n in v) for k, v in s["namespaces"].items()))
            self.assertTrue(all(isinstance(v, list) for v in s["widgets"].values()))
            self.assertTrue(all(sorted(v) == ["keys", "methods"] and all(isinstance(n, str) for n in v["methods"] + v["keys"]) for v in s["templates"].values()))

    def test_the_slice_leaves_out_tester_data(self):
        sys.path.insert(0, os.path.join(ROOT, "tools"))
        import client_slice
        m = {"format": 1, "client": "era", "build": "1.15.9.1", "interface": 11509, "date": "2026-01-01",
             "addons": ["Private"], "globals": {"GetMoney": "function", "SOME_TEXT": "string", "SomeFrame": "table"},
             "insecure": {"PrivateAddonFunc": "function", "HookedBlizzard": "function"},
             "tables": {"C_Item": {"GetItemInfo": "function", "flag": "boolean"}, "PrivateTable": {"x": "function"}},
             "widgets": {"Frame": ["SetPoint", "Show"]}}
        text = client_slice.render(m, client_slice.build(m, {"HookedBlizzard"}))
        s = json.loads(text)
        self.assertEqual(list(s), self.KEYS)
        self.assertEqual(s["functions"], ["GetMoney", "HookedBlizzard"])
        self.assertEqual(s["namespaces"], {"C_Item": ["GetItemInfo"]})
        for private in ("Private", "PrivateAddonFunc", "PrivateTable", "SOME_TEXT"):
            self.assertNotIn(private, text)

    def test_keep_holds_a_load_on_demand_function_the_census_missed(self):
        sys.path.insert(0, os.path.join(ROOT, "tools"))
        import client_slice
        with tempfile.TemporaryDirectory() as d:
            ui = os.path.join(d, "Interface", "AddOns", "Blizzard_TradeSkillUI")
            os.makedirs(ui)
            with open(os.path.join(ui, "Blizzard_TradeSkillUI.lua"), "w") as f:
                f.write("function TradeSkillFrame_Update()\nend\nTradeSkillFrame_OnShow = function(self) end\nself.Icon:SetDesaturation(1)\n")
            words, called, defined = client_slice.source_names(d)
        self.assertEqual(defined, {"TradeSkillFrame_Update", "TradeSkillFrame_OnShow"})
        m = {"format": 1, "client": "era", "build": "1.15.9.1", "interface": 11509, "date": "2026-01-01",
             "globals": {"GetMoney": "function"}, "tables": {}, "widgets": {}}
        previous = {"functions": ["GetMoney", "TradeSkillFrame_Update", "TradeSkillFrame_OnShow", "SetDesaturation", "AddonFunc"]}
        s = client_slice.build(m, called, previous, defined)
        # an addon's global, or a name Blizzard uses only as a method, is not kept
        self.assertEqual(s["functions"], ["GetMoney", "TradeSkillFrame_OnShow", "TradeSkillFrame_Update"])
        self.assertEqual(client_slice.build(m, called)["functions"], ["GetMoney"])

    def test_a_census_with_other_addons_needs_other_addons_ok(self):
        with tempfile.TemporaryDirectory() as d:
            m = {"format": 1, "client": "era", "build": "1.15.9.1", "interface": 11509, "date": "2026-01-01",
                 "addons": ["CTProbe", "CheckThat", "SomeAddon"], "globals": {"GetMoney": "function"}, "tables": {}, "widgets": {}}
            path = os.path.join(d, "m.json")
            with open(path, "w", encoding="utf-8") as f:
                json.dump(m, f)
            os.makedirs(os.path.join(d, "src"))
            tool = [sys.executable, os.path.join(ROOT, "tools", "client_slice.py"), path, os.path.join(d, "src")]
            r = subprocess.run(tool, capture_output=True, text=True)
            self.assertNotEqual(r.returncode, 0); self.assertIn("other addons loaded (SomeAddon)", r.stderr)
            r = subprocess.run(tool + ["--other-addons-ok"], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            m["addons"] = ["CTProbe", "CheckThat"]   # CheckThat and CTProbe alone, or no list at all, need no flag
            with open(path, "w", encoding="utf-8") as f:
                json.dump(m, f)
            self.assertEqual(subprocess.run(tool, capture_output=True, text=True).returncode, 0)
            del m["addons"]
            with open(path, "w", encoding="utf-8") as f:
                json.dump(m, f)
            self.assertEqual(subprocess.run(tool, capture_output=True, text=True).returncode, 0)

    def test_an_unfiltered_census_needs_unfiltered_ok(self):
        with tempfile.TemporaryDirectory() as d:
            m = {"format": 1, "client": "era", "build": "1.15.9.1", "interface": 11509, "date": "2026-01-01", "unfiltered": True,
                 "globals": {"GetMoney": "function"}, "tables": {}, "widgets": {}}
            path = os.path.join(d, "m.json")
            with open(path, "w", encoding="utf-8") as f:
                json.dump(m, f)
            os.makedirs(os.path.join(d, "src"))
            tool = [sys.executable, os.path.join(ROOT, "tools", "client_slice.py"), path, os.path.join(d, "src")]
            r = subprocess.run(tool, capture_output=True, text=True)
            self.assertNotEqual(r.returncode, 0); self.assertIn("unfiltered", r.stderr)
            r = subprocess.run(tool + ["--unfiltered-ok", "--review", os.path.join(d, "r.json")], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(json.loads(r.stdout)["functions"], ["GetMoney"])
            with open(os.path.join(d, "r.json"), encoding="utf-8") as f:
                self.assertEqual(json.load(f)["functions not named in Blizzard source"], ["GetMoney"])


class InstallSkill(unittest.TestCase):
    SRC = os.path.join(ROOT, "skills", "ct-test-plan")
    BUNDLE = ("tools/ct.py", "tools/ui_source.py", "tools/coverage.py", "tools/model-scopes.json", "tools/coverage_probe.lua", "tools/corpus_scan.py", "tests/fake_uisource.lua", "schema/test-plan.schema.json", "CONTRIBUTING.md",
              "openspec/specs/test-plan-format/spec.md", "CheckThat/Model/Plan.lua", "CheckThat/Model/Json.lua", "CheckThat/Model/Evidence.lua", "CheckThat/UI/Card.lua", "CheckThat/CheckThat_Vanilla.toc", "tools/sv2json.lua", "tools/replay_sv.lua",
              "tools/ct", "tools/ct.cmd", "tools/entry_runner.lua", "tools/addon_test.lua", "tools/ct_zygote.lua", "tools/bin_cache.lua", "tests/harness.lua", "tests/replay.lua", "tests/replay_plan.lua",
              "tests/fake_xml.lua", "tests/fake_alerts.lua", "tests/fake_alert_collection.lua", "tests/fake_alert_garrison.lua", "tests/fake_alert_loot.lua", "tests/fake_alert_scenario.lua", "tests/fake_chat.lua", "tests/fake_unit_popup.lua", "tests/fake_grid.lua", "tests/fake_status.lua", "tests/fake_powerbar.lua", "tests/fake_questframe.lua", "tests/fake_questinfo.lua", "tests/fake_questlog.lua", "tests/fake_maptracking.lua", "tests/fake_areapins.lua", "tests/fake_mapfilters.lua", "tests/fake_dropdownbutton.lua", "tests/fake_worldquest.lua", "tests/fake_scrollcontroller.lua", "tests/fake_scrollbar.lua", "tests/fake_scrollselection.lua", "tests/fake_eventframe.lua", "tests/fake_eventbutton.lua", "tests/fake_eventedit.lua", "tests/fake_scrollview.lua", "tests/fake_mapscroll.lua", "tests/fake_paperdoll.lua", "tests/fake_mail.lua", "tests/fake_lootframe.lua", "tests/fake_textspan.lua", "tests/fake_inherited.lua", "tests/fake_inherited_era.lua", "tests/fake_inherited_forever.lua", "tests/fake_shared_utils.lua", "tests/fake_controls.lua", "tests/fake_tracker.lua", "tests/fake_nameplate.lua", "tests/fake_castbar.lua", "tests/fake_plateauras.lua", "tests/fake_platehealth.lua", "tests/fake_buffframe.lua", "tests/fake_platedriver.lua", "tests/fake_orbit.lua", "tests/fake_modelscene.lua", "tests/fake_scenecontrols.lua", "tests/fake_stablemodel.lua", "tests/fake_talentbutton.lua", "tests/fake_talentframe.lua", "tests/fake_talentedges.lua", "tests/fake_actionbuttons.lua", "tests/fake_animatedbars.lua", "tests/fake_widgetbars.lua", "tests/fake_vieweritem.lua", "tests/fake_tradeframe.lua", "tests/fake_bankbuttons.lua", "tests/fake_equipmentmanager.lua", "tests/fake_moneydisplay.lua", "tests/fake_reputationframe.lua", "tests/fake_friendbuttons.lua", "tests/fake_multicast.lua", "tests/fake_chatdelivery.lua", "tests/fake_voicecontrols.lua", "tests/fake_voiceactivity.lua", "tests/fake_lfglisting.lua", "tests/fake_partyframes.lua", "tests/fake_compositor.lua", "tests/fake_helptip.lua", "tests/fake_glowemitter.lua", "tests/fake_tooltipdata.lua", "tests/fake_communityrows.lua", "tests/fake_bagmanager.lua", "tests/fake_worldpins.lua", "tests/fake_colorquality.lua", "tests/fake_iconselection.lua", "tests/fake_pagedcontent.lua", "tests/fake_resizelayout.lua", "tests/fake_pingframes.lua", "tests/fake_prompted.lua", "tests/fake_unitactions.lua", "tests/fake_trackingrows.lua", "tests/fake_collectiongaps.lua", "tests/fake_companionchoices.lua", "tests/fake_clientpanels.lua", "tests/fake_classpower.lua", "tests/fake_diminishtray.lua", "tests/fake_supertracked.lua", "tests/fake_messagehistory.lua", "tests/fake_canvascontrols.lua", "tests/fake_accountsettings.lua", "tests/fake_trackermodules.lua", "tests/fake_channelcontrols.lua", "tests/fake_gamedialog.lua", "tests/fake_textsize.lua", "tests/fake_devconsole.lua", "tests/fake_reportframe.lua", "tests/fake_lootcontrols.lua", "tests/fake_socialtoast.lua", "tests/fake_voicetest.lua", "tests/fake_meterwindows.lua", "tests/fake_metermenus.lua", "tests/fake_quickkeys.lua", "tests/fake_panelspells.lua", "tests/fake_paneltransform.lua", "tests/fake_rosterbuttons.lua", "tests/fake_micromenu.lua", "tests/fake_bagbar.lua", "tests/fake_overridemenu.lua", "tests/fake_uierrors.lua", "tests/fake_compartment.lua", "tests/fake_settingspanel.lua", "tests/fake_quickjoin.lua", "tests/fake_recentallies.lua", "tests/fake_recruitfriend.lua", "tests/fake_socialframe.lua", "tests/fake_socialbnet.lua", "tests/fake_socialignore.lua", "tests/fake_socialraid.lua", "tests/fake_communitylist.lua", "tests/fake_communitiesframe.lua", "tests/fake_communitymembers.lua", "tests/fake_communitychat.lua", "tests/fake_clubtickets.lua", "tests/fake_clubsettings.lua", "tests/fake_clublanguage.lua", "tests/fake_guildutil.lua", "tests/fake_guildnews.lua", "tests/fake_guilddetails.lua", "tests/fake_guildpreferences.lua", "tests/fake_guildcontrol.lua", "tests/fake_guildstatus.lua", "tests/fake_guildrename.lua", "tests/fake_guildachievements.lua", "tests/fake_interactionmanager.lua", "tests/fake_guildbank.lua", "tests/fake_tutorials.lua", "tests/fake_queuecontrols.lua", "tests/fake_rewardrows.lua", "tests/fake_statrows.lua", "tests/fake_reprows.lua", "tests/fake_icons.lua", "tests/fake_platepreview.lua", "tests/fake_editsystem.lua", "tests/fake_editdialogs.lua", "tests/fake_loadsystem.lua", "tests/fake_timecontrols.lua", "tests/fake_speechcommands.lua", "tests/fake_combataudio.lua", "tests/fake_privateaurasettings.lua", "tests/fake_groupmap.lua", "tests/fake_raidmanager.lua", "tests/fake_dropdowncontrols.lua", "tests/fake_modelpreview.lua", "tests/fake_audioalerts.lua", "tests/fake_playercontrols.lua", "tests/fake_coolcontrols.lua", "tests/fake_bagcontrols.lua", "tests/fake_statcontrols.lua", "tests/fake_viewercontrols.lua", "tests/fake_capstonecontrols.lua", "tests/fake_smartcontrols.lua", "tests/fake_editsystems.lua", "tests/fake_viewerlayout.lua", "tests/fake_bookcontrols.lua", "tests/fake_tipcontrols.lua", "tests/fake_tutorialbase.lua", "tests/fake_tutorialtalents.lua", "tests/fake_tutorialprofessions.lua", "tests/fake_consolecontrols.lua", "tests/fake_tutorialbags.lua", "tests/fake_padtarget.lua", "tests/fake_gamepadmode.lua", "tests/fake_headercontrols.lua", "tests/fake_barcontrols.lua", "tests/fake_gossipcontrols.lua", "tests/fake_friendcontrols.lua", "tests/fake_navigationcontrols.lua", "tests/fake_keycontrols.lua", "tests/fake_trackingbars.lua", "tests/fake_chatcontrols.lua", "tests/fake_speechcontrols.lua", "tests/fake_itemcontrols.lua", "tests/fake_addoncontrols.lua", "tests/fake_petbar.lua", "tests/fake_settingsnavigation.lua", "tests/fake_spinnercontrols.lua", "tests/fake_chatdock.lua", "tests/fake_compactcontrols.lua", "tests/fake_merchantcontrols.lua", "tests/fake_panelhelpers.lua", "tests/fake_interfacecontrols.lua", "tests/fake_settingsinputs.lua", "tests/fake_editframecontrols.lua", "tests/fake_targetcontrols.lua", "tests/fake_padbars.lua", "tests/fake_padbuttons.lua", "tests/fake_padflyouts.lua", "tests/fake_vignettepins.lua", "tests/fake_mapregions.lua", "tests/fake_mapunits.lua", "tests/fake_mapquests.lua", "tests/fake_worldmapcontrols.lua", "tests/fake_visualalerts.lua", "tests/fake_panelcontrols.lua", "tests/fake_containerframes.lua", "tests/fake_unitpopupshared.lua", "tests/fake_settingsmodel.lua", "tests/fake_settingsregistrar.lua", "tests/fake_combatlogutil.lua", "tests/fake_dialogactions.lua", "tests/fake_targetbars.lua", "tests/fake_actionedit.lua", "tests/fake_itemdialogs.lua", "tests/fake_socialdialogs.lua", "tests/fake_talentdisplay.lua", "tests/fake_lfgbrowse.lua", "tests/fake_menucallbacks.lua", "tests/fake_unitindicators.lua", "tests/fake_listviewextent.lua", "tests/fake_canvasdetail.lua", "tests/fake_widgetactions.lua", "tests/fake_slicebuttons.lua", "tests/fake_popupdifficulty.lua", "tests/fake_widgetrows.lua", "tests/fake_popupsocial.lua", "tests/fake_popuploot.lua", "tests/fake_bnetfriends.lua", "tests/fake_channelactions.lua", "tests/fake_questdetails.lua", "tests/fake_accessibility.lua", "tests/fake_stockindicators.lua", "tests/fake_socialcommands.lua", "tests/fake_poibutton.lua", "tests/fake_windows.lua", "tests/fake_scrolllist.lua", "tests/fake_scrolldrag.lua", "tests/fake_spellsearch.lua", "tests/fake_chatconfig.lua", "tests/fake_flowcontainer.lua", "tests/fake_unitposition.lua", "tests/fake_channelframe.lua", "tests/fake_searchboxlist.lua", "tests/fake_portraitframe.lua", "tests/fake_widgetcontainer.lua", "tests/fake_gameevent.lua", "tests/fake_gameevent_start.lua", "tests/fake_gameevent_group.lua", "tests/fake_gameevent_player.lua", "tests/fake_compact.lua", "tests/fake_aura_container.lua", "tests/fake_popup.lua", "tests/fake_defaults.lua", "tests/fake_blizzard.lua", "tests/fake_encoding.lua", "tools/clients/widget-returns.json", "tools/clients/templates.json", "tools/clients/frame-fields.json",
              "requirements.txt", "tools/ct_tui.py", "requirements-tui.txt", "tools/events/era.json", "tools/events/forever.json", "tools/clients/era.json", "tools/clients/forever.json",
              "tests/manifests/README.md") + tuple("docs/" + n for n in sorted(os.listdir(os.path.join(ROOT, "docs"))) if n.endswith(".md"))
    VERIFY = os.path.join(ROOT, "skills", "ct-verify")

    def make(self, dest, **env):
        return subprocess.run(["make", "install-skill", "SKILL_DIR=" + dest], cwd=ROOT, capture_output=True, text=True,
                              env=dict(os.environ, **env))

    def test_install_copies_skill_and_bundle_and_replaces_stale_copy(self):
        with tempfile.TemporaryDirectory() as d:
            dest = os.path.join(d, "ct-test-plan")
            os.makedirs(dest)
            with open(os.path.join(dest, "stale.txt"), "w") as f:
                f.write("old")
            self.assertEqual(self.make(d, SKILL_NO_VENV="1").returncode, 0)
            self.assertFalse(os.path.exists(os.path.join(dest, "stale.txt")))
            self.assertFalse(os.path.exists(os.path.join(dest, ".ct-root")))
            for name in os.listdir(self.SRC):
                with open(os.path.join(self.SRC, name), "rb") as a, open(os.path.join(dest, name), "rb") as b:
                    self.assertEqual(a.read(), b.read(), name)
            for rel in self.BUNDLE:
                with open(os.path.join(ROOT, rel), "rb") as a, open(os.path.join(dest, "ct", rel), "rb") as b:
                    self.assertEqual(a.read(), b.read(), rel)
            with open(os.path.join(ROOT, "CheckThat", "CheckThat_Vanilla.toc"), encoding="utf-8") as f:
                version = re.search(r"^## Version:\s*(\S+)", f.read(), re.M).group(1)
            with open(os.path.join(dest, "ct", "VERSION"), encoding="utf-8") as f:
                self.assertEqual(f.read().strip(), version)
            self.assertEqual([n for n in os.listdir(d) if n.startswith(".ct-test-plan.") or n.startswith(".ct-verify.")], [])
            for name in os.listdir(self.VERIFY):
                with open(os.path.join(self.VERIFY, name), "rb") as a, open(os.path.join(d, "ct-verify", name), "rb") as b:
                    self.assertEqual(a.read(), b.read(), name)

    def test_census_manifests_are_never_bundled(self):
        planted = os.path.join(ROOT, "tests", "manifests", "zz-bundle-test.json")  # ignored by Git, removed below
        with open(planted, "w", encoding="utf-8") as f:
            f.write('{"format": 1, "addons": ["Private"]}')
        try:
            with tempfile.TemporaryDirectory() as d:
                self.assertEqual(self.make(d, SKILL_NO_VENV="1").returncode, 0)
                self.assertEqual(os.listdir(os.path.join(d, "ct-test-plan", "ct", "tests", "manifests")), ["README.md"])
            with tempfile.TemporaryDirectory() as d:
                r = subprocess.run(["make", "build-plugin", "PLUGIN_DIR=" + d], cwd=ROOT, capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(os.listdir(os.path.join(d, "skills", "plan", "ct", "tests", "manifests")), ["README.md"])
        finally:
            os.remove(planted)

    def write_sv(self, root, body):
        sv = os.path.join(root, "src", "Account", "A", "SavedVariables"); os.makedirs(sv, exist_ok=True)
        with open(os.path.join(sv, "CheckThat.lua"), "w") as fh:
            fh.write(body)
        return os.path.join(root, "src")

    def installed_collect(self, d, sib, body):
        tool = os.path.join(d, "ct-test-plan", "ct", "tools", "ct.py")
        dest = os.path.join(sib, "evidence")
        r = subprocess.run([sys.executable, tool, "collect", "--src", self.write_sv(sib, body), "--dest", dest],
                           capture_output=True, text=True, cwd=sib)
        return r, dest

    RUN = 'CheckThatDB = {["runs"] = {["KeepThat-1"] = {["revision"] = 3, ["steps"] = {["a.1"] = {["verdict"] = "pass"}}, ["order"] = {"a.1"}}}}\n'

    def test_installed_collect_decodes_from_a_sibling_directory(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.make(d, SKILL_NO_VENV="1").returncode, 0)
            sib = os.path.join(d, "sibling"); os.makedirs(sib)
            r, dest = self.installed_collect(d, sib, self.RUN)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            with open(os.path.join(dest, "runs", "KeepThat-1", "r3.json")) as fh:
                run = json.load(fh)
            self.assertEqual(run["revision"], 3)
            self.assertEqual(run["steps"]["a.1"]["verdict"], "pass")
            self.assertFalse(os.path.exists(os.path.join(d, "ct-test-plan", "ct", "evidence")), "evidence stays outside the bundle")
            r2, _ = self.installed_collect(d, sib, self.RUN)
            self.assertEqual(r2.returncode, 0, "the same revision again is not a failure")
            self.assertIn("0 new run revisions", r2.stdout)

    def test_installed_collect_reports_a_decode_failure(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.make(d, SKILL_NO_VENV="1").returncode, 0)
            sib = os.path.join(d, "sibling"); os.makedirs(sib)
            r, dest = self.installed_collect(d, sib, "CheckThatDB = {\n")
            self.assertEqual(r.returncode, 1)
            self.assertIn("could not decode", r.stderr)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_installed_tools_run_without_the_checkout(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.make(d, SKILL_NO_VENV="1").returncode, 0)
            dest = os.path.join(d, "ct-test-plan")
            r = subprocess.run([sys.executable, os.path.join(dest, "ct", "tools", "ct.py"), "validate",
                                os.path.join(dest, "example.yaml")], capture_output=True, text=True, cwd=d)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("ok", r.stdout)
            fx = os.path.join(d, "fx"); os.makedirs(fx)
            shutil.copy(os.path.join(ROOT, "tests", "fixtures", "replay-sv", "KeepThatDB.lua"), fx)
            rp = subprocess.run([sys.executable, os.path.join(dest, "ct", "tools", "ct.py"), "replay", os.path.join(dest, "example.yaml"), "--sv", fx],
                                capture_output=True, text=True, cwd=d)   # the bundle holds the luajit driver and Evidence.lua
            self.assertIn(rp.returncode, (0, 1), rp.stdout + rp.stderr)
            self.assertIn("<testsuite ", rp.stdout)
            v = subprocess.run([sys.executable, os.path.join(dest, "ct", "tools", "ct_tui.py")], capture_output=True, text=True, cwd=d)   # no terminal, no Textual needed
            self.assertEqual(v.returncode, 2, v.stdout + v.stderr)
            self.assertIn("needs a terminal", v.stderr)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_installed_replay_and_offline_run_from_another_folder(self):
        # The bundle must replay a plan and run an offline block with no CheckThat checkout beside it.
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.make(d, SKILL_NO_VENV="1", BIN_DIR=os.path.join(d, "bin")).returncode, 0)
            ctpy = os.path.join(d, "ct-test-plan", "ct", "tools", "ct.py")
            work = os.path.join(d, "work"); os.makedirs(work)
            run = lambda *args: subprocess.run([sys.executable, ctpy] + list(args), capture_output=True, text=True, cwd=work)
            example = os.path.join(d, "ct-test-plan", "example.yaml")
            r = run("replay-flow", example)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("replay ok", r.stdout)
            fx = os.path.join(d, "fixtures"); shutil.copytree(os.path.join(ROOT, "tests", "fixtures"), fx)
            r = run("offline", os.path.join(fx, "offline-plan", "plan.yaml"), "--addons", fx)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("offline: 5 passed, 0 failed", r.stderr)
            r = subprocess.run([sys.executable, ctpy, "test", "--client", "era", "--name", "saved count"], capture_output=True, text=True, cwd=os.path.join(fx, "TestedAddon"))   # #273: ct test in the addon's folder (the installed-copy smoke)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("test: 1 passed, 0 failed", r.stdout)
            self.assertEqual(os.listdir(work), [], "nothing is written to the working folder")

    @unittest.skipIf(os.name == "nt", "the launcher is a shell script and the link needs a POSIX shell")
    def test_bin_dir_links_a_launcher_that_finds_the_skill_python(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.make(d, SKILL_NO_VENV="1", BIN_DIR=os.path.join(d, "bin")).returncode, 0)
            py = os.path.join(d, "ct-test-plan", ".venv", "bin"); os.makedirs(py)
            with open(os.path.join(py, "python"), "w") as f:   # the skill's private Python
                f.write('#!/bin/sh\nexec "%s" "$@"\n' % sys.executable)
            os.chmod(os.path.join(py, "python"), 0o755)
            r = subprocess.run([os.path.join(d, "bin", "ct"), "validate", os.path.join(d, "ct-test-plan", "example.yaml")],
                               capture_output=True, text=True, cwd=d, env=dict(os.environ, PATH="/usr/bin:/bin"))
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("ok", r.stdout)

    def test_bin_dir_is_refused_when_it_is_unexpanded_or_inside_the_checkout(self):
        with tempfile.TemporaryDirectory() as d:
            for bad in ("~/x", os.path.join(ROOT, "zz-bin-test")):
                r = self.make(d, SKILL_NO_VENV="1", BIN_DIR=bad)
                self.assertNotEqual(r.returncode, 0, bad)
                self.assertIn("BIN_DIR", r.stderr)
            shutil.rmtree(os.path.join(ROOT, "zz-bin-test"), ignore_errors=True)

    def make_agent(self, home, *args, codex_home=None, **env):
        e = dict(os.environ, HOME=home, SKILL_NO_VENV="1", **env)
        if codex_home is None:
            e.pop("CODEX_HOME", None)
        else:
            e["CODEX_HOME"] = codex_home
        return subprocess.run(["make", "install-skill"] + list(args), cwd=ROOT, capture_output=True, text=True, env=e)

    def assert_installed(self, root):
        self.assertTrue(os.path.isfile(os.path.join(root, "ct-test-plan", "SKILL.md")), root)
        self.assertTrue(os.path.isfile(os.path.join(root, "ct-test-plan", "ct", "VERSION")), root)
        self.assertTrue(os.path.isfile(os.path.join(root, "ct-verify", "SKILL.md")), root)

    def test_agent_installs_to_user_scope_for_claude_codex_and_agy(self):
        with tempfile.TemporaryDirectory() as home:
            r = self.make_agent(home)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assert_installed(os.path.join(home, ".claude", "skills"))
            self.assertFalse(os.path.exists(os.path.join(home, ".codex")))
            self.assertFalse(os.path.exists(os.path.join(home, ".gemini")))

            r = self.make_agent(home, "AGENT=codex")
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assert_installed(os.path.join(home, ".codex", "skills"))

            custom_codex = os.path.join(home, "custom-codex")
            r = self.make_agent(home, "AGENT=codex", codex_home=custom_codex)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assert_installed(os.path.join(custom_codex, "skills"))

            r = self.make_agent(home, "AGENT=agy")
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assert_installed(os.path.join(home, ".gemini", "config", "skills"))

    def test_agent_all_and_lists_install_multiple_user_scopes_and_link_bin(self):
        with tempfile.TemporaryDirectory() as home:
            r = self.make_agent(home, "AGENT=codex,agy")
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertFalse(os.path.exists(os.path.join(home, ".claude")))
            self.assert_installed(os.path.join(home, ".codex", "skills"))
            self.assert_installed(os.path.join(home, ".gemini", "config", "skills"))

        with tempfile.TemporaryDirectory() as home:
            bin_dir = os.path.join(home, "bin")
            r = self.make_agent(home, "AGENT=all", "BIN_DIR=" + bin_dir)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assert_installed(os.path.join(home, ".claude", "skills"))
            self.assert_installed(os.path.join(home, ".codex", "skills"))
            self.assert_installed(os.path.join(home, ".gemini", "config", "skills"))
            self.assertTrue(os.path.isfile(os.path.join(bin_dir, "ct")))
            if os.name != "nt":
                self.assertTrue(os.path.islink(os.path.join(bin_dir, "ct")))

    def test_unknown_agent_is_refused_before_installing_anything(self):
        with tempfile.TemporaryDirectory() as home:
            r = self.make_agent(home, "AGENT=codex,bogus")
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("unknown AGENT", r.stderr)
            self.assertFalse(os.path.exists(os.path.join(home, ".codex")))

    def test_skill_dir_overrides_agent_and_refuses_unexpanded_tilde(self):
        with tempfile.TemporaryDirectory() as home:
            custom = os.path.join(home, "custom-skills")
            r = self.make_agent(home, "AGENT=agy", "SKILL_DIR=" + custom)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assert_installed(custom)
            self.assertFalse(os.path.exists(os.path.join(home, ".gemini")))

            r = self.make_agent(home, "SKILL_DIR=~/x")
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("SKILL_DIR", r.stderr)

    def test_flow_overlaps_clients_and_keeps_failures_in_display_order(self):
        from threading import Barrier
        started = Barrier(2, timeout=3)
        plan = good()
        del plan["sections"][0]["clients"]
        def replay(cmd, root):
            started.wait()
            return subprocess.CompletedProcess(cmd, int(cmd[-1] == "11507"), "a.1 pass\na.2 pass\n", "")
        with unittest.mock.patch.object(ct, "run_luajit", side_effect=replay):
            code, text = ct.replay_flow(plan)
        self.assertEqual(code, 1)
        self.assertLess(text.index("== forever-camelot"), text.index("== classic-era"))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_replay_flow_runs_each_client_and_every_step_runs_on_one(self):
        p = good(); p["sections"][0]["clients"] = ["classic-era"]
        code, text = ct.replay_flow(p)
        self.assertEqual(code, 0, text)
        self.assertIn("== classic-era", text); self.assertIn("== forever-camelot", text)
        self.assertNotIn("no client ran", text)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_replay_flow_names_a_step_whose_window_sits_near_the_cap(self):
        # #260: an absence check exact only because the log is below its cap, with fewer than the margin to spare.
        def plan(cap):
            p = good(); p["logs"]["debug"]["cap"] = cap
            steps = p["sections"][0]["steps"]
            steps[0]["assertions"] = [{"kind": "log", "source": "debug", "contains": "x", "count": {"exactly": 8}}]
            steps[1]["verify"] = ["player", "assertions"]
            steps[1]["assertions"] = [{"kind": "log", "source": "debug", "contains": "x", "label": "x"},
                                      {"kind": "log", "source": "debug", "contains": "boom", "absent": True, "label": "no boom"}]
            return p
        code, text = ct.replay_flow(plan(12))
        self.assertEqual(code, 0, text)
        self.assertIn('warning: a.2: fragile log window (debug) for the check "no boom": the window was exact only because '
                      "the log held 9 of its 12 lines, 3 to spare (margin 10)", text)
        code, text = ct.replay_flow(plan(300))
        self.assertEqual(code, 0, text)
        self.assertNotIn("fragile", text)

    def test_failed_dependency_install_keeps_the_earlier_copy(self):
        with tempfile.TemporaryDirectory() as d:
            dest = os.path.join(d, "ct-test-plan")
            os.makedirs(dest)
            with open(os.path.join(dest, "keep.txt"), "w") as f:
                f.write("old")
            r = self.make(d, PIP_INDEX_URL="http://127.0.0.1:9/simple", PIP_RETRIES="0", PIP_TIMEOUT="1",
                          PIP_DISABLE_PIP_VERSION_CHECK="1")
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("installing PyYAML and jsonschema failed", r.stderr + r.stdout)
            self.assertTrue(os.path.exists(os.path.join(dest, "keep.txt")))
            self.assertEqual([n for n in os.listdir(d) if n.startswith(".ct-test-plan.")], [])

    def test_install_refuses_a_folder_inside_the_checkout(self):
        inside = os.path.join(ROOT, "skills")
        before = sorted(os.listdir(self.SRC))
        r = self.make(inside, SKILL_NO_VENV="1")
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(sorted(os.listdir(self.SRC)), before)
        self.assertTrue(os.path.exists(os.path.join(self.SRC, "SKILL.md")))


@unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
class ToolkitQuickStart(unittest.TestCase):
    """#284: the starter addon in the published toolkit zip passes the commands its README gives, from an unzipped copy
    outside the checkout, with only shipped files."""

    def test_the_starter_addon_runs_from_an_unzipped_toolkit(self):
        with tempfile.TemporaryDirectory() as d:
            made = subprocess.run(["make", "build-toolkit", "TOOLKIT_DIR=" + os.path.join(d, "out", "toolkit")], cwd=ROOT,
                                  capture_output=True, text=True)
            self.assertEqual(made.returncode, 0, made.stdout + made.stderr)
            zips = [n for n in os.listdir(os.path.join(d, "out")) if n.endswith(".zip")]
            self.assertEqual(len(zips), 1, zips)
            unzipped = os.path.join(d, "unzipped")
            with zipfile.ZipFile(os.path.join(d, "out", zips[0])) as z:
                z.extractall(unzipped)
            ct_root = os.path.join(unzipped, "ct-test-plan", "ct")
            work = os.path.join(d, "work"); os.makedirs(work)
            shutil.copytree(os.path.join(ct_root, "examples", "HelloCT"), os.path.join(work, "HelloCT"))
            run = lambda *args: subprocess.run([sys.executable, "-I", os.path.join(ct_root, "tools", "ct.py")] + list(args),
                                               capture_output=True, text=True, cwd=work)
            r = run("test", "HelloCT")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("ok    era      tests/test_bags.lua  a bag update is counted", r.stdout)
            self.assertIn("ok    forever  tests/test_bags.lua  a bag update is counted", r.stdout)
            self.assertIn("test: 4 passed, 0 failed", r.stdout)
            r = run("validate", "HelloCT/plans/hello.yaml", "--addon-src", "HelloCT")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertEqual(r.stdout.strip(), "ok", "no warning")
            self.assertNotIn("warning", r.stderr)
            r = run("offline", "HelloCT/plans/hello.yaml", "--addons", ".", "--client", "both")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("offline: 6 passed, 0 failed", r.stderr)
            self.assertIn('failures="0"', r.stdout)
            r = run("replay-flow", "HelloCT/plans/hello.yaml")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertEqual(r.stdout.count("replay ok"), 2, "both clients")
            r = run("compile", "HelloCT/plans/hello.yaml", "-o", "build/hello.ct")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertTrue(os.path.getsize(os.path.join(work, "build", "hello.ct")) > 0, "build/hello.ct was written")


class ToolkitLinks(unittest.TestCase):
    """#284: every relative Markdown link and anchor in the bundled docs resolves inside the unzipped toolkit."""

    @staticmethod
    def slug(heading):
        text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", heading.strip())
        text = text.replace("`", "").replace("*", "")
        text = re.sub(r"[^\w\- ]", "", text.lower())
        return text.replace(" ", "-")

    @classmethod
    def anchors(cls, path):
        seen, out, fenced = {}, set(), False
        with open(path, encoding="utf-8") as f:
            for line in f:
                if line.lstrip().startswith(("```", "~~~")):
                    fenced = not fenced
                    continue
                m = None if fenced else re.match(r"#{1,6}\s+(.*?)\s*#*\s*$", line)
                if m:
                    s = cls.slug(m.group(1))
                    n = seen.get(s, 0)
                    seen[s] = n + 1
                    out.add(s if n == 0 else "%s-%d" % (s, n))
                out.update(re.findall(r'<a (?:name|id)="([^"]+)"', line))
        return out

    @staticmethod
    def links(path):
        text, fenced, out = "", False, []
        with open(path, encoding="utf-8") as f:
            for line in f:
                if line.lstrip().startswith(("```", "~~~")):
                    fenced = not fenced
                    continue
                if not fenced:
                    line = re.sub(r"`[^`]*`", "", line)
                    out += re.findall(r"\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)", line)
                    m = re.match(r"\s*\[[^\]]+\]:\s*(\S+)", line)
                    if m:
                        out.append(m.group(1))
        return out

    def test_every_relative_link_and_anchor_in_the_bundled_pages_resolves(self):
        with tempfile.TemporaryDirectory() as d:
            made = subprocess.run(["make", "build-toolkit", "TOOLKIT_DIR=" + os.path.join(d, "out", "toolkit")], cwd=ROOT,
                                  capture_output=True, text=True)
            self.assertEqual(made.returncode, 0, made.stdout + made.stderr)
            root = os.path.join(d, "out", "toolkit")
            pages = []
            for base, dirs, files in os.walk(root):
                parts = os.path.relpath(base, root).split(os.sep)
                if "CheckThat" in parts or "events" in parts or "clients" in parts or "recordings" in parts or "ctprobe" in parts:
                    continue
                pages += [os.path.join(base, n) for n in files if n.endswith(".md")]
            rels = {os.path.relpath(p, root) for p in pages}
            for need in ("ct-test-plan/SKILL.md", "ct-verify/SKILL.md", "ct-test-plan/ct/docs/test-plan.md", "ct-test-plan/ct/docs/skills.md",
                         "ct-test-plan/ct/examples/HelloCT/README.md", "ct-test-plan/ct/examples/RowCheck/README.md", "ct-test-plan/ct/tests/manifests/README.md",
                         "ct-test-plan/ct/openspec/specs/test-plan-format/spec.md"):
                self.assertIn(need.replace("/", os.sep), rels)
            broken = []
            for page in sorted(pages):
                for link in self.links(page):
                    if re.match(r"([a-z][a-z0-9+.-]*:|//)", link, re.I):
                        continue
                    target, _, frag = link.partition("#")
                    dest = os.path.normpath(os.path.join(os.path.dirname(page), target)) if target else page
                    shown = os.path.relpath(page, root)
                    if not os.path.exists(dest):
                        broken.append("%s: %s does not exist in the bundle" % (shown, link))
                    elif frag and dest.endswith(".md") and frag.lower() not in self.anchors(dest):
                        broken.append("%s: %s has no heading #%s" % (shown, link, frag))
            self.assertEqual(broken, [])

    def test_slug_follows_the_github_rules(self):
        self.assertEqual(self.slug("4c. Revise after a run"), "4c-revise-after-a-run")
        self.assertEqual(self.slug("The `ct test` command, *fast*"), "the-ct-test-command-fast")
        self.assertEqual(self.slug("Good to know - limits"), "good-to-know---limits")


class SVReader(unittest.TestCase):
    FIXTURES = sorted(glob.glob(os.path.join(ROOT, "tests", "fixtures", "sv-edge", "*.lua")) + glob.glob(os.path.join(ROOT, "tests", "fixtures", "replay-sv", "*.lua")))

    def read(self, text):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "X.lua")
            with open(p, "wb") as fh:
                fh.write(text if isinstance(text, bytes) else text.encode())
            return ct.sv_text(p)

    def test_there_are_fixtures(self):
        self.assertGreaterEqual(len(self.FIXTURES), 3)

    def test_string_escapes_and_numbers(self):
        self.assertEqual(self.read(r'A = "q\"b\\c\n\65\x41\z   d"'), r'{"A":"q\"b\\c\nAAd"}')
        self.assertEqual(self.read("A = { 1e15, 999999999999999, 0.5, -3, 0x10, 1e300 }"), '{"A":[1e+15,999999999999999,0.5,-3,16,1e+300]}')
        self.assertEqual(self.read(r'A = "\195\169\240\159\152\128\1"'), r'{"A":"\u00e9\ud83d\ude00\u0001"}')

    def test_long_strings_and_malformed_multibyte_sequences(self):
        block = b"abc" * 20000
        for quote in (b'"', b"'"):
            other = b"'" if quote == b'"' else b'"'
            raw = block + other + b"\\" + quote + b"\\n" + block + b"\x7f\xe2\x82"
            want = block + other + quote + b"\n" + block + b"\x7f"
            self.assertEqual(self.read(b"A = " + quote + raw + quote),
                             json.dumps({"A": want.decode() + "\ufffd\ufffd"}, separators=(",", ":")))
            for suffix in (b"\r", b"\n", b"\\q", b""):
                with self.assertRaisesRegex(ct.SVError, "at byte"):
                    self.read(b"A = " + quote + block + suffix)

    def test_tables_follow_sv2json(self):
        self.assertEqual(self.read("A = {}"), '{"A":[]}')
        self.assertEqual(self.read("A = { 1, 2, x = true }"), '{"A":{"1":1,"2":2,"x":true}}')
        self.assertEqual(self.read('A = { [3] = "c", [1] = "a" }'), '{"A":{"1":"a","3":"c"}}')
        self.assertEqual(self.read("A = { [true] = 1, [1] = 2 }"), '{"A":{"1":2,"true":1}}')

    def test_bad_files_raise(self):
        for bad in ("A = {", 'A = "x', "A = 1 +", "A = f()", r"A = 'a\qb'"):
            with self.assertRaises(ct.SVError, msg=bad):
                self.read(bad)

    def both(self, text):
        """(python text, luajit text or None when luajit is missing, luajit return code) for the same bytes."""
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "X.lua")
            with open(p, "wb") as fh:
                fh.write(text if isinstance(text, bytes) else text.encode())
            py = ct.sv_text(p)
            r = subprocess.run(["luajit", os.path.join(ROOT, "tools", "sv2json.lua"), p], capture_output=True, text=True)
            return py, r

    PARITY = [
        # 1: a child that drops (deeper than 30) leaves a gap, so the table is an object, not an array
        ("sparse after a dropped first element", "A = " + "{" * 30 + "{{}, 2}" + "}" * 30, "[" * 30 + '{"2":2}' + "]" * 30),
        ("array kept when the dropped one is last", "A = " + "{" * 30 + "{1, {}}" + "}" * 30, "[" * 30 + "[1]" + "]" * 30),
        # 2: one tostring for two keys
        ("number and string key", 'A = { [1] = "a", ["1"] = "b" }', '{"A":{"1":"b"}}'),
        ("string key written first", 'A = { ["1"] = "b", [1] = "a" }', '{"A":{"1":"b"}}'),
        ("collision with a neighbour", 'A = { [1] = "a", ["1"] = "b", [2] = "c" }', '{"A":{"1":"b","2":"c"}}'),
        ("boolean and string key", 'A = { [true] = 1, ["true"] = 2 }', '{"A":{"true":2}}'),
        ("two numbers with one text", 'A = { [1e15] = "lo", [1000000000000001] = "hi" }', '{"A":{"1e+15":"hi"}}'),
        # 3: backslash then a line break
        ("backslash CRLF", b'A = "a\\\r\nb"', '{"A":"a\\nb"}'),
        ("backslash LFCR", b'A = "a\\\n\rb"', '{"A":"a\\nb"}'),
        ("backslash CR", b'A = "a\\\rb"', '{"A":"a\\nb"}'),
        ("backslash LF", b'A = "a\\\nb"', '{"A":"a\\nb"}'),
        ("backslash CR then LF-less text", b'A = "a\\\rb\\\nc"', '{"A":"a\\nb\\nc"}'),
    ]

    def test_dropped_children_keys_and_line_breaks_give_one_result(self):
        for name, text, want in self.PARITY:
            py = self.read(text)
            self.assertEqual(py, want if want.startswith("{") else '{"A":%s}' % want, name)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_luajit_reader_gives_the_same_result_on_those_inputs(self):
        for name, text, _ in self.PARITY:
            py, r = self.both(text)
            self.assertEqual(r.returncode, 0, "%s: %s" % (name, r.stderr))
            self.assertEqual(py + "\n", r.stdout, name)

    def test_a_raw_carriage_return_in_a_string_fails(self):
        with self.assertRaises(ct.SVError):
            self.read(b'A = "a\rb"')

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_luajit_readers_refuse_bytecode(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "X.lua")
            made = subprocess.run(["luajit", "-b", "-", p], input=b"A = 1\n", capture_output=True)
            self.assertEqual(made.returncode, 0, made.stderr)
            with open(p, "rb") as fh:
                self.assertTrue(fh.read().startswith(b"\x1bLJ"))
            plan = os.path.join(d, "plan.json")
            with open(plan, "w") as fh:
                fh.write("{}")
            for cmd in (["tools/sv2json.lua", p], ["tools/replay_sv.lua", plan, p]):
                r = subprocess.run(["luajit", os.path.join(ROOT, cmd[0])] + cmd[1:], capture_output=True, text=True)
                self.assertNotEqual(r.returncode, 0, cmd[0])
                self.assertIn("wrong mode", r.stderr, cmd[0])

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_same_json_as_luajit_on_every_fixture(self):
        for path in self.FIXTURES:
            r = subprocess.run(["luajit", os.path.join(ROOT, "tools", "sv2json.lua"), path], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(ct.sv_text(path) + "\n", r.stdout, path)


class Census(unittest.TestCase):
    BODY = ('CheckThatDB = {["global"] = {["census"] = {["build"] = "1.15.9.70576", ["interface"] = 11509, ["date"] = "2026-11-25", '
            '["addons"] = {"CheckThat", "Blizzard_Foo", "SomeAddon"}, '
            '["globals"] = {["CreateFrame"] = "function", ["MenuUtil"] = "table", ["Blizzard_FooX"] = "table", ["SomeAddonLike"] = "table"}, '
            '["truncated"] = {"MenuUtil"}, '
            '["tables"] = {["MenuUtil"] = {["CreateContextMenu"] = "function"}}, '
            '["widgets"] = {["Frame"] = {"SetPoint", "ClearAllPoints"}}, ["unavailable"] = {}}}}\n')

    def tree(self, body):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        sv = os.path.join(d, "src", "Account", "A", "SavedVariables"); os.makedirs(sv)
        with open(os.path.join(sv, "CheckThat.lua"), "w") as fh:
            fh.write(body)
        return d

    def args(self, d, **kw):
        return type("A", (), dict({"src": os.path.join(d, "src"), "wow": None, "o": os.path.join(d, "out"), "diff": None}, **kw))

    def run_census(self, a):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = ct.cmd_census(a)
        return code, out.getvalue(), err.getvalue()

    def test_export_writes_a_manifest_for_the_stored_census(self):
        d = self.tree(self.BODY)
        code, out, _ = self.run_census(self.args(d))
        path = os.path.join(d, "out", "era-1.15.9.70576.json")
        self.assertEqual((code, out), (0, path + "\n"))
        with open(path) as fh: m = json.load(fh)
        self.assertEqual((m["format"], m["client"], m["build"], m["interface"], m["date"]), (1, "era", "1.15.9.70576", 11509, "2026-11-25"))
        self.assertEqual(m["globals"], {"CreateFrame": "function", "MenuUtil": "table", "Blizzard_FooX": "table", "SomeAddonLike": "table"},
                         "the game already left addon names out: nothing is guessed from folder names")
        self.assertEqual(m["truncated"], ["MenuUtil"])
        self.assertEqual(m["tables"], {"MenuUtil": {"CreateContextMenu": "function"}})
        self.assertEqual(m["widgets"], {"Frame": ["ClearAllPoints", "SetPoint"]})
        self.assertEqual((m["unavailable"], m["addons"]), ([], ["CheckThat", "SomeAddon"]))

    def test_unfiltered_census_drops_names_that_start_with_an_addon_folder(self):
        d = self.tree(self.BODY.replace('["unavailable"] = {}', '["unavailable"] = {}, ["unfiltered"] = true')
                      .replace('["SomeAddonLike"] = "table"}', '["SomeAddonLike"] = "table", ["SomeAddonDB"] = "table"}')
                      .replace('["CreateContextMenu"] = "function"}}', '["CreateContextMenu"] = "function"}, ["SomeAddonDB"] = {["x"] = "table"}}'))
        code, out, _ = self.run_census(self.args(d))
        with open(out.strip()) as fh: m = json.load(fh)
        self.assertEqual(m["globals"], {"CreateFrame": "function", "MenuUtil": "table", "Blizzard_FooX": "table"})
        self.assertEqual(m["tables"], {"MenuUtil": {"CreateContextMenu": "function"}})

    def test_rev2_keys_are_decoded(self):
        rev2 = ('["rev"] = 2, ["locale"] = "enUS", ["values"] = {["WOW_PROJECT_ID"] = 2, ["IS_ON"] = true, ["SomeAddonFlag"] = 1}, '
                '["strings"] = {"ERR_NOPE\\31You cannot.\\30OKAY\\31Okay\\30", "SomeAddonText\\31x\\30"}, '
                '["enums"] = {["GameRule"] = {["RPRuleset"] = 214}}, ["keyed"] = {["ITEM_QUALITY_COLORS"] = {["#0"] = "table"}}, '
                '["fields"] = {["ITEM_QUALITY_COLORS.#0"] = {["hex"] = "x", ["r"] = 0.5}}, ["nested"] = {["ITEM_QUALITY_COLORS.#0"] = {["r"] = "number"}}, '
                '["insecureMembers"] = {["C_X.Y"] = "function"}, ["proxies"] = {"SlashCmdList"}, '
                '["frames"] = {["UIParent"] = "Frame;Child,Other", ["Minimap"] = "Minimap,protected", ["Shut"] = "forbidden"}, '
                '["scripts"] = {["Frame"] = {"OnShow"}}, ["templates"] = {"UIPanelButtonTemplate\\31Button\\30NoType\\31\\30"}, '
                '["skipped"] = {"Gone: unreadable"}, ')
        d = self.tree(self.BODY.replace('["unavailable"] = {}', rev2 + '["unavailable"] = {}, ["unfiltered"] = true'))
        code, out, _ = self.run_census(self.args(d))
        with open(out.strip()) as fh: m = json.load(fh)
        self.assertEqual((m["rev"], m["locale"]), (2, "enUS"))
        self.assertEqual(m["values"], {"WOW_PROJECT_ID": 2, "IS_ON": True}, "an addon's name is dropped from an unfiltered census")
        self.assertEqual(m["strings"], {"ERR_NOPE": "You cannot.", "OKAY": "Okay"})
        self.assertEqual(m["enums"], {"GameRule": {"RPRuleset": 214}})
        self.assertEqual(m["keyed"], {"ITEM_QUALITY_COLORS": {"#0": "table"}})
        self.assertEqual(m["fields"]["ITEM_QUALITY_COLORS.#0"], {"hex": "x", "r": 0.5})
        self.assertEqual(m["nested"], {"ITEM_QUALITY_COLORS.#0": {"r": "number"}})
        self.assertEqual((m["insecureMembers"], m["proxies"], m["skipped"]), ({"C_X.Y": "function"}, ["SlashCmdList"], ["Gone: unreadable"]))
        self.assertEqual(m["frames"], {"UIParent": {"kind": "Frame", "keys": ["Child", "Other"]}, "Minimap": {"kind": "Minimap", "protected": True},
                                       "Shut": {"forbidden": True}})
        self.assertEqual((m["scripts"], m["templates"]), ({"Frame": ["OnShow"]}, {"UIPanelButtonTemplate": "Button", "NoType": ""}))
        # A rev 1 record has none of these keys.
        code, out, _ = self.run_census(self.args(self.tree(self.BODY)))
        with open(out.strip()) as fh: m1 = json.load(fh)
        self.assertFalse({"rev", "values", "strings", "frames"} & set(m1))

    def test_rev3_keys_are_decoded_and_the_slice_carries_them(self):
        # #369: fixed client values for offline level 8
        rev3 = ('["rev"] = 3, ["returns"] = {["GetPhysicalScreenSize"] = {["n"] = 2, 2560, 1440}, ["IsMacClient"] = {["n"] = 1, false}}, '
                '["cvars"] = {"minimapZoom\\0310\\030rotateMinimap\\0310\\030"}, ["fonts"] = {["GameFontNormal"] = {"Fonts\\\\F.TTF", 12, ""}}, '
                '["qualityColors"] = {[0] = {0.62, 0.62, 0.62, "ff9d9d9d"}, [3] = {0, 0.44, 0.87, "ff0070dd"}}, ')
        d = self.tree(self.BODY.replace('["unavailable"] = {}', rev3 + '["unavailable"] = {}'))
        code, out, _ = self.run_census(self.args(d))
        with open(out.strip()) as fh: m = json.load(fh)
        self.assertEqual(m["rev"], 3)
        self.assertEqual(m["returns"], {"GetPhysicalScreenSize": [2560, 1440], "IsMacClient": [False]})
        self.assertEqual(m["cvars"], {"minimapZoom": "0", "rotateMinimap": "0"})
        self.assertEqual(m["fonts"], {"GameFontNormal": ["Fonts\\F.TTF", 12, ""]})
        self.assertEqual(m["qualityColors"]["3"], [0, 0.44, 0.87, "ff0070dd"])
        self.assertEqual(m["qualityColors"]["0"], [0.62, 0.62, 0.62, "ff9d9d9d"])
        import client_slice
        g = client_slice.game_data(dict(m, rev=3))
        self.assertEqual(g["returns"]["GetPhysicalScreenSize"], {"n": 2, "v": {"1": 2560, "2": 1440}})
        g2 = client_slice.game_data(dict(m, rev=3, returns={"OneNil": [None], "NilFirst": [None, 5]}))
        self.assertEqual(g2["returns"], {"NilFirst": {"n": 2, "v": {"2": 5}}, "OneNil": {"n": 1, "v": {}}}, "a nil is no JSON null; the count keeps it")
        self.assertNotIn("null", json.dumps(g2["returns"]))
        self.assertEqual((g["cvars"], g["fonts"]["GameFontNormal"][1]), ({"minimapZoom": "0", "rotateMinimap": "0"}, 12))
        self.assertNotIn("returns", client_slice.game_data(dict(m, rev=2)), "a rev 2 census has no rev 3 keys")
        # quality 0 missing: the reader gives 1..8 as a list, and quality 1 stays "1"
        q = ct.census_rev3({"rev": 3, "qualityColors": [[1, 1, 1, "ffffffff"], [0.12, 1, 0, "ff1eff00"]]})["qualityColors"]
        self.assertEqual(q, {"1": [1, 1, 1, "ffffffff"], "2": [0.12, 1, 0, "ff1eff00"]})

    def test_rev4_objtypes_land_on_the_frame_entry_and_old_records_read_as_before(self):
        # #393: a frame's metatable type, only where it differs from its kind
        rec = {"rev": 4, "frames": {"ChatFrame1": "Frame;buttonFrame", "UIParent": "Frame"}, "objTypes": {"ChatFrame1": "ScrollingMessageFrame"}}
        f = ct.census_rev2(rec, lambda n: False)["frames"]
        self.assertEqual(f["ChatFrame1"], {"kind": "Frame", "keys": ["buttonFrame"], "objType": "ScrollingMessageFrame"})
        self.assertEqual(f["UIParent"], {"kind": "Frame"})
        old = ct.census_rev2(dict(rec, rev=3), lambda n: False)["frames"]
        self.assertEqual(old["ChatFrame1"], {"kind": "Frame", "keys": ["buttonFrame"]}, "a rev 3 record has no objType")
        import client_slice
        g = client_slice.game_data({"rev": 4, "frames": {"ChatFrame1": {"kind": "Frame", "objType": "ScrollingMessageFrame"}}})
        self.assertEqual(g["frames"]["ChatFrame1"]["objType"], "ScrollingMessageFrame")

    def test_diff_compares_rev2_values(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        def write(name, m):
            p = os.path.join(d, name)
            with open(p, "w") as fh: json.dump(m, fh)
            return p
        old = write("o.json", {"values": {"A": 1}, "enums": {"E": {"X": 1}}, "frames": {"F": {"kind": "Frame"}}})
        new = write("n.json", {"values": {"A": 2}, "enums": {"E": {"X": 1, "Y": 2}}, "frames": {"F": {"kind": "Button"}}})
        code, out, _ = self.run_census(self.args(d, diff=[old, new]))
        self.assertEqual(out.splitlines(), ["+ enum E.Y (2)", "~ frame F: Frame -> Button", "~ value A: 1 -> 2", "1 added, 0 removed, 2 changed type"])

    def test_forever_client_from_the_interface(self):
        d = self.tree(self.BODY.replace("11509", "16001").replace("1.15.9.70576", "2.5.5.1"))
        code, out, _ = self.run_census(self.args(d))
        self.assertEqual(os.path.basename(out.strip()), "forever-2.5.5.1.json")

    def test_missing_census_says_how_to_make_one(self):
        for body in ("CheckThatDB = {}\n", 'CheckThatDB = {["global"] = {["census"] = {}}}\n'):
            code, out, err = self.run_census(self.args(self.tree(body)))
            self.assertEqual((code, out), (1, ""))
            self.assertIn("Run /ct census, wait for completion, type /reload, then copy SavedVariables again.", err)

    def test_damaged_file_is_an_error(self):
        code, _, err = self.run_census(self.args(self.tree("CheckThatDB = {\n")))
        self.assertEqual(code, 1)
        self.assertIn("could not decode", err)

    def test_diff_lists_added_removed_and_changed(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        def write(name, m):
            p = os.path.join(d, name); 
            with open(p, "w") as fh: json.dump(m, fh)
            return p
        old = write("old.json", {"globals": {"Keep": "function", "Gone": "table", "Shift": "table"}, "tables": {"C_X": {"A": "function"}}, "widgets": {"Frame": ["SetPoint"]}})
        new = write("new.json", {"globals": {"Keep": "function", "New": "function", "Shift": "function"}, "tables": {"C_X": {"A": "function", "B": "function"}}, "widgets": {"Frame": ["SetPoint", "SetThing"]}})
        code, out, _ = self.run_census(self.args(d, diff=[old, new]))
        self.assertEqual(code, 0)
        self.assertEqual(out.splitlines(), ["+ global New (function)", "+ member C_X.B (function)", "+ method Frame:SetThing (function)",
                                           "- global Gone (table)", "~ global Shift: table -> function", "3 added, 1 removed, 1 changed type"])
        code, _, err = self.run_census(self.args(d, diff=[old, os.path.join(d, "none.json")]))
        self.assertEqual(code, 1); self.assertIn("cannot read a manifest", err)


class Doctor(unittest.TestCase):
    """ct.py doctor: where collect looks and why it may find nothing."""
    def game(self, clients=("_classic_era_",), sv=("_classic_era_",), extra=()):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        for c in clients:
            os.makedirs(os.path.join(d, c, "WTF", "Account", "A", "SavedVariables"))
        for c in sv:
            with open(os.path.join(d, c, "WTF", "Account", "A", "SavedVariables", "CheckThat.lua"), "w") as f: f.write("CheckThatDB = {}\n")
        for c in extra:
            os.makedirs(os.path.join(d, c, "WTF"))
        return d

    def test_a_game_folder_lists_each_client_its_files_and_the_ones_it_does_not_read(self):
        d = self.game(clients=("_classic_era_", "_forever_"), sv=("_classic_era_",), extra=("_retail_",))
        lines, found = ct.doctor_report(wow=d, env={})
        text = "\n".join(lines)
        self.assertEqual(found, 1)
        self.assertIn("found " + os.path.join("_classic_era_", "WTF", "Account", "A", "SavedVariables", "CheckThat.lua"), text)
        self.assertRegex(text, r"_forever_: [^\n]+\n  no saved-variables file named", "a client with a WTF folder and no file")
        self.assertIn("_retail_: has a WTF folder, but collect does not read it", text)
        self.assertIn("result: collect would read 1 saved-variables file(s)", text)

    def install(self, d, client, version):
        folder = os.path.join(d, client, "Interface", "AddOns", "CheckThat")
        os.makedirs(folder, exist_ok=True)
        for name in ("CheckThat_Vanilla.toc", "CheckThat_Camelot.toc"):
            with open(os.path.join(folder, name), "w") as f: f.write("## Interface: 11509\n## Version: %s\n" % version)

    def test_the_installed_version_is_compared_with_the_checkout(self):
        mine = ct.toc_version_raw(os.path.join(ROOT, "CheckThat", "CheckThat_Vanilla.toc"))
        d = self.game(clients=("_classic_era_", "_forever_"), sv=())
        self.install(d, "_classic_era_", "0.16.0")
        self.install(d, "_forever_", mine)
        text = "\n".join(ct.doctor_report(wow=d, env={})[0])
        self.assertRegex(text, r"_classic_era_: [^\n]+\n(?:  [^\n]+\n)*?  warning: installed CheckThat 0\.16\.0, checkout %s: copy" % re.escape(mine))
        self.assertIn("installed CheckThat %s, the same as this checkout" % mine, text)
        self.assertEqual(text.count("warning: installed"), 1, "no warning when they match")

    def test_a_missing_install_is_a_note(self):
        d = self.game(clients=("_classic_era_",), sv=())
        text = "\n".join(ct.doctor_report(wow=d, env={})[0])
        self.assertIn("installed CheckThat: none in", text); self.assertNotIn("warning: installed", text)

    def test_a_missing_client_folder_and_a_missing_game_folder_say_why(self):
        d = self.game(clients=("_classic_era_",), sv=())
        text = "\n".join(ct.doctor_report(wow=d, env={})[0])
        self.assertIn("_forever_: no WTF folder at", text); self.assertIn("result: collect would find nothing", text)
        self.assertIn("only after /reload or logout", text)
        lines, found = ct.doctor_report(wow=os.path.join(d, "missing"), env={})
        self.assertEqual(found, 0); self.assertIn("is not a folder", "\n".join(lines))

    def test_src_wins_over_wow_and_the_environment_is_read(self):
        d = self.game()
        wtf = os.path.join(d, "_classic_era_", "WTF")
        lines, found = ct.doctor_report(src=wtf, wow="/nowhere", env={})
        self.assertEqual(found, 1); self.assertIn("wins over the game folder", lines[0]); self.assertNotIn("/nowhere", "\n".join(lines))
        lines, found = ct.doctor_report(env={"CT_WOW": d})
        self.assertEqual(found, 1); self.assertIn("--wow or CT_WOW", lines[0])

    def test_with_nothing_set_it_names_the_options(self):
        old = (ct.default_src, ct.find_wow)
        ct.default_src, ct.find_wow = (lambda: "/no/default"), (lambda: None)
        self.addCleanup(lambda: setattr(ct, "default_src", old[0])); self.addCleanup(lambda: setattr(ct, "find_wow", old[1]))
        lines, found = ct.doctor_report(env={})
        self.assertEqual(found, 0); self.assertIn("pass --wow <game folder>", "\n".join(lines))

    def test_a_plan_changes_the_files_it_looks_for(self):
        d = self.game(sv=())
        with open(os.path.join(d, "_classic_era_", "WTF", "Account", "A", "SavedVariables", "OtherAddon.lua"), "w") as f: f.write("OtherDB = {}\n")
        self.assertEqual(ct.doctor_report(wow=d, env={})[1], 0)
        self.assertEqual(ct.doctor_report(wow=d, env={}, want=(("CheckThat", "OtherAddon"), ()))[1], 1)

    def test_it_looks_at_the_same_client_folders_as_collect(self):
        d = self.game(clients=("_classic_era_", "_forever_"), sv=("_classic_era_", "_forever_"), extra=("_ptr_",))
        text = "\n".join(ct.doctor_report(wow=d, env={})[0])
        for wtf, _ in ct.wow_sources(d)[0]:
            self.assertIn(wtf, text)
        self.assertEqual(len(ct.wow_sources(d)[0]), 2)

    def test_an_unreadable_folder_is_reported_not_raised(self):
        d = self.game(sv=())
        shots = os.path.join(d, "_classic_era_", "Screenshots"); os.makedirs(shots)
        real = os.listdir
        def deny(p):
            if p == shots: raise PermissionError("denied")
            return real(p)
        os.listdir = deny
        self.addCleanup(lambda: setattr(os, "listdir", real))
        self.assertIn("cannot read " + shots, "\n".join(ct.doctor_report(wow=d, env={})[0]))

    def test_the_command_exits_1_when_nothing_is_found(self):
        d = self.game(sv=())
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(ct.main(["doctor", "--wow", d]), 1)
            self.assertEqual(ct.main(["doctor", "--wow", self.game()]), 0)
        self.assertIn("collect would find nothing", out.getvalue())

class StampLag(unittest.TestCase):
    # #336: validate and doctor --tools warn when the addon's AGENTS.md stamp is older than this toolkit's contract.
    NOW = ", ".join("%s %d" % (k, ct.CONTRACT[k]) for k in ("doc", "api", "plan", "offline", "ctx")) if hasattr(ct, "CONTRACT") else ""

    def repo(self, d, text, name="AGENTS.md", sub="src/addon"):
        os.makedirs(os.path.join(d, ".git"))
        os.makedirs(os.path.join(d, sub))
        with open(os.path.join(d, name), "w", encoding="utf-8") as f:
            f.write(text)
        return os.path.join(d, sub)

    def test_older_numbers_are_named_with_the_contract_url(self):
        with tempfile.TemporaryDirectory() as d:
            start = self.repo(d, "# A\n\n## CheckThat\n\nCheckThat integration: doc 3, api %d, plan 2, offline %d, ctx 0\n" % (ct.CONTRACT["api"], ct.CONTRACT["offline"]))
            out = ct.stamp_warnings(start)
        self.assertEqual(len(out), 1, out)
        self.assertIn("doc 3 (toolkit %d)" % ct.CONTRACT["doc"], out[0])
        self.assertIn("plan 2 (toolkit %d)" % ct.CONTRACT["plan"], out[0])
        self.assertIn("ctx 0 (toolkit %d)" % ct.CONTRACT["ctx"], out[0])
        self.assertNotIn("api %d" % ct.CONTRACT["api"], out[0])
        self.assertNotIn("offline", out[0])
        self.assertIn(ct.CONTRACT_URL, out[0])

    def test_current_missing_and_newer_stamps_stay_silent(self):
        for text in ("CheckThat integration: " + self.NOW + "\n", "no stamp here\n",
                     "CheckThat integration: doc 99, api 99, plan 99, offline 99, ctx 99\n"):
            with tempfile.TemporaryDirectory() as d:
                self.assertEqual(ct.stamp_warnings(self.repo(d, text)), [], text)

    def test_claude_md_is_read_when_agents_md_is_missing_and_the_search_stops_at_the_repository(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(len(ct.stamp_warnings(self.repo(d, "CheckThat integration: doc 1, api 1, plan 1, offline 1, ctx 1\n", name="CLAUDE.md"))), 1)
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "AGENTS.md"), "w") as f:   # above the repository root: not this addon's
                f.write("CheckThat integration: doc 1, api 1, plan 1, offline 1, ctx 1\n")
            repo = os.path.join(d, "repo")
            os.makedirs(os.path.join(repo, ".git"))
            self.assertEqual(ct.stamp_warnings(repo), [])

    def test_outside_a_repository_only_the_starting_folder_is_read(self):
        stamp = "CheckThat integration: doc 1, api 1, plan 1, offline 1, ctx 1\n"
        with tempfile.TemporaryDirectory() as d:   # a folder of addon checkouts, not itself a repository
            with open(os.path.join(d, "AGENTS.md"), "w", encoding="utf-8") as f:
                f.write(stamp)
            child = os.path.join(d, "plans"); os.makedirs(child)
            self.assertEqual(ct.stamp_warnings(child), [], "a parent outside any repository is not this addon's")
            self.assertEqual(len(ct.stamp_warnings(d)), 1, "the starting folder is still read")

    def test_validate_prints_the_warning_and_keeps_its_exit_code(self):
        with tempfile.TemporaryDirectory() as d:
            start = self.repo(d, "CheckThat integration: doc 1, api 1, plan 1, offline 1, ctx 1\n")
            path = os.path.join(start, "plan.yaml")
            with open(path, "w") as f:
                f.write(json.dumps(good()))
            old, buf = os.getcwd(), io.StringIO()
            os.chdir(start)
            try:
                with contextlib.redirect_stdout(buf):
                    rc = ct.main(["validate", path])
            finally:
                os.chdir(old)
        self.assertEqual(rc, 0, buf.getvalue())
        self.assertIn("warning: AGENTS.md says", buf.getvalue())
        self.assertTrue(buf.getvalue().rstrip().endswith("ok"), buf.getvalue())

    def test_doctor_tools_section_names_the_stale_stamp(self):
        with tempfile.TemporaryDirectory() as d:
            start = self.repo(d, "CheckThat integration: doc 1, api 1, plan 1, offline 1, ctx 1\n")
            lines = "\n".join(ct.tools_lines(which=lambda n: "/bin/luajit", find_spec=lambda m: object(), cwd=start))
        self.assertIn("AGENTS.md says", lines)


class ToolSetup(unittest.TestCase):
    """ct setup, the per-user Python, the ct doctor tools section and the LuaJIT hint."""
    def fake_run(self, venv_rc=0, pip_rc=0):
        calls = []
        def run(cmd, **kw):
            calls.append(cmd)
            if cmd[1:3] == ["-m", "venv"]:
                os.makedirs(os.path.join(cmd[3], "bin"))
                return subprocess.CompletedProcess(cmd, venv_rc, "", "no venv module" if venv_rc else "")
            return subprocess.CompletedProcess(cmd, pip_rc, "", "network down" if pip_rc else "")
        return run, calls

    def test_setup_builds_beside_the_target_and_renames_it_into_place(self):
        with tempfile.TemporaryDirectory() as d:
            venv = os.path.join(d, "checkthat", "venv")
            run, calls = self.fake_run()
            code, msg = ct.setup_env(venv, python="py", run=run, platform="linux")
            self.assertEqual(code, 0, msg)
            self.assertTrue(os.path.isdir(os.path.join(venv, "bin")))
            self.assertEqual(os.listdir(os.path.dirname(venv)), ["venv"], "no temporary folder left")
            self.assertEqual(calls[1][:4], [os.path.join(calls[0][3], "bin", "python"), "-m", "pip", "install"])
            self.assertEqual(calls[1][-1], os.path.join(ct.ROOT, "requirements.txt"))

    def test_a_failed_setup_keeps_the_earlier_environment_and_names_the_missing_piece(self):
        with tempfile.TemporaryDirectory() as d:
            venv = os.path.join(d, "venv")
            os.makedirs(venv)
            with open(os.path.join(venv, "marker"), "w") as f:
                f.write("old")
            for kw, want in (({"pip_rc": 1}, "network access"), ({"venv_rc": 1}, "venv")):
                run, _ = self.fake_run(**kw)
                code, msg = ct.setup_env(venv, python="py", run=run, platform="linux")
                self.assertEqual(code, 1)
                self.assertIn(want, msg)
                self.assertTrue(os.path.exists(os.path.join(venv, "marker")), "earlier environment kept")
                self.assertEqual(os.listdir(d), ["venv"])

    def test_a_failed_swap_puts_the_earlier_environment_back(self):
        with tempfile.TemporaryDirectory() as d:
            venv = os.path.join(d, "venv")
            os.makedirs(venv)
            open(os.path.join(venv, "marker"), "w").close()
            calls = []
            def rename(a, b):
                calls.append((a, b))
                if len(calls) == 2:
                    raise OSError("locked")
                os.rename(a, b)
            run, _ = self.fake_run()
            code, msg = ct.setup_env(venv, python="py", run=run, platform="linux", rename=rename)
            self.assertEqual(code, 1)
            self.assertIn("earlier environment is kept", msg)
            self.assertTrue(os.path.exists(os.path.join(venv, "marker")))
            self.assertEqual(os.listdir(d), ["venv"])

    def test_setup_builds_from_the_base_python_not_the_venv_it_replaces(self):
        py = ct.base_python()
        self.assertTrue(os.path.isfile(py), py)
        if sys.prefix != sys.base_prefix:   # the suite runs in .venv: the base must lie outside it
            self.assertFalse(os.path.abspath(py).startswith(os.path.abspath(sys.prefix) + os.sep), py)   # no realpath: the venv's python links out

    def test_setup_started_from_the_venv_it_replaces_runs_again_under_the_base_python(self):
        with tempfile.TemporaryDirectory() as d:
            venv = os.path.join(d, "venv"); os.makedirs(venv)
            calls = []
            def run(cmd, env=None, **kw):
                calls.append((cmd, env.get("CT_SETUP_BASE")))
                return subprocess.CompletedProcess(cmd, 0)
            self.assertEqual(ct.cmd_setup(prefix=venv, venv=venv, run=run, env={}), 0)
            self.assertEqual(calls, [([ct.base_python(), os.path.abspath(ct.__file__), "setup"], "1")])
            from unittest import mock
            with mock.patch.object(ct, "setup_env", return_value=(0, "ok")) as setup, contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(ct.cmd_setup(prefix=venv, venv=venv, run=run, env={"CT_SETUP_BASE": "1"}), 0)
                self.assertEqual(ct.cmd_setup(prefix=os.path.join(d, "other"), venv=venv, run=run, env={}), 0)
            self.assertEqual(len(calls), 1, "no second run under the base Python, and none from another prefix")
            self.assertEqual(setup.call_count, 2)

    def test_setup_replaces_an_earlier_environment(self):
        with tempfile.TemporaryDirectory() as d:
            venv = os.path.join(d, "venv")
            os.makedirs(venv)
            open(os.path.join(venv, "marker"), "w").close()
            run, _ = self.fake_run()
            self.assertEqual(ct.setup_env(venv, python="py", run=run, platform="linux")[0], 0)
            self.assertFalse(os.path.exists(os.path.join(venv, "marker")))
            self.assertEqual(os.listdir(d), ["venv"])

    def test_the_user_environment_is_in_the_user_data_folder(self):
        self.assertEqual(ct.user_venv({"XDG_DATA_HOME": "/x"}, "linux"), os.path.join("/x", "checkthat", "venv"))
        self.assertEqual(ct.user_venv({"LOCALAPPDATA": "C:/L"}, "win32"), os.path.join("C:/L", "checkthat", "venv"))
        self.assertEqual(ct.user_venv({}, "darwin"), os.path.join(os.path.expanduser("~"), ".local", "share", "checkthat", "venv"))
        self.assertEqual(ct.venv_python("v", "win32"), os.path.join("v", "Scripts", "python.exe"))

    def test_luajit_hint_names_the_platform_install(self):
        self.assertEqual(ct.luajit_hint("darwin"), "brew install luajit")
        self.assertEqual(ct.luajit_hint("win32"), "scoop install luajit")
        self.assertEqual(ct.luajit_hint("linux", which=lambda n: "/usr/bin/apt-get"), "sudo apt install luajit")
        self.assertIn("package manager", ct.luajit_hint("linux", which=lambda n: None))

    def test_a_missing_luajit_names_its_install_and_doctor(self):
        from unittest import mock
        with tempfile.TemporaryDirectory() as empty, mock.patch.dict(os.environ, {"PATH": empty}):
            with self.assertRaises(ValueError) as e:
                ct.run_luajit(["-v"])
            hint = ct.luajit_hint()   # under the same PATH: on Linux it looks for apt-get
        msg = str(e.exception)
        self.assertTrue(msg.startswith("this command needs luajit, which is not installed"), msg)
        self.assertIn(hint, msg)
        self.assertIn("ct doctor", msg)

    def test_two_builds_of_one_version_name_their_source_commit(self):
        import bundle
        env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t.invalid", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t.invalid",
                   BUNDLE="tool.txt", BUNDLE_DIR="", GIT_CONFIG_GLOBAL=os.devnull)
        with tempfile.TemporaryDirectory() as d:
            repo = Path(d) / "repo"
            (repo / "CheckThat").mkdir(parents=True)
            (repo / "CheckThat" / "CheckThat_Vanilla.toc").write_text("## Version: 1.5.0\n")
            git = lambda *args: subprocess.run(["git", *args], cwd=repo, env=env, check=True, stdout=subprocess.PIPE, text=True).stdout.strip()
            def build(name):
                dest = Path(d) / name
                subprocess.run([sys.executable, os.path.join(ROOT, "tools", "bundle.py"), str(dest)], cwd=repo, env=env, check=True)
                self.assertEqual((dest / "VERSION").read_bytes(), b"1.5.0\n")
                with unittest.mock.patch.object(ct, "ROOT", str(dest)):
                    return ct.tools_build()
            (repo / "tool.txt").write_text("one")
            self.assertEqual(build("no-git"), "1.5.0 (source commit unknown)")
            git("init", "-q"); git("add", "."); git("commit", "-q", "-m", "one")
            first = git("rev-parse", "HEAD")
            self.assertEqual(build("first"), "1.5.0+" + first[:12])
            self.assertEqual((Path(d) / "first" / bundle.COMMIT).read_text(), first + "\n")
            (repo / "tool.txt").write_text("two")
            self.assertEqual(build("changed"), "1.5.0+" + first[:12] + ".modified")
            git("commit", "-q", "-a", "-m", "two")
            self.assertEqual(build("second"), "1.5.0+" + git("rev-parse", "HEAD")[:12])
            (repo / "extra").mkdir(); (repo / "extra" / "new.txt").write_text("new")
            self.assertEqual(build("beside"), "1.5.0+" + git("rev-parse", "HEAD")[:12])  # a file that is not packed
            env["BUNDLE_DIR"] = "extra"
            self.assertEqual(build("untracked"), "1.5.0+" + git("rev-parse", "HEAD")[:12] + ".modified")
            (repo / "inner").mkdir()
            self.assertIsNone(bundle.source_commit(repo / "inner"))  # not this repository's own root

    def test_doctor_tools_section_reports_each_miss_with_its_fix(self):
        lines = "\n".join(ct.tools_lines(which=lambda n: None, find_spec=lambda m: None, platform="darwin"))
        self.assertIn("tools: CheckThat %s" % ct.tools_version(), lines)
        self.assertIn("missing Python packages: PyYAML, jsonschema. Run ct setup", lines)
        self.assertIn("luajit: not found", lines)
        self.assertIn("brew install luajit", lines)
        lines = "\n".join(ct.tools_lines(which=lambda n: "/bin/luajit", find_spec=lambda m: object()))
        self.assertIn("PyYAML and jsonschema found", lines)
        self.assertIn("luajit: /bin/luajit", lines)

    def test_doctor_names_the_blizzard_ui_source_folders_it_can_read(self):
        with tempfile.TemporaryDirectory() as d:
            good = os.path.join(d, "good", "Interface", "AddOns", "Blizzard_SharedXMLBase")
            os.makedirs(good)
            open(os.path.join(good, "Blizzard_SharedXMLBase.toc"), "w").close()
            env = {"CT_UI_SOURCE_ERA": os.path.join(d, "good"), "CT_UI_SOURCE_FOREVER": os.path.join(d, "empty")}
            lines = ct.ui_source_lines(env)
            self.assertEqual(lines[0], "  CT_UI_SOURCE_ERA: %s" % env["CT_UI_SOURCE_ERA"])
            self.assertIn("no Blizzard_SharedXMLBase folder in it", lines[1])
            self.assertEqual(ct.ui_source_lines({}), [])

    def test_doctor_exit_code_ignores_luajit(self):
        with tempfile.TemporaryDirectory() as d:
            sv = os.path.join(d, "WTF", "Account", "A", "SavedVariables")
            os.makedirs(sv)
            with open(os.path.join(sv, "CheckThat.lua"), "w") as f:
                f.write("CheckThatDB = {}\n")
            bin_ = os.path.join(d, "bin"); os.makedirs(bin_)
            fake = os.path.join(bin_, "luajit.exe" if os.name == "nt" else "luajit")   # which() on Windows needs an extension
            with open(fake, "w") as f:
                f.write("#!/bin/sh\n")
            os.chmod(fake, 0o755)
            empty = os.path.join(d, "empty"); os.makedirs(empty)
            for src in (os.path.join(d, "WTF"), os.path.join(d, "missing")):
                codes = []
                for path in (bin_, empty):
                    r = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "ct.py"), "doctor", "--src", src], capture_output=True, text=True,
                                       env=dict(os.environ, PATH=path, CT_WTF="", CT_WOW=""))
                    codes.append(r.returncode)
                    self.assertIn("luajit: " + (bin_ if path == bin_ else "not found"), r.stdout)
                self.assertEqual(codes[0], codes[1], src)
                self.assertEqual(codes[0], 0 if src.endswith("WTF") else 1)

    def test_launcher_prefers_the_private_python_then_the_user_one(self):
        with tempfile.TemporaryDirectory() as d:
            skill = os.path.join(d, "ct-test-plan")
            os.makedirs(os.path.join(skill, "ct", "tools"))
            shutil.copy(os.path.join(ROOT, "tools", "ct"), os.path.join(skill, "ct", "tools", "ct"))
            def fake(path, name):
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w") as f:
                    f.write("#!/bin/sh\necho %s\n" % name)
                os.chmod(path, 0o755)
            fake(os.path.join(skill, ".venv", "bin", "python"), "private")
            fake(os.path.join(d, "data", "checkthat", "venv", "bin", "python"), "user")
            def run():
                return subprocess.run(["sh", os.path.join(skill, "ct", "tools", "ct")], capture_output=True, text=True,
                                      env=dict(os.environ, XDG_DATA_HOME=os.path.join(d, "data"))).stdout.strip()
            self.assertEqual(run(), "private")
            shutil.rmtree(os.path.join(skill, ".venv"))
            self.assertEqual(run(), "user")
            shutil.rmtree(os.path.join(d, "data"))
            fake(os.path.join(d, "local", "checkthat", "venv", "Scripts", "python.exe"), "windows")
            r = subprocess.run(["sh", os.path.join(skill, "ct", "tools", "ct")], capture_output=True, text=True,
                               env=dict(os.environ, XDG_DATA_HOME=os.path.join(d, "data"), LOCALAPPDATA=os.path.join(d, "local")))
            self.assertEqual(r.stdout.strip(), "windows")

class CliErgonomics(unittest.TestCase):
    """Small command-line conveniences (#284): help text, output folders, doctor --tools, the installed-copy warning, the Windows launcher."""
    CT = os.path.join(ROOT, "tools", "ct.py")

    def cli(self, *args, **env):
        return subprocess.run([sys.executable, self.CT] + list(args), capture_output=True, text=True, env=dict(os.environ, **env))

    def test_doctor_compares_both_skills_even_at_the_same_version(self):
        with tempfile.TemporaryDirectory() as d, unittest.mock.patch.object(ct, "tools_ready", return_value=True):
            root = Path(d) / "installed"
            shutil.copytree(Path(ROOT) / "skills", root)
            args = ["doctor", "--tools", "--compare-skills", str(root)]
            plan, verify = root / "ct-test-plan", root / "ct-verify"
            (plan / "ct").mkdir()
            (plan / "ct" / "VERSION").write_text(ct.tools_version())
            self.assertEqual(self.run_main(args)[0], 0)
            (plan / "offline.md").write_text("old guidance")
            (plan / "example.yaml").unlink()
            (verify / "SKILL.md").write_text("old verification")
            code, out, err = self.run_main(args)
            self.assertEqual(code, 1, err)
            for name in ("ct-test-plan/offline.md", "ct-test-plan/example.yaml", "ct-verify/SKILL.md"):
                self.assertIn(name, out)
            self.assertNotIn("old verification", out)
            shutil.rmtree(root / "ct-write-tests")   # an install from before the skill existed
            self.assertIn("ct-write-tests/SKILL.md (missing)", self.run_main(args)[1])

    def test_doctor_accepts_plugin_name_rewrites_and_windows_newlines(self):
        with tempfile.TemporaryDirectory() as d, unittest.mock.patch.object(ct, "tools_ready", return_value=True):
            root = Path(d)
            for old, new in (("ct-test-plan", "plan"), ("ct-verify", "verify"), ("ct-write-tests", "write-tests")):
                dest = root / new
                shutil.copytree(Path(ROOT) / "skills" / old, dest)
                for p in dest.glob("*.md"):
                    text = p.read_text(encoding="utf-8").replace("ct-test-plan", "plan").replace("ct-verify", "verify")
                    if new == "write-tests":
                        text = text.replace("ct-write-tests", "write-tests")
                    p.write_bytes(text.replace("\n", "\r\n").encode())
            args = ["doctor", "--tools", "--compare-skills", d]
            self.assertEqual(self.run_main(args)[0], 0)
            (root / "verify" / "SKILL.md").unlink()
            self.assertEqual(self.run_main(args)[0], 1)

    def test_every_command_has_a_summary_in_the_help(self):
        out = self.cli("--help").stdout
        for cmd in ("validate", "compile", "decode", "from-md", "sv2json", "collect", "report", "import-results"):
            line = next(l for l in out.splitlines() if re.match(r"\s+%s\s" % re.escape(cmd), l)) if re.search(r"^\s+%s\s" % re.escape(cmd), out, re.M) else ""
            self.assertTrue(line.strip() != cmd and line, "%s has no summary in ct --help" % cmd)

    def test_the_writers_create_the_folders_above_their_output(self):
        plan = os.path.join(ROOT, "plans", "selftest.yaml")
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "a", "b", "p.ct")
            self.assertEqual(self.cli("compile", plan, "-o", out).returncode, 0)
            self.assertTrue(os.path.isfile(out))
            md = os.path.join(d, "p.md")
            with open(md, "w") as fh:
                fh.write("# T\n\n## 1. Sec\n\n- [ ] Do it.\n  Check: it works.\n  Log: none.\n")
            yml = os.path.join(d, "c", "d", "p.yaml")
            self.assertEqual(self.cli("from-md", md, "--addon", "KeepThat", "-o", yml).returncode, 0)
            self.assertTrue(os.path.isfile(yml))
            rep = os.path.join(d, "e", "f", "r.json")
            self.assertEqual(self.cli("report", "--dest", os.path.join(d, "ev"), "--format", "json", "--out", rep).returncode, 0)
            self.assertTrue(os.path.isfile(rep))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_replay_and_offline_create_the_folders_above_their_output(self):
        plan = ReplayFixture.plan(ReplayFixture.log(contains="second thing done"))
        with tempfile.TemporaryDirectory() as d:
            import yaml
            path = os.path.join(d, "plan.yaml")
            with open(path, "w") as f:
                yaml.safe_dump(plan, f)
            out = os.path.join(d, "x", "y", "replay.xml")
            self.assertEqual(self.cli("replay", path, "--sv", ReplayFixture.FIXTURE, "-o", out).returncode, 0)
            self.assertTrue(os.path.isfile(out))
        offline = OfflineBlock("test_a_matching_block_passes_and_a_wrong_return_fails")
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "x", "y", "offline.xml")
            r = offline.offline_cli(offline.client_plan(), "-o", out)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertTrue(os.path.isfile(out))

    def test_the_missing_luajit_text_names_every_command_that_needs_it(self):
        lines = "\n".join(ct.tools_lines(which=lambda n: None, find_spec=lambda m: object(), platform="darwin"))
        for cmd in ("replay", "replay-flow", "offline", "drift", "test", "coverage --harness"):
            self.assertIn(cmd, lines)

    def test_doctor_tools_checks_only_the_tools(self):
        ready, missing = (lambda n: "/bin/luajit"), (lambda n: None)
        self.assertTrue(ct.tools_ready(which=ready, find_spec=lambda m: object()))
        self.assertFalse(ct.tools_ready(which=missing, find_spec=lambda m: object()))
        self.assertFalse(ct.tools_ready(which=ready, find_spec=lambda m: None))
        with tempfile.TemporaryDirectory() as d:
            bin_ = os.path.join(d, "bin"); os.makedirs(bin_)
            fake = os.path.join(bin_, "luajit.exe" if os.name == "nt" else "luajit")
            with open(fake, "w") as f:
                f.write("#!/bin/sh\n")
            os.chmod(fake, 0o755)
            path = os.pathsep.join([bin_, os.path.dirname(sys.executable)])
            env = dict(CT_WTF="", CT_WOW="")
            r = self.cli("doctor", "--tools", "--src", os.path.join(d, "missing"), PATH=path, **env)   # no saved variables: doctor alone exits 1
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn(os.path.normcase("luajit: " + fake), os.path.normcase(r.stdout))   # Windows may print .EXE
            self.assertNotIn("saved variables", r.stdout.lower())
            self.assertEqual(self.cli("doctor", "--src", os.path.join(d, "missing"), PATH=path, **env).returncode, 1)   # unchanged
            empty = os.path.join(d, "empty"); os.makedirs(empty)
            r = self.cli("doctor", "--tools", PATH=empty, **env)
            self.assertEqual(r.returncode, 1); self.assertIn("luajit: not found", r.stdout)

    def run_main(self, argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = ct.main(argv)
        return rc, out.getvalue(), err.getvalue()

    def test_the_default_evidence_folder_of_an_installed_copy_gets_a_warning(self):
        with tempfile.TemporaryDirectory() as d, unittest.mock.patch.object(ct, "ROOT", d):
            default = os.path.join(d, "evidence")
            for argv in (["status"], ["report", "--format", "json"], ["status", "--dest", default]):
                rc, out, err = self.run_main(argv)
                self.assertIn("an update replaces its evidence folder", err, argv)
                self.assertIn("--dest", err)
            rc, out, err = self.run_main(["status", "--dest", os.path.join(d, "mine")])
            self.assertNotIn("an update replaces", err)
            os.makedirs(os.path.join(d, ".git"))   # a checkout: no warning
            rc, out, err = self.run_main(["status", "--dest", default])
            self.assertNotIn("an update replaces", err)

    def test_the_installed_warning_follows_the_default_dest_and_leaves_stdout_alone(self):
        with tempfile.TemporaryDirectory() as d, unittest.mock.patch.object(ct, "ROOT", d):
            rc, out, err = self.run_main(["status", "--json"])
            self.assertIn("an update replaces", err)
            self.assertNotIn("an update replaces", out, "the warning goes to stderr only")
            self.assertEqual(json.loads(out)["format"], ct.JSON_FORMAT)
            a = type("A", (), {"cmd": "status", "dest": os.path.join(d, "evidence")})
            self.assertIn("installed copy", ct.installed_dest_warning(a))
            self.assertIsNone(ct.installed_dest_warning(type("A", (), {"cmd": "compile", "dest": os.path.join(d, "evidence")})))
            self.assertIsNone(ct.installed_dest_warning(type("A", (), {"cmd": "replay", "run": None, "dest": os.path.join(d, "evidence")})))
            self.assertIn("installed copy", ct.installed_dest_warning(type("A", (), {"cmd": "replay", "run": "r1", "dest": os.path.join(d, "evidence")})))

    def test_an_offline_block_without_the_client_toc_says_what_to_do(self):
        ob = OfflineBlock("test_a_matching_block_passes_and_a_wrong_return_fails")
        plan = ob.client_plan(tocs={"era": "MockAddon/MockAddon_Vanilla.toc"})
        with self.assertRaises(ValueError) as e:
            ct.offline_plan(plan, os.path.dirname(os.path.dirname(ob.PLAN)), client="forever")
        msg = str(e.exception)
        self.assertIn("no tocs.forever", msg)
        self.assertIn("MockAddon/MockAddon_Vanilla.toc", msg)
        self.assertIn("without --client", msg)
        self.assertIn("tocs.forever: MockAddon/MockAddon_Vanilla.toc", msg)

    def test_the_windows_launcher_is_bundled_and_searches_like_the_shell_launcher(self):
        with open(os.path.join(ROOT, "tools", "ct.cmd"), "rb") as f:
            raw = f.read()
        text = raw.decode()
        self.assertNotIn(b"\n", raw.replace(b"\r\n", b""), "CRLF line ends: cmd needs them for labels and blocks")
        for where in (r"%ROOT%\.venv\Scripts\python.exe", r"%PARENT%\.venv\Scripts\python.exe", r"%LOCALAPPDATA%\checkthat\venv\Scripts\python.exe"):
            self.assertIn(where, text)
        self.assertLess(text.index("py -3"), text.index("\r\npython "), "py before python")
        with open(os.path.join(ROOT, "Makefile"), encoding="utf-8") as f:
            self.assertIn("tools/ct.cmd", next(l for l in f if l.startswith("BUNDLE :=")).split())

    def test_the_windows_launcher_passes_on_the_exit_code_of_ct_py(self):
        # cmd expands %ERRORLEVEL% in a ( ) block when it reads the block, before Python runs, so an exit inside a
        # block would always report the code from before the run. Every exit must sit at the top level.
        depth = 0
        with open(os.path.join(ROOT, "tools", "ct.cmd"), encoding="utf-8") as f:
            for n, line in enumerate(f, 1):
                code = line.strip()
                if code.lower().startswith("rem "):
                    continue
                if code.lower().startswith("exit"):
                    self.assertEqual(depth, 0, "line %d exits inside a ( ) block" % n)
                depth += code.count("(") - code.count(")")
        self.assertEqual(depth, 0)


class Collect(unittest.TestCase):
    def test_sv2json_and_collect_dedupe(self):
        with tempfile.TemporaryDirectory() as d:
            sv = os.path.join(d, "src", "Account", "A", "SavedVariables")
            os.makedirs(sv)
            with open(os.path.join(sv, "CheckThat.lua"), "w") as fh:
                fh.write('CheckThatDB = {["runs"] = {["KeepThat-1"] = {["revision"] = 3, ["steps"] = {}, ["order"] = {}}}}\n')
            with open(os.path.join(sv, "KeepThat.lua"), "w") as fh:
                fh.write('KeepThatDB = {["global"] = {["log"] = {"a", "b"}}}\n')
            dest = os.path.join(d, "dest")
            args = type("A", (), {"src": os.path.join(d, "src"), "dest": dest})
            ct.cmd_collect(args); ct.cmd_collect(args)
            self.assertEqual(len(os.listdir(os.path.join(dest, "sv"))), 2)
            self.assertEqual(os.listdir(os.path.join(dest, "runs", "KeepThat-1")), ["r3.json"])
            self.assertIn("KeepThat-1", ct.report_text(ct.latest_runs(dest)))

    def collect_body(self, body):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        sv = os.path.join(d, "src", "Account", "A", "SavedVariables"); os.makedirs(sv)
        with open(os.path.join(sv, "CheckThat.lua"), "w") as fh:
            fh.write(body)
        return type("A", (), {"src": os.path.join(d, "src"), "dest": os.path.join(d, "dest"), "shots": None})

    def test_malformed_saved_variables_report_a_decode_failure(self):
        self.assertEqual(ct.cmd_collect(self.collect_body("CheckThatDB = {\n")), 1)

    def test_empty_database_and_a_repeat_collect_are_not_failures(self):
        self.assertEqual(ct.cmd_collect(self.collect_body("CheckThatDB = {}\n")), 0)
        a = self.collect_body('CheckThatDB = {["runs"] = {["R-1"] = {["revision"] = 1, ["steps"] = {}, ["order"] = {}}}}\n')
        self.assertEqual(ct.cmd_collect(a), 0)
        self.assertEqual(ct.cmd_collect(a), 0)

    def plan_tree(self, d, plan):
        """A fake WTF with CheckThat's file, a made-up addon whose file name differs from its global, and an unrelated addon."""
        sv = os.path.join(d, "src", "Account", "A", "SavedVariables"); os.makedirs(sv)
        files = {"CheckThat.lua": 'CheckThatDB = {["runs"] = {["R-1"] = {["revision"] = 1, ["steps"] = {}, ["order"] = {}}}}\n',
                 "MadeUpThing.lua": 'MadeUpDB = {["log"] = {"x"}}\nMadeUpCharDB = {}\n',
                 "Unrelated.lua": 'UnrelatedDB = {}\n'}
        for name, body in files.items():
            with open(os.path.join(sv, name), "w") as fh:
                fh.write(body)
        pp = os.path.join(d, "plan.yaml")
        with open(pp, "w") as fh:
            json.dump(plan, fh)
        return type("A", (), {"src": os.path.join(d, "src"), "dest": os.path.join(d, "dest"), "shots": None, "plan": pp})

    def test_plan_names_the_files_to_collect(self):
        plan = {"addon": "MadeUp", "logs": {"debug": {"global": "MadeUpDB", "path": "log", "format": "strings"}}}
        with tempfile.TemporaryDirectory() as d:
            args = self.plan_tree(d, plan)
            with contextlib.redirect_stdout(io.StringIO()) as out, contextlib.redirect_stderr(io.StringIO()) as err:
                self.assertEqual(ct.cmd_collect(args), 0)
            self.assertEqual(sorted(f.split(".")[0] for f in os.listdir(os.path.join(args.dest, "sv"))), ["Account__A__SavedVariables__CheckThat", "Account__A__SavedVariables__MadeUpThing"])
            self.assertEqual(err.getvalue(), "")
            self.assertRegex(out.getvalue(), r"source: Account.A.SavedVariables.MadeUpThing\.lua, modified \d{4}-\d\d-\d\d \d\d:\d\d:\d\d, \d+s ago")
            args.plan = None   # no plan: the default list, which names neither the made-up addon nor the unrelated one
            shutil.rmtree(args.dest)
            with contextlib.redirect_stdout(io.StringIO()):
                ct.cmd_collect(args)
            self.assertEqual(len(os.listdir(os.path.join(args.dest, "sv"))), 1)

    def test_a_plan_global_no_file_defines_is_reported(self):
        plan = {"addon": "MadeUp", "logs": {"a": {"global": "MadeUpDB"}, "b": {"global": "GhostDB"}}}
        with tempfile.TemporaryDirectory() as d:
            args = self.plan_tree(d, plan)
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()) as err:
                self.assertEqual(ct.cmd_collect(args), 0)
            self.assertIn("GhostDB", err.getvalue())
            self.assertNotIn("MadeUpDB", err.getvalue())

    def test_shot_slack_widens_or_narrows_the_window(self):
        files = (("edge.jpg", 1062), ("far.jpg", 1065))   # attempt a runs 1000 to 1060
        for slack, copied, loose in ((2, ["a__edge.jpg"], 1), (0, [], 2), (10, ["a__edge.jpg", "a__far.jpg"], 0)):
            with tempfile.TemporaryDirectory() as d:
                shots, dest, args = self.shot_setup(d, files)
                args.shot_slack = slack
                with contextlib.redirect_stdout(io.StringIO()):
                    ct.cmd_collect(args)
                got = os.path.join(dest, "runs", "R-1", "shots")
                self.assertEqual(sorted(f for f in (os.listdir(got) if os.path.isdir(got) else []) if f.startswith("a__")), copied, slack)
                self.assertEqual(len(ct.collect_shots(dest, shots, slack=slack)[1]), loose, slack)

    def test_wow_folder_collects_each_client(self):
        with tempfile.TemporaryDirectory() as d:
            for c, rev in (("_classic_era_", 1), ("_forever_", 2)):
                sv = os.path.join(d, "wow", c, "WTF", "Account", "A", "SavedVariables"); os.makedirs(sv)
                with open(os.path.join(sv, "CheckThat.lua"), "w") as fh:
                    fh.write('CheckThatDB = {["runs"] = {["R-%d"] = {["revision"] = %d, ["steps"] = {}, ["order"] = {}}}}\n' % (rev, rev))
            os.makedirs(os.path.join(d, "wow", "_retail_", "WTF", "Account", "A", "SavedVariables"))
            dest = os.path.join(d, "dest")
            args = type("A", (), {"src": None, "wow": os.path.join(d, "wow"), "dest": dest, "shots": None})
            ct.cmd_collect(args)
            self.assertEqual(sorted(os.listdir(os.path.join(dest, "runs"))), ["R-1", "R-2"])
            self.assertEqual(len(os.listdir(os.path.join(dest, "sv"))), 2)
            args.wow = os.path.join(d, "nothing")
            with self.assertRaises(SystemExit):
                ct.cmd_collect(args)

    def test_find_wow_in_the_usual_place(self):
        with tempfile.TemporaryDirectory() as d:
            sv = os.path.join(d, "World of Warcraft", "_forever_", "WTF", "Account", "A", "SavedVariables"); os.makedirs(sv)
            with open(os.path.join(sv, "CheckThat.lua"), "w", encoding="utf-8") as fh:
                fh.write('CheckThatDB = {["runs"] = {["R-9"] = {["revision"] = 1, ["steps"] = {}, ["order"] = {}}}}\n')
            dest = os.path.join(d, "dest")
            args = type("A", (), {"src": None, "wow": None, "dest": dest, "shots": None})
            old_env, old_src = os.environ.get("ProgramFiles"), ct.default_src
            ct.default_src = lambda: os.path.join(d, "none")
            try:
                os.environ["ProgramFiles"] = os.path.join(d, "empty")
                with self.assertRaises(SystemExit) as e:   # nothing found: the message names the flags
                    ct.cmd_collect(args)
                self.assertIn("--wow", str(e.exception))
                os.environ["ProgramFiles"] = d
                self.assertEqual(ct.find_wow(), os.path.join(d, "World of Warcraft"))
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(ct.cmd_collect(args), 0)
                self.assertEqual(os.listdir(os.path.join(dest, "runs")), ["R-9"])
            finally:
                ct.default_src = old_src
                if old_env is None: os.environ.pop("ProgramFiles", None)
                else: os.environ["ProgramFiles"] = old_env

    def test_screenshots_by_attempt_window(self):
        with tempfile.TemporaryDirectory() as d:
            sv = os.path.join(d, "src", "Account", "A", "SavedVariables"); os.makedirs(sv)
            shots = os.path.join(d, "shots"); os.makedirs(shots)
            with open(os.path.join(sv, "CheckThat.lua"), "w") as fh:
                fh.write('CheckThatDB = {["runs"] = {["R-1"] = {["revision"] = 1, ["order"] = {"a"}, ["steps"] = {["a"] = {["verdict"] = "pass", ["attempts"] = {{["n"] = 1, ["started"] = 1000, ["finished"] = 1060, ["verdict"] = "pass"}}}}}}}\n')
            for name, t in (("in.jpg", 1030), ("out.jpg", 5000)):
                p = os.path.join(shots, name); open(p, "wb").close(); os.utime(p, (t, t))
            dest = os.path.join(d, "dest")
            args = type("A", (), {"src": os.path.join(d, "src"), "dest": dest, "shots": shots})
            ct.cmd_collect(args); ct.cmd_collect(args)
            self.assertEqual(os.listdir(os.path.join(dest, "runs", "R-1", "shots")), ["a__in.jpg"])
            self.assertIn("screenshots: a__in.jpg", ct.report_text(ct.latest_runs(dest), dest))

    def shot_setup(self, d, files, extra=""):
        sv = os.path.join(d, "src", "Account", "A", "SavedVariables"); os.makedirs(sv)
        shots = os.path.join(d, "shots"); os.makedirs(shots)
        with open(os.path.join(sv, "CheckThat.lua"), "w") as fh:
            fh.write('CheckThatDB = {["runs"] = {["R-1"] = {["revision"] = 1, ["order"] = {"a", "b"}, ["steps"] = {["a"] = {["verdict"] = "pass", ["attempts"] = {{["n"] = 1, ["started"] = 1000, ["finished"] = 1060, ["verdict"] = "pass"}}}, ["b"] = {["verdict"] = "pending", ["attempts"] = {{["n"] = 1, ["started"] = 2000}}}}}}}\n')
        for name, t in files:
            p = os.path.join(shots, name); open(p, "wb").close(); os.utime(p, (t, t))
        dest = os.path.join(d, "dest")
        return shots, dest, type("A", (), {"src": os.path.join(d, "src"), "dest": dest, "shots": shots})

    def test_a_screenshot_just_outside_a_step_suggests_a_slack(self):
        with tempfile.TemporaryDirectory() as d:
            shots, dest, args = self.shot_setup(d, (("skew.jpg", 1070),))
            with contextlib.redirect_stdout(io.StringIO()) as out:
                ct.cmd_collect(args)
            self.assertIn("try --shot-slack 11", out.getvalue())
        with tempfile.TemporaryDirectory() as d:
            shots, dest, args = self.shot_setup(d, (("late.jpg", 1500),))
            with contextlib.redirect_stdout(io.StringIO()) as out:
                ct.cmd_collect(args)
            self.assertNotIn("--shot-slack", out.getvalue(), "440 s is not clock skew")

    def test_loose_screenshots_are_counted_named_and_kept_on_request(self):
        files = (("in.jpg", 1030), ("edge.jpg", 1062), ("late.jpg", 1500), ("open.jpg", 2800), ("old.jpg", 90000))
        with tempfile.TemporaryDirectory() as d:
            shots, dest, args = self.shot_setup(d, files)
            with contextlib.redirect_stdout(io.StringIO()) as out:
                ct.cmd_collect(args)
            text = out.getvalue()
            self.assertIn("1 screenshot matched no attempt", text)   # late.jpg only: edge is inside the 2 s slack, open is in the 900 s window, old is days away
            self.assertNotIn("late.jpg", text)
            self.assertEqual(sorted(os.listdir(os.path.join(dest, "runs", "R-1", "shots"))), ["a__edge.jpg", "a__in.jpg", "b__open.jpg"])
            args.verbose = True
            with contextlib.redirect_stdout(io.StringIO()) as out:
                ct.cmd_collect(args)   # a second collect still counts the same file and does not call the copied ones loose
            self.assertIn("late.jpg: 440 s from step a of run R-1", out.getvalue())
            self.assertIn("1 screenshot matched no attempt", out.getvalue())
            self.assertFalse(os.path.exists(os.path.join(dest, "runs", "R-1", "unassigned-shots")))
            args.all_shots = True
            with contextlib.redirect_stdout(io.StringIO()):
                ct.cmd_collect(args)
            self.assertEqual(os.listdir(os.path.join(dest, "runs", "R-1", "unassigned-shots")), ["late.jpg"])
            self.assertEqual(ct.run_shots(dest, "R-1").get("unassigned-shots"), None)
            self.assertNotIn("unassigned", ct.report_text(ct.latest_runs(dest), dest))

    def test_nearest_attempt_prefers_the_folder_client_then_the_earliest_run(self):
        with tempfile.TemporaryDirectory() as d:
            dest = os.path.join(d, "dest")
            for rid, client in (("R-2", "classic-era"), ("R-1", "forever-camelot"), ("R-3", "classic-era")):
                p = os.path.join(dest, "runs", rid); os.makedirs(p)
                run = {"runId": rid, "revision": 1, "client": client, "order": ["a"], "steps": {"a": {"verdict": "pass", "attempts": [{"n": 1, "started": 1000, "finished": 1060, "verdict": "pass"}]}}}
                with open(os.path.join(p, "r1.json"), "w") as fh:
                    json.dump(run, fh)
            era = os.path.join(d, "wow", "_classic_era_", "Screenshots"); os.makedirs(era)
            fx = os.path.join(d, "wow", "_forever_", "Screenshots"); os.makedirs(fx)
            for folder in (era, fx):
                p = os.path.join(folder, "late.jpg"); open(p, "wb").close(); os.utime(p, (1500, 1500))
            self.assertEqual(ct.collect_shots(dest, era)[1], [("late.jpg", "R-2", "a", 440)])   # equal gaps: the earliest run of the client
            self.assertEqual(ct.collect_shots(dest, fx)[1], [("late.jpg", "R-1", "a", 440)])

    def test_loose_screenshot_with_no_run_is_not_counted(self):
        with tempfile.TemporaryDirectory() as d:
            shots = os.path.join(d, "shots"); os.makedirs(shots)
            open(os.path.join(shots, "x.jpg"), "wb").close()
            self.assertEqual(ct.collect_shots(os.path.join(d, "dest"), shots, all_shots=True), (0, []))


class RunWarnings(unittest.TestCase):
    def test_each_mismatch_is_named_and_a_missing_field_is_not(self):
        runs = {"R-1": {"addon": "KeepThat", "planTitle": "t", "targetVersion": "0.16.0", "writerVersion": "0.0.1", "planDigest": "aaaa1111"},
                "R-2": {"planTitle": "no fields recorded"}}
        got = ct.run_warnings(runs, "0.17.0", "bbbb2222")
        self.assertTrue(any("R-1" in w and "0.16.0" in w and "0.17.0" in w for w in got), got)
        self.assertTrue(any("R-1" in w and "edits since that run are untested" in w for w in got), got)
        self.assertFalse(any("R-2" in w for w in got), got)
        scoped = ct.run_warnings(dict(runs, **{"R-3": {"addon": "Other", "planTitle": "p", "planDigest": "cccc3333"}}), None, "bbbb2222", "KeepThat", "t")
        self.assertFalse(any("R-3" in w for w in scoped), "another addon's run is not judged against this plan")
        self.assertTrue(any("R-1" in w and "untested" in w for w in scoped))
        two = {"R-%d" % i: {"writerVersion": "0.0.1"} for i in (1, 2)}
        self.assertLessEqual(sum("written by" in w for w in ct.run_warnings(two)), 1, "one warning for each writer version")


class GoldenPlans(unittest.TestCase):
    """The plans the skill ships as its examples must pass what the skill tells authors to run: no validate error or warning,
    compile, a clean flow replay, and partner references that resolve."""
    DIR = os.path.join(ROOT, "skills", "ct-test-plan")
    PLANS = sorted(glob.glob(os.path.join(DIR, "*.yaml")))

    def test_each_example_validates_without_warning_and_compiles(self):
        self.assertTrue(self.PLANS)
        for path in self.PLANS:
            plan = ct.load_yaml(path)
            self.assertEqual(ct.validate(plan), [], path)
            self.assertIsNone(ct.version_warning(plan), path)
            self.assertEqual(ct.card_move_warnings(plan), [], path)
            self.assertEqual(ct.warnings(plan), [], path)
            self.assertEqual(ct.size_warnings(plan), [], path)
            self.assertIn(plan.get("purpose"), ("foundation", "feature"), path + ": the skill sets purpose on every plan")
            self.assertEqual(ct.wording_warnings(plan), [], path)
            self.assertEqual(ct.quality_warnings(plan), [], path)
            self.assertIn("!CT1!", ct.encode(ct.merge_sections(plan)), path)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_each_example_replays_cleanly(self):
        for path in self.PLANS:
            code, text = ct.replay_flow(ct.load_yaml(path))
            self.assertEqual(code, 0, path + "\n" + text)

    def test_partner_references_name_a_real_step(self):
        steps = {os.path.basename(p): {s["id"] for sec in ct.load_yaml(p)["sections"] for s in sec["steps"]} for p in self.PLANS}
        for path in self.PLANS:
            with open(path, encoding="utf-8") as f:
                for name, sid in re.findall(r"([\w.-]+\.yaml) step (\w+(?:\.\w+)*)", f.read()):
                    self.assertIn(sid, steps.get(name, set()), "%s names %s step %s" % (os.path.basename(path), name, sid))


CT_DOCS = ("skills/ct-test-plan/SKILL.md", "skills/ct-test-plan/schema-cheatsheet.md",
           "skills/ct-test-plan/plan-shapes.md", "skills/ct-test-plan/offline.md",
           "skills/ct-test-plan/revise.md", "skills/ct-test-plan/reference.md",
           "skills/ct-verify/SKILL.md", "skills/ct-verify/reference.md", "README.md", "docs/getting-started.md", "docs/setup.md",
           "docs/settings.md", "docs/commands.md", "docs/faq.md", "docs/verification.md", "docs/fixture-notes.md",
           "docs/fixtures.md", "docs/offline-levels.md", "docs/architecture.md",
           "docs/tools-guide.md", "docs/troubleshooting.md", "docs/adopting.md", "docs/addon-tests.md", "docs/recipes.md",
           "docs/authoring-plans.md", "docs/offline-and-recordings.md", "docs/debug-logging.md", "docs/harvesting.md", "docs/skills.md",
           "docs/visual-setup.md", "docs/stock-windows.md")
STOP_WORDS = {"is", "in", "and", "runs", "to", "for", "from", "with", "or", "the", "a", "on", "commands"}


def ct_mentions(text):
    """(command, rest of the line) for each way the docs run the tool: ct.py in prose, a code span that starts with ct
    (or ct.py), and a code block line that starts with ct."""
    out = [(c, r) for c, r in re.findall(r"ct\.py`? ([a-z][\w-]+)([^`\n]*)", text) if c not in STOP_WORDS]
    out += re.findall(r"`(?:[\w.~$-]+/)*ct ([a-z][\w-]+)([^`\n]*)`", text)
    fenced = False
    for line in text.split("\n"):
        if line.lstrip().startswith(("```", "~~~")):
            fenced = not fenced
        elif fenced:
            m = re.match(r"\s*(?:\$ |> )?(?:[\w.$~-]+/)*ct ([a-z][\w-]+)(.*)$", line)
            if m:
                out.append(m.groups())
    return out


class SkillText(unittest.TestCase):
    def test_every_ct_command_the_skills_and_docs_name_exists(self):
        with open(os.path.join(ROOT, "tools", "ct.py"), encoding="utf-8") as f:
            real = set(re.findall(r'sub\.add_parser\("([\w-]+)"', f.read()))
        for path in CT_DOCS:
            with open(os.path.join(ROOT, path), encoding="utf-8") as f:
                named = {c for c, _ in ct_mentions(f.read())}
            self.assertEqual(sorted(named - real), [], path)

    def test_the_mention_finder_reads_prose_spans_and_code_blocks(self):
        text = ("Run ct.py status now. Or `ct test X --addons a` or `$CT/tools/ct offline p`; `/ct log` is a slash command.\n"
                "```\n$ ct validate p.yaml\n  ct.py report --x\nnot ct bogus\n```\nct outside\n")
        self.assertEqual(sorted(c for c, _ in ct_mentions(text)), ["offline", "report", "status", "test", "validate"])


class SkillSplit(unittest.TestCase):
    def test_the_main_text_leaves_checkthat_internals_to_the_reference(self):
        with open(os.path.join(ROOT, "skills", "ct-test-plan", "SKILL.md"), encoding="utf-8") as f:
            main = f.read()
        with open(os.path.join(ROOT, "skills", "ct-test-plan", "reference.md"), encoding="utf-8") as f:
            ref = f.read()
        for internal in ("`Plan.SLASH`", "`LOGS` in `ct.py`", "major*10000"):
            self.assertNotIn(internal, main)
            self.assertIn(internal, ref)
        for section in ("### Supported addons", "### Log sources", "### Version check"):
            self.assertIn(section, ref)
        self.assertIn('in `reference.md`', main)


class ReviseMode(unittest.TestCase):
    def test_skill_states_the_revise_rules(self):
        with open(os.path.join(ROOT, "skills", "ct-test-plan", "SKILL.md"), encoding="utf-8") as f:
            self.assertIn("revise.md", f.read())
        with open(os.path.join(ROOT, "skills", "ct-test-plan", "revise.md"), encoding="utf-8") as f:
            text = f.read()
        for rule in ("# Revise after a run", "**Plan fault.**", "**Addon fault.**", "**Cannot tell.**", "/ct rerun failed", "new run", "ct.py diff",
                     "Never edit addon code unasked", "Never renumber or rename"):
            self.assertIn(rule, text)
        with open(os.path.join(ROOT, "skills", "ct-verify", "SKILL.md"), encoding="utf-8") as f:
            self.assertIn("Revise after a run", f.read())


class SkillFlags(unittest.TestCase):
    DOCS = CT_DOCS

    def flags(self):
        with open(os.path.join(ROOT, "tools", "ct.py"), encoding="utf-8") as f:
            parts = f.read().split("sub.add_parser(")[1:]
        out = {}
        for part in parts:
            name = re.match(r'"([\w-]+)"', part).group(1)
            out[name] = set(re.findall(r'add_argument\("(--[\w-]+)"', part))
        return out

    def test_every_flag_the_docs_name_exists_for_that_command(self):
        real = self.flags()
        self.assertIn("--expect-version", real["report"])
        for path in self.DOCS:
            with open(os.path.join(ROOT, path), encoding="utf-8") as f:
                text = f.read()
            for cmd, rest in ct_mentions(text):
                if cmd not in real:
                    continue
                for flag in re.findall(r"(--[a-z][\w-]*)", rest):
                    self.assertIn(flag, real[cmd], "%s: ct %s names %s" % (path, cmd, flag))


class RunButtonWarning(unittest.TestCase):
    def why(self, action, **extra):
        plan = {"sections": [{"steps": [dict({"id": "a.1", "action": action}, **extra)]}], "macros": [{"id": "m", "text": "\n".join(["/ct version"] * 5)}]}
        return [why for _, why in ct.run_button_warnings(plan)]

    def manual(self, *commands, **extra):
        return self.why({"kind": "manual", "text": "Press Run.", "commands": list(commands)}, **extra)

    def test_the_limits_are_those_of_the_card(self):
        with open(os.path.join(ct.ROOT, "CheckThat", "Model", "App.lua"), encoding="utf-8") as f:
            self.assertIn("App.MAX_COPY = %d\n" % ct.RUN_LINES, f.read())
        with open(os.path.join(ct.ROOT, "CheckThat", "UI", "Card.lua"), encoding="utf-8") as f:
            self.assertIn("MACRO_CHARS = %d " % ct.RUN_CHARS, f.read())

    def test_four_command_lines_fit_and_five_do_not(self):
        self.assertEqual(self.manual(*["/ct version"] * 4), [])
        self.assertIn("5 command lines", self.manual(*["/ct version"] * 5)[0])
        self.assertIn("5 command lines", self.manual("/ct version\n/ct version", *["/ct version"] * 3)[0])
        self.assertIn("5 command lines", self.why({"kind": "secure-macro", "macro": "m"})[0])

    def test_the_kind_of_the_action_decides_what_the_button_runs(self):
        extra = ["/ct version"] * 5
        self.assertEqual(self.why({"kind": "copy-slash", "text": "/reload", "commands": extra}), [])
        self.assertEqual(self.why({"kind": "reload", "commands": extra}), [])
        self.assertIn("5 command lines", self.why({"kind": "secure-macro", "macro": "m", "commands": ["/ct version"]})[0])

    def test_the_joined_length_counts_the_line_breaks(self):
        self.assertEqual(self.manual("/ct " + "a" * 123, "/ct " + "b" * 123), [])
        self.assertIn("256 characters", self.manual("/ct " + "a" * 123, "/ct " + "b" * 124)[0])

    def test_an_automatic_step_warns_and_a_copy_only_step_does_not(self):
        self.assertEqual(self.manual(*["/ct version"] * 5, notes="Copy only: the player pastes each line."), [])
        self.assertEqual(len(self.manual(*["/ct version"] * 5, auto=True)), 1)

    def test_strict_validation_fails_and_names_the_step(self):
        plan = ct.load_yaml(os.path.join(ct.ROOT, "examples", "HelloCT", "plans", "hello.yaml"))
        step = plan["sections"][0]["steps"][-1]
        step["action"] = {"kind": "manual", "text": "Press Run.", "commands": ["/reload"] * 5}
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "p.yaml")
            for code in (1, 0):
                with open(path, "w", encoding="utf-8") as f:
                    json.dump(plan, f)  # JSON is YAML
                with contextlib.redirect_stdout(io.StringIO()) as out:
                    self.assertEqual(ct.main(["validate", path, "--strict"]), code, out.getvalue())
                self.assertEqual("%s: no Run button: 5 command lines" % step["id"] in out.getvalue(), code == 1)
                step["action"]["text"] = "Copy each line, as there is no Run button."


class CardMoveWarning(unittest.TestCase):
    def plan(self, cmds, **extra):
        st = {"id": "a.1", "action": {"kind": "manual", "text": "t", "commands": cmds}}
        st.update(extra)
        return {"sections": [{"steps": [st]}]}

    def test_a_command_that_moves_the_card_is_named(self):
        self.assertEqual(ct.card_move_warnings(self.plan(["/ct version", "/ct pass"])), [("a.1", "/ct pass")])
        self.assertEqual(ct.card_move_warnings(self.plan(["/checkthat Fail"])), [("a.1", "/checkthat Fail")])

    def test_a_second_line_a_macro_body_and_a_case_are_checked(self):
        self.assertEqual(ct.card_move_warnings(self.plan(["/ct version\n/ct next"])), [("a.1", "/ct next")])
        p = self.plan([]); p["macros"] = [{"id": "m", "text": "/ct debug on\n/ct skip"}]; p["sections"][0]["steps"][0]["action"] = {"kind": "secure-macro", "macro": "m"}
        self.assertEqual(ct.card_move_warnings(p), [("a.1", "/ct skip")])
        self.assertEqual(ct.card_move_warnings(self.plan(["/ct pass"], notes="Sent ON PURPOSE.")), [])

    def test_other_commands_and_on_purpose_notes_are_left_alone(self):
        self.assertEqual(ct.card_move_warnings(self.plan(["/ct version", "/ct debug on", "/passport"])), [])
        self.assertEqual(ct.card_move_warnings(self.plan(["/ct pass"], notes="The Pass is sent on purpose.")), [])


class Defaults(unittest.TestCase):
    def test_default_addons_follows_the_layout_and_a_missing_luajit_is_a_clear_error(self):
        from unittest import mock
        with tempfile.TemporaryDirectory() as d:
            root = os.path.join(d, "checkout"); os.makedirs(root)
            with mock.patch.object(ct, "ROOT", root):
                self.assertEqual(ct.default_addons(), os.path.dirname(os.getcwd()), "no .git: an installed skill, the folder above the current one")
                open(os.path.join(root, ".git"), "w").close()   # a linked worktree holds a .git file
                self.assertEqual(ct.default_addons(), d)
        with mock.patch.object(ct.subprocess, "run", side_effect=FileNotFoundError):
            with self.assertRaises(ValueError) as e:
                ct.run_luajit(["x.lua"])
            self.assertIn("luajit", str(e.exception))


class LinesCheck(unittest.TestCase):
    def test_literal_run_is_the_longest_plain_part(self):
        self.assertEqual(ct.literal_run("^%[toast%] shown %d+$"), "[toast] shown ")
        self.assertEqual(ct.literal_run("^%[a%] (x)-?%d+ done$"), " done")
        self.assertEqual(ct.literal_run("^abc?def$"), "def")
        self.assertEqual(ct.literal_run("[xyz]+"), "")

    def test_a_captured_value_in_a_line_is_looked_for_by_its_literal_part(self):
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "A.lua"), "w") as f:
                f.write('Log(("vendor learned: %s (npc %d)"):format(n, id))\nLog("kept the vendor after reload " .. id)\n')
            plan = {"sections": [{"steps": [{"id": "s.1", "assertions": [
                {"kind": "log", "source": "debug", "pattern": "^vendor learned: .- %(npc (%d+)%)", "capture": "npc"}]},
                {"id": "s.2", "assertions": [{"kind": "log", "source": "debug", "contains": "kept the vendor after reload {npc}"},
                                             {"kind": "log", "source": "debug", "pattern": "^kept the vendor after reload {npc}$"}]}]}]}
            found, missing = ct.lines_check(plan, d)
            self.assertEqual(missing, [])
            self.assertEqual([f[2] for f in found][1:], ["kept the vendor after reload", "kept the vendor after reload "])

    def test_a_line_the_source_lacks_is_reported(self):
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "A.lua"), "w") as f:
                f.write('Log("toast", ("shown %d"):format(id))\nReport("KeepThat", "toast.seq", 1)\n')
            plan = {"sections": [{"steps": [{"id": "s.1", "assertions": [
                {"kind": "log", "source": "debug", "pattern": "^%[toast%] shown %d+$", "label": "toast"},
                {"kind": "log", "source": "debug", "equals": "[toast] vanished", "label": "gone"},
                {"kind": "fact", "source": "facts", "addon": "KeepThat", "key": "toast.seq", "op": "ge", "value": 1},
                {"kind": "fact", "source": "facts", "addon": "KeepThat", "key": "toast.nope", "op": "ge", "value": 1}]}]}]}
            found, missing = ct.lines_check(plan, d)
            self.assertEqual([m[2] for m in missing], ["[toast] vanished", "toast.nope"])
            self.assertEqual(len(found), 2)

    def test_a_line_built_from_a_format_string_is_found_across_its_placeholders(self):
        src = self.src(**{"A.lua": 'log(("trigger %s%s%s (bags=%s free)"):format(a, b, c, d))\n'
                                     "log(('cost %5.2f%% of %d'):format(x, y))\nlog((\"%s %s\"):format(a, b))\n"})
        plan = self.plan_for({"kind": "log", "source": "debug", "contains": "trigger go sell (bags="},
                             {"kind": "log", "source": "debug", "contains": "trigger clear (bags=3 free)"},
                             {"kind": "log", "source": "debug", "contains": "cost 12.50% of 7"},
                             {"kind": "log", "source": "debug", "contains": "go sell bags full"},
                             {"kind": "log", "source": "debug", "contains": "abc (bags"})
        found, missing = ct.lines_check(plan, src)
        self.assertEqual([m[2] for m in missing], ["go sell bags full", "abc (bags"],
                         "placeholders alone match nothing, and 6 literal characters are under the floor")
        self.assertEqual(len(found), 3)

    def test_format_tokens_and_match(self):
        toks = ct.format_tokens(['x = ("a%sb%%c%d")'])
        self.assertEqual(toks, [["a", ct.STR_CONV, "b", "%", "c", None]])
        self.assertTrue(ct.format_match("trigger go sell (bags=", ct.format_tokens(['("trigger %s%s%s (bags=%s")'])[0]))
        self.assertFalse(ct.format_match("trigger go sell (bags=", ct.format_tokens(['("trigger %s%s%s (boxes=%s")'])[0]))

    def test_a_placeholder_value_quoted_in_the_same_file_counts_as_proven(self):
        # #342: "popup: " is 7 literal characters, under the floor; the value "cancel" is quoted in the same file
        line = lambda s: {"kind": "log", "source": "debug", "pattern": s}
        plan = self.plan_for(line("^popup: cancel$"), line("-> flagged"), line("^popup: allow$"), line("^popup: other$"))
        d = self.src(**{"Popup.lua": 'Log("popup: %s", kind)\nanswer("cancel")\nLog("items: %s total=%s -> %s", a, b, c)\nrecord("flagged")\n',
                        "Other.lua": 'x = "allow"\n'})
        found, missing = ct.lines_check(plan, d)
        self.assertEqual([m[2] for m in missing], ["popup: allow", "popup: other"],
                         "a value quoted only in another file, or nowhere, proves nothing")
        self.assertEqual([f[2] for f in found], ["popup: cancel", "-> flagged"])

    def test_a_trailing_comment_proves_nothing(self):
        line = lambda s: {"kind": "log", "source": "debug", "equals": s}
        d = self.src(**{"A.lua": 'Log("popup: %s", kind) -- kind is "cancel"\nLog("a -- b is kept here")\n'})
        found, missing = ct.lines_check(self.plan_for(line("popup: cancel"), line("a -- b is kept here")), d)
        self.assertEqual([m[2] for m in missing], ["popup: cancel"])
        self.assertEqual([f[2] for f in found], ["a -- b is kept here"])

    def test_format_match_values(self):
        toks = ct.format_tokens(['("popup: %s")'])[0]
        self.assertFalse(ct.format_match("popup: cancel", toks))
        self.assertTrue(ct.format_match("popup: cancel", toks, {"cancel"}))
        self.assertFalse(ct.format_match("popup: cancelled", toks, {"cancel"}), "a value counts only as a placeholder's whole text")
        self.assertFalse(ct.format_match("popup: cancel", ct.format_tokens(['("pop: %s")'])[0], {"cancel"}))
        F = lambda s: ct.format_tokens(['("%s")' % s])[0]
        self.assertFalse(ct.format_match("popup: flagged", F("%s %s"), {"flagged"}), "free placeholder text is not proven")
        self.assertFalse(ct.format_match("cancel-accept", F("%s-%s"), {"cancel", "accept"}), "under 3 literal characters")
        self.assertFalse(ct.format_match("count: cancel", F("count: %d"), {"cancel"}), "a value counts only for %s and %q")
        self.assertTrue(ct.format_match("-> flagged", F("items: %s total=%s -> %s"), {"flagged"}))
        self.assertTrue(ct.format_match("say: 'cancel'", F("say: '%s'"), {"cancel"}), "literal text on both sides of the value")

    def plan_for(self, *assertions):
        return {"logs": {"debug": {"global": "G"}, "facts": {"global": "CheckThatDB"}}, "sections": [{"steps": [{"id": "s.1", "assertions": list(assertions)}]}]}

    def src(self, **files):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        for name, text in files.items():
            p = os.path.join(d, name.replace("__", "/")); os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "w") as f: f.write(text)
        return d

    def test_a_comment_or_a_test_file_does_not_count_and_a_whole_line_does(self):
        d = self.src(**{"A.lua": '-- toast vanished from the screen\nLog("toast", "shown")\nLog("[opt] whole line")\n', "tests__T.lua": 'x = "[toast] vanished from the screen"\n'})
        line = lambda s: {"kind": "log", "source": "debug", "equals": s}
        found, missing = ct.lines_check(self.plan_for(line("[toast] vanished from the screen"), line("[opt] whole line")), d)
        self.assertEqual([m[2] for m in missing], ["[toast] vanished from the screen"])
        self.assertEqual([f[2] for f in found], ["[opt] whole line"])

    def test_an_untagged_line_built_at_run_time_matches_on_its_prefix(self):
        d = self.src(**{"A.lua": 'Log("test command: " .. kind)\nLog("unrelated " .. x)\n'})
        line = lambda s: {"kind": "log", "source": "debug", "contains": s}
        found, missing = ct.lines_check(self.plan_for(line("test command: sell"), line("vanished thing here"), line("un x")), d)
        self.assertEqual([f[2] for f in found], ["test command: sell"])
        self.assertEqual([m[2] for m in missing], ["vanished thing here", "un x"], "a prefix under 8 characters is not enough")

    def test_a_contains_line_built_at_run_time_matches_on_its_longest_literal_part(self):
        d = self.src(**{"A.lua": 'Log(("%d items found"):format(n))\nLog("score: " .. n .. " points earned")\n'})
        line = lambda s: {"kind": "log", "source": "debug", "contains": s}
        found, missing = ct.lines_check(self.plan_for(line("3 items found"), line("score: 5 points earned"), line("5 widgets found")), d)
        self.assertEqual([f[2] for f in found], ["3 items found", "score: 5 points earned"])
        self.assertEqual([m[2] for m in missing], ["5 widgets found"])

    def test_a_fact_under_any_source_name_is_checked_and_strict_sets_the_exit_code(self):
        d = self.src(**{"A.lua": 'Report("K", "have.it", 1)\n'})
        facts = [{"kind": "fact", "source": "mine", "addon": "K", "key": "have.it"}, {"kind": "fact", "source": "mine", "addon": "K", "key": "not.there"}]
        found, missing = ct.lines_check(self.plan_for(*facts), d)
        self.assertEqual([m[2] for m in missing], ["not.there"])
        plan_file = os.path.join(d, "p.yaml")
        import yaml
        with open(plan_file, "w") as f: yaml.safe_dump(dict(self.plan_for(*facts), ct=1), f)
        self.assertEqual(self.cli("lines", plan_file, "--addon-src", d)[0], 0)
        self.assertEqual(self.cli("lines", plan_file, "--addon-src", d, "--strict")[0], 1)

    def cli(self, *argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = ct.main(list(argv))
        return code, out.getvalue(), err.getvalue()

    def test_literal_runs_are_every_plain_part_in_order(self):
        # #344
        self.assertEqual(ct.literal_runs("^items: vendor .* %-> flagged$"), ["items: vendor ", " -> flagged"])
        self.assertEqual(ct.literal_runs("^%[a%] (x)-?%d+ done$"), ["[a] ", "x", " done"])
        self.assertEqual(ct.literal_runs("[xyz]+"), [])

    def test_a_pattern_needs_every_literal_run_in_order_on_one_line(self):
        # #344: the longest run alone was found through an unrelated literal in another file
        line = lambda s: {"kind": "log", "source": "debug", "pattern": s}
        d = self.src(**{"A.lua": 'Log("items: vendor " .. name .. " kept")\nLog(("vendor learned: %s (npc %d)"):format(n, id))\n'
                                 'Log(("trigger %s%s%s (bags=%s free)"):format(a, b, c, d))\nLog("toast", ("shown %d times"):format(n))\n'
                                 'Log(("sold: %s -> %s"):format(a, b))\nmark("flagged")\n',
                        "B.lua": 'x = " -> flagged"\n'})
        plan = self.plan_for(line("^items: vendor .* %-> flagged$"), line("^vendor learned: .- %(npc (%d+)%)"),
                             line("^trigger go sell %(bags=%d+ free%)$"), line("^%[toast%] shown %d+ times$"),
                             line("^sold: .- %-> flagged$"), line("^items: vendor .* kept$"))
        partial = []
        found, missing = ct.lines_check(plan, d, partial=partial)
        self.assertEqual([m[2] for m in missing], [])
        self.assertEqual([p[2] for p in partial], ["items: vendor "], "' -> flagged' is only in another file")
        self.assertEqual(len(found), 6, "the old result stands without all_runs")
        found, missing = ct.lines_check(plan, d, all_runs=True)
        self.assertEqual([m[2] for m in missing], ["items: vendor "])
        self.assertEqual(len(found), 5)

    def test_a_run_inside_a_placeholder_alone_is_not_found(self):
        line = lambda s: {"kind": "log", "source": "debug", "pattern": s}
        d = self.src(**{"A.lua": 'Log(("items: vendor %s"):format(x))\n'})
        found, missing = ct.lines_check(self.plan_for(line("^items: vendor .* %-> flagged$")), d, all_runs=True)
        self.assertEqual([m[2] for m in missing], ["items: vendor "])

    def test_lines_cli_reports_a_partly_found_pattern_and_all_runs_counts_it(self):
        import yaml
        d = self.src(**{"A.lua": 'Log("items: vendor " .. name)\nx = "-> flagged"\n', "B.lua": 'y = 1\n'})
        plan = dict(self.plan_for({"kind": "log", "source": "debug", "pattern": "^items: vendor .* %-> flagged$"},
                                  {"kind": "log", "source": "debug", "pattern": "^popup: (cancel|allow)$"}), ct=1)
        plan_file = os.path.join(d, "p.yaml")
        with open(plan_file, "w") as f: yaml.safe_dump(plan, f)
        code, out, _ = self.cli("lines", plan_file, "--addon-src", d)
        self.assertEqual(code, 0)
        self.assertIn("lines: 1 found in the source, 1 not found", out)
        self.assertIn("  partly found  s.1  items: vendor : 'items: vendor '", out)
        self.assertIn("Lua patterns have no alternation", out)
        self.assertEqual(self.cli("lines", plan_file, "--addon-src", d, "--strict")[0], 1, "the alternation line is missing")
        code, out, _ = self.cli("lines", plan_file, "--addon-src", d, "--all-runs")
        self.assertIn("lines: 0 found in the source, 2 not found", out)
        self.assertNotIn("partly found", out)

    def test_dollar_and_caret_are_anchors_only_at_the_ends(self):
        self.assertEqual(ct.literal_run("^foo$bar$"), "foo$bar")
        self.assertEqual(ct.literal_run("a^b"), "a^b")
        self.assertEqual(ct.literal_run("[%]x]yy"), "yy")


class VerifySkill(unittest.TestCase):
    SKILL = os.path.join(ROOT, "skills", "ct-verify")

    def test_skill_names_the_commands_and_fields_the_tools_and_runs_have(self):
        with open(os.path.join(self.SKILL, "SKILL.md"), encoding="utf-8") as f:
            text = f.read()
        self.assertTrue(text.startswith("---\nname: ct-verify\n"))
        for rel in ("tools/ct.py", "tools/sv2json.lua", "CheckThat/Model/Json.lua", "CheckThat/Model/Plan.lua"):
            self.assertIn(rel, text)
            self.assertTrue(os.path.exists(os.path.join(ROOT, rel)), rel)
        for word in ("collect", "import-results", "sv2json", "compile", "--dest", "planDigest", "planStore", "claimed", "outcomes",
                     "contradicted", "unverified", "reviewer", "ct-test-plan/ct"):
            self.assertIn(word, text)
        with open(os.path.join(ROOT, "tools", "ct.py"), encoding="utf-8") as f:
            src = f.read()
        for cmd in ("collect", "import-results", "sv2json", "compile"):
            self.assertRegex(src, r'add_parser\("%s"[,)]' % re.escape(cmd))


class BuildPlugin(unittest.TestCase):
    def build(self, d):
        return subprocess.run(["make", "build-plugin", "PLUGIN_DIR=" + os.path.join(d, "plugin")], cwd=ROOT, capture_output=True, text=True)

    def test_plugin_holds_the_manifest_skills_and_tools(self):
        with tempfile.TemporaryDirectory() as d:
            r = self.build(d)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            p = os.path.join(d, "plugin")
            with open(os.path.join(p, ".claude-plugin", "plugin.json")) as f:
                manifest = json.load(f)
            with open(os.path.join(ROOT, "CheckThat", "CheckThat_Vanilla.toc"), encoding="utf-8") as f:
                version = re.search(r"^## Version:\s*(\S+)", f.read(), re.M).group(1)
            sha = subprocess.run(["git", "rev-parse", "--short=12", "HEAD"], cwd=ROOT, capture_output=True, text=True).stdout.strip()
            self.assertEqual((manifest["name"], manifest["version"]), ("checkthat", version + "+" + sha), "the addon version plus the commit, so each publish is an update")
            for src, dst in (("ct-test-plan", "plan"), ("ct-verify", "verify"), ("ct-write-tests", "write-tests")):
                for md in sorted(glob.glob(os.path.join(ROOT, "skills", src, "*.md"))):
                    base = os.path.basename(md)
                    with open(os.path.join(p, "skills", dst, base), encoding="utf-8") as a, open(md, encoding="utf-8") as b:
                        want = b.read().replace("ct-test-plan", "plan").replace("ct-verify", "verify")
                        if dst == "write-tests":
                            want = want.replace("ct-write-tests", "write-tests")
                        got = a.read()
                    self.assertEqual(got, want, dst + "/" + base)
                    self.assertNotIn("ct-test-plan", got); self.assertNotIn("ct-verify", got)
                with open(os.path.join(p, "skills", dst, "SKILL.md"), encoding="utf-8") as a:
                    self.assertTrue(a.read().startswith("---\nname: %s\n" % dst), dst)
                self.assertTrue(os.path.exists(os.path.join(p, "skills", dst, "ct")) == (dst == "plan"))
            with open(os.path.join(p, "skills", "verify", "SKILL.md"), encoding="utf-8") as f:
                self.assertIn("../plan/ct", f.read())
            ctdir = os.path.join(p, "skills", "plan", "ct")
            for rel in InstallSkill.BUNDLE:
                self.assertTrue(os.path.exists(os.path.join(ctdir, rel)), rel)
            with open(os.path.join(ctdir, "VERSION")) as f:
                self.assertEqual(f.read().strip(), version)
            self.assertFalse(os.path.exists(os.path.join(p, "skills", "plan", ".venv")))

    def test_claude_validates_the_plugin(self):
        import shutil
        if not shutil.which("claude"):
            self.skipTest("claude is not installed")
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.build(d).returncode, 0)
            r = subprocess.run(["claude", "plugin", "validate", os.path.join(d, "plugin")], capture_output=True, text=True, timeout=120)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_collect_runs_from_a_copy_of_the_built_plugin(self):
        import shutil, verify_fixture
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.build(d).returncode, 0)
            copy = os.path.join(d, "elsewhere", "plugin")
            shutil.copytree(os.path.join(d, "plugin"), copy)
            sib = os.path.join(d, "sibling"); os.makedirs(sib)
            verify_fixture.build(sib)
            tool = os.path.join(copy, "skills", "plan", "ct", "tools", "ct.py")
            r = subprocess.run([sys.executable, tool, "collect", "--src", os.path.join(sib, "src"), "--dest", os.path.join(sib, "evidence")],
                               capture_output=True, text=True, cwd=sib)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertTrue(os.path.exists(os.path.join(sib, "evidence", "runs", "Fx-1", "r2.json")))

    def test_claude_validates_the_marketplace(self):
        import shutil
        if not shutil.which("claude"):
            self.skipTest("claude is not installed")
        r = subprocess.run(["claude", "plugin", "validate", ROOT], capture_output=True, text=True, timeout=120)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_marketplace_names_the_plugin_branch(self):
        with open(os.path.join(ROOT, ".claude-plugin", "marketplace.json"), encoding="utf-8") as f:
            m = json.load(f)
        self.assertEqual([(p["name"], p["source"]) for p in m["plugins"]],
                         [("checkthat", {"source": "github", "repo": "NullStatBonus/wow-checkthat", "ref": "plugin"})])
        self.assertTrue(m["owner"]["name"])

    def test_skills_state_the_python_fallback(self):
        for skill in ("ct-test-plan", "ct-verify"):
            with open(os.path.join(ROOT, "skills", skill, "SKILL.md"), encoding="utf-8") as f:
                text = f.read()
            for needle in ('python3 -c "import yaml, jsonschema"', "ct.py setup", "checkthat/venv/bin/python", "checkthat\\venv\\Scripts\\python.exe"):
                self.assertIn(needle, text, skill)


class BuildToolkit(unittest.TestCase):
    def build(self, d):
        return subprocess.run(["make", "build-toolkit", "TOOLKIT_DIR=" + os.path.join(d, "toolkit")], cwd=ROOT, capture_output=True, text=True)

    def version(self):
        with open(os.path.join(ROOT, "CheckThat", "CheckThat_Vanilla.toc"), encoding="utf-8") as f:
            return re.search(r"^## Version:\s*(\S+)", f.read(), re.M).group(1)

    def test_installed_runtime_check_detects_same_version_drift_without_running_it(self):
        with tempfile.TemporaryDirectory() as d:
            result = self.build(d)
            self.assertEqual(result.returncode, 0, result.stderr)
            root = Path(d) / "toolkit/ct-test-plan/ct"
            cmd = [sys.executable, str(Path(ROOT) / "tools/verify_toolkit.py"), "--installed", str(root)]

            def check(*extra):
                return subprocess.run(cmd + list(extra), cwd=d, capture_output=True, text=True)

            cache = root / "tools/__pycache__"
            cache.mkdir(exist_ok=True)
            (cache / "ct.cpython-312.pyc").write_bytes(b"local cache")
            sentinel = Path(d) / "build/row-offline/report.json"
            sentinel.parent.mkdir(parents=True)
            sentinel.write_text("keep")
            result = check()
            self.assertEqual(result.returncode, 0, result.stderr)
            for rel, change in (("tools/ct.py", 'raise RuntimeError("ran installed code")'),
                                ("tools/clients/measured-values.json", "{}"), ("tests/harness.lua", None),
                                ("tests/fake_obsolete.lua", "obsolete")):
                with self.subTest(rel=rel):
                    path = root / rel
                    before = path.read_bytes() if path.exists() else None
                    if change is None:
                        path.unlink()
                    else:
                        path.write_text(change)
                    result = check()
                    if before is None:
                        path.unlink()
                    else:
                        path.write_bytes(before)
                    self.assertEqual(result.returncode, 1, result.stderr)
                    self.assertIn(str(Path(rel)), result.stderr)
                    self.assertNotIn("ran installed code", result.stderr)
            for arg in ("--ui-source", "ignored.zip"):
                self.assertEqual(check(arg).returncode, 2)
            self.assertEqual(sentinel.read_text(), "keep")

    def test_zip_unpacks_into_a_skills_folder_and_validates_a_plan(self):
        import zipfile
        with tempfile.TemporaryDirectory() as d:
            r = self.build(d)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            path = os.path.join(d, "CheckThat-toolkit-%s.zip" % self.version())
            skills = os.path.join(d, "skills")
            with zipfile.ZipFile(path) as z:
                names = z.namelist()
                launcher = z.getinfo("ct-test-plan/ct/tools/ct")
                if os.name != "nt":   # Windows has no exec bit to keep
                    self.assertTrue((launcher.external_attr >> 16) & 0o100, "the launcher keeps its exec bit")
                z.extractall(skills)
            self.assertFalse(any(n.split("/")[1:2] == [".venv"] for n in names), "no private Python")
            self.assertEqual(sorted({n.split("/")[0] for n in names}), ["ct-test-plan", "ct-verify", "ct-write-tests"])
            probe_root = "ct-test-plan/ct/tools/ctprobe/"
            probe_files = {n[len(probe_root):] for n in names if n.startswith(probe_root) and not n.endswith("/")}
            # No calibration loaders, companions, maintenance scripts, local caches or research instructions.
            self.assertEqual(probe_files, {
                "README.md", "gaps.json", "behavior/test_behavior.lua", "table_keys/test_table_keys.lua",
                "freeze_writes/test_freeze_writes.lua", "CTProbe/ProbeLists.lua", "CTProbe/FreezeWrites.lua",
                "CTProbe/CTProbe.lua", "CTProbe/Recorder.lua", "CTProbe/CTProbe_Vanilla.toc", "CTProbe/CTProbe_Camelot.toc",
            })
            for suffix, interface in (("Vanilla", "11509"), ("Camelot", "16001")):
                with open(os.path.join(skills, probe_root, "CTProbe", "CTProbe_" + suffix + ".toc"), encoding="utf-8") as f:
                    toc = f.read().splitlines()
                self.assertIn("## Interface: " + interface, toc)
                self.assertIn("## SavedVariables: CTProbeDB", toc)
                self.assertEqual([line for line in toc if line and not line.startswith("#")],
                                 ["Recorder.lua", "FreezeWrites.lua", "CTProbe.lua"])
            ct = os.path.join(skills, "ct-test-plan", "ct")
            with open(os.path.join(ct, "VERSION")) as f:
                self.assertEqual(f.read().strip(), self.version())
            for rel in InstallSkill.BUNDLE:
                self.assertTrue(os.path.exists(os.path.join(ct, rel)), rel)
            self.assertTrue(os.path.isfile(os.path.join(skills, "ct-verify", "..", "ct-test-plan", "ct", "tools", "ct.py")))
            for skill in ("ct-test-plan", "ct-verify"):   # every $CT path a skill names ships in the bundle (.venv comes from ct setup)
                with open(os.path.join(skills, skill, "SKILL.md"), encoding="utf-8") as f:
                    paths = set(re.findall(r"\$CT/([\w./<>-]*\w)", f.read()))
                for rel in sorted(p.replace("<client>", "era") for p in paths if not p.startswith(".venv")):
                    self.assertTrue(os.path.exists(os.path.join(ct, rel)), "%s names $CT/%s, which the bundle lacks" % (skill, rel))
            with open(os.path.join(skills, "ct-verify", "SKILL.md"), encoding="utf-8") as f:
                self.assertIn("../ct-test-plan/ct", f.read())
            r = subprocess.run([sys.executable, os.path.join(ct, "tools", "ct.py"), "validate", os.path.join(ROOT, "plans", "dontdothat.yaml")],
                               capture_output=True, text=True, cwd=d)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_refuses_to_build_into_the_checkout_or_above(self):
        for bad in (".", "..", ROOT, "/"):
            r = subprocess.run(["make", "build-toolkit", "TOOLKIT_DIR=" + bad], cwd=ROOT, capture_output=True, text=True)
            self.assertNotEqual(r.returncode, 0, bad)
            self.assertIn("must not be this checkout or a folder above it", r.stderr, bad)
        self.assertTrue(os.path.exists(os.path.join(ROOT, "Makefile")))

    def test_a_trailing_slash_keeps_the_zip_beside_the_folder(self):
        with tempfile.TemporaryDirectory() as d:
            r = subprocess.run(["make", "build-toolkit", "TOOLKIT_DIR=" + os.path.join(d, "toolkit") + "/"], cwd=ROOT, capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertEqual(sorted(os.listdir(d)), ["CheckThat-toolkit-%s.zip" % self.version(), "toolkit"])
            self.assertEqual(sorted(os.listdir(os.path.join(d, "toolkit"))), ["ct-test-plan", "ct-verify", "ct-write-tests"])

    def test_every_output_holds_the_same_bundle(self):
        def tree(top):
            out = {}
            for base, _, files in os.walk(top):
                for n in files:
                    p = os.path.join(base, n)
                    with open(p, "rb") as f:
                        out[os.path.relpath(p, top)] = f.read()
            return out
        with tempfile.TemporaryDirectory() as d:
            env = dict(os.environ, SKILL_NO_VENV="1")
            runs = [["make", "install-skill", "SKILL_DIR=" + os.path.join(d, "skills")],
                    ["make", "build-plugin", "PLUGIN_DIR=" + os.path.join(d, "plugin")],
                    ["make", "build-toolkit", "TOOLKIT_DIR=" + os.path.join(d, "toolkit")]]
            for cmd in runs:
                r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, env=env)
                self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            installed = tree(os.path.join(d, "skills", "ct-test-plan", "ct"))
            self.assertTrue(installed)
            for name, top in (("plugin", os.path.join(d, "plugin", "skills", "plan", "ct")), ("toolkit", os.path.join(d, "toolkit", "ct-test-plan", "ct"))):
                got = tree(top)
                self.assertEqual(sorted(got), sorted(installed), name)
                self.assertEqual([k for k in sorted(got) if got[k] != installed[k]], [], name)

class ReleaseWorkflow(unittest.TestCase):
    def add_guides(self, archive, omit=None):
        root = Path(ROOT) / "skills"
        for path in root.glob("ct-*/*"):
            if path.suffix in (".md", ".yaml"):
                archive.write(path, path.relative_to(root))

        pilot = Path(ROOT) / "examples/RowCheck"
        for path in pilot.rglob("*"):
            if path.is_file() and path.name != omit:
                archive.write(path, Path("ct-test-plan/ct/examples/RowCheck") / path.relative_to(pilot))

    def test_the_package_must_run_the_default_level_and_level_10_on_both_clients_or_stop_without_the_code(self):
        import verify_toolkit
        pins = {"era": "a" * 40, "forever": "b" * 40}
        def answer(code, err="", **change):
            rows = {cl: dict({"uiSourcePin": pin, "uiSourceProviders": 5, "passed": 1, "failed": 0}, **(change if cl == "forever" else {})) for cl, pin in pins.items()}
            return subprocess.CompletedProcess([], code, json.dumps({"confidence": rows}), err)
        def check(result, given):
            with unittest.mock.patch.object(verify_toolkit, "pinned_env", return_value=({}, pins)), contextlib.redirect_stderr(io.StringIO()), \
                    unittest.mock.patch.object(subprocess, "run", return_value=result) as run:
                verify_toolkit.check_default_level(".", ".", given)
            self.assertEqual([c.kwargs["env"]["CT_TEST_LEVEL"] for c in run.call_args_list], ["", "10"] if given else [""])
        check(answer(2, "Run once: ct setup --ui-source era"), None)
        check(answer(0), pins)
        for result, given in ((answer(0), None), (answer(2, "other"), None), (answer(1), pins), (answer(0, passed=0), pins), (answer(0, uiSourceProviders=0), pins),
                              (answer(0, uiSourcePin="c"), pins), (answer(0, withoutUiSource=True), pins)):
            with self.assertRaises(SystemExit):
                check(result, given)

    def test_packaged_pilot_cannot_drop_a_required_check(self):
        import verify_toolkit
        with tempfile.TemporaryDirectory() as d, unittest.mock.patch.object(Path, "cwd", return_value=Path(d)):
            archive = Path(d) / "weaker.zip"
            with zipfile.ZipFile(archive, "w") as z:
                self.add_guides(z, omit="scenarios.json")
                requirements = json.loads((Path(ROOT) / "examples/RowCheck/tests/scenarios.json").read_text())
                requirements["era"]["row.restore"]["checks"].remove("selected row inside viewport")
                z.writestr("ct-test-plan/ct/examples/RowCheck/tests/scenarios.json", json.dumps(requirements))
            with unittest.mock.patch.object(subprocess, "call", return_value=1) as run:
                with self.assertRaisesRegex(SystemExit, "RowCheck.*scenarios.json"):
                    verify_toolkit.main([archive])
                run.assert_not_called()

    def test_packaged_runtime_drift_stops_before_simulation(self):
        import verify_toolkit
        with tempfile.TemporaryDirectory() as d, unittest.mock.patch.object(Path, "cwd", return_value=Path(d)):
            archive = Path(d) / "drift.zip"
            for name in ("tests/harness.lua", "tools/clients/measured-gaps.json",
                         "tests/fixtures/Seeded/SeedTests/Core.lua", "VERSION", "tests/fake_obsolete.lua",
                         "tools/__pycache__/ct.cpython-312.pyc"):
                with self.subTest(name=name), zipfile.ZipFile(archive, "w") as z:
                    self.add_guides(z)
                    z.writestr("ct-test-plan/ct/" + name, "stale")
                with self.subTest(name=name), unittest.mock.patch.object(subprocess, "call", return_value=1) as run:
                    with self.assertRaisesRegex(SystemExit, re.escape(str(Path(name)))):
                        verify_toolkit.main([archive])
                    run.assert_not_called()

    def test_packaged_skill_drift_stops_before_simulation(self):
        import verify_toolkit
        with tempfile.TemporaryDirectory() as d, unittest.mock.patch.object(Path, "cwd", return_value=Path(d)):
            archive = Path(d) / "stale.zip"
            with zipfile.ZipFile(archive, "w") as z:
                self.add_guides(z)
                z.writestr("ct-test-plan/ct/VERSION", ct.tools_version())
                z.writestr("ct-verify/obsolete.md", "superseded")
            with unittest.mock.patch.object(subprocess, "call", return_value=1) as run:
                with self.assertRaisesRegex(SystemExit, "ct-verify/obsolete.md"):
                    verify_toolkit.main([archive])
                run.assert_not_called()

    """release.yml and tools/publish_plugin.sh: the addon publishes only for a tag push, the toolkit only after validation."""
    def workflow(self):
        import yaml
        with open(os.path.join(ROOT, ".github", "workflows", "release.yml"), encoding="utf-8") as f:
            return yaml.safe_load(f)

    def test_ci_partitions_are_complete_and_the_required_check_fails_closed(self):
        import yaml
        jobs = yaml.safe_load((Path(ROOT) / ".github/workflows/ci.yml").read_text(encoding="utf-8"))["jobs"]
        windows = yaml.safe_load((Path(ROOT) / ".github/workflows/python-tools.yml").read_text(encoding="utf-8"))
        for job in (jobs["suites"], windows["jobs"]["python-tools"]):
            checkout = next(step for step in job["steps"] if step.get("uses", "").startswith("actions/checkout@"))
            self.assertEqual(checkout.get("with", {}).get("fetch-depth"), 0, "release compatibility needs past tags")
        strategy = jobs["suites"]["strategy"]
        self.assertFalse(strategy["fail-fast"])
        rows = strategy["matrix"]["include"]
        self.assertEqual({row["suite"] for row in rows}, {"lua", "python"})
        for suite in ("lua", "python"):
            parts = [row["shard"] for row in rows if row["suite"] == suite]
            self.assertCountEqual(parts, [f"{i + 1}/{len(parts)}" for i in range(len(parts))])
        self.assertIn("make ci-${{ matrix.suite }} SHARD=${{ matrix.shard }}",
                      [step.get("run") for step in jobs["suites"]["steps"]])
        self.assertNotIn("mutate", jobs)
        for job in ("pinned-ui", "plan-handoff"):
            self.assertEqual(jobs[job]["if"], "github.event_name == 'workflow_dispatch'")
        self.assertEqual(jobs["suites"]["if"], "github.event_name != 'pull_request'")
        report = jobs["report"]  # #1082: only a finished push to main may write an issue
        self.assertEqual(report["if"], "${{ !cancelled() && github.event_name == 'push' }}")
        self.assertCountEqual(report["needs"], ["suites", "checks"])
        self.assertEqual([name for name, job in jobs.items() if "write" in job.get("permissions", {}).values()], ["report"])
        self.assertNotIn("if", jobs["checks"])
        gate = jobs["test"]
        self.assertEqual(gate["if"], "always()")
        linux = ["suites", "checks", "pinned-ui", "plan-handoff", "gates"]
        self.assertCountEqual(gate["needs"], linux + ["windows"])
        for job in linux:
            self.assertIn('test "${{ needs.' + job + '.result }}" = success', gate["steps"][0]["run"])
        ci = yaml.safe_load((Path(ROOT) / ".github/workflows/ci.yml").read_text(encoding="utf-8"))
        self.assertEqual(ci["concurrency"], {"group": "checkthat-${{ github.event_name }}-${{ github.ref }}", "cancel-in-progress": True})
        self.assertEqual(jobs["windows"]["uses"], "./.github/workflows/python-tools.yml")
        self.assertEqual(jobs["windows"]["needs"], "gates")
        self.assertIn("needs.gates.outputs.windows == 'true'", jobs["windows"]["if"])
        triggers = windows.get("on", windows.get(True))
        self.assertIn("workflow_call", triggers)
        self.assertNotIn("pull_request", triggers)
        self.assertEqual(triggers["push"]["branches"], ["main"])

    @unittest.skipUnless(os.name == "posix", "exercise the Linux job shell")
    def test_a_tag_that_is_not_on_main_stops_before_the_tests(self):
        steps = self.workflow()["jobs"]["release"]["steps"]
        names = [s.get("name") for s in steps]
        guard = steps[names.index("Release only from main")]
        self.assertLess(names.index("Release only from main"), names.index("Tests"))
        self.assertEqual(guard["if"], "github.event_name == 'push'")
        with tempfile.TemporaryDirectory() as tmp:
            def git(*args):
                subprocess.run(["git", "-c", "user.email=a@example.org", "-c", "user.name=test", *args], cwd=tmp, check=True, capture_output=True)
            def run():
                return subprocess.run(["bash", "-ec", guard["run"]], cwd=tmp, capture_output=True).returncode
            git("init", "-q")
            self.assertNotEqual(run(), 0, "no main to compare with")
            git("commit", "-q", "--allow-empty", "-m", "a")
            git("update-ref", "refs/remotes/origin/main", "HEAD")
            self.assertEqual(run(), 0)
            git("commit", "-q", "--allow-empty", "-m", "b")
            self.assertNotEqual(run(), 0)

    @unittest.skipUnless(os.name == "posix", "exercise the Linux job shell")
    def test_gate_requires_the_current_windows_result_or_a_verified_exclusion(self):
        import yaml
        jobs = yaml.safe_load((Path(ROOT) / ".github/workflows/ci.yml").read_text())["jobs"]
        gate = jobs["test"]["steps"][0]["run"]
        def selected(event, failed=None):
            script = gate.replace("${{ github.event_name }}", event)
            for name in jobs["test"]["needs"]:
                if name == "windows":
                    continue
                enabled = (name == "checks" or name == "suites" and event == "push"
                           or event == ("pull_request" if name == "gates" else "workflow_dispatch"))
                result = "failure" if name == failed else "success" if enabled else "skipped"
                script = script.replace("${{ needs." + name + ".result }}", result)
            return script

        for failed in ("checks", "plan-handoff", "pinned-ui", "suites"):
            with self.subTest(failed=failed):
                self.assertNotEqual(subprocess.run(["bash", "-ec", selected("workflow_dispatch", failed)],
                                                   capture_output=True).returncode, 0)
        self.assertNotEqual(subprocess.run(["bash", "-ec", selected("push", "suites")], capture_output=True).returncode, 0)
        for event, scope, state, ok in [
            ("pull_request", "true", "success", True), ("pull_request", "false", "skipped", True),
            ("pull_request", "", "skipped", False), ("pull_request", "true", "skipped", False),
            ("pull_request", "true", "failure", False), ("pull_request", "true", "cancelled", False),
            ("pull_request", "true", "", False), ("pull_request", "false", "failure", False),
            ("push", "", "skipped", True), ("workflow_dispatch", "", "skipped", True),
        ]:
            script = (selected(event)
                      .replace("${{ needs.gates.outputs.windows }}", scope)
                      .replace("${{ needs.windows.result }}", state))
            with self.subTest(event=event, scope=scope, state=state):
                self.assertEqual(subprocess.run(["bash", "-ec", script], capture_output=True).returncode == 0, ok)

    @unittest.skipUnless(os.name == "posix", "exercise the Linux job shell")
    def test_windows_scope_on_merge_diff_covers_renames_and_deletions(self):
        import yaml
        root = Path(ROOT) / ".github/workflows"
        windows = yaml.safe_load((root / "python-tools.yml").read_text())
        paths = windows.get("on", windows.get(True))["push"]["paths"]
        gates = yaml.safe_load((root / "ci.yml").read_text())["jobs"]["gates"]
        scope = next(step["run"] for step in gates["steps"] if step.get("id") == "windows")
        with tempfile.TemporaryDirectory() as tmp:
            def git(*args):
                subprocess.run(["git", *args], cwd=tmp, check=True, capture_output=True)
            def required():
                output = Path(tmp) / "result"
                output.write_text("")
                subprocess.run(["bash", "-ec", scope], cwd=tmp, check=True, capture_output=True,
                               env=dict(os.environ, GITHUB_OUTPUT=str(output)))
                return output.read_text().strip()
            git("init", "-q")
            git("config", "user.email", "a@example.org")
            git("config", "user.name", "test")
            def save():
                git("add", "-A")
                git("commit", "-qm", "sample")
            (Path(tmp) / "AGENTS.md").write_text("old")
            save()
            with self.assertRaises(subprocess.CalledProcessError):
                required()
            (Path(tmp) / "AGENTS.md").write_text("new")
            save()
            self.assertEqual(required(), "windows=false")
            for pattern in paths:
                file = Path(tmp) / pattern.replace("**", "sub/a.py").replace("*", "-tui")
                file.parent.mkdir(exist_ok=True, parents=True)
                file.write_text(pattern)
                save()
                self.assertEqual(required(), "windows=true", pattern)
                file.rename(Path(tmp) / "moved")
                save()
                self.assertEqual(required(), "windows=true", pattern)

    def test_linux_jobs_install_pinned_policy_runner_before_checks(self):
        import yaml
        ci = yaml.safe_load((Path(ROOT) / ".github/workflows/ci.yml").read_text(encoding="utf-8"))
        for job in (ci["jobs"]["checks"], ci["jobs"]["suites"], ci["jobs"]["gates"], self.workflow()["jobs"]["release"]):
            steps = job["steps"]
            install = next(s for s in steps if s.get("name") == "Install conftest")
            self.assertEqual(install, {"name": "Install conftest", "run": "sh .github/install-conftest.sh"})
            self.assertLess(steps.index(install), next(i for i, s in enumerate(steps)
                                                     if s.get("name") in ("Tests", "Change gates")))
        script = (Path(ROOT) / ".github/install-conftest.sh").read_text(encoding="utf-8")
        self.assertIn("set -eu", script)
        self.assertRegex(script, r"CONFTEST_SHA256=[0-9a-f]{64}\n")
        self.assertLess(script.index("sha256sum -c -"), script.index("tar -xzf"))
        self.assertIn("conftest --version", script)

    def test_ci_packages_a_commit_that_already_has_its_release_tag(self):
        import yaml
        ci = yaml.safe_load((Path(ROOT) / ".github/workflows/ci.yml").read_text(encoding="utf-8"))
        steps = ci["jobs"]["checks"]["steps"]
        package = next(i for i, s in enumerate(steps) if str(s.get("uses")).startswith("BigWigsMods/packager"))
        self.assertIn("git tag --points-at HEAD", steps[package - 1].get("run", ""))

    def test_packaged_widgets_ignore_shell_and_settings_sources(self):
        import verify_toolkit
        with tempfile.TemporaryDirectory() as d:
            settings = Path(d) / "settings"
            settings.write_text("CT_UI_SOURCE_FOREVER=file-tree\nCT_TEST_MANIFESTS=file-manifests\n", encoding="utf-8")
            shell = dict(os.environ, CT_ENV=str(settings), CT_UI_SOURCE_ERA="shell-tree",
                         LUA_INIT="error('local startup')", LUA_PATH="local/?.lua", LUA_CPATH="local/?.so")
            shell.pop("CT_UI_SOURCE_FOREVER", None)
            shell.pop("CT_TEST_MANIFESTS", None)
            with unittest.mock.patch.dict(os.environ, shell, clear=True):
                code = ("import sys; sys.path.insert(0,'tools'); import ct,os,json; ct.load_env(); "
                        "keys = [k for k,_ in ct.UI_SOURCE_VARS] + ['CT_TEST_MANIFESTS', 'LUA_INIT', 'LUA_PATH', 'LUA_CPATH']; "
                        "print(json.dumps([os.getenv(k) for k in keys]))")
                def read(env):
                    return json.loads(subprocess.check_output([sys.executable, "-Es", "-c", code], cwd=ROOT, env=env))
                self.assertEqual(read(os.environ), ["shell-tree", "file-tree", "file-manifests",
                                                    "error('local startup')", "local/?.lua", "local/?.so"])
                self.assertEqual(read(verify_toolkit.packaged_env()), ["", "", "", "", ";;", ";;"])
                self.assertEqual(dict(os.environ), shell)

    def test_packaged_widget_holdouts_reject_missing_and_divergent_observations(self):
        import verify_toolkit
        traces = json.loads((Path(ROOT) / "tests/fixtures/CTProbe/behavior.json").read_text())
        outputs = {cl + ":test_behavior.lua": json.dumps(t) for cl, t in traces.items()}
        builds = {cl: t["build"] for cl, t in traces.items()}
        verify_toolkit.check_widgets(outputs, builds)
        for client in ct.CLIENT_ALIAS:
            with self.subTest(client=client):
                key = client + ":test_behavior.lua"
                for timers in ({}, dict(traces[client]["timers"], afterInOnUpdate=dict(frame1=1, frame2=1, sameFrame=True))):
                    with self.assertRaisesRegex(SystemExit, "timers.afterInOnUpdate"):
                        verify_toolkit.check_widgets({**outputs, key: json.dumps(dict(traces[client], timers=timers))}, builds)
                stale = dict(traces[client], build="1.2.3.4")
                with contextlib.redirect_stderr(io.StringIO()) as notice:
                    verify_toolkit.check_widgets({**outputs, key: json.dumps(stale)}, {**builds, client: stale["build"]})
                self.assertIn("historical widget match across builds", notice.getvalue())
                changed = dict(stale, editOrder=["private"])
                with self.assertRaisesRegex(SystemExit, "editOrder") as failure:
                    verify_toolkit.check_widgets({**outputs, key: json.dumps(changed)}, {**builds, client: stale["build"]})
                self.assertNotIn("private", str(failure.exception))
                with self.assertRaisesRegex(SystemExit, client):
                    verify_toolkit.check_widgets({k: v for k, v in outputs.items() if k != key}, builds)
                with self.assertRaisesRegex(SystemExit, client):
                    verify_toolkit.check_widgets({**outputs, key: json.dumps(stale)}, builds)

    def test_toolkit_gate_checks_the_actual_pilot_and_defects(self):
        import copy, corpus_scan, verify_addon, verify_toolkit
        builds, inventories = verify_addon.calibration_sources()
        for row in builds.values():
            row["gaps"] = row["values"] = row["census"]  # Synthetic aligned control.
        provenance = unittest.mock.patch.object(verify_addon, "calibration_sources", return_value=(builds, inventories))
        provenance.start()
        self.addCleanup(provenance.stop)
        plan = ct.merge_sections(ct.load_yaml(os.path.join(ROOT, "examples/RowCheck/plans/row.yaml")))
        cases = {name: "detected" for name in corpus_scan.SEEDS}
        def clean(names):
            return dict(level="HIGH", passed=len(names), failed=0, scenarios=sorted(names), interactions=2,
                        unmodeledStubs=[], typedDefaults=[], guessedKeys=[], nilReads=[], freshSavedReads=[], handledErrors=0)
        seeds = dict(source="skipped", expected=len(cases), executed=len(cases), detected=len(cases), missed=[], cases=cases, confidence=clean(cases))
        data = dict(format=20, addon="RowCheck", version="0.1.0", offlinePassed=True, verified=False, replayPassed=True,
                    seededControlsPassed=True, strictFailures=0, unreadableRevisions=0, conflictingRevisions=0, clients={})
        for client in ct.CLIENT_ALIAS:
            scenario = dict(client=client, scenario="row.restore", status="verified", missingChecks=[], missingEvents=[],
                            matchedEvents=[dict(event="ADDON_LOADED", source="simulator")] * 2)
            steps = ["row.select", "row.reload", "row.saved", "row.restore"]
            data["clients"][client] = dict(offlinePassed=True, verified=False, confidence=clean(["row.restore"]),
                                           strictFailures=0, unlinked=[], unknownSteps=[], openConflicts=[], pendingEnd=[],
                                           pendingSteps=[], pendingCalibration=[], completeRunWriters=[], probe={"status": "missing"},
                                           evidence={sid: ["missing"] for sid in steps}, observations={sid: [] for sid in steps},
                                           measurementInventory=inventories[client], builds=builds[client], alignedBuilds=True, attributedCalls=True, measuredCalls={},
                                           workflow=dict(executed=1, checked=1, conditional=[], blocked=[],
                                                         matchedSteps=0, corroboratedSteps=0,
                                                         controls=dict.fromkeys(corpus_scan.ROW_FAULTS, "detected")),
                                           required=1, exercised=1, scenarios=[scenario],
                                           seeds=dict(copy.deepcopy(seeds), build=builds[client]["census"]),
                                           unresolved=steps, categories=["rows"], offlineBlock=None)
        verify_toolkit.check_pilot(data, plan)
        historical = copy.deepcopy(data)
        historical["clients"]["forever"]["builds"]["gaps"] = "mixed"
        with unittest.mock.patch.dict(builds["forever"], gaps="mixed"):
            with self.assertRaisesRegex(SystemExit, "build provenance"):
                verify_toolkit.check_pilot(historical, plan)
            historical["clients"]["forever"]["alignedBuilds"] = False
            verify_toolkit.check_pilot(historical, plan)
        pins = {"era": "a" * 40, "forever": "b" * 40}
        pinned = copy.deepcopy(data)
        with self.assertRaisesRegex(SystemExit, "UI source"):
            verify_toolkit.check_pilot(pinned, plan, pins=pins)
        for client, result in pinned["clients"].items():
            result["uiSourcePin"] = pins[client]
            result["confidence"]["uiSourceProviders"] = 10
            result["seeds"]["source"] = "enabled"
            result["seeds"]["confidence"]["uiSourceProviders"] = 11
        verify_toolkit.check_pilot(pinned, plan, pins=pins)
        with self.assertRaisesRegex(SystemExit, "UI source"):
            verify_toolkit.check_pilot(pinned, plan)
        for key, value in (("uiSourcePin", pins["era"]), ("confidence.uiSourceProviders", True),
                           ("seeds.source", "skipped"), ("seeds.confidence.uiSourceProviders", 0)):
            broken = copy.deepcopy(pinned)
            row = broken["clients"]["forever"]
            *parts, field = key.split(".")
            for part in parts:
                row = row[part]
            row[field] = value
            with self.subTest(key=key), self.assertRaisesRegex(SystemExit, "UI source"):
                verify_toolkit.check_pilot(broken, plan, pins=pins)
        for path, value in (("verified", True), ("replayPassed", False), ("seededControlsPassed", False),
                            ("clients.era.verified", True), ("clients.forever.required", 0),
                            ("clients.era.categories", []), ("clients.forever.offlineBlock", {}),
                            ("clients.era.strictFailures", 1), ("clients.forever.unlinked", ["row.saved"]),
                            ("clients.era.evidence", {sid: ["matched"] for sid in steps}), ("clients.forever.probe.status", "matched"),
                            ("clients.era.pendingSteps", ["row.restore"]), ("clients.era.completeRunWriters", ["1.4.0"]),
                            ("clients.forever.observations", {sid: [{"verdict": "pass"}] for sid in steps}),
                            ("unreadableRevisions", 1), ("conflictingRevisions", 1),
                            ("clients.era.scenarios", []), ("clients.forever.confidence.level", "PARTIAL"),
                            ("clients.era.seeds.cases.background", "survived"), ("clients.forever.seeds.executed", 0),
                            ("clients.forever.unresolved", []), ("clients.era.seeds.cases", {}),
                            ("clients.era.seeds.confidence.level", "PARTIAL"),
                            ("clients.era.seeds.build", "older"), ("clients.era.builds.values", "missing"),
                            ("clients.forever.builds.gaps", "mixed"), ("clients.forever.alignedBuilds", False),
                            ("clients.era.attributedCalls", False), ("clients.era.measuredCalls", {"Read": {"nearest": 1}}),
                            ("clients.era.confidence.passed", 0), ("clients.era.confidence.guessedKeys", ["Frame.Unknown"]),
                            ("clients.era.confidence.unmodeledStubs", ["Missing"]), ("clients.era.confidence.typedDefaults", ["Stub"]),
                            ("clients.forever.seeds.confidence.failed", 1), ("clients.forever.seeds.confidence.handledErrors", 1),
                            ("clients.forever.seeds.confidence.scenarios", [])):
            with self.subTest(path=path), self.assertRaisesRegex(SystemExit, "RowCheck"):
                broken = copy.deepcopy(data)
                obj = broken
                *keys, key = path.split(".")
                for part in keys:
                    obj = obj[part]
                obj[key] = value
                verify_toolkit.check_pilot(broken, plan)
        stale = copy.deepcopy(data)
        result = stale["clients"]["forever"]
        result["builds"] = dict.fromkeys(result["builds"], "1.60.1.71309")
        result["seeds"]["build"] = "1.60.1.71309"
        with self.assertRaisesRegex(SystemExit, "build provenance"):
            verify_toolkit.check_pilot(stale, plan)
        with self.assertRaisesRegex(SystemExit, "RowCheck"):
            verify_toolkit.check_pilot(data, good())

    def test_actions_are_pinned_to_one_full_commit(self):
        pins = {}
        for path in sorted((Path(ROOT) / ".github/workflows").glob("*.yml")):
            for name, ref in re.findall(r"uses: ([\w-]+/[\w-]+)[\w/-]*@(.+)", path.read_text(encoding="utf-8")):
                self.assertRegex(ref, r"^[0-9a-f]{40} # v\d+\.\d+\.\d+$", path.name)
                pins.setdefault(name, set()).add(ref)
        self.assertIn("actions/checkout", pins)
        self.assertEqual({name: refs for name, refs in pins.items() if len(refs) > 1}, {})

    def test_release_requires_pinned_toolkit_before_publication(self):
        steps = self.workflow()["jobs"]["release"]["steps"]
        validation = next(step for step in steps if step.get("id") == "validate")
        commands = validation["run"].splitlines()
        default = commands.index(".venv/bin/python tools/verify_toolkit.py build/CheckThat-toolkit-*.zip")
        pinned = commands.index(".venv/bin/python tools/ui_source.py --toolkit build/CheckThat-toolkit-*.zip")
        self.assertLess(default, pinned)
        artifact = next(step for step in steps[steps.index(validation)+1:] if step.get("with", {}).get("name") == "row-pinned")
        self.assertTrue(artifact["uses"].startswith("actions/upload-artifact@"))
        self.assertEqual(artifact["with"]["path"], "build/row-pinned/report.json")
        self.assertIn("always()", artifact["if"])

    def test_ci_and_release_run_the_extracted_archive_and_retain_the_report(self):
        import yaml
        ci = yaml.safe_load((Path(ROOT) / ".github/workflows/ci.yml").read_text(encoding="utf-8"))
        source = ci["jobs"]["pinned-ui"]["steps"]
        runs = [step.get("run", "") for step in source]
        check = runs.index(".venv/bin/python tools/ui_source.py --toolkit build/CheckThat-toolkit-*.zip")
        self.assertTrue(any("make build-toolkit" in cmd for cmd in runs[:check]))
        upload = next(step for step in source[check+1:] if step.get("uses", "").startswith("actions/upload-artifact@"))
        self.assertEqual(upload["with"]["path"], "build/row-pinned/report.json")
        for job in (ci["jobs"]["checks"], self.workflow()["jobs"]["release"]):
            steps = job["steps"]
            if job == ci["jobs"]["checks"]:
                checks = [i for i, step in enumerate(steps) if step.get("run") == "make ci"]
                target = (Path(ROOT) / "Makefile").read_text().split("\nci:", 1)[1].split("\n\n", 1)[0]
                self.assertIn("build-toolkit", target)
                self.assertIn("tools/verify_toolkit.py $(TOOLKIT_ZIP)", target)
            else:
                checks = [i for i, step in enumerate(steps) if "tools/verify_toolkit.py build/CheckThat-toolkit-*.zip" in step.get("run", "")]
                self.assertTrue(any("build-toolkit" in s.get("run", "") for s in steps[:checks[0]]))
                self.assertEqual(steps[checks[0]]["id"], "validate")
            self.assertEqual(len(checks), 1)
            upload = next(s for s in steps[checks[0]+1:] if s.get("with", {}).get("name") == "row-offline")
            self.assertTrue(upload["uses"].startswith("actions/upload-artifact@"))
            self.assertEqual(upload["with"]["path"].splitlines(), ["build/row-offline/report.json", "build/row-offline/guide.txt", "build/row-offline/plan.ct"])

    def test_toolkit_gate_clears_stale_handoffs_even_without_one_archive(self):
        import verify_toolkit
        with tempfile.TemporaryDirectory() as d, unittest.mock.patch.object(Path, "cwd", return_value=Path(d)):
            for pinned, target in ((False, "row-offline"), (True, "row-pinned")):
                folder = Path(d) / "build" / target
                folder.mkdir(parents=True)
                for inputs in ([], ["a.zip", "b.zip"]):
                    for name in ("plan.ct", "guide.txt", "report.json"):
                        (folder / name).write_text("old")
                    with self.assertRaisesRegex(SystemExit, "exactly one"):
                        verify_toolkit.main(inputs, ui_source=pinned)
                    self.assertEqual(list(folder.iterdir()), [])

    def test_toolkit_gate_cannot_fall_back_to_checkout_files(self):
        with tempfile.TemporaryDirectory() as d:
            archive = Path(d) / "broken.zip"
            with zipfile.ZipFile(archive, "w") as z:
                self.add_guides(z)
                z.write(Path(ROOT) / "tools/ct.py", "ct-test-plan/ct/tools/ct.py")
            cmd = [sys.executable, str(Path(ROOT) / "tools/verify_toolkit.py"), str(archive)]
            result = subprocess.run(cmd, cwd=d, text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("verify_addon", result.stderr)
            self.assertFalse((Path(d) / "build/row-offline/report.json").exists())
            duplicate = subprocess.run(cmd + [str(archive)], cwd=d, text=True, capture_output=True)
            self.assertIn("exactly one", duplicate.stderr)

    def check_synthetic_report(self, archive, message):
        # These tiny archives exercise the subprocess and output checks after bundle comparison.
        import verify_toolkit
        with unittest.mock.patch.object(verify_toolkit, "check_bundle"), \
                unittest.mock.patch.object(Path, "cwd", return_value=archive.parent), \
                self.assertRaisesRegex(SystemExit, message):
            verify_toolkit.main([archive])

    def add_report_writer(self, archive, script):
        self.add_guides(archive)
        archive.writestr("ct-test-plan/ct/tools/ct.py", """
import sys
if sys.argv[1:] == ["mutate", "examples/HelloCT", "--list"]:
    print("Core.lua:15  [reset-count]  counter = counter + 1  ->  counter = 1")
    sys.exit(0)
""" + script)

    def test_archive_missing_mutation_output_stops_before_report(self):
        with tempfile.TemporaryDirectory() as d:
            archive = Path(d) / "no-mutations.zip"
            with zipfile.ZipFile(archive, "w") as z:
                self.add_guides(z)
                z.writestr("ct-test-plan/ct/tools/ct.py", 'print("0 mutants")')
            self.check_synthetic_report(archive, "ct mutate")
            self.assertFalse((Path(d) / "build/row-offline/report.json").exists())

    def test_toolkit_gate_requires_fresh_results_from_both_clients(self):
        with tempfile.TemporaryDirectory() as d:
            archive = Path(d) / "silent.zip"
            old = Path(d) / "build/row-offline/report.json"
            old.parent.mkdir(parents=True)
            old.write_text('{"offlinePassed": true}', encoding="utf-8")
            partial = '{"offlinePassed":true,"clients":{"era":{"offlinePassed":true}}}'
            writer = f'import sys, pathlib; pathlib.Path(sys.argv[sys.argv.index("--out")+1]).write_text({partial!r})'
            for script in ("", writer):
                for name in ("guide.txt", "plan.ct"):
                    (old.parent / name).write_text("stale", encoding="utf-8")
                with zipfile.ZipFile(archive, "w") as z:
                    self.add_report_writer(z, script)
                self.check_synthetic_report(archive, "two-client")
                self.assertEqual(old.exists(), bool(script))
                self.assertFalse((old.parent / "guide.txt").exists())
                self.assertFalse((old.parent / "plan.ct").exists())

    def test_archive_guide_and_import_must_match_the_report(self):
        with tempfile.TemporaryDirectory() as d:
            archive = Path(d) / "mismatch.zip"
            report = json.dumps(dict(offlinePassed=True, planDigest="bad",
                                     clients={cl: dict(offlinePassed=True) for cl in ct.CLIENT_ALIAS}))
            with zipfile.ZipFile(archive, "w") as z:
                self.add_report_writer(z, f"""
import pathlib, sys
pathlib.Path(sys.argv[sys.argv.index("--out")+1]).write_text({report!r})
pathlib.Path("guide.txt").write_text("RowCheck 0.1.0   bad")
pathlib.Path("plan.ct").write_text({ct.encode(good())!r})
""")
            self.check_synthetic_report(archive, "digest")

    def test_publish_steps_and_their_conditions(self):
        wf = self.workflow()
        self.assertIs(wf[True]["workflow_dispatch"]["inputs"]["publish"]["default"], False)   # PyYAML reads the key on as True
        steps = wf["jobs"]["release"]["steps"]
        names = [s.get("name") or s["uses"].split("@")[0] for s in steps]
        by = dict(zip(names, steps))
        manual = "inputs.publish && github.ref == 'refs/heads/main'"
        want = {"BigWigsMods/packager": "github.event_name == 'push'",
                "GitHub release": "github.event_name == 'push'",
                "Attach the toolkit zip to the release": "github.event_name == 'push' && steps.validate.outcome == 'success'",
                "Replace the toolkit zip on the current release": "github.event_name == 'workflow_dispatch' && " + manual,
                "Publish the plugin branch": "steps.validate.outcome == 'success' && (github.event_name == 'push' || (%s))" % manual}
        for name, cond in want.items():
            self.assertEqual(by[name].get("if"), cond, name)
            self.assertLess(names.index("Validate the plugin and the marketplace"), names.index(name), name)
        self.assertNotIn("ref_type", json.dumps(steps), "a manual run from a tag ref is not a tag release")
        val = by["Validate the plugin and the marketplace"]
        self.assertEqual((val["id"], val["continue-on-error"]), ("validate", "${{ github.event_name == 'push' }}"))
        self.assertRegex(val["run"], r"@anthropic-ai/claude-code@\d+\.\d+\.\d+")
        for cmd in ("claude plugin validate build/plugin", "claude plugin validate ."):
            self.assertIn(cmd, val["run"])
        self.assertIn("--clobber", by["Replace the toolkit zip on the current release"]["run"])
        self.assertIs(by["Upload the dry-run outputs"]["with"]["include-hidden-files"], True, "the plugin manifest is in a dot folder")
        self.assertEqual(names[-1], "Publish the plugin branch", "the plugin goes live after its release and zip exist")
        self.assertIn("sh tools/publish_plugin.sh build/plugin", by["Publish the plugin branch"]["run"])
        self.assertNotIn("concurrency", wf, "a concurrency group cancels a queued tag run; the script retries a lost push instead")


@unittest.skipIf(os.name == "nt", "the release job runs publish_plugin.sh on Linux; Windows cannot delete the read-only git objects")
class PublishPlugin(unittest.TestCase):
    """tools/publish_plugin.sh against a local bare origin, each run in a fresh checkout as in CI."""
    def setUp(self):
        self.d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, self.d)
        home = os.path.join(self.d, "home"); os.makedirs(home)
        with open(os.path.join(home, ".gitconfig"), "w") as f:
            f.write("[user]\n\tname = t\n\temail = t@t\n")
        self.env = dict(os.environ, HOME=home, GIT_CONFIG_GLOBAL=os.path.join(home, ".gitconfig"), GIT_CONFIG_NOSYSTEM="1")
        self.origin = os.path.join(self.d, "origin.git")
        self.git(self.d, "init", "-q", "--bare", self.origin)
        self.git(self.origin, "symbolic-ref", "HEAD", "refs/heads/main")
        seed = os.path.join(self.d, "seed")
        self.git(self.d, "clone", "-q", self.origin, seed)
        self.commits = []
        for i in range(3):
            self.git(seed, "commit", "-q", "--allow-empty", "-m", "main %d" % i)
            self.commits.append(self.git(seed, "rev-parse", "HEAD").strip())
        self.git(seed, "checkout", "-q", "-b", "side", self.commits[0])
        self.git(seed, "commit", "-q", "--allow-empty", "-m", "side")
        self.side = self.git(seed, "rev-parse", "HEAD").strip()
        self.git(seed, "push", "-q", "origin", "main", "side")

    def git(self, cwd, *args):
        r = subprocess.run(["git"] + list(args), cwd=cwd, capture_output=True, text=True, env=self.env)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        return r.stdout

    def publish(self, commit, files=None, version=None):
        """Runs the script in a fresh checkout of commit, as CI does, with a built plugin. Returns its output."""
        work = tempfile.mkdtemp(dir=self.d)
        self.git(self.d, "clone", "-q", self.origin, work)
        self.git(work, "checkout", "-q", commit)
        plugin = os.path.join(work, "build", "plugin")
        os.makedirs(os.path.join(plugin, ".claude-plugin"))
        with open(os.path.join(plugin, ".claude-plugin", "plugin.json"), "w") as f:
            f.write('{\n  "name": "checkthat",\n  "version": "%s",\n  "license": "MIT"\n}\n' % (version or "1.0.0+" + commit[:12]))
        for rel, body in (files or {"skills/plan/SKILL.md": "x"}).items():
            os.makedirs(os.path.dirname(os.path.join(plugin, rel)), exist_ok=True)
            with open(os.path.join(plugin, rel), "w") as f:
                f.write(body)
        r = subprocess.run(["sh", os.path.join(ROOT, "tools", "publish_plugin.sh"), "build/plugin"], cwd=work, capture_output=True, text=True,
                           env=dict(self.env, RUNNER_TEMP=tempfile.mkdtemp(dir=self.d)))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        return r.stdout

    def branch_log(self):
        return self.git(self.origin, "log", "--format=%s", "plugin").split("\n")[:-1]

    def test_creates_the_branch_then_adds_a_commit_without_a_force_push(self):
        self.assertIn("published plugin", self.publish(self.commits[1]))
        first = self.git(self.origin, "rev-parse", "plugin").strip()
        self.assertIn("published plugin", self.publish(self.commits[2], {"skills/plan/SKILL.md": "y"}))
        self.assertEqual(self.branch_log(), ["checkthat 1.0.0+" + self.commits[2][:12], "checkthat 1.0.0+" + self.commits[1][:12]])
        self.git(self.origin, "merge-base", "--is-ancestor", first, "plugin")
        self.assertEqual(sorted(self.git(self.origin, "ls-tree", "-r", "--name-only", "plugin").split()), [".claude-plugin/plugin.json", "skills/plan/SKILL.md"])
        self.assertEqual(self.git(self.origin, "show", "plugin:skills/plan/SKILL.md"), "y")

    def test_an_older_commit_does_not_roll_the_plugin_back(self):
        self.publish(self.commits[2])
        out = self.publish(self.commits[1], {"skills/plan/SKILL.md": "old"})
        self.assertIn("plugin not published", out)
        self.assertEqual(len(self.branch_log()), 1)

    def test_a_commit_off_main_is_not_published(self):
        self.assertIn("is not on main", self.publish(self.side))
        self.assertEqual(self.git(self.origin, "branch", "--list", "plugin"), "")

    def test_a_new_version_with_the_same_files_is_not_published(self):
        self.publish(self.commits[1])
        self.assertIn("only its version changed", self.publish(self.commits[2]))
        self.assertEqual(len(self.branch_log()), 1)

    def test_a_push_that_loses_a_race_is_retried(self):
        hook = os.path.join(self.origin, "hooks", "pre-receive")
        marker = os.path.join(self.d, "rejected-once")
        with open(hook, "w") as f:
            f.write("#!/bin/sh\nif [ ! -e %s ]; then touch %s; exit 1; fi\n" % (marker, marker))
        os.chmod(hook, 0o755)
        out = self.publish(self.commits[1])
        self.assertIn("retrying (1)", out)
        self.assertIn("published plugin", out)
        self.assertEqual(len(self.branch_log()), 1)

class ReadmeSkills(unittest.TestCase):
    def test_readme_tells_how_to_install_both_skills_for_each_agent(self):
        text = ""
        for name in ("README.md", os.path.join("docs", "skills.md")):
            with open(os.path.join(ROOT, name), encoding="utf-8") as f:
                text += f.read()
        for needle in ("make install-skill", "AGENT=codex", "AGENT=agy", "AGENT=all", "~/.claude/skills", "~/.codex/skills",
                       "~/.gemini/config/skills", "ct-test-plan", "ct-verify", "ct-write-tests", "luajit", "<name>.<role>.yaml", "outside the checkout"):
            self.assertIn(needle, text)


    def test_the_command_checks_cover_the_readme_and_every_author_doc(self):
        for path in ("README.md", "docs/getting-started.md", "docs/setup.md", "docs/tools-guide.md", "docs/troubleshooting.md", "docs/adopting.md",
                     "docs/addon-tests.md", "docs/offline-levels.md", "docs/fixtures.md", "docs/architecture.md", "docs/recipes.md", "docs/authoring-plans.md", "docs/offline-and-recordings.md", "docs/debug-logging.md",
                     "docs/harvesting.md", "docs/skills.md", "docs/visual-setup.md"):
            self.assertIn(path, CT_DOCS)


class VerifyFixture(unittest.TestCase):
    def test_fixture_collects_with_the_known_answers(self):
        import verify_fixture
        with tempfile.TemporaryDirectory() as d:
            verify_fixture.build(d, ambiguous=True)
            dest = os.path.join(d, "evidence")
            self.assertEqual(ct.cmd_collect(type("A", (), {"src": os.path.join(d, "src"), "dest": dest, "shots": None})), 0)
            runs = ct.latest_runs(dest)
            self.assertEqual(sorted(runs), ["Alt-1", "Bank-1", "Bank-2", "Fx-1"])
            fx = runs["Fx-1"]["steps"]
            last = lambda sid: fx[sid]["attempts"][-1]
            self.assertEqual((last("fx.1")["claimed"], last("fx.1")["outcomes"][0]["result"]), ("pass", "fail"))
            self.assertEqual(last("fx.2")["outcomes"][0]["result"], "unverified")
            self.assertTrue(last("fx.3")["outcomes"][0]["diagnostic"])
            self.assertEqual(runs["Bank-1"]["planDigest"], runs["Bank-2"]["planDigest"])
            self.assertNotEqual(runs["Bank-1"]["planDigest"], runs["Alt-1"]["planDigest"])
            for p in ("keepthat-tally.bank.yaml", "keepthat-tally.alt.yaml", "fixture.yaml"):
                self.assertEqual(ct.validate(ct.load_yaml(os.path.join(d, "plans", p))), [], p)


class LoadEnv(unittest.TestCase):
    def test_file_fills_unset_variables_only(self):
        with tempfile.TemporaryDirectory() as d:
            first, second = os.path.join(d, "a.env"), os.path.join(d, "b.env")
            with open(first, "w") as fh:
                fh.write('# paths\nCT_T_ONE=/one\nexport CT_T_TWO="~/two"\nCT_T_SET=file\n')
            with open(second, "w") as fh:
                fh.write("CT_T_ONE=/other\nCT_T_THREE=3\n")
            for k in ("CT_T_ONE", "CT_T_TWO", "CT_T_THREE"):
                os.environ.pop(k, None)
            os.environ["CT_T_SET"] = "real"
            try:
                ct.load_env([first, os.path.join(d, "missing.env"), second])
                self.assertEqual(os.environ["CT_T_ONE"], "/one")
                self.assertEqual(os.environ["CT_T_TWO"], os.path.expanduser("~/two"))
                self.assertEqual(os.environ["CT_T_THREE"], "3")
                self.assertEqual(os.environ["CT_T_SET"], "real")
            finally:
                for k in ("CT_T_ONE", "CT_T_TWO", "CT_T_THREE", "CT_T_SET"):
                    os.environ.pop(k, None)


    def test_the_suite_does_not_read_the_developers_env_files(self):
        # ct.main calls load_env: without hermetic.enter a ~/.checkthat.env or ./.ct.env would reach every ct test child
        for k in hermetic.DROP:
            self.assertNotIn(k, os.environ)
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, ".ct.env"), "w") as fh:
                fh.write("CT_T_LEAK=1\nCT_UI_SOURCE_ERA=/nowhere\n")
            here = os.getcwd()
            os.chdir(d)
            try:
                ct.load_env()
            finally:
                os.chdir(here)
        self.assertNotIn("CT_T_LEAK", os.environ)
        self.assertNotIn("CT_UI_SOURCE_ERA", os.environ)
        self.assertEqual(os.path.getsize(os.environ["CT_ENV"]), 0)
        self.assertTrue(os.environ["HOME"].startswith(tempfile.gettempdir()) or "ct-hermetic-" in os.environ["HOME"])

class PackageRoot(unittest.TestCase):
    def test_no_script_at_the_top_of_the_repository(self):
        # The packager ships every top-level file that .pkgmeta does not ignore, so a script here lands in the addon folder.
        found = [n for n in os.listdir(ct.ROOT) if n.lower().endswith((".bat", ".cmd", ".ps1", ".sh", ".exe"))]
        self.assertEqual(found, [])


    def test_every_top_level_entry_is_packaged_on_purpose_or_ignored(self):
        # .pkgmeta ignores everything that is not the addon. LICENSE and the changelog ship; dot files and folders are the packager's own.
        with open(os.path.join(ct.ROOT, ".pkgmeta"), encoding="utf-8") as fh:
            lines = fh.read().splitlines()
        start = lines.index("ignore:")
        ignored = {l.strip()[2:].strip() for l in lines[start + 1:] if l.strip().startswith("- ")}
        ships = {"CheckThat", "LICENSE", "CHANGELOG.md"}
        # The packager builds from what git tracks, so local and ignored files (debug.txt, evidence/) do not count.
        tracked = subprocess.run(["git", "-C", ct.ROOT, "ls-files"], capture_output=True, text=True, check=True).stdout.splitlines()
        top = sorted({p.split("/", 1)[0] for p in tracked})
        loose = [n for n in top if not n.startswith(".") and n not in ships and n not in ignored]
        self.assertEqual(loose, [], "add these to the ignore list of .pkgmeta")


class Safety(unittest.TestCase):
    def test_run_ids_cannot_leave_the_runs_folder(self):
        with tempfile.TemporaryDirectory() as d:
            run = {"runId": "../../evil", "revision": 1, "steps": {}}
            ct.write_revision(d, run)
            self.assertFalse(os.path.exists(os.path.join(d, "evil")))
            self.assertFalse(os.path.exists(os.path.join(os.path.dirname(d), "evil")))
            self.assertTrue(any(f.startswith("r1") for _, _, fs in os.walk(os.path.join(d, "runs")) for f in fs))

    def test_a_different_run_with_the_same_id_and_revision_is_a_conflict(self):
        with tempfile.TemporaryDirectory() as d:
            a = {"runId": "R-1", "revision": 2, "steps": {"x": {"verdict": "pass"}}}
            self.assertEqual(ct.write_revision(d, a), "new")
            self.assertEqual(ct.write_revision(d, dict(a)), "same")
            b = {"runId": "R-1", "revision": 2, "steps": {"x": {"verdict": "fail"}}}
            self.assertEqual(ct.write_revision(d, b), "conflict")
            with open(os.path.join(d, "runs", "R-1", "r2.json")) as fh:
                self.assertEqual(json.load(fh)["steps"]["x"]["verdict"], "pass", "the first copy is kept")

    def test_decode_stops_a_zip_bomb(self):
        raw = b"\0" * (ct.MAX_INFLATED + 10)
        c = zlib.compressobj(9, zlib.DEFLATED, -15)
        packed = c.compress(raw) + c.flush()
        import base64
        s = "!CT1!%08x!%s" % (zlib.adler32(raw) & 0xFFFFFFFF, base64.b64encode(packed).decode())
        with self.assertRaises(ValueError):
            ct.decode(s)

    def test_title_and_requirement_text_are_checked_for_markdown(self):
        p = good(); p["title"] = "Run `x`"; p["requirements"]["r"]["text"] = "needs **it**"
        self.assertTrue(any("markdown" in e for e in ct.validate(p)))
        ct.nativize(p)
        self.assertNotIn("`", p["title"]); self.assertNotIn("**", p["requirements"]["r"]["text"])


class ReportAuto(unittest.TestCase):
    def run_fixture(self, **at):
        attempt = {"n": 1, "verdict": at.pop("verdict", "pass"), **at}
        return {"KeepThat-1": {"planTitle": "t", "addon": "KeepThat", "revision": 1, "client": "classic-era", "build": "1",
                               "character": "X", "order": ["a"], "steps": {"a": {"verdict": attempt["verdict"], "attempts": [attempt]}}}}

    def test_report_says_which_results_checkthat_recorded(self):
        text = ct.report_text(self.run_fixture(by="auto"))
        self.assertIn("a: pass, recorded by CheckThat", text)
        self.assertIn("auto=1", text)

    def test_report_lists_the_log_lines_kept_with_a_failed_attempt(self):
        text = ct.report_text(self.run_fixture(verdict="fail", excerpt={"debug": ["one", "two"]}))
        self.assertIn("log debug, 2 new lines:", text)
        self.assertIn("      one\n      two", text)
        self.assertNotIn("new line", ct.report_text(self.run_fixture(verdict="fail")))

    def test_report_names_the_actions_left_unticked_on_a_failed_attempt(self):
        text = ct.report_text(self.run_fixture(verdict="fail", ticks=[100, False, False]))
        self.assertIn("actions not ticked: 2, 3 (of 3)", text)
        self.assertNotIn("not ticked", ct.report_text(self.run_fixture(verdict="pass", ticks=[100, False])))
        m = ct.run_model("KeepThat-1", self.run_fixture(verdict="fail", ticks=[100, False])["KeepThat-1"])
        self.assertEqual(m["steps"][0]["unticked"], [2])

    def test_report_says_a_step_passed_at_run_start_and_why_a_step_does_not_apply(self):
        run = self.run_fixture(by="auto", at="start", verdict="fail")
        self.assertIn("attempt 1: fail at run start", ct.report_text(run))
        self.assertTrue(ct.run_model("KeepThat-1", run["KeepThat-1"])["steps"][0]["atStart"])
        rec = {"verdict": "inapplicable", "unmet": "This step needs a Mage.", "attempts": []}
        self.assertEqual(ct.classify(rec), ("skipped", "not for this character: This step needs a Mage."))
        self.assertEqual(ct.classify({"verdict": "inapplicable", "attempts": []}), ("skipped", "not for this client"))

    def test_report_marks_an_automatic_failure_attempt(self):
        text = ct.report_text(self.run_fixture(by="auto", verdict="fail"))
        self.assertIn("recorded by CheckThat", text)

    def test_open_retry_does_not_hide_the_mark(self):
        run = self.run_fixture(by="auto", verdict="unverified")
        run["KeepThat-1"]["steps"]["a"]["attempts"].append({"n": 2})   # the retry the card opens straight away
        text = ct.report_text(run)
        self.assertIn("recorded by CheckThat", text); self.assertIn("auto=1", text)

    def test_reopened_step_is_not_marked(self):
        run = self.run_fixture(by="auto", verdict="unverified")
        run["KeepThat-1"]["steps"]["a"]["verdict"] = "pending"             # the player pressed Undo
        self.assertNotIn("recorded by CheckThat", ct.report_text(run))

    def test_player_results_carry_no_mark(self):
        text = ct.report_text(self.run_fixture())
        self.assertNotIn("recorded by CheckThat", text)
        self.assertNotIn("auto=", text)


class Drift(unittest.TestCase):
    PLAN = os.path.join(ROOT, "tests", "fixtures", "offline-plan", "plan.yaml")

    def runs(self, results, client="classic-era"):
        steps = {k: {"verdict": v, "attempts": [{"n": 1, "verdict": v}]} for k, v in results.items()}
        return {"KeepThat-1": {"planTitle": "t", "addon": "KeepThat", "revision": 1, "client": client, "build": "1", "character": "X",
                               "order": list(results), "steps": steps}}

    def preds(self, **kw):
        return {"era": {k: {"predicted": v, "offline": ["offline.1"], "why": "x"} for k, v in kw.items()}}

    def test_client_aliases_and_stale_counts(self):
        tests = ct.test_predictions({"results": [{"client": "era", "name": "broken", "predicts": ["a"], "ok": False}]})
        runs = self.runs({"a": "pass"})
        self.assertEqual(len(ct.drift_report(tests, runs)["drift"]), 1)
        merged = ct.merge_predictions(self.preds(a="pass"), tests)
        self.assertEqual(list(merged), ["era"])
        self.assertEqual(merged["era"]["a"]["predicted"], "fail")

    def test_stale_only_on_matching_client(self):
        preds = dict(self.preds(a="pass"), forever=self.preds(a="pass")["era"])
        rep = ct.drift_report(preds, self.runs({"a": "pass"}), version="2")
        self.assertEqual([rep["outcomes"][c]["stale"] for c in preds], [1, 0])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_correct_offset_cannot_hide_a_clipped_or_hidden_selection(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp) / "RowCheck"
            shutil.copytree(Path(ROOT) / "examples" / "RowCheck", folder)
            required = ct.scenario_requirements(str(folder / "tests" / "scenarios.json"))
            core = folder / "Core.lua"
            source = core.read_text()
            for old, new in (("-(i - 1) * 24", "-(i - 1) * 24 - 4"),
                             ("ns.check:Hide()", "ns.check:Hide() ns.last:Hide()")):
                with self.subTest(change=new):
                    self.assertEqual(source.count(old), 1)
                    core.write_text(source.replace(old, new))
                    got = ct.addon_tests(str(folder), check_scenarios=required)
                    self.assertEqual([r.get("failedCheck") for r in got["results"]],
                                     ["selected row inside viewport"] * 2)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_selection_requires_player_even_when_every_fact_matches(self):
        folder = os.path.join(ROOT, "examples", "RowCheck")
        plan = ct.load_yaml(os.path.join(folder, "plans", "row.yaml"))
        self.assertFalse(ct.quality_warnings(plan))
        code, text = ct.replay_flow(plan)
        self.assertEqual(code, 0, text)
        self.assertEqual(text.count("replay ok"), 2)
        required = ct.scenario_requirements(os.path.join(folder, "tests", "scenarios.json"))
        got = ct.addon_tests(folder, check_scenarios=required, fail_on_error=True)
        self.assertEqual([r["status"] for r in ct.scenario_report(got, required)], ["verified"] * 2, got["results"])
        preds = ct.test_predictions(got)
        steps = plan["sections"][0]["steps"]
        self.assertEqual(steps[-1]["verify"], ["player", "assertions"])
        self.assertFalse(steps[-1].get("auto"))
        runs = {}
        for flavor, client in ct.FLAVOR.items():
            self.assertEqual(set(preds[flavor]), {step["id"] for step in steps})
            records = {}
            for step in steps:
                attempt = {"n": 1, "claimed": "pass", "verdict": "pass", "evidence": "matched",
                           "outcomes": [{"result": "pass"} for a in step["assertions"]]}
                if step.get("auto"):
                    attempt["by"] = "auto"
                records[step["id"]] = {"verdict": "pass", "attempts": [attempt]}
            runs[client] = {"addon": plan["addon"], "planTitle": plan["title"], "client": flavor, "endedAt": 123,
                            "targetVersion": "0.1.0", "build": got["builds"][client], "steps": records,
                            "planDigest": ct.encode(plan).split("!")[2]}
        def report():
            return ct.drift_evidence(preds, runs, plan, "0.1.0", got["builds"])
        self.assertTrue(report()["complete"], report())
        rec = runs["era"]["steps"]["row.restore"]
        attempt = rec["attempts"][0]
        for patch in ({"by": "auto"}, {"claimed": None}, {"claimed": "partial"}, {"claimed": "fail"}):
            with self.subTest(patch=patch), unittest.mock.patch.dict(attempt, patch):
                self.assertFalse(report()["complete"])
        for verdict in ("partial", "skip", "fail"):
            with unittest.mock.patch.dict(rec, verdict=verdict), unittest.mock.patch.dict(attempt, claimed=verdict, verdict=verdict):
                self.assertFalse(report()["complete"])
        attempt["n"] = 2
        rec["attempts"].insert(0, {"n": 1, "verdict": "fail", "claimed": "fail"})
        self.assertTrue(report()["complete"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_row_handoff_through_real_callbacks(self):
        plan = ct.merge_sections(ct.load_yaml(os.path.join(ROOT, "examples", "RowCheck", "plans", "row.yaml")))
        self.assertIsInstance(plan["sections"][0]["steps"][-1]["expect"], str)
        automatic = ("row.select", "row.reload", "row.saved")
        visual = "row.restore"
        steps = (*automatic, visual)
        preds = {ct.FLAVOR[client]: {step: {"predicted": "pass"} for step in steps} for client, _ in ct.CLIENTS}
        manifests = {fl: json.loads((Path(ROOT) / "tools" / "clients" / (fl + ".json")).read_text(encoding="utf-8"))
                     for fl in preds}
        builds = {fl: manifests[fl]["build"] for fl in preds}
        open_runs, finished_runs = {}, {}
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "row.ct"
            path.write_text(ct.encode(plan))
            for client, _ in ct.CLIENTS:
                with self.subTest(client=client):
                    fl = ct.FLAVOR[client]
                    interface = str(manifests[fl]["interface"])
                    result = ct.run_luajit(["tests/row_handoff.lua", str(path), interface, builds[fl]], ROOT)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    partial, finished = map(ct.decode, result.stdout.splitlines())
                    self.assertEqual(partial["runId"], finished["runId"])
                    self.assertIsNone(partial.get("endedAt"))
                    self.assertEqual(partial["steps"][visual]["verdict"], "pending")
                    self.assertEqual(finished["steps"][visual]["attempts"][-1]["claimed"], "pass")
                    open_runs[client] = partial
                    finished_runs[client] = finished
        pending = set()
        opened = ct.drift_evidence(preds, open_runs, plan, "0.1.0", builds, pending_steps=pending)
        self.assertEqual(pending, {visual})
        self.assertFalse(opened["complete"])
        self.assertCountEqual(
            [(r["client"], r["step"], r["status"]) for r in opened["rows"]],
            [(fl, step, "open-matched") for fl in preds for step in automatic]
            + [(fl, step, "missing") for fl in preds for step in steps],
        )
        pending.clear()
        completed = ct.drift_evidence(preds, finished_runs, plan, "0.1.0", builds, pending_steps=pending)
        self.assertEqual(pending, set())
        self.assertTrue(completed["complete"], completed)
        self.assertCountEqual(
            [(r["client"], r["step"], r["status"]) for r in completed["rows"]],
            [(fl, step, "matched") for fl in preds for step in steps],
        )

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_row_replay_extracts_only_the_failed_offset(self):
        from xml.etree import ElementTree as ET

        plan = Path(ROOT) / "examples" / "RowCheck" / "plans" / "row.yaml"
        encoded = ct.encode(ct.merge_sections(ct.load_yaml(plan)))
        digest = encoded.split("!")[2]
        for client, _ in ct.CLIENTS:
            pin = json.loads((Path(ROOT) / "tools" / "clients" / (ct.FLAVOR[client] + ".json")).read_text())
            for sample, expected in (("offset", 1), ("pass", 2), ("visual", 2)):
                with self.subTest(client=client, sample=sample), tempfile.TemporaryDirectory() as d:
                    root = Path(d)
                    compiled = root / "row.ct"
                    compiled.write_text(encoded)
                    result = ct.run_luajit(
                        ["tests/row_handoff.lua", str(compiled), str(pin["interface"]), pin["build"], sample], ROOT
                    )
                    self.assertEqual(result.returncode, 0, result.stderr)
                    _, run = map(ct.decode, result.stdout.splitlines())
                    self.assertEqual(run["planDigest"], digest)
                    self.assertEqual(run["targetVersion"], "0.1.0")
                    self.assertEqual(run["build"], pin["build"])
                    run["character"] = "Privatecharacter-Privaterealm"
                    evidence = root / "evidence"
                    self.assertEqual(ct.write_revision(str(evidence), run), "new")
                    fixture = root / "fixture"
                    replay = ["replay", str(plan), "--fact", "row.restore", "offset"]
                    xml = root / "result.xml"

                    def invoke(*args):
                        return subprocess.run(
                            [sys.executable, str(Path(ROOT) / "tools" / "ct.py"), *replay, *args, "-o", str(xml)],
                            cwd=ROOT, capture_output=True, text=True,
                        )

                    made = invoke("--run", run["runId"], "--dest", str(evidence),
                                  "--expect-version", "0.1.0", "--save-fixture", str(fixture))
                    self.assertEqual(made.returncode, expected, made.stdout + made.stderr)
                    if expected == 2:
                        self.assertFalse(fixture.exists())
                        continue
                    self.assertEqual({p.name for p in fixture.iterdir()}, {"CheckThat.lua", "fixture.json"})
                    meta = (fixture / "fixture.json").read_text()
                    self.assertEqual(json.loads(meta)["digest"], digest)
                    saved = (fixture / "CheckThat.lua").read_text()
                    self.assertIn("190", saved)
                    for private in (run["character"], run["runId"], "row.select", "row.saved",
                                    "resumed run", "logTail"):
                        self.assertNotIn(private, saved + meta)
                    def check_case():
                        cases = ET.parse(xml).findall("testcase")
                        self.assertEqual(len(cases), 1)
                        self.assertEqual(cases[0].get("classname"), "row.restore")
                        self.assertEqual(cases[0].get("name"), "List scrolled to the last four rows")
                        self.assertIsNotNone(cases[0].find("failure"))

                    check_case()
                    replayed = invoke("--sv", str(fixture))
                    self.assertEqual(replayed.returncode, 1, replayed.stdout + replayed.stderr)
                    check_case()
                    duplicate = invoke("--run", run["runId"], "--dest", str(evidence),
                                       "--expect-version", "0.1.0", "--save-fixture", str(fixture))
                    self.assertEqual(duplicate.returncode, 2, duplicate.stdout + duplicate.stderr)
                    self.assertEqual((fixture / "fixture.json").read_text(), meta)
                    self.assertEqual((fixture / "CheckThat.lua").read_text(), saved)

    def test_duplicate_revision_numbers_compare_exported_content(self):
        with tempfile.TemporaryDirectory() as dest:
            run = dict(runId="R/1", revision=1, steps={}, current="a")
            ct.write_revision(dest, run)
            folder = Path(dest, "runs/R_1")
            alias = folder / "r01.json"
            alias.write_text(json.dumps(dict(run, current="b")))
            self.assertEqual(ct.revision_conflicts(dest), 0)
            alias.write_text(json.dumps(dict(run, steps={"a": {"verdict": "fail"}})))
            self.assertEqual(ct.revision_conflicts(dest), 1)
            self.assertTrue(any("r01.json" in p and "r1.json" in p for p in ct.status_data(dest)[1]))
            ct.note_problem(dest, "run R/1 revision 1 already stored with different content")
            self.assertEqual(ct.revision_conflicts(dest), 1)
            ct.write_revision(dest, dict(run, revision=2))
            (folder / "r02.json").write_text("{")
            self.assertEqual(ct.revision_conflicts(dest), 2)
            self.assertEqual(json.loads(alias.read_text())["steps"]["a"]["verdict"], "fail")

    def test_strict_revision_identity(self):
        with tempfile.TemporaryDirectory() as dest:
            run = dict(runId="R/1", revision=1, steps={})
            ct.write_revision(dest, run)
            path = Path(dest) / "runs/R_1/r2.json"
            for invalid in (run, dict(run, revision=2, runId="another"), dict(run, revision=True),
                            dict(run, revision=2, runId=None)):
                with self.subTest(invalid=invalid):
                    path.write_text(json.dumps(invalid))
                    self.assertEqual(ct.latest_runs(dest)["R_1"], invalid)
                    skipped = []
                    self.assertEqual(ct.latest_runs(dest, skipped, verify_identity=True)["R_1"], run)
                    self.assertEqual([r[:2] for r in skipped], [("R_1", "r2.json")])
                    self.assertTrue(any("r2.json is unreadable" in p for p in ct.status_data(dest)[1]))

    def test_predicted_failure_requires_matching_recorded_scope(self):
        runs = self.runs({"a": "fail"})
        run = runs["KeepThat-1"]
        assertion = dict(kind="fact", source="facts", label="count")
        plan = {"addon": "KeepThat", "title": "t", "sections": [{"steps": [{"id": "a", "assertions": [assertion]}]}]}
        for scope, saved in (("session", {"scope": "session"}), ("run", {"since": "run"})):
            assertion["scope"] = scope
            run.update(planDigest=ct.encode(plan).split("!")[2], targetVersion="2", endedAt=123)
            for recorded, expected in ((saved, True), ({"scope": "attempt"}, False)):
                outcome = dict(result="fail", kind="fact", source="facts", label="count", **recorded)
                run["steps"]["a"]["attempts"][0]["outcomes"] = [outcome]
                result = ct.drift_evidence(self.preds(a="fail"), runs, plan, "2", {"era": "1"})
                self.assertEqual(result["complete"], expected, (scope, recorded))

    def test_selected_results_complete_without_closing(self):
        steps = {v: {"verdict": v} for v in ("pass", "partial", "fail", "skip")}
        run = dict(steps=steps, order=list(steps))
        steps.update(other={"verdict": "inapplicable"}, omitted={"verdict": "deselected"})
        self.assertTrue(ct.finished(run))
        for v in ("pending", "unverified", "unknown"):
            with unittest.mock.patch.dict(steps["fail"], verdict=v):
                self.assertFalse(ct.finished(run))
        self.assertFalse(ct.finished(dict(run, order=run["order"] + ["missing"])))
        self.assertFalse(ct.finished(dict(run, steps={})))
        self.assertFalse(ct.finished(dict(steps={"a": {"verdict": "deselected"}})))

    def test_character_inapplicable_card_counts_as_resolved_without_closing(self):
        plan = {"sections": [{"id": "main", "steps": [{"id": "a"}, {"id": "b"}]}]}
        run = dict(selected={"main": True}, order=["a", "b"], steps={
            "a": {"verdict": "pass"},
            "b": {"verdict": "inapplicable", "unmet": "Needs a Mage."},
        })
        for required_plan in (None, plan):
            self.assertTrue(ct.finished(run, required_plan))
            self.assertFalse(ct.finished(dict(run, order=["a"]), required_plan))
            with unittest.mock.patch.dict(run["steps"]["b"], unmet=True):
                self.assertFalse(ct.finished(run, required_plan))
        self.assertFalse(ct.finished(dict(run, order=["b", "a"]), plan))

    def test_required_evidence(self):
        preds = self.preds(a="pass")
        runs = self.runs({"a": "pass"})
        run = runs["KeepThat-1"]
        plan = {"addon": "KeepThat", "title": "t", "sections": [{"steps": [{"id": "a", "assertions": [{}]}]}]}
        run.update(planDigest=ct.encode(plan).split("!")[2], targetVersion="2", endedAt=123)
        attempt = run["steps"]["a"]["attempts"][0]
        attempt.update(build="2", outcomes=[{"result": "pass"}])

        def check():
            return ct.drift_evidence(preds, runs, plan, "2", {"era": "2"})

        with unittest.mock.patch.dict(run, endedAt=None):
            self.assertTrue(check()["complete"])
        for end in (0, False, "123"):
            with self.subTest(end=end), unittest.mock.patch.dict(run, endedAt=end):
                result = check()
                self.assertFalse(result["complete"])
                self.assertEqual([r["status"] for r in result["rows"]], ["open-matched", "missing"])
        with unittest.mock.patch.dict(runs, separate=dict(run, steps={"a": {"verdict": "deselected"}})):
            self.assertTrue(check()["complete"])
        self.assertTrue(check()["complete"])
        for key, value in (("planDigest", "old"), ("targetVersion", None), ("client", "forever-camelot")):
            with self.subTest(key=key), unittest.mock.patch.dict(run, {key: value}):
                self.assertFalse(check()["complete"])
        with unittest.mock.patch.dict(attempt, finishedBuild="3"):
            self.assertFalse(check()["complete"])
            self.assertEqual(check()["rows"][0]["status"], "stale-build")
            self.assertFalse(ct.drift_evidence(preds, runs, plan, "2", {"era": "3"})["complete"])
        for patch in ({"build": "old"}, {"outcomes": []}, {"outcomes": [{"result": "pass", "diagnostic": True}]},
                      {"outcomes": [{"result": "fail"}]}, {"outcomes": [{"result": "unverified"}]}):
            with self.subTest(patch=patch), unittest.mock.patch.dict(attempt, patch):
                self.assertFalse(check()["complete"])
        for result in ("partial", "skip", "pending", "fail", "unverified"):
            with unittest.mock.patch.dict(run["steps"]["a"], verdict=result):
                self.assertFalse(check()["complete"])
        attempt["n"] = 2
        run["steps"]["a"]["attempts"].insert(0, {"verdict": "fail", "outcomes": [{"result": "fail"}]})
        self.assertTrue(check()["complete"])
        with unittest.mock.patch.dict(attempt, claimed="pass", verdict="fail", evidence="contradicts", outcomes=[{"result": "fail"}]), \
                unittest.mock.patch.dict(run["steps"]["a"], verdict="fail"), unittest.mock.patch.dict(preds["era"]["a"], predicted="fail"):
            self.assertEqual(check()["rows"][0]["status"], "contradicted")
        with unittest.mock.patch.dict(attempt, outcomes=[{"result": "pass"}]), \
                unittest.mock.patch.dict(runs, old=dict(run, targetVersion="1")):
            self.assertTrue(check()["complete"])
        preds["era"]["b"] = preds["era"]["a"]
        self.assertFalse(check()["complete"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_require_evidence_command(self):
        self.assertEqual(self.drift_cli("partial")[0], 0)
        self.assertEqual(self.drift_cli("pass", "--require-evidence")[0], 2)
        args = ("--require-evidence", "--expect-version", "1.0")
        code, out = self.drift_cli("partial", *args)
        self.assertEqual(code, 1)
        self.assertIn("missing", out)
        code, out = self.drift_cli("pass", *args, "--format", "json")
        self.assertFalse(json.loads(out)["evidence"]["complete"])
        code, out = self.drift_cli("pass", *args, checked=True)
        self.assertEqual(code, 0, out)
        self.assertIn("Evidence complete", out)
        code, out = self.drift_cli("pass", *args, checked=True, conflict=True)
        self.assertEqual(code, 1)
        self.assertIn("1 conflicting revision", out)
        self.assertEqual(self.drift_cli("pass", checked=True, conflict=True)[0], 0)
        code, out = self.drift_cli("pass", *args, checked=True, duplicate=True)
        self.assertEqual(code, 1)
        self.assertIn("1 conflicting revision", out)
        code, out = self.drift_cli("pass", *args, checked=True, renamed=True)
        self.assertEqual(code, 1)
        self.assertIn("1 unreadable revision", out)
        self.assertEqual(self.drift_cli("pass", checked=True, renamed=True)[0], 0)
        code, out = self.drift_cli("pass", *args, checked=True, damaged=True)
        self.assertEqual(code, 1)
        self.assertIn("1 unreadable revision", out)
        self.assertEqual(self.drift_cli("pass", checked=True, damaged=True)[0], 0)
        code, out = self.drift_cli("partial", *args, checked=True)
        self.assertEqual(code, 1)
        self.assertIn("partial", out)

    def test_evidence_text_counts_each_step_once_and_separates_historical_scores(self):
        rep = ct.drift_report(self.preds(a="pass"), self.runs({"a": "partial"}))
        original = ct.drift_text(rep)
        self.assertIn("era: 1 of 1 predictions matched (100%)", original)
        statuses = {"era": {"a": ["matched", "partial"], "b": ["matched", "matched", "stale-plan"],
                            "c": ["open-matched", "missing"], "d": ["matched", "open-contradicted"]},
                    "forever": {"a": ["matched"], "b": ["stale-build", "missing"]}}
        rows = [dict(client=client, step=sid, status=status) for client, steps in statuses.items()
                for sid, values in steps.items() for status in values]
        rep["evidence"] = dict(complete=False, rows=rows)
        text = ct.drift_text(rep)
        self.assertTrue(text.startswith("Evidence incomplete"))
        self.assertIn("era: 1 of 4 steps have matching current evidence", text)
        self.assertIn("forever: 1 of 2 steps have matching current evidence", text)
        self.assertIn("Historical comparison (partial counts as pass)\n" + original, text)

    def test_totals_count_wrong_passes_and_never_a_partial(self):
        preds = self.preds(a="pass", b="pass", c="fail", d="pass", e="fail", f="pass")
        rep = ct.drift_report(preds, self.runs({"a": "pass", "b": "fail", "c": "pass", "d": "partial", "e": "partial", "f": "skip"}))
        self.assertEqual(rep["counts"]["era"], {"predictedPass": 2, "wrongPass": 1, "predictedFail": 1, "wrongFail": 1, "partial": 2, "noResult": 1})
        clean = ct.drift_report(self.preds(a="pass"), self.runs({"a": "pass"}))
        total = ct.drift_total([rep, clean])
        era = total["clients"]["era"]
        self.assertEqual((era["reports"], era["predictedPass"], era["wrongPass"], era["wrongPassRate"], era["wrongFailRate"]), (2, 3, 1, 0.333, 1.0))
        self.assertIn("passed offline, failed in the game: 1 of 3 (33.3%)", ct.drift_total_text(total))
        self.assertNotIn("KeepThat", json.dumps(total))
        with self.assertRaisesRegex(ValueError, "with counts"):
            ct.drift_total([{"flavors": {}}])
        good = rep["counts"]["era"]
        for bad in ({"Someone": good}, {"era": dict(good, wrongPass=3)}, {"era": dict(good, noResult=-1)}, {"era": {}}):
            with self.assertRaisesRegex(ValueError, "not valid"):
                ct.drift_total([{"counts": bad}])

    def test_matching_predictions_score_and_a_wrong_one_is_drift(self):
        rep = ct.drift_report(self.preds(a="pass", b="pass", c="fail"), self.runs({"a": "pass", "b": "fail", "c": "fail"}))
        self.assertEqual(rep["flavors"]["era"], {"matched": 2, "total": 3, "score": 0.667})
        self.assertEqual([(d["step"], d["predicted"], d["actual"]) for d in rep["drift"]], [("b", "pass", "fail")])
        self.assertIn("era: 2 of 3 predictions matched (67%)", ct.drift_text(rep))
        self.assertIn("drift  era  KeepThat-1  b  predicted pass, the run fail", ct.drift_text(rep))

    def test_a_step_the_run_did_not_judge_and_another_client_are_left_out(self):
        rep = ct.drift_report(self.preds(a="pass", b="pass"), self.runs({"a": "unverified", "b": "skip"}))
        self.assertEqual(rep["flavors"]["era"], {"matched": 0, "total": 0, "score": None})
        rep = ct.drift_report(self.preds(a="pass"), self.runs({"a": "fail"}, "forever-camelot"))
        self.assertEqual((rep["flavors"]["era"]["total"], rep["drift"]), (0, []))
        self.assertIn("no run to compare", ct.drift_text(rep))

    def test_a_run_of_another_plan_is_left_out(self):
        rep = ct.drift_report(self.preds(a="pass"), self.runs({"a": "fail"}), "KeepThat", "other")
        self.assertEqual(rep["flavors"]["era"]["total"], 0)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_predictions_come_from_the_offline_block_for_each_client(self):
        p = ct.load_yaml(self.PLAN)
        first = p["sections"][0]["steps"][0]["id"]
        p["offline"].update(level=6, tocs={"era": p["offline"]["toc"], "forever": p["offline"]["toc"]}, predicts={first: ["offline.1", "offline.2"]})
        root = os.path.dirname(os.path.dirname(self.PLAN))
        got = ct.predictions(p, root)
        self.assertEqual(sorted(got), ["era", "forever"])
        self.assertEqual(got["era"][first]["predicted"], "pass")
        p["offline"]["steps"][0]["returns"] = ["Wrong"]
        bad = ct.predictions(p, root)["era"][first]
        self.assertEqual(bad["predicted"], "fail")
        self.assertIn("expected [Wrong]", bad["why"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_the_command_runs_as_a_subprocess_and_json_and_errors_exit_cleanly(self):
        p = ct.load_yaml(self.PLAN)
        first = p["sections"][0]["steps"][0]["id"]
        p["offline"].update(level=6, tocs={"era": p["offline"]["toc"]}, predicts={first: ["offline.1"]})
        with tempfile.TemporaryDirectory() as d:
            plan = os.path.join(d, "plan.yaml")
            with open(plan, "w") as f: json.dump(p, f)
            args = [sys.executable, os.path.join(ROOT, "tools", "ct.py"), "drift", plan, "--addons", os.path.dirname(os.path.dirname(self.PLAN)), "--dest", os.path.join(d, "none")]
            out = subprocess.run(args + ["--strict"], capture_output=True, text=True)
            self.assertEqual((out.returncode, out.stdout.strip()), (1, "era: no run to compare"), out.stderr)   # strict: nothing was compared
            out = subprocess.run(args + ["--format", "json"], capture_output=True, text=True)
            self.assertEqual(json.loads(out.stdout)["flavors"]["era"]["total"], 0)
        out = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "ct.py"), "drift", self.PLAN], capture_output=True, text=True)
        self.assertEqual(out.returncode, 2)
        self.assertIn("no predicts", out.stderr)

    def drift_cli(self, results, *extra, version="1.0", mutate=None, checked=False, damaged=False, conflict=False, renamed=False, duplicate=False):
        p = ct.load_yaml(self.PLAN)
        first = p["sections"][0]["steps"][0]["id"]
        p["offline"].update(level=6, tocs={"era": p["offline"]["toc"]}, predicts={first: ["offline.1"]})
        if mutate:
            mutate(p)
        run = {"R-1": {"planTitle": p["title"], "addon": p["addon"], "revision": 1, "client": "classic-era", "build": "1", "character": "X",
                       "targetVersion": version, "order": [first], "steps": {first: {"verdict": results, "attempts": [{"n": 1, "verdict": results}]}}}}
        if checked:
            step = p["sections"][0]["steps"][0]
            step.update(verify=["assertions"], assertions=[{"kind": "state", "probe": "money", "op": "ge", "value": 1, "label": "At least one copper"}])
            with open(os.path.join(ROOT, "tools", "clients", "era.json")) as f:
                run["R-1"].update(endedAt=123, planDigest=ct.encode(ct.merge_sections(p)).split("!")[2], build=json.load(f)["build"])
            run["R-1"]["steps"][first]["attempts"][0]["outcomes"] = [{"result": "pass"}]
        with tempfile.TemporaryDirectory() as d:
            plan = os.path.join(d, "plan.yaml")
            with open(plan, "w") as f: json.dump(p, f)
            buf = io.StringIO()
            records = Path(d) / "runs" / "R-1"
            records.mkdir(parents=True)
            (records / "r1.json").write_text(json.dumps(run["R-1"]))
            if conflict:
                ct.note_problem(d, "run R-1 revision 1 already stored with different content; kept the first")
            if duplicate:
                other = dict(run["R-1"], steps={first: {"verdict": "fail"}})
                (records / "r01.json").write_text(json.dumps(other))
            if renamed:
                (records / "r1.json").rename(records / "r2.json")
            if damaged:
                (records / "r2.json").write_text("{")
            with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(io.StringIO()):
                code = ct.main(["drift", plan, "--addons", os.path.dirname(os.path.dirname(self.PLAN)), "--dest", d, "--strict", *extra])
        return code, buf.getvalue()

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_strict_fails_on_a_wrong_prediction_and_prints_it(self):
        self.assertEqual(self.drift_cli("pass")[0], 0)
        code, text = self.drift_cli("fail")
        self.assertEqual(code, 1)
        self.assertIn("era: 0 of 1 predictions matched", text)
        self.assertIn("predicted pass, the run fail (offline.1)", text)
        self.assertEqual(json.loads(self.drift_cli("fail", "--format", "json")[1])["drift"][0]["actual"], "fail")
        self.assertEqual(json.loads(self.drift_cli("fail", "--format", "json")[1])["format"], ct.JSON_FORMAT)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_run_of_another_version_is_left_out_and_strict_fails_when_nothing_was_compared(self):
        code, text = self.drift_cli("fail", "--expect-version", "2.0", version="1.0")
        self.assertEqual(code, 1)
        self.assertIn("no run to compare", text)
        self.assertIn("left out, another addon version: R-1", text)
        self.assertEqual(self.drift_cli("fail", "--expect-version", "1.0", version="1.0")[0], 1)
        self.assertIn("0 of 1", self.drift_cli("fail", "--expect-version", "1.0", version="1.0")[1])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_an_offline_block_that_did_not_run_predicts_nothing(self):
        code, text = self.drift_cli("pass", mutate=lambda p: p["offline"]["mocks"].update(loadstring={"returns": [1]}))
        self.assertEqual((code, text), (2, ""))
        with self.assertRaisesRegex(RuntimeError, "did not run on era.*not on the allow list"):
            p = ct.load_yaml(self.PLAN)
            p["offline"].update(level=6, tocs={"era": p["offline"]["toc"]}, predicts={p["sections"][0]["steps"][0]["id"]: ["offline.1"]})
            p["offline"]["mocks"].update(loadstring={"returns": [1]})
            ct.predictions(p, os.path.dirname(os.path.dirname(self.PLAN)))

    def test_predictions_need_predicts_and_tocs(self):
        p = ct.load_yaml(self.PLAN)
        with self.assertRaisesRegex(ValueError, "no predicts"):
            ct.predictions(p, ".")
        p["offline"]["predicts"] = {"x": ["offline.1"]}
        with self.assertRaisesRegex(ValueError, "no tocs"):
            ct.predictions(p, ".")


class ReportTable(unittest.TestCase):
    def table(self, steps, order=None):
        run = {"R-1": {"planTitle": "t", "addon": "KeepThat", "revision": 1, "client": "c", "build": "1", "character": "X",
                       "order": order or list(steps), "steps": steps}}
        text = ct.report_text(run)
        return [ln for ln in text.splitlines() if ln.split()[:1] and ln.split()[0] in steps or ln.startswith("step ")]

    def rows(self, steps):
        return {ln.split()[0]: ln.split() for ln in self.table(steps)[1:] if "attempt " not in ln}

    def att(self, verdict, outcomes=None, note=None):
        a = {"n": 1, "verdict": verdict}
        if outcomes is not None:
            a["outcomes"] = [{"result": r} for r in outcomes]
        if note:
            a["note"] = note
        return a

    def test_every_step_has_a_row_with_its_evidence_state(self):
        steps = {
            "p": {"verdict": "pass", "attempts": [self.att("pass", ["pass", "pass"])]},
            "q": {"verdict": "pass", "attempts": [self.att("pass")]},
            "f": {"verdict": "fail", "attempts": [self.att("fail", ["fail"], "broke"), self.att("fail", ["pass", "fail"])]},
            "u": {"verdict": "unverified", "attempts": [self.att("unverified", ["pass", "unverified"])]},
            "s": {"verdict": "skip", "attempts": [self.att("skip")]},
            "i": {"verdict": "inapplicable", "attempts": []},
            "w": {"verdict": "pending", "attempts": []},
        }
        rows = self.rows(steps)
        self.assertEqual(rows["p"][:4], ["p", "pass", "met", "1"])
        self.assertEqual(rows["q"][:4], ["q", "pass", "none", "1"], "a click-only pass shows no evidence")
        self.assertEqual(rows["f"][:4], ["f", "fail", "bad", "2"])
        self.assertEqual(rows["u"][:4], ["u", "unverified", "missing", "1"])
        self.assertEqual(rows["s"][:4], ["s", "skip", "none", "1"])
        self.assertEqual(rows["i"][:4], ["i", "inapplicable", "none", "0"])
        self.assertEqual(rows["w"][:4], ["w", "pending", "none", "0"])

    def test_a_reopened_step_shows_no_old_note_or_evidence(self):
        steps = {"r": {"verdict": "pending", "attempts": [self.att("fail", ["fail"], "broke")]}}
        row = self.rows(steps)["r"]
        self.assertEqual(row[:4], ["r", "pending", "none", "1"]); self.assertEqual(row[4:], ["awaiting", "retry"])

    def test_a_step_the_client_does_not_use_still_has_a_row(self):
        steps = {"a": {"verdict": "pass", "attempts": [self.att("pass", ["pass"])]}, "z": {"verdict": "inapplicable", "attempts": []}}
        run = {"R-1": {"planTitle": "t", "addon": "K", "revision": 1, "order": ["a"], "steps": steps}}
        rows = [ln.split() for ln in ct.report_text(run).splitlines() if ln.startswith("z ")]
        self.assertEqual(rows[0][:3], ["z", "inapplicable", "none"])

    def test_a_run_without_order_lists_its_steps(self):
        run = {"R-1": {"planTitle": "t", "addon": "K", "revision": 1, "steps": {"s": {"verdict": "pass", "attempts": []}}}}
        self.assertTrue(any(ln.startswith("s ") for ln in ct.report_text(run).splitlines()))

    def test_an_order_naming_a_missing_step_does_not_stop_the_report(self):
        run = {"R-1": {"planTitle": "t", "addon": "K", "revision": 1, "order": ["s"], "steps": {}}}
        self.assertTrue(any(ln.startswith("s ") for ln in ct.report_text(run).splitlines()))

    def test_an_outcome_without_a_result_is_not_evidence(self):
        a = {"n": 1, "verdict": "pass", "outcomes": [{}]}
        self.assertEqual(self.rows({"m": {"verdict": "pass", "attempts": [a]}})["m"][2], "missing")

    def test_a_unicode_line_break_in_a_note_does_not_split_the_row(self):
        note = "one" + chr(0x2028) + "two" + chr(0x85) + "three\r\nfour"
        steps = {"u": {"verdict": "pass", "attempts": [self.att("pass", ["pass"], note)]}}
        text = ct.report_text({"R-1": {"planTitle": "t", "addon": "K", "revision": 1, "order": ["u"], "steps": steps}})
        rows = [ln for ln in text.splitlines() if ln.startswith("u ")]
        self.assertEqual(len(rows), 1); self.assertIn("one two three four", rows[0])

    def test_diagnostic_checks_do_not_count_as_evidence(self):
        a = {"n": 1, "verdict": "pass", "outcomes": [{"result": "unverified", "diagnostic": True}]}
        self.assertEqual(self.rows({"d": {"verdict": "pass", "attempts": [a]}})["d"][2], "none")

    def test_the_note_shows_and_a_long_one_is_cut(self):
        steps = {"n": {"verdict": "pass", "attempts": [self.att("pass", ["pass"], "x" * 80)]}}
        row = [ln for ln in self.table(steps) if ln.startswith("n ")][0]
        self.assertIn("x" * 37 + "...", row); self.assertNotIn("x" * 38, row)

    def test_passing_steps_get_no_detail_lines_and_failing_ones_keep_theirs(self):
        steps = {"p": {"verdict": "pass", "attempts": [self.att("pass", ["pass"])]},
                 "f": {"verdict": "fail", "attempts": [self.att("fail", ["fail"], "broke")]}}
        text = ct.report_text({"R-1": {"planTitle": "t", "addon": "K", "revision": 1, "order": ["p", "f"], "steps": steps}})
        self.assertIn("- f: fail", text); self.assertIn("attempt 1: fail note=broke", text)
        self.assertNotIn("- p:", text)


class ClientNames(unittest.TestCase):
    def test_short_client_names_validate_and_compile_to_the_long_ones(self):
        p = good()
        p["sections"][0]["clients"] = ["era"]
        p["sections"][0]["steps"][1]["clients"] = ["forever", "forever-camelot"]
        self.assertEqual(ct.validate(p), [])
        steps = ct.merge_sections(p)["sections"][0]["steps"]
        self.assertEqual(steps[0]["clients"], ["classic-era"], "a section's short name is written long")
        self.assertEqual(steps[1]["clients"], ["forever-camelot"], "and duplicates collapse")


class ShapesImport(unittest.TestCase):
    """ct.py shapes: the counts and types /ctp shapes saved become tools/clients/measured-shapes.json."""
    SV = '''CTProbeDB = {
["shapes"] = { ["1.15.9.70576"] = {
["UnitClassification"] = { [""] = { ["n"] = 0, ["t"] = {} }, ["player"] = { ["n"] = 4, ["t"] = { "string", "true", "nil", "number" } }, ["target"] = { ["err"] = true } },
["GetInventoryItemLink"] = { [""] = { ["n"] = 0, ["t"] = {} }, ["slot:3"] = { ["n"] = 1, ["t"] = { "string" } }, ["slot:1"] = { ["n"] = 1, ["t"] = { "nil" } } },
["GetNumGuildMembers"] = { [""] = { ["n"] = 0, ["t"] = {} }, ["1"] = { ["n"] = 0, ["t"] = {} } },
["GetMoney"] = { [""] = { ["err"] = true } },
} },
["shapesInfo"] = { ["1.15.9.70576"] = { ["toc"] = 11509 } },
}
'''

    def run_shapes(self, text, out, expect=0):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        path = os.path.join(d, "CTProbe.lua")
        with open(path, "w") as f: f.write(text)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(ct.main(["shapes", "--src", path, "-o", out]), expect)
        return buf.getvalue()

    def test_the_first_template_that_answered_is_kept(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "clients", "measured-shapes.json")
        self.assertIn("era 3 functions", self.run_shapes(self.SV, out))
        with open(out) as f: data = json.load(f)
        era = data["clients"]["era"]
        self.assertEqual(data["format"], 1)
        self.assertEqual(era["UnitClassification"], {"args": "player", "n": 4, "types": ["string", "true", "nil", "number"]})
        self.assertEqual(era["GetInventoryItemLink"], {"args": "slot:1", "n": 1, "types": ["nil"]}, "slots are tried in name order after the plain templates")
        self.assertEqual(era["GetNumGuildMembers"], {"args": "none", "n": 0, "types": []})
        self.assertNotIn("GetMoney", era, "a function whose every call raised says nothing")

    def test_a_second_run_adds_and_keeps_what_it_did_not_measure(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "m.json")
        with open(out, "w") as f: json.dump({"format": 1, "clients": {"era": {"GetOld": {"args": "", "n": 1, "types": ["number"]}}, "forever": {"GetOther": {"args": "", "n": 0, "types": []}}}}, f)
        self.run_shapes(self.SV.replace("11509", "16001"), out)
        with open(out) as f: data = json.load(f)
        self.assertIn("GetOld", data["clients"]["era"]); self.assertIn("GetOther", data["clients"]["forever"])
        self.assertIn("UnitClassification", data["clients"]["forever"], "an interface from 16000 is Forever")
        self.assertNotIn("UnitClassification", data["clients"]["era"])

    def refused(self, body, info='["1.15.9.70576"] = { ["toc"] = 11509 }'):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "m.json")
        self.run_shapes('CTProbeDB = {\n["shapes"] = { ["1.15.9.70576"] = {\n%s\n} },\n["shapesInfo"] = { %s },\n}\n' % (body, info), out, expect=2)
        self.assertFalse(os.path.exists(out))

    def test_a_bad_import_is_refused_not_a_crash(self):
        self.refused('["GetNoSuchThing"] = { [""] = { ["n"] = 0, ["t"] = {} } },')
        self.refused('["GetMoney"] = { ["weird"] = { ["n"] = 0, ["t"] = {} } },')
        self.refused('["GetMoney"] = { ["slot:20"] = { ["n"] = 0, ["t"] = {} } },')
        self.refused('["GetMoney"] = { [""] = { ["n"] = 2, ["t"] = { "number" } } },')
        self.refused('["GetMoney"] = { [""] = { ["n"] = 1, ["t"] = { "number", "string" } } },')
        self.refused('["GetMoney"] = { [""] = { ["n"] = 1, ["t"] = { "|cffSecret" } } },')
        self.refused('["GetMoney"] = { [""] = { ["n"] = 1, ["t"] = { "boolean" } } },')
        self.refused('["GetMoney"] = { [""] = { ["n"] = 1 } },')
        self.refused('["GetMoney"] = { [""] = { ["n"] = 1.5, ["t"] = { "number" } } },')
        self.refused('["GetMoney"] = { [""] = { ["n"] = 100000000, ["t"] = {} } },')
        self.refused('["GetMoney"] = { [""] = 5 },')

    def test_a_later_run_that_saw_less_keeps_the_richer_measurement(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "m.json")
        self.run_shapes(self.SV, out)
        empty = self.SV.replace('["UnitClassification"] = { [""] = { ["n"] = 0, ["t"] = {} }, ["player"] = { ["n"] = 4, ["t"] = { "string", "true", "nil", "number" } }, ["target"] = { ["err"] = true } },',
                                '["UnitClassification"] = { [""] = { ["n"] = 0, ["t"] = {} } },')
        self.assertNotEqual(empty, self.SV)
        self.run_shapes(empty, out)
        with open(out) as f: era = json.load(f)["clients"]["era"]
        self.assertEqual(era["UnitClassification"]["n"], 4, "an empty later run does not overwrite")
        bigger = self.SV.replace('"string", "true", "nil", "number" }', '"string", "true", "nil", "number", "table" }').replace('["n"] = 4,', '["n"] = 5,')
        self.run_shapes(bigger, out)
        with open(out) as f: era = json.load(f)["clients"]["era"]
        self.assertEqual(era["UnitClassification"]["n"], 5, "a larger count replaces")

    def test_a_file_without_shapes_is_refused(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        self.run_shapes('CTProbeDB = { ["version"] = 15 }\n', os.path.join(d, "m.json"), expect=2)
        self.assertFalse(os.path.exists(os.path.join(d, "m.json")))



class BehaviorProbe(unittest.TestCase):
    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_freeze_writes_replay_denied_native_operations(self):
        for client in ct.CLIENT_ALIAS:
            surface = json.loads((Path(ROOT) / "tools/clients" / f"{client}.json").read_text())
            trace = {"revision": 1, "interface": surface["interface"], "build": surface["build"], "status": "complete"}
            for op in ("add", "replace", "delete", "rawAdd", "rawReplace", "metatable"):
                trace[op] = trace[op + "Changed"] = False
            with unittest.mock.patch.object(ct, "sv_json", return_value={"CTProbeDB":{"measure":{"freezeWrites":trace}}}):
                def compare(code, message):
                    buf = io.StringIO()
                    with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
                        self.assertEqual(ct.main(["behavior", "--freeze-writes", "--src", "sample"]), code)
                    self.assertIn(message, buf.getvalue())
                compare(0, "all 12 frozen write checks matched")
                with unittest.mock.patch.object(ct, "offline_behavior", return_value=dict(trace)):
                    with unittest.mock.patch.dict(trace, delete=True, replaceChanged=True):
                        compare(1, "different delete, replaceChanged")
                    for change in (dict(status="freeze-rejected"), dict(revision=True), dict(delete=0),
                                   dict(interface=True), dict(build="old")):
                        with unittest.mock.patch.dict(trace, change):
                            compare(2, "cannot compare")
                    del trace["addChanged"]
                    compare(2, "cannot compare")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_table_key_comparison_requires_matching_controls_and_provenance(self):
        for client, api in (("era", "SetTableSecurityOption"), ("forever", "settablesecurity")):
            trace = ct.offline_behavior(client, "table_keys")
            self.assertEqual(trace["api"], api)
            self.assertEqual(len(trace["marked"]), 8)
            self.assertFalse(trace["marked"]["absentRawWrite"])
            self.assertTrue(trace["plain"]["presentRawWrite"])
            with unittest.mock.patch.object(ct, "offline_behavior", return_value=trace), \
                    unittest.mock.patch.object(ct, "sv_json", return_value={"CTProbeDB":{"measure":{"tableKeys":trace}}}):
                def compare(code, expected):
                    buf = io.StringIO()
                    with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
                        self.assertEqual(ct.main(["behavior", "--table-keys", "--src", "sample"]), code)
                    self.assertIn(expected, buf.getvalue())
                compare(0, "24")
                with unittest.mock.patch.object(ct, "sv_json", return_value={"CTProbeDB":{
                        "measure":{"tableKeys":trace}, "log":["1 combat=false event ADDON_ACTION_FORBIDDEN CTProbe UNKNOWN()"]}}):
                    compare(2, "forbidden")
                for change in (dict(complete=False), dict(revision=True), dict(status="option-rejected"),
                               dict(marked={}), dict(plain=dict(trace["plain"], absentRead=1))):
                    with unittest.mock.patch.dict(trace, change):
                        compare(2, "incomplete")
                with unittest.mock.patch.object(ct, "offline_behavior", return_value=dict(trace, build="old")):
                    compare(2, "build")
                for group in ("plain", "control", "marked"):
                    changed = dict(trace)
                    changed[group] = dict(trace[group], presentRead=not trace[group]["presentRead"])
                    with unittest.mock.patch.object(ct, "offline_behavior", return_value=changed):
                        compare(1, group + ".presentRead")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_compare_and_detect_divergence(self):
        for client in ("era", "forever"):
            with open(os.path.join(ROOT, "tools", "clients", client + ".json")) as f:
                surface = json.load(f)
            trace = ct.offline_behavior(client)
            self.assertEqual(trace["clickOrder"], ["PreClick:LeftButton", "OnClick:LeftButton", "PostClick:LeftButton"])
            self.assertEqual(trace["build"], surface["build"])
            self.assertTrue(trace["complete"])
            self.assertIsInstance(trace["insertedText"], bool)
            sample = json.loads((Path(ROOT) / "tests/fixtures/CTProbe/behavior.json").read_text())[client]
            provenance, differences = ct.compare_behavior(sample, trace)
            self.assertEqual(provenance, [] if sample["build"] == trace["build"] else ["build"], client)
            self.assertEqual(differences, [], client)
            # Vary one field at a time to test the comparator itself.
            with unittest.mock.patch.object(ct, "offline_behavior", return_value=trace) as replay:
                self.assertEqual(ct.behavior_diff(trace), [])
                for field, value in (("insertedText", not trace["insertedText"]), ("editOrder", ["changed:x:true"]), ("dragAnchor", "TOPLEFT"), ("clickOrder", ["OnMouseDown:LeftButton"])):
                    self.assertEqual(ct.behavior_diff(dict(trace, **{field: value})), [field])
                with self.assertRaisesRegex(ValueError, "build"):
                    ct.behavior_diff(dict(trace, build="1.2.3.4"))
                with self.assertRaisesRegex(ValueError, "incomplete"):
                    ct.behavior_diff(dict(trace, complete=False))
                replay.assert_called_with(client)

    def test_read_only_behavior_data(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "CTProbe.lua")
            with open(path, "w") as f:
                f.write('CTProbeDB = { ["measure"] = { ["behavior"] = { ["build"] = "1.15.9.71313", ["interface"] = 11509, '
                        '["complete"] = true, ["insertedText"] = true, ["clickOrder"] = {"OnClick:LeftButton"}, ["dragAnchor"] = "CENTER", ["editOrder"] = {} } } }')
            buf = io.StringIO()
            trace = {"build": "1.15.9.71313", "interface": 11509, "complete": True, "insertedText": True, "clickOrder": ["OnClick:LeftButton"],
                     "dragAnchor": "CENTER", "editOrder": []}
            with unittest.mock.patch.object(ct, "offline_behavior", return_value=trace), contextlib.redirect_stdout(buf):
                self.assertEqual(ct.main(["behavior", "--src", path]), 0)
                trace["editOrder"] = ["private"]
                self.assertEqual(ct.main(["behavior", "--src", path]), 1)
            self.assertIn("editOrder", buf.getvalue())
            self.assertNotIn("private", buf.getvalue())
            with open(path, "w") as f:
                f.write('CTProbeDB = { ["measure"] = { ["behavior"] = { ["clickOrder"] = {} } } }')
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(ct.main(["behavior", "--src", path]), 2)


class HarvestV17(unittest.TestCase):
    """CTProbe v17: atlases, spell flags, traits, item classes, item extras and widget readings become tools/recordings files, kept to named fields."""
    SV = '''CTProbeDB = {
["harvest"] = {
["build"] = { "1.60.1", "71139", "Dec 1 2026", 16001 },
["atlases"] = { ["good-atlas"] = { ["width"] = 32, ["height"] = 16, ["rawSize"] = { ["x"] = 64, ["y"] = 32 }, ["tilesVertically"] = true, ["file"] = 12345, ["filename"] = "Interface\\\\Foo\\\\Bar", ["owner"] = "Testowner" },
  ["bad name with spaces"] = { ["width"] = 1 }, ["path-atlas"] = { ["width"] = 2, ["file"] = "C:\\\\Users\\\\me\\\\x.blp" },
  ["_uiframe-tab-center"] = { ["width"] = 32, ["height"] = 36, ["tilesHorizontally"] = true, ["file"] = 12345 }, ["_/bad/path"] = { ["width"] = 1 } },
["spellflags"] = { [133] = { ["passive"] = false, ["harmful"] = true, ["subtext"] = "Rank 1", ["baseCooldown"] = 0, ["castCountType"] = "number",
  ["powerCost"] = { { ["type"] = 0, ["cost"] = 30, ["name"] = "Mana" } }, ["owner"] = "Testowner" } },
["schoolStrings"] = { [4] = "Fire" },
["traits"] = { ["tabs"] = { { ["name"] = "Arms", ["points"] = 31, ["talents"] = { { ["name"] = "T1", ["tier"] = 1, ["column"] = 2, ["maxRank"] = 5, ["rank"] = 3 } } } },
  ["specs"] = { [71] = { ["name"] = "Arms", ["nodes"] = { [10] = { ["maxRanks"] = 3, ["currentRank"] = 2, ["entryIDs"] = { 20 } } }, ["loadout"] = "Mine" } } },
["itemclasses"] = { [2] = { ["name"] = "Weapon", ["sub"] = { [7] = { ["name"] = "Swords", ["isArmorType"] = false } } } },
["items"] = { [25] = { ["name"] = "Sword", ["quality"] = 2, ["maxStack"] = 5, ["nReturns"] = 13, ["nilReturns"] = { 11 }, ["stats"] = { ["ITEM_MOD_STRENGTH_SHORT"] = 5, ["lower"] = 1 },
  ["spellName"] = "Spell", ["spellID"] = 4242, ["usable"] = true, ["noMana"] = false, ["set"] = "Set Name", ["isKeystone"] = false, ["guid"] = "Item-1-2-3", ["unique"] = 99 } },
["itemsInstant"] = { [26] = { ["n"] = 7, ["v"] = { 26, "Armor", "Cloth", "INVTYPE_CHEST", 135001, 4, 1 } } },
},
["measure"] = { ["widgets"] = { ["version"] = 17, ["build"] = { "1.60.1", "71139", "Dec 1 2026", 16001 }, ["sections"] = { "defaults" },
  ["defaults"] = { ["Frame"] = { ["IsMouseEnabled"] = { ["n"] = 1, [1] = false } } }, ["levels"] = { ["uiParent"] = { ["strata"] = { ["n"] = 1, [1] = "MEDIUM" } } },
  ["cursor"] = { ["cursorPosition"] = { ["numbers"] = true }, ["leak"] = "a player name", ["x"] = 123.5 } } },
}
'''

    def test_static_item_fields_preserve_zero_false_and_empty_description(self):
        fields = {"minLevel": 0, "sellPrice": 0, "expansionID": 1, "setID": 451,
                  "isCraftingReagent": False, "itemDescription": ""}
        self.assertEqual(ct._shape(fields, ct.ITEM_SPEC), fields)
        self.assertFalse(ct._shape({"setID": 0}, ct.ITEM_SPEC))
        text = self.SV.replace('["maxStack"] = 5', '["sellPrice"] = 0, ["itemDescription"] = "", ["isCraftingReagent"] = false')
        text = text.replace('["nReturns"] = 13, ["nilReturns"] = { 11 }', '["nReturns"] = 18, ["nilReturns"] = { 16 }')
        data = self.read(self.run_recordings(text), "forever-items.json")
        self.assertEqual(data["rev"], 2)
        for key in ("sellPrice", "itemDescription", "isCraftingReagent"):
            self.assertEqual(data["items"]["25"][key], fields[key])
        self.assertFalse(ct._shape({"sellPrice": -1, "minLevel": 2.5, "expansionID": True,
                                    "setID": "451", "itemDescription": {}, "isCraftingReagent": 0}, ct.ITEM_SPEC))

    def test_stack_limit_is_a_positive_whole_number(self):
        for bad in [0, -1, 1.5, True, "5"]:
            self.assertEqual(ct._shape({"name": "Cloth", "maxStack": bad}, ct.ITEM_SPEC), {"name": "Cloth"})

    def run_recordings(self, text=None):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        path = os.path.join(d, "CTProbe.lua")
        with open(path, "w") as f: f.write(text or self.SV)
        out = os.path.join(d, "rec")
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ct.main(["recordings", "--src", path, "-o", out]), 0)
        return out

    def read(self, out, name):
        with open(os.path.join(out, name), encoding="utf-8") as f:
            return json.load(f)

    def test_atlases_keep_the_named_fields_and_a_game_path_only(self):
        out = self.run_recordings()
        a = self.read(out, "forever-atlases.json")
        self.assertEqual((a["format"], a["client"], a["build"]), (1, "forever", "1.60.1"))
        self.assertEqual(a["atlases"]["good-atlas"], {"width": 32, "height": 16, "rawSize": {"x": 64, "y": 32}, "tilesVertically": True, "file": 12345, "filename": "Interface\\Foo\\Bar"})
        self.assertEqual(a["atlases"]["path-atlas"], {"width": 2}, "a path that is not the game's is dropped")
        self.assertEqual(a["atlases"]["_uiframe-tab-center"], {"width": 32, "height": 36, "tilesHorizontally": True, "file": 12345})
        self.assertNotIn("_/bad/path", a["atlases"])
        self.assertNotIn("bad name with spaces", a["atlases"], "a name that does not look like an atlas name is dropped")

    def test_spell_flags_keep_the_named_fields_and_the_school_strings(self):
        s = self.read(self.run_recordings(), "forever-spellflags.json")
        self.assertEqual(s["spellflags"]["133"], {"passive": False, "harmful": True, "subtext": "Rank 1", "baseCooldown": 0, "castCountType": "number", "powerCost": [{"type": 0, "cost": 30}]})
        self.assertEqual(s["schoolStrings"], {"4": "Fire"})

    def test_traits_never_keep_a_rank_a_point_count_or_a_loadout(self):
        t = self.read(self.run_recordings(), "forever-traits.json")["traits"]
        self.assertEqual(t["tabs"]["1"], {"name": "Arms", "talents": {"1": {"name": "T1", "tier": 1, "column": 2, "maxRank": 5}}})
        self.assertEqual(t["specs"]["71"], {"name": "Arms", "nodes": {"10": {"maxRanks": 3, "entryIDs": [20]}}})
        text = json.dumps(t)
        for leaked in ("points", "rank\"", "currentRank", "loadout", "Mine"):
            self.assertNotIn(leaked, text)

    def test_item_classes_and_item_extras_are_kept_and_an_owner_or_unique_id_is_not(self):
        out = self.run_recordings()
        c = self.read(out, "forever-itemclasses.json")["itemclasses"]
        self.assertEqual(c["2"], {"name": "Weapon", "sub": {"7": {"name": "Swords", "isArmorType": False}}})
        items = self.read(out, "forever-items.json")
        self.assertEqual(items["rev"], 2)
        self.assertEqual(items["items"]["25"], {"name": "Sword", "quality": 2, "maxStack": 5, "nReturns": 13, "nilReturns": [11], "spellName": "Spell", "spellID": 4242, "usable": True,
                                                 "noMana": False, "set": "Set Name", "isKeystone": False, "stats": {"ITEM_MOD_STRENGTH_SHORT": 5}})
        self.assertEqual(items["instant"]["26"], {"n": 7, "v": {"1": 26, "2": "Armor", "3": "Cloth", "4": "INVTYPE_CHEST", "5": 135001, "6": 4, "7": 1}})

    def test_widget_readings_keep_numbers_booleans_and_enum_tokens_only(self):
        w = self.read(self.run_recordings(), "forever-widgets.json")["widgets"]
        self.assertEqual(w["defaults"]["Frame"]["IsMouseEnabled"], {"n": 1, "1": False})
        self.assertEqual(w["levels"]["uiParent"]["strata"]["1"], "MEDIUM")
        self.assertEqual(w["sections"], ["defaults"])
        self.assertNotIn("build", w)
        self.assertNotIn("leak", w["cursor"], "free text is dropped")
        self.assertEqual(w["cursor"]["cursorPosition"], {"numbers": True})

    def test_widgets_alone_write_a_widgets_file_and_nothing_else(self):
        text = 'CTProbeDB = { ["measure"] = { ["widgets"] = { ["build"] = { "1.15.9", "70576", "x", 11509 }, ["defaults"] = { ["Frame"] = { ["IsMovable"] = { ["n"] = 1, [1] = false } } } } } }\n'
        out = self.run_recordings(text)
        self.assertEqual(sorted(os.listdir(out)), ["era-widgets.json"])

    def test_maps_keep_the_area_group_and_group_index(self):
        text = 'CTProbeDB = { ["harvest"] = { ["build"] = { "1.15.9", "70576", "x", 11509 }, ["maps"] = { [1415] = { ["name"] = "E", ["areaID"] = 12, ["flags"] = 2, ["group"] = 7, ["groupIndex"] = 2, ["x"] = 1 } } } }\n'
        m = self.read(self.run_recordings(text), "era-maps.json")
        self.assertEqual(m["maps"]["1415"], {"name": "E", "areaID": 12, "flags": 2, "group": 7, "groupIndex": 2})

    def test_map_flags_require_nonnegative_integers(self):
        text = 'CTProbeDB = { ["harvest"] = { ["build"] = { "1.60.1", "71427", "x", 16001 }, ["maps"] = { [1] = { ["flags"] = "private" }, [2] = { ["flags"] = true }, [3] = { ["flags"] = -1 }, [4] = { ["flags"] = 0 } } } }'
        maps = self.read(self.run_recordings(text), "forever-maps.json")["maps"]
        self.assertEqual([maps[str(i)].get("flags") for i in range(1, 5)], [None, None, None, 0])

    def test_a_v16_harvest_still_reads_the_same(self):
        text = '''CTProbeDB = { ["harvest"] = { ["build"] = { "1.15.9", "70576", "x", 11509 },
["items"] = { [6948] = { ["name"] = "Hearthstone", ["quality"] = 1, ["level"] = 1, ["equipLoc"] = "", ["icon"] = 134414, ["classID"] = 15, ["subClassID"] = 0 } } } }
'''
        out = self.run_recordings(text)
        self.assertEqual(self.read(out, "era-items.json")["items"]["6948"], {"name": "Hearthstone", "quality": 1, "level": 1, "equipLoc": "", "icon": 134414, "classID": 15, "subClassID": 0})
        self.assertEqual(os.listdir(out), ["era-items.json"])

    def test_values_accept_ids_and_formatter_words_and_still_refuse_other_text(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        sv = '''CTProbeDB = { ["values"] = { ["1.15.9.70576"] = {
["SecondsFormatterMixin.Format"] = { ["93,2"] = { ["n"] = 1, ["v"] = { "1 min 33 sec" } }, ["90000,3,2"] = { ["n"] = 1, ["v"] = { "25h" } } },
["C_Map.GetAreaInfo"] = { ["1519"] = { ["n"] = 1, ["v"] = { "Some Secret Name" } } },
["UnitArmor"] = { ["player"] = { ["n"] = 1, ["v"] = { "1 min 33 sec" } } },
} }, ["valuesInfo"] = { ["1.15.9.70576"] = { ["toc"] = 11509 } } }
'''
        out = os.path.join(d, "v.json")
        p = os.path.join(d, "CTProbe.lua")
        with open(p, "w") as f: f.write(sv)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ct.main(["values", "--src", p, "-o", out]), 0)
        with open(out) as f: fns = json.load(f)["clients"]["era"]["functions"]
        self.assertEqual(fns["SecondsFormatterMixin.Format"]["93,2"]["v"], {"1": "1 min 33 sec"})
        self.assertEqual(fns["C_Map.GetAreaInfo"]["1519"]["v"], {"1": {"redacted": True, "len": 16}}, "a name the game does not write is redacted")
        self.assertEqual(fns["UnitArmor"]["player"]["v"], {"1": {"redacted": True, "len": 12}}, "the formatter's allowance is for the formatter only")

    def test_values_formatter_text_is_checked_by_shape_not_by_the_record(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        sv = '''CTProbeDB = { ["values"] = { ["1.15.9.70576"] = {
["SecondsFormatterMixin.Format"] = { ["93,2"] = { ["n"] = 1, ["v"] = { "Secretname" } }, ["1,1"] = { ["n"] = 1, ["v"] = { "< 1 Min" } } },
} }, ["valuesInfo"] = { ["1.15.9.70576"] = { ["toc"] = 11509 } } }
'''
        out = os.path.join(d, "v.json")
        p = os.path.join(d, "CTProbe.lua")
        with open(p, "w") as f: f.write(sv)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ct.main(["values", "--src", p, "-o", out]), 0)
        with open(out) as f: fns = json.load(f)["clients"]["era"]["functions"]
        self.assertEqual(fns["SecondsFormatterMixin.Format"]["93,2"]["v"], {"1": {"redacted": True, "len": 10}}, "a name passed as formatter output is redacted")
        self.assertEqual(fns["SecondsFormatterMixin.Format"]["1,1"]["v"], {"1": "< 1 Min"})

    def test_values_drop_player_named_records_even_when_all_capitals(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        sv = '''CTProbeDB = { ["values"] = { ["1.15.9.70576"] = {
["C_EquipmentSet.GetEquipmentSetInfo"] = { ["1"] = { ["n"] = 2, ["v"] = { "MYSET", 134400 } } },
["C_Traits.GetConfigInfo"] = { ["1"] = { ["n"] = 1, ["v"] = { { ["name"] = "RAIDBUILD", ["type"] = 1 } } } },
["C_AddOns.GetAddOnInfo"] = { ["1"] = { ["n"] = 2, ["v"] = { "MYADDON", "MYADDON" } } },
} }, ["valuesInfo"] = { ["1.15.9.70576"] = { ["toc"] = 11509 } } }
'''
        out = os.path.join(d, "v.json")
        p = os.path.join(d, "CTProbe.lua")
        with open(p, "w") as f: f.write(sv)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ct.main(["values", "--src", p, "-o", out]), 0)
        with open(out) as f: fns = json.load(f)["clients"]["era"]["functions"]
        self.assertEqual(fns["C_EquipmentSet.GetEquipmentSetInfo"]["1"]["v"], {"1": {"redacted": True, "len": 5}, "2": 134400})
        self.assertEqual(fns["C_Traits.GetConfigInfo"]["1"]["v"], {"1": {"type": 1}})
        self.assertEqual(fns["C_AddOns.GetAddOnInfo"]["1"]["v"], {"1": {"redacted": True, "len": 7}, "2": {"redacted": True, "len": 7}})

    def test_the_probe_and_the_importer_drop_the_same_player_records(self):
        # Redaction happens in the research entry, independently of the shared API lists.
        text = (Path(ROOT) / "tools/ctprobe/CTProbe/CTProbe.lua").read_text(encoding="utf-8")
        m = re.search(r"local VALUE_PEOPLE = \{(.*?)\n\}", text, re.S)
        probe = set(re.findall(r'\[?"?([A-Za-z_.]+)"?\]? = \{ \d', m.group(1)))
        self.assertEqual(probe, set(ct.VALUE_PEOPLE_POSITIONS))
        tables = re.search(r"local PEOPLE_TABLE = \{(.*?)\}", text, re.S).group(1)
        self.assertEqual(set(re.findall(r'\["([A-Za-z_.]+)"\]', tables)), set(ct.VALUE_PEOPLE_TABLES))

    def test_values_of_two_builds_merge_per_template_and_the_newest_build_wins(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        sv = '''CTProbeDB = { ["values"] = {
["1.15.9.70576"] = { ["UnitLevel"] = { ["player"] = { ["n"] = 1, ["v"] = { 10 } }, ["target"] = { ["n"] = 1, ["v"] = { 11 } } } },
["1.15.10.80000"] = { ["UnitLevel"] = { ["player"] = { ["n"] = 1, ["v"] = { 20 } } } },
}, ["valuesInfo"] = { ["1.15.9.70576"] = { ["toc"] = 11509 }, ["1.15.10.80000"] = { ["toc"] = 11510 } } }
'''
        out = os.path.join(d, "v.json")
        p = os.path.join(d, "CTProbe.lua")
        with open(p, "w") as f: f.write(sv)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ct.main(["values", "--src", p, "-o", out]), 0)
        with open(out) as f: era = json.load(f)["clients"]["era"]
        self.assertEqual(era["build"], "1.15.10.80000", "the newest build names the client")
        lv = era["functions"]["UnitLevel"]
        self.assertEqual(lv["player"]["v"], {"1": 20}, "the newer build wins per template")
        self.assertEqual(lv["target"]["v"], {"1": 11}, "a template only the older build measured stays")

    def test_the_atlas_name_script_keeps_names_and_refuses_a_missing_folder(self):
        import importlib.util
        spec = importlib.util.spec_from_file_location("gen_atlas_names", os.path.join(ROOT, "tools", "ctprobe", "gen_atlas_names.py"))
        mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        with open(os.path.join(d, "a.xml"), "w") as f: f.write('<Texture atlas="ui-good-atlas"/><Texture atlas="has space"/><Texture atlas="_uiframe-tab-center"/><Texture atlas="_/bad/path"/>')
        with open(os.path.join(d, "b.lua"), "w") as f: f.write('tex:SetAtlas("Lua-Atlas"); tex:SetAtlas("_uiframe-activetab-center"); x = CreateAtlasMarkup("markup-atlas", 16, 16); y = "Interface\\\\x"; z = format("%s", 1)')
        self.assertEqual(mod.collect([d]), ["_uiframe-activetab-center", "_uiframe-tab-center", "Lua-Atlas", "markup-atlas", "ui-good-atlas"])
        out = os.path.join(d, "AtlasNames.lua")
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(mod.main(["-o", out, d]), 0)
            self.assertEqual(mod.main(["-o", out, os.path.join(d, "missing")]), 2)
        with open(out) as f: text = f.read()
        self.assertIn("ns.atlasNames = [[\n_uiframe-activetab-center\n_uiframe-tab-center\nLua-Atlas\n", text)


class ValuesImport(unittest.TestCase):
    """ct.py values: the return values /ctp values saved become tools/clients/measured-values.json, with every string checked again."""
    SV = '''CTProbeDB = {
["values"] = { ["1.15.9.70576"] = {
["UnitClassBase"] = {
 ["player"] = { ["n"] = 2, ["v"] = { "WARRIOR", "Warrior" } },
 ["target"] = { ["n"] = 2, ["v"] = { { ["redacted"] = true, ["len"] = 7 }, "Abandon Quest" } },
 ["pet"] = { ["n"] = 3, ["v"] = { [1] = "Player-0-00000000", [3] = "Not a game string" } },
 ["party1"] = { ["err"] = true },
},
["GetNumGroupMembers"] = { [""] = { ["n"] = 3, ["v"] = { 0, false } }, ["1"] = { ["n"] = 0, ["v"] = {} } },
["C_Item.GetItemInfoInstant"] = { ["6948"] = { ["n"] = 2, ["v"] = { 6948, { ["itemLevel"] = 5, ["list"] = { 1, 2.5 }, ["ENUM"] = true } } } },
["UnitArmor"] = { ["player"] = { ["n"] = 1, ["v"] = { "Interface\\\\Icons\\\\INV_Misc_Bag_08" } }, ["focus"] = { ["n"] = 1, ["v"] = { "|cff112233" } } },
} },
["valuesInfo"] = { ["1.15.9.70576"] = { ["toc"] = 11509 } },
}
'''

    def run_values(self, text, out, expect=0):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        path = os.path.join(d, "CTProbe.lua")
        with open(path, "w") as f: f.write(text)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(ct.main(["values", "--src", path, "-o", out]), expect)
        return buf.getvalue()

    def test_a_function_with_no_answers_is_an_empty_table_not_a_refusal(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "clients", "measured-values.json")
        text = self.SV.replace('["GetNumGroupMembers"] = {', '["UnitIsDead"] = {},\n["GetNumGroupMembers"] = {')
        self.assertIn("era 4 functions", self.run_values(text, out))  # imported, not refused; nothing to keep for it

    def test_values_are_kept_and_a_string_the_game_does_not_write_is_redacted(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "clients", "measured-values.json")
        self.assertIn("era 4 functions", self.run_values(self.SV, out))
        with open(out) as f: data = json.load(f)
        era = data["clients"]["era"]
        fns = era["functions"]
        self.assertEqual(data["format"], 2)
        self.assertEqual(era["build"], "1.15.9.70576")
        self.assertEqual(fns["UnitClassBase"]["player"], {"build": "1.15.9.70576", "n": 2, "v": {"1": "WARRIOR", "2": "Warrior"}}, "an enum token and a class name stay")
        self.assertEqual(fns["UnitClassBase"]["target"]["v"], {"1": {"redacted": True, "len": 7}, "2": "Abandon Quest"}, "a global string stays")
        self.assertEqual(fns["UnitClassBase"]["pet"]["v"], {"1": "Player-0-00000000", "3": {"redacted": True, "len": 17}}, "the GUID placeholder stays, other text goes")
        self.assertNotIn("party1", fns["UnitClassBase"], "a call that raised says nothing")
        self.assertEqual(fns["GetNumGroupMembers"][""], {"build": "1.15.9.70576", "n": 3, "v": {"1": 0, "2": False}})
        self.assertEqual(fns["C_Item.GetItemInfoInstant"]["6948"]["v"]["2"], {"itemLevel": 5, "list": [1, 2.5], "ENUM": True})
        self.assertEqual(fns["UnitArmor"]["player"]["v"], {"1": "Interface\\Icons\\INV_Misc_Bag_08"})
        self.assertEqual(fns["UnitArmor"]["focus"]["v"], {"1": "|cff112233"})
        self.assertNotIn("Not a game string", json.dumps(data))

    def test_a_string_that_leaked_past_the_probe_is_redacted_here(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "m.json")
        text = self.SV.replace('"WARRIOR", "Warrior"', '"Someplayername", "Guild of Tests"')
        msg = self.run_values(text, out)
        self.assertIn("strings redacted", msg)
        with open(out) as f: raw = f.read()
        self.assertNotIn("Someplayername", raw); self.assertNotIn("Guild of Tests", raw)
        self.assertEqual(json.loads(raw)["clients"]["era"]["functions"]["UnitClassBase"]["player"]["v"], {"1": {"redacted": True, "len": 14}, "2": {"redacted": True, "len": 14}})

    def test_build_follows_selected_template_across_files_and_within_save(self):
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, "values.json")
            old, new = "1.15.9.70576", "1.15.9.71313"
            def values(n):
                return {"GetNumGroupMembers": {"": {"n": n, "v": [1]}}}
            def record(rows):
                db = {"values": rows, "valuesInfo": {b: {"toc": 11509} for b in rows}}
                with unittest.mock.patch.object(ct, "sv_json", return_value={"CTProbeDB": db}):
                    self.run_values("", out)
                with open(out) as f:
                    era = json.load(f)["clients"]["era"]
                self.assertEqual(era["build"], new)
                return era["functions"]["GetNumGroupMembers"]
            older = values(3)
            older["GetNumGroupMembers"]["1"] = {"n": 0, "v": []}
            rows = record({new: values(1), old: older})
            self.assertEqual(rows[""]["build"], new)
            self.assertEqual(rows["1"]["build"], old)
            self.assertEqual(record({old: older})[""]["build"], old)
            self.assertEqual(record({new: values(1)})[""]["build"], old)
            self.assertEqual(record({new: values(3)})[""]["build"], new)
            self.assertEqual(record({old: older})[""]["build"], new)

    def test_invalid_build_cannot_be_published(self):
        with tempfile.TemporaryDirectory() as d:
            self.run_values(self.SV.replace("1.15.9.70576", "private"), os.path.join(d, "m.json"), expect=2)

    def test_a_second_run_adds_and_the_richer_template_stays(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "m.json")
        with open(out, "w") as f:
            json.dump({"format": 1, "clients": {"era": {"build": "1", "functions": {"GetOld": {"": {"n": 1, "v": {"1": 5}}},
                "GetNumGroupMembers": {"": {"n": 5, "v": {"1": 9}}, "0": {"n": 1, "v": {"1": 1}}}}},
                "forever": {"build": "2", "functions": {"GetOther": {"": {"n": 0, "v": {}}}}}}}, f)
        self.run_values(self.SV, out)
        with open(out) as f: data = json.load(f)
        era = data["clients"]["era"]["functions"]
        self.assertNotIn("build", era["GetNumGroupMembers"][""])
        self.assertIn("GetOld", era); self.assertIn("GetOther", data["clients"]["forever"]["functions"])
        self.assertEqual(era["GetNumGroupMembers"][""]["n"], 5, "the record with more returns stays")
        self.assertIn("0", era["GetNumGroupMembers"]); self.assertEqual(era["GetNumGroupMembers"]["1"]["n"], 0, "a template the old file lacked is added")
        self.assertEqual(data["clients"]["era"]["build"], "1.15.9.70576")
        out2 = os.path.join(d, "f.json")
        self.run_values(self.SV.replace("11509", "16001"), out2)
        with open(out2) as f: self.assertIn("UnitClassBase", json.load(f)["clients"]["forever"]["functions"], "an interface from 16000 is Forever")

    def refused(self, body, info='["1.15.9.70576"] = { ["toc"] = 11509 }'):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "m.json")
        self.run_values('CTProbeDB = {\n["values"] = { ["1.15.9.70576"] = {\n%s\n} },\n["valuesInfo"] = { %s },\n}\n' % (body, info), out, expect=2)
        self.assertFalse(os.path.exists(out))

    def test_a_bad_import_is_refused_not_a_crash(self):
        self.refused('["GetNoSuchThing"] = { [""] = { ["n"] = 0, ["v"] = {} } },')
        self.refused('["AbandonQuest"] = { [""] = { ["n"] = 0, ["v"] = {} } },')
        self.refused('["UnitLevel"] = { ["weird"] = { ["n"] = 0, ["v"] = {} } },')
        self.refused('["UnitLevel"] = { ["player,player,player,player"] = { ["n"] = 0, ["v"] = {} } },')
        self.refused('["UnitLevel"] = { ["Bobbyname"] = { ["n"] = 0, ["v"] = {} } },')
        self.refused('["UnitLevel"] = { ["player"] = { ["n"] = 1, ["v"] = { 1, 2 } } },')
        self.refused('["UnitLevel"] = { ["player"] = { ["n"] = 100, ["v"] = {} } },')
        self.refused('["UnitLevel"] = { ["player"] = { ["n"] = 1.5, ["v"] = {} } },')
        self.refused('["UnitLevel"] = { ["player"] = 5 },')
        self.refused('["UnitLevel"] = { ["player"] = { ["n"] = 1 } },'.replace('["n"] = 1 }', '["n"] = 1, ["v"] = { { ["Bobbyname"] = 1 } } }'))
        self.refused('["UnitLevel"] = { ["player"] = { ["n"] = 1, ["v"] = { { { { { 1 } } } } } } },')
        self.refused('["UnitLevel"] = { ["player"] = { ["n"] = 1, ["v"] = { ["x"] = 5 } } },')
        self.refused('["UnitLevel"] = { ["player"] = { ["n"] = 1, ["v"] = { [2] = 5 } } },')

    def test_a_file_without_values_is_refused(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        self.run_values('CTProbeDB = { ["version"] = 16 }\n', os.path.join(d, "m.json"), expect=2)

    def test_the_names_and_tokens_are_the_probe_lists(self):
        names = ct.probe_value_names()
        self.assertGreater(len(names), 500)
        self.assertNotIn("AbandonQuest", names)
        toks = ct.probe_value_tokens()
        for t in ("player", "guid:target", "133", "6948", "1415", "HELPFUL", "uiScale", "19"):
            self.assertIn(t, toks)

class AuthorCli(unittest.TestCase):
    """ct for addon authors: grouped help, a short unknown-command line, init, check and the missing-library sentence."""
    def work(self, name="HelloCT"):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        dest = os.path.join(d, name)
        shutil.copytree(os.path.join(ROOT, "examples", name), dest)
        for path in glob.glob(os.path.join(dest, "tests", "test_*.lua")):   # verify-addon runs the newest level, and CI has none of Blizzard's code
            with open(path, encoding="utf-8") as f:
                text = f.read()
            with open(path, "w", encoding="utf-8") as f:
                f.write(text.replace("{ scenario =", "{ level = 9, scenario ="))
        old = os.getcwd(); os.chdir(d); self.addCleanup(os.chdir, old)
        return dest

    def ct(self, *argv):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
            try:
                code = ct.main(list(argv))
            except SystemExit as e:
                code = e.code
        return code, buf.getvalue()

    def test_help_lists_author_commands_first(self):
        code, out = self.ct("--help")
        self.assertEqual(code, 0)
        self.assertLess(out.index("\n  init "), out.index("\n  test "))
        self.assertLess(out.index("\n  report "), out.index("\n  decode "))
        self.assertLess(out.index("\n  decode "), out.index("\n  census "))

    def test_unknown_command_suggests_one_and_exits_2(self):
        code, out = self.ct("tset")
        self.assertEqual(code, 2)
        self.assertEqual(out, "unknown command 'tset'. Did you mean 'test'? Run ct --help for the list\n")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_init_writes_a_starter_test_once_for_each_client_layout(self):
        for drop, passed in ((None, 2), ("_Camelot", 1), ("_Vanilla", 1)):
            folder = self.work()
            shutil.rmtree(os.path.join(folder, "tests"))
            if drop:
                os.remove(os.path.join(folder, "HelloCT%s.toc" % drop))
            code, out = self.ct("test", folder)
            self.assertEqual(code, 2)
            self.assertIn("run ct init", out)
            code, out = self.ct("init", folder)
            self.assertEqual(code, 0, out)
            self.assertIn("test: %d passed, 0 failed" % passed, out)
            path = os.path.join(folder, "tests", "test_smoke.lua")
            with open(path) as f:
                first = f.read()
            code, out = self.ct("init", folder)
            self.assertEqual(code, 0)
            self.assertIn("Nothing written", out)
            with open(path) as f:
                self.assertEqual(f.read(), first)

    def test_init_does_not_overwrite_a_file_without_a_ct_test(self):
        folder = self.work()
        shutil.rmtree(os.path.join(folder, "tests")); os.mkdir(os.path.join(folder, "tests"))
        path = os.path.join(folder, "tests", "test_smoke.lua")
        with open(path, "w") as f:
            f.write("-- mine\n")
        code, out = self.ct("init", folder)
        self.assertEqual(code, 2)
        with open(path) as f:
            self.assertEqual(f.read(), "-- mine\n")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_library_that_git_did_not_fetch_is_named_first(self):
        folder = self.work()
        with open(os.path.join(folder, ".pkgmeta"), "w") as f:
            f.write("package-as: HelloCT\nexternals:\n  Libs/LibStub: https://example.invalid/libstub\n  Libs/Ace:\n    url: https://example.invalid/ace\n")
        with open(os.path.join(folder, "embeds.xml"), "w") as f:
            f.write('<Ui><Script file="Libs\\LibStub\\LibStub.lua"/></Ui>')
        for toc in ("HelloCT_Vanilla.toc", "HelloCT_Camelot.toc"):
            with open(os.path.join(folder, toc), "a") as f:
                f.write("\nembeds.xml\n")
        with open(os.path.join(folder, "Core.lua"), "a") as f:
            f.write('\nLibStub("Ace")\n')
        self.assertEqual(ct.unfetched_externals(folder), ["Libs/LibStub", "Libs/Ace"])
        code, out = self.ct("test", folder, "--client", "era")
        self.assertEqual(code, 1)
        self.assertIn(": Missing libraries: Libs/LibStub, Libs/Ace. .pkgmeta lists them as externals and git does not fetch externals", out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_check_stops_at_the_first_failure_and_names_the_next_command(self):
        folder = self.work()
        with open(os.path.join("HelloCT", "plans", "hello.yaml")) as f:
            plan = f.read()
        with open("bad.yaml", "w") as f:
            f.write(plan + "\nnot_a_plan_key: 1\n")
        code, out = self.ct("check", "HelloCT", "bad.yaml")
        self.assertEqual(code, 1, out)
        self.assertRegex(out, r"(?m)^validate +failed")
        self.assertNotIn("compile", out)
        self.assertTrue(out.rstrip().endswith("then run: ct check HelloCT bad.yaml"), out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_check_without_a_plan_runs_the_tests(self):
        self.work()
        code, out = self.ct("check", "HelloCT")
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"(?m)^test +ok")
        self.assertIn("plans/NAME.yaml", out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_check_strict_without_a_plan_tests_both_clients_once_and_reports_them(self):
        folder = self.work()
        for tests in ([], ["--tests", "elsewhere"]):
            with self.subTest(tests=tests), unittest.mock.patch.object(ct, "addon_tests", wraps=ct.addon_tests) as runs:
                if tests:
                    shutil.move(os.path.join(folder, "tests"), "elsewhere")
                code, out = self.ct("check", "HelloCT", "--strict", "--report", "r.md", *tests)
                self.assertEqual(code, 0, out)
                self.assertRegex(out, r"(?m)^test +ok(?s:.*)^plan stages +n/a +there is no plan")
                self.assertEqual(runs.call_count, 1)
                with open("r.md") as f:
                    self.assertRegex(f.read(), r"(?m)^\| Offline \| (\d+) of \1 tests passed, confidence \w+ \| (\d+) of \2 tests passed, confidence")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_check_strict_fails_where_the_plain_check_lets_a_gap_pass(self):
        self.work()
        done = lambda argv: (0, "2 lines: 1 not found" if argv[0] == "lines" else "")
        with open(os.path.join("HelloCT", "tests", "scenarios.json")) as f:
            required = json.load(f)
        def check(*more):
            with unittest.mock.patch.object(ct, "run_stage", side_effect=done) as ran:
                code, out = self.ct("check", "HelloCT", "HelloCT/plans/hello.yaml", *more)
            return code, out, [c.args[0] for c in ran.call_args_list]
        os.makedirs("build")
        with open("build/review.json", "w") as f:
            json.dump({"routes": {"era": 1, "forever": 1}}, f)
        code, out, ran = check("--strict")
        self.assertEqual(code, 0, out)
        self.assertIn(["lines", "HelloCT/plans/hello.yaml", "--addon-src", "HelloCT", "--strict"], ran)
        with open(os.path.join("HelloCT", "tests", "scenarios.json"), "w") as f:
            json.dump({"era": required["era"]}, f)
        code, out, _ = check()
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"(?m)^verify-addon +skipped")
        code, out, _ = check("--strict")
        self.assertEqual(code, 1, out)
        self.assertRegex(out, r"(?m)^verify-addon +failed +it needs scenarios for both clients")
        self.assertTrue(out.rstrip().endswith("ct check HelloCT HelloCT/plans/hello.yaml --strict"), out)
        os.remove(os.path.join("HelloCT", "HelloCT_Camelot.toc"))  # one client: nothing to verify on the other
        code, out, _ = check("--strict")
        self.assertEqual(code, 0, out)
        self.assertRegex(out, r"(?m)^verify-addon +n/a")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_check_runs_each_stage_once_and_ends_with_a_verdict(self):
        self.work()
        with unittest.mock.patch.object(ct, "addon_tests", wraps=ct.addon_tests) as runs:
            code, out = self.ct("check", "HelloCT", "HelloCT/plans/hello.yaml", "--strict", "--report", "r.md")
        self.assertEqual(code, 0, out)
        # check-plan and verify-addon test the addon itself once each. The report adds no run.
        self.assertEqual(sum(os.path.realpath(c.args[0]) == os.path.realpath("HelloCT") for c in runs.call_args_list), 2)
        with open("r.md") as f:
            self.assertRegex(f.read(), r"(?m)^\| Offline \| (\d+) of \1 tests passed, confidence HIGH \|")
        self.assertRegex(out, r"(?s)validate +ok.*compile +ok.*lines +ok.*test +skipped.*check-plan +ok.*verify-addon +ok")
        self.assertIn("CHECK PASSED. 2 cards still need a live run.", out)
        self.assertIn("ct collect", out)
        self.assertTrue(os.path.isfile(os.path.join("build", "hello.ct")))

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_the_command_itself_reports_the_tests_that_check_plan_ran(self):
        self.work()
        done = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "ct.py"), "check", "HelloCT", "HelloCT/plans/hello.yaml", "--report", "r.md"],
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.assertEqual(done.returncode, 0, done.stdout)
        with open("r.md") as f:
            self.assertRegex(f.read(), r"(?m)^\| Offline \| (\d+) of \1 tests passed")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_strict_check_uses_the_scenarios_beside_the_tests_and_wants_a_test_for_each_client(self):
        self.work()
        shutil.move(os.path.join("HelloCT", "tests"), "outside")
        code, out = self.ct("check", "HelloCT", "--strict", "--tests", "outside")
        self.assertEqual(code, 0, out)
        with open("outside/scenarios.json") as f:
            required = json.load(f)
        required["era"]["nobody-tests-this"] = ["a check"]
        with open("outside/scenarios.json", "w") as f:
            json.dump(required, f)
        code, out = self.ct("check", "HelloCT", "--strict", "--tests", "outside")
        self.assertEqual(code, 1, out)
        self.assertIn("nobody-tests-this", out)
        shutil.rmtree("outside"); os.mkdir("outside")
        with open("outside/test_era.lua", "w") as f:
            f.write('local ct = ...\nct.test("loads", { clients = { "era" } }, function() end)\n')
        self.assertEqual(self.ct("check", "HelloCT", "--tests", "outside")[0], 0)
        code, out = self.ct("check", "HelloCT", "--strict", "--tests", "outside")
        self.assertEqual(code, 1, out)
        self.assertRegex(out, r"(?m)^test +failed +no test ran for forever")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_folder_of_tests_is_run_with_a_plan_too(self):
        self.work()
        os.mkdir("outside")
        with open("outside/test_bad.lua", "w") as f:
            f.write('local ct = ...\nct.test("fails", function(ctx) ctx.eq(1, 2) end)\n')
        code, out = self.ct("check", "HelloCT", "HelloCT/plans/hello.yaml", "--tests", "outside")
        self.assertEqual(code, 1, out)
        self.assertIn("CHECK FAILED at test.", out)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_check_runs_the_tests_of_a_client_the_plan_leaves_out(self):
        self.work()
        real = ct.addon_tocs
        with unittest.mock.patch.object(ct, "addon_tocs", lambda folder: dict(real(folder), other={})):
            code, out = self.ct("check", "HelloCT", "HelloCT/plans/hello.yaml")
        self.assertRegex(out, r"(?s)test +skipped.*check-plan +ok.*\ntest +ok")

class StableCommands(unittest.TestCase):
    """#251: each command is stable or a maintainer tool, the docs list the stable ones, and every JSON file has format."""
    def subcommands(self):
        with open(os.path.join(ROOT, "tools", "ct.py"), encoding="utf-8") as fh:
            return set(re.findall(r'sub\.add_parser\("([\w-]+)"', fh.read()))

    def test_every_command_is_stable_or_a_maintainer_tool(self):
        self.assertEqual(set(ct.STABLE_COMMANDS) | set(ct.MAINTAINER_COMMANDS), self.subcommands())
        self.assertFalse(set(ct.STABLE_COMMANDS) & set(ct.MAINTAINER_COMMANDS))

    def test_maintainer_help_says_the_output_may_change(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), self.assertRaises(SystemExit):
            ct.main(["--help"])
        text = re.sub(r"\s+", " ", out.getvalue())
        for name in ct.MAINTAINER_COMMANDS:
            self.assertRegex(text, r"\b%s maintainer tool, output may change:" % re.escape(name))
        self.assertEqual(text.count("maintainer tool, output may change"), len(ct.MAINTAINER_COMMANDS))

    def test_the_docs_list_the_stable_commands(self):
        with open(os.path.join(ROOT, "docs", "tools-guide.md"), encoding="utf-8") as fh:
            page = fh.read()
        sec = page.split("## Stable commands", 1)[1].split("\n## ", 1)[0]
        self.assertEqual(set(re.findall(r"^- `([\w-]+)`", sec, re.M)), set(ct.STABLE_COMMANDS))

    def test_the_saved_error_lines_file_has_format(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        ct.save_errors(d, {"errors": ["x"]}, "h1", ["R-1"])
        with open(os.path.join(d, "errors", "h1.json"), encoding="utf-8") as fh:
            self.assertEqual(json.load(fh)["format"], ct.JSON_FORMAT)


class Names(unittest.TestCase):
    """The old names are gone. Archived changes, vendored libraries and past changelog entries keep them as history."""
    OLD = re.compile("|".join(["w" + "tt", "Test" + "That"]), re.I)   # built from pieces so this file does not match itself
    SKIP = ("openspec/changes/archive/", "CheckThat/Libs/", "CHANGELOG.md",
            "CheckThat/Model/BuiltIn.lua")   # a compressed plan string: three letters can match by chance

    def test_no_tracked_file_uses_an_old_name(self):
        out = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True).stdout
        found = []
        for rel in out.decode().split("\0"):
            if not rel or rel.startswith(self.SKIP) or rel == "CHANGELOG.md":
                continue
            if self.OLD.search(rel):
                found.append(rel)
                continue
            try:
                with open(os.path.join(ROOT, rel), encoding="utf-8") as fh:
                    for n, line in enumerate(fh, 1):
                        if self.OLD.search(line):
                            found.append("%s:%d" % (rel, n)); break
            except (UnicodeDecodeError, FileNotFoundError):
                continue
        self.assertEqual(found, [])



def cats():
    p = good()
    p["categories"] = [{"id": "one", "title": "One"}, {"id": "two", "title": "Two"}]
    p["sections"][0]["category"] = "one"
    p["sections"][0]["steps"][1]["category"] = "two"
    return p


def fact(**kw):
    a = {"kind": "fact", "source": "debug", "addon": "KeepThat", "key": "level", "op": "eq", "value": 3}
    a.update(kw)
    return a


class Categories(unittest.TestCase):
    def test_declared_categories_validate_and_merge(self):
        p = cats()
        self.assertEqual(ct.validate(p), [])
        m = ct.merge_sections(p)
        steps = m["sections"][0]["steps"]
        self.assertEqual([s["category"] for s in steps], ["one", "two"])
        self.assertNotIn("category", m["sections"][0])
        self.assertEqual(len(m["categories"]), 2)

    def test_failed_is_reserved_for_rerun(self):
        p = cats(); p["categories"][0]["id"] = "failed"
        self.assertTrue(any("category id failed is reserved" in e for e in ct.validate(p)))
        p = good(); p["sections"][0]["id"] = "failed"
        self.assertTrue(any("section id failed is reserved" in e for e in ct.validate(p)))

    def test_unknown_and_missing_category(self):
        p = cats(); p["sections"][0]["steps"][0]["category"] = "nope"
        self.assertTrue(any("a.1: unknown category nope" in e for e in ct.validate(p)))
        p = cats(); del p["sections"][0]["category"]; p["sections"][0]["steps"][1].pop("category")
        self.assertTrue(any("no category" in e for e in ct.validate(p)))
        p = good(); p["sections"][0]["category"] = "one"
        self.assertTrue(any("unknown category one" in e for e in ct.validate(p)))

    def test_duplicate_category_id(self):
        p = cats(); p["categories"][1]["id"] = "one"
        self.assertTrue(any("duplicate category id one" in e for e in ct.validate(p)))

    def test_plan_without_categories_still_validates(self):
        self.assertEqual(ct.validate(good()), [])


class UnitAssertions(unittest.TestCase):
    def check(self, a):
        p = good(); p["sections"][0]["steps"][0]["assertions"] = [a]
        return ct.validate(p)

    def test_valid_shapes(self):
        for a in (fact(), fact(op="between", value=[1, 5]), fact(op="approx", value=0.5, tolerance=0.01),
                  fact(op="in", value=["a", "b"]), fact(op="type", value="number"), fact(op="matches", value="^a"),
                  fact(op="missing", value=None), fact(which="any", count={"min": 1}),
                  {"kind": "log", "source": "debug", "contains": "x", "count": {"exactly": 2}},
                  {"kind": "state", "probe": "global-value", "name": "G", "op": "between", "value": [1, 5]}):
            a = {k: v for k, v in a.items() if v is not None}
            self.assertEqual(self.check(a), [], a)

    def test_wrong_shapes(self):
        for a, needle in ((fact(op="between", value=[1]), "between needs"), (fact(op="between", value=[5, 1]), "between needs"),
                          (fact(op="in", value=3), "in needs"), (fact(op="approx", value=1), "tolerance"),
                          (fact(op="type", value="table"), "type needs"), (fact(op="ge", value="3"), "ge needs"),
                          (fact(tolerance=1), "tolerance belongs"), (fact(count={"exactly": 1, "min": 0}), "exactly cannot"),
                          (fact(count={"min": 3, "max": 1}), "min is above max"),
                          ({"kind": "log", "source": "debug", "contains": "x", "absent": True, "count": {"exactly": 0}}, "count cannot combine"),
                          (fact(source="nope"), "unknown log source")):
            self.assertTrue(any(needle in e for e in self.check(a)), (a, self.check(a)))

    def test_auto_step_cannot_use_an_upper_bound_count(self):
        p = good(); st = p["sections"][0]["steps"][0]
        st["verify"], st["auto"] = ["assertions"], True
        st["assertions"] = [{"kind": "log", "source": "debug", "contains": "x", "count": {"exactly": 2}}]
        self.assertTrue(any("needs a timeout for a check that is judged at the end" in e for e in ct.validate(p)))
        st["timeout"] = 30
        self.assertEqual(ct.validate(p), [])

    def test_unknown_operator_and_which_fail_the_schema(self):
        self.assertTrue(self.check(fact(op="near")))
        self.assertTrue(self.check(fact(which="most")))

    def test_log_source_cap(self):
        p = good(); p["logs"]["debug"]["cap"] = 100
        self.assertEqual(ct.validate(p), [])
        for bad in (0, 1.5, 100001, "100"):
            p["logs"]["debug"]["cap"] = bad
            self.assertTrue(ct.validate(p), bad)

    def test_quiet_log_source(self):
        p = good(); p["logs"]["debug"]["quiet"] = True
        self.assertEqual(ct.validate(p), [])
        p["logs"]["debug"]["quiet"] = "yes"
        self.assertTrue(ct.validate(p))

    def test_operator_lists_agree_across_lua_schema_and_tool(self):
        with open(os.path.join(ROOT, "CheckThat", "Model", "Plan.lua"), encoding="utf-8") as f:
            lua = f.read()
        body = re.search(r"Plan\.OPS = \{(.*?)\n?\}\nPlan\.TYPES", lua, re.S).group(1)
        ops = set(re.findall(r'\b([a-z]+) = true', body)) | set(re.findall(r'\["([a-z]+)"\] = true', body))
        with open(ct.SCHEMA, encoding="utf-8") as f:
            schema = json.load(f)
        state = [o for o in schema["$defs"]["assertion"]["oneOf"] if o["properties"]["kind"]["const"] == "state"][0]
        fact_ = [o for o in schema["$defs"]["assertion"]["oneOf"] if o["properties"]["kind"]["const"] == "fact"][0]
        self.assertEqual(ops, set(state["properties"]["op"]["enum"]))
        self.assertEqual(ops, set(fact_["properties"]["op"]["enum"]))


class CategoryReport(unittest.TestCase):
    def test_state_rule_matches_the_lua_fixture(self):
        with open(os.path.join(ROOT, "tests", "fixtures", "category-rule.json"), encoding="utf-8") as f:
            cases = json.load(f)
        self.assertGreater(len(cases), 10)
        for case in cases:
            self.assertEqual(ct.category_rule(case["counts"]), case["state"], case)

    def run_record(self):
        return {"runId": "r", "addon": "KeepThat", "planTitle": "t", "revision": 1, "client": "classic-era", "build": "1", "character": "X",
                "order": ["a", "b", "c"], "categories": [{"id": "bank", "title": "Bank"}, {"id": "mail", "title": "Mail"}, {"id": "ah", "title": "AH"}],
                "cat": {"a": "bank", "b": "bank", "c": "mail", "d": "ah", "e": "mail"}, "selected": {"bank": True, "mail": True},
                "steps": {"a": {"verdict": "pass", "attempts": []}, "b": {"verdict": "fail", "attempts": []}, "c": {"verdict": "pending", "attempts": []},
                          "d": {"verdict": "deselected", "attempts": []}, "e": {"verdict": "inapplicable", "attempts": []}}}

    def test_report_rolls_steps_up_by_category(self):
        states = ct.category_states(self.run_record())
        self.assertEqual([(s[0], s[2], s[3], s[4]) for s in states], [("bank", "red", 2, 2), ("mail", "blue", 0, 1), ("ah", "off", 0, 0)])
        txt = ct.report_text({"r": self.run_record()})
        self.assertIn("categories: bank red 2/2, mail blue 0/1, ah not picked", txt)
        self.assertIn("deselected=1", txt)

    def test_a_run_without_categories_reports_as_before(self):
        r = self.run_record()
        for k in ("categories", "cat", "selected"):
            del r[k]
        self.assertEqual(ct.category_states(r), [])
        self.assertNotIn("categories:", ct.report_text({"r": r}))


class Cases(unittest.TestCase):
    def plan(self):
        p = good()
        st = p["sections"][0]["steps"][1]
        st["title"] = "Bind {{slot}}"
        st["expect"] = "Chat says {{slot}} is bound."
        st["cases"] = [{"id": "cloth", "vars": {"slot": "cloth"}}, {"id": "mail", "vars": {"slot": "mail"}}]
        return p

    def test_cases_expand_to_one_step_each(self):
        p = self.plan()
        self.assertEqual(ct.validate(p), [])
        m = ct.merge_sections(p)
        ids = [s["id"] for s in m["sections"][0]["steps"]]
        self.assertEqual(ids, ["a.1", "a.2.cloth", "a.2.mail"])
        self.assertEqual(m["sections"][0]["steps"][2]["title"], "Bind mail")
        self.assertNotIn("cases", json.dumps(m))

    def test_a_value_that_is_only_a_placeholder_keeps_its_type(self):
        p = good()
        st = p["sections"][0]["steps"][0]
        st["logs"] = None
        del st["logs"]
        p["logs"]["facts"] = {"global": "G", "path": "f", "format": "strings"}
        st["assertions"] = [{"kind": "fact", "source": "facts", "addon": "A", "key": "k", "op": "eq", "value": "{{n}}"}]
        st["cases"] = [{"id": "three", "vars": {"n": 3}}]
        m = ct.merge_sections(p)
        self.assertEqual(m["sections"][0]["steps"][0]["assertions"][0]["value"], 3)

    def test_duplicate_section_id_fails(self):
        p = good(); p["sections"].append(dict(p["sections"][0], steps=[dict(p["sections"][0]["steps"][1], id="z.9")]))
        self.assertTrue(any("duplicate section id" in e for e in ct.validate(p)))

    def test_state_and_requirement_approx_take_a_tolerance(self):
        p = good()
        a = {"kind": "state", "probe": "global-value", "name": "G", "op": "approx", "value": 3, "tolerance": 1}
        p["sections"][0]["steps"][0]["assertions"] = [a]
        self.assertEqual(ct.validate(p), [])

    def test_auto_step_cannot_use_a_missing_fact_check(self):
        p = good(); p["logs"]["facts"] = {"global": "G", "path": "f", "format": "strings", "quiet": True}
        st = p["sections"][0]["steps"][0]; st["verify"], st["auto"] = ["assertions"], True
        st["assertions"] = [{"kind": "fact", "source": "facts", "addon": "A", "key": "k", "op": "missing"}]
        self.assertTrue(any("needs a timeout for a check that is judged at the end" in e for e in ct.validate(p)))

    def test_unknown_placeholder_and_duplicate_suffix_fail(self):
        p = self.plan(); p["sections"][0]["steps"][1]["expect"] = "{{other}}"
        self.assertTrue(any("no var for {{other}}" in e for e in ct.validate(p)))
        p = self.plan(); p["sections"][0]["steps"][1]["cases"][1]["id"] = "cloth"
        self.assertTrue(any("duplicate case id cloth" in e for e in ct.validate(p)))

    def test_expanded_ids_must_stay_unique(self):
        p = self.plan(); dup = {k: v for k, v in p["sections"][0]["steps"][1].items() if k != "cases"}
        p["sections"][0]["steps"].append(dict(dup, id="a.2.cloth"))
        self.assertTrue(any("duplicate step id a.2.cloth" in e for e in ct.validate(p)))

    def test_ids_and_numbers_follow_the_game_rules(self):
        p = self.plan(); p["sections"][0]["steps"][0]["id"] = "a.1\n"   # the schema pattern lets a trailing newline through
        self.assertTrue(any("step id" in e and "not valid" in e for e in ct.validate(p)))
        p = self.plan(); p["sections"][0]["id"] = "Basics"
        self.assertTrue(any("section id" in e and "not valid" in e for e in ct.validate(p)))
        self.assertFalse(ct.is_num(float("nan"))); self.assertFalse(ct.is_num(float("inf"))); self.assertTrue(ct.is_num(2.5))
        self.assertFalse(ct.macro_allowed("/reload " + chr(233) * 130, "KeepThat"), "bytes, not characters")

    def test_the_validator_rejects_every_plan_of_the_shared_parity_set(self):
        with open(os.path.join(ROOT, "tests", "fixtures", "parity-plan.json"), encoding="utf-8") as fh: base = json.load(fh)
        with open(os.path.join(ROOT, "tests", "fixtures", "parity-bad.json"), encoding="utf-8") as fh: muts = json.load(fh)   # tests/test_plan.lua reads the same files
        self.assertEqual(ct.validate(json.loads(json.dumps(base))), [])
        for m in muts:
            p = json.loads(json.dumps(base)); o = p
            for k in m["path"][:-1]: o = o[k]
            o[m["path"][-1]] = m["value"]
            self.assertTrue(ct.validate(p), "ct.py accepted: " + m["name"])

    def test_more_than_fifty_cases_fail(self):
        p = self.plan(); p["sections"][0]["steps"][1]["cases"] = [{"id": "c%d" % i, "vars": {"slot": "x"}} for i in range(51)]
        self.assertTrue(ct.validate(p))



class PlanHardening(unittest.TestCase):
    """What the game's own reader and matcher cannot take: null, a long import string, a pattern that could freeze the client."""

    def test_pattern_problem_agrees_with_the_lua_validator_on_the_shared_set(self):
        with open(os.path.join(ROOT, "tests", "fixtures", "parity-patterns.json"), encoding="utf-8") as fh: cases = json.load(fh)   # tests/test_plan.lua reads the same file
        self.assertGreaterEqual(len(cases), 50)
        for c in cases:
            self.assertEqual(ct.pattern_problem(c["pattern"]), c.get("problem"), c["pattern"])
        self.assertEqual(ct.pattern_problem(5), "pattern must be text")

    def test_ordinary_patterns_are_accepted_and_only_a_pattern_lua_cannot_read_is_refused(self):
        for p in (".-.-.-Z", ".*.*", ".*%d+", "a-a-", "%s*.-", "%d+%.?%d*", "(%S+)%s+(.+)", ": *.*", "%[(.-)%]%s*(.*)", "%a+%s*%a*", "^%s*(.-)%s*$",
                  "(%d+) (%d+) (%d+) (%d+) (%d+)", "%d+:%d+:%d+%.%d+ %a+", "^(%w+)%s+(%w+)", ")", "a]"):
            self.assertIsNone(ct.pattern_problem(p), p)
        for p in ("(", "%", "[a", "%b", "%f", "(a)%2", "%0", "a" * 201):
            self.assertTrue(ct.pattern_problem(p), p)

    def test_validate_refuses_a_log_sequence_or_matches_pattern_that_lua_cannot_read(self):
        for a, needle in (({"kind": "log", "source": "debug", "pattern": "("}, "opens a capture"),
                          ({"kind": "log-sequence", "source": "debug", "sequence": [{"contains": "a"}, {"pattern": "x[a"}]}, "no closing ]"),
                          ({"kind": "log-sequence", "source": "debug", "sequence": [{"contains": "a", "equals": "b"}]}, "sequence item needs exactly one"),
                          ({"kind": "fact", "source": "debug", "addon": "A", "key": "k", "op": "matches", "value": "abc%"}, "matches pattern ends with a lone %"),
                          ({"kind": "state", "probe": "global-value", "name": "G", "op": "matches", "value": "(a)%2"}, "not closed")):
            p = good(); p["sections"][0]["steps"][0]["assertions"] = [a]
            self.assertTrue(any(needle in e for e in ct.validate(p)), (a, ct.validate(p)))
        p = good(); p["sections"][0]["steps"][0]["assertions"] = [{"kind": "log", "source": "debug", "pattern": ".-.-.-.-Z", "absent": True},
                                                                  {"kind": "fact", "source": "debug", "addon": "A", "key": "k", "op": "matches", "value": "%d+%.?%d*"}]
        self.assertEqual(ct.validate(p), [])

    def test_a_state_probe_needs_its_own_field(self):
        def errors(a):
            p = good(); p["sections"][0]["steps"][0]["assertions"] = [a]
            return ct.validate(p)
        self.assertTrue(any("item-count needs an id, a number" in e for e in errors({"kind": "state", "probe": "item-count", "op": "ge", "value": 1})),
                        errors({"kind": "state", "probe": "item-count", "op": "ge", "value": 1}))
        for a in ({"kind": "state", "probe": "item-count", "id": "6948", "op": "exists"},
                  {"kind": "state", "probe": "bag-free-slots", "bag": 1.5, "op": "exists"},
                  {"kind": "state", "probe": "bag-free-slots", "bag": -1, "op": "exists"}):
            self.assertNotEqual(errors(a), [], a)
        for a in ({"kind": "state", "probe": "money", "op": "ge", "value": 1},
                  {"kind": "state", "probe": "bag-free-slots", "bag": 0, "op": "ge", "value": 0},
                  {"kind": "state", "probe": "item-count", "id": 6948, "op": "ge", "value": 1},
                  {"kind": "state", "probe": "frame-text", "name": "F", "op": "exists"}):
            self.assertEqual(errors(a), [], a)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_pattern_problem_agrees_with_the_lua_validator_on_a_generated_set(self):
        import random
        rng = random.Random(11)
        atoms = ["a", "b", "x", " ", ".", "%d", "%a", "%s", "%w", "%p", "%u", "%l", "%x", "%c", "%z", "%D", "%S", "%.", "%%", "%q", "[abc]", "[^abc]", "[a-c]",
                 "[%d_]", "[]]", "[^]]", "[%a-]", "(", ")", "()", "%1", "%2", "%b()", "%bxy", "%f[%w]", "%f[%W]", "^", "$", "*", "+", "-", "?", "1", "(a)", "(%w+)", "[", "]", "%",
                 "é", "é+", chr(0)]
        pats = ["".join(rng.choice(atoms) for _ in range(rng.randint(1, 9))) for _ in range(4000)]
        with open(os.path.join(ROOT, "tests", "fixtures", "parity-patterns.json"), encoding="utf-8") as fh:
            pats += [c["pattern"] for c in json.load(fh)]
        pats += ["()" * 40, "(" * 33, "a" * 200, "a" * 201, "%" + "b" * 3]
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        path = os.path.join(d, "p.json")
        with open(path, "w", encoding="utf-8") as fh: json.dump(pats, fh)
        r = subprocess.run(["luajit", os.path.join(ROOT, "tests", "pattern_problems.lua"), path], capture_output=True, text=True, cwd=ROOT)
        self.assertEqual(r.returncode, 0, r.stderr)
        lua = r.stdout.split("\n")[:-1]
        self.assertEqual(len(lua), len(pats))
        self.assertGreater(len(set(lua)), 8, "the set holds many kinds of problem")
        for p, want in zip(pats, lua):
            self.assertEqual(ct.pattern_problem(p) or "nil", want, p)

    def test_every_pattern_of_the_repository_plans_is_accepted(self):
        import yaml
        found = []
        def scan(v):
            if isinstance(v, dict):
                for m in (v.get("sequence") or [v]) if v.get("kind") in ("log", "log-sequence", "fact", "state") else []:
                    pat = m.get("pattern") or (v.get("value") if v.get("op") == "matches" else None)
                    if isinstance(pat, str):
                        found.append(pat)
                v = list(v.values())
            if isinstance(v, list):
                for c in v: scan(c)
        for path in glob.glob(os.path.join(ROOT, "plans", "**", "*.yaml"), recursive=True) + [os.path.join(ROOT, "tests", "fixtures", "keepthat.yaml")]:
            with open(path, encoding="utf-8") as fh: scan(yaml.safe_load(fh))
        self.assertGreaterEqual(len(found), 5)
        for pat in found:
            self.assertIsNone(ct.pattern_problem(pat), pat)

    def test_null_is_refused_with_its_path_because_the_game_cannot_read_it(self):
        p = good(); p["sections"][0]["steps"][0]["assertions"] = [{"kind": "state", "probe": "global-value", "name": "G", "op": "eq", "value": None}]
        errs = ct.validate(p)
        self.assertEqual(len(errs), 1); self.assertIn("sections/0/steps/0/assertions/0/value: null is not allowed", errs[0])
        import yaml
        q = yaml.safe_load(yaml.safe_dump(good()).replace("expect: e", "expect: e\n    value:", 1))   # an empty YAML value reads as null
        self.assertTrue(any("null is not allowed" in e for e in ct.validate(q)))
        p = good(); p["offline"] = {"steps": [{"x": None}]}   # tools-only block: the game never gets it
        self.assertFalse(any("null" in e for e in ct.validate(p)))
        with open(ct.SCHEMA, encoding="utf-8") as fh: schema = json.load(fh)
        import jsonschema
        for a in ({"kind": "state", "probe": "global-value", "name": "G", "op": "eq", "value": None},
                  {"kind": "fact", "source": "debug", "addon": "A", "key": "k", "op": "eq", "value": None}):
            p = good(); p["sections"][0]["steps"][0]["assertions"] = [a]
            self.assertTrue(list(jsonschema.Draft202012Validator(schema).iter_errors(p)), "the schema alone refuses a null value too: " + a["kind"])
        for v in (3, "a", True, [1, 2], {"a": 1}):
            p["sections"][0]["steps"][0]["assertions"][0]["value"] = v
            self.assertEqual(ct.validate(p), [], v)

    def compiled(self, plan):
        import yaml
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        path = os.path.join(d, "p.yaml")
        with open(path, "w", encoding="utf-8") as fh: yaml.safe_dump(plan, fh)
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = ct.main(["compile", path])
        return rc, out.getvalue().strip(), err.getvalue()

    def test_compile_refuses_a_string_the_game_would_not_import(self):
        import random
        rng = random.Random(7)
        p = good(); p["preamble"] = "".join(rng.choice("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789") for _ in range(130000))
        rc, out, err = self.compiled(p)
        self.assertEqual(rc, 1); self.assertEqual(out, "")
        self.assertIn("the game imports at most 120000", err)
        self.assertEqual(ct.MAX_ENCODED, 120000)
        rc, out, _ = self.compiled(good())
        self.assertEqual(rc, 0); n = len(out)
        with unittest.mock.patch.object(ct, "MAX_ENCODED", n):
            self.assertEqual(self.compiled(good())[0], 0, "exactly the cap is fine")
        with unittest.mock.patch.object(ct, "MAX_ENCODED", n - 1):
            self.assertEqual(self.compiled(good())[0], 1, "one over the cap is not")

    def test_the_cap_matches_the_addon_codec(self):
        with open(os.path.join(ROOT, "CheckThat", "Model", "Codec.lua"), encoding="utf-8") as fh:
            m = re.search(r"LIMITS = \{ encoded = (\d+), inflated = (\d+) \}", fh.read())
        self.assertEqual((ct.MAX_ENCODED, ct.MAX_INFLATED), (int(m.group(1)), int(m.group(2))))


class Results(unittest.TestCase):
    def run_with(self, steps, **extra):
        return {"R-1": {"planTitle": "t", "addon": "KeepThat", "revision": 2, "client": "classic-era", "build": "1", "character": "X",
                        "order": [s for s in steps if steps[s].get("verdict") not in ("deselected", "inapplicable")], "steps": steps,
                        "cat": {s: "c1" for s in steps}, "categories": [{"id": "c1", "title": "One"}], "selected": {"c1": True}, **extra}}

    def steps(self):
        return {"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "fail", "note": "broke", "started": 100, "finished": 110},
                                                       {"n": 2, "verdict": "pass", "started": 111, "finished": 120}]},
                "b": {"verdict": "fail", "attempts": [{"n": 1, "verdict": "fail", "note": "nope", "started": 200, "finished": 210}]},
                "c": {"verdict": "unverified", "attempts": [{"n": 1, "verdict": "unverified"}]},
                "d": {"verdict": "partial", "attempts": [{"n": 1, "verdict": "partial", "note": "slow"}]},
                "e": {"verdict": "pending", "attempts": []}, "f": {"verdict": "skip", "attempts": []},
                "g": {"verdict": "deselected", "attempts": []}}

    def cli(self, *argv):
        import io, contextlib
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = ct.main(list(argv))
        return code, out.getvalue(), err.getvalue()

    def dest_with(self, runs):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        for rid, run in runs.items():
            ct.write_revision(d, {**run, "runId": rid})
        return d

    def test_outstanding_live_steps_remain_visible_after_ten_foundation_passes(self):
        steps = {"base.%d" % i: {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass", "by": "auto"}]}
                 for i in range(10)}
        steps.update({"live.%d" % i: {"verdict": "pending", "attempts": []} for i in range(6)})
        steps.update({"skip.%d" % i: {"verdict": "skip", "attempts": [{"n": 1, "verdict": "skip", "by": "player"}]}
                      for i in range(2)})
        steps["other"] = {"verdict": "deselected", "attempts": []}
        runs = self.run_with(steps, build="1.15.9.71313", selected={"base": True, "live": True},
                             categories=[{"id": k, "title": k} for k in ("base", "live", "other")],
                             cat={k: "live" if k.startswith("skip.") else k.split(".")[0] for k in steps})
        dest = self.dest_with(runs)
        code, out, err = self.cli("report", "--dest", dest, "--format", "json", "--strict")
        self.assertEqual(code, 0, err)
        doc = json.loads(out)
        self.assertTrue(doc["ok"])
        self.assertEqual(doc["totals"], {"pass": 10, "skipped": 9})
        run = doc["runs"][0]
        self.assertEqual(run["verdictCounts"], {"pass": 10, "pending": 6, "skip": 2, "deselected": 1})
        self.assertNotIn("endedAt", run)
        self.assertNotIn("attemptBuilds", run["steps"][0])
        text = ct.report_text(runs)
        self.assertIn("10/10", text)
        self.assertIn("result: ok\n", text)
        self.assertIn("Outstanding checks include 6 pending and 2 skipped.", text)

    def test_attempt_builds_stay_with_recorded_attempts_on_a_later_build(self):
        steps = self.steps()
        steps["a"]["attempts"][1]["build"] = "1.60.1.71309"
        runs = self.run_with(steps, client="forever-camelot", build="1.60.1.71000", endedAt=300, planDigest="abc12345")
        run = json.loads(ct.report_json(runs))["runs"][0]
        self.assertEqual(run["endedAt"], 300)
        self.assertEqual(run["planDigest"], "abc12345")
        self.assertEqual(run["build"], "1.60.1.71000")
        self.assertEqual(run["steps"][0]["attempts"], 2)
        self.assertEqual(run["steps"][0]["attemptBuilds"], [{"attempt": 2, "build": "1.60.1.71309"}])
        self.assertIn("1.60.1.71309", ct.report_text(runs))
        steps["a"]["attempts"][1]["finishedBuild"] = "1.60.1.71427"
        self.assertIn("finished on build 1.60.1.71427", ct.report_text(runs))
        self.assertEqual(json.loads(ct.report_json(runs))["runs"][0]["steps"][0]["attemptBuilds"],
                         [dict(attempt=2, build="1.60.1.71309", finishedBuild="1.60.1.71427")])

    def test_ordered_missing_record_is_unverified_in_all_reports(self):
        runs = self.run_with({"done": {"verdict": "pass", "attempts": []}}, order=["done", "absent"])
        dest = self.dest_with(runs)
        for args in ([], ["--failed-only"]):
            code, out, err = self.cli("report", "--dest", dest, "--strict", *args)
            self.assertEqual(code, 1, err)
            self.assertIn("result: UNVERIFIED (0 fail, 1 unverified)", out)
            self.assertIn("absent: unverified", out)
            self.assertIn("the run has no record of this step", out)
        self.assertNotIn("done ", out)
        run = json.loads(ct.report_json(runs))["runs"][0]
        self.assertEqual(run["counts"], {"pass": 1, "unverified": 1})
        self.assertEqual(run["verdictCounts"], {"pass": 1})

    def test_readers_accept_values_they_do_not_know_in_the_open_lists(self):
        """#252: by, evidence, at, and an outcome's kind, scope and since are open lists: a value a newer CheckThat adds is read,
        never a crash, so it needs no new major."""
        new = {"by": "macro", "evidence": "screenshot", "at": "reload", "started": 1, "finished": 2,
               "outcomes": [{"result": "fail", "kind": "sound", "scope": "zone", "since": "login", "why": "w"}]}
        steps = {"a": {"verdict": "fail", "attempts": [dict(new, n=1, verdict="fail")]},
                 "b": {"verdict": "pass", "attempts": [dict(new, n=1, verdict="pass", outcomes=[dict(new["outcomes"][0], result="pass")])]}}
        runs = self.run_with(steps, ct=1, endedAt=5)
        self.assertIn("a: fail", ct.report_text(runs))
        self.assertIn("sound", ct.report_json(runs, None, False, True), "the new value is kept, not dropped")
        self.assertIn("<testsuite", ct.report_junit(runs))

    def test_the_run_schema_keeps_verdict_and_result_closed_and_the_rest_open(self):
        with open(os.path.join(ROOT, "schema", "run-results.schema.json"), encoding="utf-8") as fh:
            s = json.load(fh)
        self.assertIn("enum", s["$defs"]["verdict"]); self.assertIn("enum", s["$defs"]["outcome"]["properties"]["result"])
        for where, key in (("attempt", "by"), ("attempt", "evidence"), ("attempt", "at"), ("outcome", "kind"), ("outcome", "scope"), ("outcome", "since")):
            prop = s["$defs"][where]["properties"][key]
            self.assertNotIn("enum", prop, key); self.assertEqual(prop["type"], "string", key)
            self.assertTrue(prop.get("examples"), "%s lists the values known today" % key)

    def test_report_shows_the_earlier_failure_under_a_later_pass(self):
        text = ct.report_text(self.run_with(self.steps()))
        self.assertIn("- a: pass, after 1 earlier failed or unverified attempt", text)
        self.assertIn("attempt 1: fail note=broke", text)
        self.assertNotIn("attempt 2: pass", text)
        self.assertIn("result: FAIL (1 fail, 1 unverified)", text)

    def test_classify_holds_a_pass_to_its_required_evidence(self):
        rec = lambda v, res: {"verdict": v, "attempts": [{"n": 1, "verdict": v, "outcomes": [{"result": res, "why": "w"}]}]}
        self.assertEqual(ct.classify(rec("pass", "fail"))[0], "fail")
        self.assertEqual(ct.classify(rec("pass", None))[0], "unverified")
        self.assertEqual(ct.classify(rec("pass", "pass"))[0], "pass")
        self.assertEqual(ct.classify(rec("partial", "pass"))[0], "partial")
        self.assertEqual(ct.classify({"verdict": "deselected"}), ("skipped", "category not picked"))
        self.assertEqual(ct.classify({"verdict": "pending"}), ("skipped", "not run"))

    def test_stale_macro_presses_show_in_the_table_the_model_and_the_diff_text(self):
        run = {"order": ["a", "b"], "steps": {"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass"}], "macroStale": 2}, "b": {"verdict": "pending", "attempts": []}}}
        rows = ct.step_table(run)
        self.assertIn("2 stale macro presses", rows[1]); self.assertNotIn("stale", rows[2])
        model = {s["id"]: s for s in ct.run_model("R", run)["steps"]}
        self.assertEqual([model["a"]["macroStale"], model["b"]["macroStale"]], [2, 0])
        d = {"a": {"runId": "A", "client": None, "build": None, "character": None, "planDigest": None, "writerVersion": None, "targetVersion": None},
             "b": {"runId": "B", "client": None, "build": None, "character": None, "planDigest": None, "writerVersion": None, "targetVersion": None},
             "planChanged": False, "counts": {"unchanged": 2}, "warnings": [],
             "steps": [{"id": "a", "a": "pass", "b": "pass", "label": "unchanged", "reason": "", "macroStale": [0, 2]}]}
        self.assertIn("## stale macro presses\n- a: 0 -> 2", ct.diff_text(d))

    def test_a_reopened_step_is_awaiting_retry_in_the_table_and_the_reports(self):
        done = {"n": 1, "verdict": "fail", "note": "old note"}
        flagged = {"verdict": "pending", "reopened": True, "attempts": []}                 # Undo removed the only attempt
        kept = {"verdict": "pending", "attempts": [done]}                                    # a run from before the flag: the attempt stays
        fresh = {"verdict": "pending", "attempts": []}
        stale = {"verdict": "pass", "reopened": True, "attempts": [{"n": 2, "verdict": "pass"}]}   # an older CheckThat finished it and kept the flag
        for rec in (flagged, kept):
            self.assertEqual(ct.classify(rec), ("skipped", "awaiting retry"))
        self.assertEqual(ct.classify(fresh), ("skipped", "not run"))
        self.assertEqual(ct.classify(stale)[0], "pass")
        run = {"order": ["f", "k", "n", "s"], "steps": {"f": flagged, "k": kept, "n": fresh, "s": stale}}
        rows = [line.split() for line in ct.step_table(run)[1:]]
        self.assertEqual([r[-2:] for r in rows[:2]], [["awaiting", "retry"]] * 2)
        self.assertNotIn("retry", rows[2]); self.assertNotIn("retry", rows[3])
        model = {s["id"]: s for s in ct.run_model("R", run)["steps"]}
        self.assertEqual([model[i]["awaitingRetry"] for i in "fkns"], [True, True, False, False])
        self.assertEqual(model["f"]["reason"], "awaiting retry")

    def test_junit_has_a_suite_per_category_and_failures_skips_and_partials(self):
        from xml.etree import ElementTree as ET
        root = ET.fromstring(ct.report_junit(self.run_with(self.steps())))
        suite = root.find("testsuite")
        self.assertEqual((suite.get("name"), suite.get("tests"), suite.get("failures"), suite.get("skipped")), ("R-1/c1", "7", "2", "3"))
        cases = {c.get("name"): c for c in suite}
        self.assertEqual(cases["b"].find("failure").get("type"), "fail")
        self.assertEqual(cases["c"].find("failure").get("type"), "unverified")
        self.assertEqual(cases["g"].find("skipped").get("message"), "category not picked")
        self.assertIsNone(cases["d"].find("failure")); self.assertIn("slow", cases["d"].find("system-out").text)

    def test_junit_keeps_the_unchecked_count(self):
        from xml.etree import ElementTree as ET
        o = {"result": "unverified", "rule": 'absent: pattern "x"', "shape": 'absent: pattern "…"', "why": "too long", "kind": "log", "source": "debug", "window": 9, "matched": 0, "unchecked": 2}
        run = self.run_with({"a": {"verdict": "unverified", "attempts": [{"n": 1, "verdict": "unverified", "outcomes": [o]}]}})
        case = next(c for c in ET.fromstring(ct.report_junit(run)).iter("testcase") if c.get("name") == "a")
        self.assertIn("2 not checked (they took too long)", case.find("failure").text)
        self.assertEqual(json.loads(ct.report_json(run))["runs"][0]["steps"][0]["checks"][0]["outcomes"][0]["unchecked"], 2)

    def test_json_totals_and_ok(self):
        d = json.loads(ct.report_json(self.run_with(self.steps())))
        self.assertEqual(d["format"], ct.JSON_FORMAT)
        self.assertFalse(d["ok"]); self.assertEqual(d["totals"]["fail"], 1); self.assertEqual(d["runs"][0]["steps"][0]["id"], "a")
        clean = self.run_with({"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass"}]}})
        self.assertTrue(json.loads(ct.report_json(clean))["ok"])

    def errors_dest(self, errs, stacks):
        d = self.dest_with(self.run_with(self.steps()))
        os.makedirs(os.path.join(d, "errors"))
        with open(os.path.join(d, "errors", "x.json"), "w") as fh:
            json.dump({"runs": ["R-1"], "errors": errs, "errorStacks": stacks}, fh)
        return d

    def test_report_prints_the_stack_under_the_attempt_that_was_open(self):
        d = self.errors_dest(["205.001 [KeepThat] boom"], ["205.001 a.lua:1 / b.lua:2"])
        text = ct.report_text(ct.latest_runs(d), d)
        self.assertIn("error 205.001: [KeepThat] boom", text)
        self.assertIn("stack: a.lua:1 / b.lua:2", text)
        self.assertLess(text.index("attempt 1: fail note=nope"), text.index("error 205.001"))
        self.assertNotIn("stack:", ct.report_text(ct.latest_runs(d), d, stacks=False))

    def test_a_stack_whose_time_fits_two_attempts_is_labelled(self):
        steps = self.steps(); steps["b"]["attempts"][0].update(started=105, finished=210)
        d = self.dest_with(self.run_with(steps))
        os.makedirs(os.path.join(d, "errors"))
        with open(os.path.join(d, "errors", "x.json"), "w") as fh:
            json.dump({"errors": ["108.002 [K] x"], "errorStacks": ["108.002 s"]}, fh)
        self.assertIn("(time also fits another attempt)", ct.report_text(ct.latest_runs(d), d))

    def test_a_failure_that_a_later_attempt_recovered_keeps_its_stack_in_json_and_junit(self):
        steps = {"a": {"verdict": "pass", "attempts": [
            {"n": 1, "verdict": "fail", "started": 100, "finished": 110, "outcomes": [{"result": "fail"}]},
            {"n": 2, "verdict": "pass", "started": 108, "finished": 120}]}}
        d = self.dest_with(self.run_with(steps))
        os.makedirs(os.path.join(d, "errors"))
        with open(os.path.join(d, "errors", "x.json"), "w") as fh:
            json.dump({"errors": ["109.001 [K] x"], "errorStacks": ["109.001 STACKTEXT"]}, fh)
        runs = ct.latest_runs(d)
        step = json.loads(ct.report_json(runs, d, True))["runs"][0]["steps"][0]
        self.assertEqual([p["attempt"] for p in step["attemptStacks"]], [1])
        self.assertIn("time also fits another attempt", step["attemptStacks"][0]["stacks"][0])
        self.assertNotIn("stacks", step, "the step passed in the end")
        from xml.etree import ElementTree as ET
        self.assertIn("STACKTEXT", ET.fromstring(ct.report_junit(runs, d, True)).find(".//system-out").text)
        self.assertNotIn("STACKTEXT", ct.report_json(runs, d))

    def test_a_pass_contradicted_by_evidence_keeps_its_stack(self):
        steps = {"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass", "started": 100, "finished": 110, "outcomes": [{"result": "fail"}]}]}}
        d = self.dest_with(self.run_with(steps))
        os.makedirs(os.path.join(d, "errors"))
        with open(os.path.join(d, "errors", "x.json"), "w") as fh:
            json.dump({"errors": ["105.001 [K] x"], "errorStacks": ["105.001 KEEPME"]}, fh)
        step = json.loads(ct.report_json(ct.latest_runs(d), d, True))["runs"][0]["steps"][0]
        self.assertEqual(step["result"], "fail"); self.assertIn("KEEPME", step["stacks"][0])

    def test_json_and_junit_keep_stacks_out_unless_asked(self):
        d = self.errors_dest(["205.001 [K] boom"], ["205.001 SECRET /Users/x"])
        runs = ct.latest_runs(d)
        self.assertNotIn("SECRET", ct.report_json(runs, d)); self.assertNotIn("SECRET", ct.report_junit(runs, d))
        self.assertIn("SECRET", ct.report_json(runs, d, True)); self.assertIn("SECRET", ct.report_junit(runs, d, True))

    def test_strict_report_exit_code(self):
        d = self.dest_with(self.run_with(self.steps()))
        self.assertEqual(self.cli("report", "--dest", d, "--format", "junit")[0], 0)
        code, out, err = self.cli("report", "--dest", d, "--format", "json", "--strict")
        self.assertEqual(code, 1); self.assertIn("failed or are unverified", err); json.loads(out)   # stdout stays valid JSON
        clean = self.dest_with(self.run_with({"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass"}]}}))
        self.assertEqual(self.cli("report", "--dest", clean, "--format", "json", "--strict")[0], 0)
        revision = Path(clean) / "runs/R-1/r2.json"
        revision.rename(revision.with_name("r3.json"))
        self.assertEqual(self.cli("report", "--dest", clean, "--format", "json")[0], 0)
        code, _, err = self.cli("report", "--dest", clean, "--format", "json", "--strict")
        self.assertEqual(code, 1)
        self.assertIn("revision does not match its file", err)
        self.assertEqual(self.cli("report", "--dest", tempfile.mkdtemp(), "--format", "json", "--strict")[0], 1)

    def test_status_says_what_is_wrong_with_the_folder(self):
        code, out, _ = self.cli("status", "--dest", tempfile.mkdtemp())
        self.assertEqual(code, 1); self.assertIn("no run revisions", out)
        d = self.dest_with(self.run_with(self.steps()))
        code, out, _ = self.cli("status", "--dest", d)
        self.assertEqual(code, 0, out); self.assertIn("R-1", out); self.assertIn("no problems", out); self.assertIn("report --strict", out)
        rp = os.path.join(d, "runs", "R-1")
        with open(os.path.join(rp, "r3.json"), "w") as fh:
            fh.write("{broken")
        code, out, _ = self.cli("status", "--dest", d, "--json")
        data = json.loads(out)
        self.assertEqual(data["format"], ct.JSON_FORMAT)
        self.assertEqual(code, 1); self.assertFalse(data["ok"]); self.assertEqual(data["runs"][0]["revision"], 2)   # the healthy revision still shows
        self.assertTrue(any("r3.json is unreadable" in p for p in data["problems"]))
        self.assertIn("R-1", ct.latest_runs(d))

    def test_status_reports_a_collect_conflict_and_a_size_near_the_limit(self):
        d = self.dest_with(self.run_with(self.steps()))
        ct.note_problem(d, "run R-1 revision 2 already stored with different content")
        self.assertTrue(any("already stored" in p for p in ct.status_data(d)[1]))
        big = self.run_with({"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass", "note": "x" * int(ct.MAX_INFLATED * 0.9)}]}})
        self.assertTrue(any("export limit" in p for p in ct.status_data(self.dest_with(big))[1]))

    def test_an_open_attempt_snapshot_is_not_a_conflict(self):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        run = {"runId": "R-1", "revision": 1, "steps": {"a": {"attempts": [{"n": 1, "snapshots": {"debug": {"n": 3}}}]}}}
        exported = json.loads(json.dumps(run)); exported["steps"]["a"]["attempts"][0].pop("snapshots")
        self.assertEqual(ct.write_revision(d, run), "new")
        self.assertEqual(ct.write_revision(d, exported), "same")   # /ct export strips snapshots
        exported["steps"]["a"]["attempts"][0]["n"] = 2
        self.assertEqual(ct.write_revision(d, exported), "conflict")

    def test_the_runs_start_positions_are_not_a_conflict(self):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        run = {"runId": "R-1", "revision": 1, "snapshots": {"errors": {"n": 2}}, "steps": {}}
        exported = {"runId": "R-1", "revision": 1, "steps": {}}
        self.assertEqual(ct.write_revision(d, run), "new")
        self.assertEqual(ct.write_revision(d, exported), "same")   # /ct export and a finished run leave them out

    def test_junit_stays_valid_xml_with_control_characters_in_a_note(self):
        from xml.etree import ElementTree as ET
        steps = {"a": {"verdict": "fail", "attempts": [{"n": 1, "verdict": "fail", "note": "bad \x01 byte"}]}}
        root = ET.fromstring(ct.report_junit(self.run_with(steps)))
        self.assertIn("bad ? byte", root.find("testsuite/testcase/failure").get("message"))

    def test_status_skips_files_that_are_not_run_records(self):
        d = self.dest_with(self.run_with(self.steps()))
        rp = os.path.join(d, "runs", "R-1")
        for name, body in (("r3.json", "{}"), ("r4.json", "[]"), ("r-1.json", "{}"), ("r-old.json", "x")):
            with open(os.path.join(rp, name), "w") as fh:
                fh.write(body)
        self.assertEqual(ct.latest_runs(d)["R-1"]["revision"], 2)
        problems = ct.status_data(d)[1]
        self.assertTrue(any("r3.json is unreadable" in p for p in problems)); self.assertTrue(any("r4.json is unreadable" in p for p in problems))
        with self.assertRaises(ValueError):
            ct.write_revision(d, {"runId": "R-2", "revision": -1, "steps": {}})

    def test_a_stack_from_another_sessions_saved_variables_is_not_matched(self):
        d = self.dest_with(self.run_with(self.steps()))
        os.makedirs(os.path.join(d, "errors"))
        with open(os.path.join(d, "errors", "x.json"), "w") as fh:
            json.dump({"runs": ["Other-9"], "errors": ["205.001 [K] boom"], "errorStacks": ["205.001 theirs"]}, fh)
        self.assertNotIn("theirs", ct.report_text(ct.latest_runs(d), d))

    def test_a_pass_its_evidence_contradicts_keeps_its_attempt_detail(self):
        steps = {"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass", "outcomes": [{"result": "fail", "why": "line seen"}]}]}}
        text = ct.report_text(self.run_with(steps))
        self.assertIn("result: FAIL", text); self.assertIn("evidence=fail(line seen)", text)

    def test_a_step_named_in_order_but_missing_is_not_a_pass(self):
        run = self.run_with({"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass"}]}})
        run["R-1"]["order"] = ["a", "a", "ghost"]
        m = ct.models(run)[0]
        self.assertEqual([s["id"] for s in m["steps"]], ["a", "ghost"]); self.assertEqual(m["counts"], {"pass": 1, "unverified": 1})
        self.assertFalse(json.loads(ct.report_json({}))["ok"])

    def test_failed_only_keeps_the_failing_steps_and_says_when_there_are_none(self):
        text = ct.report_text(self.run_with(self.steps()), failed_only=True)
        self.assertIn("\nb ", text); self.assertIn("\nc ", text); self.assertNotIn("\nd ", text); self.assertNotIn("\na ", text)
        clean = self.run_with({"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass"}]}})
        self.assertIn("no failed or unverified steps", ct.report_text(clean, failed_only=True))

    def test_show_prints_every_attempt_of_one_step_and_names_choices_on_a_mistake(self):
        d = self.errors_dest(["205.001 [K] boom"], ["205.001 a.lua:1"])
        code, out, _ = self.cli("show", "R-1", "a", "--dest", d)
        self.assertEqual(code, 0); self.assertIn("attempt 1: fail note=broke", out); self.assertIn("attempt 2: pass", out); self.assertNotIn("\nb ", out); self.assertNotIn("- b:", out)
        self.assertIn("stack:", self.cli("show", "-1", "b", "--dest", d)[1])   # a part of the id names the run
        code, _, err = self.cli("show", "R-1", "zzz", "--dest", d)
        self.assertEqual(code, 2); self.assertIn("steps: a, b", err)
        code, _, err = self.cli("show", "nope", "--dest", d)
        self.assertEqual(code, 2); self.assertIn("runs: R-1", err)
        self.assertIn("no runs collected yet", self.cli("show", "x", "--dest", tempfile.mkdtemp())[2])

    def test_status_watch_prints_each_round_and_returns_the_last_exit_code(self):
        d = self.dest_with(self.run_with(self.steps()))
        seen, naps = [], []
        self.assertEqual(ct.status_watch(d, 3, sleep=naps.append, rounds=2, out=seen.append), 0)
        self.assertEqual((len(seen), naps), (2, [3]))
        self.assertEqual(ct.status_watch(tempfile.mkdtemp(), 1, sleep=naps.append, rounds=1, out=seen.append), 1)
        self.assertEqual(self.cli("status", "--watch", "--json", "--dest", d)[0], 2)

    def checked_steps(self):
        out = {"result": "fail", "why": "a forbidden line appeared", "rule": 'absent: contains "FAILED"', "shape": 'absent: contains "…"', "kind": "log", "scope": "attempt", "source": "debug",
               "matched": 2, "window": 4, "hits": [{"n": 2, "line": "[kt] FAILED: SECRET-LINE"}, {"n": 4, "line": "[kt] FAILED: y"}]}
        return {"a": {"verdict": "fail", "attempts": [{"n": 1, "verdict": "fail", "outcomes": [out, {"result": "pass"}],
                                                       "excerpt": {"debug": ["one", "[kt] FAILED: SECRET-LINE", "three", "[kt] FAILED: y"]}},
                                                      ]},
                "b": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "fail", "outcomes": [dict(out, hits=[{"n": 1, "line": "RETRY-LINE"}])]},
                                                      {"n": 2, "verdict": "pass", "outcomes": [{"result": "pass"}]}]}}

    def test_report_names_the_check_and_marks_the_lines_that_decided_it(self):
        text = ct.report_text(self.run_with(self.checked_steps()))
        self.assertIn('check 1 (required, fail): absent: contains "FAILED"  [debug; 2 of 4 lines matched]', text)
        self.assertIn("line 2: [kt] FAILED: SECRET-LINE", text)
        self.assertIn("    > [kt] FAILED: SECRET-LINE", text); self.assertIn("      one", text)   # only the lines that decided a check are marked
        self.assertIn("RETRY-LINE", text)   # a pass after a retry still shows what the earlier attempt tripped on

    def test_json_has_the_check_detail_but_line_text_only_when_asked(self):
        runs = self.run_with(self.checked_steps())
        plain = json.loads(ct.report_json(runs))
        step = {s["id"]: s for s in plain["runs"][0]["steps"]}
        o = step["a"]["checks"][0]["outcomes"][0]
        self.assertEqual((o["index"], o["rule"], o["source"], o["matched"], o["window"], [h["n"] for h in o["hits"]]), (1, 'absent: contains "…"', "debug", 2, 4, [2, 4]))   # the shape: the plan's literal is not given away
        self.assertNotIn('"FAILED"', ct.report_json(runs))
        self.assertEqual(json.loads(ct.report_json(runs, with_lines=True))["runs"][0]["steps"][0]["checks"][0]["outcomes"][0]["rule"], 'absent: contains "FAILED"')
        self.assertNotIn("SECRET-LINE", ct.report_json(runs)); self.assertNotIn("line", o["hits"][0])
        self.assertEqual(step["b"]["checks"][0]["attempt"], 1)   # the retry that passed keeps the attempt it tripped in
        full = json.loads(ct.report_json(runs, with_lines=True))
        self.assertEqual({s["id"]: s for s in full["runs"][0]["steps"]}["a"]["checks"][0]["outcomes"][0]["hits"][0]["line"], "[kt] FAILED: SECRET-LINE")

    def test_junit_failure_names_the_check_and_leaves_line_text_out_unless_asked(self):
        from xml.etree import ElementTree as ET
        runs = self.run_with(self.checked_steps())
        body = ET.fromstring(ct.report_junit(runs)).find("testsuite/testcase[@name='a']/failure").text
        self.assertIn('check 1 (fail): absent: contains "…" [2 of 4 lines matched] - a forbidden line appeared', body); self.assertIn("line 2", body)
        self.assertNotIn("SECRET-LINE", body); self.assertNotIn('"FAILED"', body)
        full = ET.fromstring(ct.report_junit(runs, with_lines=True)).find("testsuite/testcase[@name='a']/failure").text
        self.assertIn("SECRET-LINE", full); self.assertIn('absent: contains "FAILED"', full)

    def test_junit_takes_the_checks_from_the_attempt_the_result_comes_from(self):
        from xml.etree import ElementTree as ET
        steps = {"a": {"verdict": "fail", "attempts": [
            {"n": 1, "verdict": "unverified", "outcomes": [{"result": "unverified", "rule": "R1", "shape": "OLD-ATTEMPT", "why": "w"}]},
            {"n": 2, "verdict": "fail", "note": "by hand", "outcomes": [{"result": "pass"}]}]}}
        body = ET.fromstring(ct.report_junit(self.run_with(steps))).find("testsuite/testcase/failure").text
        self.assertNotIn("OLD-ATTEMPT", body)   # a manual failure on attempt 2 is not explained by attempt 1's check

    def test_the_report_keeps_a_failed_diagnostic_of_a_passing_attempt(self):
        steps = {"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass", "outcomes": [
            {"result": "pass"}, {"result": "unverified", "diagnostic": True, "rule": 'present: contains "x"', "why": "no matching log line", "matched": 0, "window": 3}]}]}}
        text = ct.report_text(self.run_with(steps))
        self.assertIn("with 1 failed or unverified check kept", text); self.assertIn('check 2 (diagnostic, unverified): present: contains "x"', text)

    def test_a_malformed_check_detail_is_an_unreadable_revision(self):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        for i, bad in enumerate(({"hits": [{"n": 0}]}, {"hits": ["x"]}, {"matched": "2"}, {"window": -1}, {"hits": {"n": 1}}, {"stoppedAt": 0},
                                  {"hits": [{"n": 1}] * 4}, {"hits": [{"n": 1, "line": 5}]}, {"rule": 3}, {"scope": "x"}, {"trimmed": False})):
            p = os.path.join(d, "r%d.json" % i)
            with open(p, "w") as fh:
                json.dump({"steps": {"a": {"attempts": [{"n": 1, "outcomes": [dict({"result": "fail"}, **bad)]}]}}}, fh)
            with self.assertRaises(ValueError, msg=str(bad)):
                ct.read_run(p)
        with open(os.path.join(d, "ok.json"), "w") as fh:
            json.dump({"steps": {"a": {"attempts": [{"n": 1, "outcomes": [{"result": "fail", "hits": [{"n": 1, "line": "x"}], "matched": 1, "window": 1}, {"result": "pass"}]}]}}}, fh)
        ct.read_run(os.path.join(d, "ok.json"))   # older runs, with none of it, read as before

    def test_a_run_record_with_the_wrong_types_is_unreadable(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        bad = ({"order": [["a"]], "steps": {}}, {"steps": {}, "categories": [5]}, {"steps": {}, "categories": {"id": "x"}},
               {"steps": {}, "cat": []}, {"steps": {}, "selected": 3}, {"steps": {"a": {"verdict": 5, "attempts": []}}},
               {"steps": {"a": {"attempts": [{"n": 1, "verdict": ["pass"]}]}}}, {"steps": {"a": {"attempts": [{"n": 1, "note": 7}]}}})
        for i, run in enumerate(bad):
            p = os.path.join(d, "r%d.json" % i)
            with open(p, "w") as fh: json.dump(run, fh)
            with self.assertRaises(ValueError, msg=str(run)):
                ct.read_run(p)

    def test_the_results_schema_accepts_old_and_new_runs_and_names_bad_detail(self):
        import jsonschema
        with open(os.path.join(ROOT, "schema", "run-results.schema.json")) as fh:
            schema = json.load(fh)
        check = lambda run: jsonschema.Draft202012Validator(schema).iter_errors(run)
        new = self.run_with(self.checked_steps())["R-1"]
        new["steps"]["a"]["attempts"][0]["outcomes"][0].update(stoppedAt=2, observed="3", trimmed=True)
        self.assertEqual(list(check(new)), [])
        self.assertEqual(list(check({"steps": {"a": {"verdict": "pass", "attempts": [{"n": 1, "verdict": "pass"}]}}})), [], "an older run has none of the new keys")
        self.assertEqual(list(check({"steps": {"a": {"verdict": "pending", "reopened": True, "attempts": []}}})), [])
        self.assertTrue(list(check({"steps": {"a": {"verdict": "pending", "reopened": "yes"}}})), "reopened is a boolean")
        for bad in ({"hits": [{"n": 0}]}, {"result": "bogus"}, {"matched": -1}, {"scope": 7}, {"hits": [{"n": 1}] * 4}, {"trimmed": False}):
            run = {"steps": {"a": {"attempts": [{"n": 1, "outcomes": [dict({"result": "fail"}, **bad)]}]}}}
            self.assertTrue(list(check(run)), bad)
        run = {"steps": {"a": {"attempts": [{"n": 1, "outcomes": [{"result": "fail", "scope": "everywhere"}]}]}}}
        self.assertEqual(list(check(run)), [], "scope is an open list (#252): a value a newer CheckThat adds is valid")

    def test_every_export_of_a_played_run_passes_the_schema(self):
        import jsonschema
        path = os.path.join(ROOT, "build", "export-runs.json")   # written by tests/test_export_schema.lua, which make test runs first
        if not os.path.exists(path):
            self.skipTest("run tests/test_export_schema.lua first")
        with open(os.path.join(ROOT, "schema", "run-results.schema.json")) as fh:
            schema = json.load(fh)
        with open(path) as fh:
            runs = json.load(fh)
        self.assertGreaterEqual(len(runs), 8)
        for i, run in enumerate(runs):
            self.assertEqual(list(jsonschema.Draft202012Validator(schema).iter_errors(run)), [], "export %d" % i)
            # The schema lets unknown keys through (readers ignore them), so a key the writer adds must be named in it.
            known = lambda d, obj: set(obj) - set((d.get("properties") or {}))
            self.assertEqual(known(schema, run), set(), "top-level keys not in the schema")
            for rec in run["steps"].values():
                self.assertEqual(known(schema["$defs"]["step"], rec), set(), "step keys not in the schema")
                for a in rec["attempts"]:
                    self.assertEqual(known(schema["$defs"]["attempt"], a), set(), "attempt keys not in the schema")

    def test_a_run_the_addon_wrote_passes_the_schema_and_both_tools_read_it(self):
        import jsonschema
        path = os.path.join(ROOT, "build", "hits-run.json")   # written by tests/test_hits.lua, which make test runs first
        if not os.path.exists(path):
            self.skipTest("run tests/test_hits.lua first")
        with open(os.path.join(ROOT, "schema", "run-results.schema.json")) as fh:
            schema = json.load(fh)
        with open(path) as fh:
            run = json.load(fh)
        self.assertEqual(list(jsonschema.Draft202012Validator(schema).iter_errors(run)), [])
        ct.read_run(path)
        with open(os.path.join(ROOT, "CheckThat", "Model", "Run.lua"), encoding="utf-8") as fh:
            rev = int(re.search(r"Run\.MAJOR, Run\.FORMAT_REV = \d+, (\d+)", fh.read()).group(1))
        self.assertEqual((run["ct"], run["formatRev"]), (1, rev)); self.assertEqual(run["steps"]["a"]["attempts"][0]["formatRev"], rev)   # stamped by the addon
        outs = run["steps"]["a"]["attempts"][0]["outcomes"]
        self.assertEqual((outs[0]["rule"], outs[0]["hits"][0]["line"]), ('absent: contains "boom"', "boom here"))
        self.assertEqual((outs[1]["stoppedAt"], outs[1]["matched"]), (2, 1)); self.assertEqual(outs[2]["observed"], "2")
        text = ct.report_text({"R": run})
        self.assertIn('check 1 (required, fail): absent: contains "boom"', text); self.assertIn("stopped at item 2", text)

    def test_a_newer_major_is_refused_before_anything_reads_its_shape_and_the_reason_is_said(self):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        p = os.path.join(d, "r1.json")
        with open(p, "w") as fh:
            json.dump({"ct": 2, "steps": "a newer shape", "formatRev": 9}, fh)
        with self.assertRaises(ValueError) as cm:
            ct.read_run(p)
        self.assertIn("format 2 is newer than this tool reads (1)", str(cm.exception))
        with self.assertRaises(ValueError):
            ct.write_revision(d, {"ct": 2, "runId": "F-1", "revision": 1, "steps": {}})
        with open(p, "w") as fh:
            json.dump({"ct": 1, "formatRev": 99, "writerVersion": "9.9.9", "steps": {}, "somethingNew": [1]}, fh)
        self.assertEqual(ct.read_run(p)["formatRev"], 99)   # a higher revision is only more optional keys: read it

    def test_status_and_report_say_a_newer_revision_was_skipped_and_strict_fails(self):
        d = self.dest_with(self.run_with(self.steps()))
        with open(os.path.join(d, "runs", "R-1", "r3.json"), "w") as fh:
            json.dump({"ct": 2, "steps": {}}, fh)
        problems = ct.status_data(d)[1]
        self.assertTrue(any("r3.json is unreadable (format 2 is newer than this tool reads (1)" in p for p in problems), problems)
        code, out, err = self.cli("report", "--dest", d, "--format", "json")
        self.assertEqual(code, 0); self.assertIn("r3.json is unreadable (format 2 is newer", err); self.assertIn("shows an older revision", err)
        code, out, err = self.cli("report", "--dest", d, "--format", "json", "--strict")
        self.assertEqual(code, 1); self.assertIn("1 run(s) have a revision that could not be read", err)

    def test_collect_names_a_run_a_newer_checkthat_saved_and_stores_nothing_of_it(self):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        sv = os.path.join(d, "src", "Account", "A", "SavedVariables"); os.makedirs(sv)
        with open(os.path.join(sv, "CheckThat.lua"), "w") as fh:
            fh.write('CheckThatDB = {["global"] = {["runs"] = {}, ["future"] = {["F-1"] = {["ct"] = 2, ["runId"] = "F-1", ["revision"] = 4, ["steps"] = {}}}}}\n')
        dest = os.path.join(d, "dest")
        ct.cmd_collect(type("A", (), {"src": os.path.join(d, "src"), "dest": dest, "shots": None}))
        self.assertEqual(ct.latest_runs(dest), {})
        rows, problems, _ = ct.status_data(dest)
        self.assertTrue(any("F-1" in p and "format 2 is newer" in p for p in problems), problems)

    def test_the_stamps_are_in_json_status_and_schema(self):
        import jsonschema
        runs = self.run_with(self.steps(), formatRev=1, writerVersion="0.15.0")
        m = json.loads(ct.report_json(runs))["runs"][0]
        self.assertEqual((m["formatRev"], m["writerVersion"]), (1, "0.15.0"))
        d = self.dest_with(runs)
        row = ct.status_data(d)[0][0]
        self.assertEqual((row["formatRev"], row["writerVersion"]), (1, "0.15.0"))
        with open(os.path.join(ROOT, "schema", "run-results.schema.json")) as fh:
            schema = json.load(fh)
        ok = lambda run: not list(jsonschema.Draft202012Validator(schema).iter_errors(run))
        steps = {"a": {"attempts": [{"n": 1, "formatRev": 1}]}}
        self.assertTrue(ok({"ct": 1, "formatRev": 3, "writerVersion": "1.2.3", "steps": steps}))
        self.assertTrue(ok({"steps": steps}), "an older run has no stamp")
        for bad in ({"ct": 2}, {"formatRev": 0}, {"formatRev": "1"}, {"writerVersion": 3}, {"targetVersion": 3}, {"targetVersion": ""}):
            self.assertFalse(ok(dict({"steps": steps}, **bad)), bad)
        self.assertFalse(ok({"steps": {"a": {"attempts": [{"n": 1, "formatRev": 0}]}}}))

    def test_the_results_format_page_matches_the_code(self):
        with open(os.path.join(ROOT, "CheckThat", "Model", "Run.lua"), encoding="utf-8") as fh:
            major, rev = re.search(r"Run\.MAJOR, Run\.FORMAT_REV = (\d+), (\d+)", fh.read()).groups()
        with open(os.path.join(ROOT, "docs", "results-format.md"), encoding="utf-8") as fh:
            page = fh.read()
        self.assertIn("Current: **ct %s, formatRev %s.**" % (major, rev), page)
        self.assertTrue(re.search(r"^\| %s \| (\d+\.\d+\.\d+) \|" % rev, page, re.M), "the revision table has a row for the current formatRev")
        self.assertEqual(int(major), ct.SUPPORTED_MAJOR, "ct.py reads the major the addon writes")
        with open(os.path.join(ROOT, "CheckThat", "CheckThat_Vanilla.toc"), encoding="utf-8") as fh:
            version = re.search(r"^## Version:\s*(\S+)", fh.read(), re.M).group(1)
        row = re.search(r"^\| %s \| (\d+\.\d+\.\d+) \|" % rev, page, re.M).group(1)
        self.assertLessEqual(tuple(map(int, row.split("."))), tuple(map(int, version.split("."))), "a revision cannot be newer than the addon")

    def test_ct_must_be_a_whole_number_from_one_and_a_stored_newer_revision_is_kept_not_crashed_on(self):
        for good in ({}, {"ct": 1}, {"ct": 1.0}):
            ct.check_major(good)
        for bad in (2, 2.0, "2", "1", True, 1.5, 0, -1, None, [], float("nan"), float("inf")):
            with self.assertRaises(ct.MajorError, msg=repr(bad)):
                ct.check_major({"ct": bad})
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        os.makedirs(os.path.join(d, "runs", "R-1"))
        stored = os.path.join(d, "runs", "R-1", "r1.json")
        with open(stored, "w") as fh:
            json.dump({"ct": 2, "steps": "future"}, fh)
        with self.assertRaises(ct.MajorError) as cm:
            ct.write_revision(d, {"runId": "R-1", "revision": 1, "steps": {}})
        self.assertIn("the stored r1.json is kept as it is", str(cm.exception))
        with open(stored) as fh:
            self.assertEqual(json.load(fh), {"ct": 2, "steps": "future"})

    def collect_sv(self, body):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        sv = os.path.join(d, "src", "Account", "A", "SavedVariables"); os.makedirs(sv)
        with open(os.path.join(sv, "CheckThat.lua"), "w") as fh:
            fh.write(body)
        return d, type("A", (), {"src": os.path.join(d, "src"), "dest": os.path.join(d, "dest"), "shots": None})

    def test_conflicting_import_is_visible_to_release_checks(self):
        run = dict(self.run_with({"a": {"verdict": "pass"}})["R-1"], kind="results", runId="R-1")
        d = self.dest_with({"R-1": run})
        other = ct.encode(dict(run, steps={"a": {"verdict": "fail"}}))
        self.assertEqual(self.cli("import-results", other, "--dest", d)[0], 1)
        self.assertEqual(ct.latest_runs(d)["R-1"]["steps"]["a"]["verdict"], "pass")
        self.assertTrue(any("different content" in p for p in ct.status_data(d)[1]))
        ct.note_problem(d, "run R-1 revision 2 already stored with different content; kept the first")
        ct.note_problem(d, "unrelated historical warning")
        self.assertEqual(ct.revision_conflicts(d), 1)

    def test_damaged_refusals_cannot_erase_or_certify_an_older_pass(self):
        d = self.dest_with(self.run_with({"a": {"verdict": "pass"}}))
        path = Path(d) / "refused.json"
        for raw in ('{', '[]', '{"R-1":null}', '{"R-1":{}}'):
            with self.subTest(raw=raw):
                path.write_text(raw)
                skipped = []
                self.assertIn("R-1", ct.latest_runs(d, skipped))
                self.assertEqual(len(skipped), 1)
                self.assertTrue(any("refused.json" in p for p in ct.status_data(d)[1]))
                self.assertEqual(self.cli("report", "--dest", d, "--format", "json", "--strict")[0], 1)
                self.assertEqual(self.cli("collect", "--src", d, "--dest", d)[0], 1)
                self.assertEqual(path.read_text(), raw)

    def test_latest_refusal_survives_an_older_copy_and_interrupted_write(self):
        with tempfile.TemporaryDirectory() as d:
            ct.set_refused(d, "R-1", 9, "new")
            ct.set_refused(d, "R-1", 3, "old")
            ct.clear_refused(d, "R-1", 4)
            self.assertEqual(ct.load_refused(d)["R-1"]["revision"], 9)
            with unittest.mock.patch.object(os, "replace", side_effect=OSError("interrupted")), self.assertRaises(OSError):
                ct.clear_refused(d, "R-1", 9)
            self.assertEqual(ct.load_refused(d)["R-1"]["revision"], 9)
            self.assertEqual(os.listdir(d), ["refused.json"])

    def test_a_run_set_aside_does_not_mask_a_readable_run_with_the_same_id_and_strict_stays_failed_until_it_is_stored(self):
        d, args = self.collect_sv('CheckThatDB = {["global"] = {["runs"] = {["R-1"] = {["ct"] = 1, ["runId"] = "R-1", ["revision"] = 3, ["steps"] = {["a"] = {["verdict"] = "pass", ["attempts"] = {}}}, ["order"] = {"a"}}}, '
                                  '["future"] = {["R-1"] = {["ct"] = 2, ["runId"] = "R-1", ["revision"] = 9, ["steps"] = {}}}}}\n')
        ct.cmd_collect(args)
        runs = ct.latest_runs(args.dest)
        self.assertEqual(runs["R-1"]["revision"], 3)   # the readable one is stored, not masked
        self.assertIn("R-1", ct.load_refused(args.dest))
        code, out, err = self.cli("report", "--dest", args.dest, "--format", "json", "--strict")
        self.assertEqual(code, 1); self.assertIn("1 run(s) have a revision that could not be read", err)
        sv = os.path.join(d, "src", "Account", "A", "SavedVariables", "CheckThat.lua")
        with open(sv, "w") as fh:   # the next collect: the run is readable now (the addon moved it back)
            fh.write('CheckThatDB = {["global"] = {["runs"] = {["R-1"] = {["ct"] = 1, ["runId"] = "R-1", ["revision"] = 9, ["steps"] = {["a"] = {["verdict"] = "pass", ["attempts"] = {}}}, ["order"] = {"a"}}}}}\n')
        ct.cmd_collect(args)
        self.assertEqual(ct.load_refused(args.dest), {})
        self.assertEqual(self.cli("report", "--dest", args.dest, "--format", "json", "--strict")[0], 0)

    def test_a_readable_copy_in_another_account_does_not_clear_a_refusal_of_the_same_run(self):
        d, args = self.collect_sv('CheckThatDB = {["global"] = {["runs"] = {}, ["future"] = {["R-1"] = {["ct"] = 2, ["runId"] = "R-1", ["revision"] = 9, ["steps"] = {}}}}}\n')
        b = os.path.join(d, "src", "Account", "B", "SavedVariables"); os.makedirs(b)
        with open(os.path.join(b, "CheckThat.lua"), "w") as fh:
            fh.write('CheckThatDB = {["global"] = {["runs"] = {["R-1"] = {["ct"] = 1, ["runId"] = "R-1", ["revision"] = 4, ["steps"] = {}, ["order"] = {}}}}}\n')
        ct.cmd_collect(args)
        self.assertEqual(ct.latest_runs(args.dest)["R-1"]["revision"], 4)
        self.assertIn("R-1", ct.load_refused(args.dest), "the other account's run is not the one that was refused")

    def test_a_ct_with_a_fraction_is_refused(self):
        with self.assertRaises(ct.MajorError):
            ct.check_major({"ct": 1.5})

    def test_report_says_when_a_refused_run_is_not_in_the_report_at_all(self):
        d = self.dest_with(self.run_with(self.steps()))
        ct.set_refused(d, "Other-9", 2, "format 2 is newer than this tool reads (1)")
        code, out, err = self.cli("report", "--dest", d, "--format", "json")
        self.assertIn("run Other-9: the collected copy is unreadable (format 2 is newer", err); self.assertIn("the run is not in this report", err)
        self.assertTrue(any("Other-9" in p and "not stored" in p for p in ct.status_data(d)[1]))

    def test_import_checks_the_major_before_the_kind(self):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        s = ct.encode({"ct": 2, "kind": "renamed", "runId": "F-1", "revision": 1})
        code, out, err = self.cli("import-results", s, "--dest", d)
        self.assertEqual(code, 1); self.assertIn("format 2 is newer than this tool reads", err); self.assertNotIn("not a results string", err)

    def test_collect_keeps_the_error_lines_and_stacks(self):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        sv = os.path.join(d, "src", "Account", "A", "SavedVariables"); os.makedirs(sv)
        with open(os.path.join(sv, "CheckThat.lua"), "w") as fh:
            fh.write('CheckThatDB = {["global"] = {["errors"] = {"7.001 [K] e"}, ["errorStacks"] = {"7.001 s1 / s2"}, ["runs"] = {}}}\n')
        dest = os.path.join(d, "dest")
        ct.cmd_collect(type("A", (), {"src": os.path.join(d, "src"), "dest": dest, "shots": None}))
        self.assertEqual(ct.load_errors(dest), ({"7.001": "[K] e"}, {"7.001": "s1 / s2"}))


class CompareRuns(unittest.TestCase):
    """ct.py diff and trend, on made-up runs."""
    def st(self, verdict, result=None):
        at = {"n": 1, "verdict": verdict}
        if result:
            at["outcomes"] = [{"result": result, "why": "w"}]
        return {"verdict": verdict, "attempts": [at] if verdict not in ("pending", "skip", "deselected", "inapplicable") else []}

    def mk(self, steps, digest="d1", started=100, ended=True, **extra):
        return {"planTitle": "P", "addon": "KeepThat", "revision": 1, "client": "classic-era", "build": "1", "character": "X", "planDigest": digest,
                "started": started, "order": [s for s in steps if steps[s]["verdict"] not in ("deselected", "inapplicable")], "steps": steps,
                **({"endedAt": started + 50} if ended else {}), **extra}

    def dest(self, runs, store=None):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        for rid, r in runs.items():
            ct.write_revision(d, {**r, "runId": rid})
        if store is not None:
            import verify_fixture
            os.makedirs(os.path.join(d, "sv"))
            with open(os.path.join(d, "sv", "CheckThat-abc.lua"), "w") as f:
                f.write("CheckThatDB = %s\n" % verify_fixture.lua({"planStore": store}))
        return d

    def test_plan_store_reads_a_collected_file_name_and_the_global_table(self):
        import verify_fixture
        d = self.dest({}); os.makedirs(os.path.join(d, "sv"))
        with open(os.path.join(d, "sv", "Account__A__SavedVariables__CheckThat.1234567890.lua"), "w") as f:
            f.write("CheckThatDB = %s\n" % verify_fixture.lua({"global": {"planStore": {"dig": {"sections": []}}}}))
        self.assertIn("dig", ct.plan_store(d))

    def test_a_partial_revision_file_is_replaced_and_navigation_is_not_a_conflict(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        run = {"runId": "R-1", "revision": 3, "ct": 1, "steps": {}, "current": 2}
        self.assertEqual(ct.write_revision(d, run), "new")
        self.assertEqual(ct.write_revision(d, dict(run, current=5)), "same", "browsing does not change a revision")
        rj = os.path.join(d, "runs", "R-1", "r3.json")
        with open(rj, "w") as f: f.write('{"runId": "R-1", "rev')
        self.assertEqual(ct.write_revision(d, run), "new", "a damaged file is kept aside and the revision stored again")
        self.assertTrue(os.path.exists(rj + ".damaged"))
        self.assertEqual([n for n in os.listdir(os.path.dirname(rj)) if n.endswith(".tmp")], [])

    def cli(self, *argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = ct.main(list(argv))
        return code, out.getvalue(), err.getvalue()

    def diff(self, a, b, *extra, store=None):
        d = self.dest({"A-1": a, "B-1": b}, store)
        code, out, err = self.cli("diff", "A-1", "B-1", "--dest", d, "--format", "json", *extra)
        got = json.loads(out) if out.strip() else None
        if got is not None:
            self.assertEqual(got.pop("format"), ct.JSON_FORMAT, "every JSON output names its format (#251)")
        return code, got, err

    def labels(self, data):
        return {r["id"]: r["label"] for r in data["steps"]}

    def test_each_change_gets_its_label(self):
        a = self.mk({"s1": self.st("pass"), "s2": self.st("fail"), "s3": self.st("pass"), "s4": self.st("fail"), "s5": self.st("pass"), "s6": self.st("pass")})
        b = self.mk({"s1": self.st("fail"), "s2": self.st("pass"), "s3": self.st("unverified"), "s4": self.st("fail"), "s5": self.st("pass"), "s6": self.st("skip")})
        code, d, _ = self.diff(a, b)
        self.assertEqual(code, 0)
        self.assertEqual(self.labels(d), {"s1": "regressed", "s2": "fixed", "s3": "newly-unverified", "s4": "still-failing", "s5": "unchanged", "s6": "not-comparable"})
        self.assertFalse(d["planChanged"])

    def test_the_header_names_the_version_of_the_tested_addon(self):
        a = self.mk({"s1": self.st("pass")}, targetVersion="1.2.0")
        b = self.mk({"s1": self.st("fail")})
        d = self.diff(a, b)[1]
        self.assertEqual((d["a"]["targetVersion"], d["b"]["targetVersion"]), ("1.2.0", None))
        text = ct.diff_text(d)
        self.assertIn("tested addon 1.2.0", text)
        self.assertIn("tested addon ?", text, "a run that did not record it says so, it does not guess")

    def test_trend_names_columns_by_the_version_of_the_tested_addon(self):
        runs = {"R-%d" % i: self.mk({"s1": self.st(v)}, started=i, targetVersion=tv) for i, v, tv in ((1, "pass", "1.0.0"), (2, "fail", "1.1.0"), (3, "pass", None))}
        runs["R-3"].pop("targetVersion")
        d = self.dest(runs)
        t = json.loads(self.cli("trend", "--dest", d, "--format", "json", "--by", "target")[1])
        self.assertEqual(t["format"], ct.JSON_FORMAT)
        self.assertEqual([r["label"] for r in t["groups"][0]["runs"]], ["1.0.0", "1.1.0", None])
        self.assertIn("R-2  1.1.0", self.cli("trend", "--dest", d, "--by", "target")[1])
        self.assertEqual(json.loads(self.cli("trend", "--dest", d, "--format", "json", "--by", "version")[1])["groups"][0]["runs"][1]["label"], None,
                         "version is still the CheckThat version")

    def test_a_pass_with_contradicting_evidence_counts_as_fail(self):
        a = self.mk({"s1": self.st("pass", "pass")})
        b = self.mk({"s1": self.st("pass", "fail")})
        self.assertEqual(self.labels(self.diff(a, b)[1]), {"s1": "regressed"})

    def test_pending_and_not_for_this_client_are_not_comparable(self):
        a = self.mk({"s1": self.st("pass"), "s2": self.st("pass")})
        b = self.mk({"s1": self.st("pending"), "s2": self.st("inapplicable")})
        d = self.diff(a, b)[1]
        self.assertEqual(self.labels(d), {"s1": "not-comparable", "s2": "not-comparable"})
        self.assertEqual(d["counts"], {"not-comparable": 2})

    def test_other_digests_show_added_removed_and_plan_changed(self):
        a = self.mk({"s1": self.st("pass"), "gone": self.st("pass")})
        b = self.mk({"s1": self.st("fail"), "new": self.st("pass")}, digest="d2")
        plan = lambda *ids: {"sections": [{"steps": [{"id": i, "title": i} for i in ids]}]}
        code, d, err = self.diff(a, b, store={"d1": plan("s1", "gone"), "d2": plan("s1", "new")})
        self.assertTrue(d["planChanged"])
        self.assertEqual(self.labels(d), {"s1": "regressed", "gone": "removed", "new": "added"})
        self.assertIn("plan changed", self.cli("diff", "A-1", "B-1", "--dest", self.dest({"A-1": a, "B-1": b}))[1])

    def test_a_step_that_only_changed_its_id_is_called_renamed(self):
        a = self.mk({"s1.1": self.st("pass"), "s2": self.st("pass")})
        b = self.mk({"s1.2": self.st("pass"), "s2": self.st("pass")}, digest="d2")
        p1 = {"sections": [{"steps": [{"id": "s1.1", "expect": "same"}, {"id": "s2", "expect": "x"}]}]}
        p2 = {"sections": [{"steps": [{"id": "s1.2", "expect": "same"}, {"id": "s2", "expect": "x"}]}]}
        d = self.diff(a, b, store={"d1": p1, "d2": p2})[1]
        rows = {r["id"]: r for r in d["steps"]}
        self.assertEqual(rows["s1.1"]["reason"], "renamed to s1.2")
        self.assertEqual(rows["s1.2"]["reason"], "renamed from s1.1")
        self.assertTrue(any("history is split" in w for w in d["warnings"]))
        p2["sections"][0]["steps"][0]["expect"] = "different"
        d = self.diff(a, b, store={"d1": p1, "d2": p2})[1]
        self.assertEqual(d["warnings"], [], "a step with new text is a new step, not a rename")

    def test_identical_steps_are_not_guessed_to_be_renames(self):
        a = self.mk({"old": self.st("pass")}); b = self.mk({"n1": self.st("pass"), "n2": self.st("pass")}, digest="d2")
        p1 = {"sections": [{"steps": [{"id": "old", "expect": "same"}]}]}
        p2 = {"sections": [{"steps": [{"id": "n1", "expect": "same"}, {"id": "n2", "expect": "same"}]}]}
        d = self.diff(a, b, store={"d1": p1, "d2": p2})[1]
        self.assertEqual(d["warnings"], [])

    def test_a_changed_step_is_not_comparable_and_a_missing_plan_is_never_guessed(self):
        a = self.mk({"s1": self.st("pass"), "s2": self.st("pass")})
        b = self.mk({"s1": self.st("fail"), "s2": self.st("fail")}, digest="d2")
        p1 = {"sections": [{"steps": [{"id": "s1", "expect": "old"}, {"id": "s2", "expect": "x"}]}]}
        p2 = {"sections": [{"steps": [{"id": "s1", "expect": "new"}, {"id": "s2", "expect": "x"}]}]}
        d = self.diff(a, b, store={"d1": p1, "d2": p2})[1]
        self.assertEqual(self.labels(d), {"s1": "not-comparable", "s2": "regressed"})
        code, d, err = self.diff(a, b)
        self.assertEqual(self.labels(d), {"s1": "not-comparable", "s2": "not-comparable"})
        self.assertIn("no stored plan for digest d1, d2", err)

    def test_strict_exits_1_on_a_regression_0_otherwise_and_2_for_an_unknown_run(self):
        good = self.mk({"s1": self.st("pass")}); bad = self.mk({"s1": self.st("fail")})
        self.assertEqual(self.diff(good, bad, "--strict")[0], 1)
        self.assertEqual(self.diff(bad, good, "--strict")[0], 0)
        self.assertEqual(self.diff(good, bad)[0], 0)
        d = self.dest({"A-1": good})
        code, _, err = self.cli("diff", "A-1", "nope", "--dest", d, "--strict")
        self.assertEqual(code, 2)
        self.assertIn("no run 'nope'", err)

    def test_an_unfinished_run_needs_include_open(self):
        a = self.mk({"s1": self.st("pass")}); b = self.mk({"s1": self.st("fail")}, ended=False)
        self.assertEqual(self.diff(a, b)[0], 0)
        b = self.mk({"s1": self.st("pending")}, ended=False)
        code, d, err = self.diff(a, b)
        self.assertEqual(code, 2)
        self.assertIn("not finished", err)
        self.assertEqual(self.diff(a, b, "--include-open")[0], 0)

    def test_a_newer_format_run_is_refused_and_named(self):
        good = self.mk({"s1": self.st("pass")})
        d = self.dest({"A-1": good, "B-1": good})
        ct.set_refused(d, "C-1", 3, "format 2 is newer than this tool reads (1)")
        code, _, err = self.cli("diff", "A-1", "C-1", "--dest", d)
        self.assertEqual(code, 2)
        self.assertIn("C-1 was left out: format 2 is newer", err)
        code, out, err = self.cli("trend", "--dest", d)
        self.assertEqual(code, 0)
        self.assertIn("left out: C-1", err)
        self.assertEqual(len(json.loads(self.cli("trend", "--dest", d, "--format", "json")[1])["groups"][0]["runs"]), 2)

    def test_trend_marks_flaky_steps_and_skips_open_runs(self):
        runs = {"R-%d" % i: self.mk({"s1": self.st(v), "s2": self.st("pass")}, started=100 * i, ended=i != 4) for i, v in ((1, "pass"), (2, "fail"), (3, "pass"), (4, "fail"))}
        runs["R-4"]["steps"]["s2"] = self.st("pending")
        runs["R-3"].pop("endedAt")
        d = self.dest(runs)
        code, out, err = self.cli("trend", "--dest", d, "--format", "json", "--by", "build")
        t = json.loads(out)
        g = t["groups"][0]
        self.assertEqual([r["runId"] for r in g["runs"]], ["R-1", "R-2", "R-3"])
        self.assertEqual({s["id"]: (s["cells"], s["flaky"]) for s in g["steps"]}, {"s1": (["P", "F", "P"], True), "s2": (["P", "P", "P"], False)})
        self.assertEqual(g["runs"][0]["label"], "1")
        text = self.cli("trend", "--dest", d, "--include-open", "--last", "2")[1]
        self.assertIn("R-4  (open)", text)
        self.assertNotIn("R-2", text)
        self.assertEqual(self.cli("trend", "--dest", d, "--addon", "Other")[0], 2)

    def test_trend_marks_a_changed_step_and_warns_when_the_plan_is_not_stored(self):
        runs = {"R-1": self.mk({"s1": self.st("pass"), "s2": self.st("pass")}, started=1),
                "R-2": self.mk({"s1": self.st("pass"), "s2": self.st("fail")}, digest="d2", started=2)}
        p1 = {"sections": [{"steps": [{"id": "s1", "expect": "old"}, {"id": "s2", "expect": "x"}]}]}
        p2 = {"sections": [{"steps": [{"id": "s1", "expect": "new"}, {"id": "s2", "expect": "x"}]}]}
        t = json.loads(self.cli("trend", "--dest", self.dest(runs, {"d1": p1, "d2": p2}), "--format", "json")[1])
        self.assertEqual({s["id"]: s["cells"] for s in t["groups"][0]["steps"]}, {"s1": ["~", "P"], "s2": ["P", "F"]})
        self.assertFalse(t["groups"][0]["steps"][0]["flaky"])
        code, out, err = self.cli("trend", "--dest", self.dest(runs), "--format", "json")
        self.assertEqual({s["id"]: s["cells"] for s in json.loads(out)["groups"][0]["steps"]}, {"s1": ["?", "P"], "s2": ["?", "F"]})
        self.assertIn("no stored plan for digest d1, d2", err)


class Coverage(unittest.TestCase):
    """ct.py coverage and the covers field, on the fixture addon in tests/fixtures/coverage."""
    FX = os.path.join(ROOT, "tests", "fixtures", "coverage")
    SRC = os.path.join(FX, "addon")

    def plan(self, *steps, covers=None):
        p = good()
        p["sections"] = [{"id": "s", "title": "S", "steps": [
            {"id": sid, "title": sid, "action": act, "expect": "e", "verify": ["player"] if not asr else ["assertions"],
             **({"assertions": asr} if asr else {})} for sid, act, asr in steps]}]
        if covers:
            p["sections"][0]["covers"] = covers
        return p

    def fact(self, key):
        return [{"kind": "fact", "source": "debug", "addon": "KeepThat", "key": key, "op": "exists"}]

    def cov(self, *plans, extra=()):
        dirs = []
        for i, p in enumerate(plans):
            f = tempfile.NamedTemporaryFile("w", suffix=".yaml", delete=False); dirs.append(f.name); self.addCleanup(os.unlink, f.name)
            import yaml
            yaml.safe_dump(p, f); f.close()
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = ct.main(["coverage", *dirs, "--addon-src", self.SRC, "--format", "json", *extra])
        d = json.loads(out.getvalue()) if out.getvalue().strip() else None
        if d is not None:
            self.assertEqual(d.pop("format"), ct.JSON_FORMAT, "every JSON output names its format (#251)")
        return code, d, err.getvalue()

    def by(self, d, kind):
        return {i["name"]: i for i in d[kind]}

    def test_two_of_three_subcommands_used_one_unused(self):
        p = self.plan(("c1", {"kind": "manual", "text": "Type |cff99ccff/kt alpha|r.", "commands": ["/kt alpha"]}, None),
                      ("c2", {"kind": "copy-slash", "text": "/kt beta 5"}, None))
        code, d, _ = self.cov(p)
        self.assertEqual(code, 0)
        c = self.by(d, "commands")
        self.assertEqual({k: v["steps"] for k, v in c.items()}, {"alpha": ["c1"], "beta": ["c2"], "gamma": []})

    def test_a_setting_used_only_by_a_fact_check_counts_as_covered(self):
        p = self.plan(("f1", {"kind": "manual", "text": "Look."}, self.fact("settings.size")),
                      ("f2", {"kind": "manual", "text": "Type /kt verbose."}, None))
        s = self.by(self.cov(p)[1], "settings")
        self.assertEqual({k: v["steps"] for k, v in s.items()}, {"verbose": ["f2"], "size": ["f1"], "quiet": []})

    def registry_addon(self, register=True):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        libs = os.path.join(ROOT, "CheckThat", "Libs")
        for src, dst in (("LibStub", "LibStub"), ("CallbackHandler-1.0", "CallbackHandler-1.0"), (os.path.join("AceConfig-3.0", "AceConfigRegistry-3.0"), "AceConfigRegistry-3.0")):
            shutil.copytree(os.path.join(libs, src), os.path.join(d, "Libs", dst))
        with open(os.path.join(d, "Reg.toc"), "w") as f:
            f.write("## Interface: 11509\n## Title: Reg\nLibs\\LibStub\\LibStub.lua\nLibs\\CallbackHandler-1.0\\CallbackHandler-1.0.lua\n"
                    "Libs\\AceConfigRegistry-3.0\\AceConfigRegistry-3.0.lua\nReg.lua\nSlash.lua\n")
        with open(os.path.join(d, "Reg.lua"), "w") as f:
            f.write('local opts = { type = "group", name = "Reg", args = {\n locked = { type = "toggle", name = "Locked" },\n'
                    ' look = { type = "group", name = "Look", args = { scale = { type = "range", name = "Scale" }, hdr = { type = "header", name = "H" }, go = { type = "execute", name = "Go" } } } } }\n'
                    + ('LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable("Reg", opts)\n' if register else ""))
        with open(os.path.join(d, "Slash.lua"), "w") as f:
            f.write('local function h(msg) local cmd = msg\n if cmd == "go" then end end\n')
        return d

    def cov_in(self, src, *plans, **kw):
        return ct.coverage_data(list(plans), src, **kw)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_harness_reads_the_registered_options_tables_and_keeps_the_source_as_fallback(self):
        p = self.plan(("c1", {"kind": "manual", "text": "Type /kt go and set scale."}, None))
        d = self.registry_addon()
        got = self.cov_in(d, p, harness=True)
        self.assertEqual([s["name"] for s in got["settings"]], ["locked", "scale"], "group, header and execute nodes are not settings")
        self.assertEqual(got["settingsSource"], "registry (1 table, Reg.toc) and the source")
        self.assertIn("settings read from: registry (1 table, Reg.toc) and the source", ct.coverage_text(got))
        self.assertEqual({s["name"]: s["steps"] for s in got["settings"]}["scale"], ["c1"], "a plan step still covers a registry key")
        empty = self.cov_in(self.registry_addon(register=False), p, harness=True)
        self.assertEqual(empty["settingsSource"], "source (the options registry was empty after Reg.toc loaded)")
        self.assertEqual(empty["settings"], self.cov_in(self.registry_addon(register=False), p)["settings"], "the fallback is the regex result")

    def test_harness_falls_back_to_the_source_with_a_reason_when_it_cannot_run(self):
        p = self.plan(("c1", {"kind": "manual", "text": "t"}, None))
        none = self.cov_in(self.SRC, p, harness=True)
        self.assertEqual(none["settingsSource"], "source (the addon folder has no TOC)", "an addon folder with no TOC falls back")
        self.assertEqual(none["settings"], self.cov_in(self.SRC, p)["settings"])
        real = ct.run_luajit
        def missing(*a, **k): raise ValueError("this command needs luajit, which is not installed")
        ct.run_luajit = missing
        self.addCleanup(lambda: setattr(ct, "run_luajit", real))
        got = self.cov_in(self.registry_addon(), p, harness=True)
        self.assertEqual(got["settingsSource"], "source (this command needs luajit, which is not installed)")

    def test_without_harness_the_output_keeps_its_old_shape(self):
        got = self.cov_in(self.registry_addon(), self.plan(("c1", {"kind": "manual", "text": "t"}, None)))
        self.assertNotIn("settingsSource", got)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_harness_on_the_real_addon_finds_its_registered_settings(self):
        p = self.plan(("c1", {"kind": "manual", "text": "t"}, None))
        got = self.cov_in(os.path.join(ROOT, "CheckThat"), p, harness=True)
        names = {s["name"] for s in got["settings"]}
        self.assertTrue({"card.scale", "debug"} <= names, sorted(names)[:10])
        self.assertTrue(got["settingsSource"].startswith("registry"))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_the_registry_adds_to_the_source_scan_and_a_broken_load_says_why(self):
        p = self.plan(("c1", {"kind": "manual", "text": "t"}, None))
        d = self.registry_addon()
        with open(os.path.join(d, "Slash.lua"), "a") as f:
            f.write('local t = { fromsource = { type = "toggle", name = "S" } }\n')
        got = self.cov_in(d, p, harness=True)
        self.assertEqual([s["name"] for s in got["settings"]], ["fromsource", "locked", "scale"], "the source scan still adds what it finds")
        with open(os.path.join(d, "Reg.lua"), "w") as f: f.write('error("boom at load")\n')
        bad = self.cov_in(d, p, harness=True)
        self.assertTrue(bad["settingsSource"].startswith("source (loading Reg.toc failed"), bad["settingsSource"])

    def test_unit_test_markers_count_toward_requirements(self):
        p = self.plan(("r1", {"kind": "manual", "text": "t"}, None), covers=["Second thing works"])
        code, d, _ = self.cov(p)
        self.assertEqual(code, 0)
        r = self.by(d, "requirements")
        self.assertEqual(r["First thing works"]["tests"], ["test_cap.lua:1"])
        self.assertEqual(r["Second thing works"]["tests"], ["test_cap.lua:3"]); self.assertEqual(r["Second thing works"]["steps"], ["r1"])
        self.assertEqual(r["Third thing works"]["tests"], [], "a marker under fixtures is not read")
        self.assertEqual(d["testCounts"], {"tests": 2, "plans": 1, "both": 1, "neither": 1, "total": 3})
        self.assertEqual(d["testAndPlan"], ["Second thing works"])
        self.assertEqual(d["unknownTests"], ["Not a requirement"])

    def test_an_explicit_tests_folder_that_is_missing_is_an_error(self):
        f = tempfile.NamedTemporaryFile("w", suffix=".yaml", delete=False); self.addCleanup(os.unlink, f.name)
        import yaml
        yaml.safe_dump(self.plan(("r1", {"kind": "manual", "text": "t"}, None)), f); f.close()
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(ct.main(["coverage", f.name, "--addon-src", self.SRC, "--tests", os.path.join(self.FX, "nope")]), 2)
        self.assertIn("is not a folder", err.getvalue())
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(ct.main(["coverage", f.name, "--addon-src", self.SRC, "--specs", os.path.join(self.FX, "nope"), "--tests", os.path.join(self.FX, "tests")]), 2)
        self.assertIn("needs the addon's openspec specs", err.getvalue())

    def test_without_a_tests_folder_the_output_has_no_test_keys(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        shutil.copytree(self.SRC, os.path.join(d, "addon")); shutil.copytree(os.path.join(self.FX, "openspec"), os.path.join(d, "openspec"))
        f = tempfile.NamedTemporaryFile("w", suffix=".yaml", delete=False); self.addCleanup(os.unlink, f.name)
        import yaml
        yaml.safe_dump(self.plan(("r1", {"kind": "manual", "text": "t"}, None)), f); f.close()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(ct.main(["coverage", f.name, "--addon-src", os.path.join(d, "addon"), "--format", "json"]), 0)
        j = json.loads(out.getvalue())
        self.assertNotIn("testCounts", j); self.assertTrue(all("tests" not in r for r in j["requirements"]))

    def test_the_text_report_shows_test_coverage_and_overlap(self):
        p = self.plan(("r1", {"kind": "manual", "text": "t"}, None), covers=["Second thing works"])
        f = tempfile.NamedTemporaryFile("w", suffix=".yaml", delete=False); self.addCleanup(os.unlink, f.name)
        import yaml
        yaml.safe_dump(p, f); f.close()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            ct.main(["coverage", f.name, "--addon-src", self.SRC])
        t = out.getvalue()
        self.assertIn("by unit tests 2, by plans 1, by both 1, by neither 1 (of 3)", t)
        self.assertIn("in both, a plan step may repeat a unit test: Second thing works", t)
        self.assertIn("unknown requirement named by a test: Not a requirement", t)
        self.assertIn("tests    First thing works  test_cap.lua:1", t)

    def test_a_plain_word_in_prose_is_not_a_command(self):
        p = self.plan(("t1", {"kind": "manual", "text": "The size is large and verbose, and alpha is a letter."}, None))
        d = self.cov(p)[1]
        self.assertTrue(all(not i["steps"] for i in d["commands"] + d["settings"]))

    def test_subcommands_come_from_every_lua_file_the_toc_lists_through_embeds_xml(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        def put(name, text):
            p = os.path.join(d, name); os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "w") as f: f.write(text)
        put("Mock.toc", "## Title: Mock\n# Comment.lua\nembeds.xml\nCommands.lua\nCore\\Dispatch.lua\n")
        put("embeds.xml", '<Ui><!-- <Script file="Skipped.lua"/> --><Include file="More\\more.xml"/></Ui>')
        put("More/more.xml", '<Ui><Script file="Deep.lua"/></Ui>')
        put("Commands.lua", 'if cmd == "get" then end\n')
        put("Core/Dispatch.lua", 'elseif cmd == "put" then end\n')
        put("More/Deep.lua", 'elseif cmd == "deep" then end\n')
        put("Skipped.lua", 'elseif cmd == "skipped" then end\n')
        put("Unlisted.lua", 'elseif cmd == "unlisted" then end\n')
        put("Libs/Lib.lua", 'elseif cmd == "lib" then end\n')
        put("Slash.lua", 'if cmd == "old" then end\n')
        self.assertEqual(ct.slash_commands(d), ["deep", "get", "old", "put"])

    def test_slash_handler_literals_are_scoped_to_the_registered_argument(self):
        with tempfile.TemporaryDirectory() as d:
            Path(d, "Slash.lua").write_text("""
                if msg == "before" then end
                SlashCmdList.TEST = function(msg)
                    -- if msg == "comment" then end
                    local sample = [[if msg == "string" then end]]
                    local function nested(msg) return msg == "nested" end
                    if other == "other" or self.msg == "field" then return end
                    if msg == 'gaps watch' then return end
                    if msg == "gaps stop" or msg == "build" then return end
                end
                if msg == "after" then end
                SlashCmdList["MORE"] = function(text) if text == "list" then end end
            """)
            self.assertEqual(ct.slash_commands(d), ["build", "gaps", "list"])

    def test_probe_inventory_contains_real_commands(self):
        names = ct.slash_commands(os.path.join(ROOT, "tools", "ctprobe", "CTProbe"))
        self.assertTrue({"build", "gaps", "inventory", "record"} <= set(names))
        author = ct.slash_commands(os.path.join(ROOT, "tools", "ctprobe", "author", "CTProbe"))
        self.assertEqual(set(author), {"record", "behavior"})

    def test_nothing_extracted_and_mixed_addons_are_errors(self):
        p = self.plan(("c1", {"kind": "manual", "text": "t"}, None))
        out = io.StringIO()
        with contextlib.redirect_stderr(out):
            code = ct.main(["coverage", "--addon-src", os.path.join(self.FX, "openspec"), os.path.join(ROOT, "plans", "selftest.yaml")])
        self.assertEqual(code, 2); self.assertIn("no subcommand found", out.getvalue()); self.assertIn("the Lua files its TOC lists", out.getvalue())
        q = self.plan(("c1", {"kind": "manual", "text": "t"}, None)); q["addon"] = "DontDoThat"; q["macros"] = []
        code, _, err = self.cov(p, q)
        self.assertEqual(code, 2); self.assertIn("2 addons", err)

    def test_covers_names_a_requirement_and_the_report_lists_the_rest(self):
        p = self.plan(("r1", {"kind": "manual", "text": "t"}, None), covers=["First thing works"])
        p["sections"][0]["steps"][0]["covers"] = ["Second thing works"]
        code, d, _ = self.cov(p)
        self.assertEqual(code, 0)
        self.assertEqual({k: v["steps"] for k, v in self.by(d, "requirements").items()},
                         {"First thing works": ["r1"], "Second thing works": ["r1"], "Third thing works": []})

    def test_an_unknown_requirement_name_is_a_validation_error(self):
        p = self.plan(("r1", {"kind": "manual", "text": "t"}, None))
        p["sections"][0]["steps"][0]["covers"] = ["No such thing"]
        names = ct.requirement_names(os.path.join(self.FX, "openspec", "specs"))
        errs = ct.validate(p, set(names))
        self.assertTrue(any("r1" in e and "No such thing" in e for e in errs), errs)
        self.assertEqual(ct.validate(p, None)[0].split(":")[0], "r1")   # no specs folder to check against
        self.assertEqual(self.cov(p)[0], 2)
        p["sections"][0]["steps"][0]["covers"] = ["Third thing works"]
        self.assertEqual(ct.validate(p, set(names)), [])

    def test_the_schema_alone_allows_covers_and_rejects_other_unknown_fields(self):
        import jsonschema
        with open(ct.SCHEMA) as f:
            schema = json.load(f)
        p = self.plan(("r1", {"kind": "manual", "text": "t"}, None), covers=["x"])
        v = jsonschema.Draft202012Validator(schema)
        self.assertEqual(list(v.iter_errors(p)), [])
        p["sections"][0]["bogus"] = 1
        self.assertTrue(list(v.iter_errors(p)))

    def test_compile_drops_covers_and_the_string_is_byte_identical(self):
        a = self.plan(("r1", {"kind": "manual", "text": "t {{x}}"}, None), ("r2", {"kind": "manual", "text": "t"}, None))
        a["sections"][0]["steps"][0]["cases"] = [{"id": "one", "vars": {"x": 1}}, {"id": "two", "vars": {"x": 2}}]
        b = json.loads(json.dumps(a))
        b["sections"][0]["covers"] = ["First thing works"]
        b["sections"][0]["steps"][0]["covers"] = ["Second thing works"]
        b["sections"][0]["steps"][1]["covers"] = ["Third thing works"]
        self.assertEqual(ct.encode(ct.merge_sections(a)), ct.encode(ct.merge_sections(b)))
        self.assertNotIn("covers", json.dumps(ct.merge_sections(b)))

    def test_evidence_joins_the_newest_finished_run(self):
        p = self.plan(("e1", {"kind": "copy-slash", "text": "/kt alpha"}, None), ("e2", {"kind": "copy-slash", "text": "/kt beta"}, None),
                      ("e3", {"kind": "copy-slash", "text": "/kt gamma"}, None))
        p["title"] = "P"
        st = lambda v: {"verdict": v, "attempts": [{"n": 1, "verdict": v}] if v != "skip" else []}
        def run(started, **steps):
            return {"planTitle": "P", "addon": "KeepThat", "revision": 1, "client": "classic-era", "build": "1", "character": "X", "planDigest": "d",
                    "started": started, "endedAt": started + 5, "order": list(steps), "steps": {k: st(v) for k, v in steps.items()}}
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        ct.write_revision(d, {**run(1, e1="fail", e2="fail", e3="fail"), "runId": "R-1"})   # older: ignored
        ct.write_revision(d, {**run(2, e1="pass", e2="fail", e3="skip"), "runId": "R-2"})
        code, data, _ = self.cov(p, extra=("--evidence", "--dest", d))
        self.assertEqual(code, 0)
        self.assertEqual({k: v["result"] for k, v in self.by(data, "commands").items()}, {"alpha": "passed", "beta": "failed", "gamma": "never-run"})
        self.assertEqual(data["notes"], ["P: run R-2"])
        self.assertIsNone(self.cov(p)[1]["commands"][0]["result"])

    def test_a_plan_with_no_finished_run_is_never_run(self):
        p = self.plan(("e1", {"kind": "copy-slash", "text": "/kt alpha"}, None))
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        data = self.cov(p, extra=("--evidence", "--dest", d))[1]
        self.assertEqual(self.by(data, "commands")["alpha"]["result"], "never-run")
        self.assertEqual(self.by(data, "commands")["beta"]["result"], None)


class JsonInvalidUtf8(unittest.TestCase):
    """The Lua and Python encoders give the same text for the same bytes (#351)."""
    CASES = [
        ([255,255,255,255], "fffd fffd fffd fffd"),
        ([244,144,128,128], "fffd fffd fffd fffd"),
        ([237,160,128], "fffd fffd fffd"),
        ([97,195,120], "a fffd x"),
        ([195,34], "fffd Q"),
        ([192,128], "fffd fffd"),
        ([224,128,128], "fffd fffd fffd"),
        ([240,128,128,128], "fffd fffd fffd fffd"),
        ([226,130], "fffd fffd"),
        ([128], "fffd"),
        ([195,169], "00e9"),
        ([240,159,152,128], "d83d de00"),
        ([244,143,191,191], "dbff dfff"),
        ([237,159,191], "d7ff"),
        ([238,128,128], "e000"),
        ([97,226,130,172,98], "a 20ac b"),
    ]

    @staticmethod
    def want(toks):
        out = []
        for t in toks.split(" "):
            if t == "Q":
                out.append(chr(92) + '"')
            elif re.fullmatch("[0-9a-f]{4}", t):
                out.append(chr(92) + "u" + t)
            else:
                out.append(t)
        return '"' + "".join(out) + '"'

    def test_python_encoder(self):
        for raw, toks in self.CASES:
            with self.subTest(raw=raw):
                self.assertEqual(ct._sv_enc_string(bytes(raw)), self.want(toks))

    @unittest.skipUnless(shutil.which("luajit"), "luajit not installed")
    def test_lua_encoder_matches(self):
        for raw, toks in self.CASES:
            with self.subTest(raw=raw):
                src = ('local ns = {}; assert(loadfile("CheckThat/Model/Json.lua"))("x", ns);'
                       'io.write(ns.Json.Encode(string.char(%s)))' % ",".join(map(str, raw)))
                out = subprocess.run(["luajit", "-e", src], cwd=ROOT, capture_output=True, text=True, check=True).stdout
                self.assertEqual(out, self.want(toks))


class QualityWarnings(unittest.TestCase):
    def _plan(self, step, purpose="feature"):
        p = good()
        if purpose:
            p["purpose"] = purpose
        else:
            p.pop("purpose", None)
        p["sections"][0]["steps"] = [step]
        return p

    def test_no_purpose_emits_no_quality_warnings(self):
        st = {
            "id": "a.1", "title": "Complex",
            "action": {"kind": "manual", "text": "Open your bags. Move an item to another slot. Click Run."},
            "expect": "A window opens. Another line shows.",
            "verify": ["player", "assertions"],
            "assertions": [{"kind": "log", "source": "debug", "contains": "ok"}],
        }
        self.assertEqual(ct.quality_warnings(self._plan(st, purpose=None)), [])

    def test_multi_sentence_action_and_expect_warn_unless_list_or_on_purpose(self):
        st = {
            "id": "a.1", "title": "Multi",
            "action": {"kind": "manual", "text": "Open your bags. Move an item. Click Run."},
            "expect": "A tooltip shows. A sound plays. Press Pass.",
            "verify": ["player"],
        }
        ws = ct.quality_warnings(self._plan(st))
        self.assertTrue(any("action.text has 3 sentences" in w for w in ws), ws)
        self.assertTrue(any("expect has 2 sentences" in w for w in ws), ws)

        # List form clears both warnings
        st_list = dict(st, action={"kind": "manual", "text": ["Open your bags.", "Move an item.", "Click Run."]},
                       expect=["A tooltip shows.", "A sound plays. Press Pass."])
        self.assertEqual(ct.quality_warnings(self._plan(st_list)), [])

        # "on purpose" in notes suppresses multi-sentence warnings
        st_op = dict(st, notes="Multi-sentence on purpose.")
        self.assertEqual(ct.quality_warnings(self._plan(st_op)), [])

    def test_multi_sentence_list_items_warn_and_validate_strict_fails(self):
        st = {
            "id": "a.1", "title": "Multi item",
            "action": {"kind": "manual", "text": ["Open your bags. Find the item.", "Click Run."]},
            "expect": ["A tooltip shows. A sound plays.", "Press Pass."],
            "verify": ["player"],
        }
        ws = ct.quality_warnings(self._plan(st))
        self.assertTrue(any("action.text item has 2 sentences" in w for w in ws), ws)
        self.assertTrue(any("expect item has 2 sentences" in w for w in ws), ws)
        # validate --strict exits 1 on warnings, 0 on clean plan
        import tempfile, io, contextlib, yaml
        with tempfile.TemporaryDirectory() as d:
            bad_path = os.path.join(d, "bad.yaml")
            with open(bad_path, "w") as f:
                yaml.safe_dump(self._plan(st), f)
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = ct.main(["validate", bad_path, "--strict"])
            self.assertEqual(rc, 1)
            self.assertIn("strict", buf.getvalue())
            buf2 = io.StringIO()
            with contextlib.redirect_stdout(buf2):
                rc2 = ct.main(["validate", os.path.join(ROOT, "skills", "ct-test-plan", "example.yaml"), "--strict"])
            self.assertEqual(rc2, 0, buf2.getvalue())

    def test_long_sentence_warns_above_25_words(self):
        long_text = " ".join(["word"] * 26) + "."
        st = {
            "id": "a.1", "title": "Long",
            "action": {"kind": "manual", "text": long_text},
            "expect": "It works. Press Pass.",
            "verify": ["player"],
        }
        ws = ct.quality_warnings(self._plan(st))
        self.assertTrue(any("26 words" in w for w in ws), ws)

        ok_text = " ".join(["word"] * 25) + "."
        st_ok = dict(st, action={"kind": "manual", "text": ok_text})
        self.assertEqual(ct.quality_warnings(self._plan(st_ok)), [])

    def test_manual_step_with_required_assertions_warns_without_notes(self):
        st = {
            "id": "a.1", "title": "Should be auto",
            "action": {"kind": "manual", "text": "Press Run."},
            "expect": "Chat shows ok. Press Pass.",
            "verify": ["player", "assertions"],
            "assertions": [{"kind": "log", "source": "debug", "contains": "ok"}],
        }
        ws = ct.quality_warnings(self._plan(st))
        self.assertTrue(any("make it auto: true" in w for w in ws), ws)

        st_noted = dict(st, notes="Player checks visual layout.")
        self.assertEqual(ct.quality_warnings(self._plan(st_noted)), [])

        st_diag = dict(st, assertions=[{"kind": "log", "source": "debug", "contains": "ok", "diagnostic": True}])
        self.assertEqual(ct.quality_warnings(self._plan(st_diag)), [])

    def test_alternative_verdicts_are_not_checklist_items(self):
        step = {"id": "visual", "title": "Inspect", "action": {"kind": "manual", "text": "Look."},
                "verify": ["player"], "expect": ["Press Pass if clear.", "Click Fail if clipped."]}
        self.assertTrue(any("checkbox" in w for w in ct.quality_warnings(self._plan(step))))
        self.assertFalse(ct.quality_warnings(self._plan(step, purpose=None)))
        step["expect"] = ["The label is visible.", "It is complete. Press Pass."]
        self.assertFalse(ct.quality_warnings(self._plan(step)))

    def test_manual_step_missing_press_prompt_warns(self):
        st = {
            "id": "a.1", "title": "No prompt",
            "action": {"kind": "manual", "text": "Hover the item."},
            "expect": "A tooltip appears.",
            "verify": ["player"],
        }
        ws = ct.quality_warnings(self._plan(st))
        self.assertTrue(any("does not end with a button press" in w for w in ws), ws)

        st_ok = dict(st, expect="A tooltip appears. Press |cffffd100Pass|r.")
        self.assertEqual(ct.quality_warnings(self._plan(st_ok)), [])

    def test_absence_auto_step_timeout_over_60_warns_without_notes(self):
        st = {
            "id": "a.1", "title": "Absence",
            "action": {"kind": "manual", "text": "Press Run."},
            "expect": "Nothing appears. The card records the result by itself.",
            "verify": ["assertions"],
            "auto": True,
            "timeout": 120,
            "assertions": [{"kind": "log", "source": "debug", "contains": "err", "absent": True}],
        }
        ws = ct.quality_warnings(self._plan(st))
        self.assertTrue(any("timeout 120s" in w for w in ws), ws)

        st_short = dict(st, timeout=60)
        self.assertEqual(ct.quality_warnings(self._plan(st_short)), [])

        st_noted = dict(st, notes="Boss fight can last two minutes.")
        self.assertEqual(ct.quality_warnings(self._plan(st_noted)), [])

        fact = {"kind": "fact", "source": "debug", "addon": "KeepThat", "key": "error", "op": "missing"}
        st_fact = dict(st, assertions=[fact])  # #1305
        plan = self._plan(st_fact)
        self.assertEqual(ct.validate(plan), [])
        ws = ct.quality_warnings(plan)
        self.assertTrue(any("timeout 120s" in w for w in ws), ws)
        for other in (dict(st_fact, timeout=60), dict(st_fact, notes="Boss fight can last two minutes."),
                      dict(st_fact, assertions=[dict(fact, op="exists")]),
                      dict(st_fact, assertions=[dict(st["assertions"][0], absent=False), dict(fact, diagnostic=True)])):
            self.assertEqual(ct.quality_warnings(self._plan(other)), [])


    def test_one_item_list_background_proof_and_replay_waits_for_press(self):
        # #441: 1-item action/expect lists validate and stamp needs: 5
        p = good()
        p["sections"][0]["steps"][0]["action"]["text"] = ["Press Run."]
        p["sections"][0]["steps"][0]["expect"] = ["It works."]
        self.assertEqual(ct.validate(p), [])
        self.assertEqual(ct.plan_needs(p)[0], 5)

        # #444: background steps validate, enforce scope: run on absence, and stamp needs: 5
        b = good()
        del b["sections"][0]["setup"]
        st = b["sections"][0]["steps"][0]
        st.update({"auto": True, "background": True, "verify": ["assertions"], "action": {"kind": "manual", "text": "Wait."}})
        self.assertEqual(ct.validate(b), [])
        self.assertEqual(ct.plan_needs(b)[0], 5)
        st["assertions"][0]["absent"] = True
        self.assertTrue(any("scope: run" in e for e in ct.validate(b)))
        st["assertions"][0]["scope"] = "run"
        self.assertEqual(ct.validate(b), [])

        # #442: proof: check on every expect item requires auto: true when purpose is set, stripped on compile
        pr = good()
        pr["purpose"] = "feature"
        pr["sections"][0]["steps"][0]["expect"] = [{"text": "Chat shows ok.", "proof": "check"}]
        self.assertTrue(any("proof: check" in e for e in ct.validate(pr)))
        pr["sections"][0]["steps"][0].update({"auto": True, "verify": ["assertions"]})
        self.assertEqual(ct.validate(pr), [])
        merged = ct.merge_sections(pr)
        self.assertEqual(merged["sections"][0]["steps"][0]["expect"], ["Chat shows ok."])

        # #443: replay-flow exits 1 when a manual step on a purpose plan has all required checks met and no notes
        if shutil.which("luajit"):
            rf = good()
            rf["purpose"] = "feature"
            rf["sections"][0]["steps"] = [rf["sections"][0]["steps"][0]]
            rf["sections"][0]["steps"][0]["expect"] = "Chat shows ok. Press Pass."
            code, out = ct.replay_flow(rf)
            self.assertEqual(code, 1, out)
            self.assertIn("waited for a press", out)
            rf["sections"][0]["steps"][0]["notes"] = "Player verifies tooltip layout."
            code2, out2 = ct.replay_flow(rf)
            self.assertEqual(code2, 0, out2)


    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_ct_test_watch_once_runs_hello_ct(self):
        import contextlib, io
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = ct.main(["test", os.path.join(ROOT, "examples", "HelloCT"), "--watch", "--once"])
        self.assertEqual(rc, 0, out.getvalue())
        self.assertIn("test:", out.getvalue())


class EmpiricalLoopTests(unittest.TestCase):
    def test_drift_commands_only_offer_reproducible_recordings(self):
        drift = {"drift": [{"flavor": "forever-camelot", "step": "s", "run": 1,
                            "predicted": "pass", "actual": "fail"}]}
        omitted = [{"name": "GetAchievementReward"}, {"name": "GetQuestReward", "args": [1]},
                   {"name": "Kiosk.ShutdownSession", "args": {}}, {"name": "UnitLevel", "args": ["pet"]},
                   {"name": "GetExample", "args": ['a"b']}, {"name": "GetOther", "args": ["a\nb"]},
                   {"name": "widgetMethods.GetName", "args": {}}, {"name": "GetNested", "args": [[1]]},
                   {"name": "GetBad", "args": [1e-8]}, {"name": "GetExample", "uiSourceError": True, "args": []}]
        allowed = [{"name": "GetExample", "args": ["Éclair", False]}, {"name": "GetTime", "args": {}}]
        commands = ['/ctp record GetExample("Éclair", false)', '/ctp record GetTime()']
        calls = omitted + allowed
        self.assertEqual(ct.probe_lines(calls)[0], commands)
        captured = ct.capture_drift_commands(drift, {"forever": calls + allowed + ["GetUnknown"]})
        self.assertEqual(captured["forever-camelot"]["commands"], commands)
        self.assertIn(commands[0], ct.capture_drift_text(captured))
        skipped = ct.capture_drift_commands(drift, {"forever-camelot": omitted})
        self.assertNotIn("/ctp record", ct.capture_drift_text(skipped))

    def test_test_predictions_and_merge_and_capture_drift(self):
        got = {
            "results": [
                {"client": "era", "file": "tests/t.lua", "name": "ok test", "ok": True, "detail": "", "predicts": ["s1.1"]},
                {"client": "forever", "file": "tests/t.lua", "name": "bad test", "ok": False, "detail": "boom", "predicts": ["s1.1"]},
            ],
            "emptyCalls": {"era": [{"name": "C_Spell.GetSpellInfo", "count": 2, "args": [133]}]},
            "nilReads": {"era": (11509, {"SomeMissingGlobal"})},
        }
        tp = ct.test_predictions(got)
        self.assertEqual(tp["classic-era"]["s1.1"]["predicted"], "pass")
        self.assertEqual(tp["forever-camelot"]["s1.1"]["predicted"], "fail")
        merged = ct.merge_predictions(
            {"classic-era": {"s1.1": {"predicted": "pass", "offline": ["offline.1"], "why": ""}}},
            tp,
        )
        self.assertEqual(merged["classic-era"]["s1.1"]["offline"], ["offline.1", "test:ok test"])
        rep = {
            "flavors": {"classic-era": {"matched": 0, "total": 1, "score": 0.0}},
            "drift": [{"flavor": "classic-era", "run": "r1", "step": "s1.1", "predicted": "pass", "actual": "fail", "offline": ["test:ok test"], "why": "mismatch"}],
            "leftOut": [],
        }
        cap = ct.capture_drift_commands(rep, got["emptyCalls"], got["nilReads"])
        self.assertIn("/ctp record C_Spell.GetSpellInfo(133)", cap["classic-era"]["commands"])
        self.assertIn("SomeMissingGlobal", cap["classic-era"]["missingGlobals"])
        txt = ct.capture_drift_text(cap)
        self.assertIn("/ctp record C_Spell.GetSpellInfo(133)", txt)
        self.assertIn("SomeMissingGlobal", txt)

    def test_census_diff_reports_additions_removals_and_cvar_changes(self):
        old = {
            "client": "era", "build": "1.15.8", "interface": 11508,
            "functions": ["Foo", "RemovedFn"],
            "namespaces": {"C_Bag": ["Open", "Old"]},
            "widgets": {"Frame": ["Show", "OldM"]},
            "enums": {"A": {}, "OldE": {}},
            "cvars": {"c1": "0", "c2": "1"},
            "frames": {"F1": {}},
            "templateNames": {"T1": {}},
        }
        new = {
            "client": "era", "build": "1.15.9", "interface": 11509,
            "functions": ["Foo", "AddedFn"],
            "namespaces": {"C_Bag": ["Open", "New"], "C_New": ["Go"]},
            "widgets": {"Frame": ["Show", "NewM"]},
            "enums": {"A": {}, "NewE": {}},
            "cvars": {"c1": "1", "c3": "2"},
            "frames": {"F1": {}, "F2": {}},
            "templateNames": {"T1": {}, "T2": {}},
        }
        rep = ct.client_census_diff(old, new)
        self.assertEqual(rep["functions"]["added"], ["AddedFn"])
        self.assertEqual(rep["functions"]["removed"], ["RemovedFn"])
        self.assertEqual(rep["namespaces"]["added"], ["C_New"])
        self.assertEqual(rep["namespaces"]["changed"]["C_Bag"]["added"], ["New"])
        self.assertEqual(rep["cvars"]["changed"]["c1"], {"old": "0", "new": "1"})
        txt = ct.client_census_diff_text(rep)
        self.assertIn("AddedFn", txt)
        self.assertIn("cvars changed: 1", txt)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_ct_mutate_list_on_hello_ct(self):
        import contextlib, io
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = ct.main(["mutate", os.path.join(ROOT, "examples", "HelloCT"), "--list"])
        self.assertEqual(rc, 0, out.getvalue())
        self.assertIn("mutants", out.getvalue())

    def test_confidence_report_distinguishes_untested_low_partial_and_high(self):
        untested = ct.confidence_report({"clients": ["era"], "results": [], "emptyCalls": {}, "nilReads": {}, "handledErrors": {}})
        self.assertEqual(untested["era"]["level"], "UNTESTED")
        low = ct.confidence_report({"clients": ["era"], "results": [{"client": "era", "ok": False}], "emptyCalls": {}, "nilReads": {}, "handledErrors": {}})
        self.assertEqual(low["era"]["level"], "LOW")
        partial_def = ct.confidence_report({"clients": ["era"], "results": [{"client": "era", "ok": True}], "emptyCalls": {"era": [{"name": "GetCritChance", "count": 1, "defaulted": True}]}, "nilReads": {}, "handledErrors": {}})
        self.assertEqual(partial_def["era"]["level"], "PARTIAL")
        self.assertIn("typed defaults: GetCritChance", ct.confidence_text(partial_def))
        high = ct.confidence_report({"clients": ["era"], "results": [{"client": "era", "ok": True, "scenario": "s1", "interactions": 2}], "emptyCalls": {}, "nilReads": {}, "handledErrors": {}, "guessedKeys": {}})
        self.assertEqual(high["era"]["level"], "HIGH")
        self.assertEqual(high["era"]["scenarios"], ["s1"])
        partial_gk = ct.confidence_report({"clients": ["era"], "results": [{"client": "era", "ok": True}], "emptyCalls": {}, "nilReads": {}, "handledErrors": {}, "guessedKeys": {"era": ["Foo.Bar"]}})
        self.assertEqual(partial_gk["era"]["level"], "PARTIAL")
        self.assertIn("guessed keys: Foo.Bar", ct.confidence_text(partial_gk))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_ct_test_confidence_reports_level(self):
        import contextlib, io
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = ct.main(["test", os.path.join(ROOT, "examples", "HelloCT"), "--confidence"])
        self.assertEqual(rc, 0, out.getvalue())
        self.assertIn("Behavioral confidence:", out.getvalue())

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_no_optional_deps_skips_optional_sibling_addon(self):
        with tempfile.TemporaryDirectory() as root:
            opt = os.path.join(root, "OptLib")
            os.makedirs(opt)
            with open(os.path.join(opt, "OptLib.toc"), "w") as f:
                f.write("## Interface: 11509\nOptLib.lua\n")
            with open(os.path.join(opt, "OptLib.lua"), "w") as f:
                f.write("OPT_LIB_LOADED = true\n")
            app = os.path.join(root, "MyApp")
            os.makedirs(os.path.join(app, "tests"))
            with open(os.path.join(app, "MyApp.toc"), "w") as f:
                f.write("## Interface: 11509\n## OptionalDeps: OptLib\nMyApp.lua\n")
            with open(os.path.join(app, "MyApp.lua"), "w") as f:
                f.write("MY_APP_SAW_OPT = OPT_LIB_LOADED == true\n")
            with open(os.path.join(app, "tests", "test_opt.lua"), "w") as f:
                f.write('local ct = ...\nct.test("checks opt", function() assert(MY_APP_SAW_OPT == false, "expected OptLib skipped") end)\n')
            got_with = ct.addon_tests(app, client="era", jobs=1, optional_deps=True)
            self.assertFalse(got_with["results"][0]["ok"], "with optional_deps=True, OptLib should load")
            got_without = ct.addon_tests(app, client="era", jobs=1, optional_deps=False)
            self.assertTrue(got_without["results"][0]["ok"], got_without["results"][0].get("detail"))


if __name__ == "__main__":
    unittest.main()
