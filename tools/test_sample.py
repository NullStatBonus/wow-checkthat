"""Tests for tools/ctprobe/gen_sample.py and the files it wrote (#1108)."""
import importlib.util
import os
from pathlib import Path
import re
import unittest

import yaml

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("gen_sample", ROOT / "tools/ctprobe/gen_sample.py")
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)

class Sample(unittest.TestCase):
    def test_the_bound_is_the_exact_binomial_one(self):
        # With no difference the bound solves (1 - p) ^ n = 0.05.
        for n in (114, 299, 2995):
            self.assertAlmostEqual((1 - gen.upper_bound(n, 0)) ** n, 0.05, places=6)
        self.assertLessEqual(gen.upper_bound(2995, 0), 0.001)
        self.assertGreater(gen.upper_bound(2994, 0), 0.001)
        self.assertLessEqual(gen.upper_bound(4742, 1), 0.001)
        self.assertLessEqual(gen.upper_bound(gen.CASES, 0), 0.001, "a run without a difference proves the goal of 0.1%")
        count = int(re.search(r"ns.textCount = \{.*?\}, (\d+)", (gen.ADDON / "Text.lua").read_text(encoding="utf-8")).group(1))
        self.assertLessEqual(gen.upper_bound(count, 0, 1 - 0.05 / 3), 0.001, "each of three tries has a third of the doubt")

    def test_the_files_belong_together(self):
        text = gen.EXPECTED.read_text(encoding="utf-8")
        for row in re.findall(r"seed = \d+, n = (\d+), hashes = table.concat\(\{(.*?)\}\)", text, re.S):
            self.assertEqual((int(row[0]), len("".join(re.findall(r'"([0-9a-f]+)"', row[1])))), (gen.CASES, 6 * gen.CASES))
        tocs = [(gen.ADDON / ("CTSample_%s.toc" % c)).read_text(encoding="utf-8") for c in ("Camelot", "Vanilla")]
        self.assertEqual(*[re.sub(r"(?m)^## Interface: .*$", "", t) for t in tocs])
        version = re.search(r"(?m)^## Version: (\S+)", tocs[0]).group(1)
        self.assertEqual(gen.PLAN.read_text(encoding="utf-8"), gen.plan_text(version))
        steps = yaml.safe_load(gen.PLAN.read_text(encoding="utf-8"))["sections"][0]["steps"][1:]
        self.assertEqual({s["id"]: s["assertions"][0]["value"] for s in steps}, dict.fromkeys(gen.AREAS, gen.SAME))

    def test_the_cases_are_independent(self):
        # The bound counts independent cases. A row of its own for each case tied them together: some rare layouts were missing from half of all seeds.
        # Python repeats the generator and looks for pairs of picks that depend on each other, in one case and from one case to the next.
        def row(seed):
            a, b = seed % 2147483561 + 1, seed % 2147483397 + 1
            while True:
                a, b = a * 40014 % 2147483563, b * 40692 % 2147483399
                yield (a - b) % 2147483562
        for width in (1, 7, 14, 20, 33):  # picks from one to the other
            missed = 0
            for seed in range(1, 201):
                picks, found = row(seed * 1000), 0
                values = [next(picks) for _ in range(6000)]
                for i in range(0, 6000 - width):
                    found += values[i] % 45 == 7 and values[i + width] % 45 == 11
                missed += found == 0  # expected 3 in each row, so 5% of the rows have none
            self.assertLess(missed, 24, width)
            self.assertGreater(missed, 1, width)
        code = (gen.ADDON / "Core.lua").read_text(encoding="utf-8")
        for part in ("a * 40014 % 2147483563, b * 40692 % 2147483399", "(a - b) % 2147483562 % n + 1", "local pick, out = ns.random(seed), {}"):
            self.assertIn(part, code)

    def test_a_case_uses_only_frames_of_the_addon(self):
        # Classic Era can crash on a wrong index, and pcall does not catch that (docs/contracts.md, Client crash evidence).
        for name, calls in (("Layout", set()), ("Areas", set()), ("Text", {"GetBuildInfo", "GetFonts", "GetPhysicalScreenSize"})):
            code = (gen.ADDON / (name + ".lua")).read_text(encoding="utf-8")
            self.assertEqual(set(re.findall(r"(?<![\w.:\"])([A-Z]\w+)\(", code)), {"CreateFrame"} | calls, name)
            self.assertEqual(set(re.findall(r"\bC_\w+", code)), set())

    def test_the_simulator_still_gives_these_answers(self):
        seed = int(re.search(r"seed = (\d+)", gen.EXPECTED.read_text(encoding="utf-8")).group(1))
        for client in gen.CLIENTS:
            with self.subTest(client):
                if not os.environ.get("CT_UI_SOURCE_" + client.upper()):
                    self.skipTest("needs Blizzard's code for " + client)
                for area in gen.AREAS:
                    part = re.search(r"%s era then ns\.expected\.%s = (.*?)\) \} end" % ("if" if client == "era" else "if not", area), gen.EXPECTED.read_text(encoding="utf-8"), re.S).group(1)
                    self.assertEqual(gen.ask(client, area, seed).replace(" ", ""), "".join(re.findall(r'"([0-9a-f]+)"', part)), area)

if __name__ == "__main__":
    unittest.main()
