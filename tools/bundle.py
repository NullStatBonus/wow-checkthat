"""Copy the same runtime into the toolkit, plugin and installed skills."""
import os
from pathlib import Path
import shutil
import sys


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


if __name__ == "__main__":
    dest = Path(sys.argv[1])
    inputs = os.environ["BUNDLE"].split() + os.environ["BUNDLE_DIR"].split()
    for name, src in layout(Path.cwd(), inputs).items():
        (dest / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(src, dest / name)
    toc = Path("CheckThat/CheckThat_Vanilla.toc").read_text(encoding="utf-8")
    version = next(line.split(":", 1)[1].strip() for line in toc.splitlines() if line.startswith("## Version:"))
    if not version:
        sys.exit("Missing addon version")
    (dest / "VERSION").write_bytes((version + "\n").encode())
