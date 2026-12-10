"""Compatibility lock (#435), real-release compatibility (#434), and gate hardening (#458) tests."""
import json
import os
import re
import subprocess
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import ct
import gates


class CompatLockTests(unittest.TestCase):
    """#435: lock file for stable commands, format numbers, and settings keys."""

    def setUp(self):
        with open(os.path.join(ROOT, "tools", "compat-lock.json"), encoding="utf-8") as f:
            self.lock = json.load(f)

    def test_stable_commands_are_additive_only(self):
        locked = set(self.lock["stableCommands"])
        actual = set(ct.STABLE_COMMANDS)
        missing = locked - actual
        self.assertEqual(missing, set(), f"Locked stable commands removed: {missing}")

    def test_format_revisions_never_regress(self):
        fmts = self.lock["formats"]
        self.assertEqual(ct.JSON_FORMAT, fmts["jsonFormat"])
        self.assertGreaterEqual(ct.CONTRACT["offline"], fmts["offlineLevelMin"])
        self.assertGreaterEqual(ct.CONTRACT["ctx"], fmts["ctxApiMin"])
        self.assertGreaterEqual(ct.CONTRACT["api"], fmts["apiVersionMin"])
        self.assertGreaterEqual(ct.CONTRACT["plan"], fmts["planRevMin"])
        with open(os.path.join(ROOT, "CheckThat", "Model", "Plan.lua"), encoding="utf-8") as f:
            plan_lua = f.read()
        with open(os.path.join(ROOT, "CheckThat", "Model", "Run.lua"), encoding="utf-8") as f:
            run_lua = f.read()
        with open(os.path.join(ROOT, "CheckThat", "Model", "App.lua"), encoding="utf-8") as f:
            app_lua = f.read()
        self.assertGreaterEqual(int(re.search(r"Plan\.REV\s*=\s*(\d+)", plan_lua).group(1)), fmts["planRevMin"])
        m_run = re.search(r"Run\.MAJOR,\s*Run\.FORMAT_REV\s*=\s*(\d+),\s*(\d+)", run_lua)
        self.assertEqual(int(m_run.group(1)), fmts["runMajor"])
        self.assertGreaterEqual(int(m_run.group(2)), fmts["runFormatRevMin"])
        self.assertGreaterEqual(int(re.search(r"App\.DB_REV\s*=\s*(\d+)", app_lua).group(1)), fmts["dbRevMin"])

    def test_settings_defaults_keep_all_locked_keys(self):
        import shutil
        if shutil.which("luajit"):
            lua = (
                'local ns = {}; assert(loadfile("CheckThat/Core/Defaults.lua"))("CheckThat", ns); '
                'assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns); '
                'io.write(ns.Json.Encode(ns.defaults))'
            )
            r = subprocess.run(["luajit", "-e", lua], cwd=ROOT, capture_output=True, text=True, check=True)
            defs = json.loads(r.stdout)
            for key in self.lock["settings"]["profile"]:
                self.assertIn(key, defs["profile"], f"Missing locked setting profile.{key}")
            for key in self.lock["settings"]["card"]:
                self.assertIn(key, defs["profile"]["card"], f"Missing locked setting profile.card.{key}")
            for key in self.lock["settings"]["global"]:
                self.assertIn(key, defs["global"], f"Missing locked setting global.{key}")
        else:
            with open(os.path.join(ROOT, "CheckThat", "Core", "Defaults.lua"), encoding="utf-8") as f:
                defaults_lua = f.read()
            for group in ("profile", "card", "global"):
                for key in self.lock["settings"][group]:
                    self.assertRegex(defaults_lua, rf"\b{re.escape(key)}\s*=", f"Missing locked setting {group}.{key}")


