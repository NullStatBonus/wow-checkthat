"""Private fixture data must never be executed or credited to another client."""
from pathlib import Path
import runpy
import tempfile
import unittest

cal = runpy.run_path(str(Path(__file__).parent / "visual-tests/calibrate.py"))


def sample():
    # Six positions plus a repeated click, with a bottom-left origin.
    return dict(format=1, version="1.60.1", build="71619", interface=16001,
                physical=[5120, 1440], scale=.64, viewport=[4266.6667,1200], locale="enUS",
                panel=dict(rect=[1873.3333,399,520,402]), clip=dict(width=123.33), tab=dict(rect=[0,0,78.33,20]),
                clicks=[dict(id=name, button="LeftButton", cursor=[x,768-y]) for x,y,name in (
                    (1446,291,"plain"), (1447,319,"level-high"), (1445,349,"passive-low"),
                    (1443,349,"passive-low"), (1443,375,"alpha-high"),
                    (1383,400,"inset-low"), (1447,404,"inset-high"))])


class Calibration(unittest.TestCase):
    def test_preserves_positions_and_duplicate_observations(self):
        data = cal["normalize"](sample(), "forever")
        self.assertEqual(data["clicks"][2:4], [[1445,349,"passive-low"], [1443,349,"passive-low"]])
        self.assertAlmostEqual(data["panel"][1],255.36)
        self.assertEqual(data["build"], "1.60.1.71619")
        self.assertEqual(data["missing"], [])
        with self.assertRaisesRegex(ValueError, "client"):
            cal["normalize"](sample(), "era")

    def test_insets_require_both_positions_even_if_labels_claim_both(self):
        batch = sample()
        batch["clicks"][-2]["cursor"] = batch["clicks"][-1]["cursor"]
        result = cal["normalize"](batch, "forever")
        self.assertEqual(result["missing"], ["inset edge"])

    def test_reject_corrupted_coordinates_and_button(self):
        for key, value in (("cursor",[0,0]), ("cursor",[float("nan"),1]), ("cursor",[1,True]),
                           ("button","RightButton"), ("id","unknown")):
            batch = sample()
            batch["clicks"][0][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                cal["normalize"](batch, "forever")
        for key, value in (("viewport",[1,1]), ("physical",[1,9999999]), ("scale",0),
                           ("format", True), ("clicks", []), ("locale","<script>")):
            with self.subTest(key=key), self.assertRaises(ValueError):
                cal["normalize"](dict(sample(), **{key:value}), "forever")

    def test_saved_variables_are_data_only(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "VisualCalibration.lua"
            path.write_text('VisualCalibrationDB = {["format"]=1, ["clicks"]={{["id"]="plain"}}}')
            self.assertEqual(cal["read_batch"](path)["clicks"], [{"id":"plain"}])
            path.write_text('VisualCalibrationDB = os.execute("false")')
            with self.assertRaises(ValueError):
                cal["read_batch"](path)

    def test_no_success_on_lost_repeated_receiver_or_build_drift(self):
        data = cal["normalize"](sample(), "forever")
        hits = [row[2] for row in data["clicks"]]
        self.assertEqual(cal["status"](data,hits),0)
        self.assertEqual(cal["status"](data,hits[:2]+hits[3:]),1)
        self.assertEqual(cal["status"](data,["level-low"]+hits[1:]),1)
        self.assertEqual(cal["status"](dict(data,missing=["inset edge"]),hits),3)
        self.assertEqual(cal["status"](dict(data,build="1.60.1.70000"),hits),3)
        # An older capture still reads and keeps its build. It does not verify the bundled one.
        older = cal["normalize"](dict(sample(), build="71542"), "forever")
        self.assertEqual(older["build"], "1.60.1.71542")
        self.assertEqual(cal["status"](older,hits),3)

    def test_diagnostic_text_cannot_break_out_of_report(self):
        payload = cal["html"]({"warnings":["</script><script>unexpected</script>"]})
        self.assertNotIn("<script>unexpected", payload)
        self.assertNotIn("__CT_REPORT__", payload)
