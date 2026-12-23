"""Lists where the fake client's stock windows differ from the game's, from CTProbeWindows readings.

    CT_PROBE_DUMP=1 luajit tests/test_level9_window_probe.lua > dump.txt
    python3 tools/window_probe_compare.py <game CTProbeWindows.lua> dump.txt

The game file is the addon's saved variables file. The dump holds one section per client; the one of the game file is used.
The login section lists the frames whose shown state just after login differs.
"missing frame" is a frame the game has and the fake client lacks; "extra frame" is the reverse. Rectangles on screen are
compared only when both used the same UIParent size and scale.
"""
import argparse
from collections import Counter
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ct  # noqa: E402

TOLERANCE = 1
HEADER = "--- CTProbeWindows "


def load(data):
    env = ct.sv_globals(data)
    top = {k: n for k, v in env.items() if (n := ct._sv_norm(v, 0)) is not None}
    out = []
    ct._sv_enc(top, out, 0)
    db = ct.json.loads("".join(out)).get("CTProbeWindowsDB")
    if not isinstance(db, dict):
        raise ValueError("no CTProbeWindowsDB in the file")
    return db


def read_game(path):
    return load(Path(path).read_bytes())


def read_sim(path, client):
    """The client's section of a test dump, or a plain saved variables file."""
    text = Path(path).read_text(encoding="utf-8")
    if HEADER not in text:
        return load(text.encode("utf-8"))
    match = re.search(r"^%s%s\n(.*?^\})$" % (re.escape(HEADER), re.escape(client)), text, re.M | re.S)
    if not match:
        raise ValueError("the dump has no section for %s" % client)
    return load(match.group(1).encode("utf-8"))


def far(a, b):
    """True when two numbers, or two lists of numbers, differ by more than the tolerance. Unknown values are not compared."""
    if isinstance(a, list) and isinstance(b, list):
        return len(a) != len(b) or any(far(x, y) for x, y in zip(a, b))
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return abs(a - b) > TOLERANCE
    return False


def anchors(game, sim):
    """'anchor' when a point or its target differs, 'offset' when only the offsets do, else None."""
    a, b = game.get("points"), sim.get("points")
    if a is None or b is None:
        return None
    a, b = a or [], b or []
    if len(a) != len(b):
        return "anchor"
    key = lambda p: tuple(map(str, p[:3]))
    a, b = sorted(a, key=key), sorted(b, key=key)
    if any(key(x) != key(y) for x, y in zip(a, b)):
        return "anchor"
    if any(far(x[3:5], y[3:5]) for x, y in zip(a, b)):
        return "offset"
    return None


def frame_diffs(game, sim, same_screen):
    absent = lambda r: not r or r.get("missing")
    if game and game.get("forbidden") or sim and sim.get("forbidden"):
        return []
    if absent(game) or absent(sim):
        if absent(game) and absent(sim):
            return []
        return [("extra frame", "")] if absent(game) else [("missing frame", "")]
    out = []
    for field in ("shown", "visible"):
        a, b = game.get(field), sim.get(field)
        if a != b and "secret" not in (a, b) and a is not None and b is not None:
            out.append(("shown state", "%s game %s, sim %s" % (field, a, b)))
            break
    if far(game.get("size"), sim.get("size")):
        out.append(("size", "game %s, sim %s" % (game["size"], sim["size"])))
    kind = anchors(game, sim)
    if kind:
        out.append((kind, "game %s, sim %s" % (game["points"], sim["points"])))
    elif same_screen and far(game.get("rect"), sim.get("rect")):
        out.append(("offset", "rect game %s, sim %s" % (game["rect"], sim["rect"])))
    return out


def compare(game, sim):
    """Rows of (window, path, kind, detail), sorted by window, and the windows only one side read."""
    def same(x, y):
        return not far(*[[ui.get(k, 0) for k in ("width", "height")] for ui in (x, y)]) \
            and abs(x.get("scale", 0) - y.get("scale", 0)) < 0.001

    a, b = game.get("windows") or {}, sim.get("windows") or {}
    rows, all_same = [], True
    for wid in sorted(set(a) & set(b)):
        fa, fb = a[wid].get("frames") or {}, b[wid].get("frames") or {}
        same_screen = same(*[w.get("ui") or db.get("ui") or {} for w, db in ((a[wid], game), (b[wid], sim))])
        all_same = all_same and same_screen
        for path in sorted(set(fa) | set(fb)):
            rows += [(wid, path, kind, detail) for kind, detail in frame_diffs(fa.get(path), fb.get(path), same_screen)]
    return rows, sorted(set(a) - set(b)), sorted(set(b) - set(a)), all_same


def login_diffs(game, sim):
    """Rows of (name, game state, sim state) for the frames whose state just after login differs."""
    a, b = game.get("login") or {}, sim.get("login") or {}
    if not a or not b:
        return []
    return [(name, a.get(name, "not listed"), b.get(name, "not listed")) for name in sorted(set(a) | set(b))
            if a.get(name) != b.get(name) and "secret" not in (a.get(name), b.get(name))]


def report(game, sim):
    rows, game_only, sim_only, same_screen = compare(game, sim)
    out = ["client %s, game build %s" % (game.get("client"), game.get("build"))]
    if not same_screen:
        out.append("screen differs for some windows (game %s, sim %s at login): their screen rectangles are not compared" % (game.get("ui"), sim.get("ui")))
    window = None
    for wid, path, kind, detail in rows:
        if wid != window:
            window = wid
            out.append("\n== %s (%d differences)" % (wid, sum(r[0] == wid for r in rows)))
        out.append(("  %-13s %s  %s" % (kind, path, detail)).rstrip())
    if game_only:
        out.append("\nnot read by the fake client: " + ", ".join(game_only))
    if sim_only:
        out.append("not read in the game: " + ", ".join(sim_only))
    login = login_diffs(game, sim)
    if login:
        out.append("\n== login state (%d differences)" % len(login))
        out += ["  %s  game %s, sim %s" % row for row in login]
    for side, db in (("game", game), ("sim", sim)):
        if not db.get("login"):
            out.append("the %s reading has no login snapshot" % side)
    counts = Counter(r[2] for r in rows)
    counts.update(["login"] * len(login))
    out.append("\ntotal %d differences: %s" % (len(rows) + len(login), ", ".join("%s %d" % c for c in sorted(counts.items())) or "none"))
    return "\n".join(out)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("game")
    parser.add_argument("sim")
    args = parser.parse_args(argv)
    try:
        game = read_game(args.game)
        print(report(game, read_sim(args.sim, game.get("client"))))
    except (OSError, ValueError) as err:
        print("error:", err, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