class RealReleaseCompatTests(unittest.TestCase):
    """#434: verify current ct.py validates and compiles plans written by real past releases."""

    def test_past_release_selftest_plans_still_validate_and_compile(self):
        with open(os.path.join(ROOT, "tools", "compat-lock.json"), encoding="utf-8") as f:
            tags = json.load(f)["releaseTags"]
        checked = 0
        for tag in tags:
            r = subprocess.run(["git", "show", f"{tag}:plans/selftest.yaml"], cwd=ROOT, capture_output=True, text=True)
            if r.returncode != 0:
                continue
            checked += 1
            import yaml
            plan = yaml.safe_load(r.stdout)
            errs = ct.validate(plan)
            self.assertEqual(errs, [], f"{tag}:plans/selftest.yaml failed validation: {errs}")
            encoded = ct.encode(ct.merge_sections(plan))
            self.assertTrue(encoded.startswith("!CT1!"), f"{tag} failed compile")
        if checked == 0:
            self.skipTest("no release tags present in this checkout (shallow clone)")

    def test_compat_corpus_old_run_record_and_plan_decode(self):
        with open(os.path.join(ROOT, "tests", "fixtures", "compat", "run-rev4.json"), encoding="utf-8") as f:
            old_run = json.load(f)
        ms = ct.models({old_run["runId"]: old_run})
        self.assertEqual(len(ms), 1)
        self.assertEqual(ms[0]["runId"], "compat-rev4-001")
        self.assertEqual(ms[0]["addon"], "CompatAddon")
        # Round-trip encode/decode of a v1.0-style plan
        p = {
            "ct": 1, "kind": "plan", "addon": "CompatAddon", "title": "Compat plan",
            "sections": [{"id": "s1", "title": "S1", "steps": [
                {"id": "s1.1", "title": "Check", "action": {"kind": "manual", "text": "Do it."}, "expect": "It works.", "verify": ["player"]}
            ]}],
        }
        self.assertEqual(ct.validate(p), [])
        wire = ct.encode(ct.merge_sections(p))
        decoded = ct.decode(wire)
        self.assertEqual(decoded["addon"], "CompatAddon")


class GateHardeningTests(unittest.TestCase):
    """#458: unquoted heredoc command substitutions and git alias expansion."""

    def test_unquoted_heredoc_substitutions_are_caught_while_quoted_and_escaped_stay_data(self):
        unquoted = "cat <<EOF\n$(git push)\nEOF"
        quoted = "cat <<'EOF'\n$(git push)\nEOF"
        escaped = "cat <<EOF\n\\$(git push)\nEOF"
        self.assertTrue(any(k == "push" for k, _, _ in gates.git_steps(unquoted, aliases={})), "unquoted heredoc runs $(git push)")
        self.assertFalse(any(k == "push" for k, _, _ in gates.git_steps(quoted, aliases={})), "quoted heredoc is data only")
        self.assertFalse(any(k == "push" for k, _, _ in gates.git_steps(escaped, aliases={})), "escaped \\$(...) is data only")

    def test_git_alias_expansion_preserves_bang_args_and_quoted_paths(self):
        aliases = {"ci": "commit", "c": "!git commit", "acp": "!git add -A && git commit -m x && git push"}
        s1 = gates.git_steps('git ci "path with spaces.lua"', aliases=aliases)
        commits = [d for k, d, _ in s1 if k == "commit"]
        self.assertEqual(len(commits), 1)
        self.assertEqual(commits[0]["paths"], ["path with spaces.lua"])
        s_bang = gates.git_steps("git c -a -m hello", aliases=aliases)
        bang_commits = [d for k, d, _ in s_bang if k == "commit"]
        self.assertEqual(len(bang_commits), 1)
        self.assertTrue(bang_commits[0]["all"], "! alias must preserve -a flag")
        s2 = gates.git_steps("git acp", aliases=aliases)
        self.assertTrue(any(k == "commit" for k, _, _ in s2), s2)
        self.assertTrue(any(k == "push" for k, _, _ in s2), s2)

    def test_inline_git_c_alias_is_resolved(self):
        s = gates.git_steps('git -c alias.p="push origin main" p', aliases={})
        self.assertTrue(any(k == "push" for k, _, _ in s), s)


if __name__ == "__main__":
    unittest.main()
