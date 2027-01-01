"""Offline visual resources. Only the explicitly selected addon and local roots are read."""
import base64
import ctypes
import ctypes.util
import hashlib
import io
import json
import os
from pathlib import Path
import re
import struct
import tempfile
import zlib


LIMIT = 32 * 1024 * 1024
FONTS = {b"\x00\x01\x00\x00": "font/ttf", b"OTTO": "font/otf", b"wOFF": "font/woff", b"wOF2": "font/woff2"}
PNG = b"\x89PNG\r\n\x1a\n"
CLIENTS = {"era": "_classic_era_", "forever": "_forever_"}
# Both captures use identical font bytes. A replacement can use the same filename.
FRIZ_SHA256 = "73de74d5d63690f29c7f97a9225edc8bd6f89e5103806af3714e4d7bfb9474e9"


# Interface\\Buttons\\WHITE8X8, the plain white square that addons color. It needs no game files. (An uncompressed 8 by 8 TGA.)
WHITE = struct.pack("<3B5x4H2B", 0, 0, 2, 0, 0, 8, 8, 32, 8) + b"\xff" * 256


def _relative(name):
    if isinstance(name, str) and 0 < len(name) <= 512 and not re.search(r"[\x00-\x1f:*?]", name):
        path = name.replace("\\", "/")
        if all(p not in ("", ".", "..") for p in path.split("/")):
            return path


def _find(root, name):
    """WoW paths ignore case. Never follow a link outside the supplied directory."""
    if root.is_symlink() or not _relative(name):
        return None
    p = root
    for part in name.split("/"):
        child = p / part
        if not child.exists() and p.is_dir():
            child = next((f for f in p.iterdir() if f.name.casefold() == part.casefold()), child)
        if child.is_symlink():
            return None
        p = child
    return p if p.is_file() else None


def _product(wow, build):
    info = _find(wow, ".build.info")
    if not info or not (wow / "Data").is_dir():
        return None
    with info.open(encoding="utf-8-sig") as src:
        columns = [col.split("!")[0] for col in src.readline().strip().split("|")]
        for line in src:
            row = dict(zip(columns, line.strip().split("|")))
            version = row.get("Version", "")
            product = row.get("Product", "")
            if (row.get("Active") == "1" and build in (version, version.split(".")[-1])
                    and re.fullmatch("[a-zA-Z0-9_]+", product)):
                return product


class Casc:
    """CascLib 3 ANSI API. Open local storage for one product, never online storage."""
    @staticmethod
    def library():
        lib = os.environ.get("CT_CASCLIB")
        if lib and not os.path.isabs(lib):
            raise ValueError("CT_CASCLIB must be an absolute path")
        lib = lib or ctypes.util.find_library("CascLib") or ctypes.util.find_library("casc")
        if not lib:
            raise OSError("CascLib unavailable")
        dll = (ctypes.WinDLL if os.name == "nt" else ctypes.CDLL)(lib)
        ptr, u32, out = ctypes.c_void_p, ctypes.c_uint32, ctypes.POINTER
        signatures = {
            "CascOpenStorage": [ctypes.c_char_p, u32, out(ptr)],
            "CascOpenFile": [ptr, ptr, u32, u32, out(ptr)],
            "CascGetFileSize64": [ptr, out(ctypes.c_uint64)],
            "CascReadFile": [ptr, ptr, u32, out(u32)],
            "CascCloseFile": [ptr], "CascCloseStorage": [ptr],
        }
        for name, args in signatures.items():
            function = getattr(dll, name)
            function.argtypes, function.restype = args, ctypes.c_bool
        return dll

    def __init__(self, wow, product):
        self.lib = self.library()
        self.handle = ctypes.c_void_p()
        if "*" in str(wow) or not self.lib.CascOpenStorage(os.fsencode(f"{wow}*{product}"), 0, ctypes.byref(self.handle)):
            raise OSError("CascOpenStorage failed")

    def read(self, ref):
        fh = ctypes.c_void_p()
        # CASC_OPEN_BY_FILEID passes the file data ID as a pointer-sized value.
        by_id = isinstance(ref, int)
        key = ref if by_id else ref.replace("/", "\\").encode()
        if not self.lib.CascOpenFile(self.handle, key, 0, 3 if by_id else 0, ctypes.byref(fh)):
            return
        try:
            size, count = ctypes.c_uint64(), ctypes.c_uint32()
            if self.lib.CascGetFileSize64(fh, ctypes.byref(size)) and 0 < size.value <= LIMIT:
                buf = ctypes.create_string_buffer(size.value)
                if self.lib.CascReadFile(fh, buf, size.value, ctypes.byref(count)) and count.value == size.value:
                    return buf.raw
        finally:
            self.lib.CascCloseFile(fh)

    def close(self):
        self.lib.CascCloseStorage(self.handle)


