"""tools/affected.py picks the tests a change can affect (#1087)."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import unittest.mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import affected
import lua_functions

OLD = """-- a model
local function price(id) return id * 2 end
function Shop(st)
    st.Sell = function(id)
        if id then return price(id) end
    end
    st.Idle = function() end
end
"""


SELL = OLD.replace("price(id) end", "price(id) + 1 end")


def changed(new, old=OLD):
    return [f.line for f in lua_functions.changed(old, new)]


class LuaFunctions(unittest.TestCase):
    def test_only_the_function_whose_own_code_differs(self):
        self.assertEqual(changed("\n\n" + OLD.replace("-- a model", "--[[ moved\n end ]]").replace("    ", "\t")), [])
        self.assertEqual(changed(SELL), [4])
        self.assertEqual(changed(OLD.replace("    st.Idle", "    st.New = 1\n    st.Idle")), [3])

    def test_a_new_name_or_a_split_operator_counts(self):
        self.assertEqual(changed("function A.Allow() return 1 end", "function A.Join() return 1 end"), [1])
        self.assertEqual(len(lua_functions.changed("function A.Join() return 1 end", "function A.Allow() return 1 end")), 1)
        self.assertEqual(lua_functions.changed("function A.Join() return 1 end", "function A.Allow() return 1 end")[0].number, 0)
        self.assertEqual(changed("return 1 < = 2", "return 1 <= 2"), [1])

    def test_swapped_and_replaced_functions_count(self):
        old = "return { a = function() return 1 end, b = function() return 2 end }"
        self.assertEqual(len(lua_functions.changed(old, "return { a = function() return 2 end, b = function() return 1 end }")), 2)
        self.assertEqual(len(lua_functions.changed(old, "return { a = function() return 3 end, b = function() return 1 end }")), 2)

    def test_strings_comments_and_loops_do_not_end_a_function(self):
        text = "local f = function(a) for i = 1, 2 do while a do repeat a = 'end' until \"end\" end end --end\n local s = [==[ function( ]] ]==] end\nreturn f"
        self.assertEqual(len(lua_functions.functions(text)), 2)
        with self.assertRaisesRegex(ValueError, "no end"):
            lua_functions.functions("function f()")

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_marker_says_which_functions_ran(self):
        text = lua_functions.instrument(OLD + "local st = {}; Shop(st); st.Sell(2)\n", 10)
        self.assertEqual(text.count("\n"), OLD.count("\n") + 1)
        code = "local ran = {}; string._ct = function(_, n) ran[#ran + 1] = n end\n" + text + "io.write(table.concat(ran, ' '))"
        out = subprocess.run(["luajit", "-"], input=code, stdout=subprocess.PIPE, text=True, check=True, env={"PATH": os.environ["PATH"]}).stdout
        self.assertEqual(out, "10 12 13 11")  # the empty function has no marker


QUIET = "local function price(id) return id * 2 end\n"


class Pick(unittest.TestCase):
    TESTS = ["lua:tests/test_plan.lua", "lua:tests/test_level9_core.lua@1/2", "lua:tests/test_level9_core.lua@2/2", "py:test_gates.Rules", "py:test_affected.Pick"]

    def pick(self, *changes, always=(), tests=None, reads=None):
        rec = {"tests": self.TESTS, "always": list(always), "sets": [[0, 1, 2], [2], []], "commit": "HEAD", "reads": reads or {},
               "digests": {affected.path_of(t): affected.digest(affected.read(os.path.join(affected.ROOT, affected.path_of(t)))) for t in self.TESTS
                           if os.path.exists(os.path.join(affected.ROOT, affected.path_of(t)))},
               "files": {"tests/fake_shop.lua": [0, 1, 0, 1, None], "tests/fake_quiet.lua": [0, 2], "tests/fake_stale.lua": [1, 2]}}
        texts = {"tests/fake_shop.lua": OLD, "tests/fake_quiet.lua": QUIET}
        with unittest.mock.patch.object(affected.Picker, "recorded", lambda self, path: texts.get(path)):
            return affected.pick(changes, rec, tests or self.TESTS)

    def test_only_the_callers_of_a_changed_function_run(self):
        p = self.pick(("tests/fake_shop.lua", OLD, SELL))
        self.assertEqual(p.why, {"lua:tests/test_level9_core.lua@2/2": "calls tests/fake_shop.lua:4, which changed"})

    def test_a_comment_picks_nothing(self):
        self.assertEqual(self.pick(("tests/fake_shop.lua", OLD, OLD.replace("a model", "the model"))).why, {})

    def test_code_outside_a_function_picks_everyone_who_loads_it(self):
        self.assertEqual(len(self.pick(("tests/fake_shop.lua", OLD, OLD + "Other = 1\n")).why), 3)

    def test_an_empty_function_that_changes_picks_the_callers_of_the_outer_one(self):
        self.assertEqual(len(self.pick(("tests/fake_shop.lua", OLD, OLD.replace("function() end", "function() return 1 end"))).why), 3)

    def test_a_file_in_another_state_than_recorded_picks_everyone_who_loads_it(self):
        self.assertEqual(list(self.pick(("tests/fake_stale.lua", OLD, SELL)).why), ["lua:tests/test_level9_core.lua@2/2"])

    def test_a_function_without_callers_is_named(self):
        p = self.pick(("tests/fake_quiet.lua", QUIET, QUIET.replace("2", "3")))
        self.assertEqual((p.why, p.notes), ({}, ["no test calls tests/fake_quiet.lua:1, which changed"]))

    def test_a_test_that_reads_the_file_runs_even_for_a_comment(self):
        for path in ("tests/fake_shop.lua", "tools/clients/era.json"):
            with self.subTest(path):
                p = self.pick((path, OLD, OLD.replace("a model", "the model")), reads={path: 1})
                self.assertEqual(p.why, {"lua:tests/test_level9_core.lua@2/2": "reads " + path})

    def test_a_new_file_picks_the_tests_that_list_its_folder(self):
        self.assertIn("lua:tests/test_level9_core.lua@2/2", self.pick(("docs/contracts/new.md", None, "x"), reads={"docs/contracts": 1}).why)
        self.assertIn("lua:tests/test_level9_core.lua@2/2", self.pick(("docs/a/b/new.md", None, "x"), reads={"docs": 1}).why)
        self.assertNotIn("lua:tests/test_level9_core.lua@2/2", self.pick(("docs/contracts/old.md", "y", "x"), reads={"docs/contracts": 1}).why)

    def test_a_plan_tool_picks_the_tests_of_built_plans(self):
        p = self.pick(("schema/test-plan.schema.json", "{}", "{ }"), reads={"plans/x.yaml": 1})
        self.assertEqual(p.why["lua:tests/test_level9_core.lua@2/2"], "reads a plan that schema/test-plan.schema.json builds")

    def test_lua_tests_and_the_python_tests_that_read_their_output_go_together(self):
        tests = ["lua:tests/test_hits.lua", "lua:tests/test_plan.lua", "py:test_affected.Pick"]  # this class names hits-run.json
        self.assertEqual(len(affected.pick([("tests/test_hits.lua", "a", "b")], None, tests).why), 2)
        self.assertEqual(len(affected.pick([("tools/test_affected.py", "a", "b")], None, tests).why), 2)

    def test_a_changed_model_needs_blizzards_code_too(self):
        p = self.pick(("tests/fake_shop.lua", OLD, SELL))
        self.assertIn("make test-uisource", affected.source_note(p))
        p.rec["source"] = ["CT_UI_SOURCE_ALLOW_TESTS", "CT_UI_SOURCE_ERA"]
        self.assertIn("both clients", affected.source_note(p))
        p.rec["source"].append("CT_UI_SOURCE_FOREVER")
        with unittest.mock.patch.dict(os.environ, {"CT_UI_SOURCE_ERA": "", "CT_UI_SOURCE_FOREVER": ""}):
            self.assertIn("set CT_UI_SOURCE_ERA", affected.source_note(p))
            os.environ["CT_UI_SOURCE_ERA"] = os.environ["CT_UI_SOURCE_FOREVER"] = "build/x"
            self.assertIsNone(affected.source_note(p))
        self.assertIsNone(affected.source_note(self.pick(("README.md", "a", "b"))))

    def test_uncertain_changes_run_everything(self):
        for change in (("tests/fake_new.lua", None, "x = 1"), ("tests/fake_other.lua", "x = 1", "x = 2"), ("tools/clients/era.json", "{}", "{ }"),
                       ("tests/fake_shop.lua", OLD, "function ("), ("plans/selftest.yaml", "a", "b")):
            with self.subTest(change[0]):
                self.assertEqual(len(self.pick(change).why), len(self.TESTS))
        self.assertEqual(len(affected.pick([("tests/fake_shop.lua", OLD, OLD + "x = 1")], None, self.TESTS).why), len(self.TESTS))

    def test_a_changed_test_runs_itself_and_the_unrecordable_ones(self):
        p = self.pick(("tests/test_level9_core.lua", "a", "b"), always=["py:test_gates.Rules"])
        self.assertEqual(sorted(p.why), ["lua:tests/test_level9_core.lua@1/2", "lua:tests/test_level9_core.lua@2/2", "py:test_gates.Rules"])

    def test_a_test_newer_than_the_record_runs(self):
        p = self.pick(("README.md", "a", "b"), tests=self.TESTS + ["lua:tests/test_smoke.lua"])
        self.assertIn("lua:tests/test_smoke.lua", p.why)

    def test_a_python_tool_picks_the_tests_that_name_it(self):
        p = self.pick(("tools/lua_functions.py", "a", "b"))
        self.assertEqual(list(p.why), ["py:test_affected.Pick"])

    def test_a_full_run_shows_what_the_picker_missed(self):
        for name, value in (("load_record", lambda: {}), ("lua_tests", lambda: self.TESTS[:3]), ("py_tests", lambda: self.TESTS[3:]), ("changes", lambda base: [])):
            self.addCleanup(setattr, affected, name, getattr(affected, name))
            setattr(affected, name, value)
        self.assertIsNone(affected.missed("base", []))
        affected.load_record = lambda: {"tests": self.TESTS}
        lines = ["FAIL test_plan.lua", "FAIL test_level9_core.lua@2-2", "FAIL a named check", "ERROR: test_x (test_gates.Rules.test_x)", "FAIL: test_y (test_gates.Rules)"]
        self.assertEqual(affected.missed("base", lines), (["lua:tests/test_plan.lua", "lua:tests/test_level9_core.lua@2/2", "py:test_gates.Rules"], 4))
        self.assertEqual(affected.missed("base", ["FAIL a named check"]), ([], 0))

    def test_no_change_picks_nothing(self):
        self.assertEqual(self.pick(always=["py:test_gates.Rules"]).why, {})


if __name__ == "__main__":
    unittest.main()
