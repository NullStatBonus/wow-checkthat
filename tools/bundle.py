"""Copy the same runtime into the toolkit, plugin and installed skills."""
import os
from pathlib import Path
import shutil
import subprocess
import sys

COMMIT = "SOURCE_COMMIT"


def layout(root, names):
    """Map distributed paths to checkout sources, including the lean CTProbe entry."""
    files = {}
    for name in names:
        path = root / name
        for item in path.rglob("*") if path.is_dir() else (path,):
            if item.is_dir() or "__pycache__" in item.parts or item.name == ".DS_Store":
                continue
            rel = item.relative_to(root).as_posix()
            target = Path(rel.replace("tools/ctprobe/author/", "tools/ctprobe/", 1))
            if target in files:
                raise ValueError(f"Duplicate bundle path: {target}")
            files[target] = item
    return files


def source_commit(root, packed=()):
    """"<full commit>", or "<full commit> modified" when a tracked file differs from it or a packed file is not in Git.
    None when root is not a Git checkout."""
    def git(*args):
        done = subprocess.run(["git", *args], cwd=root, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        return done.stdout.decode("utf-8", "replace").strip() if done.returncode == 0 else None
    try:
        top = git("rev-parse", "--show-toplevel")
        if not top or os.path.realpath(top) != os.path.realpath(root):  # a copy without Git inside another repository
            return None
        commit, changed = git("rev-parse", "HEAD"), git("status", "--porcelain", "--untracked-files=no")
        tracked = set((git("ls-files", "-z") or "").split("\0")) if packed else set()
        if changed == "" and any(Path(p).relative_to(root).as_posix() not in tracked for p in packed):
            changed = "a packed file is not in Git"
    except OSError:
        return None
    return commit and commit + (" modified" if changed or changed is None else "")


if __name__ == "__main__":
    dest = Path(sys.argv[1])
    inputs = os.environ["BUNDLE"].split() + os.environ["BUNDLE_DIR"].split()
    files = layout(Path.cwd(), inputs)
    for name, src in files.items():
        (dest / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(src, dest / name)
    toc = Path("CheckThat/CheckThat_Vanilla.toc").read_text(encoding="utf-8")
    version = next(line.split(":", 1)[1].strip() for line in toc.splitlines() if line.startswith("## Version:"))
    if not version:
        sys.exit("Missing addon version")
    (dest / "VERSION").write_bytes((version + "\n").encode())
    commit = source_commit(Path.cwd(), files.values())
    if commit:  # VERSION stays the addon version: downloads and version checks read it
        (dest / COMMIT).write_bytes((commit + "\n").encode())
