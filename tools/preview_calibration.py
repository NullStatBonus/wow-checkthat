"""Run a single private Forever comparison without updating fixtures or earning credit."""
import argparse
import json
from pathlib import Path
import re
import tempfile

import ct
import verify_toolkit


def replay(data, group, area, name):
    if not re.fullmatch(r"[A-Z]+[0-9]+", group) or not re.fullmatch(r"[a-z0-9_]+", area):
        raise ValueError("invalid group or calibration area")
    rows = {key: row for key, row in data["gaps"].get(group, {}).items()
            if row.get("sourceBuild") == data["build"]}
    if not rows:
        raise ValueError("no current readings for " + group)
    with tempfile.TemporaryDirectory() as tmp:
        log = Path(tmp) / "preview.log"
        snapshot = {"forever": {"build": data["build"], "gaps": {group: rows}}}
        (Path(tmp) / (group + ".json")).write_text(json.dumps(snapshot, allow_nan=False))
        env = verify_toolkit.packaged_env()
        env.pop("CT_CALIBRATION_LOG", None)
        env["CT_CALIBRATION_DIR"] = tmp
        result = ct.run_luajit(["-e", 'package.loaded["checkthat.preview"] = os.getenv("CT_CALIBRATION_DIR") .. "/preview.log"',
                                f"tests/test_level9_{area}_calibration.lua", name], cwd=ct.ROOT, env=env)
        return result.returncode == 0 and log.exists() and "preview forever " + group in log.read_text().splitlines()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source")
    parser.add_argument("group")
    parser.add_argument("area")
    parser.add_argument("name")
    args = parser.parse_args()
    try:
        data = ct.probe_gaps(args.source).get("forever")
        if not data:
            raise ValueError("no Forever observations")
        ok = replay(data, args.group, args.area, args.name)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print("Diagnostic only, no credit. Forever", data["build"], args.group, "matched" if ok else "failed")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
