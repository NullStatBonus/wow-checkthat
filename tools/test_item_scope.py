"""Check the generated CTProbe I6 scope against the bundled full item IDs."""
import json
import re
import unittest

from ctprobe import gen_item_scope


class ItemScope(unittest.TestCase):
    def test_generated_scope_matches_recording(self):
        recording = json.loads(gen_item_scope.SOURCE.read_text(encoding="utf-8"))
        text = gen_item_scope.OUT.read_text(encoding="utf-8")
        self.assertEqual(text, gen_item_scope.lua_text(recording))

        scope = re.search(r"ns\.itemScope = \{build = '([^']+)', ranges = '([0-9,-]+)', count = (\d+)\}", text)
        self.assertIsNotNone(scope)
        build, ranges, count = scope.groups()
        self.assertEqual(build, "1.60.1.71346")
        ids = []
        for part in ranges.split(","):
            first, last = map(int, part.split("-"))
            self.assertLessEqual(first, last)
            ids.extend(range(first, last + 1))
        self.assertEqual(int(count), 20294)
        self.assertEqual(len(ids), int(count))
        self.assertEqual(ids, sorted(map(int, recording["items"])))
