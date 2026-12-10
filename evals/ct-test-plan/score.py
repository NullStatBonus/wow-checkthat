#!/usr/bin/env python3
"""Deterministic quality scorer for CheckThat plans produced by ct-test-plan."""

import argparse
import json
import os
import re
import shutil
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
if os.path.join(ROOT, "tools") not in sys.path:
    sys.path.insert(0, os.path.join(ROOT, "tools"))

import ct  # noqa: E402


def _max_sentence_words(plan):
    peak = 0
    for sec in ct.expand_cases(plan)["sections"]:
        for st in sec["steps"]:
            act = st.get("action") or {}
            if act.get("kind") != "copy-slash":
                act_text = act.get("text")
                items = act_text if isinstance(act_text, list) else ([act_text] if isinstance(act_text, str) else [])
                for item in items:
                    for s in ct._sentences(item):
                        peak = max(peak, len(re.findall(r"\S+", s)))
            exp = st.get("expect")
            items = exp if isinstance(exp, list) else ([exp] if isinstance(exp, str) else [])
            for item in items:
                for s in ct._sentences(item, strip_boilerplate=True):
                    peak = max(peak, len(re.findall(r"\S+", s)))
    return peak


def score_plan(path, addon_src=None, run_replay=True):
    plan = ct.load_yaml(path)
    errors = ct.validate(plan)
    toc = ct.find_toc(addon_src) if addon_src and hasattr(ct, "find_toc") else None
    all_warnings = []
    if toc:
        w = ct.version_lag_warning(plan, toc)
        if w:
            all_warnings.append(w)
    all_warnings += [f"{sid}: Run button sends {cmd}" for sid, cmd in ct.card_move_warnings(plan)]
    all_warnings += [f"{sid}: unlisted command {cmd}" for sid, cmd in ct.warnings(plan)]
    vw = ct.version_warning(plan)
    if vw:
        all_warnings.append(vw)
    all_warnings += ct.size_warnings(plan)
    all_warnings += ct.wording_warnings(plan)
    q_warnings = ct.quality_warnings(plan)
    all_warnings += q_warnings
    all_warnings += ct.reference_warnings(plan)
    all_warnings += ct.cleanup_warnings(plan)

    steps = [st for sec in ct.expand_cases(plan)["sections"] for st in sec["steps"]]
    steps_total = len(steps)
    steps_auto = sum(1 for st in steps if st.get("auto"))
    steps_manual = steps_total - steps_auto
    checklist_steps = sum(
        1 for st in steps
        if isinstance((st.get("action") or {}).get("text"), list) or isinstance(st.get("expect"), list)
    )
    auto_ratio = round(steps_auto / steps_total, 2) if steps_total else 0.0
    max_words = _max_sentence_words(plan)

    replay_ok = None
    if run_replay and not errors and shutil.which("luajit"):
        code, _ = ct.replay_flow(plan)
        replay_ok = (code == 0)

    lines_misses = None
    if addon_src and not errors:
        import contextlib
        import io
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = ct.main(["lines", path, "--addon-src", addon_src])
        lines_misses = 0 if rc == 0 else sum(1 for line in buf.getvalue().splitlines() if "miss:" in line or "not found" in line)

    passed = (
        len(errors) == 0
        and len(all_warnings) == 0
        and (replay_ok is not False)
        and (lines_misses in (None, 0))
    )
    return {
        "path": path,
        "purpose": plan.get("purpose"),
        "pass": passed,
        "errors": errors,
        "warnings": all_warnings,
        "quality_warnings": q_warnings,
        "steps_total": steps_total,
        "steps_auto": steps_auto,
        "steps_manual": steps_manual,
        "auto_ratio": auto_ratio,
        "checklist_steps": checklist_steps,
        "has_offline": bool(plan.get("offline")),
        "max_sentence_words": max_words,
        "replay_ok": replay_ok,
        "lines_misses": lines_misses,
    }


def main(argv=None):
    ap = argparse.ArgumentParser(description="Score generated CheckThat plan YAML files.")
    ap.add_argument("plans", nargs="+", help="Plan YAML files to score")
    ap.add_argument("--addon-src", help="Optional addon source folder for ct lines and TOC checks")
    ap.add_argument("--no-replay", action="store_true", help="Skip luajit replay-flow")
    ap.add_argument("--json", action="store_true", help="Emit JSON scorecard")
    args = ap.parse_args(argv)

    results = [score_plan(p, addon_src=args.addon_src, run_replay=not args.no_replay) for p in args.plans]
    if args.json:
        print(json.dumps(results, indent=2))
    else:
        for r in results:
            status = "PASS" if r["pass"] else "FAIL"
            print(
                f"{status:4s} {r['path']} | steps={r['steps_total']} "
                f"(auto={r['steps_auto']}, manual={r['steps_manual']}, ratio={r['auto_ratio']:.2f}) "
                f"checklists={r['checklist_steps']} max_words={r['max_sentence_words']} "
                f"errors={len(r['errors'])} warnings={len(r['warnings'])}"
            )
            for e in r["errors"]:
                print(f"  error: {e}")
            for w in r["warnings"]:
                print(f"  warning: {w}")
    return 0 if all(r["pass"] for r in results) else 1


if __name__ == "__main__":
    sys.exit(main())
