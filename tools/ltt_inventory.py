# LibThatThat 1.0.16, 617f688f80f56a14695883863dc699a361852948, MIT.
# Upstream tools/inventory.py. See CheckThat/Libs/LibThatThat-1.0/LICENSE.
"""Inspect a trusted staged addon and verify its final ZIP without extracting it."""
import argparse
from hashlib import sha256
import json
from pathlib import Path, PurePosixPath
import re
from xml.etree import ElementTree
from zipfile import ZipFile, ZIP_DEFLATED

CLIENTS = {"Vanilla": 11509, "Camelot": 16001}
STUB = "Libs/LibStub/LibStub.lua"
LTT = "LibThatThat-1.0"
ITEM_BASE = "AceGUI-3.0-DropDown-ItemBase"
VERSIONS = f"Libs/{LTT}/Versions.lua"
DECL = re.compile(rb'local\s+\w*MAJOR\s*,\s*\w*MINOR\s*=\s*["\x27]([^"\x27]+)["\x27]\s*,\s*(\d+)')


def paths(root):
    files = {}
    seen = set()
    for p in root.rglob("*"):
        name = p.relative_to(root).as_posix()
        if p.is_symlink() or name.casefold() in seen or "\\" in name:
            raise ValueError(f"Unsafe or ambiguous path: {name}")
        seen.add(name.casefold())
        if p.is_file():
            files[name] = p
    return files


def libraries(root, files, client, interface):
    toc = files.get(f"{root.name}_{client}.toc")
    if not toc:
        raise ValueError(f"Missing {client} manifest")
    lines = [line.strip() for line in toc.read_text(encoding="utf-8-sig").splitlines()]
    if f"## Interface: {interface}" not in lines:
        raise ValueError(f"Incorrect interface in {toc}")
    seen = set()
    order = []

    def visit(name):
        path = files.get(name)
        if not path or name in seen:
            raise ValueError(f"{client} missing, mis-cased or repeated file: {name}")
        seen.add(name)
        if name.lower().endswith(".xml"):
            for node in ElementTree.parse(path).iter():
                if node.tag.split("}")[-1] in ("Script", "Include") and "file" in node.attrib:
                    child = node.attrib["file"].replace("\\", "/")
                    visit(str(PurePosixPath(name).parent / child))
        elif name.startswith("Libs/"):
            order.append(name)

    for line in lines:
        if line and not line.startswith("#"):
            visit(line.replace("\\", "/"))
    if not order or order[0] != STUB or not re.search(rb'LIBSTUB_MINOR\s*=\s*"LibStub",\s*2\b', files[STUB].read_bytes()):
        raise ValueError("Load one compatible LibStub first")
    return order


def modules(root):
    files = paths(root)
    era, forever = [libraries(root, files, *client) for client in CLIENTS.items()]
    if era != forever:
        raise ValueError("Library order differs between manifests")
    if VERSIONS in era and (f"Libs/{LTT}/{LTT}.lua" not in era or era[1:3] != [f"Libs/{LTT}/{LTT}.lua", VERSIONS]):
        raise ValueError("Load LTT and Versions.lua immediately after LibStub")
    revision = None
    for source in ("Libs/VERSIONS.txt", "Libs/PROVENANCE.md"):
        if source in files:
            match = re.search(r"Commit:\s+([0-9a-f]{40})\b", files[source].read_text())
            if match:
                revision = match[1]
    pins = {}
    for name in era[1:]:
        path = files[name]
        major = path.stem
        if name == VERSIONS:
            continue
        raw = path.read_bytes()
        if "/widgets/" in name:
            if b"LibStub:NewLibrary" not in raw:
                continue
            match = re.search(rb'local ItemBase = \{.*?version = (\d+),', raw, re.S)
            if not match or ITEM_BASE.encode() not in raw:
                raise ValueError(f"Unrecognized widget library: {name}")
            major, minor = ITEM_BASE, int(match[1])
        elif major == LTT:
            match = re.search(rb'NewLibrary\("LibThatThat-1.0",\s*(\d+)\)', raw)
            if not match or VERSIONS not in era or era.index(VERSIONS)<era.index(name) or f"Libs/{LTT}/LICENSE" not in files:
                raise ValueError("Incomplete LTT embed")
            minor = int(match[1])
        elif major == "LibDeflate":
            match = re.search(rb'local _MINOR = (\d+)', raw)
            if not match or "Libs/LibDeflate/LICENSE.txt" not in files:
                raise ValueError("Incomplete LibDeflate embed")
            minor = int(match[1])
        else:
            match = DECL.search(raw)
            if not match or match[1].decode() != major:
                raise ValueError(f"Unknown library declaration: {name}")
            minor = int(match[2])
        if major in pins or major == "LibStub":
            raise ValueError(f"Duplicate module: {major}")
        pins[major] = (minor, raw, None if major in (LTT,"LibDeflate") else revision)
    if any(k.startswith(("Ace","CallbackHandler")) for k in pins):
        if not ({"Libs/LICENSE.txt","Libs/LICENSE-Ace3.txt"} & files.keys()):
            raise ValueError("Missing Ace license")
        if next((k for k in pins if k != LTT), None) != "CallbackHandler-1.0":
            raise ValueError("Load CallbackHandler before Ace modules")
    return pins


def inventory(root):
    pins = modules(root)
    if LTT in pins:
        data = (root / VERSIONS).read_text()
        entries = re.findall(r'\{major="([^"]+)", minor=(\d+), sha256="([a-f0-9]{64})"(?:, revision="([a-f0-9]{40})")?\}', data)
        # Historical host manifests omitted AceGUI's internal registration.
        declared = [e[0] for e in entries]
        if declared != list(pins) and not (pins[LTT][0] < 9 and declared == [k for k in pins if k != ITEM_BASE]):
            raise ValueError("Stale dependency list or order")
        for major, version, digest, revision in entries:
            minor, raw, source = pins[major]
            if int(version)!=minor or digest!=sha256(raw).hexdigest() or (source and source!=revision):
                raise ValueError(f"Stale metadata for {major}")
            pins[major] = (minor, raw, revision or None)
    return [dict(major=k, minor=v, sha256=sha256(raw).hexdigest(), revision=rev)
            for k,(v,raw,rev) in pins.items()]


def shipping(root):
    inventory(root)
    for name, path in sorted(paths(root).items()):
        excluded = {"tests", "tools", ".git", ".github", "__pycache__", "build"}
        if (any(p.lower() in excluded for p in path.relative_to(root).parts)
                or path.suffix.lower() in (".py", ".pyc", ".zip")):
            raise ValueError(f"Development file: {name}")
        yield f"{root.name}/{name}", path


def verify(root, archive):
    expected = dict(shipping(root))
    with ZipFile(archive) as z:
        for info in z.infolist():
            name = info.filename
            path = expected.pop(name, None)
            if (not path or (info.external_attr >> 28)==10 or info.file_size!=path.stat().st_size
                    or z.read(info)!=path.read_bytes()):
                raise ValueError(f"Unexpected or changed archive entry: {name}")
    if expected:
        raise ValueError(f"Missing entries: {sorted(expected)}")


def package(root, archive):
    contents = list(shipping(root))
    with ZipFile(archive, "x", ZIP_DEFLATED) as z:
        for name,path in contents:
            z.write(path,name)
    verify(root,archive)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("addon",type=Path)
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--verify",type=Path)
    action.add_argument("--package",type=Path)
    args=parser.parse_args()
    if args.package:
        package(args.addon,args.package)
    elif args.verify:
        verify(args.addon,args.verify)
    print(json.dumps(inventory(args.addon),indent=2))
