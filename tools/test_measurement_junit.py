"""JUnit measurement properties contain only API names and counts."""
import unittest
from xml.etree import ElementTree as ET

import ct


class MeasurementJUnit(unittest.TestCase):
    def test_measurement_properties_keep_per_client_counts(self):
        got = dict(results=[], measuredCalls={
            "forever": {"C_Test.Read": {"nearest": 2, "stale": 2, "redacted": 1, "arguments": ["private"]}},
            "era": {"C_Test.Read": {"exact": 1, "derived": 3, "current": 4, "unknown": 1, "values": ["private"]}},
        })
        xml = ct.test_junit(got, ["measurement requirement failed"])
        suite = ET.fromstring(xml)
        self.assertEqual(suite.get("failures"), "1")
        expected = {}
        for client, counts in (
            ("era", (1, 3, 0, 4, 0, 1, 0)),
            ("forever", (0, 0, 2, 0, 2, 0, 1)),
        ):
            for kind, count in zip(("exact", "derived", "nearest", "current", "stale", "unknown", "redacted"), counts):
                expected[f"measuredCalls.{client}.C_Test.Read.{kind}"] = str(count)
        self.assertEqual({p.get("name"): p.get("value") for p in suite.findall("properties/property")}, expected)
        self.assertNotIn("private", xml)

    def test_absent_or_empty_measurements_preserve_legacy_properties(self):
        got = dict(results=[], builds={"era": "123"}, uiSourceProviders={"era": 2})
        self.assertEqual(ct.test_junit(got), ct.test_junit(dict(got, measuredCalls={"era": {}})))
        suite = ET.fromstring(ct.test_junit(got))
        self.assertEqual(
            [(p.get("name"), p.get("value")) for p in suite.findall("properties/property")],
            [("build.era", "123"), ("uiSourceProviders.era", "2")],
        )


if __name__ == "__main__":
    unittest.main()
