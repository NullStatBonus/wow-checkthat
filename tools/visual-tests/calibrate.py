"""Compare one private VisualCalibration batch with a fresh offline browser replay."""
import argparse
import base64
from functools import lru_cache
import json
import os
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import ct
from visual.session import private


@lru_cache(None)
def target(client):
    if client not in ct.CLIENT_ALIAS:
        raise ValueError("Unknown client")
    data = json.loads((ROOT / "tools/clients" / (client + ".json")).read_bytes())
    return data["interface"], data["build"]


def read_batch(path):
    if path.stat().st_size > 1024 * 1024:
        raise ValueError("Expected a VisualCalibration.lua file below 1 MiB")
    try:
        batch = ct.sv_json(path)["VisualCalibrationDB"]
    except (ValueError, KeyError, RecursionError) as exc:
        raise ValueError("Cannot read VisualCalibrationDB from the saved file") from exc
    return batch


def numbers(values, count):
    if (not isinstance(values, list) or len(values) != count or
            any(type(x) not in (int, float) or not -32768 <= x <= 32768 for x in values)):
        raise ValueError("Invalid calibration coordinates")
    return values


def normalize(batch, client):
    """Use panel-relative positions for coverage. A receiver ID alone proves no hit location."""
    if not isinstance(batch, dict) or type(batch.get("format")) is not int or batch["format"] != 1:
        raise ValueError("Expected calibration format 1")
    interface, _ = target(client)
    if type(batch.get("interface")) is not int or ct.toc_client(batch["interface"]) != client:
        raise ValueError("Saved data belongs to a different client")
    build = f'{batch["version"]}.{batch["build"]}'
    if not re.fullmatch(r"\d+\.\d+\.\d+\.\d+", build) or not re.fullmatch(r"[a-z]{2}[A-Z]{2}", batch["locale"]):
        raise ValueError("Unknown build or locale")
    w, h = numbers(batch["physical"], 2)
    scale, = numbers([batch["scale"]], 1)
    vw, vh = numbers(batch["viewport"], 2)
    if (type(w) is not int or type(h) is not int or min(w,h) < 400 or max(w,h) > 16384 or
            w*h > 40_000_000 or not .1 <= scale <= 3 or
            abs(vh*scale-768) > .1 or abs(vw*scale-768*w/h) > .1):
        raise ValueError("Inconsistent viewport, resolution or UI scale")
    left, bottom, width, height = numbers(batch["panel"]["rect"], 4)
    if any(abs(a-b) > .1 for a,b in zip((width,height,left+width/2,bottom+height/2), (520,402,vw/2,vh/2))):
        raise ValueError("Expected the centered 520 by 402 calibration panel")
    panel = [v*scale for v in (left, vh-bottom-height, width, height)]
    if min(panel) <= 0:
        raise ValueError("The panel must fit on the screen")
    text, = numbers([batch["clip"]["width"]], 1)
    tab = None if batch["tab"].get("unavailable") else numbers(batch["tab"]["rect"], 4)[2]
    if text <= 0 or (tab is not None and tab <= 0):
        raise ValueError("Invalid font or tab width")
    if not isinstance(batch["clicks"], list) or not 1 <= len(batch["clicks"]) <= 64:
        raise ValueError("Expected 1 to 64 recorded clicks")
    rows = ("plain", "level", "passive", "alpha", "inset")
    receivers = {"plain"} | {r + "-" + z for r in rows[1:] for z in ("low", "high")}
    needed = set(rows[:-1]) | {"inset edge", "inset center"}
    clicks = []
    for tap in batch["clicks"]:
        x, y = numbers(tap["cursor"], 2)
        dx, dy = x/scale-left-282, bottom+height-y/scale-40
        row = int(dy//44)
        if (tap["button"] != "LeftButton" or tap["id"] not in receivers or not 0 <= dx <= 208 or
                not 0 <= row < len(rows) or dy % 44 > 32):
            raise ValueError("Expected a left click inside a calibration button")
        section = rows[row]
        if section == "inset":
            section = "inset edge" if dx < 36 else "inset center"
        needed.discard(section)
        clicks.append([x, 768-y, tap["id"]])
    return dict(client=client, build=build, locale=batch["locale"], scale=scale, physical=[w,h],
                panel=panel, clicks=clicks, missing=sorted(needed), text=text, tab=tab,
                interfaceMatches=batch["interface"] == interface)


def status(data, hits):
    if [row[2] for row in data["clicks"]] != hits:
        return 1
    if (data["missing"] or data["build"] != target(data["client"])[1] or not data["interfaceMatches"]
            or data["locale"] != "enUS"):
        return 3
    return 0


def html(report):
    payload = json.dumps(report, allow_nan=False).replace("<", r"\u003c")
    return (HERE / "calibration.html").read_text(encoding="utf-8").replace("__CT_REPORT__", payload)


def run(command, env, payload=None):
    result = subprocess.run(command, input=payload, cwd=ROOT, env=env, timeout=150,
                            capture_output=True, text=True)
    if result.returncode:
        if "Cannot find module 'playwright'" in result.stderr:
            raise ValueError("Playwright unavailable. See docs/visual-setup.md")
        raise ValueError("Calibration failed. " + result.stderr.strip().split("\n")[0][:200])
    return json.loads(result.stdout)


def compare(data, native, out, art=None, wow=None, source="Saved game batch"):
    """Replay the saved coordinates in Chromium, then independently replay its input log in Lua."""
    out = out.resolve()
    out.mkdir(mode=0o700, parents=True, exist_ok=False)
    live = out / "live"
    screen = "{},{},{:.10f}".format(*data["physical"], data["scale"])
    env = dict(os.environ, CT_VISUAL_CALIBRATION_SCREEN=screen)
    tests = ROOT / "tests/visual-calibration/tests"
    config = dict(data, dir=str(live), python=sys.executable, tests=str(tests),
                  native=[str(p.resolve()) for p in native])
    replay = [sys.executable, "tools/ct.py", "test", "tests/visual-calibration",
              "--client", data["client"], "--strict", "--name", "visual calibration panel",
              "--pause-at", "ready", "--replay-input", str(live / "input.json"),
              "--render", str(out / "replay"), "--format", "json"]
    for name, path in (("art", art), ("wow", wow)):
        if path:
            config[name] = str(path.resolve())
            replay.extend(["--" + name, config[name]])
    browser = run(["node", str(HERE / "calibration.cjs")], env, json.dumps(config))
    result = run(replay, env)
    build = target(data["client"])[1]
    if (not result["ok"] or result["passed"] != 1 or result["builds"] != {data["client"]: build}
            or len(result["outputs"]) != 1):
        raise ValueError("Replay returned an unexpected test or build")
    log, = result["outputs"].values()
    fields = dict(re.findall(r"(\w+)=([^\s]+)", log))
    hits = browser["receivers"]
    if fields["receivers"].split(",") != hits or len(hits) != len(data["clicks"]):
        raise ValueError("Browser and replay disagree on click delivery")
    warnings = sorted(set(browser["warnings"]))
    if data["missing"]:
        warnings.insert(0, "Missing click positions — " + ", ".join(data["missing"]))
    if data["build"] != build or not data["interfaceMatches"] or data["locale"] != fields["locale"]:
        warnings.insert(0, f'Offline reference uses {build} and {fields["locale"]}. Compare across versions or locales with care.')
    clicks = [dict(x=x, y=y, expected=name, actual=hit) for (x,y,name), hit in zip(data["clicks"],hits)]
    measurements = []
    for label, key, field in (("Clipped label", "text", "width"), ("Tab width", "tab", "tabWidth")):
        width = browser[key+"Width"]
        measurements.append(dict(label=label, game=data[key], lua=float(fields[field]) if field in fields else None,
                                 browser=width/data["scale"] if width is not None else None))
    report = {k:data[k] for k in ("client","build","locale","scale","physical")}
    report.update(source=source, clicks=clicks, measurements=measurements, warnings=warnings, offlineBuild=build)
    code = status(data, hits)
    report["clickStatus"] = {0:"matched", 1:"different", 3:"incomplete"}[code]
    private(out / "measurements.json", json.dumps(report, indent=2, allow_nan=False) + "\n")
    images = ["data:image/png;base64," + base64.b64encode((live / f"{phase}.png").read_bytes()).decode()
              for phase in ("before", "after")]
    private(out / "compare.html", html(dict(report, native=browser["native"], rendered=images)))
    print(f'{report["clickStatus"]} · {sum(c["actual"]==c["expected"] for c in clicks)}/{len(clicks)} clicks · visual review required')
    print(out / "compare.html")
    return code


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--client", choices=ct.CLIENT_ALIAS, required=True)
    parser.add_argument("--saved", required=True, type=Path)
    parser.add_argument("--before", required=True, type=Path)
    parser.add_argument("--after", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path, help="new private comparison directory")
    parser.add_argument("--art", type=Path)
    parser.add_argument("--wow", type=Path)
    args = parser.parse_args()
    try:
        data = normalize(read_batch(args.saved),args.client)
        if args.before.samefile(args.after):
            raise ValueError("Choose two separate screenshots")
        return compare(data,[args.before,args.after],args.out,args.art,args.wow)
    except (OSError, KeyError, ValueError, TypeError, AttributeError, subprocess.TimeoutExpired) as exc:
        print("Unverified.", exc, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
