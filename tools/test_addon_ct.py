"""CheckThat's own ct tests (tests/ct), at the newest level that needs no Blizzard code. make test-ct runs them at the default level."""
import contextlib
import io
import os
import shutil
import unittest
from unittest import mock

import ct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


class AddonCt(unittest.TestCase):
    def test_the_addon_passes_its_own_ct_tests(self):
        if not shutil.which("luajit"):
            self.skipTest("luajit is not installed")
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.dict(os.environ, {"CT_TEST_LEVEL": "9"}), contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = ct.main(["test", os.path.join(ROOT, "CheckThat"), "--tests", os.path.join(ROOT, "tests", "ct")])
        self.assertEqual(code, 0, out.getvalue() + err.getvalue())
        self.assertIn(" 0 failed", out.getvalue())
        self.assertNotIn("test: 0 passed", out.getvalue())


if __name__ == "__main__":
    unittest.main()
