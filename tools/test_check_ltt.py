from pathlib import Path
import shutil
import tempfile
import unittest
from zipfile import ZipFile

import check_ltt


class CheckLtt(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name) / "CheckThat"
        shutil.copytree(check_ltt.ROOT, self.root)
        for name in ("LICENSE", "CHANGELOG.md"):
            shutil.copyfile(check_ltt.ROOT.parent / name, self.root.parent / name)

    def test_ship_only_shared_presentation(self):
        path = self.root / "UI/Card.lua"
        original = path.read_text()
        for call in ('LibStub("AceGUI-3.0")', "LibStub('AceConfigDialog-3.0', true)", 'StaticPopup_Show("RESET")',
                     'CreateFrame("EditBox", nil, UIParent)', 'CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")'):
            with self.subTest(call=call):
                path.write_text(original + "\n" + call + "\n")
                with self.assertRaisesRegex(ValueError, "presentation"):
                    check_ltt.check(self.root)

    def test_pinned_bytes_and_registered_module_hashes(self):
        check_ltt.check(self.root)
        ace = self.root / "Libs/AceDB-3.0/AceDB-3.0.lua"
        ace.write_bytes(ace.read_bytes() + b"\n")
        with self.assertRaisesRegex(ValueError, "Stale metadata for AceDB"):
            check_ltt.check(self.root)

    def test_pinned_file_cannot_be_rewritten_even_if_valid_lua(self):
        runtime = self.root / check_ltt.PREFIX / "LibThatThat-1.0.lua"
        runtime.write_bytes(runtime.read_bytes().replace(b"\n", b"\r\n"))
        with self.assertRaisesRegex(ValueError, "Pin mismatch"):
            check_ltt.check(self.root)

    def test_both_clients_load_one_libstub_then_ltt_and_versions(self):
        toc = self.root / "CheckThat_Camelot.toc"
        toc.write_bytes(toc.read_bytes().replace(b"embeds.xml", b"embeds.xml\nembeds.xml"))
        with self.assertRaisesRegex(ValueError, "Camelot .* repeated file"):
            check_ltt.check(self.root)

    def test_library_metadata_precedes_the_host(self):
        toc = self.root / "CheckThat_Vanilla.toc"
        text = toc.read_text(encoding="utf-8")
        toc.write_text(text.replace("embeds.xml\n\nLocales\\enUS.lua", "Locales\\enUS.lua\n\nembeds.xml"), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Load embeds.xml before Vanilla callers"):
            check_ltt.check(self.root)

    def release_zip(self, archive, omit=None, replace=None):
        with ZipFile(archive, "w") as z:
            for path in self.root.rglob("*"):
                name = "CheckThat/" + path.relative_to(self.root).as_posix()
                if path.is_dir():
                    z.writestr(name + "/", b"")
                elif name != omit:
                    z.writestr(name, b"modified" if name == replace else path.read_bytes())
            for name in ("LICENSE", "CHANGELOG.md"):
                z.write(self.root.parent / name, "CheckThat/" + name)

    def test_release_zip_matches_stage_and_licenses(self):
        archive = self.root.parent / "release.zip"
        self.release_zip(archive)
        check_ltt.verify_zip(self.root, archive)
        self.release_zip(archive, omit="CheckThat/" + check_ltt.PREFIX + "LICENSE")
        with self.assertRaisesRegex(ValueError, "Missing archive entries"):
            check_ltt.verify_zip(self.root, archive)
        self.release_zip(archive, replace="CheckThat/" + check_ltt.PREFIX + "LibThatThat-1.0.lua")
        with self.assertRaisesRegex(ValueError, "Unexpected or changed archive entry"):
            check_ltt.verify_zip(self.root, archive)

    def test_release_zip_rejects_extra_modules(self):
        archive = self.root.parent / "release.zip"
        self.release_zip(archive)
        with ZipFile(archive, "a") as z:
            z.writestr("CheckThat/Libs/LibThatThat-1.0/another.lua", b"")
        with self.assertRaisesRegex(ValueError, "Unexpected or changed archive entry"):
            check_ltt.verify_zip(self.root, archive)
