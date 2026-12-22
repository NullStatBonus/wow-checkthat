"""Approval transaction and path checks without Chromium or local artwork."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


COMPARE = Path(__file__).parent / "visual" / "compare.cjs"
PLAYWRIGHT = """
const fs=require('node:fs')
const path=require('node:path')
const Module=require('node:module')
const load=Module._load
Module._load=function(name,...args){
  if(name==='playwright')return {chromium}
  return load.call(this,name,...args)
}
const chromium={launch:async()=>{
  const rename=fs.renameSync
  fs.renameSync=(from,to)=>{
    const kind=process.env.FAIL_WRITE
    if (kind && (path.basename(to)===kind || (kind==='catalog' && path.basename(to).startsWith('approved-')))) {
      delete process.env.FAIL_WRITE
      throw Error('Injected late write failure')
    }
    return rename(from,to)
  }
  return {version:()=> 'synthetic',newPage:async()=>({
    on(){},route(){},setContent(){},setViewportSize(){},
    evaluate:async()=>({errors:[],warnings:[],controls:[]}),
    locator:()=>({screenshot:async()=>Buffer.from(process.env.IMAGE||'first')})
  }),close:async()=>{if(process.env.FAIL_CLOSE==='1')throw Error('Injected close failure')}}
}}
"""


@unittest.skipUnless(shutil.which("node"), "Node unavailable")
class VisualApproval(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.capture = self.root / "capture"
        self.capture.mkdir()
        self.baselines = self.root / "references"
        self.output = self.capture / "visual-results"
        self.stub = self.root / "playwright.cjs"
        self.stub.write_text(PLAYWRIGHT)
        data = dict(format=1, complete=True, runs=[dict(client="era", build="synthetic", file="test.lua",
                    name="test", scenes=[dict(width=20, height=20, nodes=[])], steps=[dict(label="ready", scene=0)])])
        self.index = self.capture / "index.html"
        self.index.write_text('<script type="application/json" id="data">' + json.dumps(data) + '</script>')

    def run_cli(self, action="approve", baselines=None, code=0, **env):
        command = ["node", "--require", str(self.stub), str(COMPARE), action, str(self.capture),
                   "--baselines", str(baselines or self.baselines)]
        result = subprocess.run(command, capture_output=True, text=True, check=False,
                                env=dict(os.environ, **env), timeout=20)
        self.assertEqual(result.returncode, code, result.stdout + result.stderr)
        return result

    def assert_incomplete(self):
        self.assertFalse(json.loads((self.output / "results.json").read_text())["complete"])
        self.assertIn("Incomplete run", (self.output / "junit.xml").read_text())

    def test_late_failure_preserves_reference(self):
        self.run_cli()
        catalog, = self.baselines.glob("approved-*.json")
        prior = catalog.read_bytes()
        self.run_cli(action="test")
        self.assertEqual(catalog.read_bytes(), prior)
        for fault in [dict(FAIL_WRITE="junit.xml"), dict(FAIL_WRITE="results.json"),
                      dict(FAIL_WRITE="catalog"), dict(FAIL_CLOSE="1")]:
            with self.subTest(fault=fault):
                self.run_cli(code=2, IMAGE="second", **fault)
                self.assertEqual(catalog.read_bytes(), prior)
                self.assert_incomplete()
        self.run_cli(IMAGE="second")
        self.assertNotEqual(catalog.read_bytes(), prior)

    def test_late_failure_does_not_create_reference(self):
        for fault in [dict(FAIL_WRITE="junit.xml"), dict(FAIL_WRITE="results.json"), dict(FAIL_CLOSE="1")]:
            with self.subTest(fault=fault):
                self.run_cli(code=2, **fault)
                self.assertFalse(self.baselines.exists())
                self.assert_incomplete()

    def test_disjoint_paths_and_case_alias(self):
        self.run_cli(baselines=self.capture, code=2)
        self.assertFalse(self.output.exists())
        alias = self.capture.with_name(self.capture.name.upper())
        if alias.exists():
            self.run_cli(baselines=alias, code=2)
            self.assertFalse(self.output.exists())
            self.assertEqual(list(self.capture.iterdir()), [self.index])
        self.run_cli(baselines=self.capture / "refs", code=2)
        self.assertFalse(self.output.exists())
        self.run_cli()
        self.assertTrue(self.baselines.is_dir())

    @unittest.skipIf(os.name == "nt", "Symlink creation requires Windows privileges")
    def test_linked_reference_is_rejected_before_writes(self):
        real = self.root / "real"
        real.mkdir()
        self.baselines.symlink_to(real, target_is_directory=True)
        self.run_cli(code=2)
        self.assertFalse(self.output.exists())
        self.baselines.unlink()
        self.baselines.mkdir()
        catalog = self.baselines / "approved-74234e98afe7498fb5daf1f3.json"
        target = real / "reference.json"
        target.write_text("original")
        catalog.symlink_to(target)
        self.run_cli(code=2)
        self.assertFalse(self.output.exists())
        self.assertEqual(target.read_text(), "original")

    @unittest.skipIf(os.name == "nt", "Symlink creation requires Windows privileges")
    def test_linked_output_and_index_are_rejected_before_writes(self):
        external = self.root / "other"
        external.mkdir()
        self.output.symlink_to(external, target_is_directory=True)
        self.run_cli(code=2)
        self.assertEqual(list(external.iterdir()), [])
        self.assertFalse(self.baselines.exists())
        self.output.unlink()
        target = external / "index.html"
        self.index.rename(target)
        self.index.symlink_to(target)
        self.run_cli(code=2)
        self.assertFalse(self.output.exists())
        self.assertFalse(self.baselines.exists())
