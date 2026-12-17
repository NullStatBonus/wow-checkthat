import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

import score_evidence as score


class ScoreEvidence(unittest.TestCase):
    def test_ordinary_choice_keeps_the_era_quality_and_boolean_positions(self):
        five = "5:string,number,number,number,boolean"
        six = "6:string,number,number,number,boolean,number"
        for client, observed, expected in (
            ("era", five, "same-shape"), ("era", six, "different"),
            ("era", "5:string,number,number,boolean,number", "different"),
            ("forever", five, "different"), ("forever", six, "same-shape"),
            ("forever", None, "no-signature"),
        ):
            choice = {"count": 2, "signature": observed} if observed else {"count": 0}
            db = {"observations": {"current": {"revision": 1, "samples": {"questChoice": choice}}}}
            report = score.compare(db, client, "current")
            self.assertEqual(report["context"]["questChoice"], expected, (client, observed))
            self.assertFalse(report["nativeCredit"])

    def test_compares_only_paired_numeric_observations(self):
        def tuple_of(points, maximum):
            return {"n": 2, 1: points, 2: maximum}

        display = {"horde": 120, "alliance": 340, "max": 2000}
        samples = {
            "scoreIdle": {"horde": tuple_of(0, 0), "alliance": "missing", "winner": {"n": 0}, "display": display},
            "scorePlaying": {"horde": tuple_of(120, 2000), "alliance": tuple_of(0, 0), "winner": "error",
                             "display": display},
            "scoreFinal": {"horde": tuple_of(340, 2000), "alliance": tuple_of("secret", 2000), "winner": {"n": 1, 1: 1},
                           "display": display},
        }
        report = score.compare({"observations": {"target": {"revision": 1, "samples": samples}}},
                               "era", "target")
        self.assertFalse(report["nativeCredit"])
        self.assertEqual(report["samples"], {
            "scoreIdle": {"horde": "unpaired", "alliance": "missing", "winner": "opaque"},
            "scorePlaying": {"horde": "agreement", "alliance": "historical-zeroes", "winner": "error"},
            "scoreFinal": {"horde": "conflict", "alliance": "opaque", "winner": "numeric"},
        })

    def test_never_crosses_build_stage_or_invalid_display(self):
        read = {"n": 2, "1": 0, "2": 0}
        db = {"observations": {"old": {"revision": 1, "samples": {"scorePlaying": {"horde": read}}}}}
        self.assertEqual(score.compare(db, "forever", "target")["status"], "missing-current-build")
        db["observations"]["target"] = {"revision": True}
        self.assertEqual(score.compare(db, "forever", "target")["status"], "invalid-window")
        db["observations"]["target"] = {"revision": 1, "samples": {
            "scorePlaying": {"horde": read, "alliance": read, "display": {"horde": 100, "alliance": 1, "max": 0}},
            "scoreFinal": {"horde": read, "alliance": {"n": 3, "1": 0, "2": 0, "3": "nil"}},
        }}
        self.assertEqual(score.compare(db, "forever", "target")["samples"], {
            "scorePlaying": {"horde": "unpaired", "alliance": "unpaired", "winner": "opaque"},
            "scoreFinal": {"horde": "unpaired", "alliance": "opaque", "winner": "opaque"},
        })

    def test_cli_reads_lua_saved_variables_and_prints_no_sample_values(self):
        surface = Path(score.ct.ROOT) / "tools" / "clients" / "forever.json"
        build = json.loads(surface.read_text(encoding="utf-8"))["build"]
        lua = '''
CTProbeDB = {
    observations = {
        ["%s"] = {
            revision = 1,
            samples = {
                scorePlaying = {
                    horde = {n = 2, [1] = 120, [2] = 2000},
                    alliance = {n = 2, [1] = "secret", [2] = "nil"},
                    winner = "missing",
                    display = {horde = 120, alliance = 95, max = 2000},
                    private = "should not print",
                },
                private = "should not print",
            },
        },
    },
}
''' % build
        with tempfile.TemporaryDirectory() as folder:
            saved = Path(folder) / "CTProbe.lua"
            saved.write_text(lua, encoding="utf-8")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                self.assertEqual(score.main(["--client", "forever", str(saved)]), 0)
        self.assertNotIn("should not print", out.getvalue())
        self.assertNotIn("2000", out.getvalue())
        self.assertEqual(json.loads(out.getvalue()), {
            "build": build, "client": "forever", "nativeCredit": False, "status": "compared",
            "samples": {"scorePlaying": {"horde": "agreement", "alliance": "opaque", "winner": "missing"}},
        })

    def test_reviews_context_and_idle_fallback_without_exposing_arbitrary_fields(self):
        pair = {"n": 2, "1": 0, "2": 0}
        rows = {"scoreIdle": {"horde": pair, "alliance": {"n": 2, "1": 3, "2": 7}},
                "questChoice": {"count": 2, "signature": "6:string,number,number,number,boolean,number"},
                "achievementReward": {"count": 1, "signature": "2:secret,nil"},
                "TRADE_SHOW": {"signature": "1:private"},
                "TRADE_CURRENCY_CHANGED": {"signature": "0:"}}
        database = {"observations": {"here": {"revision": 1, "samples": rows}}}
        report = score.compare(database, "forever", "here")
        self.assertEqual(report["idleFallback"], {"horde": "zero-pair", "alliance": "different"})
        self.assertEqual(report["context"], {"questChoice": "same-shape", "achievementReward": "opaque",
                                             "TRADE_SHOW": "invalid", "TRADE_CURRENCY_CHANGED": "same-shape"})
        self.assertNotIn("private", json.dumps(report))
        self.assertNotIn("TRADE_SHOW", score.compare(database, "era", "here")["context"])
        self.assertFalse(report["nativeCredit"])
