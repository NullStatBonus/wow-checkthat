"""Opt-in private scene files. No imports from the default test path."""
from collections import Counter
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent


def compare(args):
    command = ["node", str(HERE / "compare.cjs"), args.action, args.directory]
    if args.name:
        command.extend(["--name", args.name])
    if args.baselines:
        command.extend(["--baselines", args.baselines])
    try:
        return subprocess.run(command).returncode
    except OSError as exc:
        print("visual comparison needs Node and Playwright:", exc, file=sys.stderr)
        return 2


def private(path, content):
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as f:
        f.write(content)
    os.replace(f.name, path)


def page(data, script=""):
    html = (HERE / "viewer.html").read_text(encoding="utf-8")
    payload = json.dumps(data, separators=(",", ":")).replace("<", "\\u003c")
    return html.replace("</head>", script + "</head>").replace("__CT_DATA__", payload)


class Session:
    def __init__(self, args):
        self.args = args
        self.live = args.live or bool(args.replay_input)
        if args.watch or not (args.render or self.live):
            raise ValueError("visual options require --render DIR or --live without --watch")
        if args.capture_interval is not None and args.capture_interval < 1:
            raise ValueError("--capture-interval must be positive")
        if args.live and args.replay_input:
            raise ValueError("select either --live or --replay-input")
        if self.live:
            if not args.pause_at or not args.name or args.client == "both":
                raise ValueError("live input requires --name, --pause-at and one --client")
        elif args.pause_at:
            raise ValueError("--pause-at requires --live or --replay-input")
        self.dest = Path(args.render or "build/visual").resolve()
        self.dest.mkdir(mode=0o700, parents=True, exist_ok=True)
        self.check_output()
        # Invalidate the previous result before spawning any test processes.
        if (self.dest / "index.html").exists():
            private(self.dest / "index.html", page(dict(format=1, complete=False, runs=[])))
            private(self.dest / "scenes.json", '{"format":1,"complete":false,"runs":[]}')
        self.results = {}
        from .assets import Assets
        self.assets = Assets(args.folder, wow=args.wow, art=args.art)
        self.paused = False
        self.recording = None

    def check_output(self):
        index = self.dest / "index.html"
        outputs = [index, self.dest / "scenes.json"]
        if self.args.live:
            outputs.append(self.dest / "input.json")
        if any(p.exists() for p in outputs):
            if index.is_file() and not index.is_symlink():
                with index.open("rb") as f:
                    if b"<title>CheckThat " in f.read(512):
                        return
            raise ValueError("use a dedicated --render directory to avoid overwriting existing files")

    def job(self, index, client, path, directory):
        info = dict(client=client, path=str(Path(directory) / ("scenes-%d.jsonl" % index)),
                    file=os.path.relpath(path, self.args.tests or Path(self.args.folder) / "tests"))
        source = os.environ.get("CT_UI_SOURCE_" + client.upper())
        if source:
            info["source"] = source
        if self.live:
            info["pause"] = self.args.pause_at
        if self.args.capture_interval:
            info["interval"] = self.args.capture_interval / 1000
        return info

    def collect(self, index, job):
        path = Path(job["path"])
        if not path.exists():
            return
        if path.stat().st_size > 128 * 1024 * 1024:
            raise ValueError("capture exceeds 128 MiB per test file. Narrow --name.")
        runs = self.results[index] = []
        with path.open(encoding="utf-8") as stream:
            for line in stream:
                row = json.loads(line)
                if "name" in row:
                    runs.append(dict(row, client=job["client"], file=job["file"], steps=[], scenes=[]))
                else:
                    if "data" in row:
                        runs[-1]["scenes"].append(row.pop("data"))
                    runs[-1]["steps"].append(row)

    def data(self, runs, live=False):
        data = dict(format=1, live=live, runs=runs, assets={})
        self.assets.resolve(data)
        return data

    def run(self, command, folder, job, timeout):
        from .live import drive
        return drive(self, command, folder, job, timeout)

    def finish(self, results):
        runs = [r for i in sorted(self.results) for r in self.results[i] if r["steps"]]
        passed = all(row["ok"] for row in results)
        if runs:
            data = self.data(runs)
            expected = Counter((r["client"], r["name"]) for r in results)
            captured = Counter((r["client"], r["name"]) for r in runs)
            data["complete"] = (expected == captured and passed
                                and all(row["steps"][-1]["kind"] == "end" for row in runs)
                                and (not self.live or self.paused))
            private(self.dest / "scenes.json", json.dumps(data, separators=(",", ":")))
            private(self.dest / "index.html", page(data))
            print("Visual timeline:", self.dest / "index.html", file=sys.stderr)
        if self.live and not self.paused:
            raise ValueError("test never reached checkpoint " + self.args.pause_at)
        if not runs:
            raise ValueError("no visual scenes recorded")
        if passed and not data["complete"]:
            raise ValueError("incomplete visual capture: expected one finished timeline per Lua test")
        if self.recording is not None:
            private(self.dest / "input.json", json.dumps(self.recording, separators=(",", ":")))
