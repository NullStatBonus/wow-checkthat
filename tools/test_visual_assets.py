"""Local visual assets, using only synthetic files and recorded atlas coordinates."""
import base64
import ctypes
import hashlib
import io
import os
from pathlib import Path
import struct
import tempfile
import unittest
import zlib
from unittest.mock import patch

from visual.assets import Assets, Casc, _convert


PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")


class VisualAssets(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.art = self.root / "extract"
        self.addon = self.root / "Example"
        self.wow = self.root / "wow"
        for folder in [self.art, self.addon, self.wow]:
            folder.mkdir()
        env = patch.dict(os.environ, XDG_CACHE_HOME=str(self.root / "cache"))
        env.start()
        self.addCleanup(env.stop)

    def render(self, *nodes, client="era", build="1.15.9.71313", wow=None, art=None):
        assets = Assets(str(self.addon), wow, art)
        self.addCleanup(assets.close)
        data = {"format": 1, "runs": [{"client": client, "build": build, "scenes": [{"nodes": nodes}]}]}
        assets.resolve(data)
        return data["assets"]

    def test_font_estimate_requires_measured_media_and_explicit_display(self):
        friz = "73de74d5d63690f29c7f97a9225edc8bd6f89e5103806af3714e4d7bfb9474e9"
        assets = Assets(str(self.addon))
        self.addCleanup(assets.close)
        def render(client="forever", scale=1.875, key=friz, size=7.68, build="1.60.1.71542"):
            node = {"font": r"Fonts\FRIZQT__.TTF", "size": size}
            scene = {"nodes": [node], "pixelScale": scale}
            with patch.object(assets, "_resolve", return_value=(key, "data:font/ttf;base64,AA==")):
                assets.resolve({"runs": [{"client": client, "build": build, "scenes": [scene]}]})
            self.assertEqual(node["size"], size)
            return node.get("fontEstimate")

        self.assertEqual(render(), {"size": 15/1.875, "lineHeight": 14/1.875})
        self.assertEqual(render(size=6.4), {"size": 13/1.875, "lineHeight": 12/1.875})
        self.assertEqual(render(client="era", build="1.15.9.71313", size=10.8),
                         {"size": 21/1.875, "lineHeight": 20/1.875})
        self.assertIsNone(render(client="era", build="1.15.9.71312"))
        self.assertIsNone(render(scale=None))
        self.assertIsNone(render(key="other"))
        self.assertIsNone(render(size=2))
        self.assertIsNone(render(size=50))

    def test_extracted_paths_fonts_and_addon(self):
        (self.addon / "Icon.PNG").write_bytes(PNG)
        (self.art / "Fonts").mkdir()
        (self.art / "Fonts/a.TTF").write_bytes(b"\x00\x01\x00\x00" + bytes(60))
        (self.art / "Interface").mkdir()
        (self.art / "Interface/demo.png").write_bytes(PNG)
        a = {"texture": r"Interface\AddOns\Example\Icon", "font": r"fonts\A.ttf"}
        b = {"texture": r"Interface\DEMO.BLP"}
        data = self.render(a, b, art=self.art)
        self.assertEqual(a["asset"], b["asset"])
        self.assertTrue(data[a["asset"]].startswith("data:image/png;base64,"))
        self.assertTrue(data[a["fontAsset"]].startswith("data:font/ttf;base64,"))
        self.assertEqual(len(data), 2)

    def test_white_square_needs_no_game_files(self):
        nodes = [{"texture": name} for name in (r"Interface\Buttons\WHITE8X8", "interface/buttons/white8x8.BLP")]
        other = {"texture": r"Interface\Buttons\WHITE8X8-Other"}
        data = self.render(*nodes, other)
        self.assertEqual(nodes[0]["asset"], nodes[1]["asset"])
        self.assertTrue(data[nodes[0]["asset"]].startswith("data:image/png;base64,"))
        self.assertNotIn("approx", nodes[0])
        self.assertEqual(other.get("approx"), "missing texture")
        # A file of the game comes first.
        (self.art / "Interface/Buttons").mkdir(parents=True)
        (self.art / "Interface/Buttons/white8x8.png").write_bytes(PNG)
        own = {"texture": r"Interface\Buttons\WHITE8X8"}
        self.render(own, art=self.art)
        self.assertNotEqual(own["asset"], nodes[0]["asset"])

    def test_atlas_per_client_respects_existing_uv(self):
        for client, build, file_id, top in [("era", "1.15.9.71313", 1536801, 0.25439453125),
                                            ("forever", "1.60.1.71427", 8063723, 0.19091796875)]:
            folder = self.art / client / build
            folder.mkdir(parents=True)
            (folder / f"{file_id}.png").write_bytes(PNG)
            a = {"atlas": "128-redbutton-arrowdown"}
            b = {"texture": file_id}
            c = {"atlas": a["atlas"], "uv": [.2, .7, .3, .8]}
            data = self.render(a, b, c, art=self.art, client=client, build=build)
            self.assertEqual(len(data), 1)
            self.assertEqual(a["asset"], b["asset"])
            self.assertEqual(a["uv"][2], top)
            self.assertEqual(c["uv"], [.2, .7, .3, .8])

    def test_forever_one_pixel_tab_centers(self):
        for state, file_id, size in (("tab", 8168849, 128), ("activetab", 4707839, 256)):
            (self.art / f"{file_id}.png").write_bytes(PNG)
            node = {"atlas": f"_uiframe-{state}-center"}
            data = self.render(node, art=self.art, client="forever", build="1.60.1.71542")
            self.assertIn(node.get("asset"), data)
            self.assertEqual(node["uv"], [0, 1/64, 1/size, (37 if state == "tab" else 43)/size])
            era = {"atlas": node["atlas"]}
            self.assertFalse(self.render(era, art=self.art))
            self.assertIn("missing atlas", era["approx"])

    def test_partial_atlas_cannot_substitute_an_unsliced_sheet(self):
        (self.art / "12345.png").write_bytes(PNG)
        for row in ({"width": 32}, {"file": 12345, "height": 36},
                    {"file": 12345, "leftTexCoord": 0, "rightTexCoord": 1, "topTexCoord": .5, "bottomTexCoord": .5}):
            with self.subTest(row=row), patch.object(Assets, "_atlas", return_value=row):
                node = {"atlas": "_uiframe-tab-center"}
                self.assertFalse(self.render(node, art=self.art))
                self.assertIn("atlas", node["approx"])
                self.assertNotIn("asset", node)
        # An explicit crop is sufficient even when only a filename was returned.
        node = {"atlas": "_uiframe-tab-center", "uv": [0, .5, 0, 1]}
        with patch.object(Assets, "_atlas", return_value={"filename": "12345.png"}):
            assets = self.render(node, art=self.art)
            self.assertIn(node.get("asset"), assets)

    def test_optional_and_safe(self):
        (self.root / "secret.png").write_bytes(PNG)
        (self.art / "bad.png").symlink_to(self.root / "secret.png")
        paths = ["../secret.png", r"..\secret.png", "bad.png", "https://host/a.png", str(self.root / "secret.png"),
                 99999, "file:\x00", "bad.ttf", 2**40]
        nodes = [{"texture": path, "approx": "earlier"} for path in paths] + [{"atlas": "unknown"}, {"font": "unknown.ttf"}]
        self.assertEqual(self.render(*nodes, art=self.art), {})
        for n in nodes:
            self.assertTrue(n.get("approx"))
            self.assertNotEqual(n.get("approx"), "earlier")
        self.assertFalse((self.root / "cache").exists())
        self.assertEqual(self.render({"texture": 123}), {})

    def test_malformed_png_and_private_install_paths(self):
        (self.art / "1.png").write_bytes(PNG[:20])
        private = self.wow / "_classic_era_/Screenshots"
        private.mkdir(parents=True)
        (private / "private.png").write_bytes(PNG)
        self.assertEqual(self.render({"texture": 1}, {"texture": "Screenshots/private.png"},
                                     art=self.art, wow=self.wow), {})

    def test_cache_symlink(self):
        target = self.root / "external"
        target.mkdir()
        cache = self.root / "cache/checkthat"
        cache.mkdir(parents=True)
        (cache / "visual").symlink_to(target, target_is_directory=True)
        (self.art / "1.png").write_bytes(PNG)
        self.assertEqual(len(self.render({"texture": 1}, art=self.art)), 1)
        self.assertEqual(list(target.iterdir()), [])

    def test_cache_private_and_isolated(self):
        icon = self.art / "42.png"
        icon.write_bytes(PNG)
        a = {"texture": 42}
        first = self.render(a, art=self.art)
        cache = self.root / "cache/checkthat/visual/era/1.15.9.71313"
        self.assertEqual(len(list(cache.iterdir())), 1)
        if os.name == "posix":
            self.assertEqual(cache.stat().st_mode & 0o077, 0)
        self.assertEqual(first, self.render({"texture": 42}, art=self.art))
        icon.write_bytes(b"invalid PNG")
        self.assertEqual(self.render({"texture": 42}, art=self.art), {})

    def test_input_receipt_tracks_cached_raw_media_and_missing_inputs(self):
        icon = self.art / "42.png"
        font = self.art / "43.ttf"
        malformed = self.art / "44.png"
        icon.write_bytes(PNG)
        font.write_bytes(b"\x00\x01\x00\x00" + bytes(60))
        malformed.write_bytes(b"broken")
        assets = Assets(self.addon, art=self.art)
        self.addCleanup(assets.close)
        client, build = "era", "1.15.9.71313"
        for ref, is_font in ((42, False), (43, True), (44, False), (45, False)):
            assets._resolve(client, build, ref, is_font)
        receipt = assets.input_receipt()
        self.assertEqual(receipt, {
            (client, build, 42, False): hashlib.sha256(PNG).hexdigest(),
            (client, build, 43, True): hashlib.sha256(font.read_bytes()).hexdigest(),
            (client, build, 44, False): hashlib.sha256(b"broken").hexdigest(),
            (client, build, 45, False): None,
        })
        assets.check_receipt(receipt)
        for path in (icon, font, malformed, self.art / "45.png"):
            with self.subTest(path=path.name):
                original = path.read_bytes() if path.exists() else None
                path.write_bytes(b"changed")
                with self.assertRaisesRegex(ValueError, "Visual input changed"):
                    assets.check_receipt(receipt)
                if original is None:
                    path.unlink()
                else:
                    path.write_bytes(original)
        icon.unlink()
        with self.assertRaisesRegex(ValueError, "Visual input changed"):
            assets.check_receipt(receipt)
        self.assertEqual(assets.input_receipt(), receipt)

    def test_input_receipt_reloads_aliases(self):
        index = self.art / "listfile.csv"
        index.write_text("42;Interface/example.blp\n")
        (self.art / "42.png").write_bytes(PNG)
        (self.art / "43.png").write_bytes(b"different")
        assets = Assets(self.addon, art=self.art)
        self.addCleanup(assets.close)
        assets._resolve("era", "71313", "Interface/example.blp", False)
        receipt = assets.input_receipt()
        assets.check_receipt(receipt)
        index.write_text("43;Interface/example.blp\n")
        with self.assertRaisesRegex(ValueError, "Visual input changed"):
            assets.check_receipt(receipt)

    def test_optional_listfile_both_directions(self):
        (self.art / "listfile.csv").write_text("17;Interface/Icons/example.blp\n18;Interface/Other.blp\n")
        (self.art / "17.png").write_bytes(PNG)
        (self.art / "Interface").mkdir()
        (self.art / "Interface/Other.png").write_bytes(PNG)
        a = {"texture": r"Interface\Icons\example"}
        b = {"texture": 18}
        self.render(a, b, art=self.art)
        self.assertEqual(a["asset"], b["asset"])

    def test_private_build_paths(self):
        (self.art / "7.png").write_bytes(PNG)
        with self.assertRaisesRegex(ValueError, "client or build"):
            self.render({"texture": 7}, art=self.art, build="../outside")
        with self.assertRaisesRegex(ValueError, "client or build"):
            self.render({"texture": 7}, art=self.art, client="../outside")

    def test_optional_decoder(self):
        # One blue pixel in an uncompressed TGA.
        tga = b"\0\0\2" + bytes(9) + b"\1\0\1\0\30\0\377\0\0"
        (self.art / "tiny.tga").write_bytes(tga)
        with patch.dict("sys.modules", {"PIL": None}):
            node = {"texture": "tiny.tga"}
            self.assertEqual(self.render(node, art=self.art), {})
            self.assertIn("missing texture", node["approx"])
        try:
            import PIL
        except ImportError:
            return
        node = {"texture": "tiny.tga"}
        data = self.render(node, art=self.art)
        self.assertTrue(data[node["asset"]].startswith("data:image/png;base64,"))

    def test_uncompressed_tga32(self):
        # Distinct corners, including fully transparent and partially opaque pixels.
        pixels = [(1, 2, 3, 0), (4, 5, 6, 127), (7, 8, 9, 255), (10, 11, 12, 63)]
        for origin in (0, 16, 32, 48):
            for alpha_bits in (0, 8):
                with self.subTest(origin=origin, alpha_bits=alpha_bits):
                    rows = [pixels[:2], pixels[2:]]
                    if not origin & 32:
                        rows.reverse()
                    if origin & 16:
                        rows = [row[::-1] for row in rows]
                    header = struct.pack("<BBB5x4xHHBB", 1, 0, 2, 2, 2, 32, origin | alpha_bits)
                    raw = header + b"x" + bytes(v for row in rows for r, g, b, a in row for v in (b, g, r, a))
                    (self.art / "tiny.tga").write_bytes(raw)
                    with patch.dict("sys.modules", {"PIL": None}):
                        node = {"texture": "tiny.tga"}
                        data = self.render(node, art=self.art)
                    self.assertIn("asset", node)
                    png = base64.b64decode(data[node["asset"]].split(",")[1])
                    self.assertEqual(png[:8], b"\x89PNG\r\n\x1a\n")
                    self.assertEqual(struct.unpack(">IIBBBBB", png[16:29]), (2, 2, 8, 6, 0, 0, 0))
                    size = struct.unpack(">I", png[33:37])[0]
                    self.assertEqual(png[37:41], b"IDAT")
                    expected = bytes(v for r, g, b, a in pixels for v in (r, g, b, a if alpha_bits else 255))
                    self.assertEqual(zlib.decompress(png[41:41 + size]), b"\0" + expected[:8] + b"\0" + expected[8:])

    def test_invalid_tga32(self):
        header = struct.pack("<BBB5x4xHHBB", 0, 0, 2, 1, 1, 32, 8)
        raw = header + bytes(4)
        with patch.dict("sys.modules", {"PIL": None}):
            for malformed in (raw[:-1], b"\x01" + raw[1:], raw[:17] + b"\x04" + raw[18:],
                              raw[:17] + b"\x48" + raw[18:], raw[:12] + bytes(2) + raw[14:],
                              raw[:12] + b"\xff\xff\xff\xff" + raw[16:],
                              raw[:1] + b"\x01" + raw[2:], raw[:2] + b"\x0a" + raw[3:]):
                with self.subTest(header=malformed[:18]):
                    self.assertEqual(_convert(malformed, False), (None, None))

    def test_uncompressed_blp2(self):
        try:
            from PIL import Image
        except ImportError:
            self.skipTest("Pillow unavailable")
        header = struct.pack("<4sI4BII16I16I", b"BLP2", 1, 3, 8, 8, 0, 2, 1,
                             1172, *([0] * 15), 8, *([0] * 15)) + bytes(1024)
        raw = header + bytes([3, 2, 1, 127, 6, 5, 4, 0])
        icon = self.art / "42.blp"
        icon.write_bytes(raw)
        node = {"texture": 42}
        data = self.render(node, art=self.art)
        png = base64.b64decode(data[node["asset"]].split(",")[1])
        with Image.open(io.BytesIO(png)) as image:
            self.assertEqual(image.size, (2, 1))
            self.assertEqual(list(image.getdata()), [(1, 2, 3, 127), (4, 5, 6, 0)])
        with patch.dict("sys.modules", {"PIL": None}):
            self.assertEqual(_convert(raw, False), (None, None))

        for malformed in [raw[:147], raw[:-1], raw[:20] + struct.pack("<I", 100) + raw[24:],
                          raw[:20] + struct.pack("<I", 0xffffffff) + raw[24:],
                          raw[:84] + struct.pack("<I", 7) + raw[88:],
                          raw[:84] + struct.pack("<I", 12) + raw[88:],
                          raw[:12] + struct.pack("<II", 0, 1) + raw[20:],
                          raw[:12] + struct.pack("<II", 4097, 4097) + raw[20:]]:
            with self.subTest(header=malformed[:24]):
                self.assertEqual(_convert(malformed, False), (None, None))

    def test_installed_loose_files_require_the_active_build(self):
        (self.wow / "Data").mkdir()
        (self.wow / ".build.info").write_text("Active!DEC:1|Product!STRING:0|Version!STRING:0\n"
                                               "0|wowf|1.60.1.71427\n1|wowf|1.60.1.71542\n")
        folder = self.wow / "_forever_" / "Interface"
        folder.mkdir(parents=True)
        (folder / "sample.png").write_bytes(PNG)
        for build, count in (("1.60.1.71542", 1), ("1.60.1.71427", 0)):
            data = self.render({"texture": "Interface/sample.png"}, wow=self.wow, client="forever", build=build)
            self.assertEqual(len(data), count)

    def test_local_casc_only_matching_build(self):
        (self.wow / "Data").mkdir()
        (self.wow / ".build.info").write_text("Active!DEC:1|Product!STRING:0|Version!STRING:0\n"
                                               "1|wow|12.0.1.99999\n1|sample|1.15.9.71313\n")
        with patch.object(Casc, "library") as load:
            lib = load.return_value
            lib.CascOpenStorage.return_value = True
            lib.CascOpenFile.return_value = True
            def size(handle, count):
                count._obj.value = len(PNG)
                return True
            def read(handle, buf, count, total):
                ctypes.memmove(buf, PNG, len(PNG))
                total._obj.value = len(PNG)
                return True
            lib.CascGetFileSize64.side_effect = size
            lib.CascReadFile.side_effect = read
            self.assertEqual(len(self.render({"texture": 42}, wow=self.wow)), 1)
            self.assertEqual(lib.CascOpenStorage.call_args.args[0], os.fsencode(str(self.wow.resolve()) + "*sample"))
            self.assertEqual(lib.CascOpenFile.call_args.args[1:4], (42, 0, 3))
            lib.CascCloseFile.assert_called_once()
            self.assertEqual(self.render({"texture": 42}, wow=self.wow, build="1.15.9.12345"), {})
            load.assert_called_once()
            lib.CascOpenOnlineStorage.assert_not_called()


if __name__ == "__main__":
    unittest.main()
