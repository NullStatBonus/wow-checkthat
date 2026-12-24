"""Versioned plan source and transport contracts."""
import base64
import copy
import json
import os
import sys
import tempfile
import unittest
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ct
from test_ct import good


def visual_plan():
    plan = good()
    plan["ct"] = 2
    first, second = plan["sections"][0]["steps"]
    first["visual"] = {"exclude": "native-only"}
    second["visual"] = {
        "target": "Card", "at": "before",
        "checks": [{"id": "label", "kind": "text", "equals": "Ready"},
                   {"id": "fit", "kind": "fits"},
                   {"id": "painted", "kind": "painted"},
                   {"id": "align", "kind": "centered", "withinPixels": 4},
                   {"id": "hit", "kind": "receivesPointer"}],
        "input": {"id": "click", "kind": "click", "at": "center", "callbacks": 1},
    }
    return plan


class VisualPlanSchema(unittest.TestCase):
    def test_schema_parity_outside_v2_overrides(self):
        with open(ct.SCHEMA, encoding="utf-8") as stream:
            v1 = json.load(stream)
        with open(ct.SCHEMA_V2, encoding="utf-8") as stream:
            v2 = json.load(stream)
        self.assertEqual(v2["$id"], "https://wow-checkthat/schema/test-plan-v2.schema.json")
        self.assertEqual(v2["title"], "CT test plan v2")
        v2["$id"], v2["title"] = v1["$id"], v1["title"]
        self.assertEqual(v2["properties"]["ct"], {"const": 2})
        v2["properties"]["ct"] = {"const": 1}
        needs = v2["properties"]["needs"]
        self.assertEqual(needs.pop("const"), 6)
        self.assertNotIn("minimum", needs)
        needs["minimum"] = 1
        defs = v2["$defs"]
        self.assertIn("visualId", defs)
        self.assertIn("visual", defs)
        del defs["visualId"], defs["visual"]
        step = defs["step"]
        step["required"].remove("visual")
        self.assertEqual(step["properties"].pop("visual"), {"$ref": "#/$defs/visual"})
        self.assertEqual(v2, v1, "All other plan schema fields must stay in sync")

    def test_legacy_wire_remains_decodable(self):
        wire = ct.merge_sections(good())
        wire["unknownPlanKey"] = True
        wire["sections"][0]["steps"][0]["unknownStepKey"] = "legacy"
        self.assertTrue(ct.validate(wire))
        self.assertEqual(ct.decode(ct.encode(wire)), wire)
        wire["needs"] = 6
        with self.assertRaisesRegex(ValueError, "revision"):
            ct.decode(ct.encode(wire))

    def test_v1_plan_and_checksum_unchanged(self):
        stored = (
            "!CT1!3b32d16a!lZE9TwMxDIb/ysnztRWMt4GQGBgYYCsd3JzbRs0lh+ODVtX9d+y0lCJ1gCXy5+vHzgGwbVOEBp6I+tcNCtTgBJqbGrY+tproA0YNhrTO0BygpeWwNmOVuNPyBrKwj5qsYR3SEoOGHtXpUTZqah+MYw0dOk6qMD+AN9lOS4R2JjDbSlVkqxTf4owpJGxhXNTA9D54po6ilOFsz6mLi2wmJz7FC2EDyUL9MYQlbW2ndbRhYJoUHDhhFRwVw5yJf+RcioLeHNjB+R62kE5IAztS93gPg3XBHznnaqqUdxNiBM3Qric7KpB2Fkic3sB5vdLCVphJhl7TD6mSjc9Tu5GXYHPu1P4g9qu9Veun7InhF/JirK/s22Ec9E/OxxZb9H+ot39BrZ4/4yXv/TXehd3pu+IFLj3l+gI=")
        # zlib-ng packs the same plan into other bytes, so compare what they unpack to (#1101).
        current = ct.encode(ct.merge_sections(good()))
        self.assertEqual(current.split("!")[:3], stored.split("!")[:3])
        self.assertEqual(ct.decode(current), ct.decode(stored))

    def test_roundtrip_and_digest(self):
        plan = visual_plan()
        self.assertEqual(ct.validate(plan), [])
        compiled = ct.merge_sections(plan)
        self.assertEqual(compiled["ct"], 2)
        self.assertEqual(compiled["needs"], 6)
        self.assertEqual(ct.decode(ct.encode(compiled)), compiled)
        edited = copy.deepcopy(plan)
        edited["sections"][0]["steps"][1]["visual"]["checks"][0]["equals"] = "Changed"
        self.assertNotEqual(ct.encode(compiled).split("!")[2],
                            ct.encode(ct.merge_sections(edited)).split("!")[2])

    def test_cases_expand_and_validate(self):
        plan = visual_plan()
        step = plan["sections"][0]["steps"][1]
        step["visual"]["checks"][0]["equals"] = "{{label}}"
        step["cases"] = [{"id": "first", "vars": {"label": "One"}},
                         {"id": "second", "vars": {"label": "Two"}}]
        self.assertEqual(ct.validate(plan), [])
        actual = ct.merge_sections(plan)["sections"][0]["steps"][1:]
        self.assertEqual([s["visual"]["checks"][0]["equals"] for s in actual], ["One", "Two"])
        step["cases"][1]["vars"]["label"] = "é" * 129
        self.assertTrue(ct.validate(plan))

    def test_visual_shape(self):
        for replacement in [
            {}, {"exclude": "other"}, {"exclude": "nonvisual", "target": "Card"},
            {"target": "bad\n", "at": "before", "checks": [{"id": "x", "kind": "fits"}]},
            {"target": "Card", "at": "before", "checks": []},
            {"target": "Card", "at": "after", "checks": [{"id": "x", "kind": "fits", "extra": True}]},
        ]:
            with self.subTest(replacement=replacement):
                plan = visual_plan()
                plan["sections"][0]["steps"][1]["visual"] = replacement
                self.assertTrue(ct.validate(plan))

    def test_bad_checks_and_input(self):
        for field, value in [("at", "after"), ("subject", "uniqueTextChild")]:
            plan = visual_plan()
            plan["sections"][0]["steps"][1]["visual"][field] = value
            self.assertTrue(ct.validate(plan))
        for checks in [
            [{"id": "click", "kind": "receivesPointer"}],
            [{"id": "fit", "kind": "fits"}],
            [{"id": "hit", "kind": "receivesPointer"}, {"id": "hit", "kind": "painted"}],
            [{"id": "hit", "kind": "receivesPointer"}, {"id": "t", "kind": "text", "equals": "é" * 129}],
            [{"id": "hit", "kind": "receivesPointer"}, {"id": "c", "kind": "centered", "withinPixels": 33}],
        ]:
            plan = visual_plan()
            plan["sections"][0]["steps"][1]["visual"]["checks"] = checks
            self.assertTrue(ct.validate(plan), checks)

    def test_revision_dispatch(self):
        for major, needs in [(1, 5), (2, 5), (2, 7), (3, 6), (True, 6)]:
            plan = visual_plan()
            plan["ct"], plan["needs"] = major, needs
            self.assertTrue(ct.validate(plan))
            with self.assertRaises(ValueError):
                ct.decode(ct.encode(dict(plan, kind="plan")))
        plan = visual_plan()
        del plan["sections"][0]["steps"][0]["visual"]
        self.assertTrue(ct.validate(plan))
        plan = visual_plan()
        with self.assertRaises(ValueError):
            ct.decode(ct.encode(dict(plan, kind="plan")))
        self.assertTrue(ct.validate(dict(good(), needs=6)))
        run = {"ct": 1, "kind": "run", "needs": 6}
        self.assertEqual(ct.decode(ct.encode(run)), run)

    def test_duplicate_keys(self):
        with tempfile.TemporaryDirectory() as directory:
            path = os.path.join(directory, "plan.yaml")
            with open(path, "w", encoding="utf-8") as fh:
                fh.write("ct: 1\nct: 2\n")
            with self.assertRaisesRegex(ValueError, "duplicate"):
                ct.load_yaml(path)
        raw = b'{"kind":"plan","ct":1,"ct":2}'
        compressor = zlib.compressobj(9, zlib.DEFLATED, -15)
        packed = compressor.compress(raw) + compressor.flush()
        wire = "!CT1!%08x!%s" % (zlib.adler32(raw), base64.b64encode(packed).decode())
        with self.assertRaisesRegex(ValueError, "duplicate"):
            ct.decode(wire)


if __name__ == "__main__":
    unittest.main()
