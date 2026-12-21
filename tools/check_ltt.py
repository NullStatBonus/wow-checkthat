"""Verify the pinned embed and the final player addon ZIP."""
import argparse
import re
from hashlib import sha256
from pathlib import Path, PurePosixPath
from zipfile import ZipFile

import ltt_inventory

ROOT = Path(__file__).resolve().parents[1] / "CheckThat"
PREFIX = "Libs/LibThatThat-1.0/"
PIN = "58845a4b0d892063c194d34bf17003528eb77146"
CHECKSUMS = {
    "Libs/LibStub/LibStub.lua": "26401bc42c26d1d1b6f7ad9410aa464edcbe4d32d74ebadeeecd8c0110236f7d",
    PREFIX + "LibThatThat-1.0.lua": "1577cefe53ea1a07acdc72530846dde81cce25e82397be6767f6e24465030d83",
    PREFIX + "LICENSE": "97c6dbe62f6bdf1e6ef47d2a4a62d23536352e3b8361056fe184a61510d24e36",
    PREFIX + "Versions.lua": "a0463ce9c399b8705abccd99750739c39db04d676a7abc223f9bd9e2588d8b53",
}


def check(root):
    for name, expected in CHECKSUMS.items():
        if sha256((root / name).read_bytes()).hexdigest() != expected:
            raise ValueError(f"Pin mismatch: {name}")
    # Libs may provide compatibility code. Check presentation calls only in host Lua.
    renderer = re.compile(
        r"""['"](?:AceGUI|AceConfigDialog)-3\.0['"]|(?:StaticPopup_Show|UIDropDownMenu_Initialize)\s*\("""
        r"""|CreateFrame\s*\(\s*['"](?:EditBox|Slider|CheckButton|ScrollFrame)['"]"""
        r"""|CreateFrame\s*\(\s*['"]Button['"][^\n]*['"]UIPanelButtonTemplate['"]"""
    )
    for path in root.rglob("*.lua"):
        if "Libs" not in path.parts and renderer.search(path.read_text(encoding="utf-8-sig")):
            raise ValueError(f"Direct presentation call in {path.relative_to(root)}")
    modules = ltt_inventory.inventory(root)
    for client in ltt_inventory.CLIENTS:
        toc = root / f"{root.name}_{client}.toc"
        lines = (line.strip() for line in toc.read_text(encoding="utf-8-sig").splitlines())
        if next((line for line in lines if line and not line.startswith("#")), None) != "embeds.xml":
            raise ValueError(f"Load embeds.xml before {client} callers")
    if not modules or modules[0]["major"] != "LibThatThat-1.0" or modules[0]["revision"] != PIN or modules[0]["minor"] != 17:
        raise ValueError("Missing pinned LTT 1.0.17 in the two client manifests")


def verify_zip(root, archive):
    check(root)
    # BigWigs adds the repository LICENSE and changelog and records directories.
    expected = dict(ltt_inventory.shipping(root))
    expected.update({f"{root.name}/{name}": root.parent / name for name in ("LICENSE", "CHANGELOG.md")})
    directories = {str(parent) + "/" for name in expected for parent in PurePosixPath(name).parents}
    seen = set()
    with ZipFile(archive) as z:
        for entry in z.infolist():
            name = entry.filename
            parts = PurePosixPath(name).parts
            canonical = "/".join(parts) + ("/" if entry.is_dir() else "")
            if (not parts or parts[0] != root.name or ".." in parts or name != canonical
                    or "\\" in name or name.casefold() in seen or entry.external_attr >> 28 == 10):
                raise ValueError(f"Unsafe or duplicate archive entry: {name}")
            seen.add(name.casefold())
            if entry.is_dir():
                if name not in directories:
                    raise ValueError(f"Unexpected archive directory: {name}")
                continue
            path = expected.pop(name, None)
            if not path or z.read(entry) != path.read_bytes():
                raise ValueError(f"Unexpected or changed archive entry: {name}")
        if expected:
            raise ValueError(f"Missing archive entries: {sorted(expected)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archives", nargs="*", type=Path)
    args = parser.parse_args()
    try:
        check(ROOT)
        for archive in args.archives:
            verify_zip(ROOT, archive)
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
    print("Verified LTT 1.0.17 pin, both client manifests and requested archives")
