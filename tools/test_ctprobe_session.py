"""The recording session addons (#1086) play through in the fake client before a tester runs them."""
import contextlib
import io
import re
import shutil
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROBE = ROOT / "tools" / "ctprobe"
sys.path.insert(0, str(ROOT / "tools"))
import ct  # noqa: E402

FILES = ("CTProbeFileA", "CTProbeFileB", "CTProbeFileC")


class Session(unittest.TestCase):
    def run_addon(self, addon, tests, passed=2):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            code = ct.main(["test", str(PROBE / addon), "--tests", str(PROBE / tests)])
        self.assertEqual(code, 0, out.getvalue())
        self.assertIn("%d passed, 0 failed" % passed, out.getvalue())

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_the_session_plays_through_on_both_clients(self):
        self.run_addon("!CTProbeSession", "session", passed=4)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_each_file_companion_notes_its_values(self):
        for addon in FILES:
            with self.subTest(addon):
                self.run_addon(addon, "session/files")

    def test_the_file_companions_share_one_source_and_only_touch_their_own_values(self):
        self.assertEqual(len({(PROBE / a / (a + ".lua")).read_text(encoding="utf-8") for a in FILES}), 1)
        for path in (PROBE / "damaged").glob("*.lua*"):
            names = set(re.findall(r"^(\w+) =", path.read_text(encoding="utf-8"), re.M))
            self.assertTrue(names and all(n.startswith(path.name.split(".")[0]) for n in names), path)


if __name__ == "__main__":
    unittest.main()