def _tga32(raw):
    """Uncompressed true-color TGA, with optional ID and either image origin."""
    width, height, _, descriptor = struct.unpack_from("<HHBB", raw, 12)
    alpha_bits = descriptor & 15
    start = 18 + raw[0]
    stride = width * 4
    if (raw[1] != 0 or alpha_bits not in (0, 8) or descriptor & 0xc0
            or not 0 < width * height <= 16_777_216
            or not start + stride * height <= len(raw) <= LIMIT):
        return None, None
    rows = range(height) if descriptor & 32 else range(height - 1, -1, -1)
    step = -1 if descriptor & 16 else 1
    scanlines = bytearray()
    for y in rows:
        bgra = raw[start + y * stride:start + (y + 1) * stride]
        rgba = bytearray(stride)
        for channel, source in enumerate((2, 1, 0, 3)):
            rgba[channel::4] = bgra[source::4][::step]
        if not alpha_bits:
            rgba[3::4] = b"\xff" * width
        scanlines.append(0)  # PNG filter: None
        scanlines.extend(rgba)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return "image/png", PNG + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(scanlines)) + chunk(b"IEND", b"")


def _convert(raw, font):
    if font:
        return FONTS.get(raw[:4]), raw
    if raw.startswith(PNG):
        if (raw[12:16] == b"IHDR" and raw[-8:-4] == b"IEND" and
                0 < int.from_bytes(raw[16:20], "big") * int.from_bytes(raw[20:24], "big") <= 16_777_216):
            return "image/png", raw
        return None, None
    if len(raw) >= 18 and raw[2] == 2 and raw[16] == 32:
        return _tga32(raw)
    try:
        from PIL import Image
    except ImportError:
        return None, None
    try:
        # BLP2 uncompressed BGRA8 is not supported by Pillow's BLP decoder.
        if raw[:11] == b"BLP2\x01\x00\x00\x00\x03\x08\x08":
            width = int.from_bytes(raw[12:16], "little")
            height = int.from_bytes(raw[16:20], "little")
            offset = int.from_bytes(raw[20:24], "little")
            size = int.from_bytes(raw[84:88], "little")
            if (not 0 < width * height <= 16_777_216 or offset < 1172
                    or size != width * height * 4 or offset + size > len(raw)):
                return None, None
            with Image.frombytes("RGBA", (width, height), raw[offset:offset + size], "raw", "BGRA") as img:
                buf = io.BytesIO()
                img.save(buf, format="PNG")
                return "image/png", buf.getvalue()
        with Image.open(io.BytesIO(raw), formats=["BLP", "TGA"]) as img:
            if img.width * img.height > 16_777_216:
                return None, None
            buf = io.BytesIO()
            img.convert("RGBA").save(buf, format="PNG")
            return "image/png", buf.getvalue()
    except (Image.DecompressionBombError, OSError, ValueError, SyntaxError, NotImplementedError, IndexError):
        return None, None


def _cached(folder, raw, font):
    if any(p.is_symlink() for p in (folder, folder.parent, folder.parents[1], folder.parents[2])):
        return _convert(raw, font)
    key = hashlib.sha256(raw).hexdigest() + (".font" if font else ".png")
    target = folder / key
    if target.is_file() and not target.is_symlink() and target.stat().st_size <= LIMIT:
        data = target.read_bytes()
        if (font and data == raw) or (not font and data.startswith(PNG)):
            return _convert(data, font)
    mime, data = _convert(raw, font)
    if mime and len(data) <= LIMIT:
        temp = None
        try:
            folder.mkdir(mode=0o700, parents=True, exist_ok=True)
            with tempfile.NamedTemporaryFile(dir=folder, delete=False) as temp:
                temp.write(data)
            os.replace(temp.name, target)
        except OSError:
            # A read-only cache cannot prevent rendering.
            if temp is not None:
                Path(temp.name).unlink(missing_ok=True)
        return mime, data
    return None, None


class Assets:
    def __init__(self, addon_dir, wow=None, art=None):
        self.addon = Path(addon_dir).resolve()
        self.wow = Path(wow).expanduser().resolve() if wow else None
        self.art = Path(art).expanduser().resolve() if art else None
        self.cache = Path(os.getenv("XDG_CACHE_HOME") or Path.home() / ".cache") / "checkthat/visual"
        self.atlases, self.stores, self.resolved, self.listfiles = {}, {}, {}, {}
        self.products = {}
        self.inputs = {}

    def close(self):
        for store in self.stores.values():
            if store:
                store.close()
        self.stores.clear()

    def _atlas(self, client, name):
        if client not in self.atlases:
            file = Path(__file__).resolve().parents[1] / "recordings" / (client + "-atlases.json")
            records = json.loads(file.read_text(encoding="utf-8"))["atlases"] if file.is_file() else {}
            self.atlases[client] = {k.lower(): v for k, v in records.items()}
        return self.atlases[client].get(name.lower())

    def _alias(self, root, ref):
        if root not in self.listfiles:
            index = self.listfiles[root] = {}
            path = _find(root, "listfile.csv")
            if path:
                with path.open(encoding="utf-8-sig", errors="replace") as f:
                    for line in f:
                        fid, _, name = line.strip().partition(";")
                        if (fid.isdecimal() and len(fid) <= 10 and 0 < int(fid) < 0xFFFFFFFF
                                and name.lower().startswith(("interface/", "fonts/", "interface\\", "fonts\\"))
                                and _relative(name)):
                            name = _relative(name)
                            index[int(fid)] = name
                            index[name.lower()] = int(fid)
        return self.listfiles[root].get(ref if isinstance(ref, int) else ref.lower())

    def _read(self, client, build, ref, font):
        exts = ("ttf", "otf", "woff", "woff2") if font else ("blp", "png", "tga")
        if isinstance(ref, int) and not isinstance(ref, bool):
            if not 0 < ref < 0xFFFFFFFF:
                return
            refs = [ref]
        else:
            path = _relative(ref)
            if not path:
                return
            ext = Path(path).suffix.lower().lstrip(".")
            if ext and ext not in exts:
                return
            prefix = f"Interface/AddOns/{self.addon.name}/"
            if path.casefold().startswith(prefix.casefold()):
                name = path[len(prefix):]
                for file in [name] if ext else [name + "." + e for e in exts]:
                    item = _find(self.addon, file)
                    if item and item.stat().st_size <= LIMIT:
                        return item.read_bytes()
            refs = [path if ext else path + "." + exts[0]]
        roots = []
        if self.art:
            roots.extend([self.art / client / build, self.art / client, self.art])
        if self.wow and build not in self.products:
            self.products[build] = _product(self.wow, build)
        product = self.products.get(build)
        if product:
            roots.append(self.wow / CLIENTS[client])
        for root in roots:
            if not root.is_dir() or root.parent.is_symlink():
                continue
            # Never search a game installation's settings, screenshots or other private folders.
            if (root.parent == self.wow and isinstance(refs[0], str)
                    and not refs[0].lower().startswith(("interface/", "fonts/"))):
                continue
            alias = self._alias(root, refs[0])
            if alias and alias not in refs:
                refs.append(alias)
            for item in refs:
                base = str(item) if isinstance(item, int) else item.rsplit(".", 1)[0]
                names = [base + "." + ext for ext in exts]
                if isinstance(item, str) and item.lower().endswith(tuple("." + e for e in exts)):
                    names.insert(0, item)
                for name in dict.fromkeys(names):
                    file = _find(root, name)
                    if file and file.stat().st_size <= LIMIT:
                        return file.read_bytes()
        if product:
            if build not in self.stores:
                self.stores[build] = Casc(self.wow, product)
            for item in refs:
                raw = self.stores[build].read(item)
                if raw:
                    return raw

    def _read_input(self, key):
        raw = None
        try:
            raw = self._read(*key)
        except (OSError, ValueError, AttributeError):
            pass
        if raw is None and isinstance(key[2], str) and re.fullmatch(
                r"interface/buttons/white8x8(\.(blp|tga|png))?", key[2].replace("\\", "/"), re.I):
            raw = WHITE
        self.inputs[key] = hashlib.sha256(raw).hexdigest() if raw is not None else None
        return raw

    def input_receipt(self):
        return dict(self.inputs)

    def check_receipt(self, receipt):
        fresh = Assets(self.addon, self.wow, self.art)
        try:
            for key, digest in receipt.items():
                fresh._read_input(key)
                if fresh.inputs[key] != digest:
                    raise ValueError(f"Visual input changed for {key[0]} build {key[1]}")
        finally:
            fresh.close()

    def _resolve(self, client, build, ref, font):
        if type(ref) not in (str, int):
            return None
        key = client, build, ref, font
        if key not in self.resolved:
            self.resolved[key] = None
            try:
                raw = self._read_input(key)
                if raw:
                    mime, data = _cached(self.cache / client / build, raw, font)
                    if mime:
                        self.resolved[key] = (hashlib.sha256(data).hexdigest(),
                                              f"data:{mime};base64," + base64.b64encode(data).decode("ascii"))
            except (OSError, ValueError, AttributeError):
                pass  # Missing, unreadable or unsupported sources are explicit scene gaps.
        return self.resolved[key]

    def resolve(self, data):
        assets = data.setdefault("assets", {})
        for run in data["runs"]:
            client, build = run["client"], str(run.get("build") or "unknown")
            if client not in CLIENTS or len(build) > 48 or not re.fullmatch(r"unknown|\d+(?:\.\d+)*", build):
                raise ValueError("invalid visual client or build")
            for scene in run["scenes"]:
                for node in scene["nodes"]:
                    texture = node.get("texture")
                    if isinstance(node.get("atlas"), str) and node["atlas"]:
                        record = self._atlas(client, node["atlas"]) or {}
                        # Era sheet 4707839 has two uniform strips with one-pixel gutters.
                        # Restrict the inferred coordinates to the original stock panel slices.
                        if not record and client == "era" and build == "1.15.9.71313" and node.get("panelSlice"):
                            strip = {"_uiframe-activetab-center": (1, 43), "_uiframe-tab-center": (45, 81)}.get(node["atlas"])
                            if strip:
                                record = dict(file=4707839, leftTexCoord=0, rightTexCoord=1/64,
                                              topTexCoord=strip[0]/256, bottomTexCoord=strip[1]/256)
                                self._gap(node, "Inferred Era tab strip")
                        texture = record.get("file") or record.get("filename")
                        if not texture:
                            self._gap(node, "missing atlas")
                        elif not node.get("uv") or node["uv"] == [0, 1, 0, 1]:
                            uv = [record.get(k + "TexCoord") for k in ("left", "right", "top", "bottom")]
                            if (all(type(c) in (float, int) and 0 <= c <= 1 for c in uv)
                                    and uv[0] != uv[1] and uv[2] != uv[3]):
                                node["uv"] = uv
                            else:
                                # Partial harvest rows must never draw the entire atlas sheet.
                                texture = None
                                self._gap(node, "missing atlas coordinates")
                    for ref, field in ((texture, "asset"), (node.get("font"), "fontAsset")):
                        if ref is None:
                            continue
                        value = self._resolve(client, build, ref, field == "fontAsset")
                        if value:
                            node[field], assets[value[0]] = value
                            # W7, widget and panel samples support this estimate at 10–45 physical pixels.
                            # Keep the requested size and Lua layout unchanged.
                            if (field == "fontAsset" and value[0] == FRIZ_SHA256
                                    and (client == "forever" or build == "1.15.9.71313")):
                                scale, size = scene.get("pixelScale"), node.get("size")
                                if scale and size and 9.5 <= size * scale < 45.5:
                                    line = int(size * scale + .5)
                                    node["fontEstimate"] = {"size": (line + 1) / scale, "lineHeight": line / scale}
                        else:
                            self._gap(node, "missing texture" if field == "asset" else "missing font")

    @staticmethod
    def _gap(node, text):
        if text not in node.get("approx", ""):
            node["approx"] = (node.get("approx", "") + ", " + text).lstrip(", ")
